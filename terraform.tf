terraform {
  backend "s3" {
    bucket       = "terraform-state-storage-rxhul"
    key          = "prod/network/terraform.tfstate"
    encrypt      = true
    region       = "ap-southeast-2"
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "ap-southeast-2"
}