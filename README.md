# terraform-ec2-app-stack

A complete Terraform project to deploy a Dockerized app on an EC2 instance with MySQL, RAM disk, automated DB backups to S3, CloudWatch monitoring, and auto-updating ECR container.

## 🔧 Features
- EC2 with Docker + MySQL (optimized with RAM disk)
- ARM-compatible ECR app container auto-updated
- DB backups to S3 every hour
- Cleanup of old S3 backups (>12hrs)
- CloudWatch custom metrics + alert if DB > 3GB

## 📦 Requirements
- AWS CLI configured (`aws configure`)
- Terraform installed
- Your own ECR repo and S3 bucket

## 🚀 Usage

```bash
terraform init
terraform apply
```

Edit `user_data.sh` and replace:
- `<your-ecr-url>`
- `"your-db-backup-bucket"`

## 📊 Metrics in CloudWatch
- `RAMWriteMB`
- `RAMWriteLatencyMS`
- `DBSizeMB`

CloudWatch Alarm recommended for:
- DBSizeMB > 3072 (i.e., 3GB)