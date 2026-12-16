# Verification

Locally verified: React and TypeScript gateway production builds; nine Flask route tests; Bandit; Helm lint and rendering (three deployments, three HPAs, two network policies and a TLS Ingress); Terraform formatting; and the advisory Lambda handler on a synthetic degraded snapshot without a model.

Not locally verified: the full Docker Compose smoke (Docker is unavailable), provider schema validation (the local sandbox prevents the Terraform provider handshake), security scans that require Docker, live clusters, scaling, managed database connections, optional model calls and cloud deployments. Use GitHub Actions to check the container gates and Terraform provider validation. No cloud resources were created in preparing this repo.
