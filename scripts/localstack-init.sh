#!/bin/bash
# localstack-init.sh
# Runs inside LocalStack on startup.
# Creates all AWS resources the platform needs locally.

set -e

echo "=== Initialising LocalStack resources ==="

AWS_CMD="aws --endpoint-url=http://localhost:4566 --region us-east-1"

# ── Kinesis Data Streams ──────────────────────────────────────────────────────
echo "Creating Kinesis stream: ums-domain-events"
$AWS_CMD kinesis create-stream \
  --stream-name ums-domain-events \
  --stream-mode-details StreamMode=ON_DEMAND

# Wait for stream to become ACTIVE
echo "Waiting for Kinesis stream to be ACTIVE..."
for i in $(seq 1 30); do
  STATUS=$($AWS_CMD kinesis describe-stream-summary \
    --stream-name ums-domain-events \
    --query 'StreamDescriptionSummary.StreamStatus' \
    --output text 2>/dev/null || echo "CREATING")
  [ "$STATUS" = "ACTIVE" ] && break
  echo "  Stream status: $STATUS (attempt $i/30)"
  sleep 2
done
echo "Kinesis stream ACTIVE"

# ── S3 Buckets ────────────────────────────────────────────────────────────────
echo "Creating S3 bucket: ums-audit-local"
$AWS_CMD s3 mb s3://ums-audit-local

# ── SES (email) ───────────────────────────────────────────────────────────────
echo "Verifying SES sender identity"
$AWS_CMD ses verify-email-identity \
  --email-address no-reply@ums.company.com

# ── SQS (Lambda DLQs) ────────────────────────────────────────────────────────
echo "Creating SQS DLQ: ums-email-notification-dlq"
$AWS_CMD sqs create-queue \
  --queue-name ums-email-notification-dlq

echo "Creating SQS DLQ: ums-audit-query-dlq"
$AWS_CMD sqs create-queue \
  --queue-name ums-audit-query-dlq

# ── OpenSearch index ─────────────────────────────────────────────────────────
# Wait for OpenSearch to be ready, then create audit index
echo "Waiting for OpenSearch..."
for i in $(seq 1 30); do
  if curl -sf http://opensearch:9200/_cluster/health > /dev/null 2>&1; then
    echo "OpenSearch ready"
    break
  fi
  echo "  OpenSearch not ready yet (attempt $i/30)"
  sleep 5
done

echo "Creating OpenSearch audit index"
curl -sf -X PUT "http://opensearch:9200/ums-audit" \
  -H "Content-Type: application/json" \
  -d '{
    "settings": { "number_of_shards": 1, "number_of_replicas": 0 },
    "mappings": {
      "properties": {
        "userId":         { "type": "keyword" },
        "eventType":      { "type": "keyword" },
        "source":         { "type": "keyword" },
        "eventTimestamp": { "type": "date" },
        "processedAt":    { "type": "date" },
        "payload":        { "type": "object", "enabled": false }
      }
    }
  }' || echo "Index may already exist — continuing"

echo "=== LocalStack initialisation complete ==="
