# ============================================================================
# Claude Chatbot Infrastructure - Main Configuration
# ============================================================================

locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
  }

  # Nome risorse con prefix
  name_prefix = "${var.project_name}-${var.environment}"
}

# ============================================================================
# Data Sources - Lookup risorse esistenti
# ============================================================================

# Lookup VPC esistente
data "aws_vpc" "main" {
  id = var.vpc_id
}

# Lookup Security Group ALB esistente
data "aws_security_group" "alb" {
  id = var.alb_security_group_id
}

# Lookup IAM Role esistente (Maintainer)
data "aws_iam_role" "ecs_task_execution" {
  name = var.ecs_task_execution_role_name
}

# ============================================================================
# Security Group per ECS Tasks
# ============================================================================

resource "aws_security_group" "ecs_tasks" {
  count       = var.ecs_security_group_id == "" ? 1 : 0
  name        = "${local.name_prefix}-ecs-tasks"
  description = "Security group per ECS tasks"
  vpc_id      = var.vpc_id

  # Consenti traffico in ingresso dall'ALB
  ingress {
    description     = "Allow traffic from ALB to backend"
    from_port       = 8000
    to_port         = 8000
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  ingress {
    description     = "Allow traffic from ALB to frontend"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  # Consenti comunicazione interna tra task ECS (opzionale)
  ingress {
    description = "Allow inter-task communication"
    from_port   = 0
    to_port     = 65535
    protocol    = "tcp"
    self        = true
  }

  # Consenti tutto il traffico in uscita
  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-ecs-tasks"
  })
}

locals {
  ecs_security_group_id = var.ecs_security_group_id != "" ? var.ecs_security_group_id : aws_security_group.ecs_tasks[0].id
}

# ============================================================================
# Modules
# ============================================================================

# ECR Repositories per Docker images + Build Automation
module "ecr" {
  source = "./modules/ecr"

  project_name = var.project_name
  environment  = var.environment
  
  # Docker Build Configuration
  project_root = var.project_root
  is_windows   = var.is_windows
  
  tags         = local.common_tags
}

# Application Load Balancer
module "alb" {
  source = "./modules/alb"

  project_name       = var.project_name
  environment        = var.environment
  vpc_id             = var.vpc_id
  subnet_ids         = var.alb_subnet_ids
  security_group_ids = [var.alb_security_group_id]
  internal           = var.alb_internal
  
  enable_deletion_protection = var.enable_deletion_protection

  tags = local.common_tags
}

# ECS Cluster, Services, Task Definitions
module "ecs" {
  source = "./modules/ecs"

  project_name = var.project_name
  environment  = var.environment
  aws_region   = var.aws_region

  # Networking
  vpc_id             = var.vpc_id
  private_subnet_ids = var.private_subnet_ids
  security_group_ids = [local.ecs_security_group_id]

  # IAM
  ecs_task_execution_role_arn = data.aws_iam_role.ecs_task_execution.arn
  ecs_task_role_arn           = data.aws_iam_role.ecs_task_execution.arn # Usa stesso role per task

  # Backend Configuration
  backend_image         = var.backend_image != "" ? var.backend_image : module.ecr.backend_repository_url
  backend_cpu           = var.backend_cpu
  backend_memory        = var.backend_memory
  backend_desired_count = var.backend_desired_count
  backend_target_group_arn = module.alb.backend_target_group_arn

  # Frontend Configuration
  frontend_image         = var.frontend_image != "" ? var.frontend_image : module.ecr.frontend_repository_url
  frontend_cpu           = var.frontend_cpu
  frontend_memory        = var.frontend_memory
  frontend_desired_count = var.frontend_desired_count
  frontend_target_group_arn = module.alb.frontend_target_group_arn

  # Bedrock Environment Variables
  knowledge_base_id = var.knowledge_base_id
  guardrail_id      = var.guardrail_id
  model_id          = var.model_id

  tags = local.common_tags

  depends_on = [module.alb]
}
