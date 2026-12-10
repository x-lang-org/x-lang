//! Deconstruction of SSA MIR back to the mutable-local MIR consumed by
//! [`crate::lower_mir_to_ssa`]'s counterpart, `x-lir::lower_mir_to_lir`.
//!
//! The SSA form is the authoritative place for Perceus analysis and insertion
//! (dup/drop/reuse). Backends still consume `MirModule`, so this module bridges
//! the two: every SSA value becomes a fresh MIR local, and phi nodes are
//! lowered to parallel copies on the predecessor's outgoing edge.
//!
//! Because each phi destination has its own local and is only read inside (or
//! below) its block, copies may be emitted at the end of the predecessor even
//! when that predecessor has several successors: on the other edges the phi
//! local is dead until it is overwritten by that edge's own copies. Working on
//! a per-predecessor set also gives all copies of one edge parallel semantics.
//! Cycles (for example a self-loop passing two phis through each other) are
//! broken with a fresh temporary local.

use std::collections::{BTreeMap, HashMap};

use crate::mir::{
    MirBasicBlock, MirFunction, MirInstruction, MirLocalId, MirModule, MirOperand, MirParameter,
    MirTerminator, MirType,
};
use crate::ssa::{
    SsaError, SsaFunction, SsaInstruction, SsaModule, SsaOperand, SsaTerminator, SsaValueId,
    SsaValueKind,
};

/// Converts every SSA function back to mutable-local MIR.
///
/// `original` supplies the functions and module metadata; extern and empty
/// functions are copied unchanged. The SSA module must contain exactly the
/// non-extern, non-empty functions of `original`, in the same order, as
/// produced by [`crate::lower_mir_to_ssa`].
///
/// # Errors
///
/// Returns [`SsaError::Invalid`] when the SSA and MIR functions do not match or
/// a phi references a block that does not exist.
pub fn lower_ssa_to_mir(original: &MirModule, ssa: &SsaModule) -> Result<MirModule, SsaError> {
    let mut ssa_functions = ssa.functions.iter();
    let mut functions = Vec::with_capacity(original.functions.len());
    for function in &original.functions {
        if function.is_extern || function.blocks.is_empty() {
            functions.push(function.clone());
            continue;
        }
        let ssa_function = ssa_functions.next().ok_or_else(|| SsaError::Invalid {
            function: function.name.clone(),
            message: "SSA module is missing this function".to_string(),
        })?;
        if ssa_function.name != function.name {
            return Err(SsaError::Invalid {
                function: function.name.clone(),
                message: format!(
                    "SSA function `{}` does not match the MIR function",
                    ssa_function.name
                ),
            });
        }
        functions.push(lower_function_to_mir(ssa_function, function)?);
    }
    if let Some(extra) = ssa_functions.next() {
        return Err(SsaError::Invalid {
            function: extra.name.clone(),
            message: "SSA function has no matching MIR function".to_string(),
        });
    }
    Ok(MirModule {
        name: original.name.clone(),
        imports: original.imports.clone(),
        functions,
        globals: original.globals.clone(),
        structs: original.structs.clone(),
    })
}

fn lower_function_to_mir(
    ssa: &SsaFunction,
    original: &MirFunction,
) -> Result<MirFunction, SsaError> {
    let parameter_of: HashMap<SsaValueId, usize> = ssa
        .parameters
        .iter()
        .enumerate()
        .map(|(index, value)| (*value, index))
        .collect();

    let mut locals: HashMap<MirLocalId, MirType> = HashMap::new();
    for (id, value) in ssa.values.iter().enumerate() {
        if !matches!(value.kind, SsaValueKind::Parameter(_)) {
            locals.insert(id, value.ty.clone());
        }
    }
    let mut next_local = ssa.values.len();

    let mut blocks: Vec<MirBasicBlock> = ssa
        .blocks
        .iter()
        .map(|block| MirBasicBlock {
            id: block.id,
            instructions: block
                .instructions
                .iter()
                .map(|instruction| convert_instruction(instruction, &parameter_of))
                .collect(),
            terminator: convert_terminator(&block.terminator, &parameter_of),
        })
        .collect();

    // Copy each phi's incoming assignment to the end of its predecessor. All
    // copies of one predecessor form a single parallel assignment.
    let mut copies_by_predecessor: BTreeMap<SsaBlockId, Vec<(MirLocalId, MirOperand)>> =
        BTreeMap::new();
    for block in &ssa.blocks {
        for phi in &block.phis {
            for (predecessor, value) in &phi.incoming {
                copies_by_predecessor
                    .entry(*predecessor)
                    .or_default()
                    .push((phi.dest, value_operand(*value, &parameter_of)));
            }
        }
    }
    for (predecessor, copies) in copies_by_predecessor {
        let Some(block) = blocks.get_mut(predecessor) else {
            return Err(SsaError::Invalid {
                function: ssa.name.clone(),
                message: format!("phi references unknown predecessor block {predecessor}"),
            });
        };
        block
            .instructions
            .extend(sequentialize_copies(copies, &mut locals, &mut next_local));
    }

    let parameters = ssa
        .parameter_types
        .iter()
        .enumerate()
        .map(|(index, ty)| MirParameter {
            name: original
                .parameters
                .get(index)
                .map_or_else(|| format!("arg{index}"), |parameter| parameter.name.clone()),
            ty: ty.clone(),
            index,
        })
        .collect();

    Ok(MirFunction {
        name: ssa.name.clone(),
        type_params: original.type_params.clone(),
        parameters,
        return_type: ssa.return_type.clone(),
        blocks,
        locals,
        name_to_local: HashMap::new(),
        is_extern: false,
    })
}

fn value_operand(value: SsaValueId, parameter_of: &HashMap<SsaValueId, usize>) -> MirOperand {
    match parameter_of.get(&value) {
        Some(index) => MirOperand::Param(*index),
        None => MirOperand::Local(value),
    }
}

fn convert_operand(operand: &SsaOperand, parameter_of: &HashMap<SsaValueId, usize>) -> MirOperand {
    match operand {
        SsaOperand::Value(value) => value_operand(*value, parameter_of),
        SsaOperand::Constant(constant) => MirOperand::Constant(constant.clone()),
        SsaOperand::Global(name) => MirOperand::Global(name.clone()),
    }
}

fn convert_instruction(
    instruction: &SsaInstruction,
    parameter_of: &HashMap<SsaValueId, usize>,
) -> MirInstruction {
    use SsaInstruction as S;
    match instruction {
        S::Assign { dest, value } => MirInstruction::Assign {
            dest: *dest,
            value: convert_operand(value, parameter_of),
        },
        S::BinaryOp {
            dest,
            op,
            left,
            right,
        } => MirInstruction::BinaryOp {
            dest: *dest,
            op: *op,
            left: convert_operand(left, parameter_of),
            right: convert_operand(right, parameter_of),
        },
        S::UnaryOp { dest, op, operand } => MirInstruction::UnaryOp {
            dest: *dest,
            op: *op,
            operand: convert_operand(operand, parameter_of),
        },
        S::Call { dest, func, args } => MirInstruction::Call {
            dest: *dest,
            func: convert_operand(func, parameter_of),
            args: args
                .iter()
                .map(|argument| convert_operand(argument, parameter_of))
                .collect(),
        },
        S::FieldAccess {
            dest,
            object,
            field,
        } => MirInstruction::FieldAccess {
            dest: *dest,
            object: convert_operand(object, parameter_of),
            field: field.clone(),
        },
        S::SetField {
            object,
            field,
            value,
        } => MirInstruction::SetField {
            object: convert_operand(object, parameter_of),
            field: field.clone(),
            value: convert_operand(value, parameter_of),
        },
        S::ArrayAccess { dest, array, index } => MirInstruction::ArrayAccess {
            dest: *dest,
            array: convert_operand(array, parameter_of),
            index: convert_operand(index, parameter_of),
        },
        S::ArrayStore {
            array,
            index,
            value,
        } => MirInstruction::ArrayStore {
            array: convert_operand(array, parameter_of),
            index: convert_operand(index, parameter_of),
            value: convert_operand(value, parameter_of),
        },
        S::InitArray { dest, elem, elems } => MirInstruction::InitArray {
            dest: *dest,
            elem: elem.clone(),
            elems: elems
                .iter()
                .map(|element| convert_operand(element, parameter_of))
                .collect(),
        },
        S::ArrayBinOp { dest, op, lhs, rhs } => MirInstruction::ArrayBinOp {
            dest: *dest,
            op: *op,
            lhs: convert_operand(lhs, parameter_of),
            rhs: convert_operand(rhs, parameter_of),
        },
        S::Alloc { dest, ty, size } => MirInstruction::Alloc {
            dest: *dest,
            ty: ty.clone(),
            size: *size,
        },
        S::Load { dest, ptr } => MirInstruction::Load {
            dest: *dest,
            ptr: convert_operand(ptr, parameter_of),
        },
        S::Store { ptr, value } => MirInstruction::Store {
            ptr: convert_operand(ptr, parameter_of),
            value: convert_operand(value, parameter_of),
        },
        S::Cast { dest, value, ty } => MirInstruction::Cast {
            dest: *dest,
            value: convert_operand(value, parameter_of),
            ty: ty.clone(),
        },
        S::Dup { dest, src } => MirInstruction::Dup {
            dest: *dest,
            src: convert_operand(src, parameter_of),
        },
        S::Drop { value } => MirInstruction::Drop {
            value: convert_operand(value, parameter_of),
        },
        S::Reuse {
            dest,
            src,
            ty,
            size,
        } => MirInstruction::Reuse {
            dest: *dest,
            src: convert_operand(src, parameter_of),
            ty: ty.clone(),
            size: *size,
        },
        S::WhenGuard {
            dest,
            condition,
            body,
        } => MirInstruction::WhenGuard {
            dest: *dest,
            condition: convert_operand(condition, parameter_of),
            body: convert_operand(body, parameter_of),
        },
    }
}

fn convert_terminator(
    terminator: &SsaTerminator,
    parameter_of: &HashMap<SsaValueId, usize>,
) -> MirTerminator {
    match terminator {
        SsaTerminator::Branch { target } => MirTerminator::Branch { target: *target },
        SsaTerminator::CondBranch {
            cond,
            then_block,
            else_block,
        } => MirTerminator::CondBranch {
            cond: convert_operand(cond, parameter_of),
            then_block: *then_block,
            else_block: *else_block,
        },
        SsaTerminator::Return { value } => MirTerminator::Return {
            value: value
                .as_ref()
                .map(|value| convert_operand(value, parameter_of)),
        },
        SsaTerminator::Unreachable => MirTerminator::Unreachable,
        SsaTerminator::Switch {
            value,
            cases,
            default,
        } => MirTerminator::Switch {
            value: convert_operand(value, parameter_of),
            cases: cases.clone(),
            default: *default,
        },
    }
}

/// Turns a set of parallel copies into sequential assignments, using a fresh
/// temporary when the copies form a cycle.
fn sequentialize_copies(
    copies: Vec<(MirLocalId, MirOperand)>,
    locals: &mut HashMap<MirLocalId, MirType>,
    next_local: &mut MirLocalId,
) -> Vec<MirInstruction> {
    let mut pending = copies;
    let mut out = Vec::new();
    while !pending.is_empty() {
        let ready = pending.iter().position(|(dest, _)| {
            !pending
                .iter()
                .any(|(_, source)| matches!(source, MirOperand::Local(source) if source == dest))
        });
        if let Some(index) = ready {
            let (dest, source) = pending.remove(index);
            if !matches!(&source, MirOperand::Local(source) if *source == dest) {
                out.push(MirInstruction::Assign {
                    dest,
                    value: source,
                });
            }
            continue;
        }

        // Every remaining destination is read by another copy: break the cycle.
        let (dest, source) = pending.remove(0);
        let ty = locals.get(&dest).cloned().unwrap_or(MirType::Unknown);
        let temporary = *next_local;
        *next_local += 1;
        locals.insert(temporary, ty);
        out.push(MirInstruction::Assign {
            dest: temporary,
            value: MirOperand::Local(dest),
        });
        for (_, pending_source) in &mut pending {
            if matches!(pending_source, MirOperand::Local(source) if *source == dest) {
                *pending_source = MirOperand::Local(temporary);
            }
        }
        out.push(MirInstruction::Assign {
            dest,
            value: source,
        });
    }
    out
}

// `SsaBlockId` is an alias of `usize`; importing it keeps the field types
// explicit above.
use crate::ssa::SsaBlockId;

#[cfg(test)]
mod tests {
    use super::*;
    use crate::mir::{MirBasicBlock, MirConstant, MirParameter, MirTerminator};
    use crate::ssa::{lower_mir_to_ssa, verify_ssa};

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

    fn lower_module(
        parameters: Vec<(&str, MirType)>,
        return_type: MirType,
        blocks: Vec<MirBasicBlock>,
        locals: Vec<MirType>,
    ) -> MirModule {
        let mut builder = crate::mir::MirBuilder::new("test");
        builder.create_function(
            "f",
            parameters
                .into_iter()
                .enumerate()
                .map(|(index, (name, ty))| MirParameter {
                    name: name.to_string(),
                    ty,
                    index,
                })
                .collect(),
            return_type,
        );
        builder.set_current_function(0);
        for ty in locals {
            builder.create_local(ty);
        }
        for block in blocks {
            builder.add_block(block);
        }
        builder.build()
    }

    #[test]
    fn diamond_round_trips_through_ssa_and_back() {
        let module = lower_module(
            vec![("c", MirType::Bool)],
            MirType::Unit,
            vec![
                block(
                    0,
                    vec![MirInstruction::Assign {
                        dest: 0,
                        value: MirOperand::Constant(MirConstant::String("a".to_string())),
                    }],
                    MirTerminator::CondBranch {
                        cond: MirOperand::Param(0),
                        then_block: 1,
                        else_block: 2,
                    },
                ),
                block(
                    1,
                    vec![MirInstruction::Assign {
                        dest: 0,
                        value: MirOperand::Constant(MirConstant::String("b".to_string())),
                    }],
                    MirTerminator::Branch { target: 3 },
                ),
                block(
                    2,
                    vec![MirInstruction::Assign {
                        dest: 0,
                        value: MirOperand::Constant(MirConstant::String("c".to_string())),
                    }],
                    MirTerminator::Branch { target: 3 },
                ),
                block(
                    3,
                    vec![MirInstruction::Call {
                        dest: None,
                        func: MirOperand::Global("x_print".to_string()),
                        args: vec![MirOperand::Local(0)],
                    }],
                    MirTerminator::Return { value: None },
                ),
            ],
            vec![MirType::String],
        );
        let ssa = lower_mir_to_ssa(&module).expect("MIR to SSA");
        let inserted = crate::insert_perceus_ops(&ssa);
        verify_ssa(&inserted.module).expect("Perceus SSA verifies");
        let demir = lower_ssa_to_mir(&module, &inserted.module).expect("SSA to MIR");
        assert_eq!(demir.functions.len(), 1);
        let function = &demir.functions[0];
        assert_eq!(function.name, "f");
        assert_eq!(function.blocks.len(), 4);
        // Every predecessor of the join now assigns the phi local before its
        // terminator.
        for predecessor in [1usize, 2] {
            assert!(function.blocks[predecessor]
                .instructions
                .iter()
                .any(|instruction| matches!(instruction, MirInstruction::Assign { dest: 0, .. })));
        }
        let round_trip = lower_mir_to_ssa(&demir).expect("de-SSA MIR lowers to SSA");
        assert_eq!(round_trip.functions.len(), 1);
    }

    #[test]
    fn critical_edge_copies_stay_inside_the_predecessor() {
        let module = lower_module(
            vec![("c", MirType::Bool), ("d", MirType::Bool)],
            MirType::Unit,
            vec![
                block(
                    0,
                    vec![MirInstruction::Assign {
                        dest: 0,
                        value: MirOperand::Constant(MirConstant::String("a".to_string())),
                    }],
                    MirTerminator::CondBranch {
                        cond: MirOperand::Param(0),
                        then_block: 1,
                        else_block: 2,
                    },
                ),
                block(
                    1,
                    vec![MirInstruction::Assign {
                        dest: 0,
                        value: MirOperand::Constant(MirConstant::String("b".to_string())),
                    }],
                    MirTerminator::Branch { target: 3 },
                ),
                block(
                    2,
                    vec![MirInstruction::Assign {
                        dest: 0,
                        value: MirOperand::Constant(MirConstant::String("c".to_string())),
                    }],
                    MirTerminator::CondBranch {
                        cond: MirOperand::Param(1),
                        then_block: 3,
                        else_block: 4,
                    },
                ),
                block(
                    3,
                    vec![MirInstruction::Call {
                        dest: None,
                        func: MirOperand::Global("x_print".to_string()),
                        args: vec![MirOperand::Local(0)],
                    }],
                    MirTerminator::Return { value: None },
                ),
                block(4, Vec::new(), MirTerminator::Return { value: None }),
            ],
            vec![MirType::String],
        );
        let ssa = lower_mir_to_ssa(&module).expect("MIR to SSA");
        let inserted = crate::insert_perceus_ops(&ssa);
        let demir = lower_ssa_to_mir(&module, &inserted.module).expect("SSA to MIR");
        // Block 2 has two successors but must still define the join phi local
        // for the edge into block 3.
        assert!(demir.functions[0].blocks[2]
            .instructions
            .iter()
            .any(|instruction| matches!(instruction, MirInstruction::Assign { dest: 0, .. })));
        lower_mir_to_ssa(&demir).expect("de-SSA MIR lowers to SSA again");
    }

    #[test]
    fn parallel_copy_cycle_uses_a_temporary() {
        let mut locals = HashMap::from([(0, MirType::String), (1, MirType::String)]);
        let mut next_local = 2;
        let instructions = sequentialize_copies(
            vec![(0, MirOperand::Local(1)), (1, MirOperand::Local(0))],
            &mut locals,
            &mut next_local,
        );
        assert_eq!(next_local, 3, "one temporary was allocated");
        assert_eq!(instructions.len(), 3);

        let mut env: HashMap<MirLocalId, &str> = HashMap::from([(0, "A"), (1, "B")]);
        for instruction in &instructions {
            match instruction {
                MirInstruction::Assign {
                    dest,
                    value: MirOperand::Local(source),
                } => {
                    let value = *env.get(source).expect("source is initialized");
                    env.insert(*dest, value);
                }
                other => panic!("unexpected parallel-copy instruction: {other:?}"),
            }
        }
        assert_eq!(env.get(&0), Some(&"B"));
        assert_eq!(env.get(&1), Some(&"A"));
    }
}
