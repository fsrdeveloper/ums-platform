variable "environment"       { type = string }
variable "oidc_provider_arn"  { type = string }
variable "oidc_provider_url"  { type = string }

# ── Secrets Manager secrets (values set manually or via CI after first deploy) ──

resource "aws_secretsmanager_secret" "auth_service" {
  name                    = "ums/auth-service/${var.environment}"
  description             = "Auth Service runtime secrets"
  recovery_window_in_days = var.environment == "production" ? 30 : 0

  tags = {
    Environment = var.environment
    Service     = "auth-service"
    ManagedBy   = "terraform"
  }
}

resource "aws_secretsmanager_secret" "user_service" {
  name                    = "ums/user-service/${var.environment}"
  description             = "User Service runtime secrets"
  recovery_window_in_days = var.environment == "production" ? 30 : 0

  tags = {
    Environment = var.environment
    Service     = "user-service"
    ManagedBy   = "terraform"
  }
}

# Enable automatic rotation for JWT secret every 90 days
resource "aws_secretsmanager_secret_rotation" "jwt_rotation" {
  count               = var.environment == "production" ? 1 : 0
  secret_id           = aws_secretsmanager_secret.auth_service.id
  rotation_lambda_arn = var.jwt_rotation_lambda_arn
  rotation_rules {
    automatically_after_days = 90
  }
}

# ── IAM role for External Secrets Operator ──

resource "aws_iam_role" "external_secrets" {
  name = "ums-external-secrets-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = { Federated = var.oidc_provider_arn }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${var.oidc_provider_url}:sub" = "system:serviceaccount:external-secrets:external-secrets-sa"
          "${var.oidc_provider_url}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "external_secrets_read" {
  name = "secrets-read"
  role = aws_iam_role.external_secrets.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadSecrets"
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = [
          aws_secretsmanager_secret.auth_service.arn,
          aws_secretsmanager_secret.user_service.arn,
        ]
      },
      {
        Sid      = "KMSDecrypt"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:DescribeKey"]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "secretsmanager.${var.environment}.amazonaws.com"
          }
        }
      }
    ]
  })
}

variable "jwt_rotation_lambda_arn" {
  type    = string
  default = ""
}

output "auth_service_secret_arn"    { value = aws_secretsmanager_secret.auth_service.arn }
output "user_service_secret_arn"    { value = aws_secretsmanager_secret.user_service.arn }
output "external_secrets_role_arn"  { value = aws_iam_role.external_secrets.arn }
