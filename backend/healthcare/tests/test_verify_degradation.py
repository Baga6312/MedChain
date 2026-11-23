"""Contract misconfiguration must degrade the integrity view, not return 500."""

from unittest.mock import patch

from django.core.exceptions import ImproperlyConfigured
from django.test import TestCase

from ..models import Doctor, Patient, TreatmentEpisode
from ..views import _integrity_data
from .test_chain import make_user


class IntegrityDegradationTests(TestCase):
    def setUp(self):
        patient = make_user("pat-degrade", "patient")
        doctor = make_user("doc-degrade", "doctor")
        self.episode = TreatmentEpisode.objects.create(
            patient=Patient.objects.create(user=patient, name="P", phone="1"),
            doctor=Doctor.objects.create(user=doctor, name="D", specialty="GP"),
            status="active",
        )

    @patch("healthcare.views.anchoring.verify_anchors")
    def test_misconfigured_contract_degrades_to_unavailable(self, verify_patch):
        verify_patch.side_effect = ImproperlyConfigured("ANCHOR_CONTRACT_ADDRESS is invalid")

        data = _integrity_data(self.episode)

        self.assertEqual(data["status"], "unavailable")
        self.assertTrue(any("verification unavailable" in error for error in data["errors"]))
