# Agent log

The coordinator reads this. Newest entry last.

## 2026-11-23, Grok (grok-4.7)

Workstream: Impeccable honesty and motion fixes (not a scoring point)
Done: The observability count is labelled "Not received", in Info, never Ok. It is frames in the capture that Maya did not receive, not a transmit count. The CAN monitor keeps the RX/TX filter and names both as direction in the recording. The auto-loaded fixture stays; Home, the toolbar, and the footer say a shipped fixture is synthetic and not from this car. Opening Diagnostics lists scenarios and does not start a simulated session. Keyboard focus rings are restored on the sidebar, Health, Diagnostics, Observability, and Home. Nav, palette, greeting, Ask focus, and hover go through MayaMotion, so Reduce Motion gets the short fade. Verified is Ok and Unverified is Info. They no longer share Watch.
Verified: RED: swift test --filter planeChromeNamesTheStageAndTheNotReceivedCountOnlyWhenTheMapWasRead failed to compile because RecordingDirection, VerificationTone, DiagnosticsPresentation, and PlaneChrome.notReceivedTone were not in scope. GREEN: that filter plus statusLineOnlyStatesWhatTheModelHolds, recordingDirectionNamesTheFileNotATransmit, verifiedAndUnverifiedDoNotShareWatch, openingDiagnosticsDoesNotStartASession, and listingScenariosDoesNotStartASession passed (6 tests, 0 failed). Then ./scripts/verify.sh exited 0. Rust: 224 passed, 0 failed (daemon 49, policy tripwire 12, insight 13). Transmit feature rejected at compile time. cargo deny advisories ok. Phase 1 smoke passed. Swift: MayaUI 4 passed, MayaKit 91 passed, 0 failed. check_no_literals OK. The transmit tripwire, dependency allowlist, and scripts/check_no_literals.sh were not weakened. No transmit path was added.
Commits: f9a3f99881e8188c533e5915118494ba5e446797
Not verified: no screen was viewed. Snapshots were not captured.
Needs the owner: none for this step. The Diagnostics lab summary still says "Frames sent" for frames the simulated session exchanged. That cell is not the green observability count, and the screen already says the session cannot reach the car. Left as the lab's own count. The app still loads mqb-idle.jsonl on launch, so the empty state still does not appear until that load is removed; the status now says the file is synthetic and not from this car. The fixture was not removed.
Plan score: about 5 -> about 5. These fixes are not a scoring point.

## 2026-11-18, Grok (grok-4.7)

Workstream: 9 Feel (always-on stage and transmit counter only; not a scoring point)
Done: The footer shows the open stage and frames sent whenever the observability map has been read. If the map has not been read, or the service is disconnected, both lines say not read. They never invent Stage 1 or a zero count. Disconnect clears the map.
Verified: RED: swift test --filter planeChromeNamesTheStageAndTheSentCountOnlyWhenTheMapWasRead failed to compile because PlaneChrome was not in scope. GREEN: that test and disconnectClearsSourceAndTraffic passed (2 tests, 0 failed) with SDKROOT set to MacOSX26.sdk, the same SDK verify.sh uses. Then ./scripts/verify.sh exited 0. Rust: 224 passed, 0 failed (daemon 49, policy tripwire 12, insight 13). Transmit feature rejected at compile time. cargo deny advisories ok. Phase 1 smoke passed. Swift: MayaUI 4 passed, MayaKit 87 passed, 0 failed. check_no_literals OK.
Commits: cb9c56eb70d49d13bc5a1233cdda3ddf08feae6a
Not verified: no screen was viewed. Snapshots were not captured. The owner has not accepted a recording of scenarios 1 to 3.
Needs the owner: a screen recording of scenarios 1 to 3, reviewed and accepted. This step does not need the owner.
Plan score: about 5 -> about 5. Workstream 9 is not finished.

## 2026-11-18, Grok (grok-4.7)

Workstream: 4 Ask Maya (analysis-plane gate only; not a scoring point)
Done: A provider may receive only an AssistantContext of findings, readings, and library text. That type has no frame, arbitration id, or payload field. The app rejects a car sentence that does not cite a finding or an available reading from that context, a citation of an id that was not supplied, a number the cited text does not contain, and a library citation used as a car claim. The rejected sentence is not shown. An unmeasured question is answered "I can't know that yet, because…" with no digit. The only provider in this build is a local stand-in. It does not call a network. The owner's keys are not connected, so the composer still says it needs Claude and Gemini.
Verified: RED: swift test --filter AskMaya failed to compile because AssistantContext and AssistantProvider were not in scope. GREEN: same filter, 11 passed, including askMayaEvalSetPasses (25 questions). Then ./scripts/verify.sh exited 0. Rust tests passed, including the transmit tripwire (12) and cargo deny advisories ok. Transmit feature rejected at compile time. Swift: MayaUI 4 passed, MayaKit 86 passed, 0 failed. check_no_literals OK. Phase 1 smoke passed.
Commits: 5238e96bd9610975464e0e8cb65b48441c87ba68
Not verified: the Ask Maya column was not viewed; the gate is headless. No live model was called.
Needs the owner: API keys for Claude and Gemini, if a live assistant is wanted. This step does not need the owner.
Plan score: about 5 -> about 5. The plan's scoring section has no new point. Keys, streaming, and evidence chips are still open, so workstream 4 is not finished.

## 2026-11-18, Grok (grok-4.7)

Workstream: 6 Plain-language request to rehearsed plan (persistence; not a new workstream)
Done: Rehearsal state now survives a daemon restart. After `plan.rehearse` or `twin.rollback`, the daemon writes `<data_dir>/twin/rehearsal.json` (directory 0700, file 0600). The next start loads it only if the journal rolls back exactly to the shipped placeholder snapshot. A missing, corrupt, or dishonest file (including one that claims the car was read) is ignored. The shipped snapshot file is never written. This is still the simulator twin, not a write to the car.
Verified: Before any change, `./scripts/verify.sh` failed in `maya-knowledge` (`bundled_packs_verify`, `tampered_definitions_fail_integrity`, `bundled_signals_are_request_only_and_unverified`) because the cached test binary still had `CARGO_MANIFEST_DIR` of `/Users/harshabalakrishnan/worktrees/maya-agent`, which does not exist. `cargo clean -p maya-knowledge` and a rebuild: 8 passed, 0 failed. That was a stale build, not a product bug. RED: `cargo test -p maya-daemon --bin maya-daemon rehearsal_survives_a_daemon_restart` failed on revision 0 after restart (journal empty). GREEN: same filter, 3 passed (`rehearsal_changes_the_twin_rolls_back_and_never_sends`, `a_corrupt_or_dishonest_rehearsal_file_is_ignored`, `rehearsal_survives_a_daemon_restart_and_rollback_does_too`). `cargo test -p maya-simulator --lib a_rehearsal_file_loads_only`: 1 passed. After the change, `./scripts/verify.sh` exited 0. Rust: 224 tests passed, 0 failed (daemon 49, simulator 18, policy tripwire 12, insight 13, others as printed). Transmit tripwire rejected at compile time. `cargo deny check`: advisories ok. Phase 1 smoke passed. Swift: 79 tests passed (MayaUI 4, MayaKit 75), 0 failed. `check_no_literals`: OK.
Commits: 7a0e76d50ed76bbbede0e423967b62001d1b9dae
Not verified: the Twin screen was not viewed; persistence is headless. `cargo deny check` failed on the tree before this change because `chrono` 0.4.45 is unmaintained (RUSTSEC-2026-0543, no upgrade). It was a direct dependency used only for `Utc::now().to_rfc3339()` in capture. Removed it and formatted the same UTC string in the daemon. `cargo deny check` then reported advisories ok. The dependency allowlist test and the transmit tripwire were not weakened.
Needs the owner: none for this step. Still needed, unchanged: a cited source for the real blink-count controller, channel, encoding and range; a real twin snapshot needs Stage 3 on the car.
Plan score: about 5 -> about 5. The plan's scoring section still has no new point (this does not complete a scenario). The plan file's "Today: 3" line is older than the coordinator's 2026-11-17 score of about 5; I did not raise it.
