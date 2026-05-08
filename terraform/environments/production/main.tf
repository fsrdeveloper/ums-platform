terraform {
  required_version = ">= 1.7"
  required_providers {
    aws    = { source = "hashicorp/aws",    version = "~> 5.0" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
  backend "s3" {
    bucket         = "ums-terraform-state"
    key            = "production/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "ums-terraform-locks"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = { Project = "ums", Environment = "production", ManagedBy = "terraform" }
  }
}

module "vpc" {
  source      = "../../modules/vpc"
  environment = "production"
  cidr_block  = "10.0.0.0/16"
  az_count    = 3
}

module "ecr" {
  source = "../../modules/ecr"
}

module "eks" {
  source       = "../../modules/eks"
  environment  = "production"
  cluster_name = "ums-eks"
  vpc_id       = module.vpc.vpc_id
  subnet_ids   = module.vpc.private_subnet_ids
  node_min     = 3
  node_max     = 10
  node_desired = 3
  node_type    = "t3.large"
}

module "rds" {
  source              = "../../modules/rds"
  environment         = "production"
  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.private_subnet_ids
  db_instance_class   = "db.t3.medium"
  allowed_cidr_blocks = [module.vpc.vpc_cidr]
}

module "redis" {
  source          = "../../modules/elasticache"
  environment     = "production"
  vpc_id          = module.vpc.vpc_id
  subnet_ids      = module.vpc.private_subnet_ids
  node_type       = "cache.t3.micro"
  num_cache_nodes = 2   # Primary + replica for HA
}

module "opensearch" {
  source         = "../../modules/opensearch"
  environment    = "production"
  vpc_id         = module.vpc.vpc_id
  subnet_ids     = module.vpc.private_subnet_ids
  instance_type  = "t3.small.search"
  instance_count = 2   # Multi-AZ
}

module "kinesis" {
  source                = "../../modules/kinesis"
  environment           = "production"
  stream_name           = "ums-domain-events"
  retention_hours       = 8760   # 365 days for compliance
  opensearch_domain_arn = module.opensearch.domain_arn
  audit_bucket_arn      = "arn:aws:s3:::ums-audit-production"
}

module "secrets" {
  source            = "../../modules/secrets"
  environment       = "production"
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider_url = module.eks.oidc_provider_url
}

module "lambdas" {
  source              = "../../modules/lambdas"
  environment         = "production"
  kinesis_stream_arn  = module.kinesis.stream_arn
  kinesis_stream_name = module.kinesis.stream_name
  audit_table_name    = "ums-audit-production"
  ses_from_address    = var.ses_from_address
  ecr_registry        = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}

module "auth_service_irsa" {
  source             = "../../modules/iam"
  environment        = "production"
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider_url  = module.eks.oidc_provider_url
  kinesis_stream_arn = module.kinesis.stream_arn
  namespace          = "ums-prod"
  service_account    = "auth-service"
  role_name          = "ums-auth-service"
}

module "user_service_irsa" {
  source             = "../../modules/iam"
  environment        = "production"
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider_url  = module.eks.oidc_provider_url
  kinesis_stream_arn = module.kinesis.stream_arn
  namespace          = "ums-prod"
  service_account    = "user-service"
  role_name          = "ums-user-service"
}

module "team_service_irsa" {
  source             = "../../modules/iam"
  environment        = "production"
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider_url  = module.eks.oidc_provider_url
  kinesis_stream_arn = module.kinesis.stream_arn
  namespace          = "ums-prod"
  service_account    = "team-service"
  role_name          = "ums-team-service"
}

data "aws_caller_identity" "current" {}

variable "aws_region"       { type = string; default = "us-east-1" }
variable "ses_from_address" { type = string; default = "no-reply@ums.company.com" }

output "eks_cluster_name"            { value = module.eks.cluster_name }
output "rds_endpoint"                { value = module.rds.endpoint }
output "redis_endpoint"              { value = module.redis.primary_endpoint }
output "opensearch_endpoint"         { value = module.opensearch.domain_endpoint }
output "kinesis_stream_name"         { value = module.kinesis.stream_name }
output "external_secrets_role_arn"   { value = module.secrets.external_secrets_role_arn }
output "auth_role_arn"               { value = module.auth_service_irsa.role_arn }
output "user_role_arn"               { value = module.user_service_irsa.role_arn }
output "team_role_arn"               { value = module.team_service_irsa.role_arn }
