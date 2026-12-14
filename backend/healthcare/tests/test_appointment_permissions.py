from datetime import timedelta

from django.contrib.auth import get_user_model
from django.test import TestCase
from django.utils import timezone
from rest_framework import status
from rest_framework.test import APIRequestFactory, force_authenticate

from healthcare.models import Appointment, Doctor, Patient, UserProfile
from healthcare.views import AppointmentViewSet

User = get_user_model()


class AppointmentPermissionTests(TestCase):
    def setUp(self):
        self.factory = APIRequestFactory()
        self.create_appointment = AppointmentViewSet.as_view({"post": "create"})
        self.doctor_user = User.objects.create_user(
            username="doctor@example.test",
            password="test-password",
        )
        UserProfile.objects.create(user=self.doctor_user, role=UserProfile.Role.DOCTOR)
        self.doctor = Doctor.objects.create(user=self.doctor_user, name="Dr Example", specialty="GP")
        self.other_doctor = Doctor.objects.create(name="Dr Other", specialty="Cardiology")
        self.patient_user = User.objects.create_user(
            username="patient@example.test",
            password="test-password",
        )
        UserProfile.objects.create(user=self.patient_user, role=UserProfile.Role.PATIENT)
        self.patient = Patient.objects.create(user=self.patient_user, name="Patient Example")
        self.admin_user = User.objects.create_superuser(
            username="admin@example.test",
            password="test-password",
            email="admin@example.test",
        )

    def post_as(self, user, doctor_id):
        request = self.factory.post(
            "/api/appointments/",
            {
                "patient": self.patient.pk,
                "doctor": doctor_id,
                "date": (timezone.now() + timedelta(days=1)).isoformat(),
                "notes": "Consultation",
                "status": Appointment.Status.PENDING,
            },
            format="json",
        )
        force_authenticate(request, user=user)
        return self.create_appointment(request)

    def test_doctor_can_create_appointment_for_self(self):
        response = self.post_as(self.doctor_user, self.doctor.pk)

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(Appointment.objects.get().doctor, self.doctor)

    def test_created_appointment_is_visible_in_doctors_list(self):
        created = self.post_as(self.doctor_user, self.doctor.pk)
        appointment_id = Appointment.objects.get().pk
        request = self.factory.get("/api/appointments/")
        force_authenticate(request, user=self.doctor_user)
        response = AppointmentViewSet.as_view({"get": "list"})(request)

        self.assertEqual(created.status_code, status.HTTP_201_CREATED)
        self.assertEqual([row["id"] for row in response.data], [appointment_id])

    def test_doctor_cannot_edit_appointments(self):
        appointment = Appointment.objects.create(
            patient=self.patient,
            doctor=self.doctor,
            date=timezone.now() + timedelta(days=1),
            notes="Consultation",
        )
        request = self.factory.put(
            f"/api/appointments/{appointment.pk}/",
            {"id": appointment.pk, "notes": "Changed"},
            format="json",
        )
        force_authenticate(request, user=self.doctor_user)
        response = AppointmentViewSet.as_view({"put": "update"})(
            request,
            pk=appointment.pk,
        )

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)

    def test_patient_cannot_create_appointment(self):
        response = self.post_as(self.patient_user, self.doctor.pk)

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
        self.assertEqual(Appointment.objects.count(), 0)

    def test_admin_cannot_create_appointment(self):
        response = self.post_as(self.admin_user, self.doctor.pk)

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
        self.assertEqual(Appointment.objects.count(), 0)

    def test_doctor_cannot_create_appointment_for_another_doctor(self):
        response = self.post_as(self.doctor_user, self.other_doctor.pk)

        self.assertEqual(response.status_code, status.HTTP_403_FORBIDDEN)
        self.assertEqual(Appointment.objects.count(), 0)
