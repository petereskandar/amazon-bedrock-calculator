#!/usr/bin/env python3
"""
Backend FastAPI per chat con Claude Sonnet 4.5
Supporta streaming delle risposte e tracking dei costi
"""

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from pydantic import BaseModel
from typing import Optional, List, Dict, Any
import json
import sys
import os
import logging
from botocore.exceptions import ConnectTimeoutError, ReadTimeoutError, ClientError

# Configurazione logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

# Aggiungi il path per importare BedrockClaudeApp
sys.path.append(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from bedrock_claude_app import BedrockClaudeApp
from pricing_manager import PricingManager
from token_counter import count_tokens

# Configurazione FastAPI con root_path per supportare ALB path routing
# In locale: backend risponde su http://localhost:8000/api/*
# In AWS: ALB inoltra /api/* al backend
app = FastAPI(
    title="Claude Chatbot API", 
    version="1.0.0",
    root_path="/api"
)

# Configurazione CORS per permettere richieste dal frontend React
# In locale: frontend su porta 3000 usa proxy per /api/*
# In AWS: frontend e backend sullo stesso ALB (no CORS issues)
cors_origins = os.environ.get("CORS_ORIGINS", "http://localhost:3000,http://localhost:5173").split(",")
app.add_middleware(
    CORSMiddleware,
    allow_origins=cors_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Inizializza il client Bedrock
guardrail_id = os.environ.get('GUARDRAIL_ID')
guardrail_version = os.environ.get('GUARDRAIL_VERSION', 'DRAFT')
knowledge_base_id = os.environ.get('KNOWLEDGE_BASE_ID')

bedrock_app = BedrockClaudeApp(
    guardrail_id=guardrail_id,
    guardrail_version=guardrail_version
)

# Inizializza il PricingManager
pricing_manager = PricingManager()

# Inizializza il client Bedrock Agent Runtime per Knowledge Base
if knowledge_base_id:
    import boto3
    bedrock_agent_runtime = boto3.client(
        'bedrock-agent-runtime',
        region_name=os.environ.get('AWS_REGION', 'eu-central-1')
    )
    logger.info(f"✅ Knowledge Base abilitata: {knowledge_base_id}")
else:
    bedrock_agent_runtime = None
    logger.info("ℹ️  Knowledge Base non configurata - RAG disabilitato")


class Message(BaseModel):
    role: str  # "user" o "assistant"
    content: str


class ChatRequest(BaseModel):
    message: str
    system_prompt: Optional[str] = None
    max_tokens: Optional[int] = 2048
    conversation_history: Optional[List[Message]] = None


class ChatResponse(BaseModel):
    success: bool
    text: str
    usage: Dict[str, int]
    guardrail_metrics: Optional[Dict[str, Any]] = None
    stop_reason: Optional[str] = None
    error: Optional[str] = None


@app.get("/")
async def root():
    """Health check endpoint"""
    return {
        "status": "online",
        "service": "Claude Chatbot API",
        "model": os.environ.get('MODEL_ID', 'claude-sonnet-4-5'),
        "guardrail_enabled": guardrail_id is not None,
        "knowledge_base_enabled": knowledge_base_id is not None,
        "knowledge_base_id": knowledge_base_id if knowledge_base_id else None
    }


@app.get("/health")
async def health_check():
    """Endpoint per verificare lo stato del servizio"""
    return {
        "status": "healthy",
        "guardrail_id": guardrail_id,
        "region": bedrock_app.region_name
    }


@app.get("/pricing")
async def get_pricing():
    """
    Endpoint per ottenere i prezzi di LLM e Guardrails
    Restituisce la configurazione completa dei prezzi
    """
    try:
        pricing_info = pricing_manager.get_pricing_info()
        return pricing_info
    except Exception as e:
        logger.error(f"❌ Errore nel recupero dei prezzi: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/chat")
async def chat(request: ChatRequest):
    """
    Endpoint per chat senza streaming
    Utile per debugging o richieste singole
    """
    try:
        result = bedrock_app.invoke_model(
            user_prompt=request.message,
            system_prompt=request.system_prompt,
            max_tokens=request.max_tokens
        )
        
        if not result['success']:
            raise HTTPException(status_code=400, detail=result.get('message', 'Unknown error'))
        
        return ChatResponse(
            success=result['success'],
            text=result['text'],
            usage=result['usage'],
            guardrail_metrics=result.get('guardrail_metrics'),
            stop_reason=result.get('stop_reason')
        )
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/chat/stream")
async def chat_stream(request: ChatRequest):
    """
    Endpoint per chat con streaming
    Restituisce la risposta token per token in formato SSE (Server-Sent Events)
    """
    
    async def generate_stream():
        try:
            import asyncio
            
            # Costruisci i messaggi
            messages = [
                {
                    "role": "user",
                    "content": [{"text": request.message}]
                }
            ]
            
            # Parametri della richiesta
            request_body = {
                "anthropic_version": "bedrock-2023-05-31",
                "max_tokens": request.max_tokens,
                "messages": messages
            }
            
            # Aggiungi system prompt se presente
            if request.system_prompt:
                request_body["system"] = [{"text": request.system_prompt}]
            
            # Configura Guardrails
            converse_params = {
                "modelId": bedrock_app.model_id,
                "messages": messages,
                "inferenceConfig": {
                    "maxTokens": request.max_tokens
                }
            }
            
            if request.system_prompt:
                converse_params["system"] = [{"text": request.system_prompt}]
            
            if bedrock_app.guardrail_id:
                converse_params["guardrailConfig"] = {
                    "guardrailIdentifier": bedrock_app.guardrail_id,
                    "guardrailVersion": bedrock_app.guardrail_version,
                    "trace": "enabled"
                }
            
            # Invia metadata iniziale
            metadata = {
                "type": "metadata",
                "guardrail_enabled": bedrock_app.guardrail_id is not None,
                "model": bedrock_app.model_id
            }
            yield f"data: {json.dumps(metadata)}\n\n"
            
            # Usa converse_stream per lo streaming
            response = bedrock_app.bedrock_runtime.converse_stream(**converse_params)
            
            # LOG HUMAN-READABLE DELLA RESPONSE
            logger.info("\n" + "=" * 80)
            logger.info("� AWS BEDROCK RESPONSE")
            logger.info("=" * 80)
            
            # Response metadata
            response_metadata = response.get('ResponseMetadata', {})
            logger.info(f"Request ID:     {response_metadata.get('RequestId', 'N/A')}")
            logger.info(f"HTTP Status:    {response_metadata.get('HTTPStatusCode', 'N/A')}")
            
            # Stream availability
            stream = response.get('stream')
            logger.info(f"Stream:         {'✅ Available' if stream else '❌ Not available'}")
            
            # Response structure
            logger.info(f"\nResponse Keys:  {', '.join(response.keys())}")
            
            # LOG COMPLETO DELLA RISPOSTA BEDROCK (formattato)
            logger.info("\n📄 RESPONSE COMPLETA DA BEDROCK:")
            logger.info("-" * 80)
            logger.info(json.dumps(response, default=str, indent=2))
            logger.info("-" * 80)
            
            logger.info("=" * 80 + "\n")
            
            logger.info(f"🚀 Richiesta: '{request.message[:60]}{'...' if len(request.message) > 60 else ''}'")
            
            # Log guardrails configuration
            active_policies = pricing_manager.get_active_guardrail_policies()
            logger.info(f"🛡️  Guardrails: {len(active_policies)} policies attive\n")
            
            # Variabili per tracciare metriche
            input_tokens = 0
            output_tokens = 0
            full_text = ""
            stop_reason = None
            guardrail_trace = None
            guardrail_metrics = None  # Inizializza qui
            
            # Variabili per calcolo costi guardrails (basato su caratteri)
            input_text_length = len(request.message)  # Caratteri del messaggio utente
            output_text_length = 0  # Caratteri della risposta (calcolato man mano)
            
            # Stream della risposta - PROCESSA IN MODO COMPLETAMENTE ASINCRONO
            # boto3 restituisce un generatore sincrono, dobbiamo wrapparlo correttamente
            stream = response.get('stream')
            if stream:
                # Usa run_in_executor per non bloccare il loop asincrono
                loop = asyncio.get_event_loop()
                
                async def process_stream():
                    nonlocal input_tokens, output_tokens, full_text, stop_reason, guardrail_trace, guardrail_metrics, output_text_length
                    
                    event_count = 0
                    content_chunks = 0
                    
                    for event in stream:
                        event_count += 1
                        
                        # LOG OGNI EVENTO (come prima)
                        logger.info(f"📊 Event {event_count}: {list(event.keys())}")
                        logger.info(f"   Full event: {json.dumps(event, default=str, indent=2)}")
                        
                        # Inizio del blocco di contenuto
                        if 'contentBlockStart' in event:
                            continue
                        
                        # Chunk di testo - INVIA IMMEDIATAMENTE
                        elif 'contentBlockDelta' in event:
                            delta = event['contentBlockDelta']['delta']
                            if 'text' in delta:
                                text_chunk = delta['text']
                                full_text += text_chunk
                                output_text_length += len(text_chunk)
                                content_chunks += 1
                                
                                # Invia immediatamente il chunk al client
                                chunk_data = {
                                    "type": "content",
                                    "text": text_chunk
                                }
                                yield f"data: {json.dumps(chunk_data)}\n\n"
                                await asyncio.sleep(0)
                        
                        # Inizio del messaggio
                        elif 'messageStart' in event:
                            continue
                        
                        # Fine del messaggio
                        elif 'messageStop' in event:
                            stop_reason = event['messageStop'].get('stopReason')
                            logger.info(f"⏹️  Stream terminato - Reason: {stop_reason}, Chunks: {content_chunks}")
                        
                        # Metadata con usage
                        elif 'metadata' in event:
                            usage = event['metadata'].get('usage', {})
                            input_tokens = usage.get('inputTokens', 0)
                            output_tokens = usage.get('outputTokens', 0)
                            
                            # LOG DETTAGLIATO DEI TOKEN
                            logger.info("=" * 60)
                            logger.info("� METADATA USAGE DA AWS BEDROCK:")
                            logger.info(f"   📥 Input Tokens:  {input_tokens}")
                            logger.info(f"   📤 Output Tokens: {output_tokens}")
                            logger.info(f"   📊 Total Tokens:  {input_tokens + output_tokens}")
                            
                            # Trace del guardrail se presente
                            if 'trace' in event['metadata']:
                                guardrail_trace = event['metadata']['trace'].get('guardrail')
                                if guardrail_trace:
                                    logger.info("=" * 60)
                                    logger.info("🛡️  GUARDRAIL TRACE COMPLETO:")
                                    logger.info(json.dumps(guardrail_trace, default=str, indent=2))
                                    logger.info("=" * 60)
                                    
                                    action = guardrail_trace.get('action', 'NONE')
                                    action_reason = guardrail_trace.get('actionReason', None)
                                    
                                    # Se c'è inputAssessment, controlla actionReason per vedere se è bloccato
                                    if 'inputAssessment' in guardrail_trace:
                                        if action_reason and "blocked" in action_reason.lower():
                                            action = 'GUARDRAIL_INTERVENED'
                                            logger.info(f"� Guardrail ha BLOCCATO l'input - Reason: {action_reason}")
                                        else:
                                            action = 'NONE'
                                            logger.info(f"✅ Guardrail ha APPROVATO l'input - Reason: {action_reason}")
                                    else:
                                        if action == 'NONE':
                                            logger.info("✅ Guardrail ha APPROVATO l'output")
                                        elif action == 'GUARDRAIL_INTERVENED':
                                            logger.info("🚫 Guardrail ha BLOCCATO l'output")
                                    
                                    # CALCOLA METRICHE GUARDRAIL QUI (dove abbiamo guardrail_trace!)
                                    guardrail_cost = pricing_manager.calculate_guardrail_cost(input_text_length, output_text_length)
                                    
                                    # Processa blocked policies - GESTISCI ENTRAMBE LE STRUTTURE
                                    blocked_policies = []
                                    
                                    # CASO 1: Input Assessment (quando blocca input) - SOLO se action_reason indica blocco
                                    if 'inputAssessment' in guardrail_trace and action == 'GUARDRAIL_INTERVENED':
                                        for assessment_id, assessment in guardrail_trace['inputAssessment'].items():
                                            # Topic Policy
                                            if 'topicPolicy' in assessment:
                                                for topic in assessment['topicPolicy'].get('topics', []):
                                                    if topic.get('action') == 'BLOCKED':
                                                        blocked_policies.append({
                                                            'type': 'Denied Topic',
                                                            'name': topic.get('name', 'Unknown'),
                                                            'action': 'BLOCKED'
                                                        })
                                            
                                            # Content Policy
                                            if 'contentPolicy' in assessment:
                                                for filter_item in assessment['contentPolicy'].get('filters', []):
                                                    if filter_item.get('action') == 'BLOCKED':
                                                        blocked_policies.append({
                                                            'type': 'Content Filter',
                                                            'name': filter_item.get('type', 'Unknown'),
                                                            'action': 'BLOCKED',
                                                            'confidence': filter_item.get('confidence', 'UNKNOWN')
                                                        })
                                    
                                    # CASO 2: Assessments normali (quando valuta output o approva)
                                    elif action == 'GUARDRAIL_INTERVENED' and 'assessments' in guardrail_trace:
                                        for assessment in guardrail_trace['assessments']:
                                            # Cerca topicPolicy
                                            if 'topicPolicy' in assessment:
                                                for topic in assessment['topicPolicy'].get('topics', []):
                                                    if topic.get('action') == 'BLOCKED':
                                                        blocked_policies.append({
                                                            'type': 'Denied Topic',
                                                            'name': topic.get('name', 'Unknown'),
                                                            'action': 'BLOCKED'
                                                        })
                                            
                                            # Cerca contentPolicy
                                            if 'contentPolicy' in assessment:
                                                for filter_item in assessment['contentPolicy'].get('filters', []):
                                                    if filter_item.get('action') == 'BLOCKED':
                                                        blocked_policies.append({
                                                            'type': 'Content Filter',
                                                            'name': filter_item.get('type', 'Unknown'),
                                                            'action': 'BLOCKED',
                                                            'confidence': filter_item.get('confidence', 'UNKNOWN')
                                                        })
                                            
                                            # Cerca wordPolicy
                                            if 'wordPolicy' in assessment:
                                                if assessment['wordPolicy'].get('action') == 'BLOCKED':
                                                    blocked_policies.append({
                                                        'type': 'Word Filter',
                                                        'action': 'BLOCKED'
                                                    })
                                            
                                            # Cerca sensitiveInformationPolicy
                                            if 'sensitiveInformationPolicy' in assessment:
                                                for pii_entity in assessment['sensitiveInformationPolicy'].get('piiEntities', []):
                                                    if pii_entity.get('action') == 'BLOCKED':
                                                        blocked_policies.append({
                                                            'type': 'Sensitive Information',
                                                            'name': pii_entity.get('type', 'Unknown'),
                                                            'action': 'BLOCKED'
                                                        })
                                    
                                    # CREA guardrail_metrics QUI
                                    guardrail_metrics = {
                                        'input_tokens': guardrail_trace.get('inputTokens', 0),
                                        'output_tokens': guardrail_trace.get('outputTokens', 0),
                                        'total_tokens': (guardrail_trace.get('inputTokens', 0) + 
                                                       guardrail_trace.get('outputTokens', 0)),
                                        'action': action,
                                        'was_blocked': action == 'GUARDRAIL_INTERVENED',
                                        'blocked_policies': blocked_policies,
                                        'input_chars': input_text_length,
                                        'output_chars': output_text_length,
                                        'input_text_units': guardrail_cost['input_text_units'],
                                        'output_text_units': guardrail_cost['output_text_units'],
                                        'num_policies': guardrail_cost['num_active_policies'],
                                        'estimated_cost': {
                                            'input': guardrail_cost['input_cost'],
                                            'output': guardrail_cost['output_cost'],
                                            'total': guardrail_cost['total_cost']
                                        }
                                    }
                                    
                                    logger.info(f"� Guardrails - Text Units: {guardrail_cost['input_text_units']+guardrail_cost['output_text_units']}, Cost: ${guardrail_cost['total_cost']:.6f}")
                
                # Processa lo stream
                async for chunk in process_stream():
                    yield chunk
            
            # RICREA guardrail_metrics DOPO il loop (per sicurezza)
            # Usa guardrail_trace che è stato popolato dentro process_stream
            if guardrail_trace:
                guardrail_cost = pricing_manager.calculate_guardrail_cost(input_text_length, output_text_length)
                
                # Determina action - gestisci ENTRAMBE le strutture
                action = guardrail_trace.get('action', 'NONE')
                action_reason = guardrail_trace.get('actionReason', None)
                
                # Se c'è inputAssessment, controlla actionReason
                if 'inputAssessment' in guardrail_trace:
                    # "Guardrail blocked." = bloccato
                    # "No action." = approvato
                    if action_reason and "blocked" in action_reason.lower():
                        action = 'GUARDRAIL_INTERVENED'
                    else:
                        action = 'NONE'
                
                # Processa assessments per identificare policy bloccanti
                blocked_policies = []
                
                # CASO 1: Input Assessment (quando blocca input)
                if 'inputAssessment' in guardrail_trace and action == 'GUARDRAIL_INTERVENED':
                    for assessment_id, assessment in guardrail_trace['inputAssessment'].items():
                        # Topic Policy
                        if 'topicPolicy' in assessment:
                            for topic in assessment['topicPolicy'].get('topics', []):
                                if topic.get('action') == 'BLOCKED':
                                    blocked_policies.append({
                                        'type': 'Denied Topic',
                                        'name': topic.get('name', 'Unknown'),
                                        'action': 'BLOCKED'
                                    })
                        
                        # Content Policy  
                        if 'contentPolicy' in assessment:
                            for filter_item in assessment['contentPolicy'].get('filters', []):
                                if filter_item.get('action') == 'BLOCKED':
                                    blocked_policies.append({
                                        'type': 'Content Filter',
                                        'name': filter_item.get('type', 'Unknown'),
                                        'action': 'BLOCKED',
                                        'confidence': filter_item.get('confidence', 'UNKNOWN')
                                    })
                
                # CASO 2: Assessments normali (output blocking)
                if action == 'GUARDRAIL_INTERVENED' and 'assessments' in guardrail_trace:
                    for assessment in guardrail_trace['assessments']:
                        # Cerca topicPolicy
                        if 'topicPolicy' in assessment:
                            for topic in assessment['topicPolicy'].get('topics', []):
                                if topic.get('action') == 'BLOCKED':
                                    blocked_policies.append({
                                        'type': 'Denied Topic',
                                        'name': topic.get('name', 'Unknown'),
                                        'action': 'BLOCKED'
                                    })
                        
                        # Cerca contentPolicy
                        if 'contentPolicy' in assessment:
                            for filter_item in assessment['contentPolicy'].get('filters', []):
                                if filter_item.get('action') == 'BLOCKED':
                                    blocked_policies.append({
                                        'type': 'Content Filter',
                                        'name': filter_item.get('type', 'Unknown'),
                                        'action': 'BLOCKED',
                                        'confidence': filter_item.get('confidence', 'UNKNOWN')
                                    })
                        
                        # Cerca wordPolicy
                        if 'wordPolicy' in assessment:
                            if assessment['wordPolicy'].get('action') == 'BLOCKED':
                                blocked_policies.append({
                                    'type': 'Word Filter',
                                    'action': 'BLOCKED'
                                })
                        
                        # Cerca sensitiveInformationPolicy
                        if 'sensitiveInformationPolicy' in assessment:
                            for pii_entity in assessment['sensitiveInformationPolicy'].get('piiEntities', []):
                                if pii_entity.get('action') == 'BLOCKED':
                                    blocked_policies.append({
                                        'type': 'Sensitive Information',
                                        'name': pii_entity.get('type', 'Unknown'),
                                        'action': 'BLOCKED'
                                    })
                
                # CASO 3: Output Assessments (quando blocca l'output del modello)
                if 'outputAssessments' in guardrail_trace:
                    # Verifica se c'è stato un blocco controllando actionReason
                    if action_reason and "blocked" in action_reason.lower():
                        action = 'GUARDRAIL_INTERVENED'
                        
                        for assessment_id, assessments_list in guardrail_trace['outputAssessments'].items():
                            for assessment in assessments_list:
                                # Topic Policy
                                if 'topicPolicy' in assessment:
                                    for topic in assessment['topicPolicy'].get('topics', []):
                                        if topic.get('action') == 'BLOCKED':
                                            blocked_policies.append({
                                                'type': 'Denied Topic',
                                                'name': topic.get('name', 'Unknown'),
                                                'action': 'BLOCKED'
                                            })
                                
                                # Content Policy
                                if 'contentPolicy' in assessment:
                                    for filter_item in assessment['contentPolicy'].get('filters', []):
                                        if filter_item.get('action') == 'BLOCKED':
                                            blocked_policies.append({
                                                'type': 'Content Filter',
                                                'name': filter_item.get('type', 'Unknown'),
                                                'action': 'BLOCKED',
                                                'confidence': filter_item.get('confidence', 'UNKNOWN')
                                            })
                                
                                # Word Policy
                                if 'wordPolicy' in assessment:
                                    if assessment['wordPolicy'].get('action') == 'BLOCKED':
                                        blocked_policies.append({
                                            'type': 'Word Filter',
                                            'action': 'BLOCKED'
                                        })
                                
                                # Sensitive Information Policy
                                if 'sensitiveInformationPolicy' in assessment:
                                    for pii_entity in assessment['sensitiveInformationPolicy'].get('piiEntities', []):
                                        if pii_entity.get('action') == 'BLOCKED':
                                            blocked_policies.append({
                                                'type': 'Sensitive Information',
                                                'name': pii_entity.get('type', 'Unknown'),
                                                'action': 'BLOCKED'
                                            })
                
                logger.info(f"   🚨 Policy bloccanti trovate: {len(blocked_policies)}")
                if blocked_policies:
                    for policy in blocked_policies:
                        logger.info(f"      - {policy}")
                
                # RICREA guardrail_metrics con i dati corretti
                guardrail_metrics = {
                    'input_tokens': guardrail_trace.get('inputTokens', 0),
                    'output_tokens': guardrail_trace.get('outputTokens', 0),
                    'total_tokens': (guardrail_trace.get('inputTokens', 0) + 
                                   guardrail_trace.get('outputTokens', 0)),
                    'action': action,
                    'was_blocked': action == 'GUARDRAIL_INTERVENED',
                    'blocked_policies': blocked_policies,
                    'input_chars': input_text_length,
                    'output_chars': output_text_length,
                    'input_text_units': guardrail_cost['input_text_units'],
                    'output_text_units': guardrail_cost['output_text_units'],
                    'num_policies': guardrail_cost['num_active_policies'],
                    'estimated_cost': {
                        'input': guardrail_cost['input_cost'],
                        'output': guardrail_cost['output_cost'],
                        'total': guardrail_cost['total_cost']
                    }
                }
                
                logger.info(f"   🔧 RICREATO guardrail_metrics FUORI dal loop: was_blocked={guardrail_metrics['was_blocked']}")
            
            # LOG FINALE
            logger.info(f"✅ Risposta completata - {len(full_text)} caratteri")
            
            # Calcola costo totale
            llm_cost = (input_tokens/1000)*0.0033 + (output_tokens/1000)*0.0165
            
            if guardrail_metrics and 'estimated_cost' in guardrail_metrics:
                total_cost = llm_cost + guardrail_metrics['estimated_cost']['total']
                logger.info(f"💵 Costo totale - LLM: ${llm_cost:.6f}, Guardrails: ${guardrail_metrics['estimated_cost']['total']:.6f}, Total: ${total_cost:.6f}")
            else:
                logger.info(f"💵 Costo LLM: ${llm_cost:.6f}")
            
            # Invia metadata finali con usage e guardrail
            final_data = {
                "type": "done",
                "usage": {
                    "input_tokens": input_tokens,
                    "output_tokens": output_tokens,
                    "total_tokens": input_tokens + output_tokens
                },
                "guardrail_metrics": guardrail_metrics,
                "stop_reason": stop_reason
            }
            
            yield f"data: {json.dumps(final_data)}\n\n"
            
        except ConnectTimeoutError as e:
            logger.error(f"⏱️ TIMEOUT di connessione a AWS Bedrock: {str(e)}")
            error_data = {
                "type": "error",
                "error_type": "timeout",
                "error": "⏱️ Timeout di connessione ad AWS Bedrock. Il servizio non risponde.",
                "message": "Il servizio AWS Bedrock non è al momento raggiungibile. Riprova tra qualche istante.",
                "suggestion": "Verifica la tua connessione internet e riprova."
            }
            yield f"data: {json.dumps(error_data)}\n\n"
            
        except ReadTimeoutError as e:
            logger.error(f"⏱️ TIMEOUT di lettura da AWS Bedrock: {str(e)}")
            error_data = {
                "type": "error",
                "error_type": "timeout",
                "error": "⏱️ Timeout nella lettura della risposta da AWS Bedrock.",
                "message": "AWS Bedrock sta impiegando troppo tempo a rispondere. La richiesta potrebbe essere troppo complessa.",
                "suggestion": "Prova con un messaggio più breve o riprova tra qualche istante."
            }
            yield f"data: {json.dumps(error_data)}\n\n"
            
        except ClientError as e:
            error_code = e.response.get('Error', {}).get('Code', 'Unknown')
            error_message = e.response.get('Error', {}).get('Message', str(e))
            logger.error(f"❌ ERRORE AWS ({error_code}): {error_message}")
            
            # Messaggi specifici per errori AWS comuni
            user_messages = {
                'ThrottlingException': "🚦 Troppe richieste simultanee. Attendi qualche secondo e riprova.",
                'ValidationException': "⚠️ La richiesta non è valida. Controlla il formato del messaggio.",
                'AccessDeniedException': "🔒 Accesso negato. Verifica le credenziali AWS.",
                'ResourceNotFoundException': "🔍 Risorsa non trovata. Verifica la configurazione del modello.",
                'ServiceUnavailableException': "🔧 Servizio AWS temporaneamente non disponibile. Riprova tra qualche minuto."
            }
            
            error_data = {
                "type": "error",
                "error_type": "aws_error",
                "error_code": error_code,
                "error": user_messages.get(error_code, f"❌ Errore AWS: {error_message}"),
                "message": error_message,
                "suggestion": "Controlla i log del backend per maggiori dettagli."
            }
            yield f"data: {json.dumps(error_data)}\n\n"
            
        except Exception as e:
            logger.error(f"❌ ERRORE durante streaming: {str(e)}", exc_info=True)
            error_data = {
                "type": "error",
                "error_type": "unknown",
                "error": f"❌ Errore imprevisto: {str(e)}",
                "message": "Si è verificato un errore imprevisto durante l'elaborazione della richiesta.",
                "suggestion": "Controlla i log del backend per maggiori dettagli."
            }
            yield f"data: {json.dumps(error_data)}\n\n"
    
    return StreamingResponse(
        generate_stream(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",  # Disabilita buffering nginx
        }
    )


@app.post("/chat/rag")
async def chat_rag(request: ChatRequest):
    """
    Endpoint per chat con RAG (Retrieval Augmented Generation) usando Knowledge Base
    Combina il recupero di documenti dalla KB con la generazione di Claude
    """
    
    if not knowledge_base_id or not bedrock_agent_runtime:
        raise HTTPException(
            status_code=503, 
            detail="Knowledge Base non configurata. Configura KNOWLEDGE_BASE_ID nel file .env"
        )
    
    async def generate_rag_stream():
        try:
            import asyncio
            
            # Invia metadata iniziale
            metadata = {
                "type": "metadata",
                "knowledge_base_enabled": True,
                "knowledge_base_id": knowledge_base_id,
                "model": bedrock_app.model_id,
                "guardrail_enabled": bedrock_app.guardrail_id is not None,
                "guardrail_note": "Guardrails attivi ma AWS non espone metriche dettagliate per RAG" if bedrock_app.guardrail_id else None
            }
            yield f"data: {json.dumps(metadata)}\n\n"
            
            logger.info(f"🔍 RAG Query: '{request.message[:60]}{'...' if len(request.message) > 60 else ''}'")
            logger.info(f"📚 Knowledge Base: {knowledge_base_id}")
            
            # Per Claude Sonnet 4.5, usa direttamente l'inference profile ID (con prefisso regionale)
            # NON costruire un ARN con foundation-model
            model_arn = bedrock_app.model_id  # es: "eu.anthropic.claude-sonnet-4-5-20250929-v1:0"
            
            logger.info(f"🤖 Model ID: {model_arn}")
            
            # Parametri per retrieve_and_generate
            rag_params = {
                'input': {
                    'text': request.message
                },
                'retrieveAndGenerateConfiguration': {
                    'type': 'KNOWLEDGE_BASE',
                    'knowledgeBaseConfiguration': {
                        'knowledgeBaseId': knowledge_base_id,
                        'modelArn': model_arn,
                        'generationConfiguration': {
                            'inferenceConfig': {
                                'textInferenceConfig': {
                                    'maxTokens': request.max_tokens,
                                    'temperature': 0.7
                                }
                            }
                        }
                    }
                }
            }
            
            # Aggiungi guardrails se configurati
            if bedrock_app.guardrail_id:
                rag_params['retrieveAndGenerateConfiguration']['knowledgeBaseConfiguration']['generationConfiguration']['guardrailConfiguration'] = {
                    'guardrailId': bedrock_app.guardrail_id,
                    'guardrailVersion': bedrock_app.guardrail_version
                }
                logger.info(f"🛡️  Guardrails abilitati: {bedrock_app.guardrail_id} (versione {bedrock_app.guardrail_version})")
            else:
                logger.info("ℹ️  Guardrails NON configurati per questa richiesta RAG")
            
            # Aggiungi system prompt se presente
            if request.system_prompt:
                rag_params['retrieveAndGenerateConfiguration']['knowledgeBaseConfiguration']['generationConfiguration']['promptTemplate'] = {
                    'textPromptTemplate': f"{request.system_prompt}\n\n$search_results$\n\n$query$"
                }
            
            # Usa retrieve_and_generate_stream per streaming nativo
            logger.info("🚀 Chiamata a retrieve_and_generate_stream...")
            response = bedrock_agent_runtime.retrieve_and_generate_stream(**rag_params)
            
            # LOG COMPLETO DELLA RISPOSTA RAG (come per chat/stream)
            logger.info("\n" + "=" * 80)
            logger.info("📡 AWS RAG RESPONSE")
            logger.info("=" * 80)
            
            # Response metadata
            response_metadata = response.get('ResponseMetadata', {})
            logger.info(f"Request ID:     {response_metadata.get('RequestId', 'N/A')}")
            logger.info(f"HTTP Status:    {response_metadata.get('HTTPStatusCode', 'N/A')}")
            logger.info(f"Usage Status RAG:    {response_metadata.get('Usage', response_metadata)}")
            
            # Stream availability
            stream = response.get('stream')
            logger.info(f"Stream:         {'✅ Available' if stream else '❌ Not available'}")
            
            # Response structure
            logger.info(f"Response Keys:  {', '.join(response.keys())}")
            
            # LOG COMPLETO DELLA RISPOSTA (formattato)
            logger.info("\n📄 RESPONSE COMPLETA DA BEDROCK RAG:")
            logger.info("-" * 80)
            logger.info(json.dumps(response, default=str, indent=2))
            logger.info("-" * 80)
            logger.info("=" * 80 + "\n")
            
            # Variabili per tracciare metriche
            full_text = ""
            input_tokens = 0
            output_tokens = 0
            sources = []
            output_text_length = 0
            guardrail_trace = None
            guardrail_metrics = None
            
            # Accumula tutto il testo dei documenti RAG
            rag_context_text = ""
            
            # Processa lo stream
            stream = response.get('stream')
            if stream:
                for event in stream:
                    #event_count += 1
                
                    logger.info(f"  Response Full event: {event}")

                    # Log dell'evento completo per debug
                    #logger.info(f"📊 RAG Event {event_count}: {list(event.keys())}")
                    logger.info(f"   Full event: {json.dumps(event, default=str, indent=2)}")
                    
                    # Output chunk - STRUTTURA per retrieve_and_generate_stream
                    if 'output' in event:
                        output_data = event['output']
                        
                        # Il testo è in 'text' dentro 'output'
                        if 'text' in output_data:
                            text_chunk = output_data['text']
                            full_text += text_chunk
                            output_text_length += len(text_chunk)
                            
                            # Invia il chunk al client
                            content_data = {
                                "type": "content",
                                "text": text_chunk
                            }
                            yield f"data: {json.dumps(content_data)}\n\n"
                            await asyncio.sleep(0)
                    
                    # Citazioni - STRUTTURA per retrieve_and_generate_stream
                    if 'citation' in event:
                        citation = event['citation']
                        
                        # Estrai le retrieved references dalla citazione
                        if 'retrievedReferences' in citation:
                            for reference in citation['retrievedReferences']:
                                location = reference.get('location', {})
                                s3_location = location.get('s3Location', {})
                                content = reference.get('content', {})
                                full_doc_text = content.get('text', '')
                                
                                # Accumula tutto il testo RAG
                                rag_context_text += full_doc_text + "\n\n"
                                
                                sources.append({
                                    'uri': s3_location.get('uri', 'Unknown'),
                                    'text': full_doc_text[:200] + '...',
                                    'full_length': len(full_doc_text)
                                })
                    
                    # Guardrail event
                    if 'guardrail' in event:
                        guardrail_trace = event['guardrail']
                        action = guardrail_trace.get('action', 'NONE')
                        if action == 'INTERVENED':
                            logger.warning("🚫 Guardrail bloccato")
                    
                    # Metadata con token usage
                    if 'metadata' in event:
                        metadata_content = event['metadata']
                        
                        # Usage tokens (AWS fornisce solo output)
                        if 'usage' in metadata_content:
                            usage = metadata_content['usage']
                            output_tokens = usage.get('outputTokens', 0)
                        
                        # Guardrail trace
                        if 'trace' in metadata_content:
                            guardrail_trace = metadata_content['trace'].get('guardrail', {})
            
            # 🎯 CALCOLO TOKEN SEMPLIFICATO: query + RAG context insieme, poi + system prompt
            combined_input = request.message + "\n\n" + rag_context_text
            input_tokens = count_tokens(combined_input)
            
            # System prompt tokens
            system_prompt_tokens = count_tokens(request.system_prompt) if request.system_prompt else 200
            
            # Token totali input
            real_input_tokens = input_tokens + system_prompt_tokens
            
            # Output tokens (fallback se non forniti)
            if output_tokens == 0:
                output_tokens = count_tokens(full_text)
            
            # Aggiungi estimated_tokens ai sources (usa formula semplice per ogni documento)
            for source in sources:
                source['estimated_tokens'] = source['full_length'] // 4
            
            logger.info(f"📊 Token - Input: {real_input_tokens} (query+RAG: {input_tokens}, system: {system_prompt_tokens}), Output: {output_tokens}")
            
            # ✅ CALCOLO GUARDRAILS PER RAG
            # Verifichiamo se abbiamo ricevuto un trace (anche minimale)
            if bedrock_app.guardrail_id:
                # Calcola i costi basati su caratteri e policies attive
                guardrail_cost = pricing_manager.calculate_guardrail_cost(len(combined_input), output_text_length)
                
                # Controlla se il guardrail ha bloccato (da trace, se presente)
                action = 'NONE'
                was_blocked = False
                
                if guardrail_trace:
                    action = guardrail_trace.get('action', 'NONE')
                    # "INTERVENED" significa che il guardrail ha bloccato
                    if action == 'INTERVENED':
                        was_blocked = True
                        logger.info("🚫 GUARDRAIL HA BLOCCATO LA RICHIESTA!")
                    else:
                        logger.info("✅ Guardrail ha approvato la richiesta")
                
                # Crea guardrail_metrics
                guardrail_metrics = {
                    'input_tokens': 0,  # Non disponibile per RAG
                    'output_tokens': 0,  # Non disponibile per RAG
                    'total_tokens': 0,
                    'action': action,
                    'was_blocked': was_blocked,
                    'blocked_policies': [],  # AWS non fornisce dettagli per RAG
                    'input_chars': len(combined_input),
                    'output_chars': output_text_length,
                    'input_text_units': guardrail_cost['input_text_units'],
                    'output_text_units': guardrail_cost['output_text_units'],
                    'num_policies': guardrail_cost['num_active_policies'],
                    'estimated_cost': {
                        'input': guardrail_cost['input_cost'],
                        'output': guardrail_cost['output_cost'],
                        'total': guardrail_cost['total_cost']
                    },
                    'note': 'Stima - AWS fornisce solo action per RAG, non policy dettagliate'
                }
                
                logger.info(f"🛡️  Guardrails - Text Units: {guardrail_cost['input_text_units']+guardrail_cost['output_text_units']}, Policies: {guardrail_cost['num_active_policies']}, Cost: ${guardrail_cost['total_cost']:.6f}, Blocked: {was_blocked}")
            
            # Calcola costi LLM - USA I TOKEN REALI!
            llm_cost = pricing_manager.calculate_llm_cost(real_input_tokens, output_tokens)
            
            logger.info("=" * 80)
            logger.info("💵 CALCOLO COSTI CON TOKEN REALI:")
            logger.info(f"   Input ({real_input_tokens} token):  ${llm_cost['input_cost']:.6f}")
            logger.info(f"   Output ({output_tokens} token): ${llm_cost['output_cost']:.6f}")
            logger.info(f"   ─────────────────────────────────────")
            logger.info(f"   TOTALE LLM:            ${llm_cost['total_cost']:.6f}")
            logger.info("=" * 80)
            
            # Calcola costo totale
            total_cost = llm_cost['total_cost']
            if guardrail_metrics and 'estimated_cost' in guardrail_metrics:
                total_cost += guardrail_metrics['estimated_cost']['total']
            
            # Log finale
            logger.info(f"✅ RAG completato - {len(sources)} docs, {real_input_tokens}+{output_tokens} token, ${total_cost:.6f}")
            
            # Invia metriche finali
            final_data = {
                "type": "done",
                "usage": {
                    "input_tokens": real_input_tokens,
                    "output_tokens": output_tokens,
                    "total_tokens": real_input_tokens + output_tokens,
                    "breakdown": {
                        "query_and_rag_tokens": input_tokens,
                        "system_prompt_tokens": system_prompt_tokens,
                        "rag_docs_count": len(sources),
                        "rag_context_chars": len(rag_context_text)
                    }
                },
                "guardrail_metrics": guardrail_metrics,
                "sources": sources,
                "stop_reason": "end_turn"
            }
            
            yield f"data: {json.dumps(final_data)}\n\n"
            
        except ClientError as e:
            error_code = e.response.get('Error', {}).get('Code', 'Unknown')
            error_message = e.response.get('Error', {}).get('Message', str(e))
            logger.error(f"❌ ERRORE AWS RAG ({error_code}): {error_message}")
            
            error_data = {
                "type": "error",
                "error_type": "aws_error",
                "error_code": error_code,
                "error": f"❌ Errore Knowledge Base: {error_message}",
                "message": error_message
            }
            yield f"data: {json.dumps(error_data)}\n\n"
            
        except Exception as e:
            logger.error(f"❌ ERRORE RAG: {str(e)}", exc_info=True)
            error_data = {
                "type": "error",
                "error_type": "unknown",
                "error": f"❌ Errore RAG: {str(e)}"
            }
            yield f"data: {json.dumps(error_data)}\n\n"
    
    return StreamingResponse(
        generate_rag_stream(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        }
    )


@app.get("/config")
async def get_config():
    """Restituisce la configurazione corrente del backend"""
    return {
        "model_id": bedrock_app.model_id,
        "region": bedrock_app.region_name,
        "guardrail": {
            "enabled": guardrail_id is not None,
            "id": guardrail_id,
            "version": guardrail_version
        },
        "knowledge_base_enabled": knowledge_base_id is not None,
        "knowledge_base_id": knowledge_base_id if knowledge_base_id else None
    }


@app.get("/download-source")
async def download_source(uri: str):
    """
    Scarica un file dalla Knowledge Base S3
    
    Args:
        uri: S3 URI del file (es: s3://bucket/path/file.txt)
    
    Returns:
        File content come StreamingResponse
    """
    try:
        import boto3
        from urllib.parse import urlparse
        import mimetypes
        
        # Parse dell'URI S3
        parsed = urlparse(uri)
        if parsed.scheme != 's3':
            raise HTTPException(status_code=400, detail="URI non valido. Deve essere un URI S3 (s3://...)")
        
        bucket = parsed.netloc
        key = parsed.path.lstrip('/')
        
        logger.info(f"📥 Download richiesto: bucket={bucket}, key={key}")
        
        # Crea client S3
        s3_client = boto3.client('s3')
        
        # Scarica il file da S3
        response = s3_client.get_object(Bucket=bucket, Key=key)
        
        # Determina il content type dal nome del file
        filename = key.split('/')[-1]
        content_type, _ = mimetypes.guess_type(filename)
        if not content_type:
            content_type = 'application/octet-stream'
        
        logger.info(f"✅ File scaricato: {filename} ({content_type})")
        
        # Ritorna il file come streaming response
        return StreamingResponse(
            response['Body'].iter_chunks(),
            media_type=content_type,
            headers={
                'Content-Disposition': f'attachment; filename="{filename}"'
            }
        )
        
    except ClientError as e:
        error_code = e.response.get('Error', {}).get('Code', 'Unknown')
        error_message = e.response.get('Error', {}).get('Message', str(e))
        logger.error(f"❌ Errore S3 ({error_code}): {error_message}")
        
        if error_code == 'NoSuchKey':
            raise HTTPException(status_code=404, detail=f"File non trovato: {uri}")
        elif error_code == 'AccessDenied':
            raise HTTPException(status_code=403, detail="Accesso negato al file S3")
        else:
            raise HTTPException(status_code=500, detail=f"Errore S3: {error_message}")
    
    except Exception as e:
        logger.error(f"❌ Errore generico nel download: {str(e)}")
        raise HTTPException(status_code=500, detail=f"Errore nel download del file: {str(e)}")


@app.get("/test-stream")
async def test_stream():
    """Endpoint di test per verificare che lo streaming funzioni"""
    async def generate():
        import asyncio
        for i in range(10):
            yield f"data: {{'count': {i}, 'text': 'Test {i}'}}\n\n"
            await asyncio.sleep(0.1)  # Simula delay
    
    return StreamingResponse(
        generate(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        }
    )


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)

