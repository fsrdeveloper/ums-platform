variable "opensearch_domain_arn" { type = string; default = "" }
variable "audit_bucket_arn"    { type = string; default = "" }
variable "environment"  { type = string }
variable "stream_name"  { type = string }
variable "shard_count"  { type = number; default = 0 } # 0 = ON_DEMAND
variable "retention_hours" { type = number; default = 168 } # 7 days

resource "aws_kinesis_stream" "domain_events" {
  name             = "${var.stream_name}-${var.environment}"
  retention_period = var.retention_hours

  stream_mode_details {
    stream_mode = var.shard_count == 0 ? "ON_DEMAND" : "PROVISIONED"
  }

  shard_count = var.shard_count == 0 ? null : var.shard_count

  encryption_type = "KMS"
  kms_key_id      = "alias/aws/kinesis"

  tags = {
    Environment = var.environment
    Service     = "ums"
    ManagedBy   = "terraform"
  }
}

# Firehose → OpenSearch
resource "aws_kinesis_firehose_delivery_stream" "audit_opensearch" {
  name        = "ums-audit-opensearch-${var.environment}"
  destination = "opensearch"

  kinesis_source_configuration {
    kinesis_stream_arn = aws_kinesis_stream.domain_events.arn
    role_arn           = aws_iam_role.firehose.arn
  }

  opensearch_configuration {
    domain_arn            = var.opensearch_domain_arn
    role_arn              = aws_iam_role.firehose.arn
    index_name            = "ums-audit"
    index_rotation_period = "OneMonth"
    buffering_interval    = 60
    buffering_size        = 5

    s3_backup_mode = "AllDocuments"

    s3_configuration {
      role_arn           = aws_iam_role.firehose.arn
      bucket_arn         = var.audit_bucket_arn
      prefix             = "audit/opensearch-backup/"
      compression_format = "GZIP"
    }
  }
}

# Firehose → S3 (Parquet archival)
resource "aws_kinesis_firehose_delivery_stream" "audit_s3" {
  name        = "ums-audit-s3-${var.environment}"
  destination = "extended_s3"

  kinesis_source_configuration {
    kinesis_stream_arn = aws_kinesis_stream.domain_events.arn
    role_arn           = aws_iam_role.firehose.arn
  }

  extended_s3_configuration {
    role_arn            = aws_iam_role.firehose.arn
    bucket_arn          = var.audit_bucket_arn
    prefix              = "audit/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"
    error_output_prefix = "audit-errors/"
    buffering_interval  = 300
    buffering_size      = 128
    compression_format  = "UNCOMPRESSED"

    data_format_conversion_configuration {
      enabled = true
      output_format_configuration {
        serializer {
          parquet_ser_de {}
        }
      }
      input_format_configuration {
        deserializer {
          open_x_json_ser_de {}
        }
      }
      schema_configuration {
        database_name = "ums_audit"
        table_name    = "events"
        role_arn      = aws_iam_role.firehose.arn
      }
    }
  }
}

resource "aws_iam_role" "firehose" {
  name = "ums-firehose-${var.environment}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "firehose.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

output "stream_arn"  { value = aws_kinesis_stream.domain_events.arn }
output "stream_name" { value = aws_kinesis_stream.domain_events.name }
