# ADR-014 Dual capture architecture: bounded snapshot vs continuous streaming capture

Status: accepted  
Date: 2026-10-20

## Context

A 500 kbit/s high-speed CAN bus on VAG MQB vehicles (such as the 2018 Škoda Octavia 5E) typically generates 1,500 to 3,500 frames per second during active operation, with peak bursts exceeding 4,000 frames per second.

In Maya's architecture, a Rust core (`maya-daemon`) interfaces with hardware adapters (MKS CANable v2.0 over SLCAN) and communicates with a native macOS SwiftUI frontend over a local JSON-RPC contract (stdio or private Unix domain socket, ADR-001, ADR-003).

Pumping every individual CAN frame across the JSON-RPC IPC channel in real time introduces fatal drawbacks:
1. **IPC Backpressure & Frame Drops**: High-frequency JSON stringification, pipe buffering, and JSON parsing in Swift cause serial reading delays in the daemon, leading to hardware FIFO overruns and dropped CAN frames on a 500 kbit/s bus.
2. **Memory Bloat & UI Stutter**: Unbounded in-memory frame ingestion in either the daemon or SwiftUI process causes unbounded heap growth, garbage/ARC churn, and UI frame rate drops.
3. **Diagnostic Needs**: Conversely, operators and the SwiftUI interface require instant visibility into bus health, recent frames, ECU identifiers, and tripwire alerts (e.g. Avionics HUD, Replay Lab inspection) without polling multi-gigabyte log files.

## Decision

Adopt a **dual capture architecture** that strictly separates high-frequency log persistence from low-frequency diagnostic inspection:

```
[ CAN Bus (500 kbit/s) ]
           │
           ▼
[ maya-adapter (SLCAN Reader) ]
     │                   │
     │ (every frame)     │ (every frame)
     ▼                   ▼
[ Bounded Ring Buffer ]  [ Bounded Channel (Crossbeam / MPSC) ]
 (cap: 1,000 frames)               │
     │                             ▼
     │                      [ Disk Writer Thread ]
     │                             │ (streaming zstd + SHA-256)
     │                             ▼
     │                      [ <data_dir>/logs/<session_id>.jsonl.zst ]
     │                             │ (on capture.stop)
     │                             ▼
     │                      [ SQLite capture_sessions (ADR-004) ]
     ▼
[ JSON-RPC: capture.frames ]
(bounded snapshot: limit <= 1,000)
     │
     ▼
[ macOS SwiftUI App (Telemetry HUD / Replay Lab) ]
```

### 1. Bounded Snapshot (`capture.frames`)
- **Purpose**: Low-latency diagnostic inspection, live telemetry HUD, recent frame inspection, and test fixture replay.
- **In-Memory Ring Buffer**: Maintained inside `CaptureRuntime` as a fixed-capacity circular buffer capped at 1,000 frames.
- **RPC Contract**: `capture.frames` accepts an optional `limit` parameter (default 50, maximum capped at 1,000 frames).
- **Zero Bloat**: Memory footprint remains deterministic and constant (< 256 KB) regardless of how long the session runs.
- **Payload Safety**: Each frame record contains timestamp, formatted arbitration ID (e.g. `0x1A0`), DLC, data hex string, and direction (`rx`).

### 2. Continuous Streaming Capture (`capture.start` / `capture.stop` / `capture.status`)
- **Purpose**: Full-fidelity, long-running vehicle captures for offline analysis, decoder knowledge packs (ADR-013), and forensic audit.
- **Disk Streaming**: Raw frames are written directly to disk under `<data_dir>/logs/<session_id>.jsonl.zst` using streaming Zstandard compression (`zstd`).
- **Concurrent Disk Writer**: A dedicated background writer thread consumes frames via a bounded channel decoupled from the adapter serial reader, eliminating backpressure on the hardware interface.
- **Streaming Digest**: SHA-256 hash is computed incrementally on the compressed byte stream as it is written.
- **Control Plane Isolation**: The JSON-RPC channel carries only control signals:
  - `capture.start`: Initializes session UUID, opens the log stream, and starts background capture.
  - `capture.status`: Returns high-level metrics (active state, elapsed duration, frame count, session ID, log path).
  - `capture.stop`: Flushes compression buffers, fsyncs the log file, computes final SHA-256, writes the immutable session row to SQLite (ADR-004, ADR-005), and transitions the runtime to idle.
- **Crash Resilience**: Incomplete or interrupted captures retain valid streaming frames up to the last flushed zstd frame.

### 3. Dual Concurrency
While streaming capture is actively logging frames to disk, the bounded circular ring buffer continues to be updated with the latest arriving frames. The SwiftUI frontend can poll or query `capture.frames` at UI refresh intervals (e.g. 5–10 Hz) for immediate visualization without interfering with disk streaming or causing bus drops.

## Consequences

- **Zero Frame Drops**: The CAN adapter read loop is never blocked by JSON serialization or IPC socket backpressure.
- **Deterministic Resource Usage**: Both the daemon and the SwiftUI application maintain flat memory profiles over hours of driving capture.
- **Forensic Integrity**: Full append-only raw logs are preserved with cryptographic SHA-256 hashes per ADR-005.
- **Safety**: Capture remains strictly passive and observer-only (`listen_only: true`, `transmitting: false`), adhering to ADR-006, ADR-008, and ADR-010.
