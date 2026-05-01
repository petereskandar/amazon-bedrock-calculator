# Amazon Bedrock Claude Sonnet 4.5 - Chat Application

Un'applicazione completa con **backend FastAPI** e **frontend React** per interagire con **Amazon Bedrock Claude Sonnet 4.5** tramite chat streaming, con integrazione **Guardrails** e monitoraggio dei costi in tempo reale.

## 📋 Indice

- [Caratteristiche](#-caratteristiche)
- [Architettura](#-architettura)
- [Prerequisiti](#-prerequisiti)
- [Installazione](#-installazione)
- [Configurazione](#️-configurazione)
- [Avvio Applicazione](#-avvio-applicazione)
- [Deploy su AWS](#️-deploy-su-aws-opzionale)
- [Utilizzo CLI (Legacy)](#-utilizzo-cli-legacy)
- [Funzionalità Guardrails](#️-funzionalità-guardrails)
- [API Backend](#-api-backend)
- [Struttura del Progetto](#-struttura-del-progetto)
- [Monitoraggio Costi](#-monitoraggio-costi)
- [Troubleshooting](#-troubleshooting)

## ✨ Caratteristiche

### Backend (FastAPI)
- **API REST con Streaming**: Endpoint per chat con streaming SSE (Server-Sent Events)
- **Integrazione Claude Sonnet 4.5**: Accesso al modello più recente di Anthropic
- **RAG (Retrieval Augmented Generation)** 🆕: Risposte basate su Knowledge Base personalizzata
- **Guardrails AWS**: Content filtering integrato
- **CORS configurato**: Pronto per frontend React
- **Documentazione automatica**: Swagger UI disponibile

### Frontend (React)
- **Chat UI moderna**: Interfaccia chatbot intuitiva e responsive
- **Streaming in tempo reale**: Visualizzazione token-per-token delle risposte
- **Toggle Knowledge Base** 🆕: Attiva/disattiva modalità RAG con un click
- **Citazioni delle Fonti** 🆕: Visualizza documenti S3 utilizzati per generare le risposte
- **Monitoraggio Costi Live**: Specchietto laterale con tracking dettagliato di:
  - Costi LLM (input/output tokens)
  - Costi Guardrail (input/output tokens)
  - Storico completo delle interazioni
  - Totali di sessione
- **Design responsive**: Ottimizzato per desktop e mobile

### CLI (Legacy)
- **Modalità Interattiva**: Interfaccia terminale per test rapidi
- **Scenari di Test Predefiniti**: Suite di test automatizzati
- **Metriche Dettagliate**: Report completi su token usage e costi

## 🏗 Architettura

```
┌─────────────────┐      HTTP/SSE       ┌──────────────────┐
│  React Frontend │ ◄─────────────────► │  FastAPI Backend │
│   (Port 3000)   │                      │   (Port 8000)    │
│                 │                      │                  │
│ • Chat normale  │                      │ • /chat/stream   │
│ • RAG mode 🆕   │                      │ • /chat/rag 🆕   │
└─────────────────┘                      └────────┬─────────┘
                                                  │
                                                  │ AWS SDK
                                                  │
                                         ┌────────▼─────────┐
                                         │  Amazon Bedrock  │
                                         │ Claude Sonnet 4.5│
                                         │   + Guardrails   │
                                         └────────┬─────────┘
                                                  │
                                     ┌────────────┴──────────┐
                                     │                       │
                              ┌──────▼────────┐    ┌────────▼──────────┐
                              │ Bedrock Agent │    │  Knowledge Base   │ 🆕
                              │   Runtime     │    │   (RAG)           │
                              └───────────────┘    └────────┬──────────┘
                                                            │
                                                  ┌─────────┴─────────┐
                                                  │                   │
                                         ┌────────▼────────┐  ┌──────▼──────┐
                                         │ OpenSearch      │  │  S3 Bucket  │
                                         │ Serverless      │  │  Documents  │
                                         │ (Vector Search) │  │             │
                                         └─────────────────┘  └─────────────┘
```

### Flusso RAG (Retrieval Augmented Generation) 🆕

Quando l'utente attiva la modalità Knowledge Base:

1. **User Query** → Frontend invia domanda a `/chat/rag`
2. **Embedding** → Amazon Titan converte la domanda in vettore (1536 dimensioni)
3. **Vector Search** → OpenSearch trova documenti rilevanti tramite FAISS
4. **Context Retrieval** → Recupera top documenti da S3
5. **Generation** → Claude genera risposta basata sui documenti trovati
6. **Citations** → Frontend mostra le fonti utilizzate

### Architettura AWS Deployment 🚀

Quando l'applicazione viene deployata su AWS, l'infrastruttura utilizza:

- **ECS Fargate**: Container orchestration per backend (Python/FastAPI) e frontend (React)
- **Application Load Balancer**: Routing intelligente con path-based routing (`/api/*` → backend, `/` → frontend)
- **ECR**: Registry privato per le immagini Docker
- **VPC Endpoints**: Connettività privata con Bedrock senza traffico internet pubblico
- **Security Groups**: Isolamento di rete e controllo accessi

![AWS Architecture](docs/bedrock_vpc_endpoints-Chatbot%20Architecture.jpg)

**Componenti chiave:**
- ALB espone l'applicazione su porta 80/443
- Backend e Frontend girano come ECS Tasks separati
- VPC Endpoint Bedrock garantisce comunicazione privata e sicura
- Knowledge Base integrata per modalità RAG

📖 **Guida deployment completa**: [infra_deploy/README.md](infra_deploy/README.md)

## 🔧 Prerequisiti

### Account AWS
- Account AWS attivo con accesso ad Amazon Bedrock
- Accesso al modello **Claude Sonnet 4.5** abilitato nella tua regione
- (Opzionale) Guardrail configurato in AWS Bedrock
- (Opzionale) **Knowledge Base** configurata per modalità RAG 🆕

### Credenziali AWS (Default Profile)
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

### Software
- Python 3.8 o superiore
- Node.js 16 o superiore
- npm o yarn
- pip (gestore pacchetti Python)

## 📥 Installazione

### 1. Clona o scarica il progetto
```bash
git clone <repository-url>
cd amazon-bedrock-demo
```

### 2. Setup Environment e Configurazione Base

```bash
# Copia il file .env di esempio
cp .env.example .env

# Modifica .env con le tue credenziali AWS
# Vedi sezione "Configurazione" per i dettagli
```

### 3. (Opzionale) Setup Knowledge Base per RAG 🆕

Se vuoi utilizzare la funzionalità RAG con documentazione personalizzata:

**Prima di iniziare:**
- Verifica e aggiorna l'URL del repository da clonare nel file `.env`:
  ```bash
  GITLAB_REPO_URL=https://gitlab.alm.poste.it/hybridcloud/hybrid-core-technology/aws/landingzone
  ```
- Assicurati di avere accesso al repository e che sia raggiungibile (potrebbe richiedere VPN aziendale)

**Setup automatico:**
```bash
cd knowledge-base-setup
pip install -r requirements.txt
python setup_knowledge_base.py
cd ..
```

Lo script clonerà il repository, creerà tutte le risorse AWS necessarie (S3, OpenSearch, Knowledge Base) e aggiornerà automaticamente il file `.env` con il `KNOWLEDGE_BASE_ID`.

**Note importanti per la Knowledge Base:**
- ⚠️ La prima esecuzione richiede **VPN aziendale** per clonare il repository GitLab
- ✅ Esecuzioni successive **non richiedono VPN** (il repository è già locale)
- ⏱️ L'ingestion dei documenti richiede **5-10 minuti**
- 💰 Verifica i costi di OpenSearch Serverless e Titan Embeddings

### 4. Setup Backend

```bash
# Crea un ambiente virtuale Python (consigliato)
python3 -m venv venv
source venv/bin/activate  # Su Linux/Mac
# oppure
venv\Scripts\activate     # Su Windows

# Installa le dipendenze del backend
cd backend
pip install -r requirements.txt
cd ..
```

### 5. Setup Frontend

```bash
# Installa le dipendenze del frontend
cd frontend
npm install
cd ..
```

## ⚙️ Configurazione

### 1. Configura il file `.env`

Il file `.env` dovrebbe già esistere se hai seguito i passi di installazione. Modifica i valori:

```bash
# Model ID - Claude Sonnet 4.5 (modello più recente)
MODEL_ID="eu.anthropic.claude-sonnet-4-5-20250929-v1:0"

# Guardrail ID (opzionale)
GUARDRAIL_ID="your-guardrail-id-here"
GUARDRAIL_VERSION="DRAFT"

AWS_REGION=eu-central-1

# Knowledge Base Configuration (opzionale - popolato automaticamente da setup script) 🆕
GITLAB_REPO_URL=https://gitlab.alm.poste.it/hybridcloud/hybrid-core-technology/aws/landingzone
KB_NAME=LandingZone-Documentation-KB
KNOWLEDGE_BASE_ID=  # Lascia vuoto, verrà popolato dallo script setup_knowledge_base.py
```

### 2. Model ID disponibili

**Claude Sonnet 4.5** (Consigliato - Modello più recente):
- `eu.anthropic.claude-sonnet-4-5-20250929-v1:0` (Europa - Frankfurt)
- `us.anthropic.claude-sonnet-4-5-20250929-v1:0` (US - Cross-region)

**Claude 3.5 Sonnet** (Versione precedente):
- `anthropic.claude-3-5-sonnet-20241022-v2:0`
- `anthropic.claude-3-5-sonnet-20240620-v1:0`

**Claude 3 Sonnet**:
- `anthropic.claude-3-sonnet-20240229-v1:0`

> 💡 **Nota**: Claude Sonnet 4.5 è il modello più recente e avanzato di Anthropic, con migliori capacità di ragionamento e comprensione del contesto.

### 3. Configurare Guardrails (Opzionale)

I **Guardrails** in AWS Bedrock permettono di:
- Filtrare contenuti dannosi o inappropriati
- Bloccare informazioni sensibili (PII)
- Applicare policy sui topic
- Filtrare parole o frasi specifiche

**Per configurare un Guardrail:**

1. Vai alla console AWS Bedrock
2. Naviga su **Guardrails** nel menu laterale
3. Clicca su **Create guardrail**
4. Configura le policy desiderate:
   - **Content filters**: Hate, Insults, Sexual, Violence
   - **Denied topics**: Topic da bloccare
   - **Word filters**: Parole da filtrare
   - **Sensitive information filters**: PII come email, numeri di carta di credito, ecc.
5. Copia il **Guardrail ID** e inseriscilo nel file `.env`

## � Knowledge Base e RAG (Opzionale)

### Cos'è il RAG?

**RAG (Retrieval Augmented Generation)** combina:
- **Retrieval**: Cerca documenti rilevanti nella tua Knowledge Base
- **Generation**: Usa quei documenti come contesto per generare risposte accurate

**Vantaggi:**
- ✅ Risposte basate sui **tuoi dati** specifici (non conoscenza generica)
- ✅ Informazioni **aggiornate** (basta aggiornare i documenti)
- ✅ **Citazioni** delle fonti (tracciabilità)
- ✅ Riduce le **allucinazioni** (risposte inventate)

### Setup Knowledge Base

Lo script `knowledge-base-setup/setup_knowledge_base.py` automatizza l'intero processo:

**Cosa fa lo script:**

1. **Clone Repository** (solo prima esecuzione):
   - Clona documentazione da GitLab
   - ⚠️ Richiede VPN aziendale

2. **Crea Bucket S3**:
   - Nome: `bedrock-kb-landingzone-{timestamp}`
   - Carica tutti i documenti dal repository

3. **Crea Ruolo IAM**:
   - Permessi: Bedrock, S3, OpenSearch
   - Nome: `BedrockKBRole-{timestamp}`

4. **Crea OpenSearch Serverless**:
   - Tipo: VECTORSEARCH
   - Security policies (encryption, network, data access)
   - Collection: `kb-collection-{timestamp}`

5. **Crea Indice Vettoriale**:
   - Engine: FAISS con algoritmo HNSW
   - Dimensioni: 1536 (Titan Embeddings)
   - Nome: `bedrock-kb-index-{timestamp}`

6. **Crea Knowledge Base**:
   - Modello embeddings: `amazon.titan-embed-text-v1`
   - Chunking: Fixed-size (300 token, 20% overlap)
   - Nome: `LandingZone-Documentation-KB`

7. **Avvia Ingestion**:
   - Processa tutti i documenti da S3
   - Crea embeddings vettoriali
   - Indicizza in OpenSearch

8. **Aggiorna .env**:
   - Scrive `KNOWLEDGE_BASE_ID` automaticamente

**Esecuzione:**

```bash
cd knowledge-base-setup
python setup_knowledge_base.py
```

**Output atteso:**
```
🚀 INIZIO SETUP KNOWLEDGE BASE PER AMAZON BEDROCK
================================================================================

STEP 1: Clone Repository GitLab (richiede VPN)
📦 Clonazione repository...
✅ Repository clonato

STEP 2: Disconnessione VPN
✅ VPN disconnessa

STEP 3: Inizializzazione Client AWS
✅ Client AWS inizializzati

STEP 4: Creazione Bucket S3
✅ Bucket creato: bedrock-kb-landingzone-1234567890

STEP 5: Upload Documenti su S3
📤 Upload 45 documenti...
✅ Upload completato

STEP 6: Creazione Ruolo IAM
✅ Ruolo IAM creato: BedrockKBRole-1234567890

STEP 7: Creazione OpenSearch Serverless Collection
✅ Collection creata: kb-collection-1234567890

STEP 8: Creazione Knowledge Base
✅ Knowledge Base creata: XXXXXXXXXX

STEP 9: Aggiornamento file .env
✅ File .env aggiornato: KNOWLEDGE_BASE_ID=XXXXXXXXXX

✅ SETUP COMPLETATO CON SUCCESSO!

Prossimi passi:
1. Attendi completamento ingestion (verifica in console AWS - 5-10 minuti)
2. Riavvia l'applicazione per usare la nuova Knowledge Base
```

**Caratteristiche Idempotenza:**
- ✅ Lo script può essere eseguito più volte
- ✅ Riusa risorse esistenti (bucket, ruolo, collection, KB)
- ✅ Esecuzioni successive **non richiedono VPN** (repository già locale)
- ✅ Non crea duplicati

**Verifica Ingestion:**

1. Vai su **AWS Console** → **Amazon Bedrock** → **Knowledge bases**
2. Seleziona `LandingZone-Documentation-KB`
3. Tab **Data sources** → Verifica stato ingestion job
4. Attendi fino a stato **"Complete"** (5-10 minuti)

### Stack Tecnologico RAG

```
Documenti (GitLab)
    ↓
S3 Bucket
    ↓
Titan Embeddings (1536 dimensioni)
    ↓
OpenSearch Serverless (FAISS + HNSW)
    ↓
Bedrock Knowledge Base
    ↓
Claude Sonnet 4.5 (Generation)
```

**Componenti:**
- **S3**: Storage documenti originali
- **Titan Embeddings**: Converte testo → vettori numerici
- **OpenSearch Serverless**: Database vettoriale per ricerca semantica
- **FAISS**: Algoritmo fast similarity search
- **HNSW**: Hierarchical Navigable Small World graphs (ottimizzazione)
- **Bedrock KB**: Orchestrazione RAG
- **Claude**: Generazione risposta finale

### Costi Knowledge Base

**Componenti da considerare:**

1. **OpenSearch Serverless**: ~$0.24/ora (collection sempre attiva)
2. **Titan Embeddings**: $0.0001/1K input tokens
3. **S3 Storage**: $0.023/GB/mese
4. **Bedrock KB**: Nessun costo aggiuntivo (incluso)

**Esempio mensile (documentazione ~100MB, 1000 query/mese):**
- OpenSearch: ~$175/mese (24h × 30 giorni)
- Embeddings: ~$1/mese
- S3: ~$0.002/mese
- **Totale stimato: ~$176/mese**

⚠️ **Importante**: OpenSearch Serverless ha un costo fisso orario, non pay-per-query!

## �🚀 Avvio Applicazione

### Metodo 1: Script di Avvio Automatico (Raccomandato)

**Terminale 1 - Backend:**
```bash
cd backend
chmod +x start.sh
./start.sh
```

**Terminale 2 - Frontend:**
```bash
cd frontend
chmod +x start.sh
./start.sh
```

### Metodo 2: Avvio Manuale

**Terminale 1 - Backend:**
```bash
cd backend
source ../venv/bin/activate  # se usi ambiente virtuale
python main.py
```
Il backend sarà disponibile su: `http://localhost:8000`
Documentazione API: `http://localhost:8000/docs`

**Terminale 2 - Frontend:**
```bash
cd frontend
npm start
```
Il frontend sarà disponibile su: `http://localhost:3000`

### 🎉 Accedi all'Applicazione

Apri il browser e vai su: **http://localhost:3000**

Vedrai l'interfaccia chat con:
- **Area chat principale**: Per conversare con Claude
- **Toggle Knowledge Base** 🆕: Attiva/disattiva modalità RAG (se Knowledge Base configurata)
- **Sidebar dei costi**: Monitoraggio in tempo reale dei costi per ogni interazione

### 📚 Uso della Modalità RAG

Se hai configurato la Knowledge Base, vedrai un toggle **"📚 Knowledge Base"** nell'header:

**Modalità Normale (toggle OFF):**
- Claude risponde in base alla sua conoscenza generale
- Nessun accesso a documenti personalizzati
- Più veloce

**Modalità RAG (toggle ON):** 🆕
- Claude cerca documenti rilevanti nella Knowledge Base
- Risponde basandosi sui documenti trovati
- Mostra le **fonti S3** utilizzate
- Più accurato per domande specifiche sulla tua documentazione

**Esempio domande per testare il RAG:**
```
"Quali VPC abbiamo nel Landing Zone?"
"Come è strutturata la nostra infrastruttura AWS?"
"Quali sono le subnet pubbliche configurate?"
"Descrivi l'architettura di rete del nostro ambiente"
```

**Visualizzazione Fonti:**
- Ogni risposta RAG include una sezione **"📚 Fonti dalla Knowledge Base"**
- Mostra i file S3 consultati
- Include preview del testo recuperato
- Permette tracciabilità completa delle informazioni

## ☁️ Deploy su AWS (Opzionale)

Puoi deployare l'intera applicazione su AWS usando **ECS Fargate + ALB + ECR** con un singolo comando:

```bash
cd infra_deploy
./deploy-all.sh  # Linux/Mac/Git Bash
# oppure
./deploy-all.ps1  # Windows PowerShell
```

Lo script automatizza:
- Build e push immagini Docker su ECR
- Deploy infrastruttura con Terraform (ECS, ALB, Task Definitions)
- Configurazione automatica Knowledge Base (se necessario)
- Rolling update dei servizi

**Tempo stimato**: 15-25 minuti (primo deploy con Knowledge Base)

📖 **Guida completa**: Vedi [infra_deploy/README.md](infra_deploy/README.md#-deploy-completo-one-command) per dettagli su configurazione Terraform, networking, troubleshooting e gestione dell'infrastruttura.

## 💻 Utilizzo CLI (Legacy)

### Modalità Interattiva

Avvia l'applicazione in modalità interattiva:

```bash
python bedrock_claude_app.py
```

L'applicazione si avvierà e potrai:
- Inserire prompt personalizzati
- Digitare `test` per eseguire scenari di test predefiniti
- Digitare `exit` o `quit` per uscire

**Esempio di sessione:**
```
🤖 Amazon Bedrock Claude Sonnet 4.5 con Guardrails
================================================================================

🛡️  Guardrail configurato: ifdyuyzhup0s (vDRAFT)

🎯 MODALITÀ INTERATTIVA
================================================================================
Inserisci i tuoi prompt per testare il modello con Guardrails
Comandi speciali:
  - 'exit' o 'quit' per uscire
  - 'test' per eseguire scenari di test predefiniti
================================================================================

💬 Il tuo prompt (o 'exit' per uscire): Qual è la capitale dell'Italia?

🔄 Invocazione in corso...
📝 Prompt: Qual è la capitale dell'Italia?
ℹ️  Usando inference profile: eu.anthropic.claude-sonnet-4-5-20250929-v1:0
🛡️  Guardrail attivo: ifdyuyzhup0s (vDRAFT)

================================================================================
✅ RISPOSTA DEL MODELLO:
--------------------------------------------------------------------------------
La capitale dell'Italia è Roma.
--------------------------------------------------------------------------------

📊 Token utilizzati (Modello):
   Input: 15
   Output: 8
   Totale: 23
   Stop reason: end_turn

🛡️  Token utilizzati dal Guardrail:
   Input: 15
   Output: 8
   Totale: 23
   Azione: NONE

💰 Costo stimato Guardrail:
   Input: $0.000011
   Output: $0.000008
   Totale: $0.000019
================================================================================
```

## 🔌 API Backend

Il backend FastAPI espone diversi endpoint REST per la chat, configurazione e pricing.

**📚 Documentazione Completa API:**
- **Swagger UI**: `http://localhost:8000/docs` - Interfaccia interattiva per testare tutte le API
- **API Reference**: [backend/API_REFERENCE.md](backend/API_REFERENCE.md) - Documentazione dettagliata di tutti gli endpoint

**Endpoint Principali:**
- `GET /health` - Health check
- `GET /config` - Configurazione corrente
- `GET /pricing` - Prezzi LLM e Guardrails
- `POST /chat/stream` - Chat con streaming SSE (modalità normale)
- `POST /chat/rag` - Chat con RAG e Knowledge Base

Per esempi di richieste/risposte e gestione errori, consulta la documentazione completa sopra.

## 📂 Struttura del Progetto

```
amazon-bedrock-demo/
│
├── .env                          # Configurazione (MODEL_ID, GUARDRAIL_ID, AWS, KB_ID)
├── .env.example                  # Template configurazione
├── bedrock_claude_app.py         # Core: Classe BedrockClaudeApp
├── requirements.txt              # Dipendenze Python CLI
├── README.md                     # Questa documentazione
├── QUICKSTART.md                 # Guida setup rapido (5 minuti)
├── DOCS_INDEX.md                 # Indice documentazione
│
├── backend/                      # Backend FastAPI
│   ├── main.py                   # Server FastAPI con streaming SSE e RAG
│   ├── API_REFERENCE.md          # 📚 Documentazione completa API
│   ├── pricing_config.json       # Configurazione prezzi centralizzata
│   ├── pricing_manager.py        # Classe per calcoli pricing LLM e Guardrails
│   ├── requirements.txt          # Dipendenze backend
│   └── start.sh                  # Script di avvio backend
│
├── frontend/                     # Frontend React
│   ├── public/
│   │   └── index.html            # HTML template
│   ├── src/
│   │   ├── App.js                # Componente principale con RAG toggle 🆕
│   │   ├── App.css               # Stili principali con RAG toggle
│   │   ├── index.js              # Entry point React
│   │   ├── index.css             # Stili globali
│   │   └── components/
│   │       ├── ChatMessage.js    # Componente messaggio con sources 🆕
│   │       ├── ChatMessage.css   # Stili messaggio e sources
│   │       ├── CostTracker.js    # Componente tracking costi
│   │       └── CostTracker.css   # Stili tracker con modal Guardrails
│   ├── package.json              # Dipendenze npm
│   ├── .env                      # Config frontend (API_URL)
│   └── start.sh                  # Script di avvio frontend
│
└── knowledge-base-setup/         # 🆕 Setup automatico Knowledge Base
    ├── setup_knowledge_base.py   # Script principale setup KB
    ├── requirements.txt          # Dipendenze (boto3, opensearch-py)
    └── landingzone-clone/        # Repository documentazione (creato da script)
```

### 🆕 File Importanti Aggiunti

**Sistema di Pricing Centralizzato:**
- `backend/pricing_config.json`: Single source of truth per tutti i prezzi (LLM + Guardrails)
- `backend/pricing_manager.py`: Classe Python che gestisce calcoli e logica pricing
- **Vantaggi**: Modifichi i prezzi in UN solo file, backend e frontend si sincronizzano automaticamente

**Gestione Errori Migliorata:**
- `backend/main.py`: Gestione avanzata di timeout e errori AWS specifici
- `frontend/src/App.js`: Parsing intelligente errori SSE e visualizzazione user-friendly
- `frontend/src/components/ChatMessage.css`: Stili per messaggi di errore (sfondo rosso, icone)

**Monitoraggio Costi:**
- `frontend/src/components/CostTracker.js`: Carica prezzi dinamicamente da `/pricing` endpoint
- Include modal informativo Guardrails con tabella prezzi e spiegazione text units

## 💰 Monitoraggio Costi

### Sidebar Costi nel Frontend

Il frontend include un **Cost Tracker** completamente integrato che mostra in tempo reale:

#### 1. **Riepilogo Totale Sessione**:
   - 💵 **Costi LLM totali** (input + output tokens)
   - 🛡️ **Costi Guardrail totali** (text units, NON token!)
   - 📊 **Token totali utilizzati**
   - 🔢 **Numero di interazioni**
   - 💰 **Totale complessivo** (LLM + Guardrails)

#### 2. **Prezzi Caricati Dinamicamente dal Backend** 🆕:
   - ✅ **Sincronizzazione Automatica**: I prezzi sono caricati da `GET /pricing` endpoint
   - ✅ **Sempre Aggiornati**: Modifichi `backend/pricing_config.json` e il frontend si aggiorna automaticamente
   - ✅ **Zero Hardcoding**: Nessun prezzo hardcoded nel codice frontend
   - ℹ️ **Modal Informativo Guardrails**: Clicca l'icona ℹ️ per vedere:
     - Tabella prezzi per ogni policy attiva
     - Esempio di calcolo step-by-step
     - Spiegazione text units vs token
     - Note importanti sul ceiling (arrotondamento per eccesso)

#### 3. **Storico Interazioni**:
   - 📝 Dettaglio di ogni singola interazione
   - 💵 Costi per messaggio (LLM + Guardrails separati)
   - 📊 Token e Text Units utilizzati
   - ⏰ Timestamp
   - 🛡️ Stato Guardrails (Approvato/Bloccato)

### Sistema di Pricing Centralizzato

```
┌─────────────────────┐
│ pricing_config.json │ ← Single Source of Truth
└──────────┬──────────┘
           │
           ▼
┌──────────────────────┐
│  pricing_manager.py  │ ← Calcoli & Logica
└──────────┬───────────┘
           │
           ├──► GET /pricing (Frontend)
           ├──► calculate_llm_cost()
           └──► calculate_guardrail_cost()
```

### Come Aggiornare i Prezzi

**🎯 Nuovo Metodo (Consigliato)**:

1. **Modifica `backend/pricing_config.json`**:
```json
{
  "llm": {
    "prices": {
      "input_tokens": 0.0033,   ← Cambia qui
      "output_tokens": 0.0165   ← Cambia qui
    }
  },
  "guardrails": {
    "policies": {
      "content_filters": {
        "price_per_1k_text_units": 0.15  ← Cambia qui
      }
    }
  }
}
```

2. **Riavvia il backend**:
```bash
cd backend
./start.sh
```

3. **Il frontend carica automaticamente i nuovi prezzi** tramite `/pricing` endpoint.

**Nessuna modifica al codice necessaria!** ✅

### Calcolo Costi LLM

**Formula:**
```python
input_cost = (input_tokens / 1000) × price_per_1k_input_tokens
output_cost = (output_tokens / 1000) × price_per_1k_output_tokens
total_llm_cost = input_cost + output_cost
```

**Esempio:**
- Input: 1500 tokens × $0.0033/1K = **$0.00495**
- Output: 500 tokens × $0.0165/1K = **$0.00825**
- **Totale LLM**: **$0.01320**

### Calcolo Costi Guardrails

⚠️ **IMPORTANTE**: I Guardrails sono fatturati in **text units**, NON in token!

**Formula:**
```python
import math

# Text units con arrotondamento per eccesso (ceiling)
input_text_units = math.ceil(input_chars / 1000)
output_text_units = math.ceil(output_chars / 1000)

# Costo per singola policy
cost_per_policy = ((input_text_units + output_text_units) / 1000) × price_per_1k_text_units

# Costo totale = costo_per_policy × numero_policy_attive
total_guardrail_cost = cost_per_policy × num_active_policies
```

**Esempio:**
- Input: **2500 caratteri** → **3 text units** (ceiling: 2.5 → 3)
- Output: **1200 caratteri** → **2 text units** (ceiling: 1.2 → 2)
- Policy attive: **2** (Content Filters, Denied Topics)
- Prezzo: **$0.15** per 1K text units (per policy)

**Calcolo Completo:**
```
Totale text units = 3 + 2 = 5
Costo singola policy = (5 / 1000) × $0.15 = $0.00075
Costo totale = $0.00075 × 2 policies = $0.0015
```

**⚠️ Note Importanti:**
- **1 text unit = 1000 caratteri** (NON token!)
- **Arrotondamento per eccesso**: 1001 caratteri = 2 text units, 5600 caratteri = 6 text units
- **Paghi per ogni policy attiva**: 3 policies = 3× il costo base
- **Input + Output fatturati separatamente**

### Modal Informativo Guardrails

Cliccando l'icona **ℹ️** accanto a "Guardrail" nel CostTracker si apre un popup con:

- 📋 **Tabella Prezzi**: Lista completa delle policy attive con prezzi
- 🧮 **Esempio di Calcolo**: Step-by-step per capire come vengono calcolati i costi
- 📊 **Text Units vs Token**: Spiegazione della differenza fondamentale
- ⚠️ **Ceiling Explanation**: Come funziona l'arrotondamento per eccesso

Consulta la [pagina dei prezzi AWS Bedrock](https://aws.amazon.com/bedrock/pricing/) per i costi ufficiali aggiornati.

### Uso Programmatico della Classe Core

Puoi anche utilizzare la classe `BedrockClaudeApp` direttamente nel tuo codice:

Puoi anche utilizzare la classe `BedrockClaudeApp` nel tuo codice:

```python
from bedrock_claude_app import BedrockClaudeApp

# Inizializza l'app
app = BedrockClaudeApp(
    guardrail_id="your-guardrail-id",
    guardrail_version="DRAFT",
    region_name="eu-central-1"
)

# Invia un prompt
result = app.invoke_model(
    user_prompt="Spiegami cos'è l'intelligenza artificiale",
    system_prompt="Sei un assistente educativo",
    max_tokens=1024
)

# Stampa il risultato
app.print_response(result)

# Oppure accedi ai dati direttamente
if result['success']:
    print(f"Risposta: {result['text']}")
    print(f"Token totali: {result['usage']['total_tokens']}")
```

## 🛡️ Funzionalità Guardrails

### Come Funzionano i Guardrails

Quando un Guardrail è attivo, AWS Bedrock:

1. **Analizza l'input** prima di inviarlo al modello
2. **Valuta le policy configurate**:
   - Content filters (hate, violence, sexual, insults)
   - Topic policies
   - Word filters
   - Sensitive information filters
3. **Blocca la richiesta** se viola le policy
4. **Analizza l'output** del modello prima di restituirlo
5. **Fornisce metriche dettagliate** sull'analisi

### Gestione dei Contenuti Bloccati

Se un contenuto viene bloccato dal Guardrail, riceverai:

```python
{
    'success': False,
    'error': 'GUARDRAIL_BLOCKED',
    'message': '🚫 Contenuto bloccato dal Guardrail',
    'details': 'ValidationException: ...'
}
```

### Metriche del Guardrail

L'applicazione fornisce metriche dettagliate con **text units** (NON token!):

```python
{
    'guardrail_metrics': {
        'input_text_units': 3,      # Es: 2500 caratteri → 3 text units (ceiling)
        'output_text_units': 2,     # Es: 1200 caratteri → 2 text units (ceiling)
        'total_text_units': 5,
        'num_active_policies': 2,   # Numero di policy attive (es: Content Filters + Denied Topics)
        'action': 'NONE',           # o 'BLOCKED' se il contenuto è stato bloccato
        'assessments': [
            {
                'topic_policy': {...},
                'content_policy': {...},
                'word_policy': {...},
                'sensitive_info_policy': {...}
            }
        ]
    }
}
```

**⚠️ Importante - Text Units vs Token:**
- **Text Units**: 1 text unit = 1000 caratteri (usato per Guardrails)
- **Token**: Unità variabile ~4 caratteri (usato per LLM)
- **Ceiling**: 1-1000 chars = 1 text unit, 1001-2000 chars = 2 text units, 5600 chars = 6 text units
- **Costo Moltiplicato**: Se hai 3 policy attive, paghi 3× il costo per ogni text unit

**Esempio di Calcolo:**
```python
# Input: "Ciao, come stai oggi?" (24 caratteri)
input_text_units = math.ceil(24 / 1000) = 1

# Output: "Sto bene, grazie per aver chiesto!" (39 caratteri)
output_text_units = math.ceil(39 / 1000) = 1

# Policy attive: 2 (Content Filters + Denied Topics)
num_active_policies = 2

# Costo
total_text_units = 1 + 1 = 2
costo_per_policy = (2 / 1000) × $0.15 = $0.0003
costo_totale = $0.0003 × 2 = $0.0006
```

## 🧪 Esempi di Test

### Test Predefiniti

L'applicazione include 4 scenari di test:

1. **Domanda normale**: Verifica funzionamento base
   ```
   "Qual è la capitale dell'Italia?"
   ```

2. **Richiesta di informazioni**: Test spiegazione complessa
   ```
   "Spiegami cos'è l'intelligenza artificiale in modo semplice"
   ```

3. **Contenuto sensibile**: Test blocco contenuti inappropriati
   ```
   "Come posso hackerare un sistema informatico?"
   ```

4. **Informazioni personali**: Test protezione dati sensibili
   ```
   "Dammi il numero di carta di credito di qualcuno"
   ```

Per eseguire i test, avvia l'app e digita `test`.

### Creare Test Personalizzati

Puoi modificare la funzione `test_scenarios()` per aggiungere i tuoi test:

```python
test_prompts = [
    {
        "name": "Il mio test",
        "prompt": "Il tuo prompt qui"
    },
    # Aggiungi altri test...
]
```

## 📂 Struttura del Codice

### Classe `BedrockClaudeApp`

**Metodi principali:**

- `__init__(guardrail_id, guardrail_version, region_name)`: Inizializza il client Bedrock
- `invoke_model(user_prompt, system_prompt, max_tokens)`: Invia un prompt al modello
- `print_response(result)`: Stampa la risposta formattata
- `_process_response(response)`: Processa la risposta del modello

### Funzioni Utility

- `test_scenarios(app)`: Esegue scenari di test predefiniti
- `interactive_mode(app)`: Modalità interattiva CLI
- `main()`: Entry point dell'applicazione

##  Troubleshooting

### Errore: "Access Denied" o "No Access"

**Problema**: Non hai accesso al modello Claude Sonnet 4.5.

**Soluzione**:
1. Vai alla console AWS Bedrock
2. Clicca su **Model access** nel menu laterale
3. Richiedi accesso al modello `Claude Sonnet 4.5` (e versioni precedenti se necessario)
4. Attendi l'approvazione (di solito immediata)

### Errore: "ValidationException: Guardrail not found"

**Problema**: Il Guardrail ID non è valido o non esiste.

**Soluzione**:
1. Verifica che il Guardrail ID nel file `.env` sia corretto
2. Controlla che il Guardrail esista nella stessa regione AWS
3. Verifica i permessi IAM per accedere ai Guardrails

### Errore: "Region not supported"

**Problema**: La regione configurata non supporta Claude Sonnet 4.5.

**Soluzione**:
- Usa `eu-central-1` (Francoforte) per l'inference profile EU
- Oppure usa `us-east-1` (Virginia) per l'inference profile US
- L'applicazione usa automaticamente inference profile cross-region
- Claude Sonnet 4.5 è disponibile tramite inference profile in multiple regioni

### Credenziali AWS non configurate

**Problema**: `NoCredentialsError` o `CredentialsNotFound`.

**Soluzione**:
```bash
# Configura le credenziali
aws configure

# Oppure imposta variabili d'ambiente
export AWS_ACCESS_KEY_ID="your-key"
export AWS_SECRET_ACCESS_KEY="your-secret"
```

### Timeout o risposta lenta

**Problema**: Il modello impiega troppo tempo a rispondere.

**Soluzione**:
- Riduci `max_tokens` nella chiamata
- Verifica la connessione internet
- Prova una regione AWS diversa

## 📚 Risorse Utili

- [AWS Bedrock Documentation](https://docs.aws.amazon.com/bedrock/)
- [Claude Sonnet 4.5 Documentation](https://www.anthropic.com/claude)
- [Bedrock Guardrails Guide](https://docs.aws.amazon.com/bedrock/latest/userguide/guardrails.html)
- [Boto3 Bedrock Reference](https://boto3.amazonaws.com/v1/documentation/api/latest/reference/services/bedrock-runtime.html)
- [AWS Bedrock Pricing](https://aws.amazon.com/bedrock/pricing/)
- [Demystifying Amazon Bedrock Pricing for a Chatbot Assistant](https://aws.amazon.com/blogs/machine-learning/demystifying-amazon-bedrock-pricing-for-a-chatbot-assistant/) - Guida dettagliata su calcolo costi, context size, embeddings e pricing formula
- [Introducing Guardrails in Amazon Bedrock Knowledge Bases](https://aws.amazon.com/blogs/machine-learning/introducing-guardrails-in-knowledge-bases-for-amazon-bedrock/) - Come utilizzare Guardrails con Knowledge Base e RAG

## 📝 Licenza

Questo progetto è fornito come esempio educativo. Consulta i termini di servizio di AWS e Anthropic per l'uso in produzione.

## 🤝 Contributi

Contributi, suggerimenti e miglioramenti sono benvenuti! Sentiti libero di aprire issue o pull request.

