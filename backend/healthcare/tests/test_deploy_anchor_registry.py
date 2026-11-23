"""Tests for the one-shot Sepolia registry deployment command."""

import json
import tempfile
from io import StringIO
from pathlib import Path
from unittest.mock import patch

from django.core.management import CommandError, call_command
from django.test import SimpleTestCase, override_settings


class DeployAnchorRegistryTests(SimpleTestCase):
    def setUp(self):
        self.artifact = Path(tempfile.mkdtemp(prefix="medchain-artifact-")) / "AnchorRegistry.json"
        self.artifact.write_text(
            json.dumps({"abi": [], "bytecode": {"object": "0x1234"}}), encoding="utf-8"
        )

    @override_settings(
        ANCHOR_PRIVATE_KEY="0x" + "22" * 32,
        ANCHOR_ARTIFACT_PATH="/tmp/opencode/placeholder-artifact.json",
        CHAIN_RPC_URL="http://localhost:8545",
        CHAIN_ID=11155111,
    )
    def test_deploy_prints_address_and_tx(self):
        with override_settings(ANCHOR_ARTIFACT_PATH=str(self.artifact)):
            with patch("healthcare.management.commands.deploy_anchor_registry.Web3") as web3_patch:
                w3 = web3_patch.return_value
                w3.eth.chain_id = 11155111
                w3.eth.account.from_key.return_value.address = "0x" + "11" * 20
                w3.eth.get_transaction_count.return_value = 0
                w3.eth.gas_price = 10
                w3.eth.wait_for_transaction_receipt.return_value = {
                    "contractAddress": "0xdeployed"
                }
                w3.to_hex.return_value = "0xtxhash"
                output = StringIO()

                call_command("deploy_anchor_registry", stdout=output)

                self.assertIn("0xdeployed", output.getvalue())
                self.assertIn("0xtxhash", output.getvalue())

    @override_settings(
        ANCHOR_PRIVATE_KEY="",
        ANCHOR_ARTIFACT_PATH="/tmp/opencode/placeholder-artifact.json",
        CHAIN_RPC_URL="http://localhost:8545",
        CHAIN_ID=11155111,
    )
    def test_missing_key_exits_before_rpc(self):
        with patch("healthcare.management.commands.deploy_anchor_registry.Web3") as web3_patch:
            with self.assertRaises(CommandError):
                call_command("deploy_anchor_registry", stdout=StringIO())
            web3_patch.assert_not_called()
