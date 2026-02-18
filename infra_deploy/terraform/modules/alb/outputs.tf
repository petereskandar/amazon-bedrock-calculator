output "alb_id" {
  description = "ID dell'Application Load Balancer"
  value       = aws_lb.main.id
}

output "alb_arn" {
  description = "ARN dell'Application Load Balancer"
  value       = aws_lb.main.arn
}

output "alb_dns_name" {
  description = "DNS name dell'ALB"
  value       = aws_lb.main.dns_name
}

output "alb_zone_id" {
  description = "Zone ID dell'ALB per Route53"
  value       = aws_lb.main.zone_id
}

output "backend_target_group_arn" {
  description = "ARN del Target Group backend"
  value       = aws_lb_target_group.backend.arn
}

output "frontend_target_group_arn" {
  description = "ARN del Target Group frontend"
  value       = aws_lb_target_group.frontend.arn
}

output "http_listener_arn" {
  description = "ARN dell'HTTP listener"
  value       = aws_lb_listener.http.arn
}
