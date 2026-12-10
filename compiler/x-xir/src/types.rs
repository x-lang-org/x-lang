//! Interned XIR types.
//!
//! Types are structural and hash-consed: two equal [`Type`] values always have
//! the same [`TypeId`]. Composite types reference their element types by id, so
//! recursion requires a name (`Type::Struct` or `Type::Opaque`) rather than an
//! infinitely nested value.

use std::collections::HashMap;

use x_base::Symbol;

use crate::id::TypeId;

/// A structural type in the XIR type system.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub enum Type {
    /// The unit type.
    Unit,
    /// Boolean.
    Bool,
    /// Integer with the given bit width.
    Int(u32),
    /// Floating point with the given bit width.
    Float(u32),
    /// Raw pointer to another type.
    Pointer(TypeId),
    /// Fixed-length array with element type and element count.
    Array(TypeId, usize),
    /// Dynamically sized list handle; element layout is decided by `x-abi`.
    List(TypeId),
    /// Function signature (parameters, result).
    Function {
        /// Parameter types in declaration order.
        params: Vec<TypeId>,
        /// Result type.
        result: TypeId,
    },
    /// Anonymous tuple.
    Tuple(Vec<TypeId>),
    /// Named aggregate with explicit field types.
    Struct {
        /// Aggregate name.
        name: Symbol,
        /// Field types in declaration order.
        fields: Vec<TypeId>,
    },
    /// Opaque runtime handle whose layout is owned by `x-abi`/`xrt.h`.
    Opaque(Symbol),
}

/// Append-only, hash-consing type interner.
#[derive(Clone, Debug, Default)]
pub struct TypeInterner {
    types: Vec<Type>,
    lookup: HashMap<Type, TypeId>,
}

impl TypeInterner {
    /// Creates an empty interner.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Interns `ty`, returning the same id for structurally equal types.
    pub fn intern(&mut self, ty: Type) -> TypeId {
        if let Some(&id) = self.lookup.get(&ty) {
            return id;
        }
        let id = TypeId::new(u32::try_from(self.types.len()).unwrap_or(u32::MAX));
        self.types.push(ty.clone());
        self.lookup.insert(ty, id);
        id
    }

    /// Returns the type for `id`, or `None` for an id from another interner.
    #[must_use]
    pub fn get(&self, id: TypeId) -> Option<&Type> {
        self.types.get(id.index())
    }

    /// Number of distinct interned types.
    #[must_use]
    pub fn len(&self) -> usize {
        self.types.len()
    }

    /// Returns whether no type has been interned.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.types.is_empty()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn equal_types_share_an_id() {
        let mut interner = TypeInterner::new();
        let first = interner.intern(Type::Int(64));
        let second = interner.intern(Type::Int(64));
        assert_eq!(first, second);
        assert_eq!(interner.len(), 1);
    }

    #[test]
    fn composite_equality_is_structural() {
        let mut interner = TypeInterner::new();
        let int = interner.intern(Type::Int(64));
        let pointer = interner.intern(Type::Pointer(int));
        assert_eq!(pointer, interner.intern(Type::Pointer(int)));
        assert_eq!(
            interner.get(pointer).map(|ty| ty.clone()),
            Some(Type::Pointer(int))
        );
    }
}
