#!/bin/bash

echo "════════════════════════════════════════════════════════════════"
echo "  🚀 Claude Sonnet 4.5 Chatbot - Verifica Setup"
echo "════════════════════════════════════════════════════════════════"
echo ""

# Colori
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Contatori
SUCCESS=0
ERRORS=0

# Funzione di verifica
check() {
    if [ $1 -eq 0 ]; then
        echo -e "${GREEN}✅${NC} $2"
        ((SUCCESS++))
    else
        echo -e "${RED}❌${NC} $2"
        ((ERRORS++))
    fi
}

# 1. Verifica Python
echo "📋 Verifiche sistema..."
python3 --version > /dev/null 2>&1
check $? "Python 3 installato"

# 2. Verifica Node.js
node --version > /dev/null 2>&1
check $? "Node.js installato"

# 3. Verifica npm
npm --version > /dev/null 2>&1
check $? "npm installato"

# 4. Verifica file .env
if [ -f ".env" ]; then
    check 0 "File .env presente"
    
    # Verifica contenuto .env
    if grep -q "MODEL_ID=" .env && grep -q "AWS_ACCESS_KEY_ID=" .env; then
        check 0 "File .env configurato"
    else
        check 1 "File .env da configurare con credenziali"
    fi
else
    check 1 "File .env mancante (copia da .env.example)"
fi

# 5. Verifica struttura backend
echo ""
echo "📁 Verifica struttura progetto..."
[ -f "backend/main.py" ]
check $? "Backend: main.py presente"

[ -f "backend/requirements.txt" ]
check $? "Backend: requirements.txt presente"

[ -f "backend/start.sh" ]
check $? "Backend: start.sh presente"

# 6. Verifica struttura frontend
[ -f "frontend/package.json" ]
check $? "Frontend: package.json presente"

[ -d "frontend/src" ]
check $? "Frontend: directory src presente"

[ -f "frontend/src/App.js" ]
check $? "Frontend: App.js presente"

[ -f "frontend/start.sh" ]
check $? "Frontend: start.sh presente"

# 7. Verifica dipendenze backend
echo ""
echo "📦 Verifica dipendenze..."
if [ -d "venv" ] || [ -d ".venv" ]; then
    check 0 "Ambiente virtuale Python presente"
else
    check 1 "Ambiente virtuale Python non trovato (crea con: python3 -m venv venv)"
fi

# 8. Verifica dipendenze frontend
if [ -d "frontend/node_modules" ]; then
    check 0 "Dipendenze frontend installate (node_modules)"
else
    check 1 "Dipendenze frontend non installate (esegui: cd frontend && npm install)"
fi

# Risultato finale
echo ""
echo "════════════════════════════════════════════════════════════════"
echo -e "  ${GREEN}✅ Successi: $SUCCESS${NC}  |  ${RED}❌ Errori: $ERRORS${NC}"
echo "════════════════════════════════════════════════════════════════"
echo ""

if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}🎉 Setup completo! Sei pronto per avviare l'applicazione.${NC}"
    echo ""
    echo "Prossimi passi:"
    echo "  1. Configura il file .env con le tue credenziali AWS"
    echo "  2. Terminale 1: cd backend && ./start.sh"
    echo "  3. Terminale 2: cd frontend && ./start.sh"
    echo "  4. Apri http://localhost:3000 nel browser"
    echo ""
    echo "📚 Documentazione: README.md"
    echo "⚡ Quick Start: QUICKSTART.md"
else
    echo -e "${YELLOW}⚠️  Ci sono $ERRORS problemi da risolvere prima di avviare.${NC}"
    echo ""
    echo "Consulta SETUP_COMPLETE.md per le istruzioni di setup."
fi

echo ""
