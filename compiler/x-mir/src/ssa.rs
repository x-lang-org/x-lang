//! SSA construction over the MIR control-flow graph.
//!
//! XCA2's M4 replaces local-variable MIR with an SSA form so Perceus and
//! optimization passes can reason about definitions instead of memory slots.
//! This module performs the first half of that migration: it converts one
//! [`MirFunction`] into [`SsaFunction`] by
//!
//! 1. computing the CFG, dominators, and dominance frontiers,
//! 2. placing phi nodes for locals with definitions in multiple blocks,
//! 3. renaming every definition to a fresh SSA value and every use to the
//!    reaching definition.
//!
//! The result is verified before it is returned: every operand refers to a
//! defined value, every value is defined once, phi incoming lists match the
//! predecessor lists, and each use is dominated by its definition. A local
//! read on a path with no definition is a hard error — that is uninitialized
//! state, and the old slot-based MIR silently allowed it.
//!
//! The existing LIR path still consumes [`MirModule`]; SSA is exposed through
//! [`crate::lower_mir_to_ssa`] and the driver's `SsaQuery` so later M4 work
//! (Perceus on SSA, closure conversion) can build on a checked representation
//! without destabilizing code generation.

use std::collections::{HashMap, HashSet};

use thiserror::Error;

use crate::mir::{
    MirBinOp, MirBlockId, MirConstant, MirFunction, MirInstruction, MirLocalId, MirModule,
    MirOperand, MirTerminator, MirType, MirUnOp,
};

/// SSA value identifier, unique within a function.
pub type SsaValueId = usize;

/// SSA block identifier; equals the block's index in [`SsaFunction::blocks`].
pub type SsaBlockId = usize;

/// One operand of an SSA instruction or terminator.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SsaOperand {
    /// A previously defined SSA value.
    Value(SsaValueId),
    /// A literal constant.
    Constant(MirConstant),
    /// A global or function symbol.
    Global(String),
}

impl SsaOperand {
    /// Returns the SSA value, when this operand is not a constant or symbol.
    #[must_use]
    pub const fn value(&self) -> Option<SsaValueId> {
        match self {
            Self::Value(value) => Some(*value),
            Self::Constant(_) | Self::Global(_) => None,
        }
    }
}

/// A phi node at the head of a block.
#[derive(Clone, Debug)]
pub struct SsaPhi {
    /// Value defined by this phi.
    pub dest: SsaValueId,
    /// Source-level local this phi merges.
    pub local: MirLocalId,
    /// Type of the merged value.
    pub ty: MirType,
    /// One `(predecessor block, incoming value)` pair per predecessor.
    pub incoming: Vec<(SsaBlockId, SsaValueId)>,
}

/// SSA instruction; mirrors [`MirInstruction`] with values in place of slots.
#[derive(Clone, Debug)]
pub enum SsaInstruction {
    /// Copy or move.
    Assign {
        /// Defined value.
        dest: SsaValueId,
        /// Source operand.
        value: SsaOperand,
    },
    /// Binary arithmetic/logic.
    BinaryOp {
        /// Defined value.
        dest: SsaValueId,
        /// Operator.
        op: MirBinOp,
        /// Left operand.
        left: SsaOperand,
        /// Right operand.
        right: SsaOperand,
    },
    /// Unary operation.
    UnaryOp {
        /// Defined value.
        dest: SsaValueId,
        /// Operator.
        op: MirUnOp,
        /// Operand.
        operand: SsaOperand,
    },
    /// Function or closure call.
    Call {
        /// Result value, absent for `unit` calls.
        dest: Option<SsaValueId>,
        /// Callee operand.
        func: SsaOperand,
        /// Arguments.
        args: Vec<SsaOperand>,
    },
    /// Field read.
    FieldAccess {
        /// Defined value.
        dest: SsaValueId,
        /// Object operand.
        object: SsaOperand,
        /// Field name.
        field: String,
    },
    /// Field write.
    SetField {
        /// Object operand.
        object: SsaOperand,
        /// Field name.
        field: String,
        /// Value written.
        value: SsaOperand,
    },
    /// Indexed read.
    ArrayAccess {
        /// Defined value.
        dest: SsaValueId,
        /// Array operand.
        array: SsaOperand,
        /// Index operand.
        index: SsaOperand,
    },
    /// Indexed write.
    ArrayStore {
        /// Array operand.
        array: SsaOperand,
        /// Index operand.
        index: SsaOperand,
        /// Value written.
        value: SsaOperand,
    },
    /// Fixed-array construction.
    InitArray {
        /// Defined value.
        dest: SsaValueId,
        /// Element type.
        elem: MirType,
        /// Elements.
        elems: Vec<SsaOperand>,
    },
    /// Element-wise fixed-array arithmetic.
    ArrayBinOp {
        /// Defined value.
        dest: SsaValueId,
        /// Operator.
        op: MirBinOp,
        /// Left array.
        lhs: SsaOperand,
        /// Right array.
        rhs: SsaOperand,
    },
    /// Heap allocation.
    Alloc {
        /// Defined value.
        dest: SsaValueId,
        /// Allocated type.
        ty: MirType,
        /// Size in bytes.
        size: usize,
    },
    /// Load through a pointer.
    Load {
        /// Defined value.
        dest: SsaValueId,
        /// Pointer operand.
        ptr: SsaOperand,
    },
    /// Store through a pointer.
    Store {
        /// Pointer operand.
        ptr: SsaOperand,
        /// Value written.
        value: SsaOperand,
    },
    /// Numeric/representation cast.
    Cast {
        /// Defined value.
        dest: SsaValueId,
        /// Source operand.
        value: SsaOperand,
        /// Target type.
        ty: MirType,
    },
    /// Perceus duplication.
    Dup {
        /// Defined value.
        dest: SsaValueId,
        /// Source operand.
        src: SsaOperand,
    },
    /// Perceus drop.
    Drop {
        /// Dropped operand.
        value: SsaOperand,
    },
    /// Perceus allocation reuse.
    Reuse {
        /// Defined value.
        dest: SsaValueId,
        /// Reused source operand.
        src: SsaOperand,
        /// Allocated (payload) type.
        ty: MirType,
        /// Payload size in bytes.
        size: usize,
    },
    /// `when` guard with an early-return body.
    WhenGuard {
        /// Defined value.
        dest: SsaValueId,
        /// Guard condition.
        condition: SsaOperand,
        /// Guard body.
        body: SsaOperand,
    },
}

impl SsaInstruction {
    /// Value defined by this instruction, if any.
    #[must_use]
    pub const fn dest(&self) -> Option<SsaValueId> {
        match self {
            Self::Assign { dest, .. }
            | Self::BinaryOp { dest, .. }
            | Self::UnaryOp { dest, .. }
            | Self::FieldAccess { dest, .. }
            | Self::ArrayAccess { dest, .. }
            | Self::InitArray { dest, .. }
            | Self::ArrayBinOp { dest, .. }
            | Self::Alloc { dest, .. }
            | Self::Load { dest, .. }
            | Self::Cast { dest, .. }
            | Self::Dup { dest, .. }
            | Self::Reuse { dest, .. }
            | Self::WhenGuard { dest, .. } => Some(*dest),
            Self::Call { dest, .. } => *dest,
            Self::SetField { .. }
            | Self::ArrayStore { .. }
            | Self::Store { .. }
            | Self::Drop { .. } => None,
        }
    }

    /// Visits every value operand.
    pub fn visit_operands(&self, visitor: &mut impl FnMut(SsaOperand)) {
        match self {
            Self::Assign { value, .. } | Self::Cast { value, .. } => visitor(value.clone()),
            Self::BinaryOp { left, right, .. } => {
                visitor(left.clone());
                visitor(right.clone());
            }
            Self::UnaryOp { operand, .. }
            | Self::Load { ptr: operand, .. }
            | Self::Dup { src: operand, .. }
            | Self::Reuse { src: operand, .. }
            | Self::Drop { value: operand } => visitor(operand.clone()),
            Self::Call { func, args, .. } => {
                visitor(func.clone());
                for argument in args {
                    visitor(argument.clone());
                }
            }
            Self::FieldAccess { object, .. } | Self::ArrayAccess { array: object, .. } => {
                visitor(object.clone());
            }
            Self::SetField { object, value, .. } => {
                visitor(object.clone());
                visitor(value.clone());
            }
            Self::ArrayStore {
                array,
                index,
                value,
                ..
            } => {
                visitor(array.clone());
                visitor(index.clone());
                visitor(value.clone());
            }
            Self::InitArray { elems, .. } => {
                for element in elems {
                    visitor(element.clone());
                }
            }
            Self::ArrayBinOp { lhs, rhs, .. } => {
                visitor(lhs.clone());
                visitor(rhs.clone());
            }
            Self::Alloc { .. } => {}
            Self::Store { ptr, value } => {
                visitor(ptr.clone());
                visitor(value.clone());
            }
            Self::WhenGuard {
                condition, body, ..
            } => {
                visitor(condition.clone());
                visitor(body.clone());
            }
        }
    }
}

/// SSA terminator.
#[derive(Clone, Debug)]
pub enum SsaTerminator {
    /// Unconditional jump.
    Branch {
        /// Target block.
        target: SsaBlockId,
    },
    /// Conditional jump.
    CondBranch {
        /// Condition operand.
        cond: SsaOperand,
        /// Taken branch.
        then_block: SsaBlockId,
        /// Fallthrough branch.
        else_block: SsaBlockId,
    },
    /// Function return.
    Return {
        /// Returned value.
        value: Option<SsaOperand>,
    },
    /// No successor.
    Unreachable,
    /// Multi-way switch.
    Switch {
        /// Scrutinee.
        value: SsaOperand,
        /// Cases.
        cases: Vec<(MirConstant, SsaBlockId)>,
        /// Default block.
        default: SsaBlockId,
    },
}

impl SsaTerminator {
    /// Successor blocks in edge order.
    #[must_use]
    pub fn successors(&self) -> Vec<SsaBlockId> {
        match self {
            Self::Branch { target } => vec![*target],
            Self::CondBranch {
                then_block,
                else_block,
                ..
            } => vec![*then_block, *else_block],
            Self::Switch { cases, default, .. } => {
                let mut out: Vec<SsaBlockId> = cases.iter().map(|(_, block)| *block).collect();
                out.push(*default);
                out
            }
            Self::Return { .. } | Self::Unreachable => Vec::new(),
        }
    }
}

/// One SSA basic block.
#[derive(Clone, Debug)]
pub struct SsaBlock {
    /// Block index.
    pub id: SsaBlockId,
    /// Predecessor blocks.
    pub predecessors: Vec<SsaBlockId>,
    /// Phi nodes, in insertion order.
    pub phis: Vec<SsaPhi>,
    /// Instructions.
    pub instructions: Vec<SsaInstruction>,
    /// Terminator.
    pub terminator: SsaTerminator,
}

/// How an SSA value was produced.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SsaValueKind {
    /// Function parameter at `index`.
    Parameter(usize),
    /// Result of an instruction.
    Instruction,
    /// Result of a phi node.
    Phi,
}

/// Metadata for one SSA value.
#[derive(Clone, Debug)]
pub struct SsaValue {
    /// Value type.
    pub ty: MirType,
    /// Block that defines the value.
    pub block: SsaBlockId,
    /// Definition kind.
    pub kind: SsaValueKind,
}

/// One function in SSA form.
#[derive(Clone, Debug)]
pub struct SsaFunction {
    /// Function name.
    pub name: String,
    /// Parameter values by index.
    pub parameters: Vec<SsaValueId>,
    /// Parameter types by index.
    pub parameter_types: Vec<MirType>,
    /// Return type.
    pub return_type: MirType,
    /// Blocks; block `i` has id `i`.
    pub blocks: Vec<SsaBlock>,
    /// All values, indexed by [`SsaValueId`].
    pub values: Vec<SsaValue>,
}

impl SsaFunction {
    /// Entry block.
    #[must_use]
    pub fn entry_block(&self) -> Option<&SsaBlock> {
        self.blocks.first()
    }

    /// Number of SSA values.
    #[must_use]
    pub fn value_count(&self) -> usize {
        self.values.len()
    }

    /// Value metadata for `value`.
    #[must_use]
    pub fn value(&self, value: SsaValueId) -> Option<&SsaValue> {
        self.values.get(value)
    }
}

/// SSA module: one function per non-extern MIR function.
#[derive(Clone, Debug)]
pub struct SsaModule {
    /// Module name.
    pub name: String,
    /// Converted functions.
    pub functions: Vec<SsaFunction>,
}

/// SSA construction or verification failure.
#[derive(Clone, Debug, PartialEq, Eq, Error)]
pub enum SsaError {
    /// A terminator references a block id absent from the function.
    #[error("function `{function}` references unknown block {block}")]
    UnknownBlock {
        /// Function name.
        function: String,
        /// Missing block id.
        block: MirBlockId,
    },
    /// A local is read before any definition on that path.
    #[error("function `{function}` uses local {local} before definition in block {block}")]
    UndefinedLocal {
        /// Function name.
        function: String,
        /// Uninitialized local.
        local: MirLocalId,
        /// Block where the use occurs.
        block: MirBlockId,
    },
    /// A `Param` operand has no matching parameter.
    #[error("function `{function}` references missing parameter {index}")]
    UnknownParameter {
        /// Function name.
        function: String,
        /// Parameter index.
        index: usize,
    },
    /// A phi node has no value for one incoming edge.
    #[error(
        "function `{function}` phi for local {local} in block {block} misses a value from block {predecessor}"
    )]
    MissingPhiValue {
        /// Function name.
        function: String,
        /// Local merged by the phi.
        local: MirLocalId,
        /// Phi block.
        block: SsaBlockId,
        /// Predecessor without a value.
        predecessor: SsaBlockId,
    },
    /// Verification found a structural problem.
    #[error("function `{function}`: {message}")]
    Invalid {
        /// Function name.
        function: String,
        /// Description of the violation.
        message: String,
    },
}

/// Converts every non-extern function in `module` to SSA form.
///
/// # Errors
///
/// Returns [`SsaError`] when the MIR reads an undefined local, references a
/// missing block, or otherwise cannot be put in valid SSA form.
pub fn lower_mir_to_ssa(module: &MirModule) -> Result<SsaModule, SsaError> {
    let mut functions = Vec::new();
    for function in &module.functions {
        if function.is_extern || function.blocks.is_empty() {
            continue;
        }
        functions.push(lower_function_to_ssa(function)?);
    }
    Ok(SsaModule {
        name: module.name.clone(),
        functions,
    })
}

/// Converts one MIR function to SSA form and verifies it.
///
/// # Errors
///
/// See [`lower_mir_to_ssa`].
pub fn lower_function_to_ssa(function: &MirFunction) -> Result<SsaFunction, SsaError> {
    let mut builder = FunctionBuilder::new(function)?;
    builder.place_phis()?;
    builder.rename()?;
    builder.finish()
}

/// Verifies an SSA module produced by this module (or by a future pass).
///
/// # Errors
///
/// Returns every violation found; an empty result means valid SSA.
pub fn verify_ssa(module: &SsaModule) -> Result<(), Vec<SsaError>> {
    let mut errors = Vec::new();
    for function in &module.functions {
        verify_function(function, &mut errors);
    }
    if errors.is_empty() {
        Ok(())
    } else {
        Err(errors)
    }
}

fn verify_function(function: &SsaFunction, errors: &mut Vec<SsaError>) {
    let invalid = |message: String| SsaError::Invalid {
        function: function.name.clone(),
        message,
    };
    let block_count = function.blocks.len();
    let value_count = function.values.len();

    let mut definitions = vec![0usize; value_count];
    for (index, &value) in function.parameters.iter().enumerate() {
        if value >= value_count {
            errors.push(invalid(format!(
                "parameter {index} references value {value}"
            )));
            continue;
        }
        definitions[value] += 1;
        match function.values[value].kind {
            SsaValueKind::Parameter(parameter_index) if parameter_index == index => {}
            SsaValueKind::Parameter(parameter_index) => errors.push(invalid(format!(
                "parameter {index} maps to value {value} declared as parameter {parameter_index}"
            ))),
            SsaValueKind::Instruction | SsaValueKind::Phi => errors.push(invalid(format!(
                "parameter {index} maps to value {value} that is not a parameter"
            ))),
        }
    }
    for (block_index, block) in function.blocks.iter().enumerate() {
        if block.id != block_index {
            errors.push(invalid(format!(
                "block at index {block_index} has id {}",
                block.id
            )));
        }
        for (index, phi) in block.phis.iter().enumerate() {
            if phi.dest >= value_count {
                errors.push(invalid(format!(
                    "block {block_index} phi {index} dest out of range"
                )));
                continue;
            }
            definitions[phi.dest] += 1;
            if phi.incoming.len() != block.predecessors.len() {
                errors.push(invalid(format!(
                    "block {block_index} phi {index} has {} incoming values for {} predecessors",
                    phi.incoming.len(),
                    block.predecessors.len()
                )));
            }
            for (predecessor, value) in &phi.incoming {
                if *predecessor >= block_count {
                    errors.push(invalid(format!(
                        "block {block_index} phi {index} references block {predecessor}"
                    )));
                } else if !block.predecessors.contains(predecessor) {
                    errors.push(invalid(format!(
                        "block {block_index} phi {index} references non-predecessor {predecessor}"
                    )));
                }
                if *value >= value_count {
                    errors.push(invalid(format!(
                        "block {block_index} phi {index} references value {value}"
                    )));
                }
            }
        }
        for (index, instruction) in block.instructions.iter().enumerate() {
            if let Some(dest) = instruction.dest() {
                if dest >= value_count {
                    errors.push(invalid(format!(
                        "block {block_index} instruction {index} dest out of range"
                    )));
                } else {
                    definitions[dest] += 1;
                }
            }
            instruction.visit_operands(&mut |operand| {
                if let SsaOperand::Value(value) = operand {
                    if value >= value_count {
                        errors.push(invalid(format!(
                            "block {block_index} instruction {index} references value {value}"
                        )));
                    }
                }
            });
        }
        match &block.terminator {
            SsaTerminator::Branch { target } => {
                if *target >= block_count {
                    errors.push(invalid(format!(
                        "block {block_index} branches to unknown block {target}"
                    )));
                }
            }
            SsaTerminator::CondBranch {
                cond,
                then_block,
                else_block,
            } => {
                for target in [then_block, else_block] {
                    if *target >= block_count {
                        errors.push(invalid(format!(
                            "block {block_index} branches to unknown block {target}"
                        )));
                    }
                }
                check_operand(
                    cond,
                    block_index,
                    "condition",
                    value_count,
                    &invalid,
                    errors,
                );
            }
            SsaTerminator::Return { value } => {
                if let Some(operand) = value {
                    check_operand(
                        operand,
                        block_index,
                        "return",
                        value_count,
                        &invalid,
                        errors,
                    );
                }
            }
            SsaTerminator::Unreachable => {}
            SsaTerminator::Switch {
                value,
                cases,
                default,
            } => {
                check_operand(value, block_index, "switch", value_count, &invalid, errors);
                for (_, target) in cases {
                    if *target >= block_count {
                        errors.push(invalid(format!(
                            "block {block_index} switch targets unknown block {target}"
                        )));
                    }
                }
                if *default >= block_count {
                    errors.push(invalid(format!(
                        "block {block_index} switch default targets unknown block {default}"
                    )));
                }
            }
        }
    }

    for (value, count) in definitions.iter().enumerate() {
        if *count != 1 {
            errors.push(invalid(format!("value {value} has {count} definitions")));
        }
    }
    for (value, metadata) in function.values.iter().enumerate() {
        if metadata.block >= block_count {
            errors.push(invalid(format!(
                "value {value} is defined in unknown block {}",
                metadata.block
            )));
        }
    }

    // Dominance: every ordinary use must be dominated by its definition, and
    // every phi incoming value must dominate the corresponding edge.
    if block_count == 0
        || function
            .values
            .iter()
            .any(|value| value.block >= block_count)
    {
        return;
    }
    let mut successors = vec![Vec::new(); block_count];
    for (block_index, block) in function.blocks.iter().enumerate() {
        for target in block.terminator.successors() {
            if target < block_count && !successors[block_index].contains(&target) {
                successors[block_index].push(target);
            }
        }
    }
    let predecessors = FunctionBuilder::build_predecessors(block_count, &successors);
    let (dominators, _) = FunctionBuilder::compute_dominators(block_count, &predecessors);
    let dominates = |value: SsaValueId, block: SsaBlockId| -> bool {
        function.values.get(value).is_some_and(|metadata| {
            metadata.block < block_count && dominators[block][metadata.block]
        })
    };

    for (block_index, block) in function.blocks.iter().enumerate() {
        // Values available at block entry: parameters (defined at entry) and
        // this block's phi results. Uses of any other value defined in this
        // same block must come after its defining instruction.
        let mut defined_before: HashSet<SsaValueId> = block
            .phis
            .iter()
            .map(|phi| phi.dest)
            .chain(function.parameters.iter().copied())
            .filter(|value| {
                function
                    .values
                    .get(*value)
                    .is_some_and(|metadata| metadata.block == block_index)
            })
            .collect();
        for (index, instruction) in block.instructions.iter().enumerate() {
            instruction.visit_operands(&mut |operand| {
                if let SsaOperand::Value(value) = operand {
                    if !dominates(value, block_index) {
                        errors.push(invalid(format!(
                            "block {block_index} instruction {index} uses value {value} outside its definition"
                        )));
                    } else if function
                        .values
                        .get(value)
                        .is_some_and(|metadata| metadata.block == block_index)
                        && !defined_before.contains(&value)
                    {
                        errors.push(invalid(format!(
                            "block {block_index} instruction {index} uses value {value} before its definition in the same block"
                        )));
                    }
                }
            });
            if let Some(dest) = instruction.dest() {
                defined_before.insert(dest);
            }
        }
        for (index, phi) in block.phis.iter().enumerate() {
            for (predecessor, value) in &phi.incoming {
                if *predecessor < block_count
                    && *value < value_count
                    && !dominates(*value, *predecessor)
                {
                    errors.push(invalid(format!(
                        "block {block_index} phi {index} takes value {value} on edge {predecessor} outside its definition"
                    )));
                }
            }
        }
        match &block.terminator {
            SsaTerminator::CondBranch { cond, .. } => {
                if let SsaOperand::Value(value) = cond {
                    if !dominates(*value, block_index) {
                        errors.push(invalid(format!(
                            "block {block_index} condition uses value {value} outside its definition"
                        )));
                    }
                }
            }
            SsaTerminator::Return {
                value: Some(SsaOperand::Value(value)),
            } => {
                if !dominates(*value, block_index) {
                    errors.push(invalid(format!(
                        "block {block_index} return uses value {value} outside its definition"
                    )));
                }
            }
            SsaTerminator::Switch {
                value: SsaOperand::Value(value),
                ..
            } => {
                if !dominates(*value, block_index) {
                    errors.push(invalid(format!(
                        "block {block_index} switch uses value {value} outside its definition"
                    )));
                }
            }
            SsaTerminator::Branch { .. }
            | SsaTerminator::Return { value: None }
            | SsaTerminator::Unreachable
            | SsaTerminator::Return {
                value: Some(SsaOperand::Constant(_) | SsaOperand::Global(_)),
            }
            | SsaTerminator::Switch {
                value: SsaOperand::Constant(_) | SsaOperand::Global(_),
                ..
            } => {}
        }
    }
}

fn check_operand(
    operand: &SsaOperand,
    block: SsaBlockId,
    context: &str,
    value_count: usize,
    invalid: &impl Fn(String) -> SsaError,
    errors: &mut Vec<SsaError>,
) {
    if let SsaOperand::Value(value) = operand {
        if *value >= value_count {
            errors.push(invalid(format!(
                "block {block} {context} references value {value}"
            )));
        }
    }
}

struct FunctionBuilder<'a> {
    function: &'a MirFunction,
    /// Index into `function.blocks` for every retained SSA block.
    source_blocks: Vec<usize>,
    id_to_index: HashMap<MirBlockId, usize>,
    successors: Vec<Vec<usize>>,
    idoms: Vec<Option<usize>>,
    frontiers: Vec<HashSet<usize>>,
    live_in: Vec<HashSet<MirLocalId>>,
    blocks: Vec<SsaBlock>,
    values: Vec<SsaValue>,
    parameter_values: Vec<SsaValueId>,
    stacks: HashMap<MirLocalId, Vec<SsaValueId>>,
    error: Option<SsaError>,
}

impl<'a> FunctionBuilder<'a> {
    fn new(function: &'a MirFunction) -> Result<Self, SsaError> {
        let mut full_map = HashMap::new();
        for (index, block) in function.blocks.iter().enumerate() {
            full_map.insert(block.id, index);
        }
        let full_successors = Self::build_successors(function, &full_map)?;

        // Drop code that cannot be reached from the entry block. Keeping it
        // would produce SSA values outside any dominator tree, and it is dead
        // by construction.
        let mut reachable = vec![false; function.blocks.len()];
        let mut pending = Vec::new();
        if !reachable.is_empty() {
            reachable[0] = true;
            pending.push(0usize);
        }
        while let Some(block) = pending.pop() {
            for successor in &full_successors[block] {
                if !reachable[*successor] {
                    reachable[*successor] = true;
                    pending.push(*successor);
                }
            }
        }

        let mut old_to_new = vec![None; function.blocks.len()];
        let mut source_blocks = Vec::new();
        for (index, is_reachable) in reachable.iter().enumerate() {
            if *is_reachable {
                old_to_new[index] = Some(source_blocks.len());
                source_blocks.push(index);
            }
        }
        let block_count = source_blocks.len();
        let mut successors = vec![Vec::new(); block_count];
        for (old, new) in old_to_new.iter().enumerate() {
            let Some(new) = new else { continue };
            for successor in &full_successors[old] {
                if let Some(mapped) = old_to_new[*successor] {
                    if !successors[*new].contains(&mapped) {
                        successors[*new].push(mapped);
                    }
                }
            }
        }
        let predecessors = Self::build_predecessors(block_count, &successors);
        let (_dominators, idoms) = Self::compute_dominators(block_count, &predecessors);
        let frontiers = Self::compute_frontiers(&predecessors, &idoms);
        let live_in = Self::compute_liveness(function, &source_blocks, &successors);

        let mut id_to_index = HashMap::new();
        for (new, old) in source_blocks.iter().enumerate() {
            id_to_index.insert(function.blocks[*old].id, new);
        }

        let mut blocks = Vec::with_capacity(block_count);
        for (index, block_predecessors) in predecessors.iter().enumerate() {
            blocks.push(SsaBlock {
                id: index,
                predecessors: block_predecessors.clone(),
                phis: Vec::new(),
                instructions: Vec::new(),
                terminator: SsaTerminator::Unreachable,
            });
        }
        let parameter_values = Vec::with_capacity(function.parameters.len());
        Ok(Self {
            function,
            source_blocks,
            id_to_index,
            successors,
            idoms,
            frontiers,
            live_in,
            blocks,
            values: Vec::new(),
            parameter_values,
            stacks: HashMap::new(),
            error: None,
        })
    }

    fn build_successors(
        function: &MirFunction,
        id_to_index: &HashMap<MirBlockId, usize>,
    ) -> Result<Vec<Vec<usize>>, SsaError> {
        let mut successors = Vec::with_capacity(function.blocks.len());
        for block in &function.blocks {
            let mut edges = Vec::new();
            let targets: Vec<MirBlockId> = match &block.terminator {
                MirTerminator::Branch { target } => vec![*target],
                MirTerminator::CondBranch {
                    then_block,
                    else_block,
                    ..
                } => vec![*then_block, *else_block],
                MirTerminator::Switch { cases, default, .. } => {
                    let mut targets: Vec<MirBlockId> =
                        cases.iter().map(|(_, block)| *block).collect();
                    targets.push(*default);
                    targets
                }
                MirTerminator::Return { .. } | MirTerminator::Unreachable => Vec::new(),
            };
            for target in targets {
                let index = id_to_index
                    .get(&target)
                    .copied()
                    .ok_or(SsaError::UnknownBlock {
                        function: function.name.clone(),
                        block: target,
                    })?;
                if !edges.contains(&index) {
                    edges.push(index);
                }
            }
            successors.push(edges);
        }
        Ok(successors)
    }

    fn build_predecessors(count: usize, successors: &[Vec<usize>]) -> Vec<Vec<usize>> {
        let mut predecessors = vec![Vec::new(); count];
        for (block, edges) in successors.iter().enumerate() {
            for target in edges {
                predecessors[*target].push(block);
            }
        }
        predecessors
    }

    fn compute_dominators(
        block_count: usize,
        predecessors: &[Vec<usize>],
    ) -> (Vec<Vec<bool>>, Vec<Option<usize>>) {
        if block_count == 0 {
            return (Vec::new(), Vec::new());
        }
        let entry = 0usize;
        let mut dominators = vec![vec![true; block_count]; block_count];
        dominators[entry] = vec![false; block_count];
        dominators[entry][entry] = true;

        loop {
            let mut changed = false;
            for block in 0..block_count {
                if block == entry {
                    continue;
                }
                if predecessors[block].is_empty() {
                    let mut set = vec![false; block_count];
                    set[block] = true;
                    if set != dominators[block] {
                        dominators[block] = set;
                        changed = true;
                    }
                    continue;
                }
                let mut set = vec![true; block_count];
                for predecessor in &predecessors[block] {
                    for (slot, dominated) in set.iter_mut().zip(&dominators[*predecessor]) {
                        *slot &= *dominated;
                    }
                }
                set[block] = true;
                if set != dominators[block] {
                    dominators[block] = set;
                    changed = true;
                }
            }
            if !changed {
                break;
            }
        }

        let mut idoms = vec![None; block_count];
        for block in 0..block_count {
            if block == entry {
                continue;
            }
            let mut best: Option<(usize, usize)> = None;
            for (candidate, is_dominator) in dominators[block].iter().enumerate() {
                if candidate == block || !*is_dominator {
                    continue;
                }
                let depth = dominators[candidate].iter().filter(|value| **value).count();
                if best.is_none_or(|(_, best_depth)| depth > best_depth) {
                    best = Some((candidate, depth));
                }
            }
            idoms[block] = best.map(|(candidate, _)| candidate);
        }
        (dominators, idoms)
    }

    fn compute_frontiers(
        predecessors: &[Vec<usize>],
        idoms: &[Option<usize>],
    ) -> Vec<HashSet<usize>> {
        let mut frontiers = vec![HashSet::new(); predecessors.len()];
        for block in 0..predecessors.len() {
            if predecessors[block].len() < 2 {
                continue;
            }
            let Some(immediate) = idoms[block] else {
                continue;
            };
            for &predecessor in &predecessors[block] {
                let mut runner = predecessor;
                while runner != immediate {
                    frontiers[runner].insert(block);
                    match idoms[runner] {
                        Some(next) => runner = next,
                        None => break,
                    }
                }
            }
        }
        frontiers
    }

    /// Backward liveness over the retained CFG. Phi placement is pruned to
    /// locals that are live on entry to a block; without this, a dead
    /// statement-expression result would demand a value on a path that never
    /// defined it.
    fn compute_liveness(
        function: &MirFunction,
        source_blocks: &[usize],
        successors: &[Vec<usize>],
    ) -> Vec<HashSet<MirLocalId>> {
        let mut uses = vec![HashSet::new(); source_blocks.len()];
        let mut defs = vec![HashSet::new(); source_blocks.len()];
        for (new, old) in source_blocks.iter().enumerate() {
            let mut defined = HashSet::new();
            for instruction in &function.blocks[*old].instructions {
                visit_instruction_operands(instruction, &mut |operand| {
                    if let MirOperand::Local(local) = operand {
                        if !defined.contains(local) {
                            uses[new].insert(*local);
                        }
                    }
                });
                if let Some(local) = instruction_dest(instruction) {
                    defined.insert(local);
                }
            }
            visit_terminator_operands(&function.blocks[*old].terminator, &mut |operand| {
                if let MirOperand::Local(local) = operand {
                    if !defined.contains(local) {
                        uses[new].insert(*local);
                    }
                }
            });
            defs[new] = defined;
        }

        let mut live_in = vec![HashSet::new(); source_blocks.len()];
        let mut live_out = vec![HashSet::new(); source_blocks.len()];
        loop {
            let mut changed = false;
            for block in (0..source_blocks.len()).rev() {
                let mut out = HashSet::new();
                for successor in &successors[block] {
                    out.extend(live_in[*successor].iter().copied());
                }
                let mut input = uses[block].clone();
                for local in &out {
                    if !defs[block].contains(local) {
                        input.insert(*local);
                    }
                }
                if out != live_out[block] || input != live_in[block] {
                    live_out[block] = out;
                    live_in[block] = input;
                    changed = true;
                }
            }
            if !changed {
                break;
            }
        }
        live_in
    }

    fn block_type(&self, local: MirLocalId) -> MirType {
        if let Some(ty) = self.function.locals.get(&local) {
            return ty.clone();
        }
        self.function
            .parameters
            .iter()
            .find(|parameter| self.function.name_to_local.get(&parameter.name) == Some(&local))
            .map_or(MirType::Unknown, |parameter| parameter.ty.clone())
    }

    fn new_value(&mut self, ty: MirType, block: usize, kind: SsaValueKind) -> SsaValueId {
        let id = self.values.len();
        self.values.push(SsaValue { ty, block, kind });
        id
    }

    fn push_local(&mut self, local: MirLocalId, value: SsaValueId) {
        self.stacks.entry(local).or_default().push(value);
    }

    fn place_phis(&mut self) -> Result<(), SsaError> {
        let mut definitions: HashMap<MirLocalId, HashSet<usize>> = HashMap::new();
        for block_index in 0..self.source_blocks.len() {
            let source = self.source_blocks[block_index];
            let block = &self.function.blocks[source];
            for instruction in &block.instructions {
                if let Some(local) = instruction_dest(instruction) {
                    definitions.entry(local).or_default().insert(block_index);
                }
            }
        }
        for parameter in &self.function.parameters {
            if let Some(local) = self.function.name_to_local.get(&parameter.name) {
                definitions.entry(*local).or_default().insert(0);
            }
        }

        for (local, blocks) in definitions {
            if blocks.len() < 2 {
                continue;
            }
            let mut worklist: Vec<usize> = blocks.into_iter().collect();
            let mut placed = HashSet::new();
            while let Some(block) = worklist.pop() {
                for frontier in self.frontiers[block].clone() {
                    if !placed.insert(frontier) {
                        continue;
                    }
                    // Pruned SSA: a join only needs a phi for a local that is
                    // live on entry. Dead branches must not force a value on
                    // paths that never defined one.
                    if self.live_in[frontier].contains(&local) {
                        let ty = self.block_type(local);
                        let value = self.new_value(ty.clone(), frontier, SsaValueKind::Phi);
                        self.blocks[frontier].phis.push(SsaPhi {
                            dest: value,
                            local,
                            ty,
                            incoming: Vec::new(),
                        });
                    }
                    worklist.push(frontier);
                }
            }
        }
        Ok(())
    }

    fn rename(&mut self) -> Result<(), SsaError> {
        for (index, parameter) in self.function.parameters.iter().enumerate() {
            let value = self.new_value(parameter.ty.clone(), 0, SsaValueKind::Parameter(index));
            self.parameter_values.push(value);
            if let Some(local) = self.function.name_to_local.get(&parameter.name) {
                self.push_local(*local, value);
            }
        }

        let mut children = vec![Vec::new(); self.blocks.len()];
        for (block, idom) in self.idoms.iter().enumerate() {
            if let Some(parent) = idom {
                children[*parent].push(block);
            }
        }
        self.rename_block(0, &children);
        match self.error.take() {
            Some(error) => Err(error),
            None => Ok(()),
        }
    }

    fn rename_block(&mut self, block: usize, children: &[Vec<usize>]) {
        if self.error.is_some() {
            return;
        }
        let mut pushed: Vec<MirLocalId> = Vec::new();

        // Phi destinations are defined on entry to the block.
        for phi_index in 0..self.blocks[block].phis.len() {
            let (local, value) = {
                let phi = &self.blocks[block].phis[phi_index];
                (phi.local, phi.dest)
            };
            self.push_local(local, value);
            pushed.push(local);
        }

        let source = self.source_blocks[block];
        let instructions = self.function.blocks[source].instructions.clone();
        let mut lowered = Vec::with_capacity(instructions.len());
        for instruction in &instructions {
            match self.lower_instruction(block, instruction, &mut pushed) {
                Ok(Some(instruction)) => lowered.push(instruction),
                Ok(None) => {}
                Err(error) => {
                    self.error = Some(error);
                    return;
                }
            }
        }

        let terminator =
            match self.lower_terminator(block, &self.function.blocks[source].terminator) {
                Ok(terminator) => terminator,
                Err(error) => {
                    self.error = Some(error);
                    return;
                }
            };

        // Fill each successor's phis with the value current at the end of this
        // block's execution.
        for successor in self.successors[block].clone() {
            for phi_index in 0..self.blocks[successor].phis.len() {
                let (local, phi_block) = {
                    let phi = &self.blocks[successor].phis[phi_index];
                    (phi.local, successor)
                };
                let value = self
                    .stacks
                    .get(&local)
                    .and_then(|stack| stack.last())
                    .copied();
                match value {
                    Some(value) => {
                        if let Some(phi) = self.blocks[phi_block].phis.get_mut(phi_index) {
                            phi.incoming.push((block, value));
                        }
                    }
                    None => {
                        self.error = Some(SsaError::MissingPhiValue {
                            function: self.function.name.clone(),
                            local,
                            block: phi_block,
                            predecessor: block,
                        });
                        return;
                    }
                }
            }
        }

        self.blocks[block].instructions = lowered;
        self.blocks[block].terminator = terminator;

        for child in children[block].clone() {
            self.rename_block(child, children);
            if self.error.is_some() {
                return;
            }
        }

        for local in pushed.into_iter().rev() {
            if let Some(stack) = self.stacks.get_mut(&local) {
                stack.pop();
            }
        }
    }

    fn lower_operand(&self, block: usize, operand: &MirOperand) -> Result<SsaOperand, SsaError> {
        match operand {
            MirOperand::Local(local) => self
                .stacks
                .get(local)
                .and_then(|stack| stack.last())
                .copied()
                .map(SsaOperand::Value)
                .ok_or_else(|| SsaError::UndefinedLocal {
                    function: self.function.name.clone(),
                    local: *local,
                    block,
                }),
            MirOperand::Param(index) => self
                .parameter_values
                .get(*index)
                .copied()
                .map(SsaOperand::Value)
                .ok_or(SsaError::UnknownParameter {
                    function: self.function.name.clone(),
                    index: *index,
                }),
            MirOperand::Constant(constant) => Ok(SsaOperand::Constant(constant.clone())),
            MirOperand::Global(name) => Ok(SsaOperand::Global(name.clone())),
        }
    }

    fn define(
        &mut self,
        block: usize,
        local: MirLocalId,
        pushed: &mut Vec<MirLocalId>,
    ) -> SsaValueId {
        let ty = self.block_type(local);
        let value = self.new_value(ty, block, SsaValueKind::Instruction);
        self.push_local(local, value);
        pushed.push(local);
        value
    }

    fn lower_instruction(
        &mut self,
        block: usize,
        instruction: &MirInstruction,
        pushed: &mut Vec<MirLocalId>,
    ) -> Result<Option<SsaInstruction>, SsaError> {
        let operand = |builder: &Self, operand: &MirOperand| builder.lower_operand(block, operand);
        let lowered = match instruction {
            MirInstruction::Assign { dest, value } => {
                // Operands are renamed before the destination is pushed: an
                // instruction like `x = x + 1` must read the previous version
                // of `x`, never the value it is about to define.
                let value = operand(self, value)?;
                SsaInstruction::Assign {
                    dest: self.define(block, *dest, pushed),
                    value,
                }
            }
            MirInstruction::BinaryOp {
                dest,
                op,
                left,
                right,
            } => {
                let left = operand(self, left)?;
                let right = operand(self, right)?;
                SsaInstruction::BinaryOp {
                    dest: self.define(block, *dest, pushed),
                    op: *op,
                    left,
                    right,
                }
            }
            MirInstruction::UnaryOp {
                dest,
                op,
                operand: value,
            } => {
                let value = operand(self, value)?;
                SsaInstruction::UnaryOp {
                    dest: self.define(block, *dest, pushed),
                    op: *op,
                    operand: value,
                }
            }
            MirInstruction::Call { dest, func, args } => {
                let func = operand(self, func)?;
                let mut lowered_args = Vec::with_capacity(args.len());
                for argument in args {
                    lowered_args.push(operand(self, argument)?);
                }
                let dest = dest.map(|dest| self.define(block, dest, pushed));
                SsaInstruction::Call {
                    dest,
                    func,
                    args: lowered_args,
                }
            }
            MirInstruction::FieldAccess {
                dest,
                object,
                field,
            } => {
                let object = operand(self, object)?;
                SsaInstruction::FieldAccess {
                    dest: self.define(block, *dest, pushed),
                    object,
                    field: field.clone(),
                }
            }
            MirInstruction::SetField {
                object,
                field,
                value,
            } => {
                let object = operand(self, object)?;
                let value = operand(self, value)?;
                SsaInstruction::SetField {
                    object,
                    field: field.clone(),
                    value,
                }
            }
            MirInstruction::ArrayAccess { dest, array, index } => {
                let array = operand(self, array)?;
                let index = operand(self, index)?;
                SsaInstruction::ArrayAccess {
                    dest: self.define(block, *dest, pushed),
                    array,
                    index,
                }
            }
            MirInstruction::ArrayStore {
                array,
                index,
                value,
            } => {
                let array = operand(self, array)?;
                let index = operand(self, index)?;
                let value = operand(self, value)?;
                SsaInstruction::ArrayStore {
                    array,
                    index,
                    value,
                }
            }
            MirInstruction::InitArray { dest, elem, elems } => {
                let mut lowered_elems = Vec::with_capacity(elems.len());
                for element in elems {
                    lowered_elems.push(operand(self, element)?);
                }
                SsaInstruction::InitArray {
                    dest: self.define(block, *dest, pushed),
                    elem: elem.clone(),
                    elems: lowered_elems,
                }
            }
            MirInstruction::ArrayBinOp { dest, op, lhs, rhs } => {
                let lhs = operand(self, lhs)?;
                let rhs = operand(self, rhs)?;
                SsaInstruction::ArrayBinOp {
                    dest: self.define(block, *dest, pushed),
                    op: *op,
                    lhs,
                    rhs,
                }
            }
            MirInstruction::Alloc { dest, ty, size } => SsaInstruction::Alloc {
                dest: self.define(block, *dest, pushed),
                ty: ty.clone(),
                size: *size,
            },
            MirInstruction::Load { dest, ptr } => {
                let ptr = operand(self, ptr)?;
                SsaInstruction::Load {
                    dest: self.define(block, *dest, pushed),
                    ptr,
                }
            }
            MirInstruction::Store { ptr, value } => {
                let ptr = operand(self, ptr)?;
                let value = operand(self, value)?;
                SsaInstruction::Store { ptr, value }
            }
            MirInstruction::Cast { dest, value, ty } => {
                let value = operand(self, value)?;
                SsaInstruction::Cast {
                    dest: self.define(block, *dest, pushed),
                    value,
                    ty: ty.clone(),
                }
            }
            MirInstruction::Dup { dest, src } => {
                let src = operand(self, src)?;
                SsaInstruction::Dup {
                    dest: self.define(block, *dest, pushed),
                    src,
                }
            }
            MirInstruction::Drop { value } => {
                let value = operand(self, value)?;
                SsaInstruction::Drop { value }
            }
            MirInstruction::Reuse {
                dest,
                src,
                ty,
                size,
            } => {
                let src = operand(self, src)?;
                SsaInstruction::Reuse {
                    dest: self.define(block, *dest, pushed),
                    src,
                    ty: ty.clone(),
                    size: *size,
                }
            }
            MirInstruction::WhenGuard {
                dest,
                condition,
                body,
            } => {
                let condition = operand(self, condition)?;
                let body = operand(self, body)?;
                SsaInstruction::WhenGuard {
                    dest: self.define(block, *dest, pushed),
                    condition,
                    body,
                }
            }
        };
        Ok(Some(lowered))
    }

    fn block_index(&self, block: MirBlockId) -> Result<usize, SsaError> {
        self.id_to_index
            .get(&block)
            .copied()
            .ok_or(SsaError::UnknownBlock {
                function: self.function.name.clone(),
                block,
            })
    }

    fn lower_terminator(
        &self,
        block: usize,
        terminator: &MirTerminator,
    ) -> Result<SsaTerminator, SsaError> {
        Ok(match terminator {
            MirTerminator::Branch { target } => SsaTerminator::Branch {
                target: self.block_index(*target)?,
            },
            MirTerminator::CondBranch {
                cond,
                then_block,
                else_block,
            } => SsaTerminator::CondBranch {
                cond: self.lower_operand(block, cond)?,
                then_block: self.block_index(*then_block)?,
                else_block: self.block_index(*else_block)?,
            },
            MirTerminator::Return { value } => SsaTerminator::Return {
                value: match value {
                    Some(value) => Some(self.lower_operand(block, value)?),
                    None => None,
                },
            },
            MirTerminator::Unreachable => SsaTerminator::Unreachable,
            MirTerminator::Switch {
                value,
                cases,
                default,
            } => {
                let mut lowered_cases = Vec::with_capacity(cases.len());
                for (constant, target) in cases {
                    lowered_cases.push((constant.clone(), self.block_index(*target)?));
                }
                SsaTerminator::Switch {
                    value: self.lower_operand(block, value)?,
                    cases: lowered_cases,
                    default: self.block_index(*default)?,
                }
            }
        })
    }

    fn finish(self) -> Result<SsaFunction, SsaError> {
        let function = SsaFunction {
            name: self.function.name.clone(),
            parameters: self.parameter_values,
            parameter_types: self
                .function
                .parameters
                .iter()
                .map(|parameter| parameter.ty.clone())
                .collect(),
            return_type: self.function.return_type.clone(),
            blocks: self.blocks,
            values: self.values,
        };
        let mut errors = Vec::new();
        verify_function(&function, &mut errors);
        if let Some(error) = errors.into_iter().next() {
            return Err(error);
        }
        Ok(function)
    }
}

fn visit_instruction_operands(instruction: &MirInstruction, visitor: &mut impl FnMut(&MirOperand)) {
    match instruction {
        MirInstruction::Assign { value, .. }
        | MirInstruction::UnaryOp { operand: value, .. }
        | MirInstruction::Cast { value, .. }
        | MirInstruction::Dup { src: value, .. }
        | MirInstruction::Reuse { src: value, .. }
        | MirInstruction::Drop { value } => visitor(value),
        MirInstruction::BinaryOp { left, right, .. }
        | MirInstruction::ArrayBinOp {
            lhs: left,
            rhs: right,
            ..
        } => {
            visitor(left);
            visitor(right);
        }
        MirInstruction::Call { func, args, .. } => {
            visitor(func);
            for argument in args {
                visitor(argument);
            }
        }
        MirInstruction::FieldAccess { object, .. } => visitor(object),
        MirInstruction::SetField { object, value, .. } => {
            visitor(object);
            visitor(value);
        }
        MirInstruction::ArrayAccess { array, index, .. } => {
            visitor(array);
            visitor(index);
        }
        MirInstruction::ArrayStore {
            array,
            index,
            value,
        } => {
            visitor(array);
            visitor(index);
            visitor(value);
        }
        MirInstruction::InitArray { elems, .. } => {
            for element in elems {
                visitor(element);
            }
        }
        MirInstruction::Alloc { .. } => {}
        MirInstruction::Load { ptr, .. } => visitor(ptr),
        MirInstruction::Store { ptr, value } => {
            visitor(ptr);
            visitor(value);
        }
        MirInstruction::WhenGuard {
            condition, body, ..
        } => {
            visitor(condition);
            visitor(body);
        }
    }
}

fn visit_terminator_operands(terminator: &MirTerminator, visitor: &mut impl FnMut(&MirOperand)) {
    match terminator {
        MirTerminator::CondBranch { cond, .. } => visitor(cond),
        MirTerminator::Return { value: Some(value) } => visitor(value),
        MirTerminator::Switch { value, .. } => visitor(value),
        MirTerminator::Branch { .. }
        | MirTerminator::Return { value: None }
        | MirTerminator::Unreachable => {}
    }
}

fn instruction_dest(instruction: &MirInstruction) -> Option<MirLocalId> {
    match instruction {
        MirInstruction::Assign { dest, .. }
        | MirInstruction::BinaryOp { dest, .. }
        | MirInstruction::UnaryOp { dest, .. }
        | MirInstruction::FieldAccess { dest, .. }
        | MirInstruction::ArrayAccess { dest, .. }
        | MirInstruction::InitArray { dest, .. }
        | MirInstruction::ArrayBinOp { dest, .. }
        | MirInstruction::Alloc { dest, .. }
        | MirInstruction::Load { dest, .. }
        | MirInstruction::Cast { dest, .. }
        | MirInstruction::Dup { dest, .. }
        | MirInstruction::Reuse { dest, .. }
        | MirInstruction::WhenGuard { dest, .. } => Some(*dest),
        MirInstruction::Call { dest, .. } => *dest,
        MirInstruction::SetField { .. }
        | MirInstruction::ArrayStore { .. }
        | MirInstruction::Store { .. }
        | MirInstruction::Drop { .. } => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::mir::{MirBasicBlock, MirBlockId, MirBuilder, MirParameter};

    fn function_from_blocks(blocks: Vec<MirBasicBlock>, locals: Vec<MirType>) -> MirFunction {
        let mut builder = MirBuilder::new("test");
        let parameters = vec![MirParameter {
            name: "x".to_string(),
            ty: MirType::Int(64),
            index: 0,
        }];
        builder.create_function("f", parameters, MirType::Int(64));
        builder.set_current_function(0);
        for ty in locals {
            builder.create_local(ty);
        }
        for block in blocks {
            builder.add_block(block);
        }
        let mut module = builder.build();
        module.functions.remove(0)
    }

    fn empty_block(id: MirBlockId, terminator: MirTerminator) -> MirBasicBlock {
        MirBasicBlock {
            id,
            instructions: Vec::new(),
            terminator,
        }
    }

    #[test]
    fn straight_line_function_gets_unique_values() {
        let mut block = empty_block(
            0,
            MirTerminator::Return {
                value: Some(MirOperand::Param(0)),
            },
        );
        block.instructions.push(MirInstruction::Assign {
            dest: 0,
            value: MirOperand::Param(0),
        });
        block.instructions.push(MirInstruction::BinaryOp {
            dest: 1,
            op: MirBinOp::Add,
            left: MirOperand::Local(0),
            right: MirOperand::Constant(MirConstant::Int(1)),
        });
        let function = function_from_blocks(vec![block], vec![MirType::Int(64), MirType::Int(64)]);
        let ssa = lower_function_to_ssa(&function).expect("lower to SSA");
        assert_eq!(ssa.values.len(), 3); // parameter, assign, add
        assert_eq!(ssa.blocks[0].instructions.len(), 2);
        assert!(matches!(
            ssa.blocks[0].terminator,
            SsaTerminator::Return {
                value: Some(SsaOperand::Value(_))
            }
        ));
        verify_ssa(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        })
        .expect("valid SSA");
    }

    #[test]
    fn diamond_inserts_phi() {
        // entry: branch on param; then/else assign local 0; join returns local 0.
        let mut entry = empty_block(
            0,
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 1,
                else_block: 2,
            },
        );
        entry.instructions.clear();
        let mut then_block = empty_block(1, MirTerminator::Branch { target: 3 });
        then_block.instructions.push(MirInstruction::Assign {
            dest: 0,
            value: MirOperand::Constant(MirConstant::Int(1)),
        });
        let mut else_block = empty_block(2, MirTerminator::Branch { target: 3 });
        else_block.instructions.push(MirInstruction::Assign {
            dest: 0,
            value: MirOperand::Constant(MirConstant::Int(2)),
        });
        let join = empty_block(
            3,
            MirTerminator::Return {
                value: Some(MirOperand::Local(0)),
            },
        );
        let function = function_from_blocks(
            vec![entry, then_block, else_block, join],
            vec![MirType::Int(64)],
        );
        let ssa = lower_function_to_ssa(&function).expect("lower to SSA");
        assert_eq!(ssa.blocks[3].phis.len(), 1);
        assert_eq!(ssa.blocks[3].phis[0].incoming.len(), 2);
        verify_ssa(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        })
        .expect("valid SSA");
    }

    #[test]
    fn loop_update_reads_the_phi_not_its_own_destination() {
        // i = 0; while cond { i = i + 1 }; return i
        let mut entry = empty_block(0, MirTerminator::Branch { target: 1 });
        entry.instructions.push(MirInstruction::Assign {
            dest: 0,
            value: MirOperand::Constant(MirConstant::Int(0)),
        });
        let header = empty_block(
            1,
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 2,
                else_block: 3,
            },
        );
        let mut body = empty_block(2, MirTerminator::Branch { target: 1 });
        body.instructions.push(MirInstruction::BinaryOp {
            dest: 0,
            op: MirBinOp::Add,
            left: MirOperand::Local(0),
            right: MirOperand::Constant(MirConstant::Int(1)),
        });
        let exit = empty_block(
            3,
            MirTerminator::Return {
                value: Some(MirOperand::Local(0)),
            },
        );
        let function =
            function_from_blocks(vec![entry, header, body, exit], vec![MirType::Int(64)]);
        let ssa = lower_function_to_ssa(&function).expect("lower to SSA");
        let phi = ssa.blocks[1]
            .phis
            .iter()
            .find(|phi| phi.local == 0)
            .expect("loop header phi");
        assert_eq!(phi.incoming.len(), 2);
        match &ssa.blocks[2].instructions[0] {
            SsaInstruction::BinaryOp {
                dest,
                left: SsaOperand::Value(left),
                ..
            } => {
                assert_eq!(*left, phi.dest, "update must read the loop-carried phi");
                assert_ne!(*dest, *left, "update must not read its own result");
            }
            other => panic!("expected binary op in loop body, got {other:?}"),
        }
        verify_ssa(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        })
        .expect("valid SSA");
    }

    #[test]
    fn undefined_use_is_rejected() {
        let block = empty_block(
            0,
            MirTerminator::Return {
                value: Some(MirOperand::Local(0)),
            },
        );
        let function = function_from_blocks(vec![block], vec![MirType::Int(64)]);
        assert!(matches!(
            lower_function_to_ssa(&function),
            Err(SsaError::UndefinedLocal { .. })
        ));
    }
}
