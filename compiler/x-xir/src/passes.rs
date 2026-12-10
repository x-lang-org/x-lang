//! Standard XIR transformation passes.
//!
//! These passes are deliberately conservative: they only fold what they can
//! prove and never remove an operation that might have an effect. The point is
//! to exercise the pass manager and give `--print-ir-after-all` real output,
//! not to replace the mature `x-lir` optimization pipeline yet.

use std::collections::{HashMap, HashSet};

use x_base::Symbol;

use crate::attr::AttrValue;
use crate::context::Context;
use crate::dialect::DIALECT_CORE;
use crate::id::ValueId;
use crate::ir::{Module, Operation, Region};
use crate::pass::{Pass, PassManager, PassManagerOptions};
use crate::types::Type;

/// Folds integer and boolean constants through pure `x.core` operations.
///
/// Supported operations: `assign`, `add`, `sub`, `mul`, `div`, `rem`, `and`,
/// `or`, `xor`, `bitand`, `bitor`, `shl`, `shr`, and `cmp` with an integer or
/// boolean predicate. Only `i64` and `bool` results are folded; other widths
/// and floats are left for a width-aware extension. Division by zero, overflow
/// and out-of-range shifts are left untouched.
#[derive(Clone, Copy, Debug, Default)]
pub struct ConstFoldPass;

impl Pass for ConstFoldPass {
    fn name(&self) -> &'static str {
        "const-fold"
    }

    fn run(&mut self, context: &mut Context, module: &mut Module) -> Result<(), String> {
        let keys = Keys::new(context);
        for op in &mut module.ops {
            for region in &mut op.regions {
                fold_region(context, region, keys);
            }
        }
        Ok(())
    }
}

/// Removes unused `x.core.const` and `x.core.assign` operations.
///
/// Both operations are pure and have exactly one result, so an unused result
/// means the operation is dead. Removal repeats until a fixed point because
/// dropping an assign can make its constant operand dead.
#[derive(Clone, Copy, Debug, Default)]
pub struct DcePass;

impl Pass for DcePass {
    fn name(&self) -> &'static str {
        "dce"
    }

    fn run(&mut self, context: &mut Context, module: &mut Module) -> Result<(), String> {
        loop {
            let mut used = HashSet::new();
            collect_uses(module, &mut used);
            let mut removed = false;
            for op in &mut module.ops {
                for region in &mut op.regions {
                    removed |= remove_dead(region, &used, context);
                }
            }
            if !removed {
                return Ok(());
            }
        }
    }
}

/// The default XIR pipeline used by `--emit xir` printing and later backends.
#[must_use]
pub fn standard_pipeline() -> PassManager {
    standard_pipeline_with(PassManagerOptions::default())
}

/// [`standard_pipeline`] with explicit manager options.
///
/// `--print-ir-after-all` builds this with
/// [`PassManagerOptions::with_printing`] so the snapshots it shows come from
/// the exact same pass list as a real compile, not a hand-copied pipeline.
#[must_use]
pub fn standard_pipeline_with(options: PassManagerOptions) -> PassManager {
    let mut pipeline = PassManager::with_options(options);
    pipeline.add(Box::new(ConstFoldPass)).add(Box::new(DcePass));
    pipeline
}

#[derive(Clone, Copy)]
struct Keys {
    value: Symbol,
    predicate: Symbol,
}

impl Keys {
    fn new(context: &mut Context) -> Self {
        Self {
            value: context.intern("value"),
            predicate: context.intern("predicate"),
        }
    }
}

fn fold_region(context: &mut Context, region: &mut Region, keys: Keys) {
    let mut constants: HashMap<ValueId, AttrValue> = HashMap::new();
    for block in &region.blocks {
        for op in &block.ops {
            if let Some(value) = const_attr(context, op, keys) {
                if let Some(&result) = op.results.first() {
                    constants.insert(result, value);
                }
            }
        }
    }

    let mut changed = true;
    while changed {
        changed = false;
        for block in &mut region.blocks {
            for op in &mut block.ops {
                let Some(value) = fold_op(context, op, &constants, keys) else {
                    continue;
                };
                let result = match op.results.first() {
                    Some(result) => *result,
                    None => continue,
                };
                let replacement = make_const(context, op, value.clone(), keys);
                *op = replacement;
                constants.insert(result, value);
                changed = true;
            }
        }
    }

    for op in &mut region
        .blocks
        .iter_mut()
        .flat_map(|block| block.ops.iter_mut().chain(block.terminator.iter_mut()))
    {
        for nested in &mut op.regions {
            fold_region(context, nested, keys);
        }
    }
}

fn const_attr(context: &Context, op: &Operation, keys: Keys) -> Option<AttrValue> {
    if op_text(context, op) != ("x.core", "const") || op.results.len() != 1 {
        return None;
    }
    match op.attrs.get(keys.value) {
        Some(value @ (AttrValue::Integer(_) | AttrValue::Bool(_))) => Some(value.clone()),
        _ => None,
    }
}

fn make_const(
    context: &mut Context,
    original: &Operation,
    value: AttrValue,
    keys: Keys,
) -> Operation {
    let mut op = Operation::new(context.op_name(DIALECT_CORE, "const"), original.location);
    op.attrs.set(keys.value, value);
    op.results.clone_from(&original.results);
    op
}

fn fold_op(
    context: &Context,
    op: &Operation,
    constants: &HashMap<ValueId, AttrValue>,
    keys: Keys,
) -> Option<AttrValue> {
    let (dialect, name) = op_text(context, op);
    if dialect != DIALECT_CORE {
        return None;
    }
    let result = op.results.first()?;
    let result_type = context.types.get(context.value_type(*result)?)?;

    if name == "assign" {
        let source = *op.operands.first()?;
        let value = constants.get(&source)?;
        return supported(value, result_type).then(|| value.clone());
    }

    if name == "cmp" {
        let left = constants.get(op.operands.first()?)?;
        let right = constants.get(op.operands.get(1)?)?;
        if !matches!(result_type, Type::Bool) {
            return None;
        }
        let predicate = match op.attrs.get(keys.predicate) {
            Some(AttrValue::Symbol(predicate)) => context.resolve(*predicate)?,
            _ => return None,
        };
        return compare(predicate, left, right).map(AttrValue::Bool);
    }

    if !matches!(
        name,
        "add"
            | "sub"
            | "mul"
            | "div"
            | "rem"
            | "and"
            | "or"
            | "xor"
            | "bitand"
            | "bitor"
            | "shl"
            | "shr"
    ) {
        return None;
    }
    if !matches!(result_type, Type::Int(64) | Type::Bool) {
        return None;
    }

    let left = constants.get(op.operands.first()?)?;
    let right = constants.get(op.operands.get(1)?)?;
    fold_binary(name, left, right, result_type)
}

fn supported(value: &AttrValue, ty: &Type) -> bool {
    matches!(
        (value, ty),
        (AttrValue::Integer(_), Type::Int(64)) | (AttrValue::Bool(_), Type::Bool)
    )
}

fn fold_binary(name: &str, left: &AttrValue, right: &AttrValue, ty: &Type) -> Option<AttrValue> {
    match (left, right, ty) {
        (AttrValue::Integer(left), AttrValue::Integer(right), Type::Int(64)) => {
            let value = match name {
                "add" => left.checked_add(*right)?,
                "sub" => left.checked_sub(*right)?,
                "mul" => left.checked_mul(*right)?,
                "div" => left.checked_div(*right)?,
                "rem" => left.checked_rem(*right)?,
                "and" | "bitand" => left & right,
                "or" | "bitor" => left | right,
                "xor" => left ^ right,
                "shl" => {
                    let shift = u32::try_from(*right).ok()?;
                    left.checked_shl(shift)?
                }
                "shr" => {
                    let shift = u32::try_from(*right).ok()?;
                    left.checked_shr(shift)?
                }
                _ => return None,
            };
            Some(AttrValue::Integer(value))
        }
        (AttrValue::Bool(left), AttrValue::Bool(right), Type::Bool) => match name {
            "and" => Some(AttrValue::Bool(*left && *right)),
            "or" => Some(AttrValue::Bool(*left || *right)),
            "xor" => Some(AttrValue::Bool(*left ^ *right)),
            _ => None,
        },
        _ => None,
    }
}

fn compare(predicate: &str, left: &AttrValue, right: &AttrValue) -> Option<bool> {
    match (left, right) {
        (AttrValue::Integer(left), AttrValue::Integer(right)) => match predicate {
            "eq" => Some(left == right),
            "ne" => Some(left != right),
            "lt" => Some(left < right),
            "le" => Some(left <= right),
            "gt" => Some(left > right),
            "ge" => Some(left >= right),
            _ => None,
        },
        (AttrValue::Bool(left), AttrValue::Bool(right)) => match predicate {
            "eq" => Some(left == right),
            "ne" => Some(left != right),
            _ => None,
        },
        _ => None,
    }
}

fn collect_uses(module: &Module, used: &mut HashSet<ValueId>) {
    for op in &module.ops {
        collect_op_uses(op, used);
    }
}

fn collect_op_uses(op: &Operation, used: &mut HashSet<ValueId>) {
    used.extend(op.operands.iter().copied());
    for successor in &op.successors {
        used.extend(successor.args.iter().copied());
    }
    for (_, value) in op.attrs.iter() {
        if let AttrValue::Value(value) = value {
            used.insert(*value);
        }
    }
    for region in &op.regions {
        for block in &region.blocks {
            used.extend(block.args.iter().copied());
            for nested in &block.ops {
                collect_op_uses(nested, used);
            }
            if let Some(terminator) = &block.terminator {
                collect_op_uses(terminator, used);
            }
        }
    }
}

fn remove_dead(region: &mut Region, used: &HashSet<ValueId>, context: &Context) -> bool {
    let mut removed = false;
    for block in &mut region.blocks {
        let old = std::mem::take(&mut block.ops);
        let mut kept = Vec::with_capacity(old.len());
        for mut op in old {
            if is_removable(&op, context) && op.results.iter().all(|result| !used.contains(result))
            {
                removed = true;
                continue;
            }
            for nested in &mut op.regions {
                removed |= remove_dead(nested, used, context);
            }
            kept.push(op);
        }
        block.ops = kept;
        if let Some(terminator) = &mut block.terminator {
            for nested in &mut terminator.regions {
                removed |= remove_dead(nested, used, context);
            }
        }
    }
    removed
}

fn is_removable(op: &Operation, context: &Context) -> bool {
    let (dialect, name) = op_text(context, op);
    dialect == DIALECT_CORE && matches!(name, "const" | "assign") && op.results.len() == 1
}

fn op_text<'a>(context: &'a Context, op: &Operation) -> (&'a str, &'a str) {
    (
        context.resolve(op.name.dialect).unwrap_or(""),
        context.resolve(op.name.op).unwrap_or(""),
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{lower_ssa_function, print_module, verify_module, PassManagerOptions};
    use x_mir::{
        MirBinOp, MirConstant, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand,
        SsaTerminator, SsaValue, SsaValueKind,
    };

    fn function_with(instructions: Vec<SsaInstruction>, result: Option<usize>) -> SsaFunction {
        let value_count = instructions.len();
        SsaFunction {
            name: "test".to_string(),
            parameters: Vec::new(),
            parameter_types: Vec::new(),
            return_type: MirType::Int(64),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions,
                terminator: SsaTerminator::Return {
                    value: result.map(SsaOperand::Value),
                },
            }],
            values: (0..value_count).map(|_| int_value()).collect(),
        }
    }

    fn int_value() -> SsaValue {
        SsaValue {
            ty: MirType::Int(64),
            block: 0,
            kind: SsaValueKind::Instruction,
        }
    }

    fn sum_instruction() -> SsaInstruction {
        SsaInstruction::BinaryOp {
            dest: 2,
            op: MirBinOp::Add,
            left: SsaOperand::Value(0),
            right: SsaOperand::Value(1),
        }
    }

    fn two_constants_assign() -> Vec<SsaInstruction> {
        vec![
            SsaInstruction::Assign {
                dest: 0,
                value: SsaOperand::Constant(MirConstant::Int(2)),
            },
            SsaInstruction::Assign {
                dest: 1,
                value: SsaOperand::Constant(MirConstant::Int(3)),
            },
        ]
    }

    #[test]
    fn constants_fold_through_arithmetic() {
        let mut context = Context::new();
        let mut instructions = two_constants_assign();
        instructions.push(sum_instruction());
        let function = function_with(instructions, Some(2));
        let function = lower_ssa_function(&mut context, &function).expect("lowering succeeds");
        let mut module = Module::new();
        module.add(function);

        let mut pipeline = standard_pipeline();
        pipeline
            .run(&mut context, &mut module)
            .expect("passes succeed");
        assert_eq!(verify_module(&context, &module), Ok(()));

        let printed = print_module(&context, &module);
        assert!(
            printed.contains("x.core.const {value = 5}"),
            "expected a folded constant:\n{printed}"
        );
        assert!(
            !printed.contains("x.core.add"),
            "the add should have been folded:\n{printed}"
        );
    }

    #[test]
    fn division_by_zero_is_left_alone() {
        let mut context = Context::new();
        let mut instructions = vec![
            SsaInstruction::Assign {
                dest: 0,
                value: SsaOperand::Constant(MirConstant::Int(1)),
            },
            SsaInstruction::Assign {
                dest: 1,
                value: SsaOperand::Constant(MirConstant::Int(0)),
            },
            SsaInstruction::BinaryOp {
                dest: 2,
                op: MirBinOp::Div,
                left: SsaOperand::Value(0),
                right: SsaOperand::Value(1),
            },
        ];
        let function = function_with(std::mem::take(&mut instructions), Some(2));
        let function = lower_ssa_function(&mut context, &function).expect("lowering succeeds");
        let mut module = Module::new();
        module.add(function);

        let mut pipeline = standard_pipeline();
        pipeline
            .run(&mut context, &mut module)
            .expect("passes succeed");
        assert_eq!(verify_module(&context, &module), Ok(()));

        let printed = print_module(&context, &module);
        assert!(
            printed.contains("x.core.div"),
            "division by zero must not fold:\n{printed}"
        );
    }

    #[test]
    fn dead_constants_and_assigns_are_removed() {
        let mut context = Context::new();
        let function = function_with(two_constants_assign(), None);
        let function = lower_ssa_function(&mut context, &function).expect("lowering succeeds");
        let mut module = Module::new();
        module.add(function);

        let mut pipeline = standard_pipeline();
        pipeline
            .run(&mut context, &mut module)
            .expect("passes succeed");
        assert_eq!(verify_module(&context, &module), Ok(()));

        let printed = print_module(&context, &module);
        assert!(
            !printed.contains("x.core.const") && !printed.contains("x.core.assign"),
            "unused values should be gone:\n{printed}"
        );
    }

    #[test]
    fn snapshots_capture_each_pass_name_and_module() {
        let mut context = Context::new();
        let mut instructions = two_constants_assign();
        instructions.push(sum_instruction());
        let function = function_with(instructions, Some(2));
        let function = lower_ssa_function(&mut context, &function).expect("lowering succeeds");
        let mut module = Module::new();
        module.add(function);

        let mut pipeline = PassManager::with_options(PassManagerOptions::new().with_printing(true));
        pipeline.add(Box::new(ConstFoldPass)).add(Box::new(DcePass));
        let report = pipeline
            .run(&mut context, &mut module)
            .expect("passes succeed");

        assert_eq!(report.snapshots.len(), 2);
        assert_eq!(report.snapshots[0].pass, "const-fold");
        assert_eq!(report.snapshots[1].pass, "dce");
        assert!(report.snapshots[1].module.contains("value = 5"));
    }
}
