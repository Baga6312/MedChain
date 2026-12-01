from django.contrib.auth import get_user_model
from rest_framework.test import APIRequestFactory, APITestCase, force_authenticate

from ..models import Doctor, Patient, TreatmentEpisode, UserProfile
from ..views import TreatmentEpisodeViewSet


class TreatmentEpisodeRequestTests(APITestCase):
    def setUp(self):
        user_model = get_user_model()
        self.patient_user = user_model.objects.create_user(
            **{user_model.USERNAME_FIELD: "patient@test.local"},
            password="Pass12345!x",
        )
        UserProfile.objects.create(user=self.patient_user, role=UserProfile.Role.PATIENT)
        self.patient = Patient.objects.create(user=self.patient_user, name="Patient")
        self.doctor = Doctor.objects.create(name="Doctor", specialty="Cardiology")
        self.create_view = TreatmentEpisodeViewSet.as_view({"post": "create"})

    def request_treatment(self):
        request = APIRequestFactory().post(
            "/api/treatment-episodes/",
            {"doctor": self.doctor.pk, "reason": "Consultation"},
            format="json",
        )
        force_authenticate(request, user=self.patient_user)
        return self.create_view(request)

    def test_existing_requested_or_active_treatment_returns_conflict(self):
        for open_status in (TreatmentEpisode.Status.REQUESTED, TreatmentEpisode.Status.ACTIVE):
            with self.subTest(status=open_status):
                TreatmentEpisode.objects.filter(patient=self.patient).delete()
                TreatmentEpisode.objects.create(
                    patient=self.patient,
                    doctor=self.doctor,
                    status=open_status,
                )

                response = self.request_treatment()

                self.assertEqual(response.status_code, 409)
                self.assertEqual(
                    response.data["detail"],
                    "Une demande ou un traitement est déjà ouvert avec ce médecin.",
                )
                self.assertEqual(
                    TreatmentEpisode.objects.filter(
                        patient=self.patient,
                        doctor=self.doctor,
                        status__in=(TreatmentEpisode.Status.REQUESTED, TreatmentEpisode.Status.ACTIVE),
                    ).count(),
                    1,
                )

    def test_completed_treatment_does_not_block_a_new_request(self):
        TreatmentEpisode.objects.create(
            patient=self.patient,
            doctor=self.doctor,
            status=TreatmentEpisode.Status.COMPLETED,
        )

        response = self.request_treatment()

        self.assertEqual(response.status_code, 201)
        self.assertEqual(
            TreatmentEpisode.objects.filter(patient=self.patient, doctor=self.doctor).count(),
            2,
        )
