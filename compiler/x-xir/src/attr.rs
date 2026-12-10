//! Operation attributes.
//!
//! Attributes are an ordered map keyed by interned symbols. A [`BTreeMap`]
//! keeps iteration and textual printing deterministic regardless of insertion
//! order, which is required by the stable `--emit xir` output.

use std::collections::BTreeMap;

use x_base::Symbol;

use crate::id::{TypeId, ValueId};

/// One attribute value.
#[derive(Clone, Debug, PartialEq)]
pub enum AttrValue {
    /// The unit value.
    Unit,
    /// The null pointer constant.
    Null,
    /// Boolean.
    Bool(bool),
    /// Signed 64-bit integer.
    Integer(i64),
    /// 64-bit float.
    Float(f64),
    /// UTF-8 string.
    String(String),
    /// Interned symbol (identifier, function name, field name).
    Symbol(Symbol),
    /// Interned type.
    Type(TypeId),
    /// SSA value reference (for metadata attributes such as reuse candidates).
    Value(ValueId),
    /// Ordered list of integers (for example successor argument counts).
    IntegerArray(Vec<i64>),
    /// Ordered list of strings (for example struct field names).
    StringArray(Vec<String>),
}

/// Deterministically ordered attribute dictionary.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct AttrDict {
    entries: BTreeMap<Symbol, AttrValue>,
}

impl AttrDict {
    /// Creates an empty dictionary.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Inserts or replaces the value for `key`.
    pub fn set(&mut self, key: Symbol, value: AttrValue) {
        self.entries.insert(key, value);
    }

    /// Returns the value for `key`.
    #[must_use]
    pub fn get(&self, key: Symbol) -> Option<&AttrValue> {
        self.entries.get(&key)
    }

    /// Removes and returns the value for `key`.
    pub fn remove(&mut self, key: Symbol) -> Option<AttrValue> {
        self.entries.remove(&key)
    }

    /// Iterates entries in symbol order.
    pub fn iter(&self) -> impl Iterator<Item = (Symbol, &AttrValue)> {
        self.entries.iter().map(|(key, value)| (*key, value))
    }

    /// Number of attributes.
    #[must_use]
    pub fn len(&self) -> usize {
        self.entries.len()
    }

    /// Returns whether the dictionary is empty.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }
}
