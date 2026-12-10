//! Perceus ownership analysis over SSA.
//!
//! M4 moves memory management from HIR-shaped, single-block analysis to SSA,
//! where every definition is explicit and liveness is a graph property. This
//! module is the first SSA-native Perceus step:
//!
//! - classify values whose `MirType` is reference counted,
//! - collect explicit `dup`/`drop` sites and values returned to the caller,
//! - detect reuse candidates (`drop x` followed by `alloc T` with the same
//!   `T`, with no intervening use of `x`), and
//! - verify that no path uses or drops a value after it was dropped.
//!
//! The verifier is intentionally about explicit memory operations. It does
//! not yet insert `Dup`/`Drop` (the next Perceus step) and it does not change
//! code generation; the existing backends still consume MIR. Keeping the
//! analysis separate lets the RC rules be tested before they can affect
//! executable output.
//!
//! Ownership convention for this analysis: parameters are owned by the callee,
//! instruction and phi results are owned by the defining function, and
//! `Return` transfers ownership to the caller. Borrowed-parameter inference
//! and call-site ownership signatures are later steps; the report exposes the
//! facts those steps will consume.

use std::collections::HashSet;

use thiserror::Error;

use crate::mir::MirType;
use crate::ssa::{
    SsaBlock, SsaFunction, SsaInstruction, SsaModule, SsaOperand, SsaTerminator, SsaValueId,
    SsaValueKind,
};

/// An SSA function's explicit ownership facts.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FunctionOwnership {
    /// Function name.
    pub name: String,
    /// Values whose type is reference counted.
    pub rc_values: Vec<SsaValueId>,
    /// Explicit `Drop` sites, in block and instruction order.
    pub drops: Vec<DropSite>,
    /// Explicit `Dup` sites.
    pub dups: Vec<DupSite>,
    /// `drop` → matching `alloc` reuse opportunities.
    pub reuse: Vec<ReuseCandidate>,
    /// Values returned to the caller (ownership transferred).
    pub returned: Vec<SsaValueId>,
}

/// One explicit `Drop`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DropSite {
    /// Block containing the drop.
    pub block: usize,
    /// Instruction index within the block.
    pub instruction: usize,
    /// Dropped SSA value.
    pub value: SsaValueId,
}

/// One explicit `Dup`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DupSite {
    /// Block containing the dup.
    pub block: usize,
    /// Instruction index within the block.
    pub instruction: usize,
    /// Source value.
    pub source: SsaValueId,
    /// Newly created value.
    pub dest: SsaValueId,
}

/// A `Drop` that can feed a same-type `Alloc`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ReuseCandidate {
    /// Block containing both instructions.
    pub block: usize,
    /// The drop's instruction index.
    pub drop_index: usize,
    /// The allocation's instruction index.
    pub alloc_index: usize,
    /// Dropped value.
    pub value: SsaValueId,
    /// Reused type.
    pub ty: MirType,
}

/// Ownership facts for a whole module.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OwnershipReport {
    /// Module name.
    pub name: String,
    /// Per-function facts.
    pub functions: Vec<FunctionOwnership>,
}

/// RC misuse found by [`verify_rc`].
#[derive(Clone, Debug, PartialEq, Eq, Error)]
pub enum RcError {
    /// A value is read on a path after an explicit drop.
    #[error("function `{function}` block {block} instruction {instruction} uses value {value} after it was dropped")]
    UseAfterDrop {
        /// Function name.
        function: String,
        /// Use block.
        block: usize,
        /// Instruction index; `usize::MAX` denotes the terminator.
        instruction: usize,
        /// Misused value.
        value: SsaValueId,
    },
    /// A value is dropped twice on one path.
    #[error("function `{function}` block {block} instruction {instruction} drops value {value} more than once")]
    DoubleDrop {
        /// Function name.
        function: String,
        /// Block containing the second drop.
        block: usize,
        /// Second drop's instruction index.
        instruction: usize,
        /// Value dropped twice.
        value: SsaValueId,
    },
    /// A phi reads a value that was dropped on the incoming edge.
    #[error("function `{function}` block {block} phi takes value {value} from block {predecessor} after it was dropped")]
    PhiUseAfterDrop {
        /// Function name.
        function: String,
        /// Phi block.
        block: usize,
        /// Predecessor block.
        predecessor: usize,
        /// Dropped value.
        value: SsaValueId,
    },
}

/// Returns `true` for types managed by the reference-counted runtime.
#[must_use]
pub fn is_rc_type(ty: &MirType) -> bool {
    match ty {
        MirType::String | MirType::List(_) => true,
        MirType::Struct(name, _) => name == "XValue",
        MirType::Pointer(inner) => matches!(inner.as_ref(), MirType::Struct(_, _)),
        MirType::Int(_)
        | MirType::Float(_)
        | MirType::Bool
        | MirType::Char
        | MirType::Unit
        | MirType::Array(_, _)
        | MirType::Function(_, _)
        | MirType::Unknown => false,
    }
}

/// Analyzes explicit ownership facts for every function in `module`.
#[must_use]
pub fn analyze_ownership(module: &SsaModule) -> OwnershipReport {
    OwnershipReport {
        name: module.name.clone(),
        functions: module.functions.iter().map(analyze_function).collect(),
    }
}

fn analyze_function(function: &SsaFunction) -> FunctionOwnership {
    let mut rc_values = Vec::new();
    let mut drops = Vec::new();
    let mut dups = Vec::new();
    let mut reuse = Vec::new();
    let mut returned = Vec::new();

    for (value, metadata) in function.values.iter().enumerate() {
        if matches!(
            metadata.kind,
            SsaValueKind::Parameter(_) | SsaValueKind::Instruction | SsaValueKind::Phi
        ) && is_rc_type(&metadata.ty)
        {
            rc_values.push(value);
        }
    }

    for (block_index, block) in function.blocks.iter().enumerate() {
        for (instruction_index, instruction) in block.instructions.iter().enumerate() {
            match instruction {
                SsaInstruction::Drop {
                    value: SsaOperand::Value(value),
                } => drops.push(DropSite {
                    block: block_index,
                    instruction: instruction_index,
                    value: *value,
                }),
                SsaInstruction::Dup {
                    dest,
                    src: SsaOperand::Value(source),
                } => dups.push(DupSite {
                    block: block_index,
                    instruction: instruction_index,
                    source: *source,
                    dest: *dest,
                }),
                _ => {}
            }
        }
        if let SsaTerminator::Return {
            value: Some(SsaOperand::Value(value)),
        } = &block.terminator
        {
            returned.push(*value);
        }
    }

    for drop in &drops {
        let Some(value_type) = function
            .values
            .get(drop.value)
            .map(|value| value.ty.clone())
        else {
            continue;
        };
        if !is_rc_type(&value_type) {
            continue;
        }
        let Some(block) = function.blocks.get(drop.block) else {
            continue;
        };
        let mut intervening_use = false;
        for (index, instruction) in block
            .instructions
            .iter()
            .enumerate()
            .skip(drop.instruction + 1)
        {
            if instruction_uses(instruction, drop.value) {
                intervening_use = true;
                break;
            }
            if let SsaInstruction::Alloc { ty, .. } = instruction {
                if *ty == value_type {
                    reuse.push(ReuseCandidate {
                        block: drop.block,
                        drop_index: drop.instruction,
                        alloc_index: index,
                        value: drop.value,
                        ty: ty.clone(),
                    });
                }
                break;
            }
        }
        if intervening_use {
            continue;
        }
    }

    FunctionOwnership {
        name: function.name.clone(),
        rc_values,
        drops,
        dups,
        reuse,
        returned,
    }
}

fn instruction_uses(instruction: &SsaInstruction, value: SsaValueId) -> bool {
    let mut used = false;
    instruction.visit_operands(&mut |operand| {
        if operand.value() == Some(value) {
            used = true;
        }
    });
    used
}

/// Verifies explicit `dup`/`drop` placement across every CFG path.
///
/// # Errors
///
/// Returns all `use-after-drop` and `double-drop` violations found. A value
/// dropped on one branch and read after the merge is reported, because the
/// dropping path can reach the read.
pub fn verify_rc(module: &SsaModule) -> Result<(), Vec<RcError>> {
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

fn verify_function(function: &SsaFunction, errors: &mut Vec<RcError>) {
    let block_count = function.blocks.len();
    if block_count == 0 {
        return;
    }
    // May-analysis: `dropped[block]` is the set of values that are dropped on
    // at least one path reaching the block's end. A value that is merely
    // dropped in another branch is fine until control merges and it is read.
    let mut dropped_in = vec![HashSet::new(); block_count];
    let mut dropped_out = vec![HashSet::new(); block_count];
    loop {
        let mut changed = false;
        for (block_index, block) in function.blocks.iter().enumerate() {
            let mut dropped = HashSet::new();
            for predecessor in &block.predecessors {
                if let Some(out) = dropped_out.get(*predecessor) {
                    dropped.extend(out.iter().copied());
                }
            }
            // Phi results are fresh definitions at block entry: a drop on a
            // back edge applies to the previous iteration's value, not to the
            // value produced by this phi.
            for phi in &block.phis {
                dropped.remove(&phi.dest);
            }
            let mut after = dropped.clone();
            for instruction in &block.instructions {
                if let Some(dest) = instruction.dest() {
                    after.remove(&dest);
                }
                if let SsaInstruction::Drop {
                    value: SsaOperand::Value(value),
                } = instruction
                {
                    after.insert(*value);
                }
            }
            if dropped_in[block_index] != dropped || dropped_out[block_index] != after {
                dropped_in[block_index] = dropped;
                dropped_out[block_index] = after;
                changed = true;
            }
        }
        if !changed {
            break;
        }
    }

    // Second pass: emit diagnostics against the converged sets.
    for (block_index, block) in function.blocks.iter().enumerate() {
        let mut dropped = dropped_in[block_index].clone();
        for (instruction_index, instruction) in block.instructions.iter().enumerate() {
            if let SsaInstruction::Drop {
                value: SsaOperand::Value(value),
            } = instruction
            {
                // The dropped value is consumed here, not read: a second drop
                // is reported as a double drop instead of a use-after-drop.
                if !dropped.insert(*value) {
                    errors.push(RcError::DoubleDrop {
                        function: function.name.clone(),
                        block: block_index,
                        instruction: instruction_index,
                        value: *value,
                    });
                }
                continue;
            }
            instruction.visit_operands(&mut |operand| {
                if let SsaOperand::Value(value) = operand {
                    if dropped.contains(&value) {
                        errors.push(RcError::UseAfterDrop {
                            function: function.name.clone(),
                            block: block_index,
                            instruction: instruction_index,
                            value,
                        });
                    }
                }
            });
            // A definition starts a new value; drops of the previous
            // iteration's value do not apply to it.
            if let Some(dest) = instruction.dest() {
                dropped.remove(&dest);
            }
        }
        check_terminator_uses(function, block_index, block, &dropped, errors);
    }

    // Phi incoming values are evaluated on the edge, so they are checked
    // against the predecessor's final dropped set.
    for (block_index, block) in function.blocks.iter().enumerate() {
        for phi in &block.phis {
            for (predecessor, value) in &phi.incoming {
                if dropped_out
                    .get(*predecessor)
                    .is_some_and(|dropped| dropped.contains(value))
                {
                    errors.push(RcError::PhiUseAfterDrop {
                        function: function.name.clone(),
                        block: block_index,
                        predecessor: *predecessor,
                        value: *value,
                    });
                }
            }
        }
    }
}

fn check_terminator_uses(
    function: &SsaFunction,
    block_index: usize,
    block: &SsaBlock,
    dropped: &HashSet<SsaValueId>,
    errors: &mut Vec<RcError>,
) {
    let mut check = |operand: &SsaOperand| {
        if let SsaOperand::Value(value) = operand {
            if dropped.contains(value) {
                errors.push(RcError::UseAfterDrop {
                    function: function.name.clone(),
                    block: block_index,
                    instruction: usize::MAX,
                    value: *value,
                });
            }
        }
    };
    match &block.terminator {
        SsaTerminator::CondBranch { cond, .. } => check(cond),
        SsaTerminator::Return { value: Some(value) } => check(value),
        SsaTerminator::Switch { value, .. } => check(value),
        SsaTerminator::Branch { .. }
        | SsaTerminator::Return { value: None }
        | SsaTerminator::Unreachable => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::mir::{
        MirBasicBlock, MirBinOp, MirConstant, MirFunction, MirInstruction, MirOperand,
        MirParameter, MirTerminator,
    };
    use crate::ssa::lower_function_to_ssa;

    fn function_from_blocks(blocks: Vec<MirBasicBlock>, locals: Vec<MirType>) -> MirFunction {
        let mut builder = crate::mir::MirBuilder::new("test");
        builder.create_function(
            "f",
            vec![MirParameter {
                name: "x".to_string(),
                ty: MirType::Int(64),
                index: 0,
            }],
            MirType::Unit,
        );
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

    fn block(
        id: usize,
        instructions: Vec<MirInstruction>,
        terminator: MirTerminator,
    ) -> MirBasicBlock {
        MirBasicBlock {
            id,
            instructions,
            terminator,
        }
    }

    fn string_call(dest: usize) -> MirInstruction {
        MirInstruction::Call {
            dest: Some(dest),
            func: MirOperand::Global("x_from_str".to_string()),
            args: vec![MirOperand::Constant(MirConstant::String("x".to_string()))],
        }
    }

    fn print_call(value: usize) -> MirInstruction {
        MirInstruction::Call {
            dest: None,
            func: MirOperand::Global("x_print".to_string()),
            args: vec![MirOperand::Local(value)],
        }
    }

    fn lower(blocks: Vec<MirBasicBlock>, locals: Vec<MirType>) -> crate::ssa::SsaFunction {
        lower_function_to_ssa(&function_from_blocks(blocks, locals)).expect("MIR to SSA")
    }

    #[test]
    fn drop_at_last_use_is_valid() {
        let ssa = lower(
            vec![block(
                0,
                vec![
                    string_call(0),
                    print_call(0),
                    MirInstruction::Drop {
                        value: MirOperand::Local(0),
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![MirType::String],
        );
        verify_rc(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        })
        .expect("drop after last use");
    }

    #[test]
    fn use_after_drop_is_rejected() {
        let ssa = lower(
            vec![block(
                0,
                vec![
                    string_call(0),
                    MirInstruction::Drop {
                        value: MirOperand::Local(0),
                    },
                    print_call(0),
                ],
                MirTerminator::Return { value: None },
            )],
            vec![MirType::String],
        );
        let errors = verify_rc(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        })
        .expect_err("use after drop");
        assert!(matches!(errors[0], RcError::UseAfterDrop { .. }));
    }

    #[test]
    fn double_drop_is_rejected() {
        let ssa = lower(
            vec![block(
                0,
                vec![
                    string_call(0),
                    MirInstruction::Drop {
                        value: MirOperand::Local(0),
                    },
                    MirInstruction::Drop {
                        value: MirOperand::Local(0),
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![MirType::String],
        );
        let errors = verify_rc(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        })
        .expect_err("double drop");
        assert!(matches!(errors[0], RcError::DoubleDrop { .. }));
    }

    #[test]
    fn conditional_drop_then_join_use_is_rejected() {
        // if cond { drop(x) }; print(x)
        let entry = block(
            0,
            vec![
                string_call(0),
                MirInstruction::Assign {
                    dest: 1,
                    value: MirOperand::Param(0),
                },
            ],
            MirTerminator::CondBranch {
                cond: MirOperand::Local(1),
                then_block: 1,
                else_block: 2,
            },
        );
        let then_block = block(
            1,
            vec![MirInstruction::Drop {
                value: MirOperand::Local(0),
            }],
            MirTerminator::Branch { target: 3 },
        );
        let else_block = block(2, Vec::new(), MirTerminator::Branch { target: 3 });
        let join = block(
            3,
            vec![print_call(0)],
            MirTerminator::Return { value: None },
        );
        let ssa = lower(
            vec![entry, then_block, else_block, join],
            vec![MirType::String, MirType::Bool],
        );
        let errors = verify_rc(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        })
        .expect_err("conditional drop then use");
        assert!(errors
            .iter()
            .any(|error| matches!(error, RcError::UseAfterDrop { .. })));
    }

    #[test]
    fn reuse_candidate_is_reported() {
        let ssa = lower(
            vec![block(
                0,
                vec![
                    string_call(0),
                    MirInstruction::Drop {
                        value: MirOperand::Local(0),
                    },
                    MirInstruction::Alloc {
                        dest: 1,
                        ty: MirType::String,
                        size: 8,
                    },
                    MirInstruction::Assign {
                        dest: 0,
                        value: MirOperand::Local(1),
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![MirType::String, MirType::String],
        );
        let report = analyze_ownership(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        });
        assert_eq!(report.functions[0].reuse.len(), 1);
        assert_eq!(report.functions[0].reuse[0].ty, MirType::String);
    }

    #[test]
    fn rc_classification_covers_runtime_handles() {
        assert!(is_rc_type(&MirType::String));
        assert!(is_rc_type(&MirType::List(Box::new(MirType::Int(64)))));
        assert!(is_rc_type(&MirType::Struct(
            "XValue".to_string(),
            Vec::new()
        )));
        assert!(is_rc_type(&MirType::Pointer(Box::new(MirType::Struct(
            "User".to_string(),
            Vec::new()
        )))));
        assert!(!is_rc_type(&MirType::Int(64)));
        assert!(!is_rc_type(&MirType::Array(Box::new(MirType::Int(64)), 4)));
    }

    #[test]
    fn scalar_drops_are_ignored_by_the_verifier() {
        let ssa = lower(
            vec![block(
                0,
                vec![
                    MirInstruction::BinaryOp {
                        dest: 0,
                        op: MirBinOp::Add,
                        left: MirOperand::Constant(MirConstant::Int(1)),
                        right: MirOperand::Constant(MirConstant::Int(2)),
                    },
                    MirInstruction::Drop {
                        value: MirOperand::Local(0),
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![MirType::Int(64)],
        );
        assert!(!ssa.values.is_empty());
        // Scalars are not owned by the RC runtime; a stray Drop is still
        // checked by the SSA verifier but not by the RC balance rules.
        let report = analyze_ownership(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        });
        assert!(report.functions[0].rc_values.is_empty());
    }

    #[test]
    fn unreachable_use_after_drop_is_not_reported() {
        // drop in one branch, return; other branch has no use.
        let entry = block(
            0,
            vec![string_call(0)],
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 1,
                else_block: 2,
            },
        );
        let then_block = block(
            1,
            vec![MirInstruction::Drop {
                value: MirOperand::Local(0),
            }],
            MirTerminator::Return { value: None },
        );
        let else_block = block(
            2,
            vec![print_call(0)],
            MirTerminator::Return { value: None },
        );
        let ssa = lower(vec![entry, then_block, else_block], vec![MirType::String]);
        verify_rc(&SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        })
        .expect("no path both drops and uses");
    }
}
