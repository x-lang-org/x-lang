//! Pass manager tests.

use x_xir::{
    print_module, standard_pipeline_with, AttrValue, Block, Context, LocationId, Module, OpBuilder,
    Operation, Pass, PassError, PassManager, PassManagerOptions, Region, Type, VerifyErrorKind,
};

struct Stamp {
    label: &'static str,
    key: &'static str,
}

impl Pass for Stamp {
    fn name(&self) -> &str {
        self.label
    }

    fn run(&mut self, context: &mut Context, module: &mut Module) -> Result<(), String> {
        let key = context.intern(self.key);
        let op = module.ops.first_mut().ok_or("module has no operations")?;
        op.attrs.set(key, AttrValue::Bool(true));
        Ok(())
    }
}

struct BreakTerminator;

impl Pass for BreakTerminator {
    fn name(&self) -> &str {
        "break-terminator"
    }

    fn run(&mut self, _context: &mut Context, module: &mut Module) -> Result<(), String> {
        let block = module
            .ops
            .first_mut()
            .and_then(|function| function.regions.first_mut())
            .and_then(|region| region.blocks.first_mut())
            .ok_or("module has no block")?;
        block.terminator = None;
        Ok(())
    }
}

struct Failing;

impl Pass for Failing {
    fn name(&self) -> &str {
        "failing"
    }

    fn run(&mut self, _context: &mut Context, _module: &mut Module) -> Result<(), String> {
        Err("boom".to_string())
    }
}

fn terminated_module(context: &mut Context) -> Module {
    let mut block = Block::new(Vec::new());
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
fn passes_run_in_order_and_snapshots_match_the_module() {
    let mut context = Context::new();
    let mut module = terminated_module(&mut context);

    let options = PassManagerOptions::default().with_printing(true);
    let mut manager = PassManager::with_options(options);
    manager.add(Box::new(Stamp {
        label: "first",
        key: "alpha",
    }));
    manager.add(Box::new(Stamp {
        label: "second",
        key: "beta",
    }));

    let report = manager
        .run(&mut context, &mut module)
        .expect("pipeline succeeds");
    assert_eq!(report.len(), 2);
    assert_eq!(report.snapshots[0].pass, "first");
    assert!(report.snapshots[0].module.contains("alpha = true"));
    assert!(!report.snapshots[0].module.contains("beta = true"));
    assert_eq!(report.snapshots[1].pass, "second");
    assert!(report.snapshots[1].module.contains("beta = true"));
    assert_eq!(report.snapshots[1].module, print_module(&context, &module));
}

#[test]
fn printing_is_off_by_default() {
    let mut context = Context::new();
    let mut module = terminated_module(&mut context);

    let mut manager = PassManager::new();
    manager.add(Box::new(Stamp {
        label: "stamp",
        key: "alpha",
    }));

    let report = manager
        .run(&mut context, &mut module)
        .expect("pipeline succeeds");
    assert!(report.is_empty());
}

#[test]
fn verification_after_each_pass_catches_invalid_modules() {
    let mut context = Context::new();
    let mut module = terminated_module(&mut context);

    let mut manager = PassManager::new();
    manager.add(Box::new(BreakTerminator));

    let error = manager
        .run(&mut context, &mut module)
        .expect_err("pipeline must fail verification");
    assert!(matches!(
        error,
        PassError::Verification {
            ref pass,
            ref errors,
        } if pass == "break-terminator"
            && errors
                .iter()
                .any(|error| matches!(&error.kind, VerifyErrorKind::MissingTerminator { .. }))
    ));
}

#[test]
fn verification_can_be_disabled() {
    let mut context = Context::new();
    let mut module = terminated_module(&mut context);

    let options = PassManagerOptions::default().with_verification(false);
    let mut manager = PassManager::with_options(options);
    manager.add(Box::new(BreakTerminator));

    manager
        .run(&mut context, &mut module)
        .expect("verification is disabled");
}

#[test]
fn pass_failures_abort_the_pipeline() {
    let mut context = Context::new();
    let mut module = terminated_module(&mut context);

    let mut manager = PassManager::new();
    manager.add(Box::new(Failing));

    let error = manager
        .run(&mut context, &mut module)
        .expect_err("pipeline must fail");
    assert!(matches!(
        error,
        PassError::Failed {
            ref pass,
            ref message,
        } if pass == "failing" && message == "boom"
    ));
}

/// Builds `fn f() -> i64 { const 1 + const 2 }` so const-fold has real work.
fn foldable_module(context: &mut Context) -> Module {
    let int = context.types.intern(Type::Int(64));
    let value_key = context.intern("value");

    let mut function = Operation::new(context.op_name("x.core", "func"), LocationId::default());
    let sym_key = context.intern("sym");
    let function_name = context.intern("f");
    function
        .attrs
        .set(sym_key, AttrValue::Symbol(function_name));

    let const_name = context.op_name("x.core", "const");
    let mut builder = OpBuilder::new(context, const_name);
    let one = builder.result(int);
    builder.attr(value_key, AttrValue::Integer(1));
    let first = builder.build();

    let mut builder = OpBuilder::new(context, const_name);
    let two = builder.result(int);
    builder.attr(value_key, AttrValue::Integer(2));
    let second = builder.build();

    let add_name = context.op_name("x.core", "add");
    let mut builder = OpBuilder::new(context, add_name);
    let sum = builder.result(int);
    builder.operand(one).operand(two);
    let add = builder.build();

    let ret_name = context.op_name("x.core", "ret");
    let mut builder = OpBuilder::new(context, ret_name);
    builder.operand(sum);
    let ret = builder.build();

    let mut block = Block::new(Vec::new());
    assert!(block.push(first));
    assert!(block.push(second));
    assert!(block.push(add));
    assert!(block.terminate(ret));

    let mut region = Region::new();
    region.push(block);
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);
    module
}

#[test]
fn print_ir_after_all_is_deterministic() {
    let options = PassManagerOptions::new().with_printing(true);

    // Two independently built contexts must produce byte-identical snapshots:
    // `--print-ir-after-all` may not depend on interning history or hash order.
    let mut first_context = Context::new();
    let mut first_module = foldable_module(&mut first_context);
    let first_report = standard_pipeline_with(options)
        .run(&mut first_context, &mut first_module)
        .expect("pipeline succeeds");

    let mut second_context = Context::new();
    let mut second_module = foldable_module(&mut second_context);
    let second_report = standard_pipeline_with(options)
        .run(&mut second_context, &mut second_module)
        .expect("pipeline succeeds");

    assert_eq!(first_report, second_report);
    assert_eq!(first_report.len(), 2);
    assert_eq!(first_report.snapshots[0].pass, "const-fold");
    assert_eq!(first_report.snapshots[1].pass, "dce");
    assert!(
        first_report.snapshots[0].module.contains("value = 3"),
        "expected folded constant:\n{}",
        first_report.snapshots[0].module
    );

    // Printing is a pure function of (context, module): calling it twice in a
    // row, or once after the pipeline, yields the same text.
    let printed = print_module(&first_context, &first_module);
    assert_eq!(printed, print_module(&first_context, &first_module));
    assert_eq!(printed, first_report.snapshots[1].module);

    // Re-running the pipeline is a fixed point, so the snapshots do not drift
    // when a module is compiled again in the same process.
    let rerun_report = standard_pipeline_with(options)
        .run(&mut first_context, &mut first_module)
        .expect("pipeline succeeds");
    assert_eq!(rerun_report.len(), 2);
    assert_eq!(rerun_report.snapshots[0].module, printed);
    assert_eq!(rerun_report.snapshots[1].module, printed);
}
