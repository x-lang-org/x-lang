//! 把编译器生成的 `malloc` 分配重定向到运行时 bump arena。
//!
//! X 的 Perceus 释放目前是 no-op（`x_perceus_release` 不回收任何对象），因此
//! 编译器为类/枚举/闭包等对象生成的 `malloc` 实际上从不配对 `free`。运行时的
//! 字符串/列表辅助函数已经使用进程级 bump arena（`x_xalloc`），这里把同一
//! 策略用于编译器生成的对象分配：调用 `x_alloc_bytes(size)`，一次分配只需要
//! 几条指令，无需进入 CRT 的通用堆。
//!
//! 该 pass 只改 `malloc(...)` 调用点，不动函数体内其它外部调用；仅在后端明确
//! 链接 X 运行时（native / Zig）时启用。语义保持：分配出的内存同样未初始化、
//! 同样生命周期到进程结束，地址对齐由运行时保证（16 字节）。
//!
//! 注意：用户代码若自行声明并调用 `malloc`，同样会被重定向；这与“托管对象
//! 分配”一致，且 X 程序没有受支持的 `free` 路径（释放由运行时负责）。

use crate::{Declaration, Expression, ExternFunction, Program, Statement, Type};

const ARENA_FN: &str = "x_alloc_bytes";

/// 将整个程序中的 `malloc` 调用改写为 `x_alloc_bytes`。
pub fn use_arena_alloc(program: &mut Program) {
    let mut found = false;
    for decl in &mut program.declarations {
        if let Declaration::Function(func) = decl {
            walk_statement_block(&mut func.body, &mut found);
        }
    }
    if !found {
        return;
    }
    let declared = program
        .declarations
        .iter()
        .any(|d| matches!(d, Declaration::ExternFunction(ef) if ef.name == ARENA_FN));
    if !declared {
        // 与 LIR 降阶时为 malloc 生成的声明保持同一签名。
        program
            .declarations
            .push(Declaration::ExternFunction(ExternFunction {
                name: ARENA_FN.to_string(),
                type_params: Vec::new(),
                return_type: Type::Pointer(Box::new(Type::Void)),
                parameters: vec![Type::Size],
                abi: Some("c".to_string()),
            }));
    }
}

fn walk_statement(stmt: &mut Statement, found: &mut bool) {
    match stmt {
        Statement::Expression(e) => walk_expression(e, found),
        Statement::Declaration(decl) => {
            if let Declaration::Function(func) = decl {
                walk_statement_block(&mut func.body, found);
            }
        }
        Statement::Variable(v) => {
            if let Some(init) = &mut v.initializer {
                walk_expression(init, found);
            }
        }
        Statement::If(i) => {
            walk_expression(&mut i.condition, found);
            walk_statement(&mut i.then_branch, found);
            if let Some(e) = &mut i.else_branch {
                walk_statement(e, found);
            }
        }
        Statement::While(w) => {
            walk_expression(&mut w.condition, found);
            walk_statement(&mut w.body, found);
        }
        Statement::DoWhile(d) => {
            walk_statement(&mut d.body, found);
            walk_expression(&mut d.condition, found);
        }
        Statement::For(f) => {
            if let Some(init) = &mut f.initializer {
                walk_statement(init, found);
            }
            if let Some(cond) = &mut f.condition {
                walk_expression(cond, found);
            }
            if let Some(inc) = &mut f.increment {
                walk_expression(inc, found);
            }
            walk_statement(&mut f.body, found);
        }
        Statement::Switch(sw) => {
            walk_expression(&mut sw.expression, found);
            for case in &mut sw.cases {
                walk_expression(&mut case.value, found);
                walk_statement(&mut case.body, found);
            }
            if let Some(d) = &mut sw.default {
                walk_statement(d, found);
            }
        }
        Statement::Match(m) => {
            walk_expression(&mut m.scrutinee, found);
            for case in &mut m.cases {
                if let Some(guard) = &mut case.guard {
                    walk_expression(guard, found);
                }
                walk_statement_block(&mut case.body, found);
            }
        }
        Statement::Try(t) => {
            walk_statement_block(&mut t.body, found);
            for clause in &mut t.catch_clauses {
                walk_statement_block(&mut clause.body, found);
            }
            if let Some(f) = &mut t.finally_block {
                walk_statement_block(f, found);
            }
        }
        Statement::Return(Some(e)) => walk_expression(e, found),
        Statement::Compound(b) => walk_statement_block(b, found),
        _ => {}
    }
}

fn walk_statement_block(block: &mut crate::Block, found: &mut bool) {
    for s in &mut block.statements {
        walk_statement(s, found);
    }
}

fn walk_expression(expr: &mut Expression, found: &mut bool) {
    match expr {
        Expression::Call(callee, args) => {
            if matches!(callee.as_ref(), Expression::Variable(name) if name == "malloc") {
                **callee = Expression::Variable(ARENA_FN.to_string());
                *found = true;
            }
            walk_expression(callee, found);
            for a in args {
                walk_expression(a, found);
            }
        }
        Expression::Unary(_, e)
        | Expression::AddressOf(e)
        | Expression::Dereference(e)
        | Expression::Cast(_, e)
        | Expression::SizeOfExpr(e)
        | Expression::Parenthesized(e) => walk_expression(e, found),
        Expression::Binary(_, l, r) => {
            walk_expression(l, found);
            walk_expression(r, found);
        }
        Expression::Ternary(c, t, f) => {
            walk_expression(c, found);
            walk_expression(t, found);
            walk_expression(f, found);
        }
        Expression::Assign(l, r) => {
            walk_expression(l, found);
            walk_expression(r, found);
        }
        Expression::AssignOp(_, l, r) => {
            walk_expression(l, found);
            walk_expression(r, found);
        }
        Expression::Index(a, i) => {
            walk_expression(a, found);
            walk_expression(i, found);
        }
        Expression::Member(o, _) | Expression::PointerMember(o, _) => {
            walk_expression(o, found);
        }
        Expression::Comma(es) => {
            for e in es {
                walk_expression(e, found);
            }
        }
        Expression::InitializerList(inits) => walk_initializers(inits, found),
        Expression::CompoundLiteral(_, inits) => walk_initializers(inits, found),
        _ => {}
    }
}

fn walk_initializers(inits: &mut [crate::Initializer], found: &mut bool) {
    for init in inits {
        match init {
            crate::Initializer::Expression(e) => walk_expression(e, found),
            crate::Initializer::List(inner) => walk_initializers(inner, found),
            crate::Initializer::Named(_, inner) => {
                walk_initializers(std::slice::from_mut(inner), found)
            }
            crate::Initializer::Indexed(e, inner) => {
                walk_expression(e, found);
                walk_initializers(std::slice::from_mut(inner), found);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Block, Function, Program};

    fn program_with(stmts: Vec<Statement>) -> Program {
        Program {
            declarations: vec![Declaration::Function(Function {
                name: "main".to_string(),
                type_params: Vec::new(),
                return_type: Type::Int,
                parameters: Vec::new(),
                body: Block { statements: stmts },
                is_static: false,
                is_inline: false,
            })],
        }
    }

    fn malloc_stmt() -> Statement {
        Statement::Expression(Expression::Call(
            Box::new(Expression::Variable("malloc".to_string())),
            vec![Expression::Literal(crate::Literal::Integer(32))],
        ))
    }

    #[test]
    fn rewrites_malloc_calls_and_declares_runtime_fn() {
        let mut program = program_with(vec![malloc_stmt()]);
        use_arena_alloc(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("x_alloc_bytes"));
        assert!(!text.contains("\"malloc\""));
        assert!(program.declarations.iter().any(|d| matches!(
            d,
            Declaration::ExternFunction(ef) if ef.name == "x_alloc_bytes"
        )));
    }

    #[test]
    fn leaves_programs_without_malloc_unchanged() {
        let mut program = program_with(vec![Statement::Return(Some(Expression::Literal(
            crate::Literal::Integer(0),
        )))]);
        let before = program.clone();
        use_arena_alloc(&mut program);
        assert_eq!(before, program);
    }

    #[test]
    fn rewrites_calls_nested_in_expressions() {
        let call = Expression::Call(
            Box::new(Expression::Variable("malloc".to_string())),
            vec![Expression::Literal(crate::Literal::Integer(8))],
        );
        let mut program = program_with(vec![Statement::Variable(crate::Variable {
            name: "p".to_string(),
            type_: Type::Pointer(Box::new(Type::Void)),
            initializer: Some(Expression::Parenthesized(Box::new(call))),
            is_static: false,
            is_extern: false,
        })]);
        use_arena_alloc(&mut program);
        let text = format!("{:?}", program);
        assert!(!text.contains("\"malloc\""));
        assert!(text.contains("x_alloc_bytes"));
    }

    #[test]
    fn keeps_other_extern_calls() {
        let mut program = program_with(vec![Statement::Expression(Expression::Call(
            Box::new(Expression::Variable("printf".to_string())),
            vec![],
        ))]);
        use_arena_alloc(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("\"printf\""));
        assert!(!text.contains("x_alloc_bytes"));
    }
}
