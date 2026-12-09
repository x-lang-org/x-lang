//! 块内公共子表达式消除（block-local CSE）。
//!
//! 低层 IR 里的下标算术常常在同一个基本块内重复出现：`xs[i * 3]`、
//! `xs[i * 3 + 1]`、`xs[i * 3 + 2]` 会各自重新计算 `i * 3`。本 pass 在
//! 单个语句序列（块）内找出重复出现的纯标量子表达式，把它们提到一个
//! 新局部量里，后续出现处直接读该局部量：
//!
//! ```text
//! t126 = xs[i * 3] + v[i * 3] * k      __cse0 = i * 3
//! xs[i * 3] = t126                 →   t126 = xs[__cse0] + v[__cse0] * k
//!                                      xs[__cse0] = t126
//! ```
//!
//! 只依赖 IR 形状，不做任何针对具体程序/函数名的特判。安全条件：
//!
//! * 子表达式只由字面量、局部变量、类型转换、算术/比较/位运算，以及**纯读
//!   运行时列表原语**（`x_list_get_*`，见 [`is_pure_list_read`]）组成；不含
//!   其它调用、内存访问（`.`/`[]`/`*`）、赋值。整数除法/取模不参与（可能因
//!   除零而陷阱，提前求值会改变可观察行为）。
//! * 子表达式中的每个变量都是本函数的局部量/参数、从未取地址，且在块内
//!   首次到末次出现之间没有被写入（含嵌套语句内的写入）。
//! * 列表读取候选还要求首次到末次出现之间的语句不破坏内存：不含其它调用、
//!   不通过对字段/下标/指针的赋值改写内存（见 [`stmt_may_clobber_memory`]）。
//! * 只扫描顺序执行的简单语句（表达式语句/返回/带初值的声明）；条件、
//!   循环等控制语句内部由递归的块级处理负责。元素纯且不会陷阱，因此把
//!   它提前到所在语句之前求值不改变结果。
//! * 只有“省下来的运算量”（代价 × (出现次数 − 1)）达到阈值才提升，避免
//!   为一条加法凭空增加栈槽读写。

use std::collections::{HashMap, HashSet};

use crate::{
    BinaryOp, Block, Declaration, Expression, Function, Literal, Program, Statement, Type, UnaryOp,
};

/// 对程序中的每个函数做块内公共子表达式消除。
pub fn eliminate_common_subexpressions(program: &mut Program) {
    for decl in &mut program.declarations {
        if let Declaration::Function(func) = decl {
            eliminate_in_function(func);
        }
    }
}

fn eliminate_in_function(func: &mut Function) {
    let mut cx = Ctx::default();
    for p in &func.parameters {
        cx.insert_decl(&p.name, &p.type_);
    }
    for stmt in &func.body.statements {
        collect_decls(stmt, &mut cx);
        collect_address_taken(stmt, &mut cx.address_taken);
    }
    cse_block(&mut func.body, &mut cx);
    for (name, ty) in cx.new_decls {
        func.body.statements.insert(
            0,
            Statement::Variable(crate::Variable {
                name,
                type_: ty,
                initializer: None,
                is_static: false,
                is_extern: false,
            }),
        );
    }
}

#[derive(Default)]
struct Ctx {
    /// 局部量/参数的声明类型。同名但类型不一致的变量被移除（保守）。
    types: HashMap<String, Type>,
    poisoned: HashSet<String>,
    address_taken: HashSet<String>,
    used_names: HashSet<String>,
    new_decls: Vec<(String, Type)>,
    counter: usize,
}

impl Ctx {
    fn insert_decl(&mut self, name: &str, ty: &Type) {
        if self.used_names.contains(name) {
            if self.types.get(name).is_some_and(|prev| prev != ty) {
                self.poisoned.insert(name.to_string());
            }
        } else {
            self.used_names.insert(name.to_string());
        }
        self.types.insert(name.to_string(), ty.clone());
    }

    fn fresh_name(&mut self) -> String {
        loop {
            let name = format!("__cse{}", self.counter);
            self.counter += 1;
            if self.used_names.insert(name.clone()) {
                return name;
            }
        }
    }

    fn var_is_stable(&self, name: &str) -> bool {
        !self.poisoned.contains(name)
            && self.types.contains_key(name)
            && !self.address_taken.contains(name)
    }
}

// ============================================================================
// 声明与取地址收集
// ============================================================================

fn collect_decls(stmt: &Statement, out: &mut Ctx) {
    match stmt {
        Statement::Variable(v) => out.insert_decl(&v.name, &v.type_),
        Statement::Compound(b) => {
            for s in &b.statements {
                collect_decls(s, out);
            }
        }
        Statement::If(i) => {
            collect_decls(&i.then_branch, out);
            if let Some(e) = &i.else_branch {
                collect_decls(e, out);
            }
        }
        Statement::While(w) => collect_decls(&w.body, out),
        Statement::DoWhile(d) => collect_decls(&d.body, out),
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                collect_decls(init, out);
            }
            collect_decls(&f.body, out);
        }
        Statement::Switch(s) => {
            for c in &s.cases {
                collect_decls(&c.body, out);
            }
            if let Some(d) = &s.default {
                collect_decls(d, out);
            }
        }
        Statement::Match(m) => {
            for c in &m.cases {
                for s in &c.body.statements {
                    collect_decls(s, out);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                collect_decls(s, out);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    collect_decls(s, out);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    collect_decls(s, out);
                }
            }
        }
        _ => {}
    }
}

fn collect_address_taken(stmt: &Statement, out: &mut HashSet<String>) {
    fn expr(e: &Expression, out: &mut HashSet<String>) {
        match e {
            Expression::AddressOf(inner) => {
                if let Expression::Variable(n) = strip_parens(inner) {
                    out.insert(n.clone());
                }
                expr(inner, out);
            }
            Expression::Unary(op, a) => {
                if matches!(op, UnaryOp::Reference | UnaryOp::MutableReference) {
                    if let Expression::Variable(n) = strip_parens(a) {
                        out.insert(n.clone());
                    }
                }
                expr(a, out);
            }
            Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _)
            | Expression::SizeOfExpr(a) => expr(a, out),
            Expression::Binary(_, a, b)
            | Expression::Index(a, b)
            | Expression::Assign(a, b)
            | Expression::AssignOp(_, a, b) => {
                expr(a, out);
                expr(b, out);
            }
            Expression::Ternary(a, b, c) => {
                expr(a, out);
                expr(b, out);
                expr(c, out);
            }
            Expression::Call(callee, args) => {
                expr(callee, out);
                for a in args {
                    expr(a, out);
                }
            }
            Expression::Comma(items) => {
                for i in items {
                    expr(i, out);
                }
            }
            _ => {}
        }
    }
    match stmt {
        Statement::Expression(e) => expr(e, out),
        Statement::Return(Some(e)) => expr(e, out),
        Statement::Variable(v) => {
            if let Some(i) = &v.initializer {
                expr(i, out);
            }
        }
        Statement::Compound(b) => {
            for s in &b.statements {
                collect_address_taken(s, out);
            }
        }
        Statement::If(i) => {
            expr(&i.condition, out);
            collect_address_taken(&i.then_branch, out);
            if let Some(e) = &i.else_branch {
                collect_address_taken(e, out);
            }
        }
        Statement::While(w) => {
            expr(&w.condition, out);
            collect_address_taken(&w.body, out);
        }
        Statement::DoWhile(d) => {
            collect_address_taken(&d.body, out);
            expr(&d.condition, out);
        }
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                collect_address_taken(init, out);
            }
            if let Some(cond) = &f.condition {
                expr(cond, out);
            }
            if let Some(inc) = &f.increment {
                expr(inc, out);
            }
            collect_address_taken(&f.body, out);
        }
        Statement::Switch(s) => {
            expr(&s.expression, out);
            for c in &s.cases {
                expr(&c.value, out);
                collect_address_taken(&c.body, out);
            }
            if let Some(d) = &s.default {
                collect_address_taken(d, out);
            }
        }
        Statement::Match(m) => {
            expr(&m.scrutinee, out);
            for c in &m.cases {
                if let Some(g) = &c.guard {
                    expr(g, out);
                }
                for s in &c.body.statements {
                    collect_address_taken(s, out);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                collect_address_taken(s, out);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    collect_address_taken(s, out);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    collect_address_taken(s, out);
                }
            }
        }
        _ => {}
    }
}

// ============================================================================
// 纯标量表达式：键、代价、变量集合
// ============================================================================

fn strip_parens(e: &Expression) -> &Expression {
    match e {
        Expression::Parenthesized(inner) => strip_parens(inner),
        other => other,
    }
}

fn is_trap_free_op(op: BinaryOp) -> bool {
    // 整数除零会陷阱；提前求值改变可观察行为，故不参与 CSE。
    !matches!(op, BinaryOp::Divide | BinaryOp::Modulo)
}

/// 纯读运行时列表原语：只读取列表内存、无副作用（与 `forward.rs` 的
/// `is_pure_runtime_read` 列表访问子集一致）。同一个列表槽的两次读取在
/// 其间没有写入时可合并成一次。
fn is_pure_list_read(name: &str) -> bool {
    matches!(
        name,
        "x_list_get_int"
            | "x_list_get_int_unchecked"
            | "x_list_get_double"
            | "x_list_get_double_unchecked"
            | "x_list_get_str"
            | "x_list_get_ptr"
    )
}

/// 纯读列表原语结果的类型（与运行时 extern 声明一致）。
fn pure_list_read_type(name: &str) -> Type {
    match name {
        "x_list_get_double" | "x_list_get_double_unchecked" => Type::Double,
        "x_list_get_str" => Type::Pointer(Box::new(Type::Char)),
        _ => Type::LongLong,
    }
}

fn literal_key(lit: &Literal) -> Option<String> {
    Some(match lit {
        Literal::Integer(n) => format!("i{n}"),
        Literal::UnsignedInteger(n) => format!("ui{n}"),
        Literal::Long(n) => format!("l{n}"),
        Literal::UnsignedLong(n) => format!("ul{n}"),
        Literal::LongLong(n) => format!("ll{n}"),
        Literal::UnsignedLongLong(n) => format!("ull{n}"),
        Literal::Float(v) => format!("f{:08x}", (*v as f32).to_bits()),
        Literal::Double(v) => format!("d{:016x}", v.to_bits()),
        Literal::Char(c) => format!("ch{}", *c as u32),
        Literal::Bool(b) => format!("bool{}", u8::from(*b)),
        Literal::String(_) | Literal::NullPointer => return None,
    })
}

/// 纯标量表达式的结构键；`None` 表示不可消除（含调用/内存访问/赋值等）。
fn canonical(e: &Expression) -> Option<String> {
    match strip_parens(e) {
        Expression::Literal(lit) => literal_key(lit),
        Expression::Variable(name) => Some(format!("v:{name}")),
        Expression::Cast(ty, inner) => Some(format!("c({})({})", ty, canonical(inner)?)),
        Expression::Unary(op, inner) => {
            if matches!(
                op,
                UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement
                    | UnaryOp::Reference
                    | UnaryOp::MutableReference
            ) {
                return None;
            }
            Some(format!("u{op:?}({})", canonical(inner)?))
        }
        Expression::Binary(op, l, r) => {
            if !is_trap_free_op(*op) {
                return None;
            }
            Some(format!("b{op:?}({},{})", canonical(l)?, canonical(r)?))
        }
        Expression::Call(callee, args) => {
            let Expression::Variable(f) = strip_parens(callee) else {
                return None;
            };
            if !is_pure_list_read(f) || args.len() != 2 {
                return None;
            }
            Some(format!(
                "r({})({},{})",
                f,
                canonical(&args[0])?,
                canonical(&args[1])?
            ))
        }
        _ => None,
    }
}

/// 表达式代价（叶 0，运算 1，乘法额外计 1）。`None` = 不可消除。
fn pure_cost(e: &Expression) -> Option<u32> {
    match strip_parens(e) {
        Expression::Literal(_) | Expression::Variable(_) => Some(0),
        Expression::Cast(_, inner) => Some(1 + pure_cost(inner)?),
        Expression::Unary(op, inner) => {
            if matches!(
                op,
                UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement
                    | UnaryOp::Reference
                    | UnaryOp::MutableReference
            ) {
                return None;
            }
            Some(1 + pure_cost(inner)?)
        }
        Expression::Binary(op, l, r) => {
            if !is_trap_free_op(*op) {
                return None;
            }
            let extra = u32::from(matches!(op, BinaryOp::Multiply));
            Some(1 + extra + pure_cost(l)? + pure_cost(r)?)
        }
        // 列表读取：tag/kind/边界检查 + 槽访问，按一次短小内存访问计。
        Expression::Call(callee, args) => {
            let Expression::Variable(f) = strip_parens(callee) else {
                return None;
            };
            if !is_pure_list_read(f) || args.len() != 2 {
                return None;
            }
            Some(2 + pure_cost(&args[0])? + pure_cost(&args[1])?)
        }
        _ => None,
    }
}

fn collect_vars(e: &Expression, out: &mut HashSet<String>) {
    match strip_parens(e) {
        Expression::Variable(n) => {
            out.insert(n.clone());
        }
        Expression::Literal(_) => {}
        Expression::Cast(_, inner) | Expression::Unary(_, inner) => collect_vars(inner, out),
        Expression::Binary(_, l, r) => {
            collect_vars(l, out);
            collect_vars(r, out);
        }
        Expression::Call(callee, args) => {
            // 纯读列表原语被当作候选整体；被调名是函数符号而非局部量，
            // 不计入稳定性检查。其它调用不会成为候选，其参数子式照常收集。
            if !matches!(strip_parens(callee), Expression::Variable(f) if is_pure_list_read(f)) {
                collect_vars(callee, out);
            }
            for a in args {
                collect_vars(a, out);
            }
        }
        _ => {}
    }
}

fn is_incdec(op: UnaryOp) -> bool {
    matches!(
        op,
        UnaryOp::PreIncrement
            | UnaryOp::PreDecrement
            | UnaryOp::PostIncrement
            | UnaryOp::PostDecrement
    )
}

fn is_integer_literal(lit: &Literal) -> bool {
    matches!(
        lit,
        Literal::Integer(_)
            | Literal::UnsignedInteger(_)
            | Literal::Long(_)
            | Literal::UnsignedLong(_)
            | Literal::LongLong(_)
            | Literal::UnsignedLongLong(_)
            | Literal::Char(_)
    )
}

/// 变量加减整数字面量属于“地址型”算术：使用点重算只需一条 ALU 指令，
/// 后端通常还能把它折进寻址位移（`[base + index*8 + disp]`）。提升成
/// 临时量反而多出一次栈写和每次使用的栈读，因此不作为 CSE 候选。
fn is_address_arithmetic(e: &Expression) -> bool {
    let Expression::Binary(op, l, r) = strip_parens(e) else {
        return false;
    };
    if !matches!(op, BinaryOp::Add | BinaryOp::Subtract) {
        return false;
    }
    let is_var = |x: &Expression| matches!(strip_parens(x), Expression::Variable(_));
    let is_int = |x: &Expression| matches!(strip_parens(x), Expression::Literal(lit) if is_integer_literal(lit));
    (is_var(l) && is_int(r)) || (matches!(op, BinaryOp::Add) && is_int(l) && is_var(r))
}

/// 表达式内是否含赋值/自增（这类语句不做 CSE：求值顺序敏感）。
fn expr_has_assignment(e: &Expression) -> bool {
    match e {
        Expression::Assign(..) | Expression::AssignOp(..) => true,
        Expression::Unary(op, a) => is_incdec(*op) || expr_has_assignment(a),
        Expression::Binary(_, a, b) | Expression::Index(a, b) => {
            expr_has_assignment(a) || expr_has_assignment(b)
        }
        Expression::Ternary(a, b, c) => {
            expr_has_assignment(a) || expr_has_assignment(b) || expr_has_assignment(c)
        }
        Expression::Call(callee, args) => {
            expr_has_assignment(callee) || args.iter().any(expr_has_assignment)
        }
        Expression::Member(a, _)
        | Expression::PointerMember(a, _)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::Dereference(a)
        | Expression::AddressOf(a)
        | Expression::SizeOfExpr(a) => expr_has_assignment(a),
        Expression::Comma(items) => items.iter().any(expr_has_assignment),
        _ => false,
    }
}

// ============================================================================
// 子节点遍历
// ============================================================================

fn for_each_child<'a>(e: &'a Expression, f: &mut dyn FnMut(&'a Expression)) {
    match e {
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::Dereference(a)
        | Expression::AddressOf(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _)
        | Expression::SizeOfExpr(a) => f(a),
        Expression::Binary(_, a, b)
        | Expression::Index(a, b)
        | Expression::Assign(a, b)
        | Expression::AssignOp(_, a, b) => {
            f(a);
            f(b);
        }
        Expression::Ternary(a, b, c) => {
            f(a);
            f(b);
            f(c);
        }
        Expression::Call(callee, args) => {
            f(callee);
            for a in args {
                f(a);
            }
        }
        Expression::Comma(items) => {
            for i in items {
                f(i);
            }
        }
        _ => {}
    }
}

fn for_each_child_mut(e: &mut Expression, f: &mut dyn FnMut(&mut Expression)) {
    match e {
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::Dereference(a)
        | Expression::AddressOf(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _)
        | Expression::SizeOfExpr(a) => f(a),
        Expression::Binary(_, a, b)
        | Expression::Index(a, b)
        | Expression::Assign(a, b)
        | Expression::AssignOp(_, a, b) => {
            f(a);
            f(b);
        }
        Expression::Ternary(a, b, c) => {
            f(a);
            f(b);
            f(c);
        }
        Expression::Call(callee, args) => {
            f(callee);
            for a in args {
                f(a);
            }
        }
        Expression::Comma(items) => {
            for i in items {
                f(i);
            }
        }
        _ => {}
    }
}

fn find_key<'a>(e: &'a Expression, key: &str) -> Option<&'a Expression> {
    if let Expression::Parenthesized(inner) = e {
        return find_key(inner, key);
    }
    if canonical(e).as_deref() == Some(key) {
        return Some(e);
    }
    let mut found = None;
    for_each_child(e, &mut |c| {
        if found.is_none() {
            found = find_key(c, key);
        }
    });
    found
}

/// 把块内所有匹配 `key` 的子表达式替换为 `name`。
fn replace_key(e: &mut Expression, key: &str, name: &str) {
    if let Expression::Parenthesized(inner) = e {
        replace_key(inner, key, name);
        return;
    }
    if canonical(e).as_deref() == Some(key) {
        *e = Expression::Variable(name.to_string());
        return;
    }
    for_each_child_mut(e, &mut |c| replace_key(c, key, name));
}

/// 收集表达式树中所有可消除且含变量的子表达式。
fn walk_candidates(e: &Expression, out: &mut Vec<(String, u32, HashSet<String>)>) {
    if let Expression::Parenthesized(inner) = e {
        walk_candidates(inner, out);
        return;
    }
    for_each_child(e, &mut |c| walk_candidates(c, out));
    if is_address_arithmetic(e) {
        return;
    }
    if let (Some(key), Some(cost)) = (canonical(e), pure_cost(e)) {
        if cost > 0 {
            let mut vars = HashSet::new();
            collect_vars(e, &mut vars);
            if !vars.is_empty() {
                out.push((key, cost, vars));
            }
        }
    }
}

// ============================================================================
// 语句扫描：只处理顺序执行的简单语句
// ============================================================================

fn scan_target(stmt: &Statement) -> Option<&Expression> {
    match stmt {
        Statement::Variable(v) => v.initializer.as_ref().filter(|e| !expr_has_assignment(e)),
        Statement::Return(Some(e)) => (!expr_has_assignment(e)).then_some(e),
        Statement::Expression(e) => match e {
            Expression::Assign(lhs, rhs) => {
                if matches!(strip_parens(lhs.as_ref()), Expression::Variable(_))
                    && !expr_has_assignment(rhs)
                {
                    Some(rhs)
                } else {
                    None
                }
            }
            other => (!expr_has_assignment(other)).then_some(other),
        },
        _ => None,
    }
}

fn scan_target_mut(stmt: &mut Statement) -> Option<&mut Expression> {
    match stmt {
        Statement::Variable(v) => match v.initializer.as_mut() {
            Some(e) if !expr_has_assignment(e) => Some(e),
            _ => None,
        },
        Statement::Return(Some(e)) => (!expr_has_assignment(e)).then_some(e),
        Statement::Expression(e) => match e {
            Expression::Assign(lhs, rhs) => {
                if matches!(strip_parens(lhs.as_ref()), Expression::Variable(_))
                    && !expr_has_assignment(rhs)
                {
                    Some(rhs)
                } else {
                    None
                }
            }
            other => (!expr_has_assignment(other)).then_some(other),
        },
        _ => None,
    }
}

// ============================================================================
// 语句写入集合
// ============================================================================

fn stmt_writes(stmt: &Statement, out: &mut HashSet<String>) {
    fn target(e: &Expression, out: &mut HashSet<String>) {
        match e {
            Expression::Variable(n) => {
                out.insert(n.clone());
            }
            Expression::Parenthesized(a) | Expression::Cast(_, a) => target(a, out),
            // 通过基址写入字段/下标/解引用：保守地把基址变量记为写入。
            Expression::Member(a, _)
            | Expression::PointerMember(a, _)
            | Expression::Dereference(a)
            | Expression::Index(a, _) => target(a, out),
            _ => {}
        }
    }
    fn expr(e: &Expression, out: &mut HashSet<String>) {
        match e {
            Expression::Assign(lhs, rhs) | Expression::AssignOp(_, lhs, rhs) => {
                target(lhs, out);
                expr(rhs, out);
            }
            Expression::Unary(op, a) => {
                if is_incdec(*op) {
                    target(a, out);
                }
                expr(a, out);
            }
            _ => for_each_child(e, &mut |c| expr(c, out)),
        }
    }
    match stmt {
        Statement::Expression(e) => expr(e, out),
        Statement::Return(Some(e)) => expr(e, out),
        Statement::Variable(v) => {
            out.insert(v.name.clone());
            if let Some(i) = &v.initializer {
                expr(i, out);
            }
        }
        Statement::If(i) => {
            expr(&i.condition, out);
            stmt_writes(&i.then_branch, out);
            if let Some(e) = &i.else_branch {
                stmt_writes(e, out);
            }
        }
        Statement::While(w) => {
            expr(&w.condition, out);
            stmt_writes(&w.body, out);
        }
        Statement::DoWhile(d) => {
            stmt_writes(&d.body, out);
            expr(&d.condition, out);
        }
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                stmt_writes(init, out);
            }
            if let Some(cond) = &f.condition {
                expr(cond, out);
            }
            if let Some(inc) = &f.increment {
                expr(inc, out);
            }
            stmt_writes(&f.body, out);
        }
        Statement::Switch(s) => {
            expr(&s.expression, out);
            for c in &s.cases {
                expr(&c.value, out);
                stmt_writes(&c.body, out);
            }
            if let Some(d) = &s.default {
                stmt_writes(d, out);
            }
        }
        Statement::Match(m) => {
            expr(&m.scrutinee, out);
            for c in &m.cases {
                for s in &c.body.statements {
                    stmt_writes(s, out);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                stmt_writes(s, out);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    stmt_writes(s, out);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    stmt_writes(s, out);
                }
            }
        }
        Statement::Compound(b) => {
            for s in &b.statements {
                stmt_writes(s, out);
            }
        }
        _ => {}
    }
}

/// 语句是否可能破坏一个纯读列表原语看到的内存：其它调用（可能改写列表）、
/// 通过字段/下标/指针的赋值或自增；控制语句保守视为可能破坏。纯读原语
/// 本身与普通标量赋值不影响。
fn stmt_may_clobber_memory(stmt: &Statement) -> bool {
    fn expr(e: &Expression) -> bool {
        match e {
            Expression::Call(callee, args) => {
                if let Expression::Variable(f) = strip_parens(callee) {
                    if is_pure_list_read(f) {
                        return args.iter().any(expr);
                    }
                }
                true
            }
            Expression::Assign(lhs, rhs) | Expression::AssignOp(_, lhs, rhs) => {
                if matches!(strip_parens(lhs), Expression::Variable(_)) {
                    expr(lhs) || expr(rhs)
                } else {
                    true
                }
            }
            Expression::Unary(op, a) => {
                if is_incdec(*op) && !matches!(strip_parens(a), Expression::Variable(_)) {
                    true
                } else {
                    expr(a)
                }
            }
            _ => {
                let mut hit = false;
                for_each_child(e, &mut |c| hit |= expr(c));
                hit
            }
        }
    }
    match stmt {
        Statement::Expression(e) | Statement::Return(Some(e)) => expr(e),
        Statement::Variable(v) => v.initializer.as_ref().is_some_and(expr),
        Statement::Return(None) | Statement::Break | Statement::Continue | Statement::Empty => false,
        _ => true,
    }
}

// ============================================================================
// 类型推断
// ============================================================================
fn peel(ty: &Type) -> &Type {
    match ty {
        Type::Qualified(_, inner) => peel(inner),
        other => other,
    }
}

fn literal_type(lit: &Literal) -> Option<Type> {
    Some(match lit {
        Literal::Integer(_) => Type::Long,
        Literal::UnsignedInteger(_) => Type::Ulong,
        Literal::Long(_) => Type::Long,
        Literal::UnsignedLong(_) => Type::Ulong,
        Literal::LongLong(_) => Type::LongLong,
        Literal::UnsignedLongLong(_) => Type::UlongLong,
        Literal::Float(_) => Type::Float,
        Literal::Double(_) => Type::Double,
        Literal::Char(_) => Type::Char,
        Literal::Bool(_) => Type::Bool,
        Literal::String(_) | Literal::NullPointer => return None,
    })
}

fn arith_result(a: &Type, b: &Type) -> Type {
    let is_float = |t: &Type| matches!(peel(t), Type::Float | Type::Double | Type::LongDouble);
    if is_float(a) || is_float(b) {
        if matches!(peel(a), Type::LongDouble) || matches!(peel(b), Type::LongDouble) {
            return Type::LongDouble;
        }
        if matches!(peel(a), Type::Double) || matches!(peel(b), Type::Double) {
            return Type::Double;
        }
        return Type::Float;
    }
    let is_wide = |t: &Type| {
        matches!(
            peel(t),
            Type::Long
                | Type::Ulong
                | Type::LongLong
                | Type::UlongLong
                | Type::Size
                | Type::Ptrdiff
                | Type::Intptr
                | Type::Uintptr
                | Type::Pointer(_)
        )
    };
    if is_wide(a) || is_wide(b) {
        let is_unsigned = |t: &Type| {
            matches!(
                peel(t),
                Type::Ulong | Type::UlongLong | Type::Size | Type::Uintptr
            )
        };
        if is_unsigned(a) || is_unsigned(b) {
            Type::Ulong
        } else {
            Type::Long
        }
    } else {
        Type::Int
    }
}

fn infer_type(e: &Expression, types: &HashMap<String, Type>) -> Option<Type> {
    match strip_parens(e) {
        Expression::Literal(lit) => literal_type(lit),
        Expression::Variable(n) => types.get(n).cloned(),
        Expression::Cast(ty, _) => Some(ty.clone()),
        Expression::Unary(_, a) => infer_type(a, types),
        Expression::Binary(op, l, r) => match op {
            BinaryOp::LessThan
            | BinaryOp::LessThanEqual
            | BinaryOp::GreaterThan
            | BinaryOp::GreaterThanEqual
            | BinaryOp::Equal
            | BinaryOp::NotEqual
            | BinaryOp::LogicalAnd
            | BinaryOp::LogicalOr => Some(Type::Bool),
            _ => Some(arith_result(&infer_type(l, types)?, &infer_type(r, types)?)),
        },
        Expression::Call(callee, args) => {
            let Expression::Variable(f) = strip_parens(callee) else {
                return None;
            };
            if is_pure_list_read(f) && args.len() == 2 {
                Some(pure_list_read_type(f))
            } else {
                None
            }
        }
        _ => None,
    }
}

// ============================================================================
// 块级 CSE
// ============================================================================

fn cse_block(block: &mut Block, cx: &mut Ctx) {
    for _ in 0..128 {
        if !cse_once(block, cx) {
            break;
        }
    }
    for stmt in &mut block.statements {
        recurse_nested(stmt, cx);
    }
}

fn recurse_nested(stmt: &mut Statement, cx: &mut Ctx) {
    match stmt {
        Statement::Compound(b) => cse_block(b, cx),
        Statement::If(i) => {
            recurse_nested(&mut i.then_branch, cx);
            if let Some(e) = &mut i.else_branch {
                recurse_nested(e, cx);
            }
        }
        Statement::While(w) => recurse_nested(&mut w.body, cx),
        Statement::DoWhile(d) => recurse_nested(&mut d.body, cx),
        Statement::For(f) => recurse_nested(&mut f.body, cx),
        Statement::Switch(s) => {
            for c in &mut s.cases {
                recurse_nested(&mut c.body, cx);
            }
            if let Some(d) = &mut s.default {
                recurse_nested(d, cx);
            }
        }
        Statement::Match(m) => {
            for c in &mut m.cases {
                cse_block(&mut c.body, cx);
            }
        }
        Statement::Try(t) => {
            cse_block(&mut t.body, cx);
            for c in &mut t.catch_clauses {
                cse_block(&mut c.body, cx);
            }
            if let Some(f) = &mut t.finally_block {
                cse_block(f, cx);
            }
        }
        _ => {}
    }
}

struct Occ {
    cost: u32,
    idx: usize,
    vars: HashSet<String>,
}

fn cse_once(block: &mut Block, cx: &mut Ctx) -> bool {
    let mut writes: Vec<HashSet<String>> = Vec::with_capacity(block.statements.len());
    for s in &block.statements {
        let mut w = HashSet::new();
        stmt_writes(s, &mut w);
        writes.push(w);
    }

    let mut occ: HashMap<String, Vec<Occ>> = HashMap::new();
    for (idx, stmt) in block.statements.iter().enumerate() {
        let Some(e) = scan_target(stmt) else { continue };
        let mut found = Vec::new();
        walk_candidates(e, &mut found);
        for (key, cost, vars) in found {
            if !vars.iter().all(|v| cx.var_is_stable(v)) {
                continue;
            }
            occ.entry(key).or_default().push(Occ { cost, idx, vars });
        }
    }

    // 选出“代价 × (次数 − 1)”最大且不低于阈值的候选。
    let mut viable: Vec<(u32, String, usize, Type)> = Vec::new();
    for (key, occs) in &occ {
        if occs.len() < 2 {
            continue;
        }
        let cost = occs.iter().map(|o| o.cost).max().unwrap_or(0);
        if cost == 0 {
            continue;
        }
        let first = occs.iter().map(|o| o.idx).min().unwrap();
        let last = occs.iter().map(|o| o.idx).max().unwrap();
        let vars = &occs[0].vars;
        let mut blocked = false;
        'scan: for stmt_w in &writes[first..=last] {
            for v in vars {
                if stmt_w.contains(v) {
                    blocked = true;
                    break 'scan;
                }
            }
        }
        if blocked {
            continue;
        }
        // 列表读取候选：首次到末次出现之间若有其它调用或内存写入，读到的
        // 值可能已经变化，不能合并。
        if key.starts_with("r(")
            && block.statements[first..=last]
                .iter()
                .any(stmt_may_clobber_memory)
        {
            continue;
        }
        let saving = cost * (occs.len() as u32 - 1);
        if saving < 2 {
            continue;
        }
        let Some(expr) = find_key(scan_target(&block.statements[first]).unwrap(), key) else {
            continue;
        };
        let Some(ty) = infer_type(expr, &cx.types) else {
            continue;
        };
        viable.push((saving, key.clone(), first, ty));
    }
    viable.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
    let Some((_, key, first, ty)) = viable.into_iter().next() else {
        return false;
    };
    let Some(expr) = find_key(scan_target(&block.statements[first]).unwrap(), &key).cloned() else {
        return false;
    };

    let name = cx.fresh_name();
    for stmt in &mut block.statements {
        if let Some(e) = scan_target_mut(stmt) {
            replace_key(e, &key, &name);
        }
    }
    block.statements.insert(
        first,
        Statement::Expression(Expression::Assign(
            Box::new(Expression::Variable(name.clone())),
            Box::new(expr),
        )),
    );
    cx.new_decls.push((name, ty));
    true
}

// ============================================================================
// 测试
// ============================================================================

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Block, Function, Variable};

    fn int(n: i64) -> Expression {
        Expression::Literal(Literal::Long(n))
    }

    fn var(n: &str) -> Expression {
        Expression::Variable(n.to_string())
    }

    fn mul(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::Multiply, Box::new(a), Box::new(b))
    }

    fn add(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::Add, Box::new(a), Box::new(b))
    }

    fn call(f: &str, args: Vec<Expression>) -> Expression {
        Expression::Call(
            Box::new(Expression::Variable(f.to_string())),
            args,
        )
    }

    fn assign(name: &str, rhs: Expression) -> Statement {
        Statement::Expression(Expression::Assign(Box::new(var(name)), Box::new(rhs)))
    }

    fn decl(name: &str) -> Statement {
        Statement::Variable(Variable {
            name: name.to_string(),
            type_: Type::Long,
            initializer: None,
            is_static: false,
            is_extern: false,
        })
    }

    fn run_cse(f: &mut Function) {
        let mut program = Program {
            declarations: vec![Declaration::Function(f.clone())],
        };
        eliminate_common_subexpressions(&mut program);
        let Declaration::Function(updated) = &program.declarations[0] else {
            panic!("expected function");
        };
        *f = updated.clone();
    }

    #[test]
    fn hoists_repeated_list_read() {
        // a = pair[c] & M; b = (pair[c] >> 32) & M：同一下标读取两次，合并。
        let mut f = Function::new("t", Type::Void);
        let read = || call("x_list_get_int_unchecked", vec![var("xs"), var("i")]);
        let body = Block {
            statements: vec![
                assign(
                    "a",
                    Expression::Binary(
                        BinaryOp::BitAnd,
                        Box::new(read()),
                        Box::new(int(255)),
                    ),
                ),
                assign(
                    "b",
                    Expression::Binary(
                        BinaryOp::BitAnd,
                        Box::new(Expression::Binary(
                            BinaryOp::RightShift,
                            Box::new(read()),
                            Box::new(int(32)),
                        )),
                        Box::new(int(255)),
                    ),
                ),
            ],
        };
        f.body = Block {
            statements: vec![
                decl("i"),
                decl("xs"),
                decl("a"),
                decl("b"),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: Box::new(Statement::Compound(body)),
                }),
            ],
        };
        run_cse(&mut f);
        let text = format!("{}", f.body);
        assert_eq!(
            text.matches("x_list_get_int_unchecked(xs, i)").count(),
            1,
            "{text}"
        );
        assert!(text.contains("__cse"), "{text}");
    }

    #[test]
    fn does_not_hoist_list_read_across_impure_call() {
        let mut f = Function::new("t", Type::Void);
        let read = || call("x_list_get_int_unchecked", vec![var("xs"), var("i")]);
        let body = Block {
            statements: vec![
                assign("a", read()),
                assign("call", call("mutate", vec![var("xs")])),
                assign("b", read()),
            ],
        };
        f.body = Block {
            statements: vec![
                decl("i"),
                decl("xs"),
                decl("a"),
                decl("call"),
                decl("b"),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: Box::new(Statement::Compound(body)),
                }),
            ],
        };
        run_cse(&mut f);
        let text = format!("{}", f.body);
        assert_eq!(
            text.matches("x_list_get_int_unchecked(xs, i)").count(),
            2,
            "{text}"
        );
    }

    #[test]
    fn hoists_repeated_index_product_in_loop() {
        let mut f = Function::new("t", Type::Void);
        // i 的声明在函数块顶部；循环体里三次使用 i * 3。
        let body = Block {
            statements: vec![
                assign("a", mul(var("i"), int(3))),
                assign("b", mul(var("i"), int(3))),
                assign("c", mul(var("i"), int(3))),
            ],
        };
        f.body = Block {
            statements: vec![
                decl("i"),
                decl("a"),
                decl("b"),
                decl("c"),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: Box::new(Statement::Compound(body)),
                }),
            ],
        };
        run_cse(&mut f);
        let text = format!("{}", f.body);
        // 乘法只应出现一次（提升后的定义），其余两处读临时量。
        assert_eq!(text.matches("* 3L").count(), 1, "{text}");
        assert!(text.contains("= (i * 3L)"), "{text}");
    }

    #[test]
    fn does_not_hoist_across_write() {
        let mut f = Function::new("t", Type::Void);
        let body = Block {
            statements: vec![
                assign("a", mul(var("i"), int(3))),
                assign("i", add(var("i"), int(1))),
                assign("b", mul(var("i"), int(3))),
            ],
        };
        f.body = Block {
            statements: vec![
                decl("i"),
                decl("a"),
                decl("b"),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: Box::new(Statement::Compound(body)),
                }),
            ],
        };
        run_cse(&mut f);
        let text = format!("{}", f.body);
        assert_eq!(text.matches("* 3L").count(), 2, "{text}");
    }

    #[test]
    fn does_not_hoist_variable_plus_literal() {
        // i + 1 复用三次，但属于地址型算术：留给后端在使用点重算/折进位移。
        let mut f = Function::new("t", Type::Void);
        let idx = || add(var("i"), int(1));
        let body = Block {
            statements: vec![
                assign("a", Expression::Index(Box::new(var("xs")), Box::new(idx()))),
                assign("b", Expression::Index(Box::new(var("xs")), Box::new(idx()))),
                assign("c", Expression::Index(Box::new(var("xs")), Box::new(idx()))),
            ],
        };
        f.body = Block {
            statements: vec![
                decl("i"),
                decl("xs"),
                decl("a"),
                decl("b"),
                decl("c"),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: Box::new(Statement::Compound(body)),
                }),
            ],
        };
        run_cse(&mut f);
        let text = format!("{}", f.body);
        assert_eq!(text.matches("+ 1L").count(), 3, "{text}");
        assert!(!text.contains("__cse"), "{text}");
    }

    #[test]
    fn does_not_hoist_division() {
        let mut f = Function::new("t", Type::Void);
        let div = || Expression::Binary(BinaryOp::Divide, Box::new(var("i")), Box::new(int(3)));
        let body = Block {
            statements: vec![assign("a", div()), assign("b", div())],
        };
        f.body = Block {
            statements: vec![
                decl("i"),
                decl("a"),
                decl("b"),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: Box::new(Statement::Compound(body)),
                }),
            ],
        };
        run_cse(&mut f);
        let text = format!("{}", f.body);
        assert_eq!(text.matches("/ 3").count(), 2, "{text}");
    }

    #[test]
    fn hoists_repeated_receiver_index_with_offset() {
        // t = xs[i*3] + xs[i*3+1]：i*3 出现两次，提升一次。
        let mut f = Function::new("t", Type::Void);
        let idx = || mul(var("i"), int(3));
        let body = Block {
            statements: vec![assign(
                "t",
                add(
                    Expression::Index(Box::new(var("xs")), Box::new(idx())),
                    Expression::Index(Box::new(var("xs")), Box::new(add(idx(), int(1)))),
                ),
            )],
        };
        f.body = Block {
            statements: vec![
                decl("i"),
                decl("xs"),
                decl("t"),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: Box::new(Statement::Compound(body)),
                }),
            ],
        };
        run_cse(&mut f);
        let text = format!("{}", f.body);
        assert_eq!(text.matches("* 3L").count(), 1, "{text}");
    }
}
