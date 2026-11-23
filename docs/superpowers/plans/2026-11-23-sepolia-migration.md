# Sepolia Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the in-cluster Anvil chain with Sepolia anchoring through a deployed Solidity `AnchorRegistry` contract, and ship the manifests plus migration guide.

**Architecture:** A minimal append-only Solidity registry stores commitments to MedChain block hashes. The Django backend keeps its legacy raw-transaction path for existing rows and gains a contract path selected by `ANCHOR_CONTRACT_ADDRESS`. Chain credentials move from ConfigMap to a Secret template; `chain.yaml` is deleted.

**Tech Stack:** Python 3 / Django 6.1.1 / web3>=7 (already installed), Solidity ^0.8.24 compiled with solc 0.8.24 in the Foundry container via Podman, Kubernetes YAML, Docker Compose.

**Spec:** `docs/superpowers/specs/2026-11-23-sepolia-migration-design.md`

## Global Constraints

- Target chain id: `11155111` (Sepolia). Never mainnet.
- Solidity `^0.8.24`; compile with pinned `solc 0.8.24`.
- No new Python dependencies. `web3>=7` is already in `backend/requirements.txt`.
- No secret, private key, or RPC URL in any committed file. Manifests use empty placeholders.
- Do not commit or push. Report a commit message only: `feat(chain): migrate anchoring to Sepolia with Solidity registry`.
- ASCII only, no emojis, no decorative formatting. Comment every non-obvious line with intent, constraint, or design decision.
- Do not use any credential value pasted into the chat; those values are exposed and must be rotated by the operator.

## Review Focus

- `ANCHOR_CONTRACT_ADDRESS` blank -> legacy path must still verify old rows; test in Task 4.
- Malformed contract address -> fail before any RPC call with `ImproperlyConfigured`; test in Task 4.
- Contract mode with missing private key -> explicit error, no network call; test in Task 4.
- Rewritten local block hash -> `verify_anchors` must report a mismatch; test in Task 4.
- Legacy calldata layout -> `anchor_data` must stay exactly 67 bytes with `MC1` prefix; test in Task 3.

---

### Task 1: Solidity `AnchorRegistry` contract and pinned compile

**Files:**
- Create: `contracts/AnchorRegistry.sol`
- Create: `contracts/.gitignore` (ignore build output only)

**Interfaces:**
- Produces: source with `anchor(bytes32 chainHash, bytes32 blockHash)`, `isAnchored(bytes32, bytes32) returns (bool)`, `anchorBlock(bytes32) returns (uint256)`, event `Anchored(bytes32 indexed chainHash, bytes32 indexed blockHash, address indexed sender, uint256 ethBlock)`.
- Produces: compiled artifact at `contracts/out/AnchorRegistry.sol/AnchorRegistry.json` (ignored by Git).

- [ ] **Step 1: Write the contract**

Implement the append-only Registry from spec section 3.1. Key derivation is
`keccak256(abi.encode(chainHash, blockHash))`. `anchor` reverts with
`"already anchored"` on a duplicate. No owner, no payable functions, no
upgrade mechanism. Add a short comment stating the Registry pattern and why
it is used.

- [ ] **Step 2: Compile with the pinned compiler**

Run: `docker run --rm -v "$PWD/contracts:/src" -w /src ghcr.io/foundry-rs/foundry:latest forge build --use solc-0.8.24`
Expected: build succeeds and `contracts/out/AnchorRegistry.sol/AnchorRegistry.json` exists.
If the image cannot be pulled, record the exact error and keep the command in `MIGRATION.md`; do not substitute an unpinned compiler.

- [ ] **Step 3: Verify the ABI surface**

Run a Python check that loads the artifact JSON and asserts the ABI contains
the three function selectors and the `Anchored` event from the Interfaces block.
Expected: all names present.

- [ ] **Step 4: Report commit message only**

`feat(chain): add Solidity AnchorRegistry contract`

---

### Task 2: Settings, `Anchor.method`, and migration

**Files:**
- Modify: `backend/config/settings.py:54-56`
- Modify: `backend/healthcare/models.py:366-376`
- Create: `backend/healthcare/migrations/0015_anchor_method.py`
- Test: `backend/healthcare/tests/test_anchoring.py` (add one test)

**Interfaces:**
- Produces: `settings.CHAIN_ID: int`, `settings.ANCHOR_CONTRACT_ADDRESS: str`, `settings.ANCHOR_ARTIFACT_PATH: str`.
- Produces: `Anchor.method: CharField(max_length=16, choices=[("legacy","legacy"),("contract","contract")], default="legacy")`.

- [ ] **Step 1: Write the failing test**

Add to `AnchorTests` a test `test_anchor_defaults_to_legacy_method` asserting
that an `Anchor` created in `setUp` has `method == "legacy"` and that the
migration adding the field exists at `healthcare/migrations/0015_anchor_method.py`.

- [ ] **Step 2: Run it to see it fail**

Run: `cd backend && python manage.py test healthcare.tests.test_anchoring.AnchorTests.test_anchor_defaults_to_legacy_method`
Expected: FAIL, field not defined.

- [ ] **Step 3: Add the three settings and the model field**

Follow spec section 3.6. Add environment defaults exactly as written there.
Add the field to `Anchor` with the choices and default above.

- [ ] **Step 4: Generate the migration**

Run: `cd backend && python manage.py makemigrations healthcare --name anchor_method`
Expected: creates `0015_anchor_method.py` adding the field with the default.
Rename to `0015_anchor_method.py` if Django chooses a different name.

- [ ] **Step 5: Run the test to see it pass**

Run: same command as Step 2. Expected: PASS.

- [ ] **Step 6: Report commit message only**

`feat(chain): add anchor method field and Sepolia settings`

---

### Task 3: Shared anchoring helpers and legacy path preservation

**Files:**
- Modify: `backend/healthcare/blockchain/anchoring.py`
- Test: `backend/healthcare/tests/test_anchoring.py`

**Interfaces:**
- Consumes: `Anchor.method` from Task 2.
- Produces: `_w3() -> Web3` (already exists, unchanged), `_is_contract_mode() -> bool`, `_contract(w3: Web3)`, `_chain_hash(chain_id: str) -> bytes`, `_block_hash_bytes(block_hash: str) -> bytes`, `anchor_data(chain_id: str, block_hash: str) -> bytes` (unchanged).

- [ ] **Step 1: Add tests for the helpers**

Add `test_data_format` assertions already present (67 bytes, `MC1` prefix) and
two new tests: `_chain_hash("x:y")` equals `hashlib.sha256(b"x:y").digest()`,
and `_block_hash_bytes("ab"*32)` equals `bytes.fromhex("ab"*32)`.

- [ ] **Step 2: Run them to see the new tests fail**

Run: `cd backend && python manage.py test healthcare.tests.test_anchoring.AnchorTests -v 2`
Expected: FAIL on the two new helpers.

- [ ] **Step 3: Implement the helpers**

`_is_contract_mode()` returns `bool(settings.ANCHOR_CONTRACT_ADDRESS)`.
`_contract(w3)` validates with `Web3.is_address`, raises
`ImproperlyConfigured` for a malformed address, and returns
`w3.eth.contract(address=..., abi=MINIMAL_ABI)` where `MINIMAL_ABI` is an
inline module constant with only `anchor`, `isAnchored`, and `Anchored`.
Do not change `anchor_data` or the legacy branch of `anchor_head`.

- [ ] **Step 4: Run the tests to see them pass**

Run: same command as Step 2. Expected: PASS.

- [ ] **Step 5: Report commit message only**

`refactor(chain): extract anchor hash helpers and contract client`

---

### Task 4: Contract-mode anchoring and verification

**Files:**
- Modify: `backend/healthcare/blockchain/anchoring.py`
- Modify: `backend/healthcare/tests/test_anchoring.py`

**Interfaces:**
- Consumes: all helpers from Task 3.
- Produces: `anchor_head(episode, chain) -> Anchor | None` with contract branch; `verify_anchors(episode) -> list[str]` branching on `Anchor.method`.

- [ ] **Step 1: Write the failing tests**

In `AnchorTests`, patch `healthcare.blockchain.anchoring._w3`. Add:

- `test_contract_mode_calls_anchor_with_hashes`: set `ANCHOR_CONTRACT_ADDRESS` to a valid address, `ANCHOR_PRIVATE_KEY` to a valid test key; assert `contract.functions.anchor` called with `(_chain_hash(self.head.chain_id), _block_hash_bytes(self.head.block_hash))` and that the created `Anchor.method == "contract"`.
- `test_legacy_row_still_verifies_when_contract_configured`: keep the setUp anchor at `method="legacy"`, set a contract address, patch `eth.get_transaction` to return the legacy `anchor_data` input; assert `verify_anchors(self.ep) == []`.
- `test_malformed_contract_address_fails_before_rpc`: set address `"not-an-address"`; assert `ImproperlyConfigured` and that `_w3` was not called.
- `test_missing_private_key_fails_before_rpc`: valid address, empty key; assert `ImproperlyConfigured` and `_w3` not called.
- `test_mismatched_contract_commitment_detected`: patch `isAnchored` to return `False`, set the setUp anchor `method="contract"`; assert the errors list is non-empty.

- [ ] **Step 2: Run them to see them fail**

Run: `cd backend && python manage.py test healthcare.tests.test_anchoring -v 2`
Expected: FAIL on the five new tests.

- [ ] **Step 3: Implement the contract branch**

In `anchor_head`, when `_is_contract_mode()`: validate key and RPC presence,
build `w3` and `_contract(w3)`, call `anchor(...)`, build the tx with `from`,
`chainId = settings.CHAIN_ID`, `nonce`, `gasPrice`, `gas = estimate_gas`, sign,
send, wait for the receipt, and create the `Anchor` with `method="contract"`.
Reuse the existing signing/send idiom; do not add a new library. In
`verify_anchors`, dispatch on `anchor.method`: `contract` calls `isAnchored`,
`legacy` keeps the current `get_transaction["input"]` comparison.

- [ ] **Step 4: Run the tests to see them pass**

Run: same command as Step 2. Expected: PASS.

- [ ] **Step 5: Report commit message only**

`feat(chain): anchor and verify commitments through Solidity registry`

---

### Task 5: Deploy management command

**Files:**
- Create: `backend/healthcare/management/commands/deploy_anchor_registry.py`
- Test: `backend/healthcare/tests/test_deploy_anchor_registry.py`

**Interfaces:**
- Consumes: `settings.ANCHOR_ARTIFACT_PATH`, `settings.ANCHOR_PRIVATE_KEY`, `settings.CHAIN_RPC_URL`, `settings.CHAIN_ID` from Task 2.
- Produces: `call_command("deploy_anchor_registry")` prints `Deployed AnchorRegistry at <address> in tx <tx_hash>`.

- [ ] **Step 1: Write the failing tests**

Create a `SimpleTestCase` with two tests:
`test_deploy_prints_address_and_tx` (mock `Web3`, artifact JSON with a `bytecode` field, assert output contains the address and tx hash), and
`test_missing_key_exits_before_rpc` (empty key, assert `CommandError` and no `Web3` construction).

- [ ] **Step 2: Run them to see them fail**

Run: `cd backend && python manage.py test healthcare.tests.test_deploy_anchor_registry -v 2`
Expected: FAIL, command missing.

- [ ] **Step 3: Implement the command**

Read the artifact path from settings, parse JSON, read `bytecode`, verify the
RPC reports the expected chain id, deploy with
`w3.eth.contract(abi=..., bytecode=...).constructor().transact(...)`, wait for
the receipt, print the address and tx hash. Never print the private key or RPC
URL. Fail with `CommandError` and a specific message on missing key, missing
artifact, or chain-id mismatch.

- [ ] **Step 4: Run the tests to see them pass**

Run: same command as Step 2. Expected: PASS.

- [ ] **Step 5: Report commit message only**

`feat(chain): add deploy_anchor_registry management command`

---

### Task 6: Method-aware recovery and inspection commands

**Files:**
- Modify: `backend/healthcare/management/commands/recover_anchors.py`
- Modify: `backend/healthcare/management/commands/inspect_chain.py`
- Test: `backend/healthcare/tests/test_anchor_commands.py` (new)

**Interfaces:**
- Consumes: `verify_anchors` logic and `isAnchored` from Task 4.

- [ ] **Step 1: Write the failing tests**

Create two `TestCase` classes with mocked `anchoring._w3`:
`test_recover_contract_row_uses_is_anchored` (a `method="contract"` row whose
`isAnchored` returns `True` is not deleted), and
`test_inspect_reports_contract_anchor` (output contains `ANCHOR` and the
contract address, not a raw calldata dump).

- [ ] **Step 2: Run them to see them fail**

Run: `cd backend && python manage.py test healthcare.tests.test_anchor_commands -v 2`
Expected: FAIL.

- [ ] **Step 3: Make both commands method-aware**

In `recover_anchors`, branch on `anchor.method`: `contract` rows validate with
`isAnchored`, `legacy` rows keep the `tx.input` comparison. In
`inspect_chain`, use the same branch for the `ONCHAIN`/`MATCH` lines and print
the contract address for contract rows.

- [ ] **Step 4: Run them to see them pass**

Run: same command as Step 2. Expected: PASS.

- [ ] **Step 5: Report commit message only**

`fix(chain): make anchor recovery and inspection method-aware`

---

### Task 7: Manifests, compose, CI, and environment files

**Files:**
- Delete: `K8S/chain.yaml`
- Modify: `K8S/medchain-config.yaml`, `K8S/backend-deployment.yaml` (no change expected; verify Secret reference remains), `docker-compose.yml`, `.env.example`, `.github/workflows/docker.yml`
- Create: `K8S/medchain-secret.example.yaml`

**Interfaces:**
- Consumes: settings names from Task 2.

- [ ] **Step 1: Write a check script for the required manifest state**

Create `/tmp/opencode/check_migration_config.sh` with `grep -q` assertions:
no `ANCHOR_PRIVATE_KEY` in `K8S/*.yaml` or `docker-compose.yml` defaults;
`CHAIN_ID: "11155111"` in ConfigMap; `CHAIN_RPC_URL` present only in the
Secret template; `K8S/chain.yaml` absent; no foundry mirror in the CI file;
`anvildata` absent from compose.

- [ ] **Step 2: Run it to see it fail**

Run: `bash /tmp/opencode/check_migration_config.sh`
Expected: FAIL on the first unmet assertion.

- [ ] **Step 3: Apply the config changes**

Follow spec section 3.6 exactly. Use empty string placeholders for every
secret. Remove `chain` service, `anvildata` volume, and `depends_on.chain` from
compose. Remove the foundry mirror row from CI.

- [ ] **Step 4: Validate YAML syntax without a cluster**

Run: `for f in K8S/*.yaml K8S/infra/*.yaml; do kubectl apply --dry-run=client -f "$f" -o name >/dev/null || exit 1; done`
Expected: no errors (the Secret template is a template; if client validation rejects it, validate with `python -c 'import yaml,sys; yaml.safe_load(open(sys.argv[1]))' "$f"` instead).

- [ ] **Step 5: Run the check script**

Run: `bash /tmp/opencode/check_migration_config.sh`
Expected: PASS.

- [ ] **Step 6: Report commit message only**

`chore(k8s): remove Anvil chain and externalize Sepolia credentials`

---

### Task 8: Migration guide

**Files:**
- Create: `MIGRATION.md`

**Interfaces:**
- Consumes: commands from Tasks 1, 5, 7.

- [ ] **Step 1: Write the guide with the required sections**

Sections from spec section 7: prerequisites (kubeadm cluster, kubectl, credential rotation), compile contract, deploy contract, fund wallet via Sepolia faucet, populate Secret, set ConfigMap address, remove old chain resources, apply manifests in order, run `migrate` and `recover_anchors`, verify with `inspect_chain`, rollback, known limits. Include the pinned compile command from Task 1 and the deploy command from Task 5. State explicitly that mainnet is not supported.

- [ ] **Step 2: Verify the guide**

Run: `grep -c '^## ' MIGRATION.md`
Expected: at least 11 section headings. Confirm no credential values from the chat appear in the file.

- [ ] **Step 3: Report commit message only**

`docs: add Anvil to Sepolia migration guide`

---

### Task 9: Full verification and local smoke test

**Files:** none (verification only)

- [ ] **Step 1: Run the full Django suite**

Run: `cd backend && python manage.py test --noinput`
Expected: PASS with the actual count reported verbatim in the final message.

- [ ] **Step 2: Run Django system checks**

Run: `cd backend && python manage.py check`
Expected: no issues.

- [ ] **Step 3: Run the local contract smoke test if the compiler worked in Task 1**

Start a throwaway Anvil with
`docker run --rm -d --name medchain-anvil -p 18545:8545 ghcr.io/foundry-rs/foundry:latest anvil --host 0.0.0.0`.
Read `bytecode.object` from `contracts/out/AnchorRegistry.sol/AnchorRegistry.json`
and deploy it with `cast send --rpc-url http://127.0.0.1:18545 --unlocked
--from <anvil-first-account> --create <bytecode>` from a second Foundry
container with `--network host`. Then call `isAnchored(bytes32,bytes32)` with
the deployed address and any two 32-byte values after calling `anchor` with
the same values. Expected: the call returns `true`. Remove the container
afterwards. If the image pull failed in Task 1, skip and state the blocker.

- [ ] **Step 4: Report residual risk**

State that no live Sepolia deploy or cluster apply was performed because no
RPC URL, funded key, or reachable cluster exists in this environment.

- [ ] **Step 5: Report final commit message only**

`feat(chain): migrate anchoring to Sepolia with Solidity registry`
