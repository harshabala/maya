# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

## Users

Technical vehicle owner and diagnostic engineer diagnosing, observing, and maintaining an MQB platform vehicle (specifically a 2018 Škoda Octavia L&K 1.8 TSI DSG, chassis 5E) in garage, workshop, or road-logging scenarios.

## Product Purpose

Maya provides a calm, dense, precise diagnostic cockpit and telemetry intelligence plane for vehicle telemetry observation, ECU health inspection, and CAN frame decoding without compromising vehicle safety.

## Positioning

Strict compile-time architectural separation between vehicle control plane and intelligence plane:
- Vehicle communications are strictly RX-only with compile-time tripwires preventing write/transmit code paths.
- All AI recommendations and diagnostic insights are strictly advisory and non-executable on vehicle actuators.

## Operating Context

- **Vehicle Connection:** Connected via USB/CAN adapter (CAN0) to OBD-II diagnostic gateway (J533) running at 500 kbps (CAN 2.0B / CAN-FD) or offline playback of recorded `.jsonl` trace fixtures.
- **Runtime Architecture:** Local native macOS SwiftUI interface communicating via bidirectional JSON-RPC over stdio / domain socket to the `maya-daemon` Rust core.
- **Usage Environment:** Technical diagnostics, bench testing, pre-trip health checks, and logged drive analysis.

## Capabilities and Constraints

- **Passive Telemetry:** Real-time CAN frame streaming, arbitration ID filtering, and cyclic signal decoding (battery voltage, engine temp, transmission state, wheel speeds).
- **Controller Topology:** Monitored MQB subsystem addresses: 01 Engine (Simos 18.1), 02 Transmission (DQ200 0CW), 03 ABS/ESP (ESC MK100), 15 Airbags (VW10), 19 Gateway (J533 High), 17 Instrument Cluster (FPK).
- **Zero-Transmit Invariant:** The codebase refuses compilation if any write methods or transmit features are activated.
- **Copilot Assistant:** Read-only natural language assistant providing technical DTC explanation, telemetry interpretation, and maintenance guidance based on vehicle specifications.

## Brand Commitments

- **Name:** Maya
- **Visual Identity:** Golden Lotus mark (`#D4AF37`)
- **Aesthetic Tone:** Calm, dense, precise dark UI inspired by Linear and Notion. Diagnostic data is the hero; chrome stays quiet.
- **Copy Tone:** Professional, technical, concise. No consumer marketing slogans, no celebratory greetings, no exclamation marks.

## Evidence on Hand

- Trace fixtures located in `core/fixtures/*.jsonl`
- Native app sources in `apps/macos/Sources/Maya/`
- Rust backend crates in `core/crates/`
- Architecture Decision Records in `docs/adrs/`

## Product Principles

1. **Safety Over Everything:** The vehicle control plane must never be writable from the intelligence layer. Compile-time tripwires enforce read-only observation.
2. **Quiet Chrome, Hero Data:** Visual chrome and ornamentation recede; telemetry figures, timestamps, and DTC signals lead the hierarchy.
3. **Density and Precision:** High information density with zero fluff or decorative filler. Monospaced typography for all hardware IDs, bitrates, and telemetry numbers.
4. **Authentic Technical Truth:** Display verified bus states and real controller responses; never fabricate signals, simulated mobile bars, or consumer dealership fluff.
