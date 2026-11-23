import hashlib
from pathlib import Path
from unittest.mock import patch

from django.core.exceptions import ImproperlyConfigured
from django.test import TestCase, override_settings

from ..blockchain import anchoring
from ..models import Anchor, Block, Doctor, Patient, TreatmentEpisode, TreatmentEvent
from .test_chain import KEY, make_user


@override_settings(MEDCHAIN_MASTER_KEY=KEY, BLOCKCHAIN_DIFFICULTY=1)
class AnchorTests(TestCase):
    def setUp(self):
        pat, doc = make_user("pat", "patient"), make_user("doc", "doctor")
        d = Doctor.objects.create(user=doc, name="D", specialty="GP")
        p = Patient.objects.create(user=pat, name="P", phone="1")
        self.ep = TreatmentEpisode.objects.create(patient=p, doctor=d, status="active")
        TreatmentEvent.objects.create(
            treatment_episode=self.ep, author=pat, event_type="note", title="t", description="d"
        )
        self.head = Block.objects.filter(treatment_episode=self.ep, chain="user").order_by("-index").first()
        Anchor.objects.create(
            treatment_episode=self.ep, chain="user", block_index=self.head.index,
            block_hash=self.head.block_hash, tx_hash="0x" + "a" * 64, eth_block=1,
        )

    def good(self):
        return anchoring.anchor_data(self.head.chain_id, self.head.block_hash)

    def verify(self, onchain):
        with patch("healthcare.blockchain.anchoring._w3") as w3:
            w3.return_value.eth.get_transaction.return_value = {"input": onchain}
            return anchoring.verify_anchors(self.ep)

    def test_anchor_defaults_to_legacy_method(self):
        """Existing rows must stay on the legacy verification path after the field is added."""
        anchor = Anchor.objects.get(treatment_episode=self.ep)
        self.assertEqual(anchor.method, "legacy")
        migration = (
            Path(__file__).resolve().parents[1]
            / "migrations/0015_anchor_method.py"
        )
        self.assertTrue(migration.exists(), f"missing {migration}")

    def test_chain_hash_uses_sha256(self):
        self.assertEqual(anchoring._chain_hash("x:y"), hashlib.sha256(b"x:y").digest())

    def test_block_hash_bytes_decodes_hex(self):
        self.assertEqual(anchoring._block_hash_bytes("ab" * 32), b"\xab" * 32)

    def test_data_format(self):
        self.assertEqual(len(self.good()), 67)
        self.assertTrue(self.good().startswith(b"MC1"))

    def test_ok(self):
        self.assertEqual(self.verify(self.good()), [])

    def test_contract_mode_calls_anchor_with_hashes(self):
        """Contract mode must pass the derived bytes32 pair and mark the row."""
        Anchor.objects.all().delete()
        with override_settings(
            ANCHOR_CONTRACT_ADDRESS="0x" + "11" * 20,
            ANCHOR_PRIVATE_KEY="0x" + "22" * 32,
            CHAIN_ID=11155111,
        ):
            with patch("healthcare.blockchain.anchoring._w3") as w3_patch:
                w3 = w3_patch.return_value
                w3.eth.account.from_key.return_value.address = "0x" + "11" * 20
                w3.eth.get_transaction_count.return_value = 1
                w3.eth.gas_price = 10
                w3.eth.send_raw_transaction.return_value = "0xtx"
                w3.to_hex.return_value = "0x" + "a" * 64
                w3.eth.wait_for_transaction_receipt.return_value = {"blockNumber": 42}
                contract = w3.eth.contract.return_value

                result = anchoring.anchor_head(self.ep, "user")

                self.assertIsNotNone(result)
                self.assertEqual(result.method, "contract")
                contract.functions.anchor.assert_called_once_with(
                    anchoring._chain_hash(self.head.chain_id),
                    anchoring._block_hash_bytes(self.head.block_hash),
                )

    def test_legacy_row_still_verifies_when_contract_configured(self):
        """Configuring a contract must not break verification of pre-existing rows."""
        with override_settings(ANCHOR_CONTRACT_ADDRESS="0x" + "11" * 20):
            with patch("healthcare.blockchain.anchoring._w3") as w3_patch:
                w3_patch.return_value.eth.get_transaction.return_value = {"input": self.good()}
                self.assertEqual(anchoring.verify_anchors(self.ep), [])
                w3_patch.return_value.eth.contract.assert_not_called()

    def test_malformed_contract_address_fails_before_rpc(self):
        Anchor.objects.all().delete()
        with override_settings(
            ANCHOR_CONTRACT_ADDRESS="not-an-address",
            ANCHOR_PRIVATE_KEY="0x" + "22" * 32,
        ):
            with patch("healthcare.blockchain.anchoring._w3") as w3_patch:
                with self.assertRaises(ImproperlyConfigured):
                    anchoring.anchor_head(self.ep, "user")
                w3_patch.assert_not_called()

    def test_missing_private_key_fails_before_rpc(self):
        Anchor.objects.all().delete()
        with override_settings(
            ANCHOR_CONTRACT_ADDRESS="0x" + "11" * 20,
            ANCHOR_PRIVATE_KEY="",
        ):
            with patch("healthcare.blockchain.anchoring._w3") as w3_patch:
                with self.assertRaises(ImproperlyConfigured):
                    anchoring.anchor_head(self.ep, "user")
                w3_patch.assert_not_called()

    def test_contract_commitment_verifies_when_present(self):
        Anchor.objects.filter(treatment_episode=self.ep).update(method="contract")
        with override_settings(ANCHOR_CONTRACT_ADDRESS="0x" + "11" * 20):
            with patch("healthcare.blockchain.anchoring._w3") as w3_patch:
                contract = w3_patch.return_value.eth.contract.return_value
                contract.functions.isAnchored.return_value.call.return_value = True
                self.assertEqual(anchoring.verify_anchors(self.ep), [])
                contract.functions.isAnchored.assert_called_once_with(
                    anchoring._chain_hash(self.head.chain_id),
                    anchoring._block_hash_bytes(self.head.block_hash),
                )

    def test_mismatched_contract_commitment_detected(self):
        Anchor.objects.filter(treatment_episode=self.ep).update(method="contract")
        with override_settings(ANCHOR_CONTRACT_ADDRESS="0x" + "11" * 20):
            with patch("healthcare.blockchain.anchoring._w3") as w3_patch:
                contract = w3_patch.return_value.eth.contract.return_value
                contract.functions.isAnchored.return_value.call.return_value = False
                self.assertTrue(anchoring.verify_anchors(self.ep))

    def test_onchain_data_differs(self):
        self.assertTrue(self.verify(b"x" + self.good()[1:]))

    def test_rewritten_block_detected(self):
        Block.objects.filter(pk=self.head.pk).update(block_hash="e" * 64)
        self.assertTrue(self.verify(self.good()))
