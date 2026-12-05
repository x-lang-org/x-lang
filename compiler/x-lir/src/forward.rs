//! 局部临时量前送（single-use temporary forwarding）
//!
//! MIR 把每个表达式结果落成一个中间局部量（`tN`），LIR 因此常见
//! `t1 = a + b; t2 = t1 * c; ...` 这样的直线链条。若某个局部量在函数内
//! 恰好写一次、读一次，且定义表达式与使用它的下一条语句都是纯表达式
//! （无调用、无赋值、无自增/自减），就可以把定义直接代入使用点并删除
//! 该赋值：
//!
//! ```text
//! t1 = a + b          →   t2 = (a + b) * c
//! t2 = t1 * c
//! ```
//!
//! 相邻语句之间没有可观察副作用，代入不改变求值顺序或结果；读次数为 1
//! 保证删除定义不会丢失其它使用。连续链条通过回溯反复前送，最终把整棵
//! 表达式还原为一个嵌套表达式，让后端用寄存器而不是栈槽传递中间值。
//!
//! 该变换只依赖 IR 形状，不依赖函数名或输入数据；对任何前端产生的 LIR
//! 都适用。

use crate::{Block, Declaration, Expression, Initializer, Program, Statement, UnaryOp};
use std::collections::{HashMap, HashSet};

/// 对整个程序执行局部临时量前送。
pub fn forward_single_use_temporaries(program: &mut Program) {
    for decl in &mut program.declarations {
        if let Declaration::Function(func) = decl {
            let info = FunctionInfo::collect(&func.body);
            forward_block(&mut func.body, &info);
        }
    }
}

struct FunctionInfo {
    declared: HashSet<String>,
    address_taken: HashSet<String>,
    reads: HashMap<String, usize>,
    writes: HashMap<String, usize>,
}

impl FunctionInfo {
    fn collect(body: &Block) -> Self {
        let mut info = Self {
            declared: HashSet::new(),
            address_taken: HashSet::new(),
            reads: HashMap::new(),
            writes: HashMap::new(),
        };
        info.scan_block(body);
        info
    }

    fn eligible(&self, name: &str) -> bool {
        self.declared.contains(name)
            && !self.address_taken.contains(name)
            && self.reads.get(name).copied().unwrap_or(0) == 1
            && self.writes.get(name).copied().unwrap_or(0) == 1
    }

    fn scan_block(&mut self, block: &Block) {
        for stmt in &block.statements {
            self.scan_stmt(stmt);
        }
    }

    fn scan_stmt(&mut self, stmt: &Statement) {
        match stmt {
            Statement::Expression(e) => self.scan_expr(e),
            Statement::Variable(v) => {
                self.declared.insert(v.name.clone());
                if let Some(init) = &v.initializer {
                    *self.writes.entry(v.name.clone()).or_default() += 1;
                    self.scan_expr(init);
                }
            }
            Statement::If(i) => {
                self.scan_expr(&i.condition);
                self.scan_stmt(&i.then_branch);
                if let Some(e) = &i.else_branch {
                    self.scan_stmt(e);
                }
            }
            Statement::While(w) => {
                self.scan_expr(&w.condition);
                self.scan_stmt(&w.body);
            }
            Statement::DoWhile(w) => {
                self.scan_stmt(&w.body);
                self.scan_expr(&w.condition);
            }
            Statement::For(f) => {
                if let Some(init) = &f.initializer {
                    self.scan_stmt(init);
                }
                if let Some(cond) = &f.condition {
                    self.scan_expr(cond);
                }
                if let Some(inc) = &f.increment {
                    self.scan_expr(inc);
                }
                self.scan_stmt(&f.body);
            }
            Statement::Switch(s) => {
                self.scan_expr(&s.expression);
                for case in &s.cases {
                    self.scan_expr(&case.value);
                    self.scan_stmt(&case.body);
                }
                if let Some(default) = &s.default {
                    self.scan_stmt(default);
                }
            }
            Statement::Match(m) => {
                self.scan_expr(&m.scrutinee);
                for case in &m.cases {
                    if let Some(g) = &case.guard {
                        self.scan_expr(g);
                    }
                    self.scan_block(&case.body);
                }
            }
            Statement::Try(t) => {
                self.scan_block(&t.body);
                for catch in &t.catch_clauses {
                    self.scan_block(&catch.body);
                }
                if let Some(finally) = &t.finally_block {
                    self.scan_block(finally);
                }
            }
            Statement::Return(Some(e)) => self.scan_expr(e),
            Statement::Compound(b) => self.scan_block(b),
            _ => {}
        }
    }

    fn scan_expr(&mut self, e: &Expression) {
        match e {
            Expression::Variable(name) => {
                *self.reads.entry(name.clone()).or_default() += 1;
            }
            Expression::Literal(_) => {}
            Expression::Unary(op, inner) => {
                if matches!(
                    op,
                    UnaryOp::PreIncrement
                        | UnaryOp::PreDecrement
                        | UnaryOp::PostIncrement
                        | UnaryOp::PostDecrement
                ) {
                    if let Expression::Variable(name) = inner.as_ref() {
                        *self.writes.entry(name.clone()).or_default() += 1;
                        *self.reads.entry(name.clone()).or_default() += 1;
                        return;
                    }
                }
                self.scan_expr(inner);
            }
            Expression::Binary(_, l, r) => {
                self.scan_expr(l);
                self.scan_expr(r);
            }
            Expression::Ternary(c, t, e) => {
                self.scan_expr(c);
                self.scan_expr(t);
                self.scan_expr(e);
            }
            Expression::Assign(target, value) => {
                self.scan_target(target);
                self.scan_expr(value);
            }
            Expression::AssignOp(_, target, value) => {
                if let Expression::Variable(name) = target.as_ref() {
                    // `t op= v` 同时读写 t。
                    *self.writes.entry(name.clone()).or_default() += 1;
                    *self.reads.entry(name.clone()).or_default() += 1;
                } else {
                    self.scan_target(target);
                }
                self.scan_expr(value);
            }
            Expression::Call(f, args) => {
                self.scan_expr(f);
                for a in args {
                    self.scan_expr(a);
                }
            }
            Expression::Index(a, i) => {
                self.scan_expr(a);
                self.scan_expr(i);
            }
            Expression::Member(o, _) => self.scan_expr(o),
            Expression::PointerMember(o, _) => self.scan_expr(o),
            Expression::AddressOf(inner) => {
                if let Expression::Variable(name) = inner.as_ref() {
                    self.address_taken.insert(name.clone());
                }
                self.scan_expr(inner);
            }
            Expression::Dereference(inner) => self.scan_expr(inner),
            Expression::Cast(_, inner) => self.scan_expr(inner),
            Expression::SizeOf(_) | Expression::AlignOf(_) => {}
            Expression::SizeOfExpr(inner) => self.scan_expr(inner),
            Expression::Comma(items) => {
                for item in items {
                    self.scan_expr(item);
                }
            }
            Expression::Parenthesized(inner) => self.scan_expr(inner),
            Expression::InitializerList(inits) => {
                for init in inits {
                    self.scan_initializer(init);
                }
            }
            Expression::CompoundLiteral(_, inits) => {
                for init in inits {
                    self.scan_initializer(init);
                }
            }
        }
    }

    /// 赋值目标：`t = v` 记为对 t 的一次写；`a[i] = v` 里 a/i 仍是读。
    fn scan_target(&mut self, target: &Expression) {
        match target {
            Expression::Variable(name) => {
                *self.writes.entry(name.clone()).or_default() += 1;
            }
            other => self.scan_expr(other),
        }
    }

    fn scan_initializer(&mut self, init: &Initializer) {
        match init {
            Initializer::Expression(e) => self.scan_expr(e),
            Initializer::List(items) => {
                for item in items {
                    self.scan_initializer(item);
                }
            }
            Initializer::Named(_, inner) => self.scan_initializer(inner),
            Initializer::Indexed(idx, inner) => {
                self.scan_expr(idx);
                self.scan_initializer(inner);
            }
        }
    }
}

fn forward_block(block: &mut Block, info: &FunctionInfo) {
    forward_list(&mut block.statements, info);
}

fn forward_list(stmts: &mut Vec<Statement>, info: &FunctionInfo) {
    let mut i = 0usize;
    while i + 1 < stmts.len() {
        let def = def_of(&stmts[i]);
        if let Some((name, rhs)) = def {
            if info.eligible(&name)
                && expr_pure(&rhs)
                && expr_reads(&rhs, &name) == 0
                && stmt_replace_in_next(&mut stmts[i + 1], &name, &rhs)
            {
                stmts.remove(i);
                if i > 0 {
                    i -= 1;
                }
                continue;
            }
        }
        i += 1;
    }
    for stmt in stmts.iter_mut() {
        forward_nested(stmt, info);
    }
}

/// 尝试把 `name` 的唯一读取替换到后继语句中。仅当下一条语句在执行该读取前
/// 没有可观察副作用（赋值语句的读取侧、return、条件表达式）时允许。
fn stmt_replace_in_next(stmt: &mut Statement, name: &str, rhs: &Expression) -> bool {
    match stmt {
        Statement::Expression(e) => {
            if expr_reads(e, name) != 1 {
                return false;
            }
            if let Expression::Assign(target, value) = e {
                // 赋值：只允许在读取侧/目标子表达式内替换（写入本身在读取之后）。
                if expr_reads(value, name) == 1 && expr_pure(value) {
                    return expr_replace_read(value, name, rhs);
                }
                if expr_target_reads(target, name) == 1 && target_pure(target) {
                    return expr_replace_target(target, name, rhs);
                }
                return false;
            }
            expr_pure(e) && expr_replace_read(e, name, rhs)
        }
        Statement::Return(Some(e)) => {
            expr_reads(e, name) == 1 && expr_pure(e) && expr_replace_read(e, name, rhs)
        }
        Statement::Variable(v) => match &mut v.initializer {
            Some(e) => expr_reads(e, name) == 1 && expr_pure(e) && expr_replace_read(e, name, rhs),
            None => false,
        },
        Statement::If(if_stmt) => {
            let condition = &mut if_stmt.condition;
            expr_reads(condition, name) == 1
                && expr_pure(condition)
                && expr_replace_read(condition, name, rhs)
        }
        Statement::Empty => false,
        _ => false,
    }
}

fn target_pure(target: &Expression) -> bool {
    match target {
        Expression::Variable(_) => true,
        other => expr_pure(other),
    }
}

fn def_of(stmt: &Statement) -> Option<(String, Expression)> {
    match stmt {
        Statement::Expression(Expression::Assign(target, value)) => match target.as_ref() {
            Expression::Variable(name) => Some((name.clone(), (**value).clone())),
            _ => None,
        },
        Statement::Variable(v) => v
            .initializer
            .as_ref()
            .map(|init| (v.name.clone(), init.clone())),
        _ => None,
    }
}

fn forward_nested(stmt: &mut Statement, info: &FunctionInfo) {
    match stmt {
        Statement::If(i) => {
            forward_stmt_body(&mut i.then_branch, info);
            if let Some(e) = &mut i.else_branch {
                forward_stmt_body(e, info);
            }
        }
        Statement::While(w) => forward_stmt_body(&mut w.body, info),
        Statement::DoWhile(w) => forward_stmt_body(&mut w.body, info),
        Statement::For(f) => {
            if let Some(init) = &mut f.initializer {
                forward_nested(init, info);
            }
            forward_stmt_body(&mut f.body, info);
        }
        Statement::Switch(s) => {
            for case in &mut s.cases {
                forward_stmt_body(&mut case.body, info);
            }
            if let Some(default) = &mut s.default {
                forward_stmt_body(default, info);
            }
        }
        Statement::Match(m) => {
            for case in &mut m.cases {
                forward_block(&mut case.body, info);
            }
        }
        Statement::Try(t) => {
            forward_block(&mut t.body, info);
            for catch in &mut t.catch_clauses {
                forward_block(&mut catch.body, info);
            }
            if let Some(finally) = &mut t.finally_block {
                forward_block(finally, info);
            }
        }
        Statement::Compound(b) => forward_block(b, info),
        _ => {}
    }
}

fn forward_stmt_body(stmt: &mut Box<Statement>, info: &FunctionInfo) {
    if let Statement::Compound(b) = stmt.as_mut() {
        forward_block(b, info);
    } else {
        forward_nested(stmt, info);
    }
}

fn expr_reads(e: &Expression, name: &str) -> usize {
    match e {
        Expression::Variable(n) => usize::from(n == name),
        Expression::Literal(_) => 0,
        Expression::Unary(_, inner) => expr_reads(inner, name),
        Expression::Binary(_, l, r) => expr_reads(l, name) + expr_reads(r, name),
        Expression::Ternary(c, t, f) => {
            expr_reads(c, name) + expr_reads(t, name) + expr_reads(f, name)
        }
        Expression::Assign(target, value) => {
            expr_target_reads(target, name) + expr_reads(value, name)
        }
        Expression::AssignOp(_, target, value) => {
            expr_target_reads(target, name) + expr_reads(value, name)
        }
        Expression::Call(f, args) => {
            expr_reads(f, name) + args.iter().map(|a| expr_reads(a, name)).sum::<usize>()
        }
        Expression::Index(a, i) => expr_reads(a, name) + expr_reads(i, name),
        Expression::Member(o, _) | Expression::PointerMember(o, _) => expr_reads(o, name),
        Expression::AddressOf(inner) => expr_reads(inner, name),
        Expression::Dereference(inner) => expr_reads(inner, name),
        Expression::Cast(_, inner) => expr_reads(inner, name),
        Expression::SizeOf(_) | Expression::AlignOf(_) => 0,
        Expression::SizeOfExpr(inner) => expr_reads(inner, name),
        Expression::Comma(items) => items.iter().map(|e| expr_reads(e, name)).sum(),
        Expression::Parenthesized(inner) => expr_reads(inner, name),
        Expression::InitializerList(inits) | Expression::CompoundLiteral(_, inits) => {
            inits.iter().map(|init| init_reads(init, name)).sum()
        }
    }
}

fn expr_target_reads(target: &Expression, name: &str) -> usize {
    match target {
        Expression::Variable(_) => 0,
        other => expr_reads(other, name),
    }
}

fn init_reads(init: &Initializer, name: &str) -> usize {
    match init {
        Initializer::Expression(e) => expr_reads(e, name),
        Initializer::List(items) => items.iter().map(|i| init_reads(i, name)).sum(),
        Initializer::Named(_, inner) => init_reads(inner, name),
        Initializer::Indexed(idx, inner) => expr_reads(idx, name) + init_reads(inner, name),
    }
}

/// 替换表达式树中对该名字的读取（调用方保证恰好一处）。
fn expr_replace_read(e: &mut Expression, name: &str, rhs: &Expression) -> bool {
    match e {
        Expression::Variable(n) => {
            if n == name {
                *e = rhs.clone();
                true
            } else {
                false
            }
        }
        Expression::Literal(_) => false,
        Expression::Unary(_, inner) => expr_replace_read(inner, name, rhs),
        Expression::Binary(_, l, r) => {
            expr_replace_read(l, name, rhs) || expr_replace_read(r, name, rhs)
        }
        Expression::Ternary(c, t, f) => {
            expr_replace_read(c, name, rhs)
                || expr_replace_read(t, name, rhs)
                || expr_replace_read(f, name, rhs)
        }
        Expression::Assign(target, value) => {
            expr_replace_target(target, name, rhs) || expr_replace_read(value, name, rhs)
        }
        Expression::AssignOp(_, target, value) => {
            expr_replace_target(target, name, rhs) || expr_replace_read(value, name, rhs)
        }
        Expression::Call(f, args) => {
            expr_replace_read(f, name, rhs)
                || args.iter_mut().any(|a| expr_replace_read(a, name, rhs))
        }
        Expression::Index(a, i) => {
            expr_replace_read(a, name, rhs) || expr_replace_read(i, name, rhs)
        }
        Expression::Member(o, _) | Expression::PointerMember(o, _) => {
            expr_replace_read(o, name, rhs)
        }
        Expression::AddressOf(inner) | Expression::Dereference(inner) => {
            expr_replace_read(inner, name, rhs)
        }
        Expression::Cast(_, inner) => expr_replace_read(inner, name, rhs),
        Expression::SizeOf(_) | Expression::AlignOf(_) => false,
        Expression::SizeOfExpr(inner) => expr_replace_read(inner, name, rhs),
        Expression::Comma(items) => items.iter_mut().any(|e| expr_replace_read(e, name, rhs)),
        Expression::Parenthesized(inner) => expr_replace_read(inner, name, rhs),
        Expression::InitializerList(inits) | Expression::CompoundLiteral(_, inits) => inits
            .iter_mut()
            .any(|init| init_replace_read(init, name, rhs)),
    }
}

fn expr_replace_target(target: &mut Expression, name: &str, rhs: &Expression) -> bool {
    match target {
        Expression::Variable(_) => false,
        other => expr_replace_read(other, name, rhs),
    }
}

fn init_replace_read(init: &mut Initializer, name: &str, rhs: &Expression) -> bool {
    match init {
        Initializer::Expression(e) => expr_replace_read(e, name, rhs),
        Initializer::List(items) => items.iter_mut().any(|i| init_replace_read(i, name, rhs)),
        Initializer::Named(_, inner) => init_replace_read(inner, name, rhs),
        Initializer::Indexed(idx, inner) => {
            expr_replace_read(idx, name, rhs) || init_replace_read(inner, name, rhs)
        }
    }
}

/// 无副作用的表达式：不含调用、赋值、自增/自减。
fn expr_pure(e: &Expression) -> bool {
    match e {
        Expression::Literal(_) | Expression::Variable(_) => true,
        Expression::Unary(op, inner) => {
            !matches!(
                op,
                UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement
            ) && expr_pure(inner)
        }
        Expression::Binary(_, l, r) => expr_pure(l) && expr_pure(r),
        Expression::Ternary(c, t, f) => expr_pure(c) && expr_pure(t) && expr_pure(f),
        Expression::Assign(_, _) | Expression::AssignOp(_, _, _) => false,
        Expression::Call(func, args) => {
            let is_pure_read = matches!(
                func.as_ref(),
                Expression::Variable(name) if is_pure_runtime_read(name)
            );
            is_pure_read && args.iter().all(expr_pure)
        }
        Expression::Index(a, i) => expr_pure(a) && expr_pure(i),
        Expression::Member(o, _) | Expression::PointerMember(o, _) => expr_pure(o),
        Expression::AddressOf(inner) => expr_pure(inner),
        Expression::Dereference(inner) => expr_pure(inner),
        Expression::Cast(_, inner) => expr_pure(inner),
        Expression::SizeOf(_) | Expression::AlignOf(_) | Expression::SizeOfExpr(_) => true,
        Expression::Comma(items) => items.iter().all(expr_pure),
        Expression::Parenthesized(inner) => expr_pure(inner),
        Expression::InitializerList(inits) | Expression::CompoundLiteral(_, inits) => {
            inits.iter().all(|init| init_pure(init))
        }
    }
}

fn init_pure(init: &Initializer) -> bool {
    match init {
        Initializer::Expression(e) => expr_pure(e),
        Initializer::List(items) => items.iter().all(init_pure),
        Initializer::Named(_, inner) => init_pure(inner),
        Initializer::Indexed(idx, inner) => expr_pure(idx) && init_pure(inner),
    }
}

/// 运行时只读助手：只读取已分配对象/内存并返回标量或内部指针，不修改
/// 任何可观察状态，因此可安全前送与重排。
fn is_pure_runtime_read(name: &str) -> bool {
    matches!(
        name,
        "x_list_get_int"
            | "x_list_get_double"
            | "x_list_get_str"
            | "x_list_get_ptr"
            | "x_str_char_at"
            | "strlen"
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{BinaryOp, Block, Function, Literal, Type, Variable};

    fn var(n: &str) -> Expression {
        Expression::Variable(n.to_string())
    }

    fn int(n: i64) -> Expression {
        Expression::Literal(Literal::Integer(n))
    }

    fn add(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::Add, Box::new(a), Box::new(b))
    }

    fn mul(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::Multiply, Box::new(a), Box::new(b))
    }

    fn assign(name: &str, value: Expression) -> Statement {
        Statement::Expression(Expression::Assign(Box::new(var(name)), Box::new(value)))
    }

    fn decl(name: &str) -> Statement {
        Statement::Variable(Variable {
            name: name.to_string(),
            type_: Type::Int,
            initializer: None,
            is_static: false,
            is_extern: false,
        })
    }

    fn run(body: Vec<Statement>) -> Block {
        let mut program = Program {
            declarations: vec![Declaration::Function(Function {
                name: "f".to_string(),
                type_params: vec![],
                parameters: vec![],
                return_type: Type::Int,
                body: Block { statements: body },
                is_static: false,
                is_inline: false,
            })],
        };
        forward_single_use_temporaries(&mut program);
        match program.declarations.pop() {
            Some(Declaration::Function(f)) => f.body,
            _ => unreachable!(),
        }
    }

    fn has_assign_to(block: &Block, name: &str) -> bool {
        block.statements.iter().any(|s| match s {
            Statement::Expression(Expression::Assign(t, _)) => {
                matches!(t.as_ref(), Expression::Variable(n) if n == name)
            }
            Statement::Variable(v) => v.name == name && v.initializer.is_some(),
            _ => false,
        })
    }

    #[test]
    fn forwards_single_use_chain() {
        let block = run(vec![
            decl("t0"),
            decl("t1"),
            decl("t2"),
            assign("t0", add(int(1), int(2))),
            assign("t1", mul(var("t0"), int(3))),
            assign("t2", add(var("t1"), int(4))),
            Statement::Return(Some(var("t2"))),
        ]);
        assert!(!has_assign_to(&block, "t0"), "{block:?}");
        assert!(!has_assign_to(&block, "t1"), "{block:?}");
        let expected = add(mul(add(int(1), int(2)), int(3)), int(4));
        assert!(
            matches!(block.statements.last(), Some(Statement::Return(Some(e))) if *e == expected),
            "{block:?}"
        );
    }

    #[test]
    fn keeps_temporary_read_twice() {
        let body = vec![
            decl("t0"),
            assign("t0", add(int(1), int(2))),
            assign("x", add(var("t0"), var("t0"))),
            Statement::Return(None),
        ];
        let block = run(body);
        assert!(has_assign_to(&block, "t0"), "{block:?}");
    }

    #[test]
    fn keeps_temporary_used_by_call() {
        let body = vec![
            decl("t0"),
            assign("t0", add(int(1), int(2))),
            Statement::Expression(Expression::Call(Box::new(var("g")), vec![var("t0")])),
            Statement::Return(None),
        ];
        let block = run(body);
        assert!(has_assign_to(&block, "t0"), "{block:?}");
    }

    #[test]
    fn keeps_temporary_whose_address_escapes() {
        let body = vec![
            decl("t0"),
            assign("t0", add(int(1), int(2))),
            Statement::Expression(Expression::Call(
                Box::new(var("g")),
                vec![Expression::AddressOf(Box::new(var("t0")))],
            )),
            Statement::Return(None),
        ];
        let block = run(body);
        assert!(has_assign_to(&block, "t0"), "{block:?}");
    }

    #[test]
    fn keeps_call_defined_temporary() {
        let body = vec![
            decl("t0"),
            assign("t0", Expression::Call(Box::new(var("compute")), vec![])),
            assign("x", add(var("t0"), int(1))),
            Statement::Return(None),
        ];
        let block = run(body);
        assert!(has_assign_to(&block, "t0"), "{block:?}");
    }

    #[test]
    fn does_not_reorder_across_impure_statement() {
        // 下一条语句带调用：不代入，避免把纯表达式求值挪到调用之后。
        let body = vec![
            decl("t0"),
            assign("t0", add(var("i"), int(1))),
            Statement::Expression(Expression::Call(Box::new(var("g")), vec![var("t0")])),
            Statement::Return(None),
        ];
        let block = run(body);
        assert!(has_assign_to(&block, "t0"), "{block:?}");
    }

    #[test]
    fn forwards_into_return() {
        let body = vec![
            decl("t0"),
            assign("t0", add(int(5), int(6))),
            Statement::Return(Some(var("t0"))),
        ];
        let block = run(body);
        assert!(!has_assign_to(&block, "t0"), "{block:?}");
        assert!(
            matches!(
                block.statements.last(),
                Some(Statement::Return(Some(Expression::Binary(
                    BinaryOp::Add,
                    _,
                    _
                ))))
            ),
            "{block:?}"
        );
    }

    #[test]
    fn forwards_into_assignment_rhs() {
        let body = vec![
            decl("t0"),
            decl("s"),
            assign("t0", add(var("i"), int(1))),
            assign("s", mul(var("t0"), int(2))),
            Statement::Return(None),
        ];
        let block = run(body);
        assert!(!has_assign_to(&block, "t0"), "{block:?}");
        let expected = mul(add(var("i"), int(1)), int(2));
        assert!(
            block.statements.iter().any(|s| matches!(
                s,
                Statement::Expression(Expression::Assign(t, v))
                    if matches!(t.as_ref(), Expression::Variable(n) if n == "s") && **v == expected
            )),
            "{block:?}"
        );
    }

    #[test]
    fn forwards_into_if_condition() {
        let cond = Expression::Binary(BinaryOp::LessThan, Box::new(var("i")), Box::new(int(5)));
        let body = vec![
            decl("t0"),
            assign("t0", cond.clone()),
            Statement::If(crate::IfStatement {
                condition: Expression::Unary(UnaryOp::Not, Box::new(var("t0"))),
                then_branch: Box::new(Statement::Break),
                else_branch: None,
            }),
            Statement::Return(None),
        ];
        let block = run(body);
        assert!(!has_assign_to(&block, "t0"), "{block:?}");
        assert!(
            block.statements.iter().any(|s| matches!(
                s,
                Statement::If(i) if matches!(
                    &i.condition,
                    Expression::Unary(UnaryOp::Not, inner) if **inner == cond
                )
            )),
            "{block:?}"
        );
    }

    #[test]
    fn forwards_pure_list_read() {
        let read = Expression::Call(Box::new(var("x_list_get_double")), vec![var("u"), var("j")]);
        let body = vec![
            decl("t0"),
            assign("t0", read.clone()),
            assign("x", mul(var("t0"), int(2))),
            Statement::Return(None),
        ];
        let block = run(body);
        assert!(!has_assign_to(&block, "t0"), "{block:?}");
        let expected = mul(read, int(2));
        assert!(
            block.statements.iter().any(|s| matches!(
                s,
                Statement::Expression(Expression::Assign(t, v))
                    if matches!(t.as_ref(), Expression::Variable(n) if n == "x") && **v == expected
            )),
            "{block:?}"
        );
    }
}
