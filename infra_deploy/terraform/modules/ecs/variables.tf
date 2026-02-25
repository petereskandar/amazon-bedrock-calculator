variable "project_name" {
  description = "Project name"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "aws_region" {
  description = "AWS Region"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for ECS tasks"
  type        = list(string)
}

variable "security_group_ids" {
  description = "Security group IDs for ECS tasks"
  type        = list(string)
}

variable "ecs_task_execution_role_arn" {
  description = "IAM Role ARN for ECS Task Execution (Maintainer)"
  type        = string
}

variable "ecs_task_role_arn" {
  description = "IAM Role ARN for ECS Task (Maintainer)"
  type        = string
}

# Backend Configuration
variable "backend_image" {
  description = "Docker image URL for backend"
  type        = string
}

variable "backend_cpu" {
  description = "CPU units for backend task"
  type        = number
  default     = 512
}

variable "backend_memory" {
  description = "Memory in MB for backend task"
  type        = number
  default     = 1024
}

variable "backend_desired_count" {
  description = "Desired count of backend tasks"
  type        = number
  default     = 2
}

variable "backend_target_group_arn" {
  description = "Target Group ARN for backend service"
  type        = string
}

# Frontend Configuration
variable "frontend_image" {
  description = "Docker image URL for frontend"
  type        = string
}

variable "frontend_cpu" {
  description = "CPU units for frontend task"
  type        = number
  default     = 256
}

variable "frontend_memory" {
  description = "Memory in MB for frontend task"
  type        = number
  default     = 512
}

variable "frontend_desired_count" {
  description = "Desired count of frontend tasks"
  type        = number
  default     = 2
}

variable "frontend_target_group_arn" {
  description = "Target Group ARN for frontend service"
  type        = string
}

# Bedrock Configuration
variable "knowledge_base_id" {
  description = "Knowledge Base ID"
  type        = string
}

variable "guardrail_id" {
  description = "Guardrail ID"
  type        = string
}

variable "model_id" {
  description = "Model ID for Claude Sonnet"
  type        = string
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
