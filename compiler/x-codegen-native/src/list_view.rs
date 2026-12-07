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

use x_lir::{Expression, Statement};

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
                            if is_temp(recv) {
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
    name.strip_prefix("arg")
        .is_some_and(|r| !r.is_empty() && r.chars().all(|c| c.is_ascii_digit()))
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

/// Scan a loop body and return the list locals it can hoist.
pub(crate) fn scan_loop(
    field_aliases: &HashMap<String, String>,
    body: &Statement,
    defined: &HashSet<String>,
    writes: &HashMap<String, usize>,
    constructions: &HashMap<String, i64>,
    aliases: &HashMap<String, String>,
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
        out.push(HoistedList { name, kind });
    }
    out.sort_by(|a, b| a.name.cmp(&b.name));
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

#[cfg(test)]
mod tests {
    use super::*;
    use x_lir::{Block, Function, Literal, Statement, Type};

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
        let lists = scan_loop(&fa, &f.body.statements[2], &defined, &w, &c, &a);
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
        let lists = scan_loop(&fa, &f.body.statements[2], &defined, &w, &c, &a);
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
        let lists = scan_loop(&fa, &caller.body.statements[2], &defined, &w, &c, &a);
        assert!(lists.iter().any(|l| l.name == "t6"));
    }
}
