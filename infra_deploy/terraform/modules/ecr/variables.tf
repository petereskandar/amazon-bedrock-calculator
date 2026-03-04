variable "project_name" {
  description = "Project name"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "project_root" {
  description = "Path assoluto alla root del progetto (dove si trovano backend/ e frontend/)"
  type        = string
}

variable "is_windows" {
  description = "Se true, usa PowerShell per local-exec. Se false, usa bash"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
