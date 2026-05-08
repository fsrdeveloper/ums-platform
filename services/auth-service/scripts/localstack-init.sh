#!/bin/bash
echo "Initialising LocalStack resources..."

aws --endpoint-url=http://localhost:4566 kinesis create-stream \
  --stream-name ums-domain-events \
  --stream-mode-details StreamMode=ON_DEMAND \
  --region us-east-1

aws --endpoint-url=http://localhost:4566 s3 mb s3://ums-audit-local --region us-east-1

echo "LocalStack resources ready."
