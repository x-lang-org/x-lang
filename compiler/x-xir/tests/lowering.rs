//! MIR-to-XIR lowering tests.

use std::collections::HashMap;

use x_mir::{
    MirBasicBlock, MirConstant, MirFunction, MirGlobal, MirModule, MirParameter, MirStruct,
    MirTerminator, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
    SsaTerminator, SsaValue, SsaValueKind,
};
use x_xir::{lower_mir_module, lower_ssa_function, print_module, verify_module, Context, Module};

fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
    SsaValue {
        ty: MirType::Int(64),
        block,
        kind,
    }
}

#[test]
fn a_diamond_lowers_phis_to_block_arguments() {
    let mut context = Context::new();
    let function = SsaFunction {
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
                    op: x_mir::MirBinOp::Eq,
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
    };

    let function = lower_ssa_function(&mut context, &function).expect("lowering succeeds");
    let mut module = Module::new();
    module.add(function);
    assert_eq!(verify_module(&context, &module), Ok(()));

    let printed = print_module(&context, &module);
    assert!(
        printed.contains("x.core.cond_br %2 -> ^bb1, ^bb2"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("x.core.br -> ^bb3(%3)"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("^bb3(%5: i64):"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("x.core.ret %5"),
        "unexpected printout:\n{printed}"
    );
}

#[test]
fn a_direct_call_uses_a_callee_attribute() {
    let mut context = Context::new();
    let function = SsaFunction {
        name: "caller".to_string(),
        parameters: vec![0],
        parameter_types: vec![MirType::Int(64)],
        return_type: MirType::Int(64),
        blocks: vec![SsaBlock {
            id: 0,
            predecessors: Vec::new(),
            phis: Vec::new(),
            instructions: vec![SsaInstruction::Call {
                dest: Some(1),
                func: SsaOperand::Global("callee".to_string()),
                args: vec![SsaOperand::Constant(MirConstant::Int(7))],
            }],
            terminator: SsaTerminator::Return {
                value: Some(SsaOperand::Value(1)),
            },
        }],
        values: vec![
            int_value(0, SsaValueKind::Parameter(0)),
            int_value(0, SsaValueKind::Instruction),
        ],
    };

    let function = lower_ssa_function(&mut context, &function).expect("lowering succeeds");
    let mut module = Module::new();
    module.add(function);
    assert_eq!(verify_module(&context, &module), Ok(()));

    let printed = print_module(&context, &module);
    assert!(
        printed.contains("callee = @callee"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("x.core.const {value = 7} : i64"),
        "unexpected printout:\n{printed}"
    );
}

#[test]
fn a_mir_module_lowers_externs_globals_and_structs() {
    let mut module = MirModule::new("lowering-test");
    module.structs.push(MirStruct {
        name: "Point".to_string(),
        fields: vec![
            ("x".to_string(), MirType::Int(64)),
            ("y".to_string(), MirType::Int(64)),
        ],
        variants: Vec::new(),
    });
    module.globals.push(MirGlobal {
        name: "counter".to_string(),
        ty: MirType::Int(64),
        initializer: Some(MirConstant::Int(0)),
        mutable: true,
        extern_abi: None,
    });
    module.functions.push(MirFunction {
        name: "foreign".to_string(),
        type_params: Vec::new(),
        parameters: vec![MirParameter {
            name: "value".to_string(),
            ty: MirType::Int(64),
            index: 0,
        }],
        return_type: MirType::Int(64),
        blocks: Vec::new(),
        locals: HashMap::new(),
        name_to_local: HashMap::new(),
        is_extern: true,
    });
    module.functions.push(MirFunction {
        name: "main".to_string(),
        type_params: Vec::new(),
        parameters: Vec::new(),
        return_type: MirType::Unit,
        blocks: vec![MirBasicBlock {
            id: 0,
            instructions: Vec::new(),
            terminator: MirTerminator::Return { value: None },
        }],
        locals: HashMap::new(),
        name_to_local: HashMap::new(),
        is_extern: false,
    });

    let mut context = Context::new();
    let lowered = lower_mir_module(&mut context, &module).expect("lowering succeeds");
    assert_eq!(verify_module(&context, &lowered), Ok(()));

    let printed = print_module(&context, &lowered);
    assert!(
        printed.contains("sym = @foreign"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("extern = true"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("name = @counter"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("mutable = true"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("init = 0"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("name = @Point"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("field_names = [\"x\", \"y\"]"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("sym = @main"),
        "unexpected printout:\n{printed}"
    );
}
