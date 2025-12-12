"""
Token Counter Utility
Fornisce funzioni per contare i token usando l'API di AWS Bedrock
"""
import os
import boto3
import logging
from typing import Optional

logger = logging.getLogger(__name__)

# Client Bedrock globale (inizializzato una volta)
_bedrock_client = None
_model_id = None


def _get_bedrock_client():
    """Ottiene il client Bedrock (lazy initialization)"""
    global _bedrock_client, _model_id
    
    if _bedrock_client is None:
        _bedrock_client = boto3.client(
            'bedrock-runtime',
            region_name=os.environ.get('AWS_REGION', 'eu-central-1')
        )
        _model_id = 'anthropic.claude-sonnet-4-5-20250929-v1:0' #os.environ.get('MODEL_ID', 'eu.anthropic.claude-sonnet-4-5-20250929-v1:0')
    
    return _bedrock_client, _model_id


def count_tokens_simple(text: str) -> int:
    """
    Conta i token usando la formula semplice (4 caratteri = 1 token)
    
    Args:
        text: Testo da contare
        
    Returns:
        Numero di token stimati
    """
    if not text:
        return 0
    return len(text) // 4


def count_tokens_bedrock(text: str, model_id: Optional[str] = None) -> int:
    """
    Conta i token usando l'API AWS Bedrock (PRECISO!)
    
    Args:
        text: Testo da contare
        model_id: ID del modello (opzionale, usa quello da env)
        
    Returns:
        Numero di token esatto dal modello
    """
    if not text:
        return 0
    
    try:
        client, default_model_id = _get_bedrock_client()
        model = model_id or default_model_id
        
        # Usa l'API count_tokens di Bedrock
        response = client.count_tokens(
            modelId=model,
            input={
                'converse': {
                    'messages': [{
                        'role': 'user',
                        'content': [{'text': text}]
                    }]
                }
            }
        )
        
        token_count = response.get('inputTokens', 0)
        logger.debug(f"✅ Token contati via Bedrock API: {token_count} per {len(text)} caratteri")
        return token_count
        
    except Exception as e:
        logger.warning(f"⚠️  Errore nel conteggio token via Bedrock API: {e}")
        logger.warning(f"   Fallback a count_tokens_simple")
        return count_tokens_simple(text)


def count_tokens_batch(texts: list[str], model_id: Optional[str] = None) -> list[int]:
    """
    Conta i token per una lista di testi (ottimizzato)
    
    Args:
        texts: Lista di testi da contare
        model_id: ID del modello (opzionale)
        
    Returns:
        Lista di conteggi token
    """
    return [count_tokens_bedrock(text, model_id) for text in texts]


# Funzione di default - USA L'API BEDROCK!
count_tokens = count_tokens_bedrock
