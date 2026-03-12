# ============================================================================
# Complete Deployment Script - One Command Deploy (PowerShell)
# ============================================================================
# Questo script automatizza l'intero processo di deployment:
# 1. Crea repository ECR con Terraform
# 2. Build e push Docker images
# 3. Deploy ECS Cluster, Services e ALB
# ============================================================================

$ErrorActionPreference = "Stop"

# Configuration
$TerraformCmd = "tf_113"  # Change to "tf_113" if using older version

# ============================================================================
# Helper Functions
# ============================================================================
function Write-Header {
    param([string]$Message)
    Write-Host "`n═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host $Message -ForegroundColor Cyan
    Write-Host "═══════════════════════════════════════════════════════════════`n" -ForegroundColor Cyan
}

function Write-Phase {
    param([string]$Message)
    Write-Host "`n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" -ForegroundColor Blue
    Write-Host $Message -ForegroundColor Blue
    Write-Host "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━`n" -ForegroundColor Blue
}

function Write-SuccessMsg {
    param([string]$Message)
    Write-Host "✓ $Message" -ForegroundColor Green
}

function Write-ErrorMsg {
    param([string]$Message)
    Write-Host "✗ $Message" -ForegroundColor Red
}

function Write-InfoMsg {
    param([string]$Message)
    Write-Host "ℹ $Message" -ForegroundColor Yellow
}

# ============================================================================
# Pre-flight Checks
# ============================================================================
Write-Header "🚀 AWS ECS Fargate Complete Deployment"

Write-Host "Pre-flight checks...`n" -ForegroundColor Yellow

# Check if we're in the right directory
if (-not (Test-Path "terraform")) {
    Write-ErrorMsg "Error: Must run from infra_deploy/ directory"
    Write-InfoMsg "Run: cd infra_deploy; .\deploy-all.ps1"
    exit 1
}

# Check required tools
Write-InfoMsg "Checking required tools..."

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-ErrorMsg "Docker not found. Please install Docker Desktop."
    exit 1
}
Write-SuccessMsg "Docker found"

if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
    Write-ErrorMsg "AWS CLI not found. Please install AWS CLI."
    exit 1
}
Write-SuccessMsg "AWS CLI found"

if (-not (Get-Command $TerraformCmd -ErrorAction SilentlyContinue)) {
    Write-ErrorMsg "Terraform not found. Please install Terraform."
    exit 1
}
Write-SuccessMsg "Terraform found"

if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    Write-ErrorMsg "Python 3 not found. Please install Python 3."
    exit 1
}
Write-SuccessMsg "Python 3 found"

# Check Docker is running
try {
    docker ps | Out-Null
    Write-SuccessMsg "Docker daemon running"
} catch {
    Write-ErrorMsg "Docker daemon not running. Please start Docker Desktop."
    exit 1
}

# Check AWS credentials
try {
    aws sts get-caller-identity | Out-Null
    Write-SuccessMsg "AWS credentials configured"
} catch {
    Write-ErrorMsg "AWS credentials not configured. Run 'aws configure'."
    exit 1
}

# Check terraform.tfvars exists
if (-not (Test-Path "terraform/terraform.tfvars")) {
    Write-ErrorMsg "terraform/terraform.tfvars not found"
    Write-InfoMsg "Copy terraform.tfvars.example and configure it:"
    Write-InfoMsg "  cd terraform"
    Write-InfoMsg "  cp terraform.tfvars.example terraform.tfvars"
    Write-InfoMsg "  notepad terraform.tfvars"
    exit 1
}
Write-SuccessMsg "terraform.tfvars found"

# ============================================================================
# PHASE 0: Configuration Validation (.env and Prerequisites)
# ============================================================================
Write-InfoMsg "Validating configuration files..."

# Check if .env file exists
$EnvFile = "../.env"
if (-not (Test-Path $EnvFile)) {
    Write-ErrorMsg ".env file not found in project root!"
    Write-Host ""
    Write-Host "REQUISITI MANCANTI:" -ForegroundColor Yellow
    Write-Host "  1. Crea il file .env nella root del progetto"
    Write-Host "  2. Copia il contenuto da .env.example"
    Write-Host "  3. Configura i seguenti parametri obbligatori:"
    Write-Host ""
    Write-Host "     MODEL_ID=         " -NoNewline -ForegroundColor Yellow
    Write-Host "es: eu.anthropic.claude-sonnet-4-5-20250929-v1:0"
    Write-Host "     GUARDRAIL_ID=     " -NoNewline -ForegroundColor Yellow
    Write-Host "es: ifdyuyzhup0s (DEVE essere già creato su AWS)"
    Write-Host "     GITLAB_REPO_URL=  " -NoNewline -ForegroundColor Yellow
    Write-Host "URL del repository da indicizzare"
    Write-Host ""
    Write-Host "NOTA:" -NoNewline -ForegroundColor Yellow
    Write-Host " Il Guardrail DEVE essere creato PRIMA nella console AWS Bedrock"
    Write-Host "      Console AWS → Bedrock → Guardrails → Create Guardrail"
    Write-Host ""
    Write-InfoMsg "Dopo aver creato il .env, rilancia questo script"
    exit 1
}
Write-SuccessMsg ".env file found"

# Load .env file
$envVars = @{}
Get-Content $EnvFile | ForEach-Object {
    if ($_ -match '^\s*([^#][^=]+)\s*=\s*(.*)$') {
        $key = $matches[1].Trim()
        $value = $matches[2].Trim().Trim('"')
        $envVars[$key] = $value
        [Environment]::SetEnvironmentVariable($key, $value, 'Process')
    }
}

# Validate required variables
$missingVars = $false

if (-not $envVars['MODEL_ID'] -or $envVars['MODEL_ID'] -eq '') {
    Write-ErrorMsg "MODEL_ID not set in .env"
    $missingVars = $true
}

if (-not $envVars['GUARDRAIL_ID'] -or $envVars['GUARDRAIL_ID'] -eq '') {
    Write-ErrorMsg "GUARDRAIL_ID not set in .env"
    $missingVars = $true
}

if (-not $envVars['GITLAB_REPO_URL'] -or $envVars['GITLAB_REPO_URL'] -eq '') {
    Write-ErrorMsg "GITLAB_REPO_URL not set in .env"
    $missingVars = $true
}

if (-not $envVars['AWS_REGION'] -or $envVars['AWS_REGION'] -eq '') {
    Write-ErrorMsg "AWS_REGION not set in .env"
    $missingVars = $true
}

if ($missingVars) {
    Write-Host ""
    Write-Host "Apri il file .env e configura i parametri mancanti:" -ForegroundColor Yellow
    Write-Host "  - MODEL_ID: ID del modello Claude (es: eu.anthropic.claude-sonnet-4-5-20250929-v1:0)"
    Write-Host "  - GUARDRAIL_ID: ID del Guardrail AWS Bedrock (deve essere già creato)"
    Write-Host "  - GITLAB_REPO_URL: URL del repository da indicizzare nella Knowledge Base"
    Write-Host "  - AWS_REGION: Regione AWS (es: eu-central-1, us-east-1)"
    exit 1
}

Write-SuccessMsg "Required .env variables configured"

# Check pricing_config.json
$PricingConfig = "../backend/pricing_config.json"
if (-not (Test-Path $PricingConfig)) {
    Write-ErrorMsg "pricing_config.json not found!"
    Write-Host ""
    Write-Host "ATTENZIONE:" -NoNewline -ForegroundColor Yellow
    Write-Host " File pricing_config.json mancante"
    Write-Host "  Path: backend/pricing_config.json"
    Write-Host ""
    Write-InfoMsg "Questo file è necessario per calcolare i costi del modello"
    exit 1
}

Write-InfoMsg "Verifica pricing_config.json..."
Write-Host ""
Write-Host "⚠️  IMPORTANTE: Verifica che pricing_config.json contenga:" -ForegroundColor Yellow
Write-Host "    1. I prezzi corretti per il modello: $($envVars['MODEL_ID'])"
Write-Host "    2. Le policy configurate nel Guardrail: $($envVars['GUARDRAIL_ID'])"
Write-Host ""
Write-Host "Se i prezzi non sono aggiornati, modifica:" -ForegroundColor Yellow
Write-Host "    backend/pricing_config.json"
Write-Host ""
$confirmation = Read-Host "Confermi che pricing_config.json è aggiornato? (yes/no)"
if ($confirmation -notmatch "^[Yy]es$") {
    Write-InfoMsg "Aggiorna pricing_config.json e rilancia lo script"
    exit 0
}

Write-SuccessMsg "Configuration validation passed"

Write-Host ""
Write-SuccessMsg "All pre-flight checks passed!`n"

# ============================================================================
# PHASE 0.5: Knowledge Base Setup (if needed)
# ============================================================================
Write-Phase "🧠 PHASE 0.5/4: Knowledge Base Setup"

$KnowledgeBaseId = $envVars['KNOWLEDGE_BASE_ID']

if (-not $KnowledgeBaseId -or $KnowledgeBaseId -eq '') {
    Write-InfoMsg "KNOWLEDGE_BASE_ID not set in .env - running automatic setup..."
    Write-Host ""
    Write-Host "Questo processo:" -ForegroundColor Yellow
    Write-Host "  1. Clonerà il repository: $($envVars['GITLAB_REPO_URL'])"
    Write-Host "  2. Creerà bucket S3 e caricherà i documenti"
    Write-Host "  3. Creerà OpenSearch Serverless collection"
    Write-Host "  4. Creerà e configura la Knowledge Base su AWS Bedrock"
    Write-Host "  5. Aggiornerà automaticamente .env e terraform.tfvars"
    Write-Host ""
    Write-Host "⚠️  IMPORTANTE:" -ForegroundColor Yellow
    Write-Host "  - Per il clone del repository GitLab, assicurati di essere connesso alla VPN"
    Write-Host "  - Dopo il clone, lo script ti chiederà di DISCONNETTERE la VPN"
    Write-Host "  - Tempo stimato: 5-10 minuti"
    Write-Host ""
    $confirmation = Read-Host "Procedere con il setup della Knowledge Base? (yes/no)"
    if ($confirmation -notmatch "^[Yy]es$") {
        Write-ErrorMsg "Knowledge Base setup richiesto ma non confermato"
        Write-InfoMsg "Puoi:"
        Write-InfoMsg "  1. Creare manualmente la KB e aggiungere KNOWLEDGE_BASE_ID al .env"
        Write-InfoMsg "  2. Oppure rilancia questo script e accetta il setup automatico"
        exit 1
    }
    
    # Run Knowledge Base setup script
    $KbSetupScript = "../knowledge-base-setup/setup_knowledge_base.py"
    
    if (-not (Test-Path $KbSetupScript)) {
        Write-ErrorMsg "setup_knowledge_base.py not found!"
        Write-InfoMsg "Expected path: knowledge-base-setup/setup_knowledge_base.py"
        exit 1
    }
    
    Write-InfoMsg "Running Knowledge Base setup script..."
    Write-InfoMsg "Using AWS region: $($envVars['AWS_REGION'])"
    Write-Host ""
    
    # Export AWS_REGION environment variable for Python script
    $env:AWS_REGION = $envVars['AWS_REGION']
    
    # Run the Python script and capture output
    $KbOutput = python $KbSetupScript 2>&1 | Tee-Object -Variable tempOutput | Write-Host
    $KbExitCode = $LASTEXITCODE
    
    if ($KbExitCode -ne 0) {
        Write-ErrorMsg "Knowledge Base setup failed!"
        Write-InfoMsg "Check the logs above for details"
        exit 1
    }
    
    # Extract KB_ID from output
    $KbId = $null
    $tempOutput | ForEach-Object {
        if ($_ -match 'Knowledge Base ID:\s+([A-Z0-9]+)') {
            $KbId = $matches[1]
        }
    }
    
    if (-not $KbId) {
        Write-ErrorMsg "Failed to extract Knowledge Base ID from setup output"
        Write-InfoMsg "Check knowledge-base-setup/kb_setup.log for details"
        exit 1
    }
    
    Write-SuccessMsg "Knowledge Base created: $KbId"
    
    # Update .env file with KB_ID
    Write-InfoMsg "Updating .env with Knowledge Base ID..."
    $envContent = Get-Content $EnvFile
    $kbLineFound = $false
    
    for ($i = 0; $i -lt $envContent.Length; $i++) {
        if ($envContent[$i] -match '^KNOWLEDGE_BASE_ID=') {
            $envContent[$i] = "KNOWLEDGE_BASE_ID=$KbId"
            $kbLineFound = $true
            break
        }
    }
    
    if (-not $kbLineFound) {
        $envContent += ""
        $envContent += "KNOWLEDGE_BASE_ID=$KbId"
    }
    
    $envContent | Set-Content $EnvFile
    
    # Reload env vars
    $envVars['KNOWLEDGE_BASE_ID'] = $KbId
    [Environment]::SetEnvironmentVariable('KNOWLEDGE_BASE_ID', $KbId, 'Process')
    
    Write-SuccessMsg ".env updated with KB_ID"
    
} else {
    Write-SuccessMsg "Knowledge Base ID found in .env: $KnowledgeBaseId"
    Write-InfoMsg "Running KB setup script to verify/validate..."
    
    # Run setup script anche se KB_ID esiste - lo script verificherà su AWS
    $KbSetupScript = "../knowledge-base-setup/setup_knowledge_base.py"
    
    if (-not (Test-Path $KbSetupScript)) {
        Write-ErrorMsg "setup_knowledge_base.py not found!"
        Write-InfoMsg "Expected path: knowledge-base-setup/setup_knowledge_base.py"
        exit 1
    }
    
    # Export AWS_REGION environment variable for Python script
    $env:AWS_REGION = $envVars['AWS_REGION']
    
    # Run the Python script (it will verify existing KB or create new one)
    $KbOutput = python $KbSetupScript 2>&1 | Tee-Object -Variable tempOutput | Write-Host
    $KbExitCode = $LASTEXITCODE
    
    if ($KbExitCode -ne 0) {
        Write-ErrorMsg "Knowledge Base setup/verification failed!"
        Write-InfoMsg "Check the logs above for details"
        exit 1
    }
    
    # Reload .env (might have been updated by script)
    $envContent = Get-Content $EnvFile
    $envVars = @{}
    $envContent | ForEach-Object {
        if ($_ -match '^\s*([^#][^=]+?)\s*=\s*(.+?)\s*$') {
            $key = $matches[1].Trim()
            $value = $matches[2].Trim('"')
            $envVars[$key] = $value
            [Environment]::SetEnvironmentVariable($key, $value, 'Process')
        }
    }
    
    $KbId = $envVars['KNOWLEDGE_BASE_ID']
    Write-SuccessMsg "Knowledge Base verified/created successfully"
}

# Update terraform.tfvars with values from .env
Write-InfoMsg "Updating terraform.tfvars with configuration from .env..."

$TfvarsFile = "terraform/terraform.tfvars"
$tfvarsContent = Get-Content $TfvarsFile

# Update aws_region (CRITICAL: must match .env to avoid resources in different regions!)
$regionUpdated = $false
for ($i = 0; $i -lt $tfvarsContent.Length; $i++) {
    if ($tfvarsContent[$i] -match '^\s*aws_region\s*=') {
        $tfvarsContent[$i] = "aws_region = `"$($envVars['AWS_REGION'])`""
        $regionUpdated = $true
    }
}
if (-not $regionUpdated) {
    $tfvarsContent += "aws_region = `"$($envVars['AWS_REGION'])`""
}

# Update knowledge_base_id
$kbUpdated = $false
for ($i = 0; $i -lt $tfvarsContent.Length; $i++) {
    if ($tfvarsContent[$i] -match '^\s*knowledge_base_id\s*=') {
        $tfvarsContent[$i] = "knowledge_base_id = `"$KbId`""
        $kbUpdated = $true
    }
}
if (-not $kbUpdated) {
    $tfvarsContent += "knowledge_base_id = `"$KbId`""
}

# Update guardrail_id
$guardrailUpdated = $false
for ($i = 0; $i -lt $tfvarsContent.Length; $i++) {
    if ($tfvarsContent[$i] -match '^\s*guardrail_id\s*=') {
        $tfvarsContent[$i] = "guardrail_id = `"$($envVars['GUARDRAIL_ID'])`""
        $guardrailUpdated = $true
    }
}
if (-not $guardrailUpdated) {
    $tfvarsContent += "guardrail_id = `"$($envVars['GUARDRAIL_ID'])`""
}

# Update model_id
$modelUpdated = $false
for ($i = 0; $i -lt $tfvarsContent.Length; $i++) {
    if ($tfvarsContent[$i] -match '^\s*model_id\s*=') {
        $tfvarsContent[$i] = "model_id = `"$($envVars['MODEL_ID'])`""
        $modelUpdated = $true
    }
}
if (-not $modelUpdated) {
    $tfvarsContent += "model_id = `"$($envVars['MODEL_ID'])`""
}

$tfvarsContent | Set-Content $TfvarsFile

Write-SuccessMsg "terraform.tfvars synchronized with .env"
Write-InfoMsg "Values applied:"
Write-Host "  • aws_region:        $($envVars['AWS_REGION'])"
Write-Host "  • knowledge_base_id: $KbId"
Write-Host "  • guardrail_id:      $($envVars['GUARDRAIL_ID'])"
Write-Host "  • model_id:          $($envVars['MODEL_ID'])"
Write-Host ""

# ============================================================================
# Ask for confirmation
# ============================================================================
Write-Host "This script will now:" -ForegroundColor Yellow
Write-Host "  1. Initialize Terraform (if needed)"
Write-Host "  2. Create ECR repositories (if not exists)"
Write-Host "  3. Build and push Docker images (backend + frontend)"
Write-Host "  4. Deploy ECS Cluster, Services, and ALB"
Write-Host ""
Write-Host "Estimated time: 10-15 minutes`n" -ForegroundColor Yellow

$confirmation = Read-Host "Continue with infrastructure deployment? (yes/no)"
if ($confirmation -notmatch "^[Yy]es$") {
    Write-Host "Deployment cancelled."
    exit 0
}

# ============================================================================
# PHASE 1: Terraform Init (if needed)
# ============================================================================
Write-Phase "📦 PHASE 1/4: Initialize Terraform"

Push-Location terraform

if (-not (Test-Path ".terraform")) {
    Write-InfoMsg "Initializing Terraform..."
    & $TerraformCmd init
    if ($LASTEXITCODE -ne 0) { throw "Terraform init failed" }
    Write-SuccessMsg "Terraform initialized"
} else {
    Write-SuccessMsg "Terraform already initialized"
}

# ============================================================================
# PHASE 1.5: Create ECR Repositories
# ============================================================================
Write-Phase "📦 PHASE 1.5/4: Create ECR Repositories"

Write-InfoMsg "Checking if ECR repositories exist..."

# Check if ECR repos already exist (use region from .env)
$Region = $envVars['AWS_REGION']
$BackendRepo = "claude-chatbot-dev-backend"
$FrontendRepo = "claude-chatbot-dev-frontend"

Write-InfoMsg "Using AWS region: $Region"

try {
    $BackendExists = aws ecr describe-repositories --repository-names $BackendRepo --region $Region 2>$null
    $FrontendExists = aws ecr describe-repositories --repository-names $FrontendRepo --region $Region 2>$null
    
    if ($BackendExists -and $FrontendExists) {
        Write-SuccessMsg "ECR repositories already exist"
    } else {
        throw "Repos not found"
    }
} catch {
    Write-InfoMsg "Creating ECR repositories with Terraform..."
    & $TerraformCmd apply -auto-approve
    if ($LASTEXITCODE -ne 0) { throw "Terraform apply failed" }
    Write-SuccessMsg "ECR repositories created"
}

# ============================================================================
# PHASE 2: Build and Push Docker Images
# ============================================================================
Write-Phase "🐳 PHASE 2/4: Build and Push Docker Images"

Write-InfoMsg "Running build-docker.ps1 script..."
Write-Host ""

if (-not (Test-Path "build-docker.ps1")) {
    Write-ErrorMsg "build-docker.ps1 not found in terraform/"
    exit 1
}

# Run the build script
& .\build-docker.ps1
if ($LASTEXITCODE -ne 0) { throw "Docker build failed" }

Write-SuccessMsg "Docker images built and pushed successfully"

# ============================================================================
# PHASE 3: Deploy ECS Infrastructure
# ============================================================================
Write-Phase "☁️ PHASE 3/4: Deploy ECS Infrastructure"

Write-InfoMsg "Deploying ECS Cluster, Services, and ALB with Terraform..."
Write-Host ""

& $TerraformCmd apply -auto-approve
if ($LASTEXITCODE -ne 0) { throw "Terraform apply failed" }

Write-SuccessMsg "Infrastructure deployed successfully"

# ============================================================================
# PHASE 3.5: Force Deployment of ECS Services
# ============================================================================
Write-Phase "🔄 PHASE 3.5/4: Force Deployment of ECS Services"

Write-InfoMsg "Getting ECS cluster and service names from Terraform outputs..."

# Get cluster and service names from Terraform
try {
    $ClusterName = & $TerraformCmd output -raw ecs_cluster_name 2>$null
    $BackendService = & $TerraformCmd output -raw backend_service_name 2>$null
    $FrontendService = & $TerraformCmd output -raw frontend_service_name 2>$null
    
    if (-not $ClusterName -or -not $BackendService -or -not $FrontendService) {
        throw "Missing outputs"
    }
    
    Write-InfoMsg "Cluster:  $ClusterName"
    Write-InfoMsg "Backend:  $BackendService"
    Write-InfoMsg "Frontend: $FrontendService"
    Write-Host ""
    
    # Force deployment of backend service
    Write-InfoMsg "Forcing deployment of backend service..."
    try {
        aws ecs update-service `
            --cluster $ClusterName `
            --service $BackendService `
            --force-new-deployment `
            --region $($envVars['AWS_REGION']) `
            --no-cli-pager 2>$null | Out-Null
        Write-SuccessMsg "Backend service deployment triggered"
    } catch {
        Write-WarningMsg "Failed to trigger backend deployment (service may not exist yet)"
    }
    
    # Force deployment of frontend service
    Write-InfoMsg "Forcing deployment of frontend service..."
    try {
        aws ecs update-service `
            --cluster $ClusterName `
            --service $FrontendService `
            --force-new-deployment `
            --region $($envVars['AWS_REGION']) `
            --no-cli-pager 2>$null | Out-Null
        Write-SuccessMsg "Frontend service deployment triggered"
    } catch {
        Write-WarningMsg "Failed to trigger frontend deployment (service may not exist yet)"
    }
    
    Write-Host ""
    Write-SuccessMsg "ECS services will pull and run the latest Docker images"
    Write-InfoMsg "Note: It may take 2-3 minutes for new tasks to become healthy"
    
} catch {
    Write-WarningMsg "Could not retrieve ECS service names from Terraform outputs"
    Write-WarningMsg "Skipping force deployment"
}

# ============================================================================
# PHASE 4: Summary
# ============================================================================
Write-Header "🎉 Deployment Complete!"

Write-Host "All phases completed successfully!`n" -ForegroundColor Green

# Get outputs
Write-Host "📊 Configuration:" -ForegroundColor Yellow
Write-Host "  Knowledge Base: $KbId"
Write-Host "  Guardrail:      $($envVars['GUARDRAIL_ID'])"
Write-Host "  Model:          $($envVars['MODEL_ID'])"
Write-Host ""

Write-Host "🌐 Application Endpoints:" -ForegroundColor Yellow
try {
    $AlbDns = & $TerraformCmd output -raw alb_dns_name 2>$null
    if (-not $AlbDns) { $AlbDns = "N/A" }
} catch {
    $AlbDns = "N/A"
}
Write-Host "  ALB DNS:  http://$AlbDns"
Write-Host "  Frontend: http://$AlbDns/"
Write-Host "  Backend:  http://$AlbDns/api/health"
Write-Host ""

Write-Host "☁️ ECS Resources:" -ForegroundColor Yellow
try {
    $ClusterName = & $TerraformCmd output -raw ecs_cluster_name 2>$null
    if (-not $ClusterName) { $ClusterName = "claude-chatbot-dev" }
} catch {
    $ClusterName = "claude-chatbot-dev"
}
Write-Host "  Cluster:  $ClusterName"
Write-Host ""

Write-Host "📝 CloudWatch Logs:" -ForegroundColor Yellow
Write-Host "  Backend:  /ecs/claude-chatbot-dev-backend"
Write-Host "  Frontend: /ecs/claude-chatbot-dev-frontend"
Write-Host ""

Write-Host "🚀 Next Steps:" -ForegroundColor Yellow
Write-Host "  1. Test frontend:     curl http://$AlbDns/"
Write-Host "  2. Test backend:      curl http://$AlbDns/api/health"
Write-Host "  3. View logs:         aws logs tail /ecs/claude-chatbot-dev-backend --follow"
Write-Host "  4. Scale services:    aws ecs update-service --cluster $ClusterName --service claude-chatbot-dev-backend --desired-count 3"
Write-Host ""

Write-Host "Deployment completed successfully! 🚀`n" -ForegroundColor Green

# Go back to infra_deploy directory
Pop-Location
