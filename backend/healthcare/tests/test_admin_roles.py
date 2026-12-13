from django.contrib import admin
from django.contrib.auth import get_user_model
from django.contrib.auth.models import Permission
from django.core.exceptions import PermissionDenied
from django.test import RequestFactory, TestCase
from django.utils import timezone

from ..admin import UserProfileAdmin
from ..models import (
    Appointment,
    AuditLog,
    Doctor,
    MedicalRecord,
    Patient,
    TreatmentEpisode,
    UserProfile,
)

User = get_user_model()


class AdminRoleManagementTests(TestCase):
    def setUp(self):
        self.admin_user = User.objects.create_superuser(
            username="admin@test.local",
            email="admin@test.local",
            password="Pass12345!x",
        )
        self.regular_staff = User.objects.create_user(
            username="staff@test.local",
            email="staff@test.local",
            password="Pass12345!x",
            is_staff=True,
        )
        self.regular_staff.user_permissions.add(
            Permission.objects.get(
                content_type__app_label="healthcare",
                codename="change_userprofile",
            )
        )
        self.regular_staff.user_permissions.add(
            Permission.objects.get(
                content_type__app_label="healthcare",
                codename="delete_userprofile",
            )
        )
        self.patient_user = User.objects.create_user(
            username="patient@test.local",
            email="patient@test.local",
            first_name="Pat",
            last_name="Example",
            password="Pass12345!x",
        )
        self.profile = UserProfile.objects.create(
            user=self.patient_user,
            role=UserProfile.Role.PATIENT,
        )
        self.patient = Patient.objects.create(
            user=self.patient_user,
            name="Pat Example",
            phone="555",
        )
        self.episode = TreatmentEpisode.objects.create(
            patient=self.patient,
            doctor=Doctor.objects.create(name="Existing doctor", specialty="GP"),
        )
        self.site = admin.AdminSite()
        self.profile_admin = UserProfileAdmin(UserProfile, self.site)
        self.factory = RequestFactory()

    def request_as(self, user):
        request = self.factory.get("/admin/")
        request.user = user
        return request

    def test_anonymous_user_can_load_admin_login(self):
        response = self.client.get("/admin/login/")

        self.assertEqual(response.status_code, 200)

    def test_patient_admin_uses_patient_name(self):
        self.assertEqual(str(self.patient), "Pat Example")

    def test_admin_lists_show_readable_appointment_record_and_audit_labels(self):
        appointment = Appointment.objects.create(
            patient=self.patient,
            doctor=self.episode.doctor,
            date=timezone.now(),
        )
        record = MedicalRecord.objects.create(
            patient=self.patient,
            title="Blood test",
            content="Results recorded",
        )
        audit_log = AuditLog.objects.create(
            actor=self.patient_user,
            action="profile_updated",
        )

        self.assertIn("Pat Example", str(appointment))
        self.assertIn("Existing doctor", str(appointment))
        self.assertEqual(str(record), "Blood test - Pat Example")
        self.assertTrue(str(audit_log).startswith("profile_updated at "))

    def test_user_profile_admin_displays_name_and_email(self):
        self.assertEqual(str(self.profile), "Pat Example")
        self.assertEqual(self.profile_admin.user_name(self.profile), "Pat Example")
        self.assertEqual(self.profile_admin.user_email(self.profile), "patient@test.local")

    def test_only_admin_can_change_role(self):
        self.assertTrue(
            self.profile_admin.has_change_permission(
                self.request_as(self.admin_user),
                self.profile,
            )
        )
        self.assertFalse(
            self.profile_admin.has_change_permission(
                self.request_as(self.regular_staff),
                self.profile,
            )
        )
        self.assertFalse(
            self.profile_admin.has_delete_permission(
                self.request_as(self.regular_staff),
                self.profile,
            )
        )
        self.assertIn(
            "role",
            self.profile_admin.get_readonly_fields(
                self.request_as(self.regular_staff),
                self.profile,
            ),
        )
        self.assertIn(
            "user",
            self.profile_admin.get_readonly_fields(
                self.request_as(self.admin_user),
                self.profile,
            ),
        )
        self.assertNotIn(
            (UserProfile.Role.ADMIN, "Administrator"),
            self.profile_admin.form.base_fields["role"].choices,
        )

    def test_promoted_doctor_role_cannot_be_changed_back_in_admin(self):
        self.profile.role = UserProfile.Role.DOCTOR
        self.profile.save()

        self.assertIn(
            "role",
            self.profile_admin.get_readonly_fields(
                self.request_as(self.admin_user),
                self.profile,
            ),
        )

    def test_staff_user_cannot_bypass_role_permissions_when_saving(self):
        request = self.request_as(self.regular_staff)
        self.profile.role = UserProfile.Role.DOCTOR

        with self.assertRaises(PermissionDenied):
            self.profile_admin.save_model(request, self.profile, form=None, change=True)

        self.profile.refresh_from_db()
        self.assertEqual(self.profile.role, UserProfile.Role.PATIENT)

    def test_admin_promotion_creates_doctor_and_preserves_patient_history(self):
        request = self.request_as(self.admin_user)
        self.profile.role = UserProfile.Role.DOCTOR

        self.profile_admin.save_model(request, self.profile, form=None, change=True)

        self.profile.refresh_from_db()
        self.patient.refresh_from_db()
        self.episode.refresh_from_db()
        doctor = Doctor.objects.get(user=self.patient_user)
        self.assertEqual(self.profile.role, UserProfile.Role.DOCTOR)
        self.assertEqual(doctor.name, "Pat Example")
        self.assertIsNone(self.patient.user)
        self.assertEqual(self.episode.patient_id, self.patient.pk)
