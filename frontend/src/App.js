import React, { useState, useRef, useEffect } from 'react';
import './App.css';
import ChatMessage from './components/ChatMessage';
import CostTracker from './components/CostTracker';

// API calls usano path relativi che funzionano sia in locale (via proxy) che in AWS (via ALB)
// In locale: /api/* viene proxy-ato a http://localhost:8000/api/* (configurato in package.json)
// In AWS: /api/* viene instradato dall'ALB al backend service

function App() {
    const [messages, setMessages] = useState([]);
    const [inputMessage, setInputMessage] = useState('');
    const [isLoading, setIsLoading] = useState(false);
    const [costHistory, setCostHistory] = useState([]);
    const [config, setConfig] = useState(null);
    const [useRAG, setUseRAG] = useState(false);
    const messagesEndRef = useRef(null);
    const [streamingMessage, setStreamingMessage] = useState('');
    const [showQRCode, setShowQRCode] = useState(false);

    // Carica la configurazione all'avvio
    useEffect(() => {
        fetch('/api/config')
            .then(res => res.json())
            .then(data => setConfig(data))
            .catch(err => console.error('Errore nel caricare la config:', err));
    }, []);

    // Auto-scroll ai nuovi messaggi
    const scrollToBottom = () => {
        messagesEndRef.current?.scrollIntoView({ behavior: 'smooth' });
    };

    useEffect(() => {
        scrollToBottom();
    }, [messages, streamingMessage]);

    const handleSendMessage = async () => {
        if (!inputMessage.trim() || isLoading) return;

        const userMessage = {
            role: 'user',
            content: inputMessage,
            timestamp: new Date()
        };

        setMessages(prev => [...prev, userMessage]);
        setInputMessage('');
        setIsLoading(true);
        setStreamingMessage('');

        try {
            // Scegli endpoint in base a useRAG
            const endpoint = useRAG ? '/api/chat/rag' : '/api/chat/stream';
            
            const response = await fetch(endpoint, {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                },
                body: JSON.stringify({
                    message: inputMessage,
                    max_tokens: 2048
                })
            });

            if (!response.ok) {
                throw new Error('Errore nella richiesta');
            }

            const reader = response.body.getReader();
            const decoder = new TextDecoder();
            let assistantText = '';
            let usage = null;
            let guardrailMetrics = null;
            let sources = null;
            let isError = false; // Track se c'è stato un errore
            let buffer = ''; // Buffer per accumulare chunk incompleti

            while (true) {
                const { done, value } = await reader.read();
                if (done) break;

                // Aggiungi chunk al buffer
                buffer += decoder.decode(value, { stream: true });
                
                // Split per eventi completi (terminano con \n\n)
                const events = buffer.split('\n\n');
                
                // L'ultimo elemento potrebbe essere incompleto, tienilo nel buffer
                buffer = events.pop() || '';
                
                // Processa ogni evento completo
                for (const event of events) {
                    const lines = event.split('\n');
                    
                    for (const line of lines) {
                        if (line.startsWith('data: ')) {
                            const jsonStr = line.substring(6).trim();
                            if (!jsonStr) continue; // Skip righe vuote
                            
                            try {
                                const data = JSON.parse(jsonStr);

                            if (data.type === 'content') {
                                assistantText += data.text;
                                setStreamingMessage(assistantText);
                                console.log('Stream chunk:', data.text); // Debug
                            } else if (data.type === 'done') {
                                usage = data.usage;
                                guardrailMetrics = data.guardrail_metrics;
                                sources = data.sources; // Fonti dalla Knowledge Base
                                console.log('✅ Stream done - usage:', usage);
                                console.log('🛡️ Stream done - guardrailMetrics:', guardrailMetrics);
                                console.log('📚 Stream done - sources:', sources);
                                if (guardrailMetrics) {
                                    console.log('🔍 was_blocked:', guardrailMetrics.was_blocked);
                                    console.log('🔍 blocked_policies:', guardrailMetrics.blocked_policies);
                                }
                            } else if (data.type === 'error') {
                                console.error('❌ Errore dallo stream:', data);
                                
                                // Crea un messaggio di errore formattato per l'utente
                                let errorMessage = '';
                                
                                if (data.error_type === 'timeout') {
                                    errorMessage = `${data.error}\n\n${data.message}\n\n💡 ${data.suggestion}`;
                                } else if (data.error_type === 'aws_error') {
                                    errorMessage = `${data.error}\n\n📋 Codice errore: ${data.error_code}\n\n💡 ${data.suggestion}`;
                                } else {
                                    errorMessage = `${data.error}\n\n💡 ${data.suggestion || 'Riprova o contatta il supporto.'}`;
                                }
                                
                                // Interrompi lo streaming e mostra l'errore
                                assistantText = errorMessage;
                                
                                // Marca come errore per styling diverso
                                isError = true;
                            } else if (data.type === 'metadata') {
                                console.log('Stream metadata:', data); // Debug
                            }
                        } catch (e) {
                            console.error('Errore nel parsing JSON:', e, 'JSON string:', jsonStr);
                        }
                    }
                }
                }
            }

            // Aggiungi il messaggio dell'assistente
            const assistantMessage = {
                role: 'assistant',
                content: assistantText,
                timestamp: new Date(),
                usage: usage,
                guardrailMetrics: guardrailMetrics,
                sources: sources, // Fonti dalla Knowledge Base (se disponibili)
                isError: isError // Flag per messaggi di errore
            };

            console.log('🎯 CREATING assistantMessage:');
            console.log('   - guardrailMetrics:', guardrailMetrics);
            console.log('   - sources:', sources);
            console.log('   - was_blocked:', guardrailMetrics?.was_blocked);
            console.log('   - blocked_policies:', guardrailMetrics?.blocked_policies);
            console.log('   - Full message object:', assistantMessage);

            setMessages(prev => [...prev, assistantMessage]);
            setStreamingMessage('');

            // Aggiungi alla cronologia dei costi
            if (usage) {
                const costEntry = {
                    timestamp: new Date(),
                    userMessage: inputMessage,
                    usage: usage,
                    guardrailMetrics: guardrailMetrics
                };
                setCostHistory(prev => [...prev, costEntry]);
            }

        } catch (error) {
            console.error('Errore:', error);
            const errorMessage = {
                role: 'assistant',
                content: '❌ Si è verificato un errore. Riprova.',
                timestamp: new Date(),
                isError: true
            };
            setMessages(prev => [...prev, errorMessage]);
            setStreamingMessage('');
        } finally {
            setIsLoading(false);
        }
    };

    const handleKeyPress = (e) => {
        if (e.key === 'Enter' && !e.shiftKey) {
            e.preventDefault();
            handleSendMessage();
        }
    };

    const clearChat = () => {
        setMessages([]);
        setCostHistory([]);
        setStreamingMessage('');
    };

    return (
        <div className="App">
            <div className="app-container">
                {/* Chat Area */}
                <div className="chat-container">
                    {/* Header */}
                    <div className="chat-header">
                        <div className="header-content">
                            <h1>🤖 HCT Chatbot</h1>
                            {config && (
                                <div className="config-info">
                                    <span className="model-badge">
                                        {config.model_id.includes('sonnet-4-5') ? 'Claude Sonnet 4.5' : 'Claude'}
                                    </span>
                                    {config.guardrail.enabled && (
                                        <span className="guardrail-badge">🛡️ Guardrail</span>
                                    )}
                                    {config.knowledge_base_enabled && (
                                        <label className="rag-toggle">
                                            <input
                                                type="checkbox"
                                                checked={useRAG}
                                                onChange={(e) => setUseRAG(e.target.checked)}
                                            />
                                            <span className="rag-label">📚 Knowledge Base</span>
                                        </label>
                                    )}
                                </div>
                            )}
                        </div>
                        <div className="header-actions">
                            <button 
                                onClick={() => setShowQRCode(!showQRCode)} 
                                className="qr-button"
                                title="Mostra QR Code per accesso rapido"
                            >
                                📱 QR Code
                            </button>
                            <button onClick={clearChat} className="clear-button">
                                🗑️ Cancella Chat
                            </button>
                        </div>
                    </div>
                    
                    {/* QR Code Modal */}
                    {showQRCode && (
                        <div className="qr-modal-overlay" onClick={() => setShowQRCode(false)}>
                            <div className="qr-modal-content" onClick={(e) => e.stopPropagation()}>
                                <div className="qr-modal-header">
                                    <h3>📱 Accesso Rapido</h3>
                                    <button 
                                        className="qr-modal-close" 
                                        onClick={() => setShowQRCode(false)}
                                    >
                                        ✕
                                    </button>
                                </div>
                                <div className="qr-modal-body">
                                    <img 
                                        src="/img/chatbot_qr.png" 
                                        alt="QR Code per accesso rapido al chatbot" 
                                        className="qr-code-image"
                                    />
                                    <p className="qr-instructions">
                                        Scansiona questo QR code con il tuo smartphone per accedere rapidamente al chatbot
                                    </p>
                                </div>
                            </div>
                        </div>
                    )}

                    {/* Messages Area */}
                    <div className="messages-container">
                        {messages.length === 0 && !streamingMessage && (
                            <div className="welcome-message">
                                <h2>👋 Benvenuto!</h2>
                                <p>Inizia una conversazione con Claude Sonnet 4.5</p>
                                <div className="suggestions">
                                    <button onClick={() => setInputMessage("Spiegami cos'è l'intelligenza artificiale")}>
                                        💡 Cos'è l'AI?
                                    </button>
                                    <button onClick={() => setInputMessage("Scrivimi una storia breve")}>
                                        📖 Scrivi una storia
                                    </button>
                                    <button onClick={() => setInputMessage("Dammi consigli di programmazione")}>
                                        💻 Consigli di coding
                                    </button>
                                </div>
                            </div>
                        )}

                        {messages.map((message, index) => (
                            <ChatMessage key={index} message={message} />
                        ))}

                        {streamingMessage && (
                            <ChatMessage
                                message={{
                                    role: 'assistant',
                                    content: streamingMessage,
                                    timestamp: new Date(),
                                    isStreaming: true
                                }}
                            />
                        )}

                        <div ref={messagesEndRef} />
                    </div>

                    {/* Input Area */}
                    <div className="input-container">
                        <textarea
                            value={inputMessage}
                            onChange={(e) => setInputMessage(e.target.value)}
                            onKeyPress={handleKeyPress}
                            placeholder="Scrivi il tuo messaggio..."
                            disabled={isLoading}
                            rows="3"
                        />
                        <button
                            onClick={handleSendMessage}
                            disabled={isLoading || !inputMessage.trim()}
                            className="send-button"
                        >
                            {isLoading ? '⏳' : '📤'} {isLoading ? 'Invio...' : 'Invia'}
                        </button>
                    </div>
                </div>

                {/* Cost Tracker Sidebar */}
                <CostTracker costHistory={costHistory} />
            </div>
        </div>
    );
}

export default App;
