# MPC API Infrastructure

Modern, scalable infrastructure for the MPC API application using Infrastructure as Code (IaC) and AWS best practices.

## 🏗️ Architecture Overview

This infrastructure setup provides a production-ready, scalable deployment for the Laravel MPC API application:

- **🐳 Container Orchestration**: AWS ECS with Fargate for serverless container management
- **🗄️ Database**: AWS RDS MySQL with Multi-AZ deployment and automated backups
- **⚡ Caching**: AWS ElastiCache Redis for session and application caching
- **🔄 Load Balancing**: Application Load Balancer with SSL termination and WAF
- **📊 Monitoring**: CloudWatch alarms, VPC Flow Logs, and SNS notifications
- **🚀 CI/CD**: GitHub Actions with automated builds and deployments
- **🔒 Security**: VPC with private subnets, security groups, IAM roles with least privilege
- **📦 Storage**: S3 for file storage, ECR for container images
- **🔐 Secrets Management**: AWS Secrets Manager for database credentials and app secrets

## 📁 Project Structure

```
mpc-api-infrastructure/
├── terraform/
│   ├── environments/
│   │   └── production/          # Production environment configuration
│   │       ├── main.tf          # Main Terraform configuration
│   │       ├── variables.tf     # Environment variables
│   │       └── outputs.tf       # Infrastructure outputs
│   └── modules/
│       ├── vpc/                 # VPC, subnets, NAT gateways
│       ├── security/            # Security groups, ECR, S3, Redis
│       ├── alb/                 # Application Load Balancer, WAF
│       ├── rds/                 # RDS MySQL database
│       └── ecs/                 # ECS cluster, services, tasks
├── docker/
│   ├── Dockerfile               # Multi-stage Docker build
│   ├── php.ini                  # PHP configuration
│   ├── nginx.conf               # Nginx main configuration
│   ├── default.conf             # Nginx server configuration
│   └── supervisord.conf         # Process supervisor configuration
├── .github/workflows/
│   └── deploy.yml               # CI/CD pipeline
├── scripts/
│   ├── setup-terraform-backend.sh  # Setup S3 backend
│   └── deploy.sh                # Manual deployment script
└── docs/                        # Additional documentation
```

## 🛠️ Prerequisites

Before deploying, ensure you have:

### Required Tools
- **AWS CLI** >= 2.0 configured with `mpc` profile
- **Terraform** >= 1.5
- **Docker** >= 20.10
- **GitHub CLI** (gh) authenticated as `rodrigomantoani-mpc`
- **jq** for JSON parsing (used in deployment scripts)

### AWS Configuration
1. Configure AWS profile:
```bash
aws configure --profile mpc
# Enter your AWS Access Key ID, Secret, Region (us-east-1), and output format (json)
```

2. Verify AWS access:
```bash
aws sts get-caller-identity --profile mpc
```

### GitHub Authentication
Switch to the correct GitHub user:
```bash
gh auth switch -u rodrigomantoani-mpc
```

## 🚀 Quick Start

### 1. Clone and Initialize Repository

```bash
# Clone the repository
git clone <repository-url>
cd mpc-api-infrastructure

# Initialize git (if not cloned)
git init
git add .
git commit -m "Initial infrastructure setup"
```

### 2. Setup Terraform Backend

```bash
# Setup S3 backend for Terraform state
./scripts/setup-terraform-backend.sh production us-east-1 mpc
```

### 3. Generate Application Key

```bash
# Generate Laravel application key
php -r "echo base64_encode(random_bytes(32)) . PHP_EOL;"
```

### 4. Deploy Infrastructure

```bash
# Deploy using the automated script
./scripts/deploy.sh production us-east-1 mpc <YOUR_APP_KEY> <YOUR_EMAIL>

# Or deploy manually
cd terraform/environments/production
terraform init
terraform plan -var="app_key=<YOUR_APP_KEY>"
terraform apply
```

## 🌍 Environments

### Production Environment
- **Availability**: Multi-AZ deployment across 3 availability zones
- **Compute**: ECS Fargate with auto-scaling (2-20 tasks)
- **Database**: RDS MySQL 8.0 with read replica and automated backups
- **Caching**: ElastiCache Redis with encryption
- **Security**: WAF enabled, all traffic encrypted
- **Monitoring**: CloudWatch alarms and SNS notifications

### Environment Configuration

Each environment can be customized through Terraform variables:

| Variable | Default | Description |
|----------|---------|-------------|
| `vpc_cidr` | `10.0.0.0/16` | VPC CIDR block |
| `az_count` | `3` | Number of availability zones |
| `ecs_desired_count` | `3` | Desired number of ECS tasks |
| `rds_instance_class` | `db.t3.medium` | RDS instance size |
| `redis_node_type` | `cache.t3.medium` | Redis node type |

## 🔧 Configuration

### Environment Variables

The application uses these environment variables (managed via AWS Secrets Manager):

```bash
# Application
APP_KEY=<base64-encoded-32-byte-key>
APP_ENV=production
LOG_CHANNEL=stderr

# Database (auto-configured)
DB_HOST=<rds-endpoint>
DB_PORT=3306
DB_DATABASE=mpc_api
DB_USERNAME=<from-secrets>
DB_PASSWORD=<from-secrets>

# Cache (auto-configured)
REDIS_HOST=<elasticache-endpoint>
REDIS_PORT=6379

# Storage (auto-configured)
AWS_S3_BUCKET=<s3-bucket-name>
AWS_DEFAULT_REGION=us-east-1
```

### GitHub Secrets

Configure these secrets in your GitHub repository:

| Secret | Description |
|--------|-------------|
| `AWS_ACCESS_KEY_ID` | AWS access key for deployments |
| `AWS_SECRET_ACCESS_KEY` | AWS secret key for deployments |
| `LARAVEL_APP_KEY` | Laravel application key |
| `ALARM_EMAIL` | Email for CloudWatch alarms |
| `SLACK_WEBHOOK_URL` | Slack webhook for notifications (optional) |

## 🔒 Security Features

### Network Security
- **VPC Isolation**: All resources in private subnets
- **Security Groups**: Restrictive rules allowing only necessary traffic
- **NAT Gateways**: Secure outbound internet access for private resources
- **VPC Flow Logs**: Network traffic monitoring

### Data Protection
- **Encryption at Rest**: RDS, S3, and ElastiCache encrypted
- **Encryption in Transit**: TLS/SSL for all communications
- **Secrets Management**: AWS Secrets Manager for sensitive data
- **WAF Protection**: Application firewall with rate limiting

### Access Control
- **IAM Roles**: Least privilege access for all AWS services
- **No Hardcoded Credentials**: All secrets managed securely
- **Container Security**: Non-root user, minimal attack surface

## 📊 Monitoring and Alerting

### CloudWatch Alarms
- **ECS Service Health**: CPU, memory, and task count monitoring
- **RDS Performance**: CPU, connections, and memory monitoring
- **ALB Health**: Response times, error rates, and target health
- **Cost Monitoring**: Billing alerts for unexpected costs

### Logging
- **Application Logs**: Centralized in CloudWatch Logs
- **Infrastructure Logs**: VPC Flow Logs, ALB access logs
- **Container Logs**: All container output captured

### Notifications
- **SNS Topics**: Email notifications for critical alerts
- **Slack Integration**: Deployment notifications (optional)

## 🚀 CI/CD Pipeline

The GitHub Actions workflow automatically:

1. **Validates** Terraform code
2. **Builds** Docker image
3. **Pushes** to ECR
4. **Deploys** infrastructure
5. **Updates** ECS service
6. **Runs** database migrations
7. **Sends** notifications

### Deployment Triggers
- **Production**: Push to `main` branch
- **Development**: Push to `develop` branch
- **Validation**: Pull requests to `main`

## 📋 Operations

### Scaling
```bash
# Scale ECS service
aws ecs update-service \
  --cluster production-mpc-cluster \
  --service production-mpc-api-service \
  --desired-count 5 \
  --profile mpc

# Scale RDS (requires restart)
# Update instance_class in Terraform and apply
```

### Maintenance
```bash
# View ECS service status
aws ecs describe-services \
  --cluster production-mpc-cluster \
  --services production-mpc-api-service \
  --profile mpc

# View RDS status
aws rds describe-db-instances \
  --db-instance-identifier production-mpc-database \
  --profile mpc

# View logs
aws logs tail /ecs/production-mpc-api --follow --profile mpc
```

### Database Operations
```bash
# Run migrations
aws ecs run-task \
  --cluster production-mpc-cluster \
  --task-definition production-mpc-api \
  --launch-type FARGATE \
  --overrides '{"containerOverrides":[{"name":"mpc-api","command":["php","artisan","migrate"]}]}' \
  --profile mpc

# Access database (through bastion if enabled)
mysql -h <rds-endpoint> -u mpc_admin -p mpc_api
```

## 🔧 Troubleshooting

### Common Issues

**ECS Service Won't Start**
- Check CloudWatch logs: `/ecs/production-mpc-api`
- Verify security groups allow traffic
- Check task definition resource limits

**Database Connection Issues**
- Verify security groups allow port 3306
- Check RDS endpoint in Secrets Manager
- Ensure subnets have proper routing

**Load Balancer Issues**
- Check target group health
- Verify health check endpoint `/health`
- Review ALB logs in S3 (if enabled)

### Useful Commands
```bash
# Get infrastructure outputs
cd terraform/environments/production
terraform output

# Check ECS service events
aws ecs describe-services \
  --cluster production-mpc-cluster \
  --services production-mpc-api-service \
  --query 'services[0].events' \
  --profile mpc

# View task definition
aws ecs describe-task-definition \
  --task-definition production-mpc-api \
  --profile mpc
```

## 💰 Cost Optimization

### Resource Sizing
- **Development**: Use smaller instances (`t3.micro`, `db.t3.micro`)
- **Production**: Right-size based on actual usage patterns
- **Auto Scaling**: Configure appropriate scaling policies

### Cost Monitoring
- Enable AWS Cost Explorer
- Set up billing alarms
- Review monthly cost reports
- Use AWS Trusted Advisor recommendations

## 🔄 Disaster Recovery

### Backup Strategy
- **RDS**: Automated daily backups (7-day retention)
- **S3**: Versioning enabled with lifecycle policies
- **Code**: Git repository with multiple copies

### Recovery Procedures
1. **Infrastructure**: Redeploy using Terraform
2. **Database**: Restore from RDS snapshot
3. **Application**: Deploy latest container image
4. **DNS**: Update Route53 records if needed

## 📚 Additional Resources

- [AWS ECS Best Practices](https://docs.aws.amazon.com/AmazonECS/latest/bestpracticesguide/)
- [Terraform AWS Provider Documentation](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [Laravel Deployment Guide](https://laravel.com/docs/deployment)
- [Docker Best Practices](https://docs.docker.com/develop/dev-best-practices/)

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch: `git checkout -b feature/new-feature`
3. Test your changes in a development environment
4. Submit a pull request with detailed description

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 🆘 Support

For infrastructure issues:
1. Check CloudWatch logs and alarms
2. Review AWS service health dashboard
3. Contact the DevOps team through Slack
4. Create an issue in this repository

---

**Built with ❤️ for scalable, secure Laravel deployments on AWS**
