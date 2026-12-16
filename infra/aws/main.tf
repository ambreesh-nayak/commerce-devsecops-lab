terraform {
  required_version = ">= 1.9"
  required_providers {
    archive = { source = "hashicorp/archive", version = "~> 2.7" }
    aws     = { source = "hashicorp/aws", version = "~> 5.95" }
  }
}
variable "region" {
  type    = string
  default = "us-east-2"
}
variable "admin_cidr" {
  description = "Approved operator egress CIDR, e.g. your VPN address with /32."
  type        = string
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && !contains(["0.0.0.0/0"], var.admin_cidr)
    error_message = "Supply a restricted IPv4 CIDR, not the whole Internet."
  }
}
variable "multi_az_database" {
  type    = bool
  default = true
}
provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "atlas-market", ManagedBy = "terraform" }
  }
}
data "aws_availability_zones" "available" { state = "available" }
locals {
  azs  = slice(data.aws_availability_zones.available.names, 0, 3)
  name = "atlas-market"
}
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.21"
  name    = local.name
  cidr    = "10.31.0.0/16"
  azs     = local.azs

  public_subnets               = ["10.31.0.0/24", "10.31.1.0/24", "10.31.2.0/24"]
  private_subnets              = ["10.31.16.0/20", "10.31.32.0/20", "10.31.48.0/20"]
  database_subnets             = ["10.31.80.0/24", "10.31.81.0/24", "10.31.82.0/24"]
  create_database_subnet_group = true
  enable_nat_gateway           = true
  one_nat_gateway_per_az       = true
  enable_dns_hostnames         = true
  public_subnet_tags           = { "kubernetes.io/role/elb" = "1" }
  private_subnet_tags          = { "kubernetes.io/role/internal-elb" = "1" }
}
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.37"

  cluster_name                             = local.name
  cluster_endpoint_public_access           = true
  cluster_endpoint_public_access_cidrs     = [var.admin_cidr]
  cluster_endpoint_private_access          = true
  enable_cluster_creator_admin_permissions = true
  cluster_enabled_log_types                = ["api", "audit", "authenticator"]
  cloudwatch_log_group_retention_in_days   = 30
  vpc_id                                   = module.vpc.vpc_id
  subnet_ids                               = module.vpc.private_subnets

  eks_managed_node_groups = {
    general = {
      min_size       = var.node_min_size
      max_size       = var.node_max_size
      desired_size   = var.node_desired_size
      instance_types = var.node_instance_types
    }
  }
}
resource "aws_security_group" "postgres" {
  name_prefix = "${local.name}-db-"
  description = "Atlas PostgreSQL access from Kubernetes workers only"
  vpc_id      = module.vpc.vpc_id
}
resource "aws_vpc_security_group_ingress_rule" "postgres_from_workers" {
  security_group_id            = aws_security_group.postgres.id
  referenced_security_group_id = module.eks.node_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL from EKS nodes"
}
resource "aws_db_instance" "postgres" {
  identifier                  = "${local.name}-postgres"
  engine                      = "postgres"
  engine_version              = "16"
  instance_class              = "db.t4g.micro"
  allocated_storage           = 20
  max_allocated_storage       = 100
  storage_encrypted           = true
  username                    = "ledger_admin"
  manage_master_user_password = true
  db_name                     = "releaseledger"
  port                        = 5432
  db_subnet_group_name        = module.vpc.database_subnet_group
  vpc_security_group_ids      = [aws_security_group.postgres.id]
  publicly_accessible         = false
  multi_az                    = var.multi_az_database
  backup_retention_period     = 7
  deletion_protection         = true
  skip_final_snapshot         = false
  final_snapshot_identifier   = "${local.name}-final"
  auto_minor_version_upgrade  = true
  copy_tags_to_snapshot       = true
}
output "cluster_name" { value = module.eks.cluster_name }
output "database_hostname" { value = aws_db_instance.postgres.address }

variable "node_min_size" {
  type    = number
  default = 3
}
variable "node_desired_size" {
  type    = number
  default = 3
}
variable "node_max_size" {
  type    = number
  default = 6
}
variable "node_instance_types" {
  type    = list(string)
  default = ["t3.medium"]
}
