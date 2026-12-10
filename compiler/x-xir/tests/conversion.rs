//! Conversion driver tests.

use x_xir::{
    apply_conversion, Block, Context, ConversionError, ConversionTarget, LocationId, Module,
    OpName, Operation, Region, RewritePattern, Type,
};

struct Replace {
    from: OpName,
    to: OpName,
    keep_results: bool,
}

impl RewritePattern for Replace {
    fn match_and_rewrite(&self, op: &Operation, _context: &mut Context) -> Option<Operation> {
        if op.name != self.from {
            return None;
        }
        let mut replacement = Operation::new(self.to, op.location);
        replacement.operands.clone_from(&op.operands);
        replacement.successors.clone_from(&op.successors);
        replacement.attrs.clone_from(&op.attrs);
        if self.keep_results {
            replacement.results.clone_from(&op.results);
        }
        Some(replacement)
    }
}

fn replace(from: OpName, to: OpName) -> Box<dyn RewritePattern> {
    Box::new(Replace {
        from,
        to,
        keep_results: true,
    })
}

fn function_with_ops(context: &mut Context, ops: Vec<Operation>) -> Module {
    let mut block = Block::new(Vec::new());
    for op in ops {
        assert!(block.push(op));
    }
    let ret = Operation::new(context.op_name("x.core", "ret"), LocationId::default());
    assert!(block.terminate(ret));

    let mut region = Region::new();
    region.push(block);
    let mut function = Operation::new(context.op_name("x.core", "func"), LocationId::default());
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);
    module
}

#[test]
fn a_mir_operation_is_rewritten_to_rc() {
    let mut context = Context::new();
    let drop_name = context.op_name("x.mir", "drop");
    let release_name = context.op_name("x.rc", "release");
    let drop = Operation::new(drop_name, LocationId::default());
    let mut module = function_with_ops(&mut context, vec![drop]);

    let core = context.intern("x.core");
    let rc = context.intern("x.rc");
    let mut target = ConversionTarget::new();
    target.legal_dialect(core).legal_dialect(rc);
    let patterns = vec![replace(drop_name, release_name)];

    apply_conversion(&mut context, &mut module, &target, &patterns).expect("conversion succeeds");
    assert_eq!(module.ops[0].regions[0].blocks[0].ops[0].name, release_name);
}

#[test]
fn conversion_reaches_a_fixed_point_across_pattern_chains() {
    let mut context = Context::new();
    let borrow = context.op_name("x.mir", "borrow");
    let dup = context.op_name("x.mir", "dup");
    let retain = context.op_name("x.rc", "retain");
    let op = Operation::new(borrow, LocationId::default());
    let mut module = function_with_ops(&mut context, vec![op]);

    let core = context.intern("x.core");
    let rc = context.intern("x.rc");
    let mut target = ConversionTarget::new();
    target.legal_dialect(core).legal_dialect(rc);
    let patterns = vec![replace(borrow, dup), replace(dup, retain)];

    apply_conversion(&mut context, &mut module, &target, &patterns).expect("conversion succeeds");
    assert_eq!(module.ops[0].regions[0].blocks[0].ops[0].name, retain);
}

#[test]
fn an_illegal_operation_without_a_pattern_is_an_error() {
    let mut context = Context::new();
    let drop_name = context.op_name("x.mir", "drop");
    let drop = Operation::new(drop_name, LocationId::default());
    let mut module = function_with_ops(&mut context, vec![drop]);

    let core = context.intern("x.core");
    let mut target = ConversionTarget::new();
    target.legal_dialect(core);
    let patterns: Vec<Box<dyn RewritePattern>> = Vec::new();

    let error = apply_conversion(&mut context, &mut module, &target, &patterns)
        .expect_err("conversion must fail");
    assert!(matches!(
        error,
        ConversionError::IllegalOp { ref op, .. } if op == "x.mir.drop"
    ));
}

#[test]
fn changing_the_result_count_is_rejected() {
    let mut context = Context::new();
    let int = context.types.intern(Type::Int(64));
    let value = context.alloc_value(int);
    let drop_name = context.op_name("x.mir", "drop");
    let release_name = context.op_name("x.rc", "release");
    let mut drop = Operation::new(drop_name, LocationId::default());
    drop.results.push(value);
    let mut module = function_with_ops(&mut context, vec![drop]);

    let core = context.intern("x.core");
    let rc = context.intern("x.rc");
    let mut target = ConversionTarget::new();
    target.legal_dialect(core).legal_dialect(rc);
    let patterns = vec![Box::new(Replace {
        from: drop_name,
        to: release_name,
        keep_results: false,
    }) as Box<dyn RewritePattern>];

    let error = apply_conversion(&mut context, &mut module, &target, &patterns)
        .expect_err("conversion must fail");
    assert!(matches!(
        error,
        ConversionError::ResultCountMismatch {
            expected: 1,
            actual: 0,
            ..
        }
    ));
}

#[test]
fn an_illegal_result_type_is_reported() {
    let mut context = Context::new();
    let legal_int = context.types.intern(Type::Int(64));
    let illegal_bool = context.types.intern(Type::Bool);
    let value = context.alloc_value(illegal_bool);
    let const_name = context.op_name("x.core", "const");
    let mut constant = Operation::new(const_name, LocationId::default());
    constant.results.push(value);
    let mut module = function_with_ops(&mut context, vec![constant]);

    let core = context.intern("x.core");
    let mut target = ConversionTarget::new();
    target.legal_dialect(core).legal_type(legal_int);
    let patterns: Vec<Box<dyn RewritePattern>> = Vec::new();

    let error = apply_conversion(&mut context, &mut module, &target, &patterns)
        .expect_err("conversion must fail");
    assert!(matches!(
        error,
        ConversionError::IllegalType { ty, .. } if ty == illegal_bool
    ));
}

#[test]
fn legal_operations_are_left_alone() {
    let mut context = Context::new();
    let add_name = context.op_name("x.core", "add");
    let add = Operation::new(add_name, LocationId::default());
    let mut module = function_with_ops(&mut context, vec![add]);

    let core = context.intern("x.core");
    let mut target = ConversionTarget::new();
    target.legal_dialect(core);
    let patterns: Vec<Box<dyn RewritePattern>> = Vec::new();

    apply_conversion(&mut context, &mut module, &target, &patterns).expect("conversion succeeds");
    assert_eq!(module.ops[0].regions[0].blocks[0].ops[0].name, add_name);
}
