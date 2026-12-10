//! Routes compiler-generated aggregate allocations and Perceus reuses to the
//! reference-counted heap.
//!
//! MIR `Alloc` lowers to `(T *) malloc(size)` (or to the bump arena after a
//! later pass). Perceus inserts `dup`/`drop` around the resulting values, so
//! the allocation must carry an `XrtHeader` and a description of which 8-byte
//! fields hold reference-counted children. This pass rewrites exactly that
//! shape:
//!
//! ```text
//! (T *) malloc(size)       ->  (T *) xrt_alloc_fields(size, XRT_KIND_STRUCT, mask, 0)
//! (T *) x_reuse_bytes(obj, size) ->  (T *) xrt_reuse_fields(obj, size, XRT_KIND_STRUCT, mask, 0)
//! ```
//!
//! The mask is derived from the LIR struct/class declaration: bit `i` means
//! field `i` (at payload offset `8 * i`) may hold a string, a boxed `XValue`,
//! or a pointer to another heap aggregate. The runtime releases those fields
//! recursively when the object's count reaches zero and ignores fields that
//! point at untracked memory (literals, arena data, foreign pointers).
//!
//! Only `(NamedStruct *) ...` casts are rewritten, so user `malloc` calls and
//! non-aggregate allocations are untouched.

use std::collections::HashMap;

use crate::{Declaration, Expression, ExternFunction, Literal, Program, Statement, Type};

const RC_ALLOC_FN: &str = "xrt_alloc_fields";
const RC_REUSE_FN: &str = "xrt_reuse_fields";
/// Placeholder emitted by `MirInstruction::Reuse` lowering, rewritten above
/// once the aggregate's field mask is known.
const REUSE_PLACEHOLDER_FN: &str = "x_reuse_bytes";
/// `XRT_KIND_STRUCT` from `library/runtime/xrt.h`.
const XRT_KIND_STRUCT: i64 = 4;

/// Which runtime entry points the pass introduced, so only the required
/// extern declarations are appended.
#[derive(Default)]
struct Rewrites {
    alloc: bool,
    reuse: bool,
}

/// Rewrites compiler-generated aggregate allocations and reuses to the
/// reference-counted heap.
pub fn use_rc_alloc(program: &mut Program) {
    let masks = aggregate_masks(program);
    if masks.is_empty() {
        return;
    }

    let mut rewrites = Rewrites::default();
    for decl in &mut program.declarations {
        match decl {
            Declaration::Function(func) => walk_block(&mut func.body, &masks, &mut rewrites),
            Declaration::Global(global) => {
                if let Some(initializer) = &mut global.initializer {
                    walk_expression(initializer, &masks, &mut rewrites);
                }
            }
            _ => {}
        }
    }
    if !rewrites.alloc && !rewrites.reuse {
        return;
    }

    if rewrites.alloc {
        declare_extern(
            program,
            RC_ALLOC_FN,
            vec![Type::Size, Type::Int, Type::LongLong, Type::Int],
        );
    }
    if rewrites.reuse {
        declare_extern(
            program,
            RC_REUSE_FN,
            vec![
                Type::Pointer(Box::new(Type::Void)),
                Type::Size,
                Type::Int,
                Type::LongLong,
                Type::Int,
            ],
        );
    }
}

fn declare_extern(program: &mut Program, name: &str, parameters: Vec<Type>) {
    let declared = program.declarations.iter().any(|declaration| {
        matches!(declaration, Declaration::ExternFunction(function) if function.name == name)
    });
    if declared {
        return;
    }
    program
        .declarations
        .push(Declaration::ExternFunction(ExternFunction {
            name: name.to_string(),
            type_params: Vec::new(),
            return_type: Type::Pointer(Box::new(Type::Void)),
            parameters,
            abi: Some("c".to_string()),
        }));
}

fn aggregate_masks(program: &Program) -> HashMap<String, u64> {
    let mut masks = HashMap::new();
    for declaration in &program.declarations {
        match declaration {
            Declaration::Struct(struct_) => {
                masks.insert(struct_.name.clone(), field_mask(&struct_.fields));
            }
            Declaration::Class(class) => {
                masks.insert(class.name.clone(), field_mask(&class.fields));
            }
            _ => {}
        }
    }
    masks
}

fn field_mask(fields: &[crate::Field]) -> u64 {
    let mut mask = 0u64;
    for (index, field) in fields.iter().enumerate().take(64) {
        if is_rc_field_type(&field.type_) {
            mask |= 1u64 << index;
        }
    }
    mask
}

fn is_rc_field_type(ty: &Type) -> bool {
    match ty {
        Type::Qualified(_, inner) => is_rc_field_type(inner),
        Type::Pointer(inner) => match inner.as_ref() {
            Type::Void => false,
            Type::Char | Type::Schar | Type::Uchar => true,
            Type::Named(_) => true,
            _ => false,
        },
        _ => false,
    }
}

fn is_alloc_call(callee: &Expression) -> bool {
    matches!(
        callee,
        Expression::Variable(name) if name == "malloc" || name == "x_alloc_bytes"
    )
}

fn is_reuse_call(callee: &Expression) -> bool {
    matches!(callee, Expression::Variable(name) if name == REUSE_PLACEHOLDER_FN)
}

fn walk_block(block: &mut crate::Block, masks: &HashMap<String, u64>, rewrites: &mut Rewrites) {
    for statement in &mut block.statements {
        walk_statement(statement, masks, rewrites);
    }
}

fn walk_statement(
    statement: &mut Statement,
    masks: &HashMap<String, u64>,
    rewrites: &mut Rewrites,
) {
    match statement {
        Statement::Expression(expression) => walk_expression(expression, masks, rewrites),
        Statement::Declaration(Declaration::Function(function)) => {
            walk_block(&mut function.body, masks, rewrites);
        }
        Statement::Variable(variable) => {
            if let Some(initializer) = &mut variable.initializer {
                walk_expression(initializer, masks, rewrites);
            }
        }
        Statement::If(if_statement) => {
            walk_expression(&mut if_statement.condition, masks, rewrites);
            walk_statement(&mut if_statement.then_branch, masks, rewrites);
            if let Some(else_branch) = &mut if_statement.else_branch {
                walk_statement(else_branch, masks, rewrites);
            }
        }
        Statement::While(while_statement) => {
            walk_expression(&mut while_statement.condition, masks, rewrites);
            walk_statement(&mut while_statement.body, masks, rewrites);
        }
        Statement::DoWhile(do_while) => {
            walk_statement(&mut do_while.body, masks, rewrites);
            walk_expression(&mut do_while.condition, masks, rewrites);
        }
        Statement::For(for_loop) => {
            if let Some(initializer) = &mut for_loop.initializer {
                walk_statement(initializer, masks, rewrites);
            }
            if let Some(condition) = &mut for_loop.condition {
                walk_expression(condition, masks, rewrites);
            }
            if let Some(increment) = &mut for_loop.increment {
                walk_expression(increment, masks, rewrites);
            }
            walk_statement(&mut for_loop.body, masks, rewrites);
        }
        Statement::Switch(switch_statement) => {
            walk_expression(&mut switch_statement.expression, masks, rewrites);
            for case in &mut switch_statement.cases {
                walk_expression(&mut case.value, masks, rewrites);
                walk_statement(&mut case.body, masks, rewrites);
            }
            if let Some(default) = &mut switch_statement.default {
                walk_statement(default, masks, rewrites);
            }
        }
        Statement::Match(match_statement) => {
            walk_expression(&mut match_statement.scrutinee, masks, rewrites);
            for case in &mut match_statement.cases {
                if let Some(guard) = &mut case.guard {
                    walk_expression(guard, masks, rewrites);
                }
                walk_block(&mut case.body, masks, rewrites);
            }
        }
        Statement::Try(try_statement) => {
            walk_block(&mut try_statement.body, masks, rewrites);
            for clause in &mut try_statement.catch_clauses {
                walk_block(&mut clause.body, masks, rewrites);
            }
            if let Some(finally) = &mut try_statement.finally_block {
                walk_block(finally, masks, rewrites);
            }
        }
        Statement::Return(Some(expression)) => walk_expression(expression, masks, rewrites),
        Statement::Compound(block) => walk_block(block, masks, rewrites),
        _ => {}
    }
}

fn walk_expression(
    expression: &mut Expression,
    masks: &HashMap<String, u64>,
    rewrites: &mut Rewrites,
) {
    match expression {
        Expression::Cast(target, inner) => {
            let mask = match target {
                Type::Pointer(pointee) => match pointee.as_ref() {
                    Type::Named(name) => masks.get(name).copied(),
                    _ => None,
                },
                _ => None,
            };
            if let Some(mask) = mask {
                // Inspect first, then replace: the replacement expression
                // borrows the old call's operands by value.
                let rewrite = match inner.as_ref() {
                    Expression::Call(callee, args) if is_alloc_call(callee) && args.len() == 1 => {
                        Some((
                            RC_ALLOC_FN,
                            vec![
                                args[0].clone(),
                                Expression::Literal(Literal::Integer(XRT_KIND_STRUCT)),
                                Expression::Literal(Literal::UnsignedLongLong(mask)),
                                Expression::Literal(Literal::Integer(0)),
                            ],
                        ))
                    }
                    Expression::Call(callee, args) if is_reuse_call(callee) && args.len() == 2 => {
                        Some((
                            RC_REUSE_FN,
                            vec![
                                args[0].clone(),
                                args[1].clone(),
                                Expression::Literal(Literal::Integer(XRT_KIND_STRUCT)),
                                Expression::Literal(Literal::UnsignedLongLong(mask)),
                                Expression::Literal(Literal::Integer(0)),
                            ],
                        ))
                    }
                    _ => None,
                };
                if let Some((name, args)) = rewrite {
                    **inner =
                        Expression::Call(Box::new(Expression::Variable(name.to_string())), args);
                    if name == RC_ALLOC_FN {
                        rewrites.alloc = true;
                    } else {
                        rewrites.reuse = true;
                    }
                }
            }
            walk_expression(inner, masks, rewrites);
        }
        Expression::Call(callee, args) => {
            walk_expression(callee, masks, rewrites);
            for argument in args {
                walk_expression(argument, masks, rewrites);
            }
        }
        Expression::Unary(_, inner)
        | Expression::AddressOf(inner)
        | Expression::Dereference(inner)
        | Expression::SizeOfExpr(inner)
        | Expression::Parenthesized(inner) => walk_expression(inner, masks, rewrites),
        Expression::Binary(_, left, right) => {
            walk_expression(left, masks, rewrites);
            walk_expression(right, masks, rewrites);
        }
        Expression::Ternary(condition, then_expr, else_expr) => {
            walk_expression(condition, masks, rewrites);
            walk_expression(then_expr, masks, rewrites);
            walk_expression(else_expr, masks, rewrites);
        }
        Expression::Assign(left, right) => {
            walk_expression(left, masks, rewrites);
            walk_expression(right, masks, rewrites);
        }
        Expression::AssignOp(_, left, right) => {
            walk_expression(left, masks, rewrites);
            walk_expression(right, masks, rewrites);
        }
        Expression::Index(array, index) => {
            walk_expression(array, masks, rewrites);
            walk_expression(index, masks, rewrites);
        }
        Expression::Member(object, _) | Expression::PointerMember(object, _) => {
            walk_expression(object, masks, rewrites);
        }
        Expression::Comma(expressions) => {
            for expression in expressions {
                walk_expression(expression, masks, rewrites);
            }
        }
        Expression::InitializerList(initializers) => {
            walk_initializers(initializers, masks, rewrites)
        }
        Expression::CompoundLiteral(_, initializers) => {
            walk_initializers(initializers, masks, rewrites);
        }
        _ => {}
    }
}

fn walk_initializers(
    initializers: &mut [crate::Initializer],
    masks: &HashMap<String, u64>,
    rewrites: &mut Rewrites,
) {
    for initializer in initializers {
        match initializer {
            crate::Initializer::Expression(expression) => {
                walk_expression(expression, masks, rewrites)
            }
            crate::Initializer::List(inner) => walk_initializers(inner, masks, rewrites),
            crate::Initializer::Named(_, inner) => {
                walk_initializers(std::slice::from_mut(inner), masks, rewrites);
            }
            crate::Initializer::Indexed(index, inner) => {
                walk_expression(index, masks, rewrites);
                walk_initializers(std::slice::from_mut(inner), masks, rewrites);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Field, Function, Struct};

    fn allocation_struct(name: &str, fields: Vec<Field>) -> Program {
        let mut program = Program::new();
        program.add(Declaration::Struct(Struct {
            name: name.to_string(),
            fields,
        }));
        let mut function = Function::new(
            "make",
            Type::Pointer(Box::new(Type::Named(name.to_string()))),
        );
        let malloc = Expression::Call(
            Box::new(Expression::Variable("malloc".to_string())),
            vec![Expression::Literal(Literal::Integer(16))],
        );
        function.body.add(Statement::Return(Some(Expression::Cast(
            Type::Pointer(Box::new(Type::Named(name.to_string()))),
            Box::new(malloc),
        ))));
        program.add(Declaration::Function(function));
        program
    }

    #[test]
    fn rewrites_named_aggregate_allocation_with_field_mask() {
        let mut program = allocation_struct(
            "Frame",
            vec![
                Field {
                    name: "name".to_string(),
                    type_: Type::Qualified(
                        crate::Qualifiers::const_(),
                        Box::new(Type::Pointer(Box::new(Type::Char))),
                    ),
                },
                Field {
                    name: "line".to_string(),
                    type_: Type::Long,
                },
                Field {
                    name: "next".to_string(),
                    type_: Type::Pointer(Box::new(Type::Named("Frame".to_string()))),
                },
            ],
        );
        use_rc_alloc(&mut program);
        let text = format!("{program:?}");
        assert!(text.contains("xrt_alloc_fields"), "{text}");
        assert!(text.contains("UnsignedLongLong(5)"), "{text}");
        assert!(program.declarations.iter().any(|declaration| matches!(
            declaration,
            Declaration::ExternFunction(function) if function.name == RC_ALLOC_FN
        )));
    }

    #[test]
    fn ignores_allocations_of_undeclared_types() {
        let mut program = Program::new();
        let mut function = Function::new("make", Type::Pointer(Box::new(Type::Void)));
        let malloc = Expression::Call(
            Box::new(Expression::Variable("malloc".to_string())),
            vec![Expression::Literal(Literal::Integer(16))],
        );
        function.body.add(Statement::Return(Some(Expression::Cast(
            Type::Pointer(Box::new(Type::Void)),
            Box::new(malloc),
        ))));
        program.add(Declaration::Function(function));
        use_rc_alloc(&mut program);
        let text = format!("{program:?}");
        assert!(!text.contains("xrt_alloc_fields"), "{text}");
    }

    #[test]
    fn scalar_only_struct_field_mask_is_zero() {
        let mut program = allocation_struct(
            "Empty",
            vec![Field {
                name: "tag".to_string(),
                type_: Type::Long,
            }],
        );
        use_rc_alloc(&mut program);
        let text = format!("{program:?}");
        assert!(text.contains("xrt_alloc_fields"), "{text}");
        assert!(text.contains("UnsignedLongLong(0)"), "{text}");
    }

    #[test]
    fn rewrites_aggregate_reuse_with_field_mask() {
        let mut program = Program::new();
        program.add(Declaration::Struct(Struct {
            name: "Node".to_string(),
            fields: vec![Field {
                name: "next".to_string(),
                type_: Type::Pointer(Box::new(Type::Named("Node".to_string()))),
            }],
        }));
        let mut function = Function::new(
            "rebuild",
            Type::Pointer(Box::new(Type::Named("Node".to_string()))),
        );
        let placeholder = Expression::Call(
            Box::new(Expression::Variable(REUSE_PLACEHOLDER_FN.to_string())),
            vec![
                Expression::Variable("old".to_string()),
                Expression::Literal(Literal::Integer(8)),
            ],
        );
        function.body.add(Statement::Return(Some(Expression::Cast(
            Type::Pointer(Box::new(Type::Named("Node".to_string()))),
            Box::new(placeholder),
        ))));
        program.add(Declaration::Function(function));

        use_rc_alloc(&mut program);
        let text = format!("{program:?}");
        assert!(text.contains(RC_REUSE_FN), "{text}");
        assert!(!text.contains(REUSE_PLACEHOLDER_FN), "{text}");
        assert!(text.contains("UnsignedLongLong(1)"), "{text}");
        assert!(program.declarations.iter().any(|declaration| matches!(
            declaration,
            Declaration::ExternFunction(function) if function.name == RC_REUSE_FN
        )));
    }
}
