# Verification

Locally verified: React and TypeScript gateway production builds; nine Flask route tests; Bandit; Helm lint and rendering (three deployments, three HPAs, two network policies and a TLS Ingress); Terraform formatting; and the advisory Lambda handler on a synthetic degraded snapshot without a model.

Not locally verified: the full Docker Compose smoke (Docker is unavailable), provider schema validation (the local sandbox prevents the Terraform provider handshake), security scans that require Docker, live clusters, scaling, managed database connections, optional model calls and cloud deployments. Use GitHub Actions to check the container gates and Terraform provider validation. No cloud resources were created in preparing this repo.

AWS scale change: Helm lint for both profiles and the 36–60 replicas per workload render passed. The release script was exercised with mocked Helm and HTTP clients, including rollback on a failed post-release check. These are not live rollout, availability or throughput results.
