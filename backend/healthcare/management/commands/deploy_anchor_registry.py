"""Deploy the compiled AnchorRegistry to the configured Sepolia RPC.

Run once per environment from an operator shell; the private key is read from
the environment and is never printed or stored by this command.
"""

import json
from pathlib import Path

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from web3 import Web3


class Command(BaseCommand):
    help = "Deploy the compiled AnchorRegistry artifact to Sepolia."

    def handle(self, *args, **opts):
        key = settings.ANCHOR_PRIVATE_KEY
        if not key:
            raise CommandError("ANCHOR_PRIVATE_KEY is required to deploy the registry")

        artifact_path = settings.ANCHOR_ARTIFACT_PATH
        if not artifact_path or not Path(artifact_path).is_file():
            raise CommandError("ANCHOR_ARTIFACT_PATH must point to the compiled artifact")

        if not settings.CHAIN_RPC_URL:
            raise CommandError("CHAIN_RPC_URL is required to deploy the registry")

        artifact = json.loads(Path(artifact_path).read_text(encoding="utf-8"))
        bytecode = artifact.get("bytecode", {}).get("object") or artifact.get("bytecode")
        if not bytecode:
            raise CommandError("compiled artifact has no bytecode")

        w3 = Web3(Web3.HTTPProvider(settings.CHAIN_RPC_URL, request_kwargs={"timeout": 15}))
        if w3.eth.chain_id != settings.CHAIN_ID:
            raise CommandError(
                f"RPC chain id {w3.eth.chain_id} does not match configured {settings.CHAIN_ID}"
            )

        account = w3.eth.account.from_key(key)
        contract = w3.eth.contract(abi=artifact.get("abi", []), bytecode=bytecode)
        transaction = contract.constructor().build_transaction({
            "from": account.address,
            "chainId": settings.CHAIN_ID,
            "nonce": w3.eth.get_transaction_count(account.address),
            "gasPrice": w3.eth.gas_price,
        })
        signed = account.sign_transaction(transaction)
        raw = getattr(signed, "raw_transaction", None) or signed.rawTransaction
        tx_hash = w3.eth.send_raw_transaction(raw)
        receipt = w3.eth.wait_for_transaction_receipt(tx_hash, timeout=120)

        self.stdout.write(
            self.style.SUCCESS(
                f"Deployed AnchorRegistry at {receipt['contractAddress']} "
                f"in tx {w3.to_hex(tx_hash)}"
            )
        )
