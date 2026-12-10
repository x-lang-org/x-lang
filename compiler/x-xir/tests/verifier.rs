//! Verifier integration tests: each test builds a module by hand and checks a
//! single verification rule.

use x_xir::{
    verify_module, verify_module_with, AttrValue, Block, BlockId, Context, LocationId, Module,
    Operation, Region, Successor, Type, TypeId, ValueId, VerifierOptions, VerifyErrorKind,
};

fn op(context: &mut Context, dialect: &str, name: &str) -> Operation {
    Operation::new(context.op_name(dialect, name), LocationId::default())
}

fn int_context() -> (Context, TypeId) {
    let mut context = Context::new();
    let int = context.types.intern(Type::Int(64));
    (context, int)
}

fn ret(context: &mut Context, value: ValueId) -> Operation {
    let mut ret = op(context, "x.core", "ret");
    ret.operands.push(value);
    ret
}

fn failed_kinds(context: &Context, module: &Module) -> Vec<VerifyErrorKind> {
    verify_module(context, module)
        .expect_err("module should not verify")
        .into_iter()
        .map(|error| error.kind)
        .collect()
}

#[test]
fn an_empty_module_verifies() {
    let context = Context::new();
    assert_eq!(verify_module(&context, &Module::new()), Ok(()));
}

#[test]
fn a_branching_function_verifies() {
    let (mut context, int) = int_context();
    let bool_ty = context.types.intern(Type::Bool);

    let mut function = op(&mut context, "x.core", "func");
    let function_type = context.types.intern(Type::Function {
        params: vec![int, int],
        result: int,
    });
    let type_key = context.intern("type");
    function.attrs.set(type_key, AttrValue::Type(function_type));

    let a = context.alloc_value(int);
    let b = context.alloc_value(int);
    let condition = context.alloc_value(bool_ty);

    let mut cmp = op(&mut context, "x.core", "cmp");
    cmp.operands.extend([a, b]);
    cmp.results.push(condition);

    let mut cond_br = op(&mut context, "x.core", "cond_br");
    cond_br.operands.push(condition);
    cond_br
        .successors
        .push(Successor::with_args(BlockId::new(1), vec![a]));
    cond_br
        .successors
        .push(Successor::with_args(BlockId::new(2), vec![b]));

    let mut entry = Block::new(vec![a, b]);
    assert!(entry.push(cmp));
    assert!(entry.terminate(cond_br));

    let left = context.alloc_value(int);
    let mut left_block = Block::new(vec![left]);
    assert!(left_block.terminate(ret(&mut context, left)));

    let right = context.alloc_value(int);
    let mut right_block = Block::new(vec![right]);
    assert!(right_block.terminate(ret(&mut context, right)));

    let mut region = Region::new();
    region.push(entry);
    region.push(left_block);
    region.push(right_block);
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);
    assert_eq!(verify_module(&context, &module), Ok(()));
}

#[test]
fn nested_regions_may_capture_dominating_values() {
    let (mut context, int) = int_context();
    let captured = context.alloc_value(int);

    let mut inner_block = Block::new(Vec::new());
    assert!(inner_block.terminate(ret(&mut context, captured)));
    let mut inner_region = Region::new();
    inner_region.push(inner_block);

    let mut inner_function = op(&mut context, "x.core", "func");
    inner_function.regions.push(inner_region);

    let mut outer_block = Block::new(vec![captured]);
    assert!(outer_block.push(inner_function));
    assert!(outer_block.terminate(ret(&mut context, captured)));
    let mut outer_region = Region::new();
    outer_region.push(outer_block);

    let mut outer_function = op(&mut context, "x.core", "func");
    outer_function.regions.push(outer_region);

    let mut module = Module::new();
    module.add(outer_function);
    assert_eq!(verify_module(&context, &module), Ok(()));
}

#[test]
fn using_a_value_before_its_definition_is_rejected() {
    let (mut context, int) = int_context();
    let later = context.alloc_value(int);
    let sum = context.alloc_value(int);

    let mut add = op(&mut context, "x.core", "add");
    add.operands.push(later);
    add.results.push(sum);
    let mut constant = op(&mut context, "x.core", "const");
    constant.results.push(later);

    let mut entry = Block::new(Vec::new());
    assert!(entry.push(add));
    assert!(entry.push(constant));
    assert!(entry.terminate(ret(&mut context, sum)));

    let mut region = Region::new();
    region.push(entry);
    let mut function = op(&mut context, "x.core", "func");
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);
    assert!(failed_kinds(&context, &module)
        .contains(&VerifyErrorKind::UseBeforeDefinition { value: later }));
}

#[test]
fn a_value_from_a_sibling_block_does_not_dominate() {
    let (mut context, int) = int_context();
    let a = context.alloc_value(int);

    let mut br = op(&mut context, "x.core", "br");
    br.successors
        .push(Successor::with_args(BlockId::new(1), vec![a]));
    let mut entry = Block::new(Vec::new());
    assert!(entry.terminate(br));

    let left_arg = context.alloc_value(int);
    let right_arg = context.alloc_value(int);

    let mut left_block = Block::new(vec![left_arg]);
    assert!(left_block.terminate(ret(&mut context, right_arg)));

    let mut right_block = Block::new(vec![right_arg]);
    assert!(right_block.terminate(ret(&mut context, right_arg)));

    let mut region = Region::new();
    region.push(entry);
    region.push(left_block);
    region.push(right_block);
    let mut function = op(&mut context, "x.core", "func");
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);
    assert!(
        failed_kinds(&context, &module).contains(&VerifyErrorKind::NotDominated {
            value: right_arg,
            block: 1,
        })
    );
}

#[test]
fn successor_edges_check_arity() {
    let (mut context, int) = int_context();
    let a = context.alloc_value(int);

    let mut br = op(&mut context, "x.core", "br");
    br.successors
        .push(Successor::with_args(BlockId::new(1), vec![a, a]));
    let mut entry = Block::new(Vec::new());
    assert!(entry.terminate(br));

    let arg = context.alloc_value(int);
    let mut target = Block::new(vec![arg]);
    assert!(target.terminate(ret(&mut context, arg)));

    let mut region = Region::new();
    region.push(entry);
    region.push(target);
    let mut function = op(&mut context, "x.core", "func");
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);
    assert!(
        failed_kinds(&context, &module).contains(&VerifyErrorKind::SuccessorArity {
            block: 0,
            target: 1,
            expected: 1,
            actual: 2,
        })
    );
}

#[test]
fn successor_edges_check_types() {
    let (mut context, int) = int_context();
    let bool_ty = context.types.intern(Type::Bool);
    let a = context.alloc_value(int);

    let mut br = op(&mut context, "x.core", "br");
    br.successors
        .push(Successor::with_args(BlockId::new(1), vec![a]));
    let mut entry = Block::new(Vec::new());
    assert!(entry.terminate(br));

    let arg = context.alloc_value(bool_ty);
    let mut target = Block::new(vec![arg]);
    assert!(target.terminate(ret(&mut context, arg)));

    let mut region = Region::new();
    region.push(entry);
    region.push(target);
    let mut function = op(&mut context, "x.core", "func");
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);
    assert!(
        failed_kinds(&context, &module).contains(&VerifyErrorKind::SuccessorType {
            block: 0,
            target: 1,
            index: 0,
            expected: bool_ty,
            actual: int,
        })
    );
}

#[test]
fn blocks_must_be_terminated() {
    let mut context = Context::new();
    let mut function = op(&mut context, "x.core", "func");
    let mut region = Region::new();
    region.push(Block::new(Vec::new()));
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);
    assert!(
        failed_kinds(&context, &module).contains(&VerifyErrorKind::MissingTerminator { block: 0 })
    );
}

#[test]
fn definitions_are_unique_and_typed() {
    let (mut context, int) = int_context();
    let shared = context.alloc_value(int);
    let untyped = ValueId::new(900);

    let mut first = op(&mut context, "x.core", "const");
    first.results.push(shared);
    let mut second = op(&mut context, "x.core", "const");
    second.results.push(shared);
    let mut third = op(&mut context, "x.core", "const");
    third.results.push(untyped);

    let mut module = Module::new();
    module.add(first);
    module.add(second);
    module.add(third);

    let kinds = failed_kinds(&context, &module);
    assert!(kinds.contains(&VerifyErrorKind::DuplicateDefinition { value: shared }));
    assert!(kinds.contains(&VerifyErrorKind::UnknownValueType { value: untyped }));
}

#[test]
fn undefined_values_are_rejected() {
    let mut context = Context::new();
    let mut ret = op(&mut context, "x.core", "ret");
    ret.operands.push(ValueId::new(404));
    let mut entry = Block::new(Vec::new());
    assert!(entry.terminate(ret));

    let mut region = Region::new();
    region.push(entry);
    let mut function = op(&mut context, "x.core", "func");
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);
    assert!(
        failed_kinds(&context, &module).contains(&VerifyErrorKind::UndefinedValue {
            value: ValueId::new(404)
        })
    );
}

#[test]
fn unknown_dialects_and_closed_dialect_ops_are_rejected() {
    let mut context = Context::new();
    let mut module = Module::new();
    module.add(op(&mut context, "x.nope", "thing"));
    module.add(op(&mut context, "x.core", "frobnicate"));

    let kinds = failed_kinds(&context, &module);
    assert!(kinds
        .iter()
        .any(|kind| matches!(kind, VerifyErrorKind::UnknownDialect { .. })));
    assert!(kinds
        .iter()
        .any(|kind| matches!(kind, VerifyErrorKind::UnregisteredOp { .. })));
}

#[test]
fn target_operations_require_legalization() {
    let mut context = Context::new();
    let mut module = Module::new();
    module.add(op(&mut context, "x.target", "x86.mov"));

    assert!(failed_kinds(&context, &module)
        .iter()
        .any(|kind| matches!(kind, VerifyErrorKind::TargetOpBeforeLegalization { .. })));
    assert_eq!(
        verify_module_with(
            &context,
            &module,
            VerifierOptions {
                allow_target_ops: true,
            },
        ),
        Ok(())
    );
}
