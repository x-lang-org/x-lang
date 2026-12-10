//! C backend: emits executable C source (Tier2).
//!
//! The legacy `--emit c` CLI path reuses the Rust LIR backend; this crate
//! hosts the XIR-based emitter (`xir::emit_module`) that consumes the
//! unified XIR directly, like the Python/Rust Tier2 emitters.

/// XIR emitter (Tier2; dispatch-form C source from unified XIR).
pub mod xir;
