import hashlib

from django.conf import settings
from django.core.exceptions import ImproperlyConfigured
from web3 import Web3
from web3.exceptions import TransactionNotFound

from ..models import Anchor, Block

PREFIX = b"MC1"

# Subset of AnchorRegistry's ABI used by the backend. Keeping it inline avoids
# a build-artifact dependency at request time; the artifact is needed only for
# deployment.
MINIMAL_ABI = [
    {"inputs": [], "stateMutability": "nonpayable", "type": "constructor"},
    {
        "inputs": [
            {"name": "chainHash", "type": "bytes32"},
            {"name": "blockHash", "type": "bytes32"},
        ],
        "name": "anchor",
        "outputs": [],
        "stateMutability": "nonpayable",
        "type": "function",
    },
    {
        "inputs": [
            {"name": "chainHash", "type": "bytes32"},
            {"name": "blockHash", "type": "bytes32"},
        ],
        "name": "isAnchored",
        "outputs": [{"name": "", "type": "bool"}],
        "stateMutability": "view",
        "type": "function",
    },
]


def _w3():
    return Web3(Web3.HTTPProvider(settings.CHAIN_RPC_URL, request_kwargs={"timeout": 15}))


def _chain_hash(chain_id):
    """The first 32 bytes of the legacy payload; reused as the contract key."""
    return hashlib.sha256(chain_id.encode()).digest()


def _block_hash_bytes(block_hash):
    """Convert the stored hex block hash into the bytes32 contract argument."""
    return bytes.fromhex(block_hash)


def _is_contract_mode():
    """A configured address selects the Solidity path; empty keeps legacy behavior."""
    return bool(settings.ANCHOR_CONTRACT_ADDRESS)


def _contract(w3):
    """Bind the registry after validating the address before any RPC call."""
    address = settings.ANCHOR_CONTRACT_ADDRESS
    if not Web3.is_address(address):
        raise ImproperlyConfigured("ANCHOR_CONTRACT_ADDRESS is not a valid Ethereum address")
    return w3.eth.contract(address=Web3.to_checksum_address(address), abi=MINIMAL_ABI)


def anchor_data(chain_id, block_hash):
    return PREFIX + _chain_hash(chain_id) + _block_hash_bytes(block_hash)


def _validate_contract_config():
    """Fail before any RPC call when contract mode is only partly configured."""
    if not settings.ANCHOR_PRIVATE_KEY:
        raise ImproperlyConfigured(
            "ANCHOR_PRIVATE_KEY is required when ANCHOR_CONTRACT_ADDRESS is set"
        )
    if not settings.CHAIN_RPC_URL:
        raise ImproperlyConfigured(
            "CHAIN_RPC_URL is required when ANCHOR_CONTRACT_ADDRESS is set"
        )
    if not Web3.is_address(settings.ANCHOR_CONTRACT_ADDRESS):
        raise ImproperlyConfigured("ANCHOR_CONTRACT_ADDRESS is not a valid Ethereum address")


def anchor_head(episode, chain):
    head = Block.objects.filter(treatment_episode=episode, chain=chain).order_by("-index").first()
    if head is None or head.index == 0:
        return None  # nothing beyond genesis
    contract_mode = _is_contract_mode()
    # A stale row from the previous chain must not block a new anchor on this chain.
    if Anchor.objects.filter(
        treatment_episode=episode, chain=chain, block_hash=head.block_hash,
        method="contract" if contract_mode else "legacy",
    ).exists():
        return None  # already anchored for the current method


    if contract_mode:
        _validate_contract_config()

    w3 = _w3()
    acct = w3.eth.account.from_key(settings.ANCHOR_PRIVATE_KEY)
    if contract_mode:
        contract = _contract(w3)
        call = contract.functions.anchor(
            _chain_hash(head.chain_id), _block_hash_bytes(head.block_hash)
        )
        # build_transaction fills to/data and estimates gas for the contract call.
        tx = call.build_transaction({
            "from": acct.address,
            "chainId": settings.CHAIN_ID,
            "nonce": w3.eth.get_transaction_count(acct.address),
            "gasPrice": w3.eth.gas_price,
        })
        method = "contract"
    else:
        tx = {
            "from": acct.address,
            "to": acct.address,
            "value": 0,
            "data": anchor_data(head.chain_id, head.block_hash),
            "nonce": w3.eth.get_transaction_count(acct.address),
            "gasPrice": w3.eth.gas_price,
            "chainId": w3.eth.chain_id,
        }
        tx["gas"] = w3.eth.estimate_gas(tx)
        method = "legacy"
    signed = acct.sign_transaction(tx)
    raw = getattr(signed, "raw_transaction", None) or signed.rawTransaction
    tx_hash = w3.eth.send_raw_transaction(raw)
    receipt = w3.eth.wait_for_transaction_receipt(tx_hash, timeout=30)
    return Anchor.objects.create(
        treatment_episode=episode, chain=chain, block_index=head.index,
        block_hash=head.block_hash, tx_hash=w3.to_hex(tx_hash), eth_block=receipt["blockNumber"],
        method=method,
    )


def verify_anchors(episode):
    errors = []
    w3 = None
    contract = None
    for a in Anchor.objects.filter(treatment_episode=episode, active=True):
        blk = Block.objects.filter(treatment_episode=episode, chain=a.chain, index=a.block_index).first()
        if blk is None or blk.block_hash != a.block_hash:
            errors.append(f"{a.chain}: block {a.block_index} differs from what was anchored")
            continue

        if a.method == "contract":
            # Bind lazily so episodes with only legacy rows need no contract config.
            if contract is None:
                if not Web3.is_address(settings.ANCHOR_CONTRACT_ADDRESS):
                    raise ImproperlyConfigured("ANCHOR_CONTRACT_ADDRESS is not a valid Ethereum address")
                w3 = _w3()
                contract = _contract(w3)
            present = contract.functions.isAnchored(
                _chain_hash(blk.chain_id), _block_hash_bytes(blk.block_hash)
            ).call()
            if not present:
                errors.append(
                    f"{a.chain}: commitment for block {a.block_index} not found on-chain"
                )
            continue

        if w3 is None:
            w3 = _w3()
        try:
            onchain = bytes(w3.eth.get_transaction(a.tx_hash)["input"])
        except TransactionNotFound:
            errors.append(f"{a.chain}: anchor tx {a.tx_hash[:12]} not found on the blockchain")
            continue
        if onchain != anchor_data(blk.chain_id, blk.block_hash):
            errors.append(f"{a.chain}: on-chain data does not match block {a.block_index}")
    return errors