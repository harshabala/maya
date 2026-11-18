# ADR-006 AI has no raw bus capability

Status: accepted  
Date: 2026-09-14

There is no RPC method that transmits CAN or UDS. Agents may submit an `ActionPlan`. Policy decides. Owner approves. Phase 0 stores plans and never executes.

## Amendment (2026-11-18)

Ask Maya's provider receives an `AssistantContext`: findings, readings, and library text. That type has no frame, arbitration id, or payload field, and this build's only provider is a local stand-in with no network call. The app rejects any car sentence that does not cite a finding id or an available reading id from that context, including a citation of an id that was not supplied and a number that is not in the cited text. The rejected sentence is not shown. The owner's API keys are not connected.
