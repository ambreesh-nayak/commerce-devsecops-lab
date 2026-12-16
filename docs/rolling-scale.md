# AWS scale profile and safe rolling releases

The default lab stays at 2–8 replicas per workload. The opt-in `deploy/values-aws-scale.yaml` uses **36–60 web, 36–60 gateway, and 36–60 API replicas**, for **108–180 app pods**. With 10% rolling surge at the upper bound, plan for **198 temporary app pods**, plus node agents, controllers, ingress, observability and room for a zone loss. These are configuration bounds, not a proven throughput number. Do not size by pod count alone.

Use three availability zones and private worker subnets. The AWS example allows a separately approved node profile with 9–24 workers and larger instance types. Install and configure metrics-server and Cluster Autoscaler or Karpenter; Terraform node-group bounds don't add autoscaling on their own. Check ENI/IP capacity, service quotas, target registrations, CPU, memory and DB connections ahead of release. The portfolio app opens DB connections per request; put connection pooling (e.g. PgBouncer or a supported proxy) and a validated RDS capacity limit in place **before** load testing. The example RDS tier is for a starter lab, not rated to serve this profile. Azure and GCP can reuse the chart but do not share the AWS node settings.

## Promotion and rollback

1. PR and push run CI, including Trivy. Promote only approved image digests from a green run. Production should use a protected environment and explicit approval. A push does **not** deploy anything by itself.
2. Run an equivalent release in staging first. Test concurrent catalog access throughout a rollout, index/DB behavior and the rollback path.
3. Combine the scale profile with your environment's Helm values before running `scripts/release-k8s.sh` (one merged values file) or use Helm with both values files. Set `KUBE_CONTEXT`, `NAMESPACE`, `VALUES_FILE`, `VERIFY_URL`, and the three `*_IMAGE` variables. Never store secrets in values.
4. Deployments explicitly use RollingUpdate, 0 unavailable, 10% surge in the scale profile, readiness checks and delayed termination. Deploy against a stable existing release with enough spare capacity. Helm atomic rollback covers failures during upgrade; the script also restores the previous deployed revision if its read-only checks fail after Helm returns. A first installation has no prior version to restore.
5. A Helm rollback does not undo database data or migrations. Use expand-contract migrations, preserve version compatibility across the rollout and validate restores independently. Keep live synthetic monitoring, logs and a human stop/go decision. Readiness and surge reduce risk; they do not guarantee zero impact during cloud, database or application failures.

Manual fallback: `helm history atlas-market -n YOUR_NAMESPACE --kube-context YOUR_CONTEXT`, then `helm rollback atlas-market GOOD_REVISION -n YOUR_NAMESPACE --kube-context YOUR_CONTEXT --wait`.
