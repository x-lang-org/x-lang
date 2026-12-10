//! XIR → TypeScript emitter (first emitting backend consuming XIR).
//!
//! Emits the dispatch state-machine form from
//! [`x_xir::structure_region`] — valid for every CFG, including irreducible
//! ones — for the scalar subset the XIR reference executor supports:
//! integer/boolean/float/string ops, direct calls, and print conversions.
//! Values are JS numbers/booleans/strings; `i64` semantics are therefore
//! exact only within the safe-integer range (documented subset limit).
//!
//! Anything outside the subset is a hard [`EmitError`], never a guess.

use std::collections::{HashMap, HashSet};
use std::fmt;

use x_xir::{
    reloop_region, structure_region, AttrValue, Block, BlockId, Context, Edge, Module, Operation,
    Reloop, StructuredFlow, Transition, Type, TypeId, ValueId, DIALECT_CORE, DIALECT_TARGET,
};

use crate::escape_js_string;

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

/// A parsed `x.core.struct` declaration: field names/types in layout
/// order plus enum variant names (tag order, empty for class/record).
struct StructDecl {
    field_names: Vec<String>,
    field_types: Vec<Type>,
    variants: Vec<String>,
}

/// Module-level emission scope threaded through the emitters: defined
/// function names (call checking) plus aggregate declarations
/// (`x.rc.alloc` object construction).
struct EmitScope {
    defined: HashSet<String>,
    decls: HashMap<String, StructDecl>,
}

/// Emits a whole XIR module as executable TypeScript/JavaScript text.
///
/// Functions with bodies are emitted in definition order; extern ops are
/// skipped (their callees are either special-cased inline or rejected).
/// When a `main` function exists, an epilogue invokes it and propagates an
/// integer result to `process.exitCode` under Node.
///
/// # Errors
///
/// Returns [`EmitError`] for unstructurable regions and operations outside
/// the emitter subset.
pub fn emit_module(context: &mut Context, module: &Module) -> Result<String> {
    // Names with bodies: calls to anything else (externs) must be either
    // special-cased below or rejected here — never emitted as JS calls to
    // functions that do not exist.
    let defined: HashSet<String> = module
        .ops
        .iter()
        .filter(|op| !op.regions.is_empty())
        .filter_map(|op| attr_symbol(context, op, "sym").map(str::to_string))
        .collect();
    let mut out = String::from(
        "// generated from XIR by x-codegen-typescript\n\
         function $xfmt(v) { return (typeof v === \"number\" && Number.isFinite(v) && Number.isInteger(v)) ? v.toFixed(1) : String(v); }\n\
         function $xfmtv(v) { if (Array.isArray(v)) return \"[\" + v.map($xfmtv).join(\", \") + \"]\"; if (v instanceof Map) return \"{\" + [...v.entries()].map(function (e) { return $xfmtv(e[0]) + \": \" + $xfmtv(e[1]); }).join(\", \") + \"}\"; if (v !== null && typeof v === \"object\" && v.__xtype !== undefined) { if (v.__xvariants) { var ps = []; for (var k in v) { if (k !== \"__xtype\" && k !== \"__xvariants\" && k !== \"tag\" && v[k] !== undefined) ps.push($xfmtv(v[k])); } var nm = v.__xvariants[$xint(v.tag)]; return ps.length ? v.__xtype + \".\" + nm + \"(\" + ps.join(\", \") + \")\" : v.__xtype + \".\" + nm; } var fs = []; for (var k2 in v) { if (k2 !== \"__xtype\" && k2 !== \"__xvariants\") fs.push(k2 + \": \" + $xfmtv(v[k2])); } return v.__xtype + \"{\" + fs.join(\", \") + \"}\"; } return v; }\n\
         function $xidx(c, i) { if (typeof c === \"string\") { const ch = [...c][i]; return ch === undefined ? \"\" : ch; } if (Array.isArray(c)) return (i >= 0 && i < c.length) ? c[i] : 0; if (c instanceof Map) return c.get(i); return 0; }\n\
         function $xint(v) { return typeof v === \"number\" ? Math.trunc(v) : typeof v === \"boolean\" ? (v ? 1 : 0) : (typeof v === \"string\" && [...v].length === 1 ? v.codePointAt(0) : 0); }\n\
         function $xflt(v) { return typeof v === \"number\" ? v : typeof v === \"boolean\" ? (v ? 1 : 0) : 0; }\n\
         function $xbool(v) { return typeof v === \"boolean\" ? v : typeof v === \"number\" ? v !== 0 : false; }\n",
    );
    // Module-level mutable globals (`x.core.global` at module scope):
    // one JS variable per global, initialized from the literal `init`
    // attribute (or `undefined` when absent).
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
            Some(AttrValue::Bool(flag)) => flag.to_string(),
            Some(AttrValue::Float(number)) => float_literal(*number),
            Some(AttrValue::String(text)) => format!("\"{}\"", escape_js_string(text)),
            Some(AttrValue::Unit) | None => "undefined".to_string(),
            Some(_) => {
                return Err(EmitError::UnsupportedOp(
                    "x.core.global (unsupported init)".to_string(),
                ));
            }
        };
        out.push_str(&format!("let {} = {};\n", global_var(global), init));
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
        let mut helper = String::from("function $xcall(c, a) { switch (c.__xtype) {");
        for name in closure_names {
            let decl = &decls[name.as_str()];
            let caps: Vec<String> = decl
                .field_names
                .iter()
                .skip(1)
                .map(|f| format!("c.{}", field_prop(f)))
                .collect();
            let mut call_args = vec!["c".to_string()];
            call_args.extend(caps);
            helper.push_str(&format!(
                " case \"{}\": return {}({}, ...a);",
                escape_js_string(name),
                name,
                call_args.join(", ")
            ));
        }
        helper.push_str(" default: throw new Error(\"bad closure\"); } }\n");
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
            "const __exit = main();\nif (typeof __exit === \"number\") { process.exitCode = __exit | 0; }\n",
        );
    }
    Ok(out)
}

/// [`x_codegen::Backend`] adapter for the TypeScript XIR emitter, so the
/// driver registry can select it like any other backend. Legalization is
/// the shared `x_xir` target pass (this emitter needs no `x.target` ops);
/// emission clones the context because structuring allocates slot values.
#[derive(Clone, Copy, Debug, Default)]
pub struct TsXirBackend;

impl x_codegen::Backend for TsXirBackend {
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
            primary: Some(x_codegen::Artifact::source("main.ts", &text)),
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
            feature: "linking (source backend; run the output under Node)".to_string(),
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

/// JS property name for an aggregate field (source identifiers pass
/// through unchanged; anything else is folded to `_`).
fn field_prop(field: &str) -> String {
    field
        .chars()
        .map(|ch| {
            if ch.is_ascii_alphanumeric() || ch == '_' || ch == '$' {
                ch
            } else {
                '_'
            }
        })
        .collect()
}

/// JS literal for a field type's zero value at `x.rc.alloc`.
fn zero_literal(context: &Context, ty: &Type) -> &'static str {
    match ty {
        Type::Int(_) | Type::Float(_) => "0",
        Type::Bool => "false",
        Type::Opaque(symbol) if context.resolve(*symbol) == Some("string") => "\"\"",
        _ => "undefined",
    }
}

fn slot_name(slot: ValueId) -> String {
    format!("$s{}", slot.raw())
}

fn value_name(value: ValueId) -> String {
    format!("$v{}", value.raw())
}

/// JS variable for a module global referenced by name.
fn global_var(name: &str) -> String {
    let mut out = String::from("$g_");
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' || ch == '$' {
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
    // its `$v<id>` variable.
    let mut arg_slots: HashMap<ValueId, String> = HashMap::new();
    let mut slot_arg: HashMap<ValueId, ValueId> = HashMap::new();
    for (block, state) in blocks.iter().zip(flow.states.iter()) {
        for (&arg, slot) in block.args.iter().zip(state.args.iter()) {
            arg_slots.insert(arg, slot_name(*slot));
            slot_arg.insert(*slot, arg);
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
    let float_values = compute_float_values(context, blocks, flow, &slot_arg);

    let params: Vec<String> = (0..flow.params.len())
        .map(|index| format!("$a{index}"))
        .collect();

    let mut out = String::new();
    out.push_str(&format!("function {name}({}) {{\n", params.join(", ")));

    // Hoist every slot and SSA result so cross-block uses stay in scope.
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
    if !declared.is_empty() {
        out.push_str(&format!("  let {};\n", declared.join(", ")));
    }
    for (index, slot) in flow.params.iter().enumerate() {
        out.push_str(&format!("  {} = {};\n", slot_name(*slot), params[index]));
    }
    // Preferred form: the direct relooper tree (`if`/`while`/`switch`)
    // when the CFG shape allows it; the dispatch state machine remains
    // the fallback for shapes the tree cannot prove (never approximated).
    let tree = reloop_region(flow)
        .map(|tree| emit_tree_program(context, blocks, &tree, &expr, &float_values, scope))
        .transpose()?
        .flatten();
    if let Some(body) = tree {
        out.push_str(&body);
        out.push_str("}\n");
        return Ok(out);
    }

    out.push_str("  let state = 0;\n  while (true) {\n    switch (state) {\n");

    for (index, state) in flow.states.iter().enumerate() {
        out.push_str(&format!("      case {index}: {{\n"));
        for op in &blocks[index].ops {
            emit_op(context, op, &expr, &float_values, scope, &mut out)?;
        }
        emit_transition(context, state, &flow, &expr, &mut out)?;
        out.push_str("      }\n");
    }

    out.push_str("    }\n  }\n}\n");
    Ok(out)
}

fn emit_transition(
    context: &Context,
    state: &x_xir::StructuredState,
    flow: &StructuredFlow,
    expr: &dyn Fn(ValueId) -> String,
    out: &mut String,
) -> Result<()> {
    let assignments = |edge: &Edge, out: &mut String| {
        // Evaluate RHS into temps first (parallel phi semantics).
        let mut temps = Vec::with_capacity(edge.assignments.len());
        for (index, assignment) in edge.assignments.iter().enumerate() {
            let temp = format!("$t{}_{}", state.block.raw(), index);
            out.push_str(&format!("        {temp} = {};\n", expr(assignment.value)));
            temps.push((assignment.slot, temp));
        }
        for (slot, temp) in temps {
            out.push_str(&format!("        {} = {temp};\n", slot_name(slot)));
        }
    };
    match &state.transition {
        Transition::Goto(edge) => {
            assignments(edge, out);
            out.push_str(&format!(
                "        state = {};\n        break;\n",
                edge.target.index()
            ));
        }
        Transition::CondBranch {
            condition,
            then_edge,
            else_edge,
        } => {
            out.push_str(&format!("        if ({}) {{\n", expr(*condition)));
            assignments(then_edge, out);
            out.push_str(&format!(
                "          state = {};\n",
                then_edge.target.index()
            ));
            out.push_str("        } else {\n");
            assignments(else_edge, out);
            out.push_str(&format!(
                "          state = {};\n",
                else_edge.target.index()
            ));
            out.push_str("        }\n        break;\n");
        }
        Transition::Switch {
            value,
            cases,
            default,
        } => {
            out.push_str(&format!("        switch ({}) {{\n", expr(*value)));
            for (label, edge) in cases {
                out.push_str(&format!("          case {label}:\n"));
                assignments(edge, out);
                out.push_str(&format!(
                    "            state = {};\n            break;\n",
                    edge.target.index()
                ));
            }
            out.push_str("          default:\n");
            assignments(default, out);
            out.push_str(&format!(
                "            state = {};\n            break;\n",
                default.target.index()
            ));
            out.push_str("        }\n        break;\n");
        }
        Transition::Return { value } => match value {
            Some(value) => out.push_str(&format!("        return {};\n", expr(*value))),
            None => out.push_str("        return undefined;\n"),
        },
        Transition::Unreachable => {
            out.push_str("        throw new Error(\"unreachable\");\n");
        }
    }
    let _ = flow;
    let _ = context;
    Ok(())
}

/// Direct structured-tree emission over [`Reloop`] nodes. Returns `None`
/// for any shape the emitter cannot prove equivalent to the dispatch form
/// (the caller then falls back to dispatch); operation-level errors
/// propagate exactly as they would on the dispatch path.
struct TreeCtx {
    temp_seq: usize,
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum EdgeControl {
    /// Continue with the next statement.
    Fallthrough,
    /// Re-run the loop header operations, then `continue` the labelled loop.
    ContinueHeader { depth: usize },
    /// `break` out of the labelled loop.
    BreakLoop { depth: usize },
}

struct LoopInfo {
    header: BlockId,
    exit: BlockId,
    label: String,
}

fn emit_tree_program(
    context: &Context,
    blocks: &[Block],
    tree: &[Reloop],
    expr: &dyn Fn(ValueId) -> String,
    float_values: &HashSet<ValueId>,
    scope: &EmitScope,
) -> Result<Option<String>> {
    let mut out = String::new();
    let mut ctx = TreeCtx { temp_seq: 0 };
    let mut loops: Vec<LoopInfo> = Vec::new();
    let ok = emit_tree_nodes(
        context,
        blocks,
        tree,
        &mut ctx,
        &mut loops,
        expr,
        float_values,
        scope,
        1,
        &mut out,
    )?;
    Ok(ok.map(|_| out))
}

fn tree_indent(level: usize) -> String {
    "  ".repeat(level)
}

/// Classify an edge target against the enclosing loops (innermost last).
/// `None` means the shape needs the dispatch fallback (control leaves to
/// an outer loop from inside an inner one in a way plain labelled
/// break/continue cannot express here, or the branch is non-empty).
fn edge_control(target: BlockId, loops: &[LoopInfo], branch_nonempty: bool) -> Option<EdgeControl> {
    let innermost = loops.len().saturating_sub(1);
    for (depth, info) in loops.iter().enumerate() {
        let is_header = target == info.header;
        let is_exit = target == info.exit;
        if is_header || is_exit {
            if depth != innermost {
                return None;
            }
            if branch_nonempty {
                return None;
            }
            return Some(if is_header {
                EdgeControl::ContinueHeader { depth }
            } else {
                EdgeControl::BreakLoop { depth }
            });
        }
    }
    Some(EdgeControl::Fallthrough)
}

#[allow(clippy::too_many_arguments)]
fn emit_tree_ops(
    context: &Context,
    blocks: &[Block],
    block: BlockId,
    expr: &dyn Fn(ValueId) -> String,
    float_values: &HashSet<ValueId>,
    scope: &EmitScope,
    indent: usize,
    out: &mut String,
) -> Result<()> {
    let mut buf = String::new();
    for op in &blocks[block.index()].ops {
        emit_op(context, op, expr, float_values, scope, &mut buf)?;
    }
    // emit_op prefixes each statement with 8 spaces; shift to tree indent.
    let pad = tree_indent(indent);
    for line in buf.lines() {
        let stripped = line.strip_prefix("        ").unwrap_or(line);
        out.push_str(&pad);
        out.push_str(stripped);
        out.push('\n');
    }
    Ok(())
}

#[allow(clippy::too_many_arguments)]
fn emit_tree_assignments(
    ctx: &mut TreeCtx,
    edge: &Edge,
    expr: &dyn Fn(ValueId) -> String,
    indent: usize,
    out: &mut String,
) {
    // Evaluate RHS into temps first (parallel phi semantics).
    let pad = tree_indent(indent);
    let seq = ctx.temp_seq;
    ctx.temp_seq += 1;
    let mut temps = Vec::with_capacity(edge.assignments.len());
    for (index, assignment) in edge.assignments.iter().enumerate() {
        let temp = format!("$t{seq}_{index}");
        out.push_str(&format!("{}{temp} = {};\n", pad, expr(assignment.value)));
        temps.push((assignment.slot, temp));
    }
    for (slot, temp) in temps {
        out.push_str(&format!("{}{} = {temp};\n", pad, slot_name(slot)));
    }
}

/// Emit assignments for `edge` plus any loop control it implies.
/// Returns `None` when the dispatch fallback is required.
#[allow(clippy::too_many_arguments)]
fn emit_tree_edge(
    context: &Context,
    blocks: &[Block],
    ctx: &mut TreeCtx,
    loops: &[LoopInfo],
    edge: &Edge,
    branch_nonempty: bool,
    expr: &dyn Fn(ValueId) -> String,
    float_values: &HashSet<ValueId>,
    scope: &EmitScope,
    indent: usize,
    out: &mut String,
) -> Result<Option<EdgeControl>> {
    let Some(control) = edge_control(edge.target, loops, branch_nonempty) else {
        return Ok(None);
    };
    emit_tree_assignments(ctx, edge, expr, indent, out);
    match control {
        EdgeControl::Fallthrough => {}
        EdgeControl::BreakLoop { depth } => {
            out.push_str(&format!(
                "{}break {};\n",
                tree_indent(indent),
                loops[depth].label
            ));
        }
        EdgeControl::ContinueHeader { depth } => {
            let header = loops[depth].header;
            emit_tree_ops(
                context,
                blocks,
                header,
                expr,
                float_values,
                scope,
                indent,
                out,
            )?;
            out.push_str(&format!(
                "{}continue {};\n",
                tree_indent(indent),
                loops[depth].label
            ));
        }
    }
    Ok(Some(control))
}

/// How a node sequence ends: execution falls through to the next
/// sequence, or every path transfers control away (continue/break/
/// return/unreachable), making any trailing code dead.
#[derive(Clone, Copy, PartialEq, Eq)]
enum TreeEnd {
    Fallthrough,
    Terminated,
}

#[allow(clippy::too_many_arguments)]
fn emit_tree_nodes(
    context: &Context,
    blocks: &[Block],
    nodes: &[Reloop],
    ctx: &mut TreeCtx,
    loops: &mut Vec<LoopInfo>,
    expr: &dyn Fn(ValueId) -> String,
    float_values: &HashSet<ValueId>,
    scope: &EmitScope,
    indent: usize,
    out: &mut String,
) -> Result<Option<TreeEnd>> {
    let pad = tree_indent(indent);
    for node in nodes {
        let node_end = match node {
            Reloop::Step { block, edge } => {
                emit_tree_ops(
                    context,
                    blocks,
                    *block,
                    expr,
                    float_values,
                    scope,
                    indent,
                    out,
                )?;
                match emit_tree_edge(
                    context,
                    blocks,
                    ctx,
                    loops,
                    edge,
                    false,
                    expr,
                    float_values,
                    scope,
                    indent,
                    out,
                )? {
                    Some(EdgeControl::Fallthrough) => TreeEnd::Fallthrough,
                    Some(_) => TreeEnd::Terminated,
                    None => return Ok(None),
                }
            }
            Reloop::If {
                block,
                condition,
                then_edge,
                then_branch,
                else_edge,
                else_branch,
            } => {
                emit_tree_ops(
                    context,
                    blocks,
                    *block,
                    expr,
                    float_values,
                    scope,
                    indent,
                    out,
                )?;
                out.push_str(&format!("{}if ({}) {{\n", pad, expr(*condition)));
                let then_control = match emit_tree_edge(
                    context,
                    blocks,
                    ctx,
                    loops,
                    then_edge,
                    !then_branch.is_empty(),
                    expr,
                    float_values,
                    scope,
                    indent + 1,
                    out,
                )? {
                    Some(c) => c,
                    None => return Ok(None),
                };
                let then_end = match emit_tree_nodes(
                    context,
                    blocks,
                    then_branch,
                    ctx,
                    loops,
                    expr,
                    float_values,
                    scope,
                    indent + 1,
                    out,
                )? {
                    Some(end) => end,
                    None => return Ok(None),
                };
                out.push_str(&format!("{pad}}} else {{\n"));
                let else_control = match emit_tree_edge(
                    context,
                    blocks,
                    ctx,
                    loops,
                    else_edge,
                    !else_branch.is_empty(),
                    expr,
                    float_values,
                    scope,
                    indent + 1,
                    out,
                )? {
                    Some(c) => c,
                    None => return Ok(None),
                };
                let else_end = match emit_tree_nodes(
                    context,
                    blocks,
                    else_branch,
                    ctx,
                    loops,
                    expr,
                    float_values,
                    scope,
                    indent + 1,
                    out,
                )? {
                    Some(end) => end,
                    None => return Ok(None),
                };
                out.push_str(&format!("{pad}}}\n"));
                let then_total = if then_control == EdgeControl::Fallthrough {
                    then_end
                } else {
                    TreeEnd::Terminated
                };
                let else_total = if else_control == EdgeControl::Fallthrough {
                    else_end
                } else {
                    TreeEnd::Terminated
                };
                if then_total == TreeEnd::Terminated && else_total == TreeEnd::Terminated {
                    TreeEnd::Terminated
                } else {
                    TreeEnd::Fallthrough
                }
            }
            Reloop::Loop {
                header,
                condition,
                body_edge,
                body,
                exit_edge,
            } => {
                let label = format!("$L{}", header.raw());
                emit_tree_ops(
                    context,
                    blocks,
                    *header,
                    expr,
                    float_values,
                    scope,
                    indent,
                    out,
                )?;
                out.push_str(&format!("{pad}{label}: while ({}) {{\n", expr(*condition)));
                // Body entry assignments (fallthrough; a self-loop body
                // edge back to the header just falls through to the
                // bottom header re-evaluation).
                emit_tree_assignments(ctx, body_edge, expr, indent + 1, out);
                loops.push(LoopInfo {
                    header: *header,
                    exit: exit_edge.target,
                    label: label.clone(),
                });
                let body_end = match emit_tree_nodes(
                    context,
                    blocks,
                    body,
                    ctx,
                    loops,
                    expr,
                    float_values,
                    scope,
                    indent + 1,
                    out,
                )? {
                    Some(end) => end,
                    None => return Ok(None),
                };
                loops.pop();
                // Re-evaluate the header at the bottom (rotated loop).
                // `continue`s emitted `continue $L` after running the
                // header ops themselves, so they never double-run it;
                // when every path through the body already transferred
                // control the trailing copy would be dead, so skip it.
                if body_end == TreeEnd::Fallthrough {
                    emit_tree_ops(
                        context,
                        blocks,
                        *header,
                        expr,
                        float_values,
                        scope,
                        indent + 1,
                        out,
                    )?;
                }
                out.push_str(&format!("{pad}}}\n"));
                match emit_tree_edge(
                    context,
                    blocks,
                    ctx,
                    loops,
                    exit_edge,
                    false,
                    expr,
                    float_values,
                    scope,
                    indent,
                    out,
                )? {
                    Some(EdgeControl::Fallthrough) => TreeEnd::Fallthrough,
                    Some(_) => TreeEnd::Terminated,
                    None => return Ok(None),
                }
            }
            Reloop::Switch {
                block,
                value,
                cases,
                default,
            } => {
                emit_tree_ops(
                    context,
                    blocks,
                    *block,
                    expr,
                    float_values,
                    scope,
                    indent,
                    out,
                )?;
                out.push_str(&format!("{}switch ({}) {{\n", pad, expr(*value)));
                let mut all: Vec<(String, &Edge, &Vec<Reloop>, bool)> = cases
                    .iter()
                    .map(|(label, edge, branch)| (format!("case {label}:"), edge, branch, true))
                    .collect();
                all.push(("default:".to_string(), &default.0, &default.1, false));
                let mut all_terminated = true;
                for (head, edge, branch, _is_case) in &all {
                    out.push_str(&format!("{}{head} {{\n", tree_indent(indent + 1)));
                    let control = match emit_tree_edge(
                        context,
                        blocks,
                        ctx,
                        loops,
                        edge,
                        !branch.is_empty(),
                        expr,
                        float_values,
                        scope,
                        indent + 2,
                        out,
                    )? {
                        Some(c) => c,
                        None => return Ok(None),
                    };
                    let branch_end = match emit_tree_nodes(
                        context,
                        blocks,
                        branch,
                        ctx,
                        loops,
                        expr,
                        float_values,
                        scope,
                        indent + 2,
                        out,
                    )? {
                        Some(end) => end,
                        None => return Ok(None),
                    };
                    if control == EdgeControl::Fallthrough {
                        out.push_str(&format!("{}break;\n", tree_indent(indent + 2)));
                    }
                    if control != EdgeControl::Fallthrough || branch_end != TreeEnd::Terminated {
                        all_terminated = false;
                    }
                    out.push_str(&format!("{}}}\n", tree_indent(indent + 1)));
                }
                out.push_str(&format!("{pad}}}\n"));
                // A switch falls through when any arm falls through to
                // the merge (arm `break;` exits the switch statement).
                if all_terminated {
                    TreeEnd::Terminated
                } else {
                    TreeEnd::Fallthrough
                }
            }
            Reloop::Return { block, value } => {
                emit_tree_ops(
                    context,
                    blocks,
                    *block,
                    expr,
                    float_values,
                    scope,
                    indent,
                    out,
                )?;
                match value {
                    Some(value) => {
                        out.push_str(&format!("{}return {};\n", pad, expr(*value)));
                    }
                    None => out.push_str(&format!("{pad}return undefined;\n")),
                }
                TreeEnd::Terminated
            }
            Reloop::Unreachable { block } => {
                emit_tree_ops(
                    context,
                    blocks,
                    *block,
                    expr,
                    float_values,
                    scope,
                    indent,
                    out,
                )?;
                out.push_str(&format!("{}throw new Error(\"unreachable\");\n", pad));
                TreeEnd::Terminated
            }
        };
        if node_end == TreeEnd::Terminated {
            // Remaining nodes are unreachable in this sequence.
            return Ok(Some(TreeEnd::Terminated));
        }
    }
    Ok(Some(TreeEnd::Fallthrough))
}

fn operands(op: &Operation, count: usize, expr: &dyn Fn(ValueId) -> String) -> Result<Vec<String>> {
    if op.operands.len() < count {
        let name = format!("op{}", op.name.op.raw());
        return Err(EmitError::OperandCount {
            op: name,
            expected: count,
        });
    }
    Ok(op
        .operands
        .iter()
        .take(count)
        .map(|&value| expr(value))
        .collect())
}

fn emit_op(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    float_values: &HashSet<ValueId>,
    scope: &EmitScope,
    out: &mut String,
) -> Result<()> {
    let dialect = context.resolve(op.name.dialect).unwrap_or("");
    let name = context.resolve(op.name.op).unwrap_or("");
    if dialect == "x.mir" && name == "drop" {
        return Ok(());
    }
    if dialect == "x.mir" && name == "dup" {
        // Perceus dup: JS values copy by reference/value natively.
        if let (Some(result), Some(&source)) = (op.results.first(), op.operands.first()) {
            out.push_str(&format!(
                "        {} = {};\n",
                value_name(*result),
                expr(source)
            ));
        }
        return Ok(());
    }
    if dialect == "x.rc" && name == "alloc" {
        // Heap aggregates are plain JS objects tagged for `$xfmtv`:
        // `{__xtype, __xvariants?, <field>: <zero>, ...}` in decl order.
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
        let mut props = format!("__xtype: \"{}\"", escape_js_string(&type_name));
        if !decl.variants.is_empty() {
            let variants: Vec<String> = decl
                .variants
                .iter()
                .map(|variant| format!("\"{}\"", escape_js_string(variant)))
                .collect();
            props.push_str(&format!(", __xvariants: [{}]", variants.join(", ")));
        }
        for (field_name, field_type) in decl.field_names.iter().zip(decl.field_types.iter()) {
            props.push_str(&format!(
                ", {}: {}",
                field_prop(field_name),
                zero_literal(context, field_type)
            ));
        }
        out.push_str(&format!("        {} = {{{props}}};\n", value_name(*result)));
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
                Some(AttrValue::Bool(flag)) => flag.to_string(),
                Some(AttrValue::Float(number)) => float_literal(*number),
                Some(AttrValue::String(text)) => format!("\"{}\"", escape_js_string(text)),
                Some(AttrValue::Unit) => "undefined".to_string(),
                _ => {
                    return Err(EmitError::UnsupportedOp(
                        "x.core.const (unsupported value)".to_string(),
                    ));
                }
            };
            format!("{target}{literal};")
        }
        "assign" => {
            let args = operands(op, 1, expr)?;
            format!("{target}{};", args[0])
        }
        "store" => {
            let args = operands(op, 2, expr)?;
            if !args[0].starts_with("$g_") {
                return Err(EmitError::UnsupportedOp(
                    "x.core.store (non-global target)".to_string(),
                ));
            }
            format!("{} = {};", args[0], args[1])
        }
        "set_field" => {
            let args = operands(op, 2, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.set_field (missing field)".to_string())
            })?;
            format!("{}.{} = {};", args[0], field_prop(field), args[1])
        }
        "field" => {
            let args = operands(op, 1, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.field (missing field)".to_string())
            })?;
            format!("{target}{}.{};", args[0], field_prop(field))
        }
        "add" | "sub" | "mul" | "bitand" | "bitor" | "xor" | "shl" | "shr" => {
            let args = operands(op, 2, expr)?;
            let operator = match name {
                "add" => "+",
                "sub" => "-",
                "mul" => "*",
                "bitand" => "&",
                "bitor" => "|",
                "xor" => "^",
                "shl" => "<<",
                _ => ">>",
            };
            format!("{target}({} {operator} {});", args[0], args[1])
        }
        "div" => {
            let args = operands(op, 2, expr)?;
            if is_float(context, float_values, op.operands[1]) {
                format!("{target}({} / {});", args[0], args[1])
            } else {
                format!(
                    "{target}({} === 0 ? (() => {{ throw new Error(\"division by zero\"); }})() : Math.trunc({} / {}));",
                    args[1], args[0], args[1]
                )
            }
        }
        "rem" => {
            let args = operands(op, 2, expr)?;
            if is_float(context, float_values, op.operands[1]) {
                format!("{target}({} % {});", args[0], args[1])
            } else {
                format!(
                    "{target}({} === 0 ? (() => {{ throw new Error(\"modulo by zero\"); }})() : ({} % {}));",
                    args[1], args[0], args[1]
                )
            }
        }
        "and" => {
            let args = operands(op, 2, expr)?;
            format!("{target}({} && {});", args[0], args[1])
        }
        "or" => {
            let args = operands(op, 2, expr)?;
            format!("{target}({} || {});", args[0], args[1])
        }
        "cmp" => {
            let args = operands(op, 2, expr)?;
            let predicate = attr_symbol(context, op, "predicate").unwrap_or("eq");
            let operator = match predicate {
                "eq" => "===",
                "ne" => "!==",
                "lt" => "<",
                "le" => "<=",
                "gt" => ">",
                "ge" => ">=",
                other => {
                    return Err(EmitError::UnsupportedOp(format!("x.core.cmp {other}")));
                }
            };
            format!("{target}({} {operator} {});", args[0], args[1])
        }
        "neg" => {
            let args = operands(op, 1, expr)?;
            format!("{target}(-{});", args[0])
        }
        "not" => {
            let args = operands(op, 1, expr)?;
            format!("{target}(!{});", args[0])
        }
        "bitnot" => {
            let args = operands(op, 1, expr)?;
            format!("{target}(~{});", args[0])
        }
        "sqrt" | "floor" | "ceil" | "fabs" | "pow" | "abs" if is_target => {
            let count = if name == "pow" { 2 } else { 1 };
            let args = operands(op, count, expr)?;
            let callee = match name {
                "fabs" => "Math.abs",
                "sqrt" => "Math.sqrt",
                "floor" => "Math.floor",
                "ceil" => "Math.ceil",
                "pow" => "Math.pow",
                _ => "Math.abs",
            };
            format!("{target}{callee}({});", args.join(", "))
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
                        format!("{target}((($xint({}) & 255) << 24) >> 24);", args[0])
                    }
                    Some(x_xir::Type::Int(16)) => {
                        format!("{target}((($xint({}) & 65535) << 16) >> 16);", args[0])
                    }
                    Some(x_xir::Type::Int(32)) => format!("{target}($xint({}) | 0);", args[0]),
                    Some(x_xir::Type::Int(_)) => format!("{target}$xint({});", args[0]),
                    Some(x_xir::Type::Float(_)) => format!("{target}$xflt({});", args[0]),
                    Some(x_xir::Type::Bool) => format!("{target}$xbool({});", args[0]),
                    Some(x_xir::Type::Opaque(sym)) if context.resolve(*sym) == Some("string") => {
                        format!("{target}String($xfmtv({}));", args[0])
                    }
                    _ => return Err(unsupported("(unsupported target type)")),
                },
                _ => return Err(unsupported("(missing target type)")),
            }
        }
        "call" => emit_call(context, op, expr, &target, float_values, scope)?,
        other => return Err(EmitError::UnsupportedOp(format!("x.core.{other}"))),
    };
    out.push_str(&format!("        {statement}\n"));
    Ok(())
}

fn is_float(context: &Context, float_values: &HashSet<ValueId>, value: ValueId) -> bool {
    float_values.contains(&value)
        || context
            .value_type(value)
            .and_then(|ty| context.types.get(ty))
            == Some(&x_xir::Type::Float(64))
}

/// Values that carry an X `Float` at runtime, including `XValue`-wrapped
/// results of `x_from_double`/`x_from_float` (whose XIR type is the opaque
/// struct, not `f64`). Seeded from `f64` types and propagated to a fixpoint
/// through arithmetic, assignment, known math callees, and block edges —
/// printing must distinguish `3.0` (Float) from `3` (Int) in JS.
fn compute_float_values(
    context: &Context,
    blocks: &[Block],
    flow: &StructuredFlow,
    slot_arg: &HashMap<ValueId, ValueId>,
) -> HashSet<ValueId> {
    let mut floats: HashSet<ValueId> = HashSet::new();
    let seed = |floats: &mut HashSet<ValueId>, value: ValueId| {
        if is_float_type(context, value) {
            floats.insert(value);
        }
    };
    for block in blocks {
        for &arg in &block.args {
            seed(&mut floats, arg);
        }
        for op in &block.ops {
            for &result in &op.results {
                seed(&mut floats, result);
            }
        }
    }
    loop {
        let mut changed = false;
        let mut mark = |floats: &mut HashSet<ValueId>, value: ValueId| {
            if floats.insert(value) {
                changed = true;
            }
        };
        for block in blocks {
            for op in &block.ops {
                let Some(&result) = op.results.first() else {
                    continue;
                };
                if floats.contains(&result) {
                    continue;
                }
                let dialect = context.resolve(op.name.dialect).unwrap_or("");
                let name = context.resolve(op.name.op).unwrap_or("");
                if dialect != DIALECT_CORE {
                    continue;
                }
                let operand_float = op.operands.iter().any(|operand| floats.contains(operand));
                let propagates = match name {
                    "assign" => operand_float,
                    "add" | "sub" | "mul" | "div" | "rem" | "neg" => operand_float,
                    "call" => {
                        let callee = attr_symbol(context, op, "callee").unwrap_or("");
                        matches!(
                            callee,
                            "x_from_double"
                                | "x_from_float"
                                | "sqrt"
                                | "floor"
                                | "ceil"
                                | "fabs"
                                | "pow"
                                | "abs"
                        ) && operand_float
                    }
                    _ => false,
                };
                if propagates {
                    mark(&mut floats, result);
                }
            }
        }
        for state in &flow.states {
            let edges: Vec<&Edge> = match &state.transition {
                Transition::Goto(edge) => vec![edge],
                Transition::CondBranch {
                    then_edge,
                    else_edge,
                    ..
                } => vec![then_edge, else_edge],
                Transition::Switch { cases, default, .. } => cases
                    .iter()
                    .map(|(_, edge)| edge)
                    .chain([default])
                    .collect(),
                Transition::Return { .. } | Transition::Unreachable => Vec::new(),
            };
            for edge in edges {
                for assignment in &edge.assignments {
                    if floats.contains(&assignment.value) {
                        if let Some(&arg) = slot_arg.get(&assignment.slot) {
                            mark(&mut floats, arg);
                        }
                    }
                }
            }
        }
        if !changed {
            break;
        }
    }
    floats
}

fn is_float_type(context: &Context, value: ValueId) -> bool {
    context
        .value_type(value)
        .and_then(|ty| context.types.get(ty))
        == Some(&x_xir::Type::Float(64))
}

fn emit_call(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    target: &str,
    float_values: &HashSet<ValueId>,
    scope: &EmitScope,
) -> Result<String> {
    let Some(callee) = attr_symbol(context, op, "callee") else {
        // 间接调用：首操作数是闭包对象（`__xtype` 以 `__Closure` 开头），
        // `$xcall` 按类型分发到同名提升函数并传入捕获字段。
        let (callee_expr, rest) = op.operands.split_first().ok_or(EmitError::OperandCount {
            op: "x.core.call (indirect)".to_string(),
            expected: 1,
        })?;
        let rest: Vec<String> = rest.iter().map(|&v| expr(v)).collect();
        return Ok(format!(
            "{target}$xcall({}, [{}]);",
            expr(*callee_expr),
            rest.join(", ")
        ));
    };
    let callee = callee.to_string();
    let args: Vec<String> = op.operands.iter().map(|&value| expr(value)).collect();
    let joined = args.join(", ");
    Ok(match callee.as_str() {
        "x_from_str" | "x_from_int" | "x_from_bool" | "x_from_float" | "x_from_double"
        | "x_from_ptr" | "x_from_ptr_owned" | "x_as_ptr" => {
            let first = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{target}{first};")
        }
        "x_print" => {
            let first = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            let print_float = op
                .operands
                .first()
                .is_some_and(|operand| is_float(context, float_values, *operand));
            if print_float {
                format!("console.log($xfmt({first}));")
            } else {
                format!("console.log($xfmtv({first}));")
            }
        }
        "puts" => {
            let first = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("console.log({first});")
        }
        "x_str_concat" => {
            let left = args.first().cloned().unwrap_or_default();
            let right = args.get(1).cloned().unwrap_or_default();
            format!("{target}({left} + {right});")
        }
        "strlen" => {
            let first = args.first().cloned().unwrap_or_else(|| "\"\"".to_string());
            format!("{target}({first}).length;")
        }
        "sqrt" => format!("{target}Math.sqrt({joined});"),
        "floor" => format!("{target}Math.floor({joined});"),
        "ceil" => format!("{target}Math.ceil({joined});"),
        "fabs" => format!("{target}Math.abs({joined});"),
        "pow" => format!("{target}Math.pow({joined});"),
        "abs" => format!("{target}Math.abs({joined});"),
        "x_substring" => {
            let haystack = args.first().cloned().unwrap_or_else(|| "\"\"".to_string());
            let start = args.get(1).cloned().unwrap_or_else(|| "0".to_string());
            let end = args
                .get(2)
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{target}{haystack}.substring({start}, {end});")
        }
        // Dynamic lists are plain JS arrays (identity model); the
        // `x_list_new_kind` element kind is a C-runtime storage hint.
        "x_list_new" | "x_list_new_kind" => format!("{target}[];"),
        "x_list_push" | "x_list_push_int" | "x_list_push_double" | "x_list_push_str" => {
            let list = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            let item = args
                .get(1)
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{list}.push({item});")
        }
        "x_list_len" => {
            let list = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{target}(Array.isArray({list}) ? {list}.length : 0);")
        }
        "x_list_get" => {
            let list = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            let index = args.get(1).cloned().unwrap_or_else(|| "0".to_string());
            format!(
                "{target}(Array.isArray({list}) && {index} >= 0 && {index} < {list}.length ? {list}[{index}] : 0);"
            )
        }
        "__index__" => {
            let container = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            let index = args.get(1).cloned().unwrap_or_else(|| "0".to_string());
            format!("{target}$xidx({container}, {index});")
        }
        "x_map_new" => format!("{target}new Map();"),
        "x_map_put" => {
            let map = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            let key = args
                .get(1)
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            let value = args
                .get(2)
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{map}.set({key}, {value});")
        }
        "x_map_get" => {
            let map = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            let key = args
                .get(1)
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{target}{map}.get({key});")
        }
        "x_map_len" => {
            let map = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{target}({map} instanceof Map ? {map}.size : 0);")
        }
        "x_as_int" => {
            let value = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{target}$xint({value});")
        }
        "x_as_float" | "x_as_double" => {
            let value = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{target}$xflt({value});")
        }
        "x_as_bool" => {
            let value = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{target}$xbool({value});")
        }
        "x_as_str" | "x_to_str" => {
            let value = args
                .first()
                .cloned()
                .unwrap_or_else(|| "undefined".to_string());
            format!("{target}String($xfmtv({value}));")
        }
        "x_from_char" => {
            let value = args.first().cloned().unwrap_or_else(|| "0".to_string());
            format!("{target}String.fromCodePoint($xint({value}));")
        }
        _ if scope.defined.contains(callee.as_str()) => format!("{target}{callee}({joined});"),
        _ => {
            return Err(EmitError::UnsupportedCallee(callee));
        }
    })
}

fn float_literal(number: f64) -> String {
    if number.is_nan() {
        "NaN".to_string()
    } else if number.is_infinite() {
        if number > 0.0 {
            "Infinity".to_string()
        } else {
            "-Infinity".to_string()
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

    fn run_with_node(script: &str, tag: &str) -> Option<std::process::Output> {
        let probe = std::process::Command::new("node")
            .arg("--version")
            .output()
            .ok()?;
        if !probe.status.success() {
            return None;
        }
        let path =
            std::env::temp_dir().join(format!("x-xir-ts-test-{}-{tag}.js", std::process::id()));
        std::fs::write(&path, script).ok()?;
        let output = std::process::Command::new("node").arg(&path).output().ok();
        let _ = std::fs::remove_file(&path);
        output
    }

    #[test]
    fn emitted_diamond_runs_under_node() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let mut script = emit_module(&mut context, &module).expect("emits");
        script.push_str("console.log(pick(3, 3));\nconsole.log(pick(3, 4));\n");

        let Some(output) = run_with_node(&script, "diamond") else {
            eprintln!("node unavailable; emitted script checked textually only");
            assert!(script.contains("function pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "node failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(String::from_utf8_lossy(&output.stdout), "10\n20\n");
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
    fn selected_trunc_cast_runs_under_node() {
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
        script.push_str("console.log(narrow(300));\n");

        let Some(output) = run_with_node(&script, "trunc") else {
            eprintln!("node unavailable; emitted script checked textually only");
            assert!(script.contains("function narrow("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "node failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "44\n"
        );
    }

    #[test]
    fn selected_cmp_runs_under_node() {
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
        script.push_str("console.log(pick(3, 3));\nconsole.log(pick(3, 4));\n");

        let Some(output) = run_with_node(&script, "cmp") else {
            eprintln!("node unavailable; emitted script checked textually only");
            assert!(script.contains("function pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "node failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(String::from_utf8_lossy(&output.stdout), "10\n20\n");
    }

    #[test]
    fn backend_registry_legalizes_and_emits() {
        use x_codegen::{BackendRegistry, DynBackend};

        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);

        let mut registry = BackendRegistry::new();
        registry.register("ts", TsXirBackend);
        let backend = registry.get_mut("ts").expect("registered backend");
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
            String::from_utf8_lossy(&out).contains("function pick"),
            "emitted text missing pick"
        );
        assert_eq!(output.primary.expect("primary artifact").name, "main.ts");
    }
}
