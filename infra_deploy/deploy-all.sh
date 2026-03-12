#!/bin/bash
# ============================================================================
# Complete Deployment Script - One Command Deploy
# ============================================================================
# Questo script automatizza l'intero processo di deployment:
# 1. Crea repository ECR con Terraform
# 2. Build e push Docker images
# 3. Deploy ECS Cluster, Services e ALB
# ============================================================================

set -e  # Exit on error

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Configuration
TERRAFORM_CMD="tf_113"  # Change to "tf_113" if using older version

# Detect Python command (Windows compatibility)
if command -v python3 &> /dev/null; then
    PYTHON_CMD="python"
elif command -v python &> /dev/null; then
    PYTHON_CMD="python"
elif command -v py &> /dev/null; then
    PYTHON_CMD="py"
else
    PYTHON_CMD="python3"  # fallback
fi

# ============================================================================
# Helper Functions
# ============================================================================
print_header() {
    echo -e "\n${CYAN}════════════════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}$1${NC}"
    echo -e "${CYAN}════════════════════════════════════════════════════════════════${NC}\n"
}

print_phase() {
    echo -e "\n${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${YELLOW}ℹ $1${NC}"
}

# ============================================================================
# Pre-flight Checks
# ============================================================================
print_header "🚀 AWS ECS Fargate Complete Deployment"

echo -e "${YELLOW}Pre-flight checks...${NC}\n"

# Check if we're in the right directory
if [ ! -d "terraform" ]; then
    print_error "Error: Must run from infra_deploy/ directory"
    print_info "Run: cd infra_deploy && ./deploy-all.sh"
    exit 1
fi

# Check required tools
print_info "Checking required tools..."

if ! command -v docker &> /dev/null; then
    print_error "Docker not found. Please install Docker Desktop."
    exit 1
fi
print_success "Docker found"

if ! command -v aws &> /dev/null; then
    print_error "AWS CLI not found. Please install AWS CLI."
    exit 1
fi
print_success "AWS CLI found"

if ! command -v ${TERRAFORM_CMD} &> /dev/null; then
    print_error "Terraform not found. Please install Terraform."
    exit 1
fi
print_success "Terraform found"

if ! command -v ${PYTHON_CMD} &> /dev/null; then
    print_error "Python 3 not found. Please install Python 3."
    exit 1
fi
print_success "Python 3 found (${PYTHON_CMD})"

# Check Docker is running
if ! docker ps &> /dev/null; then
    print_error "Docker daemon not running. Please start Docker Desktop."
    exit 1
fi
print_success "Docker daemon running"

# Check AWS credentials
if ! aws sts get-caller-identity &> /dev/null; then
    print_error "AWS credentials not configured. Run 'aws configure'."
    exit 1
fi
print_success "AWS credentials configured"

# Check terraform.tfvars exists
if [ ! -f "terraform/terraform.tfvars" ]; then
    print_error "terraform/terraform.tfvars not found"
    print_info "Copy terraform.tfvars.example and configure it:"
    print_info "  cd terraform"
    print_info "  cp terraform.tfvars.example terraform.tfvars"
    print_info "  nano terraform.tfvars"
    exit 1
fi
print_success "terraform.tfvars found"

# ============================================================================
# PHASE 0: Configuration Validation (.env and Prerequisites)
# ============================================================================
print_info "Validating configuration files..."

# Check if .env file exists
ENV_FILE="../.env"
if [ ! -f "${ENV_FILE}" ]; then
    print_error ".env file not found in project root!"
    echo ""
    echo -e "${YELLOW}REQUISITI MANCANTI:${NC}"
    echo "  1. Crea il file .env nella root del progetto"
    echo "  2. Copia il contenuto da .env.example"
    echo "  3. Configura i seguenti parametri obbligatori:"
    echo ""
    echo -e "${YELLOW}     MODEL_ID=${NC}         es: eu.anthropic.claude-sonnet-4-5-20250929-v1:0"
    echo -e "${YELLOW}     GUARDRAIL_ID=${NC}     es: ifdyuyzhup0s (DEVE essere già creato su AWS)"
    echo -e "${YELLOW}     GITLAB_REPO_URL=${NC}  URL del repository da indicizzare"
    echo ""
    echo -e "${YELLOW}NOTA:${NC} Il Guardrail DEVE essere creato PRIMA nella console AWS Bedrock"
    echo "      Console AWS → Bedrock → Guardrails → Create Guardrail"
    echo ""
    print_info "Dopo aver creato il .env, rilancia questo script"
    exit 1
fi
print_success ".env file found"

# Source .env file
set -a
source "${ENV_FILE}"
set +a

# Validate required variables in .env
MISSING_VARS=false

if [ -z "${MODEL_ID}" ]; then
    print_error "MODEL_ID not set in .env"
    MISSING_VARS=true
fi

if [ -z "${GUARDRAIL_ID}" ]; then
    print_error "GUARDRAIL_ID not set in .env"
    MISSING_VARS=true
fi

if [ -z "${GITLAB_REPO_URL}" ]; then
    print_error "GITLAB_REPO_URL not set in .env"
    MISSING_VARS=true
fi

if [ -z "${AWS_REGION}" ]; then
    print_error "AWS_REGION not set in .env"
    MISSING_VARS=true
fi

if [ "$MISSING_VARS" = true ]; then
    echo ""
    echo -e "${YELLOW}Apri il file .env e configura i parametri mancanti:${NC}"
    echo "  - MODEL_ID: ID del modello Claude (es: eu.anthropic.claude-sonnet-4-5-20250929-v1:0)"
    echo "  - GUARDRAIL_ID: ID del Guardrail AWS Bedrock (deve essere già creato)"
    echo "  - GITLAB_REPO_URL: URL del repository da indicizzare nella Knowledge Base"
    echo "  - AWS_REGION: Regione AWS (es: eu-central-1, us-east-1)"
    exit 1
fi

print_success "Required .env variables configured"

# Check pricing_config.json
PRICING_CONFIG="../backend/pricing_config.json"
if [ ! -f "${PRICING_CONFIG}" ]; then
    print_error "pricing_config.json not found!"
    echo ""
    echo -e "${YELLOW}ATTENZIONE:${NC} File pricing_config.json mancante"
    echo "  Path: backend/pricing_config.json"
    echo ""
    print_info "Questo file è necessario per calcolare i costi del modello"
    exit 1
fi

print_info "Verifica pricing_config.json..."
echo ""
echo -e "${YELLOW}⚠️  IMPORTANTE: Verifica che pricing_config.json contenga:${NC}"
echo "    1. I prezzi corretti per il modello: ${MODEL_ID}"
echo "    2. Le policy configurate nel Guardrail: ${GUARDRAIL_ID}"
echo ""
echo -e "${YELLOW}Se i prezzi non sono aggiornati, modifica:${NC}"
echo "    backend/pricing_config.json"
echo ""
read -p "Confermi che pricing_config.json è aggiornato? (yes/no): " -r
echo ""
if [[ ! $REPLY =~ ^[Yy]es$ ]]; then
    print_info "Aggiorna pricing_config.json e rilancia lo script"
    exit 0
fi

print_success "Configuration validation passed"

echo ""
print_success "All pre-flight checks passed!\n"

# ============================================================================
# PHASE 0.5: Knowledge Base Setup (if needed)
# ============================================================================
print_phase "🧠 PHASE 0.5/4: Knowledge Base Setup"

if [ -z "${KNOWLEDGE_BASE_ID}" ] || [ "${KNOWLEDGE_BASE_ID}" == "" ]; then
    print_info "KNOWLEDGE_BASE_ID not set in .env - running automatic setup..."
    echo ""
    echo -e "${YELLOW}Questo processo:${NC}"
    echo "  1. Clonerà il repository: ${GITLAB_REPO_URL}"
    echo "  2. Creerà bucket S3 e caricherà i documenti"
    echo "  3. Creerà OpenSearch Serverless collection"
    echo "  4. Creerà e configura la Knowledge Base su AWS Bedrock"
    echo "  5. Aggiornerà automaticamente .env e terraform.tfvars"
    echo ""
    echo -e "${YELLOW}⚠️  IMPORTANTE:${NC}"
    echo "  - Per il clone del repository GitLab, assicurati di essere connesso alla VPN"
    echo "  - Dopo il clone, lo script ti chiederà di DISCONNETTERE la VPN"
    echo "  - Tempo stimato: 5-10 minuti"
    echo ""
    read -p "Procedere con il setup della Knowledge Base? (yes/no): " -r
    echo ""
    if [[ ! $REPLY =~ ^[Yy]es$ ]]; then
        print_error "Knowledge Base setup richiesto ma non confermato"
        print_info "Puoi:"
        print_info "  1. Creare manualmente la KB e aggiungere KNOWLEDGE_BASE_ID al .env"
        print_info "  2. Oppure rilancia questo script e accetta il setup automatico"
        exit 1
    fi
    
    # Run Knowledge Base setup script
    KB_SETUP_SCRIPT="../knowledge-base-setup/setup_knowledge_base.py"
    
    if [ ! -f "${KB_SETUP_SCRIPT}" ]; then
        print_error "setup_knowledge_base.py not found!"
        print_info "Expected path: knowledge-base-setup/setup_knowledge_base.py"
        exit 1
    fi
    
    print_info "Running Knowledge Base setup script..."
    print_info "Using AWS region: ${AWS_REGION}"
    echo ""
    
    # Export AWS_REGION environment variable for Python script
    export AWS_REGION="${AWS_REGION}"
    
    # Run the Python script and capture output
    KB_OUTPUT=$(${PYTHON_CMD} "${KB_SETUP_SCRIPT}" 2>&1 | tee /dev/tty)
    KB_EXIT_CODE=$?
    
    if [ $KB_EXIT_CODE -ne 0 ]; then
        print_error "Knowledge Base setup failed!"
        print_info "Check the logs above for details"
        exit 1
    fi
    
    # Extract KB_ID from output (script should print: KB_ID=xxx)
    KB_ID=$(echo "${KB_OUTPUT}" | grep -oP 'Knowledge Base ID: \K[A-Z0-9]+' | tail -1)
    
    if [ -z "${KB_ID}" ]; then
        print_error "Failed to extract Knowledge Base ID from setup output"
        print_info "Check knowledge-base-setup/kb_setup.log for details"
        exit 1
    fi
    
    print_success "Knowledge Base created: ${KB_ID}"
    
    # Update .env file with KB_ID
    print_info "Updating .env with Knowledge Base ID..."
    if grep -q "^KNOWLEDGE_BASE_ID=" "${ENV_FILE}"; then
        # Replace existing line
        sed -i "s/^KNOWLEDGE_BASE_ID=.*/KNOWLEDGE_BASE_ID=${KB_ID}/" "${ENV_FILE}"
    else
        # Append new line
        echo "" >> "${ENV_FILE}"
        echo "KNOWLEDGE_BASE_ID=${KB_ID}" >> "${ENV_FILE}"
    fi
    
    # Reload .env
    set -a
    source "${ENV_FILE}"
    set +a
    
    print_success ".env updated with KB_ID"
    
else
    print_success "Knowledge Base ID found in .env: ${KNOWLEDGE_BASE_ID}"
    print_info "Running KB setup script to verify/validate..."
    
    # Run setup script anche se KB_ID esiste - lo script verificherà su AWS
    KB_SETUP_SCRIPT="../knowledge-base-setup/setup_knowledge_base.py"
    
    if [ ! -f "${KB_SETUP_SCRIPT}" ]; then
        print_error "setup_knowledge_base.py not found!"
        print_info "Expected path: knowledge-base-setup/setup_knowledge_base.py"
        exit 1
    fi
    
    # Export AWS_REGION environment variable for Python script
    export AWS_REGION="${AWS_REGION}"
    
    # Run the Python script (it will verify existing KB or create new one)
    KB_OUTPUT=$(${PYTHON_CMD} "${KB_SETUP_SCRIPT}" 2>&1 | tee /dev/tty)
    KB_EXIT_CODE=$?
    
    if [ $KB_EXIT_CODE -ne 0 ]; then
        print_error "Knowledge Base setup/verification failed!"
        print_info "Check the logs above for details"
        exit 1
    fi
    
    # Reload .env (might have been updated by script)
    set -a
    source "${ENV_FILE}"
    set +a
    
    print_success "Knowledge Base verified/created successfully"
fi

# Update terraform.tfvars with values from .env
print_info "Updating terraform.tfvars with configuration from .env..."

TFVARS_FILE="terraform/terraform.tfvars"

# Update aws_region (CRITICAL: must match .env to avoid resources in different regions!)
if grep -q "^aws_region" "${TFVARS_FILE}"; then
    sed -i "s/^aws_region\s*=.*/aws_region = \"${AWS_REGION}\"/" "${TFVARS_FILE}"
else
    echo "aws_region = \"${AWS_REGION}\"" >> "${TFVARS_FILE}"
fi

# Update knowledge_base_id
if grep -q "^knowledge_base_id" "${TFVARS_FILE}"; then
    sed -i "s/^knowledge_base_id\s*=.*/knowledge_base_id = \"${KNOWLEDGE_BASE_ID}\"/" "${TFVARS_FILE}"
else
    echo "knowledge_base_id = \"${KNOWLEDGE_BASE_ID}\"" >> "${TFVARS_FILE}"
fi

# Update guardrail_id
if grep -q "^guardrail_id" "${TFVARS_FILE}"; then
    sed -i "s/^guardrail_id\s*=.*/guardrail_id = \"${GUARDRAIL_ID}\"/" "${TFVARS_FILE}"
else
    echo "guardrail_id = \"${GUARDRAIL_ID}\"" >> "${TFVARS_FILE}"
fi

# Update model_id
if grep -q "^model_id" "${TFVARS_FILE}"; then
    sed -i "s|^model_id\s*=.*|model_id = \"${MODEL_ID}\"|" "${TFVARS_FILE}"
else
    echo "model_id = \"${MODEL_ID}\"" >> "${TFVARS_FILE}"
fi

print_success "terraform.tfvars synchronized with .env"
print_info "Values applied:"
echo "  • aws_region:        ${AWS_REGION}"
echo "  • knowledge_base_id: ${KNOWLEDGE_BASE_ID}"
echo "  • guardrail_id:      ${GUARDRAIL_ID}"
echo "  • model_id:          ${MODEL_ID}"
echo ""

# ============================================================================
# Ask for confirmation
# ============================================================================
echo -e "${YELLOW}This script will now:${NC}"
echo "  1. Initialize Terraform (if needed)"
echo "  2. Create ECR repositories (if not exists)"
echo "  3. Build and push Docker images (backend + frontend)"
echo "  4. Deploy ECS Cluster, Services, and ALB"
echo ""
echo -e "${YELLOW}Estimated time: 10-15 minutes${NC}"
echo ""
read -p "Continue with infrastructure deployment? (yes/no): " -r
echo ""
if [[ ! $REPLY =~ ^[Yy]es$ ]]; then
    echo "Deployment cancelled."
    exit 0
fi

# ============================================================================
# PHASE 1: Terraform Init (if needed)
# ============================================================================
print_phase "📦 PHASE 1/4: Initialize Terraform"

cd terraform

if [ ! -d ".terraform" ]; then
    print_info "Initializing Terraform..."
    ${TERRAFORM_CMD} init
    print_success "Terraform initialized"
else
    print_success "Terraform already initialized"
fi

# ============================================================================
# PHASE 1.5: Create ECR Repositories
# ============================================================================
print_phase "📦 PHASE 1.5/4: Create ECR Repositories"

print_info "Checking if ECR repositories exist..."

# Check if ECR repos already exist (use region from .env)
REGION="${AWS_REGION}"
BACKEND_REPO="claude-chatbot-dev-backend"
FRONTEND_REPO="claude-chatbot-dev-frontend"

print_info "Using AWS region: ${REGION}"

BACKEND_EXISTS=$(aws ecr describe-repositories --repository-names ${BACKEND_REPO} --region ${REGION} 2>/dev/null || echo "")
FRONTEND_EXISTS=$(aws ecr describe-repositories --repository-names ${FRONTEND_REPO} --region ${REGION} 2>/dev/null || echo "")

if [ -n "$BACKEND_EXISTS" ] && [ -n "$FRONTEND_EXISTS" ]; then
    print_success "ECR repositories already exist"
else
    print_info "Creating ECR repositories with Terraform..."
    ${TERRAFORM_CMD} apply -auto-approve
    print_success "ECR repositories created"
fi

# ============================================================================
# PHASE 2: Build and Push Docker Images
# ============================================================================
print_phase "🐳 PHASE 2/4: Build and Push Docker Images"

print_info "Running build-docker.sh script..."
echo ""

if [ ! -f "build-docker.sh" ]; then
    print_error "build-docker.sh not found in terraform/"
    exit 1
fi

# Make script executable if not already
chmod +x build-docker.sh

# Run the build script
./build-docker.sh

print_success "Docker images built and pushed successfully"

# ============================================================================
# PHASE 3: Deploy ECS Infrastructure
# ============================================================================
print_phase "☁️ PHASE 3/4: Deploy ECS Infrastructure"

print_info "Deploying ECS Cluster, Services, and ALB with Terraform..."
echo ""

${TERRAFORM_CMD} apply -auto-approve

print_success "Infrastructure deployed successfully"

# ============================================================================
# PHASE 3.5: Force Deployment of ECS Services
# ============================================================================
print_phase "🔄 PHASE 3.5/4: Force Deployment of ECS Services"

print_info "Getting ECS cluster and service names from Terraform outputs..."

# Get cluster and service names from Terraform
CLUSTER_NAME=$(${TERRAFORM_CMD} output -raw ecs_cluster_name 2>/dev/null || echo "")
BACKEND_SERVICE=$(${TERRAFORM_CMD} output -raw backend_service_name 2>/dev/null || echo "")
FRONTEND_SERVICE=$(${TERRAFORM_CMD} output -raw frontend_service_name 2>/dev/null || echo "")

if [ -z "$CLUSTER_NAME" ] || [ -z "$BACKEND_SERVICE" ] || [ -z "$FRONTEND_SERVICE" ]; then
    print_warning "Could not retrieve ECS service names from Terraform outputs"
    print_warning "Skipping force deployment"
else
    print_info "Cluster:  ${CLUSTER_NAME}"
    print_info "Backend:  ${BACKEND_SERVICE}"
    print_info "Frontend: ${FRONTEND_SERVICE}"
    echo ""
    
    # Force deployment of backend service
    print_info "Forcing deployment of backend service..."
    if aws ecs update-service \
        --cluster "${CLUSTER_NAME}" \
        --service "${BACKEND_SERVICE}" \
        --force-new-deployment \
        --region "${AWS_REGION}" \
        --no-cli-pager > /dev/null 2>&1; then
        print_success "Backend service deployment triggered"
    else
        print_warning "Failed to trigger backend deployment (service may not exist yet)"
    fi
    
    # Force deployment of frontend service
    print_info "Forcing deployment of frontend service..."
    if aws ecs update-service \
        --cluster "${CLUSTER_NAME}" \
        --service "${FRONTEND_SERVICE}" \
        --force-new-deployment \
        --region "${AWS_REGION}" \
        --no-cli-pager > /dev/null 2>&1; then
        print_success "Frontend service deployment triggered"
    else
        print_warning "Failed to trigger frontend deployment (service may not exist yet)"
    fi
    
    echo ""
    print_success "ECS services will pull and run the latest Docker images"
    print_info "Note: It may take 2-3 minutes for new tasks to become healthy"
fi

# ============================================================================
# PHASE 4: Summary
# ============================================================================
print_header "🎉 Deployment Complete!"

echo -e "${GREEN}All phases completed successfully!${NC}\n"

# Get outputs
echo -e "${YELLOW}📊 Configuration:${NC}"
echo "  Knowledge Base: ${KNOWLEDGE_BASE_ID}"
echo "  Guardrail:      ${GUARDRAIL_ID}"
echo "  Model:          ${MODEL_ID}"
echo ""

echo -e "${YELLOW}🌐 Application Endpoints:${NC}"
ALB_DNS=$(${TERRAFORM_CMD} output -raw alb_dns_name 2>/dev/null || echo "N/A")
echo "  ALB DNS:  http://${ALB_DNS}"
echo "  Frontend: http://${ALB_DNS}/"
echo "  Backend:  http://${ALB_DNS}/api/health"
echo ""

echo -e "${YELLOW}☁️ ECS Resources:${NC}"
CLUSTER_NAME=$(${TERRAFORM_CMD} output -raw ecs_cluster_name 2>/dev/null || echo "claude-chatbot-dev")
echo "  Cluster:  ${CLUSTER_NAME}"
echo ""

echo -e "${YELLOW}📝 CloudWatch Logs:${NC}"
echo "  Backend:  /ecs/claude-chatbot-dev-backend"
echo "  Frontend: /ecs/claude-chatbot-dev-frontend"
echo ""

echo -e "${YELLOW}🚀 Next Steps:${NC}"
echo "  1. Test frontend:     curl http://${ALB_DNS}/"
echo "  2. Test backend:      curl http://${ALB_DNS}/api/health"
echo "  3. View logs:         aws logs tail /ecs/claude-chatbot-dev-backend --follow"
echo "  4. Scale services:    aws ecs update-service --cluster ${CLUSTER_NAME} --service claude-chatbot-dev-backend --desired-count 3"
echo ""

echo -e "${GREEN}Deployment completed successfully! 🚀${NC}\n"

# Go back to infra_deploy directory
cd ..
