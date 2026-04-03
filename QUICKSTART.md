# 🚀 Quick Start Guide

Guida rapida per avviare l'applicazione HCT Chatbot.

## ⚡ Avvio Rapido

### 1. Configurazione Iniziale (Solo la prima volta)

```bash
# Clone del progetto
git clone <repository-url>
cd amzon-bedrock-demo

# Setup Backend
python3 -m venv venv
source venv/bin/activate  # Linux/Mac
cd backend
pip install -r requirements.txt
cd ..

# Setup Frontend
cd frontend
npm install
cd ..

# Configura .env nella root del progetto
# Copia .env.example in .env 
```

### 2. Setup Knowledge Base (Prima volta o se KNOWLEDGE_BASE_ID vuoto)

Se nel file `.env` la variabile `KNOWLEDGE_BASE_ID` è vuota, devi creare la Knowledge Base:

```bash
cd knowledge-base-setup
python setup_knowledge_base.py
```

Lo script:
- ✅ Clona il repository GitLab con la documentazione (richiede VPN)
- ✅ Crea bucket S3 e carica i documenti
- ✅ Crea OpenSearch Serverless collection
- ✅ Crea Knowledge Base su Amazon Bedrock
- ✅ Aggiorna automaticamente il file `.env` con il `KNOWLEDGE_BASE_ID`

⏱️ **Tempo stimato**: 5-10 minuti

📚 **Guida completa**: Vedi [knowledge-base-setup/README.md](knowledge-base-setup/README.md)

### 3. Avvio Applicazione

**Terminale 1 - Backend:**
```bash
cd backend
source ../venv/bin/activate  # se usi venv
python main.py
```
✅ Backend su: http://localhost:8000

**Terminale 2 - Frontend:**
```bash
cd frontend
npm start
```
✅ Frontend su: http://localhost:3000

### 4. Usa l'Applicazione

Apri il browser: **http://localhost:3000**

## 📋 Checklist Configurazione

### Prerequisiti
- [ ] Python 3.8+ installato
- [ ] Node.js 16+ installato
- [ ] AWS CLI installato e configurato

### Configurazione AWS (Default Profile)
```bash
aws configure
# AWS Access Key ID: YOUR_ACCESS_KEY
# AWS Secret Access Key: YOUR_SECRET_KEY
# Default region name: eu-central-1
# Default output format: json
```
- [ ] AWS CLI configurato con **Default Profile**
- [ ] Verifica configurazione: `aws sts get-caller-identity`
- [ ] Accesso AWS Bedrock abilitato per Claude Sonnet 4.5

### File `.env` (root del progetto)
- [ ] File `.env` creato da `.env.example`
- [ ] `MODEL_ID` configurato (es. `eu.anthropic.claude-sonnet-4-5-20250929-v1:0`)
- [ ] `GUARDRAIL_ID` configurato (crea prima su AWS Console)
- [ ] `AWS_REGION` configurato (es. `eu-central-1`)
- [ ] `GITLAB_REPO_URL` configurato (per Knowledge Base)
- [ ] `KNOWLEDGE_BASE_ID` (lascia vuoto per auto-creazione)

### Installazione Dipendenze
- [ ] Dipendenze backend installate (`pip install -r requirements.txt`)
- [ ] Dipendenze frontend installate (`npm install`)

## 🔧 Comandi Utili

### Backend
```bash
# Avvio
cd backend && python main.py

# Documentazione API
http://localhost:8000/docs

# Health check
curl http://localhost:8000/health
```

### Frontend
```bash
# Avvio dev server
cd frontend && npm start

# Build produzione
cd frontend && npm run build
```

## ❓ Problemi Comuni

**Backend non si avvia:**
- Verifica che il file `.env` esista nella root
- Controlla le credenziali AWS
- Assicurati che `boto3` sia installato

**Frontend non si connette al backend:**
- Verifica che il backend sia in esecuzione su porta 8000
- Controlla `REACT_APP_API_URL` in `frontend/.env`

**Errore "Access Denied" su AWS:**
- Verifica le credenziali AWS
- Controlla di aver abilitato l'accesso a Claude Sonnet 4.5 in AWS Bedrock

## 📚 Documentazione Completa

Leggi il [README.md](../README.md) completo per dettagli su:
- Architettura del sistema
- API endpoints
- Configurazione Guardrails
- Monitoraggio costi
- Troubleshooting avanzato
