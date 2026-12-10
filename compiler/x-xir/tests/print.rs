//! Textual printer tests: the emitted form is a stable snapshot.

use x_xir::{
    print_module, AttrValue, Block, BlockId, Context, LocationId, Module, OpBuilder, Operation,
    Region, Successor, Type,
};

#[test]
fn a_function_prints_in_a_stable_format() {
    let mut context = Context::new();
    let int = context.types.intern(Type::Int(64));
    let function_type = context.types.intern(Type::Function {
        params: vec![int],
        result: int,
    });

    let mut function = Operation::new(context.op_name("x.core", "func"), LocationId::default());
    let sym_key = context.intern("sym");
    let function_name = context.intern("f");
    function
        .attrs
        .set(sym_key, AttrValue::Symbol(function_name));
    let type_key = context.intern("type");
    function.attrs.set(type_key, AttrValue::Type(function_type));

    let arg = context.alloc_value(int);
    let const_name = context.op_name("x.core", "const");
    let value_key = context.intern("value");
    let mut builder = OpBuilder::new(&mut context, const_name);
    let one = builder.result(int);
    builder.attr(value_key, AttrValue::Integer(1));
    let constant = builder.build();

    let add_name = context.op_name("x.core", "add");
    let mut builder = OpBuilder::new(&mut context, add_name);
    let sum = builder.result(int);
    builder.operand(arg).operand(one);
    let add = builder.build();

    let ret_name = context.op_name("x.core", "ret");
    let mut builder = OpBuilder::new(&mut context, ret_name);
    builder.operand(sum);
    let ret = builder.build();

    let mut block = Block::new(vec![arg]);
    assert!(block.push(constant));
    assert!(block.push(add));
    assert!(block.terminate(ret));

    let mut region = Region::new();
    region.push(block);
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);

    let expected = "\
module {
  x.core.func {sym = @f, type = fn(i64) -> i64} {
    ^bb0(%0: i64):
      %1 = x.core.const {value = 1} : i64
      %2 = x.core.add %0 %1 : i64
      x.core.ret %2
  }
}
";
    assert_eq!(print_module(&context, &module), expected);
}

#[test]
fn successor_edges_print_their_block_arguments() {
    let mut context = Context::new();
    let int = context.types.intern(Type::Int(64));
    let arg = context.alloc_value(int);

    let mut br = Operation::new(context.op_name("x.core", "br"), LocationId::default());
    br.successors
        .push(Successor::with_args(BlockId::new(1), vec![arg]));
    let mut entry = Block::new(vec![arg]);
    assert!(entry.terminate(br));

    let target_arg = context.alloc_value(int);
    let mut ret = Operation::new(context.op_name("x.core", "ret"), LocationId::default());
    ret.operands.push(target_arg);
    let mut target = Block::new(vec![target_arg]);
    assert!(target.terminate(ret));

    let mut region = Region::new();
    region.push(entry);
    region.push(target);
    let mut function = Operation::new(context.op_name("x.core", "func"), LocationId::default());
    function.regions.push(region);

    let mut module = Module::new();
    module.add(function);

    let printed = print_module(&context, &module);
    assert!(
        printed.contains("x.core.br -> ^bb1(%0)"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("^bb1(%1: i64):"),
        "unexpected printout:\n{printed}"
    );
}

#[test]
fn attributes_print_in_symbol_order_with_escapes() {
    let mut context = Context::new();
    let mut function = Operation::new(context.op_name("x.core", "func"), LocationId::default());
    let name_key = context.intern("name");
    let note_key = context.intern("note");
    function
        .attrs
        .set(name_key, AttrValue::String("a\"b\n".to_string()));
    function
        .attrs
        .set(note_key, AttrValue::IntegerArray(vec![1, -2, 3]));

    let mut module = Module::new();
    module.add(function);

    let printed = print_module(&context, &module);
    assert!(
        printed.contains(r#"name = "a\"b\n", note = [1, -2, 3]"#),
        "unexpected printout:\n{printed}"
    );
}
