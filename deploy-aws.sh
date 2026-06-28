#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/Library/Python/3.9/bin:$PATH"

if ! command -v aws >/dev/null 2>&1; then
  echo "AWS CLI is not installed. Run: python3 -m pip install --user awscli" >&2
  exit 1
fi

REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-west-2}}"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
BUCKET="weekend-five-${ACCOUNT_ID}-${REGION}"

echo "Deploying to s3://${BUCKET} in ${REGION}"

if ! aws s3api head-bucket --bucket "${BUCKET}" >/dev/null 2>&1; then
  if [ "${REGION}" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "${BUCKET}" --region "${REGION}"
  else
    aws s3api create-bucket \
      --bucket "${BUCKET}" \
      --region "${REGION}" \
      --create-bucket-configuration LocationConstraint="${REGION}"
  fi
fi

aws s3api put-public-access-block \
  --bucket "${BUCKET}" \
  --public-access-block-configuration \
  "BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false"

aws s3api put-bucket-website \
  --bucket "${BUCKET}" \
  --website-configuration file://aws-website.json

POLICY_FILE="$(mktemp)"
cat > "${POLICY_FILE}" <<JSON
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "PublicReadGetObject",
      "Effect": "Allow",
      "Principal": "*",
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::${BUCKET}/*"
    }
  ]
}
JSON

aws s3api put-bucket-policy --bucket "${BUCKET}" --policy "file://${POLICY_FILE}"
rm -f "${POLICY_FILE}"

aws s3 sync . "s3://${BUCKET}" \
  --delete \
  --exclude ".git/*" \
  --exclude ".DS_Store" \
  --exclude "deploy-aws.sh" \
  --exclude "aws-website.json"

echo
echo "Live URL:"
echo "http://${BUCKET}.s3-website-${REGION}.amazonaws.com"
