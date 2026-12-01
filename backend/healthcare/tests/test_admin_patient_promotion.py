from unittest.mock import Mock

from django.contrib import messages
from django.contrib.admin.sites import AdminSite
from django.contrib.auth import get_user_model
from django.test import RequestFactory, TestCase

from ..admin import PatientAdmin
from ..models import Doctor, Patient, UserProfile


class PatientPromotionAdminTests(TestCase):
    def setUp(self):
        user_model = get_user_model()
        self.user = user_model.objects.create_user(
            **{user_model.USERNAME_FIELD: "patient@test.local"},
            password="Pass12345!x",
        )
        self.profile = UserProfile.objects.create(
            user=self.user,
            role=UserProfile.Role.PATIENT,
        )
        self.patient = Patient.objects.create(user=self.user, name="Ali")
        self.patient_admin = PatientAdmin(Patient, AdminSite())
        self.patient_admin.message_user = Mock()

    def test_promotes_patient_with_requested_specialty(self):
        request = RequestFactory().post("/", {"specialty": "Cardiology"})

        self.patient_admin.promote_patients_to_doctors(
            request,
            Patient.objects.filter(pk=self.patient.pk),
        )

        self.profile.refresh_from_db()
        doctor = Doctor.objects.get(user=self.user)
        self.assertEqual(self.profile.role, UserProfile.Role.DOCTOR)
        self.assertEqual(doctor.name, "Ali")
        self.assertEqual(doctor.specialty, "Cardiology")

    def test_missing_specialty_does_not_promote_patient(self):
        request = RequestFactory().post("/", {})

        self.patient_admin.promote_patients_to_doctors(
            request,
            Patient.objects.filter(pk=self.patient.pk),
        )

        self.profile.refresh_from_db()
        self.assertEqual(self.profile.role, UserProfile.Role.PATIENT)
        self.assertFalse(Doctor.objects.filter(user=self.user).exists())
        self.patient_admin.message_user.assert_called_once_with(
            request,
            "Enter a specialty before promoting patients to doctors.",
            level=messages.ERROR,
        )
