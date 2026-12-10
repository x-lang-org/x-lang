//! Structured control-flow tests over real lowered XIR.

use x_mir::{
    MirBinOp, MirConstant, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
    SsaTerminator, SsaValue, SsaValueKind,
};
use x_xir::{
    lower_ssa_function, structure_region, Context, StructuredState, Transition, Type, ValueId,
};

fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
    SsaValue {
        ty: MirType::Int(64),
        block,
        kind,
    }
}

fn diamond_ssa() -> SsaFunction {
    SsaFunction {
        name: "pick".to_string(),
        parameters: vec![0, 1],
        parameter_types: vec![MirType::Int(64), MirType::Int(64)],
        return_type: MirType::Int(64),
        blocks: vec![
            SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::BinaryOp {
                    dest: 2,
                    op: MirBinOp::Eq,
                    left: SsaOperand::Value(0),
                    right: SsaOperand::Value(1),
                }],
                terminator: SsaTerminator::CondBranch {
                    cond: SsaOperand::Value(2),
                    then_block: 1,
                    else_block: 2,
                },
            },
            SsaBlock {
                id: 1,
                predecessors: vec![0],
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Assign {
                    dest: 3,
                    value: SsaOperand::Constant(MirConstant::Int(10)),
                }],
                terminator: SsaTerminator::Branch { target: 3 },
            },
            SsaBlock {
                id: 2,
                predecessors: vec![0],
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Assign {
                    dest: 4,
                    value: SsaOperand::Constant(MirConstant::Int(20)),
                }],
                terminator: SsaTerminator::Branch { target: 3 },
            },
            SsaBlock {
                id: 3,
                predecessors: vec![1, 2],
                phis: vec![SsaPhi {
                    dest: 5,
                    local: 0,
                    ty: MirType::Int(64),
                    incoming: vec![(1, 3), (2, 4)],
                }],
                instructions: Vec::new(),
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(5)),
                },
            },
        ],
        values: vec![
            int_value(0, SsaValueKind::Parameter(0)),
            int_value(0, SsaValueKind::Parameter(1)),
            SsaValue {
                ty: MirType::Bool,
                block: 0,
                kind: SsaValueKind::Instruction,
            },
            int_value(1, SsaValueKind::Instruction),
            int_value(2, SsaValueKind::Instruction),
            int_value(3, SsaValueKind::Phi),
        ],
    }
}

fn state_at(flow: &x_xir::StructuredFlow, index: usize) -> &StructuredState {
    &flow.states[index]
}

#[test]
fn a_lowered_diamond_structures_into_dispatch_states() {
    let mut context = Context::new();
    let function = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowering succeeds");
    let region = function
        .regions
        .first()
        .expect("a function owns one region");

    let flow = structure_region(&mut context, region).expect("structuring succeeds");
    assert_eq!(flow.entry, x_xir::BlockId::new(0));
    assert_eq!(flow.states.len(), region.blocks.len());
    assert_eq!(flow.params.len(), 2, "entry arguments become parameters");
    assert_eq!(
        flow.params,
        state_at(&flow, 0).args,
        "entry parameters are the entry state's slots"
    );

    match &state_at(&flow, 0).transition {
        Transition::CondBranch {
            then_edge,
            else_edge,
            ..
        } => {
            assert_eq!(then_edge.target, x_xir::BlockId::new(1));
            assert_eq!(else_edge.target, x_xir::BlockId::new(2));
            assert!(then_edge.assignments.is_empty());
            assert!(else_edge.assignments.is_empty());
        }
        other => panic!("expected a conditional dispatch, got {other:?}"),
    }

    for index in [1, 2] {
        match &state_at(&flow, index).transition {
            Transition::Goto(edge) => {
                assert_eq!(edge.target, x_xir::BlockId::new(3));
                assert_eq!(
                    edge.assignments.len(),
                    1,
                    "the join block has one phi argument"
                );
                assert_eq!(
                    edge.assignments[0].slot,
                    state_at(&flow, 3).args[0],
                    "the edge feeds the join slot"
                );
            }
            other => panic!("expected a goto into the join, got {other:?}"),
        }
    }

    match &state_at(&flow, 3).transition {
        Transition::Return { value } => assert_eq!(
            *value,
            Some(region.blocks[3].args[0]),
            "returns keep referring to the block argument, mapped to its slot"
        ),
        other => panic!("expected a return, got {other:?}"),
    }
}

#[test]
fn every_state_slot_has_a_type() {
    let mut context = Context::new();
    let function = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowering succeeds");
    let region = function
        .regions
        .first()
        .expect("a function owns one region");
    let flow = structure_region(&mut context, region).expect("structuring succeeds");

    let mut slots = Vec::new();
    for state in &flow.states {
        slots.extend(state.args.iter().copied());
        match &state.transition {
            Transition::Goto(edge) => {
                slots.extend(edge.assignments.iter().map(|assignment| assignment.slot));
            }
            Transition::CondBranch {
                then_edge,
                else_edge,
                ..
            } => {
                slots.extend(
                    then_edge
                        .assignments
                        .iter()
                        .map(|assignment| assignment.slot),
                );
                slots.extend(
                    else_edge
                        .assignments
                        .iter()
                        .map(|assignment| assignment.slot),
                );
            }
            Transition::Switch { cases, default, .. } => {
                for (_, edge) in cases {
                    slots.extend(edge.assignments.iter().map(|assignment| assignment.slot));
                }
                slots.extend(default.assignments.iter().map(|assignment| assignment.slot));
            }
            Transition::Return { .. } | Transition::Unreachable => {}
        }
    }

    assert!(!slots.is_empty());
    for slot in slots {
        assert!(
            context.value_type(slot).is_some(),
            "slot {slot} has no type"
        );
    }
    // The dispatch state variable itself is an integer in the backend.
    let int_ty = context.types.intern(Type::Int(64));
    assert_eq!(
        context.value_type(ValueId::new(0)),
        Some(int_ty),
        "function parameters remain typed i64"
    );
}
