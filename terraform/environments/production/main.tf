# Production Environment
# Main Terraform configuration for production deployment

terraform {
  required_version = ">= 1.5"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }

  # Configure remote state backend
  backend "s3" {
    bucket         = "mpc-terraform-state-production"
    key            = "production/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "mpc-terraform-locks-production"
    profile        = "mpc"
  }
}

# Configure AWS Provider
provider "aws" {
  region  = var.aws_region
  profile = "mpc"

  default_tags {
    tags = local.common_tags
  }
}

# Local values
locals {
  environment = "production"
  
  common_tags = {
    Environment = local.environment
    Project     = "mpc-api"
    ManagedBy   = "terraform"
    Owner       = "mpc-team"
  }
}

# VPC Module
module "vpc" {
  source = "../../modules/vpc"

  environment = local.environment
  vpc_cidr    = var.vpc_cidr
  az_count    = var.az_count

  common_tags = local.common_tags
}

# Security Module
module "security" {
  source = "../../modules/security"

  environment        = local.environment
  vpc_id            = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids

  # Redis configuration
  redis_node_type                    = var.redis_node_type
  redis_num_cache_nodes             = var.redis_num_cache_nodes
  redis_transit_encryption_enabled  = var.redis_transit_encryption_enabled
  redis_auth_token                  = var.redis_auth_token

  # SNS configuration
  create_sns_topic = var.create_sns_topic
  alarm_email     = var.alarm_email

  common_tags = local.common_tags
}

# ALB Module
module "alb" {
  source = "../../modules/alb"

  environment           = local.environment
  vpc_id               = module.vpc.vpc_id
  public_subnet_ids    = module.vpc.public_subnet_ids
  alb_security_group_id = module.security.alb_security_group_id

  certificate_arn             = var.certificate_arn
  health_check_path          = var.health_check_path
  enable_deletion_protection = var.enable_deletion_protection
  enable_waf                 = var.enable_waf
  alarm_actions             = var.create_sns_topic ? [module.security.sns_topic_arn] : []

  common_tags = local.common_tags
}

# RDS Module
module "rds" {
  source = "../../modules/rds"

  environment           = local.environment
  database_subnet_ids   = module.vpc.database_subnet_ids
  db_security_group_id  = module.security.rds_security_group_id

  database_name         = var.database_name
  database_username     = var.database_username
  engine_version        = var.rds_engine_version
  instance_class        = var.rds_instance_class
  allocated_storage     = var.rds_allocated_storage
  max_allocated_storage = var.rds_max_allocated_storage
  multi_az             = var.rds_multi_az
  deletion_protection   = var.rds_deletion_protection
  create_read_replica   = var.rds_create_read_replica
  alarm_actions        = var.create_sns_topic ? [module.security.sns_topic_arn] : []

  common_tags = local.common_tags
}

# ECS Module
module "ecs" {
  source = "../../modules/ecs"

  environment           = local.environment
  aws_region           = var.aws_region
  app_image            = var.app_image
  task_cpu             = var.ecs_task_cpu
  task_memory          = var.ecs_task_memory
  desired_count        = var.ecs_desired_count
  min_capacity         = var.ecs_min_capacity
  max_capacity         = var.ecs_max_capacity

  private_subnet_ids    = module.vpc.private_subnet_ids
  ecs_security_group_id = module.security.ecs_security_group_id
  target_group_arn     = module.alb.target_group_arn
  alb_listener_arn     = module.alb.https_listener_arn != null ? module.alb.https_listener_arn : module.alb.http_only_listener_arn

  database_endpoint = module.rds.database_endpoint
  database_name     = module.rds.database_name
  redis_endpoint    = module.security.redis_endpoint
  s3_bucket_name    = module.security.s3_bucket_name
  s3_bucket_arn     = module.security.s3_bucket_arn
  secrets_arn       = module.rds.secrets_manager_arn

  common_tags = local.common_tags
}

# Application Secrets in AWS Secrets Manager
resource "aws_secretsmanager_secret" "app_secrets" {
  name        = "${local.environment}/mpc/application"
  description = "Application secrets for MPC API"

  tags = local.common_tags
}

resource "aws_secretsmanager_secret_version" "app_secrets" {
  secret_id = aws_secretsmanager_secret.app_secrets.id
  secret_string = jsonencode({
    APP_KEY = var.app_key
  })
}

# Route53 DNS record (optional)
resource "aws_route53_record" "app" {
  count = var.domain_name != "" && var.hosted_zone_id != "" ? 1 : 0

  zone_id = var.hosted_zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = module.alb.alb_dns_name
    zone_id                = module.alb.alb_hosted_zone_id
    evaluate_target_health = true
  }
}
