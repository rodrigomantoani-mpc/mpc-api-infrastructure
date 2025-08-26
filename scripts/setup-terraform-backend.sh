#!/bin/bash

# Setup Terraform Backend Script
# Creates S3 bucket and DynamoDB table for Terraform state management

set -e

# Configuration
ENVIRONMENT=${1:-production}
AWS_REGION=${2:-us-east-1}
AWS_PROFILE=${3:-mpc}

BUCKET_NAME="mpc-terraform-state-${ENVIRONMENT}"
DYNAMODB_TABLE="mpc-terraform-locks-${ENVIRONMENT}"

echo "Setting up Terraform backend for environment: ${ENVIRONMENT}"
echo "AWS Region: ${AWS_REGION}"
echo "AWS Profile: ${AWS_PROFILE}"

# Check if AWS CLI is installed
if ! command -v aws &> /dev/null; then
    echo "AWS CLI is not installed. Please install it first."
    exit 1
fi

# Check if AWS profile exists
if ! aws configure list-profiles | grep -q "^${AWS_PROFILE}$"; then
    echo "AWS profile '${AWS_PROFILE}' not found. Please configure it first."
    exit 1
fi

# Create S3 bucket for Terraform state
echo "Creating S3 bucket: ${BUCKET_NAME}"
if aws s3api head-bucket --bucket "${BUCKET_NAME}" --profile "${AWS_PROFILE}" 2>/dev/null; then
    echo "S3 bucket ${BUCKET_NAME} already exists"
else
    aws s3api create-bucket \
        --bucket "${BUCKET_NAME}" \
        --region "${AWS_REGION}" \
        --profile "${AWS_PROFILE}" \
        $(if [ "${AWS_REGION}" != "us-east-1" ]; then echo "--create-bucket-configuration LocationConstraint=${AWS_REGION}"; fi)
    
    # Enable versioning
    aws s3api put-bucket-versioning \
        --bucket "${BUCKET_NAME}" \
        --versioning-configuration Status=Enabled \
        --profile "${AWS_PROFILE}"
    
    # Enable server-side encryption
    aws s3api put-bucket-encryption \
        --bucket "${BUCKET_NAME}" \
        --server-side-encryption-configuration '{
            "Rules": [{
                "ApplyServerSideEncryptionByDefault": {
                    "SSEAlgorithm": "AES256"
                }
            }]
        }' \
        --profile "${AWS_PROFILE}"
    
    # Block public access
    aws s3api put-public-access-block \
        --bucket "${BUCKET_NAME}" \
        --public-access-block-configuration \
            BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true \
        --profile "${AWS_PROFILE}"
    
    echo "S3 bucket ${BUCKET_NAME} created successfully"
fi

# Create DynamoDB table for state locking
echo "Creating DynamoDB table: ${DYNAMODB_TABLE}"
if aws dynamodb describe-table --table-name "${DYNAMODB_TABLE}" --profile "${AWS_PROFILE}" 2>/dev/null; then
    echo "DynamoDB table ${DYNAMODB_TABLE} already exists"
else
    aws dynamodb create-table \
        --table-name "${DYNAMODB_TABLE}" \
        --attribute-definitions AttributeName=LockID,AttributeType=S \
        --key-schema AttributeName=LockID,KeyType=HASH \
        --provisioned-throughput ReadCapacityUnits=5,WriteCapacityUnits=5 \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}"
    
    # Wait for table to be created
    echo "Waiting for DynamoDB table to be created..."
    aws dynamodb wait table-exists \
        --table-name "${DYNAMODB_TABLE}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}"
    
    echo "DynamoDB table ${DYNAMODB_TABLE} created successfully"
fi

echo "Terraform backend setup completed successfully!"
echo ""
echo "Backend configuration:"
echo "  Bucket: ${BUCKET_NAME}"
echo "  DynamoDB Table: ${DYNAMODB_TABLE}"
echo "  Region: ${AWS_REGION}"
echo ""
echo "You can now run terraform init in the ${ENVIRONMENT} environment."
