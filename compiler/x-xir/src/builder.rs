//! Ergonomic operation construction.
//!
//! [`OpBuilder`] borrows the context mutably while the operation is assembled,
//! so result allocation and attribute interning cannot race with module edits.
//!
//! ```ignore
//! let mut builder = OpBuilder::new(&mut context, add);
//! let result = builder.result(int);
//! builder.operand(lhs).operand(rhs);
//! let op = builder.build();
//! ```

use x_base::Symbol;

use crate::attr::AttrValue;
use crate::context::Context;
use crate::id::{LocationId, OpName, TypeId, ValueId};
use crate::ir::{Operation, Region, Successor};

/// Mutable operation under construction.
#[derive(Debug)]
pub struct OpBuilder<'a> {
    context: &'a mut Context,
    op: Operation,
}

impl<'a> OpBuilder<'a> {
    /// Starts an operation at the unknown location.
    pub fn new(context: &'a mut Context, name: OpName) -> Self {
        Self {
            context,
            op: Operation::new(name, LocationId::default()),
        }
    }

    /// Sets the source location.
    pub fn at(&mut self, location: LocationId) -> &mut Self {
        self.op.location = location;
        self
    }

    /// Appends one SSA operand.
    pub fn operand(&mut self, value: ValueId) -> &mut Self {
        self.op.operands.push(value);
        self
    }

    /// Appends several SSA operands.
    pub fn operands(&mut self, values: impl IntoIterator<Item = ValueId>) -> &mut Self {
        self.op.operands.extend(values);
        self
    }

    /// Appends a control-flow successor with explicit block arguments.
    pub fn successor(&mut self, block: crate::id::BlockId, args: Vec<ValueId>) -> &mut Self {
        self.op.successors.push(Successor::with_args(block, args));
        self
    }

    /// Appends a control-flow successor without arguments.
    pub fn successor_to(&mut self, block: crate::id::BlockId) -> &mut Self {
        self.op.successors.push(Successor::new(block));
        self
    }

    /// Allocates a result of type `ty` and returns its SSA value.
    pub fn result(&mut self, ty: TypeId) -> ValueId {
        let value = self.context.alloc_value(ty);
        self.op.results.push(value);
        value
    }

    /// Adds a nested region.
    pub fn region(&mut self, region: Region) -> &mut Self {
        self.op.regions.push(region);
        self
    }

    /// Sets an attribute.
    pub fn attr(&mut self, key: Symbol, value: AttrValue) -> &mut Self {
        self.op.attrs.set(key, value);
        self
    }

    /// Finishes the operation.
    #[must_use]
    pub fn build(self) -> Operation {
        self.op
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::attr::AttrValue;
    use crate::dialect::DIALECT_CORE;
    use crate::types::Type;

    #[test]
    fn builder_allocates_results_and_attrs() {
        let mut context = Context::new();
        let int = context.types.intern(Type::Int(64));
        let add = context.op_name(DIALECT_CORE, "add");
        let key = context.intern("fast");
        let mut builder = OpBuilder::new(&mut context, add);
        let result = builder.result(int);
        builder.attr(key, AttrValue::Bool(true));
        let op = builder.build();
        assert_eq!(op.results, vec![result]);
        assert_eq!(op.attrs.get(key), Some(&AttrValue::Bool(true)));
        assert_eq!(context.value_type(result), Some(int));
    }
}
