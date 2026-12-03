terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Remote state: the team shares ONE state file, stored in S3.
  backend "s3" {
    key          = "capstone-2/terraform.tfstate"
    region       = "us-west-2"
    use_lockfile = true # S3-native locking: two people cannot apply at the same time
  }
}

provider "aws" {
  region = "us-west-2"

  default_tags {
    tags = {
      Team    = var.team
      Project = "capstone-2"
    }
  }
}
