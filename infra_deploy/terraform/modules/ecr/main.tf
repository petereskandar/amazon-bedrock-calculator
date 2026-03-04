# ============================================================================
# ECR Module - Repositories per Docker Images
# ============================================================================

resource "aws_ecr_repository" "backend" {
  name                 = "${var.project_name}-${var.environment}-backend"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = merge(var.tags, {
    Name = "${var.project_name}-${var.environment}-backend"
  })
}

resource "aws_ecr_repository" "frontend" {
  name                 = "${var.project_name}-${var.environment}-frontend"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = merge(var.tags, {
    Name = "${var.project_name}-${var.environment}-frontend"
  })
}

# Lifecycle policy per pulizia automatica immagini vecchie
resource "aws_ecr_lifecycle_policy" "backend" {
  repository = aws_ecr_repository.backend.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 10 images"
      selection = {
        tagStatus     = "any"
        countType     = "imageCountMoreThan"
        countNumber   = 10
      }
      action = {
        type = "expire"
      }
    }]
  })
}

resource "aws_ecr_lifecycle_policy" "frontend" {
  repository = aws_ecr_repository.frontend.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 10 images"
      selection = {
        tagStatus     = "any"
        countType     = "imageCountMoreThan"
        countNumber   = 10
      }
      action = {
        type = "expire"
      }
    }]
  })
}

# ============================================================================
# Docker Build & Push Automation
# ============================================================================

# Get AWS account ID and region
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Build e Push Backend Image
# NOTA: Disabilitato temporaneamente per Terraform 1.13
# Esegui manualmente: docker build + docker push
resource "null_resource" "backend_image" {
  count = 0  # Disabilitato
  
  # Trigger rebuild quando cambia il codice backend
  triggers = {
    docker_file   = filesha256("${var.project_root}/backend/Dockerfile")
    main_py       = filesha256("${var.project_root}/backend/main.py")
    requirements  = filesha256("${var.project_root}/backend/requirements.txt")
    bedrock_app   = filesha256("${var.project_root}/bedrock_claude_app.py")
    repo_url      = aws_ecr_repository.backend.repository_url
  }

  provisioner "local-exec" {
    command = <<-EOT
      $ErrorActionPreference = "Stop"
      Write-Host "ECR Login for Backend..." -ForegroundColor Yellow
      $password = aws ecr get-login-password --region ${data.aws_region.current.name}
      if ($LASTEXITCODE -ne 0) { Write-Error "Failed to get ECR password"; exit 1 }
      
      $password | docker login --username AWS --password-stdin ${data.aws_caller_identity.current.account_id}.dkr.ecr.${data.aws_region.current.name}.amazonaws.com
      if ($LASTEXITCODE -ne 0) { Write-Error "Docker login failed"; exit 1 }
      
      Write-Host "Building Backend Image..." -ForegroundColor Yellow
      Set-Location "${var.project_root}/backend"
      docker build --platform linux/amd64 -t ${aws_ecr_repository.backend.repository_url}:latest .
      if ($LASTEXITCODE -ne 0) { Write-Error "Docker build failed"; exit 1 }
      
      Write-Host "Tagging Backend Image..." -ForegroundColor Yellow
      docker tag ${aws_ecr_repository.backend.repository_url}:latest ${aws_ecr_repository.backend.repository_url}:${formatdate("YYYYMMDDHHmmss", timestamp())}
      
      Write-Host "Pushing Backend Image..." -ForegroundColor Yellow
      docker push ${aws_ecr_repository.backend.repository_url}:latest
      if ($LASTEXITCODE -ne 0) { Write-Error "Docker push failed"; exit 1 }
      docker push ${aws_ecr_repository.backend.repository_url}:${formatdate("YYYYMMDDHHmmss", timestamp())}
      if ($LASTEXITCODE -ne 0) { Write-Error "Docker push (timestamp) failed"; exit 1 }
      
      Write-Host "Backend image pushed successfully!" -ForegroundColor Green
    EOT

    interpreter = ["PowerShell", "-Command"]
  }

  depends_on = [aws_ecr_repository.backend]
}

# Build e Push Frontend Image
# NOTA: Disabilitato temporaneamente per Terraform 1.13
# Esegui manualmente: docker build + docker push
resource "null_resource" "frontend_image" {
  count = 0  # Disabilitato
  
  # Trigger rebuild quando cambia il codice frontend
  triggers = {
    docker_file  = filesha256("${var.project_root}/frontend/Dockerfile")
    nginx_conf   = filesha256("${var.project_root}/frontend/nginx.conf")
    package_json = filesha256("${var.project_root}/frontend/package.json")
    app_js       = filesha256("${var.project_root}/frontend/src/App.js")
    repo_url     = aws_ecr_repository.frontend.repository_url
  }

  provisioner "local-exec" {
    command = <<-EOT
      $ErrorActionPreference = "Stop"
      Write-Host "ECR Login for Frontend..." -ForegroundColor Yellow
      $password = aws ecr get-login-password --region ${data.aws_region.current.name}
      if ($LASTEXITCODE -ne 0) { Write-Error "Failed to get ECR password"; exit 1 }
      
      $password | docker login --username AWS --password-stdin ${data.aws_caller_identity.current.account_id}.dkr.ecr.${data.aws_region.current.name}.amazonaws.com
      if ($LASTEXITCODE -ne 0) { Write-Error "Docker login failed"; exit 1 }
      
      Write-Host "Building Frontend Image..." -ForegroundColor Yellow
      Set-Location "${var.project_root}/frontend"
      docker build --platform linux/amd64 -t ${aws_ecr_repository.frontend.repository_url}:latest .
      if ($LASTEXITCODE -ne 0) { Write-Error "Docker build failed"; exit 1 }
      
      Write-Host "Tagging Frontend Image..." -ForegroundColor Yellow
      docker tag ${aws_ecr_repository.frontend.repository_url}:latest ${aws_ecr_repository.frontend.repository_url}:${formatdate("YYYYMMDDHHmmss", timestamp())}
      
      Write-Host "Pushing Frontend Image..." -ForegroundColor Yellow
      docker push ${aws_ecr_repository.frontend.repository_url}:latest
      if ($LASTEXITCODE -ne 0) { Write-Error "Docker push failed"; exit 1 }
      docker push ${aws_ecr_repository.frontend.repository_url}:${formatdate("YYYYMMDDHHmmss", timestamp())}
      if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
      
      Write-Host "Frontend image pushed successfully!" -ForegroundColor Green
    EOT

    interpreter = ["PowerShell", "-Command"]
  }

  depends_on = [aws_ecr_repository.frontend]
}
