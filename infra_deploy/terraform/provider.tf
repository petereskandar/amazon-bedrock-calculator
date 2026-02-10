provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "claude-chatbot"
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}
