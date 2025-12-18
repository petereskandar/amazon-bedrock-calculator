# 🔌 API Reference - Backend FastAPI

Documentazione completa degli endpoint API del backend FastAPI.

---

## 📚 Documentazione Interattiva

FastAPI genera automaticamente la documentazione interattiva:
- **Swagger UI**: `http://localhost:8000/docs` (interfaccia completa per testare le API)
- **ReDoc**: `http://localhost:8000/redoc` (documentazione alternativa più leggibile)

---

## 🔗 Endpoints

### GET `/`
Health check e informazioni sul servizio

**Response:**
```json
{
  "status": "online",
  "service": "Claude Chatbot API",
  "model": "claude-sonnet-4-5",
  "guardrail_enabled": true
}
```

---

### GET `/health`
Verifica stato del servizio

**Response:**
```json
{
  "status": "healthy",
  "guardrail_id": "ifdyuyzhup0s",
  "region": "eu-central-1"
}
```

---

### GET `/config`
Configurazione corrente

**Response:**
```json
{
  "model_id": "eu.anthropic.claude-sonnet-4-5-20250929-v1:0",
  "region": "eu-central-1",
  "guardrail": {
    "enabled": true,
    "id": "ifdyuyzhup0s",
    "version": "DRAFT"
  },
  "knowledge_base_enabled": true,
  "knowledge_base_id": "XXXXXXXXXX"
}
```

---

### GET `/pricing`
**Sistema di Pricing Centralizzato** - Ottiene i prezzi di LLM e Guardrails

Questo endpoint restituisce la configurazione completa dei prezzi caricata da `pricing_config.json`.

**Response:**
```json
{
  "version": "1.0.0",
  "currency": "USD",
  "llm": {
    "model_name": "Claude Sonnet 4.5",
    "prices": {
      "input_tokens": 0.0033,
      "output_tokens": 0.0165
    }
  },
  "guardrails": {
    "active_policies": {
      "content_filters": {
        "name": "Content Filters",
        "enabled": true,
        "price_per_1k_text_units": 0.15
      },
      "denied_topics": {
        "name": "Denied Topics",
        "enabled": true,
        "price_per_1k_text_units": 0.15
      }
    }
  }
}
```

**Note Importanti:**
- ✅ **Single Source of Truth**: I prezzi provengono da `backend/pricing_config.json`
- ✅ **Frontend Sincronizzato**: Il frontend carica automaticamente i prezzi da questo endpoint
- ✅ **Guardrails Text Units**: I Guardrails sono fatturati in **text units** (1 text unit = 1000 caratteri), NON in token
- ⚠️ **Multipli per Policy**: Se hai 3 policy attive, paghi 3× il costo per ogni text unit

---

### POST `/chat`
Chat senza streaming (per debugging)

**Request:**
```json
{
  "message": "Ciao, come stai?",
  "system_prompt": "Sei un assistente amichevole",
  "max_tokens": 2048
}
```

**Response:**
```json
{
  "success": true,
  "text": "Ciao! Sto bene, grazie...",
  "usage": {
    "input_tokens": 20,
    "output_tokens": 50,
    "total_tokens": 70
  },
  "guardrail_metrics": {
    "input_text_units": 1,
    "output_text_units": 1,
    "total_text_units": 2,
    "action": "NONE",
    "num_active_policies": 2
  },
  "costs": {
    "llm": {
      "input_cost": 0.000066,
      "output_cost": 0.000825,
      "total_cost": 0.000891
    },
    "guardrail": {
      "input_cost": 0.0003,
      "output_cost": 0.0003,
      "total_cost": 0.0006,
      "num_active_policies": 2
    }
  },
  "stop_reason": "end_turn"
}
```

---

### POST `/chat/stream`
Chat con streaming SSE (Server-Sent Events) - **Modalità Normale**

**Request:** Stesso formato di `/chat`

**Response:** Stream di eventi SSE:

```javascript
// Metadata iniziale
data: {"type": "metadata", "guardrail_enabled": true, "model": "...", "active_policies": [...]}

// Chunks di testo (streaming)
data: {"type": "content", "text": "Ciao"}
data: {"type": "content", "text": "!"}
data: {"type": "content", "text": " Come"}

// Metadata finale con usage e costi
data: {
  "type": "done", 
  "usage": {...}, 
  "guardrail_metrics": {...},
  "costs": {
    "llm": {...},
    "guardrail": {...}
  }
}

// Errori (se presenti)
data: {
  "type": "error",
  "error_type": "timeout|aws_error|validation|generic",
  "error": "Descrizione errore",
  "message": "Messaggio user-friendly",
  "suggestion": "Suggerimento per risolvere"
}
```

**Tipi di Errore:**
- `timeout`: Timeout connessione o lettura
- `aws_error`: Errori specifici AWS (throttling, validation, access denied, service unavailable)
- `validation`: Errori di validazione input
- `generic`: Altri errori

---

### POST `/chat/rag`
Chat con RAG (Retrieval Augmented Generation) - **Modalità Knowledge Base**

**Quando usare questo endpoint:**
- Hai una Knowledge Base configurata (`KNOWLEDGE_BASE_ID` presente in `.env`)
- Vuoi risposte basate sui tuoi documenti specifici
- Hai bisogno di citazioni delle fonti

**Request:**
```json
{
  "message": "Quali VPC abbiamo nel Landing Zone?",
  "max_tokens": 2048
}
```

**Response:** Stream di eventi SSE:

```javascript
// Metadata iniziale
data: {
  "type": "metadata", 
  "knowledge_base_enabled": true,
  "knowledge_base_id": "XXXXXXXXXX",
  "model": "..."
}

// Chunks di testo (streaming simulato)
data: {"type": "content", "text": "Nel"}
data: {"type": "content", "text": " Landing"}
data: {"type": "content", "text": " Zone"}

// Metadata finale con usage, costi e FONTI
data: {
  "type": "done",
  "usage": {
    "input_tokens": 150,
    "output_tokens": 300,
    "total_tokens": 450
  },
  "cost": {
    "input": 0.000495,
    "output": 0.00495,
    "total": 0.005445
  },
  "sources": [  // CITAZIONI FONTI
    {
      "uri": "s3://bedrock-kb-landingzone-xxx/docs/network-architecture.md",
      "text": "Il Landing Zone include 3 VPC principali: vpc-prod, vpc-dev, vpc-mgmt..."
    },
    {
      "uri": "s3://bedrock-kb-landingzone-xxx/docs/vpc-configuration.md", 
      "text": "Configurazione VPC Production: CIDR 10.0.0.0/16, subnets pubbliche..."
    }
  ],
  "stop_reason": "end_turn"
}
```

**Differenze rispetto a `/chat/stream`:**
- ✅ Include campo `sources` con citazioni S3
- ✅ Usa `retrieve_and_generate` API di Bedrock Agent
- ✅ Risposte basate su documenti reali
- ⚠️ Non include `guardrail_metrics` (feature futura)
- ⚠️ Streaming simulato (Bedrock Agent non supporta streaming nativo)

---

## 🚨 Gestione Errori

Il backend implementa una gestione avanzata degli errori con messaggi user-friendly e suggerimenti:

### Timeout Errors
```json
{
  "type": "error",
  "error_type": "timeout",
  "error": "ConnectTimeoutError: Connection timeout after 60s",
  "message": "⏱️ Timeout di connessione - L'API non risponde",
  "suggestion": "Verifica la connessione internet e riprova"
}
```

### AWS Errors
```json
{
  "type": "error",
  "error_type": "aws_error",
  "error": "ThrottlingException: Rate exceeded",
  "message": "⚠️ Troppi richieste - Rallenta un attimo",
  "suggestion": "Attendi qualche secondo e riprova"
}
```

**AWS Error Types gestiti:**
- `ThrottlingException`: Rate limit superato
- `ValidationException`: Input non valido
- `AccessDeniedException`: Permessi insufficienti
- `ServiceUnavailableException`: Servizio AWS temporaneamente non disponibile

### Validation Errors
```json
{
  "type": "error",
  "error_type": "validation",
  "error": "Message cannot be empty",
  "message": "❌ Messaggio vuoto non valido",
  "suggestion": "Inserisci un messaggio valido"
}
```

---

## 🔐 CORS Configuration

Il backend è configurato per accettare richieste da:
- `http://localhost:3000` (sviluppo locale)
- `*` (qualsiasi origine - da configurare in produzione)

Metodi HTTP consentiti:
- `GET`, `POST`, `PUT`, `DELETE`, `OPTIONS`

Headers consentiti:
- `Content-Type`, `Authorization`, `*`

---

## 📊 Rate Limiting & Best Practices

**Suggerimenti per un uso ottimale delle API:**

1. **Streaming preferito**: Usa `/chat/stream` invece di `/chat` per una migliore UX
2. **Gestisci i timeout**: Implementa retry logic con exponential backoff
3. **Monitora i costi**: Usa `/pricing` per calcoli accurati dei costi
4. **RAG quando necessario**: Usa `/chat/rag` solo se hai documenti specifici da consultare
5. **Chunking**: Per prompt molto lunghi, considera di suddividerli

---

## 🧪 Testing con Swagger UI

1. Avvia il backend: `cd backend && python main.py`
2. Apri browser: `http://localhost:8000/docs`
3. Espandi l'endpoint che vuoi testare
4. Clicca **"Try it out"**
5. Inserisci i parametri richiesti
6. Clicca **"Execute"**
7. Vedi la risposta in tempo reale

---

## 📚 Risorse

- [FastAPI Documentation](https://fastapi.tiangolo.com/)
- [AWS Bedrock API Reference](https://docs.aws.amazon.com/bedrock/latest/APIReference/)
- [Claude API Documentation](https://www.anthropic.com/api)
- [Server-Sent Events (SSE)](https://developer.mozilla.org/en-US/docs/Web/API/Server-sent_events)
