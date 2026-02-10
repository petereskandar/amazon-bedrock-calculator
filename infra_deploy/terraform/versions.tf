terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Opzionale: Backend S3 per lo state
  # backend "s3" {
  #   bucket         = "your-terraform-state-bucket"
  #   key            = "claude-chatbot/terraform.tfstate"
  #   region         = "eu-central-1"
  #   encrypt        = true
  #   dynamodb_table = "terraform-state-lock"
  # }
}
