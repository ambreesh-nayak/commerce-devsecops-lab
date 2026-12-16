# Promotion and operational checklist

1. Run the required CI job on a reviewed main commit. For an image that passes local gates, push to an approved registry and record the resulting OCI digest. Mirror into ECR, ACR or Artifact Registry if needed. For a private registry, configure node identity or an image pull secret before Helm deployment.
2. An enterprise release should use short-lived GitHub OIDC identity, separate per-environment roles, immutable tags, attestations, a deploy approval and admission verification. This lab keeps live cloud release manual. No cloud credentials are embedded.
3. Apply the schema using the migration role. Confirm private networking and database TLS. Install the chart in staging, run the Compose/Kubernetes smoke appropriate to that environment, and check HPA metrics and logs.
4. Promotion requires an approved production window, application authentication, an observed performance baseline, alerts and a backup/restore test. Use `helm history` and `helm rollback` for application rollback, and a separately tested post-migration data recovery plan.
5. For incident practice, inspect logs locally and run the bundled read-only telemetry triage against the sample. Do not automate remediation from its findings.
