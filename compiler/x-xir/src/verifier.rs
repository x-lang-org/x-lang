//! Module verifier.
//!
//! Verification is the contract every XIR transformation must uphold:
//!
//! - every operation belongs to a registered dialect and, for closed dialects,
//!   to its operation whitelist;
//! - operations are well formed: block terminators exist, only terminators have
//!   successors and no results;
//! - successor edges name blocks in the same region, pass exactly as many
//!   values as the target has arguments, and each passed value has the target
//!   argument's type;
//! - SSA values are defined once and dominate every use (block arguments
//!   dominate their block and everything it dominates; an operation result is
//!   visible after the operation);
//! - values defined in a nested region do not escape, while values from
//!   enclosing regions may be captured if they dominate the parent operation;
//! - `x.target` operations are rejected before legalization.
//!
//! Verification never skips an unknown operation: an unrecognized dialect or
//! operation is an error.

use std::collections::{HashMap, HashSet};
use std::fmt;

use crate::analysis::{compute_dominators, reachable_blocks};
use crate::context::Context;
use crate::dialect::DIALECT_TARGET;
use crate::id::{LocationId, OpName, TypeId, ValueId};
use crate::ir::{Module, Operation, Region};

/// Verification options.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct VerifierOptions {
    /// Allow `x.target` operations. Set after legalization; before that they are
    /// an error.
    pub allow_target_ops: bool,
}

/// What went wrong.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum VerifyErrorKind {
    /// The operation's dialect is not registered.
    UnknownDialect { op: String },
    /// The operation is not in its closed dialect's whitelist.
    UnregisteredOp { op: String },
    /// A target-specific operation appeared before legalization.
    TargetOpBeforeLegalization { op: String },
    /// A block has no terminator.
    MissingTerminator { block: u32 },
    /// A terminator defines results.
    TerminatorHasResults { block: u32 },
    /// A non-terminator operation carries successors.
    NonTerminatorHasSuccessors { block: u32 },
    /// A successor names a block outside its region.
    UnknownSuccessor { block: u32, target: u32 },
    /// A successor passes the wrong number of values.
    SuccessorArity {
        block: u32,
        target: u32,
        expected: usize,
        actual: usize,
    },
    /// A successor passes a value of the wrong type.
    SuccessorType {
        block: u32,
        target: u32,
        index: usize,
        expected: TypeId,
        actual: TypeId,
    },
    /// The same SSA value is defined more than once.
    DuplicateDefinition { value: ValueId },
    /// A value id is not defined anywhere in the module or its context.
    UndefinedValue { value: ValueId },
    /// A value is used before its definition in the same block.
    UseBeforeDefinition { value: ValueId },
    /// A value is defined in a block that does not dominate the use.
    NotDominated { value: ValueId, block: u32 },
    /// A value id has no type in the context.
    UnknownValueType { value: ValueId },
}

/// One verification failure, anchored at an operation's location.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct VerifyError {
    /// Failure category.
    pub kind: VerifyErrorKind,
    /// Location of the operation that failed.
    pub location: LocationId,
}

impl fmt::Display for VerifyError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match &self.kind {
            VerifyErrorKind::UnknownDialect { op } => {
                write!(f, "operation `{op}` uses an unregistered dialect")?;
            }
            VerifyErrorKind::UnregisteredOp { op } => {
                write!(f, "operation `{op}` is not registered in its dialect")?;
            }
            VerifyErrorKind::TargetOpBeforeLegalization { op } => {
                write!(f, "target operation `{op}` appears before legalization")?;
            }
            VerifyErrorKind::MissingTerminator { block } => {
                write!(f, "block {block} has no terminator")?;
            }
            VerifyErrorKind::TerminatorHasResults { block } => {
                write!(f, "terminator of block {block} defines results")?;
            }
            VerifyErrorKind::NonTerminatorHasSuccessors { block } => {
                write!(
                    f,
                    "non-terminator operation in block {block} has successors"
                )?;
            }
            VerifyErrorKind::UnknownSuccessor { block, target } => {
                write!(f, "block {block} branches to unknown block {target}")?;
            }
            VerifyErrorKind::SuccessorArity {
                block,
                target,
                expected,
                actual,
            } => {
                write!(
                    f,
                    "edge {block} -> {target} passes {actual} value(s), expected {expected}"
                )?;
            }
            VerifyErrorKind::SuccessorType {
                block,
                target,
                index,
                expected,
                actual,
            } => {
                write!(
                    f,
                    "edge {block} -> {target} argument {index} has type {actual}, expected {expected}"
                )?;
            }
            VerifyErrorKind::DuplicateDefinition { value } => {
                write!(f, "value {value} is defined more than once")?;
            }
            VerifyErrorKind::UndefinedValue { value } => {
                write!(f, "value {value} is not defined")?;
            }
            VerifyErrorKind::UseBeforeDefinition { value } => {
                write!(f, "value {value} is used before its definition")?;
            }
            VerifyErrorKind::NotDominated { value, block } => {
                write!(
                    f,
                    "value {value} does not dominate its use in block {block}"
                )?;
            }
            VerifyErrorKind::UnknownValueType { value } => {
                write!(f, "value {value} has no type in the context")?;
            }
        }
        write!(f, " ({})", self.location)
    }
}

/// Verifies `module` with the default options.
///
/// # Errors
///
/// Returns every violation found, in deterministic traversal order.
pub fn verify_module(context: &Context, module: &Module) -> Result<(), Vec<VerifyError>> {
    verify_module_with(context, module, VerifierOptions::default())
}

/// Verifies `module` with explicit options.
///
/// # Errors
///
/// Returns every violation found, in deterministic traversal order.
pub fn verify_module_with(
    context: &Context,
    module: &Module,
    options: VerifierOptions,
) -> Result<(), Vec<VerifyError>> {
    let mut verifier = Verifier {
        context,
        options,
        errors: Vec::new(),
        defined: HashSet::new(),
    };
    let mut available = HashSet::new();
    for op in &module.ops {
        verifier.verify_operation(op, &available, None, None);
        for &result in &op.results {
            if !verifier.defined.insert(result) {
                verifier.report(
                    VerifyErrorKind::DuplicateDefinition { value: result },
                    op.location,
                );
            }
            available.insert(result);
        }
    }
    if verifier.errors.is_empty() {
        Ok(())
    } else {
        Err(verifier.errors)
    }
}

struct Verifier<'a> {
    context: &'a Context,
    options: VerifierOptions,
    errors: Vec<VerifyError>,
    defined: HashSet<ValueId>,
}

impl Verifier<'_> {
    fn report(&mut self, kind: VerifyErrorKind, location: LocationId) {
        self.errors.push(VerifyError { kind, location });
    }

    fn operation_name(&self, name: OpName) -> String {
        let dialect = self.context.resolve(name.dialect).unwrap_or("<?>");
        let op = self.context.resolve(name.op).unwrap_or("<?>");
        format!("{dialect}.{op}")
    }

    fn verify_operation(
        &mut self,
        op: &Operation,
        available: &HashSet<ValueId>,
        def_block: Option<&HashMap<ValueId, usize>>,
        block: Option<usize>,
    ) {
        if !self.context.dialects.contains_dialect(op.name.dialect) {
            self.report(
                VerifyErrorKind::UnknownDialect {
                    op: self.operation_name(op.name),
                },
                op.location,
            );
        } else if !self.context.dialects.contains_op(op.name) {
            self.report(
                VerifyErrorKind::UnregisteredOp {
                    op: self.operation_name(op.name),
                },
                op.location,
            );
        } else if self.context.resolve(op.name.dialect) == Some(DIALECT_TARGET)
            && !self.options.allow_target_ops
        {
            self.report(
                VerifyErrorKind::TargetOpBeforeLegalization {
                    op: self.operation_name(op.name),
                },
                op.location,
            );
        }

        for &value in &op.operands {
            self.check_use(value, op.location, available, def_block, block);
        }
        for &result in &op.results {
            if self.context.value_type(result).is_none() {
                self.report(
                    VerifyErrorKind::UnknownValueType { value: result },
                    op.location,
                );
            }
        }
        for region in &op.regions {
            self.verify_region(region, available);
        }
    }

    /// Reports a use that is not satisfied by the currently available values.
    ///
    /// `def_block` maps values defined in the region currently being checked to
    /// their block; `None` at top level (where only captured values can be
    /// available).
    fn check_use(
        &mut self,
        value: ValueId,
        location: LocationId,
        available: &HashSet<ValueId>,
        def_block: Option<&HashMap<ValueId, usize>>,
        block: Option<usize>,
    ) {
        if available.contains(&value) {
            return;
        }
        if !self.defined.contains(&value) {
            self.report(VerifyErrorKind::UndefinedValue { value }, location);
            return;
        }
        match (def_block, block) {
            (Some(defs), Some(block)) if defs.get(&value) == Some(&block) => {
                self.report(VerifyErrorKind::UseBeforeDefinition { value }, location);
            }
            (_, Some(block)) => {
                self.report(
                    VerifyErrorKind::NotDominated {
                        value,
                        block: u32::try_from(block).unwrap_or(u32::MAX),
                    },
                    location,
                );
            }
            _ => {
                self.report(VerifyErrorKind::UndefinedValue { value }, location);
            }
        }
    }

    fn verify_region(&mut self, region: &Region, ancestors: &HashSet<ValueId>) {
        if region.blocks.is_empty() {
            // Empty regions are legal (external declarations, opaque bodies).
            return;
        }

        let block_count = region.blocks.len();
        let mut def_block: HashMap<ValueId, usize> = HashMap::new();

        for (block_index, block) in region.blocks.iter().enumerate() {
            for &arg in &block.args {
                if !self.defined.insert(arg) {
                    self.report(
                        VerifyErrorKind::DuplicateDefinition { value: arg },
                        LocationId::default(),
                    );
                }
                if self.context.value_type(arg).is_none() {
                    self.report(
                        VerifyErrorKind::UnknownValueType { value: arg },
                        LocationId::default(),
                    );
                }
                def_block.insert(arg, block_index);
            }
            for op in &block.ops {
                for &result in &op.results {
                    if !self.defined.insert(result) {
                        self.report(
                            VerifyErrorKind::DuplicateDefinition { value: result },
                            op.location,
                        );
                    }
                    def_block.insert(result, block_index);
                }
            }
        }

        // Successor edges and terminator shape.
        let mut predecessors: Vec<Vec<usize>> = vec![Vec::new(); block_count];
        for (block_index, block) in region.blocks.iter().enumerate() {
            for op in &block.ops {
                if !op.successors.is_empty() {
                    self.report(
                        VerifyErrorKind::NonTerminatorHasSuccessors {
                            block: u32::try_from(block_index).unwrap_or(u32::MAX),
                        },
                        op.location,
                    );
                }
            }
            match &block.terminator {
                Some(terminator) => {
                    if !terminator.results.is_empty() {
                        self.report(
                            VerifyErrorKind::TerminatorHasResults {
                                block: u32::try_from(block_index).unwrap_or(u32::MAX),
                            },
                            terminator.location,
                        );
                    }
                    for successor in &terminator.successors {
                        let target = successor.block.index();
                        if target >= block_count {
                            self.report(
                                VerifyErrorKind::UnknownSuccessor {
                                    block: u32::try_from(block_index).unwrap_or(u32::MAX),
                                    target: successor.block.raw(),
                                },
                                terminator.location,
                            );
                            continue;
                        }
                        predecessors[target].push(block_index);
                    }
                }
                None => {
                    self.report(
                        VerifyErrorKind::MissingTerminator {
                            block: u32::try_from(block_index).unwrap_or(u32::MAX),
                        },
                        LocationId::default(),
                    );
                }
            }
        }

        let reachable = reachable_blocks(region);
        let dominators = compute_dominators(block_count, &predecessors, &reachable);

        for (block_index, block) in region.blocks.iter().enumerate() {
            // Values from dominating blocks (excluding this block) plus every
            // captured value that was available at the parent operation.
            let mut available = ancestors.clone();
            for dominator in 0..block_count {
                if dominator == block_index || !dominators[block_index][dominator] {
                    continue;
                }
                let dominated = &region.blocks[dominator];
                available.extend(dominated.args.iter().copied());
                for op in &dominated.ops {
                    available.extend(op.results.iter().copied());
                }
            }
            available.extend(block.args.iter().copied());

            for op in &block.ops {
                self.verify_operation(op, &available, Some(&def_block), Some(block_index));
                available.extend(op.results.iter().copied());
            }

            if let Some(terminator) = &block.terminator {
                self.verify_operation(terminator, &available, Some(&def_block), Some(block_index));
                for successor in &terminator.successors {
                    let target = successor.block.index();
                    if target >= block_count {
                        continue;
                    }
                    for &value in &successor.args {
                        self.check_use(
                            value,
                            terminator.location,
                            &available,
                            Some(&def_block),
                            Some(block_index),
                        );
                    }
                    let target_block = &region.blocks[target];
                    if successor.args.len() != target_block.args.len() {
                        self.report(
                            VerifyErrorKind::SuccessorArity {
                                block: u32::try_from(block_index).unwrap_or(u32::MAX),
                                target: successor.block.raw(),
                                expected: target_block.args.len(),
                                actual: successor.args.len(),
                            },
                            terminator.location,
                        );
                        continue;
                    }
                    for (index, (&actual, &expected)) in successor
                        .args
                        .iter()
                        .zip(target_block.args.iter())
                        .enumerate()
                    {
                        let Some(actual_ty) = self.context.value_type(actual) else {
                            self.report(
                                VerifyErrorKind::UnknownValueType { value: actual },
                                terminator.location,
                            );
                            continue;
                        };
                        let Some(expected_ty) = self.context.value_type(expected) else {
                            self.report(
                                VerifyErrorKind::UnknownValueType { value: expected },
                                terminator.location,
                            );
                            continue;
                        };
                        if actual_ty != expected_ty {
                            self.report(
                                VerifyErrorKind::SuccessorType {
                                    block: u32::try_from(block_index).unwrap_or(u32::MAX),
                                    target: successor.block.raw(),
                                    index,
                                    expected: expected_ty,
                                    actual: actual_ty,
                                },
                                terminator.location,
                            );
                        }
                    }
                }
            }
        }
    }
}
