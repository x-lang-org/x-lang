//! XIR → Rust emitter (Tier2 backend; dispatch state-machine form).
//!
//! Emits the [`x_xir::structure_region`] dispatch form — valid for every
//! CFG, including irreducible ones — for the same subset the XIR
//! reference executor and the TypeScript/Python emitters support:
//! scalar ops, direct/indirect (closure) calls, dynamic lists/maps,
//! heap aggregates (`x.rc.alloc`/`set_field`/`field` as shared
//! `Rc<RefCell<…>>` objects), module globals, and print conversions.
//! Values are a generated `XValue` enum mirroring the executor's
//! `ExecValue` identity model one-to-one, so its semantics (checked
//! arithmetic, truncating division, index defaults, struct/enum
//! printing) port directly into the prelude helpers; traps become
//! panics, which exit nonzero like every other backend.
//!
//! The relooper-tree fast path is intentionally not used yet: the
//! dispatch form is always correct. Anything outside the subset is a
//! hard [`EmitError`], never a guess.

use std::collections::{HashMap, HashSet};
use std::fmt;

use x_xir::{
    structure_region, AttrValue, Block, Context, Edge, Module, Operation, StructuredFlow,
    StructuredState, Transition, Type, TypeId, ValueId, DIALECT_CORE, DIALECT_TARGET,
};

/// Why emission failed.
#[derive(Clone, Debug, PartialEq)]
pub enum EmitError {
    /// Region could not be structured.
    Structure(x_xir::StructureError),
    /// Operation outside the emitter subset.
    UnsupportedOp(String),
    /// Call to a callee outside the subset.
    UnsupportedCallee(String),
    /// Wrong operand count for a known operation.
    OperandCount {
        /// Operation name.
        op: String,
        /// Expected operand count.
        expected: usize,
    },
}

impl fmt::Display for EmitError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Structure(error) => write!(f, "cannot structure region: {error}"),
            Self::UnsupportedOp(op) => write!(f, "unsupported operation `{op}`"),
            Self::UnsupportedCallee(name) => write!(f, "unsupported callee `{name}`"),
            Self::OperandCount { op, expected } => {
                write!(f, "`{op}` needs {expected} operand(s)")
            }
        }
    }
}

impl std::error::Error for EmitError {}

impl From<x_xir::StructureError> for EmitError {
    fn from(error: x_xir::StructureError) -> Self {
        Self::Structure(error)
    }
}

type Result<T> = std::result::Result<T, EmitError>;

/// Runtime prelude prepended to every emitted file: the `XValue`
/// identity model plus helpers porting the reference executor's
/// semantics (coercions, checked arithmetic, compare/index defaults,
/// dynamic collections, aggregate field access, `Display` printing).
const PRELUDE: &str = r##"#![allow(dead_code, unused, unreachable_code)]

use std::cell::RefCell;
use std::fmt;
use std::rc::Rc;

#[derive(Clone, Debug, PartialEq)]
enum XValue {
    Int(i64),
    Float(f64),
    Bool(bool),
    Str(String),
    Char(char),
    Unit,
    List(Rc<RefCell<Vec<XValue>>>),
    Map(Rc<RefCell<Vec<(XValue, XValue)>>>),
    Struct(Rc<RefCell<StructObj>>),
}

#[derive(Clone, Debug, PartialEq)]
struct StructObj {
    type_name: String,
    variants: Vec<String>,
    field_names: Vec<String>,
    fields: Vec<XValue>,
}

impl fmt::Display for XValue {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            XValue::Int(v) => write!(f, "{v}"),
            XValue::Bool(v) => write!(f, "{v}"),
            XValue::Float(v) => {
                if v.fract() == 0.0 && v.is_finite() {
                    write!(f, "{v:.1}")
                } else {
                    write!(f, "{v}")
                }
            }
            XValue::Str(v) => write!(f, "{v}"),
            XValue::Char(c) => write!(f, "{c}"),
            XValue::List(items) => {
                let items = items.borrow();
                let parts: Vec<String> = items.iter().map(ToString::to_string).collect();
                write!(f, "[{}]", parts.join(", "))
            }
            XValue::Map(entries) => {
                let entries = entries.borrow();
                let parts: Vec<String> =
                    entries.iter().map(|(k, v)| format!("{k}: {v}")).collect();
                write!(f, "{{{}}}", parts.join(", "))
            }
            XValue::Struct(obj) => {
                let obj = obj.borrow();
                if obj.variants.is_empty() {
                    let parts: Vec<String> = obj
                        .field_names
                        .iter()
                        .zip(obj.fields.iter())
                        .map(|(n, v)| format!("{n}: {v}"))
                        .collect();
                    write!(f, "{}{{{}}}", obj.type_name, parts.join(", "))
                } else {
                    let tag = _xint(obj.fields.first().unwrap_or(&XValue::Unit));
                    let variant = usize::try_from(tag)
                        .ok()
                        .and_then(|i| obj.variants.get(i))
                        .map_or("?", String::as_str);
                    let payloads: Vec<String> = obj
                        .fields
                        .get(1..)
                        .unwrap_or_default()
                        .iter()
                        .filter(|v| !matches!(v, XValue::Unit))
                        .map(ToString::to_string)
                        .collect();
                    if payloads.is_empty() {
                        write!(f, "{}.{}", obj.type_name, variant)
                    } else {
                        write!(f, "{}.{}({})", obj.type_name, variant, payloads.join(", "))
                    }
                }
            }
            XValue::Unit => write!(f, "()"),
        }
    }
}

fn _xint(v: &XValue) -> i64 {
    match v {
        XValue::Int(n) => *n,
        XValue::Float(n) => *n as i64,
        XValue::Bool(b) => i64::from(*b),
        XValue::Char(c) => *c as i64,
        _ => 0,
    }
}

fn _xflt(v: &XValue) -> f64 {
    match v {
        XValue::Float(n) => *n,
        XValue::Int(n) => *n as f64,
        XValue::Bool(b) => i64::from(*b) as f64,
        XValue::Char(c) => *c as i64 as f64,
        _ => 0.0,
    }
}

fn _xbool(v: &XValue) -> bool {
    match v {
        XValue::Bool(b) => *b,
        XValue::Int(n) => *n != 0,
        XValue::Float(n) => *n != 0.0,
        _ => false,
    }
}

fn _xstr(v: &XValue) -> String {
    v.to_string()
}

fn _xints(a: &XValue, b: &XValue) -> (i64, i64) {
    match (a, b) {
        (XValue::Int(x), XValue::Int(y)) => (*x, *y),
        _ => panic!("integer operands expected"),
    }
}

fn _xfloat_pair(a: &XValue, b: &XValue) -> Option<(f64, f64)> {
    let fa = match a {
        XValue::Float(n) => Some(*n),
        XValue::Int(n) => Some(*n as f64),
        _ => None,
    };
    let fb = match b {
        XValue::Float(n) => Some(*n),
        XValue::Int(n) => Some(*n as f64),
        _ => None,
    };
    match (fa, fb) {
        (Some(x), Some(y))
            if matches!(a, XValue::Float(_)) || matches!(b, XValue::Float(_)) =>
        {
            Some((x, y))
        }
        _ => None,
    }
}

fn _xadd(a: &XValue, b: &XValue) -> XValue {
    if let Some((x, y)) = _xfloat_pair(a, b) {
        return XValue::Float(x + y);
    }
    let (x, y) = _xints(a, b);
    XValue::Int(x.checked_add(y).expect("integer overflow"))
}

fn _xsub(a: &XValue, b: &XValue) -> XValue {
    if let Some((x, y)) = _xfloat_pair(a, b) {
        return XValue::Float(x - y);
    }
    let (x, y) = _xints(a, b);
    XValue::Int(x.checked_sub(y).expect("integer overflow"))
}

fn _xmul(a: &XValue, b: &XValue) -> XValue {
    if let Some((x, y)) = _xfloat_pair(a, b) {
        return XValue::Float(x * y);
    }
    let (x, y) = _xints(a, b);
    XValue::Int(x.checked_mul(y).expect("integer overflow"))
}

fn _xdiv(a: &XValue, b: &XValue) -> XValue {
    if let Some((x, y)) = _xfloat_pair(a, b) {
        return XValue::Float(x / y);
    }
    let (x, y) = _xints(a, b);
    if y == 0 {
        panic!("division by zero");
    }
    XValue::Int(x.checked_div(y).expect("integer overflow"))
}

fn _xrem(a: &XValue, b: &XValue) -> XValue {
    if let Some((x, y)) = _xfloat_pair(a, b) {
        return XValue::Float(x % y);
    }
    let (x, y) = _xints(a, b);
    if y == 0 {
        panic!("division by zero");
    }
    XValue::Int(x.checked_rem(y).expect("integer overflow"))
}

fn _xbitand(a: &XValue, b: &XValue) -> XValue {
    let (x, y) = _xints(a, b);
    XValue::Int(x & y)
}

fn _xbitor(a: &XValue, b: &XValue) -> XValue {
    let (x, y) = _xints(a, b);
    XValue::Int(x | y)
}

fn _xxor(a: &XValue, b: &XValue) -> XValue {
    let (x, y) = _xints(a, b);
    XValue::Int(x ^ y)
}

fn _xshl(a: &XValue, b: &XValue) -> XValue {
    let (x, y) = _xints(a, b);
    XValue::Int(
        u32::try_from(y)
            .ok()
            .and_then(|s| x.checked_shl(s))
            .expect("shift overflow"),
    )
}

fn _xshr(a: &XValue, b: &XValue) -> XValue {
    let (x, y) = _xints(a, b);
    XValue::Int(
        u32::try_from(y)
            .ok()
            .and_then(|s| x.checked_shr(s))
            .expect("shift overflow"),
    )
}

fn _xand(a: &XValue, b: &XValue) -> XValue {
    match (a, b) {
        (XValue::Bool(x), XValue::Bool(y)) => XValue::Bool(*x && *y),
        _ => panic!("boolean operands expected"),
    }
}

fn _xor(a: &XValue, b: &XValue) -> XValue {
    match (a, b) {
        (XValue::Bool(x), XValue::Bool(y)) => XValue::Bool(*x || *y),
        _ => panic!("boolean operands expected"),
    }
}

fn _xneg(v: &XValue) -> XValue {
    match v {
        XValue::Int(n) => XValue::Int(n.checked_neg().expect("integer overflow")),
        XValue::Float(n) => XValue::Float(-*n),
        _ => panic!("integer operand expected"),
    }
}

fn _xnot(v: &XValue) -> XValue {
    match v {
        XValue::Bool(b) => XValue::Bool(!*b),
        _ => panic!("boolean operand expected"),
    }
}

fn _xbitnot(v: &XValue) -> XValue {
    match v {
        XValue::Int(n) => XValue::Int(!*n),
        _ => panic!("integer operand expected"),
    }
}

fn _xcmp(pred: &str, a: &XValue, b: &XValue) -> bool {
    macro_rules! ordered {
        ($x:expr, $y:expr) => {
            match pred {
                "eq" => $x == $y,
                "ne" => $x != $y,
                "lt" => $x < $y,
                "le" => $x <= $y,
                "gt" => $x > $y,
                "ge" => $x >= $y,
                _ => panic!("unsupported comparison predicate"),
            }
        };
    }
    match (a, b) {
        (XValue::Int(x), XValue::Int(y)) => ordered!(x, y),
        (XValue::Str(x), XValue::Str(y)) => ordered!(x, y),
        (XValue::Float(x), XValue::Float(y)) => ordered!(x, y),
        (XValue::Char(x), XValue::Char(y)) => ordered!(x, y),
        (XValue::Bool(x), XValue::Bool(y)) => match pred {
            "eq" => x == y,
            "ne" => x != y,
            _ => panic!("ordering comparison on booleans"),
        },
        _ => panic!("comparison operands must match"),
    }
}

fn _xabs(v: &XValue) -> XValue {
    match v {
        XValue::Int(n) => XValue::Int(n.checked_abs().expect("integer overflow")),
        XValue::Float(n) => XValue::Float(n.abs()),
        _ => panic!("numeric operand expected"),
    }
}

fn _xfield(obj: &XValue, name: &str) -> XValue {
    match obj {
        XValue::Struct(o) => {
            let o = o.borrow();
            match o.field_names.iter().position(|f| f == name) {
                Some(i) => o.fields.get(i).cloned().unwrap_or(XValue::Unit),
                None => panic!("unknown field `{name}`"),
            }
        }
        _ => panic!("field of non-struct"),
    }
}

fn _xset_field(obj: &XValue, name: &str, val: XValue) {
    match obj {
        XValue::Struct(o) => {
            let mut o = o.borrow_mut();
            match o.field_names.iter().position(|f| f == name) {
                Some(i) => {
                    if let Some(slot) = o.fields.get_mut(i) {
                        *slot = val;
                    }
                }
                None => panic!("unknown field `{name}`"),
            }
        }
        _ => panic!("set_field of non-struct"),
    }
}

fn _xidx(c: &XValue, i: &XValue) -> XValue {
    match (c, i) {
        (XValue::List(items), XValue::Int(n)) if *n >= 0 => items
            .borrow()
            .get(*n as usize)
            .cloned()
            .unwrap_or(XValue::Int(0)),
        (XValue::Str(s), XValue::Int(n)) => {
            if *n < 0 {
                XValue::Str(String::new())
            } else {
                s.chars()
                    .nth(*n as usize)
                    .map_or_else(|| XValue::Str(String::new()), XValue::Char)
            }
        }
        (XValue::Map(entries), key) => entries
            .borrow()
            .iter()
            .find(|(k, _)| k == key)
            .map(|(_, v)| v.clone())
            .unwrap_or(XValue::Unit),
        _ => XValue::Int(0),
    }
}

fn _xlist_len(v: &XValue) -> i64 {
    match v {
        XValue::List(items) => items.borrow().len() as i64,
        XValue::Map(entries) => entries.borrow().len() as i64,
        _ => 0,
    }
}

fn _xmap_len(v: &XValue) -> i64 {
    match v {
        XValue::Map(entries) => entries.borrow().len() as i64,
        _ => 0,
    }
}

fn _xlist_get(l: &XValue, i: &XValue) -> XValue {
    match (l, i) {
        (XValue::List(items), XValue::Int(n)) if *n >= 0 => items
            .borrow()
            .get(*n as usize)
            .cloned()
            .unwrap_or(XValue::Int(0)),
        _ => XValue::Int(0),
    }
}

fn _xlist_push(l: &XValue, item: &XValue) {
    if let XValue::List(items) = l {
        items.borrow_mut().push(item.clone());
    }
}

fn _xpush_int(l: &XValue, v: &XValue) {
    if let XValue::List(items) = l {
        items.borrow_mut().push(XValue::Int(_xint(v)));
    }
}

fn _xpush_double(l: &XValue, v: &XValue) {
    if let XValue::List(items) = l {
        items.borrow_mut().push(XValue::Float(_xflt(v)));
    }
}

fn _xpush_str(l: &XValue, v: &XValue) {
    if let XValue::List(items) = l {
        let value = match v {
            XValue::Str(s) => XValue::Str(s.clone()),
            _ => XValue::Str(String::new()),
        };
        items.borrow_mut().push(value);
    }
}

fn _xmap_put(m: &XValue, k: &XValue, v: &XValue) {
    if let XValue::Map(entries) = m {
        let mut entries = entries.borrow_mut();
        match entries.iter_mut().find(|(ek, _)| ek == k) {
            Some(slot) => slot.1 = v.clone(),
            None => entries.push((k.clone(), v.clone())),
        }
    }
}

fn _xmap_get(m: &XValue, k: &XValue) -> XValue {
    match m {
        XValue::Map(entries) => entries
            .borrow()
            .iter()
            .find(|(ek, _)| ek == k)
            .map(|(_, v)| v.clone())
            .unwrap_or(XValue::Unit),
        _ => XValue::Unit,
    }
}

fn _xsubstr(s: &XValue, a: &XValue, b: &XValue) -> XValue {
    let text = match s {
        XValue::Str(t) => t.clone(),
        _ => String::new(),
    };
    let index_of = |v: &XValue| -> i64 {
        match v {
            XValue::Int(n) => *n,
            XValue::Float(n) => *n as i64,
            _ => panic!("integer indices expected"),
        }
    };
    let start = index_of(a);
    let end = index_of(b);
    let chars: Vec<char> = text.chars().collect();
    if start < 0
        || end < 0
        || start > end
        || start as usize > chars.len()
        || end as usize > chars.len()
    {
        XValue::Str(String::new())
    } else {
        XValue::Str(chars[start as usize..end as usize].iter().collect())
    }
}

fn _xchar(v: &XValue) -> XValue {
    XValue::Char(char::from_u32(_xint(v) as u32).unwrap_or('\0'))
}

fn _xconcat(a: &XValue, b: &XValue) -> XValue {
    XValue::Str(format!("{a}{b}"))
}

fn _xstrlen(v: &XValue) -> i64 {
    v.to_string().chars().count() as i64
}

"##;

/// A parsed `x.core.struct` declaration: field names/types in layout
/// order plus enum variant names (tag order, empty for class/record).
struct StructDecl {
    field_names: Vec<String>,
    field_types: Vec<Type>,
    variants: Vec<String>,
}

/// Module-level emission scope: defined function names (call checking)
/// plus aggregate declarations (`x.rc.alloc` object construction).
struct EmitScope {
    defined: HashSet<String>,
    decls: HashMap<String, StructDecl>,
}

/// Emits a whole XIR module as executable Rust source text.
///
/// Functions with bodies are emitted in definition order; extern ops are
/// skipped (their callees are either special-cased inline or rejected).
/// When a `main` function exists, the generated `fn main` invokes it and
/// propagates an integer result to the process exit code; without one an
/// empty `fn main` keeps the file compilable (nothing executes, exit 0).
///
/// # Errors
///
/// Returns [`EmitError`] for unstructurable regions and operations outside
/// the emitter subset.
pub fn emit_module(context: &mut Context, module: &Module) -> Result<String> {
    // Names with bodies: calls to anything else (externs) must be either
    // special-cased below or rejected here — never emitted as calls to
    // functions that do not exist.
    let defined: HashSet<String> = module
        .ops
        .iter()
        .filter(|op| !op.regions.is_empty())
        .filter_map(|op| attr_symbol(context, op, "sym").map(str::to_string))
        .collect();
    let mut out = String::from("// generated from XIR by x-codegen-rust\n");
    out.push_str(PRELUDE);
    // Module-level mutable globals (`x.core.global` at module scope):
    // one `thread_local!` cell per global, initialized from the literal
    // `init` attribute (or unit when absent).
    let mut global_inits: Vec<(String, String)> = Vec::new();
    for op in &module.ops {
        let dialect = context.resolve(op.name.dialect).unwrap_or("");
        let name = context.resolve(op.name.op).unwrap_or("");
        if dialect != DIALECT_CORE || name != "global" {
            continue;
        }
        let Some(global) = attr_symbol(context, op, "name") else {
            continue;
        };
        let init = match attr_value(context, op, "init") {
            Some(AttrValue::Integer(number)) => format!("XValue::Int({number})"),
            Some(AttrValue::Bool(flag)) => format!("XValue::Bool({flag})"),
            Some(AttrValue::Float(number)) => format!("XValue::Float({})", float_literal(*number)),
            Some(AttrValue::String(text)) => {
                format!("XValue::Str({}.to_string())", rust_string_literal(text))
            }
            Some(AttrValue::Unit) | None => "XValue::Unit".to_string(),
            Some(_) => {
                return Err(EmitError::UnsupportedOp(
                    "x.core.global (unsupported init)".to_string(),
                ));
            }
        };
        global_inits.push((global_var(global), init));
    }
    global_inits.sort();
    global_inits.dedup();
    if !global_inits.is_empty() {
        out.push_str("thread_local! {\n");
        for (var, init) in &global_inits {
            out.push_str(&format!(
                "    static {var}: RefCell<XValue> = RefCell::new({init});\n"
            ));
        }
        out.push_str("}\n\n");
    }
    // Aggregate declarations (`x.core.struct`) for `x.rc.alloc`.
    let mut decls: HashMap<String, StructDecl> = HashMap::new();
    for op in &module.ops {
        if op.regions.is_empty()
            && context.resolve(op.name.dialect) == Some(DIALECT_CORE)
            && context.resolve(op.name.op) == Some("struct")
        {
            if let (Some(name), Some(decl)) =
                (attr_symbol(context, op, "name"), struct_decl(context, op))
            {
                decls.insert(name.to_string(), decl);
            }
        }
    }
    // Entry-block arity per defined function, for the closure dispatch
    // helper below (Rust is statically arities unlike Python's splat).
    let mut arities: HashMap<String, usize> = HashMap::new();
    for op in &module.ops {
        if let (Some(name), Some(region)) = (attr_symbol(context, op, "sym"), op.regions.first()) {
            if let Some(entry) = region.blocks.first() {
                arities.insert(name.to_string(), entry.args.len());
            }
        }
    }
    // 闭包分发助手：每个 `__Closure…` 声明对应一个同名提升函数，捕获
    // 字段（`__fn_id` 头字之后的字段）依次传入。声明序不确定 → 按名排序保确定性。
    let mut closure_names: Vec<&String> = decls
        .keys()
        .filter(|name| name.starts_with("__Closure"))
        .collect();
    closure_names.sort();
    if !closure_names.is_empty() {
        let mut helper = String::from(
            "fn _xcall(c: &XValue, args: Vec<XValue>) -> XValue {\n    let (name, mut full) = match c {\n        XValue::Struct(o) => {\n            let o = o.borrow();\n            let mut v = vec![c.clone()];\n            v.extend(o.fields.iter().skip(1).cloned());\n            (o.type_name.clone(), v)\n        }\n        _ => panic!(\"bad closure\"),\n    };\n    full.extend(args);\n    match name.as_str() {\n",
        );
        for name in &closure_names {
            let Some(&arity) = arities.get(name.as_str()) else {
                continue;
            };
            let call_args: Vec<String> = (0..arity).map(|i| format!("full[{i}].clone()")).collect();
            helper.push_str(&format!(
                "        {:?} => {}({}),\n",
                name.as_str(),
                fn_name(name),
                call_args.join(", ")
            ));
        }
        helper.push_str("        _ => panic!(\"bad closure\"),\n    }\n}\n\n");
        out.push_str(&helper);
    }
    let scope = EmitScope { defined, decls };
    let has_main = scope.defined.contains("main");
    for op in &module.ops {
        let Some(name) = attr_symbol(context, op, "sym") else {
            continue;
        };
        let name = name.to_string();
        let Some(region) = op.regions.first() else {
            continue; // extern declaration; handled (or rejected) at calls
        };
        let emitted = match structure_region(context, region) {
            Ok(flow) => emit_function(context, &name, region.blocks.as_slice(), &flow, &scope),
            Err(error) => Err(EmitError::Structure(error)),
        };
        match emitted {
            Ok(text) => {
                out.push_str(&text);
                out.push('\n');
            }
            // Without an entry point nothing executes, so an unemittable
            // dead helper (e.g. the Option prelude in an empty program)
            // can be skipped; with `main` every failure stays a hard error.
            // A skipped helper still needs a stub: other emitted helpers
            // may reference it by name (Rust resolves names statically,
            // unlike Python's call-time lookup).
            Err(error) => {
                if has_main {
                    return Err(error);
                }
                let arity = region.blocks.first().map_or(0, |block| block.args.len());
                let params: Vec<String> = (0..arity).map(|i| format!("_a{i}: XValue")).collect();
                out.push_str(&format!(
                    "fn {}({}) -> XValue {{ panic!(\"unsupported function `{name}`\") }}\n",
                    fn_name(&name),
                    params.join(", ")
                ));
            }
        }
    }
    if has_main {
        out.push_str(
            "\nfn main() {\n    let __result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| _xfn_main()));\n    match __result {\n        Ok(__exit) => match __exit {\n            XValue::Int(n) => std::process::exit(n as i32),\n            XValue::Float(f) => std::process::exit(f as i32),\n            _ => {}\n        },\n        Err(_) => std::process::exit(1),\n    }\n}\n",
        );
    } else {
        out.push_str("\nfn main() {}\n");
    }
    Ok(out)
}

/// [`x_codegen::Backend`] adapter for the Rust XIR emitter, so the
/// driver registry can select it like any other backend. Legalization is
/// the shared `x_xir` target pass (this emitter needs no `x.target` ops);
/// emission clones the context because structuring allocates slot values.
#[derive(Clone, Copy, Debug, Default)]
pub struct RustXirBackend;

impl x_codegen::Backend for RustXirBackend {
    type Config = ();

    fn capabilities(&self) -> x_codegen::BackendCapabilities {
        x_codegen::BackendCapabilities {
            tier: x_codegen::Tier::Tier2,
            ..x_codegen::BackendCapabilities::default()
        }
    }

    fn legalize(
        &self,
        context: &mut Context,
        module: &mut Module,
        target: &x_abi::TargetSpec,
    ) -> std::result::Result<(), x_codegen::BackendError> {
        x_xir::legalize_for_target(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_intrinsics(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_casts(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_cmps(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        Ok(())
    }

    fn emit(
        &mut self,
        context: &Context,
        module: &Module,
        out: &mut dyn std::io::Write,
    ) -> std::result::Result<x_codegen::EmitOutput, x_codegen::BackendError> {
        let mut context = context.clone();
        let text =
            emit_module(&mut context, module).map_err(|error| x_codegen::BackendError::Emit {
                message: error.to_string(),
            })?;
        out.write_all(text.as_bytes())
            .map_err(|error| x_codegen::BackendError::io(&error))?;
        Ok(x_codegen::EmitOutput {
            primary: Some(x_codegen::Artifact::source("main.rs", &text)),
            ..x_codegen::EmitOutput::default()
        })
    }

    fn link(
        &self,
        _inputs: &[x_codegen::Artifact],
        _out: &std::path::Path,
        _options: &x_codegen::LinkOptions,
    ) -> std::result::Result<(), x_codegen::BackendError> {
        Err(x_codegen::BackendError::Unsupported {
            feature: "linking (source backend; compile the output with rustc)".to_string(),
        })
    }
}

fn attr_symbol<'c>(context: &'c Context, op: &Operation, key: &str) -> Option<&'c str> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            if let AttrValue::Symbol(sym) = value {
                return context.resolve(*sym);
            }
        }
    }
    None
}

fn attr_value<'c>(context: &Context, op: &'c Operation, key: &str) -> Option<&'c AttrValue> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            return Some(value);
        }
    }
    None
}

/// Resolves a type-valued attribute by (uninterned) key name.
fn attr_type_id(context: &Context, op: &Operation, key: &str) -> Option<TypeId> {
    match attr_value(context, op, key) {
        Some(AttrValue::Type(type_id)) => Some(*type_id),
        _ => None,
    }
}

/// Resolves a string-array attribute by (uninterned) key name (empty
/// when absent).
fn attr_string_array(context: &Context, op: &Operation, key: &str) -> Vec<String> {
    match attr_value(context, op, key) {
        Some(AttrValue::StringArray(items)) => items.clone(),
        _ => Vec::new(),
    }
}

/// The aggregate name behind a `*struct T` (or bare `struct T`) type id.
fn struct_type_name(context: &Context, type_id: TypeId) -> Option<String> {
    let ty = context.types.get(type_id)?;
    let ty = match ty {
        Type::Pointer(inner) => context.types.get(*inner)?,
        other => other,
    };
    match ty {
        Type::Struct { name, .. } => context.resolve(*name).map(ToString::to_string),
        _ => None,
    }
}

/// Parses one `x.core.struct` declaration op.
fn struct_decl(context: &Context, op: &Operation) -> Option<StructDecl> {
    let fields_id = attr_type_id(context, op, "fields")?;
    let Type::Tuple(field_ids) = context.types.get(fields_id)?.clone() else {
        return None;
    };
    let field_types: Vec<Type> = field_ids
        .iter()
        .filter_map(|id| context.types.get(*id).cloned())
        .collect();
    Some(StructDecl {
        field_names: attr_string_array(context, op, "field_names"),
        field_types,
        variants: attr_string_array(context, op, "variants"),
    })
}

fn slot_name(slot: ValueId) -> String {
    format!("_s{}", slot.raw())
}

fn value_name(value: ValueId) -> String {
    format!("_v{}", value.raw())
}

/// Rust static for a module global referenced by name.
fn global_var(name: &str) -> String {
    let mut out = String::from("_g_");
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    out
}

/// Rust identifier for a user function: `_xfn_` prefix keeps names clear
/// of Rust keywords (`match`, `type`, …) and prelude helpers.
fn fn_name(name: &str) -> String {
    let mut out = String::from("_xfn_");
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    out
}

/// Zero-value literal for an aggregate field type at `x.rc.alloc`,
/// recursing into nested aggregates like the executor's `zero_value`
/// (depth-bounded so recursive pointer fields terminate in unit).
fn zero_expr(
    context: &Context,
    decls: &HashMap<String, StructDecl>,
    ty: &Type,
    depth: u32,
) -> String {
    match ty {
        Type::Int(_) => "XValue::Int(0)".to_string(),
        Type::Float(_) => "XValue::Float(0.0)".to_string(),
        Type::Bool => "XValue::Bool(false)".to_string(),
        Type::Opaque(symbol) if context.resolve(*symbol) == Some("string") => {
            "XValue::Str(String::new())".to_string()
        }
        Type::Pointer(inner) if depth < 4 => context.types.get(*inner).map_or_else(
            || "XValue::Unit".to_string(),
            |inner_ty| zero_expr(context, decls, inner_ty, depth + 1),
        ),
        Type::Struct { name, .. } if depth < 4 => {
            let name = context.resolve(*name).unwrap_or("");
            if decls.contains_key(name) {
                struct_literal(context, decls, name, depth + 1)
            } else {
                "XValue::Unit".to_string()
            }
        }
        _ => "XValue::Unit".to_string(),
    }
}

/// `XValue::Struct(…)` construction literal for a declared aggregate
/// with zero-initialized fields (see [`zero_expr`]).
fn struct_literal(
    context: &Context,
    decls: &HashMap<String, StructDecl>,
    type_name: &str,
    depth: u32,
) -> String {
    let Some(decl) = decls.get(type_name) else {
        return "XValue::Unit".to_string();
    };
    let variants: Vec<String> = decl
        .variants
        .iter()
        .map(|v| format!("{}.to_string()", rust_string_literal(v)))
        .collect();
    let field_names: Vec<String> = decl
        .field_names
        .iter()
        .map(|f| format!("{}.to_string()", rust_string_literal(f)))
        .collect();
    let fields: Vec<String> = decl
        .field_types
        .iter()
        .map(|field_ty| zero_expr(context, decls, field_ty, depth))
        .collect();
    format!(
        "XValue::Struct(Rc::new(RefCell::new(StructObj {{ type_name: {}.to_string(), variants: vec![{}], field_names: vec![{}], fields: vec![{}] }})))",
        rust_string_literal(type_name),
        variants.join(", "),
        field_names.join(", "),
        fields.join(", ")
    )
}

fn emit_function(
    context: &Context,
    name: &str,
    blocks: &[Block],
    flow: &StructuredFlow,
    scope: &EmitScope,
) -> Result<String> {
    // Block arguments read through their slot; every other SSA value keeps
    // its `_v<id>` variable.
    let mut arg_slots: HashMap<ValueId, String> = HashMap::new();
    for (block, state) in blocks.iter().zip(flow.states.iter()) {
        for (&arg, slot) in block.args.iter().zip(state.args.iter()) {
            arg_slots.insert(arg, slot_name(*slot));
        }
    }
    // `x.core.global` results read through to the module static, so every
    // use (load, call operand, store target) sees the live value.
    let mut global_refs: HashMap<ValueId, String> = HashMap::new();
    for block in blocks {
        for op in &block.ops {
            let dialect = context.resolve(op.name.dialect).unwrap_or("");
            let op_name = context.resolve(op.name.op).unwrap_or("");
            if dialect == DIALECT_CORE && op_name == "global" {
                if let (Some(result), Some(global)) =
                    (op.results.first(), attr_symbol(context, op, "name"))
                {
                    global_refs.insert(*result, global_var(global));
                }
            }
        }
    }
    let expr = |value: ValueId| -> String {
        if let Some(global) = global_refs.get(&value) {
            return format!("{global}.with(|__c| __c.borrow().clone())");
        }
        let base = arg_slots
            .get(&value)
            .cloned()
            .unwrap_or_else(|| value_name(value));
        format!("{base}.clone()")
    };

    let params: Vec<String> = (0..flow.params.len())
        .map(|index| format!("_a{index}"))
        .collect();
    let signature: Vec<String> = params.iter().map(|p| format!("{p}: XValue")).collect();

    let mut out = String::new();
    out.push_str(&format!(
        "fn {}({}) -> XValue {{\n",
        fn_name(name),
        signature.join(", ")
    ));

    // Initialize every slot, SSA result, and edge temp (`XValue::Unit` =
    // undefined) so cross-block uses stay defined regardless of path.
    let mut declared: Vec<String> = Vec::new();
    for slot in flow.states.iter().flat_map(|state| state.args.iter()) {
        declared.push(slot_name(*slot));
    }
    for block in blocks {
        for op in &block.ops {
            for result in &op.results {
                declared.push(value_name(*result));
            }
        }
    }
    for state in &flow.states {
        for index in 0..transition_edge_assignments(&state.transition) {
            declared.push(format!("_t{}_{}", state.block.raw(), index));
        }
        if matches!(state.transition, Transition::Switch { .. }) {
            declared.push(format!("_sw{}", state.block.raw()));
        }
    }
    declared.sort();
    declared.dedup();
    for var in &declared {
        out.push_str(&format!("    let mut {var}: XValue = XValue::Unit;\n"));
    }
    for (index, slot) in flow.params.iter().enumerate() {
        out.push_str(&format!("    {} = {};\n", slot_name(*slot), params[index]));
    }

    out.push_str("    let mut _state: i32 = 0;\n    loop {\n        match _state {\n");
    for (index, state) in flow.states.iter().enumerate() {
        out.push_str(&format!("            {index} => {{\n"));
        for op in &blocks[index].ops {
            emit_op(context, op, &expr, scope, &global_refs, &mut out)?;
        }
        emit_transition(state, &expr, &mut out);
        out.push_str("            }\n");
    }
    out.push_str("            _ => panic!(\"bad state\"),\n        }\n    }\n}\n");
    Ok(out)
}

/// Maximum edge-assignment count over a state's outgoing edges (the
/// `_t<block>_<i>` temp names are shared across all edges of a block).
fn transition_edge_assignments(transition: &Transition) -> usize {
    match transition {
        Transition::Goto(edge) => edge.assignments.len(),
        Transition::CondBranch {
            then_edge,
            else_edge,
            ..
        } => then_edge.assignments.len().max(else_edge.assignments.len()),
        Transition::Switch { cases, default, .. } => cases
            .iter()
            .map(|(_, edge)| edge.assignments.len())
            .chain(std::iter::once(default.assignments.len()))
            .max()
            .unwrap_or(0),
        Transition::Return { .. } | Transition::Unreachable => 0,
    }
}

fn emit_transition(state: &StructuredState, expr: &dyn Fn(ValueId) -> String, out: &mut String) {
    let assignments = |edge: &Edge, out: &mut String, indent: &str| {
        // Evaluate RHS into temps first (parallel phi semantics).
        let mut temps = Vec::with_capacity(edge.assignments.len());
        for (index, assignment) in edge.assignments.iter().enumerate() {
            let temp = format!("_t{}_{}", state.block.raw(), index);
            out.push_str(&format!("{indent}{temp} = {};\n", expr(assignment.value)));
            temps.push((assignment.slot, temp));
        }
        for (slot, temp) in temps {
            out.push_str(&format!("{indent}{} = {temp}.clone();\n", slot_name(slot)));
        }
    };
    match &state.transition {
        Transition::Goto(edge) => {
            assignments(edge, out, "                ");
            out.push_str(&format!(
                "                _state = {};\n",
                edge.target.index()
            ));
        }
        Transition::CondBranch {
            condition,
            then_edge,
            else_edge,
        } => {
            out.push_str(&format!(
                "                if _xbool(&{}) {{\n",
                expr(*condition)
            ));
            assignments(then_edge, out, "                    ");
            out.push_str(&format!(
                "                    _state = {};\n",
                then_edge.target.index()
            ));
            out.push_str("                } else {\n");
            assignments(else_edge, out, "                    ");
            out.push_str(&format!(
                "                    _state = {};\n",
                else_edge.target.index()
            ));
            out.push_str("                }\n");
        }
        Transition::Switch {
            value,
            cases,
            default,
        } => {
            let switch_var = format!("_sw{}", state.block.raw());
            out.push_str(&format!(
                "                {switch_var} = {};\n",
                expr(*value)
            ));
            for (position, (label, edge)) in cases.iter().enumerate() {
                let branch = if position == 0 { "if" } else { "} else if" };
                out.push_str(&format!(
                    "                {branch} _xint(&{switch_var}) == {label} {{\n"
                ));
                assignments(edge, out, "                    ");
                out.push_str(&format!(
                    "                    _state = {};\n",
                    edge.target.index()
                ));
            }
            if cases.is_empty() {
                out.push_str("                if true {\n");
            } else {
                out.push_str("                } else {\n");
            }
            assignments(default, out, "                    ");
            out.push_str(&format!(
                "                    _state = {};\n",
                default.target.index()
            ));
            out.push_str("                }\n");
        }
        Transition::Return { value } => match value {
            Some(value) => out.push_str(&format!("                return {};\n", expr(*value))),
            None => out.push_str("                return XValue::Unit;\n"),
        },
        Transition::Unreachable => {
            out.push_str("                panic!(\"unreachable\")\n");
        }
    }
}

fn operands(
    op: &Operation,
    expected: usize,
    expr: &dyn Fn(ValueId) -> String,
) -> Result<Vec<String>> {
    if op.operands.len() != expected {
        return Err(EmitError::OperandCount {
            op: "operation".to_string(),
            expected,
        });
    }
    Ok(op.operands.iter().map(|&value| expr(value)).collect())
}

fn emit_op(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    scope: &EmitScope,
    global_refs: &HashMap<ValueId, String>,
    out: &mut String,
) -> Result<()> {
    let dialect = context.resolve(op.name.dialect).unwrap_or("");
    let name = context.resolve(op.name.op).unwrap_or("");
    if dialect == "x.mir" && name == "drop" {
        return Ok(());
    }
    if dialect == "x.mir" && name == "dup" {
        // Perceus dup: Rust values copy by clone (expr already clones).
        if let (Some(result), Some(&source)) = (op.results.first(), op.operands.first()) {
            out.push_str(&format!(
                "                {} = {};\n",
                value_name(*result),
                expr(source)
            ));
        }
        return Ok(());
    }
    if dialect == "x.rc" && name == "alloc" {
        // Heap aggregates are `Rc<RefCell<StructObj>>` tagged with the
        // declared type name (and variant names for enums), fields
        // zero-initialized in decl order.
        let result = op
            .results
            .first()
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing result)".to_string()))?;
        let type_id = attr_type_id(context, op, "type")
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing type)".to_string()))?;
        let type_name = struct_type_name(context, type_id).ok_or_else(|| {
            EmitError::UnsupportedOp("x.rc.alloc (not a struct type)".to_string())
        })?;
        if !scope.decls.contains_key(&type_name) {
            return Err(EmitError::UnsupportedOp(format!(
                "x.rc.alloc (undeclared struct `{type_name}`)"
            )));
        }
        out.push_str(&format!(
            "                {} = {};\n",
            value_name(*result),
            struct_literal(context, &scope.decls, &type_name, 0)
        ));
        return Ok(());
    }
    // Global references materialize nothing: `expr` reads them through
    // to the module static directly.
    if dialect == DIALECT_CORE && name == "global" {
        return Ok(());
    }
    // Legalized `x.target.<arch>.<intrinsic>` ops reuse the intrinsic arms.
    let is_target = dialect == DIALECT_TARGET;
    let name = if is_target {
        name.rsplit('.').next().unwrap_or(name)
    } else {
        name
    };
    if !is_target && dialect != DIALECT_CORE {
        return Err(EmitError::UnsupportedOp(format!("{dialect}.{name}")));
    }
    let target = op
        .results
        .first()
        .map(|result| format!("{} = ", value_name(*result)))
        .unwrap_or_default();
    let statement: String = match name {
        "const" => {
            let literal = match attr_value(context, op, "value") {
                Some(AttrValue::Integer(number)) => format!("XValue::Int({number})"),
                Some(AttrValue::Bool(flag)) => format!("XValue::Bool({flag})"),
                Some(AttrValue::Float(number)) => {
                    format!("XValue::Float({})", float_literal(*number))
                }
                Some(AttrValue::String(text)) => {
                    format!("XValue::Str({}.to_string())", rust_string_literal(text))
                }
                Some(AttrValue::Unit) => "XValue::Unit".to_string(),
                _ => {
                    return Err(EmitError::UnsupportedOp(
                        "x.core.const (unsupported value)".to_string(),
                    ));
                }
            };
            format!("{target}{literal}")
        }
        "assign" => {
            let args = operands(op, 1, expr)?;
            format!("{target}{}", args[0])
        }
        "store" => {
            let args = operands(op, 2, expr)?;
            let Some(global) = op.operands.first().and_then(|value| global_refs.get(value)) else {
                return Err(EmitError::UnsupportedOp(
                    "x.core.store (non-global target)".to_string(),
                ));
            };
            format!("{global}.with(|__c| *__c.borrow_mut() = {})", args[1])
        }
        "set_field" => {
            let args = operands(op, 2, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.set_field (missing field)".to_string())
            })?;
            format!(
                "_xset_field(&{}, {}, {})",
                args[0],
                rust_string_literal(field),
                args[1]
            )
        }
        "field" => {
            let args = operands(op, 1, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.field (missing field)".to_string())
            })?;
            format!(
                "{target}_xfield(&{}, {})",
                args[0],
                rust_string_literal(field)
            )
        }
        "add" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xadd(&{}, &{})", args[0], args[1])
        }
        "sub" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xsub(&{}, &{})", args[0], args[1])
        }
        "mul" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xmul(&{}, &{})", args[0], args[1])
        }
        "div" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xdiv(&{}, &{})", args[0], args[1])
        }
        "rem" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xrem(&{}, &{})", args[0], args[1])
        }
        "bitand" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xbitand(&{}, &{})", args[0], args[1])
        }
        "bitor" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xbitor(&{}, &{})", args[0], args[1])
        }
        "xor" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xxor(&{}, &{})", args[0], args[1])
        }
        "shl" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xshl(&{}, &{})", args[0], args[1])
        }
        "shr" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xshr(&{}, &{})", args[0], args[1])
        }
        "and" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xand(&{}, &{})", args[0], args[1])
        }
        "or" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xor(&{}, &{})", args[0], args[1])
        }
        "cmp" => {
            let args = operands(op, 2, expr)?;
            let predicate = attr_symbol(context, op, "predicate").unwrap_or("eq");
            match predicate {
                "eq" | "ne" | "lt" | "le" | "gt" | "ge" => format!(
                    "{target}XValue::Bool(_xcmp({:?}, &{}, &{}))",
                    predicate, args[0], args[1]
                ),
                other => {
                    return Err(EmitError::UnsupportedOp(format!("x.core.cmp {other}")));
                }
            }
        }
        "neg" => {
            let args = operands(op, 1, expr)?;
            format!("{target}_xneg(&{})", args[0])
        }
        "not" => {
            let args = operands(op, 1, expr)?;
            format!("{target}_xnot(&{})", args[0])
        }
        "bitnot" => {
            let args = operands(op, 1, expr)?;
            format!("{target}_xbitnot(&{})", args[0])
        }
        "sqrt" | "floor" | "ceil" | "fabs" | "pow" | "abs" if is_target => {
            let count = if name == "pow" { 2 } else { 1 };
            let args = operands(op, count, expr)?;
            let call = match name {
                "fabs" => format!("XValue::Float(_xflt(&{}).abs())", args[0]),
                "sqrt" => format!("XValue::Float(_xflt(&{}).sqrt())", args[0]),
                "floor" => format!("XValue::Float(_xflt(&{}).floor())", args[0]),
                "ceil" => format!("XValue::Float(_xflt(&{}).ceil())", args[0]),
                "pow" => format!(
                    "XValue::Float(_xflt(&{}).powf(_xflt(&{})))",
                    args[0], args[1]
                ),
                _ => format!("_xabs(&{})", args[0]),
            };
            format!("{target}{call}")
        }
        "cast" | "trunc8" | "trunc16" | "trunc32" => {
            // `trunc*` is the selected form of cast (legalize::select_target_casts);
            // it keeps the `to` attribute, so this body applies as-is.
            if name != "cast" && !is_target {
                return Err(EmitError::UnsupportedOp(format!("x.core.{name}")));
            }
            let args = operands(op, 1, expr)?;
            let unsupported = |what: &str| EmitError::UnsupportedOp(format!("x.core.cast {what}"));
            match attr_value(context, op, "to") {
                Some(AttrValue::Type(type_id)) => match context.types.get(*type_id) {
                    Some(x_xir::Type::Int(8)) => {
                        format!("{target}XValue::Int(i64::from(_xint(&{}) as i8))", args[0])
                    }
                    Some(x_xir::Type::Int(16)) => {
                        format!("{target}XValue::Int(i64::from(_xint(&{}) as i16))", args[0])
                    }
                    Some(x_xir::Type::Int(32)) => {
                        format!("{target}XValue::Int(i64::from(_xint(&{}) as i32))", args[0])
                    }
                    Some(x_xir::Type::Int(_)) => {
                        format!("{target}XValue::Int(_xint(&{}))", args[0])
                    }
                    Some(x_xir::Type::Float(_)) => {
                        format!("{target}XValue::Float(_xflt(&{}))", args[0])
                    }
                    Some(x_xir::Type::Bool) => {
                        format!("{target}XValue::Bool(_xbool(&{}))", args[0])
                    }
                    Some(x_xir::Type::Opaque(sym)) if context.resolve(*sym) == Some("string") => {
                        format!("{target}XValue::Str(_xstr(&{}))", args[0])
                    }
                    _ => return Err(unsupported("(unsupported target type)")),
                },
                _ => return Err(unsupported("(missing target type)")),
            }
        }
        "call" => emit_call(context, op, expr, &target, scope)?,
        other => return Err(EmitError::UnsupportedOp(format!("x.core.{other}"))),
    };
    out.push_str(&format!("                {statement};\n"));
    Ok(())
}

fn emit_call(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    target: &str,
    scope: &EmitScope,
) -> Result<String> {
    let Some(callee) = attr_symbol(context, op, "callee") else {
        // 间接调用：首操作数是闭包对象（`__Closure…`），`_xcall` 按类型
        // 名分发到同名提升函数并传入捕获字段。
        let (callee_expr, rest) = op.operands.split_first().ok_or(EmitError::OperandCount {
            op: "x.core.call (indirect)".to_string(),
            expected: 1,
        })?;
        let rest: Vec<String> = rest.iter().map(|&v| expr(v)).collect();
        return Ok(format!(
            "{target}_xcall(&{}, vec![{}])",
            expr(*callee_expr),
            rest.join(", ")
        ));
    };
    let callee = callee.to_string();
    let args: Vec<String> = op.operands.iter().map(|&value| expr(value)).collect();
    let joined = args.join(", ");
    let arg_or = |index: usize, fallback: &str| -> String {
        args.get(index)
            .cloned()
            .unwrap_or_else(|| fallback.to_string())
    };
    let unit = "XValue::Unit";
    Ok(match callee.as_str() {
        "x_from_str" | "x_from_int" | "x_from_bool" | "x_from_float" | "x_from_double"
        | "x_from_ptr" | "x_from_ptr_owned" | "x_as_ptr" => format!("{target}{}", arg_or(0, unit)),
        "x_print" => format!("println!(\"{{}}\", {})", arg_or(0, unit)),
        "puts" => format!("println!(\"{{}}\", {})", arg_or(0, unit)),
        "x_str_concat" => format!(
            "{target}_xconcat(&{}, &{})",
            arg_or(0, unit),
            arg_or(1, unit)
        ),
        "strlen" => format!("{target}XValue::Int(_xstrlen(&{}))", arg_or(0, unit)),
        "sqrt" => format!("{target}XValue::Float(_xflt(&{}).sqrt())", arg_or(0, unit)),
        "floor" => format!("{target}XValue::Float(_xflt(&{}).floor())", arg_or(0, unit)),
        "ceil" => format!("{target}XValue::Float(_xflt(&{}).ceil())", arg_or(0, unit)),
        "fabs" => format!("{target}XValue::Float(_xflt(&{}).abs())", arg_or(0, unit)),
        "pow" => {
            let a = arg_or(0, unit);
            let b = arg_or(1, unit);
            format!("{target}XValue::Float(_xflt(&{a}).powf(_xflt(&{b})))")
        }
        "abs" => format!("{target}_xabs(&{})", arg_or(0, unit)),
        "x_substring" => {
            format!(
                "{target}_xsubstr(&{}, &{}, &{})",
                arg_or(0, unit),
                arg_or(1, unit),
                arg_or(2, unit)
            )
        }
        // Dynamic lists are shared `Rc<RefCell<Vec<…>>>` (identity
        // model); the `x_list_new_kind` element kind is a C-runtime
        // storage hint.
        "x_list_new" | "x_list_new_kind" => {
            format!("{target}XValue::List(Rc::new(RefCell::new(Vec::new())))")
        }
        "x_list_push" | "x_list_push_int" | "x_list_push_double" | "x_list_push_str" => {
            let list = arg_or(0, unit);
            let item = arg_or(1, unit);
            match callee.as_str() {
                "x_list_push_int" => format!("_xpush_int(&{list}, &{item})"),
                "x_list_push_double" => format!("_xpush_double(&{list}, &{item})"),
                "x_list_push_str" => format!("_xpush_str(&{list}, &{item})"),
                _ => format!("_xlist_push(&{list}, &{item})"),
            }
        }
        "x_list_len" => format!("{target}XValue::Int(_xlist_len(&{}))", arg_or(0, unit)),
        "x_list_get" => {
            format!(
                "{target}_xlist_get(&{}, &{})",
                arg_or(0, unit),
                arg_or(1, unit)
            )
        }
        "__index__" => {
            format!("{target}_xidx(&{}, &{})", arg_or(0, unit), arg_or(1, unit))
        }
        "x_map_new" => format!("{target}XValue::Map(Rc::new(RefCell::new(Vec::new())))"),
        "x_map_put" => {
            format!(
                "_xmap_put(&{}, &{}, &{})",
                arg_or(0, unit),
                arg_or(1, unit),
                arg_or(2, unit)
            )
        }
        "x_map_get" => {
            format!(
                "{target}_xmap_get(&{}, &{})",
                arg_or(0, unit),
                arg_or(1, unit)
            )
        }
        "x_map_len" => format!("{target}XValue::Int(_xmap_len(&{}))", arg_or(0, unit)),
        "x_as_int" => format!("{target}XValue::Int(_xint(&{}))", arg_or(0, unit)),
        "x_as_float" | "x_as_double" => {
            format!("{target}XValue::Float(_xflt(&{}))", arg_or(0, unit))
        }
        "x_as_bool" => format!("{target}XValue::Bool(_xbool(&{}))", arg_or(0, unit)),
        "x_as_str" | "x_to_str" => {
            format!("{target}XValue::Str(_xstr(&{}))", arg_or(0, unit))
        }
        "x_from_char" => format!("{target}_xchar(&{})", arg_or(0, unit)),
        _ if scope.defined.contains(callee.as_str()) => {
            format!("{target}{}({joined})", fn_name(&callee))
        }
        _ => {
            return Err(EmitError::UnsupportedCallee(callee));
        }
    })
}

/// Rust string literal for `text` (double-quoted; control characters
/// escaped as `\u{…}`, everything else — including non-ASCII — passed
/// through).
fn rust_string_literal(text: &str) -> String {
    let mut out = String::from("\"");
    for ch in text.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{{{:x}}}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn float_literal(number: f64) -> String {
    if number.is_nan() {
        "f64::NAN".to_string()
    } else if number.is_infinite() {
        if number > 0.0 {
            "f64::INFINITY".to_string()
        } else {
            "f64::NEG_INFINITY".to_string()
        }
    } else {
        format!("{number:?}")
    }
}

#[cfg(test)]
mod tests {
    use x_mir::{
        MirBinOp, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
        SsaTerminator, SsaValue, SsaValueKind,
    };
    use x_xir::lower_ssa_function;

    use super::*;

    fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
        SsaValue {
            ty: MirType::Int(64),
            block,
            kind,
        }
    }

    fn diamond_ssa() -> SsaFunction {
        SsaFunction {
            name: "pick".to_string(),
            parameters: vec![0, 1],
            parameter_types: vec![MirType::Int(64), MirType::Int(64)],
            return_type: MirType::Int(64),
            blocks: vec![
                SsaBlock {
                    id: 0,
                    predecessors: Vec::new(),
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::BinaryOp {
                        dest: 2,
                        op: MirBinOp::Eq,
                        left: SsaOperand::Value(0),
                        right: SsaOperand::Value(1),
                    }],
                    terminator: SsaTerminator::CondBranch {
                        cond: SsaOperand::Value(2),
                        then_block: 1,
                        else_block: 2,
                    },
                },
                SsaBlock {
                    id: 1,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 3,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(10)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 2,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 4,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(20)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 3,
                    predecessors: vec![1, 2],
                    phis: vec![SsaPhi {
                        dest: 5,
                        local: 0,
                        ty: MirType::Int(64),
                        incoming: vec![(1, 3), (2, 4)],
                    }],
                    instructions: Vec::new(),
                    terminator: SsaTerminator::Return {
                        value: Some(SsaOperand::Value(5)),
                    },
                },
            ],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                int_value(0, SsaValueKind::Parameter(1)),
                SsaValue {
                    ty: MirType::Bool,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
                int_value(1, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(3, SsaValueKind::Phi),
            ],
        }
    }

    fn run_with_rustc(source: &str, tag: &str) -> Option<std::process::Output> {
        std::process::Command::new("rustc")
            .arg("--version")
            .output()
            .ok()?;
        let stem = format!("x-xir-rust-test-{}-{tag}", std::process::id());
        let src_path = std::env::temp_dir().join(format!("{stem}.rs"));
        let exe_name = if cfg!(windows) {
            format!("{stem}.exe")
        } else {
            stem.clone()
        };
        let exe_path = std::env::temp_dir().join(exe_name);
        std::fs::write(&src_path, source).ok()?;
        let compiled = std::process::Command::new("rustc")
            .arg("--edition")
            .arg("2021")
            .arg(&src_path)
            .arg("-o")
            .arg(&exe_path)
            .output()
            .ok();
        let _ = std::fs::remove_file(&src_path);
        let compiled = compiled?;
        assert!(
            compiled.status.success(),
            "rustc failed: {}",
            String::from_utf8_lossy(&compiled.stderr)
        );
        let output = std::process::Command::new(&exe_path).output().ok();
        let _ = std::fs::remove_file(&exe_path);
        output
    }

    #[test]
    fn emitted_diamond_runs_under_rustc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let mut script = emit_module(&mut context, &module).expect("emits");
        // No `main` in this module, so the emitter adds an empty one;
        // swap its body for the probe calls.
        script = script.replace(
            "fn main() {}",
            "fn main() { println!(\"{}\", _xfn_pick(XValue::Int(3), XValue::Int(3))); println!(\"{}\", _xfn_pick(XValue::Int(3), XValue::Int(4))); }",
        );

        let Some(output) = run_with_rustc(&script, "diamond") else {
            eprintln!("rustc unavailable; emitted script checked textually only");
            assert!(script.contains("fn _xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "10\n20\n"
        );
    }

    fn narrow_ssa() -> SsaFunction {
        let mut dest_value = int_value(0, SsaValueKind::Instruction);
        dest_value.ty = MirType::Int(8);
        SsaFunction {
            name: "narrow".to_string(),
            parameters: vec![0],
            parameter_types: vec![MirType::Int(64)],
            return_type: MirType::Int(8),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Cast {
                    dest: 1,
                    value: SsaOperand::Value(0),
                    ty: MirType::Int(8),
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(1)),
                },
            }],
            values: vec![int_value(0, SsaValueKind::Parameter(0)), dest_value],
        }
    }

    #[test]
    fn selected_trunc_cast_runs_under_rustc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &narrow_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        x_xir::select_target_casts(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cast selection verifies");
        let mut script = emit_module(&mut context, &module).expect("emits");
        script = script.replace(
            "fn main() {}",
            "fn main() { println!(\"{}\", _xfn_narrow(XValue::Int(300))); }",
        );

        let Some(output) = run_with_rustc(&script, "trunc") else {
            eprintln!("rustc unavailable; emitted script checked textually only");
            assert!(script.contains("fn _xfn_narrow("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "44\n"
        );
    }

    #[test]
    fn selected_cmp_runs_under_rustc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        x_xir::select_target_cmps(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cmp selection verifies");
        let mut script = emit_module(&mut context, &module).expect("emits");
        // No `main` in this module, so the emitter adds an empty one;
        // swap its body for the probe calls.
        script = script.replace(
            "fn main() {}",
            "fn main() { println!(\"{}\", _xfn_pick(XValue::Int(3), XValue::Int(3))); println!(\"{}\", _xfn_pick(XValue::Int(3), XValue::Int(4))); }",
        );

        let Some(output) = run_with_rustc(&script, "cmp") else {
            eprintln!("rustc unavailable; emitted script checked textually only");
            assert!(script.contains("fn _xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "10\n20\n"
        );
    }

    #[test]
    fn backend_registry_legalizes_and_emits() {
        use x_codegen::BackendRegistry;

        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);

        let mut registry = BackendRegistry::new();
        registry.register("rust", RustXirBackend);
        let backend = registry.get_mut("rust").expect("registered backend");
        backend
            .legalize(
                &mut context,
                &mut module,
                &x_abi::TargetSpec::x86_64_linux(),
            )
            .expect("legalizes");
        let mut out: Vec<u8> = Vec::new();
        let output = backend.emit(&context, &module, &mut out).expect("emits");
        assert!(
            String::from_utf8_lossy(&out).contains("fn _xfn_pick"),
            "emitted text missing pick"
        );
        assert_eq!(output.primary.expect("primary artifact").name, "main.rs");
    }
}
