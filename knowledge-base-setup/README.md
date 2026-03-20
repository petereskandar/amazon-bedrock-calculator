# 🚀 Knowledge Base Setup - Automazione Completa

## 📖 Descrizione

Questo script **automatizza completamente** la creazione di una Knowledge Base su Amazon Bedrock per abilitare il **RAG (Retrieval Augmented Generation)** con la documentazione della Landing Zone AWS.

### Cosa Crea lo Script

Lo script orchestra la creazione di una **infrastruttura completa** composta da:

```
GitLab Repository (Documentazione Landing Zone)
       ↓ (clone locale)
Local Directory (landingzone-clone/)
       ↓ (upload S3)
S3 Bucket (bedrock-kb-landingzone-xxx)
       ↓ (ingestion)
Amazon Bedrock Knowledge Base
       ↓ (chunking + embeddings)
Amazon Titan Embeddings → Vettori 1536D
       ↓ (storage + search)
OpenSearch Serverless Collection
       ├─ Vector Index (FAISS + HNSW)
       ├─ Security Policies (3 types)
       └─ k-NN Search Engine
```

### 🎯 Risultato Finale

Al termine dell'esecuzione avrai:
- ✅ **9 risorse AWS** create e configurate
- ✅ **Knowledge Base** pronta per query RAG
- ✅ **Documenti indicizzati** con embeddings vettoriali
- ✅ **ID Knowledge Base** in `.env` per l'applicazione
- ✅ **Infrastruttura idempotente** (riutilizza risorse esistenti)

## ✅ Prerequisiti

### Software Richiesto

1. **Python 3.8+**: Con pip installato
   ```bash
   python --version  # Verifica versione
   ```

2. **Git**: Per clonare repository GitLab
   ```bash
   git --version  # Verifica installazione
   ```

3. **opensearch-py 3.0.0+**: Per creazione indici vettoriali
   ```bash
   pip install opensearch-py>=3.0.0
   ```

### Accessi e Credenziali

4. **VPN Aziendale**: 
   - ✅ Richiesta per **Step 1** (clone GitLab)
   - ❌ Deve essere **disconnessa** per **Step 3-8** (AWS)
   - Lo script guida attraverso la disconnessione

5. **Credenziali GitLab**:
   - Accesso al repository Landing Zone
   - Configurate in Git (`git config`)

6. **Credenziali AWS**:
   - Configurate nel file `.env` della root
   - Permessi richiesti:
     - `bedrock:CreateKnowledgeBase`, `bedrock:CreateDataSource`
     - `s3:CreateBucket`, `s3:PutObject`, `s3:ListBucket`
     - `iam:CreateRole`, `iam:AttachRolePolicy`, `iam:PutRolePolicy`
     - `aoss:CreateCollection`, `aoss:CreateAccessPolicy`, `aoss:CreateSecurityPolicy`
     - `sts:AssumeRole`

### Regioni AWS Supportate

Lo script è **region-aware** e supporta tutte le regioni AWS dove Bedrock è disponibile:
- ✅ `eu-west-1` (Irlanda) - **Consigliata per Europa**
- ✅ `eu-central-1` (Francoforte)
- ✅ `us-east-1` (Virginia)
- ✅ `us-west-2` (Oregon)
- ✅ Altre regioni con Amazon Bedrock

## Variabili d'Ambiente (file .env nella root)

```env
# AWS Configuration
AWS_REGION=eu-west-1

# GitLab Repository
GITLAB_REPO_URL=https://gitlab.alm.poste.it/hybridcloud/hybrid-core-technology/aws/landingzone

# Knowledge Base Configuration
KB_NAME=LandingZone-Documentation-KB

# (Verrà aggiunto automaticamente dallo script)
KNOWLEDGE_BASE_ID=
```

## Installazione

```bash
cd knowledge-base-setup
pip install -r requirements.txt
```

## Utilizzo

### Esecuzione Standard

```bash
python setup_knowledge_base.py
```

### 📋 Processo Dettagliato (9 Step)

Lo script esegue automaticamente i seguenti step con **gestione errori** e **idempotenza**:

---

#### **STEP 1: 📥 Clone Repository GitLab** (VPN: ✅ ON)

```python
# Funzione: clone_gitlab_repo()
# Tempo: ~30 secondi
```

**Cosa fa:**
- Rimuove clone precedente se esiste
- Clona repository GitLab della Landing Zone
- **Retry automatico**: 3 tentativi con pausa 5 secondi
- **Timeout**: 120 secondi per tentativo

**Idempotenza**: 
- Se `landingzone-clone/` esiste già → **SKIP**
- Lo script avvisa e salta Step 1 e 2

**Output:**
```
📥 STEP 1: Clone Repository GitLab
ℹ️  Assicurati di essere connesso alla VPN aziendale
🔄 Tentativo 1/3...
✅ Clone completato con successo!
```

**Documenti clonati:**
- File Markdown (`.md`) - Documentazione principale
- File di testo (`.txt`, `.rst`, `.adoc`)
- PDF (`.pdf`) - Documenti formali
- HTML (`.html`) - Documentazione web

**Esclusi automaticamente:**
- Codice (`.py`, `.js`, `.java`)
- File di sistema (`.git/`, `.vscode/`)
- Log e temp files

---

#### **STEP 2: 🔌 Disconnessione VPN** (Manuale - VPN: ❌ OFF)

```python
# Funzione: disconnect_vpn()
# Tempo: Variabile (attesa utente)
```

**Cosa fa:**
- **Pausa esecuzione** script
- Mostra avviso per disconnettere VPN
- Attende INVIO dall'utente

**Perché CRITICO:**
- GitLab aziendale → Richiede VPN ✅
- AWS Bedrock → VPN blocca connessioni ❌
- **Non può disconnettere automaticamente** (policy aziendale)

**Output:**
```
🔌 STEP 2: Disconnessione VPN
⚠️  AZIONE RICHIESTA:
   Per connetterti ad AWS Bedrock, devi DISCONNETTERTI dalla VPN
   Disconnetti manualmente la VPN e premi INVIO per continuare...
[UTENTE PREME INVIO]
✅ Continuazione con setup AWS...
```

**Idempotenza**: Se clone esiste, Step 1-2 vengono saltati completamente.

---

#### **STEP 3: 🔧 Inizializzazione Client AWS** (VPN: ❌ OFF)

```python
# Funzione: init_aws_clients()
# Tempo: ~2 secondi
```

**Cosa fa:**
- Crea 4 client boto3:
  - `bedrock-agent`: Gestione Knowledge Base
  - `s3`: Upload documenti
  - `iam`: Creazione ruoli
  - `opensearchserverless`: Gestione collection
- Usa credenziali da `.env` o AWS CLI

**Output:**
```
🔧 STEP 3: Inizializzazione Client AWS
✅ Client AWS inizializzati
```

**Errori comuni:**
- Credenziali mancanti → Controlla `.env`
- Regione non valida → Verifica `AWS_REGION`

---

#### **STEP 4: 🪣 Creazione Bucket S3** (VPN: ❌ OFF)

```python
# Funzioni: find_existing_kb_bucket() + create_s3_bucket()
# Tempo: ~5 secondi (nuovo) o ~1 secondo (esistente)
```

**Cosa fa:**

1. **Cerca bucket esistente** con pattern `bedrock-kb-landingzone-*`
2. Se trovato → **Riusa** (idempotenza)
3. Se non trovato → **Crea nuovo** con timestamp
4. **Abilita versioning** per tracciare modifiche

**Naming convention:**
```
bedrock-kb-landingzone-{unix_timestamp}
Esempio: bedrock-kb-landingzone-1730280000
```

**Configurazioni:**
- **Region**: Segue `AWS_REGION` da `.env`
- **Versioning**: Abilitato (best practice)
- **Encryption**: Default AWS (SSE-S3)

**Output:**
```
🪣 STEP 4: Creazione Bucket S3
✅ Bucket esistente trovato: bedrock-kb-landingzone-1730280000
♻️  Riuso bucket esistente
```
oppure
```
✅ Bucket creato: bedrock-kb-landingzone-1730280000
```

**Perché versioning:**
- Mantiene storico modifiche documenti
- Rollback in caso di errori ingestion
- Compliance e auditing

---

#### **STEP 5: 📤 Upload Documenti su S3** (VPN: ❌ OFF)

```python
# Funzione: upload_documents_to_s3()
# Tempo: ~30-60 secondi (dipende da numero file)
```

**Cosa fa:**

1. **Controlla se bucket ha già file** → Skip se presenti
2. **Scansiona ricorsivamente** `landingzone-clone/`
3. **Filtra per estensione**: `.md`, `.txt`, `.pdf`, `.rst`, `.adoc`, `.html`
4. **Upload con struttura directory preservata**

**Struttura S3 risultante:**
```
s3://bedrock-kb-landingzone-xxx/
├── README.md
├── docs/
│   ├── architecture/
│   │   ├── network-design.md
│   │   └── vpc-configuration.md
│   ├── security/
│   │   └── iam-policies.md
│   └── operations/
│       └── runbooks.md
└── guides/
    └── deployment-guide.md
```

**Output:**
```
📤 STEP 5: Upload Documenti su S3
   📄 Upload: docs/architecture/network-design.md
   📄 Upload: docs/security/iam-policies.md
   ... (altri file)
✅ Upload completato: 87 file caricati
```

**Idempotenza:** Se bucket ha file, skip automatico.

---

#### **STEP 6: 🔐 Creazione Ruolo IAM** (VPN: ❌ OFF)

```python
# Funzioni: find_existing_kb_role() + create_kb_iam_role()
# Tempo: ~15 secondi (nuovo) o ~2 secondi (esistente)
```

**Cosa fa:**

1. **Cerca ruolo esistente** con pattern `BedrockKBRole-*`
2. Se trovato → **Riusa**
3. Se non trovato → **Crea con 3 policy**:

**Trust Policy** (Chi può assumere il ruolo):
```json
{
  "Principal": {"Service": "bedrock.amazonaws.com"},
  "Action": "sts:AssumeRole"
}
```

**Permissions Policy 1 - Bedrock:**
- Managed Policy: `AmazonBedrockFullAccess`
- Permessi: Creare KB, gestire embeddings

**Permissions Policy 2 - S3:**
- Managed Policy: `AmazonS3FullAccess`
- Permessi: Leggere documenti dal bucket

**Permissions Policy 3 - OpenSearch Serverless (Inline):**
```json
{
  "Action": ["aoss:APIAccessAll"],
  "Resource": "*"
}
```
- Permessi: Scrivere vettori in collection

**Output:**
```
🔐 STEP 6: Creazione Ruolo IAM
✅ Ruolo IAM creato: arn:aws:iam::123456789012:role/BedrockKBRole-1730280100
   📝 Policy OpenSearch Serverless aggiunta
⏳ Attendo propagazione ruolo IAM (10 secondi)...
```

**Perché attesa 10 secondi:**
- IAM è **eventually consistent**
- Propagazione globale richiede tempo
- Previene errori "Role not found" negli step successivi

---

#### **STEP 7: 🔍 Creazione OpenSearch Serverless Collection** (VPN: ❌ OFF)

```python
# Funzioni: create_opensearch_collection() + create_aoss_security_policies()
# Tempo: ~90-120 secondi (compresi 3 security policies)
```

**Questo è lo step PIÙ COMPLESSO!** OpenSearch richiede una configurazione in **3 fasi**:

##### **Fase A: Security Policies (PRIMA della collection)**

OpenSearch Serverless richiede **3 policy create PRIMA** della collection:

**1. Encryption Policy** (`kb-enc-{timestamp}`):
```json
{
  "AWSOwnedKey": true,  // Usa chiavi AWS (no KMS custom)
  "Resource": ["collection/kb-collection-xxx"]
}
```
→ Abilita crittografia at-rest

**2. Network Policy** (`kb-net-{timestamp}`):
```json
{
  "AllowFromPublic": true,  // Accesso pubblico (con auth IAM)
  "Resource": ["collection/kb-collection-xxx"]
}
```
→ Configura accesso rete

**3. Data Access Policy** (`kb-acc-{timestamp}`) - **LA PIÙ IMPORTANTE:**
```json
{
  "Principal": [
    "arn:aws:iam::123456789012:root",          // Account owner
    "arn:aws:iam::123456789012:role/AdminRole", // Utente corrente
    "arn:aws:iam::123456789012:role/BedrockKBRole-xxx"  // KB role
  ],
  "Permission": [
    "aoss:CreateIndex",
    "aoss:ReadDocument",
    "aoss:WriteDocument",
    "aoss:UpdateIndex",
    "aoss:DeleteIndex"
  ]
}
```
→ Definisce CHI può accedere e COSA può fare

**Perché 3 principals:**
- `root`: Accesso admin completo
- `caller`: Chi esegue lo script (per creare indice)
- `kb_role`: Bedrock per scrivere embeddings

##### **Fase B: Creazione Collection**

```python
response = aoss_client.create_collection(
    name=f"kb-collection-{timestamp}",
    type='VECTORSEARCH',  # Tipo specifico per KB!
    description='Collection per Knowledge Base Landing Zone'
)
```

**Type: VECTORSEARCH** abilita:
- k-NN search (k-Nearest Neighbors)
- Integrazione FAISS/HNSW
- Indicizzazione vettoriale

##### **Fase C: Attesa Status ACTIVE**

```python
# Polling ogni 10 secondi per max 120 secondi
while status != 'ACTIVE':
    time.sleep(10)
    status = check_collection_status()
```

**Status progression:**
```
CREATING (0-60s) → ACTIVE (target) o FAILED (errore)
```

**Attesa extra post-ACTIVE:**
```python
time.sleep(30)  # Stabilizzazione indici interni
```
Anche dopo `ACTIVE`, OpenSearch richiede tempo per inizializzare indici interni.

**Output completo:**
```
🔍 STEP 7: Creazione OpenSearch Serverless Collection
🔐 Creazione security policies...
   ✅ Encryption policy creata: kb-enc-1730280000
   ✅ Network policy creata: kb-net-1730280000
   👥 Principals configurati: 3
      - arn:aws:iam::123456789012:role/AdminRole
      - arn:aws:iam::123456789012:root
      - arn:aws:iam::123456789012:role/BedrockKBRole-xxx
   ✅ Data access policy creata: kb-acc-1730280000
✅ Security policies configurate
⏳ Attendo propagazione (15 secondi)...
📦 Creazione collection: kb-collection-1730280000...
✅ Collection creata
⏳ Attendo status ACTIVE (1-2 minuti)...
   Status: CREATING
   Status: CREATING
   Status: ACTIVE
✅ Collection attiva!
⏳ Attendo stabilizzazione (30 secondi)...
```

**Tempo totale Step 7: ~90-120 secondi**

---

#### **STEP 7.5: 📇 Creazione Indice Vector in OpenSearch** (Automatico)

```python
# Funzione: create_opensearch_index()
# Tempo: ~10 secondi
```

**Cosa fa:**
- Crea indice vettoriale **dentro** la collection
- Usa libreria `opensearch-py`
- Configurazione FAISS + HNSW

**Mapping indice:**
```json
{
  "settings": {
    "index.knn": true  // Abilita k-NN search
  },
  "mappings": {
    "properties": {
      "bedrock-knowledge-base-default-vector": {
        "type": "knn_vector",
        "dimension": 1536,  // Output Titan Embeddings
        "method": {
          "engine": "faiss",      // Facebook AI Similarity Search
          "space_type": "l2",     // Distanza euclidea
          "name": "hnsw",         // Hierarchical NSW algorithm
          "parameters": {}
        }
      },
      "AMAZON_BEDROCK_TEXT_CHUNK": {
        "type": "text"  // Testo originale chunk
      },
      "AMAZON_BEDROCK_METADATA": {
        "type": "text"  // S3 URI, chunk ID, ecc.
      }
    }
  }
}
```

**Perché questi parametri:**

- **dimension: 1536**: 
  - Output fisso di Titan Embeddings v1
  - Ogni chunk → 1536 numeri float
  - Rappresenta significato semantico

- **engine: faiss**:
  - Facebook AI Similarity Search
  - Ottimizzato per milioni di vettori
  - Ricerca in millisecondi

- **name: hnsw**:
  - Hierarchical Navigable Small World
  - Grafo gerarchico multi-livello
  - Complessità: O(log n) invece di O(n)

- **space_type: l2**:
  - Distanza euclidea
  - Misura "distanza" tra vettori
  - Alternativa: cosine similarity

**Output:**
```
📇 Creazione indice vector OpenSearch: bedrock-kb-index-1730280000...
   🔗 Endpoint collection: xxx.eu-west-1.aoss.amazonaws.com
✅ Indice vector creato: bedrock-kb-index-1730280000
   Dimensione vettori: 1536 (Titan Embeddings)
   Engine: FAISS (HNSW)
```

---

#### **STEP 8: 🧠 Creazione Knowledge Base** (VPN: ❌ OFF)

```python
# Funzioni: find_existing_knowledge_base() + create_knowledge_base()
# Tempo: ~30-60 secondi (include Data Source + Ingestion Job)
```

**Cosa fa - Parte A: Knowledge Base**

1. **Cerca KB esistente** con nome `KB_NAME`
2. Se trovata → **Riusa**
3. Se non trovata → **Crea con retry (3 tentativi)**

**Configurazione KB:**
```python
kb_response = bedrock_agent.create_knowledge_base(
    name="LandingZone-Documentation-KB",
    roleArn=role_arn,
    
    # Configurazione VECTOR
    knowledgeBaseConfiguration={
        'type': 'VECTOR',
        'vectorKnowledgeBaseConfiguration': {
            'embeddingModelArn': 'arn:aws:bedrock:eu-west-1::foundation-model/amazon.titan-embed-text-v1'
        }
    },
    
    # Storage: OpenSearch Serverless
    storageConfiguration={
        'type': 'OPENSEARCH_SERVERLESS',
        'opensearchServerlessConfiguration': {
            'collectionArn': collection_arn,
            'vectorIndexName': index_name,
            'fieldMapping': {
                'vectorField': 'bedrock-knowledge-base-default-vector',
                'textField': 'AMAZON_BEDROCK_TEXT_CHUNK',
                'metadataField': 'AMAZON_BEDROCK_METADATA'
            }
        }
    }
)
```

**Field Mapping - Collega KB ↔ OpenSearch:**
- Bedrock sa dove **scrivere** vettori embeddings
- Bedrock sa dove **leggere** testo originale
- Bedrock sa dove **leggere** metadata (S3 URI)

**Retry Logic - Perché necessario:**
```python
for attempt in range(1, 3 + 1):
    try:
        create_knowledge_base()
        break  # Successo
    except ClientError:
        time.sleep(20)  # OpenSearch può non essere pronto
```

OpenSearch può richiedere tempo extra anche dopo `ACTIVE` + stabilizzazione.

**Cosa fa - Parte B: Data Source S3**

```python
ds_response = bedrock_agent.create_data_source(
    knowledgeBaseId=kb_id,
    name=f"{KB_NAME}-DataSource",
    
    dataSourceConfiguration={
        'type': 'S3',
        's3Configuration': {
            'bucketArn': f'arn:aws:s3:::{bucket_name}'
        }
    },
    
    # Configurazione CHUNKING
    vectorIngestionConfiguration={
        'chunkingConfiguration': {
            'chunkingStrategy': 'FIXED_SIZE',
            'fixedSizeChunkingConfiguration': {
                'maxTokens': 300,        # Chunk size
                'overlapPercentage': 20  # Overlap tra chunk
            }
        }
    }
)
```

**Chunking Strategy:**

- **FIXED_SIZE**: Divide documenti in chunk di dimensione fissa
- **maxTokens: 300**: ~225 parole per chunk
- **overlapPercentage: 20**: 60 token di overlap

**Perché 300 token:**
- Balance tra contesto e granularità
- Troppo piccolo → Perdita contesto
- Troppo grande → Poca precisione ricerca

**Perché 20% overlap:**
Esempio documento:
```
Chunk 1: "La VPC prod utilizza il CIDR 10.0.0.0/16 [OVERLAP] con 3 subnet"
Chunk 2:                      "[OVERLAP] con 3 subnet pubbliche e 3 private"
```
Senza overlap, informazione "con 3 subnet" potrebbe essere persa al confine.

**Cosa fa - Parte C: Ingestion Job**

```python
ingestion_response = bedrock_agent.start_ingestion_job(
    knowledgeBaseId=kb_id,
    dataSourceId=ds_id,
    description="Ingestion iniziale documentazione Landing Zone"
)
```

**L'ingestion job:**
1. Legge **tutti** i file da S3
2. Divide in chunk (300 token, 20% overlap)
3. Per ogni chunk:
   - Chiama **Titan Embeddings** → Vettore 1536D
   - Salva in **OpenSearch** (vettore + testo + metadata)
4. Status: `IN_PROGRESS` → `COMPLETE` (5-10 minuti)

**⚠️ Lo script NON attende completamento ingestion!**

L'ingestion continua in background. Puoi monitorare su AWS Console.

**Output completo:**
```
🧠 STEP 8: Creazione Knowledge Base
📇 Creazione indice vector in OpenSearch...
✅ Indice vector creato: bedrock-kb-index-1730280000
⏳ Attendo stabilizzazione indice (10 secondi)...
📝 Tentativo 1/3: Creazione Knowledge Base...
✅ Knowledge Base creata: HFXY8FE6GW
   ARN: arn:aws:bedrock:eu-west-1:123456789012:knowledge-base/HFXY8FE6GW
📚 Creazione Data Source per bucket S3...
✅ Data Source creato: LPFLAZVAOC
🔄 Avvio ingestion documenti...
✅ Ingestion job avviato: GXGBNZ3PFQ
⏳ L'ingestion dei documenti richiederà alcuni minuti...
ℹ️  Puoi monitorare lo stato in console AWS Bedrock
```

---

#### **STEP 9: 📝 Aggiornamento .env** (VPN: ❌ OFF)

```python
# Funzione: update_env_file()
# Tempo: <1 secondo
```

**Cosa fa:**

1. Apre file `.env` nella **root del progetto**
2. Cerca linea `KNOWLEDGE_BASE_ID=`
3. Se trovata → **Sostituisce** valore
4. Se non trovata → **Aggiunge** nuova linea
5. Salva file

**Risultato in .env:**
```bash
# ... altre variabili ...

# Knowledge Base ID (aggiornato automaticamente)
KNOWLEDGE_BASE_ID=HFXY8FE6GW
```

**Output:**
```
📝 STEP 9: Aggiornamento file .env
✅ File .env aggiornato: KNOWLEDGE_BASE_ID=HFXY8FE6GW
```

**Perché importante:**
- Backend legge questo ID per usare RAG
- Toggle "📚 Knowledge Base" appare in UI
- Endpoint `/chat/rag` diventa disponibile

---

### 📊 Riepilogo Finale

```
================================================================================
✅ SETUP COMPLETATO CON SUCCESSO!
================================================================================
📊 Riepilogo:
   • Bucket S3: bedrock-kb-landingzone-1730280000
   • Ruolo IAM: arn:aws:iam::123456789012:role/BedrockKBRole-1730280100
   • OpenSearch Collection: arn:aws:aoss:eu-west-1:123456789012:collection/abc123xyz
   • Knowledge Base ID: HFXY8FE6GW
   • File .env aggiornato con KNOWLEDGE_BASE_ID

💡 Prossimi passi:
   1. Attendi completamento ingestion (verifica in console AWS)
   2. Riavvia l'applicazione per usare la nuova Knowledge Base
   3. Testa l'integrazione con Amazon Bedrock
================================================================================
```

**Tempo totale esecuzione:**
- Clone esistente: **~3-4 minuti** (skip Step 1-2)
- Clone nuovo: **~5-7 minuti** (con clone GitLab)
- **+ 5-10 minuti** per ingestion (in background)

## 📤 Output e Logging

### Log Console (Real-time)

Progress live con emoji e colori:
```
🚀 INIZIO SETUP KNOWLEDGE BASE
📥 STEP 1: Clone Repository GitLab
✅ Clone completato
🔌 STEP 2: Disconnessione VPN
⚠️  AZIONE RICHIESTA: Disconnetti VPN...
...
✅ SETUP COMPLETATO CON SUCCESSO!
```

### File Log (Debug)

File: `knowledge-base-setup/kb_setup.log`

Contiene log dettagliati con:
- Timestamp precisi
- Stack trace errori
- Response JSON AWS API
- Encoding UTF-8 per caratteri italiani

Esempio:
```
2025-10-30 10:30:15,234 - INFO - 📥 Inizio clone repository GitLab
2025-10-30 10:30:45,891 - INFO - ✅ Clone completato: 87 file
2025-10-30 10:32:12,456 - ERROR - ❌ Errore creazione bucket: BucketAlreadyExists
2025-10-30 10:32:12,457 - INFO - ♻️  Riuso bucket esistente
```

**Utile per:**
- Debug post-mortem
- Troubleshooting errori
- Audit e compliance

### File .env (Configurazione)

File: `../amazon-bedrock-demo/.env` (root progetto)

**Prima dello script:**
```bash
AWS_REGION=eu-west-1
GITLAB_REPO_URL=https://gitlab...
KB_NAME=LandingZone-Documentation-KB
KNOWLEDGE_BASE_ID=
```

**Dopo lo script:**
```bash
AWS_REGION=eu-west-1
GITLAB_REPO_URL=https://gitlab...
KB_NAME=LandingZone-Documentation-KB
KNOWLEDGE_BASE_ID=HFXY8FE6GW  # ← AGGIORNATO AUTOMATICAMENTE
```

### Directory Output

```
knowledge-base-setup/
├── setup_knowledge_base.py  # Script principale
├── kb_setup.log             # Log dettagliati (UTF-8)
└── landingzone-clone/       # Clone repository (temporaneo)
    ├── README.md
    ├── docs/
    └── guides/
```

**Cleanup opzionale:**
```bash
# Rimuovi clone locale (risparmi spazio)
rm -rf knowledge-base-setup/landingzone-clone

# Rimuovi log vecchi
rm knowledge-base-setup/kb_setup.log
```

**Nota:** Documenti già caricati su S3, clone locale non più necessario.

## Gestione Errori

### VPN non connessa (Step 1)
```
❌ VPN non connessa! Connettiti alla VPN aziendale e riprova.
```
**Soluzione**: Connetti la VPN e riesegui lo script

### Timeout clone repository
```
⏱️ Timeout al tentativo 1
⏳ Attendo 5 secondi prima del prossimo tentativo...
```
**Soluzione**: Lo script riprova automaticamente (3 tentativi)

### VPN ancora connessa (Step 2)
```
❌ VPN ancora connessa! Disconnettiti e riprova.
```
**Soluzione**: Disconnetti manualmente la VPN e premi INVIO

### Errore credenziali AWS
```
❌ Errore inizializzazione AWS: Unable to locate credentials
```
**Soluzione**: Verifica `AWS_ACCESS_KEY_ID` e `AWS_SECRET_ACCESS_KEY` nel file .env

## Retry Mechanism

Il clone del repository GitLab ha un meccanismo di retry integrato:

- **Max Tentativi**: 3
- **Delay tra tentativi**: 5 secondi
- **Timeout per tentativo**: 120 secondi

Configurabile modificando `self.max_retries` e `self.retry_delay` nella classe `KnowledgeBaseSetup`.

## Cleanup

Per rimuovere i file temporanei:

```bash
# Rimuovi clone locale
rm -rf knowledge-base-setup/landingzone-clone

# Rimuovi log
rm knowledge-base-setup/kb_setup.log
```

**Nota**: Le risorse AWS (bucket S3, ruolo IAM, Knowledge Base) non vengono automaticamente eliminate.

## 🏗️ Architettura Tecnica Dettagliata

### Stack Tecnologico Completo

```
┌─────────────────────────────────────────────────────────────────┐
│                      UTENTE / APPLICAZIONE                      │
└────────────────────────┬────────────────────────────────────────┘
                         │ Query: "Quali VPC abbiamo?"
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│                  BEDROCK KNOWLEDGE BASE                         │
│  ID: HFXY8FE6GW                                                 │
│  • Orchestratore RAG                                            │
│  • Gestione query                                               │
│  • Citation tracking                                            │
└────────┬──────────────────┬─────────────────────────────────────┘
         │                  │
         │ Embedding        │ Inference
         ▼                  ▼
┌───────────────────┐  ┌────────────────────────┐
│ TITAN EMBEDDINGS  │  │ CLAUDE SONNET 4.5      │
│ Model: v1         │  │ • Generazione risposta │
│ Output: 1536D     │  │ • Context window: 200K │
└────────┬──────────┘  └────────────────────────┘
         │
         │ Vector Search
         ▼
┌─────────────────────────────────────────────────────────────────┐
│              OPENSEARCH SERVERLESS COLLECTION                   │
│  ARN: arn:aws:aoss:...:collection/kb-collection-xxx             │
│                                                                 │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │ INDICE VETTORIALE: bedrock-kb-index-xxx                 │  │
│  │                                                          │  │
│  │ Engine: FAISS (Facebook AI Similarity Search)           │  │
│  │ Algorithm: HNSW (Hierarchical Navigable Small World)    │  │
│  │ Distance: L2 (Euclidean)                                │  │
│  │ Dimension: 1536                                         │  │
│  │                                                          │  │
│  │ Documents:                                              │  │
│  │ ┌────────────────────────────────────────────────────┐ │  │
│  │ │ Doc 1 (Chunk):                                     │ │  │
│  │ │ - vector: [0.23, -0.45, 0.78, ..., 0.12] (1536D)  │ │  │
│  │ │ - text: "Nel Landing Zone abbiamo 3 VPC..."       │ │  │
│  │ │ - metadata: {s3_uri, chunk_id, ...}               │ │  │
│  │ ├────────────────────────────────────────────────────┤ │  │
│  │ │ Doc 2 (Chunk):                                     │ │  │
│  │ │ - vector: [0.19, -0.51, 0.82, ..., 0.08] (1536D)  │ │  │
│  │ │ - text: "VPC prod CIDR: 10.0.0.0/16..."           │ │  │
│  │ │ - metadata: {s3_uri, chunk_id, ...}               │ │  │
│  │ └────────────────────────────────────────────────────┘ │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                 │
│  Security Policies:                                             │
│  ├─ Encryption: kb-enc-xxx (AWS Owned Keys)                    │
│  ├─ Network: kb-net-xxx (Public + IAM Auth)                    │
│  └─ Data Access: kb-acc-xxx (3 principals)                     │
└────────┬────────────────────────────────────────────────────────┘
         │
         │ Data Source
         ▼
┌─────────────────────────────────────────────────────────────────┐
│                    S3 BUCKET                                    │
│  Name: bedrock-kb-landingzone-xxx                               │
│  • Storage documenti originali                                  │
│  • Versioning abilitato                                         │
│  • ~87 file .md, .txt, .pdf                                     │
└─────────────────────────────────────────────────────────────────┘
```

### Flusso Query RAG End-to-End

```
1. USER QUERY
   "Quali VPC abbiamo nel Landing Zone?"
         │
         ▼
2. BEDROCK KB
   Riceve query dall'applicazione
         │
         ▼
3. TITAN EMBEDDINGS
   Query → Vector [0.22, -0.44, 0.80, ..., 0.10]
         │
         ▼
4. OPENSEARCH VECTOR SEARCH (FAISS + HNSW)
   Cerca top 3 documenti simili (cosine similarity)
   
   Risultati:
   - Chunk 12 (score: 0.95) ← network-architecture.md
   - Chunk 45 (score: 0.89) ← vpc-configuration.md
   - Chunk 78 (score: 0.82) ← infrastructure-overview.md
         │
         ▼
5. BEDROCK KB
   Recupera testo completo dei chunk da OpenSearch
         │
         ▼
6. PROMPT CONSTRUCTION
   Bedrock costruisce prompt per Claude:
   
   <search_results>
     <search_result>
       <source>1</source>
       <document_title>network-architecture.md</document_title>
       <document_excerpt>
         Nel Landing Zone abbiamo 3 VPC: vpc-prod, vpc-dev, vpc-mgmt...
       </document_excerpt>
     </search_result>
     ... (altri 2 documenti)
   </search_results>
   
   $query$ Quali VPC abbiamo nel Landing Zone?
         │
         ▼
7. CLAUDE SONNET 4.5
   Legge documenti + genera risposta basata SOLO su quelli
         │
         ▼
8. RESPONSE + CITATIONS
   {
     "text": "Nel vostro Landing Zone ci sono 3 VPC:\n- vpc-prod...",
     "sources": [
       {"uri": "s3://.../network-architecture.md", "text": "..."},
       {"uri": "s3://.../vpc-configuration.md", "text": "..."}
     ]
   }
```

### Algoritmi Matematici Utilizzati

#### k-NN Search con FAISS

```python
def find_similar_documents(query_vector, k=3):
    """
    Trova k documenti più simili usando FAISS
    Complessità: O(log n) con HNSW
    """
    # 1. FAISS index già costruito durante ingestion
    index = faiss.IndexHNSWFlat(dimension=1536, M=16)
    
    # 2. Cerca k nearest neighbors
    distances, indices = index.search(query_vector, k)
    
    # 3. Ritorna top k con score
    return [
        {"doc_id": indices[i], "score": 1 / (1 + distances[i])}
        for i in range(k)
    ]
```

#### HNSW (Hierarchical Navigable Small World)

```
Struttura multi-livello:

Layer 2:  •────────────────•  (pochi nodi, connessioni lunghe)
          │                │
Layer 1:  •───•───•───•───•  (più nodi, connessioni medie)
          │   │   │   │   │
Layer 0:  •─•─•─•─•─•─•─•─•  (tutti i nodi, connessioni corte)

Ricerca:
1. Inizia dal layer più alto (pochi nodi)
2. Greedy search: segui edge verso query
3. Scendi al layer inferiore
4. Ripeti fino a layer 0
5. Trova k nearest neighbors esatti

Complessità: O(log n) - MOLTO PIÙ VELOCE di O(n) linear scan!
```

#### Cosine Similarity

```python
def cosine_similarity(vec_a, vec_b):
    """
    Misura similarità tra vettori
    Range: -1 (opposti) a 1 (identici)
    """
    dot_product = sum(a * b for a, b in zip(vec_a, vec_b))
    magnitude_a = sqrt(sum(a * a for a in vec_a))
    magnitude_b = sqrt(sum(b * b for b in vec_b))
    
    return dot_product / (magnitude_a * magnitude_b)

# Esempio
query = [0.22, -0.44, 0.80]
doc1 = [0.21, -0.43, 0.81]  # Molto simile
doc2 = [-0.89, 0.34, -0.12]  # Diverso

cosine_similarity(query, doc1)  # → 0.9995 ✅
cosine_similarity(query, doc2)  # → -0.432 ❌
```

### Risorse AWS Create (Dettaglio)

| Risorsa | Nome/ID | Configurazione | Costo/Mese |
|---------|---------|----------------|------------|
| **S3 Bucket** | bedrock-kb-landingzone-xxx | • 1GB storage<br>• Versioning ON<br>• Standard class | ~$0.023 |
| **IAM Role** | BedrockKBRole-xxx | • 3 policies<br>• Trust: bedrock.amazonaws.com | $0 |
| **OpenSearch Collection** | kb-collection-xxx | • Type: VECTORSEARCH<br>• OCU: 0.5 (min)<br>• 24/7 active | ~$175 |
| **OpenSearch Index** | bedrock-kb-index-xxx | • Dimension: 1536<br>• Engine: FAISS<br>• Algorithm: HNSW | Incluso in OCU |
| **Encryption Policy** | kb-enc-xxx | • AWS Owned Keys | $0 |
| **Network Policy** | kb-net-xxx | • Public + IAM | $0 |
| **Data Access Policy** | kb-acc-xxx | • 3 principals | $0 |
| **Bedrock KB** | HFXY8FE6GW | • Model: Titan v1<br>• Storage: AOSS | $0 (managed) |
| **Data Source** | LPFLAZVAOC | • Type: S3<br>• Chunking: 300 token | $0 (managed) |
| **Titan Embeddings** | (pay-per-use) | • 1M token/mese<br>• $0.0001/1K token | ~$1 |
| **TOTALE** | | | **~$176/mese** |

**Nota:** OpenSearch Serverless è il costo principale (sempre attivo, min 0.5 OCU).

### Caratteristiche Avanzate dello Script

#### 1. Idempotenza Completa

Ogni risorsa viene cercata prima di essere creata:

```python
# Pattern usato per tutte le risorse
def create_resource():
    existing = find_existing_resource()
    if existing:
        logger.info("♻️  Riuso risorsa esistente")
        return existing
    else:
        logger.info("📝 Creazione nuova risorsa")
        return create_new_resource()
```

**Vantaggi:**
- ✅ Safe re-runs dopo errori
- ✅ No errori "AlreadyExists"
- ✅ No duplicazioni risorse
- ✅ No costi extra

**Risorse idempotenti:**
- Bucket S3
- Ruolo IAM  
- OpenSearch Collection
- Knowledge Base
- Data Source

#### 2. Retry Logic Intelligente

```python
max_attempts = 3
retry_delay = 20  # secondi

for attempt in range(1, max_attempts + 1):
    try:
        operation()
        break  # Successo!
    except TemporaryError as e:
        if attempt < max_attempts:
            logger.warning(f"⚠️ Tentativo {attempt} fallito")
            time.sleep(retry_delay)
        else:
            raise  # Fallimento definitivo
```

**Dove applicato:**
- Clone GitLab (network timeout)
- Creazione KB (OpenSearch not ready)
- Security policies (propagation delay)

#### 3. Gestione Race Conditions

**Problema:** OpenSearch può essere `ACTIVE` ma non pronto per indici.

**Soluzione:**
```python
# Attesa status ACTIVE
wait_for_collection_active()

# Attesa EXTRA per stabilizzazione
time.sleep(30)

# Retry creazione KB
for attempt in range(1, 3):
    try:
        create_knowledge_base()
        break
    except ValidationException:
        time.sleep(20)  # OpenSearch ancora non pronto
```

#### 4. UTF-8 Support Cross-Platform

```python
# Windows usa CP1252 di default - forziamo UTF-8
if sys.platform == 'win32':
    import codecs
    sys.stdout = codecs.getwriter('utf-8')(sys.stdout.buffer)
    sys.stderr = codecs.getwriter('utf-8')(sys.stderr.buffer)

# File log con encoding esplicito
logging.FileHandler('kb_setup.log', encoding='utf-8')
```

**Supporta:**
- ✅ Emoji (✅, ❌, 🔧, 📚)
- ✅ Caratteri italiani (è, à, ì, ù)
- ✅ Caratteri speciali Unicode

#### 5. Security Best Practices

**Data Access Policy con 3 Principals:**

```python
principals = [
    f"arn:aws:iam::{account_id}:root",        # 1. Account owner
    current_user_or_role_arn,                 # 2. Script executor
    kb_role_arn                               # 3. Bedrock KB
]
```

**Perché necessari:**
1. **Root**: Accesso admin permanente
2. **Current user**: Creare indici durante setup
3. **KB role**: Bedrock per scrivere embeddings runtime

**Permissions granulari:**
```python
collection_permissions = [
    "aoss:CreateCollectionItems",
    "aoss:UpdateCollectionItems",
    "aoss:DescribeCollectionItems"
]

index_permissions = [
    "aoss:CreateIndex",
    "aoss:ReadDocument",
    "aoss:WriteDocument",
    "aoss:UpdateIndex",
    "aoss:DeleteIndex"
]
```

### Performance e Ottimizzazioni

#### Tempi di Esecuzione

| Step | Prima Esecuzione | Esecuzioni Successive |
|------|------------------|-----------------------|
| 1. Clone GitLab | ~30s | **SKIP** (clone esiste) |
| 2. Disconnetti VPN | Variabile | **SKIP** |
| 3. Init AWS | ~2s | ~2s |
| 4. Crea S3 | ~5s | ~1s (riuso) |
| 5. Upload S3 | ~60s | **SKIP** (file esistono) |
| 6. Crea IAM | ~15s | ~2s (riuso) |
| 7. Crea OpenSearch | ~120s | ~5s (riuso) |
| 8. Crea KB | ~60s | ~5s (riuso) |
| 9. Update .env | <1s | <1s |
| **TOTALE** | **~5-7 min** | **~15-20s** |

**+ Ingestion (background):** 5-10 minuti per ~100 documenti

#### Ottimizzazioni Implementate

1. **Skip Clone se Esistente**
   ```python
   if self.clone_dir.exists():
       skip_clone = True  # Risparmio ~30s
   ```

2. **Parallel Upload S3** (Possibile enhancement)
   ```python
   # Attuale: sequenziale
   for file in files:
       s3.upload_file(file)
   
   # Futuro: parallel
   with ThreadPoolExecutor(max_workers=10) as executor:
       executor.map(s3.upload_file, files)
   ```

3. **Cache Policy Lookups**
   ```python
   # Evita multiple chiamate AWS API
   policy_cache = {}
   if policy_name in policy_cache:
       return policy_cache[policy_name]
   ```

### Monitoring e Observability

#### Log Levels

```python
# INFO: Progress normale
logger.info("✅ Bucket creato")

# WARNING: Situazioni gestite
logger.warning("⚠️ Bucket già esiste, riuso")

# ERROR: Errori recuperabili
logger.error("❌ Tentativo 1 fallito, riprovo...")

# DEBUG: Dettagli tecnici
logger.debug("Response AWS: {json_response}")
```

#### Metriche Raccolte (Log File)

- Timestamp operazioni
- Durata step
- Retry count
- Resource IDs creati
- Errori e stack trace
- AWS API responses

#### Monitoraggio Post-Setup

**AWS Console - Bedrock:**
```
Bedrock → Knowledge Bases → LandingZone-Documentation-KB
├─ Status: ACTIVE
├─ Data Sources
│  └─ LandingZone-Documentation-KB-DataSource
│     └─ Ingestion Jobs
│        └─ Job ID: GXGBNZ3PFQ
│           ├─ Status: COMPLETE ✅
│           ├─ Duration: 8m 23s
│           ├─ Documents processed: 87
│           └─ Chunks created: 312
```

**AWS Console - OpenSearch:**
```
OpenSearch Serverless → Collections → kb-collection-xxx
├─ Status: ACTIVE
├─ Endpoint: xxx.eu-west-1.aoss.amazonaws.com
├─ OCU Usage: 0.5 (min)
├─ Indices
│  └─ bedrock-kb-index-xxx
│     ├─ Documents: 312
│     └─ Size: 4.2 MB
```

## 🚀 Sviluppi Futuri

### Roadmap

- [ ] **Parallel S3 Upload**: ThreadPoolExecutor per upload più veloce
- [ ] **Cleanup Script**: Rimuovere tutte le risorse AWS create
- [ ] **Update Ingestion**: Re-ingestion automatica se documenti cambiano
- [ ] **Custom Embedding Models**: Supporto per altri modelli oltre Titan
- [ ] **Chunking Strategies**: Semantic chunking invece di fixed-size
- [ ] **Multiple Data Sources**: Supporto per GitLab, Confluence, SharePoint
- [ ] **Health Checks**: Validazione KB dopo setup
- [ ] **Metrics Dashboard**: Visualizzazione costi e performance
- [ ] **CI/CD Integration**: GitHub Actions per auto-update KB
- [ ] **Multi-Region**: Replica KB su più regioni AWS

## 🔧 Troubleshooting Dettagliato

### Errori Comuni e Soluzioni

#### 1. Git Non Trovato

**Errore:**
```
FileNotFoundError: [WinError 2] The system cannot find the file specified: 'git'
```

**Soluzione:**
```bash
# Windows
winget install Git.Git
# o scarica da: https://git-scm.com/download/win

# Linux (Debian/Ubuntu)
sudo apt-get update && sudo apt-get install git

# macOS
brew install git
```

**Verifica installazione:**
```bash
git --version
# Output atteso: git version 2.x.x
```

---

#### 2. VPN Ancora Connessa (Step 2)

**Errore:**
```
❌ Errore inizializzazione AWS: Unable to reach AWS services
ConnectionError: Unable to connect to endpoint
```

**Causa:** VPN aziendale blocca connessioni AWS.

**Soluzione:**
1. Disconnetti VPN completamente
2. Verifica disconnessione:
   ```bash
   # Windows
   ipconfig /all | findstr "VPN"
   
   # Linux/Mac
   ifconfig | grep "tun"
   ```
3. Premi INVIO nello script

**Nota:** Lo script si ferma automaticamente per guidarti.

---

#### 3. Credenziali AWS Non Configurate

**Errore:**
```
❌ Errore inizializzazione AWS: Unable to locate credentials
NoCredentialsError: Unable to locate credentials
```

**Soluzione A - File .env:**
```bash
# Verifica file .env nella root del progetto
cat ../amazon-bedrock-demo/.env

# Deve contenere:
AWS_ACCESS_KEY_ID=AKIAIOSFODNN7EXAMPLE
AWS_SECRET_ACCESS_KEY=wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY
AWS_REGION=eu-west-1
```

**Soluzione B - AWS CLI:**
```bash
# Configura AWS CLI
aws configure

# Verifica configurazione
aws sts get-caller-identity
```

---

#### 4. Permessi IAM Insufficienti

**Errore:**
```
AccessDeniedException: User: arn:aws:iam::123456789012:user/Mario
is not authorized to perform: bedrock:CreateKnowledgeBase
```

**Permessi minimi richiesti:**

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "bedrock:CreateKnowledgeBase",
        "bedrock:CreateDataSource",
        "bedrock:StartIngestionJob",
        "bedrock:ListKnowledgeBases",
        "bedrock:ListDataSources",
        "s3:CreateBucket",
        "s3:PutObject",
        "s3:ListBucket",
        "s3:PutBucketVersioning",
        "iam:CreateRole",
        "iam:AttachRolePolicy",
        "iam:PutRolePolicy",
        "iam:ListRoles",
        "aoss:CreateCollection",
        "aoss:CreateAccessPolicy",
        "aoss:CreateSecurityPolicy",
        "aoss:ListCollections",
        "aoss:BatchGetCollection",
        "sts:GetCallerIdentity"
      ],
      "Resource": "*"
    }
  ]
}
```

**Soluzione:** Chiedi all'admin AWS di aggiungere questi permessi.

---

#### 5. OpenSearch Collection Timeout

**Errore:**
```
⚠️ Timeout attesa collection attiva
Collection status: CREATING dopo 120 secondi
```

**Causa:** OpenSearch Serverless può richiedere più tempo del previsto.

**Soluzione:**

1. **Verifica in AWS Console:**
   ```
   OpenSearch Serverless → Collections → kb-collection-xxx
   Status: CREATING / ACTIVE / FAILED
   ```

2. **Se CREATING:** Attendi ancora 2-3 minuti e riesegui lo script (idempotente!)

3. **Se FAILED:** Elimina collection e ricrea:
   ```bash
   aws opensearchserverless delete-collection --id <collection-id>
   python setup_knowledge_base.py  # Riesegui
   ```

---

#### 6. Ingestion Job Fallito

**Errore (in AWS Console):**
```
Ingestion Job Status: FAILED
Error: AccessDeniedException - KB role cannot access S3 bucket
```

**Causa:** Ruolo IAM non ha permessi S3.

**Soluzione:**

1. **Verifica ruolo:**
   ```bash
   aws iam get-role --role-name BedrockKBRole-xxx
   ```

2. **Verifica policy S3:**
   ```bash
   aws iam list-attached-role-policies --role-name BedrockKBRole-xxx
   ```

3. **Ri-attach policy se mancante:**
   ```bash
   aws iam attach-role-policy \
     --role-name BedrockKBRole-xxx \
     --policy-arn arn:aws:iam::aws:policy/AmazonS3FullAccess
   ```

4. **Riavvia ingestion:**
   ```
   AWS Console → Bedrock → KB → Data Sources → Start Ingestion Job
   ```

---

#### 7. opensearch-py Non Installato

**Errore:**
```
❌ Libreria 'opensearch-py' non installata
ImportError: No module named 'opensearchpy'
```

**Soluzione:**
```bash
cd knowledge-base-setup
pip install opensearch-py>=3.0.0

# Verifica installazione
python -c "import opensearchpy; print(opensearchpy.__version__)"
```

---

#### 8. Timeout Clone GitLab

**Errore:**
```
⏱️ Timeout al tentativo 1
⏱️ Timeout al tentativo 2
⏱️ Timeout al tentativo 3
❌ Impossibile clonare il repository dopo tutti i tentativi
```

**Cause possibili:**
- VPN non connessa
- Repository troppo grande
- Connessione lenta

**Soluzione A - Aumenta timeout:**
```python
# In setup_knowledge_base.py, linea ~100
result = subprocess.run(
    ['git', 'clone', self.gitlab_repo_url, str(self.clone_dir)],
    timeout=300  # Aumenta da 120 a 300 secondi
)
```

**Soluzione B - Clone shallow:**
```python
# Clone solo ultima versione (più veloce)
result = subprocess.run(
    ['git', 'clone', '--depth', '1', self.gitlab_repo_url, str(self.clone_dir)],
    timeout=120
)
```

---

#### 9. Errore "Collection name too long"

**Errore:**
```
ValidationException: Collection name must be 32 characters or less
```

**Causa:** Nome collection generato è troppo lungo.

**Soluzione:** Il codice usa già timestamp per nomi brevi, ma se problema persiste:

```python
# In setup_knowledge_base.py
collection_name = f"kb-col-{int(time.time())}"  # Ancora più corto
```

---

#### 10. Costi OpenSearch Inaspettati

**Problema:**
```
AWS Bill: $175/mese per OpenSearch Serverless
"Non mi aspettavo questo costo!"
```

**Spiegazione:**
- OpenSearch Serverless ha un **costo minimo** di ~0.5 OCU
- OCU (OpenSearch Compute Units) costa ~$0.24/ora
- **24/7 sempre attivo** = $175/mese circa

**Soluzioni per ridurre costi:**

**Opzione 1 - Elimina quando non usi:**
```bash
# Script di cleanup (TODO - da implementare)
aws opensearchserverless delete-collection --id <collection-id>
# Ricrea quando serve (script idempotente)
```

**Opzione 2 - Usa OpenSearch Managed (non Serverless):**
- Costo: da $13/mese (istanza t3.small)
- Richiede gestione infra
- Non supportato nativamente da Bedrock KB

**Opzione 3 - Alternative storage:**
- **Amazon RDS Postgres con pgvector**: ~$15-30/mese
- **Pinecone**: Free tier disponibile
- **Richiede modifiche codice KB**

---

## ❓ FAQ (Domande Frequenti)

### Generale

**Q: Posso eseguire lo script più volte?**  
A: ✅ Sì! Lo script è **completamente idempotente**. Riutilizza risorse esistenti invece di creare duplicati.

**Q: Quanto tempo richiede il setup completo?**  
A: 
- **Prima esecuzione:** ~5-7 minuti (script) + 5-10 minuti (ingestion)
- **Esecuzioni successive:** ~15-20 secondi (riusa tutto)

**Q: Posso interrompere lo script e riprenderlo?**  
A: ✅ Sì, grazie all'idempotenza. Premi Ctrl+C e riesegui quando vuoi.

**Q: Cosa succede se lo script fallisce?**  
A: Controlla `kb_setup.log` per dettagli errore, correggi il problema, e riesegui (idempotente).

---

### Costi

**Q: Quanto costa mantenere la Knowledge Base?**  
A: ~$176/mese (principalmente OpenSearch Serverless $175/mese + Embeddings $1/mese)

**Q: C'è un free tier?**  
A: ❌ No per OpenSearch Serverless. Bedrock e Titan hanno free tier limitati.

**Q: Come posso ridurre i costi?**  
A: 
- Elimina collection quando non usi
- Considera alternative a OpenSearch Serverless
- Usa Bedrock solo per query (pay-per-use)

---

### Configurazione

**Q: Posso usare un altro embedding model oltre Titan?**  
A: Sì, modifica ARN in `create_knowledge_base()`:
```python
'embeddingModelArn': 'arn:aws:bedrock:...:foundation-model/cohere.embed-english-v3'
```
**Modelli supportati:** Titan, Cohere, Amazon Bedrock custom models

**Q: Posso cambiare la dimensione dei chunk?**  
A: Sì, modifica in `create_data_source()`:
```python
'maxTokens': 500,  # Aumenta da 300
'overlapPercentage': 15  # Riduci da 20
```

**Q: Posso usare più repository GitLab?**  
A: Sì, ma richiede multiple esecuzioni o modifica script per loop su repos.

---

### Funzionalità

**Q: Posso aggiornare i documenti dopo il setup?**  
A: ✅ Sì:
1. Aggiorna documenti su S3
2. AWS Console → Bedrock → KB → Data Source → Start Ingestion Job

**Q: Come verifico che l'ingestion sia completata?**  
A: AWS Console → Bedrock → Knowledge Bases → LandingZone-Documentation-KB → Data Sources → Ingestion Jobs → Status: COMPLETE

**Q: Posso testare la KB dalla console AWS?**  
A: ✅ Sì! Bedrock Console → Knowledge Bases → Test → Inserisci query di prova

**Q: Quanti documenti posso indicizzare?**  
A: Teoricamente illimitati, ma considerazioni pratiche:
- OpenSearch Serverless: Max 6TB storage
- Costi: Più documenti = più OCU = più costo
- Performance: Oltre 10K documenti considera optimization

---

### Sicurezza

**Q: I documenti sono crittografati?**  
A: ✅ Sì:
- **S3:** SSE-S3 (crittografia at-rest default)
- **OpenSearch:** AWS Owned Keys (encryption policy)
- **In-transit:** TLS 1.2+ sempre

**Q: Chi può accedere alla Knowledge Base?**  
A: Solo principals definiti nella Data Access Policy:
- Account root
- Utente che ha eseguito setup
- Ruolo Bedrock KB

**Q: Come aggiungo altri utenti?**  
A: Modifica Data Access Policy in OpenSearch Console aggiungendo ARN utente.

---

### Troubleshooting

**Q: Come debug un errore nello script?**  
A: 
1. Leggi output console per messaggio errore
2. Controlla `kb_setup.log` per stack trace completo
3. Verifica Step fallito e correggilo
4. Riesegui (idempotente)

**Q: Lo script è bloccato su "CREATING", cosa faccio?**  
A: Attendi fino a 2 minuti. Se ancora bloccato:
1. Ctrl+C per interrompere
2. Verifica AWS Console status risorsa
3. Se FAILED, elimina e ricrea
4. Se CREATING, attendi e riesegui

**Q: Posso eliminare tutte le risorse create?**  
A: Manualmente (TODO: script cleanup automatico):
```bash
# 1. Elimina KB
aws bedrock-agent delete-knowledge-base --knowledge-base-id <kb-id>

# 2. Elimina OpenSearch Collection
aws opensearchserverless delete-collection --id <collection-id>

# 3. Elimina security policies
aws opensearchserverless delete-access-policy --name kb-acc-xxx --type data
aws opensearchserverless delete-security-policy --name kb-enc-xxx --type encryption
aws opensearchserverless delete-security-policy --name kb-net-xxx --type network

# 4. Svuota e elimina bucket S3
aws s3 rm s3://bedrock-kb-landingzone-xxx --recursive
aws s3 rb s3://bedrock-kb-landingzone-xxx

# 5. Elimina ruolo IAM
aws iam detach-role-policy --role-name BedrockKBRole-xxx --policy-arn arn:aws:iam::aws:policy/AmazonBedrockFullAccess
aws iam detach-role-policy --role-name BedrockKBRole-xxx --policy-arn arn:aws:iam::aws:policy/AmazonS3FullAccess
aws iam delete-role-policy --role-name BedrockKBRole-xxx --policy-name OpenSearchServerlessAccess
aws iam delete-role --role-name BedrockKBRole-xxx
```

---

## 📞 Supporto

### Contatti

- **Team**: Hybrid Cloud Technology
- **Email**: hybridcloud-support@example.com
- **Slack**: #aws-bedrock-support
- **Wiki**: https://wiki.example.com/bedrock-kb

### Risorse Utili

- 📚 [AWS Bedrock Knowledge Base Documentation](https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base.html)
- 📚 [OpenSearch Serverless Guide](https://docs.aws.amazon.com/opensearch-service/latest/developerguide/serverless.html)
- 📚 [Amazon Titan Embeddings](https://docs.aws.amazon.com/bedrock/latest/userguide/titan-embedding-models.html)
- 🎥 [Video Tutorial RAG con Bedrock](https://www.youtube.com/watch?v=xxx)
- 📝 [RAG_EXPLAINED.md](./RAG_EXPLAINED.md) - Spiegazione dettagliata RAG

### Bug Report

Se trovi un bug, apri issue su GitLab con:
1. **Output completo** dello script
2. **File `kb_setup.log`**
3. **Comandi eseguiti** prima dell'errore
4. **Versione Python** (`python --version`)
5. **Sistema operativo**

---

## 📄 Licenza

Questo script è proprietà di [Nome Azienda]. Uso interno solamente.

**Versione:** 1.0.0  
**Ultimo aggiornamento:** 30 Ottobre 2025  
**Autore:** Team Hybrid Cloud Technology
