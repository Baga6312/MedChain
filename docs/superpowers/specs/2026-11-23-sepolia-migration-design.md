# Anvil to Sepolia migration with a Solidity anchor registry

Date: 2026-11-23
Status: approved for spec (v2)

## 1. Context and problem

MedChain currently runs a local Anvil dev chain in `K8S/chain.yaml` and in
`docker-compose.yml`. The application does not use a smart contract today.
`backend/healthcare/blockchain/anchoring.py` writes a 67-byte calldata blob
(`MC1` + `sha256(chain_id)` + 32-byte block hash) into a self-addressed
transaction (`to == from`) and reads it back through `eth_getTransaction`.
Anvil is already an EVM chain speaking Ethereum JSON-RPC; the migration is
therefore a change of network target plus the introduction of a real Solidity
registry contract, not a rewrite of the local hash-chain in `chain.py` and
`ledger.py`.

The user requires Sepolia testnet (chain id 11155111), a Solidity anchor
contract, removal of `chain.yaml`, updated Kubernetes manifests, and a
migration guide. Cluster bootstrap is out of scope (manifests and guide only).

Two constraints are hard:

1. `K8S/medchain-config.yaml` currently contains
   `ANCHOR_PRIVATE_KEY=0xac09...f80`, the public Hardhat/Anvil account 0 key,
   in a ConfigMap. On any real network that account is drained immediately. It
   must be removed from all manifests and defaults.
2. Credentials pasted into the chat (Google OAuth client secret, Django secret
   key, database password, `MEDCHAIN_MASTER_KEY`) are exposed and must be
   rotated by the operator. None of them are written to files by this work.

## 2. Goals and non-goals

Goals:

- Anchor MedChain block heads to Sepolia through a deployed Solidity contract.
- Keep the legacy raw-transaction path for backward compatibility with
  existing `Anchor` rows and for ad-hoc local Anvil runs started manually.
- Remove all local-chain deployment artifacts and defaults.
- Store chain credentials in a Kubernetes Secret template with empty values,
  never in a ConfigMap, compose default, or source file.
- Provide a migration guide with compile, deploy, configure, apply, verify,
  and rollback steps.

Non-goals:

- No migration of the Python hash-chain or encryption scheme.
- No Solidity contract for patient records, access control, or audit logs.
- No mainnet deployment and no purchase or funding of assets.
- No kubeadm bootstrap scripts or cluster creation.
- No new Python dependency.

## 3. Architecture

### 3.1 Contract: `contracts/AnchorRegistry.sol`

Pattern: append-only Registry (data-integrity anchor). Solidity `^0.8.24`,
compiled with pinned `solc 0.8.24`.

- `mapping(bytes32 => uint256) public anchorBlock` stores the Ethereum block
  number keyed by `keccak256(abi.encode(chainHash, blockHash))`.
- `event Anchored(bytes32 indexed chainHash, bytes32 indexed blockHash,
  address indexed sender, uint256 ethBlock)`.
- `anchor(bytes32 chainHash, bytes32 blockHash)` reverts on a duplicate key,
  writes the block number, emits the event.
- `isAnchored(bytes32 chainHash, bytes32 blockHash) external view returns
  (bool)`.
- No owner, no withdrawal, no upgrade path, no funds held. Permissionless by
  design because the contract only records commitments and duplicate keys are
  rejected.

### 3.2 Inputs derived in Python

`anchor_data()` stays byte-for-byte compatible for the legacy path:
`b"MC1" + hashlib.sha256(chain_id.encode()).digest() +
bytes.fromhex(block_hash)`.

For the contract path:

- `chain_hash = hashlib.sha256(chain_id.encode()).digest()` (32 bytes)
- `block_hash_bytes = bytes.fromhex(head.block_hash)` (32 bytes)

These two values are passed as the two `bytes32` arguments. No Solidity-side
reconstruction of the `MC1` prefix is needed.

### 3.3 Backend: `backend/healthcare/blockchain/anchoring.py`

- `_w3()` unchanged: `Web3(Web3.HTTPProvider(settings.CHAIN_RPC_URL,
  request_kwargs={"timeout": 15}))`.
- Add `_contract(w3)` returning a web3 contract object built from a minimal
  inline ABI and `settings.ANCHOR_CONTRACT_ADDRESS`, after validating the
  address with `Web3.is_address`.
- Add `_is_contract_mode()` returning `bool(settings.ANCHOR_CONTRACT_ADDRESS)`.
- `anchor_head()` branches:
  - Contract mode: validate private key and RPC presence, call
    `contract.functions.anchor(chain_hash, block_hash_bytes)`, sign with
    `ANCHOR_PRIVATE_KEY`, use `chainId`, `nonce`, and `gasPrice` derived from
    `w3` (Sepolia accepts legacy-typed transactions), estimate gas, send, wait
    for receipt, create `Anchor` with `method="contract"`.
  - Legacy mode: current self-addressed raw transaction, `method="legacy"`.
- `verify_anchors()` branches on `anchor.method`: contract mode calls
  `isAnchored(chain_hash, block_hash_bytes)`; legacy mode reads `tx.input`.
  A missing or mismatched commitment produces the same style of error string
  as today.
- No secret is logged. Log/debug output may include the contract address, tx
  hash, and the contract mapping-key hash, never the private key or RPC URL.

### 3.4 Data model and migration

- `Anchor.method`: `CharField(max_length=16, choices=[("legacy", "legacy"),
  ("contract", "contract")], default="legacy")`.
- New migration `backend/healthcare/migrations/0015_anchor_method.py` adds the
  field with the default so existing rows remain verifiable through the legacy
  path.

### 3.5 Commands

- New `backend/healthcare/management/commands/deploy_anchor_registry.py`:
  reads compiled bytecode from `ANCHOR_ARTIFACT_PATH` (JSON artifact emitted by
  the compiler), deploys with web3.py using `ANCHOR_PRIVATE_KEY` and
  `CHAIN_RPC_URL`, waits for the receipt, prints the address and tx hash. It
  fails fast with a clear message on missing key, RPC, artifact, or wrong
  chain id. It never prints the key.
- `recover_anchors.py` and `inspect_chain.py` become method-aware: legacy
  anchors are checked against `tx.input`; contract anchors against
  `isAnchored()`.

### 3.6 Configuration

`backend/config/settings.py` additions:

- `CHAIN_ID = int(os.environ.get("CHAIN_ID", "11155111"))`
- `ANCHOR_CONTRACT_ADDRESS = os.environ.get("ANCHOR_CONTRACT_ADDRESS", "")`
- `ANCHOR_ARTIFACT_PATH = os.environ.get("ANCHOR_ARTIFACT_PATH", "")`

Existing `CHAIN_RPC_URL` and `ANCHOR_PRIVATE_KEY` variables keep their names.

`K8S/medchain-config.yaml`:

- Remove `ANCHOR_PRIVATE_KEY`.
- Remove `CHAIN_RPC_URL` (it may embed an API key; it moves to the Secret).
- Add `CHAIN_ID: "11155111"` and `ANCHOR_CONTRACT_ADDRESS: ""` (operator fills
  the public address after deployment).

New `K8S/medchain-secret.example.yaml` with empty `stringData` placeholders:
`DJANGO_SECRET_KEY`, `DB_PASSWORD`, `MEDCHAIN_MASTER_KEY`,
`MEDCHAIN_ADMIN_PASSWORD`, `MEDCHAIN_DEMO_PASSWORD`,
`GOOGLE_OAUTH_CLIENT_SECRET`, `CHAIN_RPC_URL`, `ANCHOR_PRIVATE_KEY`. It is a
template only; the real object is created outside Git.

`docker-compose.yml`: delete the `chain` service, the `anvildata` volume, and
the `depends_on.chain` entry. Remove the Hardhat key default from
`ANCHOR_PRIVATE_KEY`; require `CHAIN_RPC_URL`, `ANCHOR_PRIVATE_KEY`, and
`ANCHOR_CONTRACT_ADDRESS` from the environment.

`.env.example`: add `CHAIN_ID=11155111`, `CHAIN_RPC_URL=`,
`ANCHOR_PRIVATE_KEY=`, `ANCHOR_CONTRACT_ADDRESS=`, `ANCHOR_ARTIFACT_PATH=`.

`.github/workflows/docker.yml`: remove the
`ghcr.io/foundry-rs/foundry:latest` mirror entry (build/test stage impact:
none; image-mirroring stage loses one row).

`K8S/chain.yaml`: deleted. No in-cluster chain is needed for Sepolia.

## 4. Data flow

1. A treatment event creates a local block in `chain.py`.
2. `anchor_head()` or `recover_anchors` is invoked.
3. In contract mode, the backend calls `AnchorRegistry.anchor(chainHash,
   blockHash)` on Sepolia and stores the tx hash, Ethereum block number, and
   `method="contract"` in `Anchor`.
4. `verify_anchors()` re-derives the two hashes from the local block and calls
   `isAnchored()`; a rewritten local block produces a different `blockHash`
   and therefore a failed verification.

## 5. Security

Applicable OWASP Top 10 (2025) categories and treatment:

- A01 Broken access control: no chain Service or in-cluster RPC exposure;
  production secrets live in a Kubernetes Secret governed by RBAC.
- A02 Cryptographic failures: no hardcoded known key; RPC URL is a Secret
  because provider URLs embed API keys; HTTPS RPC required; address validated
  at runtime.
- A05 Security misconfiguration: `DJANGO_DEBUG=0` retained; chain `emptyDir`
  state removed; no default private key in compose or manifests.
- A06 Software and data supply chain failures: no new dependencies; compiler
  pinned to solc 0.8.24; contract source committed and reviewed.
- A08 Software and data integrity failures: contract rejects duplicate
  commitments; verification compares local block hashes against on-chain
  state.
- A09 Security logging and monitoring failures: anchor tx hash and contract
  address logged; private key and RPC URL never logged.
- A10 Mishandling exceptional conditions: fail fast on missing configuration;
  transaction and receipt failures surface as explicit errors.

Credential rotation for the values exposed in chat is an operator prerequisite
documented in the guide.

## 6. Tests and verification

- Update `backend/healthcare/tests/test_anchoring.py` for both paths:
  - legacy call format still 67 bytes and still verifies;
  - contract path calls `anchor` with the expected two `bytes32` values;
  - contract verification succeeds for a matching commitment;
  - mismatched block hash is detected;
  - missing contract address or private key raises an explicit error.
- Run the full Django test suite and report the exact command and output.
- Local smoke test: compile `AnchorRegistry.sol` with the pinned Foundry image
  via Podman, start a throwaway Anvil node, deploy the artifact, call
  `anchor` and `isAnchored`. If the image cannot be pulled, report the blocker
  and leave the pinned command in the guide.
- Residual risk: a live Sepolia deployment and cluster apply cannot be
  performed in this sandbox (no RPC URL, no funded key, no reachable cluster).
  The guide contains those operator steps.

## 7. Migration guide

New `MIGRATION.md` at the repository root, explicitly requested by the user.
Sections: prerequisites (kubeadm cluster, kubectl, rotatable credentials),
compile contract, deploy contract, fund the anchor wallet from a Sepolia
faucet, populate the Secret, fill the contract address in the ConfigMap,
delete old chain resources, apply manifests in order, run `migrate` and
`recover_anchors`, verify with `inspect_chain`, rollback, and known limits.

## 8. Rollback

- Reapply `K8S/chain.yaml` from Git history, restore the previous ConfigMap
  values, and clear `ANCHOR_CONTRACT_ADDRESS` so the backend uses the legacy
  path. `recover_anchors` never deletes stale rows by default: it marks them
  `active=False`, and verification skips inactive rows. Rollback can reactivate
  preserved legacy rows once the Anvil RPC is available again; `--prune` is the
  explicit, opt-in permanent deletion path. `method="contract"` rows stay
  recorded but require the Sepolia contract address to verify.

## 9. Performance

One Sepolia transaction and one receipt wait per anchored head; Sepolia blocks
are roughly 12 seconds. Anchoring is not in the request hot path (it is called
by management commands), so this is acceptable. Batching is out of scope.

## 10. Commit message

`feat(chain): migrate anchoring to Sepolia with Solidity registry`
