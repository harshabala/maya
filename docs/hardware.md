# Hardware

- Adapter: MKS CANable V2.0 (STM32G431C8), USB-C, USB-powered
- OBD-II: pin 6 CAN-H, pin 14 CAN-L, pin 4 or 5 GND
- Do not connect pin 16 (+12 V) to the CANable
- Termination: **off** (vehicle bus is already terminated)
- Port on Octavia 5E: under driver dash, steering area
- Firmware: stock SLCAN. Device appears as `/dev/cu.usbmodem*`

First day: listen-only capture only. Maya opens the adapter with verified `L\r` (LAWICEL silent). `O\r` is used only after an explicit `L\r` rejection and a confirmed `M1\r`. No diagnostic transmit until Phase 2.
