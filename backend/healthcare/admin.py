from django import forms
from django.contrib import admin
from django.core.exceptions import PermissionDenied
from django.db import transaction

from .models import (
    Appointment,
    AuditLog,
    Doctor,
    MedicalRecord,
    Patient,
    SecurityAlert,
    UserProfile,
)


class UserProfileAdminForm(forms.ModelForm):
    role = forms.ChoiceField(
        choices=[
            (UserProfile.Role.PATIENT, "Patient"),
            (UserProfile.Role.DOCTOR, "Doctor"),
        ]
    )

    class Meta:
        model = UserProfile
        fields = "__all__"


@admin.register(UserProfile)
class UserProfileAdmin(admin.ModelAdmin):
    form = UserProfileAdminForm
    list_display = ("user_name", "user_email", "role")
    list_filter = ("role",)
    search_fields = ("user__first_name", "user__last_name", "user__email", "user__username")

    def _is_admin(self, request):
        if not request.user.is_authenticated:
            return False
        return request.user.is_superuser or UserProfile.objects.filter(
            user=request.user,
            role=UserProfile.Role.ADMIN,
        ).exists()

    def has_view_permission(self, request, obj=None):
        return self._is_admin(request) and super().has_view_permission(request, obj)

    def has_module_permission(self, request):
        return self._is_admin(request) and super().has_module_permission(request)

    def has_add_permission(self, request):
        return self._is_admin(request) and super().has_add_permission(request)

    def has_change_permission(self, request, obj=None):
        return self._is_admin(request) and super().has_change_permission(request, obj)

    def has_delete_permission(self, request, obj=None):
        return self._is_admin(request) and super().has_delete_permission(request, obj)

    def get_readonly_fields(self, request, obj=None):
        readonly = list(super().get_readonly_fields(request, obj))
        if obj:
            readonly.append("user")
        if not self._is_admin(request) or (obj and obj.role != UserProfile.Role.PATIENT):
            readonly.append("role")
        return readonly

    def user_name(self, profile):
        return profile.user.get_full_name() or profile.user.get_username()

    user_name.short_description = "Name"
    user_name.admin_order_field = "user__last_name"

    def user_email(self, profile):
        return profile.user.email

    user_email.short_description = "Email"
    user_email.admin_order_field = "user__email"

    def get_queryset(self, request):
        return super().get_queryset(request).select_related("user")

    def save_model(self, request, obj, form, change):
        if not self._is_admin(request):
            raise PermissionDenied

        old_role = None
        if change:
            old_role = UserProfile.objects.filter(pk=obj.pk).values_list("role", flat=True).first()

        with transaction.atomic():
            super().save_model(request, obj, form, change)
            if obj.role == UserProfile.Role.DOCTOR:
                display_name = (
                    obj.user.get_full_name()
                    or obj.user.email
                    or obj.user.get_username()
                )
                Doctor.objects.get_or_create(
                    user=obj.user,
                    defaults={"name": display_name, "specialty": "À définir"},
                )
                if old_role == UserProfile.Role.PATIENT:
                    Patient.objects.filter(user=obj.user).update(user=None)


@admin.register(Patient)
class PatientAdmin(admin.ModelAdmin):
    list_display = ("name", "user", "birth_date", "phone")
    search_fields = ("name", "user__first_name", "user__last_name", "user__email", "phone")


admin.site.register(Doctor)
admin.site.register(Appointment)
admin.site.register(MedicalRecord)
admin.site.register(AuditLog)
admin.site.register(SecurityAlert)
