variable "opensearch_endpoint" { type = string; default = "" }
variable "environment"         { type = string }
variable "kinesis_stream_arn"  { type = string }
variable "kinesis_stream_name" { type = string }
variable "audit_table_name"    { type = string }
variable "ses_from_address"    { type = string }
variable "ecr_registry"        { type = string }

# ── Email Notification Lambda ─────────────────────────────────────────────────

resource "aws_lambda_function" "email_notification" {
  function_name = "ums-email-notification-${var.environment}"
  role          = aws_iam_role.email_lambda.arn
  package_type  = "Image"
  image_uri     = "${var.ecr_registry}/ums/email-notification:latest"

  # Go Lambda – tiny memory footprint, fast cold start
  memory_size = 128
  timeout     = 30

  environment {
    variables = {
      AWS_REGION       = "us-east-1"
      SES_FROM_ADDRESS = var.ses_from_address
      LOG_LEVEL        = var.environment == "production" ? "info" : "debug"
    }
  }

  tracing_config {
    mode = "Active" # AWS X-Ray
  }

  tags = {
    Environment = var.environment
    Service     = "email-notification"
    Runtime     = "go"
  }
}

resource "aws_lambda_event_source_mapping" "email_kinesis" {
  event_source_arn              = var.kinesis_stream_arn
  function_name                 = aws_lambda_function.email_notification.arn
  starting_position             = "LATEST"
  batch_size                    = 100
  bisect_batch_on_function_error = true   # splits batch on failure to isolate bad records
  parallelization_factor        = 1

  filter_criteria {
    filter {
      # Only trigger on events this function cares about
      pattern = jsonencode({
        data = {
          eventType = ["USER_REGISTERED", "USER_SUSPENDED"]
        }
      })
    }
  }

  destination_config {
    on_failure {
      destination_arn = aws_sqs_queue.email_dlq.arn
    }
  }
}

resource "aws_sqs_queue" "email_dlq" {
  name                      = "ums-email-notification-dlq-${var.environment}"
  message_retention_seconds = 1209600 # 14 days
  tags = {
    Environment = var.environment
  }
}

# ── Audit Processor Lambda ────────────────────────────────────────────────────

resource "aws_lambda_function" "audit_processor" {
  function_name = "ums-audit-processor-${var.environment}"
  role          = aws_iam_role.audit_lambda.arn
  package_type  = "Image"
  image_uri     = "${var.ecr_registry}/ums/audit-processor:latest"

  memory_size = 256   # slightly more for DynamoDB batch writes
  timeout     = 60

  environment {
    variables = {
      AWS_REGION       = "us-east-1"
      AUDIT_TABLE_NAME      = var.audit_table_name
      OPENSEARCH_ENDPOINT  = var.opensearch_endpoint
      OPENSEARCH_INDEX     = "ums-audit"
    }
  }

  tracing_config {
    mode = "Active"
  }

  tags = {
    Environment = var.environment
    Service     = "audit-processor"
    Runtime     = "go"
  }
}

resource "aws_lambda_event_source_mapping" "audit_kinesis" {
  event_source_arn              = var.kinesis_stream_arn
  function_name                 = aws_lambda_function.audit_processor.arn
  starting_position             = "TRIM_HORIZON"  # process all events from beginning
  batch_size                    = 500
  bisect_batch_on_function_error = true
  parallelization_factor        = 2               # 2 concurrent consumers per shard

  destination_config {
    on_failure {
      destination_arn = aws_sqs_queue.audit_dlq.arn
    }
  }
}

resource "aws_sqs_queue" "audit_dlq" {
  name                      = "ums-audit-processor-dlq-${var.environment}"
  message_retention_seconds = 1209600
}

# DynamoDB audit table with GSI for event-type queries
resource "aws_dynamodb_table" "audit" {
  name         = var.audit_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "PK"
  range_key    = "SK"

  attribute {
    name = "PK"
    type = "S"
  }
  attribute {
    name = "SK"
    type = "S"
  }
  attribute {
    name = "eventType"
    type = "S"
  }
  attribute {
    name = "eventTimestamp"
    type = "S"
  }

  global_secondary_index {
    name            = "EventTypeIndex"
    hash_key        = "eventType"
    range_key       = "eventTimestamp"
    projection_type = "ALL"
  }

  ttl {
    attribute_name = "ttl"
    enabled        = true
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled = true
  }

  tags = {
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# ── IAM Roles ─────────────────────────────────────────────────────────────────

resource "aws_iam_role" "email_lambda" {
  name = "ums-email-lambda-${var.environment}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "lambda.amazonaws.com" },
      Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy" "email_lambda_policy" {
  role = aws_iam_role.email_lambda.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "Kinesis", Effect = "Allow",
        Action = ["kinesis:GetRecords", "kinesis:GetShardIterator",
                  "kinesis:DescribeStream", "kinesis:ListStreams"],
        Resource = var.kinesis_stream_arn },
      { Sid = "SES", Effect = "Allow",
        Action = ["ses:SendEmail", "ses:SendRawEmail"],
        Resource = "*" },
      { Sid = "SQS", Effect = "Allow",
        Action = ["sqs:SendMessage"],
        Resource = aws_sqs_queue.email_dlq.arn },
      { Sid = "Logs", Effect = "Allow",
        Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"],
        Resource = "arn:aws:logs:*:*:*" },
      { Sid = "XRay", Effect = "Allow",
        Action = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"],
        Resource = "*" },
    ]
  })
}

resource "aws_iam_role" "audit_lambda" {
  name = "ums-audit-lambda-${var.environment}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "lambda.amazonaws.com" },
      Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy" "audit_lambda_policy" {
  role = aws_iam_role.audit_lambda.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "Kinesis", Effect = "Allow",
        Action = ["kinesis:GetRecords", "kinesis:GetShardIterator",
                  "kinesis:DescribeStream", "kinesis:ListStreams"],
        Resource = var.kinesis_stream_arn },
      { Sid = "DynamoDB", Effect = "Allow",
        Action = ["dynamodb:PutItem", "dynamodb:BatchWriteItem", "dynamodb:GetItem"],
        Resource = [aws_dynamodb_table.audit.arn,
                    "${aws_dynamodb_table.audit.arn}/index/*"] },
      { Sid = "SQS", Effect = "Allow",
        Action = ["sqs:SendMessage"],
        Resource = aws_sqs_queue.audit_dlq.arn },
      { Sid = "Logs", Effect = "Allow",
        Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"],
        Resource = "arn:aws:logs:*:*:*" },
      { Sid = "XRay", Effect = "Allow",
        Action = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"],
        Resource = "*" },
    ]
  })
}

output "email_lambda_name"    { value = aws_lambda_function.email_notification.function_name }
output "audit_lambda_name"    { value = aws_lambda_function.audit_processor.function_name }
output "audit_table_name"     { value = aws_dynamodb_table.audit.name }
output "audit_dlq_arn"        { value = aws_sqs_queue.audit_dlq.arn }
output "email_dlq_arn"        { value = aws_sqs_queue.email_dlq.arn }
