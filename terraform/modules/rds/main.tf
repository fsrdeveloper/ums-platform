variable "environment"        { type = string }
variable "vpc_id"             { type = string }
variable "subnet_ids"         { type = list(string) }
variable "db_instance_class"  { type = string; default = "db.t3.medium" }
variable "db_name"            { type = string; default = "ums" }
variable "allowed_cidr_blocks" { type = list(string); default = [] }

# ── Security group ─────────────────────────────────────────────────────────────

resource "aws_security_group" "rds" {
  name        = "ums-rds-${var.environment}"
  description = "Allow PostgreSQL from EKS nodes"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = var.allowed_cidr_blocks
    description = "PostgreSQL from EKS"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "ums-rds-${var.environment}", Environment = var.environment }
}

# ── Subnet group ───────────────────────────────────────────────────────────────

resource "aws_db_subnet_group" "main" {
  name       = "ums-${var.environment}"
  subnet_ids = var.subnet_ids
  tags       = { Environment = var.environment }
}

# ── Parameter group ────────────────────────────────────────────────────────────

resource "aws_db_parameter_group" "postgres16" {
  name   = "ums-postgres16-${var.environment}"
  family = "postgres16"

  parameter {
    name  = "log_connections"
    value = "1"
  }
  parameter {
    name  = "log_disconnections"
    value = "1"
  }
  parameter {
    name  = "log_min_duration_statement"
    value = "1000" # log queries > 1s
  }
  parameter {
    name  = "shared_preload_libraries"
    value = "pg_stat_statements"
  }
}

# ── RDS instance ───────────────────────────────────────────────────────────────

resource "aws_db_instance" "main" {
  identifier        = "ums-postgres-${var.environment}"
  engine            = "postgres"
  engine_version    = "16.2"
  instance_class    = var.db_instance_class
  allocated_storage = 100
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = var.db_name
  username = "ums_admin"
  # Password managed via AWS Secrets Manager — not set here
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  parameter_group_name   = aws_db_parameter_group.postgres16.name

  # High availability
  multi_az = var.environment == "production"

  # Backups
  backup_retention_period = var.environment == "production" ? 30 : 7
  backup_window           = "03:00-04:00"
  maintenance_window      = "sun:04:00-sun:05:00"

  # Monitoring
  monitoring_interval = 60
  monitoring_role_arn = aws_iam_role.rds_monitoring.arn

  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]

  # Protection
  deletion_protection       = var.environment == "production"
  skip_final_snapshot       = var.environment != "production"
  final_snapshot_identifier = var.environment == "production" ? "ums-postgres-final-${var.environment}" : null

  performance_insights_enabled = true

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# ── IAM for Enhanced Monitoring ────────────────────────────────────────────────

resource "aws_iam_role" "rds_monitoring" {
  name = "ums-rds-monitoring-${var.environment}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

# ── Outputs ────────────────────────────────────────────────────────────────────

output "endpoint"          { value = aws_db_instance.main.endpoint }
output "port"              { value = aws_db_instance.main.port }
output "db_name"           { value = aws_db_instance.main.db_name }
output "security_group_id" { value = aws_security_group.rds.id }

# ── Read Replica (production only) ─────────────────────────────────────────────
# Routes read-heavy endpoints (GET /users, GET /teams) away from primary

resource "aws_db_instance" "read_replica" {
  count = var.environment == "production" ? 1 : 0

  identifier          = "ums-postgres-replica-${var.environment}"
  replicate_source_db = aws_db_instance.main.identifier
  instance_class      = var.db_instance_class
  storage_encrypted   = true
  skip_final_snapshot = true
  publicly_accessible = false

  vpc_security_group_ids = [aws_security_group.rds.id]
  parameter_group_name   = aws_db_parameter_group.postgres16.name

  monitoring_interval          = 60
  monitoring_role_arn          = aws_iam_role.rds_monitoring.arn
  performance_insights_enabled = true

  tags = {
    Environment = var.environment
    Role        = "read-replica"
    ManagedBy   = "terraform"
  }
}

output "read_replica_endpoint" {
  value = var.environment == "production" ? aws_db_instance.read_replica[0].endpoint : null
}
