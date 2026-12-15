from datetime import timedelta

from django.utils import timezone
from rest_framework import serializers

from .models import (
    Appointment,
    Doctor,
    MedicalRecord,
    Patient,
    TreatmentEvent,
    TreatmentPhase,
)

# Fixed 2h consultation slots (clinic local/server time). Lunch 12:00-14:00.
SLOT_HOURS = {8, 10, 14, 16}
SLOT_DURATION = timedelta(hours=2)


def appointment_slot_end(start):
    return start + SLOT_DURATION



class DoctorSerializer(serializers.ModelSerializer):
    avatar_url = serializers.SerializerMethodField()

    class Meta:
        model = Doctor
        fields = ["id", "name", "specialty", "phone", "avatar_url"]
        read_only_fields = ["id", "avatar_url"]
        extra_kwargs = {
            "name": {"required": True},
            "specialty": {"required": True},
            "phone": {"required": False, "allow_blank": True},
        }

    def get_avatar_url(self, obj):
        user = getattr(obj, "user", None)
        profile = getattr(user, "profile", None) if user else None
        avatar = getattr(profile, "avatar", None) if profile else None
        if not avatar:
            return ""
        request = self.context.get("request")
        url = avatar.url
        return request.build_absolute_uri(url) if request else url


class PatientSerializer(serializers.ModelSerializer):
    avatar_url = serializers.SerializerMethodField()

    class Meta:
        model = Patient
        fields = ["id", "name", "birth_date", "phone", "avatar_url"]
        read_only_fields = ["id", "avatar_url"]
        extra_kwargs = {
            "name": {"required": True},
            "birth_date": {"required": True, "allow_null": True},
            "phone": {"required": True},
        }

    def get_avatar_url(self, obj):
        user = getattr(obj, "user", None)
        profile = getattr(user, "profile", None) if user else None
        avatar = getattr(profile, "avatar", None) if profile else None
        if not avatar:
            return ""
        request = self.context.get("request")
        url = avatar.url
        return request.build_absolute_uri(url) if request else url


class AppointmentSerializer(serializers.ModelSerializer):
    patient_name = serializers.CharField(source='patient.name', read_only=True)
    doctor_name = serializers.CharField(source='doctor.name', read_only=True)

    class Meta:
        model = Appointment
        fields = ["id", "patient", "patient_name", "doctor", "doctor_name", "treatment_episode", "date", "notes", "status"]
        read_only_fields = ["id", "treatment_episode", "patient_name", "doctor_name"]
        extra_kwargs = {
            "notes": {"required": True, "allow_blank": False},
        }

    def validate(self, attrs):
        """Enforce appointment invariants for every write.

        Rules:
        1) Patient is assigned to at most one doctor.
        2) Patient cannot have two active (pending/on-going) appointments with same doctor.
        3) Booking must be Mon-Fri on a fixed 2h slot (lunch break blocked).
        4) Same doctor cannot be booked twice for the same slot.

        On update the current row is excluded from conflict lookups.
        """
        attrs = super().validate(attrs)

        instance = getattr(self, "instance", None)
        patient = attrs.get("patient", getattr(instance, "patient", None))
        doctor = attrs.get("doctor", getattr(instance, "doctor", None))
        date = attrs.get("date", getattr(instance, "date", None))
        status_value = attrs.get("status", getattr(instance, "status", None))
        if patient is None or doctor is None:
            return attrs

        others = Appointment.objects.filter(patient=patient)
        if instance is not None:
            others = others.exclude(pk=instance.pk)

        if others.exclude(doctor=doctor).exists():
            raise serializers.ValidationError(
                {"doctor": "This patient is already assigned to a different doctor."}
            )

        active_statuses = [Appointment.Status.PENDING, Appointment.Status.ON_GOING]
        if others.filter(doctor=doctor, status__in=active_statuses).exists():
            raise serializers.ValidationError(
                {
                    "doctor": (
                        "This patient already has an ongoing appointment "
                        "with this doctor."
                    )
                }
            )

        # Slot rules apply when booking datetime is provided/changed.
        date_changed = "date" in attrs or instance is None
        if date is not None and date_changed:
            local = timezone.localtime(date) if timezone.is_aware(date) else date
            if local.weekday() >= 5:
                raise serializers.ValidationError({"date": "Appointments are available Monday to Friday only."})
            if local.minute != 0 or local.second != 0 or local.microsecond != 0 or local.hour not in SLOT_HOURS:
                raise serializers.ValidationError({"date": "Select a valid 2-hour slot (08:00, 10:00, 14:00, 16:00)."})

            # Normalize to aware slot start for conflict comparison.
            if timezone.is_naive(local):
                local = timezone.make_aware(local, timezone.get_current_timezone())
            attrs["date"] = local
            slot_start = local
            conflicts = Appointment.objects.filter(
                doctor=doctor,
                status__in=active_statuses,
                date=slot_start,
            )
            if instance is not None:
                conflicts = conflicts.exclude(pk=instance.pk)
            # Only active appointments block a slot.
            if status_value in active_statuses and conflicts.exists():
                raise serializers.ValidationError({"date": "This slot is already booked."})

        return attrs


class MedicalRecordSerializer(serializers.ModelSerializer):
    class Meta:
        model = MedicalRecord
        fields = [
            "id",
            "patient",
            "treatment_episode",
            "title",
            "content",
            "created_at",
            "updated_at",
        ]
        read_only_fields = ["id", "treatment_episode", "created_at", "updated_at"]
        extra_kwargs = {
            "patient": {"required": True},
            "title": {"required": True},
            "content": {"required": True},
        }


class TreatmentPhaseSerializer(serializers.ModelSerializer):
    class Meta:
        model = TreatmentPhase
        fields = [
            "id",
            "sequence_number",
            "name",
            "status",
            "summary",
            "failure_reason",
            "started_at",
            "completed_at",
            "created_at",
        ]
        read_only_fields = [
            "id",
            "sequence_number",
            "started_at",
            "completed_at",
            "created_at",
        ]


class TreatmentEventSerializer(serializers.ModelSerializer):
    author_name = serializers.SerializerMethodField()

    class Meta:
        model = TreatmentEvent
        fields = [
            "event_id",
            "treatment_phase",
            "appointment",
            "author",
            "author_name",
            "event_type",
            "title",
            "description",
            "result",
            "outcome",
            "created_at",
        ]
        read_only_fields = ["event_id", "author", "author_name", "created_at"]

    def get_author_name(self, obj):
        return obj.author.get_full_name() or obj.author.email