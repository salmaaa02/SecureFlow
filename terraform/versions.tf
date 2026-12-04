terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Remote state recommended for real use (encrypted S3 + native locking):
  # backend "s3" {
  #   bucket       = "<state-bucket>"
  #   key          = "secureflow/terraform.tfstate"
  #   region       = "eu-west-3"
  #   encrypt      = true
  #   use_lockfile = true
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "secureflow"
      ManagedBy = "terraform"
      Owner     = var.owner
    }
  }
}
