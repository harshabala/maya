# ADR-011 SLCAN / CANable first adapter

Status: accepted  
Date: 2026-09-14

First adapter is MKS CANable V2.0 with stock SLCAN firmware over USB CDC. Termination off on the live vehicle. 500 kbit/s is the primary MQB candidate and must still be detected, not assumed.

Note: MKS V2.0 (STM32G431) candleLight support is incomplete in upstream candle-usb; stay on SLCAN until proven otherwise on macOS.
