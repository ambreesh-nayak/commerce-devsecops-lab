# Atlas Market: production-style reference architecture

The design takes inspiration from the [DevOps AI Playbook diagram](https://gitdiagram.com/ambreesh-nayak/devops-ai-playbook): one browser-facing entry point, an internal API boundary, and observability separate from business traffic. This lab implements React/TypeScript, a Node/TypeScript gateway, a Python commerce API and Python triage. It does not claim parity with the reference’s service decomposition, AWS Bedrock or Lambda integrations. The GitHub source was not accessible during review. No code, assets, branding, or private implementation details from the reference were reused. Treat Amazon, Flipkart and Airbnb as examples of scale, not as specifications for their internal architectures.

```mermaid
flowchart LR
  U[Authorized user] --> DNS[DNS and TLS]
  DNS --> L[Managed L7 load balancer / ingress]
  L --> W[Web deployment and service]
  W --> T[Internal TypeScript gateway]
  T --> A[Private commerce API deployment and service]
  A --> D[(Private managed PostgreSQL)]
  H[Metrics server and HPA] -. scales .-> W
  H -. scales .-> A
  W -. logs and metrics .-> O[Cloud observability]
  A -. health and signals .-> O
  D -. DB metrics .-> O
  O -. sanitized snapshot .-> P[Read-only AIOps assistant]
  G[GitHub Actions] --> R[Image registry]
  R --> W
  R --> A
```

| Layer | AWS | Azure | Google Cloud |
| --- | --- | --- | --- |
| Cluster | EKS | AKS | GKE |
| Edge | Managed load balancer + cluster ingress controller | Managed load balancer + cluster ingress controller | Managed load balancer + cluster ingress controller |
| Registry | ECR or GHCR | ACR or GHCR | Artifact Registry or GHCR |
| Data | RDS for PostgreSQL in private subnets | Azure Database for PostgreSQL Flexible Server with private networking | Cloud SQL for PostgreSQL with private IP |
| Secrets target | Secrets Manager with workload identity and a CSI/external-secrets integration | Key Vault with AKS Workload Identity and CSI | Secret Manager with GKE Workload Identity and a supported secret integration |
| Signals | CloudWatch and/or Prometheus | Azure Monitor and/or Prometheus | Cloud Monitoring and/or Prometheus |

The Helm default is deliberately private: ClusterIP services and no external ingress. In an existing cluster, attach a supported TLS ingress controller behind an internal managed load balancer. If using a provider's native ingress instead, adapt the annotations, service integration and TLS mechanism to that controller. Do not enable internet access until application authentication and authorization are added. The app intentionally does not include login, payments or customer data.

## Scale and reliability
- Keep frontend and API stateless. CPU-based HPA targets 65% and scales web, gateway and API independently from 2 to 8 replicas by default. Metrics Server must be installed; cluster/node autoscaling and capacity limits are configured separately. Set deployment checks for sustained p95 latency, 5xx rates and replica readiness. The chart prefers spreading replicas across zones and allows only one voluntary disruption per workload.
- Set explicit load and database connection budgets before increasing replicas. Each request opens a DB connection in this lab. Use managed connection pooling or a correctly sized pool before load testing. Tune PostgreSQL failover and backups independently; document RTO/RPO and prove them in a restore drill.
- Keep one cluster and one regional database per environment; the three clouds are alternatives, not a synchronous multi-cloud database. Enable provider-specific HA and backups before a production rollout and test AZ failover.
- Release immutable image digests. Gate promotion with reviewed branch protection, signed attestations and protected environments. Roll back web/API with Helm; use backward-compatible database migrations and test rollback separately.
- Use runtime DB credentials constrained to this schema and physically separate migration credentials. Mount a CA and verify the database host. Keep secrets out of Repo, Actions logs and values files. NetworkPolicy restricts inbound gateway traffic to web pods and API traffic to gateway pods in the same namespace; use a dedicated RBAC-controlled namespace and a provider-supported network policy engine. Egress allowlists, WAF, OIDC login, rate limiting, alerts, backup configuration and registry mirrors are deployment responsibilities, not claims about this lab.

## Primary deployment references
- [AWS: EKS load balancing](https://docs.aws.amazon.com/eks/latest/userguide/network-load-balancing.html)
- [Microsoft: AKS Key Vault CSI workload identity](https://learn.microsoft.com/azure/aks/csi-secrets-store-identity-access)
- [Google Cloud: GKE to Cloud SQL for PostgreSQL](https://docs.cloud.google.com/sql/docs/postgres/connect-kubernetes-engine)
