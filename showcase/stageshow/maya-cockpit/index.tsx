import { Stage, type Act } from '../../kit'
import './maya.css'

type S = {
  activeTab: string
  paused: boolean
  battery: string
  coolant: string
  oil: string
  copilotResponse: string
}

const initial: S = {
  activeTab: 'overview',
  paused: false,
  battery: '14.1 V',
  coolant: '90 °C',
  oil: '96 °C',
  copilotResponse: 'Maya Copilot active. Passive diagnostic observer on MQB CAN bus.'
}

async function script(a: Act<S>) {
  await a.wait(1000)
  
  // 1. Navigate to Live Data
  await a.move('[data-target="nav-live"]')
  await a.wait(400)
  await a.click()
  a.put({ activeTab: 'liveData' })

  // 2. Pause live frame stream
  await a.wait(1200)
  await a.move('[data-target="btn-pause"]')
  await a.wait(400)
  await a.click()
  a.put({ paused: true })

  // 3. Return to Overview and observe live telemetry update
  await a.wait(1200)
  await a.move('[data-target="nav-overview"]')
  await a.wait(400)
  await a.click()
  a.put({ activeTab: 'overview', battery: '14.2 V', coolant: '92 °C', oil: '97 °C' })

  // 4. Query Copilot for ECU status
  await a.wait(1000)
  await a.move('[data-target="copilot-input"]')
  await a.wait(500)
  a.put({ copilotResponse: 'DTC scan verified: Zero faults active across Simos 18.1 ECM, DQ200 TCM, and ESC MK100.' })

  await a.wait(3000)
  // Reset loop cleanly
  a.put(initial)
}

export default function MayaCockpitDemo() {
  return (
    <Stage
      width={860}
      height={560}
      initial={initial}
      script={script}
      className="maya-stage"
    >
      {(s: S) => (
        <div className="maya-window">
          {/* Header */}
          <div className="maya-header">
            <div className="maya-traffic-lights">
              <div className="maya-light" style={{ background: '#FF5F56' }} />
              <div className="maya-light" style={{ background: '#FFBD2E' }} />
              <div className="maya-light" style={{ background: '#27C93F' }} />
            </div>

            <span className="maya-title">Škoda Octavia 5E · 1.8 TSI MQB</span>

            <div className="maya-search">
              <span>🔍</span>
              <span>Search diagnostics, DTCs, CAN IDs...</span>
              <span style={{ marginLeft: 'auto', opacity: 0.6 }}>⌘K</span>
            </div>

            <div className="maya-status" style={{ marginLeft: 'auto' }}>
              <div className="maya-status-dot" />
              <span>Observer · TX disabled · Tripwire active</span>
            </div>
          </div>

          {/* Body */}
          <div className="maya-body">
            {/* Sidebar */}
            <div className="maya-sidebar">
              <div style={{ padding: '4px 8px 10px', fontSize: '11px', fontWeight: 600, color: '#D4AF37' }}>
                ◈ Maya <span style={{ color: '#8A8A90', fontWeight: 400 }}>MQB</span>
              </div>

              <div
                data-target="nav-overview"
                className={`maya-nav-item ${s.activeTab === 'overview' ? 'active' : ''}`}
              >
                <span>⊞</span> Overview
              </div>
              <div
                data-target="nav-live"
                className={`maya-nav-item ${s.activeTab === 'liveData' ? 'active' : ''}`}
              >
                <span>⚡</span> Live Data
              </div>
              <div className="maya-nav-item"><span>⚠</span> Faults</div>
              <div className="maya-nav-item"><span>▦</span> Modules</div>
              <div className="maya-nav-item"><span>♥</span> Health</div>
              <div className="maya-nav-item"><span>▶</span> Replay Lab</div>

              <div style={{ marginTop: 'auto', borderTop: '1px solid rgba(255,255,255,0.06)', paddingTop: '8px', fontSize: '9px', color: '#5C5C63' }}>
                <div>CHASSIS: 5E (MQB)</div>
                <div style={{ color: '#7FB58A' }}>INTERLOCK: TX INHIBITED</div>
              </div>
            </div>

            {/* Canvas */}
            <div className="maya-canvas">
              {s.activeTab === 'overview' ? (
                <>
                  <div className="maya-metrics-grid">
                    <div className="maya-metric-tile">
                      <span className="maya-metric-label">BATTERY VOLTAGE</span>
                      <span className="maya-metric-value">{s.battery}</span>
                    </div>
                    <div className="maya-metric-tile">
                      <span className="maya-metric-label">COOLANT TEMP</span>
                      <span className="maya-metric-value">{s.coolant}</span>
                    </div>
                    <div className="maya-metric-tile">
                      <span className="maya-metric-label">OIL TEMP</span>
                      <span className="maya-metric-value">{s.oil}</span>
                    </div>
                    <div className="maya-metric-tile">
                      <span className="maya-metric-label">CAN RX RATE</span>
                      <span className="maya-metric-value">100 Hz</span>
                    </div>
                    <div className="maya-metric-tile">
                      <span className="maya-metric-label">ACTIVE DTCS</span>
                      <span className="maya-metric-value" style={{ color: '#7FB58A' }}>0</span>
                    </div>
                    <div className="maya-metric-tile">
                      <span className="maya-metric-label">BUS LOAD</span>
                      <span className="maya-metric-value">24.2%</span>
                    </div>
                  </div>

                  <div className="maya-table-card">
                    <div className="maya-table-header">CONTROLLER TOPOLOGY (MQB)</div>
                    <div className="maya-table-row">
                      <span className="maya-ecu-id">01</span>
                      <span>Engine (Simos 18.1)</span>
                      <span style={{ color: '#7FB58A' }}>0 DTC · Normal</span>
                    </div>
                    <div className="maya-table-row">
                      <span className="maya-ecu-id">02</span>
                      <span>Transmission (DQ200 7-Speed)</span>
                      <span style={{ color: '#7FB58A' }}>0 DTC · Normal</span>
                    </div>
                    <div className="maya-table-row">
                      <span className="maya-ecu-id">03</span>
                      <span>Brakes / ABS (ESC MK100)</span>
                      <span style={{ color: '#7FB58A' }}>0 DTC · Normal</span>
                    </div>
                    <div className="maya-table-row">
                      <span className="maya-ecu-id">19</span>
                      <span>Gateway (J533 High)</span>
                      <span style={{ color: '#7FB58A' }}>0 DTC · Normal</span>
                    </div>
                  </div>
                </>
              ) : (
                <div className="maya-table-card" style={{ flex: 1 }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '8px' }}>
                    <span style={{ fontSize: '12px', fontWeight: 500 }}>Live Data Stream (100 Hz)</span>
                    <button
                      data-target="btn-pause"
                      style={{
                        background: '#1B1B1E',
                        border: '1px solid rgba(255,255,255,0.12)',
                        color: '#ECECEC',
                        borderRadius: '4px',
                        padding: '3px 8px',
                        fontSize: '10px'
                      }}
                    >
                      {s.paused ? '▶ Resume' : '⏸ Pause Stream'}
                    </button>
                  </div>
                  <div className="maya-table-row">
                    <span className="maya-ecu-id">0x280</span>
                    <span style={{ fontFamily: 'ui-monospace, monospace' }}>0100 4B22 0000 0000</span>
                    <span style={{ color: '#7FB58A', fontSize: '9px' }}>RX</span>
                  </div>
                  <div className="maya-table-row">
                    <span className="maya-ecu-id">0x1A0</span>
                    <span style={{ fontFamily: 'ui-monospace, monospace' }}>1260 0E4A 0000 0000</span>
                    <span style={{ color: '#7FB58A', fontSize: '9px' }}>RX</span>
                  </div>
                  <div className="maya-table-row">
                    <span className="maya-ecu-id">0x570</span>
                    <span style={{ fontFamily: 'ui-monospace, monospace' }}>0000 0000 0000 0000</span>
                    <span style={{ color: '#7FB58A', fontSize: '9px' }}>RX</span>
                  </div>
                  <div className="maya-table-row">
                    <span className="maya-ecu-id">0x120</span>
                    <span style={{ fontFamily: 'ui-monospace, monospace' }}>8000 0000 0000 0000</span>
                    <span style={{ color: '#7FB58A', fontSize: '9px' }}>RX</span>
                  </div>
                </div>
              )}
            </div>

            {/* Copilot */}
            <div className="maya-copilot-pane">
              <div className="maya-copilot-header">
                <span>Diagnostic Copilot</span>
                <span style={{ fontSize: '8px', color: '#5C5C63', fontFamily: 'monospace' }}>READ-ONLY</span>
              </div>

              <div className="maya-copilot-msg">
                {s.copilotResponse}
              </div>

              <div
                data-target="copilot-input"
                style={{
                  marginTop: 'auto',
                  border: '1px solid rgba(255,255,255,0.06)',
                  borderRadius: '4px',
                  padding: '6px 8px',
                  fontSize: '10px',
                  color: '#8A8A90',
                  background: '#1B1B1E'
                }}
              >
                Scan ECU DTCs...
              </div>
            </div>
          </div>

          {/* Footer */}
          <div className="maya-footer">
            <span>CAN0: vcan0 (100 Hz) · ISO 14229 UDS · MQB Chassis 5E</span>
            <span>Zero-Transmit Interlock Active</span>
          </div>
        </div>
      )}
    </Stage>
  )
}
