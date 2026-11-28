terraform {
  required_version = "~> 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.23.0, < 7.0.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "3.3.0"
    }
  }
}

provider "aws" {
  region              = "eu-north-1"
  profile             = "aws-project-prod"
  allowed_account_ids = [var.production_account_id]

  default_tags {
    tags = {
      Project     = "deployment-project"
      Environment = "prod"
      ManagedBy   = "Terraform"
    }
  }
}

data "aws_caller_identity" "current" {}

output "aws_account_id" {
  description = "AWS account targeted by this configuration."
  value       = data.aws_caller_identity.current.account_id
}

variable "production_account_id" {
  description = "Dedicated AWS account ID for production."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.production_account_id)) && var.production_account_id != "245361883993"
    error_message = "Production requires a twelve-digit account ID distinct from staging."
  }
}
