//! XIR → Python emitter (Tier2 backend; dispatch state-machine form).
//!
//! Emits the [`x_xir::structure_region`] dispatch form — valid for every
//! CFG, including irreducible ones — for the same subset the XIR
//! reference executor and the TypeScript emitter support: scalar ops,
//! direct/indirect (closure) calls, dynamic lists/maps, heap aggregates
//! (`x.rc.alloc`/`set_field`/`field` as tagged dicts), module globals,
//! and print conversions. Values are native Python objects (`int`,
//! `float`, `bool`, `str`, `list`, `dict`, `None` for unit), matching
//! the executor's identity model; print formatting mirrors
//! `ExecValue`'s `Display` via the `_xstr` prelude helper.
//!
//! The relooper-tree fast path is intentionally not used yet: Python has
//! no `switch`, and the dispatch form is always correct. Anything
//! outside the subset is a hard [`EmitError`], never a guess.

use std::collections::{HashMap, HashSet};
use std::fmt;

use x_xir::{
    structure_region, AttrValue, Block, Context, Edge, Module, Operation, StructuredFlow,
    Transition, Type, TypeId, ValueId, DIALECT_CORE, DIALECT_TARGET,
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

/// Runtime prelude: X formatting/conversion helpers mirroring the
/// reference executor (`ExecValue` Display, xrt unboxing semantics:
/// mismatched kinds read as the zero value).
const PRELUDE: &str = r#"import math
import sys

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

def _xfstr(v):
    if v != v:
        return "NaN"
    if v == float("inf"):
        return "inf"
    if v == float("-inf"):
        return "-inf"
    if v == int(v):
        return format(v, ".1f")
    r = repr(v)
    if "e" in r or "E" in r:
        from decimal import Decimal
        return format(Decimal(r), "f")
    return r

def _xstr(v):
    if v is None:
        return "()"
    if v is True:
        return "true"
    if v is False:
        return "false"
    if isinstance(v, float):
        return _xfstr(v)
    if isinstance(v, list):
        return "[" + ", ".join(_xstr(x) for x in v) + "]"
    if isinstance(v, dict):
        if "__xtype" in v:
            variants = v.get("__xvariants")
            if variants:
                ps = [_xstr(val) for k, val in v.items() if k not in ("__xtype", "__xvariants", "tag") and val is not None]
                nm = variants[_xint(v.get("tag"))]
                return v["__xtype"] + "." + nm + (("(" + ", ".join(ps) + ")") if ps else "")
            fs = [k + ": " + _xstr(val) for k, val in v.items() if k not in ("__xtype", "__xvariants")]
            return v["__xtype"] + "{" + ", ".join(fs) + "}"
        return "{" + ", ".join(_xstr(k) + ": " + _xstr(val) for k, val in v.items()) + "}"
    return str(v)

def _xint(v):
    if isinstance(v, bool):
        return 1 if v else 0
    if isinstance(v, int):
        return v
    if isinstance(v, float):
        return int(v) if v == v and abs(v) != float("inf") else 0
    if isinstance(v, str) and len(v) == 1:
        return ord(v)
    return 0

def _xflt(v):
    if isinstance(v, bool):
        return 1.0 if v else 0.0
    if isinstance(v, (int, float)):
        return float(v)
    return 0.0

def _xbool(v):
    if isinstance(v, bool):
        return v
    if isinstance(v, (int, float)):
        return v != 0
    return False

def _xeq(a, b):
    if isinstance(a, bool) or isinstance(b, bool):
        return type(a) is type(b) and a == b
    if a is None or b is None:
        return a is b
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(_xeq(x, y) for x, y in zip(a, b))
    if isinstance(a, dict) and isinstance(b, dict):
        return a is b
    return a == b

def _xdiv2(a, b):
    if isinstance(a, float) or isinstance(b, float):
        a = _xflt(a)
        b = _xflt(b)
        if b == 0.0:
            if a == 0.0 or a != a:
                return float("nan")
            return math.copysign(float("inf"), a) * math.copysign(1.0, b)
        return a / b
    a = _xint(a)
    b = _xint(b)
    q = abs(a) // abs(b)
    return q if (a < 0) == (b < 0) else -q

def _xrem2(a, b):
    if isinstance(a, float) or isinstance(b, float):
        a = _xflt(a)
        b = _xflt(b)
        if b == 0.0 or a != a or a in (float("inf"), float("-inf")):
            return float("nan")
        return math.fmod(a, b)
    a = _xint(a)
    b = _xint(b)
    return a - _xdiv2(a, b) * b

def _xshl(a, b):
    return _xint(a) << (_xint(b) & 63)

def _xshr(a, b):
    return _xint(a) >> (_xint(b) & 63)

def _xmap_get(m, k):
    try:
        return m.get(k, None)
    except TypeError:
        for kk, vv in m.items():
            if _xeq(kk, k):
                return vv
        return None

def _xmap_put(m, k, v):
    try:
        m[k] = v
    except TypeError:
        for kk in m:
            if _xeq(kk, k):
                m[kk] = v
                return
        raise

def _xidx(c, i):
    i = _xint(i)
    if isinstance(c, str):
        return c[i] if 0 <= i < len(c) else ""
    if isinstance(c, list):
        return c[i] if 0 <= i < len(c) else 0
    if isinstance(c, dict):
        return _xmap_get(c, i)
    return 0

def _xlist_len(v):
    if isinstance(v, (list, dict)):
        return len(v)
    return 0

def _xlist_get(v, i):
    i = _xint(i)
    if isinstance(v, list) and 0 <= i < len(v):
        return v[i]
    return 0

def _xpush_int(lst, v):
    lst.append(_xint(v))

def _xpush_double(lst, v):
    lst.append(_xflt(v))

def _xpush_str(lst, v):
    lst.append(v if isinstance(v, str) else "")

def _xsubstr(s, a, b):
    if not isinstance(s, str):
        s = ""
    def _num(v):
        if isinstance(v, bool) or not isinstance(v, (int, float)):
            raise TypeError("integer indices")
        return int(v)
    a = _num(a)
    b = _num(b)
    if a < 0 or b < 0 or a > b or a > len(s) or b > len(s):
        return ""
    return s[a:b]

def _xchar(v):
    n = _xint(v) & 4294967295
    if 0 <= n <= 1114111 and not 55296 <= n <= 57343:
        return chr(n)
    return chr(0)

def _xtrunc(v, w):
    mask = (1 << w) - 1
    r = _xint(v) & mask
    if r >= (1 << (w - 1)):
        r -= 1 << w
    return r

"#;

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

/// Emits a whole XIR module as executable Python source text.
///
/// Functions with bodies are emitted in definition order; extern ops are
/// skipped (their callees are either special-cased inline or rejected).
/// When a `main` function exists, an epilogue invokes it and propagates
/// an integer result to the process exit code.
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
    let mut out = String::from("# generated from XIR by x-codegen-python\n");
    out.push_str(PRELUDE);
    // Module-level mutable globals (`x.core.global` at module scope):
    // one Python variable per global, initialized from the literal
    // `init` attribute (or `None` when absent).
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
            Some(AttrValue::Integer(number)) => number.to_string(),
            Some(AttrValue::Bool(flag)) => python_bool(*flag).to_string(),
            Some(AttrValue::Float(number)) => float_literal(*number),
            Some(AttrValue::String(text)) => py_string_literal(text),
            Some(AttrValue::Unit) | None => "None".to_string(),
            Some(_) => {
                return Err(EmitError::UnsupportedOp(
                    "x.core.global (unsupported init)".to_string(),
                ));
            }
        };
        out.push_str(&format!("{} = {}\n", global_var(global), init));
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
    // 闭包分发助手：每个 `__Closure…` 声明对应一个同名提升函数，捕获
    // 字段（`__fn_id` 之后）依次传入。声明序不确定 → 按名排序保确定性。
    let mut closure_names: Vec<&String> = decls
        .keys()
        .filter(|name| name.starts_with("__Closure"))
        .collect();
    closure_names.sort();
    if !closure_names.is_empty() {
        let mut helper = String::from("def _xcall(c, a):\n    _t = c[\"__xtype\"]\n");
        let mut first = true;
        for name in closure_names {
            let decl = &decls[name.as_str()];
            let caps: Vec<String> = decl
                .field_names
                .iter()
                .skip(1)
                .map(|f| format!("c[{}]", py_string_literal(f)))
                .collect();
            let mut call_args = vec!["c".to_string()];
            call_args.extend(caps);
            helper.push_str(&format!(
                "    {} _t == {}:\n        return {}(*([{}] + list(a)))\n",
                if first { "if" } else { "elif" },
                py_string_literal(name),
                fn_name(name),
                call_args.join(", ")
            ));
            first = false;
        }
        helper.push_str("    raise RuntimeError(\"bad closure\")\n");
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
            Err(error) => {
                if has_main {
                    return Err(error);
                }
            }
        }
    }
    if has_main {
        out.push_str(
            "\nif __name__ == \"__main__\":\n    _exit = _xfn_main()\n    if isinstance(_exit, (int, float)) and not isinstance(_exit, bool):\n        sys.exit(int(_exit))\n",
        );
    }
    Ok(out)
}

/// [`x_codegen::Backend`] adapter for the Python XIR emitter, so the
/// driver registry can select it like any other backend. Legalization is
/// the shared `x_xir` target pass (this emitter needs no `x.target` ops);
/// emission clones the context because structuring allocates slot values.
#[derive(Clone, Copy, Debug, Default)]
pub struct PythonXirBackend;

impl x_codegen::Backend for PythonXirBackend {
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
            primary: Some(x_codegen::Artifact::source("main.py", &text)),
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
            feature: "linking (source backend; run the output under Python 3)".to_string(),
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

fn python_bool(flag: bool) -> &'static str {
    if flag {
        "True"
    } else {
        "False"
    }
}

/// Python dict keys are arbitrary strings, so field names pass through
/// unchanged (unlike the JS emitter's property folding).
fn field_key(field: &str) -> String {
    py_string_literal(field)
}

/// Python literal for a field type's zero value at `x.rc.alloc`.
fn zero_literal(context: &Context, ty: &Type) -> &'static str {
    match ty {
        Type::Int(_) => "0",
        Type::Float(_) => "0.0",
        Type::Bool => "False",
        Type::Opaque(symbol) if context.resolve(*symbol) == Some("string") => "\"\"",
        _ => "None",
    }
}

fn slot_name(slot: ValueId) -> String {
    format!("_s{}", slot.raw())
}

fn value_name(value: ValueId) -> String {
    format!("_v{}", value.raw())
}

/// Python variable for a module global referenced by name.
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

/// Python identifier for a user function: `_xfn_` prefix keeps names
/// clear of Python keywords (`assert`, `global`, …) and prelude helpers.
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
    // `x.core.global` results read through to the module variable, so
    // every use (load, call operand, store target) sees the live value.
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
            return global.clone();
        }
        arg_slots
            .get(&value)
            .cloned()
            .unwrap_or_else(|| value_name(value))
    };

    let params: Vec<String> = (0..flow.params.len())
        .map(|index| format!("_a{index}"))
        .collect();

    let mut out = String::new();
    out.push_str(&format!("def {}({}):\n", fn_name(name), params.join(", ")));
    // Referenced module globals must be declared `global` or Python would
    // treat assignments to them as locals (UnboundLocalError on reads).
    let mut global_names: Vec<&String> = global_refs.values().collect();
    global_names.sort();
    global_names.dedup();
    if !global_names.is_empty() {
        let names: Vec<String> = global_names.iter().map(|name| name.to_string()).collect();
        out.push_str(&format!("    global {}\n", names.join(", ")));
    }

    // Initialize every slot and SSA result (`None` = unit/undefined) so
    // cross-block uses stay defined regardless of path.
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
    declared.sort();
    declared.dedup();
    for var in &declared {
        out.push_str(&format!("    {var} = None\n"));
    }
    for (index, slot) in flow.params.iter().enumerate() {
        out.push_str(&format!("    {} = {}\n", slot_name(*slot), params[index]));
    }

    out.push_str("    _state = 0\n    while True:\n");
    for (index, state) in flow.states.iter().enumerate() {
        let branch = if index == 0 { "if" } else { "elif" };
        out.push_str(&format!("        {branch} _state == {index}:\n"));
        for op in &blocks[index].ops {
            emit_op(context, op, &expr, scope, &mut out)?;
        }
        emit_transition(context, state, &flow, &expr, &mut out);
    }
    out.push_str("        else:\n            raise RuntimeError(\"bad state\")\n");
    Ok(out)
}

fn emit_transition(
    context: &Context,
    state: &x_xir::StructuredState,
    flow: &StructuredFlow,
    expr: &dyn Fn(ValueId) -> String,
    out: &mut String,
) {
    let assignments = |edge: &Edge, out: &mut String, indent: &str| {
        // Evaluate RHS into temps first (parallel phi semantics).
        let mut temps = Vec::with_capacity(edge.assignments.len());
        for (index, assignment) in edge.assignments.iter().enumerate() {
            let temp = format!("_t{}_{}", state.block.raw(), index);
            out.push_str(&format!("{indent}{temp} = {}\n", expr(assignment.value)));
            temps.push((assignment.slot, temp));
        }
        for (slot, temp) in temps {
            out.push_str(&format!("{indent}{} = {temp}\n", slot_name(slot)));
        }
    };
    match &state.transition {
        Transition::Goto(edge) => {
            assignments(edge, out, "            ");
            out.push_str(&format!("            _state = {}\n", edge.target.index()));
        }
        Transition::CondBranch {
            condition,
            then_edge,
            else_edge,
        } => {
            out.push_str(&format!("            if {}:\n", expr(*condition)));
            assignments(then_edge, out, "                ");
            out.push_str(&format!(
                "                _state = {}\n",
                then_edge.target.index()
            ));
            out.push_str("            else:\n");
            assignments(else_edge, out, "                ");
            out.push_str(&format!(
                "                _state = {}\n",
                else_edge.target.index()
            ));
        }
        Transition::Switch {
            value,
            cases,
            default,
        } => {
            let switch_var = format!("_sw{}", state.block.raw());
            out.push_str(&format!("            {} = {}\n", switch_var, expr(*value)));
            for (position, (label, edge)) in cases.iter().enumerate() {
                let branch = if position == 0 { "if" } else { "elif" };
                out.push_str(&format!("            {branch} {switch_var} == {label}:\n"));
                assignments(edge, out, "                ");
                out.push_str(&format!(
                    "                _state = {}\n",
                    edge.target.index()
                ));
            }
            if cases.is_empty() {
                out.push_str("            if True:\n");
            } else {
                out.push_str("            else:\n");
            }
            assignments(default, out, "                ");
            out.push_str(&format!(
                "                _state = {}\n",
                default.target.index()
            ));
        }
        Transition::Return { value } => match value {
            Some(value) => out.push_str(&format!("            return {}\n", expr(*value))),
            None => out.push_str("            return None\n"),
        },
        Transition::Unreachable => {
            out.push_str("            raise RuntimeError(\"unreachable\")\n");
        }
    }
    let _ = flow;
    let _ = context;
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
    out: &mut String,
) -> Result<()> {
    let dialect = context.resolve(op.name.dialect).unwrap_or("");
    let name = context.resolve(op.name.op).unwrap_or("");
    if dialect == "x.mir" && name == "drop" {
        return Ok(());
    }
    if dialect == "x.mir" && name == "dup" {
        // Perceus dup: Python values copy by reference/value natively.
        if let (Some(result), Some(&source)) = (op.results.first(), op.operands.first()) {
            out.push_str(&format!(
                "            {} = {}\n",
                value_name(*result),
                expr(source)
            ));
        }
        return Ok(());
    }
    if dialect == "x.rc" && name == "alloc" {
        // Heap aggregates are plain dicts tagged for `_xstr`:
        // `{"__xtype": ..., "__xvariants"?: [...], <field>: <zero>, ...}`
        // in decl order.
        let result = op
            .results
            .first()
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing result)".to_string()))?;
        let type_id = attr_type_id(context, op, "type")
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing type)".to_string()))?;
        let type_name = struct_type_name(context, type_id).ok_or_else(|| {
            EmitError::UnsupportedOp("x.rc.alloc (not a struct type)".to_string())
        })?;
        let decl = scope.decls.get(&type_name).ok_or_else(|| {
            EmitError::UnsupportedOp(format!("x.rc.alloc (undeclared struct `{type_name}`)"))
        })?;
        let mut props = format!("\"__xtype\": {}", py_string_literal(&type_name));
        if !decl.variants.is_empty() {
            let variants: Vec<String> =
                decl.variants.iter().map(|v| py_string_literal(v)).collect();
            props.push_str(&format!(", \"__xvariants\": [{}]", variants.join(", ")));
        }
        for (field_name, field_type) in decl.field_names.iter().zip(decl.field_types.iter()) {
            props.push_str(&format!(
                ", {}: {}",
                field_key(field_name),
                zero_literal(context, field_type)
            ));
        }
        out.push_str(&format!(
            "            {} = {{{props}}}\n",
            value_name(*result)
        ));
        return Ok(());
    }
    // Global references materialize nothing: `expr` reads them through
    // to the module variable directly.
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
                Some(AttrValue::Integer(number)) => number.to_string(),
                Some(AttrValue::Bool(flag)) => python_bool(*flag).to_string(),
                Some(AttrValue::Float(number)) => float_literal(*number),
                Some(AttrValue::String(text)) => py_string_literal(text),
                Some(AttrValue::Unit) => "None".to_string(),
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
            if !args[0].starts_with("_g_") {
                return Err(EmitError::UnsupportedOp(
                    "x.core.store (non-global target)".to_string(),
                ));
            }
            format!("{} = {}", args[0], args[1])
        }
        "set_field" => {
            let args = operands(op, 2, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.set_field (missing field)".to_string())
            })?;
            format!("{}[{}] = {}", args[0], field_key(field), args[1])
        }
        "field" => {
            let args = operands(op, 1, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.field (missing field)".to_string())
            })?;
            format!("{target}{}[{}]", args[0], field_key(field))
        }
        "add" | "sub" | "mul" => {
            let args = operands(op, 2, expr)?;
            let operator = match name {
                "add" => "+",
                "sub" => "-",
                _ => "*",
            };
            format!("{target}({} {operator} {})", args[0], args[1])
        }
        "bitand" | "bitor" | "xor" => {
            let args = operands(op, 2, expr)?;
            let operator = match name {
                "bitand" => "&",
                "bitor" => "|",
                _ => "^",
            };
            format!("{target}(_xint({}) {operator} _xint({}))", args[0], args[1])
        }
        "shl" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xshl({}, {})", args[0], args[1])
        }
        "shr" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xshr({}, {})", args[0], args[1])
        }
        // Runtime-typed division: Python ints/floats self-describe, so one
        // helper handles truncating int division and IEEE float division
        // (int div/mod by zero raises, matching trap-exit semantics).
        "div" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xdiv2({}, {})", args[0], args[1])
        }
        "rem" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xrem2({}, {})", args[0], args[1])
        }
        "and" => {
            let args = operands(op, 2, expr)?;
            format!("{target}({} and {})", args[0], args[1])
        }
        "or" => {
            let args = operands(op, 2, expr)?;
            format!("{target}({} or {})", args[0], args[1])
        }
        "cmp" => {
            let args = operands(op, 2, expr)?;
            let predicate = attr_symbol(context, op, "predicate").unwrap_or("eq");
            match predicate {
                "eq" => format!("{target}_xeq({}, {})", args[0], args[1]),
                "ne" => format!("{target}(not _xeq({}, {}))", args[0], args[1]),
                "lt" => format!("{target}({} < {})", args[0], args[1]),
                "le" => format!("{target}({} <= {})", args[0], args[1]),
                "gt" => format!("{target}({} > {})", args[0], args[1]),
                "ge" => format!("{target}({} >= {})", args[0], args[1]),
                other => {
                    return Err(EmitError::UnsupportedOp(format!("x.core.cmp {other}")));
                }
            }
        }
        "neg" => {
            let args = operands(op, 1, expr)?;
            format!("{target}(-{})", args[0])
        }
        "not" => {
            let args = operands(op, 1, expr)?;
            format!("{target}(not {})", args[0])
        }
        "bitnot" => {
            let args = operands(op, 1, expr)?;
            format!("{target}(~_xint({}))", args[0])
        }
        "sqrt" | "floor" | "ceil" | "fabs" | "pow" | "abs" if is_target => {
            let count = if name == "pow" { 2 } else { 1 };
            let args = operands(op, count, expr)?;
            let call = match name {
                "fabs" => format!("abs(_xflt({}))", args[0]),
                "sqrt" => format!("math.sqrt(_xflt({}))", args[0]),
                "floor" => format!("float(math.floor(_xflt({})))", args[0]),
                "ceil" => format!("float(math.ceil(_xflt({})))", args[0]),
                "pow" => format!("math.pow(_xflt({}), _xflt({}))", args[0], args[1]),
                _ => format!("abs({})", args[0]),
            };
            format!("{target}{call}")
        }
        "trunc8" | "trunc16" | "trunc32" if is_target => {
            // Selected narrowing cast (legalize::select_target_casts):
            // width is encoded in the op name; same wrapping as x.core.cast.
            let args = operands(op, 1, expr)?;
            let bits = &name["trunc".len()..];
            format!("{target}_xtrunc({}, {bits})", args[0])
        }
        "cast" => {
            let args = operands(op, 1, expr)?;
            let unsupported = |what: &str| EmitError::UnsupportedOp(format!("x.core.cast {what}"));
            match attr_value(context, op, "to") {
                Some(AttrValue::Type(type_id)) => match context.types.get(*type_id) {
                    Some(x_xir::Type::Int(8)) => format!("{target}_xtrunc({}, 8)", args[0]),
                    Some(x_xir::Type::Int(16)) => format!("{target}_xtrunc({}, 16)", args[0]),
                    Some(x_xir::Type::Int(32)) => format!("{target}_xtrunc({}, 32)", args[0]),
                    Some(x_xir::Type::Int(_)) => format!("{target}_xint({})", args[0]),
                    Some(x_xir::Type::Float(_)) => format!("{target}_xflt({})", args[0]),
                    Some(x_xir::Type::Bool) => format!("{target}_xbool({})", args[0]),
                    Some(x_xir::Type::Opaque(sym)) if context.resolve(*sym) == Some("string") => {
                        format!("{target}_xstr({})", args[0])
                    }
                    _ => return Err(unsupported("(unsupported target type)")),
                },
                _ => return Err(unsupported("(missing target type)")),
            }
        }
        "call" => emit_call(context, op, expr, &target, scope)?,
        other => return Err(EmitError::UnsupportedOp(format!("x.core.{other}"))),
    };
    out.push_str(&format!("            {statement}\n"));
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
        // 间接调用：首操作数是闭包对象（`__xtype` 以 `__Closure` 开头），
        // `_xcall` 按类型分发到同名提升函数并传入捕获字段。
        let (callee_expr, rest) = op.operands.split_first().ok_or(EmitError::OperandCount {
            op: "x.core.call (indirect)".to_string(),
            expected: 1,
        })?;
        let rest: Vec<String> = rest.iter().map(|&v| expr(v)).collect();
        return Ok(format!(
            "{target}_xcall({}, [{}])",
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
    Ok(match callee.as_str() {
        "x_from_str" | "x_from_int" | "x_from_bool" | "x_from_float" | "x_from_double"
        | "x_from_ptr" | "x_from_ptr_owned" | "x_as_ptr" => {
            format!("{target}{}", arg_or(0, "None"))
        }
        "x_print" => format!("print(_xstr({}))", arg_or(0, "None")),
        "puts" => format!("print(_xstr({}))", arg_or(0, "None")),
        "x_str_concat" => format!(
            "{target}(_xstr({}) + _xstr({}))",
            arg_or(0, "\"\""),
            arg_or(1, "\"\"")
        ),
        "strlen" => format!("{target}len(_xstr({}))", arg_or(0, "\"\"")),
        "sqrt" => format!("{target}math.sqrt(_xflt({joined}))"),
        "floor" => format!("{target}float(math.floor(_xflt({joined})))"),
        "ceil" => format!("{target}float(math.ceil(_xflt({joined})))"),
        "fabs" => format!("{target}abs(_xflt({joined}))"),
        "pow" => {
            let a = arg_or(0, "0");
            let b = arg_or(1, "0");
            format!("{target}math.pow(_xflt({a}), _xflt({b}))")
        }
        "abs" => format!("{target}abs({joined})"),
        "x_substring" => {
            format!(
                "{target}_xsubstr({}, {}, {})",
                arg_or(0, "\"\""),
                arg_or(1, "0"),
                arg_or(2, "0")
            )
        }
        // Dynamic lists are plain Python lists (identity model); the
        // `x_list_new_kind` element kind is a C-runtime storage hint.
        "x_list_new" | "x_list_new_kind" => format!("{target}[]"),
        "x_list_push" | "x_list_push_int" | "x_list_push_double" | "x_list_push_str" => {
            let list = arg_or(0, "None");
            let item = arg_or(1, "None");
            match callee.as_str() {
                "x_list_push_int" => format!("_xpush_int({list}, {item})"),
                "x_list_push_double" => format!("_xpush_double({list}, {item})"),
                "x_list_push_str" => format!("_xpush_str({list}, {item})"),
                _ => format!("{list}.append({item})"),
            }
        }
        "x_list_len" => format!("{target}_xlist_len({})", arg_or(0, "None")),
        "x_list_get" => {
            format!(
                "{target}_xlist_get({}, {})",
                arg_or(0, "None"),
                arg_or(1, "0")
            )
        }
        "__index__" => {
            format!("{target}_xidx({}, {})", arg_or(0, "None"), arg_or(1, "0"))
        }
        "x_map_new" => format!("{target}{{}}"),
        "x_map_put" => {
            format!(
                "_xmap_put({}, {}, {})",
                arg_or(0, "None"),
                arg_or(1, "None"),
                arg_or(2, "None")
            )
        }
        "x_map_get" => {
            format!(
                "{target}_xmap_get({}, {})",
                arg_or(0, "None"),
                arg_or(1, "None")
            )
        }
        "x_map_len" => format!("{target}_xlist_len({})", arg_or(0, "None")),
        "x_as_int" => format!("{target}_xint({})", arg_or(0, "None")),
        "x_as_float" | "x_as_double" => format!("{target}_xflt({})", arg_or(0, "None")),
        "x_as_bool" => format!("{target}_xbool({})", arg_or(0, "None")),
        "x_as_str" | "x_to_str" => format!("{target}_xstr({})", arg_or(0, "None")),
        "x_from_char" => format!("{target}_xchar({})", arg_or(0, "0")),
        _ if scope.defined.contains(callee.as_str()) => {
            format!("{target}{}({joined})", fn_name(&callee))
        }
        _ => {
            return Err(EmitError::UnsupportedCallee(callee));
        }
    })
}

/// Python string literal for `text` (double-quoted; control characters
/// escaped, everything else — including non-ASCII — passed through).
fn py_string_literal(text: &str) -> String {
    let mut out = String::from("\"");
    for ch in text.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\x{:02x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn float_literal(number: f64) -> String {
    if number.is_nan() {
        "float(\"nan\")".to_string()
    } else if number.is_infinite() {
        if number > 0.0 {
            "float(\"inf\")".to_string()
        } else {
            "-float(\"inf\")".to_string()
        }
    } else if number.fract() == 0.0 {
        format!("{number:.1}")
    } else {
        format!("{number}")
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

    fn run_with_python(script: &str, tag: &str) -> Option<std::process::Output> {
        let mut chosen: Option<String> = None;
        for candidate in ["python", "python3"] {
            if let Ok(output) = std::process::Command::new(candidate)
                .arg("--version")
                .output()
            {
                if output.status.success() {
                    chosen = Some(candidate.to_string());
                    break;
                }
            }
        }
        let candidate = chosen?;
        let path =
            std::env::temp_dir().join(format!("x-xir-python-test-{}-{tag}.py", std::process::id()));
        std::fs::write(&path, script).ok()?;
        let output = std::process::Command::new(candidate)
            .arg(&path)
            .output()
            .ok();
        let _ = std::fs::remove_file(&path);
        output
    }

    #[test]
    fn emitted_diamond_runs_under_python() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let mut script = emit_module(&mut context, &module).expect("emits");
        script.push_str("print(_xfn_pick(3, 3))\nprint(_xfn_pick(3, 4))\n");

        let Some(output) = run_with_python(&script, "diamond") else {
            eprintln!("python unavailable; emitted script checked textually only");
            assert!(script.contains("def _xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "python failed: {}",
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
    fn selected_trunc_cast_runs_under_python() {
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
        script.push_str("print(_xfn_narrow(300))\n");

        let Some(output) = run_with_python(&script, "trunc") else {
            eprintln!("python unavailable; emitted script checked textually only");
            assert!(script.contains("_xtrunc("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "python failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "44\n"
        );
    }

    #[test]
    fn selected_cmp_runs_under_python() {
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
        script.push_str("print(_xfn_pick(3, 3))\nprint(_xfn_pick(3, 4))\n");

        let Some(output) = run_with_python(&script, "cmp") else {
            eprintln!("python unavailable; emitted script checked textually only");
            assert!(script.contains("def _xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "python failed: {}",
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
        registry.register("python", PythonXirBackend);
        let backend = registry.get_mut("python").expect("registered backend");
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
            String::from_utf8_lossy(&out).contains("def _xfn_pick"),
            "emitted text missing pick"
        );
        assert_eq!(output.primary.expect("primary artifact").name, "main.py");
    }
}
