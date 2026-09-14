# Contributing

1. `contracts/` is the source of truth.
2. Contract changes need an architecture note in `docs/adrs/`.
3. Hardware-independent tests must pass (`cargo test` in `core/`).
4. Real-car tests are manual.
5. Do not copy proprietary diagnostic applications.
6. Record third-party license and commit hash in `vendor/README.md` when vendoring.
7. Do not weaken policy to make a test pass.
