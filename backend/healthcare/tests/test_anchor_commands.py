"""Tests for method-aware anchor recovery and inspection commands."""

from io import StringIO
from unittest.mock import patch

from django.core.management import call_command
from django.test import TestCase, override_settings

from ..blockchain import anchoring
from ..models import Anchor, Block, Doctor, Patient, TreatmentEpisode, TreatmentEvent
from .test_chain import KEY, make_user

ADDRESS = "0x" + "11" * 20


@override_settings(
    MEDCHAIN_MASTER_KEY=KEY,
    BLOCKCHAIN_DIFFICULTY=1,
    ANCHOR_CONTRACT_ADDRESS=ADDRESS,
)
class AnchorCommandTests(TestCase):
    def setUp(self):
        patient = make_user("pat-cmd", "patient")
        doctor = make_user("doc-cmd", "doctor")
        episode = TreatmentEpisode.objects.create(
            patient=Patient.objects.create(user=patient, name="P", phone="1"),
            doctor=Doctor.objects.create(user=doctor, name="D", specialty="GP"),
            status="active",
        )
        self.episode = episode
        event = TreatmentEvent.objects.create(
            treatment_episode=episode, author=patient, event_type="note",
            title="t", description="d",
        )
        self.head = Block.objects.filter(treatment_episode=episode, chain="user").order_by("-index").first()
        self.anchor = Anchor.objects.create(
            treatment_episode=episode, chain="user",
            block_index=self.head.index, block_hash=self.head.block_hash,
            tx_hash="0x" + "a" * 64, eth_block=1, method="contract",
        )

    def test_recover_contract_row_uses_is_anchored(self):
        with patch("healthcare.blockchain.anchoring._w3") as w3_patch:
            contract = w3_patch.return_value.eth.contract.return_value
            contract.functions.isAnchored.return_value.call.return_value = True

            call_command("recover_anchors", stdout=StringIO())

            self.assertTrue(Anchor.objects.filter(pk=self.anchor.pk).exists())

    def test_recover_keeps_stale_contract_row_and_marks_it_inactive(self):
        with patch("healthcare.blockchain.anchoring._w3") as w3_patch:
            contract = w3_patch.return_value.eth.contract.return_value
            contract.functions.isAnchored.return_value.call.return_value = False

            call_command("recover_anchors", stdout=StringIO())

            self.anchor.refresh_from_db()
            self.assertFalse(self.anchor.active)

    def test_inactive_anchor_is_not_verified(self):
        Anchor.objects.filter(pk=self.anchor.pk).update(active=False)
        with patch("healthcare.blockchain.anchoring._w3"):
            self.assertEqual(anchoring.verify_anchors(self.episode), [])

    def test_signal_skips_synchronous_anchor_in_contract_mode(self):
        with patch("healthcare.signals.chain.append_event") as append_patch:
            with patch("healthcare.signals.transaction.on_commit") as on_commit_patch:
                with patch("healthcare.signals._anchor") as anchor_patch:
                    from ..signals import record_event_on_chain

                    record_event_on_chain(
                        sender=TreatmentEvent, instance=self.anchor, created=True, raw=False
                    )

                    append_patch.assert_called_once()
                    on_commit_patch.assert_not_called()
                    anchor_patch.assert_not_called()

    @override_settings(ANCHOR_CONTRACT_ADDRESS="")
    def test_signal_still_anchors_synchronously_in_legacy_mode(self):
        with patch("healthcare.signals.chain.append_event"):
            with patch("healthcare.signals.transaction.on_commit") as on_commit_patch:
                from ..signals import record_event_on_chain

                record_event_on_chain(
                    sender=TreatmentEvent, instance=self.anchor, created=True, raw=False
                )

                on_commit_patch.assert_called_once()

    def test_inspect_reports_contract_anchor(self):
        output = StringIO()
        with patch("healthcare.blockchain.anchoring._w3") as w3_patch:
            contract = w3_patch.return_value.eth.contract.return_value
            contract.functions.isAnchored.return_value.call.return_value = True

            call_command("inspect_chain", stdout=output)

            value = output.getvalue()
            self.assertIn("ANCHOR", value)
            self.assertIn(ADDRESS, value)
            self.assertNotIn("input=0x", value)
