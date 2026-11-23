from django.core.management.base import BaseCommand
from web3.exceptions import TransactionNotFound

from healthcare.blockchain import anchoring
from healthcare.models import Anchor, Block, TreatmentEpisode


class Command(BaseCommand):
    help = "Report stale anchors, recreate missing heads; --prune permanently deletes stale rows."

    def add_arguments(self, parser):
        # Deletion is opt-in: stale rows are audit evidence and are only deactivated by default.
        parser.add_argument(
            "--prune", action="store_true",
            help="Delete stale anchors instead of marking them inactive.",
        )

    def handle(self, *args, **opts):
        web3 = anchoring._w3()
        removed = 0
        stale = 0
        contract = None

        for anchor in Anchor.objects.select_related("treatment_episode").filter(active=True):
            block = Block.objects.filter(
                treatment_episode=anchor.treatment_episode,
                chain=anchor.chain,
                index=anchor.block_index,
            ).first()
            invalid = block is None or block.block_hash != anchor.block_hash
            if not invalid:
                if anchor.method == "contract":
                    # Contract rows are verified against registry state, not calldata.
                    if contract is None:
                        contract = anchoring._contract(web3)
                    invalid = not contract.functions.isAnchored(
                        anchoring._chain_hash(block.chain_id),
                        anchoring._block_hash_bytes(block.block_hash),
                    ).call()
                else:
                    try:
                        transaction = web3.eth.get_transaction(anchor.tx_hash)
                        invalid = bytes(transaction["input"]) != anchoring.anchor_data(
                            block.chain_id,
                            block.block_hash,
                        )
                    except TransactionNotFound:
                        # Anvil transactions do not exist on Sepolia; keep the evidence.
                        invalid = True

            if invalid:
                if opts["prune"]:
                    anchor.delete()
                    removed += 1
                    action = "removed"
                else:
                    anchor.active = False
                    anchor.save(update_fields=["active"])
                    stale += 1
                    action = "deactivated"
                self.stdout.write(
                    f"{action.capitalize()} stale anchor episode {anchor.treatment_episode_id} "
                    f"{anchor.chain} #{anchor.block_index}."
                )

        created = 0
        for episode in TreatmentEpisode.objects.all():
            for chain_name in Block.Chain.values:
                anchor = anchoring.anchor_head(episode, chain_name)
                if anchor:
                    self.stdout.write(
                        f"Anchored episode {episode.id} {chain_name} "
                        f"#{anchor.block_index} -> {anchor.tx_hash[:14]}."
                    )
                    created += 1

        self.stdout.write(
            self.style.SUCCESS(
                f"Anchor recovery complete: {removed} removed, "
                f"{stale} deactivated, {created} created."
            )
        )
