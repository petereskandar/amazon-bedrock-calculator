# 🎓 RAG e Knowledge Base su Amazon Bedrock - Spiegazione Completa

## 📋 Indice

- [Cos'è il RAG](#-cosè-il-rag)
- [Perché OpenSearch](#-perché-opensearch)
- [Come Funziona End-to-End](#-come-funziona-end-to-end)
- [Cosa Succede Dentro la Knowledge Base](#-cosa-succede-dentro-la-knowledge-base)
- [Cosa Riceve il Modello](#-cosa-riceve-il-modello)
- [Esempio Pratico Completo](#-esempio-pratico-completo)
- [Confronto RAG vs Normale](#-confronto-rag-vs-normale)
- [Tecnologie Coinvolte](#-tecnologie-coinvolte)

---

## 🧠 Cos'è il RAG?

**RAG** = **Retrieval Augmented Generation** (Generazione Aumentata da Recupero)

### Il Problema che Risolve

**Senza RAG:**
```
User: "Quali VPC abbiamo nel Landing Zone?"
   ↓
Claude: "Non ho informazioni specifiche sul tuo Landing Zone. 
         Posso darti informazioni generali sui VPC AWS..."
```
❌ **Problema**: Claude NON conosce i tuoi dati specifici!

**Con RAG:**
```
User: "Quali VPC abbiamo nel Landing Zone?"
   ↓
[Sistema cerca nei tuoi documenti]
   ↓
[Trova: network-architecture.md, vpc-config.md]
   ↓
Claude: "Nel vostro Landing Zone ci sono 3 VPC:
         - vpc-prod (10.0.0.0/16)
         - vpc-dev (10.1.0.0/16)  
         - vpc-mgmt (10.2.0.0/16)
         
         [Fonte: s3://bucket/network-architecture.md]"
```
✅ **Soluzione**: Claude risponde con i TUOI dati reali!

### La Magia del RAG

Il RAG combina **2 fasi**:

1. **Retrieval (Recupero)**: 
   - Cerca documenti rilevanti nella tua Knowledge Base
   - Usa ricerca semantica (non solo keyword)
   
2. **Generation (Generazione)**:
   - Passa i documenti trovati a Claude come **contesto**
   - Claude genera risposta basandosi su quei documenti

---

## 🔍 Perché OpenSearch?

### Il Problema della Ricerca

Immagina di avere **1000 documenti** sulla tua infrastruttura AWS:
- `network-architecture.md`
- `vpc-configuration.md`
- `security-policies.md`
- `backup-strategy.md`
- ... (altri 996 documenti)

**Domanda utente**: "Come sono configurate le subnet pubbliche?"

**Come troviamo i documenti rilevanti?**

### ❌ Approccio Naive: Keyword Search

```python
# Cerca "subnet pubbliche" nei file
for file in all_documents:
    if "subnet" in file or "pubbliche" in file:
        relevant_documents.append(file)
```

**Problemi:**
- ❌ Non trova sinonimi ("reti pubbliche", "public subnets")
- ❌ Non capisce il significato ("subnet" potrebbe essere in un contesto diverso)
- ❌ Non ordina per rilevanza
- ❌ Troppo lento su migliaia di documenti

### ✅ Soluzione: Vector Search con OpenSearch

OpenSearch usa **ricerca vettoriale** per capire il **significato** del testo.

#### Come Funziona

**1. Conversione Testo → Vettori (Embeddings)**

```python
# Ogni documento viene convertito in un vettore di numeri
doc1 = "Le subnet pubbliche sono configurate in 3 AZ"
embedding1 = titan_embed(doc1)
# → [0.23, -0.45, 0.78, ..., 0.12]  (1536 numeri!)

doc2 = "Le reti pubbliche utilizzano Internet Gateway"
embedding2 = titan_embed(doc2)
# → [0.21, -0.43, 0.81, ..., 0.09]  (vettori SIMILI!)

doc3 = "La pizza napoletana ha farina tipo 00"
embedding3 = titan_embed(doc3)
# → [-0.89, 0.34, -0.12, ..., 0.67]  (vettore DIVERSO!)
```

**Perché vettori?**
- Documenti con significato simile → vettori vicini nello spazio
- Documenti con significato diverso → vettori lontani
- È matematica, non magia! 🧮

**2. Ricerca per Similarità**

Quando l'utente fa una domanda:

```python
# 1. Converti domanda in vettore
query = "Come sono configurate le subnet pubbliche?"
query_vector = titan_embed(query)
# → [0.22, -0.44, 0.80, ..., 0.10]

# 2. Trova documenti con vettori simili
similar_docs = opensearch.find_similar(query_vector, top_k=3)
# → [doc1 (score: 0.95), doc2 (score: 0.89), doc5 (score: 0.82)]
```

**OpenSearch usa algoritmi velocissimi**:
- **FAISS** (Facebook AI Similarity Search)
- **HNSW** (Hierarchical Navigable Small World)

Questi algoritmi trovano documenti simili in **millisecondi** anche tra **milioni** di documenti!

### Perché Non Usare Solo S3?

| Caratteristica | S3 | OpenSearch |
|----------------|----|-----------| 
| Storage documenti | ✅ Eccellente | ❌ Limitato |
| Ricerca keyword | ❌ Lenta | ✅ Veloce |
| **Ricerca semantica** | ❌ Impossibile | ✅ **PERFETTO** |
| Ricerca vettoriale | ❌ No | ✅ **FAISS/HNSW** |
| Velocità su milioni doc | ❌ Lenta | ✅ Millisecondi |
| Ranking per rilevanza | ❌ No | ✅ Score di similarità |

**Conclusione**: S3 per storage, OpenSearch per ricerca intelligente! 🎯

---

## 🔄 Come Funziona End-to-End

### Fase 1: Setup (Una Volta) - Ingestion

```
┌────────────────────┐
│ Documenti GitLab   │
│ (.md, .txt, .pdf)  │
└─────────┬──────────┘
          │
          │ Upload
          ▼
┌────────────────────┐
│  S3 Bucket         │
│  bedrock-kb-xxx    │
└─────────┬──────────┘
          │
          │ Ingestion Job
          ▼
┌────────────────────────────────────────────┐
│  Bedrock Knowledge Base                    │
│                                            │
│  1. Legge documenti da S3                 │
│  2. Divide in CHUNK (300 token)           │
│  3. Crea EMBEDDINGS con Titan             │
│  4. Salva in OpenSearch                   │
└─────────┬──────────────────────────────────┘
          │
          ▼
┌────────────────────────────────────────────┐
│  OpenSearch Serverless Collection         │
│                                            │
│  Indice: bedrock-kb-index-xxx             │
│  ┌──────────────────────────────────────┐ │
│  │ Documento 1:                         │ │
│  │ - Testo: "Le subnet pubbliche..."   │ │
│  │ - Vector: [0.23, -0.45, ...]        │ │
│  │ - Metadata: {file, chunk_id}        │ │
│  ├──────────────────────────────────────┤ │
│  │ Documento 2:                         │ │
│  │ - Testo: "VPC prod usa 10.0.0.0"    │ │
│  │ - Vector: [0.19, -0.51, ...]        │ │
│  │ - Metadata: {file, chunk_id}        │ │
│  └──────────────────────────────────────┘ │
└────────────────────────────────────────────┘
```

**Cosa Viene Salvato in OpenSearch:**

Ogni documento viene spezzato in **chunk** (pezzi) da 300 token:

```json
{
  "id": "doc1_chunk1",
  "AMAZON_BEDROCK_TEXT_CHUNK": "Nel Landing Zone abbiamo 3 VPC principali...",
  "bedrock-knowledge-base-default-vector": [0.23, -0.45, 0.78, ..., 0.12],
  "AMAZON_BEDROCK_METADATA": {
    "s3_uri": "s3://bedrock-kb-landingzone-xxx/docs/network-architecture.md",
    "chunk_number": 1,
    "x-amz-bedrock-kb-source-uri": "s3://..."
  }
}
```

**Perché dividere in chunk?**
- Claude ha un limite di token nel contesto
- Chunk piccoli = ricerca più precisa
- Overlap 20% = mantiene continuità tra chunk

### Fase 2: Query (Ogni Volta) - Runtime

```
┌──────────────────────────────────────────────────────────────────┐
│ 1. USER QUERY                                                    │
└──────────────────────────────────────────────────────────────────┘
    "Quali VPC abbiamo nel Landing Zone?"
            │
            ▼
┌──────────────────────────────────────────────────────────────────┐
│ 2. BACKEND (/chat/rag)                                           │
│    POST request to retrieve_and_generate                         │
└──────────────────────────────────────────────────────────────────┘
            │
            ▼
┌──────────────────────────────────────────────────────────────────┐
│ 3. BEDROCK KNOWLEDGE BASE                                        │
│    Riceve: "Quali VPC abbiamo nel Landing Zone?"                │
└──────────────────────────────────────────────────────────────────┘
            │
            ▼
┌──────────────────────────────────────────────────────────────────┐
│ 4. TITAN EMBEDDINGS                                              │
│    Input:  "Quali VPC abbiamo nel Landing Zone?"                │
│    Output: [0.22, -0.44, 0.80, ..., 0.10] (query vector)        │
└──────────────────────────────────────────────────────────────────┘
            │
            ▼
┌──────────────────────────────────────────────────────────────────┐
│ 5. OPENSEARCH VECTOR SEARCH                                      │
│    Algorithm: FAISS + HNSW                                       │
│    Action: Trova top 3 documenti simili al query vector         │
│                                                                  │
│    Calcola: cosine_similarity(query_vector, doc_vector)         │
│                                                                  │
│    Risultato:                                                    │
│    - doc_chunk_12 (score: 0.95) ← network-architecture.md       │
│    - doc_chunk_45 (score: 0.89) ← vpc-configuration.md          │
│    - doc_chunk_78 (score: 0.82) ← infrastructure-overview.md    │
└──────────────────────────────────────────────────────────────────┘
            │
            ▼
┌──────────────────────────────────────────────────────────────────┐
│ 6. BEDROCK KNOWLEDGE BASE                                        │
│    Recupera testo completo dei chunk da OpenSearch              │
└──────────────────────────────────────────────────────────────────┘
            │
            ▼
┌──────────────────────────────────────────────────────────────────┐
│ 7. COSTRUZIONE PROMPT PER CLAUDE                                 │
│    (Questo è il passaggio MAGICO! ✨)                            │
└──────────────────────────────────────────────────────────────────┘
            │
            ▼
┌──────────────────────────────────────────────────────────────────┐
│ 8. CLAUDE SONNET 4.5                                             │
│    Riceve prompt costruito (vedi sotto)                          │
│    Genera risposta basandosi sui documenti                       │
└──────────────────────────────────────────────────────────────────┘
            │
            ▼
┌──────────────────────────────────────────────────────────────────┐
│ 9. RESPONSE + CITATIONS                                          │
│    - Testo generato da Claude                                    │
│    - Lista dei documenti S3 usati                                │
│    - Score di rilevanza                                          │
└──────────────────────────────────────────────────────────────────┘
```

---

## 🎯 Cosa Succede Dentro la Knowledge Base

### Step Dettagliato della Magia ✨

**Input al sistema:**
```json
{
  "input": {
    "text": "Quali VPC abbiamo nel Landing Zone?"
  },
  "retrieveAndGenerateConfiguration": {
    "type": "KNOWLEDGE_BASE",
    "knowledgeBaseConfiguration": {
      "knowledgeBaseId": "HFXY8FE6GW",
      "modelArn": "eu.anthropic.claude-sonnet-4-5-20250929-v1:0"
    }
  }
}
```

### Cosa Fa la Knowledge Base Internamente

#### 1️⃣ **Query Understanding**
```python
user_query = "Quali VPC abbiamo nel Landing Zone?"

# Bedrock analizza la query
# - Identifica intent: "cercare informazioni su VPC"
# - Identifica entità: "VPC", "Landing Zone"
# - Rileva tipo domanda: informational
```

#### 2️⃣ **Query Embedding**
```python
# Chiama Amazon Titan Embeddings
query_embedding = bedrock.invoke_titan_embed(
    text="Quali VPC abbiamo nel Landing Zone?",
    model="amazon.titan-embed-text-v1"
)

# Risultato: vettore 1536 dimensioni
query_embedding = [0.22, -0.44, 0.80, ..., 0.10]
```

#### 3️⃣ **Vector Search in OpenSearch**
```python
# Bedrock chiama OpenSearch
search_results = opensearch.search(
    index="bedrock-kb-index-1761700461",
    body={
        "size": 3,  # Top 3 risultati
        "query": {
            "knn": {
                "bedrock-knowledge-base-default-vector": {
                    "vector": query_embedding,
                    "k": 10
                }
            }
        }
    }
)

# OpenSearch usa FAISS/HNSW per trovare vettori simili
# Calcola: cosine_similarity(query_vector, ogni doc_vector)
```

**Risultato della ricerca:**
```json
{
  "hits": [
    {
      "_score": 0.95,
      "_source": {
        "AMAZON_BEDROCK_TEXT_CHUNK": "Nel Landing Zone abbiamo implementato 3 VPC principali: vpc-prod (10.0.0.0/16) per ambienti produzione, vpc-dev (10.1.0.0/16) per sviluppo, e vpc-mgmt (10.2.0.0/16) per gestione e monitoring.",
        "AMAZON_BEDROCK_METADATA": {
          "s3_uri": "s3://bedrock-kb-landingzone-xxx/docs/network-architecture.md",
          "chunk_id": "chunk_12"
        }
      }
    },
    {
      "_score": 0.89,
      "_source": {
        "AMAZON_BEDROCK_TEXT_CHUNK": "Ogni VPC è configurata con subnet pubbliche e private distribuite su 3 Availability Zone per alta disponibilità. Le subnet pubbliche hanno accesso diretto a Internet tramite Internet Gateway.",
        "AMAZON_BEDROCK_METADATA": {
          "s3_uri": "s3://bedrock-kb-landingzone-xxx/docs/vpc-configuration.md",
          "chunk_id": "chunk_45"
        }
      }
    },
    {
      "_score": 0.82,
      "_source": {
        "AMAZON_BEDROCK_TEXT_CHUNK": "L'architettura complessiva segue il modello hub-and-spoke con vpc-mgmt come hub centrale per routing inter-VPC tramite Transit Gateway.",
        "AMAZON_BEDROCK_METADATA": {
          "s3_uri": "s3://bedrock-kb-landingzone-xxx/docs/infrastructure-overview.md",
          "chunk_id": "chunk_78"
        }
      }
    }
  ]
}
```

#### 4️⃣ **Context Construction**
```python
# Bedrock estrae il testo dai risultati
retrieved_documents = [
    {
        "text": "Nel Landing Zone abbiamo implementato 3 VPC...",
        "source": "s3://bedrock-kb-landingzone-xxx/docs/network-architecture.md",
        "score": 0.95
    },
    {
        "text": "Ogni VPC è configurata con subnet pubbliche...",
        "source": "s3://bedrock-kb-landingzone-xxx/docs/vpc-configuration.md",
        "score": 0.89
    },
    {
        "text": "L'architettura complessiva segue il modello...",
        "source": "s3://bedrock-kb-landingzone-xxx/docs/infrastructure-overview.md",
        "score": 0.82
    }
]
```

---

## 💬 Cosa Riceve il Modello

### Il Prompt Costruito da Bedrock

Bedrock costruisce automaticamente un **prompt speciale** per Claude:

```
You are a question answering agent. I will provide you with a set of search 
results and a user's question, your job is to answer the user's question using 
only information from the search results. If the search results do not contain 
information that can answer the question, please state that you could not find 
an exact answer to the question. Just because the user asserts a fact does not 
mean it is true, make sure to double check the search results to validate a 
user's assertion.

Here are the search results in numbered order:
<search_results>
<search_result>
<source>1</source>
<document_title>network-architecture.md</document_title>
<document_excerpt>
Nel Landing Zone abbiamo implementato 3 VPC principali: vpc-prod (10.0.0.0/16) 
per ambienti produzione, vpc-dev (10.1.0.0/16) per sviluppo, e vpc-mgmt 
(10.2.0.0/16) per gestione e monitoring.
</document_excerpt>
</search_result>

<search_result>
<source>2</source>
<document_title>vpc-configuration.md</document_title>
<document_excerpt>
Ogni VPC è configurata con subnet pubbliche e private distribuite su 3 
Availability Zone per alta disponibilità. Le subnet pubbliche hanno accesso 
diretto a Internet tramite Internet Gateway.
</document_excerpt>
</search_result>

<search_result>
<source>3</source>
<document_title>infrastructure-overview.md</document_title>
<document_excerpt>
L'architettura complessiva segue il modello hub-and-spoke con vpc-mgmt come 
hub centrale per routing inter-VPC tramite Transit Gateway.
</document_excerpt>
</search_result>
</search_results>

$query$
Quali VPC abbiamo nel Landing Zone?
```

### 🎨 Cosa Fa Claude

Claude riceve questo prompt e:

1. **Legge i documenti** forniti nei `<search_results>`
2. **Analizza la domanda** dell'utente
3. **Estrae informazioni** dai documenti
4. **Genera risposta** basandosi SOLO sui documenti forniti
5. **Cita le fonti** indicando quale `<source>` ha usato

**Risposta di Claude:**
```
Nel vostro Landing Zone ci sono 3 VPC principali:

1. **vpc-prod** (CIDR: 10.0.0.0/16)
   - Dedicato agli ambienti di produzione

2. **vpc-dev** (CIDR: 10.1.0.0/16)  
   - Dedicato agli ambienti di sviluppo

3. **vpc-mgmt** (CIDR: 10.2.0.0/16)
   - Dedicato alla gestione e monitoring
   - Funge da hub centrale per il routing inter-VPC tramite Transit Gateway

Ogni VPC è configurato con subnet pubbliche e private distribuite su 3 
Availability Zone per garantire alta disponibilità.

[Fonti: network-architecture.md, vpc-configuration.md, infrastructure-overview.md]
```

### 🔍 Informazioni Aggiuntive che Claude Riceve

**Oltre al testo, Claude può ricevere:**

1. **Metadata dei documenti:**
   ```json
   {
     "document_id": "doc_12",
     "source_uri": "s3://bucket/network-architecture.md",
     "last_modified": "2025-10-15",
     "chunk_number": 12,
     "total_chunks": 45
   }
   ```

2. **Score di rilevanza:**
   ```json
   {
     "relevance_score": 0.95,
     "confidence": "HIGH"
   }
   ```

3. **Context window info:**
   ```json
   {
     "retrieved_chunks": 3,
     "total_tokens_in_context": 450
   }
   ```

**Claude NON riceve:**
- ❌ L'intero file (troppo grande)
- ❌ Tutti i documenti della KB (troppi)
- ❌ I vettori embeddings (non servono)

**Claude riceve SOLO:**
- ✅ I top 3-5 chunk più rilevanti
- ✅ Il testo completo di quei chunk
- ✅ Metadata delle fonti
- ✅ Istruzioni su come rispondere

---

## 📊 Esempio Pratico Completo

### Scenario: Domanda Complessa

**User Query:**  
*"Come possiamo migliorare la sicurezza delle subnet pubbliche e quali best practice seguiamo attualmente?"*

### 1. Query Embedding
```python
query = "Come possiamo migliorare la sicurezza delle subnet pubbliche e quali best practice seguiamo attualmente?"
query_vector = titan_embed(query)
# → [0.15, -0.62, 0.43, ..., 0.28]
```

### 2. Vector Search
```python
# OpenSearch cerca documenti simili
results = opensearch.knn_search(query_vector, k=5)

# Trova:
# 1. security-best-practices.md    (score: 0.94)
# 2. network-security-groups.md    (score: 0.91)
# 3. subnet-configuration.md       (score: 0.88)
# 4. compliance-requirements.md    (score: 0.85)
# 5. incident-response.md          (score: 0.79)
```

### 3. Retrieved Documents
```
Document 1 (score: 0.94):
"Per le subnet pubbliche seguiamo le seguenti best practice:
1. Network ACL con regole restrittive
2. Security Group con principio least-privilege
3. Flow Logs abilitati per auditing
4. AWS Shield per protezione DDoS"

Document 2 (score: 0.91):
"I Security Group delle subnet pubbliche permettono solo:
- Traffico HTTPS (443) in ingresso
- SSH (22) solo da bastion host
- Traffico in uscita limitato a servizi AWS essenziali"

Document 3 (score: 0.88):
"Subnet pubbliche sono posizionate in DMZ logica con:
- WAF (Web Application Firewall) per applicazioni web
- IDS/IPS tramite AWS Network Firewall
- Monitoraggio continuo con GuardDuty"

Document 4 (score: 0.85):
"Per migliorare ulteriormente la sicurezza suggeriamo:
- Implementare AWS PrivateLink per servizi
- Utilizzare VPC endpoints dove possibile
- Abilitare encryption in-transit obbligatoria"

Document 5 (score: 0.79):
"In caso di incidente di sicurezza nelle subnet pubbliche:
1. Isolamento automatico tramite Lambda
2. Snapshot immediato per forensics
3. Notifica team security via SNS"
```

### 4. Prompt Costruito per Claude

```xml
You are a question answering agent...

<search_results>
<search_result>
<source>1</source>
<document_title>security-best-practices.md</document_title>
<document_excerpt>
Per le subnet pubbliche seguiamo le seguenti best practice:
1. Network ACL con regole restrittive
2. Security Group con principio least-privilege
3. Flow Logs abilitati per auditing
4. AWS Shield per protezione DDoS
</document_excerpt>
</search_result>

<search_result>
<source>2</source>
<document_title>network-security-groups.md</document_title>
<document_excerpt>
I Security Group delle subnet pubbliche permettono solo:
- Traffico HTTPS (443) in ingresso
- SSH (22) solo da bastion host
- Traffico in uscita limitato a servizi AWS essenziali
</document_excerpt>
</search_result>

<!-- Altri 3 documenti... -->
</search_results>

$query$
Come possiamo migliorare la sicurezza delle subnet pubbliche e quali best 
practice seguiamo attualmente?
```

### 5. Risposta di Claude

```markdown
## Best Practice Attuali

Attualmente, per le subnet pubbliche del vostro Landing Zone, vengono implementate 
le seguenti misure di sicurezza:

### Livello Network
- **Network ACL** con regole restrittive
- **Security Group** configurati secondo il principio di least-privilege
  - Traffico HTTPS (443) in ingresso
  - SSH (22) solo da bastion host
  - Traffico in uscita limitato a servizi AWS essenziali

### Protezione Applicativa
- **WAF (Web Application Firewall)** per le applicazioni web
- **IDS/IPS** tramite AWS Network Firewall
- **AWS Shield** per protezione da attacchi DDoS

### Monitoring e Auditing
- **VPC Flow Logs** abilitati per auditing completo
- **Monitoraggio continuo** con Amazon GuardDuty
- **Piano di incident response** con isolamento automatico tramite Lambda

## Miglioramenti Suggeriti

Per rafforzare ulteriormente la sicurezza, si consiglia di:

1. **AWS PrivateLink**: Implementare per l'accesso ai servizi AWS senza 
   esposizione su Internet
   
2. **VPC Endpoints**: Utilizzare dove possibile per ridurre superficie di attacco

3. **Encryption in-transit**: Rendere obbligatoria per tutte le comunicazioni

4. **Snapshot Forensics**: Sistema automatico di snapshot per analisi post-incidente

[Fonti consultate: security-best-practices.md, network-security-groups.md, 
subnet-configuration.md, compliance-requirements.md, incident-response.md]
```

### 6. Response JSON Finale

```json
{
  "output": {
    "text": "## Best Practice Attuali\n\nAttualmente, per le subnet pubbliche..."
  },
  "citations": [
    {
      "generatedResponsePart": {
        "textResponsePart": {
          "text": "Network ACL con regole restrittive",
          "span": {
            "start": 120,
            "end": 155
          }
        }
      },
      "retrievedReferences": [
        {
          "content": {
            "text": "Per le subnet pubbliche seguiamo le seguenti best practice: 1. Network ACL con regole restrittive..."
          },
          "location": {
            "type": "S3",
            "s3Location": {
              "uri": "s3://bedrock-kb-landingzone-xxx/docs/security-best-practices.md"
            }
          },
          "metadata": {
            "x-amz-bedrock-kb-source-uri": "s3://...",
            "x-amz-bedrock-kb-chunk-id": "chunk_23"
          }
        }
      ]
    }
  ],
  "guardrailAction": "NONE"
}
```

---

## ⚖️ Confronto RAG vs Normale

### Scenario: "Quali VPC abbiamo?"

#### ❌ Modalità Normale (Senza RAG)

```
┌─────────────────┐
│ User Question   │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│ Claude Sonnet   │  
│ Knowledge:      │
│ - Generic AWS   │  ← Solo conoscenza generica!
│ - Best practice │
│ - Concepts      │
└────────┬────────┘
         │
         ▼
┌─────────────────────────────────────┐
│ Response:                           │
│ "Non ho informazioni specifiche    │
│ sul tuo Landing Zone. Un VPC è     │
│ una rete virtuale isolata in AWS.  │
│ Tipicamente si configurano con...  │
│ [risposta generica] "              │
└─────────────────────────────────────┘
```

**Caratteristiche:**
- ✅ Veloce (nessuna ricerca)
- ✅ Sempre disponibile
- ❌ **Nessuna informazione sui TUOI dati**
- ❌ Risposta generica
- ❌ Possibili allucinazioni
- ❌ Nessuna fonte citata

#### ✅ Modalità RAG (Con Knowledge Base)

```
┌─────────────────┐
│ User Question   │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│ Titan Embeddings│ ← Converte domanda in vettore
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│ OpenSearch      │ ← Cerca documenti simili (FAISS)
│ Vector Search   │
└────────┬────────┘
         │
         ▼
┌─────────────────────────────────────┐
│ Retrieved Documents:                │
│ 1. network-architecture.md          │
│    "3 VPC: vpc-prod, vpc-dev..."    │
│ 2. vpc-configuration.md             │
│    "Subnet pubbliche in 3 AZ..."    │
│ 3. infrastructure-overview.md       │
│    "Hub-and-spoke con vpc-mgmt..."  │
└────────┬────────────────────────────┘
         │
         │ Documents + Query
         ▼
┌─────────────────┐
│ Claude Sonnet   │  
│ Context:        │
│ - Your docs!    │  ← TUOI documenti come contesto!
│ - Real data     │
└────────┬────────┘
         │
         ▼
┌─────────────────────────────────────┐
│ Response:                           │
│ "Nel vostro Landing Zone ci sono   │
│ 3 VPC:                              │
│ - vpc-prod (10.0.0.0/16)           │
│ - vpc-dev (10.1.0.0/16)            │
│ - vpc-mgmt (10.2.0.0/16)           │
│                                     │
│ [Fonti: network-architecture.md,   │
│  vpc-configuration.md]"            │
└─────────────────────────────────────┘
```

**Caratteristiche:**
- ✅ **Informazioni ACCURATE sui tuoi dati**
- ✅ Risposta specifica e dettagliata
- ✅ **Fonti citate e verificabili**
- ✅ Aggiornata (basta aggiornare documenti)
- ✅ No allucinazioni (vincolato ai documenti)
- ⚠️ Leggermente più lento (ricerca + generazione)
- 💰 Costo maggiore (embeddings + OpenSearch)

### Tabella Comparativa

| Aspetto | Normale | RAG |
|---------|---------|-----|
| **Accuratezza sui tuoi dati** | ❌ 0% | ✅ 95%+ |
| **Conoscenza generale** | ✅ Ottima | ✅ Ottima |
| **Citazioni fonti** | ❌ No | ✅ Sempre |
| **Allucinazioni** | ⚠️ Possibili | ✅ Rare |
| **Velocità** | ✅ ~2s | ⚠️ ~4s |
| **Costo per query** | $ 0.005 | $ 0.015 |
| **Aggiornamento info** | ❌ Riaddestramento | ✅ Aggiorna docs |
| **Trasparenza** | ❌ Black box | ✅ Fonti visibili |

---

## 🛠 Tecnologie Coinvolte

### Stack Completo

```
┌─────────────────────────────────────────────────────────────┐
│                         USER                                │
└────────────────────────┬────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────────┐
│                    FRONTEND (React)                         │
│  • Toggle RAG ON/OFF                                        │
│  • Display sources                                          │
└────────────────────────┬────────────────────────────────────┘
                         │ HTTP POST
                         ▼
┌─────────────────────────────────────────────────────────────┐
│                   BACKEND (FastAPI)                         │
│  • /chat/stream (normale)                                   │
│  • /chat/rag (con Knowledge Base)                           │
└────────────────────────┬────────────────────────────────────┘
                         │ AWS SDK
                         ▼
┌─────────────────────────────────────────────────────────────┐
│              BEDROCK AGENT RUNTIME                          │
│  API: retrieve_and_generate()                               │
└────────────────────────┬────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────────┐
│              BEDROCK KNOWLEDGE BASE                         │
│  • Orchestrazione RAG                                       │
│  • Prompt engineering automatico                            │
│  • Citation tracking                                        │
└────────┬──────────────────┬─────────────────────────────────┘
         │                  │
         │ Embeddings       │ Inference
         ▼                  ▼
┌────────────────┐  ┌──────────────────────────┐
│ TITAN          │  │ CLAUDE SONNET 4.5        │
│ EMBEDDINGS     │  │ • Generazione risposta   │
│ • Text → Vector│  │ • Context understanding  │
│ • 1536 dim     │  │ • Citation generation    │
└────────┬───────┘  └──────────────────────────┘
         │
         ▼
┌─────────────────────────────────────────────────────────────┐
│           OPENSEARCH SERVERLESS                             │
│  Collection Type: VECTORSEARCH                              │
│  • Index: bedrock-kb-index-xxx                              │
│  • Algorithm: FAISS (k-NN search)                           │
│  • Optimization: HNSW (Hierarchical NSW)                    │
│  • Vector dimension: 1536                                   │
│  • Distance metric: Cosine similarity                       │
└────────┬────────────────────────────────────────────────────┘
         │
         ▼
┌─────────────────────────────────────────────────────────────┐
│                    S3 BUCKET                                │
│  • Storage documenti originali                              │
│  • Source of truth                                          │
│  • Versionamento abilitato                                  │
└─────────────────────────────────────────────────────────────┘
```

### Componenti Chiave

#### 1. **Amazon Titan Embeddings**
- **Cosa fa**: Converte testo in vettori numerici
- **Modello**: `amazon.titan-embed-text-v1`
- **Output**: Vettore di 1536 numeri float
- **Costo**: $0.0001 per 1K token
- **Caratteristiche**:
  - Multilingua (supporta italiano!)
  - Consistente (stesso testo → stesso vettore)
  - Ottimizzato per ricerca semantica

#### 2. **OpenSearch Serverless**
- **Cosa fa**: Database vettoriale per ricerca
- **Tipo**: VECTORSEARCH collection
- **Algoritmi**:
  - **FAISS** (Facebook AI Similarity Search)
    - k-NN search ultra-veloce
    - Ottimizzato per milioni di vettori
  - **HNSW** (Hierarchical Navigable Small World)
    - Grafo gerarchico navigabile
    - Complexity: O(log n) invece di O(n)
- **Performance**: Millisecondi su milioni di documenti
- **Costo**: ~$0.24/ora (collection sempre attiva)

#### 3. **AWS Bedrock Knowledge Base**
- **Cosa fa**: Orchestratore RAG
- **Responsabilità**:
  - Gestione ingestion (chunking, embedding)
  - Query orchestration
  - Prompt construction
  - Citation tracking
- **Caratteristiche**:
  - Managed service (no infra da gestire)
  - Scaling automatico
  - Integrazione nativa con Bedrock models

#### 4. **Claude Sonnet 4.5**
- **Cosa fa**: Generazione risposta finale
- **Context window**: 200K token
- **Caratteristiche**:
  - Comprensione context profonda
  - Citation-aware
  - Multi-language support
- **Costo**: 
  - Input: $0.0033 per 1K token
  - Output: $0.0165 per 1K token

### Algoritmi Matematici

#### Cosine Similarity
```python
def cosine_similarity(vector_a, vector_b):
    """
    Calcola similarità tra due vettori
    Risultato: da -1 (opposti) a 1 (identici)
    """
    dot_product = sum(a * b for a, b in zip(vector_a, vector_b))
    magnitude_a = sqrt(sum(a * a for a in vector_a))
    magnitude_b = sqrt(sum(b * b for b in vector_b))
    
    return dot_product / (magnitude_a * magnitude_b)

# Esempio
query_vec = [0.22, -0.44, 0.80]
doc_vec = [0.21, -0.43, 0.81]

similarity = cosine_similarity(query_vec, doc_vec)
# → 0.9995 (molto simili!)
```

#### HNSW (Simplified)
```python
# HNSW costruisce un grafo multi-livello
# Livello 0: Tutti i punti
# Livello 1: Sottoinsieme random (1/2 dei punti)
# Livello 2: Sottoinsieme più piccolo (1/4 dei punti)
# ...

def hnsw_search(query, graph, k=3):
    """
    Cerca k vicini più simili in tempo O(log n)
    """
    # 1. Inizia dal livello più alto (pochi nodi)
    current = entry_point  # Nodo casuale
    
    # 2. Scendi livello per livello
    for level in reversed(range(max_level)):
        # Trova miglior nodo a questo livello
        current = greedy_search(query, current, level)
    
    # 3. A livello 0, trova k vicini esatti
    neighbors = knn_search(query, current, k)
    
    return neighbors
```

---

## 🎓 Conclusione

### Cosa Abbiamo Imparato

1. **RAG = Retrieval + Generation**
   - Cerca documenti → Genera risposta basata su quei documenti

2. **OpenSearch è essenziale perché**:
   - Ricerca semantica (non solo keyword)
   - Velocità su grandi scale (FAISS + HNSW)
   - Ranking per rilevanza

3. **Il flusso completo**:
   ```
   Query → Embedding → Vector Search → Retrieve Docs → 
   → Build Prompt → Claude → Response + Citations
   ```

4. **Claude riceve**:
   - Top 3-5 documenti più rilevanti
   - Prompt strutturato con istruzioni
   - Metadata delle fonti
   - NON riceve tutti i documenti o l'intera KB

5. **Vantaggi RAG**:
   - Risposte accurate sui tuoi dati
   - No allucinazioni
   - Citazioni verificabili
   - Aggiornabile (cambi documenti, non modello)

### Quando Usare RAG

**✅ USA RAG quando:**
- Hai documenti interni/proprietari
- Serve accuratezza sui tuoi dati specifici
- Vuoi citazioni delle fonti
- I dati cambiano spesso

**❌ NON usare RAG quando:**
- Domande generiche (es: "Cos'è AWS?")
- Conoscenza pubblica già nota a Claude
- Budget limitato
- Velocità è critica

### Prossimi Passi

Per approfondire:
1. Leggi [AWS Bedrock Knowledge Base Documentation](https://docs.aws.amazon.com/bedrock/latest/userguide/knowledge-base.html)
2. Studia [FAISS algorithm](https://github.com/facebookresearch/faiss)
3. Esplora [HNSW paper](https://arxiv.org/abs/1603.09320)
4. Sperimenta con il tuo `setup_knowledge_base.py`!

---

**Autore**: Copilot  
**Data**: 30 Ottobre 2025  
**Versione**: 1.0
