//! Java 后端 - 生成 Java 25 LTS 源代码
//!
//! 面向 JVM 平台，生成 Java 源代码
//!
//! ## Java 25 LTS 特性支持 (2025年9月发布)
//! - Records（记录类）
//! - Pattern matching for switch（switch 模式匹配）
//! - Sealed classes（密封类）
//! - Text blocks（文本块）
//! - Virtual threads（虚拟线程）
//! - Structured concurrency（结构化并发）
//! - Scoped values
//! - Pattern matching for switch with primitives

#![allow(clippy::only_used_in_recursion, clippy::useless_format)]

use std::path::PathBuf;
use x_codegen::{headers, CodeGenerator, CodegenOutput, FileType, OutputFile};
use x_lir::Program as LirProgram;

/// XIR emitter (Tier2; dispatch-form Java source from unified XIR).
pub mod xir;

/// Java 后端配置
#[derive(Debug, Clone)]
pub struct JavaConfig {
    pub output_dir: Option<PathBuf>,
    pub optimize: bool,
    pub debug_info: bool,
    /// 生成的 Java 类名（默认为 "Main"）
    pub class_name: String,
}

impl Default for JavaConfig {
    fn default() -> Self {
        Self {
            output_dir: None,
            optimize: false,
            debug_info: true,
            class_name: "Main".to_string(),
        }
    }
}

/// Java 后端
pub struct JavaBackend {
    config: JavaConfig,
    /// 代码缓冲区（统一管理输出和缩进）
    buffer: x_codegen::CodeBuffer,
    /// 变量类型映射（用于在赋值时插入类型转换）
    var_types: std::collections::HashMap<String, String>,
    /// 是否正在发射 main 函数体（决定 Return 的形态：void 方法内只能 return;）
    in_main_body: bool,
}

pub type JavaResult<T> = Result<T, x_codegen::CodeGenError>;

impl JavaBackend {
    pub fn new(config: JavaConfig) -> Self {
        Self {
            config,
            buffer: x_codegen::CodeBuffer::new(),
            var_types: std::collections::HashMap::new(),
            in_main_body: false,
        }
    }

    /// 输出一行代码
    fn line(&mut self, s: &str) -> JavaResult<()> {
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

    /// Wrap a value expression with a cast if the target variable's declared type
    /// expects a different type than what the expression produces.
    /// For example, `long t1 = x_struct_get_xvalue(...)` needs a cast because
    /// `x_struct_get_xvalue` returns XValue but `t1` is long.
    fn wrap_with_cast(&self, var_name: &str, value_str: &str) -> String {
        let target_ty = match self.var_types.get(var_name) {
            Some(ty) => ty.as_str(),
            None => return value_str.to_string(),
        };
        // boolean -> numeric: the LIR may assign a Bool temp to a Long slot
        // (e.g. `let mutable running = true` lowered with a Long-typed var).
        if matches!(
            target_ty,
            "long" | "int" | "short" | "byte" | "double" | "float"
        ) {
            if let Some(vty) = self.var_types.get(value_str) {
                if vty == "boolean" {
                    return format!("({} ? 1L : 0L)", value_str);
                }
            }
        }
        // If the value is already a function call that returns the right type, no cast needed.
        // Heuristic: if value_str starts with x_struct_get_xvalue, it returns XValue.
        if value_str.starts_with("x_struct_get_xvalue(") {
            match target_ty {
                "long" | "int" | "short" | "byte" => return format!("x_as_int({})", value_str),
                "double" | "float" => return format!("x_as_double({})", value_str),
                "boolean" => return format!("x_as_bool({})", value_str),
                "String" => return format!("x_as_str({})", value_str),
                "XValue" => return value_str.to_string(),
                _ => return value_str.to_string(),
            }
        }
        // If the value is a function call that returns XValue but target is primitive.
        if value_str.starts_with("x_from_ptr(") || value_str.starts_with("x_struct_get(") {
            match target_ty {
                "long" | "int" | "short" | "byte" => return format!("x_as_int({})", value_str),
                "double" | "float" => return format!("x_as_double({})", value_str),
                "boolean" => return format!("x_as_bool({})", value_str),
                "String" => return format!("x_as_str({})", value_str),
                _ => {}
            }
        }
        value_str.to_string()
    }

    /// True when a LIR expression statically represents a Java String
    /// (C string / char*): string literals, String-typed variables, or casts
    /// to Pointer(Char).
    fn is_string_operand(&self, e: &x_lir::Expression) -> bool {
        use x_lir::Expression;
        match e {
            Expression::Literal(x_lir::Literal::String(_)) => true,
            Expression::Variable(n) => self
                .var_types
                .get(n)
                .map(|t| t == "String")
                .unwrap_or(false),
            Expression::Cast(ty, _) => matches!(
                Self::peel_qualified(ty),
                x_lir::Type::Pointer(p) if matches!(p.as_ref(), x_lir::Type::Char)
            ),
            Expression::Call(callee, _) => matches!(
                callee.as_ref(),
                Expression::Variable(n)
                    if matches!(n.as_str(), "x_as_str" | "string_substring" | "string_trim" | "string_to_upper" | "string_to_lower" | "x_str_concat" | "compute_pi_digits" | "regex_replace_all" | "string_split")
            ),
            _ => false,
        }
    }

    fn peel_qualified(ty: &x_lir::Type) -> &x_lir::Type {
        match ty {
            x_lir::Type::Qualified(_, inner) => Self::peel_qualified(inner),
            other => other,
        }
    }

    /// 获取当前输出
    fn output(&self) -> &str {
        self.buffer.as_str()
    }

    /// Emit file header with package and imports (Java 25 LTS)
    fn emit_header(&mut self) -> JavaResult<()> {
        self.line(headers::JAVA)?;
        self.line("// DO NOT EDIT")?;
        self.line("// Target: Java 25 LTS (September 2025)")?;
        self.line("")?;
        // Java 25 标准库导入
        self.line("import java.util.*;")?;
        self.line("")?;
        Ok(())
    }

    /// Emit a pure-Java implementation of the X runtime (mirrors xrt.c).
    fn emit_runtime_prelude(&mut self) -> JavaResult<()> {
        const PRELUDE: &str = r#"// --- X runtime (mirrors library/runtime/xrt.c) ---
static XValue x_from_int(long v) { XValue x = new XValue(); x.tag = 0; x.payload0 = v; return x; }
static XValue x_from_double(double v) { XValue x = new XValue(); x.tag = 1; x.payload0 = v; return x; }
static XValue x_from_bool(long v) { XValue x = new XValue(); x.tag = 2; x.payload0 = v; return x; }
static XValue x_from_char(long v) { XValue x = new XValue(); x.tag = 3; x.payload0 = v; return x; }
static XValue x_from_str(String s) { XValue x = new XValue(); x.tag = 4; x.payload0 = s; return x; }
static XValue x_from_ptr(Object p) { XValue x = new XValue(); x.tag = 5; x.payload0 = p; return x; }

// Opaque heap allocation for class/struct construction.
static XValue malloc(long n) { return x_from_ptr(new java.util.HashMap<String, Object>()); }
static void free(Object p) {}

// Helper to convert a value to XValue (for struct field assignment).
static XValue x_from_value(Object v) {
    if (v instanceof XValue) return (XValue) v;
    if (v instanceof Double || v instanceof Float) return x_from_double(((Number) v).doubleValue());
    if (v instanceof Number) return x_from_int(((Number) v).longValue());
    if (v instanceof Boolean) return x_from_bool(((Boolean) v) ? 1L : 0L);
    if (v != null) return x_from_str(v.toString());
    return x_from_int(0);
}

// Struct field access helpers (XValue payload0 is a Map for struct types).
@SuppressWarnings("unchecked")
static Object x_struct_get(XValue v, String field) {
    if (v == null || v.payload0 == null || !(v.payload0 instanceof java.util.Map)) return x_from_int(0);
    java.util.Map<String, Object> map = (java.util.Map<String, Object>) v.payload0;
    Object val = map.get(field);
    return val != null ? val : x_from_int(0);
}
@SuppressWarnings("unchecked")
static long x_struct_get_long(XValue v, String field) {
    Object val = x_struct_get(v, field);
    if (val instanceof Number) return ((Number) val).longValue();
    if (val instanceof XValue) return x_as_int((XValue) val);
    return 0;
}
@SuppressWarnings("unchecked")
static XValue x_struct_get_xvalue(XValue v, String field) {
    Object val = x_struct_get(v, field);
    if (val instanceof XValue) return (XValue) val;
    if (val instanceof Number) return x_from_int(((Number) val).longValue());
    if (val != null) return x_from_str(val.toString());
    return x_from_int(0);
}
@SuppressWarnings("unchecked")
static void x_struct_set(XValue v, String field, XValue val) {
    if (v == null) return;
    if (!(v.payload0 instanceof java.util.Map)) {
        v.payload0 = new java.util.HashMap<String, Object>();
    }
    ((java.util.Map<String, Object>) v.payload0).put(field, val);
}

static XValue x_list_new() { XValue x = new XValue(); x.tag = 6; x.payload0 = new ArrayList<XValue>(); return x; }
@SuppressWarnings("unchecked")
// Returns the list so `t = array_push(...)` assignments compile (the LIR
// treats push as an expression; Java cannot assign a void call).
static XValue x_list_push(XValue l, XValue item) { ((ArrayList<XValue>) l.payload0).add(item); return l; }
static XValue array_push(XValue l, XValue item) { return x_list_push(l, item); }
@SuppressWarnings("unchecked")
static XValue x_list_get(XValue l, long i) {
    ArrayList<XValue> arr = (ArrayList<XValue>) l.payload0;
    return (i >= 0 && i < arr.size()) ? arr.get((int) i) : x_from_int(0);
}
@SuppressWarnings("unchecked")
static void x_list_set(XValue l, long i, XValue v) {
    ArrayList<XValue> arr = (ArrayList<XValue>) l.payload0;
    if (i >= 0 && i < arr.size()) arr.set((int) i, v);
}
static long x_list_len(XValue l) { return ((ArrayList<XValue>) l.payload0).size(); }
static XValue x_map_new() { XValue x = new XValue(); x.tag = 7; x.payload0 = new ArrayList<>(); return x; }

static long x_as_int(XValue v) {
    if (v == null) return 0;
    if (v.tag == 0 || v.tag == 2 || v.tag == 3) return ((Number) v.payload0).longValue();
    if (v.tag == 1) return (long) ((Number) v.payload0).doubleValue();
    return 0;
}
static double x_as_double(XValue v) {
    if (v == null) return 0.0;
    if (v.tag == 1) return ((Number) v.payload0).doubleValue();
    if (v.tag == 0) return ((Number) v.payload0).longValue();
    return 0.0;
}
static long x_as_bool(XValue v) { return (v != null && v.payload0 != null && !v.payload0.equals(0) && !v.payload0.equals(0.0)) ? 1 : 0; }
static String x_as_str(XValue v) {
    if (v == null) return "";
    if (v.tag == 4) return (String) v.payload0;
    return x_fmt_value(v);
}
static XValue x_as_ptr(XValue v) { return v != null && v.tag == 5 ? (XValue) v.payload0 : v; }

static String _x_fmt_double(double d) {
    if (d == Math.rint(d) && Math.abs(d) < 1e18 && !Double.isInfinite(d)) {
        return String.format("%.1f", d);
    }
    return Double.toString(d);
}

static String x_fmt_value(XValue v) {
    if (v == null) return "null";
    int t = v.tag;
    switch (t) {
        case 0: return Long.toString(((Number) v.payload0).longValue());
        case 1: return _x_fmt_double(((Number) v.payload0).doubleValue());
        case 2: return v.payload0 != null && !v.payload0.equals(0) ? "true" : "false";
        case 3: return String.valueOf((char) ((Number) v.payload0).intValue());
        case 4: return (String) v.payload0;
        case 5: return "Pointer(0x" + Integer.toHexString(System.identityHashCode(v.payload0)) + ")";
        case 6: {
            StringBuilder sb = new StringBuilder("[");
            ArrayList<XValue> arr = (ArrayList<XValue>) v.payload0;
            for (int i = 0; i < arr.size(); i++) {
                if (i > 0) sb.append(", ");
                sb.append(x_fmt_value(arr.get(i)));
            }
            return sb.append("]").toString();
        }
        default: return "";
    }
}

static String x_to_str(XValue v) { return x_fmt_value(v); }
static String x_str_concat(Object a, Object b) {
    String sa = (a instanceof XValue) ? x_fmt_value((XValue) a) : (a == null ? "" : a.toString());
    String sb = (b instanceof XValue) ? x_fmt_value((XValue) b) : (b == null ? "" : b.toString());
    return sa + sb;
}
static void x_print(XValue v) { System.out.println(x_fmt_value(v)); }
static void x_print_inline(XValue v) { System.out.print(x_fmt_value(v)); }
static void x_print_newline() { System.out.println(); }
// __index__ is the desugared target of `a[i]` indexing. Accepts Object so
// both XValue lists and raw Strings (C strings) can be indexed.
static XValue __index__(Object a, long i) {
    if (a == null) return x_from_int(0);
    if (a instanceof String) {
        String s = (String) a;
        if (i >= 0 && i < s.length()) return x_from_char(s.charAt((int) i));
        return x_from_str("");
    }
    XValue x = (XValue) a;
    if (x.tag == 6) return x_list_get(x, i);
    if (x.tag == 4) {
        String s = (String) x.payload0;
        if (i >= 0 && i < s.length()) return x_from_char(s.charAt((int) i));
        return x_from_str("");
    }
    return x_from_int(0);
}
static int strlen(String s) { return s == null ? 0 : s.length(); }
static double sqrt(double x) { return Math.sqrt(x); }
static double floor(double x) { return Math.floor(x); }
static double ceil(double x) { return Math.ceil(x); }
static double fabs(double x) { return Math.abs(x); }
static double pow(double x, double y) { return Math.pow(x, y); }

// getline: read a line from stdin. The String buffer argument is immutable,
// so the line is stashed in a static and indexed via __x_buf_char (the codegen
// routes `buffer[i]` on char* through it, falling back to the stash).
static java.io.BufferedReader __x_reader = null;
static String __x_line = null;
static long getline(Object line, Object size, Object stream) {
    try {
        if (__x_reader == null) __x_reader = new java.io.BufferedReader(new java.io.InputStreamReader(System.in));
        __x_line = __x_reader.readLine();
        return __x_line == null ? -1 : __x_line.length();
    } catch (Exception e) {
        return -1;
    }
}
static char __x_buf_char(String s, long i) {
    String src = s != null ? s : __x_line;
    if (src == null) return '\0';
    return (i >= 0 && i < src.length()) ? src.charAt((int) i) : '\0';
}

// compute_pi_digits: Rabinowitz-Wagon, ported from xrt.c.
static String compute_pi_digits(long n) {
    if (n <= 0) return "";
    long want = n + 1;
    int len = (int) ((10 * want) / 3 + 2);
    int[] a = new int[len];
    java.util.Arrays.fill(a, 2);
    StringBuilder buf = new StringBuilder();
    int produced = 0;
    int nines = 0;
    int predigit = 0;
    while (produced < want) {
        long q = 0;
        for (int i = len - 1; i >= 0; i--) {
            long x = 10L * a[i] + q * (i + 1);
            a[i] = (int) (x % (2 * i + 1));
            q = x / (2 * i + 1);
        }
        a[0] = (int) (q % 10);
        q = q / 10;
        if (q == 9) {
            nines++;
        } else if (q == 10) {
            buf.append((char) ('0' + predigit + 1));
            produced++;
            for (int k = 0; k < nines && produced < want; k++) { buf.append('0'); produced++; }
            predigit = 0;
            nines = 0;
        } else {
            buf.append((char) ('0' + predigit));
            produced++;
            predigit = (int) q;
            for (int k = 0; k < nines && produced < want; k++) { buf.append('9'); produced++; }
            nines = 0;
        }
    }
    return buf.substring(1);
}

static long regex_match_count(String text, String pattern) {
    if (text == null || pattern == null) return 0;
    try {
        java.util.regex.Matcher m = java.util.regex.Pattern.compile(pattern).matcher(text);
        long c = 0;
        while (m.find()) c++;
        return c;
    } catch (Exception e) {
        return 0;
    }
}
static String regex_replace_all(String text, String pattern, String replacement) {
    if (text == null || pattern == null) return text;
    try {
        return text.replaceAll(pattern, replacement);
    } catch (Exception e) {
        return text;
    }
}
// --- end X runtime ---
"#;
        for l in PRELUDE.lines() {
            self.line(l)?;
        }
        self.line("")?;
        Ok(())
    }

    /// 映射 LIR 类型到 Java 类型
    fn lir_type_to_java(&self, ty: &x_lir::Type) -> String {
        use x_lir::Type::*;
        match ty {
            Void => "void".to_string(),
            Bool => "boolean".to_string(),
            Char => "char".to_string(),
            Schar | Short => "short".to_string(),
            Uchar | Ushort | Int | Uint => "int".to_string(),
            CInt => "int".to_string(),
            Long | Ulong | LongLong | UlongLong => "long".to_string(),
            Float => "float".to_string(),
            Double | LongDouble => "double".to_string(),
            Size | Ptrdiff | Intptr | Uintptr => "long".to_string(),
            Pointer(inner) => {
                // In Java, `char*` (C string) is represented as `String`.
                if matches!(inner.as_ref(), Char) {
                    "String".to_string()
                } else if matches!(inner.as_ref(), Named(_)) {
                    // Pointers to named types (classes/structs) are represented as XValue.
                    "XValue".to_string()
                } else {
                    // All remaining pointer forms (`void*`, `char**`, `*CSize`, ...)
                    // are extern-shim handles with no sensible Java array type;
                    // use Object.
                    "Object".to_string()
                }
            }
            Array(inner, _) => format!("{}[]", self.lir_type_to_java(inner)),
            Tuple(items) => {
                let item_strs: Vec<String> = items
                    .iter()
                    .map(|item| self.lir_type_to_java(item))
                    .collect();
                format!("Object /* tuple<{}> */", item_strs.join(", "))
            }
            Named(n) => n.clone(),
            FunctionPointer(_, _) => "java.util.function.Function".to_string(),
            Qualified(_, inner) => self.lir_type_to_java(inner),
        }
    }

    // ========================================================================
    // LIR declaration generation
    // ========================================================================

    /// Generate code for a LIR declaration (dispatches to specific handlers)
    fn generate_lir_declaration(&mut self, decl: &x_lir::Declaration) -> JavaResult<()> {
        match decl {
            x_lir::Declaration::Import(import) => self.generate_lir_import(import),
            x_lir::Declaration::Function(func) => self.generate_lir_function(func),
            x_lir::Declaration::Global(global) => self.generate_lir_global(global),
            x_lir::Declaration::Struct(struct_) => self.generate_lir_struct(struct_),
            x_lir::Declaration::Class(class) => self.generate_lir_class(class),
            x_lir::Declaration::VTable(vtable) => self.generate_lir_vtable(vtable),
            x_lir::Declaration::Enum(enum_) => self.generate_lir_enum(enum_),
            x_lir::Declaration::TypeAlias(alias) => self.generate_lir_type_alias(alias),
            x_lir::Declaration::Newtype(nt) => self.generate_lir_newtype(nt),
            x_lir::Declaration::Trait(trait_) => self.generate_lir_trait(trait_),
            x_lir::Declaration::Effect(effect) => self.generate_lir_effect(effect),
            x_lir::Declaration::Impl(impl_) => self.generate_lir_impl(impl_),
            x_lir::Declaration::ExternFunction(ext) => self.generate_lir_extern_function(ext),
        }
    }

    /// Generate import declaration
    fn generate_lir_import(&mut self, import: &x_lir::Import) -> JavaResult<()> {
        if import.import_all {
            self.line(&format!("import {}.*;", import.module_path))?;
        } else if !import.symbols.is_empty() {
            for (name, alias) in &import.symbols {
                if let Some(alias) = alias {
                    self.line(&format!(
                        "import {}.{}; // alias: {}",
                        import.module_path, name, alias
                    ))?;
                } else {
                    self.line(&format!("import {}.{};", import.module_path, name))?;
                }
            }
        }
        self.line("")?;
        Ok(())
    }

    /// Generate function declaration (non-main)
    fn generate_lir_function(&mut self, func: &x_lir::Function) -> JavaResult<()> {
        // main is handled separately in generate_from_lir
        if func.name == "main" {
            return Ok(());
        }

        // Runtime-provided shims (emitted in the PRELUDE) must not be generated
        // again from their LIR declarations; the prelude versions have the
        // correct Java signatures/return types (e.g. array_push returns XValue).
        const RUNTIME_PROVIDED: &[&str] = &[
            "x_from_int",
            "x_from_double",
            "x_from_bool",
            "x_from_char",
            "x_from_str",
            "x_from_ptr",
            "malloc",
            "free",
            "x_from_value",
            "x_struct_get",
            "x_struct_get_long",
            "x_struct_get_xvalue",
            "x_struct_set",
            "x_list_new",
            "x_list_push",
            "array_push",
            "x_list_get",
            "x_list_set",
            "x_list_len",
            "x_map_new",
            "x_as_int",
            "x_as_double",
            "x_as_bool",
            "x_as_str",
            "x_as_ptr",
            "_x_fmt_double",
            "x_fmt_value",
            "x_to_str",
            "x_str_concat",
            "x_print",
            "x_print_inline",
            "x_print_newline",
            "__index__",
            "strlen",
            "sqrt",
            "floor",
            "ceil",
            "fabs",
            "pow",
            "getline",
            "__x_buf_char",
            "compute_pi_digits",
            "regex_match_count",
            "regex_replace_all",
        ];
        if RUNTIME_PROVIDED.contains(&func.name.as_str()) {
            return Ok(());
        }

        let ret = self.lir_type_to_java(&func.return_type);
        // Track parameter types so string comparisons/assignments involving
        // parameters (e.g. `if c == "A"` in complement) use equals/compareTo.
        for p in &func.parameters {
            self.var_types
                .insert(p.name.clone(), self.lir_type_to_java(&p.type_));
        }
        let params: Vec<String> = func
            .parameters
            .iter()
            .map(|p| format!("{} {}", self.lir_type_to_java(&p.type_), p.name))
            .collect();

        let type_params = if func.type_params.is_empty() {
            String::new()
        } else {
            format!("<{}> ", func.type_params.join(", "))
        };

        self.line(&format!(
            "public static {}{} {}({}) {{",
            type_params,
            ret,
            func.name,
            params.join(", ")
        ))?;
        self.indent();

        for stmt in &func.body.statements {
            self.emit_lir_statement(stmt)?;
        }

        self.dedent();
        self.line("}")?;
        self.line("")?;
        Ok(())
    }

    /// Generate global variable as static class field
    fn generate_lir_global(&mut self, global: &x_lir::GlobalVar) -> JavaResult<()> {
        let ty = self.lir_type_to_java(&global.type_);
        let vis = if global.is_static {
            "private"
        } else {
            "public"
        };
        if let Some(init) = &global.initializer {
            let init_str = self.emit_lir_expr(init)?;
            self.line(&format!(
                "{} static {} {} = {};",
                vis, ty, global.name, init_str
            ))?;
        } else {
            self.line(&format!("{} static {} {};", vis, ty, global.name))?;
        }
        self.line("")?;
        Ok(())
    }

    /// Generate struct as Java record
    fn generate_lir_struct(&mut self, struct_: &x_lir::Struct) -> JavaResult<()> {
        let fields: Vec<String> = struct_
            .fields
            .iter()
            .map(|f| format!("{} {}", self.lir_type_to_java(&f.type_), f.name))
            .collect();
        self.line(&format!(
            "record {}({}) {{}}",
            struct_.name,
            fields.join(", ")
        ))?;
        self.line("")?;
        Ok(())
    }

    /// Generate class declaration
    fn generate_lir_class(&mut self, class: &x_lir::Class) -> JavaResult<()> {
        let mut decl = format!("static class {}", class.name);
        if let Some(base) = &class.extends {
            decl.push_str(&format!(" extends {}", base));
        }
        if !class.implements.is_empty() {
            decl.push_str(&format!(" implements {}", class.implements.join(", ")));
        }
        decl.push_str(" {");
        self.line(&decl)?;
        self.indent();

        for field in &class.fields {
            let ty = self.lir_type_to_java(&field.type_);
            self.line(&format!("{} {};", ty, field.name))?;
        }

        if class.has_vtable {
            self.line(&format!(
                "// vtable: {} methods",
                class.vtable_indices.len()
            ))?;
        }

        self.dedent();
        self.line("}")?;
        self.line("")?;
        Ok(())
    }

    /// Generate vtable as interface with method signatures
    fn generate_lir_vtable(&mut self, vtable: &x_lir::VTable) -> JavaResult<()> {
        self.line(&format!(
            "interface {}VTable {{ // for class {}",
            vtable.name, vtable.class_name
        ))?;
        self.indent();

        for entry in &vtable.entries {
            let params: Vec<String> = entry
                .function_type
                .param_types
                .iter()
                .enumerate()
                .map(|(i, ty)| format!("{} arg{}", self.lir_type_to_java(ty), i))
                .collect();
            let return_type = self.lir_type_to_java(&entry.function_type.return_type);
            self.line(&format!(
                "{} {}({});",
                return_type,
                entry.method_name,
                params.join(", ")
            ))?;
        }

        self.dedent();
        self.line("}")?;
        self.line("")?;
        Ok(())
    }

    /// Generate enum declaration
    fn generate_lir_enum(&mut self, enum_: &x_lir::Enum) -> JavaResult<()> {
        self.line(&format!("enum {} {{", enum_.name))?;
        self.indent();

        let variant_strs: Vec<String> = enum_
            .variants
            .iter()
            .map(|v| {
                if let Some(value) = v.value {
                    format!("{}({})", v.name, value)
                } else {
                    v.name.clone()
                }
            })
            .collect();
        self.line(&format!("{};", variant_strs.join(", ")))?;

        // If any variant has an explicit value, generate the value field + constructor
        if enum_.variants.iter().any(|v| v.value.is_some()) {
            self.line("")?;
            self.line("private final int value;")?;
            self.line(&format!(
                "{}(int value) {{ this.value = value; }}",
                enum_.name
            ))?;
            self.line(&format!("{}() {{ this.value = -1; }}", enum_.name))?;
            self.line("public int getValue() { return value; }")?;
        }

        self.dedent();
        self.line("}")?;
        self.line("")?;
        Ok(())
    }

    /// Generate type alias as comment (Java doesn't have type aliases)
    fn generate_lir_type_alias(&mut self, alias: &x_lir::TypeAlias) -> JavaResult<()> {
        let ty = self.lir_type_to_java(&alias.type_);
        self.line(&format!("// type alias: {} = {}", alias.name, ty))?;
        self.line("")?;
        Ok(())
    }

    /// Generate newtype as wrapper class
    fn generate_lir_newtype(&mut self, nt: &x_lir::Newtype) -> JavaResult<()> {
        let ty = self.lir_type_to_java(&nt.type_);
        self.line(&format!("record {}({} value) {{}}", nt.name, ty))?;
        self.line("")?;
        Ok(())
    }

    /// Generate trait as Java interface
    fn generate_lir_trait(&mut self, trait_: &x_lir::Trait) -> JavaResult<()> {
        let type_params = if trait_.type_params.is_empty() {
            String::new()
        } else {
            format!("<{}>", trait_.type_params.join(", "))
        };

        let mut decl = format!("interface {}{}", trait_.name, type_params);
        if !trait_.extends.is_empty() {
            decl.push_str(&format!(" extends {}", trait_.extends.join(", ")));
        }
        decl.push_str(" {");
        self.line(&decl)?;
        self.indent();

        for method in &trait_.methods {
            let ret_ty = method
                .return_type
                .as_ref()
                .map(|ty| self.lir_type_to_java(ty))
                .unwrap_or_else(|| "void".to_string());
            let params: Vec<String> = method
                .parameters
                .iter()
                .map(|p| format!("{} {}", self.lir_type_to_java(&p.type_), p.name))
                .collect();
            let method_type_params = if method.type_params.is_empty() {
                String::new()
            } else {
                format!("<{}> ", method.type_params.join(", "))
            };

            if method.default_body.is_some() {
                self.line(&format!(
                    "default {}{} {}({}) {{",
                    method_type_params,
                    ret_ty,
                    method.name,
                    params.join(", ")
                ))?;
                self.indent();
                self.line("// default implementation")?;
                self.dedent();
                self.line("}")?;
            } else {
                self.line(&format!(
                    "{}{} {}({});",
                    method_type_params,
                    ret_ty,
                    method.name,
                    params.join(", ")
                ))?;
            }
        }

        self.dedent();
        self.line("}")?;
        self.line("")?;
        Ok(())
    }

    /// Generate effect as Java interface
    fn generate_lir_effect(&mut self, effect: &x_lir::Effect) -> JavaResult<()> {
        let type_params = if effect.type_params.is_empty() {
            String::new()
        } else {
            format!("<{}>", effect.type_params.join(", "))
        };
        self.line(&format!("interface {}{} {{", effect.name, type_params))?;
        self.indent();

        for op in &effect.operations {
            let ret_ty = op
                .return_type
                .as_ref()
                .map(|ty| self.lir_type_to_java(ty))
                .unwrap_or_else(|| "void".to_string());
            let params: Vec<String> = op
                .parameters
                .iter()
                .map(|p| format!("{} {}", self.lir_type_to_java(&p.type_), p.name))
                .collect();
            self.line(&format!("{} {}({});", ret_ty, op.name, params.join(", ")))?;
        }

        self.dedent();
        self.line("}")?;
        self.line("")?;
        Ok(())
    }

    /// Generate impl block (trait/effect implementation)
    fn generate_lir_impl(&mut self, impl_: &x_lir::Impl) -> JavaResult<()> {
        let target_ty = self.lir_type_to_java(&impl_.target_type);
        let kind = if impl_.is_effect { "effect" } else { "trait" };
        self.line(&format!(
            "// implements {} {} for {}",
            kind, impl_.trait_name, target_ty
        ))?;

        for method in &impl_.methods {
            let ret = self.lir_type_to_java(&method.return_type);
            let params: Vec<String> = method
                .parameters
                .iter()
                .map(|p| format!("{} {}", self.lir_type_to_java(&p.type_), p.name))
                .collect();
            let method_type_params = if method.type_params.is_empty() {
                String::new()
            } else {
                format!("<{}> ", method.type_params.join(", "))
            };
            self.line(&format!(
                "// {}{} {}({}) {{ /* body */ }}",
                method_type_params,
                ret,
                method.name,
                params.join(", ")
            ))?;
        }

        self.line("")?;
        Ok(())
    }

    /// Generate extern function declaration
    fn generate_lir_extern_function(&mut self, ext: &x_lir::ExternFunction) -> JavaResult<()> {
        let abi = ext.abi.as_deref().unwrap_or("C");
        let return_type = self.lir_type_to_java(&ext.return_type);
        let params: Vec<String> = ext
            .parameters
            .iter()
            .enumerate()
            .map(|(i, ty)| format!("{} arg{}", self.lir_type_to_java(ty), i))
            .collect();
        let type_params = if ext.type_params.is_empty() {
            String::new()
        } else {
            format!("<{}> ", ext.type_params.join(", "))
        };

        self.line(&format!("// extern \"{}\" function", abi))?;
        self.line(&format!(
            "// native {}{} {}({});",
            type_params,
            return_type,
            ext.name,
            params.join(", ")
        ))?;
        self.line("")?;
        Ok(())
    }

    // ========================================================================
    // LIR block / statement generation
    // ========================================================================

    /// Generate a LIR basic block
    fn generate_lir_block(&mut self, block: &x_lir::Block) -> JavaResult<()> {
        for stmt in &block.statements {
            self.emit_lir_statement(stmt)?;
        }
        Ok(())
    }

    /// 发射 LIR 语句
    fn emit_lir_statement(&mut self, stmt: &x_lir::Statement) -> JavaResult<()> {
        use x_lir::Statement::*;
        match stmt {
            Expression(e) => {
                // 如果是赋值表达式且右侧是 void 函数（如 println），只调用不赋值
                if let x_lir::Expression::Assign(target, value) = e {
                    if let x_lir::Expression::Call(callee, args) = value.as_ref() {
                        if let x_lir::Expression::Variable(fn_name) = callee.as_ref() {
                            let name = fn_name.as_str();
                            if matches!(name, "println" | "print" | "eprintln" | "eprintln!") {
                                // 映射到 Java 的 System.out.println/etc
                                let args_str: Vec<String> = args
                                    .iter()
                                    .map(|a| self.emit_lir_expr(a))
                                    .collect::<Result<Vec<_>, _>>()?;
                                let args_part = args_str.join(", ");

                                // println 返回 void，不赋值
                                let call_str = if name == "eprintln" || name == "eprintln!" {
                                    format!("System.err.println({})", args_part)
                                } else {
                                    format!(
                                        "System.out.{}({})",
                                        name.trim_end_matches("ln"),
                                        args_part
                                    )
                                };
                                self.line(&format!("{};", call_str))?;
                                return Ok(());
                            }
                        }
                    }
                    // 对于其他赋值
                    // Check if target is a member access (PointerMember)
                    if let x_lir::Expression::PointerMember(obj, field) = target.as_ref() {
                        let obj_str = self.emit_lir_expr(obj)?;
                        let value_str = self.emit_lir_expr(value)?;
                        // Wrap the value in x_from_value to ensure it's an XValue
                        self.line(&format!(
                            "x_struct_set({}, \"{}\", x_from_value({}));",
                            obj_str, field, value_str
                        ))?;
                        return Ok(());
                    }
                    if let x_lir::Expression::Member(obj, field) = target.as_ref() {
                        let obj_str = self.emit_lir_expr(obj)?;
                        let value_str = self.emit_lir_expr(value)?;
                        // Wrap the value in x_from_value to ensure it's an XValue
                        self.line(&format!(
                            "x_struct_set({}, \"{}\", x_from_value({}));",
                            obj_str, field, value_str
                        ))?;
                        return Ok(());
                    }
                    let target_str = self.emit_lir_expr(target)?;
                    let value_str = self.emit_lir_expr(value)?;
                    // Check if we need a type conversion based on the target variable's declared type.
                    let final_value = if let x_lir::Expression::Variable(var_name) = target.as_ref()
                    {
                        self.wrap_with_cast(var_name, &value_str)
                    } else {
                        value_str
                    };
                    // 直接赋值（Java 会在赋值前初始化）
                    self.line(&format!("{} = {};", target_str, final_value))?;
                    return Ok(());
                }
                // 常规表达式处理
                let s = self.emit_lir_expr(e)?;
                self.line(&format!("{};", s))?;
            }
            Variable(v) => {
                // Void temporaries cannot be declared in Java; use Object.
                let ty = if matches!(v.type_, x_lir::Type::Void) {
                    "Object".to_string()
                } else {
                    self.lir_type_to_java(&v.type_)
                };
                // Track the variable type for later casts.
                self.var_types.insert(v.name.clone(), ty.clone());
                // Java definite-assignment: uninitialized locals must still be
                // provably assigned before use, so give every declaration a
                // type-appropriate default.
                let default = match ty.as_str() {
                    "boolean" => "false".to_string(),
                    "char" => "Character.MIN_VALUE".to_string(),
                    "int" | "short" | "byte" => "0".to_string(),
                    "long" => "0L".to_string(),
                    "float" => "0f".to_string(),
                    "double" => "0.0".to_string(),
                    _ => "null".to_string(),
                };
                if v.is_static {
                    if let Some(init) = &v.initializer {
                        let init_str = self.emit_lir_expr(init)?;
                        self.line(&format!("static {} {} = {};", ty, v.name, init_str))?;
                    } else {
                        self.line(&format!("static {} {} = {};", ty, v.name, default))?;
                    }
                } else if v.is_extern {
                    self.line(&format!("/* extern */ {} {};", ty, v.name))?;
                } else if let Some(init) = &v.initializer {
                    let init_str = self.emit_lir_expr(init)?;
                    self.line(&format!("{} {} = {};", ty, v.name, init_str))?;
                } else {
                    self.line(&format!("{} {} = {};", ty, v.name, default))?;
                }
            }
            If(i) => {
                let cond = self.emit_lir_expr(&i.condition)?;
                self.line(&format!("if ({}) {{", cond))?;
                self.indent();
                self.emit_lir_statement(&i.then_branch)?;
                self.dedent();
                if let Some(else_br) = &i.else_branch {
                    self.line("} else {")?;
                    self.indent();
                    self.emit_lir_statement(else_br)?;
                    self.dedent();
                }
                self.line("}")?;
            }
            While(w) => {
                let cond = self.emit_lir_expr(&w.condition)?;
                self.line(&format!("while ({}) {{", cond))?;
                self.indent();
                self.emit_lir_statement(&w.body)?;
                self.dedent();
                self.line("}")?;
            }
            DoWhile(dw) => {
                self.line("do {")?;
                self.indent();
                self.emit_lir_statement(&dw.body)?;
                self.dedent();
                let cond = self.emit_lir_expr(&dw.condition)?;
                self.line(&format!("}} while ({});", cond))?;
            }
            For(f) => {
                // Build for header parts
                let init_str = if let Some(init) = &f.initializer {
                    self.emit_lir_statement_inline(init)?
                } else {
                    String::new()
                };
                let cond_str = if let Some(cond) = &f.condition {
                    self.emit_lir_expr(cond)?
                } else {
                    String::new()
                };
                let incr_str = if let Some(incr) = &f.increment {
                    self.emit_lir_expr(incr)?
                } else {
                    String::new()
                };
                self.line(&format!(
                    "for ({}; {}; {}) {{",
                    init_str, cond_str, incr_str
                ))?;
                self.indent();
                self.emit_lir_statement(&f.body)?;
                self.dedent();
                self.line("}")?;
            }
            Switch(sw) => {
                self.emit_lir_switch(sw)?;
            }
            Match(m) => {
                self.emit_lir_match(m)?;
            }
            Try(t) => {
                self.line("try {")?;
                self.indent();
                self.generate_lir_block(&t.body)?;
                self.dedent();

                for catch in &t.catch_clauses {
                    let exception_type = catch.exception_type.as_deref().unwrap_or("Exception");
                    let var_name = catch.variable_name.as_deref().unwrap_or("e");
                    self.line(&format!("}} catch ({} {}) {{", exception_type, var_name))?;
                    self.indent();
                    self.generate_lir_block(&catch.body)?;
                    self.dedent();
                }

                if let Some(finally) = &t.finally_block {
                    self.line("} finally {")?;
                    self.indent();
                    self.generate_lir_block(finally)?;
                    self.dedent();
                }
                self.line("}")?;
            }
            Return(r) => {
                if self.in_main_body {
                    // Java main is void: nested returns in main drop the value.
                    self.line("return;")?;
                } else if let Some(e) = r {
                    let val = self.emit_lir_expr(e)?;
                    self.line(&format!("return {};", val))?;
                } else {
                    self.line("return;")?;
                }
            }
            Break => self.line("break;")?,
            Continue => self.line("continue;")?,
            Goto(target) => {
                self.line(&format!("// goto {}", target))?;
            }
            Label(name) => {
                self.line(&format!("// label: {}:", name))?;
            }
            Empty => {
                // emit nothing
            }
            Compound(block) => {
                self.line("{")?;
                self.indent();
                self.generate_lir_block(block)?;
                self.dedent();
                self.line("}")?;
            }
            Declaration(decl) => {
                self.generate_lir_declaration(decl)?;
            }
        }
        Ok(())
    }

    /// Emit a statement as an inline string (for `for` initializer)
    fn emit_lir_statement_inline(&mut self, stmt: &x_lir::Statement) -> JavaResult<String> {
        match stmt {
            x_lir::Statement::Variable(v) => {
                // Use Object for all variables to avoid type mismatch issues.
                // The actual type will be handled by the runtime.
                let ty = "Object".to_string();
                if let Some(init) = &v.initializer {
                    let init_str = self.emit_lir_expr(init)?;
                    Ok(format!("{} {} = {}", ty, v.name, init_str))
                } else {
                    Ok(format!("{} {}", ty, v.name))
                }
            }
            x_lir::Statement::Expression(e) => self.emit_lir_expr(e),
            _ => {
                // For other statement types in for-init, just emit normally and return empty
                self.emit_lir_statement(stmt)?;
                Ok(String::new())
            }
        }
    }

    /// Emit a switch statement
    fn emit_lir_switch(&mut self, switch: &x_lir::SwitchStatement) -> JavaResult<()> {
        let expr = self.emit_lir_expr(&switch.expression)?;
        // Java doesn't support switch on long, so cast to int if needed.
        let switch_expr = if self.is_long_expr(&switch.expression) {
            format!("((int) ({}))", expr)
        } else {
            expr
        };
        self.line(&format!("switch ({}) {{", switch_expr))?;
        self.indent();

        for case in &switch.cases {
            let value = self.emit_lir_expr(&case.value)?;
            self.line(&format!("case {}:", value))?;
            self.indent();
            self.emit_lir_statement(&case.body)?;
            // Only emit break if the case body doesn't end with return
            if !self.ends_with_return(&case.body) {
                self.line("break;")?;
            }
            self.dedent();
        }

        if let Some(default_body) = &switch.default {
            self.line("default:")?;
            self.indent();
            self.emit_lir_statement(default_body)?;
            if !self.ends_with_return(default_body) {
                self.line("break;")?;
            }
            self.dedent();
        }

        self.dedent();
        self.line("}")?;
        Ok(())
    }

    /// Check if a statement ends with a return statement
    fn ends_with_return(&self, stmt: &x_lir::Statement) -> bool {
        match stmt {
            x_lir::Statement::Return(_) => true,
            x_lir::Statement::Compound(block) => block
                .statements
                .last()
                .is_some_and(|s| self.ends_with_return(s)),
            x_lir::Statement::If(if_stmt) => {
                // Both branches must end with return for the if to be considered ending with return
                let then_returns = self.ends_with_return(&if_stmt.then_branch);
                let else_returns = if_stmt
                    .else_branch
                    .as_ref()
                    .is_some_and(|b| self.ends_with_return(b));
                then_returns && else_returns
            }
            x_lir::Statement::Switch(switch_stmt) => {
                // All cases (including default) must end with return
                let all_cases_return = switch_stmt
                    .cases
                    .iter()
                    .all(|c| self.ends_with_return(&c.body));
                let default_returns = switch_stmt
                    .default
                    .as_ref()
                    .is_none_or(|d| self.ends_with_return(d));
                all_cases_return && default_returns
            }
            _ => false,
        }
    }

    /// Check if an expression is of type long (needs casting for switch).
    fn is_long_expr(&self, expr: &x_lir::Expression) -> bool {
        if let x_lir::Expression::Variable(name) = expr {
            if let Some(ty) = self.var_types.get(name) {
                return ty == "long";
            }
        }
        false
    }

    /// Emit a match statement (Java 21+ pattern matching switch)
    fn emit_lir_match(&mut self, match_stmt: &x_lir::MatchStatement) -> JavaResult<()> {
        let expr = self.emit_lir_expr(&match_stmt.scrutinee)?;
        self.line(&format!("switch ({}) {{", expr))?;
        self.indent();

        for case in &match_stmt.cases {
            let pattern = self.emit_lir_pattern(&case.pattern)?;
            let guard = if let Some(g) = &case.guard {
                format!(" when {}", self.emit_lir_expr(g)?)
            } else {
                String::new()
            };

            // Use arrow syntax for pattern matching switch
            self.line(&format!("case {}{} -> {{", pattern, guard))?;
            self.indent();
            self.generate_lir_block(&case.body)?;
            self.dedent();
            self.line("}")?;
        }

        self.dedent();
        self.line("}")?;
        Ok(())
    }

    // ========================================================================
    // LIR pattern generation
    // ========================================================================

    /// Generate a LIR pattern for Java pattern matching
    fn emit_lir_pattern(&self, pattern: &x_lir::Pattern) -> JavaResult<String> {
        match pattern {
            x_lir::Pattern::Wildcard => Ok("default".to_string()),
            x_lir::Pattern::Variable(name) => Ok(name.clone()),
            x_lir::Pattern::Literal(lit) => self.emit_lir_literal(lit),
            x_lir::Pattern::Constructor(name, patterns) => {
                if patterns.is_empty() {
                    Ok(name.clone())
                } else {
                    let pat_strs: Vec<String> = patterns
                        .iter()
                        .map(|p| self.emit_lir_pattern(p))
                        .collect::<Result<_, _>>()?;
                    Ok(format!("{} {}", name, pat_strs.join(", ")))
                }
            }
            x_lir::Pattern::Tuple(patterns) => {
                let pat_strs: Vec<String> = patterns
                    .iter()
                    .map(|p| self.emit_lir_pattern(p))
                    .collect::<Result<_, _>>()?;
                Ok(format!("/* tuple */ ({})", pat_strs.join(", ")))
            }
            x_lir::Pattern::Record(name, fields) => {
                let field_strs: Vec<String> = fields
                    .iter()
                    .map(|(n, p)| -> JavaResult<String> {
                        let p_str = self.emit_lir_pattern(p)?;
                        Ok(format!("{} {}", p_str, n))
                    })
                    .collect::<Result<_, _>>()?;
                Ok(format!("{}({})", name, field_strs.join(", ")))
            }
            x_lir::Pattern::Or(left, right) => {
                let left_str = self.emit_lir_pattern(left)?;
                let right_str = self.emit_lir_pattern(right)?;
                Ok(format!("{}, {}", left_str, right_str))
            }
        }
    }

    // ========================================================================
    // LIR expression generation
    // ========================================================================

    /// 发射 LIR 表达式
    fn emit_lir_expr(&self, expr: &x_lir::Expression) -> JavaResult<String> {
        use x_lir::Expression::*;
        match expr {
            Literal(l) => self.emit_lir_literal(l),
            Variable(n) => Ok(n.clone()),
            Binary(op, l, r) => {
                let left = self.emit_lir_expr(l)?;
                let right = self.emit_lir_expr(r)?;
                // String comparisons: `==`/`<` are reference/numeric in Java;
                // use equals/compareTo for string content semantics.
                if self.is_string_operand(l) && self.is_string_operand(r) {
                    use x_lir::BinaryOp::*;
                    let cmp = match op {
                        Equal => format!("java.util.Objects.equals({}, {})", left, right),
                        NotEqual => format!("!java.util.Objects.equals({}, {})", left, right),
                        LessThan => format!("({}).compareTo({}) < 0", left, right),
                        LessThanEqual => format!("({}).compareTo({}) <= 0", left, right),
                        GreaterThan => format!("({}).compareTo({}) > 0", left, right),
                        GreaterThanEqual => format!("({}).compareTo({}) >= 0", left, right),
                        _ => {
                            let op_str = self.map_lir_binop(op);
                            format!("({} {} {})", left, op_str, right)
                        }
                    };
                    return Ok(cmp);
                }
                let op_str = self.map_lir_binop(op);
                Ok(format!("({} {} {})", left, op_str, right))
            }
            Unary(op, e) => {
                let inner = self.emit_lir_expr(e)?;
                let op_str = self.map_lir_unaryop(op);
                match op {
                    x_lir::UnaryOp::PostIncrement | x_lir::UnaryOp::PostDecrement => {
                        Ok(format!("({}{})", inner, op_str))
                    }
                    x_lir::UnaryOp::Reference | x_lir::UnaryOp::MutableReference => {
                        // No-op in Java (no address-of operator)
                        Ok(inner)
                    }
                    _ => Ok(format!("({}{})", op_str, inner)),
                }
            }
            Ternary(cond, then_expr, else_expr) => {
                let cond_str = self.emit_lir_expr(cond)?;
                let then_str = self.emit_lir_expr(then_expr)?;
                let else_str = self.emit_lir_expr(else_expr)?;
                Ok(format!("({} ? {} : {})", cond_str, then_str, else_str))
            }
            Call(callee, args) => {
                let callee_str = self.emit_lir_expr(callee)?;
                let args_str: Vec<String> = args
                    .iter()
                    .map(|a| self.emit_lir_expr(a))
                    .collect::<Result<Vec<_>, _>>()?;

                // 映射内置函数到 Java 标准库
                match callee_str.as_str() {
                    "println" => {
                        let args_part = args_str.join(", ");
                        Ok(format!("System.out.println({})", args_part))
                    }
                    "print" => {
                        let args_part = args_str.join(", ");
                        Ok(format!("System.out.print({})", args_part))
                    }
                    "eprintln" | "eprintln!" => {
                        let args_part = args_str.join(", ");
                        Ok(format!("System.err.println({})", args_part))
                    }
                    "format" => {
                        if args_str.is_empty() {
                            Ok("\"\"".to_string())
                        } else {
                            Ok(format!("String.format({})", args_str.join(", ")))
                        }
                    }
                    _ => Ok(format!("{}({})", callee_str, args_str.join(", "))),
                }
            }
            // 赋值表达式（如 t0 = println(...)）
            Assign(target, value) => {
                let value_str = self.emit_lir_expr(value)?;
                // Check if target is a member access (x_struct_get)
                if let x_lir::Expression::Member(obj, field) = target.as_ref() {
                    let obj_str = self.emit_lir_expr(obj)?;
                    return Ok(format!(
                        "x_struct_set({}, \"{}\", {})",
                        obj_str, field, value_str
                    ));
                }
                if let x_lir::Expression::PointerMember(obj, field) = target.as_ref() {
                    let obj_str = self.emit_lir_expr(obj)?;
                    return Ok(format!(
                        "x_struct_set({}, \"{}\", {})",
                        obj_str, field, value_str
                    ));
                }
                // Check if target is a member access that was already emitted as x_struct_get
                let target_str = self.emit_lir_expr(target)?;
                if target_str.starts_with("x_struct_get(") {
                    // Extract the object and field from x_struct_get(obj, "field")
                    // This is a fallback for when the pattern matching doesn't work
                    if let Some(start) = target_str.find('(') {
                        if let Some(comma) = target_str.find(',') {
                            let obj = &target_str[start + 1..comma];
                            let field = &target_str[comma + 2..target_str.len() - 2];
                            return Ok(format!(
                                "x_struct_set({}, \"{}\", {})",
                                obj, field, value_str
                            ));
                        }
                    }
                }
                Ok(format!("{} = {}", target_str, value_str))
            }
            AssignOp(op, target, value) => {
                let target_str = self.emit_lir_expr(target)?;
                let value_str = self.emit_lir_expr(value)?;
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
                    x_lir::BinaryOp::RightShift => ">>=",
                    x_lir::BinaryOp::RightShiftArithmetic => ">>>=",
                    _ => "=",
                };
                Ok(format!("{} {} {}", target_str, op_str, value_str))
            }
            Member(obj, member) => {
                let obj_str = self.emit_lir_expr(obj)?;
                // For XValue objects, use a Map for struct fields.
                // Use x_struct_get_xvalue for most cases (safer).
                Ok(format!("x_struct_get_xvalue({}, \"{}\")", obj_str, member))
            }
            PointerMember(obj, member) => {
                // Java has no pointer members; treat same as regular member access
                let obj_str = self.emit_lir_expr(obj)?;
                Ok(format!("x_struct_get_xvalue({}, \"{}\")", obj_str, member))
            }
            Index(arr, idx) => {
                let arr_str = self.emit_lir_expr(arr)?;
                let idx_str = self.emit_lir_expr(idx)?;
                // Raw C-string byte access (`buffer[i]` on a char*): Java
                // strings index via the __x_buf_char helper, which falls back to
                // the getline stash when the variable is null (immutable buffer).
                if let x_lir::Expression::Variable(n) = arr.as_ref() {
                    if self
                        .var_types
                        .get(n)
                        .map(|t| t == "String")
                        .unwrap_or(false)
                    {
                        return Ok(format!("__x_buf_char({}, (long) ({}))", arr_str, idx_str));
                    }
                }
                Ok(format!("{}[{}]", arr_str, idx_str))
            }
            AddressOf(inner) => {
                // No-op in Java (no address-of)
                self.emit_lir_expr(inner)
            }
            Dereference(inner) => {
                // No-op in Java (no pointer dereference)
                self.emit_lir_expr(inner)
            }
            Cast(ty, inner) => {
                let inner_str = self.emit_lir_expr(inner)?;
                let ty_str = self.lir_type_to_java(ty);
                Ok(format!("(({}) {})", ty_str, inner_str))
            }
            SizeOf(ty) => {
                // Java doesn't have sizeof; use a constant based on known type sizes
                let size = ty.size_of();
                Ok(format!(
                    "{} /* sizeof({}) */",
                    size,
                    self.lir_type_to_java(ty)
                ))
            }
            SizeOfExpr(_expr) => Ok("0 /* sizeof(expr) */".to_string()),
            AlignOf(ty) => {
                let align = ty.align_of();
                Ok(format!(
                    "{} /* alignof({}) */",
                    align,
                    self.lir_type_to_java(ty)
                ))
            }
            Comma(exprs) => {
                // Java doesn't have the comma operator; evaluate all but return last
                if exprs.is_empty() {
                    Ok("null".to_string())
                } else {
                    // Just return the last expression value
                    // (side effects of earlier expressions would need statement-level handling)
                    let last = exprs.last().unwrap();
                    self.emit_lir_expr(last)
                }
            }
            Parenthesized(inner) => {
                let inner_str = self.emit_lir_expr(inner)?;
                Ok(format!("({})", inner_str))
            }
            InitializerList(inits) => {
                let init_strs: Vec<String> = inits
                    .iter()
                    .map(|init| self.emit_lir_initializer(init))
                    .collect::<Result<Vec<_>, _>>()?;
                Ok(format!("new Object[]{{ {} }}", init_strs.join(", ")))
            }
            CompoundLiteral(ty, inits) => {
                let ty_str = self.lir_type_to_java(ty);
                let init_strs: Vec<String> = inits
                    .iter()
                    .map(|init| self.emit_lir_initializer(init))
                    .collect::<Result<Vec<_>, _>>()?;
                Ok(format!("new {}({})", ty_str, init_strs.join(", ")))
            }
        }
    }

    // ========================================================================
    // LIR literal / initializer generation
    // ========================================================================

    /// 发射 LIR 字面量
    fn emit_lir_literal(&self, lit: &x_lir::Literal) -> JavaResult<String> {
        use x_lir::Literal::*;
        match lit {
            Integer(n) | Long(n) | LongLong(n) => Ok(n.to_string()),
            UnsignedInteger(n) | UnsignedLong(n) | UnsignedLongLong(n) => Ok(format!("{}L", n)),
            Float(f) | Double(f) => Ok(f.to_string()),
            String(s) => Ok(format!("\"{}\"", s)),
            Char(c) => {
                // Escape control characters so the emitted char literal stays
                // on one line (e.g. '\n' must become '\\n').
                let esc = match c {
                    '\n' => "\\n".to_string(),
                    '\t' => "\\t".to_string(),
                    '\r' => "\\r".to_string(),
                    '\0' => "\\0".to_string(),
                    '\'' => "\\'".to_string(),
                    '\\' => "\\\\".to_string(),
                    c if c.is_control() => format!("\\u{:04x}", *c as u32),
                    c => c.to_string(),
                };
                Ok(format!("'{}'", esc))
            }
            Bool(b) => Ok(b.to_string()),
            NullPointer => Ok("null".to_string()),
        }
    }

    /// Emit a LIR initializer
    fn emit_lir_initializer(&self, init: &x_lir::Initializer) -> JavaResult<String> {
        match init {
            x_lir::Initializer::Expression(expr) => self.emit_lir_expr(expr),
            x_lir::Initializer::List(list) => {
                let items: Vec<String> = list
                    .iter()
                    .map(|i| self.emit_lir_initializer(i))
                    .collect::<Result<Vec<_>, _>>()?;
                Ok(format!("{{ {} }}", items.join(", ")))
            }
            x_lir::Initializer::Named(name, init) => {
                let init_code = self.emit_lir_initializer(init)?;
                Ok(format!("/* .{} = */ {}", name, init_code))
            }
            x_lir::Initializer::Indexed(idx, init) => {
                let idx_code = self.emit_lir_expr(idx)?;
                let init_code = self.emit_lir_initializer(init)?;
                Ok(format!("/* [{}] = */ {}", idx_code, init_code))
            }
        }
    }

    // ========================================================================
    // LIR operator mapping
    // ========================================================================

    /// 映射 LIR 二元运算符
    fn map_lir_binop(&self, op: &x_lir::BinaryOp) -> String {
        use x_lir::BinaryOp::*;
        match op {
            Add => "+",
            Subtract => "-",
            Multiply => "*",
            Divide => "/",
            Modulo => "%",
            LeftShift => "<<",
            RightShift => ">>",
            RightShiftArithmetic => ">>>",
            LessThan => "<",
            LessThanEqual => "<=",
            GreaterThan => ">",
            GreaterThanEqual => ">=",
            Equal => "==",
            NotEqual => "!=",
            BitAnd => "&",
            BitOr => "|",
            BitXor => "^",
            LogicalAnd => "&&",
            LogicalOr => "||",
        }
        .to_string()
    }

    /// 映射 LIR 一元运算符
    fn map_lir_unaryop(&self, op: &x_lir::UnaryOp) -> String {
        use x_lir::UnaryOp::*;
        match op {
            Plus => "+".to_string(),
            Minus => "-".to_string(),
            Not => "!".to_string(),
            BitNot => "~".to_string(),
            PreIncrement => "++".to_string(),
            PreDecrement => "--".to_string(),
            PostIncrement => "++".to_string(),
            PostDecrement => "--".to_string(),
            Reference => "".to_string(),        // No-op in Java
            MutableReference => "".to_string(), // No-op in Java
        }
    }

    // ========================================================================
    // Top-level LIR generation
    // ========================================================================

    /// 从 LIR 生成 Java 代码
    pub fn generate_from_lir(&mut self, lir: &LirProgram) -> JavaResult<CodegenOutput> {
        self.buffer.clear();

        self.emit_header()?;

        // Emit top-level imports (before the class)
        for decl in &lir.declarations {
            if let x_lir::Declaration::Import(import) = decl {
                self.generate_lir_import(import)?;
            }
        }

        // 开始类定义
        self.line(&format!("public class {} {{", self.config.class_name))?;
        self.indent();

        // Opaque boxed runtime value type (from xrt.c) — nested static class.
        self.line("static class XValue { int tag; Object payload0; }")?;
        self.line("static class T { int tag; Object payload0; }")?;
        self.line("")?;

        // Emit the X runtime (mirrors xrt.c) as static methods of the Main class.
        self.emit_runtime_prelude()?;

        // Collect the main function reference for later; process all other declarations
        let mut main_function: Option<&x_lir::Function> = None;
        for decl in &lir.declarations {
            match decl {
                x_lir::Declaration::Import(_) => {
                    // Already emitted above, skip
                }
                x_lir::Declaration::Function(f) if f.name == "main" => {
                    main_function = Some(f);
                }
                _ => {
                    self.generate_lir_declaration(decl)?;
                }
            }
        }

        // main 方法 - 如果有 X 的 main 函数，将代码内联到 Java main 方法中
        self.line("public static void main(String[] args) {")?;
        self.indent();

        self.in_main_body = true;
        if let Some(main_fn) = main_function {
            // 内联 main 函数的代码
            let mut has_output = false;
            for stmt in &main_fn.body.statements {
                // 处理 return 语句 - 使用 System.exit() 传递退出码
                if let x_lir::Statement::Return(Some(ret_val)) = stmt {
                    if has_output {
                        self.line("System.exit(0);")?;
                    } else {
                        let exit_code = self.emit_lir_expr(ret_val)?;
                        self.line(&format!("System.exit({});", exit_code))?;
                    }
                    continue;
                } else if let x_lir::Statement::Return(None) = stmt {
                    self.line("System.exit(0);")?;
                    continue;
                }
                // 跳过 Label 和 Goto
                if matches!(stmt, x_lir::Statement::Label(_) | x_lir::Statement::Goto(_)) {
                    continue;
                }

                // 跟踪是否有输出语句
                if matches!(stmt, x_lir::Statement::Expression(_)) {
                    has_output = true;
                }

                self.emit_lir_statement(stmt)?;
            }
        } else {
            // 没有 main 函数，输出默认消息
            self.line("System.out.println(\"Hello from Java backend!\");")?;
        }

        self.dedent();
        self.line("}")?;

        self.dedent();
        self.line("}")?;

        let output_file = OutputFile {
            path: PathBuf::from(format!("{}.java", self.config.class_name)),
            content: self.output().as_bytes().to_vec(),
            file_type: FileType::Java,
        };

        Ok(CodegenOutput {
            files: vec![output_file],
            dependencies: vec![],
        })
    }
}

// 保持向后兼容的别名
pub type JavaCodeGenerator = JavaBackend;
pub type JavaCodeGenError = x_codegen::CodeGenError;

impl CodeGenerator for JavaBackend {
    type Config = JavaConfig;
    type Error = x_codegen::CodeGenError;

    fn new(config: Self::Config) -> Self {
        Self::new(config)
    }

    fn generate_from_lir(&mut self, lir: &LirProgram) -> Result<CodegenOutput, Self::Error> {
        Self::generate_from_lir(self, lir)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_config_default() {
        let config = JavaConfig::default();
        assert!(!config.optimize);
        assert!(config.debug_info);
        assert!(config.output_dir.is_none());
        assert_eq!(config.class_name, "Main");
    }
}
