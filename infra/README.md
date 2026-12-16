# Provisioning candidates: AWS and Google Cloud

Run **one** target at a time. These are opt-in, billable infrastructures. Review the plan and read provider docs first. No resources are created by the GitHub workflow. Use a pre-provisioned, encrypted remote-state backend and configure locking before shared use. The examples use local state by default; never commit state or plans.

```bash
cd infra/aws   # or infra/gcp
terraform init
terraform validate
terraform plan -var 'admin_cidr=YOUR_APPROVED_EGRESS_CIDR'
# On GCP, also pass -var "project_id=$PROJECT_ID".
```

- AWS configures an EKS cluster in private subnets, outbound NAT per AZ and encrypted RDS PostgreSQL. Endpoint access is restricted to the operator CIDR. Bootstrap creator access must be replaced by scoped access entries. Install the AWS Load Balancer Controller, Metrics Server and Cluster Autoscaler or Karpenter using scoped workload identities. The EKS node group's size bounds alone do not enable cluster autoscaling.
- GCP configures a VPC-native GKE cluster with private nodes, restricted control-plane access, autoscaling workers, network policy capability, and private HA Cloud SQL. Use Workload Identity Federation with a reviewed Cloud SQL Auth Proxy or validated direct TLS endpoint. The proxy configuration is not auto-installed. Read Microsoft's Key Vault/AKS guidance for the Azure Helm target; this repository does **not** provision Azure.
- Configure TLS ingress, approved secrets and registry access, create a restricted runtime database role, and apply the schema before Helm installation. Secret-manager sync, database migrations and release promotion require deployment-specific setup. Use certificate/hostname verification or an authenticated local proxy; don't copy the local Compose TLS setting to cloud.
- Before an apply, get approvals, confirm project/region and estimate cost. Both database presets deliberately protect against accidental deletion. Review retention and final-snapshot behavior before any teardown. Validate restore, scaling and alert scenarios in a sandbox before calling the architecture production ready.
