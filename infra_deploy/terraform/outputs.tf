output "alb_dns_name" {
  description = "DNS name dell'Application Load Balancer"
  value       = module.alb.alb_dns_name
}

output "alb_zone_id" {
  description = "Zone ID dell'ALB per Route53"
  value       = module.alb.alb_zone_id
}

output "backend_ecr_repository_url" {
  description = "URL del repository ECR per backend"
  value       = module.ecr.backend_repository_url
}

output "frontend_ecr_repository_url" {
  description = "URL del repository ECR per frontend"
  value       = module.ecr.frontend_repository_url
}

output "ecs_cluster_name" {
  description = "Nome del cluster ECS"
  value       = module.ecs.cluster_name
}

output "backend_service_name" {
  description = "Nome del servizio ECS backend"
  value       = module.ecs.backend_service_name
}

output "frontend_service_name" {
  description = "Nome del servizio ECS frontend"
  value       = module.ecs.frontend_service_name
}

output "cloudwatch_log_group_backend" {
  description = "CloudWatch Log Group per backend"
  value       = module.ecs.backend_log_group
}

output "cloudwatch_log_group_frontend" {
  description = "CloudWatch Log Group per frontend"
  value       = module.ecs.frontend_log_group
}

output "backend_target_group_arn" {
  description = "ARN del Target Group backend"
  value       = module.alb.backend_target_group_arn
}

output "frontend_target_group_arn" {
  description = "ARN del Target Group frontend"
  value       = module.alb.frontend_target_group_arn
}
