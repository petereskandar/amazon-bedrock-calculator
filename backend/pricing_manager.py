"""
Pricing Manager per AWS Bedrock
Gestisce i prezzi di LLM e Guardrails da file di configurazione JSON
"""

import json
import math
import os
from typing import Dict, Any

# Path al file di configurazione prezzi
PRICING_CONFIG_PATH = os.path.join(os.path.dirname(__file__), 'pricing_config.json')


class PricingManager:
    """Gestisce i prezzi e i calcoli dei costi per LLM e Guardrails"""
    
    def __init__(self, config_path: str = PRICING_CONFIG_PATH):
        """
        Inizializza il pricing manager caricando la configurazione
        
        Args:
            config_path: Path al file JSON di configurazione prezzi
        """
        self.config_path = config_path
        self.config = self._load_config()
    
    def _load_config(self) -> Dict[str, Any]:
        """Carica il file di configurazione JSON"""
        try:
            with open(self.config_path, 'r', encoding='utf-8') as f:
                return json.load(f)
        except FileNotFoundError:
            raise FileNotFoundError(f"File di configurazione prezzi non trovato: {self.config_path}")
        except json.JSONDecodeError as e:
            raise ValueError(f"Errore nel parsing del file JSON: {e}")
    
    def reload_config(self):
        """Ricarica la configurazione dal file (utile per hot-reload)"""
        self.config = self._load_config()
    
    # ========== LLM PRICING ==========
    
    def get_llm_prices(self) -> Dict[str, float]:
        """Ritorna i prezzi del modello LLM"""
        return self.config['llm']['prices']
    
    def calculate_llm_cost(self, input_tokens: int, output_tokens: int) -> Dict[str, Any]:
        """
        Calcola il costo del modello LLM
        
        Args:
            input_tokens: Numero di token in input
            output_tokens: Numero di token in output
            
        Returns:
            Dict con breakdown dei costi LLM
        """
        prices = self.get_llm_prices()
        
        input_cost = (input_tokens / 1000) * prices['input_tokens']
        output_cost = (output_tokens / 1000) * prices['output_tokens']
        total_cost = input_cost + output_cost
        
        return {
            'input_tokens': input_tokens,
            'output_tokens': output_tokens,
            'total_tokens': input_tokens + output_tokens,
            'input_cost': input_cost,
            'output_cost': output_cost,
            'total_cost': total_cost,
            'prices_used': {
                'input': prices['input_tokens'],
                'output': prices['output_tokens']
            }
        }
    
    # ========== GUARDRAILS PRICING ==========
    
    def get_active_guardrail_policies(self) -> Dict[str, Any]:
        """Ritorna le policies dei guardrails attive"""
        policies = self.config['guardrails']['policies']
        return {
            name: details 
            for name, details in policies.items() 
            if details.get('enabled', False)
        }
    
    def get_guardrail_prices(self) -> Dict[str, float]:
        """Ritorna i prezzi di tutte le policies guardrails"""
        policies = self.config['guardrails']['policies']
        return {
            name: details['price_per_1k_text_units'] 
            for name, details in policies.items()
        }
    
    def calculate_text_units(self, text_length: int) -> int:
        """
        Calcola le text units usando ceiling (arrotondamento per eccesso)
        
        Args:
            text_length: Numero di caratteri
            
        Returns:
            Numero di text units (ceiling di caratteri/1000)
        """
        if text_length == 0:
            return 0
        return math.ceil(text_length / 1000)
    
    def calculate_guardrail_cost(self, input_chars: int, output_chars: int) -> Dict[str, Any]:
        """
        Calcola il costo dei Guardrails
        
        Args:
            input_chars: Numero di caratteri dell'input
            output_chars: Numero di caratteri dell'output
            
        Returns:
            Dict con breakdown dei costi Guardrails
        """
        active_policies = self.get_active_guardrail_policies()
        
        # Calcola text units con ceiling
        input_text_units = self.calculate_text_units(input_chars)
        output_text_units = self.calculate_text_units(output_chars)
        total_text_units = input_text_units + output_text_units
        
        # Calcola costo totale per tutte le policies attive
        input_cost = 0.0
        output_cost = 0.0
        
        for policy_name, policy_details in active_policies.items():
            price_per_1k = policy_details['price_per_1k_text_units']
            input_cost += input_text_units * (price_per_1k / 1000)
            output_cost += output_text_units * (price_per_1k / 1000)
        
        total_cost = input_cost + output_cost
        
        return {
            'input_chars': input_chars,
            'output_chars': output_chars,
            'input_text_units': input_text_units,
            'output_text_units': output_text_units,
            'total_text_units': total_text_units,
            'input_cost': input_cost,
            'output_cost': output_cost,
            'total_cost': total_cost,
            'active_policies': list(active_policies.keys()),
            'num_active_policies': len(active_policies),
            'prices_used': {
                name: details['price_per_1k_text_units'] 
                for name, details in active_policies.items()
            }
        }
    
    # ========== CALCOLO TOTALE ==========
    
    def calculate_total_cost(
        self, 
        input_tokens: int, 
        output_tokens: int,
        input_chars: int,
        output_chars: int
    ) -> Dict[str, Any]:
        """
        Calcola il costo totale (LLM + Guardrails)
        
        Args:
            input_tokens: Token in input (per LLM)
            output_tokens: Token in output (per LLM)
            input_chars: Caratteri in input (per Guardrails)
            output_chars: Caratteri in output (per Guardrails)
            
        Returns:
            Dict con breakdown completo di tutti i costi
        """
        llm_cost = self.calculate_llm_cost(input_tokens, output_tokens)
        guardrail_cost = self.calculate_guardrail_cost(input_chars, output_chars)
        
        total = llm_cost['total_cost'] + guardrail_cost['total_cost']
        
        return {
            'llm': llm_cost,
            'guardrails': guardrail_cost,
            'total_cost': total,
            'currency': self.config['currency']
        }
    
    # ========== INFO & CONFIG ==========
    
    def get_pricing_info(self) -> Dict[str, Any]:
        """Ritorna tutte le informazioni sui prezzi per il frontend"""
        return {
            'version': self.config.get('version', '1.0.0'),
            'last_updated': self.config.get('last_updated'),
            'currency': self.config['currency'],
            'llm': {
                'model_name': self.config['llm']['model_name'],
                'model_id': self.config['llm']['model_id'],
                'pricing_unit': self.config['llm']['pricing_unit'],
                'prices': self.get_llm_prices()
            },
            'guardrails': {
                'pricing_unit': self.config['guardrails']['pricing_unit'],
                'note': self.config['guardrails'].get('note'),
                'all_policies': self.config['guardrails']['policies'],
                'active_policies': self.get_active_guardrail_policies(),
                'prices': self.get_guardrail_prices()
            }
        }


# Istanza globale del pricing manager
pricing_manager = PricingManager()


# Funzioni di convenienza per backward compatibility
def get_llm_prices():
    """Ritorna i prezzi LLM"""
    return pricing_manager.get_llm_prices()


def calculate_llm_cost(input_tokens: int, output_tokens: int):
    """Calcola costo LLM"""
    return pricing_manager.calculate_llm_cost(input_tokens, output_tokens)


def calculate_guardrail_cost(input_chars: int, output_chars: int):
    """Calcola costo Guardrails"""
    return pricing_manager.calculate_guardrail_cost(input_chars, output_chars)


def calculate_total_cost(input_tokens: int, output_tokens: int, input_chars: int, output_chars: int):
    """Calcola costo totale"""
    return pricing_manager.calculate_total_cost(input_tokens, output_tokens, input_chars, output_chars)


def get_pricing_info():
    """Ritorna info complete sui prezzi"""
    return pricing_manager.get_pricing_info()


if __name__ == "__main__":
    # Test del pricing manager
    print("=" * 80)
    print("💰 PRICING MANAGER TEST")
    print("=" * 80)
    
    # Test LLM cost
    print("\n📊 TEST COSTO LLM:")
    llm_result = calculate_llm_cost(input_tokens=1000, output_tokens=500)
    print(json.dumps(llm_result, indent=2))
    
    # Test Guardrail cost
    print("\n🛡️  TEST COSTO GUARDRAILS:")
    guardrail_result = calculate_guardrail_cost(input_chars=45, output_chars=677)
    print(json.dumps(guardrail_result, indent=2))
    
    # Test costo totale
    print("\n💵 TEST COSTO TOTALE:")
    total_result = calculate_total_cost(
        input_tokens=1000, 
        output_tokens=500,
        input_chars=45,
        output_chars=677
    )
    print(json.dumps(total_result, indent=2))
    
    # Info prezzi
    print("\n📋 INFO PREZZI COMPLETA:")
    info = get_pricing_info()
    print(json.dumps(info, indent=2))
