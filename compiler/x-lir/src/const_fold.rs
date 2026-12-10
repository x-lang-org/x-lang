//! LIR 常量折叠与块内常量传播。
//!
//! 低层覆盖以下通用化简（只依据 IR 形状与类型，不涉及任何具体程序）：
//!
//! 1. 字面量之间的浮点算术（`9.8 * 0.01`、`0 - const` 等）在编译期求值；
//! 2. 恒等元 `1.0 * x`、`x * 1.0`、`x / 1.0` 折叠为 `x`（对全部 IEEE
//!    值都精确，C 编译器同样会折叠）；
//! 3. 块内“变量在两次写入之间恒为字面量”的传播，让 `let dw = 1.0` 之类
//!    的局部常量真实进入上面的折叠；
//! 4. 折叠后不再被读取的纯局部定义（含未使用的临时量）被删除。
//!
//! 浮点细则是严格的：不做重结合（`(0.5 * w) * dt` 不会被改写成
//! `w * (0.5 * dt)`），也不做 `x + 0.0` 之类会改变 -0.0 符号的化简。

use std::collections::{HashMap, HashSet};

use crate::{
    BinaryOp, Block, Declaration, Expression, Function, Initializer, Literal, Statement, Type,
    UnaryOp,
};

/// 全程序常量全局传播：模块级全局若初始化器是由字面量与纯运算符构成的
/// 常量表达式（`const N = 65536`、`const SLOTS = 1 << 20`、
/// `const KEYS_PER_CLIP = TRACKS * KEYS`）、整个程序从不写入、也从不取
/// 地址，则函数体中的读取直接替换为求值后的字面量（不再每次都从内存
/// 装载）。常量表达式允许引用其它常量全局，按依赖链迭代求值。被同名
/// 局部变量/参数遮蔽的位置不替换，调用位置的裸变量名（函数名）也不替换。
pub fn propagate_constant_globals(program: &mut crate::Program) {
    // 先收集全部“纯字面量初始化”的全局（求值放在过滤写入之后，见下）。
    let mut exprs: HashMap<String, (Type, Expression)> = HashMap::new();
    for decl in &program.declarations {
        if let Declaration::Global(g) = decl {
            if g.extern_abi.is_some() {
                continue;
            }
            let Some(init) = &g.initializer else {
                continue;
            };
            exprs.insert(g.name.clone(), (g.type_.clone(), init.clone()));
        }
    }
    if exprs.is_empty() {
        return;
    }
    // 任何写入或取地址都让该全局失去“常量”资格；以它为输入的其它全局
    // 初始化器也就不能再求值（求值发生在本轮过滤之后，自然排除）。
    for decl in &program.declarations {
        if let Declaration::Function(func) = decl {
            let mut blocked = HashSet::new();
            for s in &func.body.statements {
                collect_written_names(s, &mut blocked);
            }
            for name in blocked {
                exprs.remove(&name);
            }
        }
    }
    if exprs.is_empty() {
        return;
    }
    // 迭代求值：每轮把已求出的常量代入其它全球初始化器再折叠，直到不再
    // 有进展（依赖链通常很短；互相引用的环不会收敛，直接保持原样）。
    let mut candidates: HashMap<String, Literal> = HashMap::new();
    loop {
        let pending: Vec<String> = exprs
            .keys()
            .filter(|n| !candidates.contains_key(*n))
            .cloned()
            .collect();
        if pending.is_empty() {
            break;
        }
        let mut progress = false;
        for name in pending {
            let (ty, init) = &exprs[&name];
            let mut folded = init.clone();
            substitute_reads(&mut folded, &candidates);
            fold_expr(&mut folded);
            let Some(lit) = literal_of(&folded) else {
                continue;
            };
            let Some(lit) = coerce_literal_for(&lit, ty) else {
                continue;
            };
            candidates.insert(name, lit);
            progress = true;
        }
        if !progress {
            break;
        }
    }
    if candidates.is_empty() {
        return;
    }
    for decl in &mut program.declarations {
        if let Declaration::Function(func) = decl {
            let mut shadowed: HashSet<String> =
                func.parameters.iter().map(|p| p.name.clone()).collect();
            for s in &func.body.statements {
                collect_declared_locals(s, &mut shadowed);
            }
            let usable: HashMap<String, Literal> = candidates
                .iter()
                .filter(|(n, _)| !shadowed.contains(*n))
                .map(|(n, l)| (n.clone(), l.clone()))
                .collect();
            if usable.is_empty() {
                continue;
            }
            for s in &mut func.body.statements {
                substitute_reads_stmt(s, &usable);
            }
        }
    }
}

/// 收集被写入或取地址的变量名（保守：赋值目标表达式内的所有变量都算）。
fn collect_written_names(stmt: &Statement, out: &mut HashSet<String>) {
    fn target(e: &Expression, out: &mut HashSet<String>) {
        match e {
            Expression::Variable(n) => {
                out.insert(n.clone());
            }
            Expression::Dereference(a)
            | Expression::Parenthesized(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => target(a, out),
            Expression::Index(a, b) => {
                target(a, out);
                target(b, out);
            }
            _ => {}
        }
    }
    fn expr(e: &Expression, out: &mut HashSet<String>) {
        match e {
            Expression::Assign(lhs, rhs) | Expression::AssignOp(_, lhs, rhs) => {
                target(lhs, out);
                expr(rhs, out);
            }
            // 裸指针取地址（MIR `Reference`/`MutableReference`）同样让全局
            // 失去常量资格，否则 `&g` 会被替换成 `&(初值)`。
            Expression::Unary(op, a)
                if matches!(op, UnaryOp::Reference | UnaryOp::MutableReference) =>
            {
                target(a, out);
                expr(a, out);
            }
            Expression::Unary(op, a) => {
                if matches!(
                    op,
                    UnaryOp::PreIncrement
                        | UnaryOp::PreDecrement
                        | UnaryOp::PostIncrement
                        | UnaryOp::PostDecrement
                ) {
                    target(a, out);
                }
                expr(a, out);
            }
            Expression::AddressOf(a) => {
                target(a, out);
                expr(a, out);
            }
            Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _)
            | Expression::SizeOfExpr(a) => expr(a, out),
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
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
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                for i in items {
                    init(i, out);
                }
            }
            _ => {}
        }
    }
    fn init(i: &Initializer, out: &mut HashSet<String>) {
        match i {
            Initializer::Expression(e) => expr(e, out),
            Initializer::List(items) => {
                for i in items {
                    init(i, out);
                }
            }
            Initializer::Named(_, i) | Initializer::Indexed(_, i) => init(i, out),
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
        Statement::If(i) => {
            expr(&i.condition, out);
            collect_written_names(&i.then_branch, out);
            if let Some(e) = &i.else_branch {
                collect_written_names(e, out);
            }
        }
        Statement::While(w) => {
            expr(&w.condition, out);
            collect_written_names(&w.body, out);
        }
        Statement::DoWhile(d) => {
            collect_written_names(&d.body, out);
            expr(&d.condition, out);
        }
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                collect_written_names(init, out);
            }
            if let Some(c) = &f.condition {
                expr(c, out);
            }
            if let Some(inc) = &f.increment {
                expr(inc, out);
            }
            collect_written_names(&f.body, out);
        }
        Statement::Switch(s) => {
            expr(&s.expression, out);
            for c in &s.cases {
                expr(&c.value, out);
                collect_written_names(&c.body, out);
            }
            if let Some(d) = &s.default {
                collect_written_names(d, out);
            }
        }
        Statement::Match(m) => {
            expr(&m.scrutinee, out);
            for c in &m.cases {
                if let Some(g) = &c.guard {
                    expr(g, out);
                }
                for s in &c.body.statements {
                    collect_written_names(s, out);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                collect_written_names(s, out);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    collect_written_names(s, out);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    collect_written_names(s, out);
                }
            }
        }
        Statement::Compound(b) => {
            for s in &b.statements {
                collect_written_names(s, out);
            }
        }
        _ => {}
    }
}

/// 读取替换：除调用位置的裸函数名外，所有 `Variable` 读出都换成字面量。
fn substitute_reads(e: &mut Expression, consts: &HashMap<String, Literal>) {
    match e {
        Expression::Variable(name) => {
            if let Some(lit) = consts.get(name) {
                *e = Expression::Literal(lit.clone());
            }
        }
        Expression::Call(callee, args) => {
            if !matches!(strip_parens(callee), Expression::Variable(_)) {
                substitute_reads(callee, consts);
            }
            for a in args {
                substitute_reads(a, consts);
            }
        }
        // 取地址读的是存储位置，不是存储内容：`&x` 必须保持 `&x`，不能变成
        // `&(0)`。直接作为操作数的变量一律不动（地址已由 address_taken 排除），
        // 复杂左值内部（如 `&a[i]` 的下标）仍可替换。
        Expression::Unary(op, a)
            if matches!(op, UnaryOp::Reference | UnaryOp::MutableReference) =>
        {
            if !matches!(strip_parens(a), Expression::Variable(_)) {
                substitute_reads(a, consts);
            }
        }
        Expression::AddressOf(a) => {
            if !matches!(strip_parens(a), Expression::Variable(_)) {
                substitute_reads(a, consts);
            }
        }
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::Dereference(a)
        | Expression::SizeOfExpr(a) => substitute_reads(a, consts),
        Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
            substitute_reads(a, consts);
            substitute_reads(b, consts);
        }
        Expression::AssignOp(_, a, b) => {
            substitute_reads(a, consts);
            substitute_reads(b, consts);
        }
        Expression::Ternary(a, b, c) => {
            substitute_reads(a, consts);
            substitute_reads(b, consts);
            substitute_reads(c, consts);
        }
        Expression::Comma(items) => {
            for i in items {
                substitute_reads(i, consts);
            }
        }
        Expression::Member(a, _) | Expression::PointerMember(a, _) => substitute_reads(a, consts),
        Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
            for i in items {
                substitute_reads_init(i, consts);
            }
        }
        _ => {}
    }
}

fn substitute_reads_init(i: &mut Initializer, consts: &HashMap<String, Literal>) {
    match i {
        Initializer::Expression(e) => substitute_reads(e, consts),
        Initializer::List(items) => {
            for i in items {
                substitute_reads_init(i, consts);
            }
        }
        Initializer::Named(_, i) | Initializer::Indexed(_, i) => substitute_reads_init(i, consts),
    }
}

fn substitute_reads_stmt(stmt: &mut Statement, consts: &HashMap<String, Literal>) {
    match stmt {
        Statement::Expression(e) => substitute_reads(e, consts),
        Statement::Return(Some(e)) => substitute_reads(e, consts),
        Statement::Variable(v) => {
            if let Some(i) = &mut v.initializer {
                substitute_reads(i, consts);
            }
        }
        Statement::If(i) => {
            substitute_reads(&mut i.condition, consts);
            substitute_reads_stmt(&mut i.then_branch, consts);
            if let Some(e) = &mut i.else_branch {
                substitute_reads_stmt(e, consts);
            }
        }
        Statement::While(w) => {
            substitute_reads(&mut w.condition, consts);
            substitute_reads_stmt(&mut w.body, consts);
        }
        Statement::DoWhile(d) => {
            substitute_reads_stmt(&mut d.body, consts);
            substitute_reads(&mut d.condition, consts);
        }
        Statement::For(f) => {
            if let Some(init) = &mut f.initializer {
                substitute_reads_stmt(init, consts);
            }
            if let Some(c) = &mut f.condition {
                substitute_reads(c, consts);
            }
            if let Some(inc) = &mut f.increment {
                substitute_reads(inc, consts);
            }
            substitute_reads_stmt(&mut f.body, consts);
        }
        Statement::Switch(s) => {
            substitute_reads(&mut s.expression, consts);
            for c in &mut s.cases {
                substitute_reads(&mut c.value, consts);
                substitute_reads_stmt(&mut c.body, consts);
            }
            if let Some(d) = &mut s.default {
                substitute_reads_stmt(d, consts);
            }
        }
        Statement::Match(m) => {
            substitute_reads(&mut m.scrutinee, consts);
            for c in &mut m.cases {
                if let Some(g) = &mut c.guard {
                    substitute_reads(g, consts);
                }
                for s in &mut c.body.statements {
                    substitute_reads_stmt(s, consts);
                }
            }
        }
        Statement::Try(t) => {
            for s in &mut t.body.statements {
                substitute_reads_stmt(s, consts);
            }
            for c in &mut t.catch_clauses {
                for s in &mut c.body.statements {
                    substitute_reads_stmt(s, consts);
                }
            }
            if let Some(f) = &mut t.finally_block {
                for s in &mut f.statements {
                    substitute_reads_stmt(s, consts);
                }
            }
        }
        Statement::Compound(b) => {
            for s in &mut b.statements {
                substitute_reads_stmt(s, consts);
            }
        }
        _ => {}
    }
}

/// 对整个程序做常量折叠、块内常量传播与未用局部定义删除。
pub fn fold_constants(program: &mut crate::Program) {
    let mut globals = HashSet::new();
    for decl in &program.declarations {
        if let Declaration::Global(g) = decl {
            globals.insert(g.name.clone());
        }
    }
    for decl in &mut program.declarations {
        if let Declaration::Function(func) = decl {
            let mut address_taken = HashSet::new();
            for s in &func.body.statements {
                collect_address_taken(s, &mut address_taken);
            }
            let types = collect_local_types(func);
            let mut consts = HashMap::new();
            fold_block(&mut func.body, &mut consts, &address_taken, &types);
            eliminate_unused_locals(func, &address_taken, &globals);
        }
    }
}

fn peel_qualified(ty: &Type) -> &Type {
    match ty {
        Type::Qualified(_, inner) => peel_qualified(inner),
        other => other,
    }
}

fn is_float_type(ty: &Type) -> bool {
    matches!(
        peel_qualified(ty),
        Type::Float | Type::Double | Type::LongDouble
    )
}

fn is_int_type(ty: &Type) -> bool {
    matches!(
        peel_qualified(ty),
        Type::Bool
            | Type::Char
            | Type::Schar
            | Type::Uchar
            | Type::Short
            | Type::Ushort
            | Type::Int
            | Type::Uint
            | Type::CInt
            | Type::Long
            | Type::Ulong
            | Type::LongLong
            | Type::UlongLong
            | Type::Size
            | Type::Ptrdiff
            | Type::Intptr
            | Type::Uintptr
    )
}

/// 整数形态的字面量（浮点字面量的 bit 值不做整数解释）。
fn int_literal_value(lit: &Literal) -> Option<i128> {
    match lit {
        Literal::Integer(n) | Literal::Long(n) | Literal::LongLong(n) => Some(*n as i128),
        Literal::UnsignedInteger(n) | Literal::UnsignedLong(n) | Literal::UnsignedLongLong(n) => {
            Some(*n as i128)
        }
        Literal::Char(c) => Some(*c as i128),
        Literal::Bool(b) => Some(if *b { 1 } else { 0 }),
        _ => None,
    }
}

/// 有符号整数字面量（无符号字面量不参与整数折叠：位宽/回绕语义不同）。
fn signed_int_literal_value(lit: &Literal) -> Option<i64> {
    match lit {
        Literal::Integer(n) | Literal::Long(n) | Literal::LongLong(n) => Some(*n),
        Literal::Char(c) => Some(*c as i64),
        Literal::Bool(b) => Some(if *b { 1 } else { 0 }),
        _ => None,
    }
}

fn float_literal_value(lit: &Literal) -> Option<(f64, bool)> {
    // (值, 是否 Float 精度)
    match lit {
        Literal::Float(f) => Some((*f, true)),
        Literal::Double(f) => Some((*f, false)),
        _ => None,
    }
}

fn literal_float_value(lit: &Literal) -> Option<f64> {
    float_literal_value(lit).map(|(v, _)| v)
}

/// 整数 → f64 的精确转换（|n| ≤ 2^53 时 double 能精确表示全部整数）。
fn int_to_f64_exact(n: i128) -> Option<f64> {
    const LIMIT: i128 = 1 << 53;
    if (-LIMIT..=LIMIT).contains(&n) {
        Some(n as f64)
    } else {
        None
    }
}

fn strip_parens(e: &Expression) -> &Expression {
    match e {
        Expression::Parenthesized(inner) => strip_parens(inner),
        other => other,
    }
}

/// 按变量声明的标量类型把字面量转成可传播的形态。
/// 浮点变量上的整数字面量按 codegen 的 `cvtsi2sd` 语义转换为 Double。
fn coerce_literal_for(lit: &Literal, ty: &Type) -> Option<Literal> {
    let ty = peel_qualified(ty);
    if is_float_type(ty) {
        // 只传播浮点字面量：若 IR 在浮点变量上直接放整数字面量，现有
        // 代码生成会按位存储，这里不能替它改写语义。
        return float_literal_value(lit).map(|(v, is_f32)| {
            if is_f32 {
                Literal::Float(v)
            } else {
                Literal::Double(v)
            }
        });
    }
    if is_int_type(ty) {
        return int_literal_value(lit).map(|_| lit.clone());
    }
    None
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
            // 取地址在 LIR 里由 MIR 裸指针下降为 `Unary(Reference|MutableReference, _)`；
            // 它和 `AddressOf` 一样取的是存储位置，不能把被取地址的局部量当常量。
            Expression::Unary(op, inner)
                if matches!(op, UnaryOp::Reference | UnaryOp::MutableReference) =>
            {
                if let Expression::Variable(n) = strip_parens(inner) {
                    out.insert(n.clone());
                }
                expr(inner, out);
            }
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => expr(a, out),
            Expression::SizeOfExpr(a) => expr(a, out),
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
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                for i in items {
                    initializer(i, out);
                }
            }
            _ => {}
        }
    }
    fn initializer(i: &Initializer, out: &mut HashSet<String>) {
        match i {
            Initializer::Expression(e) => expr(e, out),
            Initializer::List(items) => {
                for i in items {
                    initializer(i, out);
                }
            }
            Initializer::Named(_, i) | Initializer::Indexed(_, i) => initializer(i, out),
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
            if let Some(c) = &f.condition {
                expr(c, out);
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
        Statement::Compound(b) => {
            for s in &b.statements {
                collect_address_taken(s, out);
            }
        }
        _ => {}
    }
}

fn collect_local_types(func: &Function) -> HashMap<String, Type> {
    fn scan_stmt(stmt: &Statement, out: &mut HashMap<String, Type>) {
        match stmt {
            Statement::Variable(v) => {
                out.insert(v.name.clone(), v.type_.clone());
            }
            Statement::Compound(b) => {
                for s in &b.statements {
                    scan_stmt(s, out);
                }
            }
            Statement::If(i) => {
                scan_stmt(&i.then_branch, out);
                if let Some(e) = &i.else_branch {
                    scan_stmt(e, out);
                }
            }
            Statement::While(w) => scan_stmt(&w.body, out),
            Statement::DoWhile(d) => scan_stmt(&d.body, out),
            Statement::For(f) => {
                if let Some(init) = &f.initializer {
                    scan_stmt(init, out);
                }
                scan_stmt(&f.body, out);
            }
            Statement::Switch(s) => {
                for c in &s.cases {
                    scan_stmt(&c.body, out);
                }
                if let Some(d) = &s.default {
                    scan_stmt(d, out);
                }
            }
            Statement::Match(m) => {
                for c in &m.cases {
                    for s in &c.body.statements {
                        scan_stmt(s, out);
                    }
                }
            }
            Statement::Try(t) => {
                for s in &t.body.statements {
                    scan_stmt(s, out);
                }
                for c in &t.catch_clauses {
                    for s in &c.body.statements {
                        scan_stmt(s, out);
                    }
                }
                if let Some(f) = &t.finally_block {
                    for s in &f.statements {
                        scan_stmt(s, out);
                    }
                }
            }
            _ => {}
        }
    }
    let mut out = HashMap::new();
    for p in &func.parameters {
        out.insert(p.name.clone(), p.type_.clone());
    }
    for s in &func.body.statements {
        scan_stmt(s, &mut out);
    }
    out
}

// ============================================================================
// 常量传播 + 折叠
// ============================================================================

fn fold_block(
    block: &mut Block,
    consts: &mut HashMap<String, Literal>,
    address_taken: &HashSet<String>,
    types: &HashMap<String, Type>,
) {
    for stmt in &mut block.statements {
        fold_statement(stmt, consts, address_taken, types);
    }
}

fn block_writes(stmt: &Statement, out: &mut HashSet<String>) {
    match stmt {
        Statement::Variable(v) => {
            out.insert(v.name.clone());
        }
        Statement::Expression(Expression::Assign(lhs, _)) => {
            if let Expression::Variable(n) = strip_parens(lhs) {
                out.insert(n.clone());
            }
        }
        Statement::Expression(Expression::AssignOp(_, lhs, _)) => {
            if let Expression::Variable(n) = strip_parens(lhs) {
                out.insert(n.clone());
            }
        }
        Statement::Compound(b) => {
            for s in &b.statements {
                block_writes(s, out);
            }
        }
        Statement::If(i) => {
            block_writes(&i.then_branch, out);
            if let Some(e) = &i.else_branch {
                block_writes(e, out);
            }
        }
        Statement::While(w) => block_writes(&w.body, out),
        Statement::DoWhile(d) => block_writes(&d.body, out),
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                block_writes(init, out);
            }
            block_writes(&f.body, out);
        }
        Statement::Switch(s) => {
            for c in &s.cases {
                block_writes(&c.body, out);
            }
            if let Some(d) = &s.default {
                block_writes(d, out);
            }
        }
        Statement::Match(m) => {
            for c in &m.cases {
                for s in &c.body.statements {
                    block_writes(s, out);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                block_writes(s, out);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    block_writes(s, out);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    block_writes(s, out);
                }
            }
        }
        _ => {}
    }
}

/// 语句中是否带有赋值——带赋值的表达式不做常量替换（顺序敏感）。
fn expr_has_assignment(e: &Expression) -> bool {
    match e {
        Expression::Assign(..) | Expression::AssignOp(..) => true,
        Expression::Unary(op, a) => {
            matches!(
                op,
                UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement
            ) || expr_has_assignment(a)
        }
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

fn substitute(e: &mut Expression, consts: &HashMap<String, Literal>) {
    match e {
        Expression::Variable(name) => {
            if let Some(lit) = consts.get(name) {
                *e = Expression::Literal(lit.clone());
            }
        }
        // 见 `substitute_reads`：取地址的操作数保持变量形态，防止 `&x` → `&(0)`。
        Expression::Unary(op, a)
            if matches!(op, UnaryOp::Reference | UnaryOp::MutableReference) =>
        {
            if !matches!(strip_parens(a), Expression::Variable(_)) {
                substitute(a, consts);
            }
        }
        Expression::AddressOf(a) => {
            if !matches!(strip_parens(a), Expression::Variable(_)) {
                substitute(a, consts);
            }
        }
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::Dereference(a)
        | Expression::SizeOfExpr(a) => substitute(a, consts),
        Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
            substitute(a, consts);
            substitute(b, consts);
        }
        Expression::AssignOp(_, a, b) => {
            substitute(a, consts);
            substitute(b, consts);
        }
        Expression::Ternary(a, b, c) => {
            substitute(a, consts);
            substitute(b, consts);
            substitute(c, consts);
        }
        Expression::Call(callee, args) => {
            substitute(callee, consts);
            for a in args {
                substitute(a, consts);
            }
        }
        Expression::Comma(items) => {
            for i in items {
                substitute(i, consts);
            }
        }
        Expression::Member(a, _) | Expression::PointerMember(a, _) => substitute(a, consts),
        Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
            for i in items {
                substitute_init(i, consts);
            }
        }
        _ => {}
    }
}

fn substitute_init(i: &mut Initializer, consts: &HashMap<String, Literal>) {
    match i {
        Initializer::Expression(e) => substitute(e, consts),
        Initializer::List(items) => {
            for i in items {
                substitute_init(i, consts);
            }
        }
        Initializer::Named(_, i) | Initializer::Indexed(_, i) => substitute_init(i, consts),
    }
}

fn fold_expr(e: &mut Expression) {
    // 先递归子表达式，再折叠本节点（自底向上）。
    match e {
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::Dereference(a)
        | Expression::AddressOf(a)
        | Expression::SizeOfExpr(a) => fold_expr(a),
        Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
            fold_expr(a);
            fold_expr(b);
        }
        Expression::AssignOp(_, a, b) => {
            fold_expr(a);
            fold_expr(b);
        }
        Expression::Ternary(a, b, c) => {
            fold_expr(a);
            fold_expr(b);
            fold_expr(c);
        }
        Expression::Call(callee, args) => {
            fold_expr(callee);
            for a in args {
                fold_expr(a);
            }
        }
        Expression::Comma(items) => {
            for i in items {
                fold_expr(i);
            }
        }
        Expression::Member(a, _) | Expression::PointerMember(a, _) => fold_expr(a),
        Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
            for i in items {
                fold_init(i);
            }
        }
        _ => return,
    }

    // 本节点折叠。
    match e {
        Expression::Unary(UnaryOp::Minus, inner) => {
            if let Expression::Literal(lit) = inner.as_ref() {
                if let Some((v, is_f32)) = float_literal_value(lit) {
                    *e = Expression::Literal(if is_f32 {
                        Literal::Float(-v)
                    } else {
                        Literal::Double(-v)
                    });
                }
            }
        }
        Expression::Binary(op, left, right) => {
            if let (Expression::Literal(l), Expression::Literal(r)) =
                (left.as_ref(), right.as_ref())
            {
                let lf = float_literal_value(l);
                let rf = float_literal_value(r);
                // 一侧是浮点字面量、另一侧是整数字面量：按 usual arithmetic
                // conversions 把整数精确转换为浮点后折叠（`0.25 / 4` → 0.0625）。
                // 只处理 Double（f64 在 |n| ≤ 2^53 内精确）；Float 精度转换
                // 可能舍入，保守跳过。
                let mixed = match (lf, rf) {
                    (Some((a, false)), None) => int_literal_value(r)
                        .and_then(int_to_f64_exact)
                        .map(|b| (a, b)),
                    (None, Some((b, false))) => int_literal_value(l)
                        .and_then(int_to_f64_exact)
                        .map(|a| (a, b)),
                    _ => None,
                };
                let pair = match (lf, rf) {
                    (Some((a, af)), Some((b, bf))) => Some((a, b, af && bf)),
                    _ => mixed.map(|(a, b)| (a, b, false)),
                };
                if let Some((a, b, both_f32)) = pair {
                    let folded = match op {
                        BinaryOp::Add => Some(a + b),
                        BinaryOp::Subtract => Some(a - b),
                        BinaryOp::Multiply => Some(a * b),
                        BinaryOp::Divide if b != 0.0 => Some(a / b),
                        _ => None,
                    };
                    if let Some(v) = folded {
                        *e = Expression::Literal(if both_f32 {
                            Literal::Float(v)
                        } else {
                            Literal::Double(v)
                        });
                        return;
                    }
                }
            }
            // 有符号整数字面量之间的算术/位运算：`0 - 1`、`1 << 5` 等
            // 直接求值。只折叠结果确定落在 i64 内的情形（X 的 integer
            // 是 64 位），溢出或移位量越界时保持原样交给后端。
            let signed_value = |x: &Expression| match x {
                Expression::Literal(lit) => signed_int_literal_value(lit),
                _ => None,
            };
            if let (Some(a), Some(b)) = (signed_value(left), signed_value(right)) {
                let folded: Option<i64> = match *op {
                    BinaryOp::Add => a.checked_add(b),
                    BinaryOp::Subtract => a.checked_sub(b),
                    BinaryOp::Multiply => a.checked_mul(b),
                    BinaryOp::Divide => {
                        if b != 0 {
                            a.checked_div(b)
                        } else {
                            None
                        }
                    }
                    BinaryOp::Modulo => {
                        if b != 0 {
                            a.checked_rem(b)
                        } else {
                            None
                        }
                    }
                    BinaryOp::BitAnd => Some(a & b),
                    BinaryOp::BitOr => Some(a | b),
                    BinaryOp::BitXor => Some(a ^ b),
                    BinaryOp::LeftShift => {
                        if (0..64).contains(&b) {
                            Some(a.wrapping_shl(b as u32))
                        } else {
                            None
                        }
                    }
                    // 与后端一致：`>>` 是逻辑右移，`>>>` 是算术右移。
                    BinaryOp::RightShift => {
                        if (0..64).contains(&b) {
                            Some(((a as u64) >> (b as u32)) as i64)
                        } else {
                            None
                        }
                    }
                    BinaryOp::RightShiftArithmetic => {
                        if (0..64).contains(&b) {
                            Some(a >> (b as u32))
                        } else {
                            None
                        }
                    }
                    _ => None,
                };
                if let Some(v) = folded {
                    *e = Expression::Literal(Literal::Long(v));
                    return;
                }
            }
            // 恒等元：x * 1、1 * x、x / 1 → x（整数与浮点都精确）。
            let is_one = |x: &Expression| match x {
                Expression::Literal(lit) => {
                    literal_float_value(lit) == Some(1.0) || int_literal_value(lit) == Some(1)
                }
                _ => false,
            };
            match op {
                BinaryOp::Multiply if is_one(right) => {
                    let inner =
                        std::mem::replace(left.as_mut(), Expression::Literal(Literal::Integer(0)));
                    *e = inner;
                }
                BinaryOp::Multiply if is_one(left) => {
                    let inner =
                        std::mem::replace(right.as_mut(), Expression::Literal(Literal::Integer(0)));
                    *e = inner;
                }
                BinaryOp::Divide if is_one(right) => {
                    let inner =
                        std::mem::replace(left.as_mut(), Expression::Literal(Literal::Integer(0)));
                    *e = inner;
                }
                _ => {}
            }
        }
        _ => {}
    }
}

fn fold_init(i: &mut Initializer) {
    match i {
        Initializer::Expression(e) => fold_expr(e),
        Initializer::List(items) => {
            for i in items {
                fold_init(i);
            }
        }
        Initializer::Named(_, i) | Initializer::Indexed(_, i) => fold_init(i),
    }
}

fn literal_of(e: &Expression) -> Option<Literal> {
    match strip_parens(e) {
        Expression::Literal(lit) => Some(lit.clone()),
        _ => None,
    }
}

fn fold_statement(
    stmt: &mut Statement,
    consts: &mut HashMap<String, Literal>,
    address_taken: &HashSet<String>,
    types: &HashMap<String, Type>,
) {
    match stmt {
        Statement::Expression(e) => {
            let has_assign = expr_has_assignment(e);
            if !has_assign {
                substitute(e, consts);
                fold_expr(e);
                return;
            }
            if let Expression::Assign(lhs, rhs) = e {
                if !expr_has_assignment(rhs) {
                    substitute(rhs, consts);
                    fold_expr(rhs);
                }
                if let Expression::Variable(name) = strip_parens(lhs) {
                    let name = name.clone();
                    update_binding(&name, rhs, consts, address_taken, types);
                } else {
                    // 写入字段/下标：值未知，但可能影响同名常量表的保守做法是
                    // 不动表（名字只在直接写入时失效）。
                }
            } else if let Expression::AssignOp(_, lhs, rhs) = e {
                if !expr_has_assignment(rhs) {
                    substitute(rhs, consts);
                    fold_expr(rhs);
                }
                if let Expression::Variable(name) = strip_parens(lhs) {
                    consts.remove(name);
                }
            } else {
                // 其它带副作用的表达式（自增等）：不改写，按写集合失效。
                let mut wrote = HashSet::new();
                block_writes(stmt, &mut wrote);
                for n in wrote {
                    consts.remove(&n);
                }
            }
        }
        Statement::Variable(v) => {
            if let Some(init) = &mut v.initializer {
                if !expr_has_assignment(init) {
                    substitute(init, consts);
                    fold_expr(init);
                }
            }
            if address_taken.contains(&v.name) {
                consts.remove(&v.name);
            } else if let Some(lit) = v
                .initializer
                .as_ref()
                .and_then(literal_of)
                .and_then(|lit| coerce_literal_for(&lit, &v.type_))
            {
                consts.insert(v.name.clone(), lit);
            } else {
                consts.remove(&v.name);
            }
        }
        Statement::Return(Some(e)) => {
            if !expr_has_assignment(e) {
                substitute(e, consts);
                fold_expr(e);
            }
        }
        Statement::If(i) => {
            if !expr_has_assignment(&i.condition) {
                substitute(&mut i.condition, consts);
                fold_expr(&mut i.condition);
            }
            let mut inner = consts.clone();
            fold_statement(&mut i.then_branch, &mut inner, address_taken, types);
            if let Some(e) = &mut i.else_branch {
                let mut inner2 = consts.clone();
                fold_statement(e, &mut inner2, address_taken, types);
            }
            let mut wrote = HashSet::new();
            block_writes(&i.then_branch, &mut wrote);
            if let Some(e) = &i.else_branch {
                block_writes(e, &mut wrote);
            }
            for n in wrote {
                consts.remove(&n);
            }
        }
        Statement::While(w) => {
            // 循环体重复执行：体内会写的变量在入口处不再等于外层常量，
            // 条件与体都必须按“未知初值”处理（体内顺序赋值仍可传播）。
            let mut wrote = HashSet::new();
            block_writes(&w.body, &mut wrote);
            let mut entry = consts.clone();
            for n in &wrote {
                entry.remove(n);
            }
            if !expr_has_assignment(&w.condition) {
                substitute(&mut w.condition, &entry);
                fold_expr(&mut w.condition);
            }
            let mut inner = entry;
            fold_statement(&mut w.body, &mut inner, address_taken, types);
            for n in &wrote {
                consts.remove(n);
            }
        }
        Statement::DoWhile(d) => {
            let mut wrote = HashSet::new();
            block_writes(&d.body, &mut wrote);
            let mut inner = consts.clone();
            for n in &wrote {
                inner.remove(n);
            }
            fold_statement(&mut d.body, &mut inner, address_taken, types);
            if !expr_has_assignment(&d.condition) {
                substitute(&mut d.condition, &inner);
                fold_expr(&mut d.condition);
            }
            for n in &wrote {
                consts.remove(n);
            }
        }
        Statement::For(f) => {
            if let Some(init) = &mut f.initializer {
                fold_statement(init, consts, address_taken, types);
            }
            let mut wrote = HashSet::new();
            block_writes(&f.body, &mut wrote);
            let mut inner = consts.clone();
            for n in &wrote {
                inner.remove(n);
            }
            if let Some(c) = &mut f.condition {
                if !expr_has_assignment(c) {
                    substitute(c, &inner);
                    fold_expr(c);
                }
            }
            if let Some(inc) = &mut f.increment {
                if !expr_has_assignment(inc) {
                    substitute(inc, &inner);
                    fold_expr(inc);
                }
            }
            fold_statement(&mut f.body, &mut inner, address_taken, types);
            for n in &wrote {
                consts.remove(n);
            }
        }
        Statement::Switch(s) => {
            if !expr_has_assignment(&s.expression) {
                substitute(&mut s.expression, consts);
                fold_expr(&mut s.expression);
            }
            // case 之间可能存在贯穿（fallthrough）：每个 case 都以“全部
            // case 写入后的未知值”为起点，避免把入口常量代进被前序 case
            // 改写过的变量。
            let mut wrote = HashSet::new();
            for c in &s.cases {
                block_writes(&c.body, &mut wrote);
            }
            if let Some(d) = &s.default {
                block_writes(d, &mut wrote);
            }
            let mut entry = consts.clone();
            for n in &wrote {
                entry.remove(n);
            }
            for c in &mut s.cases {
                if !expr_has_assignment(&c.value) {
                    substitute(&mut c.value, &entry);
                    fold_expr(&mut c.value);
                }
                let mut inner = entry.clone();
                fold_statement(&mut c.body, &mut inner, address_taken, types);
            }
            if let Some(d) = &mut s.default {
                let mut inner = entry.clone();
                fold_statement(d, &mut inner, address_taken, types);
            }
            for n in &wrote {
                consts.remove(n);
            }
        }
        Statement::Match(m) => {
            if !expr_has_assignment(&m.scrutinee) {
                substitute(&mut m.scrutinee, consts);
                fold_expr(&mut m.scrutinee);
            }
            for c in &mut m.cases {
                if let Some(g) = &mut c.guard {
                    if !expr_has_assignment(g) {
                        substitute(g, consts);
                        fold_expr(g);
                    }
                }
                let mut inner = consts.clone();
                fold_block(&mut c.body, &mut inner, address_taken, types);
            }
            let mut wrote = HashSet::new();
            block_writes(stmt, &mut wrote);
            for n in wrote {
                consts.remove(&n);
            }
        }
        Statement::Try(t) => {
            let mut wrote = HashSet::new();
            for s in &t.body.statements {
                block_writes(s, &mut wrote);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    block_writes(s, &mut wrote);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    block_writes(s, &mut wrote);
                }
            }
            let mut entry = consts.clone();
            for n in &wrote {
                entry.remove(n);
            }
            let mut inner = entry.clone();
            fold_block(&mut t.body, &mut inner, address_taken, types);
            for c in &mut t.catch_clauses {
                let mut inner = entry.clone();
                fold_block(&mut c.body, &mut inner, address_taken, types);
            }
            if let Some(f) = &mut t.finally_block {
                let mut inner = entry;
                fold_block(f, &mut inner, address_taken, types);
            }
            for n in &wrote {
                consts.remove(n);
            }
        }
        Statement::Compound(b) => {
            fold_block(b, consts, address_taken, types);
        }
        Statement::Label(_) | Statement::Goto(_) | Statement::Break | Statement::Continue => {
            // 跳转目标可能从其它路径到达，块内常量表不再可靠。
            consts.clear();
        }
        _ => {}
    }
}

fn update_binding(
    name: &str,
    rhs: &Expression,
    consts: &mut HashMap<String, Literal>,
    address_taken: &HashSet<String>,
    types: &HashMap<String, Type>,
) {
    if address_taken.contains(name) {
        consts.remove(name);
        return;
    }
    let coerced = literal_of(rhs).and_then(|lit| match types.get(name) {
        Some(ty) => coerce_literal_for(&lit, ty),
        // 无声明类型的 MIR 临时量：仅传播浮点字面量（浮点临时量在 IR 中
        // 就是 Double/Float；整数字面量可能是隐式转换的使用点语义）。
        None => match lit {
            Literal::Float(_) | Literal::Double(_) => Some(lit),
            _ => None,
        },
    });
    match coerced {
        Some(lit) => {
            consts.insert(name.to_string(), lit);
        }
        None => {
            consts.remove(name);
        }
    }
}

// ============================================================================
// 未用纯局部定义删除
// ============================================================================

/// 表达式是否可在删除其定义时安全丢弃（无调用、无赋值、无内存写入）。
fn expr_is_pure(e: &Expression) -> bool {
    match e {
        Expression::Literal(_) | Expression::Variable(_) | Expression::SizeOf(_) => true,
        Expression::Unary(op, a) => {
            !matches!(
                op,
                UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement
            ) && expr_is_pure(a)
        }
        Expression::Binary(_, a, b) | Expression::Index(a, b) => expr_is_pure(a) && expr_is_pure(b),
        Expression::Cast(_, a) | Expression::Parenthesized(a) => expr_is_pure(a),
        Expression::Member(a, _) => expr_is_pure(a),
        // PointerMember / Dereference / AddressOf / Call / 赋值可能触发内存
        // 访问或副作用，保守视为不纯。
        _ => false,
    }
}

/// 收集作为“被读取的值”出现的变量名（赋值目标的裸变量不算读取）。
fn collect_reads(stmt: &Statement, out: &mut HashSet<String>) {
    fn expr(e: &Expression, out: &mut HashSet<String>) {
        match e {
            Expression::Variable(n) => {
                out.insert(n.clone());
            }
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::Dereference(a)
            | Expression::AddressOf(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _)
            | Expression::SizeOfExpr(a) => expr(a, out),
            Expression::Assign(lhs, rhs) => {
                if let Expression::Variable(n) = strip_parens(lhs) {
                    // 直接写名字：不算读取；但左侧的下标/字段基址要算。
                    let _ = n;
                } else {
                    expr(lhs, out);
                }
                expr(rhs, out);
            }
            Expression::AssignOp(_, lhs, rhs) => {
                expr(lhs, out);
                expr(rhs, out);
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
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
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                for i in items {
                    init(i, out);
                }
            }
            _ => {}
        }
    }
    fn init(i: &Initializer, out: &mut HashSet<String>) {
        match i {
            Initializer::Expression(e) => expr(e, out),
            Initializer::List(items) => {
                for i in items {
                    init(i, out);
                }
            }
            Initializer::Named(_, i) | Initializer::Indexed(_, i) => init(i, out),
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
        Statement::If(i) => {
            expr(&i.condition, out);
            collect_reads(&i.then_branch, out);
            if let Some(e) = &i.else_branch {
                collect_reads(e, out);
            }
        }
        Statement::While(w) => {
            expr(&w.condition, out);
            collect_reads(&w.body, out);
        }
        Statement::DoWhile(d) => {
            collect_reads(&d.body, out);
            expr(&d.condition, out);
        }
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                collect_reads(init, out);
            }
            if let Some(c) = &f.condition {
                expr(c, out);
            }
            if let Some(inc) = &f.increment {
                expr(inc, out);
            }
            collect_reads(&f.body, out);
        }
        Statement::Switch(s) => {
            expr(&s.expression, out);
            for c in &s.cases {
                expr(&c.value, out);
                collect_reads(&c.body, out);
            }
            if let Some(d) = &s.default {
                collect_reads(d, out);
            }
        }
        Statement::Match(m) => {
            expr(&m.scrutinee, out);
            for c in &m.cases {
                if let Some(g) = &c.guard {
                    expr(g, out);
                }
                for s in &c.body.statements {
                    collect_reads(s, out);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                collect_reads(s, out);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    collect_reads(s, out);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    collect_reads(s, out);
                }
            }
        }
        Statement::Compound(b) => {
            for s in &b.statements {
                collect_reads(s, out);
            }
        }
        _ => {}
    }
}

fn collect_declared_locals(stmt: &Statement, out: &mut HashSet<String>) {
    match stmt {
        Statement::Variable(v) => {
            out.insert(v.name.clone());
        }
        Statement::Expression(Expression::Assign(lhs, _)) => {
            if let Expression::Variable(n) = strip_parens(lhs) {
                out.insert(n.clone());
            }
        }
        Statement::Expression(Expression::AssignOp(_, lhs, _)) => {
            if let Expression::Variable(n) = strip_parens(lhs) {
                out.insert(n.clone());
            }
        }
        _ => {}
    }
    match stmt {
        Statement::Compound(b) => {
            for s in &b.statements {
                collect_declared_locals(s, out);
            }
        }
        Statement::If(i) => {
            collect_declared_locals(&i.then_branch, out);
            if let Some(e) = &i.else_branch {
                collect_declared_locals(e, out);
            }
        }
        Statement::While(w) => collect_declared_locals(&w.body, out),
        Statement::DoWhile(d) => collect_declared_locals(&d.body, out),
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                collect_declared_locals(init, out);
            }
            collect_declared_locals(&f.body, out);
        }
        Statement::Switch(s) => {
            for c in &s.cases {
                collect_declared_locals(&c.body, out);
            }
            if let Some(d) = &s.default {
                collect_declared_locals(d, out);
            }
        }
        Statement::Match(m) => {
            for c in &m.cases {
                for s in &c.body.statements {
                    collect_declared_locals(s, out);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                collect_declared_locals(s, out);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    collect_declared_locals(s, out);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    collect_declared_locals(s, out);
                }
            }
        }
        _ => {}
    }
}

/// 删除从不被读取的纯局部定义（典型是常量传播后遗留的 `t = 1.0`）。
fn eliminate_unused_locals(
    func: &mut Function,
    address_taken: &HashSet<String>,
    globals: &HashSet<String>,
) {
    let mut declared = HashSet::new();
    for s in &func.body.statements {
        collect_declared_locals(s, &mut declared);
    }
    let params: HashSet<String> = func.parameters.iter().map(|p| p.name.clone()).collect();
    for name in &params {
        declared.remove(name);
    }
    for name in globals {
        declared.remove(name);
    }
    for name in address_taken {
        declared.remove(name);
    }
    loop {
        let mut reads = HashSet::new();
        for s in &func.body.statements {
            collect_reads(s, &mut reads);
        }
        let mutable = std::mem::take(&mut func.body.statements);
        let (kept, removed) = prune_block_vec(mutable, &declared, &reads);
        func.body.statements = kept;
        if !removed {
            break;
        }
    }
}

fn prune_block_vec(
    stmts: Vec<Statement>,
    declared: &HashSet<String>,
    reads: &HashSet<String>,
) -> (Vec<Statement>, bool) {
    let mut removed = false;
    let mut kept = Vec::with_capacity(stmts.len());
    for mut stmt in stmts {
        prune_nested(&mut stmt, declared, reads, &mut removed);
        let remove = match &stmt {
            Statement::Variable(v) => {
                declared.contains(&v.name)
                    && !reads.contains(&v.name)
                    && v.initializer.as_ref().is_none_or(expr_is_pure)
            }
            Statement::Expression(Expression::Assign(lhs, rhs)) => {
                matches!(strip_parens(lhs), Expression::Variable(n)
                    if declared.contains(n) && !reads.contains(n))
                    && expr_is_pure(rhs)
            }
            _ => false,
        };
        if remove {
            removed = true;
        } else {
            kept.push(stmt);
        }
    }
    (kept, removed)
}

fn prune_nested(
    stmt: &mut Statement,
    declared: &HashSet<String>,
    reads: &HashSet<String>,
    removed: &mut bool,
) {
    match stmt {
        Statement::Compound(b) => {
            let old = std::mem::take(&mut b.statements);
            let (kept, r) = prune_block_vec(old, declared, reads);
            b.statements = kept;
            *removed |= r;
        }
        Statement::If(i) => {
            prune_nested(&mut i.then_branch, declared, reads, removed);
            if let Some(e) = &mut i.else_branch {
                prune_nested(e, declared, reads, removed);
            }
        }
        Statement::While(w) => prune_nested(&mut w.body, declared, reads, removed),
        Statement::DoWhile(d) => prune_nested(&mut d.body, declared, reads, removed),
        Statement::For(f) => {
            if let Some(init) = &mut f.initializer {
                prune_nested(init, declared, reads, removed);
            }
            prune_nested(&mut f.body, declared, reads, removed);
        }
        Statement::Switch(s) => {
            for c in &mut s.cases {
                prune_nested(&mut c.body, declared, reads, removed);
            }
            if let Some(d) = &mut s.default {
                prune_nested(d, declared, reads, removed);
            }
        }
        Statement::Match(m) => {
            for c in &mut m.cases {
                let old = std::mem::take(&mut c.body.statements);
                let (kept, r) = prune_block_vec(old, declared, reads);
                c.body.statements = kept;
                *removed |= r;
            }
        }
        Statement::Try(t) => {
            let old = std::mem::take(&mut t.body.statements);
            let (kept, r) = prune_block_vec(old, declared, reads);
            t.body.statements = kept;
            *removed |= r;
            for c in &mut t.catch_clauses {
                let old = std::mem::take(&mut c.body.statements);
                let (kept, r) = prune_block_vec(old, declared, reads);
                c.body.statements = kept;
                *removed |= r;
            }
            if let Some(f) = &mut t.finally_block {
                let old = std::mem::take(&mut f.statements);
                let (kept, r) = prune_block_vec(old, declared, reads);
                f.statements = kept;
                *removed |= r;
            }
        }
        _ => {}
    }
}

// ============================================================================
// 测试
// ============================================================================

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Block, Function, Program, Statement, Type};

    fn float(n: f64) -> Expression {
        Expression::Literal(Literal::Double(n))
    }
    fn var(n: &str) -> Expression {
        Expression::Variable(n.to_string())
    }
    fn assign(name: &str, rhs: Expression) -> Statement {
        Statement::Expression(Expression::Assign(Box::new(var(name)), Box::new(rhs)))
    }
    fn decl(name: &str, ty: Type, rhs: Expression) -> Statement {
        Statement::Variable(crate::Variable {
            name: name.to_string(),
            type_: ty,
            initializer: Some(rhs),
            is_static: false,
            is_extern: false,
        })
    }

    fn global(name: &str, ty: Type, init: Expression) -> Declaration {
        Declaration::Global(crate::GlobalVar {
            name: name.to_string(),
            type_: ty,
            initializer: Some(init),
            is_static: true,
            extern_abi: None,
        })
    }

    fn run_fold(f: &mut Function) {
        let mut program = Program {
            declarations: vec![Declaration::Function(f.clone())],
        };
        fold_constants(&mut program);
        if let Declaration::Function(updated) = &program.declarations[0] {
            *f = updated.clone();
        }
    }

    #[test]
    fn propagates_constant_global_read() {
        let mut program = Program::new();
        program
            .declarations
            .push(Declaration::Global(crate::GlobalVar {
                name: "N".to_string(),
                type_: Type::Long,
                initializer: Some(Expression::Literal(Literal::Long(65536))),
                is_static: true,
                extern_abi: None,
            }));
        let mut f = Function::new("t", Type::Int);
        f.parameters.push(crate::Parameter {
            name: "i".to_string(),
            type_: Type::Int,
        });
        f.body
            .statements
            .push(Statement::Return(Some(Expression::Binary(
                BinaryOp::LessThan,
                Box::new(var("i")),
                Box::new(var("N")),
            ))));
        program.add(Declaration::Function(f));
        propagate_constant_globals(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("Literal(Long(65536))"), "{text}");
        assert!(!text.contains("Variable(\"N\")"), "{text}");
    }

    #[test]
    fn does_not_propagate_written_global() {
        let mut program = Program::new();
        program
            .declarations
            .push(Declaration::Global(crate::GlobalVar {
                name: "N".to_string(),
                type_: Type::Long,
                initializer: Some(Expression::Literal(Literal::Long(65536))),
                is_static: true,
                extern_abi: None,
            }));
        let mut f = Function::new("t", Type::Int);
        f.body
            .statements
            .push(assign("N", Expression::Literal(Literal::Long(1))));
        f.body.statements.push(Statement::Return(Some(var("N"))));
        program.add(Declaration::Function(f));
        propagate_constant_globals(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("Variable(\"N\")"), "{text}");
    }

    #[test]
    fn does_not_propagate_reference_taken_global() {
        // `&N` 取的是地址：全局不能替换成字面量，否则生成 `&(65536)`。
        let mut program = Program::new();
        program.declarations.push(global(
            "N",
            Type::Long,
            Expression::Literal(Literal::Long(65536)),
        ));
        let mut f = Function::new("t", Type::Int);
        f.body
            .statements
            .push(Statement::Expression(Expression::Call(
                Box::new(var("poke")),
                vec![Expression::Unary(UnaryOp::Reference, Box::new(var("N")))],
            )));
        f.body.statements.push(Statement::Return(Some(var("N"))));
        program.add(Declaration::Function(f));
        propagate_constant_globals(&mut program);
        let text = format!("{:?}", program.declarations[1]);
        assert!(
            text.contains("Unary(Reference, Variable(\"N\"))"),
            "取地址操作数被全局常量替换了: {text}"
        );
    }

    #[test]
    fn does_not_propagate_into_shadowing_local() {
        let mut program = Program::new();
        program
            .declarations
            .push(Declaration::Global(crate::GlobalVar {
                name: "N".to_string(),
                type_: Type::Long,
                initializer: Some(Expression::Literal(Literal::Long(65536))),
                is_static: true,
                extern_abi: None,
            }));
        let mut f = Function::new("t", Type::Int);
        f.body.statements.push(decl(
            "N",
            Type::Int,
            Expression::Literal(Literal::Integer(7)),
        ));
        f.body.statements.push(Statement::Return(Some(var("N"))));
        program.add(Declaration::Function(f));
        propagate_constant_globals(&mut program);
        let Declaration::Function(f) = &program.declarations[1] else {
            panic!("expected function");
        };
        let text = format!("{:?}", f.body);
        assert!(text.contains("Variable(\"N\")"), "{text}");
        assert!(!text.contains("Literal(Long(65536))"), "{text}");
    }

    #[test]
    fn propagates_expression_initialized_global() {
        // `const SLOTS = 1 << 20`：初始化器是常量表达式而非字面量。
        let mut program = Program::new();
        program.declarations.push(global(
            "SLOTS",
            Type::Long,
            Expression::Binary(
                BinaryOp::LeftShift,
                Box::new(Expression::Literal(Literal::Integer(1))),
                Box::new(Expression::Literal(Literal::Integer(20))),
            ),
        ));
        let mut f = Function::new("t", Type::Int);
        f.parameters.push(crate::Parameter {
            name: "i".to_string(),
            type_: Type::Int,
        });
        f.body
            .statements
            .push(Statement::Return(Some(Expression::Binary(
                BinaryOp::LessThan,
                Box::new(var("i")),
                Box::new(Expression::Binary(
                    BinaryOp::BitAnd,
                    Box::new(var("i")),
                    Box::new(Expression::Binary(
                        BinaryOp::Subtract,
                        Box::new(var("SLOTS")),
                        Box::new(Expression::Literal(Literal::Integer(1))),
                    )),
                )),
            ))));
        program.add(Declaration::Function(f));
        propagate_constant_globals(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("Literal(Long(1048576))"), "{text}");
        assert!(!text.contains("Variable(\"SLOTS\")"), "{text}");
    }

    #[test]
    fn propagates_global_through_constant_dependency() {
        // KEYS_PER_CLIP = TRACKS * KEYS，两个输入都是常量全局。
        let mut program = Program::new();
        program.declarations.push(global(
            "TRACKS",
            Type::Long,
            Expression::Literal(Literal::Long(8)),
        ));
        program.declarations.push(global(
            "KEYS",
            Type::Long,
            Expression::Literal(Literal::Long(48)),
        ));
        program.declarations.push(global(
            "KEYS_PER_CLIP",
            Type::Long,
            Expression::Binary(
                BinaryOp::Multiply,
                Box::new(var("TRACKS")),
                Box::new(var("KEYS")),
            ),
        ));
        let mut f = Function::new("t", Type::Int);
        f.body
            .statements
            .push(Statement::Return(Some(var("KEYS_PER_CLIP"))));
        program.add(Declaration::Function(f));
        propagate_constant_globals(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("Literal(Long(384))"), "{text}");
        assert!(!text.contains("Variable(\"KEYS_PER_CLIP\")"), "{text}");
    }

    #[test]
    fn does_not_propagate_dependency_on_written_global() {
        // B = A * 2，但 A 在函数里被写入：A、B 都不是常量。
        let mut program = Program::new();
        program.declarations.push(global(
            "A",
            Type::Long,
            Expression::Literal(Literal::Long(5)),
        ));
        program.declarations.push(global(
            "B",
            Type::Long,
            Expression::Binary(
                BinaryOp::Multiply,
                Box::new(var("A")),
                Box::new(Expression::Literal(Literal::Integer(2))),
            ),
        ));
        let mut f = Function::new("t", Type::Int);
        f.body
            .statements
            .push(assign("A", Expression::Literal(Literal::Long(7))));
        f.body.statements.push(Statement::Return(Some(var("B"))));
        program.add(Declaration::Function(f));
        propagate_constant_globals(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("Variable(\"B\")"), "{text}");
        assert!(!text.contains("Literal(Long(10))"), "{text}");
    }

    #[test]
    fn folds_integer_literal_subtraction() {
        // `0 - 1`（负数常量在源码中的常见写法）折叠为 -1L。
        let mut f = Function::new("t", Type::Long);
        f.body = Block {
            statements: vec![Statement::Return(Some(Expression::Binary(
                BinaryOp::Subtract,
                Box::new(Expression::Literal(Literal::Integer(0))),
                Box::new(Expression::Literal(Literal::Integer(1))),
            )))],
        };
        run_fold(&mut f);
        let Statement::Return(Some(Expression::Literal(Literal::Long(v)))) = &f.body.statements[0]
        else {
            panic!("expected folded value: {:?}", f.body.statements);
        };
        assert_eq!(*v, -1);
    }

    #[test]
    fn folds_integer_literal_shift_and_logic() {
        let mut f = Function::new("t", Type::Long);
        f.body = Block {
            statements: vec![Statement::Return(Some(Expression::Binary(
                BinaryOp::BitOr,
                Box::new(Expression::Literal(Literal::Long(4))),
                Box::new(Expression::Binary(
                    BinaryOp::LeftShift,
                    Box::new(Expression::Literal(Literal::Long(1))),
                    Box::new(Expression::Literal(Literal::Long(5))),
                )),
            )))],
        };
        run_fold(&mut f);
        let Statement::Return(Some(Expression::Literal(Literal::Long(v)))) = &f.body.statements[0]
        else {
            panic!("expected folded value: {:?}", f.body.statements);
        };
        assert_eq!(*v, 36);
    }

    #[test]
    fn folds_mixed_int_float_literal_division() {
        // `0.25 / SUBSTEPS` 经全局常量传播后是 `0.25 / 4`：按 C 的 usual
        // arithmetic conversions 折叠为单个 Double 字面量。
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![Statement::Return(Some(Expression::Binary(
                BinaryOp::Divide,
                Box::new(float(0.25)),
                Box::new(Expression::Literal(Literal::Long(4))),
            )))],
        };
        run_fold(&mut f);
        let Statement::Return(Some(Expression::Literal(Literal::Double(v)))) =
            &f.body.statements[0]
        else {
            panic!("expected folded value: {:?}", f.body.statements);
        };
        assert_eq!(*v, 0.0625);
    }

    #[test]
    fn keeps_mixed_float_f32_int_fold_out_of_precision_loss() {
        // Float（f32）与整数字面量的混合不折叠：转换可能舍入。
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![Statement::Return(Some(Expression::Binary(
                BinaryOp::Divide,
                Box::new(Expression::Literal(Literal::Float(0.25))),
                Box::new(Expression::Literal(Literal::Integer(3))),
            )))],
        };
        run_fold(&mut f);
        let text = format!("{:?}", f.body);
        assert!(text.contains("Divide"), "{text}");
    }

    #[test]
    fn folds_float_literal_product() {
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![
                decl("x", Type::Double, float(9.8)),
                assign(
                    "y",
                    Expression::Binary(
                        BinaryOp::Multiply,
                        Box::new(var("x")),
                        Box::new(float(0.01)),
                    ),
                ),
                Statement::Return(Some(var("y"))),
            ],
        };
        run_fold(&mut f);
        // x is constant-propagated, then 9.8 * 0.01 folds to one literal; the
        // now-dead definitions are removed.
        let Statement::Return(Some(Expression::Literal(Literal::Double(v)))) =
            &f.body.statements[0]
        else {
            panic!("expected folded return: {:?}", f.body.statements);
        };
        assert_eq!(*v, 9.8 * 0.01);
    }

    #[test]
    fn folds_subtract_of_literal_expression() {
        let mut f = Function::new("t", Type::Double);
        let expr = Expression::Binary(
            BinaryOp::Subtract,
            Box::new(float(0.0)),
            Box::new(Expression::Binary(
                BinaryOp::Multiply,
                Box::new(float(9.8)),
                Box::new(float(0.01)),
            )),
        );
        f.body = Block {
            statements: vec![Statement::Return(Some(expr))],
        };
        run_fold(&mut f);
        let Statement::Return(Some(Expression::Literal(Literal::Double(v)))) =
            &f.body.statements[0]
        else {
            panic!("expected folded value");
        };
        assert_eq!(*v, 0.0 - 9.8 * 0.01);
    }

    #[test]
    fn folds_multiply_by_one_but_not_add_zero() {
        let mut f = Function::new("t", Type::Double);
        // A parameter is not constant, so `x + 0.0` must survive.
        f.parameters.push(crate::Parameter {
            name: "x".to_string(),
            type_: Type::Double,
        });
        f.body = Block {
            statements: vec![
                assign(
                    "a",
                    Expression::Binary(
                        BinaryOp::Multiply,
                        Box::new(float(1.0)),
                        Box::new(var("x")),
                    ),
                ),
                assign(
                    "b",
                    Expression::Binary(BinaryOp::Add, Box::new(var("x")), Box::new(float(0.0))),
                ),
                Statement::Return(Some(Expression::Binary(
                    BinaryOp::Add,
                    Box::new(var("a")),
                    Box::new(var("b")),
                ))),
            ],
        };
        run_fold(&mut f);
        let text = format!("{:?}", f.body);
        assert!(
            !text.contains("Multiply"),
            "1.0 * x should fold away: {text}"
        );
        assert!(text.contains("Add"), "x + 0.0 must not be folded: {text}");
    }

    #[test]
    fn propagates_constant_through_loop_body_without_escaping() {
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![
                decl("w", Type::Double, float(0.5)),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: Box::new(Statement::Compound(Block {
                        statements: vec![assign(
                            "y",
                            Expression::Binary(
                                BinaryOp::Multiply,
                                Box::new(var("w")),
                                Box::new(float(2.0)),
                            ),
                        )],
                    })),
                }),
                Statement::Return(Some(var("y"))),
            ],
        };
        run_fold(&mut f);
        // `w` is never written in the loop, so the body read uses the entry
        // constant and 0.5 * 2.0 folds to 1.0. `y` is written by the loop, so
        // the return after it stays a variable read.
        let text = format!("{:?}", f.body);
        assert!(text.contains("Literal(Double(1.0))"), "{text}");
        assert!(text.contains("Return(Some(Variable(\"y\")))"), "{text}");
    }

    #[test]
    fn loop_carried_variable_is_not_substituted() {
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![
                decl("acc", Type::Double, float(0.0)),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Binary(
                        BinaryOp::LessThan,
                        Box::new(var("acc")),
                        Box::new(float(10.0)),
                    ),
                    body: Box::new(assign(
                        "acc",
                        Expression::Binary(
                            BinaryOp::Add,
                            Box::new(var("acc")),
                            Box::new(float(1.0)),
                        ),
                    )),
                }),
                Statement::Return(Some(var("acc"))),
            ],
        };
        run_fold(&mut f);
        // The accumulator is written by the loop, so neither the condition nor
        // the body may read the entry constant 0.0 (which would make every
        // iteration restart from zero).
        let text = format!("{:?}", f.body);
        assert!(
            text.contains("Variable(\"acc\") + Literal(Double(1.0))")
                || text.contains("Variable(\"acc\")"),
            "{text}"
        );
        assert!(
            !text.contains("Literal(Double(0.0)) + Literal(Double(1.0))"),
            "{text}"
        );
    }

    #[test]
    fn removes_unused_pure_definition() {
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![
                decl("dead", Type::Double, float(1.0)),
                Statement::Return(Some(float(0.0))),
            ],
        };
        run_fold(&mut f);
        assert_eq!(f.body.statements.len(), 1, "{:?}", f.body.statements);
    }

    #[test]
    fn keeps_definition_read_in_loop() {
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![
                decl("acc", Type::Double, float(0.0)),
                Statement::While(crate::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: Box::new(assign(
                        "acc",
                        Expression::Binary(
                            BinaryOp::Add,
                            Box::new(var("acc")),
                            Box::new(float(1.0)),
                        ),
                    )),
                }),
                Statement::Return(Some(var("acc"))),
            ],
        };
        run_fold(&mut f);
        assert_eq!(f.body.statements.len(), 3, "{:?}", f.body.statements);
    }

    #[test]
    fn keeps_assignment_with_call_even_if_unread() {
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![
                assign(
                    "dead",
                    Expression::Call(Box::new(var("f")), vec![float(1.0)]),
                ),
                Statement::Return(Some(float(0.0))),
            ],
        };
        run_fold(&mut f);
        assert_eq!(f.body.statements.len(), 2, "{:?}", f.body.statements);
    }

    #[test]
    fn keeps_address_taken_definition() {
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![
                decl("x", Type::Double, float(1.0)),
                Statement::Expression(Expression::Call(
                    Box::new(var("poke")),
                    vec![Expression::AddressOf(Box::new(var("x")))],
                )),
                Statement::Return(Some(float(0.0))),
            ],
        };
        run_fold(&mut f);
        assert_eq!(f.body.statements.len(), 3, "{:?}", f.body.statements);
    }

    #[test]
    fn keeps_reference_unary_definition() {
        // MIR 裸指针下降出来的是 `Unary(Reference, Variable)` 而不是
        // `AddressOf`：折叠必须同样把它当取地址处理，否则会生成 `&(1.0)`
        // 这样的非法表达式（benchmark 的 `&capacity` 曾如此）。
        let mut f = Function::new("t", Type::Double);
        f.body = Block {
            statements: vec![
                decl("x", Type::Double, float(1.0)),
                Statement::Expression(Expression::Call(
                    Box::new(var("poke")),
                    vec![Expression::Unary(UnaryOp::Reference, Box::new(var("x")))],
                )),
                Statement::Return(Some(float(0.0))),
            ],
        };
        run_fold(&mut f);
        assert_eq!(f.body.statements.len(), 3, "{:?}", f.body.statements);
        let text = format!("{:?}", f.body);
        assert!(
            text.contains("Unary(Reference, Variable(\"x\"))"),
            "取地址操作数被常量替换了: {text}"
        );
    }
}
