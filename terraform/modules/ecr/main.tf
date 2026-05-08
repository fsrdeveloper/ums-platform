variable "services" {
  type        = list(string)
  description = "List of service names to create ECR repos for"
  default     = ["auth-service", "user-service", "team-service", "api-gateway", "email-notification", "audit-query"]
}

resource "aws_ecr_repository" "services" {
  for_each             = toset(var.services)
  name                 = "ums/${each.value}"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true   # Automatic vulnerability scanning on every push
  }

  encryption_configuration {
    encryption_type = "KMS"
  }

  tags = { ManagedBy = "terraform" }
}

# Lifecycle policy — keep last 20 images per repo, auto-expire untagged after 1 day
resource "aws_ecr_lifecycle_policy" "cleanup" {
  for_each   = aws_ecr_repository.services
  repository = each.value.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after 1 day"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep last 20 tagged images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["v", "sha-"]
          countType     = "imageCountMoreThan"
          countNumber   = 20
        }
        action = { type = "expire" }
      }
    ]
  })
}

output "repository_urls" {
  value = { for name, repo in aws_ecr_repository.services : name => repo.repository_url }
}

output "registry_id" {
  value = values(aws_ecr_repository.services)[0].registry_id
}
