---
target: Home
total_score: 32
max_score: 40
na_heuristics: 
p0_count: 0
p1_count: 0
target_identity: "file:/Users/harshabalakrishnan/worktrees/maya/path-to-10/apps/macos/Sources/Maya/Home/HomeView.swift"
target_fingerprint: "sha256:f4977f1cc41fca49cbe66a860141ba4756fe465feb9d9ffcb1b19eaee4e2cabb"
target_path: /Users/harshabalakrishnan/worktrees/maya/path-to-10/apps/macos/Sources/Maya/Home/HomeView.swift
timestamp: 2026-11-09T13-59-51Z
slug: apps-macos-sources-maya-home-homeview-swift
---
# Critique: Home (HomeView.swift), second run

Method: design review only (detector not applicable, native platform)

| # | Heuristic | Score | Key issue |
|---|---|---|---|
| 1 | Visibility of system status | 4 | Source in toolbar and status bar only; listen-only always visible |
| 2 | Match system / real world | 3 | "core" remains in the offline state ("I can't reach my core") |
| 3 | User control and freedom | 3 | Nothing destructive; no way back to a previous replay except reloading |
| 4 | Consistency and standards | 3 | Ask replies now agree; the Ask text field still looks live |
| 5 | Error prevention | 4 | Every replay value says "From replay"; recording honestly disabled |
| 6 | Recognition rather than recall | 3 | Controller names whole; timeline dot colour carries meaning alone |
| 7 | Flexibility and efficiency | 3 | Cmd-K palette, inspector on every value |
| 8 | Aesthetic and minimalist design | 3 | "Vehicle" header row crowded by three page actions; name "Maya" x4 |
| 9 | Error recovery | 3 | Plain words plus Try again; "core" is jargon |
| 10 | Help and documentation | 3 | Inspector empty state now teaches "click any number" by default |
| Total | | 32/40 | Good (was 27) |

## Priority issues
1. [P2] Ask Maya tab still offers a live text field and send arrow that can only return a refusal. Disable the field until assistantConnected, placeholder "Needs Claude and Gemini connected". clarify.
2. [P2] "core" in the offline state ("Core offline", "I can't reach my core"). Use "Maya's service on this Mac isn't responding". clarify.
3. [P2] Vehicle header row mixes identity and page actions: "Vehicle" label, a stub rule, then Load replay / Open CAN monitor / Start recording. Move actions to the right of the vehicle name line, drop the stub rule. layout.
4. [P3] Recent activity dots distinguish replay (amber) from core (green) by colour only. Add a small SF Symbol per kind. harden.

## Minor
- Sidebar card repeats the identity shown in the Vehicle section directly beside it.
- Lower Home leaves ~450 pt empty under Controllers at 1280x800; fine, not a fault.

## Resolved since last run
Replay provenance, Ask default and copy, status quadruplication, vehicle below the fold, "Session recorded" log, greeting hours, controller truncation.
