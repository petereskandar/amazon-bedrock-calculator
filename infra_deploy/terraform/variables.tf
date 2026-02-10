variable "aws_region" {
  description = "AWS Region - MUST match AWS_REGION in .env file! All resources will be created in this region."
  type        = string
  # NO DEFAULT: must be set in terraform.tfvars (synced from .env by deploy-all script)
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "project_name" {
  description = "Project name used for resource naming"
  type        = string
  default     = "claude-chatbot"
}

# Networking - VPC esistente
variable "vpc_id" {
  description = "ID della VPC esistente"
  type        = string
}

variable "private_subnet_ids" {
  description = "Lista di subnet IDs private per ECS tasks"
  type        = list(string)
}

variable "public_subnet_ids" {
  description = "Lista di subnet IDs pubbliche per ALB (se ALB pubblico)"
  type        = list(string)
  default     = []
}

variable "alb_subnet_ids" {
  description = "Lista di subnet IDs per ALB (private per ALB interno)"
  type        = list(string)
}

# Security Groups esistenti
variable "alb_security_group_id" {
  description = "Security Group ID esistente per ALB"
  type        = string
}

variable "ecs_security_group_id" {
  description = "Security Group ID per ECS tasks (opzionale, verrà creato se non fornito)"
  type        = string
  default     = ""
}

# IAM Role esistente
variable "ecs_task_execution_role_name" {
  description = "Nome dell'IAM Role esistente (Maintainer) per ECS Task Execution"
  type        = string
  default     = "Maintainer"
}

# Bedrock Configuration
variable "knowledge_base_id" {
  description = "ID della Knowledge Base pre-esistente"
  type        = string
}

variable "guardrail_id" {
  description = "ID del Guardrail pre-esistente"
  type        = string
}

variable "model_id" {
  description = "Model ID per Claude Sonnet"
  type        = string
  default     = "eu.anthropic.claude-sonnet-4-5-20250929-v1:0"
}

# ECS Configuration
variable "backend_cpu" {
  description = "CPU units per backend task (256 = 0.25 vCPU)"
  type        = number
  default     = 512
}

variable "backend_memory" {
  description = "Memory in MB per backend task"
  type        = number
  default     = 1024
}

variable "backend_desired_count" {
  description = "Numero di task backend desiderati"
  type        = number
  default     = 2
}

variable "frontend_cpu" {
  description = "CPU units per frontend task"
  type        = number
  default     = 256
}

variable "frontend_memory" {
  description = "Memory in MB per frontend task"
  type        = number
  default     = 512
}

variable "frontend_desired_count" {
  description = "Numero di task frontend desiderati"
  type        = number
  default     = 2
}

# Container Images
variable "backend_image" {
  description = "URL completo immagine Docker backend (ECR)"
  type        = string
  default     = ""
}

variable "frontend_image" {
  description = "URL completo immagine Docker frontend (ECR)"
  type        = string
  default     = ""
}

# ALB Configuration
variable "alb_internal" {
  description = "Se true, ALB sarà interno"
  type        = bool
  default     = true
}

variable "enable_deletion_protection" {
  description = "Abilita protezione cancellazione per ALB"
  type        = bool
  default     = false
}

# ============================================================================
# Docker Build Configuration
# ============================================================================

variable "project_root" {
  description = "Path assoluto alla root del progetto (dove si trovano backend/ e frontend/). Esempio Windows: 'C:/Users/eskandar/git/amazon-bedrock-demo' - Linux: '/home/user/git/amazon-bedrock-demo'"
  type        = string
}

variable "is_windows" {
  description = "Se true, usa PowerShell per build Docker. Se false, usa bash"
  type        = bool
  default     = false
}
