terraform {
  required_providers {
    helm = {
      source = "hashicorp/helm"
      version = "~> 2.17"
    }
    aws = {
        source = "hashicorp/aws"
        version = "~> 5.0"
    }
  }
}

locals {
  region = "eu-west-1"
}

provider "aws" {
    region = local.region  
}