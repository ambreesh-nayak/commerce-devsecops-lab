# Verification

Locally verified: React and TypeScript gateway production builds; nine Flask route tests; Bandit; Helm lint and rendering (three deployments, three HPAs, two network policies and a TLS Ingress); Terraform formatting; and the advisory Lambda handler on a synthetic degraded snapshot without a model.

Not locally verified: the full Docker Compose smoke (Docker is unavailable), provider schema validation (the local sandbox prevents the Terraform provider handshake), security scans that require Docker, live clusters, scaling, managed database connections, optional model calls and cloud deployments. Use GitHub Actions to check the container gates and Terraform provider validation. No cloud resources were created in preparing this repo.

AWS scale change: Helm lint for both profiles and the 36–60 replicas per workload render passed. The release script was exercised with mocked Helm and HTTP clients, including rollback on a failed post-release check. These are not live rollout, availability or throughput results.

See the [main-branch CI runs](https://github.com/ambreesh-nayak/commerce-devsecops-lab/actions?query=branch%3Amain) for hosted results. AWS and GCP provider validation passed in [run #2](https://github.com/ambreesh-nayak/commerce-devsecops-lab/actions/runs/49784809295); its Python dependency gate blocked downstream checks. Passing CI is not proof of throughput or a live Kubernetes rollout.
