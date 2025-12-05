#!/bin/bash

# Script per avviare il backend FastAPI

echo "🚀 Avvio del backend FastAPI..."

# Controlla se siamo nella directory corretta
if [ ! -f "main.py" ]; then
    echo "❌ Errore: main.py non trovato. Esegui questo script dalla directory backend/"
    exit 1
fi

# Controlla se .env esiste nella root
if [ ! -f "../.env" ]; then
    echo "⚠️  File .env non trovato nella directory root"
    echo "Assicurati di aver configurato il file .env con MODEL_ID e GUARDRAIL_ID"
fi

# Attiva l'ambiente virtuale se esiste
if [ -d "../venv" ]; then
    echo "📦 Attivazione ambiente virtuale..."
    source ../venv/bin/activate
fi

# Installa/aggiorna le dipendenze
echo "📥 Installazione dipendenze..."
pip install -r requirements.txt

# Avvia il server
echo "✅ Avvio server su http://localhost:8000"
echo "📚 Documentazione API: http://localhost:8000/docs"
echo ""
python main.py
