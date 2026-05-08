variable "environment"       { type = string }
variable "oidc_provider_arn"  { type = string }
variable "oidc_provider_url"  { type = string }
variable "kinesis_stream_arn" { type = string }
variable "namespace"          { type = string; default = "ums-prod" }
variable "service_account"    { type = string }
variable "role_name"          { type = string }

# IRSA – binds a K8s ServiceAccount to an IAM role
resource "aws_iam_role" "service" {
  name = "${var.role_name}-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = var.oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${var.oidc_provider_url}:sub" = "system:serviceaccount:${var.namespace}:${var.service_account}"
          "${var.oidc_provider_url}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

# Auth service: Kinesis put access only (least privilege)
resource "aws_iam_role_policy" "auth_kinesis" {
  name = "auth-kinesis-put"
  role = aws_iam_role.service.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "KinesisPut"
        Effect = "Allow"
        Action = [
          "kinesis:PutRecord",
          "kinesis:PutRecords",
          "kinesis:DescribeStream"
        ]
        Resource = var.kinesis_stream_arn
      },
      {
        Sid    = "KMSEncrypt"
        Effect = "Allow"
        Action = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "kinesis.${var.environment}.amazonaws.com"
          }
        }
      }
    ]
  })
}

output "role_arn" { value = aws_iam_role.service.arn }
