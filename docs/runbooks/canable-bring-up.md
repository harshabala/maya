# CANable bring-up on the M1 Mac

Phase 1 is listen-only. These commands must **not** send CAN data frames (`t`/`T`/`r`/`R`).

Hardware is not required to develop or test Maya. Run this list the day the MKS CANable V2.0 arrives.

## Wiring (do this first)

```text
Maya OBD-II (under driver dash, steering area)
  pin 6  CAN-H  →  CANable CAN-H
  pin 14 CAN-L  →  CANable CAN-L
  pin 4 or 5 GND →  CANable GND
  pin 16 +12 V  →  do not connect
```

- CANable is USB-powered from the Mac.
- **Termination OFF** (vehicle bus is already terminated).
- Use a data-capable USB-C cable, not charge-only.
- Ignition ON, engine off is enough for idle traffic. Car stationary.

## 1. Confirm the Mac sees the adapter

```bash
ls -l /dev/cu.usbmodem* /dev/cu.usbserial* 2>/dev/null
./scripts/detect_canable.sh
```

Expect a path such as `/dev/cu.usbmodem1101`.

If nothing appears: different cable, different USB-C port, Boot jumper not in Boot, try unplug/replug.

## 2. Core discovery (no bus open yet)

From the repo root:

```bash
export MAYA_ROOT="$(pwd)"
export MAYA_DATA_DIR="$HOME/Library/Application Support/Maya"
cd core
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"adapter.discover","params":{}}' \
  '{"jsonrpc":"2.0","id":2,"method":"core.shutdown","params":{}}' \
  | cargo run -q -p maya-daemon -- --stdio
```

`result.candidates` must include the `cu.usbmodem*` path.

## 3. Independent listen-only check with python-can (optional)

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install python-can pyserial

python3 - <<'PY'
from can.interfaces.slcan import slcanBus
# Replace the channel with the path from step 1.
# listen_only=True must be set at construction so python-can opens with L, never O.
bus = slcanBus(
    channel="/dev/cu.usbmodem1101",
    ttyBaudrate=115200,
    bitrate=500000,
    sleep_after_open=1,
    listen_only=True,
)
n = 0
for msg in bus:
    print(f"{msg.arbitration_id:03X} {msg.data.hex()}")
    n += 1
    if n >= 20:
        break
bus.shutdown()
print("captured", n, "frames (host receive only)")
PY
```

You should see 11-bit frames at 500 kbit/s on MQB diagnostic CAN. If the bus is silent: ignition, pinout, termination, bitrate.

## 4. Maya listen-only capture

Replace the device path.

```bash
export MAYA_ROOT="$(pwd)"
export MAYA_DATA_DIR="$HOME/Library/Application Support/Maya"
cd core
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"capture.start","params":{"source":"serial","path":"/dev/cu.usbmodem1101","bitrate":500000}}' \
  '{"jsonrpc":"2.0","id":2,"method":"capture.frames","params":{"limit":20}}' \
  '{"jsonrpc":"2.0","id":3,"method":"session.list","params":{}}' \
  '{"jsonrpc":"2.0","id":4,"method":"core.shutdown","params":{}}' \
  | cargo run -q -p maya-daemon -- --stdio
```

Expect:

- `transmitting: false`
- `listen_only: true`
- `frame_count` > 0 if the bus is alive
- a hashed log under `~/Library/Application Support/Maya/logs/<session>.jsonl.zst`

Serial capture currently polls ~2s then stops. That is enough to prove USB + listen-only + save. It is not a long-running sniffer yet.

## 5. Replay the real capture offline (no car)

```bash
# Use the log_path and log_sha256 from step 4.
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"replay.load","params":{"source":"replay","path":"'$HOME'/Library/Application Support/Maya/logs/<session>.jsonl.zst"}}' \
  '{"jsonrpc":"2.0","id":2,"method":"log.verify","params":{"path":"'$HOME'/Library/Application Support/Maya/logs/<session>.jsonl.zst","sha256":"<hash>"}}' \
  '{"jsonrpc":"2.0","id":3,"method":"core.shutdown","params":{}}' \
  | cargo run -q -p maya-daemon -- --stdio
```

`log.verify.ok` must be true. Frame count must match the original session.

## 6. What not to run

Do not send:

```text
t1238...
T...
```

Do not open the channel in normal/ack mode (`M0`) on the live car during bring-up.

Do not connect pin 16 to the adapter.

Do not enable UDS, adaptations, or coding. Those are later phases.

## Adapter serial setup Maya sends (USB only)

```text
C\r     close channel — require CR (or z) success
S6\r    500 kbit/s — require success
L\r     LAWICEL listen-only open — require success
```

If and only if `L\r` is explicitly rejected (`BEL` / `\x07`):

```text
M1\r    CANable silent mode — require success
O\r     open in the already-selected silent mode — require success
```

If silent mode is not positively confirmed (timeout, missing ACK, or both `L` and `M1` failing), Maya **does not** send `O\r` and fails closed.

Then it only **reads** SLCAN lines. On close it sends `C` again.

## Pass/fail

| Check | Pass |
|---|---|
| USB CDC path | `cu.usbmodem*` present |
| `adapter.discover` | same path listed |
| python-can or Maya capture | RX frames, no errors |
| saved log | `.jsonl.zst` + sha256 |
| `replay.load` of that log | same frame count |
| `core.hello.write_capable` | `false` |
| `capture.status.transmitting` | `false` |
