# Anvil to Sepolia migration guide

This guide moves MedChain anchoring from the in-cluster Anvil dev chain to
Sepolia testnet using a Solidity `AnchorRegistry` contract.

Do not use Ethereum mainnet. Sepolia test ETH is obtained from a faucet; mainnet
gas costs real money and is out of scope for this project.

The local hash-chain in `backend/healthcare/blockchain/chain.py` is unchanged.
Only the anchor target changes: raw self-addressed transactions become calls to
the registry contract. `K8S/chain.yaml` has been removed; no chain node runs in
the cluster.

## 1. Prerequisites

- A working Kubernetes cluster bootstrapped with `kubeadm`, with a CNI installed
  and the node `uncordon`ed. This guide assumes the cluster already exists; it
  does not bootstrap one.
- `kubectl` configured against that cluster with permission to create resources
  in the `medchain` namespace.
- Podman or Docker for compiling the contract.
- Python 3.14 and the backend dependencies installed in a virtual environment
  (`pip install -r backend/requirements.txt`).
- A dedicated Sepolia account funded from a public Sepolia faucet. Use a new
  account that holds nothing else.
- An HTTPS Sepolia RPC endpoint from a provider. Provider URLs often embed an
  API key, so treat the whole URL as a secret.

## 2. Rotate exposed credentials

Before deploying, rotate every credential that has appeared in chat, issue
trackers, or shell history: Google OAuth client secret, `DJANGO_SECRET_KEY`,
database password, and `MEDCHAIN_MASTER_KEY`. The master key wraps the
per-episode DEKs; replacing it requires re-wrapping existing DEKs, so schedule
that data migration deliberately. Do not reuse any of the old values.

## 3. Compile the contract

The compiler is pinned to solc 0.8.24 in `contracts/foundry.toml`.

```bash
cd contracts
docker run --rm --userns=keep-id -v "$PWD:/src" -w /src \
  ghcr.io/foundry-rs/foundry:latest "forge build"
python3 check_abi.py
```

Expected: `Compiling 1 files with Solc 0.8.24` and `PASS: AnchorRegistry ABI
exposes anchor, isAnchored, anchorBlock, Anchored`. The artifact is written to
`contracts/out/AnchorRegistry.sol/AnchorRegistry.json` and is git-ignored.

The `--userns=keep-id` flag is needed for rootless container runtimes to write
into the mounted directory. The quoted command string is required because the
Foundry image entrypoint is `sh -c`.

## 4. Deploy the contract

Set the environment for a backend shell. Use your own secret manager; never
paste a key into a command that is recorded in history.

```bash
cd backend
source /path/to/your/private/env   # supplies the Django settings and:
export CHAIN_ID=11155111
export CHAIN_RPC_URL="https://your-sepolia-endpoint"
export ANCHOR_PRIVATE_KEY="..."    # dedicated funded account
export ANCHOR_ARTIFACT_PATH="../contracts/out/AnchorRegistry.sol/AnchorRegistry.json"
python manage.py deploy_anchor_registry
```

Expected output: `Deployed AnchorRegistry at 0x... in tx 0x...`. The command
checks that the RPC chain id is 11155111 and refuses to deploy otherwise.
Record the address; it is public configuration, not a secret.

## 5. Fund the anchor account

Send Sepolia test ETH from a faucet to the account used above. Every anchor is
a transaction; Sepolia blocks are roughly 12 seconds, so allow time for
`recover_anchors` to confirm receipts. Monitor the balance before a bulk run.

## 6. Create the Kubernetes Secret

`K8S/medchain-secret.example.yaml` is a template with empty values. Do not
apply it directly. Create the real object out of band, for example:

```bash
kubectl -n medchain create secret generic medchain-secret \
  --from-literal=DJANGO_SECRET_KEY='...' \
  --from-literal=DB_PASSWORD='...' \
  --from-literal=MEDCHAIN_MASTER_KEY='...' \
  --from-literal=MEDCHAIN_ADMIN_PASSWORD='...' \
  --from-literal=MEDCHAIN_DEMO_PASSWORD='...' \
  --from-literal=GOOGLE_OAUTH_CLIENT_SECRET='...' \
  --from-literal=CHAIN_RPC_URL='https://your-sepolia-endpoint' \
  --from-literal=ANCHOR_PRIVATE_KEY='...'
```

Prefer Sealed Secrets, SOPS, External Secrets Operator, or Vault in a GitOps
repository over raw literals in shell history.

## 7. Set the contract address

Edit `K8S/medchain-config.yaml` and set:

```yaml
CHAIN_ID: "11155111"
ANCHOR_CONTRACT_ADDRESS: "0x<deployed address>"
```

`CHAIN_RPC_URL` and `ANCHOR_PRIVATE_KEY` must not be added to the ConfigMap.

## 8. Remove the old chain

The manifest is already deleted from this repository. On a cluster that still
has it from an earlier checkout:

```bash
kubectl -n medchain delete deployment chain service chain --ignore-not-found
```

## 9. Apply the manifests

Apply in dependency order. Do not apply `medchain-secret.example.yaml`; the
real Secret from step 6 must remain.

```bash
kubectl apply -f K8S/namespace.yaml
kubectl apply -f K8S/medchain-config.yaml
kubectl apply -f K8S/postgres-pv.yaml -f K8S/postgres-pvc.yaml \
  -f K8S/postgres-deployment.yaml -f K8S/postgres-service.yaml
kubectl apply -f K8S/redis-pv.yaml -f K8S/redis-pvc.yaml \
  -f K8S/redis-deployment.yaml -f K8S/redis-service.yaml
kubectl apply -f K8S/backend-deployment.yaml -f K8S/backend-service.yaml
kubectl apply -f K8S/frontend-deployment.yaml -f K8S/frontend-service.yaml
kubectl apply -f K8S/gateway-config.yaml -f K8S/gateway-deployment.yaml \
  -f K8S/gateway-service.yaml -f K8S/ingress.yaml
kubectl apply -f K8S/infra/cluster-issuer.yaml
kubectl apply -f K8S/anchor-cronjob.yaml
```

The CronJob runs `recover_anchors` every five minutes. Contract-mode event
creation deliberately does not anchor on the request thread, because a Sepolia
receipt takes roughly 12 seconds.

Wait for the backend rollout:

```bash
kubectl -n medchain rollout status deployment/backend
```

## 10. Migrate anchors

Django applies migrations `0015_anchor_method` and `0016_anchor_active`.
Existing rows default to `legacy`; those transactions were on Anvil and cannot
be read from Sepolia. Rebuild on Sepolia:

```bash
kubectl -n medchain exec deploy/backend -- python manage.py migrate --noinput
kubectl -n medchain exec deploy/backend -- python manage.py recover_anchors
```

`recover_anchors` is non-destructive by default: a stale row is marked
`active=False` (excluded from verification but retained as audit evidence), and
current chain heads are anchored through the registry with
`method="contract"`. Permanent deletion requires the explicit
`--prune` flag; do not use it until the rollback point is no longer needed.
Previously deactivated rows are not reactivated automatically.

## 11. Verify

```bash
kubectl -n medchain exec deploy/backend -- python manage.py check
kubectl -n medchain exec deploy/backend -- python manage.py inspect_chain --episode <id>
```

Expected: `ONCHAIN registry=0x... isAnchored=YES` and `MATCH YES`. Confirm the
deployed address, transaction hash, and that no private key appears in logs.

## 12. Rollback

1. Restore `K8S/chain.yaml` from Git history and apply it.
2. Remove `ANCHOR_CONTRACT_ADDRESS` from the ConfigMap and reapply it.
3. Restore the previous RPC/key in the Secret (local Anvil only; never reuse a
   key that was exposed publicly).
4. Reactivate preserved legacy rows if they should be verified again:
   `kubectl -n medchain exec deploy/backend -- python manage.py shell -c "from healthcare.models import Anchor; Anchor.objects.filter(method='legacy').update(active=True)"`.
5. Restart the backend deployment and rerun `recover_anchors`.

Rows marked `contract` remain in the database but need the registry address to
verify; rows marked `legacy` verify against the local chain again.

## 13. Known limits

- No live Sepolia deployment or cluster apply was performed when these files
  were generated: no RPC endpoint, funded key, or reachable cluster was
  available in the build environment.
- The contract was compiled locally with solc 0.8.24 and its ABI was checked;
  no on-chain contract test suite exists in this repository.
- Batching multiple anchors into one transaction is not implemented.
- Mainnet is unsupported.
