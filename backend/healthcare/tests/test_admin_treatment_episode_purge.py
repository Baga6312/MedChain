from unittest.mock import Mock

from django.contrib.admin.sites import AdminSite
from django.contrib.auth import get_user_model
from django.test import RequestFactory, TestCase, override_settings

from ..admin import TreatmentEpisodeAdmin
from ..models import (
    Anchor,
    Block,
    Doctor,
    EpisodeKey,
    Patient,
    TreatmentEpisode,
    TreatmentEvent,
    TreatmentPhase,
)


class TreatmentEpisodePurgeAdminTests(TestCase):
    def setUp(self):
        user_model = get_user_model()
        self.admin_user = user_model.objects.create_superuser(
            **{user_model.USERNAME_FIELD: "admin@test.local"},
            password="Pass12345!x",
        )
        patient = Patient.objects.create(name="Demo patient")
        doctor = Doctor.objects.create(name="Demo doctor", specialty="Demo")
        self.episode = TreatmentEpisode.objects.create(patient=patient, doctor=doctor)
        phase = TreatmentPhase.objects.create(
            treatment_episode=self.episode,
            sequence_number=1,
            name="Demo phase",
        )
        event = TreatmentEvent(
            treatment_episode=self.episode,
            treatment_phase=phase,
            author=self.admin_user,
            event_type=TreatmentEvent.EventType.NOTE,
            title="Demo note",
            description="Test data",
        )
        TreatmentEvent.objects.bulk_create([event])
        self.event = TreatmentEvent.objects.get(event_id=event.event_id)
        self.block = Block.objects.create(
            treatment_episode=self.episode,
            event=self.event,
            chain=Block.Chain.DOCTOR,
            index=1,
            prev_hash="a" * 64,
            merkle_root="b" * 64,
            timestamp=1,
            block_hash="c" * 64,
            tx_hash="d" * 64,
        )
        EpisodeKey.objects.create(
            treatment_episode=self.episode,
            wrapped_dek=b"demo",
            kek_id="demo",
        )
        self.anchor = Anchor.objects.create(
            treatment_episode=self.episode,
            chain=Block.Chain.DOCTOR,
            block_index=1,
            block_hash=self.block.block_hash,
            tx_hash="d" * 64,
            eth_block=1,
        )
        self.model_admin = TreatmentEpisodeAdmin(TreatmentEpisode, AdminSite())
        self.model_admin.message_user = Mock()

    def make_request(self, data):
        request = RequestFactory().post("/admin/healthcare/treatmenteepisode/", data)
        request.user = self.admin_user
        return request

    @override_settings(DEBUG=True)
    def test_requires_confirmation_then_purges_local_ledger_dependencies(self):
        selected = {"action": "purge_demo_treatment_episodes", "_selected_action": str(self.episode.pk)}
        confirmation = self.model_admin.purge_demo_treatment_episodes(
            self.make_request(selected),
            TreatmentEpisode.objects.filter(pk=self.episode.pk),
        )

        self.assertEqual(
            confirmation.template_name,
            "admin/healthcare/treatmenteepisode/purge_confirmation.html",
        )
        confirmation.render()
        self.assertIn("cannot be erased", confirmation.content.decode())
        self.assertTrue(TreatmentEpisode.objects.filter(pk=self.episode.pk).exists())

        self.model_admin.purge_demo_treatment_episodes(
            self.make_request({**selected, "confirm_purge": "yes"}),
            TreatmentEpisode.objects.filter(pk=self.episode.pk),
        )

        self.assertFalse(TreatmentEpisode.objects.filter(pk=self.episode.pk).exists())
        self.assertFalse(TreatmentEvent.objects.filter(event_id=self.event.event_id).exists())
        self.assertFalse(Block.objects.filter(pk=self.block.pk).exists())
        self.assertFalse(Anchor.objects.filter(pk=self.anchor.pk).exists())
        self.assertFalse(EpisodeKey.objects.filter(treatment_episode_id=self.episode.pk).exists())

    @override_settings(DEBUG=False)
    def test_purge_is_hidden_and_rejected_when_debug_is_disabled(self):
        request = self.make_request({"_selected_action": str(self.episode.pk)})

        self.assertNotIn("purge_demo_treatment_episodes", self.model_admin.get_actions(request))
        self.model_admin.purge_demo_treatment_episodes(
            request,
            TreatmentEpisode.objects.filter(pk=self.episode.pk),
        )

        self.assertTrue(TreatmentEpisode.objects.filter(pk=self.episode.pk).exists())
