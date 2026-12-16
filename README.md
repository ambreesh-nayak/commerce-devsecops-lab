# Atlas Market | Three-tier DevSecOps lab

[![DevSecOps CI](https://github.com/ambreesh-nayak/commerce-devsecops-lab/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/ambreesh-nayak/commerce-devsecops-lab/actions/workflows/ci.yml)

An original practice project: a React/TypeScript storefront displays a test catalog; a Node.js TypeScript gateway routes orders to a Python API that reserves stock and saves the order atomically in PostgreSQL. The same app can be deployed to an existing EKS, AKS or GKE cluster. The [high-level architecture](docs/architecture.md) shows the load balancer, independent autoscalers, private data tier and AIOps path.

**Scope:** testing and portfolio use. No login, authorization or tenant isolation. Use synthetic data only. Keep deployments private until identity, app authorization, and operations controls are in place.

## Start locally
Requires Docker Engine with Compose v2, curl and OpenSSL. From the repository root:

```bash
bash scripts/start.sh
bash scripts/smoke.sh
# Open http://localhost:8080
docker compose down
# To intentionally delete local test data: docker compose down --volumes
```

The startup script generates a gitignored local DB password. Web is bound to localhost; the API and database are not mapped to host ports. The DB bootstrap user is for this lab only. If the local password is lost, recreate the disposable database or rotate the credential in PostgreSQL; the init script doesn't re-run on an existing volume.

## Validate code and chart

Requires Python 3, Node.js 22 with npm, and Helm.
```bash
python3 -m venv .venv
. .venv/bin/activate
pip install -r api/requirements.txt
(cd api && python -m unittest -v)
(cd web && npm ci --ignore-scripts && npm run build)
(cd gateway && npm ci --ignore-scripts && npm run build)
helm lint deploy/chart --strict --set database.host=postgres.internal
helm template atlas-market deploy/chart --set database.host=postgres.internal
python3 ops/triage.py ops/example-degraded.json
```

## Use GitHub Actions
CI runs on PRs and pushes. It runs Bandit, pip-audit, Trivy secret and rendered-IaC checks, image vulnerability gates, CycloneDX SBOM generation, and a Compose smoke test. Image scan failures are intentional gates; patch dependencies/base images and rerun instead of lowering the threshold. Make the job required in branch protection. Provision no cloud credentials for pull requests. [Release notes](docs/release.md) cover digest promotion and enterprise controls.

## Provision cloud infrastructure

[Terraform roots](infra/README.md) are available for AWS and Google Cloud. Azure uses the same Helm chart on an existing AKS cluster. Terraform does not apply in CI.

## Deploy to an existing Kubernetes cluster
Use a dedicated `release-ledger` namespace with the required network-policy implementation, node capacity and metrics API. Build or publish all three images, then set their immutable registry references. In managed PostgreSQL, use a private hostname; apply `db/001_schema.sql` with a separate migration user. Grant the runtime DB user CONNECT and schema USAGE, SELECT on products, UPDATE on products.stock, INSERT and SELECT on orders as required by RETURNING, and USAGE on the orders identity sequence. Confirm this using provider controls.

Create the `release-ledger-db` Kubernetes Secret with key `db_password` through your approved secret manager/controller. Create a CA Secret with key `root.crt` or configure trusted server roots in the image. Keep both outside Git. Select the correct cluster context first.

```bash
helm upgrade --install atlas-market deploy/chart \
  --namespace release-ledger --create-namespace \
  --set-string web.image="$WEB_IMAGE" \
  --set-string gateway.image="$GATEWAY_IMAGE" \
  --set-string api.image="$API_IMAGE" \
  --set-string database.host="$PRIVATE_DB_HOST" \
  --set-string database.caSecretName=postgres-ca \
  --wait --atomic --timeout 5m
kubectl -n release-ledger port-forward svc/web 8080:8080
```

If you previously installed the chart as `release-ledger`, keep that release name when upgrading and set `RELEASE_NAME=release-ledger` for `scripts/release-k8s.sh`. Do not create a second release in the same namespace.

From a separate terminal, run the smoke test. Verify `kubectl -n release-ledger get pods,hpa,pdb`. For load balanced access, configure an internal TLS ingress controller for your provider; see the architecture guide. No cluster, load balancer or database is provisioned by this repository; existing infrastructure and private connectivity are prerequisites. Never use the unauthenticated lab on the public internet.

See [what was verified](docs/verification.md) before relying on this lab for deployment.

For the opt-in **108–180 app pod** profile and safe releases, see [AWS scale and rolling deployment](docs/rolling-scale.md). No scale or rollout has been tested on a live cluster.
