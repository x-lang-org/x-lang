//! LIR 字符串构建器优化（string builder）
//!
//! 把“循环内反复 `s = s + rhs`”的二次方字符串拼接改写为均摊 O(1) 的
//! 运行时 builder：
//!
//! ```text
//! s = ""                      // 循环前的初始化（任意直接赋值均可）
//! while ... {                 // 或 for
//!     ...
//!     t = x_str_concat(s, rhs)   →   x_sb_append(sb, rhs)
//!     s = t
//! }
//!                             →   s = x_sb_finish(sb)
//! ```
//!
//! 正确性约束（不满足则保持原样）：
//! 1. 目标必须是字符串类型的局部变量/参数，且在循环入口前已被初始化；
//! 2. 循环体内的拼接对必须相邻；拼接结果临时变量只出现于该对中；
//!    拼接右侧表达式不得再次引用目标变量；
//! 3. 循环体内对目标的其它读取改写为 `x_sb_snapshot(sb)`：返回当前内容的
//!    独立副本，后续 append 不会影响它，因此值语义（含逃逸到闭包/若
//!    干变量）完全保持；`string_length(s)` 映射为 `x_sb_len(sb)`；
//! 4. 循环体内 `s = ""` 改写为 `x_sb_reset(sb)`，其它赋值 `s = v` 改写为
//!    `x_sb_set(sb, v)`；因此 builder 始终持有 s 的语义值；
//! 5. 循环结束后在所在语句块中插入 `s = x_sb_finish(sb)`；builder 在
//!    循环前创建（空串初始化用 `x_sb_new`，其它用 `x_sb_from` 保留零次
//!    迭代的旧值）。
//!
//! 纯累加循环（循环体内只有拼接对）不需要快照，走的就是最简形式。
//!
//! 只依据 IR 形状与类型判断，不依赖任何 benchmark 名称或固定输入。
//! 该 pass 仅在声明支持运行时 builder 的后端（native/Zig）上启用。

use std::collections::HashMap;

use crate::{Declaration, Expression, Initializer, Literal, Program, Statement, Type, Variable};

/// 对整个程序的所有函数应用字符串构建器优化。
pub fn optimize_string_builders(program: &mut Program) {
    for decl in &mut program.declarations {
        if let Declaration::Function(func) = decl {
            let mut types: HashMap<String, Type> = HashMap::new();
            let mut params = Vec::new();
            for p in &func.parameters {
                params.push(p.name.clone());
                types.insert(p.name.clone(), p.type_.clone());
            }
            for s in &func.body.statements {
                collect_decl_types(s, &mut types);
            }
            // Function-wide mention counts: used to recognize writes to a
            // temp that is never read (if-expression statements still emit
            // `t = value` even when the result is discarded).
            let mut fn_counts = HashMap::new();
            for s in &func.body.statements {
                count_stmt_vars(s, &mut fn_counts);
            }
            let mut counter = 0usize;
            transform_block(
                &mut func.body.statements,
                &types,
                &params,
                &fn_counts,
                &mut counter,
            );
        }
    }
}

fn is_string_type(ty: &Type) -> bool {
    match ty {
        Type::Qualified(_, inner) => is_string_type(inner),
        Type::Pointer(inner) => matches!(inner.as_ref(), Type::Char | Type::Uchar),
        _ => false,
    }
}

/// 收集所有 `Variable` 声明的类型；同名且类型冲突时标记为 `Void`
/// （这样冲突的变量永远不会被当作字符串目标）。
fn collect_decl_types(stmt: &Statement, types: &mut HashMap<String, Type>) {
    match stmt {
        Statement::Variable(v) => {
            types
                .entry(v.name.clone())
                .and_modify(|t| {
                    if t != &v.type_ {
                        *t = Type::Void;
                    }
                })
                .or_insert_with(|| v.type_.clone());
            if let Some(init) = &v.initializer {
                collect_expr_decl_types(init, types);
            }
        }
        Statement::Compound(b) => {
            for s in &b.statements {
                collect_decl_types(s, types);
            }
        }
        Statement::If(i) => {
            collect_decl_types(&i.then_branch, types);
            if let Some(e) = &i.else_branch {
                collect_decl_types(e, types);
            }
        }
        Statement::While(w) => collect_decl_types(&w.body, types),
        Statement::DoWhile(d) => collect_decl_types(&d.body, types),
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                collect_decl_types(init, types);
            }
            collect_decl_types(&f.body, types);
        }
        Statement::Switch(sw) => {
            for c in &sw.cases {
                collect_decl_types(&c.body, types);
            }
            if let Some(d) = &sw.default {
                collect_decl_types(d, types);
            }
        }
        Statement::Match(m) => {
            for c in &m.cases {
                for s in &c.body.statements {
                    collect_decl_types(s, types);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                collect_decl_types(s, types);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    collect_decl_types(s, types);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    collect_decl_types(s, types);
                }
            }
        }
        _ => {}
    }
}

fn collect_expr_decl_types(_expr: &Expression, _types: &mut HashMap<String, Type>) {
    // 表达式内不会声明 LIR 变量（除 compound literal，但没有局部名），
    // 保留占位以便未来扩展。
}

// ============================================================================
// 语句块变换
// ============================================================================

fn transform_block(
    stmts: &mut Vec<Statement>,
    types: &HashMap<String, Type>,
    params: &[String],
    fn_counts: &HashMap<String, usize>,
    counter: &mut usize,
) {
    let old = std::mem::take(stmts);
    let mut out: Vec<Statement> = Vec::with_capacity(old.len());

    for mut stmt in old {
        if matches!(
            stmt,
            Statement::While(_) | Statement::DoWhile(_) | Statement::For(_)
        ) {
            if let Some(applied) =
                try_transform_loop(&mut stmt, &out, types, params, fn_counts, counter)
            {
                for (s, sb, use_new) in &applied {
                    out.push(builder_decl(sb));
                    out.push(builder_init(s, sb, *use_new));
                }
                // 先处理循环内部尚未处理的其它循环/目标，再放回循环。
                transform_statement_children(&mut stmt, types, params, fn_counts, counter);
                out.push(stmt);
                for (s, sb, _) in &applied {
                    out.push(builder_finish(s, sb));
                }
                continue;
            }
            transform_statement_children(&mut stmt, types, params, fn_counts, counter);
            out.push(stmt);
            continue;
        }

        transform_statement(&mut stmt, types, params, fn_counts, counter);
        out.push(stmt);
    }

    *stmts = out;
}

/// 处理单个语句（递归进入其内部的语句块）。
fn transform_statement(
    stmt: &mut Statement,
    types: &HashMap<String, Type>,
    params: &[String],
    fn_counts: &HashMap<String, usize>,
    counter: &mut usize,
) {
    match stmt {
        Statement::Compound(b) => {
            transform_block(&mut b.statements, types, params, fn_counts, counter)
        }
        Statement::If(i) => {
            transform_statement(&mut i.then_branch, types, params, fn_counts, counter);
            if let Some(e) = &mut i.else_branch {
                transform_statement(e, types, params, fn_counts, counter);
            }
        }
        Statement::While(w) => transform_statement(&mut w.body, types, params, fn_counts, counter),
        Statement::DoWhile(d) => {
            transform_statement(&mut d.body, types, params, fn_counts, counter)
        }
        Statement::For(f) => {
            if let Some(init) = &mut f.initializer {
                transform_statement(init, types, params, fn_counts, counter);
            }
            transform_statement(&mut f.body, types, params, fn_counts, counter);
        }
        Statement::Switch(sw) => {
            for c in &mut sw.cases {
                transform_statement(&mut c.body, types, params, fn_counts, counter);
            }
            if let Some(d) = &mut sw.default {
                transform_statement(d, types, params, fn_counts, counter);
            }
        }
        Statement::Match(m) => {
            for c in &mut m.cases {
                transform_block(&mut c.body.statements, types, params, fn_counts, counter);
            }
        }
        Statement::Try(t) => {
            transform_block(&mut t.body.statements, types, params, fn_counts, counter);
            for c in &mut t.catch_clauses {
                transform_block(&mut c.body.statements, types, params, fn_counts, counter);
            }
            if let Some(f) = &mut t.finally_block {
                transform_block(&mut f.statements, types, params, fn_counts, counter);
            }
        }
        _ => {}
    }
}

/// 只递归处理语句内部（不再尝试转换该语句本身为循环）。
/// 用于已经尝试过转换的循环语句：处理其 body 中内嵌的循环。
fn transform_statement_children(
    stmt: &mut Statement,
    types: &HashMap<String, Type>,
    params: &[String],
    fn_counts: &HashMap<String, usize>,
    counter: &mut usize,
) {
    match stmt {
        Statement::While(w) => transform_statement(&mut w.body, types, params, fn_counts, counter),
        Statement::DoWhile(d) => {
            transform_statement(&mut d.body, types, params, fn_counts, counter)
        }
        Statement::For(f) => {
            if let Some(init) = &mut f.initializer {
                transform_statement(init, types, params, fn_counts, counter);
            }
            transform_statement(&mut f.body, types, params, fn_counts, counter);
        }
        other => transform_statement(other, types, params, fn_counts, counter),
    }
}

// ============================================================================
// 循环匹配与改写
// ============================================================================

/// 尝试把语句中的循环改写为 builder 形式。
/// `prior` 是同一语句块中位于该循环之前的（已变换）语句。
fn try_transform_loop(
    stmt: &mut Statement,
    prior: &[Statement],
    types: &HashMap<String, Type>,
    params: &[String],
    fn_counts: &HashMap<String, usize>,
    counter: &mut usize,
) -> Option<Vec<(String, String, bool)>> {
    let body: &mut Statement = match stmt {
        Statement::While(w) => &mut w.body,
        Statement::DoWhile(d) => &mut d.body,
        Statement::For(f) => &mut f.body,
        _ => return None,
    };

    // 候选：循环体内被“concat 后立即回写”的变量。
    let mut candidates = Vec::new();
    collect_candidates(body, &mut candidates);
    candidates.sort();
    candidates.dedup();

    let mut applied: Vec<(String, String, bool)> = Vec::new();
    for s in candidates {
        let is_string = types.get(&s).map(is_string_type).unwrap_or(false);
        if !is_string {
            continue;
        }
        let Some(use_new) = find_prior_init(prior, &s, params) else {
            continue;
        };
        let counts = count_vars(body);
        let sb = format!("__xsb_{}", *counter);
        *counter += 1;

        let mut trial = body.clone();
        if !rewrite_stmt(&mut trial, &s, &sb, &counts, fn_counts) {
            continue;
        }
        *body = trial;
        applied.push((s, sb, use_new));
    }

    if applied.is_empty() {
        None
    } else {
        Some(applied)
    }
}

fn builder_decl(sb: &str) -> Statement {
    Statement::Variable(Variable {
        name: sb.to_string(),
        type_: Type::Pointer(Box::new(Type::Void)),
        initializer: None,
        is_static: false,
        is_extern: false,
    })
}

fn builder_init(s: &str, sb: &str, use_new: bool) -> Statement {
    let call = if use_new {
        Expression::Call(
            Box::new(Expression::Variable("x_sb_new".to_string())),
            vec![],
        )
    } else {
        Expression::Call(
            Box::new(Expression::Variable("x_sb_from".to_string())),
            vec![Expression::Variable(s.to_string())],
        )
    };
    Statement::Expression(Expression::Assign(
        Box::new(Expression::Variable(sb.to_string())),
        Box::new(call),
    ))
}

fn builder_finish(s: &str, sb: &str) -> Statement {
    Statement::Expression(Expression::Assign(
        Box::new(Expression::Variable(s.to_string())),
        Box::new(Expression::Call(
            Box::new(Expression::Variable("x_sb_finish".to_string())),
            vec![Expression::Variable(sb.to_string())],
        )),
    ))
}

/// 在 `prior` 中寻找目标变量在循环入口处已初始化的证据。
/// 返回是否可以用 `x_sb_new`（仅当最近一次提到它的是 `s = ""` 且之后
/// 没有任何语句再提到它）。
fn find_prior_init(prior: &[Statement], s: &str, params: &[String]) -> Option<bool> {
    for stmt in prior.iter().rev() {
        if !stmt_mentions_var(stmt, s) {
            continue;
        }
        return match stmt {
            Statement::Expression(Expression::Assign(target, value)) if matches!(&**target, Expression::Variable(n) if n == s) =>
            {
                let empty = matches!(&**value,
                    Expression::Literal(Literal::String(text)) if text.is_empty());
                Some(empty)
            }
            Statement::Variable(v) if v.name == s => match &v.initializer {
                Some(Expression::Literal(Literal::String(text))) if text.is_empty() => Some(true),
                Some(_) => Some(false),
                None => None,
            },
            // 最近一次出现不是直接赋值：可能是读取或条件写，无法证明
            // 循环入口处一定已初始化，保守放弃。
            _ => None,
        };
    }
    if params.iter().any(|p| p == s) {
        // 参数总是已初始化；读取当前值以保留零次迭代语义。
        Some(false)
    } else {
        None
    }
}

/// 在循环体内收集所有“x_str_concat(s, rhs) 后立即 s = tmp”的候选变量。
fn collect_candidates(stmt: &Statement, out: &mut Vec<String>) {
    match stmt {
        Statement::Compound(b) => {
            collect_candidates_block(&b.statements, out);
        }
        Statement::If(i) => {
            collect_candidates(&i.then_branch, out);
            if let Some(e) = &i.else_branch {
                collect_candidates(e, out);
            }
        }
        Statement::While(w) => collect_candidates(&w.body, out),
        Statement::DoWhile(d) => collect_candidates(&d.body, out),
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                collect_candidates(init, out);
            }
            collect_candidates(&f.body, out);
        }
        Statement::Switch(sw) => {
            for c in &sw.cases {
                collect_candidates(&c.body, out);
            }
            if let Some(d) = &sw.default {
                collect_candidates(d, out);
            }
        }
        Statement::Match(m) => {
            for c in &m.cases {
                collect_candidates_block(&c.body.statements, out);
            }
        }
        Statement::Try(t) => {
            collect_candidates_block(&t.body.statements, out);
            for c in &t.catch_clauses {
                collect_candidates_block(&c.body.statements, out);
            }
            if let Some(f) = &t.finally_block {
                collect_candidates_block(&f.statements, out);
            }
        }
        _ => {}
    }
}

fn collect_candidates_block(stmts: &[Statement], out: &mut Vec<String>) {
    for pair in stmts.windows(2) {
        if let Some((_tmp, s, _rhs)) = match_append_pair(&pair[0], &pair[1]) {
            out.push(s.to_string());
        }
    }
    for stmt in stmts {
        collect_candidates(stmt, out);
    }
}

/// 识别相邻的拼接-回写对：
/// `tmp = x_str_concat(s, rhs); s = tmp`
fn match_append_pair<'a>(
    first: &'a Statement,
    second: &'a Statement,
) -> Option<(&'a str, &'a str, &'a Expression)> {
    let Statement::Expression(Expression::Assign(target, value)) = first else {
        return None;
    };
    let Expression::Variable(tmp) = &**target else {
        return None;
    };
    let Expression::Call(func, args) = &**value else {
        return None;
    };
    let Expression::Variable(name) = &**func else {
        return None;
    };
    if name != "x_str_concat" || args.len() != 2 {
        return None;
    }
    let Expression::Variable(s) = &args[0] else {
        return None;
    };
    let Statement::Expression(Expression::Assign(target2, value2)) = second else {
        return None;
    };
    let Expression::Variable(dst) = &**target2 else {
        return None;
    };
    if dst != s {
        return None;
    }
    let Expression::Variable(src) = &**value2 else {
        return None;
    };
    if src != tmp {
        return None;
    }
    Some((tmp, s, &args[1]))
}

// ============================================================================
// 使用检查与改写
// ============================================================================

/// 改写语句中针对变量 `s` 的所有使用；若发现无法安全改写的形式则返回
/// false（此时调用方丢弃整份 trial 克隆）。
///
/// 支持两类循环：
/// - 纯累加：循环体内只有 `s = s + rhs` 对；
/// - 带读取/重置（行缓冲）：其它读取改写为 `x_sb_snapshot(sb)`（返回当前
///   内容的独立副本，后续 append 不会改动它），`s = ""` 改写为
///   `x_sb_reset(sb)`，其它赋值改写为 `x_sb_set(sb, v)`。因此 s 在循环
///   结束前可能保持旧值，但循环内所有对 s 的读取都改为读取 builder。
fn rewrite_stmt(
    stmt: &mut Statement,
    s: &str,
    sb: &str,
    counts: &HashMap<String, usize>,
    fn_counts: &HashMap<String, usize>,
) -> bool {
    match stmt {
        Statement::Compound(b) => rewrite_block(&mut b.statements, s, sb, counts, fn_counts),
        Statement::If(i) => {
            if !rewrite_reads(&mut i.condition, s, sb) {
                return false;
            }
            if !rewrite_stmt(&mut i.then_branch, s, sb, counts, fn_counts) {
                return false;
            }
            if let Some(e) = &mut i.else_branch {
                if !rewrite_stmt(e, s, sb, counts, fn_counts) {
                    return false;
                }
            }
            true
        }
        Statement::While(w) => {
            rewrite_reads(&mut w.condition, s, sb)
                && rewrite_stmt(&mut w.body, s, sb, counts, fn_counts)
        }
        Statement::DoWhile(d) => {
            rewrite_stmt(&mut d.body, s, sb, counts, fn_counts)
                && rewrite_reads(&mut d.condition, s, sb)
        }
        Statement::For(f) => {
            if let Some(init) = &mut f.initializer {
                if !rewrite_stmt(init, s, sb, counts, fn_counts) {
                    return false;
                }
            }
            if let Some(cond) = &mut f.condition {
                if !rewrite_reads(cond, s, sb) {
                    return false;
                }
            }
            if let Some(inc) = &mut f.increment {
                if !rewrite_reads(inc, s, sb) {
                    return false;
                }
            }
            rewrite_stmt(&mut f.body, s, sb, counts, fn_counts)
        }
        Statement::Switch(sw) => {
            if !rewrite_reads(&mut sw.expression, s, sb) {
                return false;
            }
            for c in &mut sw.cases {
                if !rewrite_reads(&mut c.value, s, sb)
                    || !rewrite_stmt(&mut c.body, s, sb, counts, fn_counts)
                {
                    return false;
                }
            }
            if let Some(d) = &mut sw.default {
                if !rewrite_stmt(d, s, sb, counts, fn_counts) {
                    return false;
                }
            }
            true
        }
        Statement::Match(m) => {
            if !rewrite_reads(&mut m.scrutinee, s, sb) {
                return false;
            }
            for c in &mut m.cases {
                // A pattern binding the same name would shadow the target.
                if pattern_binds(&c.pattern, s) {
                    return false;
                }
                if let Some(g) = &mut c.guard {
                    if !rewrite_reads(g, s, sb) {
                        return false;
                    }
                }
                if !rewrite_block(&mut c.body.statements, s, sb, counts, fn_counts) {
                    return false;
                }
            }
            true
        }
        Statement::Try(t) => {
            if !rewrite_block(&mut t.body.statements, s, sb, counts, fn_counts) {
                return false;
            }
            for c in &mut t.catch_clauses {
                if c.variable_name.as_deref() == Some(s) {
                    return false;
                }
                if !rewrite_block(&mut c.body.statements, s, sb, counts, fn_counts) {
                    return false;
                }
            }
            if let Some(f) = &mut t.finally_block {
                if !rewrite_block(&mut f.statements, s, sb, counts, fn_counts) {
                    return false;
                }
            }
            true
        }
        Statement::Expression(e) => rewrite_expr_stmt(e, s, sb),
        Statement::Variable(v) => {
            if v.name == s {
                return false;
            }
            match &mut v.initializer {
                Some(init) => rewrite_reads(init, s, sb),
                None => true,
            }
        }
        Statement::Return(Some(e)) => rewrite_reads(e, s, sb),
        Statement::Return(None)
        | Statement::Break
        | Statement::Continue
        | Statement::Empty
        | Statement::Goto(_)
        | Statement::Label(_)
        | Statement::Declaration(_) => true,
    }
}

/// Rewrite a whole expression statement, handling assignments to the target
/// specially so they become builder state changes instead of string writes.
fn rewrite_expr_stmt(e: &mut Expression, s: &str, sb: &str) -> bool {
    match e {
        Expression::Assign(target, value) if matches!(&**target, Expression::Variable(n) if n == s) =>
        {
            if matches!(&**value, Expression::Literal(Literal::String(text)) if text.is_empty()) {
                *e = Expression::Call(
                    Box::new(Expression::Variable("x_sb_reset".to_string())),
                    vec![Expression::Variable(sb.to_string())],
                );
                return true;
            }
            if !rewrite_reads(value, s, sb) {
                return false;
            }
            let value = std::mem::replace(&mut **value, Expression::Literal(Literal::Integer(0)));
            *e = Expression::Call(
                Box::new(Expression::Variable("x_sb_set".to_string())),
                vec![Expression::Variable(sb.to_string()), value],
            );
            true
        }
        Expression::AssignOp(_, target, _) if expr_mentions(target, s) => false,
        _ => rewrite_reads(e, s, sb),
    }
}

fn rewrite_block(
    stmts: &mut Vec<Statement>,
    s: &str,
    sb: &str,
    counts: &HashMap<String, usize>,
    fn_counts: &HashMap<String, usize>,
) -> bool {
    let mut i = 0usize;
    while i < stmts.len() {
        if i + 1 < stmts.len() {
            if let Some((tmp, pair_s, rhs)) = match_append_pair(&stmts[i], &stmts[i + 1]) {
                if pair_s == s && counts.get(tmp).copied() == Some(2) && !expr_mentions(rhs, s) {
                    let call = Expression::Call(
                        Box::new(Expression::Variable("x_sb_append".to_string())),
                        vec![Expression::Variable(sb.to_string()), rhs.clone()],
                    );
                    stmts[i] = Statement::Expression(call);
                    stmts.remove(i + 1);
                    i += 1;
                    continue;
                }
            }
        }
        // `t = s` where t is never mentioned anywhere else (typically the
        // discarded result of an if-expression statement): the write is
        // dead, and dropping it avoids a snapshot per iteration.
        if let Statement::Expression(Expression::Assign(target, value)) = &stmts[i] {
            if let (Expression::Variable(t), Expression::Variable(v)) = (&**target, &**value) {
                if t != s && v == s && fn_counts.get(t).copied() == Some(1) {
                    stmts.remove(i);
                    continue;
                }
            }
        }
        if !rewrite_stmt(&mut stmts[i], s, sb, counts, fn_counts) {
            return false;
        }
        i += 1;
    }
    true
}

/// Replace every read of `s` inside `expr` with a snapshot of the builder.
/// `string_length(s)` is mapped to the allocation-free `x_sb_len`.
fn rewrite_reads(expr: &mut Expression, s: &str, sb: &str) -> bool {
    match expr {
        Expression::Literal(_) | Expression::SizeOf(_) | Expression::AlignOf(_) => true,
        Expression::Variable(name) => {
            if name == s {
                *expr = Expression::Call(
                    Box::new(Expression::Variable("x_sb_snapshot".to_string())),
                    vec![Expression::Variable(sb.to_string())],
                );
            }
            true
        }
        Expression::Unary(_, inner) | Expression::Dereference(inner) => rewrite_reads(inner, s, sb),
        Expression::Binary(_, a, b) => rewrite_reads(a, s, sb) && rewrite_reads(b, s, sb),
        Expression::Ternary(a, b, c) => {
            rewrite_reads(a, s, sb) && rewrite_reads(b, s, sb) && rewrite_reads(c, s, sb)
        }
        Expression::Assign(target, value) => {
            !expr_mentions(target, s) && rewrite_reads(target, s, sb) && rewrite_reads(value, s, sb)
        }
        Expression::AssignOp(_, target, value) => {
            !expr_mentions(target, s) && rewrite_reads(value, s, sb)
        }
        Expression::Call(func, args) => {
            if let Expression::Variable(name) = &**func {
                if name == "string_length"
                    && args.len() == 1
                    && matches!(&args[0], Expression::Variable(n) if n == s)
                {
                    *expr = Expression::Call(
                        Box::new(Expression::Variable("x_sb_len".to_string())),
                        vec![Expression::Variable(sb.to_string())],
                    );
                    return true;
                }
            }
            if !rewrite_reads(func, s, sb) {
                return false;
            }
            for a in args.iter_mut() {
                if !rewrite_reads(a, s, sb) {
                    return false;
                }
            }
            true
        }
        Expression::Index(a, b) => rewrite_reads(a, s, sb) && rewrite_reads(b, s, sb),
        Expression::Member(o, _) | Expression::PointerMember(o, _) => rewrite_reads(o, s, sb),
        Expression::AddressOf(inner) => !expr_mentions(inner, s),
        Expression::Cast(_, inner) | Expression::Parenthesized(inner) => {
            rewrite_reads(inner, s, sb)
        }
        Expression::SizeOfExpr(inner) => !expr_mentions(inner, s),
        Expression::Comma(items) => {
            for e in items.iter_mut() {
                if !rewrite_reads(e, s, sb) {
                    return false;
                }
            }
            true
        }
        Expression::InitializerList(items) => {
            for init in items.iter_mut() {
                if !rewrite_initializer(init, s, sb) {
                    return false;
                }
            }
            true
        }
        Expression::CompoundLiteral(_, items) => {
            for init in items.iter_mut() {
                if !rewrite_initializer(init, s, sb) {
                    return false;
                }
            }
            true
        }
    }
}

fn rewrite_initializer(init: &mut Initializer, s: &str, sb: &str) -> bool {
    match init {
        Initializer::Expression(e) => rewrite_reads(e, s, sb),
        Initializer::List(items) => {
            for i in items.iter_mut() {
                if !rewrite_initializer(i, s, sb) {
                    return false;
                }
            }
            true
        }
        Initializer::Named(_, inner) => rewrite_initializer(inner, s, sb),
        Initializer::Indexed(idx, inner) => {
            rewrite_reads(idx, s, sb) && rewrite_initializer(inner, s, sb)
        }
    }
}

fn pattern_binds(pattern: &crate::Pattern, name: &str) -> bool {
    match pattern {
        crate::Pattern::Wildcard | crate::Pattern::Literal(_) => false,
        crate::Pattern::Variable(n) => n == name,
        crate::Pattern::Constructor(_, sub) | crate::Pattern::Tuple(sub) => {
            sub.iter().any(|p| pattern_binds(p, name))
        }
        _ => false,
    }
}

// ============================================================================
// 变量出现统计
// ============================================================================

fn count_vars(stmt: &Statement) -> HashMap<String, usize> {
    let mut map = HashMap::new();
    count_stmt_vars(stmt, &mut map);
    map
}

fn count_stmt_vars(stmt: &Statement, map: &mut HashMap<String, usize>) {
    match stmt {
        Statement::Compound(b) => {
            for s in &b.statements {
                count_stmt_vars(s, map);
            }
        }
        Statement::Expression(e) => count_expr_vars(e, map),
        Statement::Variable(v) => {
            bump(map, &v.name);
            if let Some(init) = &v.initializer {
                count_expr_vars(init, map);
            }
        }
        Statement::If(i) => {
            count_expr_vars(&i.condition, map);
            count_stmt_vars(&i.then_branch, map);
            if let Some(e) = &i.else_branch {
                count_stmt_vars(e, map);
            }
        }
        Statement::While(w) => {
            count_expr_vars(&w.condition, map);
            count_stmt_vars(&w.body, map);
        }
        Statement::DoWhile(d) => {
            count_stmt_vars(&d.body, map);
            count_expr_vars(&d.condition, map);
        }
        Statement::For(f) => {
            if let Some(init) = &f.initializer {
                count_stmt_vars(init, map);
            }
            if let Some(cond) = &f.condition {
                count_expr_vars(cond, map);
            }
            if let Some(inc) = &f.increment {
                count_expr_vars(inc, map);
            }
            count_stmt_vars(&f.body, map);
        }
        Statement::Switch(sw) => {
            count_expr_vars(&sw.expression, map);
            for c in &sw.cases {
                count_expr_vars(&c.value, map);
                count_stmt_vars(&c.body, map);
            }
            if let Some(d) = &sw.default {
                count_stmt_vars(d, map);
            }
        }
        Statement::Match(m) => {
            count_expr_vars(&m.scrutinee, map);
            for c in &m.cases {
                if let Some(g) = &c.guard {
                    count_expr_vars(g, map);
                }
                for s in &c.body.statements {
                    count_stmt_vars(s, map);
                }
            }
        }
        Statement::Try(t) => {
            for s in &t.body.statements {
                count_stmt_vars(s, map);
            }
            for c in &t.catch_clauses {
                for s in &c.body.statements {
                    count_stmt_vars(s, map);
                }
            }
            if let Some(f) = &t.finally_block {
                for s in &f.statements {
                    count_stmt_vars(s, map);
                }
            }
        }
        Statement::Return(Some(e)) => count_expr_vars(e, map),
        _ => {}
    }
}

fn count_expr_vars(expr: &Expression, map: &mut HashMap<String, usize>) {
    match expr {
        Expression::Variable(name) => bump(map, name),
        Expression::Unary(_, e)
        | Expression::Cast(_, e)
        | Expression::Parenthesized(e)
        | Expression::AddressOf(e)
        | Expression::Dereference(e)
        | Expression::SizeOfExpr(e) => count_expr_vars(e, map),
        Expression::Binary(_, a, b) | Expression::Assign(a, b) | Expression::AssignOp(_, a, b) => {
            count_expr_vars(a, map);
            count_expr_vars(b, map);
        }
        Expression::Ternary(a, b, c) => {
            count_expr_vars(a, map);
            count_expr_vars(b, map);
            count_expr_vars(c, map);
        }
        Expression::Call(f, args) => {
            count_expr_vars(f, map);
            for a in args {
                count_expr_vars(a, map);
            }
        }
        Expression::Index(a, b) => {
            count_expr_vars(a, map);
            count_expr_vars(b, map);
        }
        Expression::Member(o, _) | Expression::PointerMember(o, _) => count_expr_vars(o, map),
        Expression::Comma(items) => {
            for e in items {
                count_expr_vars(e, map);
            }
        }
        Expression::InitializerList(items) => {
            for i in items {
                count_initializer_vars(i, map);
            }
        }
        Expression::CompoundLiteral(_, items) => {
            for i in items {
                count_initializer_vars(i, map);
            }
        }
        _ => {}
    }
}

fn count_initializer_vars(init: &crate::Initializer, map: &mut HashMap<String, usize>) {
    use crate::Initializer;
    match init {
        Initializer::Expression(e) => count_expr_vars(e, map),
        Initializer::List(items) => {
            for i in items {
                count_initializer_vars(i, map);
            }
        }
        Initializer::Named(_, inner) => count_initializer_vars(inner, map),
        Initializer::Indexed(idx, inner) => {
            count_expr_vars(idx, map);
            count_initializer_vars(inner, map);
        }
    }
}

fn bump(map: &mut HashMap<String, usize>, name: &str) {
    *map.entry(name.to_string()).or_insert(0) += 1;
}

fn stmt_mentions_var(stmt: &Statement, name: &str) -> bool {
    count_vars(stmt).contains_key(name)
}

fn expr_mentions(expr: &Expression, name: &str) -> bool {
    let mut map = HashMap::new();
    count_expr_vars(expr, &mut map);
    map.contains_key(name)
}

// ============================================================================
// 测试
// ============================================================================

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Block;

    fn var(name: &str) -> Expression {
        Expression::Variable(name.to_string())
    }

    fn assign(target: &str, value: Expression) -> Statement {
        Statement::Expression(Expression::Assign(Box::new(var(target)), Box::new(value)))
    }

    fn concat(a: &str, b: Expression) -> Expression {
        Expression::Call(Box::new(var("x_str_concat")), vec![var(a), b])
    }

    fn string_ty() -> Type {
        Type::Qualified(
            crate::Qualifiers {
                is_const: true,
                is_volatile: false,
                is_restrict: false,
            },
            Box::new(Type::Pointer(Box::new(Type::Char))),
        )
    }

    fn program_with(body: Vec<Statement>) -> Program {
        Program {
            declarations: vec![Declaration::Function(crate::Function {
                name: "main".to_string(),
                type_params: vec![],
                parameters: vec![],
                return_type: Type::Void,
                body: Block { statements: body },
                is_static: false,
                is_inline: false,
            })],
        }
    }

    #[test]
    fn rewrites_loop_accumulation() {
        let body = vec![
            Statement::Variable(Variable {
                name: "s".to_string(),
                type_: string_ty(),
                initializer: None,
                is_static: false,
                is_extern: false,
            }),
            assign("s", Expression::Literal(Literal::String(String::new()))),
            Statement::While(crate::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: Box::new(Statement::Compound(Block {
                    statements: vec![
                        assign(
                            "t1",
                            concat("s", Expression::Literal(Literal::String("x".into()))),
                        ),
                        assign("s", var("t1")),
                        Statement::Break,
                    ],
                })),
            }),
        ];
        let mut program = program_with(body);
        optimize_string_builders(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("x_sb_new"), "{text}");
        assert!(text.contains("x_sb_append"), "{text}");
        assert!(text.contains("x_sb_finish"), "{text}");
        assert!(!text.contains("x_str_concat"), "{text}");
    }

    #[test]
    fn rewrites_loop_with_reads_using_snapshots() {
        // s 在循环内被读取：读取改为快照，builder 仍可在之后继续 append。
        let body = vec![
            Statement::Variable(Variable {
                name: "s".to_string(),
                type_: string_ty(),
                initializer: None,
                is_static: false,
                is_extern: false,
            }),
            assign("s", Expression::Literal(Literal::String(String::new()))),
            Statement::While(crate::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: Box::new(Statement::Compound(Block {
                    statements: vec![
                        assign(
                            "t1",
                            concat("s", Expression::Literal(Literal::String("x".into()))),
                        ),
                        assign("s", var("t1")),
                        Statement::Expression(Expression::Call(
                            Box::new(var("x_print")),
                            vec![Expression::Call(
                                Box::new(var("x_from_str")),
                                vec![var("s")],
                            )],
                        )),
                        assign("s", Expression::Literal(Literal::String(String::new()))),
                        Statement::Break,
                    ],
                })),
            }),
        ];
        let mut program = program_with(body);
        optimize_string_builders(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("x_sb_append"), "{text}");
        assert!(text.contains("x_sb_snapshot"), "{text}");
        assert!(text.contains("x_sb_reset"), "{text}");
        assert!(!text.contains("x_str_concat"), "{text}");
    }

    #[test]
    fn rewrites_length_reads_without_snapshot() {
        let body = vec![
            Statement::Variable(Variable {
                name: "s".to_string(),
                type_: string_ty(),
                initializer: None,
                is_static: false,
                is_extern: false,
            }),
            assign("s", Expression::Literal(Literal::String(String::new()))),
            Statement::While(crate::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: Box::new(Statement::Compound(Block {
                    statements: vec![
                        assign(
                            "t1",
                            concat("s", Expression::Literal(Literal::String("x".into()))),
                        ),
                        assign("s", var("t1")),
                        assign(
                            "t2",
                            Expression::Call(Box::new(var("string_length")), vec![var("s")]),
                        ),
                        Statement::Break,
                    ],
                })),
            }),
        ];
        let mut program = program_with(body);
        optimize_string_builders(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("x_sb_len"), "{text}");
        assert!(!text.contains("x_sb_snapshot"), "{text}");
        assert!(!text.contains("x_str_concat"), "{text}");
    }

    #[test]
    fn keeps_old_value_on_zero_iterations() {
        // s 初始化为非空：builder 必须用 x_sb_from 读取入口值。
        let body = vec![
            Statement::Variable(Variable {
                name: "s".to_string(),
                type_: string_ty(),
                initializer: None,
                is_static: false,
                is_extern: false,
            }),
            assign("s", Expression::Literal(Literal::String("head".into()))),
            Statement::While(crate::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: Box::new(Statement::Compound(Block {
                    statements: vec![
                        assign(
                            "t1",
                            concat("s", Expression::Literal(Literal::String("x".into()))),
                        ),
                        assign("s", var("t1")),
                        Statement::Break,
                    ],
                })),
            }),
        ];
        let mut program = program_with(body);
        optimize_string_builders(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("x_sb_from"), "{text}");
        assert!(!text.contains("x_sb_new"), "{text}");
    }

    #[test]
    fn rejects_uninitialized_target() {
        let body = vec![
            Statement::Variable(Variable {
                name: "s".to_string(),
                type_: string_ty(),
                initializer: None,
                is_static: false,
                is_extern: false,
            }),
            Statement::While(crate::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: Box::new(Statement::Compound(Block {
                    statements: vec![
                        assign(
                            "t1",
                            concat("s", Expression::Literal(Literal::String("x".into()))),
                        ),
                        assign("s", var("t1")),
                        Statement::Break,
                    ],
                })),
            }),
        ];
        let mut program = program_with(body);
        optimize_string_builders(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("x_str_concat"), "{text}");
        assert!(!text.contains("x_sb_append"), "{text}");
    }

    #[test]
    fn rejects_non_string_target() {
        let body = vec![
            Statement::Variable(Variable {
                name: "s".to_string(),
                type_: Type::Long,
                initializer: None,
                is_static: false,
                is_extern: false,
            }),
            assign("s", Expression::Literal(Literal::Integer(0))),
            Statement::While(crate::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: Box::new(Statement::Compound(Block {
                    statements: vec![
                        assign(
                            "t1",
                            concat("s", Expression::Literal(Literal::String("x".into()))),
                        ),
                        assign("s", var("t1")),
                        Statement::Break,
                    ],
                })),
            }),
        ];
        let mut program = program_with(body);
        optimize_string_builders(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("x_str_concat"), "{text}");
    }

    #[test]
    fn rejects_concat_result_used_elsewhere() {
        let body = vec![
            Statement::Variable(Variable {
                name: "s".to_string(),
                type_: string_ty(),
                initializer: None,
                is_static: false,
                is_extern: false,
            }),
            assign("s", Expression::Literal(Literal::String(String::new()))),
            Statement::While(crate::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: Box::new(Statement::Compound(Block {
                    statements: vec![
                        assign(
                            "t1",
                            concat("s", Expression::Literal(Literal::String("x".into()))),
                        ),
                        assign("s", var("t1")),
                        Statement::Expression(Expression::Call(
                            Box::new(var("x_print")),
                            vec![var("t1")],
                        )),
                        Statement::Break,
                    ],
                })),
            }),
        ];
        let mut program = program_with(body);
        optimize_string_builders(&mut program);
        let text = format!("{:?}", program);
        assert!(text.contains("x_str_concat"), "{text}");
        assert!(!text.contains("x_sb_append"), "{text}");
    }
}
