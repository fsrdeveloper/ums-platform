terraform {
  required_version = ">= 1.7"
  required_providers {
    aws    = { source = "hashicorp/aws",    version = "~> 5.0" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
  backend "s3" {
    bucket         = "ums-terraform-state"
    key            = "staging/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "ums-terraform-locks"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = { Project = "ums", Environment = "staging", ManagedBy = "terraform" }
  }
}

module "vpc" {
  source      = "../../modules/vpc"
  environment = "staging"
  cidr_block  = "10.1.0.0/16"
  az_count    = 2
}

module "ecr" {
  source = "../../modules/ecr"
}

module "eks" {
  source       = "../../modules/eks"
  environment  = "staging"
  cluster_name = "ums-eks"
  vpc_id       = module.vpc.vpc_id
  subnet_ids   = module.vpc.private_subnet_ids
  node_min     = 2
  node_max     = 6
  node_desired = 2
  node_type    = "t3.medium"
}

module "rds" {
  source              = "../../modules/rds"
  environment         = "staging"
  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.private_subnet_ids
  db_instance_class   = "db.t3.small"
  allowed_cidr_blocks = [module.vpc.vpc_cidr]
}

module "redis" {
  source          = "../../modules/elasticache"
  environment     = "staging"
  vpc_id          = module.vpc.vpc_id
  subnet_ids      = module.vpc.private_subnet_ids
  node_type       = "cache.t3.micro"
  num_cache_nodes = 1
}

module "opensearch" {
  source         = "../../modules/opensearch"
  environment    = "staging"
  vpc_id         = module.vpc.vpc_id
  subnet_ids     = module.vpc.private_subnet_ids
  instance_type  = "t3.small.search"
  instance_count = 1
}

module "kinesis" {
  source                = "../../modules/kinesis"
  environment           = "staging"
  stream_name           = "ums-domain-events"
  retention_hours       = 168
  opensearch_domain_arn = module.opensearch.domain_arn
  audit_bucket_arn      = "arn:aws:s3:::ums-audit-staging"
}

module "secrets" {
  source            = "../../modules/secrets"
  environment       = "staging"
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider_url = module.eks.oidc_provider_url
}

module "lambdas" {
  source              = "../../modules/lambdas"
  environment         = "staging"
  kinesis_stream_arn  = module.kinesis.stream_arn
  kinesis_stream_name = module.kinesis.stream_name
  audit_table_name    = "ums-audit-staging"
  ses_from_address    = var.ses_from_address
  ecr_registry        = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}

module "auth_service_irsa" {
  source             = "../../modules/iam"
  environment        = "staging"
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider_url  = module.eks.oidc_provider_url
  kinesis_stream_arn = module.kinesis.stream_arn
  namespace          = "ums-staging"
  service_account    = "auth-service"
  role_name          = "ums-auth-service"
}

module "user_service_irsa" {
  source             = "../../modules/iam"
  environment        = "staging"
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider_url  = module.eks.oidc_provider_url
  kinesis_stream_arn = module.kinesis.stream_arn
  namespace          = "ums-staging"
  service_account    = "user-service"
  role_name          = "ums-user-service"
}

module "team_service_irsa" {
  source             = "../../modules/iam"
  environment        = "staging"
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider_url  = module.eks.oidc_provider_url
  kinesis_stream_arn = module.kinesis.stream_arn
  namespace          = "ums-staging"
  service_account    = "team-service"
  role_name          = "ums-team-service"
}

data "aws_caller_identity" "current" {}

variable "aws_region"       { type = string; default = "us-east-1" }
variable "ses_from_address" { type = string; default = "no-reply@ums.company.com" }

output "eks_cluster_name"    { value = module.eks.cluster_name }
output "rds_endpoint"        { value = module.rds.endpoint }
output "redis_endpoint"      { value = module.redis.primary_endpoint }
output "opensearch_endpoint" { value = module.opensearch.domain_endpoint }
output "kinesis_stream_name" { value = module.kinesis.stream_name }
output "auth_role_arn"       { value = module.auth_service_irsa.role_arn }
output "user_role_arn"       { value = module.user_service_irsa.role_arn }
output "team_role_arn"       { value = module.team_service_irsa.role_arn }
