# ADR-002 Rust vehicle core process

Status: accepted  
Date: 2026-09-14

Vehicle I/O lives in `maya-core`. A UI crash must not leave a half-finished write. The same core can be tested without launching the GUI.
