//! Dialect registry.
//!
//! XIR has six standard dialects, matching the XCA2 architecture:
//!
//! | Dialect | Role |
//! |---------|------|
//! | `x.core` | typed SSA core: constants, arithmetic, calls, aggregates, control flow |
//! | `x.mir` | Perceus-level operations kept for debugging and high-level passes |
//! | `x.rc` | reference-counting operations (`alloc`, `retain`, `release`, `reuse`) |
//! | `x.effect` | effect handlers (`perform`, `handle`, `resume`) |
//! | `x.abi` | ABI boundary (`call.conv`, `layout`, `symbol`) |
//! | `x.target` | machine-specific operations, only legal after legalization |
//!
//! A dialect is either *closed* (an explicit operation whitelist; unknown ops
//! are rejected) or *open* (`x.target`, extensible). Verification never skips an
//! unknown operation: an op whose dialect is not registered is an error, and so
//! is an op outside a closed dialect's whitelist.

use std::collections::{BTreeMap, BTreeSet};

use x_base::Symbol;

use crate::id::OpName;

/// Dialect name for typed SSA core operations.
pub const DIALECT_CORE: &str = "x.core";
/// Dialect name for Perceus-level operations.
pub const DIALECT_MIR: &str = "x.mir";
/// Dialect name for reference-counting operations.
pub const DIALECT_RC: &str = "x.rc";
/// Dialect name for effect operations.
pub const DIALECT_EFFECT: &str = "x.effect";
/// Dialect name for ABI boundary operations.
pub const DIALECT_ABI: &str = "x.abi";
/// Dialect name for machine-specific operations.
pub const DIALECT_TARGET: &str = "x.target";

/// Standard `x.core` operations.
pub const CORE_OPS: &[&str] = &[
    "const",
    "assign",
    "add",
    "sub",
    "mul",
    "div",
    "rem",
    "and",
    "or",
    "xor",
    "bitand",
    "bitor",
    "shl",
    "shr",
    "neg",
    "not",
    "bitnot",
    "ref",
    "ref_mut",
    "cmp",
    "cast",
    "call",
    "aggregate",
    "extract",
    "select",
    "field",
    "set_field",
    "index",
    "set_index",
    "array_binop",
    "load",
    "store",
    "when_guard",
    "global",
    "struct",
    "func",
    "br",
    "cond_br",
    "switch",
    "ret",
    "unreachable",
];

/// Standard `x.mir` operations kept in XIR for debugging and high-level passes.
pub const MIR_OPS: &[&str] = &["borrow", "dup", "drop", "reuse"];

/// Standard `x.rc` operations.
pub const RC_OPS: &[&str] = &["alloc", "retain", "release", "reuse"];

/// Standard `x.effect` operations.
pub const EFFECT_OPS: &[&str] = &["perform", "handle", "resume"];

/// Standard `x.abi` operations.
pub const ABI_OPS: &[&str] = &["call.conv", "layout", "symbol"];

#[derive(Clone, Debug)]
struct DialectEntry {
    /// `Some` for closed dialects; `None` accepts any operation name.
    ops: Option<BTreeSet<Symbol>>,
}

/// Registry of known dialects and their operation whitelists.
#[derive(Clone, Debug, Default)]
pub struct DialectRegistry {
    dialects: BTreeMap<Symbol, DialectEntry>,
}

impl DialectRegistry {
    /// Creates an empty registry. [`Context::new`](crate::Context::new) fills in
    /// the six standard dialects.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Registers an open dialect that accepts any operation name.
    pub fn register_open_dialect(&mut self, name: Symbol) {
        self.dialects.insert(name, DialectEntry { ops: None });
    }

    /// Registers a closed dialect with no operations yet.
    pub fn register_closed_dialect(&mut self, name: Symbol) {
        self.dialects.insert(
            name,
            DialectEntry {
                ops: Some(BTreeSet::new()),
            },
        );
    }

    /// Adds `name` to its dialect's whitelist, registering a closed dialect if
    /// necessary. Returns `false` if the dialect is open (the op adds nothing).
    pub fn register_op(&mut self, name: OpName) -> bool {
        match self.dialects.get_mut(&name.dialect) {
            Some(entry) => match &mut entry.ops {
                Some(ops) => {
                    ops.insert(name.op);
                    true
                }
                None => false,
            },
            None => {
                let mut ops = BTreeSet::new();
                ops.insert(name.op);
                self.dialects
                    .insert(name.dialect, DialectEntry { ops: Some(ops) });
                true
            }
        }
    }

    /// Returns whether the dialect is registered.
    #[must_use]
    pub fn contains_dialect(&self, dialect: Symbol) -> bool {
        self.dialects.contains_key(&dialect)
    }

    /// Returns whether `name` is allowed: its dialect is registered and either
    /// the dialect is open or the operation is whitelisted.
    #[must_use]
    pub fn contains_op(&self, name: OpName) -> bool {
        match self.dialects.get(&name.dialect) {
            Some(DialectEntry { ops: None }) => true,
            Some(DialectEntry { ops: Some(ops) }) => ops.contains(&name.op),
            None => false,
        }
    }

    /// Returns whether the dialect accepts arbitrary operation names.
    #[must_use]
    pub fn is_open(&self, dialect: Symbol) -> bool {
        matches!(
            self.dialects.get(&dialect),
            Some(DialectEntry { ops: None })
        )
    }

    /// Number of registered dialects.
    #[must_use]
    pub fn len(&self) -> usize {
        self.dialects.len()
    }

    /// Returns whether no dialect is registered.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.dialects.is_empty()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use x_base::Interner;

    #[test]
    fn closed_dialect_rejects_unknown_ops() {
        let mut interner = Interner::new();
        let core = interner.intern(DIALECT_CORE);
        let mut registry = DialectRegistry::new();
        registry.register_closed_dialect(core);
        let add = OpName::new(core, interner.intern("add"));
        let mul = OpName::new(core, interner.intern("mul"));
        assert!(registry.register_op(add));
        assert!(registry.contains_op(add));
        assert!(!registry.contains_op(mul));
    }

    #[test]
    fn open_dialect_accepts_any_op() {
        let mut interner = Interner::new();
        let target = interner.intern(DIALECT_TARGET);
        let mut registry = DialectRegistry::new();
        registry.register_open_dialect(target);
        let op = OpName::new(target, interner.intern("x86.sse2.sqrt"));
        assert!(registry.contains_op(op));
        assert!(registry.is_open(target));
    }
}
