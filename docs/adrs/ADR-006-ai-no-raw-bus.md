# ADR-006 AI has no raw bus capability

Status: accepted  
Date: 2026-09-14

There is no RPC method that transmits CAN or UDS. Agents may submit an `ActionPlan`. Policy decides. Owner approves. Phase 0 stores plans and never executes.
