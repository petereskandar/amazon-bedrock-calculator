# 🚀 Deploy Infrastruttura AWS - ECS Fargate con Terraform

Guida completa per deployare l'applicazione Claude Chatbot su AWS ECS Fargate con Terraform.

---

## 📋 Indice

1. [Quick Start](#-quick-start)
2. [Architettura](#-architettura)
3. [Prerequisiti](#-prerequisiti)
4. [Setup Iniziale](#-setup-iniziale)
5. [Deploy Completo](#-deploy-completo-one-command)
6. [Verifica Deploy](#-verifica-deploy)
7. [Update Applicazione](#-update-applicazione)
8. [Cleanup](#-cleanup)
9. [Troubleshooting](#-troubleshooting)
10. [Comandi Utili](#-comandi-utili)
11. [Costi Stimati](#-costi-stimati)
12. [Checklist Pre-Deploy](#-checklist-pre-deploy)

---

## 📋 Quick Start

```bash
# 1. Configura .env (root del progetto)
cp .env.example .env
nano .env  # MODEL_ID, GUARDRAIL_ID, AWS_REGION, GITLAB_REPO_URL

# 2. Configura terraform.tfvars
cd infra_deploy/terraform
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars  # VPC, Subnets, Security Groups

# 3. Deploy tutto!
cd ..
./deploy-all.sh  # Linux/Mac/Git Bash
# oppure
./deploy-all.ps1  # Windows PowerShell
```

**Tempo stimato**: 15-25 minuti (primo deploy con Knowledge Base setup)

---

## 🏗️ Architettura

```
┌─────────────────────────────────────────────────────────────┐
│                  Application Load Balancer                   │
│                       (Public Internet)                       │
│                                                               │
│  Listener HTTP:80                                            │
│  ├─ /api/*           → Backend Service  (port 8000)         │
│  ├─ /download-source → Backend Service  (port 8000)         │
│  └─ /*               → Frontend Service (port 80)            │
└───────────────────┬───────────────────────┬──────────────────┘
                    │                       │
           ┌────────▼────────┐    ┌────────▼────────┐
           │  Backend Service │    │ Frontend Service│
           │  (ECS Fargate)   │    │  (ECS Fargate)  │
           │  - 2 tasks       │    │  - 2 tasks      │
           │  - Port 8000     │    │  - Port 80      │
           │  - FastAPI       │    │  - Nginx        │
           │  - Public IP     │    │  - Public IP    │
           └─────────┬────────┘    └─────────────────┘
                     │
                     ▼
            ┌────────────────┐
            │ Amazon Bedrock │
            │ Knowledge Base │
            │   + Guardrail  │
            └────────────────┘
```

**Path-Based Routing:**
- `/*` → Frontend (React SPA)
- `/api/*` → Backend (FastAPI)
- `/download-source` → Backend (file download)

**Networking:**
- ECS Tasks in **public subnets** con `assign_public_ip = true`
- Internet Gateway per accesso a ECR e Bedrock API
- Security Group consente traffico HTTP (80, 8000)

---

## 🔧 Prerequisiti

### Strumenti Richiesti

- ✅ **Docker Desktop** installato e avviato
- ✅ **AWS CLI** configurato con **Default Profile** (`aws configure`)
- ✅ **Terraform** >= 1.5.0 (o `tf_113` alias per versione 1.13)
- ✅ **Python 3.x** (per Knowledge Base setup)

### Configurazione AWS Credentials (Default Profile)

Configura le credenziali AWS localmente con il **Default Profile**:

```bash
aws configure
# AWS Access Key ID: YOUR_ACCESS_KEY
# AWS Secret Access Key: YOUR_SECRET_KEY
# Default region name: eu-central-1
# Default output format: json
```

Verifica configurazione:
```bash
aws sts get-caller-identity
```

### Permessi IAM Necessari

L'utente/role AWS configurato nel Default Profile deve avere i seguenti permessi per creare tutte le risorse:

**Amazon Bedrock & Knowledge Base:**
- `bedrock:CreateKnowledgeBase`
- `bedrock:GetKnowledgeBase`
- `bedrock:DeleteKnowledgeBase`
- `bedrock:CreateDataSource`
- `bedrock:StartIngestionJob`
- `bedrock:InvokeModel`
- `bedrock:InvokeModelWithResponseStream`
- `bedrock:RetrieveAndGenerate`

**S3 (per documenti Knowledge Base):**
- `s3:CreateBucket`
- `s3:DeleteBucket`
- `s3:PutObject`
- `s3:GetObject`
- `s3:ListBucket`
- `s3:DeleteObject`

**OpenSearch Serverless:**
- `aoss:CreateCollection`
- `aoss:DeleteCollection`
- `aoss:CreateAccessPolicy`
- `aoss:CreateSecurityPolicy`
- `aoss:UpdateAccessPolicy`

**ECR (Container Registry):**
- `ecr:CreateRepository`
- `ecr:DeleteRepository`
- `ecr:PutImage`
- `ecr:BatchGetImage`
- `ecr:GetAuthorizationToken`
- `ecr:InitiateLayerUpload`
- `ecr:UploadLayerPart`
- `ecr:CompleteLayerUpload`

**ECS (Elastic Container Service):**
- `ecs:CreateCluster`
- `ecs:DeleteCluster`
- `ecs:RegisterTaskDefinition`
- `ecs:DeregisterTaskDefinition`
- `ecs:CreateService`
- `ecs:UpdateService`
- `ecs:DeleteService`
- `ecs:RunTask`
- `ecs:DescribeTasks`
- `ecs:DescribeServices`

**ALB (Application Load Balancer):**
- `elasticloadbalancing:CreateLoadBalancer`
- `elasticloadbalancing:DeleteLoadBalancer`
- `elasticloadbalancing:CreateTargetGroup`
- `elasticloadbalancing:DeleteTargetGroup`
- `elasticloadbalancing:CreateListener`
- `elasticloadbalancing:DeleteListener`
- `elasticloadbalancing:ModifyTargetGroup`
- `elasticloadbalancing:RegisterTargets`

**IAM (per ruoli ECS e Knowledge Base):**
- `iam:CreateRole`
- `iam:DeleteRole`
- `iam:AttachRolePolicy`
- `iam:DetachRolePolicy`
- `iam:PassRole`
- `iam:GetRole`
- `iam:CreatePolicy`
- `iam:DeletePolicy`

**CloudWatch Logs:**
- `logs:CreateLogGroup`
- `logs:DeleteLogGroup`
- `logs:CreateLogStream`
- `logs:PutLogEvents`
- `logs:DescribeLogStreams`

**VPC & Networking (lettura risorse esistenti):**
- `ec2:DescribeVpcs`
- `ec2:DescribeSubnets`
- `ec2:DescribeSecurityGroups`
- `ec2:DescribeRouteTables`
- `ec2:DescribeInternetGateways`

### Risorse AWS Pre-esistenti

- ✅ **VPC esistente** con subnet pubbliche + Internet Gateway
- ✅ **Security Group** per ALB (consente HTTP 80, 8000)
- ✅ **Guardrail Bedrock** (creato manualmente su AWS Console)

---

## 📂 Struttura File

```
infra_deploy/
├── README.md                  # Questa guida
├── deploy-all.sh              # ⭐ One-command deploy (Linux/Mac/Git Bash)
├── deploy-all.ps1             # ⭐ One-command deploy (Windows PowerShell)
└── terraform/
    ├── main.tf                # Entry point Terraform
    ├── variables.tf           # Variabili input
    ├── outputs.tf             # Output (ALB DNS, ECR URLs)
    ├── provider.tf            # AWS provider
    ├── versions.tf            # Terraform versions
    ├── terraform.tfvars       # Configurazione (NON committare!)
    ├── terraform.tfvars.example
    ├── build-docker.sh        # Script build automatico (Linux/Mac)
    ├── build-docker.ps1       # Script build automatico (Windows)
    ├── DOCKER_BUILD.md        # Doc build Docker
    ├── SUBNET_SETUP.md        # Doc networking
    └── modules/
        ├── ecr/               # ECR repositories
        ├── alb/               # Application Load Balancer
        └── ecs/               # ECS Cluster + Services
```

---

## ⚙️ Setup Iniziale

### 1️⃣ Configura `.env` (root del progetto)

**Single Source of Truth** per tutta la configurazione:

```bash
# Copia template
cp .env.example .env

# Modifica SOLO questi parametri obbligatori:
nano .env
```

```bash
# Model ID (deve esistere nella tua region)
MODEL_ID="eu.anthropic.claude-sonnet-4-5-20250929-v1:0"

# Guardrail ID (crea prima su AWS Console → Bedrock → Guardrails)
GUARDRAIL_ID="ifdyuyzhup0s"

# AWS Region (TUTTE le risorse verranno create qui)
AWS_REGION=eu-central-1

# Repository GitLab per documentazione KB
GITLAB_REPO_URL=https://gitlab.alm.poste.it/...

# Knowledge Base ID (lascia vuoto se non esiste - verrà creata automaticamente)
KNOWLEDGE_BASE_ID=
```

### 2️⃣ Configura `terraform.tfvars`

```bash
cd infra_deploy/terraform
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars
```

**Parametri minimi**:
```terraform
vpc_id             = "vpc-xxxxx"           # La tua VPC
private_subnet_ids = ["subnet-xxx", ...]   # Subnet PUBBLICHE/PRIVATE
alb_subnet_ids     = ["subnet-xxx", ...]   # Subnet per ALB
alb_security_group_id = "sg-xxxxx"         # Security Group esistente

project_root = "C:/path/to/project"        # Path assoluto progetto
is_windows   = true                        # false se Linux/Mac
```

### 3️⃣ Verifica `pricing_config.json`

```bash
nano backend/pricing_config.json
```

Assicurati che contenga i prezzi corretti per il tuo `MODEL_ID` e le policy del tuo `GUARDRAIL_ID`.

---

## 🚀 Deploy Completo (One Command)

```bash
cd infra_deploy

# Linux/Mac/Git Bash
./deploy-all.sh

# Windows PowerShell
./deploy-all.ps1
```

### 📋 Fasi Automatiche

1. **Pre-flight Checks** ✅
   - Docker, AWS CLI, Terraform, Python
   - Verifica `.env` e `terraform.tfvars`
   - Validazione configurazione

2. **Knowledge Base Setup** 🧠
   - Se `KNOWLEDGE_BASE_ID` vuoto → Crea KB (S3 + OpenSearch + Bedrock)
   - Se `KNOWLEDGE_BASE_ID` presente → Verifica esistenza, crea se necessario
   - Sincronizza `terraform.tfvars` con `.env`
   - ⏱️ 5-10 minuti (solo primo deploy)

3. **Docker Build & Push** 🐳
   - Build backend (FastAPI) + frontend (React)
   - Push su ECR con tag `latest` + timestamp

4. **Deploy Infrastructure** ☁️
   - Terraform apply: ECR, ALB, ECS Cluster, Services
   - Rolling update automatico

5. **Summary** 🎉
   - Mostra ALB DNS, Log Groups, comandi utili

### ⏱️ Tempo Stimato

- **Primo deploy** (con KB): 15-25 minuti
- **Deploy con KB esistente**: 10-15 minuti
- **Update applicazione**: 3-5 minuti

### ✅ Verifica Deploy

```bash
# Ottieni ALB DNS
terraform output alb_dns_name

# Testa applicazione
curl http://<ALB_DNS>/
curl http://<ALB_DNS>/api/health

# Logs
aws logs tail /ecs/claude-chatbot-dev-backend --follow
```

---

## 🔄 Update Applicazione

```bash
# Rebuild + push
cd infra_deploy/terraform
./build-docker.sh

# Force deploy
aws ecs update-service \
  --cluster claude-chatbot-dev \
  --service claude-chatbot-dev-backend \
  --force-new-deployment
```

---

## 🛑 Cleanup

```bash
cd infra_deploy/terraform
terraform destroy  # ⚠️ Elimina TUTTO
```

---

## 🐛 Troubleshooting

| Problema | Soluzione |
|----------|-----------|
| `.env` mancante | `cp .env.example .env` e configura |
| `MODEL_ID/GUARDRAIL_ID` vuoti | Aggiungi nel `.env` |
| KB setup fallito | Controlla `knowledge-base-setup/kb_setup.log`, verifica VPN per GitLab clone |
| KB not found su AWS | Rimuovi `KNOWLEDGE_BASE_ID` dal `.env` (ricreerà automaticamente) |
| Tasks PENDING | Verifica subnet hanno Internet Gateway (`0.0.0.0/0 → igw-xxx`) |
| CannotPullContainerError | Verifica IAM permissions per ECR |
| ALB 502/503 | `aws logs tail /ecs/claude-chatbot-dev-backend --follow` |
| Docker build fails | `docker ps` per verificare Docker running |

---

## 📚 Comandi Utili

```bash
# Output Terraform
terraform output alb_dns_name

# Logs
aws logs tail /ecs/claude-chatbot-dev-backend --follow

# Restart ECS service
aws ecs update-service --cluster claude-chatbot-dev \
  --service claude-chatbot-dev-backend --force-new-deployment

# Scale service
aws ecs update-service --cluster claude-chatbot-dev \
  --service claude-chatbot-dev-backend --desired-count 3

# Health check ALB
aws elbv2 describe-target-health --target-group-arn <ARN>
```

---

## 💰 Costi Stimati

~**$63/mese** + Bedrock API (pay-per-use)

---

## ✅ Checklist Pre-Deploy

- [ ] AWS CLI configurato con **Default Profile** (`aws configure`)
- [ ] Docker Desktop running
- [ ] `.env` configurato (MODEL_ID, GUARDRAIL_ID, AWS_REGION, GITLAB_REPO_URL)
- [ ] `terraform.tfvars` configurato (VPC, Subnets, Security Groups)
- [ ] Subnet hanno Internet Gateway (`0.0.0.0/0 → igw-xxx`)
- [ ] Guardrail creato su AWS Console

---

**🚀 Deploy**: `cd infra_deploy && ./deploy-all.sh`
