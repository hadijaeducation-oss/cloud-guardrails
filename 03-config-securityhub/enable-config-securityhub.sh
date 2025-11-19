#!/bin/bash
set -e

REGION="us-east-1”
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET="config-logs-$ACCOUNT_ID"

echo "=== Enabling AWS Config & Security Hub ==="
echo "REGION: $REGION"
echo "ACCOUNT: $ACCOUNT_ID"

# --- CREATE S3 BUCKET IF MISSING ---
if aws s3 ls "s3://$BUCKET" 2>&1 | grep -q 'NoSuchBucket'; then
    echo "Bucket does not exist. Creating..."
    aws s3api create-bucket \
        --bucket $BUCKET \
        --region $REGION \
        --create-bucket-configuration LocationConstraint=$REGION
else
    echo "Bucket already exists: $BUCKET"
fi

# --- ENABLE AWS CONFIG (NO ROLE CREATION NEEDED) ---
aws configservice put-configuration-recorder --configuration-recorder "{
    \"name\": \"default\",
    \"roleARN\": \"arn:aws:iam::$ACCOUNT_ID:role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig\",
    \"recordingGroup\": {
        \"allSupported\": true,
        \"includeGlobalResourceTypes\": true
    }
}"

aws configservice put-delivery-channel --delivery-channel "{
    \"name\": \"default\",
    \"s3BucketName\": \"$BUCKET\"
}"

aws configservice start-configuration-recorder \
    --configuration-recorder-name default

echo "=== AWS Config Enabled ==="

# --- ENABLE SECURITY HUB ---
echo "=== Enabling Security Hub ==="
aws securityhub enable-security-hub --region $REGION || echo "Security Hub already enabled"

# --- SECURITY HUB STANDARDS JSON ---
cat > /tmp/securityhub-standards.json <<EOF
[
  {
    "StandardsArn": "arn:aws:securityhub:$REGION::standards/aws-foundational-security-best-practices/v/1.0.0"
  },
  {
    "StandardsArn": "arn:aws:securityhub:$REGION::standards/cis-aws-foundations-benchmark/v/1.2.0"
  }
]
EOF

# --- ENABLE STANDARDS ---
aws securityhub batch-enable-standards \
  --region $REGION \
  --standards-subscription-requests file:///tmp/securityhub-standards.json \
  || echo "Standards already enabled"

echo "=== DONE ==="
