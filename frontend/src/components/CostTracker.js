import React, { useState, useEffect } from 'react';
import './CostTracker.css';

function CostTracker({ costHistory }) {
    const [isExpanded, setIsExpanded] = useState(true);
    const [showGuardrailInfo, setShowGuardrailInfo] = useState(false);
    const [showLlmInfo, setShowLlmInfo] = useState(false);
    const [pricingData, setPricingData] = useState(null);

    // Carica i prezzi dal backend al mount
    useEffect(() => {
        const fetchPricing = async () => {
            try {
                const response = await fetch('/api/pricing');
                if (response.ok) {
                    const data = await response.json();
                    setPricingData(data);
                    console.log('📊 Prezzi caricati dal backend:', data);
                } else {
                    console.error('Errore nel caricamento dei prezzi dal backend');
                }
            } catch (error) {
                console.error('Errore nella chiamata /pricing:', error);
            }
        };

        fetchPricing();
    }, []);    const calculateCost = (usage, guardrailMetrics) => {
        let costs = {
            llm: {
                input: 0,
                output: 0,
                total: 0
            },
            guardrail: {
                input: 0,
                output: 0,
                total: 0
            },
            total: 0
        };

        // Usa i costi pre-calcolati dal backend (già presenti negli eventi SSE)
        if (usage) {
            costs.llm.input = (usage.input_tokens / 1000) * (pricingData?.llm?.prices?.input_tokens || 0.0033);
            costs.llm.output = (usage.output_tokens / 1000) * (pricingData?.llm?.prices?.output_tokens || 0.0165);
            costs.llm.total = costs.llm.input + costs.llm.output;
        }

        if (guardrailMetrics?.estimated_cost) {
            // Il backend ha già calcolato i costi - usali direttamente!
            costs.guardrail.input = guardrailMetrics.estimated_cost.input;
            costs.guardrail.output = guardrailMetrics.estimated_cost.output;
            costs.guardrail.total = guardrailMetrics.estimated_cost.total;
        }

        costs.total = costs.llm.total + costs.guardrail.total;

        return costs;
    };

    const getTotalCosts = () => {
        return costHistory.reduce((acc, entry) => {
            const costs = calculateCost(entry.usage, entry.guardrailMetrics);
            
            // Calcola text units per guardrails
            const inputTextUnits = entry.guardrailMetrics?.input_text_units || 0;
            const outputTextUnits = entry.guardrailMetrics?.output_text_units || 0;
            const totalTextUnits = inputTextUnits + outputTextUnits;
            
            return {
                llm: acc.llm + costs.llm.total,
                guardrail: acc.guardrail + costs.guardrail.total,
                total: acc.total + costs.total,
                tokens: {
                    llm: acc.tokens.llm + (entry.usage?.total_tokens || 0),
                    guardrail: acc.tokens.guardrail + totalTextUnits  // Text units invece di token!
                }
            };
        }, { llm: 0, guardrail: 0, total: 0, tokens: { llm: 0, guardrail: 0 } });
    };

    const totalCosts = getTotalCosts();

    const formatCurrency = (amount) => {
        return `$${amount.toFixed(6)}`;
    };

    const formatTimestamp = (timestamp) => {
        return new Date(timestamp).toLocaleTimeString('it-IT', {
            hour: '2-digit',
            minute: '2-digit',
            second: '2-digit'
        });
    };

    return (
        <>
            <div className={`cost-tracker ${isExpanded ? 'expanded' : 'collapsed'}`}>
                <div className="cost-header" onClick={() => setIsExpanded(!isExpanded)}>
                    <h3>💰 Monitoraggio Costi</h3>
                    <button className="toggle-button">
                        {isExpanded ? '→' : '←'}
                    </button>
                </div>

                {isExpanded && (
                    <div className="cost-content">
                        {/* Riepilogo Totale */}
                        <div className="cost-summary">
                            <h4>📊 Totale Sessione</h4>
                            <div className="summary-grid">
                                <div className="summary-item llm">
                                    <div className="summary-label">
                                        🤖 LLM
                                        <button
                                            className="info-button"
                                            onClick={() => setShowLlmInfo(true)}
                                            title="Informazioni sui prezzi LLM"
                                        >
                                            ℹ️
                                        </button>
                                    </div>
                                    <div className="summary-value">{formatCurrency(totalCosts.llm)}</div>
                                    <div className="summary-tokens">{totalCosts.tokens.llm.toLocaleString()} tokens</div>
                                </div>
                                <div className="summary-item guardrail">
                                    <div className="summary-label">
                                        🛡️ Guardrail
                                        <button
                                            className="info-button"
                                            onClick={() => setShowGuardrailInfo(true)}
                                            title="Informazioni sui prezzi Guardrails"
                                        >
                                            ℹ️
                                        </button>
                                    </div>
                                    <div className="summary-value">{formatCurrency(totalCosts.guardrail)}</div>
                                    <div className="summary-tokens">{Math.round(totalCosts.tokens.guardrail).toLocaleString('it-IT')} text units</div>
                                </div>
                            </div>
                            <div className="summary-total">
                                <span>Totale:</span>
                                <span className="total-value">{formatCurrency(totalCosts.total)}</span>
                            </div>
                            <div className="interaction-count">
                                {costHistory.length} {costHistory.length === 1 ? 'interazione' : 'interazioni'}
                            </div>
                        </div>

                        {/* Storico Interazioni */}
                        <div className="cost-history">
                            <h4>📜 Storico Interazioni</h4>
                            {costHistory.length === 0 ? (
                                <div className="empty-history">
                                    Nessuna interazione ancora
                                </div>
                            ) : (
                                <div className="history-list">
                                    {costHistory.slice().reverse().map((entry, index) => {
                                        const costs = calculateCost(entry.usage, entry.guardrailMetrics);
                                        return (
                                            <div key={costHistory.length - index} className="history-item">
                                                <div className="history-header">
                                                    <span className="history-number">#{costHistory.length - index}</span>
                                                    <span className="history-time">{formatTimestamp(entry.timestamp)}</span>
                                                </div>
                                                <div className="history-message">
                                                    {entry.userMessage.substring(0, 50)}
                                                    {entry.userMessage.length > 50 ? '...' : ''}
                                                </div>
                                                <div className="history-costs">
                                                    <div className="cost-row">
                                                        <span className="cost-label">🤖 LLM:</span>
                                                        <span className="cost-value">{formatCurrency(costs.llm.total)}</span>
                                                    </div>
                                                    {entry.guardrailMetrics && (
                                                        <div className="cost-row">
                                                            <span className="cost-label">🛡️ Guardrail:</span>
                                                            <span className="cost-value">{formatCurrency(costs.guardrail.total)}</span>
                                                        </div>
                                                    )}
                                                    <div className="cost-row total">
                                                        <span className="cost-label">Totale:</span>
                                                        <span className="cost-value">{formatCurrency(costs.total)}</span>
                                                    </div>
                                                </div>
                                                <div className="history-tokens">
                                                    {entry.usage && (
                                                        <span>🤖 LLM: {entry.usage.total_tokens} tokens</span>
                                                    )}
                                                    {entry.guardrailMetrics && (
                                                        <>
                                                            {entry.usage && <span> | </span>}
                                                            <span>🛡️ Guardrails: {Math.round((entry.guardrailMetrics.input_text_units || 0) + (entry.guardrailMetrics.output_text_units || 0))} text units</span>
                                                            {entry.guardrailMetrics.num_policies && (
                                                                <span> ({entry.guardrailMetrics.num_policies} {entry.guardrailMetrics.num_policies === 1 ? 'policy' : 'policies'})</span>
                                                            )}
                                                        </>
                                                    )}
                                                </div>
                                            </div>
                                        );
                                    })}
                                </div>
                            )}
                        </div>
                    </div>
                )}
            </div>

            {/* Modal informativo Guardrails */}
            {showGuardrailInfo && (
                <div className="modal-overlay" onClick={() => setShowGuardrailInfo(false)}>
                    <div className="modal-content" onClick={(e) => e.stopPropagation()}>
                        <div className="modal-header">
                            <h2>🛡️ AWS Bedrock Guardrails - Tariffe</h2>
                            <button className="modal-close" onClick={() => setShowGuardrailInfo(false)}>✕</button>
                        </div>

                        <div className="modal-body">
                            <p><strong>⚠️ Importante:</strong> I Guardrails sono fatturati in base alle <em>unità di testo (text units)</em>, NON ai token!</p>

                            <div className="info-box" style={{marginBottom: '20px', backgroundColor: '#fff3cd', border: '1px solid #ffc107', padding: '15px', borderRadius: '5px'}}>
                                <h4>📊 Text Units vs Token</h4>
                                <ul style={{marginBottom: 0}}>
                                    <li><strong>1 Text Unit = 1.000 caratteri</strong> (non token!)</li>
                                    <li><strong>Paghi PER OGNI policy attiva</strong> (es: 3 policies = 3× il costo)</li>
                                    <li><strong>Paghi sia per input CHE per output</strong></li>
                                </ul>
                            </div>

                            <table className="pricing-table">
                                <thead>
                                    <tr>
                                        <th>Tipo di Guardrail</th>
                                        <th>Prezzo (per 1.000 text units)</th>
                                    </tr>
                                </thead>
                                <tbody>
                                    {pricingData?.guardrails?.active_policies ? (
                                        Object.values(pricingData.guardrails.active_policies).map((policy) => (
                                            <tr key={policy.name}>
                                                <td>{policy.name}</td>
                                                <td>${policy.price_per_1k_text_units.toFixed(2)}</td>
                                            </tr>
                                        ))
                                    ) : (
                                        <tr>
                                            <td colSpan="2">Caricamento prezzi...</td>
                                        </tr>
                                    )}
                                </tbody>
                            </table>

                            <div className="info-box">
                                <h4>� Esempio di Calcolo:</h4>
                                <p><strong>Scenario:</strong> 3 policies attive (Content Filters + Denied Topics + Prompt Attack)</p>
                                <ul>
                                    <li>Input: "Ciao, come stai?" (17 caratteri → <strong>1 text unit</strong>)</li>
                                    <li>Output: "Ciao! Sto bene." (16 caratteri → <strong>1 text unit</strong>)</li>
                                </ul>
                                <p><strong>Calcolo:</strong></p>
                                <code style={{display: 'block', backgroundColor: '#f5f5f5', padding: '10px', borderRadius: '5px', fontSize: '0.9em'}}>
                                    Text Units Totali = 1 (input) + 1 (output) = 2 text units<br/>
                                    Costo per policy = 2 × $0.00015 = $0.00030<br/>
                                    Totale 3 policies = $0.00030 × 3 = $0.00090
                                </code>

                                <p style={{marginTop: '15px'}}><strong>⚠️ Nota Importante:</strong></p>
                                <ul style={{fontSize: '0.9em'}}>
                                    <li>Fino a 1000 caratteri = <strong>1 text unit</strong></li>
                                    <li>Da 1001 a 2000 caratteri = <strong>2 text units</strong></li>
                                    <li>Da 2001 a 3000 caratteri = <strong>3 text units</strong></li>
                                    <li>5600 caratteri = <strong>6 text units</strong> (arrotondamento per eccesso)</li>
                                </ul>

                                <p className="note" style={{marginTop: '15px'}}>
                                    <strong>Fonte:</strong> <em>"A text unit can contain up to 1000 characters. If a text input is more than 1000 characters, it is processed as multiple text units."</em> - AWS Documentation<br/>
                                    Per informazioni ufficiali, consulta la <a href="https://aws.amazon.com/bedrock/pricing/" target="_blank" rel="noopener noreferrer">
                                        pagina dei prezzi AWS Bedrock
                                    </a>.
                                </p>
                            </div>
                        </div>
                    </div>
                </div>
            )}

            {/* Modal informativo LLM */}
            {showLlmInfo && (
                <div className="modal-overlay" onClick={() => setShowLlmInfo(false)}>
                    <div className="modal-content" onClick={(e) => e.stopPropagation()}>
                        <div className="modal-header">
                            <h2>🤖 AWS Bedrock - Tariffe Claude Sonnet 4.5</h2>
                            <button className="modal-close" onClick={() => setShowLlmInfo(false)}>✕</button>
                        </div>

                        <div className="modal-body">
                            <p><strong>Modello:</strong> Claude Sonnet 4.5 (Anthropic)</p>

                            <table className="pricing-table">
                                <thead>
                                    <tr>
                                        <th>Tipo di Utilizzo</th>
                                        <th>Prezzo (per 1.000 tokens)</th>
                                    </tr>
                                </thead>
                                <tbody>
                                    <tr>
                                        <td>Input Tokens</td>
                                        <td>${pricingData?.llm?.prices?.input_tokens?.toFixed(4) || '0.0033'}</td>
                                    </tr>
                                    <tr>
                                        <td>Output Tokens</td>
                                        <td>${pricingData?.llm?.prices?.output_tokens?.toFixed(4) || '0.0165'}</td>
                                    </tr>
                                </tbody>
                            </table>

                            <div className="info-box">
                                <h4>📝 Informazioni sui prezzi:</h4>
                                <ul>
                                    <li><strong>Input tokens:</strong> Token inviati al modello (prompt dell'utente)</li>
                                    <li><strong>Output tokens:</strong> Token generati dal modello (risposta)</li>
                                </ul>

                                <p className="note">
                                    <strong>Nota:</strong> I prezzi sono caricati dinamicamente dal backend.
                                    Per informazioni complete su tutti i modelli e le opzioni di pricing,
                                    consulta la <a href="https://aws.amazon.com/bedrock/pricing/" target="_blank" rel="noopener noreferrer">
                                        pagina ufficiale dei prezzi AWS Bedrock
                                    </a>.
                                </p>
                            </div>
                        </div>
                    </div>
                </div>
            )}
        </>
    );
}

export default CostTracker;
