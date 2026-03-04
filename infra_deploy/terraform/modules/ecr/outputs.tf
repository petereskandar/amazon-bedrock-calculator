output "backend_repository_url" {
  description = "URL del repository ECR backend"
  value       = aws_ecr_repository.backend.repository_url
}

output "backend_repository_arn" {
  description = "ARN del repository ECR backend"
  value       = aws_ecr_repository.backend.arn
}

output "frontend_repository_url" {
  description = "URL del repository ECR frontend"
  value       = aws_ecr_repository.frontend.repository_url
}

output "frontend_repository_arn" {
  description = "ARN del repository ECR frontend"
  value       = aws_ecr_repository.frontend.arn
}

# Output disabilitati perché null_resource ha count = 0
# output "backend_image_built" {
#   description = "Timestamp dell'ultima build backend"
#   value       = null_resource.backend_image.id
# }

# output "frontend_image_built" {
#   description = "Timestamp dell'ultima build frontend"
#   value       = null_resource.frontend_image.id
# }
