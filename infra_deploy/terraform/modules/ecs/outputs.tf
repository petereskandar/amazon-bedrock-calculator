output "cluster_id" {
  description = "ID del cluster ECS"
  value       = aws_ecs_cluster.main.id
}

output "cluster_name" {
  description = "Nome del cluster ECS"
  value       = aws_ecs_cluster.main.name
}

output "cluster_arn" {
  description = "ARN del cluster ECS"
  value       = aws_ecs_cluster.main.arn
}

output "backend_service_name" {
  description = "Nome del servizio ECS backend"
  value       = aws_ecs_service.backend.name
}

output "backend_service_id" {
  description = "ID del servizio ECS backend"
  value       = aws_ecs_service.backend.id
}

output "frontend_service_name" {
  description = "Nome del servizio ECS frontend"
  value       = aws_ecs_service.frontend.name
}

output "frontend_service_id" {
  description = "ID del servizio ECS frontend"
  value       = aws_ecs_service.frontend.id
}

output "backend_task_definition_arn" {
  description = "ARN della task definition backend"
  value       = aws_ecs_task_definition.backend.arn
}

output "frontend_task_definition_arn" {
  description = "ARN della task definition frontend"
  value       = aws_ecs_task_definition.frontend.arn
}

output "backend_log_group" {
  description = "CloudWatch Log Group backend"
  value       = aws_cloudwatch_log_group.backend.name
}

output "frontend_log_group" {
  description = "CloudWatch Log Group frontend"
  value       = aws_cloudwatch_log_group.frontend.name
}
