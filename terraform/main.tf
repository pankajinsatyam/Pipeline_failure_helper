# Terraform settings: versions, and where the state file ("notebook") is kept.
terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }

  # Bucket, key and region are passed in by the GitHub Actions workflow.
  backend "s3" {
    use_lockfile = true # stops two runs changing the state together
  }
}

provider "aws" {
  region = var.aws_region
}

# Gives us the AWS account number, used in permissions.
data "aws_caller_identity" "current" {}
