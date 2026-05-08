variable "environment"    { type = string }
variable "vpc_id"         { type = string }
variable "subnet_ids"     { type = list(string) }
variable "instance_type"  { type = string; default = "t3.small.search" }
variable "instance_count" { type = number; default = 1 }
variable "allowed_sg_ids" { type = list(string); default = [] }

resource "aws_security_group" "opensearch" {
  name        = "ums-opensearch-${var.environment}"
  description = "Allow HTTPS to OpenSearch from Firehose and audit-query Lambda"
  vpc_id      = var.vpc_id

  ingress {
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = var.allowed_sg_ids
    description     = "HTTPS from EKS and Lambda"
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]   # Firehose does not support SG-based access
    description = "Firehose delivery"
  }

  tags = { Name = "ums-opensearch-sg-${var.environment}", Environment = var.environment }
}

resource "aws_opensearch_domain" "audit" {
  domain_name    = "ums-audit-${var.environment}"
  engine_version = "OpenSearch_2.11"

  cluster_config {
    instance_type          = var.instance_type
    instance_count         = var.instance_count
    zone_awareness_enabled = var.instance_count > 1
  }

  ebs_options {
    ebs_enabled = true
    volume_type = "gp3"
    volume_size = 50
    throughput  = 125
  }

  vpc_options {
    subnet_ids         = slice(var.subnet_ids, 0, var.instance_count)
    security_group_ids = [aws_security_group.opensearch.id]
  }

  encrypt_at_rest {
    enabled = true
  }

  node_to_node_encryption {
    enabled = true
  }

  domain_endpoint_options {
    enforce_https       = true
    tls_security_policy = "Policy-Min-TLS-1-2-2019-07"
  }

  advanced_security_options {
    enabled                        = true
    internal_user_database_enabled = false
    master_user_options {
      master_user_arn = aws_iam_role.opensearch_access.arn
    }
  }

  log_publishing_options {
    cloudwatch_log_group_arn = aws_cloudwatch_log_group.opensearch.arn
    log_type                 = "INDEX_SLOW_LOGS"
  }

  tags = { Environment = var.environment, ManagedBy = "terraform" }
}

# Index template for audit logs — applied after domain creation via null_resource
# (shown here as reference; use aws_opensearch_domain_policy for access control)
resource "aws_opensearch_domain_policy" "audit" {
  domain_name = aws_opensearch_domain.audit.domain_name

  access_policies = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { AWS = aws_iam_role.opensearch_access.arn }
        Action    = "es:*"
        Resource  = "${aws_opensearch_domain.audit.arn}/*"
      }
    ]
  })
}

resource "aws_iam_role" "opensearch_access" {
  name = "ums-opensearch-${var.environment}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "firehose.amazonaws.com" }
        Action    = "sts:AssumeRole"
      },
      {
        Effect    = "Allow"
        Principal = { Service = "lambda.amazonaws.com" }
        Action    = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_cloudwatch_log_group" "opensearch" {
  name              = "/ums/opensearch/${var.environment}"
  retention_in_days = 30
}

output "domain_endpoint" { value = aws_opensearch_domain.audit.endpoint }
output "domain_arn"      { value = aws_opensearch_domain.audit.arn }
output "access_role_arn" { value = aws_iam_role.opensearch_access.arn }
