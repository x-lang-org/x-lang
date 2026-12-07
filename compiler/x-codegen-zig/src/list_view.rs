//! Loop-hoisted typed-list access for the Zig backend.
//!
//! X lists are runtime `XList` objects carried as `XValue*` handles. Every
//! `xs[i]` chases handle → `XList` → `data` and re-checks tag/kind before
//! touching a slot. Inside a hot loop the handle is constant and the element
//! kind is a property of the allocation, so both can be resolved once before
//! entering the loop; the body then indexes a cached slot pointer.
//!
//! The pass rewrites only accesses it can *prove*, from LIR shape alone:
//!   * the receiver is a local (`t<N>`) that is assigned exactly once, by
//!     `x_list_new_kind(<kind>)` (never a parameter, field, or alias),
//!   * the loop body never grows the list (`array_push`, `x_list_push*`), and
//!     never calls an X function defined in this module (it could push),
//!   * the loop body mentions that local only as the receiver of a slot
//!     helper call.
//!
//! For each proven loop the emitter writes, inside a block wrapping the loop:
//!
//! ```zig
//! const __xl13_d = __x_list_data(_t13);
//! const __xl13_l = x_list_len(_t13);
//! ```
//!
//! and rewrites the body's `__x_list_get_int(_t13, i)` to
//! `__xl13_get_int(__xl13_d, __xl13_l, i)` (same for set/other kinds). The
//! helper indexes the pinned `data` pointer and checks `i` against the pinned
//! length, matching the per-element helpers' out-of-range semantics (read →
//! 0/""/0.0, write → no-op) while removing the per-access tag/kind checks.
//!
//! `x_list_data` re-reads `XValue.tag` once per loop, not per element. The
//! loop body cannot change the list's kind (`x_list_new_kind` is a growth
//! call, so its presence bails out), and the length is re-checked per access,
//! so no access can escape unrelated memory. Lists the pass cannot prove keep
//! the per-element helpers unchanged.

use std::collections::{HashMap, HashSet};

use x_lir::{BinaryOp, Block, Expression, Function, Initializer, Literal, Statement};

/// Slot helpers the pass rewrites, with their `x_list_new_kind` code and the
/// Zig type of the stored slot.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub(crate) enum ListKind {
    Int,
    F64,
    Str,
    Ptr,
}

impl ListKind {
    pub(crate) fn from_get(name: &str) -> Option<ListKind> {
        Some(match name {
            "x_list_get_int" | "x_list_get_int_unchecked" => ListKind::Int,
            "x_list_get_double" | "x_list_get_double_unchecked" => ListKind::F64,
            "x_list_get_str" => ListKind::Str,
            "x_list_get_ptr" => ListKind::Ptr,
            _ => return None,
        })
    }

    pub(crate) fn from_set(name: &str) -> Option<ListKind> {
        Some(match name {
            "x_list_set_int" | "x_list_set_int_unchecked" => ListKind::Int,
            "x_list_set_double" | "x_list_set_double_unchecked" => ListKind::F64,
            "x_list_set_str" => ListKind::Str,
            "x_list_set_ptr" => ListKind::Ptr,
            _ => return None,
        })
    }

    /// True when the runtime kind code of a `x_list_new_kind` allocation
    /// matches the slot kind this helper accesses.
    fn matches_code(self, code: i64) -> bool {
        self == match code {
            1 => ListKind::Int,
            2 => ListKind::F64,
            3 => ListKind::Str,
            4 => ListKind::Ptr,
            _ => return false,
        }
    }

    pub(crate) fn zig_suffix(self) -> &'static str {
        match self {
            ListKind::Int => "int",
            ListKind::F64 => "double",
            ListKind::Str => "str",
            ListKind::Ptr => "ptr",
        }
    }
}

fn is_temp(name: &str) -> bool {
    name.strip_prefix('t')
        .or_else(|| name.strip_prefix("_t"))
        .is_some_and(|rest| !rest.is_empty() && rest.chars().all(|c| c.is_ascii_digit()))
}

/// Formal parameters (`arg0`, `arg1`, ...) are sound candidates: the MIR only
/// emits a typed slot helper when its own type analysis proved the receiver is
/// a `List(elem)` of that element kind. A parameter used exclusively through
/// one kind's helpers is therefore that kind at every call site the type
/// checker accepts.
fn is_param(name: &str) -> bool {
    name.strip_prefix("arg")
        .is_some_and(|rest| !rest.is_empty() && rest.chars().all(|c| c.is_ascii_digit()))
}

fn is_growth_call(name: &str) -> bool {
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

/// Per-function facts the planner uses to look through helper calls without
/// doing a full interprocedural analysis.
#[derive(Debug, Clone, Default)]
pub(crate) struct CalleeFact {
    /// Every `return` in the function returns a local bound (transitively) to
    /// one `x_list_new_kind(<code>)`; the list kind never changes after
    /// construction, so callers may treat the result as that kind.
    pub returns_kind: Option<i64>,
    /// All parameters are scalars (`integer`, `float`, `boolean`,
    /// `character`, `string`), so the function cannot grow or observe a
    /// caller's list.
    pub scalar_params_only: bool,
    /// The function never assigns to a module-level global.
    pub writes_global: bool,
}

/// Derive `CalleeFact`s for every function in the module.
pub(crate) fn callee_facts(
    functions: &[&Function],
    globals: &HashSet<String>,
) -> HashMap<String, CalleeFact> {
    let mut facts = HashMap::new();
    for f in functions {
        let mut writes: HashMap<String, usize> = HashMap::new();
        let mut constructions: HashMap<String, i64> = HashMap::new();
        let mut aliases: HashMap<String, String> = HashMap::new();
        scan_block(&f.body, &mut writes, &mut constructions, &mut aliases);
        propagate_aliases(&mut constructions, &aliases, &writes);

        let scalar_params_only = f.parameters.iter().all(|p| is_scalar_type(&p.type_));
        let mut writes_global = false;
        let mut return_vars: Vec<String> = Vec::new();
        let mut saw_return = false;
        for stmt in &f.body.statements {
            collect_returns(stmt, &mut return_vars, &mut saw_return);
            collect_global_writes(stmt, globals, &mut writes_global);
        }
        let returns_kind = if saw_return
            && !return_vars.is_empty()
            && return_vars
                .iter()
                .all(|v| constructions.contains_key(v.as_str()))
        {
            let codes: Vec<i64> = return_vars
                .iter()
                .filter_map(|v| constructions.get(v.as_str()).copied())
                .collect();
            if codes.windows(2).all(|w| w[0] == w[1]) {
                codes.first().copied()
            } else {
                None
            }
        } else {
            None
        };
        facts.insert(
            f.name.clone(),
            CalleeFact {
                returns_kind,
                scalar_params_only,
                writes_global,
            },
        );
    }
    facts
}

/// The function may grow lists visible to its caller.
fn callee_may_grow(fact: &CalleeFact) -> bool {
    !fact.scalar_params_only || fact.writes_global
}

fn is_scalar_type(ty: &x_lir::Type) -> bool {
    matches!(
        ty,
        x_lir::Type::Int
            | x_lir::Type::Uint
            | x_lir::Type::Long
            | x_lir::Type::Ulong
            | x_lir::Type::LongLong
            | x_lir::Type::UlongLong
            | x_lir::Type::Short
            | x_lir::Type::Ushort
            | x_lir::Type::Schar
            | x_lir::Type::Uchar
            | x_lir::Type::Float
            | x_lir::Type::Double
            | x_lir::Type::Bool
            | x_lir::Type::Char
    ) || matches!(ty, x_lir::Type::Qualified(_, inner) if is_scalar_type(inner))
        || matches!(ty, x_lir::Type::Pointer(inner) if matches!(inner.as_ref(), x_lir::Type::Char | x_lir::Type::Uchar))
}

fn collect_returns(stmt: &Statement, out: &mut Vec<String>, saw: &mut bool) {
    if let Statement::Return(Some(Expression::Variable(name))) = stmt {
        *saw = true;
        out.push(name.clone());
    } else if let Statement::Return(Some(_)) = stmt {
        *saw = true;
        out.push(String::new());
    }
    for child in children(stmt) {
        collect_returns(child, out, saw);
    }
}

fn collect_global_writes(stmt: &Statement, globals: &HashSet<String>, out: &mut bool) {
    if let Statement::Expression(Expression::Assign(lhs, rhs)) = stmt {
        if let Expression::Variable(name) = lhs.as_ref() {
            if globals.contains(name) {
                *out = true;
            }
        }
        for e in [lhs.as_ref(), rhs.as_ref()] {
            collect_global_writes_expr(e, globals, out);
        }
    }
    if let Statement::Expression(e) = stmt {
        collect_global_writes_expr(e, globals, out);
    }
    for child in children(stmt) {
        collect_global_writes(child, globals, out);
    }
}

fn collect_global_writes_expr(expr: &Expression, globals: &HashSet<String>, out: &mut bool) {
    if *out {
        return;
    }
    match expr {
        Expression::Assign(lhs, rhs) => {
            if let Expression::Variable(name) = lhs.as_ref() {
                if globals.contains(name) {
                    *out = true;
                }
            }
            collect_global_writes_expr(lhs, globals, out);
            collect_global_writes_expr(rhs, globals, out);
        }
        Expression::AssignOp(_, lhs, rhs) => {
            if let Expression::Variable(name) = lhs.as_ref() {
                if globals.contains(name) {
                    *out = true;
                }
            }
            collect_global_writes_expr(rhs, globals, out);
        }
        Expression::Binary(_, a, b) | Expression::Index(a, b) => {
            collect_global_writes_expr(a, globals, out);
            collect_global_writes_expr(b, globals, out);
        }
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::AddressOf(a)
        | Expression::Dereference(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _) => collect_global_writes_expr(a, globals, out),
        Expression::Ternary(a, b, c) => {
            collect_global_writes_expr(a, globals, out);
            collect_global_writes_expr(b, globals, out);
            collect_global_writes_expr(c, globals, out);
        }
        Expression::Call(callee, args) => {
            collect_global_writes_expr(callee, globals, out);
            for a in args {
                collect_global_writes_expr(a, globals, out);
            }
        }
        Expression::Comma(items) => {
            for i in items {
                collect_global_writes_expr(i, globals, out);
            }
        }
        _ => {}
    }
}

fn propagate_aliases(
    constructions: &mut HashMap<String, i64>,
    aliases: &HashMap<String, String>,
    writes: &HashMap<String, usize>,
) {
    loop {
        let new_aliases: Vec<(String, String)> = aliases
            .iter()
            .filter(|(alias, src)| {
                constructions.contains_key(src.as_str())
                    && !constructions.contains_key(alias.as_str())
                    && writes.get(alias.as_str()).copied().unwrap_or(0) == 1
            })
            .map(|(a, s)| (a.clone(), s.clone()))
            .collect();
        if new_aliases.is_empty() {
            break;
        }
        for (alias, src) in new_aliases {
            if let Some(code) = constructions.get(&src).copied() {
                constructions.insert(alias, code);
            }
        }
    }
}

/// One loop's rewrite plan.
#[derive(Debug, Clone)]
pub(crate) struct LoopPlan {
    /// Deterministic id used in generated identifiers (`__xl<id>_...`).
    pub id: usize,
    /// Proven list locals used by this loop.
    pub vars: Vec<PlannedVar>,
}

impl LoopPlan {
    /// Descriptor/accessor prefix for one planned list (`__xl<id>_t<k>`).
    ///
    /// The loop id keeps helpers distinct across loops that use the same
    /// temporary, since Zig scopes the wrapper block but not the helper
    /// declarations inside it.
    pub fn key(&self, receiver: &str) -> String {
        // `arg0.slots` is not a valid identifier fragment.
        let safe: String = receiver
            .chars()
            .map(|c| if c.is_ascii_alphanumeric() { c } else { '_' })
            .collect();
        format!("__xl{}_{}", self.id, safe)
    }
}

#[derive(Debug, Clone)]
pub(crate) struct PlannedVar {
    /// LIR expression naming the list, e.g. `t<N>` for a local or
    /// `arg0.field` for a class field that the method never reassigns.
    pub receiver: String,
    pub kind: ListKind,
    /// Set when every access to this list in the loop is `xs[base + iv]` for
    /// the loop's induction variable, so one range check before the loop
    /// proves all of them within bounds.
    pub guard: Option<RangeGuard>,
}

/// A loop-wide range guard: the loop accesses `xs[base + iv]` with `iv`
/// starting non-negative and advancing by one below `bound`, so checking
/// `base + bound < len` once before the loop covers every access. The
/// guarded helpers still fall back to the per-element bounds check when the
/// guard is false, so the rewrite stays correct for any start value.
#[derive(Debug, Clone)]
pub(crate) struct RangeGuard {
    /// Every distinct loop-invariant base expression of an `xs[base + iv]`
    /// access in the loop, with the constant offsets added to it.
    pub bases: Vec<BaseRange>,
    pub iv: String,
    pub bound: GuardBound,
    /// -1 when no access can observe the post-increment value of `iv`, so the
    /// upper bound is `base + bound - 1`; 0 otherwise.
    pub upper_adjust: i64,
}

#[derive(Debug, Clone)]
pub(crate) struct BaseRange {
    pub expr: Expression,
    /// Multiplier of the induction variable: the access is `m * iv + expr`.
    pub m: i64,
}

/// The positive literal `m` when `e` is `iv * m` or `m * iv`.
fn iv_multiplier(e: &Expression, iv: &str) -> Option<i64> {
    match e {
        Expression::Variable(n) if n == iv => Some(1),
        Expression::Parenthesized(inner) | Expression::Cast(_, inner) => iv_multiplier(inner, iv),
        Expression::Binary(BinaryOp::Multiply, a, b) => {
            if let Some(k) = integer_literal(b) {
                if k > 0 && matches!(a.as_ref(), Expression::Variable(n) if n == iv) {
                    return Some(k);
                }
            }
            if let Some(k) = integer_literal(a) {
                if k > 0 && matches!(b.as_ref(), Expression::Variable(n) if n == iv) {
                    return Some(k);
                }
            }
            None
        }
        _ => None,
    }
}

/// Split a slot index into `m * iv + base` (m > 0, base loop-invariant).
/// Covers `xs[i]`, `xs[base + i]`, `xs[i * 3 + k]` and nested sums of those.
fn index_base_offset(idx: &Expression, iv: &str) -> Option<(Expression, i64)> {
    let zero = || Expression::Literal(Literal::Integer(0));
    match idx {
        Expression::Variable(n) if n == iv => Some((zero(), 1)),
        Expression::Parenthesized(inner) | Expression::Cast(_, inner) => {
            index_base_offset(inner, iv)
        }
        Expression::Binary(BinaryOp::Add, a, b) => {
            if let Some(m) = iv_multiplier(a, iv) {
                return Some((b.as_ref().clone(), m));
            }
            if let Some(m) = iv_multiplier(b, iv) {
                return Some((a.as_ref().clone(), m));
            }
            // Affine terms on both sides: at most one may carry `iv`.
            let a_aff = index_base_offset(a, iv);
            let b_aff = index_base_offset(b, iv);
            match (a_aff, b_aff) {
                (Some((ba, ma)), Some((bb, mb))) => {
                    if ma > 0 && mb > 0 {
                        None
                    } else {
                        let sum = Expression::Binary(BinaryOp::Add, Box::new(ba), Box::new(bb));
                        Some((sum, ma.max(mb)))
                    }
                }
                (Some((ba, ma)), None) => Some((
                    Expression::Binary(BinaryOp::Add, Box::new(ba), b.clone()),
                    ma,
                )),
                (None, Some((bb, mb))) => Some((
                    Expression::Binary(BinaryOp::Add, a.clone(), Box::new(bb)),
                    mb,
                )),
                _ => None,
            }
        }
        Expression::Binary(BinaryOp::Subtract, a, b) => {
            let (ba, m) = index_base_offset(a, iv)?;
            if index_base_offset(b, iv).is_some() {
                return None;
            }
            Some((
                Expression::Binary(BinaryOp::Subtract, Box::new(ba), b.clone()),
                m,
            ))
        }
        // A bare multiple of the induction variable (`xs[i * 3]`).
        other => iv_multiplier(other, iv).map(|m| (zero(), m)),
    }
}

fn integer_literal(e: &Expression) -> Option<i64> {
    match e {
        Expression::Literal(Literal::Integer(v) | Literal::Long(v) | Literal::LongLong(v)) => {
            Some(*v)
        }
        Expression::Literal(
            Literal::UnsignedInteger(v) | Literal::UnsignedLong(v) | Literal::UnsignedLongLong(v),
        ) => i64::try_from(*v).ok(),
        _ => None,
    }
}

fn lv_dbg(tag: &str, what: impl std::fmt::Display) {
    if std::env::var_os("X_LV_DEBUG").is_some() {
        eprintln!("lvguard {tag}: {what}");
    }
}

/// Expressions the guard may re-evaluate before the loop: pure integer
/// arithmetic over variables (the caller checks the variables are not
/// assigned inside the loop).
fn is_range_base(expr: &Expression) -> bool {
    match expr {
        Expression::Literal(
            Literal::Integer(_)
            | Literal::Long(_)
            | Literal::LongLong(_)
            | Literal::UnsignedInteger(_)
            | Literal::UnsignedLong(_)
            | Literal::UnsignedLongLong(_),
        ) => true,
        Expression::Variable(_) => true,
        Expression::Parenthesized(inner) => is_range_base(inner),
        Expression::Unary(
            x_lir::UnaryOp::Plus | x_lir::UnaryOp::Minus | x_lir::UnaryOp::BitNot,
            inner,
        ) => is_range_base(inner),
        Expression::Cast(_, inner) => is_range_base(inner),
        Expression::Binary(op, a, b) => {
            matches!(
                op,
                BinaryOp::Add
                    | BinaryOp::Subtract
                    | BinaryOp::Multiply
                    | BinaryOp::Divide
                    | BinaryOp::Modulo
                    | BinaryOp::LeftShift
                    | BinaryOp::RightShift
                    | BinaryOp::RightShiftArithmetic
                    | BinaryOp::BitAnd
                    | BinaryOp::BitXor
                    | BinaryOp::BitOr
            ) && is_range_base(a)
                && is_range_base(b)
        }
        _ => false,
    }
}

/// Names read by a pure expression.
fn range_base_vars(expr: &Expression, out: &mut Vec<String>) {
    match expr {
        Expression::Variable(n) => out.push(n.clone()),
        Expression::Parenthesized(inner)
        | Expression::Unary(_, inner)
        | Expression::Cast(_, inner) => range_base_vars(inner, out),
        Expression::Binary(_, a, b) => {
            range_base_vars(a, out);
            range_base_vars(b, out);
        }
        _ => {}
    }
}

/// libm-style externs that take and return scalars only: they cannot touch an
/// X list or a global, so they do not invalidate a loop range proof.
fn is_pure_math_extern(name: &str) -> bool {
    matches!(
        name,
        "sqrt"
            | "fabs"
            | "floor"
            | "ceil"
            | "pow"
            | "sin"
            | "cos"
            | "tan"
            | "asin"
            | "acos"
            | "atan"
            | "atan2"
            | "exp"
            | "log"
            | "log2"
            | "log10"
            | "round"
            | "trunc"
    )
}

/// True when the statement calls anything other than the pure list helpers the
/// pass already understands. A call could mutate a global the guard depends on,
/// so any such call disables the one-shot range proof.
fn has_foreign_call(stmt: &Statement) -> bool {
    fn expr_has(e: &Expression) -> bool {
        match e {
            Expression::Call(callee, args) => {
                if let Expression::Variable(name) = callee.as_ref() {
                    let allowed = ListKind::from_get(name).is_some()
                        || ListKind::from_set(name).is_some()
                        || name == "x_list_len"
                        || is_pure_math_extern(name);
                    if !allowed {
                        return true;
                    }
                } else {
                    return true;
                }
                args.iter().any(expr_has) || expr_has(callee)
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
                expr_has(a) || expr_has(b)
            }
            Expression::AssignOp(_, _, rhs) => expr_has(rhs),
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => expr_has(a),
            Expression::Ternary(a, b, c) => expr_has(a) || expr_has(b) || expr_has(c),
            Expression::Comma(items) => items.iter().any(expr_has),
            _ => false,
        }
    }
    let own = match stmt {
        Statement::Expression(e) | Statement::Return(Some(e)) => expr_has(e),
        Statement::Variable(v) => v.initializer.as_ref().is_some_and(expr_has),
        Statement::If(i) => expr_has(&i.condition),
        Statement::While(_) | Statement::DoWhile(_) | Statement::For(_) => false,
        _ => false,
    };
    own || children(stmt).into_iter().any(has_foreign_call)
}

#[derive(Debug, Clone)]
pub(crate) enum GuardBound {
    Literal(i64),
    Var(String),
}

/// Plans for every loop of one function, in the same DFS order the Zig
/// emitter visits loop statements. Plans are numbered across the whole
/// module (`*next_id` threads through), so helper names stay unique.
pub(crate) fn plan_function(
    func: &Function,
    facts: &HashMap<String, CalleeFact>,
    next_id: &mut usize,
) -> Vec<Option<LoopPlan>> {
    let mut writes: HashMap<String, usize> = HashMap::new();
    let mut constructions: HashMap<String, i64> = HashMap::new();
    let mut aliases: HashMap<String, String> = HashMap::new();
    scan_block(&func.body, &mut writes, &mut constructions, &mut aliases);
    // Locals bound to a call whose callee always returns the same fresh kind
    // are as good as an inline construction.
    let mut call_aliases: Vec<(String, String)> = Vec::new();
    collect_call_aliases_block(&func.body, &mut call_aliases);
    for (name, callee) in call_aliases {
        if writes.get(&name).copied().unwrap_or(0) != 1 {
            continue;
        }
        if let Some(fact) = facts.get(&callee) {
            if let Some(code) = fact.returns_kind {
                constructions.insert(name, code);
            }
        }
    }
    // Propagate construction kinds through single-assignment aliases: the MIR
    // often binds the handle twice (`t0 = t1 = x_list_new_kind(..)`).
    propagate_aliases(&mut constructions, &aliases, &writes);
    // Function-wide field aliases: locals the MIR binds once from
    // `base.field` before indexing them.
    let mut field_aliases: HashMap<String, String> = HashMap::new();
    collect_field_aliases(
        &Statement::Compound(Block {
            statements: func.body.statements.clone(),
        }),
        &writes,
        &mut field_aliases,
    );
    let mut plans = Vec::new();
    plan_block(
        &func.body,
        &writes,
        &constructions,
        &field_aliases,
        facts,
        next_id,
        &mut plans,
    );
    plans
}

fn scan_block(
    block: &Block,
    writes: &mut HashMap<String, usize>,
    constructions: &mut HashMap<String, i64>,
    aliases: &mut HashMap<String, String>,
) {
    for stmt in &block.statements {
        scan_stmt(stmt, writes, constructions, aliases);
    }
    // A local bound to a call whose function always returns the same fresh
    // list kind has that kind too.
    let _ = &mut *constructions;
}

// ---------------------------------------------------------------------------
// Function-wide facts: assignment counts and construction kinds
// ---------------------------------------------------------------------------

fn scan_stmt(
    stmt: &Statement,
    writes: &mut HashMap<String, usize>,
    constructions: &mut HashMap<String, i64>,
    aliases: &mut HashMap<String, String>,
) {
    match stmt {
        Statement::Variable(v) => {
            if let Some(init) = &v.initializer {
                *writes.entry(v.name.clone()).or_default() += 1;
                if let Some(code) = ctor_code(init) {
                    constructions.insert(v.name.clone(), code);
                } else if let Expression::Variable(src) = init {
                    aliases.insert(v.name.clone(), src.clone());
                }
            }
        }
        Statement::Expression(e) => scan_expr(e, writes, constructions, aliases),
        _ => {}
    }
    for child in children(stmt) {
        scan_stmt(child, writes, constructions, aliases);
    }
}

fn scan_expr(
    expr: &Expression,
    writes: &mut HashMap<String, usize>,
    constructions: &mut HashMap<String, i64>,
    aliases: &mut HashMap<String, String>,
) {
    match expr {
        Expression::Assign(lhs, rhs) => {
            if let Expression::Variable(name) = lhs.as_ref() {
                *writes.entry(name.clone()).or_default() += 1;
                if let Some(code) = ctor_code(rhs) {
                    constructions.insert(name.clone(), code);
                } else if let Expression::Variable(src) = rhs.as_ref() {
                    aliases.insert(name.clone(), src.clone());
                }
            }
            scan_expr(lhs, writes, constructions, aliases);
            scan_expr(rhs, writes, constructions, aliases);
        }
        Expression::AssignOp(_, lhs, rhs) => {
            if let Expression::Variable(name) = lhs.as_ref() {
                *writes.entry(name.clone()).or_default() += 1;
            }
            scan_expr(rhs, writes, constructions, aliases);
        }
        Expression::Binary(_, a, b) | Expression::Index(a, b) => {
            scan_expr(a, writes, constructions, aliases);
            scan_expr(b, writes, constructions, aliases);
        }
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::AddressOf(a)
        | Expression::Dereference(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _) => scan_expr(a, writes, constructions, aliases),
        Expression::Ternary(a, b, c) => {
            scan_expr(a, writes, constructions, aliases);
            scan_expr(b, writes, constructions, aliases);
            scan_expr(c, writes, constructions, aliases);
        }
        Expression::Call(callee, args) => {
            scan_expr(callee, writes, constructions, aliases);
            for a in args {
                scan_expr(a, writes, constructions, aliases);
            }
        }
        Expression::Comma(items) => {
            for i in items {
                scan_expr(i, writes, constructions, aliases);
            }
        }
        Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
            for i in items {
                scan_init(i, writes, constructions, aliases);
            }
        }
        _ => {}
    }
}

fn scan_init(
    init: &Initializer,
    writes: &mut HashMap<String, usize>,
    constructions: &mut HashMap<String, i64>,
    aliases: &mut HashMap<String, String>,
) {
    match init {
        Initializer::Expression(e) => scan_expr(e, writes, constructions, aliases),
        Initializer::List(items) => {
            for i in items {
                scan_init(i, writes, constructions, aliases);
            }
        }
        Initializer::Named(_, inner) => scan_init(inner, writes, constructions, aliases),
        Initializer::Indexed(idx, inner) => {
            scan_expr(idx, writes, constructions, aliases);
            scan_init(inner, writes, constructions, aliases);
        }
    }
}

fn ctor_code(expr: &Expression) -> Option<i64> {
    let Expression::Call(callee, args) = expr else {
        return None;
    };
    let Expression::Variable(func) = callee.as_ref() else {
        return None;
    };
    if func != "x_list_new_kind" {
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

// ---------------------------------------------------------------------------
// Loop detection and planning (DFS order must match the emitter's)
// ---------------------------------------------------------------------------

fn plan_block(
    block: &Block,
    writes: &HashMap<String, usize>,
    constructions: &HashMap<String, i64>,
    field_aliases: &HashMap<String, String>,
    facts: &HashMap<String, CalleeFact>,
    next_id: &mut usize,
    plans: &mut Vec<Option<LoopPlan>>,
) {
    for stmt in &block.statements {
        plan_stmt(
            stmt,
            writes,
            constructions,
            field_aliases,
            facts,
            next_id,
            plans,
        );
    }
}

fn plan_stmt(
    stmt: &Statement,
    writes: &HashMap<String, usize>,
    constructions: &HashMap<String, i64>,
    field_aliases: &HashMap<String, String>,
    facts: &HashMap<String, CalleeFact>,
    next_id: &mut usize,
    plans: &mut Vec<Option<LoopPlan>>,
) {
    match stmt {
        // The emitter visits a loop, then its body: plans must be emitted in
        // the same DFS order, so a loop is planned before the loops nested in
        // it.
        Statement::While(w) => {
            plans.push(make_plan(
                &[&w.body],
                Some(&w.condition),
                writes,
                constructions,
                field_aliases,
                facts,
                next_id,
            ));
            plan_stmt(
                &w.body,
                writes,
                constructions,
                field_aliases,
                facts,
                next_id,
                plans,
            );
        }
        Statement::DoWhile(d) => {
            plans.push(make_plan(
                &[&d.body],
                None,
                writes,
                constructions,
                field_aliases,
                facts,
                next_id,
            ));
            plan_stmt(
                &d.body,
                writes,
                constructions,
                field_aliases,
                facts,
                next_id,
                plans,
            );
        }
        Statement::For(f) => {
            plans.push(make_plan(
                &[&f.body],
                None,
                writes,
                constructions,
                field_aliases,
                facts,
                next_id,
            ));
            plan_stmt(
                &f.body,
                writes,
                constructions,
                field_aliases,
                facts,
                next_id,
                plans,
            );
        }
        Statement::Compound(b) => plan_block(
            b,
            writes,
            constructions,
            field_aliases,
            facts,
            next_id,
            plans,
        ),
        Statement::If(i) => {
            plan_stmt(
                &i.then_branch,
                writes,
                constructions,
                field_aliases,
                facts,
                next_id,
                plans,
            );
            if let Some(e) = &i.else_branch {
                plan_stmt(
                    e,
                    writes,
                    constructions,
                    field_aliases,
                    facts,
                    next_id,
                    plans,
                );
            }
        }
        Statement::Switch(s) => {
            for c in &s.cases {
                plan_stmt(
                    &c.body,
                    writes,
                    constructions,
                    field_aliases,
                    facts,
                    next_id,
                    plans,
                );
            }
            if let Some(d) = &s.default {
                plan_stmt(
                    d,
                    writes,
                    constructions,
                    field_aliases,
                    facts,
                    next_id,
                    plans,
                );
            }
        }
        Statement::Match(m) => {
            for c in &m.cases {
                plan_block(
                    &c.body,
                    writes,
                    constructions,
                    field_aliases,
                    facts,
                    next_id,
                    plans,
                );
            }
        }
        Statement::Try(t) => {
            plan_block(
                &t.body,
                writes,
                constructions,
                field_aliases,
                facts,
                next_id,
                plans,
            );
            for c in &t.catch_clauses {
                plan_block(
                    &c.body,
                    writes,
                    constructions,
                    field_aliases,
                    facts,
                    next_id,
                    plans,
                );
            }
            if let Some(f) = &t.finally_block {
                plan_block(
                    f,
                    writes,
                    constructions,
                    field_aliases,
                    facts,
                    next_id,
                    plans,
                );
            }
        }
        _ => {}
    }
}

fn make_plan(
    bodies: &[&Statement],
    cond: Option<&Expression>,
    writes: &HashMap<String, usize>,
    constructions: &HashMap<String, i64>,
    field_aliases: &HashMap<String, String>,
    facts: &HashMap<String, CalleeFact>,
    next_id: &mut usize,
) -> Option<LoopPlan> {
    // Candidate receivers: first argument of a slot helper — a local, a
    // parameter, or a field of a parameter (`arg0.slots`).
    let mut candidates: HashMap<String, ListKind> = HashMap::new();
    for body in bodies {
        collect_candidates(body, &mut candidates);
    }
    if candidates.is_empty() {
        return None;
    }
    // Locals that are single-assignment aliases of a class field
    // (`t0 = arg0.items`): the MIR materialises the field into a temp before
    // indexing it, so treat them like the field itself.
    let mut vars = Vec::new();
    for (receiver, kind) in &candidates {
        let proven = if let Some(field_of) = field_receiver_base(receiver) {
            // A class field: sound when the method never reassigns it. The
            // element kind still comes from the typed helper the MIR chose.
            !field_is_reassigned(bodies, field_of.0)
        } else if let Some(base) = field_aliases.get(receiver) {
            !field_is_reassigned(bodies, base)
        } else if is_param(receiver) {
            // The kind comes from the typed helper the MIR chose for this
            // parameter; there is no construction to check.
            true
        } else {
            writes.get(receiver).copied().unwrap_or(0) == 1
                && constructions
                    .get(receiver)
                    .is_some_and(|code| kind.matches_code(*code))
        };
        if !proven {
            continue;
        }
        let mut unrewritable = false;
        for body in bodies {
            if has_unrewritable_use(body, receiver) {
                unrewritable = true;
                break;
            }
            if has_hazard(body, facts, receiver) {
                unrewritable = true;
                break;
            }
        }
        if unrewritable {
            continue;
        }
        vars.push(PlannedVar {
            receiver: receiver.clone(),
            kind: *kind,
            guard: cond.and_then(|c| analyze_guard(c, bodies, receiver)),
        });
    }
    if vars.is_empty() {
        return None;
    }
    vars.sort_by(|a, b| a.receiver.cmp(&b.receiver));
    *next_id += 1;
    Some(LoopPlan { id: *next_id, vars })
}

/// Prove the one-check range guard for `receiver` in this `while` loop.
///
/// Requirements, all from LIR shape:
///   * the condition is `iv < bound` with an integer literal or a variable
///     `bound` the body never writes,
///   * the body writes `iv` exactly once, at the top level, as `iv = iv + 1`,
///   * every access to `receiver` in the loop (body and condition, excluding
///     nested loops planned separately) is `xs[base + iv]` with one `base`
///     the body never writes.
///
/// The emitted guard is `iv >= 0 and base >= 0 and base + bound < len`, so a
/// true guard places every access in `[base, base + bound]` inside the list.
fn analyze_guard(cond: &Expression, bodies: &[&Statement], receiver: &str) -> Option<RangeGuard> {
    fn dbg(tag: &str, what: impl std::fmt::Display) {
        if std::env::var_os("X_LV_DEBUG").is_some() {
            eprintln!("lvguard {tag}: {what}");
        }
    }
    // The MIR linearises `while iv < bound` into
    // `while (true) { if (!(iv < bound)) break; ... }`, so the bound is
    // usually the body's first statement, not the loop condition.
    let Some((iv, rhs)) = cond_bound(cond).or_else(|| find_body_bound(bodies)) else {
        dbg("no-bound", receiver);
        return None;
    };
    let bound = match rhs {
        Expression::Literal(Literal::Integer(v) | Literal::Long(v) | Literal::LongLong(v)) => {
            if *v <= 0 {
                dbg("bound-literal", v);
                return None;
            }
            GuardBound::Literal(*v)
        }
        Expression::Variable(n) => {
            if n == &iv || assigned_in_bodies(bodies, n) {
                dbg("bound-var", n);
                return None;
            }
            GuardBound::Var(n.clone())
        }
        _ => {
            dbg("bound-shape", receiver);
            return None;
        }
    };
    let mut writes = 0usize;
    for body in bodies {
        count_writes(body, &iv, &mut writes);
    }
    if writes != 1 {
        dbg("writes", &writes);
        return None;
    }
    let mut root_increment = false;
    for body in bodies {
        match body {
            Statement::Compound(b) => {
                if b.statements.iter().any(|s| is_increment_stmt(s, &iv)) {
                    root_increment = true;
                }
            }
            other => {
                if is_increment_stmt(other, &iv) {
                    root_increment = true;
                }
            }
        }
    }
    if !root_increment {
        dbg("root-increment", &iv);
        return None;
    }
    for body in bodies {
        if has_foreign_call(body) {
            dbg("foreign-call", receiver);
            return None;
        }
    }
    // Locals assigned once from a pure affine expression before the first
    // access (the MIR often materialises `i * 3` into a temp): substitute them
    // at analysis time so the access is recognised as `m * iv + base`.
    let aliases = collect_loop_aliases(bodies, receiver, &iv);
    let mut bases: Vec<BaseRange> = Vec::new();
    let mut found = false;
    if !scan_guarded_expr(cond, receiver, &iv, &aliases, &mut bases, &mut found) {
        dbg("cond-access", receiver);
        return None;
    }
    for body in bodies {
        if !scan_guarded_accesses(body, receiver, &iv, &aliases, &mut bases, &mut found) {
            dbg("body-access", receiver);
            return None;
        }
    }
    if !found {
        dbg("not-found", receiver);
        return None;
    }
    let mut free = Vec::new();
    for base in &bases {
        range_base_vars(&base.expr, &mut free);
    }
    for name in &free {
        if *name == iv || assigned_in_bodies(bodies, name) {
            dbg("free-assigned", name);
            return None;
        }
    }
    let uses_after_increment = bodies
        .iter()
        .any(|b| accesses_after_increment(b, receiver, &iv));
    Some(RangeGuard {
        bases,
        iv,
        bound,
        upper_adjust: if uses_after_increment { 0 } else { -1 },
    })
}

/// True when a statement at or after the root-level `iv = iv + 1` mentions a
/// slot access to `receiver`. When false, every access still sees `iv` below
/// the loop bound, so the guard can use `bound - 1` as the upper reach.
fn accesses_after_increment(body: &Statement, receiver: &str, iv: &str) -> bool {
    fn mentions(e: &Expression, receiver: &str) -> bool {
        match e {
            Expression::Call(callee, args) => {
                if let Expression::Variable(f) = callee.as_ref() {
                    let slot = ListKind::from_get(f).is_some() || ListKind::from_set(f).is_some();
                    if slot && args.len() >= 2 && receiver_matches(&args[0], receiver) {
                        return true;
                    }
                }
                mentions(callee, receiver) || args.iter().any(|a| mentions(a, receiver))
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
                mentions(a, receiver) || mentions(b, receiver)
            }
            Expression::AssignOp(_, _, rhs) => mentions(rhs, receiver),
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => mentions(a, receiver),
            Expression::Ternary(a, b, c) => {
                mentions(a, receiver) || mentions(b, receiver) || mentions(c, receiver)
            }
            Expression::Comma(items) => items.iter().any(|i| mentions(i, receiver)),
            _ => false,
        }
    }
    fn stmt_mentions(stmt: &Statement, receiver: &str) -> bool {
        let own = match stmt {
            Statement::Expression(e) | Statement::Return(Some(e)) => mentions(e, receiver),
            Statement::Variable(v) => v
                .initializer
                .as_ref()
                .is_some_and(|i| mentions(i, receiver)),
            Statement::If(i) => mentions(&i.condition, receiver),
            Statement::While(_) | Statement::DoWhile(_) | Statement::For(_) => return false,
            Statement::Switch(s) => mentions(&s.expression, receiver),
            Statement::Match(m) => mentions(&m.scrutinee, receiver),
            _ => false,
        };
        own || children(stmt)
            .into_iter()
            .any(|c| stmt_mentions(c, receiver))
    }
    let stmts: Vec<&Statement> = match body {
        Statement::Compound(b) => b.statements.iter().collect(),
        other => vec![other],
    };
    let mut after = false;
    for stmt in stmts {
        if is_increment_stmt(stmt, iv) {
            after = true;
            continue;
        }
        if after && stmt_mentions(stmt, receiver) {
            return true;
        }
    }
    false
}

/// Bound from an explicit `WhileStatement.condition` (`iv < bound`).
fn cond_bound(cond: &Expression) -> Option<(String, &Expression)> {
    let Expression::Binary(BinaryOp::LessThan, lhs, rhs) = cond else {
        return None;
    };
    let Expression::Variable(iv) = lhs.as_ref() else {
        return None;
    };
    Some((iv.clone(), rhs.as_ref()))
}

/// Bound from the linearised loop guard: the body's first statement is
/// `if (!(iv < bound)) break;` (or `if (iv >= bound) break;`).
fn find_body_bound<'a>(bodies: &'a [&'a Statement]) -> Option<(String, &'a Expression)> {
    for body in bodies {
        let first = match body {
            Statement::Compound(b) => b.statements.first(),
            other => Some(*other),
        }?;
        let Statement::If(i) = first else {
            continue;
        };
        if !matches!(i.then_branch.as_ref(), Statement::Break) {
            continue;
        }
        if let Expression::Unary(x_lir::UnaryOp::Not, inner) = &i.condition {
            if let Expression::Binary(BinaryOp::LessThan, lhs, rhs) = inner.as_ref() {
                if let Expression::Variable(iv) = lhs.as_ref() {
                    return Some((iv.clone(), rhs.as_ref()));
                }
            }
        }
        if let Expression::Binary(BinaryOp::GreaterThanEqual, lhs, rhs) = &i.condition {
            if let Expression::Variable(iv) = lhs.as_ref() {
                return Some((iv.clone(), rhs.as_ref()));
            }
        }
    }
    None
}

fn is_increment_stmt(stmt: &Statement, iv: &str) -> bool {
    match stmt {
        Statement::Expression(Expression::Assign(lhs, rhs)) => {
            matches!(lhs.as_ref(), Expression::Variable(n) if n == iv)
                && matches!(
                    rhs.as_ref(),
                    Expression::Binary(BinaryOp::Add, a, b)
                        if matches!(a.as_ref(), Expression::Variable(n) if n == iv)
                            && is_literal_one(b)
                )
        }
        Statement::Expression(Expression::AssignOp(BinaryOp::Add, lhs, rhs)) => {
            matches!(lhs.as_ref(), Expression::Variable(n) if n == iv) && is_literal_one(rhs)
        }
        _ => false,
    }
}

fn is_literal_one(expr: &Expression) -> bool {
    matches!(
        expr,
        Expression::Literal(Literal::Integer(1) | Literal::Long(1) | Literal::LongLong(1))
    )
}

fn assigned_in_bodies(bodies: &[&Statement], name: &str) -> bool {
    let mut count = 0usize;
    for body in bodies {
        count_writes(body, name, &mut count);
    }
    count > 0
}

fn count_writes(stmt: &Statement, name: &str, count: &mut usize) {
    match stmt {
        Statement::Expression(e) | Statement::Return(Some(e)) => count_writes_expr(e, name, count),
        Statement::Variable(v) => {
            if v.name == name && v.initializer.is_some() {
                *count += 1;
            }
            if let Some(init) = &v.initializer {
                count_writes_expr(init, name, count);
            }
        }
        Statement::If(i) => count_writes_expr(&i.condition, name, count),
        Statement::While(w) => count_writes_expr(&w.condition, name, count),
        Statement::DoWhile(d) => count_writes_expr(&d.condition, name, count),
        Statement::For(f) => {
            if let Some(c) = &f.condition {
                count_writes_expr(c, name, count);
            }
            if let Some(i) = &f.increment {
                count_writes_expr(i, name, count);
            }
        }
        Statement::Switch(s) => count_writes_expr(&s.expression, name, count),
        Statement::Match(m) => count_writes_expr(&m.scrutinee, name, count),
        _ => {}
    }
    for child in children(stmt) {
        count_writes(child, name, count);
    }
}

fn count_writes_expr(expr: &Expression, name: &str, count: &mut usize) {
    match expr {
        Expression::Assign(lhs, rhs) => {
            if matches!(lhs.as_ref(), Expression::Variable(n) if n == name) {
                *count += 1;
            }
            count_writes_expr(lhs, name, count);
            count_writes_expr(rhs, name, count);
        }
        Expression::AssignOp(_, lhs, rhs) => {
            if matches!(lhs.as_ref(), Expression::Variable(n) if n == name) {
                *count += 1;
            }
            count_writes_expr(rhs, name, count);
        }
        Expression::Binary(_, a, b) | Expression::Index(a, b) => {
            count_writes_expr(a, name, count);
            count_writes_expr(b, name, count);
        }
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::AddressOf(a)
        | Expression::Dereference(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _) => count_writes_expr(a, name, count),
        Expression::Ternary(a, b, c) => {
            count_writes_expr(a, name, count);
            count_writes_expr(b, name, count);
            count_writes_expr(c, name, count);
        }
        Expression::Call(callee, args) => {
            count_writes_expr(callee, name, count);
            for a in args {
                count_writes_expr(a, name, count);
            }
        }
        Expression::Comma(items) => {
            for i in items {
                count_writes_expr(i, name, count);
            }
        }
        Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
            for i in items {
                count_writes_init(i, name, count);
            }
        }
        _ => {}
    }
}

fn count_writes_init(init: &Initializer, name: &str, count: &mut usize) {
    match init {
        Initializer::Expression(e) => count_writes_expr(e, name, count),
        Initializer::List(items) => {
            for i in items {
                count_writes_init(i, name, count);
            }
        }
        Initializer::Named(_, inner) => count_writes_init(inner, name, count),
        Initializer::Indexed(idx, inner) => {
            count_writes_expr(idx, name, count);
            count_writes_init(inner, name, count);
        }
    }
}

/// Replace single-assignment loop-local aliases with their definitions, so
/// `t30` (bound to `i * 3` earlier in the body) indexes like `i * 3`.
fn subst_aliases(
    expr: &Expression,
    aliases: &HashMap<String, Expression>,
    depth: u32,
) -> Expression {
    if depth > 8 {
        return expr.clone();
    }
    match expr {
        Expression::Variable(n) => match aliases.get(n) {
            Some(def) => subst_aliases(def, aliases, depth + 1),
            None => expr.clone(),
        },
        Expression::Parenthesized(a) => {
            Expression::Parenthesized(Box::new(subst_aliases(a, aliases, depth)))
        }
        Expression::Cast(t, a) => {
            Expression::Cast(t.clone(), Box::new(subst_aliases(a, aliases, depth)))
        }
        Expression::Unary(op, a) => {
            Expression::Unary(*op, Box::new(subst_aliases(a, aliases, depth)))
        }
        Expression::Binary(op, a, b) => Expression::Binary(
            *op,
            Box::new(subst_aliases(a, aliases, depth)),
            Box::new(subst_aliases(b, aliases, depth)),
        ),
        Expression::Ternary(a, b, c) => Expression::Ternary(
            Box::new(subst_aliases(a, aliases, depth)),
            Box::new(subst_aliases(b, aliases, depth)),
            Box::new(subst_aliases(c, aliases, depth)),
        ),
        other => other.clone(),
    }
}

/// Single-assignment pure locals defined before the first access to
/// `receiver` in the loop body, mapped to their definition.
fn collect_loop_aliases(
    bodies: &[&Statement],
    receiver: &str,
    iv: &str,
) -> HashMap<String, Expression> {
    fn stmt_mentions_receiver(stmt: &Statement, receiver: &str) -> bool {
        let own = match stmt {
            Statement::Expression(e) | Statement::Return(Some(e)) => {
                expr_mentions_receiver(e, receiver)
            }
            Statement::Variable(v) => v
                .initializer
                .as_ref()
                .is_some_and(|i| expr_mentions_receiver(i, receiver)),
            _ => false,
        };
        own || children(stmt)
            .into_iter()
            .any(|c| stmt_mentions_receiver(c, receiver))
    }
    fn expr_mentions_receiver(e: &Expression, receiver: &str) -> bool {
        match e {
            Expression::Call(callee, args) => {
                if let Expression::Variable(f) = callee.as_ref() {
                    let slot = ListKind::from_get(f).is_some() || ListKind::from_set(f).is_some();
                    if slot && args.len() >= 2 && receiver_matches(&args[0], receiver) {
                        return true;
                    }
                }
                expr_mentions_receiver(callee, receiver)
                    || args.iter().any(|a| expr_mentions_receiver(a, receiver))
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
                expr_mentions_receiver(a, receiver) || expr_mentions_receiver(b, receiver)
            }
            Expression::AssignOp(_, _, rhs) => expr_mentions_receiver(rhs, receiver),
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => expr_mentions_receiver(a, receiver),
            Expression::Ternary(a, b, c) => {
                expr_mentions_receiver(a, receiver)
                    || expr_mentions_receiver(b, receiver)
                    || expr_mentions_receiver(c, receiver)
            }
            Expression::Comma(items) => items.iter().any(|i| expr_mentions_receiver(i, receiver)),
            _ => false,
        }
    }
    let mut out = HashMap::new();
    for body in bodies {
        let stmts: Vec<&Statement> = match body {
            Statement::Compound(b) => b.statements.iter().collect(),
            other => vec![other],
        };
        let mut seen_access = false;
        for stmt in stmts {
            if seen_access {
                break;
            }
            if let Statement::Expression(Expression::Assign(lhs, rhs)) = stmt {
                if let Expression::Variable(b) = lhs.as_ref() {
                    if b != iv
                        && !out.contains_key(b)
                        && is_range_base(rhs)
                        && count_writes_once(body, b)
                    {
                        out.insert(b.clone(), rhs.as_ref().clone());
                    }
                }
            }
            if stmt_mentions_receiver(stmt, receiver) {
                seen_access = true;
            }
        }
    }
    out
}

fn count_writes_once(stmt: &Statement, name: &str) -> bool {
    let mut count = 0usize;
    count_writes(stmt, name, &mut count);
    count == 1
}

/// True when every slot-helper access to `receiver` in this statement (not
/// descending into nested loops, which carry their own plan) is `xs[base + iv]`
/// with the same base seen so far.
fn scan_guarded_accesses(
    stmt: &Statement,
    receiver: &str,
    iv: &str,
    aliases: &HashMap<String, Expression>,
    bases: &mut Vec<BaseRange>,
    found: &mut bool,
) -> bool {
    let expressions_ok = match stmt {
        Statement::Expression(e) | Statement::Return(Some(e)) => {
            scan_guarded_expr(e, receiver, iv, aliases, bases, found)
        }
        Statement::Variable(v) => v.initializer.as_ref().map_or(true, |i| {
            scan_guarded_expr(i, receiver, iv, aliases, bases, found)
        }),
        Statement::If(i) => scan_guarded_expr(&i.condition, receiver, iv, aliases, bases, found),
        Statement::Switch(s) => {
            scan_guarded_expr(&s.expression, receiver, iv, aliases, bases, found)
        }
        Statement::Match(m) => scan_guarded_expr(&m.scrutinee, receiver, iv, aliases, bases, found),
        // Nested loops are emitted with their own plan; skip their bodies
        // entirely (children() would descend into them).
        Statement::While(_) | Statement::DoWhile(_) | Statement::For(_) => return true,
        _ => true,
    };
    expressions_ok
        && children(stmt)
            .into_iter()
            .all(|c| scan_guarded_accesses(c, receiver, iv, aliases, bases, found))
}

fn scan_guarded_expr(
    expr: &Expression,
    receiver: &str,
    iv: &str,
    aliases: &HashMap<String, Expression>,
    bases: &mut Vec<BaseRange>,
    found: &mut bool,
) -> bool {
    match expr {
        Expression::Call(callee, args) => {
            if let Expression::Variable(func) = callee.as_ref() {
                let is_slot =
                    ListKind::from_get(func).is_some() || ListKind::from_set(func).is_some();
                if is_slot
                    && !func.ends_with("_unchecked")
                    && args.len() >= 2
                    && receiver_matches(&args[0], receiver)
                {
                    let index_expr = subst_aliases(&args[1], aliases, 0);
                    let Some((base_side, m)) = index_base_offset(&index_expr, iv) else {
                        lv_dbg("access-not-iv-add", format!("{} iv={}", args[1], iv));
                        return false;
                    };
                    if !is_range_base(&base_side) {
                        lv_dbg("base-not-pure", format!("{} iv={}", base_side, iv));
                        return false;
                    }
                    if !bases.iter().any(|b| b.expr == base_side && b.m == m) {
                        bases.push(BaseRange { expr: base_side, m });
                    }
                    *found = true;
                }
            }
            scan_guarded_expr(callee, receiver, iv, aliases, bases, found)
                && args
                    .iter()
                    .all(|a| scan_guarded_expr(a, receiver, iv, aliases, bases, found))
        }
        Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
            scan_guarded_expr(a, receiver, iv, aliases, bases, found)
                && scan_guarded_expr(b, receiver, iv, aliases, bases, found)
        }
        Expression::AssignOp(_, lhs, rhs) => {
            scan_guarded_expr(lhs, receiver, iv, aliases, bases, found)
                && scan_guarded_expr(rhs, receiver, iv, aliases, bases, found)
        }
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::AddressOf(a)
        | Expression::Dereference(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _) => {
            scan_guarded_expr(a, receiver, iv, aliases, bases, found)
        }
        Expression::Ternary(a, b, c) => {
            scan_guarded_expr(a, receiver, iv, aliases, bases, found)
                && scan_guarded_expr(b, receiver, iv, aliases, bases, found)
                && scan_guarded_expr(c, receiver, iv, aliases, bases, found)
        }
        Expression::Comma(items) => items
            .iter()
            .all(|i| scan_guarded_expr(i, receiver, iv, aliases, bases, found)),
        Expression::InitializerList(_) | Expression::CompoundLiteral(_, _) => true,
        _ => true,
    }
}

fn collect_candidates(stmt: &Statement, out: &mut HashMap<String, ListKind>) {
    match stmt {
        Statement::Expression(e) => collect_candidates_expr(e, out),
        Statement::Variable(v) => {
            if let Some(init) = &v.initializer {
                collect_candidates_expr(init, out);
            }
        }
        Statement::Return(Some(e)) => collect_candidates_expr(e, out),
        // Control-flow conditions host list accesses too (`if xs[i] == ...`).
        Statement::If(i) => collect_candidates_expr(&i.condition, out),
        Statement::While(w) => collect_candidates_expr(&w.condition, out),
        Statement::DoWhile(d) => collect_candidates_expr(&d.condition, out),
        Statement::For(f) => {
            if let Some(c) = &f.condition {
                collect_candidates_expr(c, out);
            }
            if let Some(i) = &f.increment {
                collect_candidates_expr(i, out);
            }
        }
        Statement::Switch(s) => collect_candidates_expr(&s.expression, out),
        Statement::Match(m) => collect_candidates_expr(&m.scrutinee, out),
        _ => {}
    }
    for child in children(stmt) {
        collect_candidates(child, out);
    }
}

fn collect_candidates_expr(expr: &Expression, out: &mut HashMap<String, ListKind>) {
    match expr {
        Expression::Call(callee, args) => {
            if let Expression::Variable(func) = callee.as_ref() {
                let get = ListKind::from_get(func);
                let set = ListKind::from_set(func);
                if let Some(kind) = get.or(set) {
                    let arity = if get.is_some() { 2 } else { 3 };
                    if args.len() == arity {
                        if let Some(recv) = candidate_receiver(&args[0]) {
                            out.entry(recv).or_insert(kind);
                        }
                    }
                }
            }
            for a in args {
                collect_candidates_expr(a, out);
            }
        }
        Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
            collect_candidates_expr(a, out);
            collect_candidates_expr(b, out);
        }
        Expression::AssignOp(_, _, rhs) => collect_candidates_expr(rhs, out),
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::AddressOf(a)
        | Expression::Dereference(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _) => collect_candidates_expr(a, out),
        Expression::Ternary(a, b, c) => {
            collect_candidates_expr(a, out);
            collect_candidates_expr(b, out);
            collect_candidates_expr(c, out);
        }
        Expression::Comma(items) => {
            for i in items {
                collect_candidates_expr(i, out);
            }
        }
        _ => {}
    }
}

/// True when a statement may grow a list or call code that could.
fn has_hazard(stmt: &Statement, facts: &HashMap<String, CalleeFact>, target: &str) -> bool {
    if let Statement::Expression(e) = stmt {
        if hazard_expr(e, facts, target) {
            return true;
        }
    }
    if let Statement::Variable(v) = stmt {
        if let Some(init) = &v.initializer {
            if hazard_expr(init, facts, target) {
                return true;
            }
        }
    }
    if let Statement::Return(Some(e)) = stmt {
        if hazard_expr(e, facts, target) {
            return true;
        }
    }
    children(stmt)
        .into_iter()
        .any(|c| has_hazard(c, facts, target))
}

fn hazard_expr(expr: &Expression, facts: &HashMap<String, CalleeFact>, target: &str) -> bool {
    match expr {
        Expression::Call(callee, args) => {
            if let Expression::Variable(func) = callee.as_ref() {
                if is_growth_call(func) && args.iter().any(|a| mentions_var(a, target)) {
                    return true;
                }
                if let Some(fact) = facts.get(func) {
                    if callee_may_grow(fact) && args.iter().any(|a| mentions_var(a, target)) {
                        return true;
                    }
                }
            }
            hazard_expr(callee, facts, target) || args.iter().any(|a| hazard_expr(a, facts, target))
        }
        Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
            hazard_expr(a, facts, target) || hazard_expr(b, facts, target)
        }
        Expression::AssignOp(_, _, rhs) => hazard_expr(rhs, facts, target),
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::AddressOf(a)
        | Expression::Dereference(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _) => hazard_expr(a, facts, target),
        Expression::Ternary(a, b, c) => {
            hazard_expr(a, facts, target)
                || hazard_expr(b, facts, target)
                || hazard_expr(c, facts, target)
        }
        Expression::Comma(items) => items.iter().any(|i| hazard_expr(i, facts, target)),
        _ => false,
    }
}

/// True when a statement mentions `name` somewhere other than as the receiver
/// of an arity-correct slot-helper call.
fn has_unrewritable_use(stmt: &Statement, name: &str) -> bool {
    match stmt {
        Statement::Variable(v) => {
            if v.name == name {
                return true;
            }
            if let Some(init) = &v.initializer {
                if mention_expr(init, name) {
                    return true;
                }
            }
        }
        Statement::Expression(e) => {
            if mention_expr(e, name) {
                return true;
            }
        }
        Statement::Return(Some(e)) => {
            if mention_expr(e, name) {
                return true;
            }
        }
        _ => {}
    }
    children(stmt)
        .into_iter()
        .any(|c| has_unrewritable_use(c, name))
}

fn mention_expr(expr: &Expression, name: &str) -> bool {
    match expr {
        Expression::Variable(n) => n == name,
        Expression::Call(callee, args) => {
            if let Expression::Variable(func) = callee.as_ref() {
                let get = ListKind::from_get(func);
                let set = ListKind::from_set(func);
                if let Some(_kind) = get.or(set) {
                    let arity = if get.is_some() { 2 } else { 3 };
                    if args.len() == arity {
                        let receiver_ok =
                            matches!(args.first(), Some(Expression::Variable(n)) if n == name);
                        if receiver_ok {
                            return args.iter().skip(1).any(|a| mention_expr(a, name));
                        }
                    }
                }
                // Length queries neither grow nor escape the handle.
                if matches!(func.as_str(), "array_length" | "x_list_len")
                    && matches!(args.first(), Some(Expression::Variable(n)) if n == name)
                    && args.len() == 1
                {
                    return false;
                }
            }
            mention_expr(callee, name) || args.iter().any(|a| mention_expr(a, name))
        }
        Expression::Binary(_, a, b) | Expression::Index(a, b) | Expression::Assign(a, b) => {
            mention_expr(a, name) || mention_expr(b, name)
        }
        Expression::AssignOp(_, lhs, rhs) => mention_expr(lhs, name) || mention_expr(rhs, name),
        Expression::Unary(_, a)
        | Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::AddressOf(a)
        | Expression::Dereference(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _) => mention_expr(a, name),
        Expression::Ternary(a, b, c) => {
            mention_expr(a, name) || mention_expr(b, name) || mention_expr(c, name)
        }
        Expression::Comma(items) => items.iter().any(|i| mention_expr(i, name)),
        Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
            items.iter().any(|i| init_mention(i, name))
        }
        _ => false,
    }
}

fn init_mention(init: &Initializer, name: &str) -> bool {
    match init {
        Initializer::Expression(e) => mention_expr(e, name),
        Initializer::List(items) => items.iter().any(|i| init_mention(i, name)),
        Initializer::Named(_, inner) => init_mention(inner, name),
        Initializer::Indexed(idx, inner) => mention_expr(idx, name) || init_mention(inner, name),
    }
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
            let mut v = vec![f.body.as_ref()];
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

/// `name = callee(...)` bindings anywhere in the body.
fn collect_call_aliases_block(block: &Block, out: &mut Vec<(String, String)>) {
    for stmt in &block.statements {
        collect_call_aliases_stmt(stmt, out);
    }
}

fn collect_call_aliases_stmt(stmt: &Statement, out: &mut Vec<(String, String)>) {
    match stmt {
        Statement::Variable(v) => {
            if let Some(Expression::Call(callee, _args)) = &v.initializer {
                if let Expression::Variable(f) = callee.as_ref() {
                    out.push((v.name.clone(), f.clone()));
                }
            }
        }
        Statement::Expression(Expression::Assign(lhs, rhs)) => {
            if let Expression::Variable(name) = lhs.as_ref() {
                if let Expression::Call(callee, _args) = rhs.as_ref() {
                    if let Expression::Variable(f) = callee.as_ref() {
                        out.push((name.clone(), f.clone()));
                    }
                }
            }
        }
        _ => {}
    }
    for child in children(stmt) {
        collect_call_aliases_stmt(child, out);
    }
}

/// True when the expression is the variable itself or derives from it (a
/// field access, cast, or address).
fn mentions_var(expr: &Expression, name: &str) -> bool {
    match expr {
        Expression::Variable(n) => n == name,
        Expression::Cast(_, a)
        | Expression::Parenthesized(a)
        | Expression::Member(a, _)
        | Expression::PointerMember(a, _)
        | Expression::AddressOf(a)
        | Expression::Dereference(a) => mentions_var(a, name),
        _ => false,
    }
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

    fn loop_body(stmts: Vec<Statement>) -> Box<Statement> {
        Box::new(Statement::Compound(Block { statements: stmts }))
    }

    fn fn_with_body(name: &str, params: Vec<(&str, Type)>, stmts: Vec<Statement>) -> Function {
        let mut f = Function::new(name, Type::Int);
        for (p, t) in params {
            f = f.param(p, t);
        }
        f.body = Block { statements: stmts };
        f
    }

    /// A local constructed as a kinded list and accessed in a loop is planned.
    #[test]
    fn plans_constructed_local_in_loop() {
        let f = fn_with_body(
            "sum_list",
            vec![("n", Type::Long)],
            vec![
                assign("t1", call("x_list_new_kind", vec![int(1)])),
                assign("t0", var("t1")),
                assign("t2", int(0)),
                Statement::While(x_lir::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: loop_body(vec![
                        Statement::If(x_lir::IfStatement {
                            condition: var("t2"),
                            then_branch: Box::new(Statement::Break),
                            else_branch: None,
                        }),
                        assign("t3", call("x_list_get_int", vec![var("t0"), var("t2")])),
                        assign(
                            "t2",
                            Expression::Binary(
                                x_lir::BinaryOp::Add,
                                Box::new(var("t2")),
                                Box::new(int(1)),
                            ),
                        ),
                    ]),
                }),
            ],
        );
        let facts = callee_facts(&[&f], &Default::default());
        let mut next = 0usize;
        let plans = plan_function(&f, &facts, &mut next);
        assert_eq!(plans.len(), 1, "one loop");
        let plan = plans[0].as_ref().expect("loop planned");
        assert!(plan.vars.iter().any(|v| v.receiver == "t0"));
        assert_eq!(plan.vars[0].kind, ListKind::Int);
    }

    /// A class field accessed through a parameter (`arg0.slots`) is planned
    /// when the method never reassigns that field.
    #[test]
    fn plans_unreassigned_field_of_parameter() {
        let f = fn_with_body(
            "lookup",
            vec![("arg0", Type::Pointer(Box::new(Type::Named("Map".into()))))],
            vec![Statement::While(x_lir::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: loop_body(vec![assign(
                    "t5",
                    call(
                        "x_list_get_int",
                        vec![
                            Expression::PointerMember(Box::new(var("arg0")), "slots".into()),
                            var("t3"),
                        ],
                    ),
                )]),
            })],
        );
        let facts = callee_facts(&[&f], &Default::default());
        let mut next = 0usize;
        let plans = plan_function(&f, &facts, &mut next);
        let plan = plans[0].as_ref().expect("field loop planned");
        assert_eq!(plan.vars[0].receiver, "arg0.slots");
        assert_eq!(plan.vars[0].kind, ListKind::Int);
    }

    /// A reassigned field is not hoisted.
    #[test]
    fn rejects_reassigned_field() {
        let f = fn_with_body(
            "reassign",
            vec![("arg0", Type::Pointer(Box::new(Type::Named("Map".into()))))],
            vec![Statement::While(x_lir::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: loop_body(vec![
                    assign(
                        "t5",
                        call(
                            "x_list_get_int",
                            vec![
                                Expression::PointerMember(Box::new(var("arg0")), "slots".into()),
                                var("t3"),
                            ],
                        ),
                    ),
                    Statement::Expression(Expression::Assign(
                        Box::new(Expression::PointerMember(
                            Box::new(var("arg0")),
                            "slots".into(),
                        )),
                        Box::new(var("t5")),
                    )),
                ]),
            })],
        );
        let facts = callee_facts(&[&f], &Default::default());
        let mut next = 0usize;
        let plans = plan_function(&f, &facts, &mut next);
        assert!(plans[0].is_none());
    }

    /// A slot access inside an `if` condition (not just its branches) is seen.
    #[test]
    fn sees_access_in_condition() {
        let f = fn_with_body(
            "cond",
            vec![("arg0", Type::Long)],
            vec![Statement::While(x_lir::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: loop_body(vec![Statement::If(x_lir::IfStatement {
                    condition: call("x_list_get_int", vec![var("arg0"), var("t0")]),
                    then_branch: Box::new(Statement::Break),
                    else_branch: None,
                })]),
            })],
        );
        let facts = callee_facts(&[&f], &Default::default());
        let mut next = 0usize;
        let plans = plan_function(&f, &facts, &mut next);
        assert_eq!(plans[0].as_ref().expect("planned").vars[0].receiver, "arg0");
    }

    /// A list grown inside the loop must not be hoisted.
    #[test]
    fn rejects_grown_list() {
        let f = fn_with_body(
            "grow",
            vec![],
            vec![
                assign("t1", call("x_list_new_kind", vec![int(1)])),
                assign("t0", var("t1")),
                Statement::While(x_lir::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: loop_body(vec![
                        assign("t2", call("x_list_get_int", vec![var("t0"), int(0)])),
                        Statement::Expression(call("x_list_push_int", vec![var("t0"), var("t2")])),
                    ]),
                }),
            ],
        );
        let facts = callee_facts(&[&f], &Default::default());
        let mut next = 0usize;
        let plans = plan_function(&f, &facts, &mut next);
        assert!(plans[0].is_none(), "list is grown in the body");
    }

    /// A parameter used only through one kind's helpers is a valid view.
    #[test]
    fn plans_typed_parameter() {
        let f = fn_with_body(
            "read_strs",
            vec![("arg0", Type::Long), ("arg1", Type::Long)],
            vec![Statement::While(x_lir::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: loop_body(vec![assign(
                    "t0",
                    call("x_list_get_str", vec![var("arg0"), var("arg1")]),
                )]),
            })],
        );
        let facts = callee_facts(&[&f], &Default::default());
        let mut next = 0usize;
        let plans = plan_function(&f, &facts, &mut next);
        let plan = plans[0].as_ref().expect("parameter loop planned");
        assert_eq!(plan.vars[0].receiver, "arg0");
        assert_eq!(plan.vars[0].kind, ListKind::Str);
    }

    /// A callee that may grow its list argument disqualifies the loop.
    #[test]
    fn rejects_callee_that_may_grow_the_list() {
        let helper = fn_with_body(
            "helper",
            vec![(
                "arg0",
                Type::Pointer(Box::new(Type::Named("XValue".into()))),
            )],
            vec![Statement::Expression(call(
                "x_list_push_int",
                vec![var("arg0"), int(7)],
            ))],
        );
        let f = fn_with_body(
            "caller",
            vec![("arg0", Type::Long)],
            vec![Statement::While(x_lir::WhileStatement {
                condition: Expression::Literal(Literal::Bool(true)),
                body: loop_body(vec![
                    assign("t0", call("x_list_get_int", vec![var("arg0"), int(0)])),
                    Statement::Expression(call("helper", vec![var("arg0")])),
                ]),
            })],
        );
        let facts = callee_facts(&[&helper, &f], &Default::default());
        let mut next = 0usize;
        let plans = plan_function(&f, &facts, &mut next);
        assert!(plans[0].is_none());
    }

    /// Helpers returning a freshly built list are treated as constructions.
    #[test]
    fn callee_return_kind_propagates() {
        let maker = fn_with_body(
            "make",
            vec![("arg0", Type::Long)],
            vec![
                assign("t0", call("x_list_new_kind", vec![int(2)])),
                Statement::Return(Some(var("t0"))),
            ],
        );
        let f = fn_with_body(
            "use_made",
            vec![],
            vec![
                assign("t5", call("make", vec![int(3)])),
                assign("t6", int(0)),
                Statement::While(x_lir::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: loop_body(vec![assign(
                        "t7",
                        call("x_list_get_double", vec![var("t5"), var("t6")]),
                    )]),
                }),
            ],
        );
        let facts = callee_facts(&[&maker, &f], &Default::default());
        let mut next = 0usize;
        let plans = plan_function(&f, &facts, &mut next);
        let plan = plans[0].as_ref().expect("planned");
        assert_eq!(plan.vars[0].kind, ListKind::F64);
    }

    /// A loop that returns the handle must not be hoisted.
    #[test]
    fn rejects_escaped_handle() {
        let f = fn_with_body(
            "escape",
            vec![],
            vec![
                assign("t1", call("x_list_new_kind", vec![int(1)])),
                assign("t0", var("t1")),
                Statement::While(x_lir::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: loop_body(vec![
                        assign("t2", call("x_list_get_int", vec![var("t0"), int(0)])),
                        Statement::Return(Some(var("t0"))),
                    ]),
                }),
            ],
        );
        let facts = callee_facts(&[&f], &Default::default());
        let mut next = 0usize;
        let plans = plan_function(&f, &facts, &mut next);
        assert!(plans[0].is_none());
    }
    fn mul(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::Multiply, Box::new(a), Box::new(b))
    }
    fn add(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::Add, Box::new(a), Box::new(b))
    }
    fn sub(a: Expression, b: Expression) -> Expression {
        Expression::Binary(BinaryOp::Subtract, Box::new(a), Box::new(b))
    }

    #[test]
    fn affine_index_parses_plain_and_multiplied_forms() {
        // xs[i] -> (0, m=1)
        let (b, m) = index_base_offset(&var("i"), "i").unwrap();
        assert_eq!(m, 1);
        assert_eq!(b, int(0));
        // xs[i * 3] -> (0, m=3)
        let (b, m) = index_base_offset(&mul(var("i"), int(3)), "i").unwrap();
        assert_eq!(m, 3);
        assert_eq!(b, int(0));
        // xs[i * 3 + 2] -> (2, m=3)
        let (b, m) = index_base_offset(&add(mul(var("i"), int(3)), int(2)), "i").unwrap();
        assert_eq!(m, 3);
        assert_eq!(b, int(2));
        // xs[base + i] -> (base, m=1)
        let (b, m) = index_base_offset(&add(var("base"), var("i")), "i").unwrap();
        assert_eq!(m, 1);
        assert_eq!(b, var("base"));
        // xs[(base + i) - 1] -> (base - 1, m=1)
        let (b, m) = index_base_offset(&sub(add(var("base"), var("i")), int(1)), "i").unwrap();
        assert_eq!(m, 1);
        assert_eq!(b, sub(var("base"), int(1)));
        // xs[k + i * 3] -> (k, m=3)
        let (b, m) = index_base_offset(&add(var("k"), mul(var("i"), int(3))), "i").unwrap();
        assert_eq!(m, 3);
        assert_eq!(b, var("k"));
        // xs[i - 1] is affine with a negative base: the lower-bound check
        // (base >= 0) then fails and the access falls back to the checked path.
        let (b, m) = index_base_offset(&sub(var("i"), int(1)), "i").unwrap();
        assert_eq!(m, 1);
        assert_eq!(b, sub(int(0), int(1)));
        // `i + i` parses as `1 * i + i`, but the guard's free-variable check
        // rejects it because the base mentions the induction variable.
        let (b, m) = index_base_offset(&add(var("i"), var("i")), "i").unwrap();
        assert_eq!(m, 1);
        assert_eq!(b, var("i"));
        // Non-affine / unrelated expressions are rejected.
        assert!(index_base_offset(&var("j"), "i").is_none());
        assert!(index_base_offset(&mul(var("i"), var("i")), "i").is_none());
    }

    #[test]
    fn planner_records_affine_range_guard() {
        let f = fn_with_body(
            "fill",
            vec![("n", Type::Long)],
            vec![
                assign("t1", call("x_list_new_kind", vec![int(1)])),
                assign("t0", var("t1")),
                assign("t2", int(0)),
                Statement::While(x_lir::WhileStatement {
                    condition: Expression::Literal(Literal::Bool(true)),
                    body: loop_body(vec![
                        Statement::If(x_lir::IfStatement {
                            condition: Expression::Unary(
                                x_lir::UnaryOp::Not,
                                Box::new(Expression::Binary(
                                    BinaryOp::LessThan,
                                    Box::new(var("t2")),
                                    Box::new(int(4)),
                                )),
                            ),
                            then_branch: Box::new(Statement::Break),
                            else_branch: None,
                        }),
                        assign(
                            "t3",
                            call(
                                "x_list_set_int",
                                vec![var("t0"), mul(var("t2"), int(3)), int(7)],
                            ),
                        ),
                        assign("t2", add(var("t2"), int(1))),
                    ]),
                }),
            ],
        );
        let mut id = 0;
        let facts = HashMap::new();
        let plans = plan_function(&f, &facts, &mut id);
        let plan = plans
            .iter()
            .flatten()
            .find(|p| p.vars.iter().any(|v| v.receiver == "t0"))
            .expect("loop plan for t0");
        let var = plan.vars.iter().find(|v| v.receiver == "t0").unwrap();
        let guard = var.guard.as_ref().expect("range guard");
        assert_eq!(guard.iv, "t2");
        assert_eq!(guard.bases.len(), 1);
        assert_eq!(guard.bases[0].m, 3);
        assert!(matches!(guard.bound, GuardBound::Literal(4)));
    }
}

/// A receiver expression the pass may hoist, as its LIR spelling: a local, a
/// parameter, or one field of a parameter (`arg0.slots`). Field receivers are
/// safe only when the method never reassigns that field (checked separately).
fn candidate_receiver(expr: &Expression) -> Option<String> {
    match expr {
        Expression::Variable(n) if is_temp(n) || is_param(n) => Some(n.clone()),
        Expression::Member(base, field) | Expression::PointerMember(base, field) => {
            let root = candidate_receiver(base)?;
            if is_param(&root) {
                Some(format!("{}.{}", root, field))
            } else {
                None
            }
        }
        _ => None,
    }
}

/// For `argN.field`, return `(argN, field)`.
/// Collect single-assignment locals initialised from `base.field` /
/// `base->field` (the MIR materialises a class field into a temp before
/// indexing it).
fn collect_field_aliases(
    stmt: &Statement,
    writes: &HashMap<String, usize>,
    out: &mut HashMap<String, String>,
) {
    fn note(
        name: &str,
        rhs: &Expression,
        writes: &HashMap<String, usize>,
        out: &mut HashMap<String, String>,
    ) {
        if writes.get(name).copied().unwrap_or(0) != 1 {
            return;
        }
        match rhs {
            Expression::Member(base, _) | Expression::PointerMember(base, _) => {
                if let Expression::Variable(b) = base.as_ref() {
                    out.insert(name.to_string(), b.clone());
                }
            }
            _ => {}
        }
    }
    match stmt {
        Statement::Variable(v) => {
            if let Some(init) = &v.initializer {
                note(&v.name, init, writes, out);
            }
        }
        Statement::Expression(e) => {
            if let Expression::Assign(lhs, rhs) = e {
                if let Expression::Variable(name) = lhs.as_ref() {
                    note(name, rhs, writes, out);
                }
            }
        }
        _ => {}
    }
    for child in children(stmt) {
        collect_field_aliases(child, writes, out);
    }
}

fn field_receiver_base(recv: &str) -> Option<(&str, &str)> {
    let (base, field) = recv.split_once('.')?;
    if is_param(base) {
        Some((base, field))
    } else {
        None
    }
}

/// True when the loop body assigns `self`-style field `field` of `base`, or
/// hands `base` to a call (which could reassign the field).
fn field_is_reassigned(bodies: &[&Statement], base: &str) -> bool {
    fn scan(expr: &Expression, base: &str) -> bool {
        match expr {
            Expression::Assign(lhs, rhs) => {
                if let Expression::Member(b, _) | Expression::PointerMember(b, _) = lhs.as_ref() {
                    if matches!(b.as_ref(), Expression::Variable(n) if n == base) {
                        return true;
                    }
                }
                scan(lhs, base) || scan(rhs, base)
            }
            Expression::AssignOp(_, lhs, rhs) => {
                if let Expression::Member(b, _) | Expression::PointerMember(b, _) = lhs.as_ref() {
                    if matches!(b.as_ref(), Expression::Variable(n) if n == base) {
                        return true;
                    }
                }
                scan(rhs, base)
            }
            Expression::Call(callee, args) => {
                // A call taking `base` (not a field projection) could mutate it.
                if args
                    .iter()
                    .any(|a| matches!(a, Expression::Variable(n) if n == base))
                {
                    return true;
                }
                scan(callee, base) || args.iter().any(|a| scan(a, base))
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) => scan(a, base) || scan(b, base),
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a)
            | Expression::Member(a, _)
            | Expression::PointerMember(a, _) => scan(a, base),
            Expression::Ternary(a, b, c) => scan(a, base) || scan(b, base) || scan(c, base),
            Expression::Comma(items) => items.iter().any(|i| scan(i, base)),
            _ => false,
        }
    }
    fn scan_stmt(stmt: &Statement, base: &str) -> bool {
        let mut found = false;
        if let Statement::Expression(e) = stmt {
            found = scan(e, base);
        }
        if let Statement::Variable(v) = stmt {
            if let Some(init) = &v.initializer {
                found = scan(init, base);
            }
        }
        if let Statement::Return(Some(e)) = stmt {
            found = scan(e, base);
        }
        found || children(stmt).into_iter().any(|c| scan_stmt(c, base))
    }
    bodies.iter().any(|b| scan_stmt(b, base))
}

/// True when `expr` is exactly the receiver spelling `receiver`
/// (`t<N>`, `arg<N>`, or `arg<N>.<field>`).
pub(crate) fn receiver_matches(expr: &Expression, receiver: &str) -> bool {
    candidate_receiver(expr).is_some_and(|r| r == receiver)
}
