# ADR-013 Knowledge pack identity on historical sessions

Status: accepted  
Date: 2026-09-14

Historical scans and change transactions must be able to record which offline knowledge pack interpreted them.

Smallest future-compatible addition (nullable, unused by Phase 2 prep/hardening runtime):

```text
connection_sessions.interpretation_pack_id
connection_sessions.interpretation_pack_version
connection_sessions.interpretation_pack_sha256
```

When a later phase decodes a scan, it writes the pack id/version/hash that was authoritative at decode time. Old rows remain NULL (unknown pack). Do not silently reinterpret after a pack upgrade.
