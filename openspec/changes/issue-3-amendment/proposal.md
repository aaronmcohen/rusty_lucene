# OpenSpec Amendment: Issue #3 - Port Apache Lucene Core to Rust

## Summary

This OpenSpec amendment establishes the foundational scope and prerequisites for porting Apache Lucene **core** to Rust. This amendment is required before implementation of issue #3 can begin.

## Issue Reference

This change is associated with GitHub Issue: **#3** - "Port Apache Lucene Core to Rust — Detailed Specification"

## Foundation Slice Scope

### In Scope (Foundation Slice)

1. **`crates/core/`** — pure Rust `rusty_lucene_core` crate, version `0.0.1`, `#![forbid(unsafe_code)]`, with the `org.apache.lucene.store` package fully ported through Rust.
2. **Root `Makefile`** with `build`, `test`, `docs`, `lint` targets.
3. **Baseline record** (`docs/baseline.md`).
4. **Byte-level compatibility harness** for `Lucene104` codec only.
5. **Proof-of-concept for pure-Rust SPI registry** (static linker-section registry).
6. **Governance files** created fresh: `CODE_OF_CONDUCT.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `education/` directory.
7. **`docs/api-mapping.md`** — complete Java-to-Rust API mapping for store classes.
8. **`docs/spi-security.md`** — SPI security model documentation.

### Not in Scope (Deferred to Later PRs)

- PR #2: Additional packages (`index`, `search`, `analysis`)
- PR #3: Java 25 FFM layer — FULL implementation (not deferred). The FFI crate `crates/ffi/` is built in this slice. The `make build` target builds the FFI crate. FFM stubs for store operations are included; full FFM for index/search/analysis is the scope of this PR.
- PR #4: Java SPI bridge
- PR #5: Full codec coverage and Wikipedia validation

## Exit Criteria for Foundation Slice

- All store package tests pass unmodified against the Compatibility JAR (verified via `make test-compat`).
- 100% of public `store` API is mapped in `docs/api-mapping.md` with a generated `api-mapping.json` completeness report.
- Byte-level index compatibility verified with `CheckIndex -level 2` on `Lucene104` codec segments created by the Rust port.
- SPI registry proof-of-concept passes thresholds documented in `docs/spis/selection.md`.
- All Tier 1 targets build and test pass.
- Documentation builds successfully (`make docs`).

## Key Technical Decisions

### FFI Layer
- **C ABI interface** — Java → Rust FFM is a C ABI interface. No `JNIEnv*` is passed.
- **Error codes** — Returned as numeric values. Java stubs map error codes to exceptions.
- **Panic contract** — `panic = "unwind"` is set in `Cargo.toml` for the FFI crate. `catch_unwind` at the FFI boundary converts panics to `RUSTY_LUCENE_ERR_PANIC`.

### JPMS Contents
- **Drop-in Compatibility JAR** (`java/compat/core/`) — Contains verbatim-copied upstream Java store classes plus FFM stubs delegating to Rust.
- **Test-only variant** (`java/compat/test-module/`) — Separate JAR built with `--patch-module` for running tests.

### Byte-Level Compatibility
- Verified using upstream `CheckIndex -level 2` against Rust-written `Lucene104` codec segments.
- The Compat JAR tests passing does NOT prove the Rust port is complete — it proves the Java side is compatible. The Rust crate tests and the byte-level harness prove the Rust implementation.

## Dependencies

### Frozen Transitive Dependency Set

The store slice depends on the following upstream artifacts, all provided by the `references/lucene` submodule:

- **util classes (subset required)**: ~12 of 290 files from `lucene/core/src/java/org/apache/lucene/util/`
- **index classes (subset required)**: ~8 of the index classes from `lucene/core/src/java/org/apache/lucene/index/`
- **codecs classes (subset required)**: ~4 of the codecs classes from `lucene/core/src/java/org/apache/lucene/codecs/`
- **test-framework package**: `lucene/test-framework` is a test-only dependency, compiled from the submodule.

## Next Steps

1. Create governance files (`CODE_OF_CONDUCT.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`)
2. Create `education/store.md` documentation
3. Set up `docs/api-mapping.md`
4. Configure baseline SHA enforcement in `Makefile`
5. Implement store package port in `crates/core/`

## Related Issues

- Issue #1: Apache Lucene submodule setup (COMPLETED)
- Issue #2: Additional package ports (FUTURE)