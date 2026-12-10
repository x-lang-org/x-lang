//! XIR → Zig emitter (first Tier1 backend consuming XIR directly).
//!
//! Emits the same dispatch state-machine form as the TypeScript emitter
//! ([`x_xir::structure_region`]) for the scalar subset the XIR reference
//! executor supports. Unlike the untyped JS backend, Zig values keep their
//! XIR types (`i64`/`f64`/`bool`/`[]const u8`) and the `XValue` wrapper
//! struct becomes a tagged union supplied by the preamble below.
//!
//! The emitted program targets the Zig 0.16+ stdlib (`std.Io` threaded
//! stdout). Anything outside the subset is a hard [`EmitError`], never a
//! guess: unknown callees are rejected at emit time.

use std::collections::{HashMap, HashSet};
use std::fmt;

use x_xir::{
    reloop_region, structure_region, AttrValue, Block, BlockId, Context, Edge, Module, Operation,
    Reloop, StructuredFlow, Transition, Type, ValueId, DIALECT_CORE, DIALECT_TARGET,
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

/// Runtime preamble: `XValue` tagged union + printing/conversion helpers.
/// Written against the Zig 0.16+ `std.Io` API (threaded stdout writer).
const PREAMBLE: &str = r#"const std = @import("std");

const XValue = union(enum) {
    int: i64,
    float: f64,
    bool: bool,
    str: []const u8,
    unit: void,
    char: u32,
    list: *XList,
    map: *XMap,
    ptr: *XBox,
};

const XList = struct { items: std.ArrayList(XValue) };
const XMapEntry = struct { k: XValue, v: XValue };
const XMap = struct { entries: std.ArrayList(XMapEntry) };
const XBox = struct { type_id: u32, fields: []XValue };
var __x_null_box: XBox = .{ .type_id = 0, .fields = &.{} };
fn __x_alloc(type_id: u32, n: usize) *XBox {
    const alloc = std.heap.page_allocator;
    const bx = alloc.create(XBox) catch __x_fail("out of memory\n");
    const fields = alloc.alloc(XValue, n) catch __x_fail("out of memory\n");
    for (fields) |*f| f.* = .{ .unit = {} };
    bx.* = .{ .type_id = type_id, .fields = fields };
    return bx;
}
fn __x_as_ptr(v: XValue) *XBox {
    return if (v == .ptr) v.ptr else &__x_null_box;
}
fn __x_from_ptr(p: *XBox) XValue {
    return .{ .ptr = p };
}

var __x_threaded: std.Io.Threaded = undefined;
var __x_writer: std.Io.File.Writer = undefined;

fn __x_fail(msg: []const u8) noreturn {
    __x_writer.interface.flush() catch {};
    std.debug.print("{s}", .{msg});
    std.process.exit(1);
}

fn __x_from_int(v: i64) XValue {
    return .{ .int = v };
}
fn __x_from_float(v: f64) XValue {
    return .{ .float = v };
}
fn __x_from_bool(v: bool) XValue {
    return .{ .bool = v };
}
fn __x_from_str(v: []const u8) XValue {
    return .{ .str = v };
}
fn __x_from_char(v: i64) XValue {
    const clamped: i64 = @max(@as(i64, 0), @min(v, 1114111));
    return .{ .char = @intCast(clamped) };
}
fn __x_as_int(v: XValue) i64 {
    return switch (v) {
        .int => |x| x,
        .float => |x| @intFromFloat(x),
        .bool => |x| @intFromBool(x),
        .char => |x| @intCast(x),
        else => 0,
    };
}
fn __x_as_float(v: XValue) f64 {
    return switch (v) {
        .int => |x| @floatFromInt(x),
        .float => |x| x,
        .bool => |x| @floatFromInt(@intFromBool(x)),
        .char => |x| @floatFromInt(@as(i64, @intCast(x))),
        else => 0,
    };
}
fn __x_as_bool(v: XValue) bool {
    return switch (v) {
        .bool => |x| x,
        .int => |x| x != 0,
        .float => |x| x != 0,
        .char => |x| x != 0,
        else => false,
    };
}
var __x_char_buf: [4]u8 = undefined;
fn __x_as_str(v: XValue) []const u8 {
    // Like xrt's x_as_str: non-string tags format (char as glyph, numbers
    // as digits, collections recursively) rather than failing.
    return switch (v) {
        .str => |x| x,
        .char => |c| {
            const n = std.unicode.utf8Encode(@intCast(c), &__x_char_buf) catch 1;
            return __x_char_buf[0..n];
        },
        else => __x_value_to_string(v),
    };
}

fn __x_fmt_append_float(list: *std.ArrayList(u8), f: f64) void {
    var buf: [64]u8 = undefined;
    const s = if (std.math.isFinite(f) and f == @floor(f))
        std.fmt.bufPrint(&buf, "{d:.1}", .{f}) catch return
    else
        std.fmt.bufPrint(&buf, "{d}", .{f}) catch return;
    list.appendSlice(std.heap.page_allocator, s) catch {};
}

fn __x_fmt_append(list: *std.ArrayList(u8), v: XValue) void {
    const alloc = std.heap.page_allocator;
    switch (v) {
        .int => |x| {
            var buf: [32]u8 = undefined;
            const s = std.fmt.bufPrint(&buf, "{d}", .{x}) catch return;
            list.appendSlice(alloc, s) catch {};
        },
        .float => |x| __x_fmt_append_float(list, x),
        .bool => |x| list.appendSlice(alloc, if (x) "true" else "false") catch {},
        .str => |x| list.appendSlice(alloc, x) catch {},
        .char => |c| {
            var buf: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(@intCast(c), &buf) catch 1;
            list.appendSlice(alloc, buf[0..n]) catch {};
        },
        .unit => list.appendSlice(alloc, "()") catch {},
        .list => |l| {
            list.appendSlice(alloc, "[") catch {};
            for (l.items.items, 0..) |e, idx| {
                if (idx != 0) list.appendSlice(alloc, ", ") catch {};
                __x_fmt_append(list, e);
            }
            list.appendSlice(alloc, "]") catch {};
        },
        .map => |m| {
            list.appendSlice(alloc, "{") catch {};
            for (m.entries.items, 0..) |e, idx| {
                if (idx != 0) list.appendSlice(alloc, ", ") catch {};
                __x_fmt_append(list, e.k);
                list.appendSlice(alloc, ": ") catch {};
                __x_fmt_append(list, e.v);
            }
            list.appendSlice(alloc, "}") catch {};
        },
        .ptr => |p| __x_append_ptr(list, p),
    }
}

fn __x_print_value(v: XValue) void {
    __x_writer.interface.writeAll(__x_value_to_string(v)) catch {};
    __x_writer.interface.writeAll("\n") catch {};
}

fn __x_value_to_string(v: XValue) []const u8 {
    var list: std.ArrayList(u8) = .empty;
    __x_fmt_append(&list, v);
    return list.items;
}

fn __x_str_concat(a: []const u8, b: []const u8) []const u8 {
    const alloc = std.heap.page_allocator;
    return std.mem.concat(alloc, u8, &.{ a, b }) catch __x_fail("out of memory\n");
}

fn __x_substring(s: []const u8, start: i64, end: i64) []const u8 {
    const len: i64 = @intCast(s.len);
    const lo: usize = @intCast(@max(@as(i64, 0), @min(start, len)));
    const hi: usize = @intCast(@max(@as(i64, 0), @min(end, len)));
    if (hi < lo) return "";
    return s[lo..hi];
}

fn __x_value_cmp(a: XValue, b: XValue) i32 {
    switch (a) {
        .int => |x| switch (b) {
            .int => |y| if (x < y) return -1 else if (x > y) return 1 else return 0,
            .float => |y| {
                const xf: f64 = @floatFromInt(x);
                if (xf < y) return -1 else if (xf > y) return 1 else return 0;
            },
            else => return 0,
        },
        .float => |x| switch (b) {
            .int => |y| {
                const yf: f64 = @floatFromInt(y);
                if (x < yf) return -1 else if (x > yf) return 1 else return 0;
            },
            .float => |y| if (x < y) return -1 else if (x > y) return 1 else return 0,
            else => return 0,
        },
        .str => |x| switch (b) {
            .str => |y| return @intFromEnum(std.mem.order(u8, x, y)),
            else => return 0,
        },
        .bool => |x| switch (b) {
            .bool => |y| if (x == y) return 0 else if (!x) return -1 else return 1,
            else => return 0,
        },
        .char => |x| switch (b) {
            .char => |y| if (x < y) return -1 else if (x > y) return 1 else return 0,
            else => return 0,
        },
        .list => return 0,
        .map => return 0,
        .ptr => return 0,
        .unit => return 0,
    }
}

fn __x_list_new() XValue {
    const l = std.heap.page_allocator.create(XList) catch __x_fail("out of memory\n");
    l.* = .{ .items = .empty };
    return .{ .list = l };
}

fn __x_list_push(lv: XValue, item: XValue) void {
    if (lv != .list) return;
    lv.list.items.append(std.heap.page_allocator, item) catch __x_fail("out of memory\n");
}

fn __x_list_len(lv: XValue) i64 {
    return switch (lv) {
        .list => |l| @intCast(l.items.items.len),
        else => 0,
    };
}

fn __x_list_get(lv: XValue, i: i64) XValue {
    if (lv != .list) return .{ .int = 0 };
    const items = lv.list.items.items;
    if (i < 0 or i >= @as(i64, @intCast(items.len))) return .{ .int = 0 };
    return items[@intCast(i)];
}

fn __x_index_str(s: []const u8, i: i64) XValue {
    if (i < 0 or i >= @as(i64, @intCast(s.len))) return .{ .str = "" };
    return .{ .char = s[@intCast(i)] };
}

fn __x_key_eq(a: XValue, b: XValue) bool {
    if (@intFromEnum(a) != @intFromEnum(b)) return false;
    return switch (a) {
        .int => a.int == b.int,
        .float => a.float == b.float,
        .bool => a.bool == b.bool,
        .str => std.mem.eql(u8, a.str, b.str),
        .char => a.char == b.char,
        .list => a.list == b.list,
        .map => a.map == b.map,
        .ptr => a.ptr == b.ptr,
        .unit => true,
    };
}

fn __x_map_new() XValue {
    const m = std.heap.page_allocator.create(XMap) catch __x_fail("out of memory\n");
    m.* = .{ .entries = .empty };
    return .{ .map = m };
}

fn __x_map_put(mv: XValue, k: XValue, v: XValue) void {
    if (mv != .map) return;
    for (mv.map.entries.items) |*e| {
        if (__x_key_eq(e.k, k)) {
            e.v = v;
            return;
        }
    }
    mv.map.entries.append(std.heap.page_allocator, .{ .k = k, .v = v }) catch __x_fail("out of memory\n");
}

fn __x_map_get(mv: XValue, k: XValue) XValue {
    if (mv != .map) return .{ .unit = {} };
    for (mv.map.entries.items) |e| {
        if (__x_key_eq(e.k, k)) return e.v;
    }
    return .{ .unit = {} };
}

fn __x_map_len(mv: XValue) i64 {
    return switch (mv) {
        .map => |m| @intCast(m.entries.items.len),
        else => 0,
    };
}

fn __x_index(lv: XValue, i: i64) XValue {
    return switch (lv) {
        .list => __x_list_get(lv, i),
        .str => |s| __x_index_str(s, i),
        .map => __x_map_get(lv, .{ .int = i }),
        else => .{ .int = 0 },
    };
}

"#;

/// Emits a whole XIR module as a self-contained Zig program text.
///
/// Functions with bodies are emitted in definition order; extern ops are
/// skipped (their callees are either special-cased inline or rejected).
/// When a `main` function exists, a `pub fn main` wrapper drives it through
/// the threaded stdout writer and propagates an integer result to the
/// process exit code.
///
/// # Errors
///
/// Returns [`EmitError`] for unstructurable regions and operations outside
/// the emitter subset.
pub fn emit_module(context: &mut Context, module: &Module) -> Result<String> {
    let defined: HashSet<String> = module
        .ops
        .iter()
        .filter(|op| !op.regions.is_empty())
        .filter_map(|op| attr_symbol(context, op, "sym").map(str::to_string))
        .collect();
    // Aggregate declarations (`x.core.struct`): index = runtime type_id.
    let mut decls: Vec<StructDecl> = Vec::new();
    for op in &module.ops {
        if op.regions.is_empty()
            && context.resolve(op.name.dialect) == Some(DIALECT_CORE)
            && context.resolve(op.name.op) == Some("struct")
        {
            if let Some(decl) = struct_decl(context, op) {
                decls.push(decl);
            }
        }
    }
    let mut out = String::from("// generated from XIR by x-codegen-zig\n");
    out.push_str(PREAMBLE);
    out.push_str(&append_ptr_fn(&decls));
    // Module-level mutable globals (`x.core.global` at module scope):
    // one Zig variable per global, initialized from the literal `init`
    // attribute (or a zero value when absent).
    let mut globals_decl: HashMap<String, (String, Type)> = HashMap::new();
    for op in &module.ops {
        let dialect = context.resolve(op.name.dialect).unwrap_or("");
        let op_name = context.resolve(op.name.op).unwrap_or("");
        if dialect != "x.core" || op_name != "global" {
            continue;
        }
        let Some(global) = attr_symbol(context, op, "name") else {
            continue;
        };
        let ty = match attr_value(context, op, "type") {
            Some(AttrValue::Type(type_id)) => context
                .types
                .get(*type_id)
                .map(|t| zig_type_of(context, t))
                .unwrap_or_else(|| "XValue".to_string()),
            _ => "XValue".to_string(),
        };
        let decl_ty: Type = match attr_value(context, op, "type") {
            Some(AttrValue::Type(type_id)) => {
                context.types.get(*type_id).cloned().unwrap_or(Type::Unit)
            }
            _ => Type::Unit,
        };
        if ty == "void" {
            continue;
        }
        let init = match attr_value(context, op, "init") {
            Some(AttrValue::Integer(number)) => number.to_string(),
            Some(AttrValue::Bool(flag)) => flag.to_string(),
            Some(AttrValue::Float(number)) => float_literal(*number),
            Some(AttrValue::String(text)) => format!("\"{}\"", escape_zig_string(text)),
            Some(AttrValue::Unit) | None => match ty.as_str() {
                "bool" => "false".to_string(),
                "[]const u8" => "\"\"".to_string(),
                "XValue" => "undefined".to_string(),
                _ if ty.starts_with('f') => "0.0".to_string(),
                _ => "0".to_string(),
            },
            Some(_) => {
                return Err(EmitError::UnsupportedOp(
                    "x.core.global (unsupported init)".to_string(),
                ));
            }
        };
        globals_decl.insert(global.to_string(), (ty.clone(), decl_ty));
        out.push_str(&format!("var {}: {} = {};\n", global_var(global), ty, init));
    }
    // Signatures with bodies: call sites adapt operands/results when the
    // caller's SSA types disagree with the callee's (lowering leaves some
    // call results `opaque unknown` while callees return concrete scalars).
    let mut signatures: HashMap<String, (Vec<String>, String)> = HashMap::new();
    for op in &module.ops {
        let Some(region) = op.regions.first() else {
            continue;
        };
        let Some(name) = attr_symbol(context, op, "sym") else {
            continue;
        };
        let params: Vec<String> = region
            .blocks
            .first()
            .map(|block| {
                block
                    .args
                    .iter()
                    .map(|&arg| zig_type(context, arg))
                    .collect()
            })
            .unwrap_or_default();
        let fn_globals = collect_globals(context, &region.blocks, &globals_decl);
        signatures.insert(
            name.to_string(),
            (params, fn_return_type(context, &region.blocks, &fn_globals)),
        );
    }
    let mut main_return: Option<String> = None;
    for op in &module.ops {
        let Some(name) = attr_symbol(context, op, "sym") else {
            continue;
        };
        let name = name.to_string();
        let Some(region) = op.regions.first() else {
            continue; // extern declaration; handled (or rejected) at calls
        };
        let flow = structure_region(context, region)?;
        if name == "main" {
            let main_globals = collect_globals(context, &region.blocks, &globals_decl);
            main_return = Some(fn_return_type(context, &region.blocks, &main_globals));
        }
        out.push_str(&emit_function(
            context,
            &name,
            region.blocks.as_slice(),
            &flow,
            &defined,
            &signatures,
            &decls,
            &globals_decl,
        )?);
        out.push('\n');
    }
    if let Some(return_type) = main_return {
        out.push_str("pub fn main() !void {\n");
        out.push_str("    __x_threaded = .init_single_threaded;\n");
        out.push_str("    defer __x_threaded.deinit();\n");
        out.push_str("    const __io = __x_threaded.io();\n");
        out.push_str("    var __buf: [8192]u8 = undefined;\n");
        out.push_str("    __x_writer = std.Io.File.stdout().writer(__io, &__buf);\n");
        match return_type.as_str() {
            "void" => {
                out.push_str("    __x_main();\n");
                out.push_str("    try __x_writer.interface.flush();\n");
            }
            "i64" => {
                out.push_str("    const __code = __x_main();\n");
                out.push_str("    try __x_writer.interface.flush();\n");
                // 与解释器及其余后端一致：main 的整数返回值即退出码
                //（Native/TS/Python 均直传），低 8 位截断。
                out.push_str("    if (__code != 0) std.process.exit(@as(u8, @truncate(@as(u64, @bitCast(__code)))));\n");
            }
            "XValue" => {
                out.push_str("    const __r = __x_main();\n");
                out.push_str("    try __x_writer.interface.flush();\n");
                out.push_str("    if (__r == .int and __r.int != 0) std.process.exit(@as(u8, @truncate(@as(u64, @bitCast(__r.int)))));\n");
            }
            _ => {
                out.push_str("    const __code: i64 = @intCast(__x_main());\n");
                out.push_str("    try __x_writer.interface.flush();\n");
                out.push_str("    if (__code != 0) std.process.exit(@as(u8, @truncate(@as(u64, @bitCast(__code)))));\n");
            }
        }
        out.push_str("}\n");
    }
    Ok(out)
}

/// [`x_codegen::Backend`] adapter for the Zig XIR emitter, so the driver
/// registry can select it like any other backend. Legalization is the
/// shared `x_xir` target pass (this emitter needs no `x.target` ops);
/// emission clones the context because structuring allocates slot values.
#[derive(Clone, Copy, Debug, Default)]
pub struct ZigXirBackend;

impl x_codegen::Backend for ZigXirBackend {
    type Config = ();

    fn capabilities(&self) -> x_codegen::BackendCapabilities {
        x_codegen::BackendCapabilities {
            tier: x_codegen::Tier::Tier1,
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
            primary: Some(x_codegen::Artifact::source("main.zig", &text)),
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
            feature: "linking (source backend; compile the output with `zig build-exe`)"
                .to_string(),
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

fn slot_name(slot: ValueId) -> String {
    format!("s{}", slot.raw())
}

fn value_name(value: ValueId) -> String {
    format!("v{}", value.raw())
}

/// Zig identifier for a user function name (keyword-safe). The XIR entry
/// point `main` is renamed to `__x_main` so it cannot collide with the
/// emitted `pub fn main` wrapper. Other functions get an `xfn.` prefix
/// inside the quoted identifier: X identifiers cannot contain `.`, so
/// the emitted name can never collide with preamble helpers or with
/// generated locals/params (Zig rejects any local that shadows a
/// container-level declaration, e.g. a user `f` vs the preamble's
/// `__x_print_float(f)` parameter).
fn fn_name(name: &str) -> String {
    if name == "main" {
        "__x_main".to_string()
    } else {
        format!(
            "@\"xfn.{}\"",
            name.replace('\\', "\\\\").replace('"', "\\\"")
        )
    }
}

fn type_of(context: &Context, value: ValueId) -> Option<Type> {
    context
        .value_type(value)
        .and_then(|ty| context.types.get(ty).cloned())
}

/// Zig type for an XIR value; unsupported shapes fall back to `XValue`
/// (their producing ops are rejected during emission anyway).
fn zig_type(context: &Context, value: ValueId) -> String {
    match type_of(context, value) {
        Some(ty) => zig_type_of(context, &ty),
        None => "XValue".to_string(),
    }
}

/// Zig type for an already-resolved XIR type (module-global declarations
/// carry their type in an attribute rather than on a value).
fn zig_type_of(context: &Context, ty: &Type) -> String {
    match ty {
        Type::Unit => "void".to_string(),
        Type::Bool => "bool".to_string(),
        Type::Int(bits) => {
            if *bits == 0 {
                "i64".to_string()
            } else {
                format!("i{bits}")
            }
        }
        Type::Float(bits) => {
            if *bits == 0 {
                "f64".to_string()
            } else {
                format!("f{bits}")
            }
        }
        Type::Opaque(sym) => {
            if context.resolve(*sym) == Some("string") {
                "[]const u8".to_string()
            } else {
                "XValue".to_string()
            }
        }
        _ => "XValue".to_string(),
    }
}

/// Zig variable for a module global referenced by name.
fn global_var(name: &str) -> String {
    let mut out = String::from("g_");
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    out
}

/// Module-global references inside one function: value -> variable
/// name and value -> declared Zig type. Threaded through emit_op so
/// global loads materialize with the declared type (the reference's
/// own XIR type is opaque-global, which would mislead adaptation).
struct Globals {
    refs: HashMap<ValueId, String>,
    tys: HashMap<ValueId, String>,
    /// Declared XIR type per global reference (the reference's own type
    /// is `opaque global`; aggregate field access needs the decl).
    decl_tys: HashMap<ValueId, Type>,
}

/// A parsed `x.core.struct` declaration: name, field names/types in
/// layout order, enum variant names (tag order, empty for
/// class/record). The index in the module's declaration list is the
/// runtime `type_id` carried by `XBox`.
struct StructDecl {
    name: String,
    field_names: Vec<String>,
    field_types: Vec<Type>,
    variants: Vec<String>,
}

/// Resolves a type-valued attribute by (uninterned) key name.
fn attr_type_id(context: &Context, op: &Operation, key: &str) -> Option<x_xir::TypeId> {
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

/// Parses one `x.core.struct` declaration op.
fn struct_decl(context: &Context, op: &Operation) -> Option<StructDecl> {
    let name = attr_symbol(context, op, "name")?.to_string();
    let fields_id = attr_type_id(context, op, "fields")?;
    let Type::Tuple(field_ids) = context.types.get(fields_id)?.clone() else {
        return None;
    };
    let field_types: Vec<Type> = field_ids
        .iter()
        .filter_map(|id| context.types.get(*id).cloned())
        .collect();
    Some(StructDecl {
        name,
        field_names: attr_string_array(context, op, "field_names"),
        field_types,
        variants: attr_string_array(context, op, "variants"),
    })
}

/// Declaration index (runtime `type_id`) behind a `*struct T` (or bare
/// `struct T`) type.
fn decl_index_of_type(context: &Context, decls: &[StructDecl], ty: &Type) -> Option<usize> {
    let ty = match ty {
        Type::Pointer(inner) => context.types.get(*inner)?,
        other => other,
    };
    if let Type::Struct { name, .. } = ty {
        let name = context.resolve(*name)?;
        decls.iter().position(|decl| decl.name == name)
    } else {
        None
    }
}

/// Field layout for a `field`/`set_field` base value: field index in
/// the declared layout plus the field's Zig type.
fn field_layout(
    context: &Context,
    decls: &[StructDecl],
    globals: &Globals,
    base: ValueId,
    field: &str,
) -> Result<(usize, String)> {
    // Global references carry `opaque global` as their own type; fall
    // back to the declared global type for the aggregate layout.
    let type_id = type_of(context, base)
        .as_ref()
        .and_then(|ty| decl_index_of_type(context, decls, ty))
        .or_else(|| {
            globals
                .decl_tys
                .get(&base)
                .and_then(|ty| decl_index_of_type(context, decls, ty))
        })
        .ok_or_else(|| EmitError::UnsupportedOp("field access on non-aggregate".to_string()))?;
    let decl = &decls[type_id];
    let index = decl
        .field_names
        .iter()
        .position(|field_name| field_name == field)
        .ok_or_else(|| {
            EmitError::UnsupportedOp(format!("unknown field `{field}` on `{}`", decl.name))
        })?;
    Ok((index, zig_type_of(context, &decl.field_types[index])))
}

/// Generated `__x_append_ptr`: per-declaration aggregate printing
/// (enums by variant name with payloads, class/record as
/// `Type{field: value}`), matching the interpreter's formats.
fn append_ptr_fn(decls: &[StructDecl]) -> String {
    let mut out = String::from(
        "fn __x_append_ptr(list: *std.ArrayList(u8), bx: *XBox) void {\n    const alloc = std.heap.page_allocator;\n    switch (bx.type_id) {\n",
    );
    for (index, decl) in decls.iter().enumerate() {
        out.push_str(&format!("        {index} => {{\n"));
        if decl.variants.is_empty() {
            out.push_str("            list.appendSlice(alloc, \"");
            out.push_str(&escape_zig_string(&decl.name));
            out.push_str("{\") catch {};\n");
            for (field_index, field_name) in decl.field_names.iter().enumerate() {
                let separator = if field_index == 0 { "" } else { ", " };
                out.push_str(&format!(
                    "            if (bx.fields.len > {field_index}) {{ list.appendSlice(alloc, \"{separator}\") catch {{}}; list.appendSlice(alloc, \"{}\") catch {{}}; list.appendSlice(alloc, \": \") catch {{}}; __x_fmt_append(list, bx.fields[{field_index}]); }}\n",
                    escape_zig_string(field_name)
                ));
            }
            out.push_str("            list.appendSlice(alloc, \"}\") catch {};\n");
        } else {
            let names: Vec<String> = decl
                .variants
                .iter()
                .map(|variant| format!("\"{}\"", escape_zig_string(variant)))
                .collect();
            out.push_str(&format!(
                "            const names = [_][]const u8{{ {} }};\n",
                names.join(", ")
            ));
            out.push_str(
                "            const tag = __x_as_int(bx.fields[0]);\n            const nm: []const u8 = if (tag >= 0 and tag < @as(i64, @intCast(names.len))) names[@intCast(tag)] else \"?\";\n",
            );
            out.push_str(&format!(
                "            list.appendSlice(alloc, \"{}.\") catch {{}};\n",
                escape_zig_string(&decl.name)
            ));
            out.push_str(
                "            list.appendSlice(alloc, nm) catch {};\n            var any_payload = false;\n            for (bx.fields[1..]) |f| {\n                if (f != .unit) {\n                    any_payload = true;\n                    break;\n                }\n            }\n            if (any_payload) {\n                list.appendSlice(alloc, \"(\") catch {};\n                var first = true;\n                for (bx.fields[1..]) |f| {\n                    if (f == .unit) continue;\n                    if (!first) list.appendSlice(alloc, \", \") catch {};\n                    first = false;\n                    __x_fmt_append(list, f);\n                }\n                list.appendSlice(alloc, \")\") catch {};\n            }\n",
            );
        }
        out.push_str("        },\n");
    }
    out.push_str("        else => list.appendSlice(alloc, \"<ptr>\") catch {},\n    }\n}\n");
    out
}

/// Effective Zig type of a value: a global reference's declared type
/// wins over its opaque-global XIR type.
fn eff_type(context: &Context, globals: &Globals, value: ValueId) -> String {
    globals
        .tys
        .get(&value)
        .cloned()
        .unwrap_or_else(|| zig_type(context, value))
}

fn eff_is_float(
    context: &Context,
    float_values: &HashSet<ValueId>,
    globals: &Globals,
    value: ValueId,
) -> bool {
    match globals.tys.get(&value) {
        Some(ty) => is_float_ty(ty),
        None => is_float(context, float_values, value),
    }
}

/// Collect in-function `x.core.global` references for one body.
fn collect_globals(
    context: &Context,
    blocks: &[Block],
    globals_decl: &HashMap<String, (String, Type)>,
) -> Globals {
    let mut globals = Globals {
        refs: HashMap::new(),
        tys: HashMap::new(),
        decl_tys: HashMap::new(),
    };
    for block in blocks {
        for op in &block.ops {
            let dialect = context.resolve(op.name.dialect).unwrap_or("");
            let op_name = context.resolve(op.name.op).unwrap_or("");
            if dialect == DIALECT_CORE && op_name == "global" {
                if let (Some(result), Some(global)) =
                    (op.results.first(), attr_symbol(context, op, "name"))
                {
                    if let Some((ty, decl_ty)) = globals_decl.get(global) {
                        globals.refs.insert(*result, global_var(global));
                        globals.tys.insert(*result, ty.clone());
                        globals.decl_tys.insert(*result, decl_ty.clone());
                    }
                }
            }
        }
    }
    globals
}

fn fn_return_type(context: &Context, blocks: &[Block], globals: &Globals) -> String {
    for block in blocks {
        if let Some(term) = &block.terminator {
            let name = context.resolve(term.name.op).unwrap_or("");
            if name == "ret" {
                return term
                    .operands
                    .first()
                    .map(|&value| eff_type(context, globals, value))
                    .unwrap_or_else(|| "void".to_string());
            }
        }
    }
    "void".to_string()
}

fn emit_function(
    context: &Context,
    name: &str,
    blocks: &[Block],
    flow: &StructuredFlow,
    defined: &HashSet<String>,
    signatures: &HashMap<String, (Vec<String>, String)>,
    decls: &[StructDecl],
    globals_decl: &HashMap<String, (String, Type)>,
) -> Result<String> {
    let mut arg_slots: HashMap<ValueId, String> = HashMap::new();
    let mut slot_arg: HashMap<ValueId, ValueId> = HashMap::new();
    for (block, state) in blocks.iter().zip(flow.states.iter()) {
        for (&arg, slot) in block.args.iter().zip(state.args.iter()) {
            arg_slots.insert(arg, slot_name(*slot));
            slot_arg.insert(*slot, arg);
        }
    }
    // `x.core.global` references: recorded for emit_op, which
    // materializes the load into the result variable (at the declared
    // type; see `eff_type`) and resolves stores to the module variable.
    let globals = collect_globals(context, blocks, globals_decl);
    let expr = |value: ValueId| -> String {
        arg_slots
            .get(&value)
            .cloned()
            .unwrap_or_else(|| value_name(value))
    };
    let float_values = compute_float_values(context, blocks, flow, &slot_arg);
    let return_type = fn_return_type(context, blocks, &globals);

    let params: Vec<String> = (0..flow.params.len())
        .map(|index| format!("a{index}: {}", zig_type(context, flow.params[index])))
        .collect();

    let mut out = String::new();
    out.push_str(&format!(
        "fn {}({}) {} {{\n",
        fn_name(name),
        params.join(", "),
        return_type
    ));
    for index in 0..flow.params.len() {
        out.push_str(&format!("    _ = &a{index};\n"));
    }

    // Declare every slot and SSA result (`undefined` init; the dispatch
    // transitions assign before use). `_ = &v;` discards keep Zig's
    // unused-variable errors away for values only a dropped op consumed.
    let mut declared: Vec<(String, String)> = Vec::new();
    for slot in flow.states.iter().flat_map(|state| state.args.iter()) {
        declared.push((slot_name(*slot), zig_type(context, *slot)));
    }
    for block in blocks {
        for op in &block.ops {
            for result in &op.results {
                declared.push((value_name(*result), eff_type(context, &globals, *result)));
            }
        }
    }
    declared.sort();
    declared.dedup();
    for (var, ty) in &declared {
        if ty != "void" {
            out.push_str(&format!("    var {var}: {ty} = undefined;\n"));
            out.push_str(&format!("    _ = &{var};\n"));
        }
    }
    for (index, slot) in flow.params.iter().enumerate() {
        if zig_type(context, *slot) != "void" {
            out.push_str(&format!("    {} = a{index};\n", slot_name(*slot)));
        }
    }
    // Prefer the relooper tree when the CFG shape is provable; fall
    // back to the dispatch state machine for the whole function.
    let tree_body = reloop_region(flow)
        .map(|tree| {
            emit_tree_program(
                context,
                blocks,
                &tree,
                &expr,
                &float_values,
                defined,
                signatures,
                decls,
                &return_type,
                &globals,
            )
        })
        .transpose()?
        .flatten();
    if let Some(body) = tree_body {
        out.push_str(&body);
        out.push_str("}\n");
        return Ok(out);
    }

    out.push_str("    var state: usize = undefined;\n");
    out.push_str("    state = 0;\n");
    out.push_str("    while (true) {\n");
    out.push_str("        switch (state) {\n");

    for (index, state) in flow.states.iter().enumerate() {
        out.push_str(&format!("            {index} => {{\n"));
        for op in &blocks[index].ops {
            emit_op(
                context,
                op,
                &expr,
                &float_values,
                defined,
                signatures,
                decls,
                &globals,
                &mut out,
            )?;
        }
        emit_transition(context, state, &expr, &return_type, &globals, &mut out)?;
        out.push_str("            },\n");
    }

    out.push_str("            else => unreachable,\n");
    out.push_str("        }\n");
    out.push_str("    }\n");
    out.push_str("}\n");
    Ok(out)
}

fn emit_transition(
    context: &Context,
    state: &x_xir::StructuredState,
    expr: &dyn Fn(ValueId) -> String,
    return_type: &str,
    globals: &Globals,
    out: &mut String,
) -> Result<()> {
    let assignments = |edge: &Edge, out: &mut String| {
        // Evaluate RHS into temps first (parallel phi semantics).
        let mut temps = Vec::with_capacity(edge.assignments.len());
        for (index, assignment) in edge.assignments.iter().enumerate() {
            let ty = eff_type(context, globals, assignment.value);
            if ty == "void" {
                continue;
            }
            let temp = format!("t{}_{}", state.block.raw(), index);
            out.push_str(&format!(
                "                const {temp}: {ty} = {};\n",
                expr(assignment.value)
            ));
            temps.push((assignment.slot, temp));
        }
        for (slot, temp) in temps {
            out.push_str(&format!("                {} = {temp};\n", slot_name(slot)));
        }
    };
    match &state.transition {
        Transition::Goto(edge) => {
            assignments(edge, out);
            out.push_str(&format!(
                "                state = {};\n",
                edge.target.index()
            ));
        }
        Transition::CondBranch {
            condition,
            then_edge,
            else_edge,
        } => {
            out.push_str(&format!("                if ({}) {{\n", expr(*condition)));
            assignments(then_edge, out);
            out.push_str(&format!(
                "                    state = {};\n",
                then_edge.target.index()
            ));
            out.push_str("                } else {\n");
            assignments(else_edge, out);
            out.push_str(&format!(
                "                    state = {};\n",
                else_edge.target.index()
            ));
            out.push_str("                }\n");
        }
        Transition::Switch {
            value,
            cases,
            default,
        } => {
            out.push_str(&format!("                switch ({}) {{\n", expr(*value)));
            for (label, edge) in cases {
                out.push_str(&format!("                    {label} => {{\n"));
                assignments(edge, out);
                out.push_str(&format!(
                    "                        state = {};\n",
                    edge.target.index()
                ));
                out.push_str("                    },\n");
            }
            out.push_str("                    else => {\n");
            assignments(default, out);
            out.push_str(&format!(
                "                        state = {};\n",
                default.target.index()
            ));
            out.push_str("                    },\n");
            out.push_str("                }\n");
        }
        Transition::Return { value } => match value {
            Some(value) if return_type != "void" => {
                out.push_str(&format!("                return {};\n", expr(*value)));
            }
            _ => out.push_str("                return;\n"),
        },
        Transition::Unreachable => {
            out.push_str("                __x_fail(\"unreachable\\n\");\n");
        }
    }
    Ok(())
}

// ─── Relooper-tree emission ─────────────────────────────────────────────
// When `reloop_region` proves the CFG reducible/structured, emit direct
// `if`/`while`/`switch` instead of the dispatch state machine. Shapes the
// tree walker cannot express return `None` and the caller falls back to
// dispatch for the whole function — never approximated.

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

/// How a node sequence ends: execution falls through to the next
/// sequence, or every path transfers control away (continue/break/
/// return/unreachable), making any trailing code dead.
#[derive(Clone, Copy, PartialEq, Eq)]
enum TreeEnd {
    Fallthrough,
    Terminated,
}

#[allow(clippy::too_many_arguments)]
fn emit_tree_program(
    context: &Context,
    blocks: &[Block],
    tree: &[Reloop],
    expr: &dyn Fn(ValueId) -> String,
    float_values: &HashSet<ValueId>,
    defined: &HashSet<String>,
    signatures: &HashMap<String, (Vec<String>, String)>,
    decls: &[StructDecl],
    return_type: &str,
    globals: &Globals,
) -> Result<Option<String>> {
    let mut out = String::new();
    let mut ctx = TreeCtx { temp_seq: 0 };
    let mut loops: Vec<LoopInfo> = Vec::new();
    let end = emit_tree_nodes(
        context,
        blocks,
        tree,
        &mut ctx,
        &mut loops,
        expr,
        float_values,
        defined,
        signatures,
        decls,
        globals,
        return_type,
        1,
        &mut out,
    )?;
    Ok(end.map(|_| out))
}

fn tree_indent(level: usize) -> String {
    "    ".repeat(level)
}

/// Classify an edge target against the enclosing loops (innermost last).
/// `None` means the dispatch fallback is required.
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
    defined: &HashSet<String>,
    signatures: &HashMap<String, (Vec<String>, String)>,
    decls: &[StructDecl],
    globals: &Globals,
    indent: usize,
    out: &mut String,
) -> Result<()> {
    let mut buf = String::new();
    for op in &blocks[block.index()].ops {
        emit_op(
            context,
            op,
            expr,
            float_values,
            defined,
            signatures,
            decls,
            globals,
            &mut buf,
        )?;
    }
    // emit_op prefixes each statement with 16 spaces; shift to tree indent.
    let pad = tree_indent(indent);
    for line in buf.lines() {
        let stripped = line.strip_prefix("                ").unwrap_or(line);
        out.push_str(&pad);
        out.push_str(stripped);
        out.push('\n');
    }
    Ok(())
}

#[allow(clippy::too_many_arguments)]
fn emit_tree_assignments(
    ctx: &mut TreeCtx,
    context: &Context,
    edge: &Edge,
    expr: &dyn Fn(ValueId) -> String,
    globals: &Globals,
    indent: usize,
    out: &mut String,
) {
    // Evaluate RHS into temps first (parallel phi semantics).
    let pad = tree_indent(indent);
    let seq = ctx.temp_seq;
    ctx.temp_seq += 1;
    let mut temps = Vec::with_capacity(edge.assignments.len());
    for (index, assignment) in edge.assignments.iter().enumerate() {
        let ty = eff_type(context, globals, assignment.value);
        if ty == "void" {
            continue;
        }
        let temp = format!("t{seq}_{index}");
        out.push_str(&format!(
            "{pad}const {temp}: {ty} = {};\n",
            expr(assignment.value)
        ));
        temps.push((assignment.slot, temp));
    }
    for (slot, temp) in temps {
        out.push_str(&format!("{pad}{} = {temp};\n", slot_name(slot)));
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
    defined: &HashSet<String>,
    signatures: &HashMap<String, (Vec<String>, String)>,
    decls: &[StructDecl],
    globals: &Globals,
    indent: usize,
    out: &mut String,
) -> Result<Option<EdgeControl>> {
    let Some(control) = edge_control(edge.target, loops, branch_nonempty) else {
        return Ok(None);
    };
    emit_tree_assignments(ctx, context, edge, expr, globals, indent, out);
    match control {
        EdgeControl::Fallthrough => {}
        EdgeControl::BreakLoop { depth } => {
            out.push_str(&format!(
                "{}break :{};\n",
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
                defined,
                signatures,
                decls,
                globals,
                indent,
                out,
            )?;
            out.push_str(&format!(
                "{}continue :{};\n",
                tree_indent(indent),
                loops[depth].label
            ));
        }
    }
    Ok(Some(control))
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
    defined: &HashSet<String>,
    signatures: &HashMap<String, (Vec<String>, String)>,
    decls: &[StructDecl],
    globals: &Globals,
    return_type: &str,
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
                    defined,
                    signatures,
                    decls,
                    globals,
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
                    defined,
                    signatures,
                    decls,
                    globals,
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
                    defined,
                    signatures,
                    decls,
                    globals,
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
                    defined,
                    signatures,
                    decls,
                    globals,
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
                    defined,
                    signatures,
                    decls,
                    globals,
                    return_type,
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
                    defined,
                    signatures,
                    decls,
                    globals,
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
                    defined,
                    signatures,
                    decls,
                    globals,
                    return_type,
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
                let label = format!("L{}", header.raw());
                emit_tree_ops(
                    context,
                    blocks,
                    *header,
                    expr,
                    float_values,
                    defined,
                    signatures,
                    decls,
                    globals,
                    indent,
                    out,
                )?;
                out.push_str(&format!("{pad}{label}: while ({}) {{\n", expr(*condition)));
                // Body entry assignments (fallthrough into the body).
                emit_tree_assignments(ctx, context, body_edge, expr, globals, indent + 1, out);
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
                    defined,
                    signatures,
                    decls,
                    globals,
                    return_type,
                    indent + 1,
                    out,
                )? {
                    Some(end) => end,
                    None => return Ok(None),
                };
                loops.pop();
                // Re-evaluate the header at the bottom (rotated loop);
                // `continue`s ran the header ops themselves, so they
                // never double-run it. When every path through the body
                // already transferred control, the trailing copy is dead.
                if body_end == TreeEnd::Fallthrough {
                    emit_tree_ops(
                        context,
                        blocks,
                        *header,
                        expr,
                        float_values,
                        defined,
                        signatures,
                        decls,
                        globals,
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
                    defined,
                    signatures,
                    decls,
                    globals,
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
                    defined,
                    signatures,
                    decls,
                    globals,
                    indent,
                    out,
                )?;
                out.push_str(&format!("{}switch ({}) {{\n", pad, expr(*value)));
                let mut all: Vec<(String, &Edge, &Vec<Reloop>)> = cases
                    .iter()
                    .map(|(label, edge, branch)| (label.to_string(), edge, branch))
                    .collect();
                all.push(("else".to_string(), &default.0, &default.1));
                let mut all_terminated = true;
                for (head, edge, branch) in &all {
                    out.push_str(&format!("{}{head} => {{\n", tree_indent(indent + 1)));
                    let control = match emit_tree_edge(
                        context,
                        blocks,
                        ctx,
                        loops,
                        edge,
                        !branch.is_empty(),
                        expr,
                        float_values,
                        defined,
                        signatures,
                        decls,
                        globals,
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
                        defined,
                        signatures,
                        decls,
                        globals,
                        return_type,
                        indent + 2,
                        out,
                    )? {
                        Some(end) => end,
                        None => return Ok(None),
                    };
                    if control != EdgeControl::Fallthrough || branch_end != TreeEnd::Terminated {
                        all_terminated = false;
                    }
                    out.push_str(&format!("{}}},\n", tree_indent(indent + 1)));
                }
                out.push_str(&format!("{pad}}}\n"));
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
                    defined,
                    signatures,
                    decls,
                    globals,
                    indent,
                    out,
                )?;
                match value {
                    Some(value) if return_type != "void" => {
                        out.push_str(&format!("{}return {};\n", pad, expr(*value)));
                    }
                    _ => out.push_str(&format!("{pad}return;\n")),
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
                    defined,
                    signatures,
                    decls,
                    globals,
                    indent,
                    out,
                )?;
                out.push_str(&format!("{}__x_fail(\"unreachable\\n\");\n", pad));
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

/// Operand expression for a binary numeric op, promoting an integer side to
/// `f64` when the other side is a float (Zig has no implicit mixing).
fn numeric_operand(
    context: &Context,
    float_values: &HashSet<ValueId>,
    globals: &Globals,
    op: &Operation,
    index: usize,
    expr: &dyn Fn(ValueId) -> String,
) -> String {
    let value = op.operands[index];
    let raw = expr(value);
    let other = op.operands[1 - index];
    let self_float = eff_is_float(context, float_values, globals, value);
    let other_float = eff_is_float(context, float_values, globals, other);
    if other_float && !self_float {
        if matches!(type_of(context, value), Some(Type::Int(_)))
            || is_int_ty(&eff_type(context, globals, value))
        {
            return format!("@as(f64, @floatFromInt({raw}))");
        }
    }
    raw
}

fn emit_op(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    float_values: &HashSet<ValueId>,
    defined: &HashSet<String>,
    signatures: &HashMap<String, (Vec<String>, String)>,
    decls: &[StructDecl],
    globals: &Globals,
    out: &mut String,
) -> Result<()> {
    let dialect = context.resolve(op.name.dialect).unwrap_or("");
    let name = context.resolve(op.name.op).unwrap_or("");
    if dialect == "x.mir" && name == "drop" {
        return Ok(());
    }
    if dialect == "x.mir" && name == "dup" {
        // Perceus dup: Zig values copy natively (list/map payloads are
        // pointers, matching the interpreter's shared-handle semantics).
        if let Some(result) = op.results.first() {
            if zig_type(context, *result) != "void" {
                let args = operands(op, 1, expr)?;
                out.push_str(&format!(
                    "                {} = {};\n",
                    value_name(*result),
                    args[0]
                ));
            }
        }
        return Ok(());
    }
    if dialect == "x.rc" && name == "alloc" {
        // Heap aggregate: zero-filled `XBox` (all fields unit) wrapped
        // as an XValue; `type_id` indexes the declaration order.
        let result = op
            .results
            .first()
            .copied()
            .ok_or_else(|| EmitError::OperandCount {
                op: "x.rc.alloc".to_string(),
                expected: 1,
            })?;
        let type_id = attr_type_id(context, op, "type")
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing type)".to_string()))?;
        let ty = context
            .types
            .get(type_id)
            .cloned()
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (unknown type)".to_string()))?;
        let index = decl_index_of_type(context, decls, &ty).ok_or_else(|| {
            EmitError::UnsupportedOp("x.rc.alloc (not a declared struct)".to_string())
        })?;
        out.push_str(&format!(
            "                {} = __x_from_ptr(__x_alloc({}, {}));\n",
            value_name(result),
            index,
            decls[index].field_names.len()
        ));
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
            // A scalar literal stored into an `opaque unknown` result
            // (declared `XValue`) must be boxed: comptime literals do
            // not coerce into the tagged union.
            let wrap = op
                .results
                .first()
                .is_some_and(|&result| eff_type(context, globals, result) == "XValue");
            let literal = match attr_value(context, op, "value") {
                Some(AttrValue::Integer(number)) => {
                    if wrap {
                        format!("__x_from_int({number})")
                    } else {
                        number.to_string()
                    }
                }
                Some(AttrValue::Bool(flag)) => {
                    if wrap {
                        format!("__x_from_bool({flag})")
                    } else {
                        flag.to_string()
                    }
                }
                Some(AttrValue::Float(number)) => {
                    if wrap {
                        format!("__x_from_float({})", float_literal(*number))
                    } else {
                        float_literal(*number)
                    }
                }
                Some(AttrValue::String(text)) => {
                    let quoted = format!("\"{}\"", escape_zig_string(text));
                    if wrap {
                        format!("__x_from_str({quoted})")
                    } else {
                        quoted
                    }
                }
                Some(AttrValue::Unit) => return Ok(()),
                _ => {
                    return Err(EmitError::UnsupportedOp(
                        "x.core.const (unsupported value)".to_string(),
                    ));
                }
            };
            format!("{target}{literal};")
        }
        "assign" => {
            // A unit-typed copy has no declaration to assign to (void
            // values are skipped at declaration time) and no effect.
            if let Some(result) = op.results.first() {
                if zig_type(context, *result) == "void" {
                    return Ok(());
                }
            }
            let args = operands(op, 1, expr)?;
            format!("{target}{};", args[0])
        }
        "global" => {
            let result = op
                .results
                .first()
                .copied()
                .ok_or_else(|| EmitError::OperandCount {
                    op: "x.core.global".to_string(),
                    expected: 1,
                })?;
            let var = globals.refs.get(&result).ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.global (undeclared global)".to_string())
            })?;
            // Materialize at the declared type: the result variable is
            // declared with `eff_type`, so consumers read it directly.
            format!("{target}{var};")
        }
        "store" => {
            let reference =
                op.operands
                    .first()
                    .copied()
                    .ok_or_else(|| EmitError::OperandCount {
                        op: "x.core.store".to_string(),
                        expected: 2,
                    })?;
            let var = globals.refs.get(&reference).ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.store (non-global target)".to_string())
            })?;
            let decl_ty = globals.tys.get(&reference).cloned().unwrap_or_default();
            let args = operands(op, 2, expr)?;
            let value_ty = eff_type(context, globals, op.operands[1]);
            format!("{var} = {};", adapt(args[1].clone(), &value_ty, &decl_ty))
        }
        "set_field" => {
            let args = operands(op, 2, expr)?;
            let base = op
                .operands
                .first()
                .copied()
                .ok_or_else(|| EmitError::OperandCount {
                    op: "x.core.set_field".to_string(),
                    expected: 2,
                })?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.set_field (missing field)".to_string())
            })?;
            let (index, _) = field_layout(context, decls, globals, base, field)?;
            let value_ty = eff_type(context, globals, op.operands[1]);
            // Field slots always store XValue; reads adapt back out.
            let stored = adapt(args[1].clone(), &value_ty, "XValue");
            let ptr_expr = if eff_type(context, globals, base) == "XValue" {
                format!("__x_as_ptr({})", args[0])
            } else {
                args[0].clone()
            };
            format!("{target}{ptr_expr}.fields[{index}] = {stored};")
        }
        "field" => {
            let args = operands(op, 1, expr)?;
            let base = op
                .operands
                .first()
                .copied()
                .ok_or_else(|| EmitError::OperandCount {
                    op: "x.core.field".to_string(),
                    expected: 1,
                })?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.field (missing field)".to_string())
            })?;
            let (index, _) = field_layout(context, decls, globals, base, field)?;
            let read = if eff_type(context, globals, base) == "XValue" {
                format!("__x_as_ptr({}).fields[{index}]", args[0])
            } else {
                format!("{}.fields[{index}]", args[0])
            };
            let result_ty = op
                .results
                .first()
                .map(|&v| eff_type(context, globals, v))
                .unwrap_or_else(|| "XValue".to_string());
            format!("{target}{};", adapt(read, "XValue", &result_ty))
        }
        "add" | "sub" | "mul" => {
            let _ = operands(op, 2, expr)?;
            let operator = match name {
                "add" => "+",
                "sub" => "-",
                _ => "*",
            };
            let left = numeric_operand(context, float_values, globals, op, 0, expr);
            let right = numeric_operand(context, float_values, globals, op, 1, expr);
            // `opaque unknown` 操作数（未标注参数/闭包捕获）以 XValue 流动：
            // 按结果类型拆箱（div/rem 臂同款）。
            let result_ty = op
                .results
                .first()
                .map(|&v| eff_type(context, globals, v))
                .unwrap_or_else(|| "XValue".to_string());
            let adapt_operand = |index: usize, raw: String| -> String {
                if eff_type(context, globals, op.operands[index]) == "XValue"
                    && result_ty != "XValue"
                {
                    adapt(raw, "XValue", &result_ty)
                } else {
                    raw
                }
            };
            let left = adapt_operand(0, left);
            let right = adapt_operand(1, right);
            // 结果槽为 f64 而操作数均为整型（下方 MIR 按声明返回类型
            // 标宽）时：先在整型域精确运算，再转换，与执行器一致。
            let int_operands =
                (0..2).all(|i| is_int_ty(&eff_type(context, globals, op.operands[i])));
            if int_operands && is_float_ty(&result_ty) {
                format!("{target}@as(f64, @floatFromInt(({left} {operator} {right})));")
            } else {
                format!("{target}({left} {operator} {right});")
            }
        }
        "bitand" => {
            let args = operands(op, 2, expr)?;
            format!("{target}({} & {});", args[0], args[1])
        }
        "bitor" => {
            let args = operands(op, 2, expr)?;
            format!("{target}({} | {});", args[0], args[1])
        }
        "xor" => {
            let args = operands(op, 2, expr)?;
            format!("{target}({} ^ {});", args[0], args[1])
        }
        "shl" | "shr" => {
            let args = operands(op, 2, expr)?;
            let operator = if name == "shl" { "<<" } else { ">>" };
            format!(
                "{target}({} {operator} @as(u6, @intCast({} & 63)));",
                args[0], args[1]
            )
        }
        "div" => {
            let args = operands(op, 2, expr)?;
            if eff_is_float(context, float_values, globals, op.operands[1]) {
                let left = numeric_operand(context, float_values, globals, op, 0, expr);
                let right = numeric_operand(context, float_values, globals, op, 1, expr);
                format!("{target}({left} / {right});")
            } else {
                // Operands may be `opaque unknown`-typed (XValue):
                // unbox to i64 for the truncating division.
                let left = adapt(
                    args[0].clone(),
                    &eff_type(context, globals, op.operands[0]),
                    "i64",
                );
                let right = adapt(
                    args[1].clone(),
                    &eff_type(context, globals, op.operands[1]),
                    "i64",
                );
                let result_ty = op
                    .results
                    .first()
                    .map(|&v| eff_type(context, globals, v))
                    .unwrap_or_else(|| "XValue".to_string());
                let computed = if is_float_ty(&result_ty) {
                    format!("@as(f64, @floatFromInt(@divTrunc({left}, {right})))")
                } else {
                    format!("@divTrunc({left}, {right})")
                };
                format!(
                    "if ({right} == 0) __x_fail(\"division by zero\\n\");\n                {target}{computed};"
                )
            }
        }
        "rem" => {
            let args = operands(op, 2, expr)?;
            if eff_is_float(context, float_values, globals, op.operands[1]) {
                let left = numeric_operand(context, float_values, globals, op, 0, expr);
                let right = numeric_operand(context, float_values, globals, op, 1, expr);
                format!("{target}({left} % {right});")
            } else {
                let left = adapt(
                    args[0].clone(),
                    &eff_type(context, globals, op.operands[0]),
                    "i64",
                );
                let right = adapt(
                    args[1].clone(),
                    &eff_type(context, globals, op.operands[1]),
                    "i64",
                );
                let result_ty = op
                    .results
                    .first()
                    .map(|&v| eff_type(context, globals, v))
                    .unwrap_or_else(|| "XValue".to_string());
                let computed = if is_float_ty(&result_ty) {
                    format!("@as(f64, @floatFromInt(@rem({left}, {right})))")
                } else {
                    format!("@rem({left}, {right})")
                };
                format!(
                    "if ({right} == 0) __x_fail(\"modulo by zero\\n\");\n                {target}{computed};"
                )
            }
        }
        "and" => {
            let args = operands(op, 2, expr)?;
            format!("{target}({} and {});", args[0], args[1])
        }
        "or" => {
            let args = operands(op, 2, expr)?;
            format!("{target}({} or {});", args[0], args[1])
        }
        "cmp" => emit_cmp(context, op, expr, float_values, globals, &target)?,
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
            let joined = args.join(", ");
            let intrinsic = match name {
                "sqrt" => format!("@sqrt({joined})"),
                "floor" => format!("@floor({joined})"),
                "ceil" => format!("@ceil({joined})"),
                "pow" => format!("std.math.pow(f64, {joined})"),
                _ => format!("@abs({joined})"),
            };
            format!("{target}{intrinsic};")
        }
        "cast" | "trunc8" | "trunc16" | "trunc32" => {
            // `trunc*` is the selected form of cast (legalize::select_target_casts);
            // it keeps the `to` type attribute, so the cast body applies as-is.
            if name != "cast" && !is_target {
                return Err(EmitError::UnsupportedOp(format!("x.core.{name}")));
            }
            let args = operands(op, 1, expr)?;
            let to_ty = match attr_value(context, op, "to") {
                Some(AttrValue::Type(type_id)) => context
                    .types
                    .get(*type_id)
                    .map(|t| zig_type_of(context, t))
                    .unwrap_or_default(),
                _ => {
                    return Err(EmitError::UnsupportedOp(
                        "x.core.cast (missing target type)".to_string(),
                    ));
                }
            };
            if to_ty.is_empty() {
                return Err(EmitError::UnsupportedOp(
                    "x.core.cast (unsupported target type)".to_string(),
                ));
            }
            let from_ty = op
                .operands
                .first()
                .map(|&v| eff_type(context, globals, v))
                .unwrap_or_else(|| "i64".to_string());
            // Narrowing integer casts wrap (executor semantics);
            // adapt's @intCast would trap on overflow.
            let converted = if is_int_ty(&from_ty) && is_int_ty(&to_ty) {
                let from_bits: u32 = from_ty[1..].parse().unwrap_or(64);
                let to_bits: u32 = to_ty[1..].parse().unwrap_or(64);
                if to_bits < from_bits {
                    format!("@as({to_ty}, @truncate({}))", args[0])
                } else {
                    adapt(args[0].clone(), &from_ty, &to_ty)
                }
            } else {
                adapt(args[0].clone(), &from_ty, &to_ty)
            };
            format!("{target}{converted};")
        }
        "call" => emit_call(
            context,
            op,
            expr,
            &target,
            float_values,
            defined,
            signatures,
            decls,
            globals,
        )?,
        other => return Err(EmitError::UnsupportedOp(format!("x.core.{other}"))),
    };
    out.push_str(&format!("                {statement}\n"));
    Ok(())
}

fn emit_cmp(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    float_values: &HashSet<ValueId>,
    globals: &Globals,
    target: &str,
) -> Result<String> {
    let args = operands(op, 2, expr)?;
    let predicate = attr_symbol(context, op, "predicate").unwrap_or("eq");
    if !matches!(predicate, "eq" | "ne" | "lt" | "le" | "gt" | "ge") {
        return Err(EmitError::UnsupportedOp(format!("x.core.cmp {predicate}")));
    }
    let left_v = op.operands[0];
    let right_v = op.operands[1];
    if eff_type(context, globals, left_v) == "[]const u8"
        && eff_type(context, globals, right_v) == "[]const u8"
    {
        let call = match predicate {
            "eq" => format!("std.mem.eql(u8, {}, {})", args[0], args[1]),
            "ne" => format!("!std.mem.eql(u8, {}, {})", args[0], args[1]),
            "lt" => format!("std.mem.order(u8, {}, {}) == .lt", args[0], args[1]),
            "le" => format!("std.mem.order(u8, {}, {}) != .gt", args[0], args[1]),
            "gt" => format!("std.mem.order(u8, {}, {}) == .gt", args[0], args[1]),
            _ => format!("std.mem.order(u8, {}, {}) != .lt", args[0], args[1]),
        };
        return Ok(format!("{target}({call});"));
    }
    if eff_type(context, globals, left_v) == "XValue"
        && eff_type(context, globals, right_v) == "XValue"
    {
        let operator = match predicate {
            "eq" => "== 0",
            "ne" => "!= 0",
            "lt" => "< 0",
            "le" => "<= 0",
            "gt" => "> 0",
            _ => ">= 0",
        };
        return Ok(format!(
            "{target}(__x_value_cmp({}, {}) {operator});",
            args[0], args[1]
        ));
    }
    let _ = float_values;
    let operator = match predicate {
        "eq" => "==",
        "ne" => "!=",
        "lt" => "<",
        "le" => "<=",
        "gt" => ">",
        _ => ">=",
    };
    Ok(format!("{target}({} {operator} {});", args[0], args[1]))
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Class {
    Void,
    Bool,
    Int,
    Float,
    Str,
    XValue,
}

fn classify(
    context: &Context,
    float_values: &HashSet<ValueId>,
    globals: &Globals,
    value: ValueId,
) -> Class {
    if let Some(ty) = globals.tys.get(&value) {
        return match ty.as_str() {
            "void" => Class::Void,
            "bool" => Class::Bool,
            "[]const u8" => Class::Str,
            "XValue" => Class::XValue,
            _ if is_float_ty(ty) => Class::Float,
            _ if is_int_ty(ty) => Class::Int,
            _ => Class::XValue,
        };
    }
    match type_of(context, value) {
        Some(Type::Unit) => Class::Void,
        Some(Type::Bool) => Class::Bool,
        Some(Type::Int(_)) => Class::Int,
        Some(Type::Float(_)) => Class::Float,
        Some(Type::Opaque(sym)) if context.resolve(sym) == Some("string") => Class::Str,
        Some(Type::Struct { .. }) => Class::XValue,
        _ => {
            if float_values.contains(&value) {
                Class::Float
            } else {
                Class::XValue
            }
        }
    }
}

/// Expression wrapping `value` into an `XValue` of the given class.
fn wrap_value(
    context: &Context,
    float_values: &HashSet<ValueId>,
    globals: &Globals,
    value: ValueId,
    expr: &dyn Fn(ValueId) -> String,
) -> String {
    let raw = expr(value);
    match classify(context, float_values, globals, value) {
        Class::Float => format!("__x_from_float({raw})"),
        Class::Int => match type_of(context, value) {
            Some(Type::Int(64)) | Some(Type::Int(0)) => format!("__x_from_int({raw})"),
            _ => format!("__x_from_int(@as(i64, @intCast({raw})))"),
        },
        Class::Bool => format!("__x_from_bool({raw})"),
        Class::Str => format!("__x_from_str({raw})"),
        Class::XValue => raw,
        Class::Void => ".{ .unit = {} }".to_string(),
    }
}

fn is_int_ty(ty: &str) -> bool {
    let rest = ty.strip_prefix(['i', 'u']).unwrap_or("");
    !rest.is_empty() && rest.bytes().all(|b| b.is_ascii_digit())
}

fn is_float_ty(ty: &str) -> bool {
    ty.starts_with('f') && ty[1..].bytes().all(|b| b.is_ascii_digit()) && ty.len() > 1
}

/// Adapts an emitted expression from one Zig type to another at call
/// boundaries, where SSA types and callee signatures may disagree
/// (`opaque unknown` results vs concrete scalar returns).
fn adapt(raw: String, from: &str, to: &str) -> String {
    if from == to {
        return raw;
    }
    if to == "XValue" {
        if is_int_ty(from) {
            return if from == "i64" {
                format!("__x_from_int({raw})")
            } else {
                format!("__x_from_int(@as(i64, @intCast({raw})))")
            };
        }
        if is_float_ty(from) {
            return format!("__x_from_float({raw})");
        }
        if from == "bool" {
            return format!("__x_from_bool({raw})");
        }
        if from == "[]const u8" {
            return format!("__x_from_str({raw})");
        }
        return raw;
    }
    if from == "XValue" {
        if is_int_ty(to) {
            return if to == "i64" {
                format!("__x_as_int({raw})")
            } else {
                format!("@as({to}, __x_as_int({raw}))")
            };
        }
        if is_float_ty(to) {
            let converted = format!("__x_as_float({raw})");
            return if to == "f64" {
                converted
            } else {
                format!("@as({to}, {converted})")
            };
        }
        if to == "bool" {
            return format!("__x_as_bool({raw})");
        }
        if to == "[]const u8" {
            return format!("__x_as_str({raw})");
        }
        return raw;
    }
    if is_int_ty(to) && is_int_ty(from) {
        if from == "u64" && to == "i64" {
            return format!("@as(i64, @bitCast({raw}))");
        }
        return format!("@as({to}, @intCast({raw}))");
    }
    if is_int_ty(to) && is_float_ty(from) {
        return format!("@as({to}, @intFromFloat({raw}))");
    }
    if is_float_ty(to) && is_int_ty(from) {
        return format!("@as({to}, @floatFromInt({raw}))");
    }
    if to == "bool" && is_int_ty(from) {
        return format!("{raw} != 0");
    }
    if is_int_ty(to) && from == "bool" {
        return format!("@as({to}, @intFromBool({raw}))");
    }
    // float<->float and other widenings coerce implicitly in Zig.
    raw
}

/// 间接调用（闭包）：首操作数是 `__Closure…` 结构体值（XValue 携带
/// `*XBox`），按 `type_id`（声明序）switch 到同名提升函数，实参 =
/// `[闭包自身, 捕获字段…, 显式实参…]`，逐参按签名适配。
fn emit_indirect_call(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    target: &str,
    decls: &[StructDecl],
    signatures: &HashMap<String, (Vec<String>, String)>,
    globals: &Globals,
) -> Result<String> {
    let (callee_v, explicit) = op.operands.split_first().ok_or(EmitError::OperandCount {
        op: "x.core.call (indirect)".to_string(),
        expected: 1,
    })?;
    let callee_v = *callee_v;
    let callee_expr = expr(callee_v);
    let callee_ty = eff_type(context, globals, callee_v);
    let box_expr = if callee_ty == "XValue" {
        format!("__x_as_ptr({callee_expr})")
    } else {
        callee_expr.clone()
    };
    let result_ty = op
        .results
        .first()
        .map(|&v| eff_type(context, globals, v))
        .unwrap_or_else(|| "XValue".to_string());
    let render_call = |decl: &StructDecl, params: &[String]| -> String {
        let ncaps = decl.field_names.len().saturating_sub(1);
        let mut call_args: Vec<String> = Vec::new();
        if let Some(p0) = params.first() {
            call_args.push(adapt(callee_expr.clone(), &callee_ty, p0));
        }
        for i in 0..ncaps {
            let pty = params.get(1 + i).map(String::as_str).unwrap_or("XValue");
            call_args.push(adapt(
                format!("{box_expr}.fields[{}]", i + 1),
                "XValue",
                pty,
            ));
        }
        for (j, &arg_v) in explicit.iter().enumerate() {
            let raw = expr(arg_v);
            call_args.push(match params.get(1 + ncaps + j) {
                Some(pty) => adapt(raw, &eff_type(context, globals, arg_v), pty),
                None => raw,
            });
        }
        format!("{}({})", fn_name(&decl.name), call_args.join(", "))
    };

    // A callee whose XIR type names a closure struct has exactly one possible
    // target: call its lifted function directly. The runtime switch below
    // exists only for genuinely dynamic callees (e.g. a function-typed
    // parameter); dispatching statically-typed closures through it would mix
    // arms with different return types into one expression.
    let static_closure = context
        .value_type(callee_v)
        .and_then(|id| context.types.get(id))
        .and_then(|ty| {
            let ty = match ty {
                Type::Pointer(inner) => context.types.get(*inner)?,
                other => other,
            };
            match ty {
                Type::Struct { name, .. } => context.resolve(*name),
                _ => None,
            }
        })
        .filter(|name| name.starts_with("__Closure"));
    if let Some(name) = static_closure {
        if let Some(decl) = decls.iter().find(|decl| decl.name == name) {
            if let Some((params, ret)) = signatures.get(name) {
                let ncaps = decl.field_names.len().saturating_sub(1);
                if params.len().saturating_sub(1 + ncaps) == explicit.len() {
                    let call = render_call(decl, params);
                    return Ok(if target.is_empty() {
                        format!("_ = {call};")
                    } else {
                        format!("{target}{};", adapt(call, ret, &result_ty))
                    });
                }
            }
        }
    }

    let mut arms = String::new();
    let mut any = false;
    for (tid, decl) in decls.iter().enumerate() {
        if !decl.name.starts_with("__Closure") {
            continue;
        }
        let Some((params, ret)) = signatures.get(&decl.name) else {
            continue;
        };
        let ncaps = decl.field_names.len().saturating_sub(1);
        // Only closures with the call site's explicit arity can be the actual
        // callee: a closure type fixes its number of parameters, and the type
        // checker rejects calling it with any other count. Emitting the other
        // arms would pass the wrong number of arguments to their lifted
        // functions, which Zig rejects at compile time (`expected N
        // argument(s), found M`).
        if params.len().saturating_sub(1 + ncaps) != explicit.len() {
            continue;
        }
        any = true;
        let call = render_call(decl, params);
        if target.is_empty() {
            arms.push_str(&format!("{tid} => {{ _ = {call}; }},\n"));
        } else {
            arms.push_str(&format!("{tid} => {},\n", adapt(call, ret, &result_ty)));
        }
    }
    if !any {
        return Err(EmitError::UnsupportedCallee("indirect call".to_string()));
    }
    Ok(format!(
        "{target}switch ({box_expr}.type_id) {{\n{arms}else => unreachable,\n}};"
    ))
}

fn emit_call(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    target: &str,
    float_values: &HashSet<ValueId>,
    defined: &HashSet<String>,
    signatures: &HashMap<String, (Vec<String>, String)>,
    decls: &[StructDecl],
    globals: &Globals,
) -> Result<String> {
    let Some(callee) = attr_symbol(context, op, "callee") else {
        return emit_indirect_call(context, op, expr, target, decls, signatures, globals);
    };
    let callee = callee.to_string();
    let args: Vec<String> = op.operands.iter().map(|&value| expr(value)).collect();
    let joined = args.join(", ");
    let first_raw = args
        .first()
        .cloned()
        .unwrap_or_else(|| "undefined".to_string());
    let xv_arg = |index: usize| -> String {
        op.operands
            .get(index)
            .map(|&v| adapt(expr(v), &eff_type(context, globals, v), "XValue"))
            .unwrap_or_else(|| ".{ .unit = {} }".to_string())
    };
    let i64_arg = |index: usize| -> String {
        op.operands
            .get(index)
            .map(|&v| adapt(expr(v), &eff_type(context, globals, v), "i64"))
            .unwrap_or_else(|| "0".to_string())
    };
    let result_ty = |fallback: &str| -> String {
        op.results
            .first()
            .map(|&v| eff_type(context, globals, v))
            .unwrap_or_else(|| fallback.to_string())
    };
    Ok(match callee.as_str() {
        "x_from_ptr" | "x_from_ptr_owned" | "x_as_ptr" => {
            // Aggregates travel XValue-wrapped (`.ptr` payload) and
            // *struct-typed values share that representation, so both
            // boxing directions are the identity on operands. The owned
            // form (enum payload ownership transfer) is the same identity
            // here: heap blocks are never freed in this subset.
            format!("{target}{first_raw};")
        }
        "x_from_int" => {
            let value = op.operands.first().copied();
            if value.map(|v| eff_type(context, globals, v)) == Some("XValue".to_string()) {
                format!("{target}{first_raw};")
            } else {
                let cast = match value.and_then(|v| type_of(context, v)) {
                    Some(Type::Int(64)) | Some(Type::Int(0)) | None => first_raw.clone(),
                    _ => format!("@as(i64, @intCast({first_raw}))"),
                };
                format!("{target}__x_from_int({cast});")
            }
        }
        "x_from_float" | "x_from_double" | "x_from_bool" | "x_from_str" => {
            let value = op.operands.first().copied();
            if value.map(|v| eff_type(context, globals, v)) == Some("XValue".to_string()) {
                format!("{target}{first_raw};")
            } else {
                let helper = match callee.as_str() {
                    "x_from_float" | "x_from_double" => "__x_from_float",
                    "x_from_bool" => "__x_from_bool",
                    _ => "__x_from_str",
                };
                format!("{target}{helper}({first_raw});")
            }
        }
        "x_print" => {
            let wrapped = op
                .operands
                .first()
                .map(|&v| wrap_value(context, float_values, globals, v, expr))
                .unwrap_or_else(|| ".{ .unit = {} }".to_string());
            format!("__x_print_value({wrapped});")
        }
        "puts" => {
            let value = op.operands.first().copied();
            let wrapped = match value {
                Some(v) if classify(context, float_values, globals, v) == Class::XValue => {
                    first_raw.clone()
                }
                Some(v) => wrap_value(context, float_values, globals, v, expr),
                None => ".{ .unit = {} }".to_string(),
            };
            format!("__x_print_value({wrapped});")
        }
        "x_str_concat" => format!("{target}__x_str_concat({joined});"),
        "strlen" => {
            let len_expr = match op
                .operands
                .first()
                .and_then(|&v| Some((v, classify(context, float_values, globals, v))))
            {
                Some((_, Class::XValue)) => format!("{first_raw}.str.len"),
                _ => format!("{first_raw}.len"),
            };
            format!("{target}@as(i64, @intCast({len_expr}));")
        }
        "sqrt" => format!("{target}@sqrt({first_raw});"),
        "floor" => format!("{target}@floor({first_raw});"),
        "ceil" => format!("{target}@ceil({first_raw});"),
        "fabs" => format!("{target}@abs({first_raw});"),
        "pow" => format!("{target}std.math.pow(f64, {joined});"),
        "abs" => {
            let from_ty = op
                .operands
                .first()
                .map(|&v| eff_type(context, globals, v))
                .unwrap_or_else(|| "i64".to_string());
            let to_ty = op
                .results
                .first()
                .map(|&v| eff_type(context, globals, v))
                .unwrap_or_else(|| "i64".to_string());
            // Zig `@abs` on a signed integer yields the unsigned twin.
            let core_ty = if let Some(rest) = from_ty.strip_prefix('i') {
                format!("u{rest}")
            } else {
                from_ty.clone()
            };
            let core = format!("@abs({first_raw})");
            format!("{target}{};", adapt(core, &core_ty, &to_ty))
        }
        "x_substring" => format!("{target}__x_substring({joined});"),
        // Dynamic collections: handled by preamble helpers; the
        // `x_list_new_kind` element kind is a C-runtime storage hint.
        "x_list_new" | "x_list_new_kind" => format!("{target}__x_list_new();"),
        "x_list_push" | "x_list_push_int" | "x_list_push_double" | "x_list_push_str" => {
            format!("__x_list_push({}, {});", xv_arg(0), xv_arg(1))
        }
        "x_list_len" => {
            let to_ty = result_ty("i64");
            format!(
                "{target}{};",
                adapt(format!("__x_list_len({})", xv_arg(0)), "i64", &to_ty)
            )
        }
        "x_list_get" => {
            let to_ty = result_ty("XValue");
            format!(
                "{target}{};",
                adapt(
                    format!("__x_list_get({}, {})", xv_arg(0), i64_arg(1)),
                    "XValue",
                    &to_ty
                )
            )
        }
        "__index__" => {
            let to_ty = result_ty("XValue");
            let index = i64_arg(1);
            let call = match op
                .operands
                .first()
                .map(|&v| eff_type(context, globals, v))
                .as_deref()
            {
                Some("[]const u8") => {
                    let haystack = op
                        .operands
                        .first()
                        .map(|&v| expr(v))
                        .unwrap_or_else(|| "\"\"".to_string());
                    format!("__x_index_str({haystack}, {index})")
                }
                _ => format!("__x_index({}, {index})", xv_arg(0)),
            };
            format!("{target}{};", adapt(call, "XValue", &to_ty))
        }
        "x_map_new" => format!("{target}__x_map_new();"),
        "x_map_put" => format!("__x_map_put({}, {}, {});", xv_arg(0), xv_arg(1), xv_arg(2)),
        "x_map_get" => {
            let to_ty = result_ty("XValue");
            format!(
                "{target}{};",
                adapt(
                    format!("__x_map_get({}, {})", xv_arg(0), xv_arg(1)),
                    "XValue",
                    &to_ty
                )
            )
        }
        "x_map_len" => {
            let to_ty = result_ty("i64");
            format!(
                "{target}{};",
                adapt(format!("__x_map_len({})", xv_arg(0)), "i64", &to_ty)
            )
        }
        "x_as_int" => {
            let to_ty = result_ty("i64");
            format!(
                "{target}{};",
                adapt(format!("__x_as_int({})", xv_arg(0)), "i64", &to_ty)
            )
        }
        "x_as_float" | "x_as_double" => {
            let to_ty = result_ty("f64");
            format!(
                "{target}{};",
                adapt(format!("__x_as_float({})", xv_arg(0)), "f64", &to_ty)
            )
        }
        "x_as_bool" => {
            let to_ty = result_ty("bool");
            format!(
                "{target}{};",
                adapt(format!("__x_as_bool({})", xv_arg(0)), "bool", &to_ty)
            )
        }
        "x_as_str" | "x_to_str" => {
            let to_ty = result_ty("[]const u8");
            format!(
                "{target}{};",
                adapt(format!("__x_as_str({})", xv_arg(0)), "[]const u8", &to_ty)
            )
        }
        "x_from_char" => format!("{target}__x_from_char({});", i64_arg(0)),
        _ if defined.contains(callee.as_str()) => {
            let Some((params, ret)) = signatures.get(callee.as_str()) else {
                return Ok(format!("{target}{}({joined});", fn_name(&callee)));
            };
            let adapted: Vec<String> = op
                .operands
                .iter()
                .zip(params.iter())
                .map(|(&value, param_ty)| {
                    adapt(expr(value), &eff_type(context, globals, value), param_ty)
                })
                .collect();
            let call = format!("{}({})", fn_name(&callee), adapted.join(", "));
            if ret == "void" || target.is_empty() {
                format!("{call};")
            } else {
                let to_ty = op
                    .results
                    .first()
                    .map(|&v| eff_type(context, globals, v))
                    .unwrap_or_else(|| ret.clone());
                format!("{target}{};", adapt(call, ret, &to_ty))
            }
        }
        _ => {
            return Err(EmitError::UnsupportedCallee(callee));
        }
    })
}

fn is_float(context: &Context, float_values: &HashSet<ValueId>, value: ValueId) -> bool {
    float_values.contains(&value) || matches!(type_of(context, value), Some(Type::Float(64)))
}

/// Values that carry an X `Float` at runtime, including `XValue`-wrapped
/// results of `x_from_double`/`x_from_float` (whose XIR type is the opaque
/// struct, not `f64`). Seeded from `f64` types and propagated to a fixpoint
/// through arithmetic, assignment, known math callees, and block edges.
fn compute_float_values(
    context: &Context,
    blocks: &[Block],
    flow: &StructuredFlow,
    slot_arg: &HashMap<ValueId, ValueId>,
) -> HashSet<ValueId> {
    let mut floats: HashSet<ValueId> = HashSet::new();
    let seed = |floats: &mut HashSet<ValueId>, value: ValueId| {
        if matches!(type_of(context, value), Some(Type::Float(64))) {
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
                    "assign" | "add" | "sub" | "mul" | "div" | "rem" | "neg" => operand_float,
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

fn float_literal(number: f64) -> String {
    if number.is_nan() {
        "std.math.nan(f64)".to_string()
    } else if number.is_infinite() {
        if number > 0.0 {
            "std.math.inf(f64)".to_string()
        } else {
            "-std.math.inf(f64)".to_string()
        }
    } else if number.fract() == 0.0 {
        format!("{number:.1}")
    } else {
        format!("{number}")
    }
}

fn escape_zig_string(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    for ch in text.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => {
                out.push_str(&format!("\\u{{{:x}}}", c as u32));
            }
            c => out.push(c),
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use x_xir::lower_ssa_function;
    use x_xir::{Context, Module};

    use super::*;

    // Reuse the TS emitter's diamond fixture shape via x-mir SSA.
    use x_mir::{
        MirBinOp, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
        SsaTerminator, SsaValue, SsaValueKind,
    };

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

    fn run_with_zig(script: &str, tag: &str) -> Option<std::process::Output> {
        let probe = std::process::Command::new("zig")
            .arg("version")
            .output()
            .ok()?;
        if !probe.status.success() {
            return None;
        }
        let path =
            std::env::temp_dir().join(format!("x-xir-zig-test-{}-{tag}.zig", std::process::id()));
        std::fs::write(&path, script).ok()?;
        let output = std::process::Command::new("zig")
            .arg("run")
            .arg(&path)
            .output()
            .ok();
        let _ = std::fs::remove_file(&path);
        output
    }

    #[test]
    fn emitted_diamond_runs_under_zig() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let mut script = emit_module(&mut context, &module).expect("emits");
        // Drive the emitted function from a main wrapper for this fixture.
        script.push_str(
            "pub fn main() !void {\n    \
             __x_threaded = .init_single_threaded;\n    \
             defer __x_threaded.deinit();\n    \
             const __io = __x_threaded.io();\n    \
             var __buf: [8192]u8 = undefined;\n    \
             __x_writer = std.Io.File.stdout().writer(__io, &__buf);\n    \
             __x_print_value(__x_from_int(@\"xfn.pick\"(3, 3)));\n    \
             __x_print_value(__x_from_int(@\"xfn.pick\"(3, 4)));\n    \
             try __x_writer.interface.flush();\n}\n",
        );

        let Some(output) = run_with_zig(&script, "diamond") else {
            eprintln!("zig unavailable; emitted script checked textually only");
            assert!(script.contains("fn @\"xfn.pick\""), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "zig run failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(String::from_utf8_lossy(&output.stdout), "10\n20\n");
    }

    #[test]
    fn adapt_converts_bool_and_integer_call_results() {
        assert_eq!(
            adapt("flag".to_string(), "bool", "i64"),
            "@as(i64, @intFromBool(flag))"
        );
        assert_eq!(adapt("x".to_string(), "i64", "bool"), "x != 0");
    }

    #[test]
    fn indirect_call_arms_only_cover_the_call_site_arity() {
        let mut context = Context::new();
        let int = context.types.intern(Type::Int(64));
        let one_name = context.intern("__Closure_one");
        let closure_one = context.types.intern(Type::Struct {
            name: one_name,
            fields: vec![int],
        });
        let closure_one_ptr = context.types.intern(Type::Pointer(closure_one));
        let unknown = context.intern("unknown");
        let dynamic_ty = context.types.intern(Type::Opaque(unknown));
        let arg = context.alloc_value(int);
        let result = context.alloc_value(int);

        let int_ty = Type::Int(64);
        let decls = vec![
            StructDecl {
                name: "__Closure_one".to_string(),
                field_names: vec!["__fn_id".to_string()],
                field_types: vec![int_ty.clone()],
                variants: Vec::new(),
            },
            StructDecl {
                name: "__Closure_two".to_string(),
                field_names: vec!["__fn_id".to_string()],
                field_types: vec![int_ty],
                variants: Vec::new(),
            },
        ];
        let mut signatures = HashMap::new();
        signatures.insert(
            "__Closure_one".to_string(),
            (
                vec!["*__Closure_one".to_string(), "i64".to_string()],
                "i64".to_string(),
            ),
        );
        signatures.insert(
            "__Closure_two".to_string(),
            (
                vec![
                    "*__Closure_two".to_string(),
                    "i64".to_string(),
                    "i64".to_string(),
                ],
                "i64".to_string(),
            ),
        );
        let globals = Globals {
            refs: HashMap::new(),
            tys: HashMap::new(),
            decl_tys: HashMap::new(),
        };
        let expr = |value: ValueId| format!("v{}", value.raw());
        let call_name = context.op_name("x.core", "call");
        let mut call = Operation::new(call_name, x_xir::LocationId::default());
        call.results.push(result);

        // A statically typed closure value has exactly one possible target, so
        // no runtime switch is emitted at all.
        let static_callee = context.alloc_value(closure_one_ptr);
        call.operands.clear();
        call.operands.push(static_callee);
        call.operands.push(arg);
        let emitted = emit_indirect_call(
            &context,
            &call,
            &expr,
            "const __r = ",
            &decls,
            &signatures,
            &globals,
        )
        .expect("static indirect call emits");
        assert!(emitted.contains("@\"xfn.__Closure_one\""), "{emitted}");
        assert!(!emitted.contains("switch"), "{emitted}");
        assert!(!emitted.contains("__Closure_two"), "{emitted}");

        // A genuinely dynamic callee keeps the switch, but only the closure
        // whose lifted function takes the call site's explicit arity may be an
        // arm; the two-argument closure would make Zig reject the call.
        let dynamic_callee = context.alloc_value(dynamic_ty);
        call.operands.clear();
        call.operands.push(dynamic_callee);
        call.operands.push(arg);
        let emitted = emit_indirect_call(
            &context,
            &call,
            &expr,
            "const __r = ",
            &decls,
            &signatures,
            &globals,
        )
        .expect("dynamic indirect call emits");
        assert!(emitted.contains("switch"), "{emitted}");
        assert!(emitted.contains("@\"xfn.__Closure_one\""), "{emitted}");
        assert!(!emitted.contains("__Closure_two"), "{emitted}");
        assert!(emitted.contains("else => unreachable"), "{emitted}");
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
    fn selected_trunc_cast_runs_under_zig() {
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
        script.push_str(
            "pub fn main() !void {\n    \
             __x_threaded = .init_single_threaded;\n    \
             defer __x_threaded.deinit();\n    \
             const __io = __x_threaded.io();\n    \
             var __buf: [8192]u8 = undefined;\n    \
             __x_writer = std.Io.File.stdout().writer(__io, &__buf);\n    \
             __x_print_value(__x_from_int(@\"xfn.narrow\"(300)));\n    \
             try __x_writer.interface.flush();\n}\n",
        );

        let Some(output) = run_with_zig(&script, "trunc") else {
            eprintln!("zig unavailable; emitted script checked textually only");
            assert!(script.contains("fn @\"xfn.narrow\""), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "zig run failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(String::from_utf8_lossy(&output.stdout), "44\n");
    }

    #[test]
    fn selected_cmp_runs_under_zig() {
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
        // Drive the emitted function from a main wrapper for this fixture.
        script.push_str(
            "pub fn main() !void {\n    \
             __x_threaded = .init_single_threaded;\n    \
             defer __x_threaded.deinit();\n    \
             const __io = __x_threaded.io();\n    \
             var __buf: [8192]u8 = undefined;\n    \
             __x_writer = std.Io.File.stdout().writer(__io, &__buf);\n    \
             __x_print_value(__x_from_int(@\"xfn.pick\"(3, 3)));\n    \
             __x_print_value(__x_from_int(@\"xfn.pick\"(3, 4)));\n    \
             try __x_writer.interface.flush();\n}\n",
        );

        let Some(output) = run_with_zig(&script, "cmp") else {
            eprintln!("zig unavailable; emitted script checked textually only");
            assert!(script.contains("fn @\"xfn.pick\""), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "zig run failed: {}",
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
        registry.register("zig", ZigXirBackend);
        assert_eq!(
            registry.capabilities("zig").expect("capabilities").tier,
            x_codegen::Tier::Tier1
        );
        let backend = registry.get_mut("zig").expect("registered backend");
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
            String::from_utf8_lossy(&out).contains("fn @\"xfn.pick\""),
            "emitted text missing pick"
        );
        assert_eq!(output.primary.expect("primary artifact").name, "main.zig");
    }
}
