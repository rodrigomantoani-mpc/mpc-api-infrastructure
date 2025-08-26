#!/bin/bash

# MPC API Infrastructure Deployment Script
# Deploys the infrastructure and application to AWS

set -e

# Configuration
ENVIRONMENT=${1:-production}
AWS_REGION=${2:-us-east-1}
AWS_PROFILE=${3:-mpc}
APP_KEY=${4:-}
ALARM_EMAIL=${5:-}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "=========================================="
echo "MPC API Infrastructure Deployment"
echo "=========================================="
echo "Environment: ${ENVIRONMENT}"
echo "AWS Region: ${AWS_REGION}"
echo "AWS Profile: ${AWS_PROFILE}"
echo "Project Root: ${PROJECT_ROOT}"
echo ""

# Check prerequisites
echo "Checking prerequisites..."

# Check if required tools are installed
for cmd in aws terraform docker gh; do
    if ! command -v $cmd &> /dev/null; then
        echo "Error: $cmd is not installed. Please install it first."
        exit 1
    fi
done

# Check if AWS profile exists
if ! aws configure list-profiles | grep -q "^${AWS_PROFILE}$"; then
    echo "Error: AWS profile '${AWS_PROFILE}' not found. Please configure it first."
    exit 1
fi

# Check if required environment variables are set for production
if [ "$ENVIRONMENT" = "production" ]; then
    if [ -z "$APP_KEY" ]; then
        echo "Error: APP_KEY is required for production deployment"
        echo "Usage: $0 production us-east-1 mpc <APP_KEY> [ALARM_EMAIL]"
        exit 1
    fi
fi

echo "Prerequisites check passed!"
echo ""

# Setup Terraform backend
echo "Setting up Terraform backend..."
"${SCRIPT_DIR}/setup-terraform-backend.sh" "$ENVIRONMENT" "$AWS_REGION" "$AWS_PROFILE"
echo ""

# Get AWS account ID for ECR
echo "Getting AWS account information..."
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile "$AWS_PROFILE")
ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
ECR_REPOSITORY="$ENVIRONMENT-mpc-api"
IMAGE_TAG="$ENVIRONMENT-$(date +%Y%m%d-%H%M%S)"

echo "AWS Account ID: $AWS_ACCOUNT_ID"
echo "ECR Registry: $ECR_REGISTRY"
echo "ECR Repository: $ECR_REPOSITORY"
echo "Image Tag: $IMAGE_TAG"
echo ""

# Create ECR repository if it doesn't exist
echo "Creating ECR repository if it doesn't exist..."
aws ecr describe-repositories --repository-names "$ECR_REPOSITORY" --profile "$AWS_PROFILE" --region "$AWS_REGION" 2>/dev/null || \
aws ecr create-repository --repository-name "$ECR_REPOSITORY" --profile "$AWS_PROFILE" --region "$AWS_REGION"
echo ""

# Build and push Docker image
echo "Building and pushing Docker image..."
cd "$PROJECT_ROOT"

# Login to ECR
aws ecr get-login-password --region "$AWS_REGION" --profile "$AWS_PROFILE" | \
    docker login --username AWS --password-stdin "$ECR_REGISTRY"

# Build image
echo "Building Docker image..."
docker build -f docker/Dockerfile -t "$ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG" .
docker tag "$ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG" "$ECR_REGISTRY/$ECR_REPOSITORY:latest"

# Push image
echo "Pushing Docker image..."
docker push "$ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG"
docker push "$ECR_REGISTRY/$ECR_REPOSITORY:latest"

echo "Docker image pushed successfully!"
echo ""

# Deploy infrastructure with Terraform
echo "Deploying infrastructure with Terraform..."
cd "$PROJECT_ROOT/terraform/environments/$ENVIRONMENT"

# Initialize Terraform
echo "Initializing Terraform..."
terraform init

# Plan deployment
echo "Planning Terraform deployment..."
terraform plan \
    -var="app_image=$ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG" \
    -var="app_key=$APP_KEY" \
    $(if [ -n "$ALARM_EMAIL" ]; then echo "-var=alarm_email=$ALARM_EMAIL"; fi) \
    -out=tfplan

# Apply deployment
echo "Applying Terraform deployment..."
terraform apply tfplan

# Get outputs
echo "Getting Terraform outputs..."
ALB_DNS_NAME=$(terraform output -raw alb_dns_name)
ECR_REPO_URL=$(terraform output -raw ecr_repository_url)
ECS_CLUSTER_NAME=$(terraform output -raw ecs_cluster_name)
ECS_SERVICE_NAME=$(terraform output -raw ecs_service_name)

echo ""
echo "=========================================="
echo "Deployment Summary"
echo "=========================================="
echo "Environment: $ENVIRONMENT"
echo "Docker Image: $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG"
echo "Application URL: https://$ALB_DNS_NAME"
echo "ECS Cluster: $ECS_CLUSTER_NAME"
echo "ECS Service: $ECS_SERVICE_NAME"
echo ""

# Wait for ECS service to stabilize
echo "Waiting for ECS service to stabilize..."
aws ecs wait services-stable \
    --cluster "$ECS_CLUSTER_NAME" \
    --services "$ECS_SERVICE_NAME" \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION"

echo "ECS service is stable!"
echo ""

# Run database migrations
echo "Running database migrations..."
TASK_DEFINITION=$(aws ecs describe-task-definition \
    --task-definition "$ENVIRONMENT-mpc-api" \
    --query 'taskDefinition.taskDefinitionArn' \
    --output text \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION")

SERVICE_INFO=$(aws ecs describe-services \
    --cluster "$ECS_CLUSTER_NAME" \
    --services "$ECS_SERVICE_NAME" \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION")

SUBNET_IDS=$(echo "$SERVICE_INFO" | jq -r '.services[0].networkConfiguration.awsvpcConfiguration.subnets | join(",")')
SECURITY_GROUPS=$(echo "$SERVICE_INFO" | jq -r '.services[0].networkConfiguration.awsvpcConfiguration.securityGroups | join(",")')

# Run migration task
MIGRATION_TASK=$(aws ecs run-task \
    --cluster "$ECS_CLUSTER_NAME" \
    --task-definition "$TASK_DEFINITION" \
    --launch-type FARGATE \
    --network-configuration "awsvpcConfiguration={subnets=[$SUBNET_IDS],securityGroups=[$SECURITY_GROUPS],assignPublicIp=DISABLED}" \
    --overrides '{
        "containerOverrides": [{
            "name": "mpc-api",
            "command": ["php", "artisan", "migrate", "--force"]
        }]
    }' \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION" \
    --query 'tasks[0].taskArn' \
    --output text)

echo "Migration task started: $MIGRATION_TASK"
echo "Waiting for migration to complete..."

aws ecs wait tasks-stopped \
    --cluster "$ECS_CLUSTER_NAME" \
    --tasks "$MIGRATION_TASK" \
    --profile "$AWS_PROFILE" \
    --region "$AWS_REGION"

echo "Database migrations completed!"
echo ""

# Health check
echo "Performing health check..."
for i in {1..10}; do
    if curl -f -s "https://$ALB_DNS_NAME/health" > /dev/null; then
        echo "✅ Health check passed!"
        break
    else
        echo "⏳ Health check attempt $i/10 failed, retrying in 30 seconds..."
        sleep 30
    fi
done

echo ""
echo "=========================================="
echo "🎉 Deployment Completed Successfully!"
echo "=========================================="
echo "Application is now available at: https://$ALB_DNS_NAME"
echo ""
echo "Next steps:"
echo "1. Configure your DNS to point to the ALB"
echo "2. Set up SSL certificate in ACM if needed"
echo "3. Configure monitoring and alerting"
echo "4. Set up backup and disaster recovery"
echo ""
echo "For troubleshooting, check:"
echo "- ECS service logs in CloudWatch"
echo "- ALB target group health"
echo "- RDS connectivity"
echo "=========================================="
