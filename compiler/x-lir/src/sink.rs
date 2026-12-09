//! 纯计算下沉（sink pure computations into the branch that uses them）
//!
//! MIR 降低后的块里常见“先在直线代码里算出若干临时量，随后只在某个
//! `if` 分支里使用”的形状。若临时量的定义是纯的（无可见副作用、不可
//! 观察地不陷阱），且它的全部读取都在同一个分支内，就可以把定义下沉到
//! 分支开头：
//!
//! ```text
//! t49 = 1 / mass[a]            if (vn < 0.0) {
//! t50 = 1 / mass[b]        →     t49 = 1 / mass[a]
//! vn = ...                       t50 = 1 / mass[b]
//! if (vn < 0.0) { use ... }      ... use ...
//!                              }
//! ```
//!
//! 分支不执行时省掉这些计算。接触求解循环里就是两个倒数除法紧跟一个
//! “速度沿法线方向为负”的分支，常路径上白算占约 15% 的时间；C/LLVM
//! 也会把这类纯计算沉进分支。变换只依赖 IR 形状，不做函数名/程序特判。
//!
//! 安全条件：
//!
//! * 目标量在本函数只写一次、从未取地址、是非 static/extern 的标量局部
//!   量（参数除外），且它的**全部**读取都落在选定的那个分支里。
//! * 定义右值是纯表达式：字面量、变量、算术/比较/位运算、类型转换、
//!   取地址、内存读，以及白名单纯内建（`sqrt`、`fabs`、`strlen`、
//!   `x_str_char_at`、`x_list_len`、`x_list_get_*`（含检查式）；
//!   被用户函数同名遮蔽时不视为纯）。不含赋值、自增自减、未知调用、
//!   聚合构造。
//! * 从定义到 `if` 之间的语句不得改变右值读到的值：对操作数变量的任何
//!   赋值都拒绝；允许纯赋值/纯表达式语句、无 payload else 的纯条件
//!   `if`（分支内递归适用同一规则）与 `compound`。右值读内存时，中间
//!   写入的目标必须是非取地址的标量局部量（指针无法别名），非变量目标
//!   （字段/元素/解引用）的写入一律拒绝。
//! * 下沉语句按原顺序插入分支开头——分支自己的写入都发生在其后，
//!   与原序一致。
//! * 函数内没有 `goto`/`label`（避免从标签跳进下沉区域、绕过定义）。
//!
//! 检查式列表读取在不执行的分支里被跳过：越界访问在原程序里会报错，
//! 但读取结果本来也只在那个分支里使用，这一点与 C 编译器把普通 load
//! 移入分支的处理一致。

use crate::{
    Block, Declaration, Expression, Function, Initializer, Program, Statement, Type, UnaryOp,
};
use std::collections::{HashMap, HashSet};

/// 对每个函数执行一次纯计算下沉。
pub fn sink_pure_into_branch(program: &mut Program) {
    let defined: HashSet<String> = program
        .declarations
        .iter()
        .filter_map(|d| match d {
            Declaration::Function(f) => Some(f.name.clone()),
            _ => None,
        })
        .collect();
    for decl in &mut program.declarations {
        if let Declaration::Function(func) = decl {
            sink_in_function(func, &defined);
        }
    }
}

#[derive(Default)]
pub(crate) struct FnFacts {
    /// 非 static/extern 的标量局部量声明类型。
    pub(crate) local_types: HashMap<String, Type>,
    pub(crate) params: HashSet<String>,
    pub(crate) writes: HashMap<String, usize>,
    pub(crate) reads: HashMap<String, usize>,
    pub(crate) address_taken: HashSet<String>,
    pub(crate) has_goto: bool,
}

/// 收集函数级读写/取地址事实（供下沉与循环标志化简共用）。
pub(crate) fn collect_fn_facts(func: &Function) -> FnFacts {
    let mut facts = FnFacts::default();
    for p in &func.parameters {
        facts.params.insert(p.name.clone());
        facts.local_types.insert(p.name.clone(), p.type_.clone());
    }
    scan_block(&func.body, &mut facts);
    facts
}

fn sink_in_function(func: &mut Function, defined: &HashSet<String>) {
    let facts = collect_fn_facts(func);
    if facts.has_goto {
        return;
    }
    sink_block(&mut func.body, &facts, defined);
}

// ============================================================================
// 函数级事实收集
// ============================================================================

fn scan_block(block: &Block, facts: &mut FnFacts) {
    for stmt in &block.statements {
        scan_stmt(stmt, facts);
    }
}

fn scan_stmt(stmt: &Statement, facts: &mut FnFacts) {
    match stmt {
        Statement::Expression(e) => scan_expr(e, facts),
        Statement::Declaration(_) => {}
        Statement::Variable(v) => {
            if !v.is_static && !v.is_extern {
                facts.local_types.insert(v.name.clone(), v.type_.clone());
            }
            if let Some(init) = &v.initializer {
                *facts.writes.entry(v.name.clone()).or_default() += 1;
                scan_expr(init, facts);
            }
        }
        Statement::If(i) => {
            scan_expr(&i.condition, facts);
            scan_stmt(&i.then_branch, facts);
            if let Some(e) = &i.else_branch {
                scan_stmt(e, facts);
            }
        }
        Statement::While(w) => {
            scan_expr(&w.condition, facts);
            scan_stmt(&w.body, facts);
        }
        Statement::DoWhile(d) => {
            scan_stmt(&d.body, facts);
            scan_expr(&d.condition, facts);
        }
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                scan_stmt(init, facts);
            }
            if let Some(cond) = &f.condition {
                scan_expr(cond, facts);
            }
            if let Some(inc) = &f.increment {
                scan_expr(inc, facts);
            }
            scan_stmt(&f.body, facts);
        }
        Statement::Switch(s) => {
            scan_expr(&s.expression, facts);
            for case in &s.cases {
                scan_expr(&case.value, facts);
                scan_stmt(&case.body, facts);
            }
            if let Some(d) = &s.default {
                scan_stmt(d, facts);
            }
        }
        Statement::Match(m) => {
            scan_expr(&m.scrutinee, facts);
            for case in &m.cases {
                if let Some(guard) = &case.guard {
                    scan_expr(guard, facts);
                }
                scan_block(&case.body, facts);
            }
        }
        Statement::Try(t) => {
            scan_block(&t.body, facts);
            for catch in &t.catch_clauses {
                scan_block(&catch.body, facts);
            }
            if let Some(finally) = &t.finally_block {
                scan_block(finally, facts);
            }
        }
        Statement::Return(Some(e)) => scan_expr(e, facts),
        Statement::Goto(_) | Statement::Label(_) => facts.has_goto = true,
        Statement::Compound(b) => scan_block(b, facts),
        _ => {}
    }
}

fn scan_expr(e: &Expression, facts: &mut FnFacts) {
    match e {
        Expression::Literal(_) => {}
        Expression::Variable(n) => {
            *facts.reads.entry(n.clone()).or_default() += 1;
        }
        Expression::Assign(lhs, rhs) => {
            scan_target(lhs, facts);
            scan_expr(rhs, facts);
        }
        Expression::AssignOp(_, lhs, rhs) => {
            // 复合赋值既读又写目标。
            scan_expr(lhs, facts);
            scan_target(lhs, facts);
            scan_expr(rhs, facts);
        }
        Expression::Unary(op, a) => {
            if matches!(
                op,
                UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement
            ) {
                scan_expr(a, facts);
                scan_target(a, facts);
            } else {
                if matches!(op, UnaryOp::Reference | UnaryOp::MutableReference) {
                    if let Expression::Variable(n) = strip_parens(a) {
                        facts.address_taken.insert(n.clone());
                    }
                }
                scan_expr(a, facts);
            }
        }
        Expression::AddressOf(inner) => {
            if let Expression::Variable(n) = strip_parens(inner) {
                facts.address_taken.insert(n.clone());
            }
            scan_expr(inner, facts);
        }
        Expression::Binary(_, a, b) => {
            scan_expr(a, facts);
            scan_expr(b, facts);
        }
        Expression::Ternary(a, b, c) => {
            scan_expr(a, facts);
            scan_expr(b, facts);
            scan_expr(c, facts);
        }
        Expression::Call(f, args) => {
            scan_expr(f, facts);
            for a in args {
                scan_expr(a, facts);
            }
        }
        Expression::Index(a, b) => {
            scan_expr(a, facts);
            scan_expr(b, facts);
        }
        Expression::Member(o, _) | Expression::PointerMember(o, _) => scan_expr(o, facts),
        Expression::Dereference(a) | Expression::Cast(_, a) | Expression::SizeOfExpr(a) => {
            scan_expr(a, facts)
        }
        Expression::SizeOf(_) | Expression::AlignOf(_) => {}
        Expression::Comma(items) => {
            for item in items {
                scan_expr(item, facts);
            }
        }
        Expression::Parenthesized(a) => scan_expr(a, facts),
        Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
            for item in items {
                scan_init(item, facts);
            }
        }
    }
}

fn scan_init(init: &Initializer, facts: &mut FnFacts) {
    match init {
        Initializer::Expression(e) => scan_expr(e, facts),
        Initializer::List(items) => {
            for item in items {
                scan_init(item, facts);
            }
        }
        Initializer::Named(_, inner) => scan_init(inner, facts),
        Initializer::Indexed(idx, inner) => {
            scan_expr(idx, facts);
            scan_init(inner, facts);
        }
    }
}

/// 赋值目标：普通变量记一次写入；字段/解引用/下标只扫描读取的子表达式。
fn scan_target(e: &Expression, facts: &mut FnFacts) {
    match strip_parens(e) {
        Expression::Variable(n) => {
            *facts.writes.entry(n.clone()).or_default() += 1;
        }
        Expression::Member(o, _) | Expression::PointerMember(o, _) | Expression::Dereference(o) => {
            scan_expr(o, facts)
        }
        Expression::Index(a, b) => {
            scan_expr(a, facts);
            scan_expr(b, facts);
        }
        Expression::Cast(_, inner) => scan_target(inner, facts),
        other => scan_expr(other, facts),
    }
}

// ============================================================================
// 块级变换
// ============================================================================

fn sink_block(block: &mut Block, facts: &FnFacts, defined: &HashSet<String>) {
    let mut k = 0;
    while k < block.statements.len() {
        if matches!(&block.statements[k], Statement::If(_)) {
            k = sink_before_if(&mut block.statements, k, facts, defined);
        }
        sink_stmt(&mut block.statements[k], facts, defined);
        k += 1;
    }
}

fn sink_stmt(stmt: &mut Statement, facts: &FnFacts, defined: &HashSet<String>) {
    match stmt {
        Statement::If(i) => {
            sink_stmt(&mut i.then_branch, facts, defined);
            if let Some(e) = &mut i.else_branch {
                sink_stmt(e, facts, defined);
            }
        }
        Statement::While(w) => sink_stmt(&mut w.body, facts, defined),
        Statement::DoWhile(d) => sink_stmt(&mut d.body, facts, defined),
        Statement::For(f) => {
            if let Some(init) = &mut f.initializer {
                sink_stmt(init, facts, defined);
            }
            sink_stmt(&mut f.body, facts, defined);
        }
        Statement::Switch(s) => {
            for case in &mut s.cases {
                sink_stmt(&mut case.body, facts, defined);
            }
            if let Some(d) = &mut s.default {
                sink_stmt(d, facts, defined);
            }
        }
        Statement::Match(m) => {
            for case in &mut m.cases {
                sink_block(&mut case.body, facts, defined);
            }
        }
        Statement::Try(t) => {
            sink_block(&mut t.body, facts, defined);
            for catch in &mut t.catch_clauses {
                sink_block(&mut catch.body, facts, defined);
            }
            if let Some(finally) = &mut t.finally_block {
                sink_block(finally, facts, defined);
            }
        }
        Statement::Compound(b) => sink_block(b, facts, defined),
        _ => {}
    }
}

/// 处理 `stmts[k]` 处的 `if`：把前面只在该分支里使用的纯定义下沉进去。
/// 返回 `if` 的新下标（下沉会删掉它前面的语句）。
fn sink_before_if(
    stmts: &mut Vec<Statement>,
    mut k: usize,
    facts: &FnFacts,
    defined: &HashSet<String>,
) -> usize {
    let (then_reads, else_reads, cond_ok) = {
        let Statement::If(if_stmt) = &stmts[k] else {
            return k;
        };
        (
            count_reads_stmt(&if_stmt.then_branch),
            if_stmt.else_branch.as_deref().map(count_reads_stmt),
            expr_sink_pure(&if_stmt.condition, defined),
        )
    };
    if !cond_ok {
        return k;
    }
    // 从 if 往前找：无害赋值与“不改变右值输入的分支”都可以跨过，候选
    // 定义满足条件就移入分支（典型是逐个轴的点积只在该轴分支里用到）。
    let mut s = k;
    while s > 0 {
        s -= 1;
        let candidate = match &stmts[s] {
            Statement::Expression(Expression::Assign(lhs, rhs)) => match strip_parens(lhs) {
                Expression::Variable(name)
                    if facts.local_types.get(name).is_some_and(is_sinkable_scalar)
                        && !facts.params.contains(name)
                        && !facts.address_taken.contains(name)
                        && facts.writes.get(name).copied().unwrap_or(0) == 1
                        && facts.reads.get(name).copied().unwrap_or(0) > 0 =>
                {
                    Some((name.clone(), (**rhs).clone()))
                }
                _ => None,
            },
            _ => None,
        };
        if let Some((name, rhs)) = candidate {
            let Statement::If(if_stmt) = &stmts[k] else {
                return k;
            };
            if let Some(into_then) = try_sink_candidate(
                &name,
                &rhs,
                &stmts[s + 1..k],
                &if_stmt.condition,
                &then_reads,
                else_reads.as_ref(),
                facts,
                defined,
            ) {
                let def = stmts.remove(s);
                k -= 1;
                let Statement::If(if_stmt) = &mut stmts[k] else {
                    return k;
                };
                let branch = if into_then {
                    &mut if_stmt.then_branch
                } else {
                    match &mut if_stmt.else_branch {
                        Some(e) => e,
                        None => return k,
                    }
                };
                insert_branch_front(branch, def);
                continue;
            }
        }
    }
    k
}

#[allow(clippy::too_many_arguments)]
fn try_sink_candidate(
    name: &str,
    rhs: &Expression,
    between: &[Statement],
    condition: &Expression,
    then_reads: &HashMap<String, usize>,
    else_reads: Option<&HashMap<String, usize>>,
    facts: &FnFacts,
    defined: &HashSet<String>,
) -> Option<bool> {
    if facts.params.contains(name) {
        return None;
    }
    let ty = facts.local_types.get(name)?;
    if !is_sinkable_scalar(ty) {
        return None;
    }
    if facts.address_taken.contains(name) {
        return None;
    }
    if facts.writes.get(name).copied().unwrap_or(0) != 1 {
        return None;
    }
    if !expr_sink_pure(rhs, defined) || !expr_sink_pure(condition, defined) {
        return None;
    }
    let total = *facts.reads.get(name)?;
    let in_then = then_reads.get(name).copied().unwrap_or(0);
    let in_else = else_reads
        .and_then(|m| m.get(name).copied())
        .unwrap_or(0);
    let into_then = if in_then == total && in_else == 0 && in_then > 0 {
        true
    } else if in_else == total && in_then == 0 && in_else > 0 {
        false
    } else {
        return None;
    };
    // 定义右值读到的变量与内存位置在中间语句里都必须保持不变，否则
    // 下沉后求值会读到不同的值。中间语句可以是纯赋值，也可以是条件分支
    // （其内部同样要求不写右值输入），这样逐轴/逐分支用到的计算能被
    // 推进各自的分支，未走到的分支完全不求值。
    let mut operands = HashMap::new();
    count_reads_expr(rhs, &mut operands);
    let rhs_reads_memory = expr_reads_memory(rhs);
    let any_operand_address_taken = operands.keys().any(|n| facts.address_taken.contains(n));
    for stmt in between {
        if !between_ok(
            stmt,
            &operands,
            rhs_reads_memory,
            any_operand_address_taken,
            facts,
            defined,
        ) {
            return None;
        }
    }
    Some(into_then)
}

/// 下沉定义与目标分支之间的语句能否跨越：只要它不改变右值读到的变量
/// 与内存状态，求值推迟到分支入口得到的值就不变。允许纯赋值与不写
/// 右值输入的分支语句；循环/跳转/未知声明保守阻断。
fn between_ok(
    stmt: &Statement,
    operands: &HashMap<String, usize>,
    rhs_reads_memory: bool,
    any_operand_address_taken: bool,
    facts: &FnFacts,
    defined: &HashSet<String>,
) -> bool {
    match stmt {
        Statement::Empty | Statement::Break | Statement::Continue => true,
        Statement::Return(None) => true,
        Statement::Return(Some(e)) => expr_sink_pure(e, defined),
        Statement::Expression(Expression::Assign(lhs, rhs)) => {
            if !expr_sink_pure(rhs, defined) {
                return false;
            }
            match strip_parens(lhs) {
                Expression::Variable(name) => {
                    if operands.contains_key(name) {
                        return false;
                    }
                    if rhs_reads_memory {
                        // 右值读内存时，中间只能写指针无法别名的标量局部量。
                        facts
                            .local_types
                            .get(name)
                            .is_some_and(is_sinkable_scalar)
                            && !facts.address_taken.contains(name)
                    } else {
                        true
                    }
                }
                // 内存写入：右值不读内存且没有取地址操作数时才可能无别名。
                other => {
                    !rhs_reads_memory
                        && !any_operand_address_taken
                        && expr_sink_pure(other, defined)
                }
            }
        }
        Statement::Expression(e) => expr_sink_pure(e, defined),
        Statement::Variable(v) => {
            if operands.contains_key(&v.name) {
                return false;
            }
            if rhs_reads_memory && !is_sinkable_scalar(&v.type_) {
                return false;
            }
            v.initializer
                .as_ref()
                .is_none_or(|e| expr_sink_pure(e, defined))
        }
        Statement::If(i) => {
            expr_sink_pure(&i.condition, defined)
                && between_ok(
                    &i.then_branch,
                    operands,
                    rhs_reads_memory,
                    any_operand_address_taken,
                    facts,
                    defined,
                )
                && i.else_branch.as_ref().is_none_or(|e| {
                    between_ok(
                        e,
                        operands,
                        rhs_reads_memory,
                        any_operand_address_taken,
                        facts,
                        defined,
                    )
                })
        }
        Statement::Compound(b) => b.statements.iter().all(|s| {
            between_ok(
                s,
                operands,
                rhs_reads_memory,
                any_operand_address_taken,
                facts,
                defined,
            )
        }),
        _ => false,
    }
}

/// 分支开头插入定义；分支不是块时包成块，保持原语句在定义之后。
fn insert_branch_front(branch: &mut Statement, def: Statement) {
    match branch {
        Statement::Compound(b) => b.statements.insert(0, def),
        other => {
            let old = std::mem::replace(other, Statement::Empty);
            *other = Statement::Compound(Block {
                statements: vec![def, old],
            });
        }
    }
}

// ============================================================================
// 纯/无害判定与读写集合
// ============================================================================

/// 右值是否可以安全地推迟到分支入口求值：无赋值/自增自减/未知调用，
/// 内存读与白名单纯内建允许。
fn expr_sink_pure(e: &Expression, defined: &HashSet<String>) -> bool {
    match e {
        Expression::Literal(_) | Expression::Variable(_) => true,
        Expression::Parenthesized(a)
        | Expression::Cast(_, a)
        | Expression::SizeOfExpr(a)
        | Expression::Dereference(a) => expr_sink_pure(a, defined),
        Expression::Unary(op, a) => !matches!(
            op,
            UnaryOp::PreIncrement
                | UnaryOp::PreDecrement
                | UnaryOp::PostIncrement
                | UnaryOp::PostDecrement
        ) && expr_sink_pure(a, defined),
        Expression::Binary(_, a, b) => expr_sink_pure(a, defined) && expr_sink_pure(b, defined),
        Expression::Ternary(a, b, c) => {
            expr_sink_pure(a, defined) && expr_sink_pure(b, defined) && expr_sink_pure(c, defined)
        }
        Expression::Comma(items) => items.iter().all(|i| expr_sink_pure(i, defined)),
        Expression::Index(a, b) => expr_sink_pure(a, defined) && expr_sink_pure(b, defined),
        Expression::Member(o, _) | Expression::PointerMember(o, _) => {
            expr_sink_pure(o, defined)
        }
        Expression::AddressOf(a) => expr_sink_pure(a, defined),
        Expression::SizeOf(_) | Expression::AlignOf(_) => true,
        Expression::Call(callee, args) => {
            let Expression::Variable(name) = &**callee else {
                return false;
            };
            is_pure_call(name, defined) && args.iter().all(|a| expr_sink_pure(a, defined))
        }
        // 赋值、复合赋值、聚合构造（可能携带 dup/drop 语义）不下沉。
        Expression::Assign(..)
        | Expression::AssignOp(..)
        | Expression::InitializerList(_)
        | Expression::CompoundLiteral(_, _) => false,
    }
}

fn is_pure_call(name: &str, defined: &HashSet<String>) -> bool {
    if defined.contains(name) {
        return false;
    }
    matches!(name, "sqrt" | "fabs" | "strlen" | "x_str_char_at" | "x_list_len")
        || (name.starts_with("x_list_get_"))
}

/// 表达式是否读取内存（元素/字段/解引用/列表读取）。用于判断推迟求值
/// 时中间语句的写入是否会从别名可见。
fn expr_reads_memory(e: &Expression) -> bool {
    match e {
        Expression::Literal(_) | Expression::Variable(_) => false,
        Expression::Member(..) | Expression::PointerMember(..) | Expression::Index(..)
        | Expression::Dereference(_) => true,
        Expression::Parenthesized(a)
        | Expression::Cast(_, a)
        | Expression::SizeOfExpr(a)
        | Expression::AddressOf(a)
        | Expression::Unary(_, a) => expr_reads_memory(a),
        Expression::Binary(_, a, b) => expr_reads_memory(a) || expr_reads_memory(b),
        Expression::Ternary(a, b, c) => {
            expr_reads_memory(a) || expr_reads_memory(b) || expr_reads_memory(c)
        }
        Expression::Comma(items) => items.iter().any(expr_reads_memory),
        Expression::Call(callee, args) => {
            let Expression::Variable(name) = &**callee else {
                return true;
            };
            if name.starts_with("x_list_get_") || name == "strlen" || name == "x_str_char_at" {
                return true;
            }
            args.iter().any(expr_reads_memory)
        }
        Expression::SizeOf(_) | Expression::AlignOf(_) => false,
        Expression::Assign(..)
        | Expression::AssignOp(..)
        | Expression::InitializerList(_)
        | Expression::CompoundLiteral(_, _) => true,
    }
}

pub(crate) fn is_sinkable_scalar(ty: &Type) -> bool {
    match ty {
        Type::Qualified(_, inner) => is_sinkable_scalar(inner),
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
        | Type::Float
        | Type::Double
        | Type::LongDouble
        | Type::Size
        | Type::Ptrdiff
        | Type::Intptr
        | Type::Uintptr
        | Type::Pointer(_) => true,
        _ => false,
    }
}

fn strip_parens(mut e: &Expression) -> &Expression {
    while let Expression::Parenthesized(inner) = e {
        e = inner;
    }
    e
}

/// 分支/语句内各变量读取次数。
fn count_reads_stmt(stmt: &Statement) -> HashMap<String, usize> {
    let mut out = HashMap::new();
    count_reads_stmt_into(stmt, &mut out);
    out
}

fn count_reads_stmt_into(stmt: &Statement, out: &mut HashMap<String, usize>) {
    match stmt {
        Statement::Expression(e) => count_reads_expr(e, out),
        Statement::Variable(v) => {
            if let Some(init) = &v.initializer {
                count_reads_expr(init, out);
            }
        }
        Statement::If(i) => {
            count_reads_expr(&i.condition, out);
            count_reads_stmt_into(&i.then_branch, out);
            if let Some(e) = &i.else_branch {
                count_reads_stmt_into(e, out);
            }
        }
        Statement::While(w) => {
            count_reads_expr(&w.condition, out);
            count_reads_stmt_into(&w.body, out);
        }
        Statement::DoWhile(d) => {
            count_reads_stmt_into(&d.body, out);
            count_reads_expr(&d.condition, out);
        }
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                count_reads_stmt_into(init, out);
            }
            if let Some(cond) = &f.condition {
                count_reads_expr(cond, out);
            }
            if let Some(inc) = &f.increment {
                count_reads_expr(inc, out);
            }
            count_reads_stmt_into(&f.body, out);
        }
        Statement::Switch(s) => {
            count_reads_expr(&s.expression, out);
            for case in &s.cases {
                count_reads_expr(&case.value, out);
                count_reads_stmt_into(&case.body, out);
            }
            if let Some(d) = &s.default {
                count_reads_stmt_into(d, out);
            }
        }
        Statement::Match(m) => {
            count_reads_expr(&m.scrutinee, out);
            for case in &m.cases {
                if let Some(guard) = &case.guard {
                    count_reads_expr(guard, out);
                }
                for s in &case.body.statements {
                    count_reads_stmt_into(s, out);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                count_reads_stmt_into(s, out);
            }
            for catch in &t.catch_clauses {
                for s in &catch.body.statements {
                    count_reads_stmt_into(s, out);
                }
            }
            if let Some(finally) = &t.finally_block {
                for s in &finally.statements {
                    count_reads_stmt_into(s, out);
                }
            }
        }
        Statement::Return(Some(e)) => count_reads_expr(e, out),
        Statement::Compound(b) => {
            for s in &b.statements {
                count_reads_stmt_into(s, out);
            }
        }
        _ => {}
    }
}

fn count_reads_expr(e: &Expression, out: &mut HashMap<String, usize>) {
    match e {
        Expression::Literal(_) => {}
        Expression::Variable(n) => {
            *out.entry(n.clone()).or_default() += 1;
        }
        Expression::Assign(lhs, rhs) => {
            count_reads_target(lhs, out);
            count_reads_expr(rhs, out);
        }
        Expression::AssignOp(_, lhs, rhs) => {
            count_reads_expr(lhs, out);
            count_reads_expr(rhs, out);
        }
        Expression::Unary(op, a) => {
            if matches!(
                op,
                UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement
            ) {
                count_reads_expr(a, out);
            } else {
                count_reads_expr(a, out);
            }
        }
        Expression::Binary(_, a, b) => {
            count_reads_expr(a, out);
            count_reads_expr(b, out);
        }
        Expression::Ternary(a, b, c) => {
            count_reads_expr(a, out);
            count_reads_expr(b, out);
            count_reads_expr(c, out);
        }
        Expression::Call(f, args) => {
            count_reads_expr(f, out);
            for a in args {
                count_reads_expr(a, out);
            }
        }
        Expression::Index(a, b) => {
            count_reads_expr(a, out);
            count_reads_expr(b, out);
        }
        Expression::Member(o, _) | Expression::PointerMember(o, _) => count_reads_expr(o, out),
        Expression::Dereference(a)
        | Expression::Cast(_, a)
        | Expression::SizeOfExpr(a)
        | Expression::AddressOf(a) => count_reads_expr(a, out),
        Expression::SizeOf(_) | Expression::AlignOf(_) => {}
        Expression::Comma(items) => {
            for item in items {
                count_reads_expr(item, out);
            }
        }
        Expression::Parenthesized(a) => count_reads_expr(a, out),
        Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
            for item in items {
                count_reads_init(item, out);
            }
        }
    }
}

/// 赋值目标的读取：普通变量不读；其余形态保守地把子表达式都当成读取。
fn count_reads_target(e: &Expression, out: &mut HashMap<String, usize>) {
    match strip_parens(e) {
        Expression::Variable(_) => {}
        other => count_reads_expr(other, out),
    }
}

fn count_reads_init(init: &Initializer, out: &mut HashMap<String, usize>) {
    match init {
        Initializer::Expression(e) => count_reads_expr(e, out),
        Initializer::List(items) => {
            for item in items {
                count_reads_init(item, out);
            }
        }
        Initializer::Named(_, inner) => count_reads_init(inner, out),
        Initializer::Indexed(idx, inner) => {
            count_reads_expr(idx, out);
            count_reads_init(inner, out);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{BinaryOp, Function, Literal, Variable};

    fn var(n: &str) -> Expression {
        Expression::Variable(n.to_string())
    }

    fn double(n: f64) -> Expression {
        Expression::Literal(Literal::Double(n))
    }

    fn lt(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::LessThan, Box::new(a), Box::new(b))
    }

    fn mul(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::Multiply, Box::new(a), Box::new(b))
    }

    fn assign(name: &str, rhs: Expression) -> Statement {
        Statement::Expression(Expression::Assign(Box::new(var(name)), Box::new(rhs)))
    }

    fn decl(name: &str) -> Statement {
        Statement::Variable(Variable {
            name: name.to_string(),
            type_: Type::Double,
            initializer: None,
            is_static: false,
            is_extern: false,
        })
    }

    fn unchecked_get(list: &str, idx: &str) -> Expression {
        Expression::Call(
            Box::new(var("x_list_get_double_unchecked")),
            vec![var(list), var(idx)],
        )
    }

    fn to_branch(stmt: Statement) -> Box<Statement> {
        Box::new(Statement::Compound(Block {
            statements: vec![stmt],
        }))
    }

    fn run_sink(f: &mut Function) {
        let mut program = Program {
            declarations: vec![Declaration::Function(f.clone())],
        };
        sink_pure_into_branch(&mut program);
        let Declaration::Function(updated) = &program.declarations[0] else {
            panic!("expected function");
        };
        *f = updated.clone();
    }

    #[test]
    fn sinks_pure_definition_used_only_in_then_branch() {
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("t"),
                decl("vn"),
                decl("r"),
                decl("mass"),
                decl("a"),
                assign("t", unchecked_get("mass", "a")),
                assign("vn", var("x")),
                Statement::If(crate::IfStatement {
                    condition: lt(var("vn"), double(0.0)),
                    then_branch: to_branch(assign("r", mul(var("t"), double(2.0)))),
                    else_branch: None,
                }),
            ],
        };
        run_sink(&mut f);
        let text = format!("{}", f.body);
        // 定义不再出现在 if 之前。
        let if_pos = text.find("if ").expect("if");
        let def_pos = text.find("t = x_list_get_double_unchecked").expect("def");
        assert!(def_pos > if_pos, "{text}");
        // 分支块以该定义开头。
        assert!(text.contains("{\n    (t = x_list_get_double_unchecked"),
            "{text}");
    }

    #[test]
    fn does_not_sink_when_read_after_branch() {
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("t"),
                decl("vn"),
                decl("r"),
                decl("mass"),
                decl("a"),
                assign("t", unchecked_get("mass", "a")),
                Statement::If(crate::IfStatement {
                    condition: lt(var("vn"), double(0.0)),
                    then_branch: to_branch(assign("r", mul(var("t"), double(2.0)))),
                    else_branch: None,
                }),
                assign("r", var("t")),
            ],
        };
        run_sink(&mut f);
        let text = format!("{}", f.body);
        let if_pos = text.find("if ").expect("if");
        let def_pos = text.find("t = x_list_get_double_unchecked").expect("def");
        assert!(def_pos < if_pos, "{text}");
    }

    #[test]
    fn does_not_sink_unknown_call_rhs() {
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("t"),
                decl("vn"),
                decl("r"),
                assign(
                    "t",
                    Expression::Call(Box::new(var("side_effect")), vec![var("a")]),
                ),
                Statement::If(crate::IfStatement {
                    condition: lt(var("vn"), double(0.0)),
                    then_branch: to_branch(assign("r", var("t"))),
                    else_branch: None,
                }),
            ],
        };
        run_sink(&mut f);
        let text = format!("{}", f.body);
        let if_pos = text.find("if ").expect("if");
        let def_pos = text.find("t = side_effect").expect("def");
        assert!(def_pos < if_pos, "{text}");
    }

    #[test]
    fn does_not_sink_when_operand_written_between() {
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("t"),
                decl("vn"),
                decl("r"),
                decl("mass"),
                decl("a"),
                assign("t", unchecked_get("mass", "a")),
                assign("a", var("b")),
                Statement::If(crate::IfStatement {
                    condition: lt(var("vn"), double(0.0)),
                    then_branch: to_branch(assign("r", var("t"))),
                    else_branch: None,
                }),
            ],
        };
        run_sink(&mut f);
        let text = format!("{}", f.body);
        let if_pos = text.find("if ").expect("if");
        let def_pos = text.find("t = x_list_get_double_unchecked").expect("def");
        assert!(def_pos < if_pos, "{text}");
    }

    #[test]
    fn sinks_into_else_branch() {
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("t"),
                decl("vn"),
                decl("r"),
                decl("mass"),
                decl("a"),
                assign("t", unchecked_get("mass", "a")),
                Statement::If(crate::IfStatement {
                    condition: lt(var("vn"), double(0.0)),
                    then_branch: to_branch(assign("r", double(1.0))),
                    else_branch: Some(to_branch(assign("r", var("t")))),
                }),
            ],
        };
        run_sink(&mut f);
        let text = format!("{}", f.body);
        let if_pos = text.find("if ").expect("if");
        let def_pos = text.find("t = x_list_get_double_unchecked").expect("def");
        assert!(def_pos > if_pos, "{text}");
        // 定义在 else 分支开头。
        let else_pos = text.find("} else {").expect("else");
        assert!(def_pos > else_pos, "{text}");
    }

    #[test]
    fn does_not_sink_memory_read_past_global_store() {
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("t"),
                decl("p"),
                decl("vn"),
                decl("r"),
                assign("t", Expression::Dereference(Box::new(var("p")))),
                // g 不是本函数局部量（全局）：指针可能别名，不能跨过它。
                assign("g", double(5.0)),
                Statement::If(crate::IfStatement {
                    condition: lt(var("vn"), double(0.0)),
                    then_branch: to_branch(assign("r", var("t"))),
                    else_branch: None,
                }),
            ],
        };
        run_sink(&mut f);
        let text = format!("{}", f.body);
        let if_pos = text.find("if ").expect("if");
        let def_pos = text.find("t = *p").expect("def");
        assert!(def_pos < if_pos, "{text}");
    }

    #[test]
    fn sinks_memory_read_past_local_scalar_store() {
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("t"),
                decl("p"),
                decl("q"),
                decl("vn"),
                decl("r"),
                assign("t", Expression::Dereference(Box::new(var("p")))),
                // q 是未取地址的标量局部量，指针无法别名到它。
                assign("q", double(5.0)),
                Statement::If(crate::IfStatement {
                    condition: lt(var("vn"), double(0.0)),
                    then_branch: to_branch(assign("r", var("t"))),
                    else_branch: None,
                }),
            ],
        };
        run_sink(&mut f);
        let text = format!("{}", f.body);
        let if_pos = text.find("if ").expect("if");
        let def_pos = text.find("t = *p").expect("def");
        assert!(def_pos > if_pos, "{text}");
    }
}
