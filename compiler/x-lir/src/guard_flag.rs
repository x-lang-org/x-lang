//! 守卫标志提前退出（bool guard flag → 提前 continue）
//!
//! MIR 把“命中即中断”的扫描循环降低成一串由 bool 局部量守卫的块：
//!
//! ```text
//! alive = true;
//! ...;
//! if (轴 0 未命中) alive = false;
//! if (alive) { 轴 1 的计算; ...; if (轴 1 未命中) alive = false; }
//! if (alive) { 轴 2 的计算; ... }
//! if (alive) { 更新; if (alive && 条件) { ... } }
//! i = i + 1;
//! continue;
//! ```
//!
//! C 参考代码用 `return 0` / `break` 提前退出，未命中的路径不会再执行后续
//! 测试；这里还原同样的形状——把每个 `alive = false` 换成“复制循环尾部
//! （自增 / continue）并继续循环”，随后展开 `if (alive)` 守卫、从
//! `alive && ...` 条件里删掉 alive：
//!
//! ```text
//! if (轴 0 未命中) { i = i + 1; continue; }
//! 轴 1 的计算; ...; if (轴 1 未命中) { i = i + 1; continue; }
//! 轴 2 的计算; ...;
//! 更新; if (条件) { ... }
//! i = i + 1; continue;
//! ```
//!
//! 失败路径不再物化、归一化 bool，也不再在每个后续块开头测试标志；每个
//! 失败点只有一条直接跳向循环尾部的分支。变换只依赖 IR 形状。
//!
//! 安全条件：
//!
//! * 标志是 `bool` 标量局部量：非参数、非 static/extern、未取地址；函数
//!   内没有 `goto`/`label`。
//! * 循环体顶层恰有一处 `flag = true` 初始化，且位于所有其它标志引用之
//!   前；循环内对标志的写入只有该初始化与字面量 `flag = false`。
//! * 循环内对标志的读取只出现在 `if (flag)`（无 else）或
//!   `if (flag && …)`（flag 是最左侧合取项、无 else）的条件中，且整条
//!   条件只读一次。函数级读写计数等于循环体内计数，保证循环外无使用。
//! * 每个 `flag = false` 之后（含祖先块中其后的语句）只能经过：标志守卫
//!   if、其它 `flag = false`、空语句，或由这些语句组成的 compound。原路
//!   径上标志已为 false，这些语句本来就不会执行，提前 continue 不跳过任
//!   何有效计算。
//! * 循环尾部（最后一个标志引用之后的顶层语句）非空，前导语句只含表达
//!   式语句/空语句，最后一句是 `continue`/`break`/`return`。尾部会被复
//!   制到每个失败点，运行时仍只执行一次。
//! * 标志不出现在嵌套循环/switch/match/try 内，避免 `continue` 跳到错误
//!   的循环。

use crate::sink::{collect_fn_facts, FnFacts};
use crate::{
    BinaryOp, Block, Declaration, Expression, Function, Initializer, Literal, Program, Statement,
    Type,
};

/// 对每个函数执行守卫标志提前退出变换。
pub fn lower_guard_flags(program: &mut Program) {
    for decl in &mut program.declarations {
        if let Declaration::Function(func) = decl {
            let count = lower_in_function(func);
            if count > 0 {
                log::debug!(
                    "x-lir: 函数 {} 的 {} 处守卫标志改为提前 continue",
                    func.name,
                    count
                );
            }
        }
    }
}

fn lower_in_function(func: &mut Function) -> usize {
    let facts = collect_fn_facts(func);
    if facts.has_goto {
        return 0;
    }
    lower_block(&mut func.body, &facts)
}

// ============================================================================
// 遍历
// ============================================================================

fn lower_block(block: &mut Block, facts: &FnFacts) -> usize {
    let mut count = 0;
    for stmt in &mut block.statements {
        count += lower_stmt(stmt, facts);
    }
    count
}

fn lower_stmt(stmt: &mut Statement, facts: &FnFacts) -> usize {
    match stmt {
        Statement::While(w) => {
            let inner = lower_stmt(&mut w.body, facts);
            let mut count = inner;
            if is_true_literal(&w.condition) {
                if let Statement::Compound(body) = &mut *w.body {
                    if try_lower_loop(body, facts).is_some() {
                        count += 1;
                    }
                }
            }
            count
        }
        Statement::DoWhile(d) => lower_stmt(&mut d.body, facts),
        Statement::For(f) => {
            let mut count = 0;
            if let Some(init) = &mut f.initializer {
                count += lower_stmt(init, facts);
            }
            count + lower_stmt(&mut f.body, facts)
        }
        Statement::If(i) => {
            let mut count = lower_stmt(&mut i.then_branch, facts);
            if let Some(e) = &mut i.else_branch {
                count += lower_stmt(e, facts);
            }
            count
        }
        Statement::Switch(s) => {
            let mut count = 0;
            for case in &mut s.cases {
                count += lower_stmt(&mut case.body, facts);
            }
            if let Some(d) = &mut s.default {
                count += lower_stmt(d, facts);
            }
            count
        }
        Statement::Match(m) => {
            let mut count = 0;
            for case in &mut m.cases {
                count += lower_block(&mut case.body, facts);
            }
            count
        }
        Statement::Try(t) => {
            let mut count = lower_block(&mut t.body, facts);
            for catch in &mut t.catch_clauses {
                count += lower_block(&mut catch.body, facts);
            }
            if let Some(finally) = &mut t.finally_block {
                count += lower_block(finally, facts);
            }
            count
        }
        Statement::Compound(b) => lower_block(b, facts),
        _ => 0,
    }
}

// ============================================================================
// 模式匹配与变换
// ============================================================================

/// `body` 是 `while (true)` 的循环体。成功时返回标志名并完成改写。
fn try_lower_loop(body: &mut Block, facts: &FnFacts) -> Option<String> {
    // 顶层扫描：初始化位置与引用区域。
    let mut init_index = None;
    for (k, stmt) in body.statements.iter().enumerate() {
        if let Some(name) = true_assignment(stmt) {
            if facts.local_types.get(&name) == Some(&Type::Bool)
                && !facts.params.contains(&name)
                && !facts.address_taken.contains(&name)
            {
                init_index = Some((k, name));
                break;
            }
        }
    }
    let (init_index, flag) = init_index?;

    // 循环体（标志引用区域）内的读写计数与形状检查。
    let mut refs = Refs::default();
    if !scan_body_refs(body, &flag, Some(init_index), &mut refs) {
        return None;
    }
    if refs.reads == 0 {
        // 只有初始化、没有守卫：不是本变换的形状。
        return None;
    }
    // 计数与函数级事实相等 ⇒ 循环外没有任何标志使用。
    if facts.reads.get(&flag).copied().unwrap_or(0) != refs.reads
        || facts.writes.get(&flag).copied().unwrap_or(0) != refs.writes
    {
        return None;
    }

    // 区域结束：最后一个引用标志的顶层语句。
    let mut region_end = init_index;
    for (k, stmt) in body.statements.iter().enumerate() {
        if stmt_mention_count(stmt, &flag) > 0 {
            region_end = k;
        }
    }

    // 尾部：最后一个标志引用之后的顶层语句。
    let tail: Vec<Statement> = body.statements[region_end + 1..].to_vec();
    if !valid_tail(&tail) {
        return None;
    }

    // 每个失败点的其后语句都必须是“原路径上本就不会执行”的语句。
    if !failures_valid(&body.statements, region_end, &flag) {
        return None;
    }

    // 应用：删除初始化、失败点复制尾部并 continue、展开/化简守卫。
    body.statements.remove(init_index);
    transform_block(body, &flag, &tail);
    Some(flag)
}

/// 区域内的语句：`if (flag)` / `if (flag && …)`（无 else）或 `flag = false`。
fn scan_body_refs(block: &Block, flag: &str, skip: Option<usize>, refs: &mut Refs) -> bool {
    for (k, stmt) in block.statements.iter().enumerate() {
        if Some(k) == skip {
            // 初始化语句：形状已由 true_assignment 验证。
            refs.writes += 1;
            continue;
        }
        let before_init = skip.is_some_and(|s| k < s);
        let mut local = Refs::default();
        if !scan_stmt_refs(stmt, flag, false, &mut local) {
            return false;
        }
        if before_init && (local.reads > 0 || local.writes > 0) {
            return false;
        }
        refs.reads += local.reads;
        refs.writes += local.writes;
    }
    true
}

#[derive(Default)]
struct Refs {
    reads: usize,
    writes: usize,
}

fn scan_stmt_refs(stmt: &Statement, flag: &str, nested: bool, refs: &mut Refs) -> bool {
    match stmt {
        Statement::Empty | Statement::Break | Statement::Continue => true,
        Statement::Declaration(_) => true,
        Statement::Expression(e) => scan_expr_stmt_refs(e, flag, nested, refs),
        Statement::Variable(v) => {
            if v.name == flag {
                return false;
            }
            match &v.initializer {
                Some(init) => expr_mentions(init, flag) == 0,
                None => true,
            }
        }
        Statement::If(i) => {
            let mentions = expr_mentions(&i.condition, flag);
            if mentions > 0 {
                if nested
                    || mentions > 1
                    || else_present(i)
                    || guard_condition(&i.condition, flag).is_none()
                {
                    return false;
                }
                refs.reads += 1;
            }
            if !scan_stmt_refs(&i.then_branch, flag, nested, refs) {
                return false;
            }
            match &i.else_branch {
                Some(e) => scan_stmt_refs(e, flag, nested, refs),
                None => true,
            }
        }
        // 嵌套循环/分支结构：标志只允许出现在循环体顶层的守卫链里。
        Statement::While(w) => {
            expr_mentions(&w.condition, flag) == 0 && scan_stmt_refs(&w.body, flag, true, refs)
        }
        Statement::DoWhile(d) => {
            expr_mentions(&d.condition, flag) == 0 && scan_stmt_refs(&d.body, flag, true, refs)
        }
        Statement::For(f) => {
            let init_ok = match &f.initializer {
                Some(init) => scan_stmt_refs(init, flag, true, refs),
                None => true,
            };
            init_ok
                && f.condition
                    .as_ref()
                    .is_none_or(|c| expr_mentions(c, flag) == 0)
                && f.increment
                    .as_ref()
                    .is_none_or(|c| expr_mentions(c, flag) == 0)
                && scan_stmt_refs(&f.body, flag, true, refs)
        }
        Statement::Switch(s) => {
            if expr_mentions(&s.expression, flag) > 0 {
                return false;
            }
            for case in &s.cases {
                if expr_mentions(&case.value, flag) > 0
                    || !scan_stmt_refs(&case.body, flag, true, refs)
                {
                    return false;
                }
            }
            match &s.default {
                Some(d) => scan_stmt_refs(d, flag, true, refs),
                None => true,
            }
        }
        Statement::Match(m) => {
            if expr_mentions(&m.scrutinee, flag) > 0 {
                return false;
            }
            for case in &m.cases {
                if case
                    .guard
                    .as_ref()
                    .is_some_and(|g| expr_mentions(g, flag) > 0)
                {
                    return false;
                }
                for s in &case.body.statements {
                    if !scan_stmt_refs(s, flag, true, refs) {
                        return false;
                    }
                }
            }
            true
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                if !scan_stmt_refs(s, flag, true, refs) {
                    return false;
                }
            }
            for catch in &t.catch_clauses {
                for s in &catch.body.statements {
                    if !scan_stmt_refs(s, flag, true, refs) {
                        return false;
                    }
                }
            }
            match &t.finally_block {
                Some(f) => f
                    .statements
                    .iter()
                    .all(|s| scan_stmt_refs(s, flag, true, refs)),
                None => true,
            }
        }
        Statement::Return(Some(e)) => expr_mentions(e, flag) == 0,
        Statement::Goto(_) | Statement::Label(_) => false,
        Statement::Compound(b) => b
            .statements
            .iter()
            .all(|s| scan_stmt_refs(s, flag, nested, refs)),
        Statement::Return(None) => true,
    }
}

fn scan_expr_stmt_refs(e: &Expression, flag: &str, nested: bool, refs: &mut Refs) -> bool {
    if let Expression::Assign(lhs, rhs) = strip_parens(e) {
        if let Expression::Variable(name) = strip_parens(lhs) {
            if name == flag {
                if nested || !is_false_literal(rhs) || expr_mentions(rhs, flag) > 0 {
                    return false;
                }
                refs.writes += 1;
                return true;
            }
        }
    }
    expr_mentions(e, flag) == 0
}

/// 失败点之后的语句在原路径上是否都因标志为 false 而不执行。
fn failures_valid(stmts: &[Statement], region_end: usize, flag: &str) -> bool {
    failures_valid_block(&stmts[..=region_end], flag, true)
}

/// `suffix_ok` 表示该块之后（祖先块的其余语句）均可安全跳过。
fn failures_valid_block(stmts: &[Statement], flag: &str, suffix_ok: bool) -> bool {
    let mut after_ok = suffix_ok;
    for stmt in stmts.iter().rev() {
        if is_failure(stmt, flag) {
            if !after_ok {
                return false;
            }
        } else {
            match stmt {
                Statement::If(i) => {
                    if !failures_valid_stmt(&i.then_branch, flag, after_ok) {
                        return false;
                    }
                    if let Some(e) = &i.else_branch {
                        if !failures_valid_stmt(e, flag, after_ok) {
                            return false;
                        }
                    }
                }
                Statement::Compound(b) if !failures_valid_block(&b.statements, flag, after_ok) => {
                    return false;
                }
                _ => {}
            }
        }
        after_ok = after_ok && skip_safe(stmt, flag);
    }
    true
}

fn failures_valid_stmt(stmt: &Statement, flag: &str, suffix_ok: bool) -> bool {
    match stmt {
        Statement::Compound(b) => failures_valid_block(&b.statements, flag, suffix_ok),
        Statement::If(i) => {
            failures_valid_stmt(&i.then_branch, flag, suffix_ok)
                && match &i.else_branch {
                    Some(e) => failures_valid_stmt(e, flag, suffix_ok),
                    None => true,
                }
        }
        _ if is_failure(stmt, flag) => suffix_ok,
        Statement::Return(Some(e)) => expr_mentions(e, flag) == 0,
        _ => true,
    }
}

/// 标志为 false 时该语句可安全跳过：守卫 if（条件以 flag 为最左合取项，
/// 无 payload else）、另一个失败赋值、空语句，或这些语句组成的 compound。
fn skip_safe(stmt: &Statement, flag: &str) -> bool {
    match stmt {
        Statement::Empty => true,
        _ if is_failure(stmt, flag) => true,
        Statement::If(i) => {
            !else_present(i)
                && expr_mentions(&i.condition, flag) == 1
                && guard_condition(&i.condition, flag).is_some()
        }
        Statement::Compound(b) => b.statements.iter().all(|s| skip_safe(s, flag)),
        _ => false,
    }
}

fn valid_tail(tail: &[Statement]) -> bool {
    let Some(last) = tail.last() else {
        return false;
    };
    if !matches!(
        last,
        Statement::Continue | Statement::Break | Statement::Return(_)
    ) {
        return false;
    }
    tail[..tail.len() - 1].iter().all(|s| {
        matches!(
            s,
            Statement::Empty | Statement::Expression(_) | Statement::Break | Statement::Continue
        )
    })
}

fn transform_block(block: &mut Block, flag: &str, tail: &[Statement]) {
    let mut k = 0;
    while k < block.statements.len() {
        if is_failure(&block.statements[k], flag) {
            block.statements[k] = tail_copy(tail);
            k += 1;
            continue;
        }
        let whole = matches!(
            &block.statements[k],
            Statement::If(i) if is_whole_guard(&i.condition, flag)
        );
        if whole {
            let Statement::If(i) = std::mem::replace(&mut block.statements[k], Statement::Empty)
            else {
                unreachable!()
            };
            let mut then = *i.then_branch;
            transform_stmt(&mut then, flag, tail);
            match then {
                Statement::Compound(b) => {
                    block.statements.remove(k);
                    let inserted = b.statements.len();
                    block.statements.splice(k..k, b.statements);
                    k += inserted;
                }
                other => {
                    block.statements[k] = other;
                    k += 1;
                }
            }
            continue;
        }
        if let Statement::If(i) = &mut block.statements[k] {
            if guard_condition(&i.condition, flag).is_some() {
                let rest = remove_flag_condition(&i.condition, flag)
                    .expect("guard_condition implies removable flag");
                i.condition = rest;
            }
            transform_stmt(&mut i.then_branch, flag, tail);
            if let Some(e) = &mut i.else_branch {
                transform_stmt(e, flag, tail);
            }
            k += 1;
            continue;
        }
        transform_stmt(&mut block.statements[k], flag, tail);
        k += 1;
    }
}

fn transform_stmt(stmt: &mut Statement, flag: &str, tail: &[Statement]) {
    match stmt {
        _ if is_failure(stmt, flag) => {
            *stmt = tail_copy(tail);
        }
        Statement::Compound(b) => transform_block(b, flag, tail),
        Statement::If(i) => {
            if is_whole_guard(&i.condition, flag) {
                let mut then = (*i.then_branch).clone();
                transform_stmt(&mut then, flag, tail);
                *stmt = then;
                return;
            }
            if guard_condition(&i.condition, flag).is_some() {
                let rest = remove_flag_condition(&i.condition, flag)
                    .expect("guard_condition implies removable flag");
                i.condition = rest;
            }
            transform_stmt(&mut i.then_branch, flag, tail);
            if let Some(e) = &mut i.else_branch {
                transform_stmt(e, flag, tail);
            }
        }
        // 标志不出现在嵌套控制流里；无需深入。
        _ => {}
    }
}

fn tail_copy(tail: &[Statement]) -> Statement {
    Statement::Compound(Block {
        statements: tail.to_vec(),
    })
}

// ============================================================================
// 标志条件
// ============================================================================

/// `if (flag)`：整条条件就是标志。
fn is_whole_guard(cond: &Expression, flag: &str) -> bool {
    matches!(strip_parens(cond), Expression::Variable(n) if n == flag)
}

/// `if (flag)` 或 `if (flag && …)`：标志是（最左侧嵌套的）第一个合取项。
fn guard_condition(cond: &Expression, flag: &str) -> Option<()> {
    match strip_parens(cond) {
        Expression::Variable(n) if n == flag => Some(()),
        Expression::Binary(BinaryOp::LogicalAnd, left, _) => guard_condition(left, flag),
        _ => None,
    }
}

/// 从条件里删掉最左侧的标志合取项；整条条件就是标志时返回 None。
fn remove_flag_condition(cond: &Expression, flag: &str) -> Option<Expression> {
    match strip_parens(cond) {
        Expression::Variable(n) if n == flag => None,
        Expression::Binary(BinaryOp::LogicalAnd, left, right) => {
            match remove_flag_condition(left, flag) {
                None => Some((**right).clone()),
                Some(new_left) => Some(Expression::Binary(
                    BinaryOp::LogicalAnd,
                    Box::new(new_left),
                    right.clone(),
                )),
            }
        }
        _ => None,
    }
}

fn else_present(i: &crate::IfStatement) -> bool {
    i.else_branch
        .as_deref()
        .is_some_and(|e| !matches!(e, Statement::Empty))
}

fn true_assignment(stmt: &Statement) -> Option<String> {
    let Statement::Expression(Expression::Assign(lhs, rhs)) = stmt else {
        return None;
    };
    let Expression::Variable(name) = strip_parens(lhs) else {
        return None;
    };
    is_true_literal(rhs).then(|| name.clone())
}

fn is_failure(stmt: &Statement, flag: &str) -> bool {
    let Statement::Expression(Expression::Assign(lhs, rhs)) = stmt else {
        return false;
    };
    matches!(strip_parens(lhs), Expression::Variable(n) if n == flag) && is_false_literal(rhs)
}

fn is_true_literal(e: &Expression) -> bool {
    matches!(
        strip_parens(e),
        Expression::Literal(Literal::Bool(true) | Literal::Integer(1))
    )
}

fn is_false_literal(e: &Expression) -> bool {
    matches!(
        strip_parens(e),
        Expression::Literal(Literal::Bool(false) | Literal::Integer(0))
    )
}

fn strip_parens(mut e: &Expression) -> &Expression {
    while let Expression::Parenthesized(inner) = e {
        e = inner;
    }
    e
}

// ============================================================================
// 标志出现计数
// ============================================================================

fn stmt_mention_count(stmt: &Statement, flag: &str) -> usize {
    match stmt {
        Statement::Expression(e) => expr_mentions(e, flag),
        Statement::Declaration(_) => 0,
        Statement::Variable(v) => {
            (v.name == flag) as usize + v.initializer.as_ref().map_or(0, |i| expr_mentions(i, flag))
        }
        Statement::If(i) => {
            expr_mentions(&i.condition, flag)
                + stmt_mention_count(&i.then_branch, flag)
                + i.else_branch
                    .as_deref()
                    .map_or(0, |e| stmt_mention_count(e, flag))
        }
        Statement::While(w) => {
            expr_mentions(&w.condition, flag) + stmt_mention_count(&w.body, flag)
        }
        Statement::DoWhile(d) => {
            stmt_mention_count(&d.body, flag) + expr_mentions(&d.condition, flag)
        }
        Statement::For(f) => {
            f.initializer
                .as_ref()
                .map_or(0, |s| stmt_mention_count(s, flag))
                + f.condition.as_ref().map_or(0, |c| expr_mentions(c, flag))
                + f.increment.as_ref().map_or(0, |c| expr_mentions(c, flag))
                + stmt_mention_count(&f.body, flag)
        }
        Statement::Switch(s) => {
            expr_mentions(&s.expression, flag)
                + s.cases
                    .iter()
                    .map(|c| expr_mentions(&c.value, flag) + stmt_mention_count(&c.body, flag))
                    .sum::<usize>()
                + s.default
                    .as_ref()
                    .map_or(0, |d| stmt_mention_count(d, flag))
        }
        Statement::Match(m) => {
            expr_mentions(&m.scrutinee, flag)
                + m.cases
                    .iter()
                    .map(|c| {
                        c.guard.as_ref().map_or(0, |g| expr_mentions(g, flag))
                            + c.body
                                .statements
                                .iter()
                                .map(|s| stmt_mention_count(s, flag))
                                .sum::<usize>()
                    })
                    .sum::<usize>()
        }
        Statement::Try(t) => {
            t.body
                .statements
                .iter()
                .map(|s| stmt_mention_count(s, flag))
                .sum::<usize>()
                + t.catch_clauses
                    .iter()
                    .map(|c| {
                        c.body
                            .statements
                            .iter()
                            .map(|s| stmt_mention_count(s, flag))
                            .sum::<usize>()
                    })
                    .sum::<usize>()
                + t.finally_block.as_ref().map_or(0, |f| {
                    f.statements
                        .iter()
                        .map(|s| stmt_mention_count(s, flag))
                        .sum::<usize>()
                })
        }
        Statement::Return(Some(e)) => expr_mentions(e, flag),
        Statement::Compound(b) => b
            .statements
            .iter()
            .map(|s| stmt_mention_count(s, flag))
            .sum(),
        _ => 0,
    }
}

fn expr_mentions(e: &Expression, flag: &str) -> usize {
    match e {
        Expression::Literal(_) => 0,
        Expression::Variable(n) => (n == flag) as usize,
        Expression::Unary(_, a) => expr_mentions(a, flag),
        Expression::Binary(_, a, b) => expr_mentions(a, flag) + expr_mentions(b, flag),
        Expression::Ternary(a, b, c) => {
            expr_mentions(a, flag) + expr_mentions(b, flag) + expr_mentions(c, flag)
        }
        Expression::Assign(l, r) | Expression::AssignOp(_, l, r) => {
            expr_mentions(l, flag) + expr_mentions(r, flag)
        }
        Expression::Call(f, args) => {
            expr_mentions(f, flag) + args.iter().map(|a| expr_mentions(a, flag)).sum::<usize>()
        }
        Expression::Index(a, b) => expr_mentions(a, flag) + expr_mentions(b, flag),
        Expression::Member(o, _) | Expression::PointerMember(o, _) => expr_mentions(o, flag),
        Expression::Dereference(a)
        | Expression::AddressOf(a)
        | Expression::Cast(_, a)
        | Expression::SizeOfExpr(a) => expr_mentions(a, flag),
        Expression::SizeOf(_) | Expression::AlignOf(_) => 0,
        Expression::Comma(items) => items.iter().map(|i| expr_mentions(i, flag)).sum(),
        Expression::Parenthesized(a) => expr_mentions(a, flag),
        Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
            items.iter().map(|i| init_mentions(i, flag)).sum()
        }
    }
}

fn init_mentions(init: &Initializer, flag: &str) -> usize {
    match init {
        Initializer::Expression(e) => expr_mentions(e, flag),
        Initializer::List(items) => items.iter().map(|i| init_mentions(i, flag)).sum(),
        Initializer::Named(_, inner) => init_mentions(inner, flag),
        Initializer::Indexed(idx, inner) => expr_mentions(idx, flag) + init_mentions(inner, flag),
    }
}

// ============================================================================
// 测试
// ============================================================================

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Function, IfStatement, Type, UnaryOp, Variable, WhileStatement};

    fn var(n: &str) -> Expression {
        Expression::Variable(n.to_string())
    }

    fn int(n: i64) -> Expression {
        Expression::Literal(Literal::Integer(n))
    }

    fn boolean(b: bool) -> Expression {
        Expression::Literal(Literal::Bool(b))
    }

    fn lt(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::LessThan, Box::new(a), Box::new(b))
    }

    fn and(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::LogicalAnd, Box::new(a), Box::new(b))
    }

    fn assign(name: &str, rhs: Expression) -> Statement {
        Statement::Expression(Expression::Assign(Box::new(var(name)), Box::new(rhs)))
    }

    fn decl(name: &str, ty: Type) -> Statement {
        Statement::Variable(Variable {
            name: name.to_string(),
            type_: ty,
            initializer: None,
            is_static: false,
            is_extern: false,
        })
    }

    fn compound(stmts: Vec<Statement>) -> Box<Statement> {
        Box::new(Statement::Compound(Block { statements: stmts }))
    }

    fn if_stmt(cond: Expression, then: Vec<Statement>, els: Option<Vec<Statement>>) -> Statement {
        Statement::If(IfStatement {
            condition: cond,
            then_branch: compound(then),
            else_branch: els.map(compound),
        })
    }

    /// 形如 raycast 的守卫链：
    /// ```text
    /// while (true) {
    ///   if (!(i < N)) break;
    ///   alive = true;
    ///   if (miss0) alive = false;
    ///   if (alive) { hit1 = ...; if (miss1) alive = false; }
    ///   if (alive) { hit2 = ...; }
    ///   if (alive) { best = min(best, t);
    ///                if (alive && t >= 0 && t < best0) { best0 = t; idx = i; } }
    ///   i = i + 1;
    ///   continue;
    /// }
    /// ```
    fn guard_loop() -> Function {
        let body = vec![
            if_stmt(
                Expression::Unary(UnaryOp::Not, Box::new(lt(var("i"), int(1024)))),
                vec![Statement::Break],
                None,
            ),
            assign("alive", boolean(true)),
            if_stmt(var("miss0"), vec![assign("alive", boolean(false))], None),
            if_stmt(
                var("alive"),
                vec![
                    assign(
                        "hit1",
                        Expression::Binary(BinaryOp::Add, Box::new(var("i")), Box::new(int(1))),
                    ),
                    if_stmt(var("miss1"), vec![assign("alive", boolean(false))], None),
                ],
                None,
            ),
            if_stmt(
                var("alive"),
                vec![
                    assign("t", var("hit1")),
                    if_stmt(
                        and(
                            and(var("alive"), lt(var("t"), int(999))),
                            lt(var("t"), var("best0")),
                        ),
                        vec![assign("best0", var("t")), assign("idx", var("i"))],
                        None,
                    ),
                ],
                None,
            ),
            assign(
                "i",
                Expression::Binary(BinaryOp::Add, Box::new(var("i")), Box::new(int(1))),
            ),
            Statement::Continue,
        ];
        let mut f = Function::new("t", Type::Void);
        f.body = Block {
            statements: vec![
                decl("i", Type::Long),
                decl("best0", Type::Long),
                decl("idx", Type::Long),
                decl("alive", Type::Bool),
                decl("miss0", Type::Bool),
                decl("miss1", Type::Bool),
                decl("hit1", Type::Long),
                decl("t", Type::Long),
                Statement::While(WhileStatement {
                    condition: boolean(true),
                    body: compound(body),
                }),
            ],
        };
        f
    }

    fn run(mut f: Function) -> Function {
        let mut program = Program {
            declarations: vec![Declaration::Function(f.clone())],
        };
        lower_guard_flags(&mut program);
        let Declaration::Function(updated) = &program.declarations[0] else {
            panic!("expected function");
        };
        f = updated.clone();
        f
    }

    #[test]
    fn replaces_failures_with_tail_and_continue() {
        let f = run(guard_loop());
        let text = format!("{}", f.body);
        // 标志的初始化与所有守卫/失败赋值都消失（声明可以留下，不影响代码）。
        assert!(!text.contains("alive ="), "{text}");
        assert!(!text.contains("if (alive"), "{text}");
        // 失败点复制尾部：自增 + continue（两处失败 + 原有尾部）。
        assert_eq!(text.matches("(i = (i + 1));").count(), 3, "{text}");
        assert_eq!(text.matches("continue;").count(), 3, "{text}");
        // 组合条件删掉最左的 alive，保留其余合取项。
        assert!(text.contains("(t < 999)"), "{text}");
        assert!(text.contains("(t < best0)"), "{text}");
        assert!(!text.contains("&& (alive"), "{text}");
    }

    fn loop_body_mut(f: &mut Function) -> &mut Block {
        for stmt in &mut f.body.statements {
            if let Statement::While(w) = stmt {
                if let Statement::Compound(body) = &mut *w.body {
                    return body;
                }
            }
        }
        panic!("expected loop");
    }

    fn assert_untouched(f: &Function) {
        let text = format!("{}", f.body);
        assert!(text.contains("alive = true"), "{text}");
        assert!(text.contains("alive = false"), "{text}");
    }

    #[test]
    fn does_not_transform_when_flag_read_after_loop() {
        let mut f = guard_loop();
        f.body.statements.push(assign("r", var("alive")));
        let f = run(f);
        assert_untouched(&f);
    }

    #[test]
    fn does_not_transform_when_failure_not_tail() {
        // 失败之后还有与标志无关的语句：原路径会执行它，提前 continue 会跳过。
        let mut f = guard_loop();
        let body = loop_body_mut(&mut f);
        body.statements.insert(3, assign("t", int(1)));
        let f = run(f);
        assert_untouched(&f);
    }

    #[test]
    fn does_not_transform_when_guard_has_else() {
        let mut f = guard_loop();
        let body = loop_body_mut(&mut f);
        let Statement::If(i) = &mut body.statements[3] else {
            panic!("expected guard");
        };
        i.else_branch = Some(compound(vec![assign("t", int(0))]));
        let f = run(f);
        assert_untouched(&f);
    }

    #[test]
    fn does_not_transform_when_flag_written_other_value() {
        let mut f = guard_loop();
        let body = loop_body_mut(&mut f);
        body.statements.insert(3, assign("alive", var("miss0")));
        let f = run(f);
        assert_untouched(&f);
    }

    #[test]
    fn does_not_transform_non_bool_flag() {
        let mut f = guard_loop();
        for stmt in &mut f.body.statements {
            if let Statement::Variable(v) = stmt {
                if v.name == "alive" {
                    v.type_ = Type::Long;
                }
            }
        }
        let f = run(f);
        assert_untouched(&f);
    }

    #[test]
    fn does_not_transform_when_condition_reads_flag_twice() {
        let mut f = guard_loop();
        let body = loop_body_mut(&mut f);
        let Statement::If(i) = &mut body.statements[3] else {
            panic!("expected guard");
        };
        i.condition = and(var("alive"), var("alive"));
        let f = run(f);
        assert_untouched(&f);
    }

    #[test]
    fn does_not_transform_when_flag_used_in_nested_loop() {
        let mut f = guard_loop();
        let body = loop_body_mut(&mut f);
        let Statement::If(i) = &mut body.statements[3] else {
            panic!("expected guard");
        };
        let Statement::Compound(b) = &mut *i.then_branch else {
            panic!("expected block");
        };
        b.statements.push(Statement::While(WhileStatement {
            condition: lt(var("j"), int(4)),
            body: compound(vec![assign("alive", boolean(false))]),
        }));
        f.body.statements.push(decl("j", Type::Long));
        let f = run(f);
        assert_untouched(&f);
    }
}
