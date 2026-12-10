//! Core IR data structures: operations, regions, blocks, modules.
//!
//! The XIR model is MLIR-inspired but intentionally small:
//!
//! - an [`Operation`] names a dialect/op pair and owns its operands, results,
//!   nested regions, successor edges, attributes, and source location;
//! - a [`Region`] is a list of [`Block`]s; block 0 is the entry;
//! - a [`Block`] has SSA arguments (the phi equivalent) and an explicit
//!   terminator operation;
//! - successor edges carry their target block's arguments explicitly, so the
//!   verifier can check arity and types without dialect-specific knowledge.

use crate::attr::AttrDict;
use crate::id::{BlockId, LocationId, OpName, ValueId};

/// One control-flow edge: the target block and the values passed to its
/// arguments.
#[derive(Clone, Debug, PartialEq)]
pub struct Successor {
    /// Target block in the same region.
    pub block: BlockId,
    /// Values passed to the target's block arguments, in order.
    pub args: Vec<ValueId>,
}

impl Successor {
    /// Creates an edge without arguments.
    #[must_use]
    pub fn new(block: BlockId) -> Self {
        Self {
            block,
            args: Vec::new(),
        }
    }

    /// Creates an edge passing `args` to the target block.
    #[must_use]
    pub fn with_args(block: BlockId, args: Vec<ValueId>) -> Self {
        Self { block, args }
    }
}

impl From<BlockId> for Successor {
    fn from(block: BlockId) -> Self {
        Self::new(block)
    }
}

/// A single operation.
#[derive(Clone, Debug, PartialEq)]
pub struct Operation {
    /// Qualified operation name.
    pub name: OpName,
    /// Non-successor SSA operands.
    pub operands: Vec<ValueId>,
    /// SSA results defined by this operation.
    pub results: Vec<ValueId>,
    /// Control-flow successors (only valid on a block terminator).
    pub successors: Vec<Successor>,
    /// Nested regions.
    pub regions: Vec<Region>,
    /// Deterministically ordered attributes.
    pub attrs: AttrDict,
    /// Source location.
    pub location: LocationId,
}

impl Operation {
    /// Creates a result-less, region-less operation at the unknown location.
    #[must_use]
    pub fn new(name: OpName, location: LocationId) -> Self {
        Self {
            name,
            operands: Vec::new(),
            results: Vec::new(),
            successors: Vec::new(),
            regions: Vec::new(),
            attrs: AttrDict::new(),
            location,
        }
    }

    /// Number of results.
    #[must_use]
    pub fn result_count(&self) -> usize {
        self.results.len()
    }

    /// Returns the `index`-th result.
    #[must_use]
    pub fn result(&self, index: usize) -> Option<ValueId> {
        self.results.get(index).copied()
    }

    /// Returns whether the operation owns at least one nested region.
    #[must_use]
    pub fn has_regions(&self) -> bool {
        !self.regions.is_empty()
    }
}

/// A basic block: SSA arguments, operations, and a terminator.
#[derive(Clone, Debug, PartialEq)]
pub struct Block {
    /// SSA values defined on entry (equivalent to phi nodes).
    pub args: Vec<ValueId>,
    /// Operations in execution order. Must not contain successors.
    pub ops: Vec<Operation>,
    /// Terminator. `None` while the block is under construction; the verifier
    /// rejects a block without one.
    pub terminator: Option<Operation>,
}

impl Block {
    /// Creates a block with the given SSA arguments.
    #[must_use]
    pub fn new(args: Vec<ValueId>) -> Self {
        Self {
            args,
            ops: Vec::new(),
            terminator: None,
        }
    }

    /// Appends an operation. Returns `false` if the block is already terminated.
    pub fn push(&mut self, op: Operation) -> bool {
        if self.terminator.is_some() {
            return false;
        }
        self.ops.push(op);
        true
    }

    /// Sets the terminator. Returns `false` if one is already present.
    pub fn terminate(&mut self, op: Operation) -> bool {
        if self.terminator.is_some() {
            return false;
        }
        self.terminator = Some(op);
        true
    }

    /// Returns the terminator, if any.
    #[must_use]
    pub fn terminator(&self) -> Option<&Operation> {
        self.terminator.as_ref()
    }
}

/// A list of blocks. Block 0 is the entry.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Region {
    /// Blocks in index order.
    pub blocks: Vec<Block>,
}

impl Region {
    /// Creates an empty region.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Appends a block.
    pub fn push(&mut self, block: Block) -> BlockId {
        let id = BlockId::new(u32::try_from(self.blocks.len()).unwrap_or(u32::MAX));
        self.blocks.push(block);
        id
    }

    /// Returns a block by id.
    #[must_use]
    pub fn block(&self, id: BlockId) -> Option<&Block> {
        self.blocks.get(id.index())
    }

    /// Number of blocks.
    #[must_use]
    pub fn len(&self) -> usize {
        self.blocks.len()
    }

    /// Returns whether the region has no blocks.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.blocks.is_empty()
    }
}

/// Top-level XIR module.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Module {
    /// Top-level operations (typically `x.core.func` and `x.core.global`).
    pub ops: Vec<Operation>,
}

impl Module {
    /// Creates an empty module.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Appends an operation.
    pub fn add(&mut self, op: Operation) {
        self.ops.push(op);
    }

    /// Number of top-level operations.
    #[must_use]
    pub fn len(&self) -> usize {
        self.ops.len()
    }

    /// Returns whether the module has no operations.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.ops.is_empty()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Context;

    #[test]
    fn a_terminated_block_rejects_more_operations() {
        let mut context = Context::new();
        let ret = context.op_name(crate::dialect::DIALECT_CORE, "ret");
        let mut block = Block::new(Vec::new());
        assert!(block.terminate(Operation::new(ret, LocationId::default())));
        assert!(!block.terminate(Operation::new(ret, LocationId::default())));
        assert!(!block.push(Operation::new(ret, LocationId::default())));
    }

    #[test]
    fn region_ids_match_block_positions() {
        let mut region = Region::new();
        assert_eq!(region.push(Block::new(Vec::new())), BlockId::new(0));
        assert_eq!(region.push(Block::new(Vec::new())), BlockId::new(1));
        assert!(region.block(BlockId::new(1)).is_some());
        assert!(region.block(BlockId::new(2)).is_none());
    }
}
