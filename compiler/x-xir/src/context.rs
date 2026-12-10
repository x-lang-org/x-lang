//! Shared XIR context: interning, dialect registry, value table, locations.
//!
//! A [`Context`] owns every symbol, type, location, and SSA value id used by
//! modules built against it. Ids are only meaningful within the context that
//! created them; cloning copies the tables verbatim (ids stay aligned), which
//! read-only consumers such as `Backend::emit(&Context)` rely on — passes
//! that allocate values mutate only their own clone.

use x_base::{FileId, Interner, Span, Symbol};

use crate::dialect::{
    ABI_OPS, CORE_OPS, DIALECT_ABI, DIALECT_CORE, DIALECT_EFFECT, DIALECT_MIR, DIALECT_RC,
    DIALECT_TARGET, EFFECT_OPS, MIR_OPS, RC_OPS,
};
use crate::id::{LocationId, OpName, TypeId, ValueId};
use crate::location::{LocationData, LocationTable};
use crate::types::TypeInterner;

/// Shared interning context for building and verifying XIR.
#[derive(Clone, Debug)]
pub struct Context {
    symbols: Interner,
    /// Structural type interner.
    pub types: TypeInterner,
    /// Dialect and operation registry.
    pub dialects: crate::dialect::DialectRegistry,
    /// Source-location table.
    pub locations: LocationTable,
    values: Vec<TypeId>,
}

impl Context {
    /// Creates a context with the six standard dialects registered.
    #[must_use]
    pub fn new() -> Self {
        let mut context = Self {
            symbols: Interner::new(),
            types: TypeInterner::new(),
            dialects: crate::dialect::DialectRegistry::new(),
            locations: LocationTable::new(),
            values: Vec::new(),
        };
        context.register_standard_dialects();
        context
    }

    fn register_standard_dialects(&mut self) {
        for (dialect, ops) in [
            (DIALECT_CORE, CORE_OPS),
            (DIALECT_MIR, MIR_OPS),
            (DIALECT_RC, RC_OPS),
            (DIALECT_EFFECT, EFFECT_OPS),
            (DIALECT_ABI, ABI_OPS),
        ] {
            let dialect = self.symbols.intern(dialect);
            self.dialects.register_closed_dialect(dialect);
            for op in ops {
                let op = self.symbols.intern(op);
                self.dialects.register_op(OpName::new(dialect, op));
            }
        }
        let target = self.symbols.intern(DIALECT_TARGET);
        self.dialects.register_open_dialect(target);
    }

    /// Interns `text` and returns its stable symbol.
    pub fn intern(&mut self, text: &str) -> Symbol {
        self.symbols.intern(text)
    }

    /// Returns the text for a symbol interned in this context.
    #[must_use]
    pub fn resolve(&self, symbol: Symbol) -> Option<&str> {
        self.symbols.resolve(symbol)
    }

    /// Interns a dialect and operation name.
    pub fn op_name(&mut self, dialect: &str, op: &str) -> OpName {
        let dialect = self.symbols.intern(dialect);
        let op = self.symbols.intern(op);
        OpName::new(dialect, op)
    }

    /// Allocates a new SSA value of type `ty`.
    pub fn alloc_value(&mut self, ty: TypeId) -> ValueId {
        let id = ValueId::new(u32::try_from(self.values.len()).unwrap_or(u32::MAX));
        self.values.push(ty);
        id
    }

    /// Returns the type of `value`, or `None` for an id from another context.
    #[must_use]
    pub fn value_type(&self, value: ValueId) -> Option<TypeId> {
        self.values.get(value.index()).copied()
    }

    /// Number of allocated SSA values.
    #[must_use]
    pub fn value_count(&self) -> usize {
        self.values.len()
    }

    /// Interns a source location.
    pub fn location(&mut self, file: FileId, span: Span) -> LocationId {
        self.locations.intern(LocationData::new(file, span))
    }

    /// Interns an arbitrary location entry.
    pub fn intern_location(&mut self, data: LocationData) -> LocationId {
        self.locations.intern(data)
    }
}

impl Default for Context {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::types::Type;

    #[test]
    fn standard_dialects_are_registered() {
        let mut context = Context::new();
        for dialect in [
            DIALECT_CORE,
            DIALECT_MIR,
            DIALECT_RC,
            DIALECT_EFFECT,
            DIALECT_ABI,
            DIALECT_TARGET,
        ] {
            let symbol = context.intern(dialect);
            assert!(context.dialects.contains_dialect(symbol), "{dialect}");
        }
        let add = context.op_name(DIALECT_CORE, "add");
        assert!(context.dialects.contains_op(add));
        let unknown = context.op_name(DIALECT_CORE, "frobnicate");
        assert!(!context.dialects.contains_op(unknown));
    }

    #[test]
    fn values_remember_their_type() {
        let mut context = Context::new();
        let int = context.types.intern(Type::Int(64));
        let value = context.alloc_value(int);
        assert_eq!(context.value_type(value), Some(int));
        assert_eq!(context.value_count(), 1);
    }
}
