import React from 'react';
import ReactMarkdown from 'react-markdown';
import remarkGfm from 'remark-gfm';
import './ChatMessage.css';

function ChatMessage({ message }) {
    const isUser = message.role === 'user';
    const isError = message.isError || false;

    const formatTimestamp = (timestamp) => {
        return new Date(timestamp).toLocaleTimeString('it-IT', {
            hour: '2-digit',
            minute: '2-digit'
        });
    };

    return (
        <div className={`message ${isUser ? 'user-message' : 'assistant-message'} ${isError ? 'error-message' : ''}`}>
            <div className="message-content">
                <div className="message-header">
                    <span className="message-role">
                        {isUser ? '👤 Tu' : isError ? '⚠️ Errore' : '🤖 Claude'}
                    </span>
                    <span className="message-time">{formatTimestamp(message.timestamp)}</span>
                </div>
                <div className="message-text" style={isError ? { whiteSpace: 'pre-wrap' } : {}}>
                    {isError || isUser ? (
                        // Per errori e messaggi utente, usa testo semplice
                        <>
                            {message.content}
                            {message.isStreaming && <span className="cursor-blink">▊</span>}
                        </>
                    ) : (
                        // Per risposte di Claude, usa Markdown formattato
                        <div className="markdown-body">
                            <ReactMarkdown 
                                remarkPlugins={[remarkGfm]}
                            >
                                {message.content}
                            </ReactMarkdown>
                            {message.isStreaming && <span className="cursor-blink">▊</span>}
                        </div>
                    )}
                </div>
                {message.usage && !message.isStreaming && (
                    <div className="message-metadata">
                        <div className="token-info">
                            <span className="token-badge">
                                🤖 {message.usage.total_tokens} tokens
                            </span>
                            <span className="token-details">
                                (↑ {message.usage.input_tokens} / ↓ {message.usage.output_tokens})
                            </span>
                        </div>
                        {message.guardrailMetrics && (
                            <div className="guardrail-info">
                                <span className="guardrail-badge-small">
                                    🛡️ {Math.round((message.guardrailMetrics.input_text_units || 0) + (message.guardrailMetrics.output_text_units || 0))} text units
                                </span>
                                {message.guardrailMetrics.num_policies && (
                                    <span className="guardrail-policies">
                                        ({message.guardrailMetrics.num_policies} {message.guardrailMetrics.num_policies === 1 ? 'policy' : 'policies'})
                                    </span>
                                )}
                                {message.guardrailMetrics.was_blocked ? (
                                    <>
                                        <span className="guardrail-blocked" title="Il contenuto è stato bloccato dai guardrail">
                                            🚫 BLOCCATO
                                        </span>
                                        {message.guardrailMetrics.blocked_policies && message.guardrailMetrics.blocked_policies.length > 0 && (
                                            <div className="blocked-policies-list">
                                                <span className="blocked-label">Motivo:</span>
                                                {message.guardrailMetrics.blocked_policies.map((policy, idx) => (
                                                    <span key={idx} className="blocked-policy-item">
                                                        {policy.type}{policy.name ? `: ${policy.name}` : ''}
                                                        {policy.confidence ? ` (${policy.confidence})` : ''}
                                                    </span>
                                                ))}
                                            </div>
                                        )}
                                    </>
                                ) : (
                                    <span className="guardrail-approved" title="Contenuto approvato">
                                        ✅ Approvato
                                    </span>
                                )}
                            </div>
                        )}
                    </div>
                )}
                {message.sources && message.sources.length > 0 && (
                    <div className="sources-section">
                        <div className="sources-header">📚 Fonti dalla Knowledge Base:</div>
                        <div className="sources-list">
                            {message.sources.map((source, idx) => {
                                const handleUriClick = (e) => {
                                    e.preventDefault();
                                    // Copia l'URI negli appunti
                                    navigator.clipboard.writeText(source.uri).then(() => {
                                        console.log('✅ URI copiato negli appunti:', source.uri);
                                        // Opzionale: mostra un feedback visivo
                                        e.target.style.backgroundColor = '#10b981';
                                        setTimeout(() => {
                                            e.target.style.backgroundColor = '';
                                        }, 300);
                                    }).catch(err => {
                                        console.error('❌ Errore nella copia:', err);
                                    });
                                };

                                const handleDownload = async (e) => {
                                    e.preventDefault();
                                    try {
                                        const filename = source.uri.split('/').pop();
                                        const isReadme = filename.toLowerCase().includes('readme');
                                        
                                        if (isReadme) {
                                            // Per i README: apri in una nuova tab
                                            console.log('� Apertura README in nuova tab:', filename);
                                            
                                            const response = await fetch(`/api/download-source?uri=${encodeURIComponent(source.uri)}`);
                                            
                                            if (!response.ok) {
                                                throw new Error(`Errore HTTP: ${response.status}`);
                                            }
                                            
                                            // Ottieni il contenuto come testo
                                            const text = await response.text();
                                            
                                            // Crea una nuova finestra con il contenuto
                                            const newWindow = window.open('', '_blank');
                                            newWindow.document.write(`
                                                <!DOCTYPE html>
                                                <html>
                                                <head>
                                                    <title>${filename}</title>
                                                    <style>
                                                        body {
                                                            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Arial, sans-serif;
                                                            max-width: 900px;
                                                            margin: 40px auto;
                                                            padding: 20px;
                                                            line-height: 1.6;
                                                            background: #f5f5f5;
                                                        }
                                                        pre {
                                                            background: #1e1e1e;
                                                            color: #d4d4d4;
                                                            padding: 20px;
                                                            border-radius: 8px;
                                                            overflow-x: auto;
                                                            white-space: pre-wrap;
                                                            word-wrap: break-word;
                                                        }
                                                        h1 {
                                                            color: #2563eb;
                                                            border-bottom: 3px solid #2563eb;
                                                            padding-bottom: 10px;
                                                        }
                                                    </style>
                                                </head>
                                                <body>
                                                    <h1>📄 ${filename}</h1>
                                                    <pre>${text.replace(/</g, '&lt;').replace(/>/g, '&gt;')}</pre>
                                                </body>
                                                </html>
                                            `);
                                            newWindow.document.close();
                                            
                                            console.log('✅ README aperto in nuova tab');
                                        } else {
                                            // Per altri file: scarica normalmente
                                            console.log('📥 Download iniziato:', filename);
                                            
                                            const response = await fetch(`/api/download-source?uri=${encodeURIComponent(source.uri)}`);
                                            
                                            if (!response.ok) {
                                                throw new Error(`Errore HTTP: ${response.status}`);
                                            }
                                            
                                            // Ottieni il blob dal response
                                            const blob = await response.blob();
                                            
                                            // Crea un URL temporaneo per il blob
                                            const url = window.URL.createObjectURL(blob);
                                            
                                            // Crea un link temporaneo e simula il click
                                            const a = document.createElement('a');
                                            a.href = url;
                                            a.download = filename;
                                            document.body.appendChild(a);
                                            a.click();
                                            
                                            // Cleanup
                                            document.body.removeChild(a);
                                            window.URL.revokeObjectURL(url);
                                            
                                            console.log('✅ Download completato:', filename);
                                        }
                                    } catch (error) {
                                        console.error('❌ Errore:', error);
                                        alert(`Errore: ${error.message}`);
                                    }
                                };

                                const filename = source.uri.split('/').pop();
                                const isReadme = filename.toLowerCase().includes('readme');

                                return (
                                    <div key={idx} className="source-item">
                                        <div className="source-uri">
                                            {isReadme ? (
                                                // README come testo semplice
                                                <>
                                                    📄 <span className="source-filename">{filename}</span>
                                                </>
                                            ) : (
                                                // Altri file con link cliccabile
                                                <>
                                                    📄 <a 
                                                        href={source.uri} 
                                                        onClick={handleUriClick}
                                                        title={`Clicca per copiare: ${source.uri}`}
                                                        className="source-link"
                                                    >
                                                        {filename}
                                                    </a>
                                                </>
                                            )}
                                            <button
                                                onClick={handleDownload}
                                                className="source-download-btn"
                                                title={isReadme ? "Apri in una nuova tab" : "Scarica il file"}
                                            >
                                                {isReadme ? '📖' : '⬇️'}
                                            </button>
                                        </div>
                                        <div className="source-text">{source.text}</div>
                                    </div>
                                );
                            })}
                        </div>
                    </div>
                )}
                {message.isError && (
                    <div className="error-badge">Errore</div>
                )}
            </div>
        </div>
    );
}

export default ChatMessage;
