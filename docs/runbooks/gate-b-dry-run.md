# Gate B: the first dry run on Maya

**When:** the first session after Maya is back, with the CANable connected.
**What it proves:** what Maya *would* send to the car, checked against the car's real traffic.
**What it sends:** nothing. This is a listen-only capture followed by analysis. Gate B is the owner's sign-off that this analysis is sound. It does not allow transmitting; that is gate C.

Read `canable-bring-up.md` first. This runbook assumes its wiring and its pass table.

## 0. Before you start

- **Nothing else is plugged into the OBD port.** After a service-centre visit, check that no workshop scan tool or dongle is left connected. The dry run detects one by its traffic and holds everything back, but don't rely on that alone.
- The car is stationary, the parking brake is on, and the ignition is ON with the engine off.
- CANable termination is **off**. Pin 16 (+12 V) is **not** connected.
- A battery maintainer isn't needed for listening. Fit one anyway if the session will be long.

## 1. Listen-only capture and dry run in one session

The bitrate counts as *confirmed* only when the dry run runs in the same daemon session as a live listen-only capture. A replayed log only ever counts as *assumed*. So run both together. Replace the device path with yours (from `canable-bring-up.md` step 1).

```bash
export MAYA_ROOT="$(pwd)"
export MAYA_DATA_DIR="$HOME/Library/Application Support/Maya"
cd core
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"capture.start","params":{"source":"serial","path":"/dev/cu.usbmodem1101","bitrate":500000}}' \
  '{"jsonrpc":"2.0","id":2,"method":"diag.dry_run","params":{}}' \
  '{"jsonrpc":"2.0","id":3,"method":"session.list","params":{}}' \
  '{"jsonrpc":"2.0","id":4,"method":"core.shutdown","params":{}}' \
  | cargo run -q -p maya-daemon -- --stdio > "$HOME/Desktop/maya-gate-b-$(date +%F).jsonl"
```

Keep that file. It's the evidence for the gate.

## 2. Read the result

Open the file and find the `diag.dry_run` reply (`"id":2`):

| Field | Must be | If not |
|---|---|---|
| `sent` | `false` | Stop and report a bug. It can never be true. |
| `source` | `"serial"` | The capture didn't run live. Repeat step 1. |
| `bitrate_confirmed` | `true` | See *If the bus is quiet* below. |
| `diagnostic_ids_seen` | `[]` | Another tool is active. Unplug it and repeat. |
| `bus_load` | well under `0.40` | Note the value. Don't proceed if it's above the ceiling. |
| `ready_count` | equals the number of gateway reads you expect | Read each failing check's `detail`. |

For each operation, `frames_hex` is exactly what would go on the wire. For example, `0322F187AAAAAAAA` on `0x710` reads the gateway's part number. Check it against the catalogue in `core/crates/maya-diag/src/catalogue.rs`.

The app's Diagnose › Diagnostics › **Dry run on recording** runs the same analysis, but today it can only load the built-in recordings, not your session log. Opening a real session in the app is a follow-up. Even then it would show the bitrate as *assumed*, because a replay is not live. The live result is the one in the file.

## If the bus is quiet

On MQB cars the gateway may keep the OBD port's diagnostic CAN almost silent while no tester is talking. If the capture shows few or no frames:

- "Bus is awake" and "Bitrate confirmed" **cannot pass by listening alone**. That is a real finding about the car, not a bug.
- **Do not** work around it by loosening the checks.
- Write down the frame count and IDs you saw, and record it in the gate log. Gate B then needs a decision on how the rate is to be confirmed. One option is to accept the adapter's error-free listen-only state as confirmation. Every alternative involves transmitting, which belongs to gate C.

## 3. Sign gate B (owner only)

Add a row to the gate log in `docs/adrs/ADR-015-controlled-diagnostic-communication.md`:

```markdown
| B (1→2) | YYYY-MM-DD | Accepted / Not accepted: <your words> | Capture session <id>, log sha256 <hash>, dry-run file maya-gate-b-YYYY-MM-DD.jsonl: ready_count N of M, bus_load X %, other testers none |
```

Signing gate B means: *the frames Maya plans to send are the right ones, for this car, on a quiet bus.* It does **not** allow sending them. That is gate C, a separate decision, with its own checks: one ECU at a time, owner-armed, with the kill switch and the predict-before-act rule.
