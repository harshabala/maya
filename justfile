core_dir := "core"

test:
    cd {{core_dir}} && cargo test

fmt:
    cd {{core_dir}} && cargo fmt

clippy:
    cd {{core_dir}} && cargo clippy --all-targets -- -D warnings

daemon:
    cd {{core_dir}} && cargo run -p maya-daemon -- --stdio

detect:
    ./scripts/detect_canable.sh

smoke:
    ./scripts/phase1_smoke.sh

schemas:
    python3 scripts/validate_schemas.py

# Full local gate: fmt, clippy, tests, transmit tripwire, audit/deny if installed, schemas.
verify:
    ./scripts/verify.sh
