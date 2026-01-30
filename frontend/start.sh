#!/bin/bash

# Script per avviare il frontend React

echo "🚀 Avvio del frontend React..."

# Controlla se siamo nella directory corretta
if [ ! -f "package.json" ]; then
    echo "❌ Errore: package.json non trovato. Esegui questo script dalla directory frontend/"
    exit 1
fi

# Installa le dipendenze se node_modules non esiste
if [ ! -d "node_modules" ]; then
    echo "📥 Installazione dipendenze npm..."
    npm install
fi

# Avvia il server di sviluppo
echo "✅ Avvio server su http://localhost:3000"
echo ""
npm start
