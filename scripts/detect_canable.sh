#!/usr/bin/env bash
set -euo pipefail
echo "Maya CANable discovery (read-only)"
echo
if ls /dev/cu.usbmodem* /dev/cu.usbserial* /dev/cu.wchusbserial* >/dev/null 2>&1; then
  ls -l /dev/cu.usbmodem* /dev/cu.usbserial* /dev/cu.wchusbserial* 2>/dev/null
else
  echo "No USB CDC serial devices found."
  echo "Plug the MKS CANable V2.0 with a data-capable USB-C cable, then rerun."
fi
echo
echo "This script does not open the port or transmit."
