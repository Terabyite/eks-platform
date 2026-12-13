terraform {
  required_providers {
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