from django.conf import settings
from django import forms
from django.contrib import admin, messages
from django.contrib.admin.helpers import ActionForm
from django.db import transaction
from django.template.response import TemplateResponse
from django.urls import reverse
from django.utils.html import format_html

from .models import (
    Anchor,
    Appointment,
    AuditLog,
    Block,
    Doctor,
    EpisodeKey,
    MedicalRecord,
    Patient,
    SecurityAlert,
    TreatmentEpisode,
    TreatmentEvent,
    TreatmentPhase,
    UserProfile,
)


class PatientActionForm(ActionForm):
    specialty = forms.CharField(
        label="Specialty for promotion",
        max_length=100,
        required=False,
        help_text="Required only when promoting patients to doctors.",
    )


@admin.register(UserProfile)
class UserProfileAdmin(admin.ModelAdmin):
    list_display = ("user", "role", "phone", "created_at")
    list_display_links = ("user",)
    list_filter = ("role",)
    search_fields = ("user__username", "phone", "address")
    list_per_page = 10
    readonly_fields = ("image_preview",)

    def image_preview(self, obj):
        if obj.avatar:
            return format_html('<img src="{}" width="80" height="80" />', obj.avatar.url)
        return "-"

    image_preview.short_description = "Avatar preview"


@admin.register(Doctor)
class DoctorAdmin(admin.ModelAdmin):
    list_display = ("name", "specialty", "user")
    list_display_links = ("name",)
    list_filter = ("specialty",)
    search_fields = ("name", "specialty")
    list_per_page = 10


@admin.register(Patient)
class PatientAdmin(admin.ModelAdmin):
    list_display = ("name", "birth_date", "phone", "user")
    list_display_links = ("name",)
    list_filter = ("birth_date",)
    search_fields = ("name", "phone")
    list_per_page = 10
    action_form = PatientActionForm
    actions = ["promote_patients_to_doctors", "delete_selected"]

    @admin.action(description="Promote patients to doctors")
    def promote_patients_to_doctors(self, request, queryset):
        specialty = request.POST.get("specialty", "").strip()
        if not specialty:
            self.message_user(
                request,
                "Enter a specialty before promoting patients to doctors.",
                level=messages.ERROR,
            )
            return

        promoted = 0
        skipped_without_user = 0
        skipped_non_patients = 0
        with transaction.atomic():
            for patient in queryset.select_related("user"):
                if patient.user_id is None:
                    skipped_without_user += 1
                    continue

                profile, _ = UserProfile.objects.get_or_create(
                    user_id=patient.user_id,
                    defaults={"role": UserProfile.Role.PATIENT},
                )
                if profile.role != UserProfile.Role.PATIENT:
                    skipped_non_patients += 1
                    continue

                Doctor.objects.update_or_create(
                    user_id=patient.user_id,
                    defaults={"name": patient.name, "specialty": specialty},
                )
                profile.role = UserProfile.Role.DOCTOR
                profile.save(update_fields=["role"])
                promoted += 1

        if promoted:
            self.message_user(
                request,
                f"{promoted} patient account(s) promoted to doctor.",
                level=messages.SUCCESS,
            )
        if skipped_without_user:
            self.message_user(
                request,
                f"{skipped_without_user} patient(s) without a linked account were skipped.",
                level=messages.WARNING,
            )
        if skipped_non_patients:
            self.message_user(
                request,
                f"{skipped_non_patients} account(s) that were not patients were skipped.",
                level=messages.WARNING,
            )


@admin.register(Appointment)
class AppointmentAdmin(admin.ModelAdmin):
    list_display = ("id", "patient", "doctor", "date", "status")
    list_display_links = ("id",)
    list_editable = ("status",)
    list_filter = ("status", "date")
    search_fields = ("patient__name", "doctor__name", "notes")
    list_per_page = 10


@admin.register(MedicalRecord)
class MedicalRecordAdmin(admin.ModelAdmin):
    list_display = ("title", "patient", "created_at", "updated_at")
    list_display_links = ("title",)
    list_filter = ("created_at",)
    search_fields = ("title", "content", "patient__name")
    list_per_page = 10
    readonly_fields = ("created_at", "updated_at")


@admin.register(TreatmentEpisode)
class TreatmentEpisodeAdmin(admin.ModelAdmin):
    list_display = ("id", "patient", "doctor", "status", "created_at")
    list_display_links = ("id",)
    list_editable = ("status",)
    list_filter = ("status", "created_at")
    search_fields = ("patient__name", "doctor__name", "reason")
    list_per_page = 10
    readonly_fields = ("created_at", "updated_at")
    actions = ["purge_demo_treatment_episodes"]

    def get_actions(self, request):
        actions = super().get_actions(request)
        if not settings.DEBUG or not request.user.is_superuser:
            actions.pop("purge_demo_treatment_episodes", None)
        return actions

    @admin.action(description="Permanently purge selected demo episodes and local ledger data")
    def purge_demo_treatment_episodes(self, request, queryset):
        if not settings.DEBUG or not request.user.is_superuser:
            self.message_user(
                request,
                "Permanent episode purging is available only to superusers in DEBUG mode.",
                level=messages.ERROR,
            )
            return

        episode_ids = list(queryset.values_list("pk", flat=True))
        if request.POST.get("confirm_purge") != "yes":
            return TemplateResponse(
                request,
                "admin/healthcare/treatmenteepisode/purge_confirmation.html",
                {
                    **self.admin_site.each_context(request),
                    "title": "Confirm permanent demo episode purge",
                    "episodes": queryset.select_related("patient", "doctor"),
                    "selected_ids": episode_ids,
                    "changelist_url": reverse(
                        f"admin:{self.model._meta.app_label}_{self.model._meta.model_name}_changelist"
                    ),
                },
            )

        with transaction.atomic():
            Anchor.objects.filter(treatment_episode_id__in=episode_ids).delete()
            EpisodeKey.objects.filter(treatment_episode_id__in=episode_ids).delete()
            Block.objects.filter(treatment_episode_id__in=episode_ids).delete()
            deleted_count, _ = queryset.delete()

        self.message_user(
            request,
            f"{deleted_count} treatment episode(s) and their local ledger records were permanently purged.",
            level=messages.SUCCESS,
        )


@admin.register(TreatmentPhase)
class TreatmentPhaseAdmin(admin.ModelAdmin):
    list_display = ("name", "treatment_episode", "sequence_number", "status")
    list_display_links = ("name",)
    list_editable = ("status",)
    list_filter = ("status",)
    search_fields = ("name", "summary")
    list_per_page = 10
    readonly_fields = ("created_at",)


@admin.register(TreatmentEvent)
class TreatmentEventAdmin(admin.ModelAdmin):
    list_display = ("title", "treatment_episode", "event_type", "outcome", "author", "created_at")
    list_display_links = ("title",)
    list_filter = ("event_type", "outcome", "created_at")
    search_fields = ("title", "description", "result")
    list_per_page = 10
    readonly_fields = ("event_id", "created_at")


@admin.register(AuditLog)
class AuditLogAdmin(admin.ModelAdmin):
    list_display = ("action", "actor", "target_type", "target_id", "result", "ip_address", "created_at")
    list_display_links = ("action",)
    list_filter = ("result", "created_at")
    search_fields = ("action", "target_type", "target_id", "detail", "actor__username")
    list_per_page = 10
    readonly_fields = ("created_at",)


@admin.register(SecurityAlert)
class SecurityAlertAdmin(admin.ModelAdmin):
    list_display = ("title", "severity", "status", "user", "created_at")
    list_display_links = ("title",)
    list_editable = ("status",)
    list_filter = ("severity", "status", "created_at")
    search_fields = ("title", "detail", "user__username")
    list_per_page = 10
    readonly_fields = ("created_at",)


class ReadOnlyAdmin(admin.ModelAdmin):
    """Ledger data must never be edited or deleted from the admin."""

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(Block)
class BlockAdmin(ReadOnlyAdmin):
    list_display = ("treatment_episode", "chain", "index", "block_hash", "created_at")
    list_display_links = ("block_hash",)
    list_filter = ("chain",)
    search_fields = ("block_hash", "tx_hash")
    list_per_page = 10


@admin.register(Anchor)
class AnchorAdmin(ReadOnlyAdmin):
    list_display = ("treatment_episode", "chain", "block_index", "tx_hash", "eth_block", "created_at")
    list_display_links = ("tx_hash",)
    list_filter = ("chain",)
    search_fields = ("block_hash", "tx_hash")
    list_per_page = 10