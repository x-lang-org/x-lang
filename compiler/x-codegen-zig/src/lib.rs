//! Zig 后端 - 将 X LIR 编译为 Zig 0.15 代码
//!
//! 利用 Zig 的内存管理和错误处理特性，提供高效的编译输出
//!
//! ## Zig 0.15 特性支持 (2025年10月发布)
//! - Improved AstGen/Zon syntax
//! - 命名空间隔离改进
//! - 改进的错误处理
//! - @import 语义更新
//! - 自定义增量编译
//! - Wasm 改进（wasm32-wasi, wasm32-freestanding）
//! - Improved C interoperability
//! - Better incremental compilation

#![allow(clippy::only_used_in_recursion, clippy::useless_format)]

mod list_view;
pub mod xir;

use std::path::{Path, PathBuf};
use x_codegen::headers;
use x_lir::Program as LirProgram;

/// 编译目标
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum ZigTarget {
    #[default]
    Native,
    Wasm32Wasi,
    Wasm32Freestanding,
}

impl ZigTarget {
    pub fn as_zig_target(&self) -> &'static str {
        match self {
            ZigTarget::Native => "native",
            ZigTarget::Wasm32Wasi => "wasm32-wasi",
            ZigTarget::Wasm32Freestanding => "wasm32-freestanding",
        }
    }

    pub fn output_extension(&self) -> &'static str {
        match self {
            ZigTarget::Native => "", // Platform-specific
            ZigTarget::Wasm32Wasi | ZigTarget::Wasm32Freestanding => ".wasm",
        }
    }
}

#[derive(Debug, Clone)]
pub struct ZigBackendConfig {
    pub output_dir: Option<PathBuf>,
    pub optimize: bool,
    pub debug_info: bool,
    pub target: ZigTarget,
}

impl Default for ZigBackendConfig {
    fn default() -> Self {
        Self {
            output_dir: None,
            optimize: false,
            debug_info: true,
            target: ZigTarget::Native,
        }
    }
}

pub struct ZigBackend {
    config: ZigBackendConfig,
    /// 代码缓冲区（统一管理输出和缩进）
    buffer: x_codegen::CodeBuffer,
    /// 当前正在发射的函数名
    current_function_name: String,
    /// 当前函数是否返回 void：MIR 会把 `-> unit` 方法的尾表达式降为
    /// `Return(Some(...))`，Zig 在 void 函数里不能 `return <value>`。
    current_fn_returns_void: bool,
    /// 作为回调实参传给 C 外部函数的 X 函数名：这些函数的 Zig 定义需带
    /// `callconv(.c)`，才能赋给 `*const fn(...) callconv(.c)` 形参。
    c_callback_fns: std::collections::HashSet<String>,
    /// 跟踪 void 返回调用的目标变量，以便跳过其声明
    void_call_vars: std::collections::HashSet<String>,
    /// 跟踪已声明的临时变量，避免重复声明并允许按首次赋值推断类型
    declared_temp_vars: std::collections::HashSet<String>,
    temp_assignment_counts: std::collections::HashMap<String, usize>,
    temp_use_counts: std::collections::HashMap<String, usize>,
    temp_var_types: std::collections::HashMap<String, String>,
    /// Class/struct field types as emitted Zig type strings. Used to infer the
    /// static type of `obj.field`/`ptr.field` for float-vs-int arithmetic.
    field_type_names: std::collections::HashMap<String, std::collections::HashMap<String, String>>,
    used_params: std::collections::HashSet<String>,
    used_type_params: std::collections::HashSet<String>,
    /// Per-function loop-hoist plans (see `list_view`). Rebuilt for each
    /// function from the LIR body before it is emitted; `loop_plan_cursor`
    /// indexes them in the same DFS order the emitter visits loops.
    loop_plans: Vec<Option<crate::list_view::LoopPlan>>,
    loop_plan_cursor: usize,
    /// Active plan while emitting a loop body (reads/writes are rewritten to
    /// the hoisted slot pointer).
    active_plan: Option<crate::list_view::LoopPlan>,
    /// 定长数组参数的可变副本：Zig 的形参是常量，值语义要求被调方修改
    /// `xs[i]` 只影响自己的副本，因此在函数入口复制到 `var` 局部。
    array_param_copies: std::collections::HashMap<String, String>,
}

pub type ZigResult<T> = Result<T, x_codegen::CodeGenError>;

/// Render a float literal as a Zig float (not comptime_int). Rust's `{}`
/// prints integral values without a decimal point (`1`), which Zig would
/// treat as an integer and fold integer division into the program.
fn zig_float_literal(value: f64) -> String {
    if value.is_nan() {
        return "std.math.nan(f64)".to_string();
    }
    if value.is_infinite() {
        return if value.is_sign_negative() {
            "-std.math.inf(f64)".to_string()
        } else {
            "std.math.inf(f64)".to_string()
        };
    }
    let text = format!("{:?}", value);
    if text.contains('.') || text.contains('e') || text.contains('E') {
        text
    } else {
        format!("{}.0", text)
    }
}

/// LIR → generated Zig name for a local: `tN` locals are emitted as `_tN`
/// (they must not collide with user identifiers), parameters keep `argN`.
fn zig_var_name(lir_name: &str) -> String {
    let is_temp = lir_name
        .strip_prefix('t')
        .is_some_and(|r| !r.is_empty() && r.chars().all(|c| c.is_ascii_digit()));
    if is_temp {
        format!("_{}", lir_name)
    } else {
        lir_name.to_string()
    }
}

/// Render a planned receiver (`t<N>` or `arg<N>.<field>`) as generated Zig.
fn render_receiver(receiver: &str, render: &dyn Fn(&str) -> String) -> String {
    match receiver.split_once('.') {
        Some((base, field)) => format!("{}.{}", render(base), field),
        None => render(receiver),
    }
}

// 保持向后兼容的别名
pub type ZigCodeGenerator = ZigBackend;
pub type ZigCodeGenError = x_codegen::CodeGenError;

/// C 标准流在 Windows 上是宏（__acrt_iob_func）而不是可链接的数据符号。
/// 生成的 Zig 代码改为调用 xrt.c 提供的访问器，从而在所有平台上可链接。
fn extern_stream_accessor(name: &str) -> Option<&'static str> {
    match name {
        "stdin" => Some("xrt_stdin"),
        "stdout" => Some("xrt_stdout"),
        "stderr" => Some("xrt_stderr"),
        _ => None,
    }
}

/// 外部 C 函数到 xrt.c 可移植实现的映射（Windows 缺失的 POSIX 函数）。
fn extern_function_symbol(name: &str) -> &str {
    match name {
        "getline" => "x_getline",
        _ => name,
    }
}

impl ZigBackend {
    /// ABI view of the configured target. Runtime layouts and their comptime
    /// checks come from `x-abi`, never from constants duplicated here.
    fn abi_target(&self) -> x_abi::TargetSpec {
        match self.config.target {
            ZigTarget::Wasm32Wasi | ZigTarget::Wasm32Freestanding => {
                x_abi::TargetSpec::wasm32_wasi()
            }
            ZigTarget::Native => {
                if cfg!(target_pointer_width = "32") {
                    x_abi::TargetSpec::wasm32_wasi()
                } else if cfg!(target_os = "windows") {
                    x_abi::TargetSpec::x86_64_windows()
                } else if cfg!(target_arch = "aarch64") {
                    x_abi::TargetSpec::aarch64_linux()
                } else {
                    x_abi::TargetSpec::x86_64_linux()
                }
            }
        }
    }

    /// 收集作为实参传给 C 外部函数的 X 函数名（顶层调用点足够覆盖套件
    /// 与常规用法；嵌套调用中的回调由外层函数的调用链补齐——这里只扫描
    /// 每个函数体内的 Call，参数是 Variable 且目标是 `fn` 声明名）。
    fn collect_c_callback_callees(
        functions: &[&x_lir::Function],
        extern_funcs: &[&x_lir::ExternFunction],
    ) -> std::collections::HashSet<String> {
        let function_names: std::collections::HashSet<&str> =
            functions.iter().map(|f| f.name.as_str()).collect();
        // C externs whose parameter list contains a function pointer.
        let callback_externs: Vec<&str> = extern_funcs
            .iter()
            .filter(|f| {
                f.abi
                    .as_deref()
                    .is_none_or(|abi| abi.eq_ignore_ascii_case("c"))
                    && f.parameters
                        .iter()
                        .any(|p| matches!(p, x_lir::Type::FunctionPointer(..)))
            })
            .map(|f| f.name.as_str())
            .collect();
        if callback_externs.is_empty() {
            return std::collections::HashSet::new();
        }

        let mut out = std::collections::HashSet::new();
        for func in functions {
            Self::scan_block_c_callbacks(&func.body, &function_names, &callback_externs, &mut out);
        }
        out
    }

    fn scan_block_c_callbacks(
        block: &x_lir::Block,
        function_names: &std::collections::HashSet<&str>,
        callback_externs: &[&str],
        out: &mut std::collections::HashSet<String>,
    ) {
        fn scan_expr(
            expr: &x_lir::Expression,
            function_names: &std::collections::HashSet<&str>,
            callback_externs: &[&str],
            out: &mut std::collections::HashSet<String>,
        ) {
            match expr {
                x_lir::Expression::Call(callee, args) => {
                    if let x_lir::Expression::Variable(callee_name) = callee.as_ref() {
                        if callback_externs.contains(&callee_name.as_str()) {
                            for arg in args {
                                if let x_lir::Expression::Variable(arg_name) = arg {
                                    if function_names.contains(arg_name.as_str()) {
                                        out.insert(arg_name.clone());
                                    }
                                }
                            }
                        }
                    }
                    scan_expr(callee, function_names, callback_externs, out);
                    for arg in args {
                        scan_expr(arg, function_names, callback_externs, out);
                    }
                }
                x_lir::Expression::Unary(_, e)
                | x_lir::Expression::Cast(_, e)
                | x_lir::Expression::Parenthesized(e)
                | x_lir::Expression::Member(e, _)
                | x_lir::Expression::PointerMember(e, _)
                | x_lir::Expression::AddressOf(e)
                | x_lir::Expression::Dereference(e)
                | x_lir::Expression::SizeOfExpr(e) => {
                    scan_expr(e, function_names, callback_externs, out);
                }
                x_lir::Expression::Binary(_, l, r)
                | x_lir::Expression::Assign(l, r)
                | x_lir::Expression::AssignOp(_, l, r)
                | x_lir::Expression::Index(l, r) => {
                    scan_expr(l, function_names, callback_externs, out);
                    scan_expr(r, function_names, callback_externs, out);
                }
                x_lir::Expression::Ternary(c, l, r) => {
                    scan_expr(c, function_names, callback_externs, out);
                    scan_expr(l, function_names, callback_externs, out);
                    scan_expr(r, function_names, callback_externs, out);
                }
                _ => {}
            }
        }

        fn scan_statement(
            stmt: &x_lir::Statement,
            function_names: &std::collections::HashSet<&str>,
            callback_externs: &[&str],
            out: &mut std::collections::HashSet<String>,
        ) {
            match stmt {
                x_lir::Statement::Expression(e) | x_lir::Statement::Return(Some(e)) => {
                    scan_expr(e, function_names, callback_externs, out)
                }
                x_lir::Statement::Variable(v) => {
                    if let Some(init) = &v.initializer {
                        scan_expr(init, function_names, callback_externs, out);
                    }
                }
                x_lir::Statement::If(if_stmt) => {
                    scan_expr(&if_stmt.condition, function_names, callback_externs, out);
                    scan_statement(&if_stmt.then_branch, function_names, callback_externs, out);
                    if let Some(else_branch) = &if_stmt.else_branch {
                        scan_statement(else_branch, function_names, callback_externs, out);
                    }
                }
                x_lir::Statement::While(w) => {
                    scan_expr(&w.condition, function_names, callback_externs, out);
                    scan_statement(&w.body, function_names, callback_externs, out);
                }
                x_lir::Statement::DoWhile(w) => {
                    scan_statement(&w.body, function_names, callback_externs, out);
                    scan_expr(&w.condition, function_names, callback_externs, out);
                }
                x_lir::Statement::For(f) => {
                    if let Some(init) = &f.initializer {
                        scan_statement(init, function_names, callback_externs, out);
                    }
                    if let Some(cond) = &f.condition {
                        scan_expr(cond, function_names, callback_externs, out);
                    }
                    if let Some(increment) = &f.increment {
                        scan_expr(increment, function_names, callback_externs, out);
                    }
                    scan_statement(&f.body, function_names, callback_externs, out);
                }
                x_lir::Statement::Compound(b) => {
                    for s in &b.statements {
                        scan_statement(s, function_names, callback_externs, out);
                    }
                }
                _ => {}
            }
        }

        for stmt in &block.statements {
            scan_statement(stmt, function_names, callback_externs, out);
        }
    }

    pub fn new(config: ZigBackendConfig) -> Self {
        Self {
            config,
            buffer: x_codegen::CodeBuffer::new(),
            current_function_name: String::new(),
            current_fn_returns_void: false,
            c_callback_fns: std::collections::HashSet::new(),
            void_call_vars: std::collections::HashSet::new(),
            declared_temp_vars: std::collections::HashSet::new(),
            temp_assignment_counts: std::collections::HashMap::new(),
            temp_use_counts: std::collections::HashMap::new(),
            temp_var_types: std::collections::HashMap::new(),
            field_type_names: std::collections::HashMap::new(),
            used_params: std::collections::HashSet::new(),
            used_type_params: std::collections::HashSet::new(),
            loop_plans: Vec::new(),
            loop_plan_cursor: 0,
            active_plan: None,
            array_param_copies: std::collections::HashMap::new(),
        }
    }

    /// 从 LIR 生成代码（低层中间表示 - 后端统一正式输入）
    pub fn generate_from_lir(&mut self, lir: &LirProgram) -> ZigResult<x_codegen::CodegenOutput> {
        self.buffer.clear();
        self.void_call_vars.clear();
        self.declared_temp_vars.clear();
        self.temp_assignment_counts.clear();
        self.temp_use_counts.clear();
        self.temp_var_types.clear();
        self.field_type_names.clear();
        self.used_params.clear();
        self.used_type_params.clear();
        self.array_param_copies.clear();

        self.emit_header()?;

        // Single pass to categorize declarations (avoid O(N) multiple passes)
        let mut extern_funcs = Vec::new();
        let mut global_vars = Vec::new();
        let mut structs = Vec::new();
        let mut enums = Vec::new();
        let mut functions = Vec::new();
        let mut classes = Vec::new();
        let mut vtables = Vec::new();
        let mut type_aliases = Vec::new();
        let mut newtypes = Vec::new();
        let mut traits = Vec::new();
        let mut effects = Vec::new();
        let mut impls = Vec::new();
        let mut imports = Vec::new();

        for decl in &lir.declarations {
            match decl {
                x_lir::Declaration::ExternFunction(f) => extern_funcs.push(f),
                x_lir::Declaration::Global(v) => global_vars.push(v),
                x_lir::Declaration::Struct(s) => structs.push(s),
                x_lir::Declaration::Enum(e) => enums.push(e),
                x_lir::Declaration::Function(f) => functions.push(f),
                x_lir::Declaration::Class(c) => classes.push(c),
                x_lir::Declaration::VTable(vt) => vtables.push(vt),
                x_lir::Declaration::TypeAlias(ta) => type_aliases.push(ta),
                x_lir::Declaration::Newtype(nt) => newtypes.push(nt),
                x_lir::Declaration::Trait(t) => traits.push(t),
                x_lir::Declaration::Effect(eff) => effects.push(eff),
                x_lir::Declaration::Impl(imp) => impls.push(imp),
                x_lir::Declaration::Import(imp) => imports.push(imp),
            }
        }

        // Emit in required order
        for imp in &imports {
            self.emit_lir_import(imp)?;
        }

        // Record field types before emitting function bodies: mixed
        // float/int arithmetic needs to classify `obj.field` operands.
        for s in &structs {
            let fields = s
                .fields
                .iter()
                .map(|f| (f.name.clone(), self.emit_lir_type(&f.type_)))
                .collect::<std::collections::HashMap<_, _>>();
            self.field_type_names.insert(s.name.clone(), fields);
        }
        for c in &classes {
            let fields = c
                .fields
                .iter()
                .map(|f| (f.name.clone(), self.emit_lir_type(&f.type_)))
                .collect::<std::collections::HashMap<_, _>>();
            self.field_type_names.insert(c.name.clone(), fields);
        }
        // Newtypes are emitted as type aliases; keep their names so they are
        // never mistaken for opaque boxed handles.
        for nt in &newtypes {
            self.field_type_names.entry(nt.name.clone()).or_default();
        }
        // Enums are real Zig enum types: record their names as well.
        for e in &enums {
            self.field_type_names.entry(e.name.clone()).or_default();
        }

        let mut seen_ext: std::collections::HashSet<String> = std::collections::HashSet::new();
        for f in &extern_funcs {
            if seen_ext.insert(f.name.clone()) {
                self.emit_lir_extern_function(f)?;
            }
        }

        for ta in &type_aliases {
            self.emit_lir_type_alias(ta)?;
        }

        for nt in &newtypes {
            self.emit_lir_newtype(nt)?;
        }

        for v in &global_vars {
            self.emit_lir_global_var(v)?;
        }

        for s in &structs {
            self.emit_lir_struct(s)?;
        }

        for c in &classes {
            self.emit_lir_class(c)?;
        }

        for vt in &vtables {
            self.emit_lir_vtable(vt)?;
        }

        for e in &enums {
            self.emit_lir_enum(e)?;
        }

        for t in &traits {
            self.emit_lir_trait(t)?;
        }

        for eff in &effects {
            self.emit_lir_effect(eff)?;
        }

        for imp in &impls {
            self.emit_lir_impl(imp)?;
        }

        // One shared id counter keeps generated helper names unique across
        // functions; each function's plans are consumed in emit order.
        let global_names: std::collections::HashSet<String> =
            global_vars.iter().map(|g| g.name.clone()).collect();
        let function_refs: Vec<&x_lir::Function> = functions.to_vec();
        let callee_facts = crate::list_view::callee_facts(&function_refs, &global_names);

        // X 函数作为实参传给 C 外部函数（回调）时，它的 Zig 定义必须带
        // C 调用约定，否则与 `*const fn(...) callconv(.c)` 形参类型不匹配。
        self.c_callback_fns = Self::collect_c_callback_callees(&function_refs, &extern_funcs);
        let mut next_loop_id = 0usize;
        for f in &functions {
            let plans = crate::list_view::plan_function(f, &callee_facts, &mut next_loop_id);
            self.loop_plans = plans;
            self.loop_plan_cursor = 0;
            self.active_plan = None;
            self.emit_lir_function(f)?;
            self.line("")?;
        }

        // 定长数组逐元素算术（SIMD）：用 @Vector 生成向量化辅助函数。
        self.line("")?;
        for (name, opt) in [
            ("__x_vec_add", "+"),
            ("__x_vec_sub", "-"),
            ("__x_vec_mul", "*"),
        ] {
            // 形参用 `__x_` 前缀：与用户全局变量同名会让 Zig 报
            // “function parameter shadows declaration”。
            self.line(&format!(
                "fn {}(__x_a: anytype, __x_b: @TypeOf(__x_a)) @TypeOf(__x_a) {{",
                name
            ))?;
            self.indent();
            self.line("const V = @Vector(__x_a.len, @TypeOf(__x_a[0]));")?;
            self.line(&format!(
                "return @bitCast(@as(V, @bitCast(__x_a)) {} @as(V, @bitCast(__x_b)));",
                opt
            ))?;
            self.dedent();
            self.line("}")?;
        }

        // Create output file
        let output_file = x_codegen::OutputFile {
            path: std::path::PathBuf::from("output.zig"),
            content: self.output().as_bytes().to_vec(),
            file_type: x_codegen::FileType::Zig,
        };

        Ok(x_codegen::CodegenOutput {
            files: vec![output_file],
            dependencies: vec![],
        })
    }

    // ========================================================================
    // Header
    // ========================================================================

    fn emit_header(&mut self) -> ZigResult<()> {
        self.line(headers::ZIG)?;
        self.line("// DO NOT EDIT")?;
        self.line("")?;

        // 默认导入 std
        self.line("const std = @import(\"std\");")?;
        self.line("")?;

        // 全局 allocator
        self.line("const allocator = std.heap.page_allocator;")?;
        self.line("")?;

        // Helper function for equality comparison (handles strings and other types)
        self.line("inline fn xEqual(__lhs: anytype, __rhs: @TypeOf(__lhs)) bool {")?;
        self.line("    const __x_T = @TypeOf(__lhs);")?;
        self.line("    if (comptime (__x_T == [*:0]const u8 or __x_T == [*:0]u8 or __x_T == [*c]u8 or __x_T == [*c]const u8)) {")?;
        self.line("        return std.mem.eql(u8, std.mem.span(__lhs), std.mem.span(__rhs));")?;
        self.line("    }")?;
        self.line("    return if (@typeInfo(__x_T) == .pointer)")?;
        self.line("        std.mem.eql(u8, __lhs, __rhs)")?;
        self.line("    else")?;
        self.line("        __lhs == __rhs;")?;
        self.line("}")?;
        self.line("")?;
        // Compare a NUL-terminated string with a comptime literal: the length
        // is known, so compare the bytes directly then check the terminator —
        // no span/strlen pass per comparison.
        self.line("fn xStrEqLit(__s: anytype, comptime __lit: []const u8) bool {")?;
        self.line("    const __p: [*:0]const u8 = @ptrCast(__s);")?;
        self.line("    inline for (__lit, 0..) |__ch, __i| {")?;
        self.line("        if (__p[__i] != __ch) return false;")?;
        self.line("    }")?;
        self.line("    return __p[__lit.len] == 0;")?;
        self.line("}")?;
        self.line("")?;

        // Pointer casts that accept both integer bit patterns (typed list
        // reads return i64) and real pointers.
        self.line("fn __x_cast_ptr(comptime __x_T: type, __x_v: anytype) __x_T {")?;
        self.indent();
        self.line("const __x_P = @TypeOf(__x_v);")?;
        self.line("return switch (@typeInfo(__x_P)) {")?;
        self.indent();
        self.line(".int, .comptime_int => @ptrFromInt(@as(usize, @intCast(__x_v))),")?;
        // String literals and other global data are const pointers, while the
        // C runtime signatures take `void *`; drop const before the cast.
        self.line(".pointer => @ptrCast(@alignCast(@constCast(__x_v))),")?;
        self.line("else => @ptrCast(@alignCast(__x_v)),")?;
        self.dedent();
        self.line("};")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;

        // Shifts operate on the 64-bit pattern: `>>` zero-fills (logical) and
        // the count is taken modulo 64, matching x86/ARM/RISC-V hardware and
        // the interpreter. Zig requires the shift amount to be u6 for i64,
        // so mask and truncate explicitly; @bitCast keeps the wrap-around
        // arithmetic well defined.
        self.line("inline fn __x_shr_i64(__x_v: i64, __x_s: i64) i64 {")?;
        self.indent();
        self.line("const __x_n: u6 = @intCast(@as(u64, @bitCast(__x_s)) & 63);")?;
        self.line("return @bitCast(@as(u64, @bitCast(__x_v)) >> __x_n);")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;
        self.line("inline fn __x_shl_i64(__x_v: i64, __x_s: i64) i64 {")?;
        self.indent();
        self.line("const __x_n: u6 = @intCast(@as(u64, @bitCast(__x_s)) & 63);")?;
        self.line("return @bitCast(@as(u64, @bitCast(__x_v)) << __x_n);")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;

        // Runtime typed-list slots are raw 64-bit words; normalize bool/int
        // and pointer arguments at the call site. All helper locals carry a
        // `__x_` prefix: Zig rejects locals that shadow container-level
        // declarations (e.g. a user global named `v` or `list`).
        self.line("fn __x_int_arg(__x_v: anytype) i64 {")?;
        self.indent();
        self.line("return switch (@typeInfo(@TypeOf(__x_v))) {")?;
        self.indent();
        self.line(".bool => @as(i64, @intFromBool(__x_v)),")?;
        self.line("else => @as(i64, @intCast(__x_v)),")?;
        self.dedent();
        self.line("};")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;
        // Numeric casts target the integer/float type declared by the cast
        // itself; the operand may be a float, an integer or a bool (a
        // character literal and x_str_char_at are integers). Dispatch on
        // @TypeOf so a float operand uses @intFromFloat and everything else
        // @intCast, instead of assuming the source category.
        self.line("fn __x_int_cast(comptime __x_T: type, __x_v: anytype) __x_T {")?;
        self.indent();
        self.line("return switch (@typeInfo(@TypeOf(__x_v))) {")?;
        self.indent();
        self.line(".bool => @as(__x_T, @intFromBool(__x_v)),")?;
        self.line(".float, .comptime_float => @as(__x_T, @intFromFloat(__x_v)),")?;
        self.line("else => @as(__x_T, @intCast(__x_v)),")?;
        self.dedent();
        self.line("};")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;
        self.line("fn __x_ptr_arg(__x_v: anytype) i64 {")?;
        self.indent();
        self.line("return switch (@typeInfo(@TypeOf(__x_v))) {")?;
        self.indent();
        self.line(".int, .comptime_int => @as(i64, @intCast(__x_v)),")?;
        self.line("else => @as(i64, @bitCast(@intFromPtr(__x_v))),")?;
        self.dedent();
        self.line("};")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;

        // XValue wrappers
        // Note: values are already boxed by the LIR lowering (x_from_double, etc.),
        // so we pass them directly to x_list_push without re-boxing.
        self.line("fn __x_list_push(__x_list: i64, __x_value: i64) void {")?;
        self.indent();
        self.line("_ = x_list_push(__x_list, __x_value);")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;

        // Returns the raw XValue handle; callers unbox via x_as_int / x_as_double
        // based on the destination type (see maybe_unbox_list_get).
        self.line("fn __x_list_get(__x_list: i64, __x_idx: anytype) i64 {")?;
        self.indent();
        self.line("return x_list_get(__x_list, @intCast(__x_idx));")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;

        // Indexing: strings are C pointers and must be boxed; every other
        // collection is an i64 XValue handle. Route handles through
        // __index__ so maps (integer keys) dispatch correctly at runtime;
        // list reads in numeric expressions are fused separately.
        self.line("fn __x_index(__x_coll: anytype, __x_idx: anytype) i64 {")?;
        self.indent();
        self.line("const __x_T = @TypeOf(__x_coll);")?;
        self.line("if (comptime (__x_T == [*:0]const u8 or __x_T == [*:0]u8 or __x_T == [*c]u8 or __x_T == [*c]const u8)) {")?;
        self.indent();
        self.line("return __index__(x_from_str(__x_coll), @intCast(__x_idx));")?;
        self.dedent();
        self.line("}")?;
        self.line("return __index__(__x_coll, @intCast(__x_idx));")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;

        // Fused list read+unbox used by the `fuse_list_get_unbox` pass are
        // declared by the shared LIR runtime table (with the same i64/f64
        // signatures), so no extra preamble declaration is needed here.

        // Typed-list fast paths. Mirror the C helpers in xrt.c: touch a raw
        // 8-byte slot only when the runtime tag is X_LIST (6) and the list
        // kind matches; DYN/cross-kind lists and non-list receivers fall back
        // to the C helper, which owns every conversion rule. Layout types and
        // their comptime checks are emitted by `x-abi`, the single layout
        // source shared with the runtime header.
        let layout_helpers = x_abi::emit_zig_layout_helpers(&self.abi_target());
        self.raw_block(&format!(
            "{layout_helpers}\n{}",
            r#"fn __x_list_parts(__x_h: i64, comptime __x_kind: u8) ?*const __XListLayout {
    if (__x_h == 0) return null;
    const __x_v: *const __XValueLayout = @ptrFromInt(@as(usize, @bitCast(__x_h)));
    if (__x_v.tag != __x_tag_list) return null;
    const __x_l: *const __XListLayout = @ptrFromInt(@as(usize, @bitCast(__x_v.payload)));
    if (__x_l.kind != __x_kind) return null;
    return __x_l;
}

fn __x_list_get_int(__x_list: anytype, __x_idx: anytype) i64 {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_i: i64 = __x_int_arg(__x_idx);
    const __x_l = __x_list_parts(__x_h, __x_kind_int) orelse return x_list_get_int(__x_h, __x_i);
    if (__x_i < 0 or __x_i >= __x_l.len) return 0;
    const __x_p = __x_l.data orelse return 0;
    const __x_slots: [*]const i64 = @ptrCast(@alignCast(__x_p));
    return __x_slots[@intCast(__x_i)];
}

fn __x_list_get_double(__x_list: anytype, __x_idx: anytype) f64 {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_i: i64 = __x_int_arg(__x_idx);
    const __x_l = __x_list_parts(__x_h, __x_kind_float) orelse return x_list_get_double(__x_h, __x_i);
    if (__x_i < 0 or __x_i >= __x_l.len) return 0.0;
    const __x_p = __x_l.data orelse return 0.0;
    const __x_slots: [*]const f64 = @ptrCast(@alignCast(__x_p));
    return __x_slots[@intCast(__x_i)];
}

fn __x_list_get_str(__x_list: anytype, __x_idx: anytype) [*:0]const u8 {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_i: i64 = __x_int_arg(__x_idx);
    const __x_l = __x_list_parts(__x_h, __x_kind_str) orelse return x_list_get_str(__x_h, __x_i);
    if (__x_i < 0 or __x_i >= __x_l.len) return "";
    const __x_p = __x_l.data orelse return "";
    const __x_slots: [*]const ?[*:0]const u8 = @ptrCast(@alignCast(__x_p));
    return __x_slots[@intCast(__x_i)] orelse "";
}

fn __x_list_get_ptr(__x_list: anytype, __x_idx: anytype) i64 {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_i: i64 = __x_int_arg(__x_idx);
    const __x_l = __x_list_parts(__x_h, __x_kind_ptr) orelse return x_list_get_ptr(__x_h, __x_i);
    if (__x_i < 0 or __x_i >= __x_l.len) return 0;
    const __x_p = __x_l.data orelse return 0;
    const __x_slots: [*]const i64 = @ptrCast(@alignCast(__x_p));
    return __x_slots[@intCast(__x_i)];
}

fn __x_f64_arg(__x_v: anytype) f64 {
    return switch (@typeInfo(@TypeOf(__x_v))) {
        .bool => if (__x_v) 1.0 else 0.0,
        .int, .comptime_int => @floatFromInt(__x_v),
        else => @floatCast(__x_v),
    };
}

fn __x_str_arg(__x_v: anytype) [*:0]const u8 {
    const __x_T = @TypeOf(__x_v);
    return switch (@typeInfo(__x_T)) {
        .pointer => if (@typeInfo(__x_T).pointer.size == .slice) @ptrCast(__x_v.ptr) else @ptrCast(__x_v),
        .int, .comptime_int => @ptrFromInt(@as(usize, @intCast(__x_v))),
        else => @ptrCast(__x_v),
    };
}

fn __x_list_set_int(__x_list: anytype, __x_idx: anytype, __x_value: anytype) void {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_i: i64 = __x_int_arg(__x_idx);
    const __x_val: i64 = __x_int_arg(__x_value);
    const __x_l = __x_list_parts(__x_h, __x_kind_int) orelse return x_list_set_int(__x_h, __x_i, __x_val);
    if (__x_i < 0 or __x_i >= __x_l.len) return;
    const __x_p = __x_l.data orelse return;
    const __x_slots: [*]i64 = @ptrCast(@alignCast(__x_p));
    __x_slots[@intCast(__x_i)] = __x_val;
}

fn __x_list_set_double(__x_list: anytype, __x_idx: anytype, __x_value: anytype) void {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_i: i64 = __x_int_arg(__x_idx);
    const __x_val: f64 = __x_f64_arg(__x_value);
    const __x_l = __x_list_parts(__x_h, __x_kind_float) orelse return x_list_set_double(__x_h, __x_i, __x_val);
    if (__x_i < 0 or __x_i >= __x_l.len) return;
    const __x_p = __x_l.data orelse return;
    const __x_slots: [*]f64 = @ptrCast(@alignCast(__x_p));
    __x_slots[@intCast(__x_i)] = __x_val;
}

fn __x_list_set_str(__x_list: anytype, __x_idx: anytype, __x_value: anytype) void {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_i: i64 = __x_int_arg(__x_idx);
    const __x_val: [*:0]const u8 = __x_str_arg(__x_value);
    const __x_l = __x_list_parts(__x_h, __x_kind_str) orelse return x_list_set_str(__x_h, __x_i, __x_val);
    if (__x_i < 0 or __x_i >= __x_l.len) return;
    const __x_p = __x_l.data orelse return;
    const __x_slots: [*][*:0]const u8 = @ptrCast(@alignCast(__x_p));
    __x_slots[@intCast(__x_i)] = __x_val;
}

fn __x_list_set_ptr(__x_list: anytype, __x_idx: anytype, __x_value: anytype) void {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_i: i64 = __x_int_arg(__x_idx);
    const __x_val: i64 = __x_ptr_arg(__x_value);
    const __x_l = __x_list_parts(__x_h, __x_kind_ptr) orelse return x_list_set_ptr(__x_h, __x_i, __x_val);
    if (__x_i < 0 or __x_i >= __x_l.len) return;
    const __x_p = __x_l.data orelse return;
    const __x_slots: [*]i64 = @ptrCast(@alignCast(__x_p));
    __x_slots[@intCast(__x_i)] = __x_val;
}

// Push fast paths: the common case (a typed list with spare capacity) stores
// the slot and bumps the length inline. Anything else — a dynamic list, a
// different element kind, or a full list that must grow — falls back to the
// runtime helper with exactly its semantics.
inline fn __x_list_push_int(__x_list: anytype, __x_value: anytype) void {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_val: i64 = __x_int_arg(__x_value);
    if (__x_h != 0) {
        const __x_v: *const __XValueLayout = @ptrFromInt(@as(usize, @bitCast(__x_h)));
        if (__x_v.tag == __x_tag_list) {
            const __x_l: *__XListLayout = @ptrFromInt(@as(usize, @bitCast(__x_v.payload)));
            if (__x_l.kind == __x_kind_int and __x_l.len < __x_l.cap and __x_l.data != null) {
                const __x_slots: [*]i64 = @ptrCast(@alignCast(__x_l.data.?));
                __x_slots[@intCast(__x_l.len)] = __x_val;
                __x_l.len += 1;
                return;
            }
        }
    }
    x_list_push_int(__x_h, __x_val);
}

inline fn __x_list_push_double(__x_list: anytype, __x_value: anytype) void {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_val: f64 = __x_f64_arg(__x_value);
    if (__x_h != 0) {
        const __x_v: *const __XValueLayout = @ptrFromInt(@as(usize, @bitCast(__x_h)));
        if (__x_v.tag == __x_tag_list) {
            const __x_l: *__XListLayout = @ptrFromInt(@as(usize, @bitCast(__x_v.payload)));
            if (__x_l.kind == __x_kind_float and __x_l.len < __x_l.cap and __x_l.data != null) {
                const __x_slots: [*]f64 = @ptrCast(@alignCast(__x_l.data.?));
                __x_slots[@intCast(__x_l.len)] = __x_val;
                __x_l.len += 1;
                return;
            }
        }
    }
    x_list_push_double(__x_h, __x_val);
}

inline fn __x_list_push_str(__x_list: anytype, __x_value: anytype) void {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_val: [*:0]const u8 = __x_str_arg(__x_value);
    if (__x_h != 0) {
        const __x_v: *const __XValueLayout = @ptrFromInt(@as(usize, @bitCast(__x_h)));
        if (__x_v.tag == __x_tag_list) {
            const __x_l: *__XListLayout = @ptrFromInt(@as(usize, @bitCast(__x_v.payload)));
            if (__x_l.kind == __x_kind_str and __x_l.len < __x_l.cap and __x_l.data != null) {
                const __x_slots: [*][*:0]const u8 = @ptrCast(@alignCast(__x_l.data.?));
                __x_slots[@intCast(__x_l.len)] = __x_val;
                __x_l.len += 1;
                return;
            }
        }
    }
    x_list_push_str(__x_h, __x_val);
}

inline fn __x_list_push_ptr(__x_list: anytype, __x_value: anytype) void {
    const __x_h: i64 = __x_int_arg(__x_list);
    const __x_val: i64 = __x_ptr_arg(__x_value);
    if (__x_h != 0) {
        const __x_v: *const __XValueLayout = @ptrFromInt(@as(usize, @bitCast(__x_h)));
        if (__x_v.tag == __x_tag_list) {
            const __x_l: *__XListLayout = @ptrFromInt(@as(usize, @bitCast(__x_v.payload)));
            if (__x_l.kind == __x_kind_ptr and __x_l.len < __x_l.cap and __x_l.data != null) {
                const __x_slots: [*]i64 = @ptrCast(@alignCast(__x_l.data.?));
                __x_slots[@intCast(__x_l.len)] = __x_val;
                __x_l.len += 1;
                return;
            }
        }
    }
    x_list_push_ptr(__x_h, __x_val);
}

fn __x_list_len(__x_list: anytype) i64 {
    const __x_h: i64 = __x_int_arg(__x_list);
    if (__x_h == 0) return 0;
    const __x_v: *const __XValueLayout = @ptrFromInt(@as(usize, @bitCast(__x_h)));
    if (__x_v.tag != __x_tag_list) return 0;
    const __x_l: *const __XListLayout = @ptrFromInt(@as(usize, @bitCast(__x_v.payload)));
    return __x_l.len;
}

// Loop-hoisted list views (see the `list_view` pass). `__x_list_data` resolves
// the handle once per loop, not per element; its callers hold the proof that
// the handle is a list.  `__x_list_view_slots` stays generic because the slot
// type depends on the proven element kind.
fn __x_list_data(__x_h: i64) *anyopaque {
    const __x_v: *const __XValueLayout = @ptrFromInt(@as(usize, @bitCast(__x_h)));
    const __x_l: *const __XListLayout = @ptrFromInt(@as(usize, @bitCast(__x_v.payload)));
    return __x_l.data orelse @ptrFromInt(@as(usize, 1));
}

// Slot accessors for hoisted list views (see the `list_view` pass). They read
// an already-resolved data pointer and length, so no tag/kind test is paid
// per element. Out-of-range reads return the same defaults as the per-element
// helpers (0/""/0.0), and out-of-range writes are no-ops. All parameters and
// locals carry the `__x_` prefix: Zig rejects local/parameter shadowing of
// container-level declarations, and a user program may declare top-level
// names like `i` or `s`.
fn __x_lv_get_intd(__x_d: *anyopaque, __x_l: i64, __x_i: i64) i64 {
    if (__x_i < 0 or __x_i >= __x_l) return 0;
    const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
    return __x_s[@intCast(__x_i)];
}

fn __x_lv_set_intd(__x_d: *anyopaque, __x_l: i64, __x_i: i64, __x_x: anytype) void {
    if (__x_i < 0 or __x_i >= __x_l) return;
    const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
    __x_s[@intCast(__x_i)] = __x_int_arg(__x_x);
}

fn __x_lv_get_doubled(__x_d: *anyopaque, __x_l: i64, __x_i: i64) f64 {
    if (__x_i < 0 or __x_i >= __x_l) return 0.0;
    const __x_s: [*]f64 = @ptrCast(@alignCast(__x_d));
    return __x_s[@intCast(__x_i)];
}

fn __x_lv_set_doubled(__x_d: *anyopaque, __x_l: i64, __x_i: i64, __x_x: anytype) void {
    if (__x_i < 0 or __x_i >= __x_l) return;
    const __x_s: [*]f64 = @ptrCast(@alignCast(__x_d));
    __x_s[@intCast(__x_i)] = __x_f64_arg(__x_x);
}

fn __x_lv_get_strd(__x_d: *anyopaque, __x_l: i64, __x_i: i64) [*:0]const u8 {
    if (__x_i < 0 or __x_i >= __x_l) return "";
    const __x_s: [*]?[*:0]const u8 = @ptrCast(@alignCast(__x_d));
    return __x_s[@intCast(__x_i)] orelse "";
}

fn __x_lv_set_strd(__x_d: *anyopaque, __x_l: i64, __x_i: i64, __x_x: anytype) void {
    if (__x_i < 0 or __x_i >= __x_l) return;
    const __x_s: [*]?[*:0]const u8 = @ptrCast(@alignCast(__x_d));
    __x_s[@intCast(__x_i)] = __x_str_arg(__x_x);
}

fn __x_lv_get_ptrd(__x_d: *anyopaque, __x_l: i64, __x_i: i64) i64 {
    if (__x_i < 0 or __x_i >= __x_l) return 0;
    const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
    return __x_s[@intCast(__x_i)];
}

fn __x_lv_set_ptrd(__x_d: *anyopaque, __x_l: i64, __x_i: i64, __x_x: anytype) void {
    if (__x_i < 0 or __x_i >= __x_l) return;
    const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
    __x_s[@intCast(__x_i)] = __x_ptr_arg(__x_x);
}

// Guarded slot accessors. `__x_ok` is a loop-invariant range proof emitted
// before the loop (`iv >= 0 and base >= 0 and base + bound < len`); when it
// holds, the index needs no per-element bounds test and the load/store is
// direct. When it does not, the access falls back to the checked helper above,
// so the generated code keeps the exact out-of-range semantics in every case.
// Unchecked slot accessors for the explicit unsafe functions: the caller
// (an `unsafe` block) guarantees the index is a writable slot.
fn __x_lv_get_intd_uc(__x_d: *anyopaque, __x_i: i64) i64 {
    const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
    return __x_s[@intCast(__x_i)];
}

fn __x_lv_set_intd_uc(__x_d: *anyopaque, __x_i: i64, __x_x: anytype) void {
    const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
    __x_s[@intCast(__x_i)] = __x_int_arg(__x_x);
}

fn __x_lv_get_doubled_uc(__x_d: *anyopaque, __x_i: i64) f64 {
    const __x_s: [*]f64 = @ptrCast(@alignCast(__x_d));
    return __x_s[@intCast(__x_i)];
}

fn __x_lv_set_doubled_uc(__x_d: *anyopaque, __x_i: i64, __x_x: anytype) void {
    const __x_s: [*]f64 = @ptrCast(@alignCast(__x_d));
    __x_s[@intCast(__x_i)] = __x_f64_arg(__x_x);
}

fn __x_lv_get_intd_ok(__x_d: *anyopaque, __x_l: i64, __x_ok: bool, __x_i: i64) i64 {
    if (__x_ok) {
        const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
        return __x_s[@intCast(__x_i)];
    }
    return __x_lv_get_intd(__x_d, __x_l, __x_i);
}

fn __x_lv_set_intd_ok(__x_d: *anyopaque, __x_l: i64, __x_ok: bool, __x_i: i64, __x_x: anytype) void {
    if (__x_ok) {
        const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
        __x_s[@intCast(__x_i)] = __x_int_arg(__x_x);
        return;
    }
    __x_lv_set_intd(__x_d, __x_l, __x_i, __x_x);
}

fn __x_lv_get_doubled_ok(__x_d: *anyopaque, __x_l: i64, __x_ok: bool, __x_i: i64) f64 {
    if (__x_ok) {
        const __x_s: [*]f64 = @ptrCast(@alignCast(__x_d));
        return __x_s[@intCast(__x_i)];
    }
    return __x_lv_get_doubled(__x_d, __x_l, __x_i);
}

fn __x_lv_set_doubled_ok(__x_d: *anyopaque, __x_l: i64, __x_ok: bool, __x_i: i64, __x_x: anytype) void {
    if (__x_ok) {
        const __x_s: [*]f64 = @ptrCast(@alignCast(__x_d));
        __x_s[@intCast(__x_i)] = __x_f64_arg(__x_x);
        return;
    }
    __x_lv_set_doubled(__x_d, __x_l, __x_i, __x_x);
}

fn __x_lv_get_strd_ok(__x_d: *anyopaque, __x_l: i64, __x_ok: bool, __x_i: i64) [*:0]const u8 {
    if (__x_ok) {
        const __x_s: [*]?[*:0]const u8 = @ptrCast(@alignCast(__x_d));
        return __x_s[@intCast(__x_i)] orelse "";
    }
    return __x_lv_get_strd(__x_d, __x_l, __x_i);
}

fn __x_lv_set_strd_ok(__x_d: *anyopaque, __x_l: i64, __x_ok: bool, __x_i: i64, __x_x: anytype) void {
    if (__x_ok) {
        const __x_s: [*]?[*:0]const u8 = @ptrCast(@alignCast(__x_d));
        __x_s[@intCast(__x_i)] = __x_str_arg(__x_x);
        return;
    }
    __x_lv_set_strd(__x_d, __x_l, __x_i, __x_x);
}

fn __x_lv_get_ptrd_ok(__x_d: *anyopaque, __x_l: i64, __x_ok: bool, __x_i: i64) i64 {
    if (__x_ok) {
        const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
        return __x_s[@intCast(__x_i)];
    }
    return __x_lv_get_ptrd(__x_d, __x_l, __x_i);
}

fn __x_lv_set_ptrd_ok(__x_d: *anyopaque, __x_l: i64, __x_ok: bool, __x_i: i64, __x_x: anytype) void {
    if (__x_ok) {
        const __x_s: [*]i64 = @ptrCast(@alignCast(__x_d));
        __x_s[@intCast(__x_i)] = __x_ptr_arg(__x_x);
        return;
    }
    __x_lv_set_ptrd(__x_d, __x_l, __x_i, __x_x);
}
"#,
        ))?;

        // HTTP Server runtime. 所有局部/参数名加 `_x` 前缀，避免与用户顶层
        // 声明同名（Zig 禁止局部常量遮蔽容器级声明，如顶层 `let n`）。
        self.line("var http_server_handle: ?std.net.Server = null;")?;
        self.line("")?;

        self.line("fn http_listen(_x_host: []const u8, _x_port: u16) void {")?;
        self.indent();
        self.line("const _x_addr = std.net.Address.parseIp(_x_host, _x_port) catch {")?;
        self.indent();
        self.line("std.debug.print(\"Failed to parse address\\\\n\", .{});")?;
        self.line("return;")?;
        self.dedent();
        self.line("};")?;
        self.line("http_server_handle = _x_addr.listen(.{ .reuse_address = true }) catch {")?;
        self.indent();
        self.line("std.debug.print(\"Failed to start server\\\\n\", .{});")?;
        self.line("return;")?;
        self.dedent();
        self.line("};")?;
        self.line(
            "std.debug.print(\"HTTP Server listening on http://{s}:{d}\\\\n\", .{ _x_host, _x_port });",
        )?;
        self.dedent();
        self.line("}")?;
        self.line("")?;

        self.line("fn http_accept() ?[]const u8 {")?;
        self.indent();
        self.line("const _x_server = http_server_handle orelse return null;")?;
        self.line("var _x_conn = _x_server.accept() catch return null;")?;
        self.line("defer _x_conn.stream.close();")?;
        self.line("")?;
        self.line("var _x_buf: [4096]u8 = undefined;")?;
        self.line("const _x_n = _x_conn.stream.read(&_x_buf) catch return null;")?;
        self.line("if (_x_n == 0) return null;")?;
        self.line("")?;
        self.line("const _x_request = allocator.alloc(u8, _x_n) catch return null;")?;
        self.line("@memcpy(_x_request, _x_buf[0.._x_n]);")?;
        self.line("return _x_request;")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;

        self.line(
            "fn http_respond(_x_status: u16, _x_content_type: []const u8, _x_body: []const u8) void {",
        )?;
        self.indent();
        self.line("const _x_server = http_server_handle orelse return;")?;
        self.line("var _x_conn = _x_server.accept() catch return;")?;
        self.line("defer _x_conn.stream.close();")?;
        self.line("")?;
        self.line("var _x_buf: [1024]u8 = undefined;")?;
        self.line("const _x_response = std.fmt.bufPrint(&_x_buf,")?;
        self.indent();
        self.line("\\\\\"HTTP/1.1 {d} OK\\\\r\\\\n\\\\\" ++")?;
        self.line("\\\\\"Content-Type: {s}\\\\r\\\\n\\\\\" ++")?;
        self.line("\\\\\"Content-Length: {d}\\\\r\\\\n\\\\r\\\\n\\\\\"")?;
        self.line(", .{ _x_status, _x_content_type, _x_body.len }) catch return;")?;
        self.dedent();
        self.line("")?;
        self.line("_ = _x_conn.stream.writeAll(_x_response) catch {};")?;
        self.line("_ = _x_conn.stream.writeAll(_x_body) catch {};")?;
        self.dedent();
        self.line("}")?;
        self.line("")?;

        Ok(())
    }

    // ========================================================================
    // Buffer helpers
    // ========================================================================

    fn line(&mut self, s: &str) -> ZigResult<()> {
        self.buffer
            .line(s)
            .map_err(|e| x_codegen::CodeGenError::GenerationError(e.to_string()))
    }

    /// 增加缩进
    fn indent(&mut self) {
        self.buffer.indent();
    }

    /// 减少缩进
    fn dedent(&mut self) {
        self.buffer.dedent();
    }

    /// 原样输出多行代码块（逐行写入，不自动增减缩进）。
    fn raw_block(&mut self, text: &str) -> ZigResult<()> {
        for l in text.lines() {
            self.line(l)?;
        }
        Ok(())
    }

    /// 获取当前输出
    fn output(&self) -> &str {
        self.buffer.as_str()
    }

    // ========================================================================
    // Built-in function mapping
    // ========================================================================

    /// Call emission: no language-API builtins. Library functions come from
    /// std.prelude / user code; only representation/ABI helpers are special-cased.
    fn emit_builtin_or_call(&mut self, name: &str, args: &[String]) -> String {
        match name {
            "x_as_ptr" => {
                let p = args.first().map(|s| s.as_str()).unwrap_or("0");
                format!("x_as_ptr(@intCast({}))", p)
            }
            "x_from_ptr" => {
                // x_from_ptr expects *anyopaque
                let p = args.first().map(|s| s.as_str()).unwrap_or("0");
                // If the argument is already a pointer, pass it directly
                // If the argument is an integer, cast it to *anyopaque
                format!("x_from_ptr(if (@typeInfo(@TypeOf({})) == .pointer) {} else @ptrFromInt(@as(usize, @intCast({}))))", p, p, p)
            }
            "x_as_double" | "x_as_int" | "x_as_bool" | "x_as_str" => {
                let p = args.first().map(|s| s.as_str()).unwrap_or("0");
                format!("{}(@intCast({}))", name, p)
            }
            // x_from_bool 的 C 端参数是 long long，而 X 侧实参是 bool；
            // Zig 不做隐式布尔→整数转换。实参理论上总是 bool，这里用
            // comptime 判断兼容已是整数的情形。
            "x_from_bool" => {
                let p = args.first().map(|s| s.as_str()).unwrap_or("0");
                format!(
                    "x_from_bool(if (comptime @typeInfo(@TypeOf({p})) == .bool) @as(i64, @intFromBool({p})) else @as(i64, @intCast({p})))"
                )
            }
            // Typed list primitives take raw i64 slots. X booleans reach here
            // as bool; class pointers reach the ptr variants as pointers.
            // Reads/writes go through the inlined fast paths (kind + bounds
            // check, raw 8-byte slot) and fall back to the C helper on any
            // representation mismatch. Inside a loop whose list was proven
            // invariant they go through the hoisted slot accessors instead.
            "x_list_get_int"
            | "x_list_get_double"
            | "x_list_get_str"
            | "x_list_get_ptr"
            | "x_list_get_int_unchecked"
            | "x_list_get_double_unchecked"
                if args.len() == 2 =>
            {
                if let Some(planned) = self.planned_list_call(name, args) {
                    return planned;
                }
                let inner = match name {
                    "x_list_get_int" => "__x_list_get_int",
                    "x_list_get_double" => "__x_list_get_double",
                    "x_list_get_str" => "__x_list_get_str",
                    "x_list_get_ptr" => "__x_list_get_ptr",
                    // Not in a proven loop: call the runtime directly.
                    _ => name,
                };
                format!("{}({}, {})", inner, args[0], args[1])
            }
            "x_list_set_int"
            | "x_list_set_double"
            | "x_list_set_str"
            | "x_list_set_ptr"
            | "x_list_set_int_unchecked"
            | "x_list_set_double_unchecked"
                if args.len() == 3 =>
            {
                if let Some(planned) = self.planned_list_call(name, args) {
                    return planned;
                }
                let inner = match name {
                    "x_list_set_int" | "x_list_set_int_unchecked" => "__x_list_set_int",
                    "x_list_set_double" | "x_list_set_double_unchecked" => "__x_list_set_double",
                    "x_list_set_str" => "__x_list_set_str",
                    _ => "__x_list_set_ptr",
                };
                format!("{}({}, {}, {})", inner, args[0], args[1], args[2])
            }
            "x_list_len" if args.len() == 1 => {
                format!("__x_list_len({})", args[0])
            }
            "x_list_push_int" => {
                let mut a = args.to_vec();
                if let Some(last) = a.last().cloned() {
                    let last_idx = a.len() - 1;
                    a[last_idx] = format!("__x_int_arg({})", last);
                }
                format!("__x_list_push_int({})", a.join(", "))
            }
            "x_list_push_double" => {
                let mut a = args.to_vec();
                if let Some(last) = a.last().cloned() {
                    let last_idx = a.len() - 1;
                    a[last_idx] = format!("__x_f64_arg({})", last);
                }
                format!("__x_list_push_double({})", a.join(", "))
            }
            "x_list_push_str" => {
                let mut a = args.to_vec();
                if let Some(last) = a.last().cloned() {
                    let last_idx = a.len() - 1;
                    a[last_idx] = format!("__x_str_arg({})", last);
                }
                format!("__x_list_push_str({})", a.join(", "))
            }
            "x_list_push_ptr" => {
                let mut a = args.to_vec();
                if let Some(last) = a.last().cloned() {
                    let last_idx = a.len() - 1;
                    a[last_idx] = format!("__x_ptr_arg({})", last);
                }
                format!("__x_list_push_ptr({})", a.join(", "))
            }
            "__index__" => {
                if args.len() == 2 {
                    format!("__x_index({}, {})", args[0], args[1])
                } else {
                    "null".to_string()
                }
            }
            _ => format!("{}({})", name, args.join(", ")),
        }
    }

    /// If `value` is an XValue from list/string indexing, unbox to match `type_str`.
    fn maybe_unbox_list_get(value: &str, type_str: &str) -> String {
        let is_list_get = value.contains("x_list_get(")
            || value.contains("__x_list_get(")
            || value.contains("__x_index(")
            || (value.contains("__index__(") && !value.contains("x_from_str"));
        let is_as_ptr = value.contains("x_as_ptr(");
        if !is_list_get && !is_as_ptr {
            return value.to_string();
        }
        if type_str.starts_with('*') {
            let inner = if is_list_get {
                format!("x_as_ptr({})", value)
            } else {
                value.to_string()
            };
            return format!("@as({}, @ptrCast(@alignCast({})))", type_str, inner);
        }
        if !is_list_get {
            return value.to_string();
        }
        match type_str {
            "f32" | "f64" | "f128" => format!("x_as_double({})", value),
            "bool" => format!("(x_as_bool({}) != 0)", value),
            "[*:0]const u8" | "[*:0]u8" => format!("x_as_str({})", value),
            // i64 is the XValue handle width — leave indexed values boxed.
            // Only unbox if the value actually came from a list get AND needs
            // to be treated as an integer (not an XValue handle).
            "i64" | "i128" | "isize" | "u64" | "u128" | "usize" => {
                // If the value is already a list get returning XValue*, don't unbox
                if is_list_get && !is_as_ptr {
                    value.to_string()
                } else {
                    format!("@intCast(x_as_int({}))", value)
                }
            }
            _ => value.to_string(),
        }
    }

    /// 与字符串字面量比较时生成 `xStrEqLit`：长度在编译期已知，直接逐字节
    /// 比较并检查终止符，避免 span（strlen）与通用 eql。仅当另一侧是已知
    /// 字符串类型的变量/字面量时启用（保守，避免对整数句柄用指针比较）。
    fn zig_str_eq_literal(
        &self,
        lhs: &x_lir::Expression,
        rhs: &x_lir::Expression,
        lhs_str: &str,
        rhs_str: &str,
    ) -> Option<String> {
        fn str_lit(e: &x_lir::Expression) -> Option<&str> {
            match e {
                x_lir::Expression::Literal(x_lir::Literal::String(s)) => Some(s.as_str()),
                x_lir::Expression::Parenthesized(inner) => str_lit(inner),
                _ => None,
            }
        }
        let (lit, other, other_str) = if let Some(lit) = str_lit(lhs) {
            (lit, rhs, rhs_str)
        } else {
            let lit = str_lit(rhs)?;
            (lit, lhs, lhs_str)
        };
        if lit.len() > 8 || !lit.is_ascii() || lit.as_bytes().contains(&0) {
            return None;
        }
        if !self.zig_expr_is_string(other) {
            return None;
        }
        let escaped = lit.replace('\\', "\\\\").replace('"', "\\\"");
        Some(format!("xStrEqLit({}, \"{}\")", other_str, escaped))
    }

    /// 表达式是否已知为 X 字符串（C 字符串指针）。
    fn zig_expr_is_string(&self, expr: &x_lir::Expression) -> bool {
        match expr {
            x_lir::Expression::Literal(x_lir::Literal::String(_)) => true,
            x_lir::Expression::Variable(name) => {
                let key = name.strip_prefix('_').unwrap_or(name);
                self.temp_var_types
                    .get(name)
                    .or_else(|| self.temp_var_types.get(key))
                    .map(|t| {
                        matches!(
                            t.as_str(),
                            "[*:0]const u8" | "[*:0]u8" | "[*c]u8" | "[*c]const u8"
                        )
                    })
                    .unwrap_or(false)
            }
            x_lir::Expression::Parenthesized(inner) => self.zig_expr_is_string(inner),
            _ => false,
        }
    }

    /// Could this operand be a C string at runtime? Used to decide whether a
    /// comparison needs the content-comparing helpers.
    fn may_be_string(&self, expr: &x_lir::Expression) -> bool {
        use x_lir::Expression;
        match expr {
            Expression::Literal(x_lir::Literal::String(_)) => true,
            Expression::Parenthesized(_) if self.zig_expr_is_string(expr) => true,
            Expression::Variable(name) => {
                let key = name.strip_prefix('_').unwrap_or(name);
                let ty = self
                    .temp_var_types
                    .get(name)
                    .or_else(|| self.temp_var_types.get(key));
                ty.is_some_and(|t| {
                    t.starts_with('*') || t.starts_with("[*") || t.contains("XValue")
                })
            }
            // A call's result type is not tracked here; be conservative.
            Expression::Call(..)
            | Expression::Index(..)
            | Expression::Member(..)
            | Expression::PointerMember(..) => true,
            Expression::Cast(ty, _) => {
                let rendered = self.emit_lir_type(ty);
                rendered.starts_with('*') || rendered.starts_with("[*")
            }
            _ => false,
        }
    }

    /// 浮点算术中的操作数：整数表达式需要 `@floatFromInt`。整数字面量在
    /// Zig 中是 comptime 常量，可直接参与 f64 运算。
    fn zig_float_operand(&self, expr: &x_lir::Expression, emitted: &str) -> String {
        if self.expr_is_float(expr) || Self::is_int_literal_expr(expr) {
            return emitted.to_string();
        }
        // The operand's static type may not be visible here (class field
        // access, helper call returning f64, …). `__x_f64_arg` dispatches on
        // @TypeOf: floats go through @floatCast, integers through
        // @floatFromInt. A hard-coded @floatFromInt rejected f64 operands.
        format!("__x_f64_arg({})", emitted)
    }

    /// Zig type string of `expr` when it can be derived from tracked variable
    /// types, field layouts, or casts. Used only for float-vs-int dispatch in
    /// arithmetic; unknown expressions return None and fall back to
    /// `__x_f64_arg`, which decides from @TypeOf.
    fn expr_static_type_name(&self, expr: &x_lir::Expression) -> Option<String> {
        match expr {
            x_lir::Expression::Variable(name) => {
                let key = name.strip_prefix('_').unwrap_or(name);
                self.temp_var_types
                    .get(name)
                    .or_else(|| self.temp_var_types.get(key))
                    .cloned()
            }
            x_lir::Expression::Cast(ty, _) => Some(self.emit_lir_type(ty)),
            x_lir::Expression::Parenthesized(inner) => self.expr_static_type_name(inner),
            x_lir::Expression::Dereference(inner) => self
                .expr_static_type_name(inner)
                .map(|t| Self::strip_ptr_quals(&t).to_string()),
            x_lir::Expression::Member(obj, field)
            | x_lir::Expression::PointerMember(obj, field) => {
                self.member_static_type_name(obj, field)
            }
            x_lir::Expression::Literal(x_lir::Literal::Float(_) | x_lir::Literal::Double(_)) => {
                Some("f64".to_string())
            }
            x_lir::Expression::Call(callee, _) => match callee.as_ref() {
                x_lir::Expression::Variable(name) if Self::call_returns_f64(name) => {
                    Some("f64".to_string())
                }
                _ => None,
            },
            _ => None,
        }
    }

    fn member_static_type_name(&self, obj: &x_lir::Expression, field: &str) -> Option<String> {
        let obj_ty = self.expr_static_type_name(obj)?;
        let base = Self::strip_ptr_quals(&obj_ty);
        self.field_type_names
            .get(base)
            .and_then(|fields| fields.get(field))
            .cloned()
    }

    fn strip_ptr_quals(ty: &str) -> &str {
        let mut t = ty.trim();
        loop {
            if let Some(rest) = t.strip_prefix('*') {
                t = rest.trim();
            } else if let Some(rest) = t.strip_prefix('?') {
                t = rest.trim();
            } else {
                return t;
            }
        }
    }

    fn call_returns_f64(name: &str) -> bool {
        matches!(
            name,
            "x_as_double"
                | "x_list_get_double"
                | "x_list_get_double_unchecked"
                | "__x_list_get_double"
                | "sqrt"
                | "cbrt"
                | "pow"
                | "exp"
                | "exp2"
                | "log"
                | "log10"
                | "log2"
                | "sin"
                | "cos"
                | "tan"
                | "asin"
                | "acos"
                | "atan"
                | "atan2"
                | "sinh"
                | "cosh"
                | "tanh"
                | "hypot"
                | "ceil"
                | "floor"
                | "round"
                | "trunc"
                | "fabs"
                | "fmod"
                | "fmax"
                | "fmin"
                | "copysign"
        )
    }

    fn is_int_literal_expr(expr: &x_lir::Expression) -> bool {
        match expr {
            x_lir::Expression::Literal(
                x_lir::Literal::Integer(_)
                | x_lir::Literal::UnsignedInteger(_)
                | x_lir::Literal::Long(_)
                | x_lir::Literal::UnsignedLong(_)
                | x_lir::Literal::LongLong(_)
                | x_lir::Literal::UnsignedLongLong(_),
            ) => true,
            x_lir::Expression::Parenthesized(inner) => Self::is_int_literal_expr(inner),
            _ => false,
        }
    }

    /// Whether an expression should use floating-point `/` instead of `@divTrunc`.
    /// Zig 数组类型字符串 `[N]T` 的元素类型 `T`（含多维数组逐层剥离）。
    fn zig_array_elem_type(ty: &str) -> Option<&str> {
        let rest = ty.strip_prefix('[')?;
        let close = rest.find(']')?;
        let elem = &rest[close + 1..];
        (!elem.is_empty()).then_some(elem)
    }

    fn expr_is_float(&self, expr: &x_lir::Expression) -> bool {
        match expr {
            x_lir::Expression::Literal(x_lir::Literal::Float(_) | x_lir::Literal::Double(_)) => {
                true
            }
            x_lir::Expression::Variable(name) => {
                let key = name.strip_prefix('_').unwrap_or(name);
                self.temp_var_types
                    .get(name)
                    .or_else(|| self.temp_var_types.get(key))
                    .map(|t| matches!(t.as_str(), "f32" | "f64" | "f128"))
                    .unwrap_or(false)
            }
            x_lir::Expression::Cast(ty, _) => {
                matches!(self.emit_lir_type(ty).as_str(), "f32" | "f64" | "f128")
            }
            x_lir::Expression::Unary(_, inner) => self.expr_is_float(inner),
            // 定长数组索引：元素类型由数组局部声明的类型 `[N]T` 决定。
            x_lir::Expression::Index(arr, _) => {
                let arr_ty = match arr.as_ref() {
                    x_lir::Expression::Variable(name) => {
                        let key = name.strip_prefix('_').unwrap_or(name);
                        self.temp_var_types
                            .get(name)
                            .or_else(|| self.temp_var_types.get(key))
                            .cloned()
                    }
                    _ => None,
                };
                arr_ty
                    .and_then(|t| Self::zig_array_elem_type(&t).map(str::to_string))
                    .map(|t| matches!(t.as_str(), "f32" | "f64" | "f128"))
                    .unwrap_or(false)
            }
            x_lir::Expression::Member(obj, field)
            | x_lir::Expression::PointerMember(obj, field) => self
                .member_static_type_name(obj, field)
                .map(|t| matches!(t.as_str(), "f32" | "f64" | "f128"))
                .unwrap_or(false),
            x_lir::Expression::Call(callee, _) => match callee.as_ref() {
                x_lir::Expression::Variable(name) => Self::call_returns_f64(name),
                _ => false,
            },
            x_lir::Expression::Binary(
                x_lir::BinaryOp::Add
                | x_lir::BinaryOp::Subtract
                | x_lir::BinaryOp::Multiply
                | x_lir::BinaryOp::Divide,
                lhs,
                rhs,
            ) => self.expr_is_float(lhs) || self.expr_is_float(rhs),
            _ => false,
        }
    }

    // ========================================================================
    // Zig compiler invocation
    // ========================================================================

    /// Compile generated Zig code to executable
    pub fn compile_zig_code(&self, zig_code: &str, output_file: &Path) -> ZigResult<()> {
        use std::process::Command;

        // 捆绑的 C 运行时（与原生后端共用）。生成的 Zig 代码通过 extern 调用这些
        // 运行时函数（x_print/x_str_concat/x_from_* 等），因此需要一并编译链接，
        // 并链接 libc（运行时使用 printf/malloc 等）。
        const X_RUNTIME_SRC: &str = include_str!("../../../library/runtime/xrt.c");
        const X_RUNTIME_HDR: &str = include_str!("../../../library/runtime/xrt.h");

        // 首先写入 .zig 文件到输出目录
        let zig_file = output_file.with_extension("zig");
        std::fs::write(&zig_file, zig_code)?;

        // 获取输出目录（相对路径的 parent() 是空串，须归一化为 "."）
        let output_dir = output_file
            .parent()
            .filter(|p| !p.as_os_str().is_empty())
            .map(|p| p.to_path_buf())
            .unwrap_or_else(|| std::path::PathBuf::from("."));

        // 写出捆绑运行时到输出目录，供 zig 一并编译。
        let runtime_c = output_dir.join("xrt.c");
        let runtime_h = output_dir.join("xrt.h");
        std::fs::write(&runtime_h, X_RUNTIME_HDR)?;
        std::fs::write(&runtime_c, X_RUNTIME_SRC)?;

        // Zig 0.16: passing absolute paths while also setting current_dir to the
        // same folder triggers CacheCheckFailed / FileNotFound. Use basenames
        // relative to output_dir, and pin the emit path explicitly.
        let zig_name = zig_file.file_name().ok_or_else(|| {
            x_codegen::CodeGenError::CompilerError("output zig path has no file name".into())
        })?;
        let runtime_name = runtime_c.file_name().ok_or_else(|| {
            x_codegen::CodeGenError::CompilerError("runtime c path has no file name".into())
        })?;
        let out_name = output_file.file_name().ok_or_else(|| {
            x_codegen::CodeGenError::CompilerError("output binary path has no file name".into())
        })?;

        let mut cmd = Command::new("zig");
        cmd.arg("build-exe")
            .arg(zig_name)
            .arg(runtime_name)
            .arg("-lc")
            .arg("-O")
            .arg(if self.config.optimize {
                "ReleaseFast"
            } else {
                "Debug"
            })
            .arg(format!("-femit-bin={}", out_name.to_string_lossy()));

        // Add target if not native
        if self.config.target != ZigTarget::Native {
            cmd.arg("-target").arg(self.config.target.as_zig_target());
        }

        // Debug info is already included in Debug optimization mode
        // The -g flag format changed in Zig 0.15+, and Debug mode includes debug info by default

        // 在输出目录中运行编译，这样生成的可执行文件会在正确位置
        cmd.current_dir(&output_dir);

        let output = cmd.output()?;

        if !output.status.success() {
            // Remove a partial/corrupt emit so callers do not try to exec junk.
            if let Err(err) = std::fs::remove_file(output_file) {
                log::warn!(
                    "failed to remove partial output {}: {err}",
                    output_file.display()
                );
            }
            let stderr = String::from_utf8_lossy(&output.stderr);
            let stdout = String::from_utf8_lossy(&output.stdout);
            return Err(x_codegen::CodeGenError::CompilerError(format!(
                "Zig compiler failed:\nstdout: {}\nstderr: {}",
                stdout, stderr
            )));
        }

        Ok(())
    }
}

// ============================================================================
// 实现 CodeGenerator trait
// ============================================================================

impl x_codegen::CodeGenerator for ZigBackend {
    type Config = ZigBackendConfig;
    type Error = x_codegen::CodeGenError;

    fn new(config: Self::Config) -> Self {
        ZigBackend::new(config)
    }

    fn generate_from_lir(
        &mut self,
        lir: &x_lir::Program,
    ) -> Result<x_codegen::CodegenOutput, Self::Error> {
        ZigBackend::generate_from_lir(self, lir)
    }
}

// ============================================================================
// LIR 辅助函数
// ============================================================================

impl ZigBackend {
    /// 渲染 extern 声明中的类型。Zig 的 `extern fn` 不能是泛型，且未解析的具名
    /// 类型（泛型参数 `T`、装箱运行时类型 `Result`/`Option`/`XValue` 等）没有
    /// 对应的 Zig 声明，统一按不透明机器字 `i64` 处理（与具体类型被降级为整数的
    /// 既有行为一致）。
    fn emit_extern_lir_type(&self, type_: &x_lir::Type) -> String {
        match type_ {
            x_lir::Type::Named(_) => "i64".to_string(),
            x_lir::Type::Qualified(q, inner) => {
                if q.is_const {
                    if let x_lir::Type::Pointer(p) = inner.as_ref() {
                        if matches!(p.as_ref(), x_lir::Type::Char | x_lir::Type::Uchar) {
                            return "[*:0]const u8".to_string();
                        }
                    }
                }
                self.emit_extern_lir_type(inner)
            }
            x_lir::Type::Pointer(inner) => match inner.as_ref() {
                // `char**` (getline): mutable nullable inner pointer.
                x_lir::Type::Pointer(inner2)
                    if matches!(inner2.as_ref(), x_lir::Type::Char | x_lir::Type::Uchar) =>
                {
                    "*[*c]u8".to_string()
                }
                // libc `const char*` APIs (strlen, …): accept X strings.
                x_lir::Type::Char | x_lir::Type::Uchar => "[*:0]const u8".to_string(),
                x_lir::Type::Named(_) => "i64".to_string(),
                // C `void*` parameters may be null; an optional pointer is the
                // Zig spelling of that C type. (Parameter positions alone use
                // the optional form; returns stay non-optional below.)
                x_lir::Type::Void => "*anyopaque".to_string(),
                _ => format!("*{}", self.emit_extern_lir_type(inner)),
            },
            // A callback parameter is a pointer to a function, not the
            // function type itself (`fn(i64) i64` is not a runtime value).
            // C callbacks need an explicit calling convention so that a
            // function declared in this module (`fn cmp(...)`) coerces to
            // the pointer type without a compile error.
            x_lir::Type::FunctionPointer(ret, params) => {
                let param_str = params
                    .iter()
                    .map(|t| self.emit_extern_lir_type(t))
                    .collect::<Vec<_>>()
                    .join(", ");
                format!(
                    "*const fn({}) callconv(.c) {}",
                    param_str,
                    self.emit_extern_lir_type(ret)
                )
            }
            other => self.emit_lir_type(other),
        }
    }

    /// 外部函数返回位置的世界类型。
    ///
    /// `emit_extern_lir_type` 把 `*character` 形参渲染成 `[*:0]const u8`
    /// （libc `const char*` 习惯，字符串字面量可直接传）。但 X 的 `*character`
    /// 是可变 `char*`，局部/字面量槽位按 `[*c]u8` 发射；返回位置若用
    /// `[*:0]const u8`，调用点赋值会因为丢掉 const 而编译失败
    /// （"cast discards const qualifier"）。返回位置改用可变指针，
    /// 只在绝对迂腐的 `const char*` 场合才与形参一致。
    fn emit_extern_lir_return_type(&self, type_: &x_lir::Type) -> String {
        match type_ {
            x_lir::Type::Pointer(inner)
                if matches!(inner.as_ref(), x_lir::Type::Char | x_lir::Type::Uchar) =>
            {
                "[*c]u8".to_string()
            }
            _ => self.emit_extern_lir_type(type_),
        }
    }

    /// 发出外部函数声明（来自 LIR）
    fn emit_lir_extern_function(&mut self, extern_func: &x_lir::ExternFunction) -> ZigResult<()> {
        // 注意：Zig 的 `extern fn` 不支持类型参数，泛型外部函数的类型参数在此
        // 被丢弃，相关类型按不透明字处理（见 emit_extern_lir_type）。
        let params = if extern_func.parameters.is_empty() {
            Vec::new()
        } else {
            extern_func
                .parameters
                .iter()
                .enumerate()
                .map(|(i, param_type)| {
                    format!("arg{}: {}", i, self.emit_extern_lir_type(param_type))
                })
                .collect::<Vec<_>>()
        };

        let full_params = format!("({})", params.join(", "));

        let symbol = extern_function_symbol(&extern_func.name);
        // `abort` is declared `-> never` in the prelude. Zig only treats a
        // call as diverging when the extern itself is `noreturn`, so the
        // enclosing `switch` arm is otherwise considered fallthrough.
        let return_type = if symbol == "abort" {
            "noreturn".to_string()
        } else {
            self.emit_extern_lir_return_type(&extern_func.return_type)
        };
        // POSIX getline is unavailable in the Windows C runtime; xrt.c
        // provides a portable x_getline with the same contract.
        match &extern_func.abi {
            Some(abi) if abi == "C" => {
                self.line(&format!(
                    "pub extern \"c\" fn {}{} {};",
                    symbol, full_params, return_type
                ))?;
            }
            Some(abi) => {
                self.line(&format!(
                    "pub extern \"{}\" fn {}{} {};",
                    abi, symbol, full_params, return_type
                ))?;
            }
            None => {
                self.line(&format!(
                    "extern fn {}{} {};",
                    symbol, full_params, return_type
                ))?;
            }
        }
        Ok(())
    }

    /// 发出全局变量（来自 LIR）
    fn emit_lir_global_var(&mut self, global_var: &x_lir::GlobalVar) -> ZigResult<()> {
        let type_str = if let Some(_abi) = &global_var.extern_abi {
            self.emit_extern_lir_type(&global_var.type_)
        } else {
            self.emit_lir_type(&global_var.type_)
        };
        if let Some(abi) = &global_var.extern_abi {
            // `stdin`/`stdout`/`stderr` are macros rather than linkable data
            // symbols on Windows.  Emit accessor functions provided by xrt.c
            // and rewrite uses in `emit_lir_expression` accordingly.
            if let Some(accessor) = extern_stream_accessor(&global_var.name) {
                self.line(&format!(
                    "pub extern \"{}\" fn {}() {};",
                    abi, accessor, type_str
                ))?;
                return Ok(());
            }
            self.line(&format!(
                "pub extern \"{}\" var {}: {};",
                abi, global_var.name, type_str
            ))?;
            return Ok(());
        }
        if let Some(initializer) = &global_var.initializer {
            let init_str = self.emit_lir_expression(initializer)?;
            self.line(&format!(
                "pub var {} : {} = {};",
                global_var.name, type_str, init_str
            ))?;
        } else {
            self.line(&format!(
                "pub var {} : {} = undefined;",
                global_var.name, type_str
            ))?;
        }
        Ok(())
    }

    /// 发出结构体定义（来自 LIR）
    fn emit_lir_struct(&mut self, struct_def: &x_lir::Struct) -> ZigResult<()> {
        self.line(&format!("pub const {} = struct {{", struct_def.name))?;
        self.indent();

        for field in &struct_def.fields {
            let type_str = self.emit_lir_type(&field.type_);
            self.line(&format!("{}: {},", field.name, type_str))?;
        }

        self.dedent();
        self.line("};")?;
        self.line("")?;
        Ok(())
    }

    /// 发出枚举定义（来自 LIR）
    fn emit_lir_enum(&mut self, enum_def: &x_lir::Enum) -> ZigResult<()> {
        self.line(&format!("pub const {} = enum {{", enum_def.name))?;
        self.indent();

        for variant in &enum_def.variants {
            if let Some(value) = variant.value {
                self.line(&format!("{} = {},", variant.name, value))?;
            } else {
                self.line(&format!("{},", variant.name))?;
            }
        }

        self.dedent();
        self.line("};")?;
        self.line("")?;
        Ok(())
    }

    /// 发出类定义（来自 LIR）- Zig struct with optional vtable pointer
    fn emit_lir_class(&mut self, class_def: &x_lir::Class) -> ZigResult<()> {
        self.line(&format!("pub const {} = struct {{", class_def.name))?;
        self.indent();

        if class_def.has_vtable {
            self.line("__vtable: *const anyopaque,")?;
        }

        for field in &class_def.fields {
            let type_str = self.emit_lir_type(&field.type_);
            self.line(&format!("{}: {},", field.name, type_str))?;
        }

        self.dedent();
        self.line("};")?;
        self.line("")?;
        Ok(())
    }

    /// 发出虚表定义（来自 LIR）
    fn emit_lir_vtable(&mut self, vtable_def: &x_lir::VTable) -> ZigResult<()> {
        self.line(&format!("// VTable for class {}", vtable_def.class_name))?;
        self.line(&format!("const {} = struct {{", vtable_def.name))?;
        self.indent();

        for entry in &vtable_def.entries {
            let param_str = entry
                .function_type
                .param_types
                .iter()
                .map(|t| self.emit_lir_type(t))
                .collect::<Vec<_>>()
                .join(", ");
            let ret_str = self.emit_lir_type(&entry.function_type.return_type);
            self.line(&format!(
                "{}: *const fn({}) {},",
                entry.method_name, param_str, ret_str
            ))?;
        }

        self.dedent();
        self.line("};")?;
        self.line("")?;
        Ok(())
    }

    /// 发出类型别名（来自 LIR）
    fn emit_lir_type_alias(&mut self, alias: &x_lir::TypeAlias) -> ZigResult<()> {
        let ty = self.emit_lir_type(&alias.type_);
        self.line(&format!("const {} = {};", alias.name, ty))?;
        Ok(())
    }

    /// 发出新类型（来自 LIR）
    fn emit_lir_newtype(&mut self, newtype: &x_lir::Newtype) -> ZigResult<()> {
        let inner_ty = self.emit_lir_type(&newtype.type_);
        self.line(&format!("const {} = struct {{", newtype.name))?;
        self.indent();
        self.line(&format!("value: {},", inner_ty))?;
        self.dedent();
        self.line("};")?;
        self.line("")?;
        Ok(())
    }

    /// 发出 trait 定义（来自 LIR）- Zig uses comptime interfaces
    fn emit_lir_trait(&mut self, trait_def: &x_lir::Trait) -> ZigResult<()> {
        self.line(&format!(
            "// trait {} (Zig uses comptime interfaces)",
            trait_def.name
        ))?;
        for method in &trait_def.methods {
            let params: Vec<String> = method
                .parameters
                .iter()
                .map(|p| format!("{}: {}", p.name, self.emit_lir_type(&p.type_)))
                .collect();
            let ret = if let Some(ret_ty) = &method.return_type {
                self.emit_lir_type(ret_ty)
            } else {
                "void".to_string()
            };
            self.line(&format!(
                "//   fn {}({}) {}",
                method.name,
                params.join(", "),
                ret
            ))?;
        }
        Ok(())
    }

    /// 发出 effect 定义（来自 LIR）
    fn emit_lir_effect(&mut self, effect_def: &x_lir::Effect) -> ZigResult<()> {
        self.line(&format!("// effect {}", effect_def.name))?;
        for op in &effect_def.operations {
            let params: Vec<String> = op
                .parameters
                .iter()
                .map(|p| format!("{}: {}", p.name, self.emit_lir_type(&p.type_)))
                .collect();
            let ret = if let Some(ret_ty) = &op.return_type {
                self.emit_lir_type(ret_ty)
            } else {
                "void".to_string()
            };
            self.line(&format!(
                "//   fn {}({}) {}",
                op.name,
                params.join(", "),
                ret
            ))?;
        }
        Ok(())
    }

    /// 发出 impl 定义（来自 LIR）- namespace functions
    fn emit_lir_impl(&mut self, impl_def: &x_lir::Impl) -> ZigResult<()> {
        let target = self.emit_lir_type(&impl_def.target_type);
        self.line(&format!("// impl {} for {}", impl_def.trait_name, target))?;
        for method in &impl_def.methods {
            self.emit_lir_function(method)?;
            self.line("")?;
        }
        Ok(())
    }

    /// 发出导入声明（来自 LIR）
    fn emit_lir_import(&mut self, import: &x_lir::Import) -> ZigResult<()> {
        // In Zig, imports are @import("module")
        let module = &import.module_path;
        if import.symbols.is_empty() || import.import_all {
            self.line(&format!(
                "const {} = @import(\"{}\");",
                module.replace(['/', '.'], "_"),
                module
            ))?;
        } else {
            for (sym, alias) in &import.symbols {
                let local_name = alias.as_deref().unwrap_or(sym);
                self.line(&format!(
                    "const {} = @import(\"{}\").{};",
                    local_name, module, sym
                ))?;
            }
        }
        Ok(())
    }

    /// 发出函数定义（来自 LIR）
    fn emit_lir_function(&mut self, func: &x_lir::Function) -> ZigResult<()> {
        // 类型参数在 LIR 里已被擦除（未解析的具名类型统一发射为 i64），调用点
        // 也从不传递类型实参，因此 Zig 形参列表不能包含 `T: type`——否则调用
        // 点会因参数个数不匹配而报错。泛型函数按具体机器字发射。

        let params = if func.parameters.is_empty() {
            Vec::new()
        } else {
            func.parameters
                .iter()
                .map(|p| format!("{}: {}", p.name, self.emit_lir_type(&p.type_)))
                .collect::<Vec<_>>()
        };

        let return_type = self.emit_lir_type(&func.return_type);
        // main 函数在 Zig 中必须返回 void 或 error!void
        // 如果是 main 函数且返回 Integer (通常是 0)，转换为 !void
        let return_type = if func.name == "main" && return_type != "void" {
            "!void".to_string()
        } else {
            return_type
        };
        let pub_str = if func.name == "main" { "pub " } else { "" };

        // 记录当前正在发射的函数名
        self.current_function_name = func.name.clone();
        self.current_fn_returns_void =
            matches!(func.return_type, x_lir::Type::Void) && func.name != "main";
        self.declared_temp_vars.clear();
        self.temp_var_types.clear();
        for param in &func.parameters {
            self.temp_var_types
                .insert(param.name.clone(), self.emit_lir_type(&param.type_));
        }
        self.collect_var_types_from_block(&func.body);
        // Rewrite the body before counting temp uses so temporaries removed by
        // the fusion passes are not hoisted as unused declarations.
        let transformed_body =
            Self::transform_xvalue_method_calls(func.body.clone(), &self.temp_var_types);
        self.temp_assignment_counts = Self::collect_temp_assignment_counts(&transformed_body);
        self.temp_use_counts = Self::collect_temp_use_counts(&transformed_body);
        self.used_params = func
            .parameters
            .iter()
            .filter(|param| Self::block_uses_variable(&func.body, &param.name))
            .map(|param| param.name.clone())
            .collect();
        self.used_type_params = func
            .type_params
            .iter()
            .filter(|type_param| Self::function_uses_type_param(func, type_param))
            .cloned()
            .collect();

        // Combine type params and regular params into a single Zig parameter list
        let full_params = params.join(", ");
        let full_params = format!("({})", full_params);
        // C 回调实参要求被调函数的定义与 `*const fn(...) callconv(.c)` 一致。
        let callconv = if self.c_callback_fns.contains(&func.name) {
            " callconv(.c)"
        } else {
            ""
        };
        self.line(&format!(
            "{}fn {}{}{} {} {{",
            pub_str, func.name, full_params, callconv, return_type
        ))?;
        self.indent();

        if self.emit_runtime_helper_body(func)? {
            self.dedent();
            self.line("}")?;
            return Ok(());
        }


        // 定长数组形参：复制到可变局部（值语义 + Zig 形参不可赋值）。
        self.array_param_copies.clear();
        for param in &func.parameters {
            let is_array = matches!(param.type_, x_lir::Type::Array(_, Some(_)));
            if !is_array || !self.used_params.contains(&param.name) {
                continue;
            }
            let copy = format!("_xa_{}", param.name);
            let ty = self.emit_lir_type(&param.type_);
            // 只在函数体写入该形参时使用 var；否则 Zig 报
            // "local variable is never mutated"。
            let mutated = Self::block_writes_variable(&func.body, &param.name);
            let kw = if mutated { "var" } else { "const" };
            self.line(&format!("{} {} : {} = {};", kw, copy, ty, param.name))?;
            self.array_param_copies.insert(param.name.clone(), copy);
        }

        for param in &func.parameters {
            if !self.used_params.contains(&param.name) {
                self.line(&format!("_ = {};", param.name))?;
            }
        }

        // 在函数作用域预声明所有会被赋值/使用的临时变量，避免嵌套块作用域问题。
        let mut hoist: Vec<(String, String, usize)> = Vec::new();
        for (name, ty) in &self.temp_var_types {
            let is_temp = (name.starts_with('t')
                && name.len() > 1
                && name[1..].chars().all(|c| c.is_ascii_digit()))
                || (name.starts_with("_t")
                    && name.len() > 2
                    && name[2..].chars().all(|c| c.is_ascii_digit()));
            if !is_temp {
                continue;
            }
            let var_name = if name.starts_with('t') && !name.starts_with("_t") {
                format!("_{}", name)
            } else {
                name.clone()
            };
            let uses = self.temp_use_counts.get(&var_name).copied().unwrap_or(0);
            let assigns = self
                .temp_assignment_counts
                .get(&var_name)
                .copied()
                .unwrap_or(0);
            // Hoist if used, or multi-assigned across blocks (phi-style).
            if uses == 0 && assigns <= 1 {
                continue;
            }
            hoist.push((var_name, ty.clone(), uses));
        }
        hoist.sort_by(|a, b| a.0.cmp(&b.0));
        for (var_name, ty, uses) in hoist {
            self.declared_temp_vars.insert(var_name.clone());
            self.line(&format!("var {} : {} = undefined;", var_name, ty))?;
            // Zig rejects never-read locals. Only write-only hoisted temps
            // need a discard, and it must be an address discard: a value
            // discard (`_ = t`) is rejected as pointless once the variable is
            // assigned. Read temps skip this entirely, so they stay in
            // registers in hot loops.
            if uses == 0 {
                self.line(&format!("_ = &{};", var_name))?;
            }
        }

        // Emit function body
        self.emit_lir_block(&transformed_body)?;

        self.dedent();
        self.line("}")?;
        Ok(())
    }

    fn emit_runtime_helper_body(&mut self, _func: &x_lir::Function) -> ZigResult<bool> {
        // No language-API bodies here — println/print/panic/assert come from
        // std.prelude (and libc FFI), compiled like ordinary functions.
        Ok(false)
    }

    /// 发出块（来自 LIR）
    fn emit_lir_block(&mut self, block: &x_lir::Block) -> ZigResult<()> {
        for stmt in &block.statements {
            self.emit_lir_statement(stmt)?;
        }
        Ok(())
    }

    /// Emit a loop, applying this function's precomputed hoist plan (if any).
    ///
    /// A planned loop is wrapped so the list descriptor is resolved once:
    ///
    /// ```zig
    /// const __xl13_d = __x_list_data(_t13);
    /// const __xl13_l = x_list_len(_t13);
    /// <loop, with slot accesses rewritten>
    /// ```
    ///
    /// Unplanned loops are emitted unchanged.
    fn emit_planned_loop(
        &mut self,
        bodies: &[&x_lir::Statement],
        emit_loop: impl FnOnce(&mut Self) -> ZigResult<()>,
    ) -> ZigResult<()> {
        let plan = self
            .loop_plans
            .get(self.loop_plan_cursor)
            .cloned()
            .flatten();
        self.loop_plan_cursor += 1;
        let Some(plan) = plan else {
            // A nested loop without its own plan must not rewrite accesses to
            // an enclosing loop's descriptor: that descriptor is not visible
            // here (only loops planned by themselves get one emitted).
            let previous = self.active_plan.take();
            let result = emit_loop(self);
            self.active_plan = previous;
            return result;
        };

        let _ = bodies;
        // Only lists whose accesses this loop itself rewrites get a
        // descriptor: a nested loop is emitted by its own
        // `emit_planned_loop`, and an unused `const` is rejected by Zig.
        let used: std::collections::HashSet<String> = plan
            .vars
            .iter()
            .filter(|v| bodies.iter().any(|b| self.stmt_uses_slot(b, &v.receiver)))
            .map(|v| v.receiver.clone())
            .collect();
        if used.is_empty() {
            let previous = self.active_plan.take();
            let result = emit_loop(self);
            self.active_plan = previous;
            return result;
        }
        self.line("{")?;
        self.indent();
        for v in &plan.vars {
            if !used.contains(&v.receiver) {
                continue;
            }
            // The emitter renders `tN` locals as `_tN`; parameters keep their
            // `argN` spelling.
            let handle = render_receiver(&v.receiver, &zig_var_name);
            let key = plan.key(&v.receiver);
            self.line(&format!("const {key}_d = __x_list_data({handle});"))?;
            // The pinned length is only needed by checked or guarded access;
            // a loop whose uses are all explicit unchecked accesses must not
            // declare it (Zig rejects unused constants).
            let needs_len = bodies
                .iter()
                .any(|b| self.stmt_has_checked_slot(b, &v.receiver));
            if needs_len {
                self.line(&format!("const {key}_l = x_list_len({handle});"))?;
            }
        }
        // One loop-invariant range proof per loop: every guarded list's
        // condition is combined into a single boolean so the optimiser
        // unswitches on one branch instead of per list (guarded helpers fall
        // back to their checked form when it is false).
        let guarded: Vec<&crate::list_view::PlannedVar> = plan
            .vars
            .iter()
            .filter(|v| used.contains(&v.receiver) && v.guard.is_some())
            .collect();
        if !guarded.is_empty() {
            let mut conds: Vec<String> = Vec::new();
            for v in &guarded {
                let guard = v.guard.as_ref().expect("guarded");
                let key = plan.key(&v.receiver);
                let iv = render_receiver(&guard.iv, &zig_var_name);
                let bound = match &guard.bound {
                    crate::list_view::GuardBound::Literal(n) => format!("@as(i128, {n})"),
                    crate::list_view::GuardBound::Var(name) => {
                        format!("@as(i128, {})", render_receiver(name, &zig_var_name))
                    }
                };
                let mut cond = format!("{iv} >= 0");
                for base in &guard.bases {
                    let rendered = self.emit_lir_expression(&base.expr)?;
                    let m = base.m;
                    let adjust = guard.upper_adjust;
                    cond.push_str(&format!(
                        " and @as(i128, ({rendered})) >= 0 and @as(i128, {m}) * (@as(i128, {bound}) + @as(i128, {adjust})) + @as(i128, ({rendered})) < @as(i128, {key}_l)"
                    ));
                }
                conds.push(format!("({cond})"));
            }
            self.line(&format!(
                "const __xl{}_ok = {};",
                plan.id,
                conds.join(" and ")
            ))?;
        }
        // A nested loop installs its own plan; restore the enclosing one
        // afterwards so the outer loop's remaining accesses still rewrite.
        let previous_plan = self.active_plan.replace(plan);
        emit_loop(self)?;
        self.active_plan = previous_plan;
        self.dedent();
        self.line("}")
    }

    /// True when the statement directly contains a slot-helper call whose
    /// receiver is `lir_name`. Nested loops are excluded: their accesses are
    /// rewritten by their own plan, so their outer descriptor would be unused.
    fn stmt_uses_slot(&self, stmt: &x_lir::Statement, lir_name: &str) -> bool {
        use x_lir::{Expression, Statement};
        fn expr_uses(expr: &Expression, lir_name: &str) -> bool {
            match expr {
                Expression::Call(callee, args) => {
                    if let Expression::Variable(func) = callee.as_ref() {
                        let is_slot = crate::list_view::ListKind::from_get(func).is_some()
                            || crate::list_view::ListKind::from_set(func).is_some();
                        if is_slot
                            && args
                                .first()
                                .is_some_and(|a| crate::list_view::receiver_matches(a, lir_name))
                        {
                            return true;
                        }
                    }
                    args.iter().any(|a| expr_uses(a, lir_name))
                }
                Expression::Binary(_, a, b)
                | Expression::Index(a, b)
                | Expression::Assign(a, b) => expr_uses(a, lir_name) || expr_uses(b, lir_name),
                Expression::AssignOp(_, _, rhs) => expr_uses(rhs, lir_name),
                Expression::Unary(_, a)
                | Expression::Cast(_, a)
                | Expression::Parenthesized(a)
                | Expression::AddressOf(a)
                | Expression::Dereference(a)
                | Expression::Member(a, _)
                | Expression::PointerMember(a, _) => expr_uses(a, lir_name),
                Expression::Ternary(a, b, c) => {
                    expr_uses(a, lir_name) || expr_uses(b, lir_name) || expr_uses(c, lir_name)
                }
                Expression::Comma(items) => items.iter().any(|i| expr_uses(i, lir_name)),
                _ => false,
            }
        }
        match stmt {
            Statement::Expression(e) => expr_uses(e, lir_name),
            Statement::Return(Some(e)) => expr_uses(e, lir_name),
            Statement::Variable(v) => v
                .initializer
                .as_ref()
                .is_some_and(|i| expr_uses(i, lir_name)),
            Statement::Compound(b) => b
                .statements
                .iter()
                .any(|s| self.stmt_uses_slot(s, lir_name)),
            Statement::If(i) => {
                expr_uses(&i.condition, lir_name)
                    || self.stmt_uses_slot(&i.then_branch, lir_name)
                    || i.else_branch
                        .as_ref()
                        .map(|e| self.stmt_uses_slot(e, lir_name))
                        .unwrap_or(false)
            }
            // A nested loop is emitted by its own `emit_planned_loop`; its
            // accesses belong to that plan, not this one.
            Statement::While(_) | Statement::DoWhile(_) | Statement::For(_) => false,
            Statement::Switch(s) => {
                expr_uses(&s.expression, lir_name)
                    || s.cases
                        .iter()
                        .any(|c| self.stmt_uses_slot(&c.body, lir_name))
            }
            Statement::Match(m) => {
                expr_uses(&m.scrutinee, lir_name)
                    || m.cases
                        .iter()
                        .flat_map(|c| c.body.statements.iter())
                        .any(|s| self.stmt_uses_slot(s, lir_name))
            }
            Statement::Try(t) => t
                .body
                .statements
                .iter()
                .chain(
                    t.catch_clauses
                        .iter()
                        .flat_map(|c| c.body.statements.iter()),
                )
                .any(|s| self.stmt_uses_slot(s, lir_name)),
            _ => false,
        }
    }

    /// True when the statement directly contains a *checked* (non-`unsafe`)
    /// slot-helper call for `lir_name`; unchecked accesses never consult the
    /// pinned length.
    fn stmt_has_checked_slot(&self, stmt: &x_lir::Statement, lir_name: &str) -> bool {
        use x_lir::{Expression, Statement};
        fn expr_uses(expr: &Expression, lir_name: &str) -> bool {
            match expr {
                Expression::Call(callee, args) => {
                    if let Expression::Variable(func) = callee.as_ref() {
                        let is_slot = (crate::list_view::ListKind::from_get(func).is_some()
                            || crate::list_view::ListKind::from_set(func).is_some())
                            && !func.ends_with("_unchecked");
                        if is_slot
                            && args
                                .first()
                                .is_some_and(|a| crate::list_view::receiver_matches(a, lir_name))
                        {
                            return true;
                        }
                    }
                    args.iter().any(|a| expr_uses(a, lir_name))
                }
                Expression::Binary(_, a, b)
                | Expression::Index(a, b)
                | Expression::Assign(a, b) => expr_uses(a, lir_name) || expr_uses(b, lir_name),
                Expression::AssignOp(_, _, rhs) => expr_uses(rhs, lir_name),
                Expression::Unary(_, a)
                | Expression::Cast(_, a)
                | Expression::Parenthesized(a)
                | Expression::AddressOf(a)
                | Expression::Dereference(a)
                | Expression::Member(a, _)
                | Expression::PointerMember(a, _) => expr_uses(a, lir_name),
                Expression::Ternary(a, b, c) => {
                    expr_uses(a, lir_name) || expr_uses(b, lir_name) || expr_uses(c, lir_name)
                }
                Expression::Comma(items) => items.iter().any(|i| expr_uses(i, lir_name)),
                _ => false,
            }
        }
        match stmt {
            Statement::Expression(e) => expr_uses(e, lir_name),
            Statement::Return(Some(e)) => expr_uses(e, lir_name),
            Statement::Variable(v) => v
                .initializer
                .as_ref()
                .is_some_and(|i| expr_uses(i, lir_name)),
            Statement::Compound(b) => b
                .statements
                .iter()
                .any(|s| self.stmt_has_checked_slot(s, lir_name)),
            Statement::If(i) => {
                expr_uses(&i.condition, lir_name)
                    || self.stmt_has_checked_slot(&i.then_branch, lir_name)
                    || i.else_branch
                        .as_ref()
                        .map(|e| self.stmt_has_checked_slot(e, lir_name))
                        .unwrap_or(false)
            }
            Statement::While(_) | Statement::DoWhile(_) | Statement::For(_) => false,
            Statement::Switch(s) => {
                expr_uses(&s.expression, lir_name)
                    || s.cases
                        .iter()
                        .any(|c| self.stmt_has_checked_slot(&c.body, lir_name))
            }
            Statement::Match(m) => {
                expr_uses(&m.scrutinee, lir_name)
                    || m.cases
                        .iter()
                        .flat_map(|c| c.body.statements.iter())
                        .any(|s| self.stmt_has_checked_slot(s, lir_name))
            }
            Statement::Try(t) => t
                .body
                .statements
                .iter()
                .chain(
                    t.catch_clauses
                        .iter()
                        .flat_map(|c| c.body.statements.iter()),
                )
                .any(|s| self.stmt_has_checked_slot(s, lir_name)),
            _ => false,
        }
    }

    /// Rewrite a slot-helper call to the hoisted form when the receiver is a
    /// proven list of the active loop plan.
    fn planned_list_call(&mut self, name: &str, args: &[String]) -> Option<String> {
        use crate::list_view::ListKind;
        let plan = self.active_plan.as_ref()?;
        let receiver = args.first()?;
        let planned = plan
            .vars
            .iter()
            .find(|v| render_receiver(&v.receiver, &zig_var_name) == *receiver)?;
        let kind = ListKind::from_get(name).or_else(|| ListKind::from_set(name))?;
        if kind != planned.kind {
            return None;
        }
        let key = plan.key(&planned.receiver);
        let suffix = kind.zig_suffix();
        if name.ends_with("_unchecked") {
            if ListKind::from_get(name).is_some() {
                if args.len() != 2 {
                    return None;
                }
                return Some(format!("__x_lv_get_{suffix}d_uc({key}_d, {})", args[1]));
            }
            if args.len() != 3 {
                return None;
            }
            return Some(format!(
                "__x_lv_set_{suffix}d_uc({key}_d, {}, {})",
                args[1], args[2]
            ));
        }
        if ListKind::from_get(name).is_some() {
            if args.len() != 2 {
                return None;
            }
            if planned.guard.is_some() {
                return Some(format!(
                    "__x_lv_get_{suffix}d_ok({key}_d, {key}_l, __xl{}_ok, {})",
                    plan.id, args[1]
                ));
            }
            Some(format!(
                "__x_lv_get_{suffix}d({key}_d, {key}_l, {})",
                args[1]
            ))
        } else {
            if args.len() != 3 {
                return None;
            }
            if planned.guard.is_some() {
                return Some(format!(
                    "__x_lv_set_{suffix}d_ok({key}_d, {key}_l, __xl{}_ok, {}, {})",
                    plan.id, args[1], args[2]
                ));
            }
            Some(format!(
                "__x_lv_set_{suffix}d({key}_d, {key}_l, {}, {})",
                args[1], args[2]
            ))
        }
    }

    /// Finds the top-level `=` of an assignment expression rendered as a
    /// statement. A substring test is wrong here: the right-hand side may
    /// itself contain `==` or `=>`, which previously made a field assignment
    /// fall through to `_ = (... = ...)`, invalid Zig.
    fn top_level_assignment(expression: &str) -> Option<usize> {
        let bytes = expression.as_bytes();
        let mut depth = 0usize;
        let mut index = 0usize;
        while index < bytes.len() {
            match bytes[index] {
                b'"' | b'\'' => {
                    let quote = bytes[index];
                    index += 1;
                    while index < bytes.len() {
                        if bytes[index] == b'\\' {
                            index += 2;
                            continue;
                        }
                        if bytes[index] == quote {
                            break;
                        }
                        index += 1;
                    }
                }
                b'(' | b'[' | b'{' => depth += 1,
                b')' | b']' | b'}' => depth = depth.saturating_sub(1),
                b' ' if depth == 0 && bytes.get(index + 1) == Some(&b'=') => {
                    let after = bytes.get(index + 2).copied();
                    let before = index.checked_sub(1).and_then(|i| bytes.get(i)).copied();
                    let is_operator = matches!(after, Some(b'=' | b'>'))
                        || matches!(before, Some(b'=' | b'!' | b'<' | b'>'));
                    if !is_operator {
                        return Some(index + 1);
                    }
                }
                _ => {}
            }
            index += 1;
        }
        None
    }

    /// 发出语句（来自 LIR）
    fn emit_lir_statement(&mut self, stmt: &x_lir::Statement) -> ZigResult<()> {
        match stmt {
            x_lir::Statement::Expression(expr) => {
                let expr_str = self.emit_lir_expression(expr)?;
                // 处理赋值表达式，检测是否是 void 返回的内置函数调用
                // 格式可能是: (t0 = std.debug.print(...))
                let inner = if expr_str.starts_with("(") && expr_str.ends_with(")") {
                    &expr_str[1..expr_str.len() - 1]
                } else {
                    &expr_str
                };

                // 检测是否是 void 返回的调用
                // 注意：println 被 emit_builtin_or_call 转换为 std.debug.print
                let is_void_call = inner.contains("std.debug.print");

                if is_void_call {
                    // 提取变量名并记录，以便后续跳过变量声明
                    // 格式可能是 "_t0 = std.debug.print(...)" 或 "t0 = std.debug.print(...)"
                    if let Some(eq_pos) = inner.find(" = ") {
                        let var_name = inner[..eq_pos].trim();
                        // 去掉前导下划线，存储不带下划线的版本
                        #[allow(clippy::manual_strip)]
                        let clean_name = if var_name.starts_with('_') {
                            var_name[1..].to_string()
                        } else {
                            var_name.to_string()
                        };
                        // 同时存储带下划线和不带下划线的版本
                        self.void_call_vars.insert(clean_name.clone());
                        self.void_call_vars.insert(format!("_{}", clean_name));
                        self.void_call_vars.insert(var_name.to_string());
                    }
                    // 直接输出函数调用部分（去掉 t0 = 前缀）
                    let call_part = inner[inner.find(" = ").unwrap() + 3..].to_string();
                    self.line(&format!("{};", call_part))?;
                    return Ok(());
                }

                // 对于临时变量赋值，直接内联表达式
                // 格式: t0 = expr -> expr;
                let is_temp_assign = if let Some(eq_pos) = inner.find(" = ") {
                    let var_part = inner[..eq_pos].trim();
                    let temp_suffix = if let Some(stripped) = var_part.strip_prefix("_t") {
                        Some(stripped)
                    } else {
                        var_part.strip_prefix('t')
                    };

                    temp_suffix
                        .map(|suffix| {
                            !suffix.is_empty() && suffix.chars().all(|c| c.is_ascii_digit())
                        })
                        .unwrap_or(false)
                } else {
                    false
                };

                if is_temp_assign {
                    if let Some(eq_pos) = inner.find(" = ") {
                        let var_part = inner[..eq_pos].trim();
                        let value_part = inner[eq_pos + 3..].trim();
                        let var_name = if var_part.starts_with("t") {
                            format!("_{}", var_part)
                        } else if var_part.starts_with("_t") {
                            var_part.to_string()
                        } else {
                            format!("_{}", var_part)
                        };
                        let use_count = self.temp_use_counts.get(&var_name).copied().unwrap_or(0);
                        let assignment_count = self
                            .temp_assignment_counts
                            .get(&var_name)
                            .copied()
                            .unwrap_or(1);

                        if use_count == 0 && assignment_count <= 1 {
                            // Zig rejects `_ = some_local;` as a pointless discard.
                            let bare_local = value_part.starts_with('_')
                                && value_part[1..]
                                    .chars()
                                    .all(|c| c.is_ascii_alphanumeric() || c == '_');
                            if !bare_local {
                                self.line(&format!("_ = {};", value_part))?;
                            }
                        } else if self.declared_temp_vars.insert(var_name.clone()) {
                            let decl_keyword = if assignment_count > 1 { "var" } else { "const" };
                            let lir_name = var_name.strip_prefix('_').unwrap_or(&var_name);
                            if let Some(type_str) = self.temp_var_types.get(lir_name).cloned() {
                                let value_part = Self::maybe_unbox_list_get(value_part, &type_str);
                                self.line(&format!(
                                    "{} {} : {} = {};",
                                    decl_keyword, var_name, type_str, value_part
                                ))?;
                            } else {
                                // Keep XValue handles opaque; only unbox when typed.
                                self.line(&format!(
                                    "{} {} = {};",
                                    decl_keyword, var_name, value_part
                                ))?;
                            }
                        } else {
                            let lir_name = var_name.strip_prefix('_').unwrap_or(&var_name);
                            let value_part =
                                if let Some(type_str) = self.temp_var_types.get(lir_name) {
                                    Self::maybe_unbox_list_get(value_part, type_str)
                                } else {
                                    value_part.to_string()
                                };
                            self.line(&format!("{} = {};", var_name, value_part))?;
                        }
                        return Ok(());
                    }
                    return Ok(());
                }

                // 其他赋值表达式
                if Self::top_level_assignment(inner).is_some() {
                    self.line(&format!("{};", inner))?;
                    return Ok(());
                }

                // 对于非赋值的表达式，添加 _ = 前缀来丢弃不需要的值
                // 这避免 Zig 的 "value of type 'i32' ignored" 错误
                self.line(&format!("_ = {};", expr_str))?;
            }
            x_lir::Statement::Variable(var) => {
                // 如果变量是 void 返回调用的目标，跳过声明
                // 检查带下划线和不带下划线的版本
                let var_name_clean = if var.name.starts_with('_') {
                    var.name[1..].to_string()
                } else {
                    var.name.clone()
                };
                if self.void_call_vars.contains(&var.name)
                    || self.void_call_vars.contains(&var_name_clean)
                    || self.void_call_vars.contains(&format!("_{}", var.name))
                {
                    self.void_call_vars.remove(&var.name);
                    self.void_call_vars.remove(&var_name_clean);
                    self.void_call_vars.remove(&format!("_{}", var.name));
                    return Ok(());
                }

                // 临时变量已在函数入口预声明；此处跳过 LIR Variable 占位。
                let is_temp_var = (var.name.starts_with('t')
                    && var.name.len() > 1
                    && var.name[1..].chars().all(|c| c.is_ascii_digit()))
                    || (var.name.starts_with("_t")
                        && var.name.len() > 2
                        && var.name[2..].chars().all(|c| c.is_ascii_digit()));
                if is_temp_var && var.initializer.is_none() {
                    return Ok(());
                }

                let type_str = self.emit_lir_type(&var.type_);
                let var_name = if var.name.starts_with('t')
                    && var.name.len() > 1
                    && var.name[1..].chars().all(|c| c.is_ascii_digit())
                {
                    format!("_{}", var.name)
                } else {
                    var.name.clone()
                };

                let keyword = if is_temp_var { "var" } else { "const" };
                if let Some(initializer) = &var.initializer {
                    let init_str = self.emit_lir_expression(initializer)?;
                    self.line(&format!(
                        "{} {} : {} = {};",
                        keyword, var_name, type_str, init_str
                    ))?;
                } else {
                    self.line(&format!("var {} : {} = undefined;", var_name, type_str))?;
                }
            }
            x_lir::Statement::If(if_stmt) => {
                let cond_str = self.emit_lir_expression(&if_stmt.condition)?;
                self.line(&format!("if ({}) {{", cond_str))?;
                self.indent();
                self.emit_lir_statement(&if_stmt.then_branch)?;
                self.dedent();

                if let Some(else_branch) = &if_stmt.else_branch {
                    self.line("} else {")?;
                    self.indent();
                    self.emit_lir_statement(else_branch)?;
                    self.dedent();
                }
                self.line("}")?;
            }
            x_lir::Statement::While(while_stmt) => {
                let cond_str = self.emit_lir_expression(&while_stmt.condition)?;
                self.emit_planned_loop(&[&while_stmt.body], |s| {
                    s.line(&format!("while ({}) {{", cond_str))?;
                    s.indent();
                    s.emit_lir_statement(&while_stmt.body)?;
                    s.dedent();
                    s.line("}")
                })?;
            }
            x_lir::Statement::DoWhile(do_while_stmt) => {
                self.emit_planned_loop(&[&do_while_stmt.body], |s| {
                    s.line("while (true) {")?;
                    s.indent();
                    s.emit_lir_statement(&do_while_stmt.body)?;
                    let cond_str = s.emit_lir_expression(&do_while_stmt.condition)?;
                    s.line(&format!("if (!{}) break;", cond_str))?;
                    s.dedent();
                    s.line("}")
                })?;
            }
            x_lir::Statement::For(for_stmt) => {
                // Zig doesn't have C-style for loops, so we emulate with while
                if let Some(init) = &for_stmt.initializer {
                    self.emit_lir_statement(init)?;
                }
                let cond_str = for_stmt
                    .condition
                    .as_ref()
                    .map(|e| self.emit_lir_expression(e))
                    .transpose()?
                    .unwrap_or_else(|| "true".to_string());
                self.emit_planned_loop(&[&for_stmt.body], |s| {
                    s.line(&format!("while ({}) {{", cond_str))?;
                    s.indent();
                    s.emit_lir_statement(&for_stmt.body)?;
                    if let Some(increment) = &for_stmt.increment {
                        let _ = s.emit_lir_expression(increment)?;
                    }
                    s.dedent();
                    s.line("}")
                })?;
            }
            x_lir::Statement::Switch(switch_stmt) => {
                let expr_str = self.emit_lir_expression(&switch_stmt.expression)?;
                self.line(&format!("switch ({}) {{", expr_str))?;
                self.indent();

                for case in &switch_stmt.cases {
                    let value_str = self.emit_lir_expression(&case.value)?;
                    self.line(&format!("{} => {{", value_str))?;
                    self.indent();
                    self.emit_lir_statement(&case.body)?;
                    self.dedent();
                    self.line("},")?;
                }

                if let Some(default) = &switch_stmt.default {
                    // Zig: `_` is only valid on non-exhaustive enums; LIR switch
                    // defaults are ordinary catch-alls → use `else`.
                    self.line("else => {")?;
                    self.indent();
                    self.emit_lir_statement(default)?;
                    self.dedent();
                    self.line("},")?;
                }

                self.dedent();
                self.line("}")?;
            }
            x_lir::Statement::Match(match_stmt) => {
                let scrutinee_str = self.emit_lir_expression(&match_stmt.scrutinee)?;
                self.line(&format!("switch ({}) {{", scrutinee_str))?;
                self.indent();

                for case in &match_stmt.cases {
                    let pattern_str = self.emit_lir_pattern(&case.pattern)?;
                    self.line(&format!("{} => {{", pattern_str))?;
                    self.indent();
                    self.emit_lir_block(&case.body)?;
                    self.dedent();
                    self.line("},")?;
                }

                self.dedent();
                self.line("}")?;
            }
            x_lir::Statement::Try(try_stmt) => {
                self.line("{")?;
                self.indent();
                self.emit_lir_block(&try_stmt.body)?;
                for catch in &try_stmt.catch_clauses {
                    if let Some(var_name) = &catch.variable_name {
                        self.line(&format!("// catch {}", var_name))?;
                    }
                    self.emit_lir_block(&catch.body)?;
                }
                if let Some(finally) = &try_stmt.finally_block {
                    self.emit_lir_block(finally)?;
                }
                self.dedent();
                self.line("}")?;
            }
            x_lir::Statement::Return(expr) => {
                if let Some(expr) = expr {
                    let expr_str = self.emit_lir_expression(expr)?;
                    // 对于 main 函数，使用 std.process.exit() 来设置退出码
                    // exit 参数类型是 u8，需要将值转换为 u8
                    if self.current_function_name == "main" {
                        // 退出码目前固定为 0，但表达式仍必须求值：`return f()`
                        // 要先运行 f（及其副作用）再退出。Zig 拒绝丢弃局部
                        // 变量/字面量，这两类直接跳过。
                        match expr {
                            x_lir::Expression::Variable(_) | x_lir::Expression::Literal(_) => {}
                            _ => self.line(&format!("_ = {};", expr_str))?,
                        }
                        self.line("std.process.exit(0);")?;
                    } else if self.current_fn_returns_void {
                        // `-> unit` 方法的尾表达式在 MIR 里是 Return(Some(..))；
                        // Zig 的 void 函数不能返回值。局部变量/字面量直接丢弃
                        //（Zig 拒绝 `_ = local` 的 pointless discard）；有副作用
                        // 的表达式按语句求值后再返回。
                        match expr {
                            x_lir::Expression::Variable(_) | x_lir::Expression::Literal(_) => {
                                self.line("return;")?;
                            }
                            _ => {
                                self.line(&format!("_ = {};", expr_str))?;
                                self.line("return;")?;
                            }
                        }
                    } else {
                        self.line(&format!("return {};", expr_str))?;
                    }
                } else {
                    self.line("return;")?;
                }
            }
            x_lir::Statement::Break => self.line("break;")?,
            x_lir::Statement::Continue => self.line("continue;")?,
            x_lir::Statement::Goto(label) => self.line(&format!("// goto {}", label))?,
            // Zig doesn't have traditional labels, convert to comment
            x_lir::Statement::Label(label) => self.line(&format!("// label: {}", label))?,
            x_lir::Statement::Empty => { /* do nothing */ }
            x_lir::Statement::Compound(block) => {
                self.line("{")?;
                self.indent();
                self.emit_lir_block(block)?;
                self.dedent();
                self.line("}")?;
            }
            x_lir::Statement::Declaration(_) => {
                // Already handled at top level - shouldn't happen in LIR block
            }
        }
        Ok(())
    }

    /// 发出表达式（来自 LIR）
    fn emit_lir_expression(&mut self, expr: &x_lir::Expression) -> ZigResult<String> {
        match expr {
            x_lir::Expression::Literal(lit) => match lit {
                x_lir::Literal::Integer(n) => Ok(format!("{}", n)),
                x_lir::Literal::UnsignedInteger(n) => Ok(format!("{}", n)),
                x_lir::Literal::Long(n) => Ok(format!("{}", n)),
                x_lir::Literal::UnsignedLong(n) => Ok(format!("{}", n)),
                x_lir::Literal::LongLong(n) => Ok(format!("{}", n)),
                x_lir::Literal::UnsignedLongLong(n) => Ok(format!("{}", n)),
                // Zig treats `1` as a comptime_int: a float literal must keep
                // its decimal point (or exponent), otherwise `1 / 16777216`
                // would fold as integer division to 0.
                x_lir::Literal::Float(f) => Ok(zig_float_literal(*f)),
                x_lir::Literal::Double(f) => Ok(zig_float_literal(*f)),
                x_lir::Literal::String(s) => {
                    let escaped = s
                        .replace('\\', "\\\\")
                        .replace('"', "\\\"")
                        .replace('\n', "\\n")
                        .replace('\r', "\\r")
                        .replace('\t', "\\t");
                    Ok(format!("\"{}\"", escaped))
                }
                x_lir::Literal::Char(c) => {
                    let escaped = match c {
                        '\n' => "\\n",
                        '\r' => "\\r",
                        '\t' => "\\t",
                        '\\' => "\\\\",
                        '\'' => "\\'",
                        _ if c.is_ascii_graphic() || *c == ' ' => {
                            return Ok(format!("'{}'", c));
                        }
                        _ => {
                            return Ok(format!("'\\x{:02x}'", *c as u8));
                        }
                    };
                    Ok(format!("'{}'", escaped))
                }
                x_lir::Literal::Bool(b) => Ok(format!("{}", b)),
                x_lir::Literal::NullPointer => Ok("null".to_string()),
            },
            x_lir::Expression::Variable(name) => {
                // C 标准流：调用 xrt.c 的访问器（Windows 上 stdin 等是宏，
                // 不能作为 extern 变量链接）。
                if let Some(accessor) = extern_stream_accessor(name) {
                    return Ok(format!("{}()", accessor));
                }
                let name = extern_function_symbol(name);
                // 对临时变量添加下划线前缀
                let var_name = if name.starts_with("t")
                    && name.len() > 1
                    && name[1..].chars().all(|c| c.is_ascii_digit())
                {
                    format!("_{}", name)
                } else {
                    name.to_string()
                };
                // 定长数组形参引用改写为可变副本。
                if let Some(copy) = self.array_param_copies.get(&var_name) {
                    return Ok(copy.clone());
                }
                Ok(var_name)
            }
            x_lir::Expression::Unary(op, expr) => {
                let expr_str = self.emit_lir_expression(expr)?;
                // `~` on a comptime_int literal is illegal in Zig; pin the
                // operand to i64 first (BitNot is only produced for Int).
                if matches!(op, x_lir::UnaryOp::BitNot) {
                    return Ok(format!("(~@as(i64, {}))", expr_str));
                }
                let op_str = match op {
                    x_lir::UnaryOp::Plus => "+",
                    x_lir::UnaryOp::Minus => "-",
                    x_lir::UnaryOp::Not => "!",
                    x_lir::UnaryOp::BitNot => "~",
                    x_lir::UnaryOp::PreIncrement => "++",
                    x_lir::UnaryOp::PreDecrement => "--",
                    x_lir::UnaryOp::PostIncrement => "/* post++ */",
                    x_lir::UnaryOp::PostDecrement => "/* post-- */",
                    x_lir::UnaryOp::Reference => "&",
                    x_lir::UnaryOp::MutableReference => "&mut ",
                };
                Ok(format!("{}({})", op_str, expr_str))
            }
            x_lir::Expression::Binary(op, lhs, rhs) => {
                let lhs_str = self.emit_lir_expression(lhs)?;
                let rhs_str = self.emit_lir_expression(rhs)?;
                // xEqual handles both pointer/string (std.mem.eql) and ints (==).
                // When neither operand can be a string, emit the native operator
                // instead of the generic helper: that keeps integer/float
                // comparisons in registers and avoids a call per test.
                match op {
                    x_lir::BinaryOp::Equal | x_lir::BinaryOp::NotEqual => {
                        let neg = matches!(op, x_lir::BinaryOp::NotEqual);
                        if let Some(eq) = self.zig_str_eq_literal(lhs, rhs, &lhs_str, &rhs_str) {
                            return Ok(if neg { format!("!{}", eq) } else { eq });
                        }
                        if !self.may_be_string(lhs) && !self.may_be_string(rhs) {
                            let op_str = if neg { "!=" } else { "==" };
                            return Ok(format!("({} {} {})", lhs_str, op_str, rhs_str));
                        }
                        return Ok(if neg {
                            format!("!xEqual({}, {})", lhs_str, rhs_str)
                        } else {
                            format!("xEqual({}, {})", lhs_str, rhs_str)
                        });
                    }
                    x_lir::BinaryOp::LessThan
                    | x_lir::BinaryOp::LessThanEqual
                    | x_lir::BinaryOp::GreaterThan
                    | x_lir::BinaryOp::GreaterThanEqual => {
                        // Sentinel C strings: compare contents, not pointer addresses.
                        let ord = match op {
                            x_lir::BinaryOp::LessThan => "lt",
                            x_lir::BinaryOp::LessThanEqual => "lt", // + eq below
                            x_lir::BinaryOp::GreaterThan => "gt",
                            x_lir::BinaryOp::GreaterThanEqual => "gt",
                            _ => unreachable!(),
                        };
                        let eq_ok = matches!(
                            op,
                            x_lir::BinaryOp::LessThanEqual | x_lir::BinaryOp::GreaterThanEqual
                        );
                        // Proven non-string operands compare with the native
                        // operator directly (no span/strlen-based branch per test).
                        if !self.may_be_string(lhs) && !self.may_be_string(rhs) {
                            let op_str = match op {
                                x_lir::BinaryOp::LessThan => "<",
                                x_lir::BinaryOp::LessThanEqual => "<=",
                                x_lir::BinaryOp::GreaterThan => ">",
                                x_lir::BinaryOp::GreaterThanEqual => ">=",
                                _ => unreachable!(),
                            };
                            return Ok(format!("({} {} {})", lhs_str, op_str, rhs_str));
                        }
                        return Ok(format!(
                            "(blk: {{ const __a = {lhs}; const __b = {rhs}; const __Ta = @TypeOf(__a); if (comptime (__Ta == [*:0]const u8 or __Ta == [*:0]u8 or __Ta == [*c]u8 or __Ta == [*c]const u8)) {{ const __o = std.mem.order(u8, std.mem.span(__a), std.mem.span(__b)); break :blk (__o == .{ord}{eq}); }} break :blk (__a {op} __b); }})",
                            lhs = lhs_str,
                            rhs = rhs_str,
                            ord = ord,
                            eq = if eq_ok {
                                " or __o == .eq"
                            } else {
                                ""
                            },
                            op = match op {
                                x_lir::BinaryOp::LessThan => "<",
                                x_lir::BinaryOp::LessThanEqual => "<=",
                                x_lir::BinaryOp::GreaterThan => ">",
                                x_lir::BinaryOp::GreaterThanEqual => ">=",
                                _ => unreachable!(),
                            },
                        ));
                    }
                    // 混合浮点/整数算术：整数操作数显式转成 f64。Zig 不允许
                    // 运行时整数与 f64 直接相加（整数字面量是 comptime 常量，
                    // 可以隐式转换，不需要包一层）。
                    x_lir::BinaryOp::Add
                    | x_lir::BinaryOp::Subtract
                    | x_lir::BinaryOp::Multiply
                    | x_lir::BinaryOp::Divide
                        if self.expr_is_float(lhs) || self.expr_is_float(rhs) =>
                    {
                        let l = self.zig_float_operand(lhs, &lhs_str);
                        let r = self.zig_float_operand(rhs, &rhs_str);
                        let op_str = match op {
                            x_lir::BinaryOp::Add => "+",
                            x_lir::BinaryOp::Subtract => "-",
                            x_lir::BinaryOp::Multiply => "*",
                            x_lir::BinaryOp::Divide => "/",
                            _ => unreachable!(),
                        };
                        return Ok(format!("({} {} {})", l, op_str, r));
                    }
                    x_lir::BinaryOp::Divide => {
                        if self.expr_is_float(lhs) || self.expr_is_float(rhs) {
                            return Ok(format!("({} / {})", lhs_str, rhs_str));
                        }
                        return Ok(format!("@divTrunc({}, {})", lhs_str, rhs_str));
                    }
                    x_lir::BinaryOp::Modulo => {
                        return Ok(format!("@mod({}, {})", lhs_str, rhs_str));
                    }
                    _ => {}
                }
                // Shifts go through the 64-bit pattern helpers: Zig needs a
                // u6 count for i64 shifts and has no `>>>` token.
                match op {
                    x_lir::BinaryOp::LeftShift => {
                        return Ok(format!("__x_shl_i64({}, {})", lhs_str, rhs_str));
                    }
                    x_lir::BinaryOp::RightShift => {
                        return Ok(format!("__x_shr_i64({}, {})", lhs_str, rhs_str));
                    }
                    x_lir::BinaryOp::RightShiftArithmetic => {
                        return Ok(format!("({} >> {})", lhs_str, rhs_str));
                    }
                    _ => {}
                }
                // X integers wrap on overflow (the interpreter uses
                // wrapping_add/wrapping_mul, native code relies on two's
                // complement). Zig ReleaseFast treats plain `+`/`-`/`*` as
                // no-overflow, so emit the wrapping operators `+% -% *%` to
                // get the same defined result.
                let op_str = match op {
                    x_lir::BinaryOp::Add => "+%",
                    x_lir::BinaryOp::Subtract => "-%",
                    x_lir::BinaryOp::Multiply => "*%",
                    x_lir::BinaryOp::BitAnd => "&",
                    x_lir::BinaryOp::BitXor => "^",
                    x_lir::BinaryOp::BitOr => "|",
                    x_lir::BinaryOp::LogicalAnd => "and",
                    x_lir::BinaryOp::LogicalOr => "or",
                    // Handled above
                    x_lir::BinaryOp::LeftShift
                    | x_lir::BinaryOp::RightShift
                    | x_lir::BinaryOp::RightShiftArithmetic
                    | x_lir::BinaryOp::Divide
                    | x_lir::BinaryOp::Modulo
                    | x_lir::BinaryOp::Equal
                    | x_lir::BinaryOp::NotEqual
                    | x_lir::BinaryOp::LessThan
                    | x_lir::BinaryOp::LessThanEqual
                    | x_lir::BinaryOp::GreaterThan
                    | x_lir::BinaryOp::GreaterThanEqual => unreachable!(),
                };
                Ok(format!("({} {} {})", lhs_str, op_str, rhs_str))
            }
            x_lir::Expression::Call(callee, args) => {
                let callee_str = self.emit_lir_expression(callee)?;
                let arg_strs: Vec<String> = args
                    .iter()
                    .map(|arg| self.emit_lir_expression(arg))
                    .collect::<Result<_, _>>()?;
                // 使用 emit_builtin_or_call 处理内置函数
                Ok(self.emit_builtin_or_call(&callee_str, &arg_strs))
            }
            x_lir::Expression::Index(array, index) => {
                let array_str = self.emit_lir_expression(array)?;
                let index_str = self.emit_lir_expression(index)?;
                // Raw pointer/array indexing (`buffer[i]` on a char*): Zig
                // requires a usize index; the MIR produces these only for raw
                // C-string byte access (XValue lists go through __x_index).
                Ok(format!("{}[@intCast({})]", array_str, index_str))
            }
            x_lir::Expression::Member(obj, field) => {
                let obj_str = self.emit_lir_expression(obj)?;
                Ok(format!("{}.{}", obj_str, field))
            }
            x_lir::Expression::Dereference(ptr) => {
                let ptr_str = self.emit_lir_expression(ptr)?;
                Ok(format!("({}.*)", ptr_str))
            }
            x_lir::Expression::AddressOf(expr) => {
                let expr_str = self.emit_lir_expression(expr)?;
                Ok(format!("&({})", expr_str))
            }
            x_lir::Expression::Cast(type_, expr) => {
                let expr_str = self.emit_lir_expression(expr)?;
                let type_str = self.emit_lir_type(type_);
                // Zig 0.16: *T cannot be created with @as from *anyopaque/malloc; use ptrCast.
                if type_str.starts_with('*')
                    && (expr_str.contains("malloc") || expr_str.contains("alloc"))
                {
                    Ok(format!(
                        "@as({}, @ptrCast(@alignCast({})))",
                        type_str, expr_str
                    ))
                } else if expr_str.contains("x_list_get(") || expr_str.contains("__x_list_get(") {
                    Ok(Self::maybe_unbox_list_get(&expr_str, &type_str))
                } else if expr_str.contains("x_as_ptr(") && type_str.starts_with('*') {
                    Ok(format!(
                        "@as({}, @ptrCast(@alignCast({})))",
                        type_str, expr_str
                    ))
                } else if type_str.starts_with('*') {
                    // int -> pointer (typed list pointer reads) and pointer
                    // -> pointer casts both go through the comptime helper.
                    Ok(format!("__x_cast_ptr({}, {})", type_str, expr_str))
                } else if matches!(type_str.as_str(), "f32" | "f64" | "f128") {
                    // 显式标注结果类型：嵌套表达式（如已内联的单次使用临时量）
                    // 没有可供 Zig 推导的上下文类型。`__x_f64_arg` 按操作数
                    // 的 @TypeOf 分派（整数走 @floatFromInt，浮点走 @floatCast）。
                    Ok(format!("@as({}, __x_f64_arg({}))", type_str, expr_str))
                } else if matches!(
                    type_str.as_str(),
                    "i8" | "i16"
                        | "i32"
                        | "i64"
                        | "i128"
                        | "u8"
                        | "u16"
                        | "u32"
                        | "u64"
                        | "isize"
                        | "usize"
                ) {
                    Ok(format!("__x_int_cast({}, {})", type_str, expr_str))
                } else {
                    Ok(format!("@as({}, {})", type_str, expr_str))
                }
            }
            x_lir::Expression::Assign(lhs, rhs) => {
                let lhs_str = self.emit_lir_expression(lhs)?;
                let rhs_str = self.emit_lir_expression(rhs)?;
                // 如果左侧是临时变量（如 t0 或 _t0），保持不变
                // 因为 emit_lir_variable 已经添加了下划线前缀
                // 这里只需要确保格式正确
                Ok(format!("({} = {})", lhs_str, rhs_str))
            }
            x_lir::Expression::AssignOp(op, lhs, rhs) => {
                let lhs_str = self.emit_lir_expression(lhs)?;
                let rhs_str = self.emit_lir_expression(rhs)?;
                // Compound shifts expand to a plain assignment through the
                // 64-bit pattern helpers (same semantics as BinaryOp).
                match op {
                    x_lir::BinaryOp::LeftShift => {
                        return Ok(format!(
                            "({} = __x_shl_i64({}, {}))",
                            lhs_str, lhs_str, rhs_str
                        ));
                    }
                    x_lir::BinaryOp::RightShift => {
                        return Ok(format!(
                            "({} = __x_shr_i64({}, {}))",
                            lhs_str, lhs_str, rhs_str
                        ));
                    }
                    _ => {}
                }
                let op_str = match op {
                    x_lir::BinaryOp::Add => "+=",
                    x_lir::BinaryOp::Subtract => "-=",
                    x_lir::BinaryOp::Multiply => "*=",
                    x_lir::BinaryOp::Divide => "/=",
                    x_lir::BinaryOp::Modulo => "%=",
                    x_lir::BinaryOp::BitAnd => "&=",
                    x_lir::BinaryOp::BitOr => "|=",
                    x_lir::BinaryOp::BitXor => "^=",
                    x_lir::BinaryOp::LeftShift => "<<=",
                    x_lir::BinaryOp::RightShift => ">>>=",
                    x_lir::BinaryOp::RightShiftArithmetic => ">>=",
                    _ => "=/* unknown op */",
                };
                let is_func = matches!(op, x_lir::BinaryOp::Divide | x_lir::BinaryOp::Modulo);
                if is_func {
                    Ok(format!("{}({}, {})", op_str, lhs_str, rhs_str))
                } else {
                    Ok(format!("({} {} {})", lhs_str, op_str, rhs_str))
                }
            }
            x_lir::Expression::Ternary(cond, then, else_) => {
                let cond_str = self.emit_lir_expression(cond)?;
                let then_str = self.emit_lir_expression(then)?;
                let else_str = self.emit_lir_expression(else_)?;
                Ok(format!("if ({}) {} else {}", cond_str, then_str, else_str))
            }
            x_lir::Expression::PointerMember(ptr, field) => {
                let ptr_str = self.emit_lir_expression(ptr)?;
                Ok(format!("{}.{}", ptr_str, field))
            }
            x_lir::Expression::SizeOf(ty) => {
                let ty_str = self.emit_lir_type(ty);
                Ok(format!("@sizeOf({})", ty_str))
            }
            x_lir::Expression::SizeOfExpr(expr) => {
                let expr_str = self.emit_lir_expression(expr)?;
                Ok(format!("@sizeOf({})", expr_str))
            }
            x_lir::Expression::AlignOf(ty) => {
                let ty_str = self.emit_lir_type(ty);
                Ok(format!("@alignOf({})", ty_str))
            }
            x_lir::Expression::Comma(exprs) => {
                let expr_strs: Vec<String> = exprs
                    .iter()
                    .map(|e| self.emit_lir_expression(e))
                    .collect::<Result<_, _>>()?;
                Ok(expr_strs.join(", "))
            }
            x_lir::Expression::Parenthesized(expr) => {
                let expr_str = self.emit_lir_expression(expr)?;
                Ok(format!("({})", expr_str))
            }
            x_lir::Expression::InitializerList(inits) => {
                // In Zig, this becomes .{ ... }
                let mut init_strs = Vec::new();
                for init in inits {
                    init_strs.push(self.emit_lir_initializer(init)?);
                }
                Ok(format!(".{{ {} }}", init_strs.join(", ")))
            }
            x_lir::Expression::CompoundLiteral(ty, inits) => {
                let ty_str = self.emit_lir_type(ty);
                let mut init_strs = Vec::new();
                for init in inits {
                    init_strs.push(self.emit_lir_initializer(init)?);
                }
                Ok(format!("{} {{ {} }}", ty_str, init_strs.join(", ")))
            }
        }
    }

    /// 发出初始化器（用于复合字面量）
    fn emit_lir_initializer(&mut self, init: &x_lir::Initializer) -> ZigResult<String> {
        match init {
            x_lir::Initializer::Expression(expr) => self.emit_lir_expression(expr),
            x_lir::Initializer::List(list) => {
                let mut items = Vec::new();
                for i in list {
                    items.push(self.emit_lir_initializer(i)?);
                }
                Ok(format!(".{{ {} }}", items.join(", ")))
            }
            x_lir::Initializer::Named(name, init) => {
                let init_str = self.emit_lir_initializer(init)?;
                Ok(format!(".{} = {}", name, init_str))
            }
            x_lir::Initializer::Indexed(idx, init) => {
                let idx_str = self.emit_lir_expression(idx)?;
                let init_str = self.emit_lir_initializer(init)?;
                Ok(format!("[{}] = {}", idx_str, init_str))
            }
        }
    }

    /// 发出模式（来自 LIR）
    #[allow(clippy::only_used_in_recursion)]
    fn emit_lir_pattern(&self, pattern: &x_lir::Pattern) -> ZigResult<String> {
        match pattern {
            x_lir::Pattern::Wildcard => Ok("_".to_string()),
            x_lir::Pattern::Variable(name) => Ok(name.clone()),
            x_lir::Pattern::Literal(lit) => match lit {
                x_lir::Literal::Integer(n) => Ok(format!("{}", n)),
                x_lir::Literal::String(s) => Ok(format!("\"{}\"", s)),
                x_lir::Literal::Char(c) => {
                    let escaped = match c {
                        '\n' => "\\n",
                        '\r' => "\\r",
                        '\t' => "\\t",
                        '\\' => "\\\\",
                        '\'' => "\\'",
                        _ if c.is_ascii_graphic() || *c == ' ' => {
                            return Ok(format!("'{}'", c));
                        }
                        _ => {
                            return Ok(format!("'\\x{:02x}'", *c as u8));
                        }
                    };
                    Ok(format!("'{}'", escaped))
                }
                x_lir::Literal::Bool(b) => Ok(format!("{}", b)),
                _ => Ok("_".to_string()),
            },
            x_lir::Pattern::Constructor(name, patterns) => {
                let pattern_strs: Vec<String> = patterns
                    .iter()
                    .map(|p| self.emit_lir_pattern(p))
                    .collect::<Result<_, _>>()?;
                if pattern_strs.is_empty() {
                    Ok(format!(".{}", name))
                } else {
                    Ok(format!(".{}({})", name, pattern_strs.join(", ")))
                }
            }
            x_lir::Pattern::Tuple(patterns) => {
                let pattern_strs: Vec<String> = patterns
                    .iter()
                    .map(|p| self.emit_lir_pattern(p))
                    .collect::<Result<_, _>>()?;
                Ok(format!(".{{ {} }}", pattern_strs.join(", ")))
            }
            x_lir::Pattern::Record(name, fields) => {
                let field_strs: Vec<String> = fields
                    .iter()
                    .map(|(k, v)| {
                        let v_str = self.emit_lir_pattern(v).unwrap_or_else(|_| "_".to_string());
                        format!(".{} = {}", k, v_str)
                    })
                    .collect();
                Ok(format!("{}.{{ {} }}", name, field_strs.join(", ")))
            }
            x_lir::Pattern::Or(left, right) => {
                let left_str = self.emit_lir_pattern(left)?;
                let right_str = self.emit_lir_pattern(right)?;
                Ok(format!("{}, {}", left_str, right_str))
            }
        }
    }

    /// 发出类型（来自 LIR）
    #[allow(clippy::only_used_in_recursion)]
    fn emit_lir_type(&self, type_: &x_lir::Type) -> String {
        match type_ {
            x_lir::Type::Void => "void".to_string(),
            x_lir::Type::Bool => "bool".to_string(),
            x_lir::Type::Char => "i64".to_string(),
            x_lir::Type::Schar => "i8".to_string(),
            x_lir::Type::Uchar => "u8".to_string(),
            x_lir::Type::Short => "i16".to_string(),
            x_lir::Type::Ushort => "u16".to_string(),
            x_lir::Type::Int => "i32".to_string(),
            x_lir::Type::Uint => "u32".to_string(),
            x_lir::Type::CInt => "i32".to_string(),
            x_lir::Type::Long => "i64".to_string(),
            x_lir::Type::Ulong => "u64".to_string(),
            // Match C `long long` / xrt.h (64-bit), not Zig i128 — otherwise
            // calls like `x_as_int` fail with "expected i64, found i128".
            x_lir::Type::LongLong => "i64".to_string(),
            x_lir::Type::UlongLong => "u64".to_string(),
            x_lir::Type::Float => "f32".to_string(),
            x_lir::Type::Double => "f64".to_string(),
            x_lir::Type::LongDouble => "f128".to_string(),
            x_lir::Type::Size => "usize".to_string(),
            x_lir::Type::Ptrdiff => "isize".to_string(),
            x_lir::Type::Intptr => "isize".to_string(),
            x_lir::Type::Uintptr => "usize".to_string(),
            x_lir::Type::Pointer(inner) => match inner.as_ref() {
                // Mutable C `char*` (e.g. getline buffer): nullable.
                x_lir::Type::Char | x_lir::Type::Uchar => "[*c]u8".to_string(),
                // Zig has no `*void`; C `void*` is `*anyopaque`.
                x_lir::Type::Void => "*anyopaque".to_string(),
                // XValue is an opaque boxed handle (i64 on 64-bit), so Pointer(XValue) is i64.
                x_lir::Type::Named(name) if name == "XValue" => "i64".to_string(),
                // 真正的 64 位整数指针（`&capacity` 传给 C 的 `long*`）必须是
                // 非可空的 `*i64`，否则无法传给 extern 的 `*i64` 形参。
                // 可空性只属于指针值本身（NullPointer 字面量按接收位置处理），
                // 不能靠把所有 `long*` 放宽成 `?*anyopaque` 来绕过。
                x_lir::Type::Long => "*i64".to_string(),
                _ => format!("*{}", self.emit_lir_type(inner)),
            },
            x_lir::Type::Array(inner, Some(size)) => {
                format!("[{}]{}", size, self.emit_lir_type(inner))
            }
            x_lir::Type::Array(inner, None) => {
                format!("[]{}", self.emit_lir_type(inner))
            }
            x_lir::Type::Tuple(items) => {
                let field_str = items
                    .iter()
                    .enumerate()
                    .map(|(index, ty)| format!("f{}: {}", index, self.emit_lir_type(ty)))
                    .collect::<Vec<_>>()
                    .join(", ");
                format!("struct {{ {} }}", field_str)
            }
            x_lir::Type::FunctionPointer(ret_type, param_types) => {
                let param_str = param_types
                    .iter()
                    .map(|t| self.emit_lir_type(t))
                    .collect::<Vec<_>>()
                    .join(", ");
                // 函数类型本身不是运行时值（Zig 要求 const/comptime）；
                // 局部变量、参数与字段都用函数指针表示。
                format!("*const fn({}) {}", param_str, self.emit_lir_type(ret_type))
            }
            x_lir::Type::Named(name) => {
                // XValue is an opaque boxed handle (i64 on 64-bit). User/ADT structs
                // (Result, Option, Entry, …) keep their Zig struct names so
                // `.tag` / field access type-check. Any type declared as a
                // struct/class in this module is a real Zig type, regardless
                // of its name's length (single-letter class names included).
                if name == "XValue"
                    || (!self.field_type_names.contains_key(name)
                        && name.len() == 1
                        && name.chars().next().is_some_and(|ch| ch.is_uppercase()))
                {
                    "i64".to_string()
                } else {
                    name.clone()
                }
            }
            x_lir::Type::Qualified(q, inner) => {
                // X `string` is const char* (sentinel); keep distinct from mutable
                // `*character` (`[*c]u8`) so string literals type-check.
                if q.is_const {
                    if let x_lir::Type::Pointer(p) = inner.as_ref() {
                        if matches!(p.as_ref(), x_lir::Type::Char | x_lir::Type::Uchar) {
                            return "[*:0]const u8".to_string();
                        }
                    }
                }
                self.emit_lir_type(inner)
            }
        }
    }

    fn is_temp_name(name: &str) -> bool {
        name.strip_prefix("_t")
            .or_else(|| name.strip_prefix('t'))
            .map(|suffix| !suffix.is_empty() && suffix.chars().all(|c| c.is_ascii_digit()))
            .unwrap_or(false)
    }

    fn normalized_temp_name(name: &str) -> Option<String> {
        if !Self::is_temp_name(name) {
            return None;
        }

        Some(if name.starts_with("_t") {
            name.to_string()
        } else {
            format!("_{}", name)
        })
    }

    fn collect_var_types_from_block(&mut self, block: &x_lir::Block) {
        for stmt in &block.statements {
            self.collect_var_types_from_stmt(stmt);
        }
    }

    fn collect_var_types_from_stmt(&mut self, stmt: &x_lir::Statement) {
        match stmt {
            x_lir::Statement::Variable(var) => {
                self.temp_var_types
                    .insert(var.name.clone(), self.emit_lir_type(&var.type_));
            }
            x_lir::Statement::If(if_stmt) => {
                self.collect_var_types_from_stmt(&if_stmt.then_branch);
                if let Some(else_branch) = &if_stmt.else_branch {
                    self.collect_var_types_from_stmt(else_branch);
                }
            }
            x_lir::Statement::While(while_stmt) => {
                self.collect_var_types_from_stmt(&while_stmt.body);
            }
            x_lir::Statement::DoWhile(do_while_stmt) => {
                self.collect_var_types_from_stmt(&do_while_stmt.body);
            }
            x_lir::Statement::For(for_stmt) => {
                if let Some(init) = &for_stmt.initializer {
                    self.collect_var_types_from_stmt(init);
                }
                self.collect_var_types_from_stmt(&for_stmt.body);
            }
            x_lir::Statement::Switch(switch_stmt) => {
                for case in &switch_stmt.cases {
                    self.collect_var_types_from_stmt(&case.body);
                }
                if let Some(default) = &switch_stmt.default {
                    self.collect_var_types_from_stmt(default);
                }
            }
            x_lir::Statement::Match(match_stmt) => {
                for case in &match_stmt.cases {
                    self.collect_var_types_from_block(&case.body);
                }
            }
            x_lir::Statement::Try(try_stmt) => {
                self.collect_var_types_from_block(&try_stmt.body);
                for catch in &try_stmt.catch_clauses {
                    self.collect_var_types_from_block(&catch.body);
                }
                if let Some(finally_block) = &try_stmt.finally_block {
                    self.collect_var_types_from_block(finally_block);
                }
            }
            x_lir::Statement::Compound(block) => {
                self.collect_var_types_from_block(block);
            }
            _ => {}
        }
    }

    fn transform_xvalue_method_calls(
        mut block: x_lir::Block,
        var_types: &std::collections::HashMap<String, String>,
    ) -> x_lir::Block {
        // Recurse into nested Compound / If / While / etc. first so method
        // rewrites apply inside control-flow bodies.
        block.statements = block
            .statements
            .into_iter()
            .map(|stmt| Self::transform_xvalue_stmt_nested(stmt, var_types))
            .collect();
        block.statements = Self::transform_xvalue_stmts_flat(block.statements, var_types);
        block.statements = Self::fuse_list_get_unbox(block.statements);
        block
    }

    /// Rewrite the adjacent pair
    ///   `t = __index__(list, i); u = x_as_double(t)`
    /// into `u = x_list_get_double(list, i)` (same for `x_as_int`).
    /// The intermediate `t` is a compiler-generated temp used exactly once, so
    /// dropping it is safe; this halves the extern-call count on the hottest
    /// array-loop path (numeric `xs[i]` reads).
    fn fuse_list_get_unbox(statements: Vec<x_lir::Statement>) -> Vec<x_lir::Statement> {
        use x_lir::{Expression, Statement};

        fn is_temp(name: &str) -> bool {
            name.strip_prefix('t')
                .is_some_and(|rest| !rest.is_empty() && rest.bytes().all(|b| b.is_ascii_digit()))
        }

        let mut out = Vec::with_capacity(statements.len());
        let mut i = 0;
        while i < statements.len() {
            if i + 1 < statements.len() {
                let fused = match (&statements[i], &statements[i + 1]) {
                    (
                        Statement::Expression(Expression::Assign(tmp, index_call)),
                        Statement::Expression(Expression::Assign(dst, unbox_call)),
                    ) => match (tmp.as_ref(), index_call.as_ref(), unbox_call.as_ref()) {
                        (
                            Expression::Variable(tmp_name),
                            Expression::Call(callee, index_args),
                            Expression::Call(unbox_callee, unbox_args),
                        ) => match (callee.as_ref(), unbox_callee.as_ref()) {
                            (Expression::Variable(cname), Expression::Variable(fname))
                                if cname == "__index__"
                                    && index_args.len() == 2
                                    && unbox_args.len() == 1
                                    && is_temp(tmp_name)
                                    && matches!(&unbox_args[0], Expression::Variable(v) if v == tmp_name) =>
                            {
                                let fused_name = match fname.as_str() {
                                    "x_as_double" => Some("x_list_get_double"),
                                    "x_as_int" => Some("x_list_get_int"),
                                    _ => None,
                                };
                                fused_name.map(|name| {
                                    Expression::Assign(
                                        dst.clone(),
                                        Box::new(Expression::Call(
                                            Box::new(Expression::Variable(name.to_string())),
                                            index_args.clone(),
                                        )),
                                    )
                                })
                            }
                            _ => None,
                        },
                        _ => None,
                    },
                    _ => None,
                };
                if let Some(expr) = fused {
                    out.push(Statement::Expression(expr));
                    i += 2;
                    continue;
                }
            }
            out.push(statements[i].clone());
            i += 1;
        }
        out
    }

    fn transform_xvalue_stmt_nested(
        stmt: x_lir::Statement,
        var_types: &std::collections::HashMap<String, String>,
    ) -> x_lir::Statement {
        use x_lir::Statement;
        match stmt {
            Statement::Compound(block) => {
                Statement::Compound(Self::transform_xvalue_method_calls(block, var_types))
            }
            Statement::If(mut if_stmt) => {
                if_stmt.then_branch = Box::new(Self::transform_xvalue_stmt_nested(
                    *if_stmt.then_branch,
                    var_types,
                ));
                if let Some(else_branch) = if_stmt.else_branch.take() {
                    if_stmt.else_branch = Some(Box::new(Self::transform_xvalue_stmt_nested(
                        *else_branch,
                        var_types,
                    )));
                }
                Statement::If(if_stmt)
            }
            Statement::While(mut while_stmt) => {
                while_stmt.body = Box::new(Self::transform_xvalue_stmt_nested(
                    *while_stmt.body,
                    var_types,
                ));
                Statement::While(while_stmt)
            }
            Statement::DoWhile(mut do_while_stmt) => {
                do_while_stmt.body = Box::new(Self::transform_xvalue_stmt_nested(
                    *do_while_stmt.body,
                    var_types,
                ));
                Statement::DoWhile(do_while_stmt)
            }
            Statement::For(mut for_stmt) => {
                if let Some(init) = for_stmt.initializer.take() {
                    for_stmt.initializer = Some(Box::new(Self::transform_xvalue_stmt_nested(
                        *init, var_types,
                    )));
                }
                for_stmt.body = Box::new(Self::transform_xvalue_stmt_nested(
                    *for_stmt.body,
                    var_types,
                ));
                Statement::For(for_stmt)
            }
            Statement::Switch(mut switch_stmt) => {
                for case in &mut switch_stmt.cases {
                    *case.body =
                        Self::transform_xvalue_stmt_nested((*case.body).clone(), var_types);
                }
                if let Some(default) = switch_stmt.default.take() {
                    switch_stmt.default = Some(Box::new(Self::transform_xvalue_stmt_nested(
                        *default, var_types,
                    )));
                }
                Statement::Switch(switch_stmt)
            }
            Statement::Match(mut match_stmt) => {
                for case in &mut match_stmt.cases {
                    case.body = Self::transform_xvalue_method_calls(case.body.clone(), var_types);
                }
                Statement::Match(match_stmt)
            }
            Statement::Try(mut try_stmt) => {
                try_stmt.body = Self::transform_xvalue_method_calls(try_stmt.body, var_types);
                for catch in &mut try_stmt.catch_clauses {
                    catch.body = Self::transform_xvalue_method_calls(catch.body.clone(), var_types);
                }
                if let Some(finally_block) = try_stmt.finally_block.take() {
                    try_stmt.finally_block = Some(Self::transform_xvalue_method_calls(
                        finally_block,
                        var_types,
                    ));
                }
                Statement::Try(try_stmt)
            }
            other => other,
        }
    }

    fn transform_xvalue_stmts_flat(
        statements: Vec<x_lir::Statement>,
        _var_types: &std::collections::HashMap<String, String>,
    ) -> Vec<x_lir::Statement> {
        use x_lir::{Expression, Statement};
        let known = ["push", "get", "put"];
        let mut out: Vec<Statement> = Vec::with_capacity(statements.len());
        let mut i = 0;
        while i < statements.len() {
            if let Statement::Expression(Expression::Assign(lhs, rhs)) = &statements[i] {
                if let Expression::Variable(tn) = lhs.as_ref() {
                    let member = match rhs.as_ref() {
                        Expression::Member(obj, m) => Some((obj.as_ref(), m.as_str())),
                        Expression::PointerMember(obj, m) => Some((obj.as_ref(), m.as_str())),
                        _ => None,
                    };
                    if let Some((obj, m)) = member {
                        if known.contains(&m) {
                            let mut found = false;
                            for (offset, statement) in
                                statements.iter().skip(i + 1).take(3).enumerate()
                            {
                                let call_match: Option<_> = match statement {
                                    Statement::Expression(Expression::Call(c, a)) if matches!(c.as_ref(), Expression::Variable(n) if n == tn) => {
                                        Some((None, a.clone()))
                                    }
                                    Statement::Expression(Expression::Assign(r, ce)) => {
                                        if let Expression::Call(c, a) = ce.as_ref() {
                                            if matches!(c.as_ref(), Expression::Variable(n) if n == tn)
                                            {
                                                Some((Some(r.as_ref().clone()), a.clone()))
                                            } else {
                                                None
                                            }
                                        } else {
                                            None
                                        }
                                    }
                                    _ => None,
                                };
                                if let Some((res, args)) = call_match {
                                    let rf = match m {
                                        "push" => "__x_list_push",
                                        "get" => "__x_list_get",
                                        "put" => "x_map_put",
                                        _ => unreachable!(),
                                    };
                                    let mut na = vec![obj.clone()];
                                    na.extend(args);
                                    let ce = Expression::Call(
                                        Box::new(Expression::Variable(rf.to_string())),
                                        na,
                                    );
                                    if let Some(r) = res {
                                        out.push(Statement::Expression(Expression::Assign(
                                            Box::new(r),
                                            Box::new(ce),
                                        )));
                                    } else {
                                        out.push(Statement::Expression(ce));
                                    }
                                    i = i + offset + 2;
                                    found = true;
                                    break;
                                }
                            }
                            if found {
                                continue;
                            }
                        }
                    }
                }
            }
            out.push(statements[i].clone());
            i += 1;
        }
        out
    }

    fn collect_temp_assignment_counts(
        block: &x_lir::Block,
    ) -> std::collections::HashMap<String, usize> {
        let mut counts = std::collections::HashMap::new();
        Self::collect_temp_assignment_counts_block(block, &mut counts);
        counts
    }

    fn collect_temp_assignment_counts_block(
        block: &x_lir::Block,
        counts: &mut std::collections::HashMap<String, usize>,
    ) {
        for stmt in &block.statements {
            Self::collect_temp_assignment_counts_stmt(stmt, counts);
        }
    }

    fn collect_temp_assignment_counts_stmt(
        stmt: &x_lir::Statement,
        counts: &mut std::collections::HashMap<String, usize>,
    ) {
        match stmt {
            x_lir::Statement::Expression(x_lir::Expression::Assign(lhs, _rhs)) => {
                if let x_lir::Expression::Variable(name) = lhs.as_ref() {
                    if let Some(temp_name) = Self::normalized_temp_name(name) {
                        *counts.entry(temp_name).or_insert(0) += 1;
                    }
                }
            }
            x_lir::Statement::If(if_stmt) => {
                Self::collect_temp_assignment_counts_stmt(&if_stmt.then_branch, counts);
                if let Some(else_branch) = &if_stmt.else_branch {
                    Self::collect_temp_assignment_counts_stmt(else_branch, counts);
                }
            }
            x_lir::Statement::While(while_stmt) => {
                Self::collect_temp_assignment_counts_stmt(&while_stmt.body, counts);
            }
            x_lir::Statement::DoWhile(do_while_stmt) => {
                Self::collect_temp_assignment_counts_stmt(&do_while_stmt.body, counts);
            }
            x_lir::Statement::For(for_stmt) => {
                if let Some(init) = &for_stmt.initializer {
                    Self::collect_temp_assignment_counts_stmt(init, counts);
                }
                Self::collect_temp_assignment_counts_stmt(&for_stmt.body, counts);
            }
            x_lir::Statement::Switch(switch_stmt) => {
                for case in &switch_stmt.cases {
                    Self::collect_temp_assignment_counts_stmt(&case.body, counts);
                }
                if let Some(default) = &switch_stmt.default {
                    Self::collect_temp_assignment_counts_stmt(default, counts);
                }
            }
            x_lir::Statement::Match(match_stmt) => {
                for case in &match_stmt.cases {
                    Self::collect_temp_assignment_counts_block(&case.body, counts);
                }
            }
            x_lir::Statement::Try(try_stmt) => {
                Self::collect_temp_assignment_counts_block(&try_stmt.body, counts);
                for catch in &try_stmt.catch_clauses {
                    Self::collect_temp_assignment_counts_block(&catch.body, counts);
                }
                if let Some(finally_block) = &try_stmt.finally_block {
                    Self::collect_temp_assignment_counts_block(finally_block, counts);
                }
            }
            x_lir::Statement::Compound(block) => {
                Self::collect_temp_assignment_counts_block(block, counts);
            }
            _ => {}
        }
    }

    fn collect_temp_use_counts(block: &x_lir::Block) -> std::collections::HashMap<String, usize> {
        let mut counts = std::collections::HashMap::new();
        Self::collect_temp_use_counts_block(block, &mut counts);
        counts
    }

    fn collect_temp_use_counts_block(
        block: &x_lir::Block,
        counts: &mut std::collections::HashMap<String, usize>,
    ) {
        for stmt in &block.statements {
            Self::collect_temp_use_counts_stmt(stmt, counts);
        }
    }

    fn collect_temp_use_counts_stmt(
        stmt: &x_lir::Statement,
        counts: &mut std::collections::HashMap<String, usize>,
    ) {
        match stmt {
            x_lir::Statement::Expression(expr) => Self::collect_temp_use_counts_expr(expr, counts),
            x_lir::Statement::Variable(var) => {
                if let Some(initializer) = &var.initializer {
                    Self::collect_temp_use_counts_expr(initializer, counts);
                }
            }
            x_lir::Statement::If(if_stmt) => {
                Self::collect_temp_use_counts_expr(&if_stmt.condition, counts);
                Self::collect_temp_use_counts_stmt(&if_stmt.then_branch, counts);
                if let Some(else_branch) = &if_stmt.else_branch {
                    Self::collect_temp_use_counts_stmt(else_branch, counts);
                }
            }
            x_lir::Statement::While(while_stmt) => {
                Self::collect_temp_use_counts_expr(&while_stmt.condition, counts);
                Self::collect_temp_use_counts_stmt(&while_stmt.body, counts);
            }
            x_lir::Statement::DoWhile(do_while_stmt) => {
                Self::collect_temp_use_counts_stmt(&do_while_stmt.body, counts);
                Self::collect_temp_use_counts_expr(&do_while_stmt.condition, counts);
            }
            x_lir::Statement::For(for_stmt) => {
                if let Some(init) = &for_stmt.initializer {
                    Self::collect_temp_use_counts_stmt(init, counts);
                }
                if let Some(condition) = &for_stmt.condition {
                    Self::collect_temp_use_counts_expr(condition, counts);
                }
                if let Some(increment) = &for_stmt.increment {
                    Self::collect_temp_use_counts_expr(increment, counts);
                }
                Self::collect_temp_use_counts_stmt(&for_stmt.body, counts);
            }
            x_lir::Statement::Switch(switch_stmt) => {
                Self::collect_temp_use_counts_expr(&switch_stmt.expression, counts);
                for case in &switch_stmt.cases {
                    Self::collect_temp_use_counts_expr(&case.value, counts);
                    Self::collect_temp_use_counts_stmt(&case.body, counts);
                }
                if let Some(default) = &switch_stmt.default {
                    Self::collect_temp_use_counts_stmt(default, counts);
                }
            }
            x_lir::Statement::Match(match_stmt) => {
                Self::collect_temp_use_counts_expr(&match_stmt.scrutinee, counts);
                for case in &match_stmt.cases {
                    if let Some(guard) = &case.guard {
                        Self::collect_temp_use_counts_expr(guard, counts);
                    }
                    Self::collect_temp_use_counts_block(&case.body, counts);
                }
            }
            x_lir::Statement::Try(try_stmt) => {
                Self::collect_temp_use_counts_block(&try_stmt.body, counts);
                for catch in &try_stmt.catch_clauses {
                    Self::collect_temp_use_counts_block(&catch.body, counts);
                }
                if let Some(finally_block) = &try_stmt.finally_block {
                    Self::collect_temp_use_counts_block(finally_block, counts);
                }
            }
            x_lir::Statement::Return(Some(expr)) => {
                Self::collect_temp_use_counts_expr(expr, counts);
            }
            x_lir::Statement::Compound(block) => {
                Self::collect_temp_use_counts_block(block, counts);
            }
            _ => {}
        }
    }

    fn collect_temp_use_counts_expr(
        expr: &x_lir::Expression,
        counts: &mut std::collections::HashMap<String, usize>,
    ) {
        match expr {
            x_lir::Expression::Variable(name) => {
                if let Some(temp_name) = Self::normalized_temp_name(name) {
                    *counts.entry(temp_name).or_insert(0) += 1;
                }
            }
            x_lir::Expression::Unary(_, expr)
            | x_lir::Expression::AddressOf(expr)
            | x_lir::Expression::Dereference(expr)
            | x_lir::Expression::Parenthesized(expr)
            | x_lir::Expression::SizeOfExpr(expr) => {
                Self::collect_temp_use_counts_expr(expr, counts)
            }
            x_lir::Expression::Binary(_, lhs, rhs)
            | x_lir::Expression::AssignOp(_, lhs, rhs)
            | x_lir::Expression::Index(lhs, rhs) => {
                Self::collect_temp_use_counts_expr(lhs, counts);
                Self::collect_temp_use_counts_expr(rhs, counts);
            }
            x_lir::Expression::Assign(lhs, rhs) => {
                if !matches!(lhs.as_ref(), x_lir::Expression::Variable(_)) {
                    Self::collect_temp_use_counts_expr(lhs, counts);
                }
                Self::collect_temp_use_counts_expr(rhs, counts);
            }
            x_lir::Expression::Ternary(cond, then_expr, else_expr) => {
                Self::collect_temp_use_counts_expr(cond, counts);
                Self::collect_temp_use_counts_expr(then_expr, counts);
                Self::collect_temp_use_counts_expr(else_expr, counts);
            }
            x_lir::Expression::Call(callee, args) => {
                Self::collect_temp_use_counts_expr(callee, counts);
                for arg in args {
                    Self::collect_temp_use_counts_expr(arg, counts);
                }
            }
            x_lir::Expression::Member(obj, _)
            | x_lir::Expression::PointerMember(obj, _)
            | x_lir::Expression::Cast(_, obj) => Self::collect_temp_use_counts_expr(obj, counts),
            x_lir::Expression::Comma(exprs) => {
                for expr in exprs {
                    Self::collect_temp_use_counts_expr(expr, counts);
                }
            }
            x_lir::Expression::InitializerList(inits)
            | x_lir::Expression::CompoundLiteral(_, inits) => {
                for init in inits {
                    Self::collect_temp_use_counts_initializer(init, counts);
                }
            }
            x_lir::Expression::Literal(_)
            | x_lir::Expression::SizeOf(_)
            | x_lir::Expression::AlignOf(_) => {}
        }
    }

    fn collect_temp_use_counts_initializer(
        init: &x_lir::Initializer,
        counts: &mut std::collections::HashMap<String, usize>,
    ) {
        match init {
            x_lir::Initializer::Expression(expr) => {
                Self::collect_temp_use_counts_expr(expr, counts)
            }
            x_lir::Initializer::List(items) => {
                for item in items {
                    Self::collect_temp_use_counts_initializer(item, counts);
                }
            }
            x_lir::Initializer::Named(_, init) => {
                Self::collect_temp_use_counts_initializer(init, counts)
            }
            x_lir::Initializer::Indexed(expr, init) => {
                Self::collect_temp_use_counts_expr(expr, counts);
                Self::collect_temp_use_counts_initializer(init, counts);
            }
        }
    }

    /// 函数体是否写入（赋值或下标写）指定变量。
    fn block_writes_variable(block: &x_lir::Block, name: &str) -> bool {
        block
            .statements
            .iter()
            .any(|s| Self::stmt_writes_variable(s, name))
    }

    fn stmt_writes_variable(stmt: &x_lir::Statement, name: &str) -> bool {
        use x_lir::Statement;
        match stmt {
            Statement::Expression(e) => Self::expr_writes_variable(e, name),
            Statement::Variable(v) => v
                .initializer
                .as_ref()
                .is_some_and(|i| Self::expr_writes_variable(i, name)),
            Statement::Return(Some(e)) => Self::expr_writes_variable(e, name),
            Statement::Return(None) => false,
            Statement::If(i) => {
                Self::stmt_writes_variable(&i.then_branch, name)
                    || i.else_branch
                        .as_ref()
                        .is_some_and(|b| Self::stmt_writes_variable(b, name))
            }
            Statement::While(w) => Self::stmt_writes_variable(&w.body, name),
            Statement::DoWhile(w) => Self::stmt_writes_variable(&w.body, name),
            Statement::For(f) => Self::stmt_writes_variable(&f.body, name),
            Statement::Compound(b) => Self::block_writes_variable(b, name),
            _ => false,
        }
    }

    fn expr_writes_variable(e: &x_lir::Expression, name: &str) -> bool {
        use x_lir::Expression;
        match e {
            Expression::Assign(t, _) | Expression::AssignOp(_, t, _) => {
                Self::assigns_variable(t, name)
            }
            Expression::Binary(_, a, b) => {
                Self::expr_writes_variable(a, name) || Self::expr_writes_variable(b, name)
            }
            Expression::Unary(_, a) | Expression::Cast(_, a) | Expression::Parenthesized(a) => {
                Self::expr_writes_variable(a, name)
            }
            Expression::Call(f, args) => {
                Self::expr_writes_variable(f, name)
                    || args.iter().any(|a| Self::expr_writes_variable(a, name))
            }
            Expression::Index(a, i) => {
                Self::expr_writes_variable(a, name) || Self::expr_writes_variable(i, name)
            }
            Expression::Ternary(c, a, b) => {
                Self::expr_writes_variable(c, name)
                    || Self::expr_writes_variable(a, name)
                    || Self::expr_writes_variable(b, name)
            }
            Expression::Comma(items) => items.iter().any(|i| Self::expr_writes_variable(i, name)),
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::expr_writes_variable(o, name)
            }
            Expression::Dereference(p) => Self::expr_writes_variable(p, name),
            Expression::AddressOf(p) => Self::expr_writes_variable(p, name),
            _ => false,
        }
    }

    /// 赋值目标是否是 `name` 本身或 `name[i]`。
    fn assigns_variable(target: &x_lir::Expression, name: &str) -> bool {
        use x_lir::Expression;
        match target {
            Expression::Variable(n) => n == name,
            Expression::Index(a, _) => match a.as_ref() {
                Expression::Variable(n) => n == name,
                other => Self::assigns_variable(other, name),
            },
            Expression::Member(o, _)
            | Expression::PointerMember(o, _)
            | Expression::Dereference(o) => Self::assigns_variable(o, name),
            _ => false,
        }
    }

    fn block_uses_variable(block: &x_lir::Block, name: &str) -> bool {
        let mut counts = std::collections::HashMap::new();
        Self::collect_temp_use_counts_block(block, &mut counts);
        // Temp collector only handles temps; for named variables we need direct traversal.
        Self::block_uses_variable_direct(block, name)
    }

    fn block_uses_variable_direct(block: &x_lir::Block, name: &str) -> bool {
        block
            .statements
            .iter()
            .any(|stmt| Self::stmt_uses_variable(stmt, name))
    }

    fn stmt_uses_variable(stmt: &x_lir::Statement, name: &str) -> bool {
        match stmt {
            x_lir::Statement::Expression(expr) => Self::expr_uses_variable(expr, name),
            x_lir::Statement::Variable(var) => var
                .initializer
                .as_ref()
                .map(|expr| Self::expr_uses_variable(expr, name))
                .unwrap_or(false),
            x_lir::Statement::If(if_stmt) => {
                Self::expr_uses_variable(&if_stmt.condition, name)
                    || Self::stmt_uses_variable(&if_stmt.then_branch, name)
                    || if_stmt
                        .else_branch
                        .as_ref()
                        .map(|stmt| Self::stmt_uses_variable(stmt, name))
                        .unwrap_or(false)
            }
            x_lir::Statement::While(while_stmt) => {
                Self::expr_uses_variable(&while_stmt.condition, name)
                    || Self::stmt_uses_variable(&while_stmt.body, name)
            }
            x_lir::Statement::DoWhile(do_while_stmt) => {
                Self::stmt_uses_variable(&do_while_stmt.body, name)
                    || Self::expr_uses_variable(&do_while_stmt.condition, name)
            }
            x_lir::Statement::For(for_stmt) => {
                for_stmt
                    .initializer
                    .as_ref()
                    .map(|stmt| Self::stmt_uses_variable(stmt, name))
                    .unwrap_or(false)
                    || for_stmt
                        .condition
                        .as_ref()
                        .map(|expr| Self::expr_uses_variable(expr, name))
                        .unwrap_or(false)
                    || for_stmt
                        .increment
                        .as_ref()
                        .map(|expr| Self::expr_uses_variable(expr, name))
                        .unwrap_or(false)
                    || Self::stmt_uses_variable(&for_stmt.body, name)
            }
            x_lir::Statement::Switch(switch_stmt) => {
                Self::expr_uses_variable(&switch_stmt.expression, name)
                    || switch_stmt.cases.iter().any(|case| {
                        Self::expr_uses_variable(&case.value, name)
                            || Self::stmt_uses_variable(&case.body, name)
                    })
                    || switch_stmt
                        .default
                        .as_ref()
                        .map(|stmt| Self::stmt_uses_variable(stmt, name))
                        .unwrap_or(false)
            }
            x_lir::Statement::Match(match_stmt) => {
                Self::expr_uses_variable(&match_stmt.scrutinee, name)
                    || match_stmt.cases.iter().any(|case| {
                        case.guard
                            .as_ref()
                            .map(|expr| Self::expr_uses_variable(expr, name))
                            .unwrap_or(false)
                            || Self::block_uses_variable_direct(&case.body, name)
                    })
            }
            x_lir::Statement::Try(try_stmt) => {
                Self::block_uses_variable_direct(&try_stmt.body, name)
                    || try_stmt
                        .catch_clauses
                        .iter()
                        .any(|catch| Self::block_uses_variable_direct(&catch.body, name))
                    || try_stmt
                        .finally_block
                        .as_ref()
                        .map(|block| Self::block_uses_variable_direct(block, name))
                        .unwrap_or(false)
            }
            x_lir::Statement::Return(expr) => expr
                .as_ref()
                .map(|expr| Self::expr_uses_variable(expr, name))
                .unwrap_or(false),
            x_lir::Statement::Compound(block) => Self::block_uses_variable_direct(block, name),
            _ => false,
        }
    }

    fn expr_uses_variable(expr: &x_lir::Expression, name: &str) -> bool {
        match expr {
            x_lir::Expression::Variable(var_name) => var_name == name,
            x_lir::Expression::Unary(_, expr)
            | x_lir::Expression::AddressOf(expr)
            | x_lir::Expression::Dereference(expr)
            | x_lir::Expression::Parenthesized(expr)
            | x_lir::Expression::SizeOfExpr(expr)
            | x_lir::Expression::Member(expr, _)
            | x_lir::Expression::PointerMember(expr, _)
            | x_lir::Expression::Cast(_, expr) => Self::expr_uses_variable(expr, name),
            x_lir::Expression::Binary(_, lhs, rhs)
            | x_lir::Expression::AssignOp(_, lhs, rhs)
            | x_lir::Expression::Index(lhs, rhs) => {
                Self::expr_uses_variable(lhs, name) || Self::expr_uses_variable(rhs, name)
            }
            x_lir::Expression::Assign(lhs, rhs) => {
                (!matches!(lhs.as_ref(), x_lir::Expression::Variable(var_name) if var_name == name)
                    && Self::expr_uses_variable(lhs, name))
                    || Self::expr_uses_variable(rhs, name)
            }
            x_lir::Expression::Ternary(cond, then_expr, else_expr) => {
                Self::expr_uses_variable(cond, name)
                    || Self::expr_uses_variable(then_expr, name)
                    || Self::expr_uses_variable(else_expr, name)
            }
            x_lir::Expression::Call(callee, args) => {
                Self::expr_uses_variable(callee, name)
                    || args.iter().any(|arg| Self::expr_uses_variable(arg, name))
            }
            x_lir::Expression::Comma(exprs) => exprs
                .iter()
                .any(|expr| Self::expr_uses_variable(expr, name)),
            x_lir::Expression::InitializerList(inits)
            | x_lir::Expression::CompoundLiteral(_, inits) => inits
                .iter()
                .any(|init| Self::initializer_uses_variable(init, name)),
            x_lir::Expression::Literal(_)
            | x_lir::Expression::SizeOf(_)
            | x_lir::Expression::AlignOf(_) => false,
        }
    }

    fn initializer_uses_variable(init: &x_lir::Initializer, name: &str) -> bool {
        match init {
            x_lir::Initializer::Expression(expr) => Self::expr_uses_variable(expr, name),
            x_lir::Initializer::List(items) => items
                .iter()
                .any(|item| Self::initializer_uses_variable(item, name)),
            x_lir::Initializer::Named(_, init) => Self::initializer_uses_variable(init, name),
            x_lir::Initializer::Indexed(expr, init) => {
                Self::expr_uses_variable(expr, name) || Self::initializer_uses_variable(init, name)
            }
        }
    }

    fn function_uses_type_param(func: &x_lir::Function, type_param: &str) -> bool {
        Self::type_uses_name(&func.return_type, type_param)
            || func
                .parameters
                .iter()
                .any(|param| Self::type_uses_name(&param.type_, type_param))
            || Self::block_uses_type_param(&func.body, type_param)
    }

    fn block_uses_type_param(block: &x_lir::Block, type_param: &str) -> bool {
        block
            .statements
            .iter()
            .any(|stmt| Self::stmt_uses_type_param(stmt, type_param))
    }

    fn stmt_uses_type_param(stmt: &x_lir::Statement, type_param: &str) -> bool {
        match stmt {
            x_lir::Statement::Expression(expr) => Self::expr_uses_type_param(expr, type_param),
            x_lir::Statement::Variable(var) => {
                Self::type_uses_name(&var.type_, type_param)
                    || var
                        .initializer
                        .as_ref()
                        .map(|expr| Self::expr_uses_type_param(expr, type_param))
                        .unwrap_or(false)
            }
            x_lir::Statement::If(if_stmt) => {
                Self::expr_uses_type_param(&if_stmt.condition, type_param)
                    || Self::stmt_uses_type_param(&if_stmt.then_branch, type_param)
                    || if_stmt
                        .else_branch
                        .as_ref()
                        .map(|stmt| Self::stmt_uses_type_param(stmt, type_param))
                        .unwrap_or(false)
            }
            x_lir::Statement::While(while_stmt) => {
                Self::expr_uses_type_param(&while_stmt.condition, type_param)
                    || Self::stmt_uses_type_param(&while_stmt.body, type_param)
            }
            x_lir::Statement::DoWhile(do_while_stmt) => {
                Self::stmt_uses_type_param(&do_while_stmt.body, type_param)
                    || Self::expr_uses_type_param(&do_while_stmt.condition, type_param)
            }
            x_lir::Statement::For(for_stmt) => {
                for_stmt
                    .initializer
                    .as_ref()
                    .map(|stmt| Self::stmt_uses_type_param(stmt, type_param))
                    .unwrap_or(false)
                    || for_stmt
                        .condition
                        .as_ref()
                        .map(|expr| Self::expr_uses_type_param(expr, type_param))
                        .unwrap_or(false)
                    || for_stmt
                        .increment
                        .as_ref()
                        .map(|expr| Self::expr_uses_type_param(expr, type_param))
                        .unwrap_or(false)
                    || Self::stmt_uses_type_param(&for_stmt.body, type_param)
            }
            x_lir::Statement::Switch(switch_stmt) => {
                Self::expr_uses_type_param(&switch_stmt.expression, type_param)
                    || switch_stmt.cases.iter().any(|case| {
                        Self::expr_uses_type_param(&case.value, type_param)
                            || Self::stmt_uses_type_param(&case.body, type_param)
                    })
                    || switch_stmt
                        .default
                        .as_ref()
                        .map(|stmt| Self::stmt_uses_type_param(stmt, type_param))
                        .unwrap_or(false)
            }
            x_lir::Statement::Match(match_stmt) => {
                Self::expr_uses_type_param(&match_stmt.scrutinee, type_param)
                    || match_stmt.cases.iter().any(|case| {
                        case.guard
                            .as_ref()
                            .map(|expr| Self::expr_uses_type_param(expr, type_param))
                            .unwrap_or(false)
                            || Self::block_uses_type_param(&case.body, type_param)
                    })
            }
            x_lir::Statement::Try(try_stmt) => {
                Self::block_uses_type_param(&try_stmt.body, type_param)
                    || try_stmt
                        .catch_clauses
                        .iter()
                        .any(|catch| Self::block_uses_type_param(&catch.body, type_param))
                    || try_stmt
                        .finally_block
                        .as_ref()
                        .map(|block| Self::block_uses_type_param(block, type_param))
                        .unwrap_or(false)
            }
            x_lir::Statement::Return(expr) => expr
                .as_ref()
                .map(|expr| Self::expr_uses_type_param(expr, type_param))
                .unwrap_or(false),
            x_lir::Statement::Compound(block) => Self::block_uses_type_param(block, type_param),
            _ => false,
        }
    }

    fn expr_uses_type_param(expr: &x_lir::Expression, type_param: &str) -> bool {
        match expr {
            x_lir::Expression::Unary(_, expr)
            | x_lir::Expression::AddressOf(expr)
            | x_lir::Expression::Dereference(expr)
            | x_lir::Expression::Parenthesized(expr)
            | x_lir::Expression::SizeOfExpr(expr)
            | x_lir::Expression::Member(expr, _)
            | x_lir::Expression::PointerMember(expr, _)
            | x_lir::Expression::Cast(_, expr) => Self::expr_uses_type_param(expr, type_param),
            x_lir::Expression::Binary(_, lhs, rhs)
            | x_lir::Expression::Assign(lhs, rhs)
            | x_lir::Expression::AssignOp(_, lhs, rhs)
            | x_lir::Expression::Index(lhs, rhs) => {
                Self::expr_uses_type_param(lhs, type_param)
                    || Self::expr_uses_type_param(rhs, type_param)
            }
            x_lir::Expression::Ternary(cond, then_expr, else_expr) => {
                Self::expr_uses_type_param(cond, type_param)
                    || Self::expr_uses_type_param(then_expr, type_param)
                    || Self::expr_uses_type_param(else_expr, type_param)
            }
            x_lir::Expression::Call(callee, args) => {
                Self::expr_uses_type_param(callee, type_param)
                    || args
                        .iter()
                        .any(|arg| Self::expr_uses_type_param(arg, type_param))
            }
            x_lir::Expression::SizeOf(ty) | x_lir::Expression::AlignOf(ty) => {
                Self::type_uses_name(ty, type_param)
            }
            x_lir::Expression::Comma(exprs) => exprs
                .iter()
                .any(|expr| Self::expr_uses_type_param(expr, type_param)),
            x_lir::Expression::InitializerList(inits)
            | x_lir::Expression::CompoundLiteral(_, inits) => inits
                .iter()
                .any(|init| Self::initializer_uses_type_param(init, type_param)),
            x_lir::Expression::Literal(_) | x_lir::Expression::Variable(_) => false,
        }
    }

    fn initializer_uses_type_param(init: &x_lir::Initializer, type_param: &str) -> bool {
        match init {
            x_lir::Initializer::Expression(expr) => Self::expr_uses_type_param(expr, type_param),
            x_lir::Initializer::List(items) => items
                .iter()
                .any(|item| Self::initializer_uses_type_param(item, type_param)),
            x_lir::Initializer::Named(_, init) => {
                Self::initializer_uses_type_param(init, type_param)
            }
            x_lir::Initializer::Indexed(expr, init) => {
                Self::expr_uses_type_param(expr, type_param)
                    || Self::initializer_uses_type_param(init, type_param)
            }
        }
    }

    fn type_uses_name(ty: &x_lir::Type, type_name: &str) -> bool {
        match ty {
            x_lir::Type::Pointer(inner) | x_lir::Type::Qualified(_, inner) => {
                Self::type_uses_name(inner, type_name)
            }
            x_lir::Type::Array(inner, _) => Self::type_uses_name(inner, type_name),
            x_lir::Type::Tuple(items) => items
                .iter()
                .any(|item| Self::type_uses_name(item, type_name)),
            x_lir::Type::FunctionPointer(ret, params) => {
                Self::type_uses_name(ret, type_name)
                    || params
                        .iter()
                        .any(|param| Self::type_uses_name(param, type_name))
            }
            x_lir::Type::Named(name) => name == type_name,
            _ => false,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_config_default() {
        let config = ZigBackendConfig::default();
        assert!(!config.optimize);
        assert!(config.debug_info);
        assert!(config.output_dir.is_none());
        assert_eq!(config.target, ZigTarget::Native);
    }

    #[test]
    fn test_zig_target() {
        assert_eq!(ZigTarget::Native.as_zig_target(), "native");
        assert_eq!(ZigTarget::Wasm32Wasi.as_zig_target(), "wasm32-wasi");
        assert_eq!(
            ZigTarget::Wasm32Freestanding.as_zig_target(),
            "wasm32-freestanding"
        );
        assert_eq!(ZigTarget::Native.output_extension(), "");
        assert_eq!(ZigTarget::Wasm32Wasi.output_extension(), ".wasm");
    }

    /// `as integer` on a character/string-byte operand must not assume the
    /// operand is a float: the generated code dispatches on the operand's
    /// @TypeOf through `__x_int_cast`, and float targets use `__x_f64_arg`.
    #[test]
    fn cast_emission_dispatches_on_source_type() {
        use x_lir::{Expression, Function, Literal, Program, Statement, Type};

        let mut program = Program::new();
        let mut func = Function::new("main", Type::Long);
        // let n: i64 = 'A' as integer
        func.body
            .statements
            .push(Statement::Variable(x_lir::Variable {
                name: "n".to_string(),
                type_: Type::Long,
                initializer: Some(Expression::Cast(
                    Type::Long,
                    Box::new(Expression::Literal(Literal::Char('A'))),
                )),
                is_static: false,
                is_extern: false,
            }));
        // let f: f64 = 42 as float
        func.body
            .statements
            .push(Statement::Variable(x_lir::Variable {
                name: "f".to_string(),
                type_: Type::Double,
                initializer: Some(Expression::Cast(
                    Type::Double,
                    Box::new(Expression::Literal(Literal::Integer(42))),
                )),
                is_static: false,
                is_extern: false,
            }));
        func.body
            .statements
            .push(Statement::Return(Some(Expression::int(0))));
        program.add(x_lir::Declaration::Function(func));

        let mut backend = ZigBackend::new(ZigBackendConfig::default());
        let output = backend.generate_from_lir(&program).unwrap();
        let code = String::from_utf8_lossy(&output.files[0].content);
        assert!(
            code.contains("__x_int_cast(i64,"),
            "integer cast must dispatch on the source type:
{code}"
        );
        assert!(
            code.contains("@as(f64, __x_f64_arg("),
            "float cast must accept integer operands:
{code}"
        );
    }

    /// `main` exits explicitly, so its return expression must be evaluated (for
    /// side effects) before `std.process.exit`; otherwise `return f()` silently
    /// skips the call.
    #[test]
    fn main_return_expression_is_evaluated_before_exit() {
        use x_lir::{Expression, Function, Program, Statement, Type};

        let mut program = Program::new();
        let mut main = Function::new("main", Type::Long);
        main.body
            .statements
            .push(Statement::Return(Some(Expression::Call(
                Box::new(Expression::Variable("helper".to_string())),
                Vec::new(),
            ))));
        program.add(x_lir::Declaration::Function(main));

        let mut backend = ZigBackend::new(ZigBackendConfig::default());
        let output = backend.generate_from_lir(&program).unwrap();
        let code = String::from_utf8_lossy(&output.files[0].content);
        let main_start = code.find("fn main").expect("main emitted");
        let main_body = &code[main_start..];
        let call = main_body.find("helper()").expect("return call emitted");
        let exit = main_body
            .find("std.process.exit(0);")
            .expect("exit emitted");
        assert!(
            call < exit,
            "main must evaluate its return expression before exiting:
{code}"
        );
    }

    #[test]
    fn test_generate_from_lir_empty() {
        let lir = LirProgram {
            declarations: vec![],
        };

        let mut backend = ZigBackend::new(ZigBackendConfig::default());
        let output = backend.generate_from_lir(&lir).unwrap();
        let zig_code = String::from_utf8_lossy(&output.files[0].content);
        assert!(zig_code.contains("// Generated by X-Lang"));
        assert!(zig_code.contains("const std = @import"));
    }

    #[test]
    fn test_lir_type_mapping() {
        let backend = ZigBackend::new(ZigBackendConfig::default());
        assert_eq!(backend.emit_lir_type(&x_lir::Type::Void), "void");
        assert_eq!(backend.emit_lir_type(&x_lir::Type::Bool), "bool");
        assert_eq!(backend.emit_lir_type(&x_lir::Type::Int), "i32");
        assert_eq!(backend.emit_lir_type(&x_lir::Type::Uint), "u32");
        assert_eq!(backend.emit_lir_type(&x_lir::Type::Long), "i64");
        assert_eq!(backend.emit_lir_type(&x_lir::Type::Float), "f32");
        assert_eq!(backend.emit_lir_type(&x_lir::Type::Double), "f64");
        assert_eq!(backend.emit_lir_type(&x_lir::Type::Size), "usize");
        // X characters are Unicode codepoints carried as i64, not raw bytes.
        assert_eq!(backend.emit_lir_type(&x_lir::Type::Char), "i64");
        assert_eq!(
            backend.emit_lir_type(&x_lir::Type::Pointer(Box::new(x_lir::Type::Int))),
            "*i32"
        );
        assert_eq!(
            backend.emit_lir_type(&x_lir::Type::Array(Box::new(x_lir::Type::Int), Some(10))),
            "[10]i32"
        );
        assert_eq!(
            backend.emit_lir_type(&x_lir::Type::Array(Box::new(x_lir::Type::Int), None)),
            "[]i32"
        );
        assert_eq!(
            backend.emit_lir_type(&x_lir::Type::Tuple(vec![
                x_lir::Type::Int,
                x_lir::Type::Bool
            ])),
            "struct { f0: i32, f1: bool }"
        );
    }
}
