//! Loop-hoisted typed-list access for the Native backend.
//!
//! X lists are runtime `XList` objects behind an `XValue*` handle. Every
//! `xs[i]` in the Native backend re-loads the handle, checks `tag`, checks the
//! element kind, checks bounds, then indexes the data pointer. Inside a loop
//! the handle and kind are invariant, so the Native emitter can resolve them
//! once and index the slot directly.
//!
//! This scanner applies the same proof the Zig backend uses (see
//! `x-codegen-zig::list_view`), but returns only the facts the Native emitter
//! needs: which locals are provably a single, unreassigned `x_list_new_kind`
//! construction of a known element kind, with no growth and no escape in the
//! loop body. The emitter then emits one tag/kind guard before the loop and
//! unchecked slot accesses inside.
//!
//! Pure LIR-shape analysis; no benchmark names or constants.

use std::collections::{HashMap, HashSet};

use x_lir::{BinaryOp, Block, Expression, Literal, Statement, UnaryOp};

/// Element kind of a proven list, matching the runtime `XKind` codes.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum Kind {
    Int,
    F64,
    Str,
    Ptr,
}

impl Kind {
    pub(crate) fn code(self) -> i64 {
        match self {
            Kind::Int => 1,
            Kind::F64 => 2,
            Kind::Str => 3,
            Kind::Ptr => 4,
        }
    }

    fn from_get(name: &str) -> Option<Kind> {
        Some(match name {
            "x_list_get_int" | "x_list_get_int_unchecked" => Kind::Int,
            "x_list_get_double" | "x_list_get_double_unchecked" => Kind::F64,
            "x_list_get_str" => Kind::Str,
            "x_list_get_ptr" => Kind::Ptr,
            _ => return None,
        })
    }

    fn from_set(name: &str) -> Option<Kind> {
        Some(match name {
            "x_list_set_int" | "x_list_set_int_unchecked" => Kind::Int,
            "x_list_set_double" | "x_list_set_double_unchecked" => Kind::F64,
            "x_list_set_str" => Kind::Str,
            "x_list_set_ptr" => Kind::Ptr,
            _ => return None,
        })
    }
}

/// A loop body's proven list local.
#[derive(Debug, Clone)]
pub(crate) struct HoistedList {
    pub name: String,
    pub kind: Kind,
    /// Typed element get/set uses of this receiver in the loop body. The
    /// emitter hands the scarce pool registers to the hottest receivers first.
    pub uses: usize,
    /// Field receivers (`base.field`): the receiver expression evaluated once
    /// at loop entry. `None` for plain list locals.
    pub receiver: Option<Expression>,
}

fn is_temp(name: &str) -> bool {
    name.strip_prefix('t')
        .or_else(|| name.strip_prefix("_t"))
        .is_some_and(|r| !r.is_empty() && r.chars().all(|c| c.is_ascii_digit()))
}

fn is_growth(name: &str) -> bool {
    matches!(
        name,
        "array_push"
            | "x_list_push"
            | "x_list_push_int"
            | "x_list_push_double"
            | "x_list_push_str"
            | "x_list_push_ptr"
            | "x_list_new_kind"
            | "x_list_new"
    )
}

fn children(stmt: &Statement) -> Vec<&Statement> {
    match stmt {
        Statement::Compound(b) => b.statements.iter().collect(),
        Statement::If(i) => {
            let mut v = vec![i.then_branch.as_ref()];
            if let Some(e) = &i.else_branch {
                v.push(e.as_ref());
            }
            v
        }
        Statement::While(w) => vec![w.body.as_ref()],
        Statement::DoWhile(d) => vec![d.body.as_ref()],
        Statement::For(f) => {
            let mut v: Vec<&Statement> = vec![f.body.as_ref()];
            if let Some(i) = &f.initializer {
                v.push(i.as_ref());
            }
            v
        }
        Statement::Switch(s) => {
            let mut v: Vec<&Statement> = s.cases.iter().map(|c| c.body.as_ref()).collect();
            if let Some(d) = &s.default {
                v.push(d.as_ref());
            }
            v
        }
        Statement::Match(m) => m
            .cases
            .iter()
            .flat_map(|c| c.body.statements.iter())
            .collect(),
        Statement::Try(t) => {
            let mut v: Vec<&Statement> = t.body.statements.iter().collect();
            v.extend(
                t.catch_clauses
                    .iter()
                    .flat_map(|c| c.body.statements.iter()),
            );
            if let Some(f) = &t.finally_block {
                v.extend(f.statements.iter());
            }
            v
        }
        _ => Vec::new(),
    }
}

/// True if the body mentions `name` anywhere other than as the receiver of a
/// slot-helper call.
fn escapes(stmt: &Statement, name: &str) -> bool {
    fn expr_escapes(e: &Expression, name: &str) -> bool {
        match e {
            Expression::Variable(n) => n == name,
            Expression::Call(callee, args) => {
                if let Expression::Variable(f) = callee.as_ref() {
                    let get = Kind::from_get(f);
                    let set = Kind::from_set(f);
                    if get.is_some() || set.is_some() {
                        let arity = if get.is_some() { 2 } else { 3 };
                        if args.len() == arity
                            && matches!(&args[0], Expression::Variable(n) if n == name)
                        {
                            return args.iter().skip(1).any(|a| expr_escapes(a, name));
                        }
                    }
                    // Length reads are harmless.
                    if matches!(f.as_str(), "array_length" | "x_list_len")
                        && matches!(&args[0], Expression::Variable(n) if n == name)
                        && args.len() == 1
                    {
                        return false;
                    }
                }
                expr_escapes(callee, name) || args.iter().any(|a| expr_escapes(a, name))
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
                expr_escapes(a, name) || expr_escapes(b, name)
            }
            Expression::Assign(a, b) => expr_escapes(a, name) || expr_escapes(b, name),
            Expression::AssignOp(_, _, b) => expr_escapes(b, name),
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => expr_escapes(a, name),
            Expression::Ternary(a, b, c) => {
                expr_escapes(a, name) || expr_escapes(b, name) || expr_escapes(c, name)
            }
            Expression::Comma(items) => items.iter().any(|i| expr_escapes(i, name)),
            _ => false,
        }
    }
    let mut found = false;
    match stmt {
        Statement::Expression(e) => found = expr_escapes(e, name),
        Statement::Return(Some(e)) => found = expr_escapes(e, name),
        Statement::Variable(v) => {
            if v.name == name {
                found = true;
            } else if let Some(i) = &v.initializer {
                found = expr_escapes(i, name);
            }
        }
        Statement::If(i) => {
            found = expr_escapes(&i.condition, name)
                || escapes(&i.then_branch, name)
                || i.else_branch.as_ref().is_some_and(|e| escapes(e, name));
        }
        Statement::While(w) => {
            found = expr_escapes(&w.condition, name) || escapes(&w.body, name);
        }
        Statement::DoWhile(d) => {
            found = expr_escapes(&d.condition, name) || escapes(&d.body, name);
        }
        Statement::For(f) => {
            found = f.condition.as_ref().is_some_and(|c| expr_escapes(c, name))
                || f.increment.as_ref().is_some_and(|i| expr_escapes(i, name))
                || escapes(&f.body, name);
        }
        _ => found = children(stmt).into_iter().any(|c| escapes(c, name)),
    }
    found
}

/// True if the body may grow the list or call a user function that could.
fn grows(stmt: &Statement, defined: &HashSet<String>, name: &str) -> bool {
    fn expr_may_grow(e: &Expression, defined: &HashSet<String>, name: &str) -> bool {
        match e {
            Expression::Call(callee, args) => {
                if let Expression::Variable(f) = callee.as_ref() {
                    if is_growth(f)
                        && args
                            .iter()
                            .any(|a| matches!(a, Expression::Variable(n) if n == name))
                    {
                        return true;
                    }
                    // Any call that receives the handle could push to it.
                    if defined.contains(f)
                        && args
                            .iter()
                            .any(|a| matches!(a, Expression::Variable(n) if n == name))
                    {
                        return true;
                    }
                }
                expr_may_grow(callee, defined, name)
                    || args.iter().any(|a| expr_may_grow(a, defined, name))
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
                expr_may_grow(a, defined, name) || expr_may_grow(b, defined, name)
            }
            Expression::Assign(a, b) => {
                expr_may_grow(a, defined, name) || expr_may_grow(b, defined, name)
            }
            Expression::AssignOp(_, _, b) => expr_may_grow(b, defined, name),
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => expr_may_grow(a, defined, name),
            Expression::Ternary(a, b, c) => {
                expr_may_grow(a, defined, name)
                    || expr_may_grow(b, defined, name)
                    || expr_may_grow(c, defined, name)
            }
            Expression::Comma(items) => items.iter().any(|i| expr_may_grow(i, defined, name)),
            _ => false,
        }
    }
    if let Statement::Expression(e) = stmt {
        if expr_may_grow(e, defined, name) {
            return true;
        }
    }
    children(stmt).into_iter().any(|c| grows(c, defined, name))
}

/// Candidate list locals used in a loop body (receiver of a slot helper).
fn candidates(body: &Statement, out: &mut HashMap<String, Kind>) {
    fn expr(e: &Expression, out: &mut HashMap<String, Kind>) {
        if let Expression::Call(callee, args) = e {
            if let Expression::Variable(f) = callee.as_ref() {
                if let Some(k) = Kind::from_get(f).or_else(|| Kind::from_set(f)) {
                    let arity = if Kind::from_get(f).is_some() { 2 } else { 3 };
                    if args.len() == arity {
                        if let Expression::Variable(recv) = &args[0] {
                            // 参数（含语句级内联展开后的形参）由调用者固定，
                            // 与只写一次的临时量同样可作为提升候选。
                            if is_temp(recv) || is_param(recv) {
                                out.entry(recv.clone()).or_insert(k);
                            }
                        }
                    }
                }
            }
            for a in args {
                expr(a, out);
            }
        }
        match e {
            Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
                expr(a, out);
                expr(b, out);
            }
            Expression::AssignOp(_, _, b) => expr(b, out),
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => expr(a, out),
            Expression::Ternary(a, b, c) => {
                expr(a, out);
                expr(b, out);
                expr(c, out);
            }
            Expression::Comma(items) => {
                for i in items {
                    expr(i, out);
                }
            }
            _ => {}
        }
    }
    match body {
        Statement::Expression(e) => expr(e, out),
        Statement::Variable(v) => {
            if let Some(i) = &v.initializer {
                expr(i, out);
            }
        }
        Statement::Return(Some(e)) => expr(e, out),
        Statement::If(i) => expr(&i.condition, out),
        Statement::While(w) => expr(&w.condition, out),
        Statement::DoWhile(d) => expr(&d.condition, out),
        Statement::For(f) => {
            if let Some(c) = &f.condition {
                expr(c, out);
            }
            if let Some(i) = &f.increment {
                expr(i, out);
            }
        }
        _ => {}
    }
    for c in children(body) {
        candidates(c, out);
    }
}

fn ctor_code(expr: &Expression) -> Option<i64> {
    let Expression::Call(callee, args) = expr else {
        return None;
    };
    let Expression::Variable(f) = callee.as_ref() else {
        return None;
    };
    if f != "x_list_new_kind" {
        return None;
    }
    match args.first() {
        Some(
            Expression::Literal(x_lir::Literal::Integer(v))
            | Expression::Literal(x_lir::Literal::LongLong(v)),
        ) => Some(*v),
        _ => None,
    }
}

fn is_param(name: &str) -> bool {
    fn plain(name: &str) -> bool {
        name.strip_prefix("arg")
            .is_some_and(|r| !r.is_empty() && r.chars().all(|c| c.is_ascii_digit()))
    }
    if plain(name) {
        return true;
    }
    // 语句级内联展开的形参名：`__inl<seq>_<fn>_argN`。函数名可含下划线，
    // 因此按最后一个 `_arg` 切分；序号段必须是纯数字。形参与普通参数一样
    // 由调用者固定，循环提升只需逃逸/增长证明。
    let Some(rest) = name.strip_prefix("__inl") else {
        return false;
    };
    let Some(idx) = rest.rfind("_arg") else {
        return false;
    };
    let head = &rest[..idx];
    let Some(us) = head.find('_') else {
        return false;
    };
    let seq = &head[..us];
    !seq.is_empty() && seq.chars().all(|c| c.is_ascii_digit()) && plain(&rest[idx + 1..])
}

/// Locals the function binds once from `base.field` / `base->field` (the MIR
/// materialises a class field into a temp before indexing it), mapped to the
/// base variable.
fn collect_field_aliases(
    func: &x_lir::Function,
    writes: &HashMap<String, usize>,
) -> HashMap<String, String> {
    fn note(
        name: &str,
        rhs: &Expression,
        writes: &HashMap<String, usize>,
        out: &mut HashMap<String, String>,
    ) {
        if writes.get(name).copied().unwrap_or(0) != 1 {
            return;
        }
        if let Expression::Member(base, _) | Expression::PointerMember(base, _) = rhs {
            if let Expression::Variable(b) = base.as_ref() {
                out.insert(name.to_string(), b.clone());
            }
        }
    }
    fn scan(stmt: &Statement, writes: &HashMap<String, usize>, out: &mut HashMap<String, String>) {
        match stmt {
            Statement::Variable(v) => {
                if let Some(init) = &v.initializer {
                    note(&v.name, init, writes, out);
                }
            }
            Statement::Expression(Expression::Assign(lhs, rhs)) => {
                if let Expression::Variable(n) = lhs.as_ref() {
                    note(n, rhs, writes, out);
                }
            }
            _ => {}
        }
        for c in children(stmt) {
            scan(c, writes, out);
        }
    }
    let mut out = HashMap::new();
    for s in &func.body.statements {
        scan(s, writes, &mut out);
    }
    out
}

/// True when the loop body assigns a field of `base` or passes `base` to a
/// call, so the field projection cannot be treated as invariant.
fn field_reassigned(stmt: &Statement, base: &str) -> bool {
    fn expr_scan(e: &Expression, base: &str) -> bool {
        match e {
            Expression::Assign(lhs, rhs) => {
                if let Expression::Member(b, _) | Expression::PointerMember(b, _) = lhs.as_ref() {
                    if matches!(b.as_ref(), Expression::Variable(n) if n == base) {
                        return true;
                    }
                }
                expr_scan(lhs, base) || expr_scan(rhs, base)
            }
            Expression::AssignOp(_, lhs, rhs) => {
                if let Expression::Member(b, _) | Expression::PointerMember(b, _) = lhs.as_ref() {
                    if matches!(b.as_ref(), Expression::Variable(n) if n == base) {
                        return true;
                    }
                }
                expr_scan(rhs, base)
            }
            Expression::Call(callee, args) => {
                if args
                    .iter()
                    .any(|a| matches!(a, Expression::Variable(n) if n == base))
                {
                    return true;
                }
                expr_scan(callee, base) || args.iter().any(|a| expr_scan(a, base))
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
                expr_scan(a, base) || expr_scan(b, base)
            }
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => expr_scan(a, base),
            Expression::Ternary(a, b, c) => {
                expr_scan(a, base) || expr_scan(b, base) || expr_scan(c, base)
            }
            Expression::Comma(items) => items.iter().any(|i| expr_scan(i, base)),
            _ => false,
        }
    }
    let own = match stmt {
        Statement::Expression(e) | Statement::Return(Some(e)) => expr_scan(e, base),
        Statement::Variable(v) => v.initializer.as_ref().is_some_and(|i| expr_scan(i, base)),
        Statement::If(i) => expr_scan(&i.condition, base),
        Statement::While(w) => expr_scan(&w.condition, base),
        Statement::DoWhile(d) => expr_scan(&d.condition, base),
        Statement::For(f) => {
            f.condition.as_ref().is_some_and(|c| expr_scan(c, base))
                || f.increment.as_ref().is_some_and(|c| expr_scan(c, base))
        }
        Statement::Switch(s) => expr_scan(&s.expression, base),
        Statement::Match(m) => expr_scan(&m.scrutinee, base),
        _ => false,
    };
    own || children(stmt)
        .into_iter()
        .any(|c| field_reassigned(c, base))
}

/// Field aliases visible to the whole function (see `collect_field_aliases`).
pub(crate) fn field_aliases_of(
    func: &x_lir::Function,
    writes: &HashMap<String, usize>,
) -> HashMap<String, String> {
    collect_field_aliases(func, writes)
}

/// Count typed element get/set uses of `name` in a statement subtree.
///
/// Only calls into the typed list primitives with `name` as the receiver are
/// counted; other uses of the handle (length, tag checks) do not consume the
/// hoisted data pointer and are irrelevant to pool-register placement.
fn count_accesses(stmt: &Statement, name: &str) -> usize {
    fn expr(e: &Expression, name: &str) -> usize {
        let own = match e {
            Expression::Call(callee, args) => match callee.as_ref() {
                Expression::Variable(f)
                    if (Kind::from_get(f).is_some() || Kind::from_set(f).is_some())
                        && matches!(args.first(), Some(Expression::Variable(v)) if v == name) =>
                {
                    1
                }
                _ => 0,
            },
            _ => 0,
        };
        own + children_expr(e).map(|c| expr(c, name)).sum::<usize>()
    }
    let own = match stmt {
        Statement::Expression(e) | Statement::Return(Some(e)) => expr(e, name),
        Statement::Variable(v) => v.initializer.as_ref().map_or(0, |i| expr(i, name)),
        Statement::If(i) => expr(&i.condition, name),
        Statement::While(w) => expr(&w.condition, name),
        Statement::DoWhile(d) => expr(&d.condition, name),
        Statement::For(f) => {
            f.condition.as_ref().map_or(0, |c| expr(c, name))
                + f.increment.as_ref().map_or(0, |c| expr(c, name))
        }
        Statement::Switch(s) => expr(&s.expression, name),
        Statement::Match(m) => expr(&m.scrutinee, name),
        _ => 0,
    };
    own + children(stmt)
        .into_iter()
        .map(|c| count_accesses(c, name))
        .sum::<usize>()
}

// ---------------------------------------------------------------------------
// Field receivers: `base.field` list handles
// ---------------------------------------------------------------------------

/// A list-typed field receiver `base.field` indexed through the typed list
/// helpers in a loop body (including the bodies of user functions the loop
/// calls, which the emitter may inline).
#[derive(Debug, Clone)]
struct FieldCandidate {
    base: String,
    field: String,
    kind: Kind,
    uses: usize,
    /// Receiver expression with callee parameters substituted by the caller's
    /// arguments; valid in the loop's own scope.
    receiver: Expression,
}

fn unparen(e: &Expression) -> &Expression {
    let mut cur = e;
    while let Expression::Parenthesized(inner) = cur {
        cur = inner;
    }
    cur
}

/// One level of parameter substitution (`env` values are already resolved).
fn resolve_env<'a>(e: &'a Expression, env: &'a HashMap<String, Expression>) -> &'a Expression {
    if let Expression::Variable(name) = e {
        if let Some(value) = env.get(name) {
            return value;
        }
    }
    e
}

/// Split a receiver expression `base.field` / `base->field` into
/// `(key, base, field)`.
fn field_receiver_of(e: &Expression) -> Option<(String, String, String)> {
    match unparen(e) {
        Expression::Member(obj, field) | Expression::PointerMember(obj, field) => {
            let Expression::Variable(base) = unparen(obj) else {
                return None;
            };
            Some((format!("{}.{}", base, field), base.clone(), field.clone()))
        }
        _ => None,
    }
}

/// Where a typed list primitive sits on the read/write/growth axis.
enum PrimRole {
    Get,
    Set,
    Push,
}

fn prim_role(name: &str) -> Option<(Kind, PrimRole, usize)> {
    if let Some(k) = Kind::from_get(name) {
        return Some((k, PrimRole::Get, 2));
    }
    if let Some(k) = Kind::from_set(name) {
        return Some((k, PrimRole::Set, 3));
    }
    if matches!(
        name,
        "x_list_push"
            | "x_list_push_int"
            | "x_list_push_double"
            | "x_list_push_str"
            | "x_list_push_ptr"
            | "array_push"
    ) {
        let kind = match name {
            "x_list_push_double" => Kind::F64,
            "x_list_push_str" => Kind::Str,
            "x_list_push_ptr" => Kind::Ptr,
            _ => Kind::Int,
        };
        return Some((kind, PrimRole::Push, 2));
    }
    None
}

/// Collect field-list receivers in a loop body and in the bodies of the user
/// functions it calls (the emitter may inline them).
fn collect_field_candidates(
    body: &Statement,
    funcs: &HashMap<String, x_lir::Function>,
    out: &mut HashMap<String, FieldCandidate>,
) {
    let mut budget = 4096usize;
    let mut stack: Vec<String> = Vec::new();
    candidate_stmt(body, &HashMap::new(), funcs, out, &mut budget, &mut stack);
}

fn candidate_stmt(
    stmt: &Statement,
    env: &HashMap<String, Expression>,
    funcs: &HashMap<String, x_lir::Function>,
    out: &mut HashMap<String, FieldCandidate>,
    budget: &mut usize,
    stack: &mut Vec<String>,
) {
    if *budget == 0 {
        return;
    }
    *budget -= 1;
    let mut roots: Vec<&Expression> = Vec::new();
    match stmt {
        Statement::Expression(e) | Statement::Return(Some(e)) => roots.push(e),
        Statement::Variable(v) => {
            if let Some(i) = &v.initializer {
                roots.push(i);
            }
        }
        Statement::If(i) => roots.push(&i.condition),
        Statement::While(w) => roots.push(&w.condition),
        Statement::DoWhile(d) => roots.push(&d.condition),
        Statement::For(f) => {
            if let Some(c) = &f.condition {
                roots.push(c);
            }
            if let Some(i) = &f.increment {
                roots.push(i);
            }
        }
        Statement::Switch(s) => roots.push(&s.expression),
        Statement::Match(m) => roots.push(&m.scrutinee),
        _ => {}
    }
    for e in roots {
        candidate_expr(e, env, funcs, out, budget, stack);
    }
    for c in children(stmt) {
        candidate_stmt(c, env, funcs, out, budget, stack);
    }
}

fn candidate_expr(
    e: &Expression,
    env: &HashMap<String, Expression>,
    funcs: &HashMap<String, x_lir::Function>,
    out: &mut HashMap<String, FieldCandidate>,
    budget: &mut usize,
    stack: &mut Vec<String>,
) {
    if *budget == 0 {
        return;
    }
    *budget -= 1;
    if let Expression::Call(callee, args) = e {
        if let Expression::Variable(f) = unparen(callee) {
            if let Some((kind, role, arity)) = prim_role(f) {
                if args.len() == arity && !matches!(role, PrimRole::Push) {
                    let recv = resolve_env(unparen(&args[0]), env);
                    if let Some((key, base, field)) = field_receiver_of(recv) {
                        let entry = out.entry(key).or_insert_with(|| FieldCandidate {
                            base,
                            field,
                            kind,
                            uses: 0,
                            receiver: recv.clone(),
                        });
                        entry.uses += 1;
                    }
                }
            } else if let Some(func) = funcs.get(f) {
                // The backend inlines small user functions; look through them
                // so their `param.field` accesses become loop candidates.
                if stack.len() < 2 && !stack.iter().any(|s| s == f) && *budget > 0 {
                    let mut inner = HashMap::new();
                    for (p, a) in func.parameters.iter().zip(args) {
                        inner.insert(p.name.clone(), resolve_env(unparen(a), env).clone());
                    }
                    stack.push(f.clone());
                    for s in &func.body.statements {
                        candidate_stmt(s, &inner, funcs, out, budget, stack);
                    }
                    stack.pop();
                }
            }
        }
        for a in args {
            candidate_expr(a, env, funcs, out, budget, stack);
        }
        return;
    }
    match e {
        Expression::Binary(_, a, b)
        | Expression::Index(a, b)
        | Expression::Assign(a, b)
        | Expression::AssignOp(_, a, b) => {
            candidate_expr(a, env, funcs, out, budget, stack);
            candidate_expr(b, env, funcs, out, budget, stack);
        }
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::AddressOf(a)
        | Expression::Dereference(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _)
        | Expression::SizeOfExpr(a) => candidate_expr(a, env, funcs, out, budget, stack),
        Expression::Ternary(a, b, c) => {
            for x in [a, b, c] {
                candidate_expr(x, env, funcs, out, budget, stack);
            }
        }
        Expression::Comma(items) => {
            for i in items {
                candidate_expr(i, env, funcs, out, budget, stack);
            }
        }
        _ => {}
    }
}

/// Aliases known to hold the same object (`base`) or the same list value.
#[derive(Default, Clone)]
struct AliasScope {
    base: HashSet<String>,
    list: HashSet<String>,
}

/// Per-body assignment counts, used to require single-write alias temps.
type ScopeWrites = HashMap<String, usize>;

fn scope_writes(stmt: &Statement) -> ScopeWrites {
    let mut out = HashMap::new();
    walk_scope_writes(stmt, &mut out);
    out
}

fn walk_scope_writes(stmt: &Statement, out: &mut ScopeWrites) {
    match stmt {
        Statement::Variable(v) => {
            if v.initializer.is_some() {
                *out.entry(v.name.clone()).or_default() += 1;
            }
        }
        Statement::Expression(Expression::Assign(lhs, _))
        | Statement::Expression(Expression::AssignOp(_, lhs, _)) => {
            if let Expression::Variable(n) = unparen(lhs) {
                *out.entry(n.clone()).or_default() += 1;
            }
        }
        _ => {}
    }
    for c in children(stmt) {
        walk_scope_writes(c, out);
    }
}

/// Assignment counts for a straight-line block (see `scope_writes`).
pub(crate) fn scope_writes_block(stmts: &[Statement]) -> ScopeWrites {
    let mut out = HashMap::new();
    for s in stmts {
        walk_scope_writes(s, &mut out);
    }
    out
}

fn is_pointer_like(t: &x_lir::Type) -> bool {
    use x_lir::Type;
    match t {
        Type::Pointer(_) | Type::Named(_) => true,
        Type::Qualified(_, inner) => is_pointer_like(inner),
        _ => false,
    }
}

/// Proof that `base.field` behaves as a loop-invariant list handle: the base
/// object is never replaced, the field is never reassigned, the list does not
/// grow or escape, and every call the body makes with the base satisfies the
/// same conditions (after binding the callee's parameters to the arguments).
struct FieldProof<'a> {
    funcs: &'a HashMap<String, x_lir::Function>,
    field: &'a str,
    depth: usize,
    budget: usize,
    stack: Vec<String>,
    /// Per-callee: does its body (transitively) write the tracked field or
    /// grow/set any list? Used when an argument could alias the base.
    danger_cache: HashMap<String, bool>,
    danger_visiting: HashSet<String>,
}

impl<'a> FieldProof<'a> {
    fn is_base_value(&self, e: &Expression, scope: &AliasScope) -> bool {
        matches!(unparen(e), Expression::Variable(n) if scope.base.contains(n))
    }

    fn is_list_value(&self, e: &Expression, scope: &AliasScope) -> bool {
        match unparen(e) {
            Expression::Variable(n) => scope.list.contains(n),
            Expression::Member(obj, f) | Expression::PointerMember(obj, f) => {
                f == self.field && self.is_base_value(obj, scope)
            }
            _ => false,
        }
    }

    /// The expression's value may be the base object, the tracked list, or a
    /// pointer into them (used for call arguments and returned values).
    fn value_escapes(&self, e: &Expression, scope: &AliasScope) -> bool {
        match unparen(e) {
            Expression::Variable(n) => scope.base.contains(n) || scope.list.contains(n),
            Expression::Member(obj, f) | Expression::PointerMember(obj, f) => {
                if matches!(unparen(obj), Expression::Variable(n) if scope.list.contains(n)) {
                    return true;
                }
                f == self.field && self.is_base_value(obj, scope)
            }
            Expression::AddressOf(inner) => self.mentions(inner, scope),
            Expression::Index(arr, idx) => self.mentions(arr, scope) || self.mentions(idx, scope),
            Expression::Assign(lhs, rhs) | Expression::AssignOp(_, lhs, rhs) => {
                self.value_escapes(lhs, scope) || self.value_escapes(rhs, scope)
            }
            // A call whose declared return type is a scalar cannot produce the
            // base object, the tracked list, or a pointer into them. Any
            // escape through its arguments is caught by `expr` at the use
            // site (`call` checks every argument).
            Expression::Call(callee, _) => !self.scalar_call(callee),
            Expression::Comma(items) => items.iter().any(|i| self.value_escapes(i, scope)),
            Expression::Ternary(_, a, b) => {
                self.value_escapes(a, scope) || self.value_escapes(b, scope)
            }
            Expression::Cast(_, inner) | Expression::Parenthesized(inner) => {
                self.value_escapes(inner, scope)
            }
            _ => children_expr(e).any(|c| self.value_escapes(c, scope)),
        }
    }

    /// A call whose declared return type is a scalar: ints, floats, bools,
    /// chars and void. Such a result cannot alias the base object or the
    /// tracked list, even when the callee received either as an argument.
    fn scalar_call(&self, callee: &Expression) -> bool {
        let Expression::Variable(name) = unparen(callee) else {
            return false;
        };
        if matches!(name.as_str(), "x_list_len" | "array_length") {
            return true;
        }
        if let Some((kind, role, _arity)) = prim_role(name) {
            return !matches!(role, PrimRole::Get) || matches!(kind, Kind::Int | Kind::F64);
        }
        use x_lir::Type;
        self.funcs.get(name).is_some_and(|f| {
            matches!(
                f.return_type,
                Type::Void
                    | Type::Bool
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
            )
        })
    }

    /// Any syntactic occurrence of a tracked alias anywhere in the expression.
    fn mentions(&self, e: &Expression, scope: &AliasScope) -> bool {
        match e {
            Expression::Variable(n) => scope.base.contains(n) || scope.list.contains(n),
            _ => children_expr(e).any(|c| self.mentions(c, scope)),
        }
    }

    fn object_ok(&mut self, e: &Expression, scope: &mut AliasScope, writes: &ScopeWrites) -> bool {
        match unparen(e) {
            Expression::Variable(n) => !scope.list.contains(n),
            _ => self.expr(e, scope, writes),
        }
    }

    fn expr(&mut self, e: &Expression, scope: &mut AliasScope, writes: &ScopeWrites) -> bool {
        if self.budget == 0 {
            return false;
        }
        self.budget -= 1;
        match e {
            Expression::Literal(_) | Expression::SizeOf(_) | Expression::AlignOf(_) => true,
            Expression::Variable(n) => !scope.base.contains(n) && !scope.list.contains(n),
            Expression::Unary(_, a) | Expression::Cast(_, a) | Expression::SizeOfExpr(a) => {
                self.expr(a, scope, writes)
            }
            Expression::Parenthesized(a) => self.expr(a, scope, writes),
            Expression::AddressOf(a) | Expression::Dereference(a) => {
                !self.mentions(a, scope) && self.expr(a, scope, writes)
            }
            Expression::Binary(_, a, b) => {
                self.expr(a, scope, writes) && self.expr(b, scope, writes)
            }
            Expression::Ternary(a, b, c) => {
                self.expr(a, scope, writes)
                    && self.expr(b, scope, writes)
                    && self.expr(c, scope, writes)
            }
            Expression::Comma(items) => items.iter().all(|i| self.expr(i, scope, writes)),
            Expression::Member(obj, f) | Expression::PointerMember(obj, f) => {
                if f == self.field && self.is_base_value(obj, scope) {
                    // The list value used as a plain expression: only the
                    // typed helpers may consume it.
                    return false;
                }
                self.object_ok(obj, scope, writes)
            }
            Expression::Index(a, b) => self.expr(a, scope, writes) && self.expr(b, scope, writes),
            Expression::Assign(lhs, rhs) => self.assign(lhs, rhs, scope, writes),
            Expression::AssignOp(_, lhs, rhs) => match unparen(lhs) {
                Expression::Variable(n) => {
                    if scope.base.contains(n) || scope.list.contains(n) {
                        return false;
                    }
                    self.expr(rhs, scope, writes)
                }
                Expression::Member(obj, f) | Expression::PointerMember(obj, f) => {
                    if f == self.field {
                        return false;
                    }
                    self.object_ok(obj, scope, writes)
                        && !self.value_escapes(rhs, scope)
                        && self.expr(rhs, scope, writes)
                }
                _ => false,
            },
            Expression::Call(callee, args) => self.call(callee, args, scope, writes),
            _ => true,
        }
    }

    fn assign(
        &mut self,
        lhs: &Expression,
        rhs: &Expression,
        scope: &mut AliasScope,
        writes: &ScopeWrites,
    ) -> bool {
        match unparen(lhs) {
            Expression::Variable(n) => self.bind_alias(n, rhs, scope, writes),
            Expression::Member(obj, f) | Expression::PointerMember(obj, f) => {
                if f == self.field {
                    // Any handle replacement invalidates the cached data
                    // pointer; unrelated objects may share the field name, so
                    // this is conservative by design.
                    return false;
                }
                self.object_ok(obj, scope, writes)
                    && !self.value_escapes(rhs, scope)
                    && self.expr(rhs, scope, writes)
            }
            Expression::Index(arr, idx) => {
                if self.is_list_value(arr, scope) {
                    // Checked element stores may grow the list.
                    return false;
                }
                if !self.expr(arr, scope, writes) || !self.expr(idx, scope, writes) {
                    return false;
                }
                !self.value_escapes(rhs, scope) && self.expr(rhs, scope, writes)
            }
            Expression::Dereference(p) => {
                !self.mentions(p, scope)
                    && !self.value_escapes(rhs, scope)
                    && self.expr(rhs, scope, writes)
            }
            _ => false,
        }
    }

    fn bind_alias(
        &mut self,
        n: &str,
        rhs: &Expression,
        scope: &mut AliasScope,
        writes: &ScopeWrites,
    ) -> bool {
        if scope.base.contains(n) || scope.list.contains(n) {
            return false;
        }
        let single_write = writes.get(n).copied().unwrap_or(0) == 1;
        if self.is_base_value(rhs, scope) {
            if single_write {
                scope.base.insert(n.to_string());
                return true;
            }
            return false;
        }
        if self.is_list_value(rhs, scope) {
            if single_write {
                scope.list.insert(n.to_string());
                return true;
            }
            return false;
        }
        if self.value_escapes(rhs, scope) {
            return false;
        }
        self.expr(rhs, scope, writes)
    }

    fn call(
        &mut self,
        callee: &Expression,
        args: &[Expression],
        scope: &mut AliasScope,
        writes: &ScopeWrites,
    ) -> bool {
        let Expression::Variable(name) = unparen(callee) else {
            if args.iter().any(|a| self.mentions(a, scope)) {
                return false;
            }
            return self.expr(callee, scope, writes)
                && args.iter().all(|a| self.expr(a, scope, writes));
        };
        // Read-only helpers that may touch the tracked list.
        if matches!(name.as_str(), "x_list_len" | "array_length")
            && args.len() == 1
            && self.is_list_value(&args[0], scope)
        {
            return true;
        }
        if let Some((_kind, role, arity)) = prim_role(name) {
            if args.len() == arity {
                let recv_list = self.is_list_value(&args[0], scope);
                match role {
                    PrimRole::Get => {
                        if recv_list {
                            return args[1..].iter().all(|a| {
                                !self.value_escapes(a, scope) && self.expr(a, scope, writes)
                            });
                        }
                    }
                    PrimRole::Push => {
                        if recv_list {
                            return false;
                        }
                    }
                    PrimRole::Set => {
                        if recv_list {
                            if !name.ends_with("_unchecked") {
                                // Checked stores may grow the list.
                                return false;
                            }
                            return args[1..].iter().all(|a| {
                                !self.value_escapes(a, scope) && self.expr(a, scope, writes)
                            });
                        }
                    }
                }
                if self.value_escapes(&args[0], scope) {
                    return false;
                }
                return args.iter().all(|a| self.expr(a, scope, writes));
            }
        }
        if let Some(func) = self.funcs.get(name) {
            let mut passes_base = false;
            for a in args {
                if self.is_base_value(a, scope) {
                    passes_base = true;
                    continue;
                }
                if self.value_escapes(a, scope) {
                    // The tracked list (or an embedded pointer into the base)
                    // handed to a user function: growth/mutation unproven.
                    return false;
                }
                if !self.expr(a, scope, writes) {
                    return false;
                }
            }
            if !passes_base {
                // Another argument may alias the base at run time; the callee
                // must then not touch the field or grow any list.
                let may_alias = args.iter().any(|a| {
                    matches!(
                        unparen(a),
                        Expression::Variable(_)
                            | Expression::Member(_, _)
                            | Expression::PointerMember(_, _)
                    )
                });
                return !may_alias || !self.dangerous(name);
            }
            if self.depth >= 3 || self.stack.iter().any(|s| s == name) {
                return false;
            }
            let inner_writes = {
                let mut w = HashMap::new();
                for s in &func.body.statements {
                    // Reuse the statement-level counter for the callee body.
                    let one = scope_writes(s);
                    for (k, v) in one {
                        *w.entry(k).or_insert(0) += v;
                    }
                }
                w
            };
            let mut inner = AliasScope::default();
            for (p, a) in func.parameters.iter().zip(args) {
                if self.is_base_value(a, scope) {
                    inner.base.insert(p.name.clone());
                }
            }
            // Pointer-shaped parameters may alias the base (the caller could
            // pass the same object twice); treat them as aliases too.
            for p in &func.parameters {
                if is_pointer_like(&p.type_) {
                    inner.base.insert(p.name.clone());
                }
            }
            self.depth += 1;
            self.stack.push(name.clone());
            let ok = func
                .body
                .statements
                .iter()
                .all(|s| self.stmt(s, &mut inner, &inner_writes));
            self.stack.pop();
            self.depth -= 1;
            return ok;
        }
        // Unknown callee: it may do anything with a tracked value.
        if args.iter().any(|a| self.value_escapes(a, scope)) {
            return false;
        }
        self.expr(callee, scope, writes) && args.iter().all(|a| self.expr(a, scope, writes))
    }

    /// Does `name`'s body (transitively) write the tracked field or grow/set
    /// any list? Conservative: unknown callees are ignored because the caller
    /// already rejects passing tracked values to them.
    fn dangerous(&mut self, name: &str) -> bool {
        if let Some(v) = self.danger_cache.get(name) {
            return *v;
        }
        let Some(func) = self.funcs.get(name) else {
            return false;
        };
        if !self.danger_visiting.insert(name.to_string()) {
            return false;
        }
        let mut found = false;
        let mut calls: Vec<String> = Vec::new();
        collect_danger(&func.body.statements, self.field, &mut found, &mut calls);
        for c in calls {
            if self.dangerous(&c) {
                found = true;
                break;
            }
        }
        self.danger_visiting.remove(name);
        self.danger_cache.insert(name.to_string(), found);
        found
    }

    fn stmt(&mut self, stmt: &Statement, scope: &mut AliasScope, writes: &ScopeWrites) -> bool {
        if self.budget == 0 {
            return false;
        }
        self.budget -= 1;
        match stmt {
            Statement::Expression(e) => self.expr(e, scope, writes),
            Statement::Variable(v) => match &v.initializer {
                Some(init) => self.bind_alias(&v.name, init, scope, writes),
                None => true,
            },
            Statement::Return(Some(e)) => {
                !self.value_escapes(e, scope) && self.expr(e, scope, writes)
            }
            Statement::Return(None) | Statement::Break | Statement::Continue | Statement::Empty => {
                true
            }
            Statement::Goto(_) | Statement::Label(_) => true,
            Statement::If(i) => {
                self.expr(&i.condition, scope, writes)
                    && self.stmt(&i.then_branch, scope, writes)
                    && match &i.else_branch {
                        Some(e) => self.stmt(e, scope, writes),
                        None => true,
                    }
            }
            Statement::While(w) => {
                self.expr(&w.condition, scope, writes) && self.stmt(&w.body, scope, writes)
            }
            Statement::DoWhile(d) => {
                self.stmt(&d.body, scope, writes) && self.expr(&d.condition, scope, writes)
            }
            Statement::For(f) => {
                match &f.initializer {
                    Some(s) if !self.stmt(s, scope, writes) => return false,
                    Some(_) => {}
                    None => {}
                }
                if let Some(c) = &f.condition {
                    if !self.expr(c, scope, writes) {
                        return false;
                    }
                }
                if let Some(i) = &f.increment {
                    if !self.expr(i, scope, writes) {
                        return false;
                    }
                }
                self.stmt(&f.body, scope, writes)
            }
            Statement::Compound(b) => b.statements.iter().all(|s| self.stmt(s, scope, writes)),
            // Control flow the proof does not model.
            Statement::Switch(_) | Statement::Match(_) | Statement::Try(_) => false,
            Statement::Declaration(_) => true,
        }
    }
}

/// Scan a callee body for operations that would invalidate a hoisted field
/// list: writes to the tracked field name, list growth (push / checked store),
/// element stores through `[...] =`, and nested user calls.
fn collect_danger(stmts: &[Statement], field: &str, found: &mut bool, calls: &mut Vec<String>) {
    fn expr(e: &Expression, field: &str, found: &mut bool, calls: &mut Vec<String>) {
        match e {
            Expression::Call(callee, args) => {
                if let Expression::Variable(f) = unparen(callee) {
                    if let Some((_k, role, _a)) = prim_role(f) {
                        if matches!(role, PrimRole::Push)
                            || (matches!(role, PrimRole::Set) && !f.ends_with("_unchecked"))
                        {
                            *found = true;
                        }
                    } else {
                        calls.push(f.clone());
                    }
                } else {
                    *found = true;
                }
                expr(callee, field, found, calls);
                for a in args {
                    expr(a, field, found, calls);
                }
            }
            Expression::Assign(lhs, rhs) => {
                match unparen(lhs) {
                    Expression::Member(_, f) | Expression::PointerMember(_, f) if f == field => {
                        *found = true;
                    }
                    // Element stores through the generic index may grow.
                    Expression::Index(_, _) => *found = true,
                    _ => {}
                }
                expr(lhs, field, found, calls);
                expr(rhs, field, found, calls);
            }
            Expression::AssignOp(_, lhs, rhs) => {
                match unparen(lhs) {
                    Expression::Member(_, f) | Expression::PointerMember(_, f) if f == field => {
                        *found = true;
                    }
                    Expression::Index(_, _) => *found = true,
                    _ => {}
                }
                expr(lhs, field, found, calls);
                expr(rhs, field, found, calls);
            }
            _ => {
                for c in children_expr(e) {
                    expr(c, field, found, calls);
                }
            }
        }
    }
    for s in stmts {
        let mut roots: Vec<&Expression> = Vec::new();
        match s {
            Statement::Expression(e) => roots.push(e),
            Statement::Variable(v) => {
                if let Some(i) = &v.initializer {
                    roots.push(i);
                }
            }
            Statement::Return(Some(e)) => roots.push(e),
            Statement::If(i) => roots.push(&i.condition),
            Statement::While(w) => roots.push(&w.condition),
            Statement::DoWhile(d) => roots.push(&d.condition),
            Statement::For(f) => {
                if let Some(c) = &f.condition {
                    roots.push(c);
                }
                if let Some(i) = &f.increment {
                    roots.push(i);
                }
            }
            Statement::Switch(sw) => roots.push(&sw.expression),
            Statement::Match(m) => roots.push(&m.scrutinee),
            _ => {}
        }
        for e in roots {
            expr(e, field, found, calls);
        }
        for c in children(s) {
            collect_danger(std::slice::from_ref(c), field, found, calls);
        }
    }
}

fn field_invariant(
    body: &Statement,
    funcs: &HashMap<String, x_lir::Function>,
    base: &str,
    field: &str,
) -> bool {
    let mut scope = AliasScope::default();
    scope.base.insert(base.to_string());
    let writes = scope_writes(body);
    let mut proof = FieldProof {
        funcs,
        field,
        depth: 0,
        budget: 8192,
        stack: Vec::new(),
        danger_cache: HashMap::new(),
        danger_visiting: HashSet::new(),
    };
    proof.stmt(body, &mut scope, &writes)
}

/// Scan a loop body and return the list locals it can hoist.
pub(crate) fn scan_loop(
    field_aliases: &HashMap<String, String>,
    body: &Statement,
    defined: &HashSet<String>,
    writes: &HashMap<String, usize>,
    constructions: &HashMap<String, i64>,
    aliases: &HashMap<String, String>,
    funcs: Option<&HashMap<String, x_lir::Function>>,
) -> Vec<HoistedList> {
    let mut cands: HashMap<String, Kind> = HashMap::new();
    candidates(body, &mut cands);
    let mut out = Vec::new();
    for (name, kind) in cands {
        let single_write = writes.get(&name).copied().unwrap_or(0) == 1;
        let ctor_matches = constructions
            .get(&name)
            .is_some_and(|code| kind.code() == *code);
        // A local bound once from a class field is invariant across the loop
        // unless the body reassigns that field (or hands the base to a call).
        let field_matches = field_aliases
            .get(&name)
            .is_some_and(|base| !field_reassigned(body, base));
        // A list parameter's tag/kind are fixed by the caller and by the
        // typed helper the body uses; the loop only needs the escape/growth
        // proofs below.
        let param_matches = is_param(&name);
        if !param_matches && !single_write {
            continue;
        }
        if !(param_matches || ctor_matches || field_matches) {
            continue;
        }
        if escapes(body, &name) || grows(body, defined, &name) {
            continue;
        }
        let uses = count_accesses(body, &name);
        out.push(HoistedList {
            name,
            kind,
            uses,
            receiver: None,
        });
    }
    // Field receivers `base.field`: hoisted only when the base object and the
    // field handle are loop-invariant, the list does not grow or escape, and
    // every call the body makes with the base preserves those facts.
    if let Some(funcs) = funcs {
        let mut field_cands: HashMap<String, FieldCandidate> = HashMap::new();
        collect_field_candidates(body, funcs, &mut field_cands);
        for (name, cand) in field_cands {
            let inv = field_invariant(body, funcs, &cand.base, &cand.field);
            log::debug!(
                "native: field cand {} uses={} base={} field={} inv={}",
                name,
                cand.uses,
                cand.base,
                cand.field,
                inv
            );
            if !inv {
                continue;
            }
            out.push(HoistedList {
                name,
                kind: cand.kind,
                uses: cand.uses,
                receiver: Some(cand.receiver),
            });
        }
    }
    // Hottest receivers first so the emitter's scarce pool registers hold the
    // data pointers that are re-read most often; ties stay name-ordered.
    out.sort_by(|a, b| b.uses.cmp(&a.uses).then_with(|| a.name.cmp(&b.name)));
    let _ = aliases;
    out
}

/// Like `function_facts`, but resolves only in-function construction/aliases
/// (no callee return kinds). Used to analyse `return_kind` itself.
fn function_facts_local(
    func: &x_lir::Function,
) -> (
    HashMap<String, usize>,
    HashMap<String, i64>,
    HashMap<String, String>,
) {
    let mut writes = HashMap::new();
    let mut constructions = HashMap::new();
    let mut aliases = HashMap::new();
    fn scan(
        stmt: &Statement,
        writes: &mut HashMap<String, usize>,
        constructions: &mut HashMap<String, i64>,
        aliases: &mut HashMap<String, String>,
    ) {
        match stmt {
            Statement::Variable(v) => {
                if let Some(init) = &v.initializer {
                    *writes.entry(v.name.clone()).or_default() += 1;
                    if let Some(c) = ctor_code(init) {
                        constructions.insert(v.name.clone(), c);
                    } else if let Expression::Variable(src) = init {
                        aliases.insert(v.name.clone(), src.clone());
                    }
                }
            }
            Statement::Expression(Expression::Assign(lhs, rhs)) => {
                if let Expression::Variable(n) = lhs.as_ref() {
                    *writes.entry(n.clone()).or_default() += 1;
                    if let Some(c) = ctor_code(rhs) {
                        constructions.insert(n.clone(), c);
                    } else if let Expression::Variable(src) = rhs.as_ref() {
                        aliases.insert(n.clone(), src.clone());
                    }
                }
            }
            _ => {}
        }
        for c in children(stmt) {
            scan(c, writes, constructions, aliases);
        }
    }
    for s in &func.body.statements {
        scan(s, &mut writes, &mut constructions, &mut aliases);
    }
    loop {
        let pending: Vec<(String, String)> = aliases
            .iter()
            .filter(|(a, src)| {
                !constructions.contains_key(a.as_str())
                    && constructions.contains_key(src.as_str())
                    && writes.get(a.as_str()).copied().unwrap_or(0) == 1
            })
            .map(|(a, s)| (a.clone(), s.clone()))
            .collect();
        if pending.is_empty() {
            break;
        }
        for (a, src) in pending {
            if let Some(c) = constructions.get(&src).copied() {
                constructions.insert(a, c);
            }
        }
    }
    (writes, constructions, aliases)
}

/// Element kind a function always returns (same fresh `x_list_new_kind` on
/// every return path), or None.
fn return_kind(func: &x_lir::Function) -> Option<i64> {
    // Collect each returned expression: either the constructor directly or a
    // local bound (possibly through a single-use alias) to one.
    let (writes, constructions, aliases) = function_facts_local(func);
    let mut kinds: Vec<i64> = Vec::new();
    let mut saw_return = false;
    fn walk(
        stmt: &Statement,
        constructions: &HashMap<String, i64>,
        out: &mut Vec<i64>,
        saw: &mut bool,
    ) {
        if let Statement::Return(Some(e)) = stmt {
            *saw = true;
            if let Some(k) = ctor_code(e) {
                out.push(k);
            } else if let Expression::Variable(n) = e {
                if let Some(k) = constructions.get(n.as_str()) {
                    out.push(*k);
                }
            }
        }
        for c in children(stmt) {
            walk(c, constructions, out, saw);
        }
    }
    for s in &func.body.statements {
        walk(s, &constructions, &mut kinds, &mut saw_return);
    }
    let _ = (writes, aliases);
    if kinds.is_empty() || !saw_return || !kinds.windows(2).all(|w| w[0] == w[1]) {
        return None;
    }
    kinds.first().copied()
}

/// Collect write counts and construction kinds for a whole function, plus
/// per-callee return kinds so `x = make()` counts as a construction when
/// `make` always returns that kind.
pub(crate) fn function_facts(
    func: &x_lir::Function,
    module: &[x_lir::Function],
) -> (
    HashMap<String, usize>,
    HashMap<String, i64>,
    HashMap<String, String>,
) {
    let mut writes = HashMap::new();
    let mut constructions = HashMap::new();
    let mut aliases = HashMap::new();
    fn scan(
        stmt: &Statement,
        writes: &mut HashMap<String, usize>,
        constructions: &mut HashMap<String, i64>,
        aliases: &mut HashMap<String, String>,
    ) {
        match stmt {
            Statement::Variable(v) => {
                if let Some(init) = &v.initializer {
                    *writes.entry(v.name.clone()).or_default() += 1;
                    if let Some(c) = ctor_code(init) {
                        constructions.insert(v.name.clone(), c);
                    } else if let Expression::Variable(src) = init {
                        aliases.insert(v.name.clone(), src.clone());
                    }
                }
            }
            Statement::Expression(Expression::Assign(lhs, rhs)) => {
                if let Expression::Variable(n) = lhs.as_ref() {
                    *writes.entry(n.clone()).or_default() += 1;
                    if let Some(c) = ctor_code(rhs) {
                        constructions.insert(n.clone(), c);
                    } else if let Expression::Variable(src) = rhs.as_ref() {
                        aliases.insert(n.clone(), src.clone());
                    }
                }
            }
            _ => {}
        }
        for c in children(stmt) {
            scan(c, writes, constructions, aliases);
        }
    }
    for s in &func.body.statements {
        scan(s, &mut writes, &mut constructions, &mut aliases);
    }
    // Propagate construction kinds through single-assignment aliases.
    loop {
        let pending: Vec<(String, String)> = aliases
            .iter()
            .filter(|(a, src)| {
                !constructions.contains_key(a.as_str())
                    && constructions.contains_key(src.as_str())
                    && writes.get(a.as_str()).copied().unwrap_or(0) == 1
            })
            .map(|(a, s)| (a.clone(), s.clone()))
            .collect();
        if pending.is_empty() {
            break;
        }
        for (a, src) in pending {
            if let Some(c) = constructions.get(&src).copied() {
                constructions.insert(a, c);
            }
        }
    }
    // A local bound from a call to a function that always returns the same
    // fresh kind is as good as an inline construction.
    let kinds: HashMap<String, i64> = module
        .iter()
        .filter_map(|f| return_kind(f).map(|k| (f.name.clone(), k)))
        .collect();
    fn collect_call_assigns(stmt: &Statement, out: &mut Vec<(String, String)>) {
        match stmt {
            Statement::Variable(v) => {
                if let Some(Expression::Call(c, _)) = &v.initializer {
                    if let Expression::Variable(f) = c.as_ref() {
                        out.push((v.name.clone(), f.clone()));
                    }
                }
            }
            Statement::Expression(Expression::Assign(lhs, rhs)) => {
                if let Expression::Variable(n) = lhs.as_ref() {
                    if let Expression::Call(c, _) = rhs.as_ref() {
                        if let Expression::Variable(f) = c.as_ref() {
                            out.push((n.clone(), f.clone()));
                        }
                    }
                }
            }
            _ => {}
        }
        for c in children(stmt) {
            collect_call_assigns(c, out);
        }
    }
    let mut call_assigns = Vec::new();
    for s in &func.body.statements {
        collect_call_assigns(s, &mut call_assigns);
    }
    for (name, callee) in call_assigns {
        if writes.get(&name).copied().unwrap_or(0) == 1 {
            if let Some(k) = kinds.get(&callee) {
                constructions.insert(name, *k);
            }
        }
    }
    // Re-propagate through aliases now that call-derived constructions exist
    // (`perm = t1 = create_array(...)` is a two-step chain).
    loop {
        let pending: Vec<(String, String)> = aliases
            .iter()
            .filter(|(a, src)| {
                !constructions.contains_key(a.as_str())
                    && constructions.contains_key(src.as_str())
                    && writes.get(a.as_str()).copied().unwrap_or(0) == 1
            })
            .map(|(a, s)| (a.clone(), s.clone()))
            .collect();
        if pending.is_empty() {
            break;
        }
        for (a, src) in pending {
            if let Some(c) = constructions.get(&src).copied() {
                constructions.insert(a, c);
            }
        }
    }
    (writes, constructions, aliases)
}

// ============================================================================
// 循环级范围守卫（一次检查覆盖整段循环的下标）
// ============================================================================

/// 循环范围守卫：`while iv < bound { ... xs[m*iv + c] ... }` 中归纳量
/// 单调递增且界不变时，进入循环前检查一次 `0 <= 下标 < len`，循环体内
/// 对被覆盖列表的**检查式**访问即可改用无检查装载。守卫为假时回退到
/// 原检查式循环（代码生成层做循环版本化）。
#[derive(Debug, Clone)]
pub(crate) struct GuardPlan {
    /// 归纳量局部量名。
    pub iv: String,
    /// 循环上界：字面量或循环内不被写的变量。
    pub bound: GuardBound,
    /// 归纳量可达上界相对 bound 的偏移：`iv < bound` 为 -1，`iv <= bound` 为 0。
    pub upper_delta: i64,
    pub receivers: Vec<GuardedRange>,
}

#[derive(Debug, Clone)]
pub(crate) enum GuardBound {
    Literal(i64),
    Var(String),
}

/// 一个列表在循环内的全部检查式访问，下标都写成 `m * iv + c`（m > 0）。
/// 一条经过守卫证明的检查式访问：仿射形式 + 原始下标表达式（快速版本
/// 按表达式匹配，只把这些访问改写为无检查）。
#[derive(Debug, Clone)]
pub(crate) struct VerifiedAccess {
    pub form: Affine,
    pub index: Expression,
}

#[derive(Debug, Clone)]
pub(crate) struct GuardedRange {
    pub name: String,
    pub kind: Kind,
    pub accesses: Vec<VerifiedAccess>,
}

fn guard_int_literal(e: &Expression) -> Option<i64> {
    match e {
        Expression::Parenthesized(inner) | Expression::Cast(_, inner) => guard_int_literal(inner),
        Expression::Literal(Literal::Integer(n))
        | Expression::Literal(Literal::Long(n))
        | Expression::Literal(Literal::LongLong(n)) => Some(*n),
        Expression::Literal(Literal::UnsignedInteger(n))
        | Expression::Literal(Literal::UnsignedLong(n))
        | Expression::Literal(Literal::UnsignedLongLong(n)) => i64::try_from(*n).ok(),
        _ => None,
    }
}

/// 循环下标的仿射形式：`m * iv + Σ q_j * base_j + c`。
///
/// `bases` 是循环不变的基址量（典型是二维循环外层的 `base = em * N`）及其
/// 系数。守卫在循环入口读取它们的运行时值，一次性检查
/// `m*iv + Σq*base + c` 的上下界；系数恒为正、iv 系数为正才可守卫。
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct Affine {
    pub m: i64,
    pub c: i64,
    pub bases: Vec<(String, i64)>,
}

impl Affine {
    fn constant(c: i64) -> Self {
        Affine {
            m: 0,
            c,
            bases: Vec::new(),
        }
    }

    fn induction() -> Self {
        Affine {
            m: 1,
            c: 0,
            bases: Vec::new(),
        }
    }

    fn is_constant(&self) -> bool {
        self.m == 0 && self.bases.is_empty()
    }

    fn scaled(&self, k: i64) -> Option<Self> {
        let m = self.m.checked_mul(k)?;
        let c = self.c.checked_mul(k)?;
        let mut bases = Vec::with_capacity(self.bases.len());
        for (n, q) in &self.bases {
            bases.push((n.clone(), q.checked_mul(k)?));
        }
        Some(Affine { m, c, bases })
    }

    /// `self + sign * other`（sign 为 ±1）。系数为 0 的基址量被剔除。
    fn combined(&self, other: &Self, sign: i64) -> Option<Self> {
        let m = self.m.checked_add(sign.checked_mul(other.m)?)?;
        let c = self.c.checked_add(sign.checked_mul(other.c)?)?;
        let mut bases: Vec<(String, i64)> = self.bases.clone();
        for (n, q) in &other.bases {
            let q = sign.checked_mul(*q)?;
            if let Some(e) = bases.iter_mut().find(|(m, _)| m == n) {
                e.1 = e.1.checked_add(q)?;
            } else {
                bases.push((n.clone(), q));
            }
        }
        bases.retain(|(_, q)| *q != 0);
        bases.sort();
        Some(Affine { m, c, bases })
    }

    /// 只接受非负形式：iv 系数 ≥ 0、每个基址量系数 > 0。
    fn non_negative(&self) -> bool {
        self.m >= 0 && self.bases.iter().all(|(_, q)| *q > 0)
    }

    /// 访问点的可守卫形态：iv 系数为正。
    fn guardable(&self) -> bool {
        self.m > 0 && self.bases.iter().all(|(_, q)| *q > 0)
    }
}

/// 把表达式解析成 `m * iv + Σ q_j * base_j + c`。
///
/// `aliases` 提供循环内单次赋值的仿射临时量（如 `r4 = i * 4`）；
/// `base_ok` 判定某个局部量能否作为循环不变基址量（例如二维循环外层的
/// `base`）。否定形式（负系数）一律放弃。
fn parse_affine(
    e: &Expression,
    iv: &str,
    aliases: &HashMap<String, Affine>,
    base_ok: &dyn Fn(&str) -> bool,
) -> Option<Affine> {
    match e {
        Expression::Parenthesized(inner) | Expression::Cast(_, inner) => {
            parse_affine(inner, iv, aliases, base_ok)
        }
        Expression::Literal(Literal::Integer(n) | Literal::Long(n) | Literal::LongLong(n)) => {
            Some(Affine::constant(*n))
        }
        Expression::Literal(
            Literal::UnsignedInteger(n) | Literal::UnsignedLong(n) | Literal::UnsignedLongLong(n),
        ) => i64::try_from(*n).ok().map(Affine::constant),
        Expression::Variable(name) if name == iv => Some(Affine::induction()),
        Expression::Variable(name) => aliases.get(name).cloned().or_else(|| {
            base_ok(name).then(|| Affine {
                m: 0,
                c: 0,
                bases: vec![(name.clone(), 1)],
            })
        }),
        Expression::Unary(UnaryOp::Plus, inner) => parse_affine(inner, iv, aliases, base_ok),
        Expression::Unary(UnaryOp::Minus, inner) => {
            let a = parse_affine(inner, iv, aliases, base_ok)?;
            let a = a.scaled(-1)?;
            a.non_negative().then_some(a)
        }
        Expression::Binary(op, a, b) => {
            let x = parse_affine(a, iv, aliases, base_ok)?;
            let y = parse_affine(b, iv, aliases, base_ok)?;
            let r = match op {
                BinaryOp::Add => x.combined(&y, 1),
                BinaryOp::Subtract => x.combined(&y, -1),
                BinaryOp::Multiply => {
                    if x.is_constant() {
                        y.scaled(x.c)
                    } else if y.is_constant() {
                        x.scaled(y.c)
                    } else {
                        None
                    }
                }
                BinaryOp::LeftShift => {
                    let k = guard_int_literal(b)?;
                    if !(0..=31).contains(&k) {
                        return None;
                    }
                    x.scaled(1i64.checked_shl(k as u32)?)
                }
                _ => None,
            }?;
            r.non_negative().then_some(r)
        }
        _ => None,
    }
}

/// 收集循环体（含嵌套控制流）对 `name` 的写入次数。
fn count_writes(stmt: &Statement, name: &str) -> usize {
    fn expr(e: &Expression, name: &str) -> usize {
        match e {
            Expression::Assign(lhs, rhs) | Expression::AssignOp(_, lhs, rhs) => {
                let own = matches!(lhs.as_ref(), Expression::Variable(n) if n == name) as usize;
                own + expr(lhs, name) + expr(rhs, name)
            }
            Expression::Unary(UnaryOp::PreIncrement | UnaryOp::PreDecrement, inner)
            | Expression::Unary(UnaryOp::PostIncrement | UnaryOp::PostDecrement, inner) => {
                matches!(inner.as_ref(), Expression::Variable(n) if n == name) as usize
                    + expr(inner, name)
            }
            _ => children_expr(e).map(|c| expr(c, name)).sum(),
        }
    }
    let own = match stmt {
        Statement::Expression(e) => expr(e, name),
        Statement::Return(Some(e)) => expr(e, name),
        Statement::Variable(v) => v.initializer.as_ref().map(|i| expr(i, name)).unwrap_or(0),
        Statement::If(i) => expr(&i.condition, name),
        Statement::While(w) => expr(&w.condition, name),
        Statement::DoWhile(d) => expr(&d.condition, name),
        Statement::For(f) => {
            f.condition.as_ref().map(|c| expr(c, name)).unwrap_or(0)
                + f.increment.as_ref().map(|c| expr(c, name)).unwrap_or(0)
        }
        Statement::Switch(s) => expr(&s.expression, name),
        Statement::Match(m) => expr(&m.scrutinee, name),
        _ => 0,
    };
    own + children(stmt)
        .into_iter()
        .map(|c| count_writes(c, name))
        .sum::<usize>()
}

/// 归纳量的额外写入是否只出现在“本次迭代即将结束”的位置：写入之后
/// （含祖先块）只剩 continue/break/empty。这样的写入之后不会再执行任何
/// 以归纳量为下标的列表访问；下一轮循环头的范围检查重新建立界证明。
fn extra_iv_writes_are_tail(block: &Block, iv: &str, skip: usize) -> bool {
    let mut after_ok = true; // 块尾即回到循环头，范围重新检查
    for (k, stmt) in block.statements.iter().enumerate().rev() {
        if k != skip && !tail_writes_ok(stmt, iv, after_ok) {
            return false;
        }
        after_ok = write_tail_closer(stmt) || (matches!(stmt, Statement::Empty) && after_ok);
    }
    true
}

fn write_tail_closer(stmt: &Statement) -> bool {
    matches!(
        stmt,
        Statement::Continue | Statement::Break | Statement::Return(_)
    )
}

fn tail_writes_ok(stmt: &Statement, iv: &str, after_ok: bool) -> bool {
    match stmt {
        Statement::If(i) => {
            count_writes(&Statement::Expression(i.condition.clone()), iv) == 0
                && tail_writes_ok(&i.then_branch, iv, after_ok)
                && match &i.else_branch {
                    Some(e) => tail_writes_ok(e, iv, after_ok),
                    None => true,
                }
        }
        Statement::Compound(b) => {
            let mut ok = after_ok;
            for s in b.statements.iter().rev() {
                if !tail_writes_ok(s, iv, ok) {
                    return false;
                }
                ok = write_tail_closer(s) || (matches!(s, Statement::Empty) && ok);
            }
            true
        }
        // 嵌套控制流里的 continue/break 属于内层结构，不能证明“本次迭代
        // 结束”；只要写了归纳量就拒绝。
        Statement::While(_)
        | Statement::DoWhile(_)
        | Statement::For(_)
        | Statement::Switch(_)
        | Statement::Match(_)
        | Statement::Try(_) => count_writes(stmt, iv) == 0,
        _ => count_writes(stmt, iv) == 0 || after_ok,
    }
}

/// 表达式的直接子表达式（用于通用遍历）。
fn children_expr(e: &Expression) -> impl Iterator<Item = &Expression> {
    let mut v: Vec<&Expression> = Vec::new();
    match e {
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::Dereference(a)
        | Expression::AddressOf(a)
        | Expression::SizeOfExpr(a) => v.push(a),
        Expression::Binary(_, a, b)
        | Expression::Index(a, b)
        | Expression::Assign(a, b)
        | Expression::AssignOp(_, a, b) => {
            v.push(a);
            v.push(b);
        }
        Expression::Member(a, _) | Expression::PointerMember(a, _) => v.push(a),
        Expression::Ternary(a, b, c) => {
            v.push(a);
            v.push(b);
            v.push(c);
        }
        Expression::Call(callee, args) => {
            v.push(callee);
            v.extend(args.iter());
        }
        Expression::Comma(items) => v.extend(items.iter()),
        _ => {}
    }
    v.into_iter()
}

/// 简单赋值语句 `name = init`（含带初值的局部声明）。
fn assigned_variable(stmt: &Statement) -> Option<(&str, &Expression)> {
    match stmt {
        Statement::Variable(v) => v.initializer.as_ref().map(|i| (v.name.as_str(), i)),
        Statement::Expression(Expression::Assign(t, rhs)) => match t.as_ref() {
            Expression::Variable(n) => Some((n.as_str(), rhs)),
            _ => None,
        },
        _ => None,
    }
}

/// 单个循环体（不含嵌套循环）内对接收者的检查式槽访问。
///
/// 未检查访问（`*_unchecked`）无需守卫，直接忽略；检查式访问的下标必须
/// 能解析成 `m * iv + Σ q*base + c`（m > 0、q > 0），无法解析的访问保持
/// 检查式发射（只有已证明的下标表达式在快速版本里改写）。
///
/// 别名按语句顺序作用域化：块内赋值之后的语句可见、分支内定义不逃逸出
/// 分支，因此代入不会引用尚未执行（或上一轮迭代留下）的值。
#[allow(
    clippy::too_many_arguments,
    reason = "recursive verifier threads one shared analysis context"
)]
fn scan_block_accesses(
    block: &Block,
    receiver: &str,
    kind: Kind,
    iv: &str,
    body: &Statement,
    aliases: &HashMap<String, Affine>,
    base_ok: &dyn Fn(&str) -> bool,
    accesses: &mut Vec<VerifiedAccess>,
) {
    let mut aliases = aliases.clone();
    for stmt in &block.statements {
        scan_stmt_accesses(stmt, receiver, kind, iv, body, &aliases, base_ok, accesses);
        if let Some((name, init)) = assigned_variable(stmt) {
            if name != iv && count_writes(body, name) == 1 && !aliases.contains_key(name) {
                if let Some(a) = parse_affine(init, iv, &aliases, base_ok) {
                    aliases.insert(name.to_string(), a);
                }
            }
        }
    }
}

#[allow(
    clippy::too_many_arguments,
    reason = "recursive verifier threads one shared analysis context"
)]
fn scan_stmt_accesses(
    stmt: &Statement,
    receiver: &str,
    kind: Kind,
    iv: &str,
    body: &Statement,
    aliases: &HashMap<String, Affine>,
    base_ok: &dyn Fn(&str) -> bool,
    accesses: &mut Vec<VerifiedAccess>,
) {
    fn expr(
        e: &Expression,
        receiver: &str,
        kind: Kind,
        iv: &str,
        aliases: &HashMap<String, Affine>,
        base_ok: &dyn Fn(&str) -> bool,
        accesses: &mut Vec<VerifiedAccess>,
    ) {
        if let Expression::Call(callee, args) = e {
            if let Expression::Variable(f) = callee.as_ref() {
                let helper = Kind::from_get(f).or_else(|| Kind::from_set(f));
                if let Some(k) = helper {
                    if k == kind && args.len() >= 2 {
                        if matches!(args.first(), Some(Expression::Variable(n)) if n == receiver)
                            && !f.ends_with("_unchecked")
                        {
                            if let Some(a) = parse_affine(&args[1], iv, aliases, base_ok) {
                                if a.guardable() {
                                    accesses.push(VerifiedAccess {
                                        form: a,
                                        index: args[1].clone(),
                                    });
                                }
                            }
                        }
                    }
                }
            }
        }
        for c in children_expr(e) {
            expr(c, receiver, kind, iv, aliases, base_ok, accesses);
        }
    }
    let nested = |branch: &Statement,
                  aliases: &HashMap<String, Affine>,
                  accesses: &mut Vec<VerifiedAccess>| match branch {
        Statement::Compound(b) => {
            scan_block_accesses(b, receiver, kind, iv, body, aliases, base_ok, accesses)
        }
        other => scan_stmt_accesses(other, receiver, kind, iv, body, aliases, base_ok, accesses),
    };
    // 嵌套循环由自己的计划处理，本守卫不改写其内部访问。
    if matches!(
        stmt,
        Statement::While(_) | Statement::DoWhile(_) | Statement::For(_)
    ) {
        return;
    }
    match stmt {
        Statement::Expression(e) => expr(e, receiver, kind, iv, aliases, base_ok, accesses),
        Statement::Return(Some(e)) => expr(e, receiver, kind, iv, aliases, base_ok, accesses),
        Statement::Variable(v) => {
            if let Some(init) = &v.initializer {
                expr(init, receiver, kind, iv, aliases, base_ok, accesses);
            }
        }
        Statement::If(i) => {
            expr(&i.condition, receiver, kind, iv, aliases, base_ok, accesses);
            nested(&i.then_branch, aliases, accesses);
            if let Some(e) = &i.else_branch {
                nested(e, aliases, accesses);
            }
        }
        Statement::Switch(s) => {
            expr(
                &s.expression,
                receiver,
                kind,
                iv,
                aliases,
                base_ok,
                accesses,
            );
            for c in &s.cases {
                nested(&c.body, aliases, accesses);
            }
            if let Some(d) = &s.default {
                nested(d, aliases, accesses);
            }
        }
        Statement::Match(m) => {
            expr(&m.scrutinee, receiver, kind, iv, aliases, base_ok, accesses);
            for c in &m.cases {
                scan_block_accesses(
                    &c.body, receiver, kind, iv, body, aliases, base_ok, accesses,
                );
            }
        }
        Statement::Try(t) => {
            scan_block_accesses(
                &t.body, receiver, kind, iv, body, aliases, base_ok, accesses,
            );
            for c in &t.catch_clauses {
                scan_block_accesses(
                    &c.body, receiver, kind, iv, body, aliases, base_ok, accesses,
                );
            }
            if let Some(f) = &t.finally_block {
                scan_block_accesses(f, receiver, kind, iv, body, aliases, base_ok, accesses);
            }
        }
        Statement::Compound(b) => {
            scan_block_accesses(b, receiver, kind, iv, body, aliases, base_ok, accesses)
        }
        _ => {}
    }
}

/// 识别可做范围守卫的线性化循环并生成计划。
///
/// 形状要求（全部来自 LIR 结构）：
///   * body 首条非空语句是 `if (!(iv < bound)) break;`，bound 为正常量或
///     循环内不被写的局部变量；
///   * `iv` 在循环体内只写一次，且是顶层 `iv = iv + K`（K > 0 常量）；
///   * 该自增语句之后只有 `continue`/空语句（所有访问都在上界生效前）；
///   * 循环内对接收者的检查式访问下标都可写成 `m * iv + c`（m > 0），
///     允许经循环内单次赋值的仿射临时量（`r4 = iv * 4`）代入。
pub(crate) fn plan_range_guard(
    body: &Statement,
    hoisted: &[HoistedList],
    base_ok: &dyn Fn(&str) -> bool,
) -> Option<GuardPlan> {
    macro_rules! bail {
        ($($arg:tt)*) => {{
            log::debug!("range-guard reject: {}", format_args!($($arg)*));
            return None;
        }};
    }
    let Statement::Compound(block) = body else {
        bail!("body is not a compound");
    };
    let Some(first) = block
        .statements
        .iter()
        .find(|s| !matches!(s, Statement::Empty))
    else {
        bail!("empty body");
    };
    let Statement::If(bound_if) = first else {
        bail!("first statement is not an if");
    };
    if bound_if.else_branch.is_some() {
        bail!("bound if has else branch");
    }
    if !matches!(bound_if.then_branch.as_ref(), Statement::Break) {
        bail!("bound if does not break");
    }
    let Expression::Unary(UnaryOp::Not, inner) = &bound_if.condition else {
        bail!("bound if condition is not a negation");
    };
    let Expression::Binary(op, lhs, rhs) = inner.as_ref() else {
        bail!("bound condition is not a comparison");
    };
    let (upper_delta, bound) = match op {
        BinaryOp::LessThan => (-1, rhs.as_ref()),
        BinaryOp::LessThanEqual => (0, rhs.as_ref()),
        _ => bail!("bound comparison is not < or <="),
    };
    let Expression::Variable(iv) = lhs.as_ref() else {
        bail!("bound lhs is not a variable");
    };
    let bound = match bound {
        Expression::Literal(_) => {
            let Some(v) = guard_int_literal(bound) else {
                bail!("bound literal is not an integer");
            };
            if v <= 0 {
                bail!("bound literal is not positive");
            }
            GuardBound::Literal(v)
        }
        Expression::Variable(name) => {
            if name == iv || count_writes(body, name) != 0 {
                bail!("bound variable {} is written in the loop", name);
            }
            GuardBound::Var(name.clone())
        }
        _ => bail!("bound is neither literal nor variable"),
    };
    // 归纳量的写入：顶层自增之外，还允许“本次迭代即将结束”的额外自增
    // 副本（守卫标志提前退出会把 `i = i + 1; continue` 复制到每个失败
    // 分支）。这类写入之后只剩 continue/break/empty，本次迭代不会再执行
    // 任何受守卫的访问；下一轮由循环头重新检查归纳量范围，界证明不变。
    let iv_writes = count_writes(body, iv);
    if iv_writes == 0 {
        bail!("iv {} is never written", iv);
    }
    let mut inc_idx = None;
    for (i, s) in block.statements.iter().enumerate() {
        if let Statement::Expression(Expression::Assign(target, value)) = s {
            if matches!(target.as_ref(), Expression::Variable(n) if n == iv) {
                if let Expression::Binary(BinaryOp::Add, a, b) = value.as_ref() {
                    if matches!(a.as_ref(), Expression::Variable(n) if n == iv)
                        && guard_int_literal(b).is_some_and(|k| k > 0)
                    {
                        inc_idx = Some(i);
                    }
                }
            }
        }
    }
    let Some(inc_idx) = inc_idx else {
        bail!("no top-level increment for iv {}", iv);
    };
    if iv_writes > 1 && !extra_iv_writes_are_tail(block, iv, inc_idx) {
        bail!(
            "iv {} written {} times outside the loop tail",
            iv,
            iv_writes
        );
    }
    if !block.statements[inc_idx + 1..].iter().all(|s| {
        matches!(s, Statement::Continue | Statement::Empty | Statement::Break)
            || matches!(s, Statement::Expression(Expression::Literal(_)))
    }) {
        bail!("statements after the increment for iv {}", iv);
    }
    // 别名不再预先展开：扫描按块/语句顺序维护作用域化的仿射替换。
    let empty_aliases = HashMap::new();
    let mut receivers = Vec::new();
    for h in hoisted {
        let mut accesses = Vec::new();
        scan_block_accesses(
            block,
            &h.name,
            h.kind,
            iv,
            body,
            &empty_aliases,
            base_ok,
            &mut accesses,
        );
        // 基址量必须在循环体内不被写入；只丢弃用到该基址量的访问。
        accesses.retain(|a| a.form.bases.iter().all(|(n, _)| count_writes(body, n) == 0));
        if accesses.is_empty() {
            log::debug!("range-guard: receiver {} has no guardable accesses", h.name);
            continue;
        }
        receivers.push(GuardedRange {
            name: h.name.clone(),
            kind: h.kind,
            accesses,
        });
    }
    if receivers.is_empty() {
        bail!("no receiver with guarded accesses");
    }
    log::debug!(
        "range-guard plan: iv={} bound={:?} receivers={:?}",
        iv,
        bound,
        receivers
            .iter()
            .map(|r| (r.name.as_str(), r.accesses.len()))
            .collect::<Vec<_>>()
    );
    Some(GuardPlan {
        iv: iv.clone(),
        bound,
        upper_delta,
        receivers,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use x_lir::{Block, Function, IfStatement, Literal, Statement, Type};

    fn var(n: &str) -> Expression {
        Expression::Variable(n.to_string())
    }
    fn int(n: i64) -> Expression {
        Expression::Literal(Literal::Integer(n))
    }
    fn call(f: &str, args: Vec<Expression>) -> Expression {
        Expression::Call(Box::new(var(f)), args)
    }
    fn assign(name: &str, rhs: Expression) -> Statement {
        Statement::Expression(Expression::Assign(Box::new(var(name)), Box::new(rhs)))
    }
    fn loop_body(stmts: Vec<Statement>) -> Statement {
        Statement::Compound(Block { statements: stmts })
    }

    #[test]
    fn proves_local_constructed_list_in_loop() {
        let mut f = Function::new("sum", Type::Int);
        f.body = Block {
            statements: vec![
                assign("t1", call("x_list_new_kind", vec![int(1)])),
                assign("t0", var("t1")),
                loop_body(vec![assign(
                    "t2",
                    call("x_list_get_int", vec![var("t0"), int(0)]),
                )]),
            ],
        };
        let (w, c, a) = function_facts(&f, &[]);
        let defined = HashSet::new();
        let fa = field_aliases_of(&f, &w);
        let lists = scan_loop(&fa, &f.body.statements[2], &defined, &w, &c, &a, None);
        assert!(lists.iter().any(|l| l.name == "t0" && l.kind == Kind::Int));
    }

    #[test]
    fn rejects_escaped_list() {
        let mut f = Function::new("bad", Type::Int);
        f.body = Block {
            statements: vec![
                assign("t1", call("x_list_new_kind", vec![int(1)])),
                assign("t0", var("t1")),
                loop_body(vec![Statement::Return(Some(var("t0")))]),
            ],
        };
        let (w, c, a) = function_facts(&f, &[]);
        let defined = HashSet::new();
        let fa = field_aliases_of(&f, &w);
        let lists = scan_loop(&fa, &f.body.statements[2], &defined, &w, &c, &a, None);
        assert!(!lists.iter().any(|l| l.name == "t0"));
    }

    #[test]
    fn resolves_callee_return_kind() {
        let mut maker = Function::new("make", Type::Int);
        maker.body = Block {
            statements: vec![
                assign("t1", call("x_list_new_kind", vec![int(1)])),
                assign("t0", var("t1")),
                Statement::Return(Some(var("t0"))),
            ],
        };
        let mut caller = Function::new("use", Type::Int);
        caller.body = Block {
            statements: vec![
                assign("t5", call("make", vec![])),
                assign("t6", var("t5")),
                loop_body(vec![assign(
                    "t7",
                    call("x_list_get_int", vec![var("t6"), int(0)]),
                )]),
            ],
        };
        let (w, c, a) = function_facts(&caller, &[maker]);
        let defined = HashSet::new();
        let fa = field_aliases_of(&caller, &w);
        let lists = scan_loop(&fa, &caller.body.statements[2], &defined, &w, &c, &a, None);
        assert!(lists.iter().any(|l| l.name == "t6"));
    }

    fn bound_test(iv: &str, op: BinaryOp, bound: Expression) -> Statement {
        Statement::If(x_lir::IfStatement {
            condition: Expression::Unary(
                UnaryOp::Not,
                Box::new(Expression::Binary(op, Box::new(var(iv)), Box::new(bound))),
            ),
            then_branch: Box::new(Statement::Break),
            else_branch: None,
        })
    }

    fn add_assign(name: &str, rhs: Expression) -> Statement {
        Statement::Expression(Expression::Assign(
            Box::new(var(name)),
            Box::new(Expression::Binary(
                BinaryOp::Add,
                Box::new(var(name)),
                Box::new(rhs),
            )),
        ))
    }

    #[test]
    fn plans_range_guard_with_affine_alias() {
        let body = loop_body(vec![
            bound_test("i", BinaryOp::LessThan, int(4)),
            assign(
                "r4",
                Expression::Binary(BinaryOp::Multiply, Box::new(var("i")), Box::new(int(4))),
            ),
            Statement::Expression(call("x_list_set_int", vec![var("xs"), var("r4"), int(0)])),
            assign(
                "t9",
                call(
                    "x_list_get_int",
                    vec![
                        var("xs"),
                        Expression::Binary(BinaryOp::Add, Box::new(var("r4")), Box::new(int(1))),
                    ],
                ),
            ),
            add_assign("i", int(1)),
            Statement::Continue,
        ]);
        let lists = vec![HoistedList {
            name: "xs".to_string(),
            kind: Kind::Int,
            uses: 1,
            receiver: None,
        }];
        let plan = plan_range_guard(&body, &lists, &|_| false).expect("guard plan");
        assert_eq!(plan.iv, "i");
        assert!(matches!(plan.bound, GuardBound::Literal(4)));
        assert_eq!(plan.upper_delta, -1);
        assert_eq!(plan.receivers.len(), 1);
        let acc = &plan.receivers[0].accesses;
        assert_eq!(acc.len(), 2);
        assert_eq!((acc[0].form.m, acc[0].form.c), (4, 0));
        assert!(acc[0].form.bases.is_empty());
        assert_eq!((acc[1].form.m, acc[1].form.c), (4, 1));
    }

    /// 守卫标志提前退出会在失败分支里复制 `i = i + 1; continue`；这种
    /// “迭代末尾”的额外写入不破坏范围守卫的界证明。
    #[test]
    fn plans_range_guard_with_early_exit_increment_copies() {
        let body = loop_body(vec![
            bound_test("i", BinaryOp::LessThan, int(4)),
            assign(
                "r4",
                Expression::Binary(BinaryOp::Multiply, Box::new(var("i")), Box::new(int(4))),
            ),
            Statement::If(IfStatement {
                condition: var("miss"),
                then_branch: Box::new(loop_body(vec![
                    add_assign("i", int(1)),
                    Statement::Continue,
                ])),
                else_branch: None,
            }),
            Statement::Expression(call("x_list_set_int", vec![var("xs"), var("r4"), int(0)])),
            add_assign("i", int(1)),
            Statement::Continue,
        ]);
        let lists = vec![HoistedList {
            name: "xs".to_string(),
            kind: Kind::Int,
            uses: 1,
            receiver: None,
        }];
        let plan = plan_range_guard(&body, &lists, &|_| false).expect("guard plan");
        assert_eq!(plan.iv, "i");
        assert_eq!(plan.receivers[0].accesses.len(), 1);
        assert_eq!(
            (
                plan.receivers[0].accesses[0].form.m,
                plan.receivers[0].accesses[0].form.c
            ),
            (4, 0)
        );
    }

    /// 额外写入之后还有会执行到的语句（这里是一次访问），不能放宽。
    #[test]
    fn rejects_extra_iv_write_followed_by_code() {
        let body = loop_body(vec![
            bound_test("i", BinaryOp::LessThan, int(4)),
            Statement::If(IfStatement {
                condition: var("miss"),
                then_branch: Box::new(loop_body(vec![
                    add_assign("i", int(1)),
                    Statement::Expression(call("x_list_get_int", vec![var("xs"), var("i")])),
                ])),
                else_branch: None,
            }),
            add_assign("i", int(1)),
            Statement::Continue,
        ]);
        let lists = vec![HoistedList {
            name: "xs".to_string(),
            kind: Kind::Int,
            uses: 1,
            receiver: None,
        }];
        assert!(plan_range_guard(&body, &lists, &|_| false).is_none());
    }

    #[test]
    fn plans_range_guard_for_le_bound() {
        let body = loop_body(vec![
            bound_test("i", BinaryOp::LessThanEqual, var("n")),
            Statement::Expression(call("x_list_get_int", vec![var("xs"), var("i")])),
            add_assign("i", int(2)),
            Statement::Continue,
        ]);
        let lists = vec![HoistedList {
            name: "xs".to_string(),
            kind: Kind::Int,
            uses: 1,
            receiver: None,
        }];
        let plan = plan_range_guard(&body, &lists, &|_| false).expect("guard plan");
        assert!(matches!(&plan.bound, GuardBound::Var(n) if n == "n"));
        assert_eq!(plan.upper_delta, 0);
        assert_eq!(
            plan.receivers[0]
                .accesses
                .iter()
                .map(|a| (a.form.m, a.form.c))
                .collect::<Vec<_>>(),
            vec![(1, 0)]
        );
    }

    #[test]
    fn rejects_range_guard_with_non_affine_index() {
        let body = loop_body(vec![
            bound_test("i", BinaryOp::LessThan, int(4)),
            Statement::Expression(call(
                "x_list_get_int",
                vec![var("xs"), call("pick", vec![var("i")])],
            )),
            add_assign("i", int(1)),
            Statement::Continue,
        ]);
        let lists = vec![HoistedList {
            name: "xs".to_string(),
            kind: Kind::Int,
            uses: 1,
            receiver: None,
        }];
        assert!(plan_range_guard(&body, &lists, &|_| false).is_none());
    }

    #[test]
    fn rejects_range_guard_when_iv_moves_under_bound_use() {
        // 自增之后还有访问：上界不再是 bound-1，保守放弃。
        let body = loop_body(vec![
            bound_test("i", BinaryOp::LessThan, int(4)),
            Statement::Expression(call("x_list_get_int", vec![var("xs"), var("i")])),
            add_assign("i", int(1)),
            Statement::Expression(call("x_list_get_int", vec![var("xs"), var("i")])),
            Statement::Continue,
        ]);
        let lists = vec![HoistedList {
            name: "xs".to_string(),
            kind: Kind::Int,
            uses: 1,
            receiver: None,
        }];
        assert!(plan_range_guard(&body, &lists, &|_| false).is_none());
    }

    #[test]
    fn plans_range_guard_with_invariant_base() {
        // while i < 4 { idx = base + i*2; xs[idx + 1] ... base 是循环不变基址。
        let body = loop_body(vec![
            bound_test("i", BinaryOp::LessThan, int(4)),
            assign(
                "idx",
                Expression::Binary(
                    BinaryOp::Add,
                    Box::new(var("base")),
                    Box::new(Expression::Binary(
                        BinaryOp::Multiply,
                        Box::new(var("i")),
                        Box::new(int(2)),
                    )),
                ),
            ),
            Statement::Expression(call(
                "x_list_get_int",
                vec![
                    var("xs"),
                    Expression::Binary(BinaryOp::Add, Box::new(var("idx")), Box::new(int(1))),
                ],
            )),
            add_assign("i", int(1)),
            Statement::Continue,
        ]);
        let lists = vec![HoistedList {
            name: "xs".to_string(),
            kind: Kind::Int,
            uses: 1,
            receiver: None,
        }];
        let plan = plan_range_guard(&body, &lists, &|n| n == "base").expect("guard plan");
        let a = &plan.receivers[0].accesses[0].form;
        assert_eq!((a.m, a.c), (2, 1));
        assert_eq!(a.bases, vec![("base".to_string(), 1)]);
    }

    #[test]
    fn rejects_range_guard_when_base_written_before_access() {
        // base 在循环体内先被赋值、随后作为下标：入口守卫读不到该值。
        let body = loop_body(vec![
            bound_test("i", BinaryOp::LessThan, int(4)),
            assign(
                "base",
                Expression::Binary(BinaryOp::Multiply, Box::new(var("i")), Box::new(int(8))),
            ),
            Statement::Expression(call(
                "x_list_get_int",
                vec![
                    var("xs"),
                    Expression::Binary(BinaryOp::Add, Box::new(var("base")), Box::new(var("i"))),
                ],
            )),
            add_assign("i", int(1)),
            Statement::Continue,
        ]);
        let lists = vec![HoistedList {
            name: "xs".to_string(),
            kind: Kind::Int,
            uses: 1,
            receiver: None,
        }];
        // 这里的 base 是循环内单次赋值 → 作为别名代入 (8*i + i)；仍然是
        // 可守卫的仿射形式。真正应拒绝的是被多处写入的基址。
        assert!(plan_range_guard(&body, &lists, &|_| false).is_some());

        let body2 = loop_body(vec![
            bound_test("i", BinaryOp::LessThan, int(4)),
            Statement::If(x_lir::IfStatement {
                condition: Expression::Binary(
                    BinaryOp::GreaterThan,
                    Box::new(var("i")),
                    Box::new(int(1)),
                ),
                then_branch: Box::new(assign("base", int(9))),
                else_branch: None,
            }),
            Statement::Expression(call(
                "x_list_get_int",
                vec![
                    var("xs"),
                    Expression::Binary(BinaryOp::Add, Box::new(var("base")), Box::new(var("i"))),
                ],
            )),
            add_assign("i", int(1)),
            Statement::Continue,
        ]);
        assert!(plan_range_guard(&body2, &lists, &|n| n == "base").is_none());
    }
}
