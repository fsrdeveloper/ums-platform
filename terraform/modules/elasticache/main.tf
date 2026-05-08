variable "environment"     { type = string }
variable "vpc_id"          { type = string }
variable "subnet_ids"      { type = list(string) }
variable "node_type"       { type = string; default = "cache.t3.micro" }
variable "num_cache_nodes" { type = number; default = 1 }
variable "allowed_sg_ids"  { type = list(string); default = [] }

resource "aws_security_group" "redis" {
  name        = "ums-redis-${var.environment}"
  description = "Allow Redis from EKS nodes"
  vpc_id      = var.vpc_id

  ingress {
    from_port       = 6379
    to_port         = 6379
    protocol        = "tcp"
    security_groups = var.allowed_sg_ids
    description     = "Redis from EKS"
  }

  tags = { Name = "ums-redis-sg-${var.environment}", Environment = var.environment }
}

resource "aws_elasticache_subnet_group" "main" {
  name       = "ums-redis-${var.environment}"
  subnet_ids = var.subnet_ids
}

resource "aws_elasticache_parameter_group" "redis7" {
  name   = "ums-redis7-${var.environment}"
  family = "redis7"

  parameter {
    name  = "maxmemory-policy"
    value = "allkeys-lru"
  }
}

resource "aws_elasticache_replication_group" "main" {
  replication_group_id = "ums-redis-${var.environment}"
  description          = "UMS Redis cluster — sessions, cache, rate limiting"

  node_type               = var.node_type
  num_cache_clusters      = var.environment == "production" ? 2 : 1
  port                    = 6379
  parameter_group_name    = aws_elasticache_parameter_group.redis7.name
  subnet_group_name       = aws_elasticache_subnet_group.main.name
  security_group_ids      = [aws_security_group.redis.id]

  automatic_failover_enabled = var.environment == "production"
  multi_az_enabled           = var.environment == "production"

  at_rest_encryption_enabled = true
  transit_encryption_enabled = true
  auth_token_enabled         = true

  # Password managed via Secrets Manager
  auth_token = random_password.redis_auth.result

  snapshot_retention_limit = var.environment == "production" ? 7 : 1
  snapshot_window          = "04:00-05:00"
  maintenance_window       = "sun:05:00-sun:06:00"

  tags = { Environment = var.environment, ManagedBy = "terraform" }
}

resource "random_password" "redis_auth" {
  length  = 32
  special = false
}

# Store auth token in Secrets Manager
resource "aws_secretsmanager_secret" "redis_auth" {
  name                    = "ums/redis/${var.environment}/auth-token"
  recovery_window_in_days = var.environment == "production" ? 30 : 0
}

resource "aws_secretsmanager_secret_version" "redis_auth" {
  secret_id     = aws_secretsmanager_secret.redis_auth.id
  secret_string = random_password.redis_auth.result
}

output "primary_endpoint"    { value = aws_elasticache_replication_group.main.primary_endpoint_address }
output "port"                { value = 6379 }
output "security_group_id"   { value = aws_security_group.redis.id }
output "auth_secret_arn"     { value = aws_secretsmanager_secret.redis_auth.arn }
