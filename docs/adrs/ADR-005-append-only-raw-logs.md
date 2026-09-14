# ADR-005 Append-only raw logs

Status: accepted  
Date: 2026-09-14

Raw CAN goes to compressed session files under `~/Library/Application Support/Maya/logs/`, hashed and referenced from SQLite. Never silently rewritten.
