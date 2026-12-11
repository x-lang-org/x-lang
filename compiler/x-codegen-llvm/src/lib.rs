//! LLVM 后端 - 直接生成 LLVM 22 IR
//!
//! 通过 LLVM 进行深度优化，生成高质量的原生代码
//! 不依赖 inkwell 库，直接生成 LLVM IR 文本
//!
//! ## LLVM 22 特性支持 (2026年2月发布)
//! - opaque pointers（不透明指针）
//! - 新的 LLVM IR 语法
//! - 改进的优化 pass
//! - 新增 target-cpu 和 target-features 属性
//! - MemorySSA 改进
//! - 新的调试信息格式
//! - Improved vectorization
//! - Better WebAssembly support

#![allow(
    clippy::collapsible_match,
    clippy::only_used_in_recursion,
    clippy::unused_enumerate_index
)]

pub mod xir;

use std::collections::HashMap;
use std::fmt::Write;
use std::path::PathBuf;
use x_codegen::{CodeGenerator, CodegenOutput, FileType, OutputFile};
use x_lir::{
    BinaryOp, Block, Declaration, Expression, Function, GlobalVar, Initializer, Literal,
    MatchStatement, Pattern, Program, Statement, SwitchStatement, TryStatement, Type, UnaryOp,
};

/// LLVM 后端配置
#[derive(Debug, Clone)]
pub struct LlvmBackendConfig {
    /// 输出目录
    pub output_dir: Option<PathBuf>,
    /// 是否启用优化
    pub optimize: bool,
    /// 是否生成调试信息
    pub debug_info: bool,
    /// 目标三元组（如 "x86_64-pc-linux-gnu"）
    pub target_triple: Option<String>,
    /// 模块名称
    pub module_name: String,
}

impl Default for LlvmBackendConfig {
    fn default() -> Self {
        Self {
            output_dir: None,
            optimize: false,
            debug_info: false,
            target_triple: None,
            module_name: "main".to_string(),
        }
    }
}

/// LLVM 后端错误类型
#[derive(Debug, thiserror::Error)]
pub enum LlvmError {
    #[error("LLVM 代码生成错误: {0}")]
    CodegenError(String),
    #[error("类型错误: {0}")]
    TypeError(String),
    #[error("未实现的特性: {0}")]
    Unimplemented(String),
    #[error("IO 错误: {0}")]
    IoError(#[from] std::io::Error),
    #[error("格式化错误: {0}")]
    FmtError(#[from] std::fmt::Error),
}

/// LLVM 后端
pub struct LlvmBackend {
    config: LlvmBackendConfig,
    /// LLVM IR 输出缓冲区
    output: String,
    /// 字符串字面量计数器
    string_counter: usize,
    /// 全局字符串常量映射（内容 -> 名称）
    string_constants: HashMap<String, String>,
    /// 临时寄存器计数器
    temp_counter: usize,
    /// 标签计数器
    label_counter: usize,
    /// 当前函数的局部变量到寄存器的映射
    local_vars: HashMap<String, String>,
    /// 当前函数的局部变量类型映射
    local_var_types: HashMap<String, Type>,
    /// 外部函数声明（用于去重）
    extern_decls: HashMap<String, String>,
    /// 已定义的结构体类型
    struct_defs: Vec<(String, Vec<(String, Type)>)>,
    /// 当前函数的返回类型（用于 ret 指令类型推断）
    current_func_return_type: Type,
    /// 用户定义函数的返回类型表（用于 call 指令类型推断）
    fn_return_types: HashMap<String, Type>,
    /// 当前循环的 (continue_label, end_label) 栈，用于 break/continue
    loop_stack: Vec<(String, String)>,
}

impl LlvmBackend {
    /// 创建新的 LLVM 后端实例
    pub fn new(config: LlvmBackendConfig) -> Self {
        Self {
            config,
            output: String::new(),
            string_counter: 0,
            string_constants: HashMap::new(),
            temp_counter: 0,
            label_counter: 0,
            local_vars: HashMap::new(),
            local_var_types: HashMap::new(),
            extern_decls: HashMap::new(),
            fn_return_types: HashMap::new(),
            loop_stack: Vec::new(),
            struct_defs: Vec::new(),
            current_func_return_type: Type::Void,
        }
    }

    /// 生成新的临时寄存器名称
    fn new_temp(&mut self) -> String {
        let temp = format!("%t{}", self.temp_counter);
        self.temp_counter += 1;
        temp
    }

    /// 生成新的标签名称
    fn new_label(&mut self, prefix: &str) -> String {
        let label = format!("{}.{}", prefix, self.label_counter);
        self.label_counter += 1;
        label
    }

    /// 获取或创建字符串常量的全局名称
    fn get_or_create_string_constant(&mut self, s: &str) -> String {
        if let Some(name) = self.string_constants.get(s) {
            return name.clone();
        }

        let name = format!("@.str.{}", self.string_counter);
        self.string_counter += 1;
        self.string_constants.insert(s.to_string(), name.clone());
        name
    }

    /// 将 LIR 类型转换为 LLVM IR 类型字符串
    fn llvm_type(&self, ty: &Type) -> Result<String, LlvmError> {
        match ty {
            Type::Void => Ok("void".to_string()),
            Type::Bool => Ok("i1".to_string()),
            Type::Char | Type::Schar => Ok("i8".to_string()),
            Type::Uchar => Ok("i8".to_string()),
            Type::Short => Ok("i16".to_string()),
            Type::Ushort => Ok("i16".to_string()),
            Type::Int => Ok("i64".to_string()),
            Type::Uint => Ok("i64".to_string()),
            Type::CInt => Ok("i32".to_string()),
            Type::Long => Ok("i64".to_string()),
            Type::Ulong => Ok("i64".to_string()),
            Type::LongLong => Ok("i64".to_string()),
            Type::UlongLong => Ok("i64".to_string()),
            Type::Float => Ok("float".to_string()),
            Type::Double => Ok("double".to_string()),
            Type::LongDouble => Ok("x86_fp80".to_string()), // x86 扩展精度浮点
            Type::Size | Type::Uintptr => Ok("i64".to_string()),
            Type::Ptrdiff | Type::Intptr => Ok("i64".to_string()),
            Type::Pointer(_) => Ok("ptr".to_string()), // opaque pointer (LLVM 15+)
            Type::Array(inner, size) => {
                let inner_ty = self.llvm_type(inner)?;
                let size = size.unwrap_or(0);
                Ok(format!("[{} x {}]", size, inner_ty))
            }
            Type::Tuple(items) => {
                let item_tys: Result<Vec<String>, _> =
                    items.iter().map(|item| self.llvm_type(item)).collect();
                Ok(format!("{{ {} }}", item_tys?.join(", ")))
            }
            Type::FunctionPointer(ret, params) => {
                let ret_ty = self.llvm_type(ret)?;
                let param_tys: Result<Vec<String>, _> =
                    params.iter().map(|p| self.llvm_type(p)).collect();
                let param_tys = param_tys?;
                Ok(format!("{} ({})", ret_ty, param_tys.join(", ")))
            }
            Type::Named(name) => {
                // 结构体类型，使用不透明指针或命名类型
                Ok(format!("%struct.{}*", name))
            }
            Type::Qualified(_, inner) => self.llvm_type(inner),
        }
    }

    /// 获取类型的位宽（用于整数类型）
    fn type_bits(&self, ty: &Type) -> Result<u32, LlvmError> {
        match ty {
            Type::Bool => Ok(1),
            Type::Char | Type::Schar | Type::Uchar => Ok(8),
            Type::Short | Type::Ushort => Ok(16),
            Type::Int | Type::Uint => Ok(64),
            Type::CInt => Ok(32),
            Type::Long
            | Type::Ulong
            | Type::LongLong
            | Type::UlongLong
            | Type::Size
            | Type::Uintptr
            | Type::Ptrdiff
            | Type::Intptr => Ok(64),
            _ => Err(LlvmError::TypeError(format!("不是整数类型: {:?}", ty))),
        }
    }

    /// 写入一行到输出
    fn emit(&mut self, line: &str) {
        writeln!(self.output, "{}", line).unwrap();
    }

    /// 写入一行带缩进
    fn emit_indent(&mut self, indent: usize, line: &str) {
        writeln!(self.output, "{}{}", "  ".repeat(indent), line).unwrap();
    }

    /// 生成模块头部
    fn emit_module_header(&mut self) {
        self.emit(&format!("; ModuleID = '{}'", self.config.module_name));
        if let Some(ref triple) = self.config.target_triple {
            self.emit(&format!("target triple = \"{}\"", triple));
        } else {
            // 默认目标三元组
            #[cfg(target_os = "linux")]
            self.emit("target triple = \"x86_64-pc-linux-gnu\"");
            #[cfg(target_os = "windows")]
            self.emit("target triple = \"x86_64-pc-windows-msvc\"");
            #[cfg(target_os = "macos")]
            self.emit("target triple = \"x86_64-apple-macosx10.15.0\"");
        }
        self.emit("");
    }

    /// 生成字符串常量声明
    fn emit_string_constants(&mut self) {
        if self.string_constants.is_empty() {
            return;
        }

        self.emit("; String constants");
        // 克隆数据以避免借用冲突（escape_llvm_string 需要 &self）
        let constants: Vec<(String, String)> = self
            .string_constants
            .iter()
            .map(|(k, v)| (k.clone(), v.clone()))
            .collect();

        for (content, name) in &constants {
            // 转义字符串中的特殊字符
            let escaped = self.escape_llvm_string(content);
            let len = content.len() + 1; // 包含 null 终止符
            self.emit(&format!(
                "{} = private unnamed_addr constant [{} x i8] c\"{}\\00\"",
                name, len, escaped
            ));
        }
        self.emit("");
    }

    /// 生成结构体类型定义
    fn emit_struct_defs(&mut self) {
        // Forward-declare opaque structs that may be referenced by extern
        // functions but whose fields are not known to the compiler (e.g. the
        // boxed runtime value type `XValue` from xrt.c).
        let opaque = ["XValue", "T"];
        for name in opaque {
            if !self.struct_defs.iter().any(|(n, _)| n == name) {
                self.emit(&format!("%struct.{} = type opaque", name));
            }
        }

        if self.struct_defs.is_empty() {
            return;
        }

        self.emit("; Struct definitions");
        // 克隆以避免借用问题
        let struct_defs: Vec<(String, Vec<(String, Type)>)> = self
            .struct_defs
            .iter()
            .map(|(n, f)| (n.clone(), f.clone()))
            .collect();

        for (name, fields) in &struct_defs {
            let field_types: Result<Vec<String>, _> =
                fields.iter().map(|(_, ty)| self.llvm_type(ty)).collect();

            if let Ok(field_types) = field_types {
                self.emit(&format!(
                    "%struct.{} = type {{ {} }}",
                    name,
                    field_types.join(", ")
                ));
            }
        }
        self.emit("");
    }

    /// 添加结构体定义
    fn add_struct_def(&mut self, name: String, fields: Vec<(String, Type)>) {
        // 避免重复定义
        if !self.struct_defs.iter().any(|(n, _)| n == &name) {
            self.struct_defs.push((name, fields));
        }
    }

    /// 查找结构体字段索引和类型。返回 `(struct_name, field_index, field_type)`。
    fn resolve_struct_field(
        &self,
        struct_name: &str,
        field_name: &str,
    ) -> Option<(String, u32, Type)> {
        for (name, fields) in &self.struct_defs {
            if name == struct_name {
                for (i, (fname, fty)) in fields.iter().enumerate() {
                    if fname == field_name {
                        return Some((name.clone(), i as u32, fty.clone()));
                    }
                }
            }
        }
        None
    }

    /// 转义 LLVM 字符串中的特殊字符
    fn escape_llvm_string(&self, s: &str) -> String {
        let mut escaped = String::new();
        for c in s.chars() {
            match c {
                '\\' => escaped.push_str("\\\\"),
                '"' => escaped.push_str("\\22"),
                '\n' => escaped.push_str("\\0A"),
                '\r' => escaped.push_str("\\0D"),
                '\t' => escaped.push_str("\\09"),
                '\0' => escaped.push_str("\\00"),
                c if c.is_ascii() && !c.is_control() => escaped.push(c),
                c => {
                    // 非 ASCII 字符，转义为十六进制
                    let mut buf = [0u8; 4];
                    let bytes = c.encode_utf8(&mut buf);
                    for b in bytes.bytes() {
                        escaped.push_str(&format!("\\{:02X}", b));
                    }
                }
            }
        }
        escaped
    }

    /// 生成外部函数声明
    fn emit_extern_function(&mut self, name: &str, ret_type: &Type, param_types: &[Type]) {
        // 去重
        if self.extern_decls.contains_key(name) {
            return;
        }

        let ret_ty = self
            .llvm_type(ret_type)
            .unwrap_or_else(|_| "i32".to_string());
        let params: Vec<String> = param_types
            .iter()
            .map(|t| self.llvm_type(t).unwrap_or_else(|_| "ptr".to_string()))
            .collect();

        let decl = if params.is_empty() {
            format!("declare {} @{}()", ret_ty, name)
        } else {
            format!("declare {} @{}({})", ret_ty, name, params.join(", "))
        };

        self.extern_decls.insert(name.to_string(), decl.clone());
        self.emit(&decl);
    }

    /// 生成标准库外部函数声明
    fn emit_stdlib_decls(&mut self) {
        self.emit("; Standard library declarations");

        // printf - 使用已有的声明（如果 emit_extern_function 已经声明过，就不再重复）
        if !self.extern_decls.contains_key("printf") {
            self.emit("declare i32 @printf(ptr, ...)");
        }

        // puts
        if !self.extern_decls.contains_key("puts") {
            self.emit("declare i32 @puts(ptr)");
        }

        // malloc / free
        if !self.extern_decls.contains_key("malloc") {
            self.emit("declare ptr @malloc(i64)");
        }
        if !self.extern_decls.contains_key("free") {
            self.emit("declare void @free(ptr)");
        }

        // memcpy / memset
        if !self.extern_decls.contains_key("memcpy") {
            self.emit("declare ptr @memcpy(ptr, ptr, i64)");
        }
        if !self.extern_decls.contains_key("memset") {
            self.emit("declare ptr @memset(ptr, i32, i64)");
        }

        // 字符串操作
        if !self.extern_decls.contains_key("strlen") {
            self.emit("declare i64 @strlen(ptr)");
        }
        if !self.extern_decls.contains_key("strcpy") {
            self.emit("declare ptr @strcpy(ptr, ptr)");
        }

        self.emit("");
    }

    /// 生成 LIR 函数
    fn emit_function(&mut self, func: &Function) -> Result<(), LlvmError> {
        // 重置计数器
        self.temp_counter = 0;
        self.local_vars.clear();
        self.local_var_types.clear();
        self.current_func_return_type = func.return_type.clone();

        let ret_ty = self.llvm_type(&func.return_type)?;

        // 参数列表
        let params: Vec<String> = func
            .parameters
            .iter()
            .enumerate()
            .map(|(_i, p)| {
                let ty = self
                    .llvm_type(&p.type_)
                    .unwrap_or_else(|_| "ptr".to_string());
                format!("{} %{}.param", ty, p.name)
            })
            .collect();

        // 函数签名
        let linkage = if func.is_static { "internal " } else { "" };
        let func_decl = if params.is_empty() {
            format!("define {}{} @{}() {{", linkage, ret_ty, func.name)
        } else {
            format!(
                "define {}{} @{}({}) {{",
                linkage,
                ret_ty,
                func.name,
                params.join(", ")
            )
        };

        self.emit(&func_decl);

        // 为参数分配栈空间并存储
        self.emit_indent(1, "entry:");
        for param in &func.parameters {
            let param_ty = self.llvm_type(&param.type_)?;
            let ptr = self.new_temp();
            self.emit_indent(2, &format!("{} = alloca {}", ptr, param_ty));
            let param_reg = format!("%{}.param", param.name);
            self.emit_indent(2, &format!("store {} {}, ptr {}", param_ty, param_reg, ptr));
            self.local_vars.insert(param.name.clone(), ptr);
            self.local_var_types
                .insert(param.name.clone(), param.type_.clone());
        }

        // 遍历函数体语句，正确处理基本块
        let statements = &func.body.statements;
        let mut current_block_has_stmts = false;
        let mut emitted_return = false;
        let mut first_label_skipped = false;

        for stmt in statements.iter() {
            match stmt {
                Statement::Label(name) => {
                    if first_label_skipped {
                        // 第一个 Label (entry) 已经在函数开头处理过了
                        // 后续的 Label 表示新基本块，需要先结束当前块
                        if current_block_has_stmts && !emitted_return {
                            // 当前块有语句但没有终止指令，添加跳转
                            self.emit_indent(2, &format!("br label %{}", name));
                        }
                        self.emit("");
                        self.emit_indent(1, &format!("{}:", name)); // 不带 %
                        current_block_has_stmts = false;
                        emitted_return = false;
                    } else {
                        first_label_skipped = true;
                    }
                }
                Statement::Goto(target) => {
                    self.emit_indent(2, &format!("br label %{}", target));
                    current_block_has_stmts = true;
                    emitted_return = false;
                }
                Statement::Return(_) => {
                    self.emit_statement(stmt, 2)?;
                    emitted_return = true;
                    current_block_has_stmts = true;
                }
                Statement::Empty => {}
                _ => {
                    // 其他语句
                    self.emit_statement(stmt, 2)?;
                    current_block_has_stmts = true;
                }
            }
        }

        // 如果没有返回指令，添加一个
        if !emitted_return {
            match func.return_type {
                Type::Void => self.emit_indent(2, "ret void"),
                Type::Bool => self.emit_indent(2, "ret i1 0"),
                Type::Char | Type::Schar | Type::Uchar => self.emit_indent(2, "ret i8 0"),
                Type::Short | Type::Ushort => self.emit_indent(2, "ret i16 0"),
                Type::Int
                | Type::Uint
                | Type::Long
                | Type::Ulong
                | Type::LongLong
                | Type::UlongLong
                | Type::Size
                | Type::Uintptr
                | Type::Ptrdiff
                | Type::Intptr => self.emit_indent(2, "ret i64 0"),
                Type::Float => self.emit_indent(2, "ret float 0.0"),
                Type::Double | Type::LongDouble => self.emit_indent(2, "ret double 0.0"),
                Type::Pointer(_) => self.emit_indent(2, "ret ptr null"),
                Type::Qualified(_, _) => {
                    // Check if the inner type is a pointer
                    if Self::is_ptr_ty(&func.return_type) {
                        self.emit_indent(2, "ret ptr null")
                    } else {
                        self.emit_indent(2, "ret i64 0")
                    }
                }
                _ => self.emit_indent(2, "ret i64 0"),
            }
        }

        self.emit("}");
        self.emit("");

        Ok(())
    }

    /// 生成语句块
    fn emit_block(&mut self, block: &Block, indent: usize) -> Result<(), LlvmError> {
        for stmt in &block.statements {
            self.emit_statement(stmt, indent)?;
        }
        Ok(())
    }

    /// 生成语句
    fn emit_statement(&mut self, stmt: &Statement, indent: usize) -> Result<(), LlvmError> {
        match stmt {
            Statement::Return(Some(expr)) => {
                let (value, expr_ty) = self.emit_expression(expr)?;
                // Use the function's return type for the ret instruction, not the
                // inferred expression type. The expression value may need a cast
                // if the types don't match (e.g., integer to pointer).
                let func_ret_ty = self.llvm_type(&self.current_func_return_type)?;
                let expr_llvm_ty = self.llvm_type(&expr_ty)?;
                if func_ret_ty == expr_llvm_ty {
                    self.emit_indent(indent, &format!("ret {} {}", func_ret_ty, value));
                } else if matches!(self.current_func_return_type, Type::Pointer(_))
                    && !matches!(expr_ty, Type::Pointer(_))
                {
                    // integer -> pointer: use inttoptr
                    let cast_temp = self.new_temp();
                    self.emit_indent(
                        indent,
                        &format!("{} = inttoptr {} {} to ptr", cast_temp, expr_llvm_ty, value),
                    );
                    self.emit_indent(indent, &format!("ret ptr {}", cast_temp));
                } else if !matches!(self.current_func_return_type, Type::Pointer(_))
                    && matches!(expr_ty, Type::Pointer(_))
                {
                    // pointer -> integer: use ptrtoint
                    let cast_temp = self.new_temp();
                    self.emit_indent(
                        indent,
                        &format!("{} = ptrtoint ptr {} to {}", cast_temp, value, func_ret_ty),
                    );
                    self.emit_indent(indent, &format!("ret {} {}", func_ret_ty, cast_temp));
                } else {
                    // Same-sized types — bitcast
                    let cast_temp = self.new_temp();
                    self.emit_indent(
                        indent,
                        &format!(
                            "{} = bitcast {} {} to {}",
                            cast_temp, expr_llvm_ty, value, func_ret_ty
                        ),
                    );
                    self.emit_indent(indent, &format!("ret {} {}", func_ret_ty, cast_temp));
                }
            }
            Statement::Return(None) => {
                self.emit_indent(indent, "ret void");
            }
            Statement::Expression(expr) => {
                self.emit_expression(expr)?;
            }
            Statement::Variable(var) => {
                // Skip void-typed variables (unused temporaries from LIR lowering).
                if matches!(var.type_, Type::Void) {
                    return Ok(());
                }
                let ty = self.llvm_type(&var.type_)?;
                let ptr = self.new_temp();
                self.emit_indent(indent, &format!("{} = alloca {}", ptr, ty));
                self.local_vars.insert(var.name.clone(), ptr.clone());
                self.local_var_types
                    .insert(var.name.clone(), var.type_.clone());

                if let Some(init) = &var.initializer {
                    let (value, expr_ty) = self.emit_expression(init)?;
                    // Use the value's actual LLVM type for the store; if it doesn't
                    // match the variable's type, bitcast first.
                    let value_llvm_ty = self.llvm_type(&expr_ty)?;
                    if value_llvm_ty == ty {
                        self.emit_indent(indent, &format!("store {} {}, ptr {}", ty, value, ptr));
                    } else {
                        let cast_temp = self.new_temp();
                        self.emit_indent(
                            indent,
                            &format!(
                                "{} = bitcast {} {} to {}",
                                cast_temp, value_llvm_ty, value, ty
                            ),
                        );
                        self.emit_indent(
                            indent,
                            &format!("store {} {}, ptr {}", ty, cast_temp, ptr),
                        );
                    }
                }
            }
            Statement::If(if_stmt) => {
                // 生成条件表达式
                let (cond, _) = self.emit_expression(&if_stmt.condition)?;

                // 创建标签
                let then_label = self.new_label("then");
                let has_else = if_stmt.else_branch.is_some();
                let else_label = self.new_label("else");
                let end_label = self.new_label("endif");

                // 条件跳转
                let fallthrough_label = if has_else {
                    else_label.clone()
                } else {
                    end_label.clone()
                };
                self.emit_indent(
                    indent,
                    &format!(
                        "br i1 {}, label %{}, label %{}",
                        cond, then_label, fallthrough_label
                    ),
                );

                // Then 分支
                self.emit_indent(indent - 1, &format!("{}:", then_label));
                self.emit_statement(&if_stmt.then_branch, indent)?;
                self.emit_indent(indent, &format!("br label %{}", end_label));

                // Else 分支
                if let Some(else_branch) = &if_stmt.else_branch {
                    self.emit_indent(indent - 1, &format!("{}:", else_label));
                    self.emit_statement(else_branch, indent)?;
                    self.emit_indent(indent, &format!("br label %{}", end_label));
                }

                // End 标签
                self.emit_indent(indent - 1, &format!("{}:", end_label));
            }
            Statement::While(while_stmt) => {
                let cond_label = self.new_label("while.cond");
                let body_label = self.new_label("while.body");
                let end_label = self.new_label("while.end");

                self.loop_stack
                    .push((cond_label.clone(), end_label.clone()));

                // 跳转到条件检查
                self.emit_indent(indent, &format!("br label %{}", cond_label));

                // 条件检查
                self.emit_indent(indent - 1, &format!("{}:", cond_label));
                let (cond, _) = self.emit_expression(&while_stmt.condition)?;
                self.emit_indent(
                    indent,
                    &format!(
                        "br i1 {}, label %{}, label %{}",
                        cond, body_label, end_label
                    ),
                );

                // 循环体
                self.emit_indent(indent - 1, &format!("{}:", body_label));
                self.emit_statement(&while_stmt.body, indent)?;
                self.emit_indent(indent, &format!("br label %{}", cond_label));

                // 结束
                self.emit_indent(indent - 1, &format!("{}:", end_label));

                self.loop_stack.pop();
            }
            Statement::For(for_stmt) => {
                let cond_label = self.new_label("for.cond");
                let body_label = self.new_label("for.body");
                let incr_label = self.new_label("for.incr");
                let end_label = self.new_label("for.end");

                self.loop_stack
                    .push((incr_label.clone(), end_label.clone()));

                // 初始化
                if let Some(init) = &for_stmt.initializer {
                    self.emit_statement(init, indent)?;
                }
                self.emit_indent(indent, &format!("br label %{}", cond_label));

                // 条件检查
                self.emit_indent(indent - 1, &format!("{}:", cond_label));
                if let Some(cond) = &for_stmt.condition {
                    let (cond_val, _) = self.emit_expression(cond)?;
                    self.emit_indent(
                        indent,
                        &format!(
                            "br i1 {}, label %{}, label %{}",
                            cond_val, body_label, end_label
                        ),
                    );
                } else {
                    self.emit_indent(indent, &format!("br label %{}", body_label));
                }

                // 循环体
                self.emit_indent(indent - 1, &format!("{}:", body_label));
                self.emit_statement(&for_stmt.body, indent)?;
                self.emit_indent(indent, &format!("br label %{}", incr_label));

                // 增量
                self.emit_indent(indent - 1, &format!("{}:", incr_label));
                if let Some(incr) = &for_stmt.increment {
                    self.emit_expression(incr)?;
                }
                self.emit_indent(indent, &format!("br label %{}", cond_label));

                // 结束
                self.emit_indent(indent - 1, &format!("{}:", end_label));

                self.loop_stack.pop();
            }
            Statement::DoWhile(do_while) => {
                let body_label = self.new_label("do.body");
                let cond_label = self.new_label("do.cond");
                let end_label = self.new_label("do.end");

                self.loop_stack
                    .push((cond_label.clone(), end_label.clone()));

                // 跳转到循环体
                self.emit_indent(indent, &format!("br label %{}", body_label));

                // 循环体
                self.emit_indent(indent - 1, &format!("{}:", body_label));
                self.emit_statement(&do_while.body, indent)?;
                self.emit_indent(indent, &format!("br label %{}", cond_label));

                // 条件检查
                self.emit_indent(indent - 1, &format!("{}:", cond_label));
                let (cond, _) = self.emit_expression(&do_while.condition)?;
                self.emit_indent(
                    indent,
                    &format!(
                        "br i1 {}, label %{}, label %{}",
                        cond, body_label, end_label
                    ),
                );

                // 结束
                self.emit_indent(indent - 1, &format!("{}:", end_label));

                self.loop_stack.pop();
            }
            Statement::Break => {
                if let Some((_, end_label)) = self.loop_stack.last() {
                    self.emit_indent(indent, &format!("br label %{}", end_label));
                } else {
                    self.emit_indent(indent, "; break - outside loop");
                }
            }
            Statement::Continue => {
                if let Some((continue_label, _)) = self.loop_stack.last() {
                    self.emit_indent(indent, &format!("br label %{}", continue_label));
                } else {
                    self.emit_indent(indent, "; continue - outside loop");
                }
            }
            Statement::Empty => {}
            Statement::Compound(block) => {
                self.emit_block(block, indent)?;
            }
            Statement::Label(name) => {
                // Label ends the current basic block and starts a new one
                // In LLVM, labels are basic block names
                self.emit_indent(1, &format!("{}:", name));
            }
            Statement::Goto(name) => {
                self.emit_indent(indent, &format!("br label %{}", name));
            }
            Statement::Declaration(_) => {
                // 嵌套声明在函数体内处理
            }
            Statement::Switch(switch_stmt) => {
                self.emit_switch(indent, switch_stmt)?;
            }
            Statement::Match(match_stmt) => {
                self.emit_match(indent, match_stmt)?;
            }
            Statement::Try(try_stmt) => {
                self.emit_try(indent, try_stmt)?;
            }
        }
        Ok(())
    }

    /// 生成 match 语句
    fn emit_match(&mut self, indent: usize, match_stmt: &MatchStatement) -> Result<(), LlvmError> {
        // Evaluate the scrutinee expression
        let (scrutinee_reg, scrutinee_ty) = self.emit_expression(&match_stmt.scrutinee)?;
        let llvm_ty = self.llvm_type(&scrutinee_ty)?;

        let match_end = self.new_label("match_end");

        // Pre-generate labels for all cases and a default/fallthrough
        let case_labels: Vec<String> = match_stmt
            .cases
            .iter()
            .map(|_| self.new_label("match_case"))
            .collect();

        // Generate a chain of pattern tests: for each case, test the pattern;
        // if it matches jump to the case body, otherwise fall through to the next test.
        let test_labels: Vec<String> = match_stmt
            .cases
            .iter()
            .enumerate()
            .map(|(i, _)| {
                if i == 0 {
                    // First test starts in the current block - no extra label needed.
                    String::new()
                } else {
                    self.new_label("match_test")
                }
            })
            .collect();

        // Fallthrough label when no case matches (unreachable for exhaustive matches)
        let no_match_label = self.new_label("match_none");

        for (i, case) in match_stmt.cases.iter().enumerate() {
            // Emit the test-block label for cases after the first
            if i > 0 {
                self.emit_indent(indent, &format!("{}:", test_labels[i]));
            }

            let next_test = if i + 1 < match_stmt.cases.len() {
                test_labels[i + 1].clone()
            } else {
                no_match_label.clone()
            };

            // Emit pattern test and conditional branch
            self.emit_pattern_test(
                indent,
                &case.pattern,
                &scrutinee_reg,
                &llvm_ty,
                &scrutinee_ty,
                &case_labels[i],
                &next_test,
                &case.guard,
            )?;
        }

        // No-match block: jump to end (for exhaustive matches this is unreachable)
        self.emit_indent(indent, &format!("{}:", no_match_label));
        self.emit_indent(indent + 1, &format!("br label %{}", match_end));

        // Emit case bodies
        for (i, case) in match_stmt.cases.iter().enumerate() {
            self.emit_indent(indent, &format!("{}:", case_labels[i]));

            // For Variable patterns, bind the scrutinee value to the variable name
            if let Pattern::Variable(var_name) = &case.pattern {
                let ptr = self.new_temp();
                self.emit_indent(indent + 1, &format!("{} = alloca {}", ptr, llvm_ty));
                self.emit_indent(
                    indent + 1,
                    &format!("store {} {}, ptr {}", llvm_ty, scrutinee_reg, ptr),
                );
                self.local_vars.insert(var_name.clone(), ptr);
                self.local_var_types
                    .insert(var_name.clone(), scrutinee_ty.clone());
            }

            self.emit_block(&case.body, indent + 1)?;
            self.emit_indent(indent + 1, &format!("br label %{}", match_end));
        }

        // match end
        self.emit_indent(indent, &format!("{}:", match_end));

        Ok(())
    }

    /// Emit a pattern test: branch to `match_label` if the pattern matches, else to `next_label`.
    #[allow(clippy::too_many_arguments)]
    fn emit_pattern_test(
        &mut self,
        indent: usize,
        pattern: &Pattern,
        scrutinee_reg: &str,
        llvm_ty: &str,
        scrutinee_ty: &Type,
        match_label: &str,
        next_label: &str,
        guard: &Option<Expression>,
    ) -> Result<(), LlvmError> {
        match pattern {
            Pattern::Wildcard => {
                // Wildcard always matches — optionally check guard
                if let Some(guard_expr) = guard {
                    let (guard_val, _) = self.emit_expression(guard_expr)?;
                    self.emit_indent(
                        indent,
                        &format!(
                            "br i1 {}, label %{}, label %{}",
                            guard_val, match_label, next_label
                        ),
                    );
                } else {
                    self.emit_indent(indent, &format!("br label %{}", match_label));
                }
            }
            Pattern::Variable(_) => {
                // Variable pattern always matches (binding happens in the case body)
                if let Some(guard_expr) = guard {
                    let (guard_val, _) = self.emit_expression(guard_expr)?;
                    self.emit_indent(
                        indent,
                        &format!(
                            "br i1 {}, label %{}, label %{}",
                            guard_val, match_label, next_label
                        ),
                    );
                } else {
                    self.emit_indent(indent, &format!("br label %{}", match_label));
                }
            }
            Pattern::Literal(lit) => {
                let (lit_reg, _lit_ty) = self.emit_literal(lit)?;
                let cmp = self.new_temp();
                let is_float =
                    matches!(scrutinee_ty, Type::Float | Type::Double | Type::LongDouble);
                if is_float {
                    self.emit_indent(
                        indent,
                        &format!(
                            "{} = fcmp oeq {} {}, {}",
                            cmp, llvm_ty, scrutinee_reg, lit_reg
                        ),
                    );
                } else {
                    self.emit_indent(
                        indent,
                        &format!(
                            "{} = icmp eq {} {}, {}",
                            cmp, llvm_ty, scrutinee_reg, lit_reg
                        ),
                    );
                }

                // If there's a guard, combine with AND
                if let Some(guard_expr) = guard {
                    let guard_label = self.new_label("match_guard");
                    self.emit_indent(
                        indent,
                        &format!(
                            "br i1 {}, label %{}, label %{}",
                            cmp, guard_label, next_label
                        ),
                    );
                    self.emit_indent(indent, &format!("{}:", guard_label));
                    let (guard_val, _) = self.emit_expression(guard_expr)?;
                    self.emit_indent(
                        indent,
                        &format!(
                            "br i1 {}, label %{}, label %{}",
                            guard_val, match_label, next_label
                        ),
                    );
                } else {
                    self.emit_indent(
                        indent,
                        &format!(
                            "br i1 {}, label %{}, label %{}",
                            cmp, match_label, next_label
                        ),
                    );
                }
            }
            Pattern::Constructor(tag_name, _sub_patterns) => {
                // Constructor pattern: compare the tag (first i32 field of a tagged union).
                // The tag is computed as a hash/index of the constructor name.
                // Load tag from scrutinee (assumed to be a pointer to a tagged union struct
                // whose first field is i32).
                let tag_ptr = self.new_temp();
                self.emit_indent(
                    indent,
                    &format!(
                        "{} = getelementptr inbounds {}, {}* {}, i32 0, i32 0",
                        tag_ptr, llvm_ty, llvm_ty, scrutinee_reg
                    ),
                );
                let tag_val = self.new_temp();
                self.emit_indent(indent, &format!("{} = load i32, ptr {}", tag_val, tag_ptr));

                // Simple tag value: use a deterministic hash of the constructor name
                let tag_const = Self::constructor_tag_value(tag_name);
                let cmp = self.new_temp();
                self.emit_indent(
                    indent,
                    &format!("{} = icmp eq i32 {}, {}", cmp, tag_val, tag_const),
                );

                self.emit_indent(
                    indent,
                    &format!(
                        "br i1 {}, label %{}, label %{}",
                        cmp, match_label, next_label
                    ),
                );
                // Sub-pattern field extraction is deferred to the case body
            }
            Pattern::Tuple(sub_patterns) => {
                // Tuple pattern: extract each element by index and recursively test.
                // If all sub-patterns are wildcards/variables, just match unconditionally.
                let all_trivial = sub_patterns
                    .iter()
                    .all(|p| matches!(p, Pattern::Wildcard | Pattern::Variable(_)));

                if all_trivial {
                    self.emit_indent(indent, &format!("br label %{}", match_label));
                } else {
                    // For non-trivial sub-patterns we need to check each element.
                    // Extract elements and test them in sequence.
                    let mut current_ok_label = String::new();
                    for (idx, sub_pat) in sub_patterns.iter().enumerate() {
                        if matches!(sub_pat, Pattern::Wildcard | Pattern::Variable(_)) {
                            continue;
                        }
                        // Extract element at index
                        let elem_ptr = self.new_temp();
                        self.emit_indent(
                            indent,
                            &format!(
                                "{} = getelementptr inbounds {}, {}* {}, i32 0, i32 {}",
                                elem_ptr, llvm_ty, llvm_ty, scrutinee_reg, idx
                            ),
                        );
                        let elem_val = self.new_temp();
                        // Assume i32 elements for simplicity
                        self.emit_indent(
                            indent,
                            &format!("{} = load i32, ptr {}", elem_val, elem_ptr),
                        );

                        let sub_match_label = if idx == sub_patterns.len() - 1 {
                            match_label.to_string()
                        } else {
                            self.new_label("tuple_next")
                        };

                        // For Literal sub-patterns, emit comparison
                        if let Pattern::Literal(lit) = sub_pat {
                            let (lit_reg, _) = self.emit_literal(lit)?;
                            let cmp = self.new_temp();
                            self.emit_indent(
                                indent,
                                &format!("{} = icmp eq i32 {}, {}", cmp, elem_val, lit_reg),
                            );
                            self.emit_indent(
                                indent,
                                &format!(
                                    "br i1 {}, label %{}, label %{}",
                                    cmp, sub_match_label, next_label
                                ),
                            );
                        } else {
                            // Other sub-patterns: just branch through
                            self.emit_indent(indent, &format!("br label %{}", sub_match_label));
                        }

                        if idx < sub_patterns.len() - 1
                            && !matches!(sub_pat, Pattern::Wildcard | Pattern::Variable(_))
                        {
                            current_ok_label = sub_match_label.clone();
                            self.emit_indent(indent, &format!("{}:", current_ok_label));
                        }
                    }
                    // If we never emitted a branch (all were trivial after filtering),
                    // just go to match.
                    if current_ok_label.is_empty() {
                        self.emit_indent(indent, &format!("br label %{}", match_label));
                    }
                }
            }
            Pattern::Record(_record_name, field_patterns) => {
                // Record pattern: extract fields by name and test sub-patterns.
                let all_trivial = field_patterns
                    .iter()
                    .all(|(_, p)| matches!(p, Pattern::Wildcard | Pattern::Variable(_)));

                if all_trivial {
                    self.emit_indent(indent, &format!("br label %{}", match_label));
                } else {
                    // Extract fields by positional index (field order matches struct definition)
                    let mut current_ok_label = String::new();
                    for (idx, (_field_name, sub_pat)) in field_patterns.iter().enumerate() {
                        if matches!(sub_pat, Pattern::Wildcard | Pattern::Variable(_)) {
                            continue;
                        }
                        let field_ptr = self.new_temp();
                        self.emit_indent(
                            indent,
                            &format!(
                                "{} = getelementptr inbounds {}, {}* {}, i32 0, i32 {}",
                                field_ptr, llvm_ty, llvm_ty, scrutinee_reg, idx
                            ),
                        );
                        let field_val = self.new_temp();
                        self.emit_indent(
                            indent,
                            &format!("{} = load i32, ptr {}", field_val, field_ptr),
                        );

                        let sub_match_label = if idx == field_patterns.len() - 1 {
                            match_label.to_string()
                        } else {
                            self.new_label("record_next")
                        };

                        if let Pattern::Literal(lit) = sub_pat {
                            let (lit_reg, _) = self.emit_literal(lit)?;
                            let cmp = self.new_temp();
                            self.emit_indent(
                                indent,
                                &format!("{} = icmp eq i32 {}, {}", cmp, field_val, lit_reg),
                            );
                            self.emit_indent(
                                indent,
                                &format!(
                                    "br i1 {}, label %{}, label %{}",
                                    cmp, sub_match_label, next_label
                                ),
                            );
                        } else {
                            self.emit_indent(indent, &format!("br label %{}", sub_match_label));
                        }

                        if idx < field_patterns.len() - 1
                            && !matches!(sub_pat, Pattern::Wildcard | Pattern::Variable(_))
                        {
                            current_ok_label = sub_match_label.clone();
                            self.emit_indent(indent, &format!("{}:", current_ok_label));
                        }
                    }
                    if current_ok_label.is_empty() {
                        self.emit_indent(indent, &format!("br label %{}", match_label));
                    }
                }
            }
            Pattern::Or(left, right) => {
                // Or pattern: test left, if it matches go to case body; else test right.
                let right_test_label = self.new_label("or_right");

                // Test left sub-pattern
                self.emit_pattern_test(
                    indent,
                    left,
                    scrutinee_reg,
                    llvm_ty,
                    scrutinee_ty,
                    match_label,
                    &right_test_label,
                    &None, // guard is checked after Or matches
                )?;

                // Test right sub-pattern
                self.emit_indent(indent, &format!("{}:", right_test_label));
                self.emit_pattern_test(
                    indent,
                    right,
                    scrutinee_reg,
                    llvm_ty,
                    scrutinee_ty,
                    match_label,
                    next_label,
                    guard,
                )?;
            }
        }
        Ok(())
    }

    /// Compute a deterministic tag value for a constructor name.
    fn constructor_tag_value(name: &str) -> i64 {
        // Simple deterministic hash: sum of bytes modulo a large prime
        let mut hash: i64 = 0;
        for b in name.bytes() {
            hash = hash.wrapping_mul(31).wrapping_add(b as i64);
        }
        hash.abs() % 1_000_000
    }

    /// 生成 try-catch-finally 语句
    fn emit_try(&mut self, indent: usize, try_stmt: &TryStatement) -> Result<(), LlvmError> {
        let try_entry = self.new_label("try_entry");
        let try_end = self.new_label("try_end");
        let catch_entry = self.new_label("catch_entry");

        // 生成 try entry
        self.emit_indent(indent, &format!("br label %{}", try_entry));
        self.emit_indent(indent, &format!("{}:", try_entry));

        // Try body
        self.emit_block(&try_stmt.body, indent + 1)?;

        // 跳转到结束
        self.emit_indent(indent + 1, &format!("br label %{}", try_end));

        // Catch clauses
        self.emit_indent(indent, &format!("{}:", catch_entry));
        for catch in &try_stmt.catch_clauses {
            if let Some(var_name) = &catch.variable_name {
                // 注册 catch 变量 - 使用 alloca
                let ptr = self.new_temp();
                self.emit_indent(indent + 1, &format!("{} = alloca i8*", ptr));
                self.local_vars.insert(var_name.clone(), ptr);
            }
            self.emit_block(&catch.body, indent + 1)?;
        }

        // Finally block (if present)
        if let Some(finally_block) = &try_stmt.finally_block {
            self.emit_block(finally_block, indent + 1)?;
        }

        // End label
        self.emit_indent(indent, &format!("{}:", try_end));

        Ok(())
    }

    /// 生成 switch 语句
    /// Conservative check whether a statement ends with an LLVM terminator
    /// (return / unconditional branch out). Used to avoid emitting a second
    /// terminator after switch case bodies.
    fn stmt_is_terminator(stmt: &Statement) -> bool {
        match stmt {
            Statement::Return(_) | Statement::Goto(_) => true,
            Statement::Compound(b) => b
                .statements
                .last()
                .map(Self::stmt_is_terminator)
                .unwrap_or(false),
            _ => false,
        }
    }

    fn emit_switch(
        &mut self,
        indent: usize,
        switch_stmt: &SwitchStatement,
    ) -> Result<(), LlvmError> {
        // 计算 switch 值
        let (expr_reg, expr_ty) = self.emit_expression(&switch_stmt.expression)?;
        let llvm_ty = self.llvm_type(&expr_ty)?;

        // 生成唯一标签
        let switch_end = self.new_label("switch_end");
        let switch_table = self.new_label("switch_table");

        // 计算 switch 值并跳转到表
        self.emit_indent(indent, &format!("br label %{}", switch_table));

        // Switch 表
        self.emit_indent(indent, &format!("{}:", switch_table));

        // 生成 case 标签
        for case in &switch_stmt.cases {
            let case_label = self.new_label("case");
            let (value_reg, _) = self.emit_expression(&case.value)?;
            let cmp_result = self.new_temp();
            self.emit_indent(
                indent + 1,
                &format!(
                    "{} = icmp eq {} {}, {}",
                    cmp_result, llvm_ty, expr_reg, value_reg
                ),
            );
            self.emit_indent(
                indent + 1,
                &format!(
                    "br i1 {}, label %{}, label %{}",
                    cmp_result, case_label, switch_end
                ),
            );
            self.emit_indent(indent, &format!("{}:", case_label));

            // 生成 case body
            self.emit_statement(&case.body, indent + 1)?;
        }

        // Default case
        if let Some(default_body) = &switch_stmt.default {
            // The default body needs its own label: the previous block may
            // already end with a terminator (br to switch_end), and emitting
            // body instructions right after it would leave them outside any
            // basic block (invalid IR).
            let default_label = self.new_label("default");
            self.emit_indent(indent + 1, &format!("br label %{}", default_label));
            self.emit_indent(indent, &format!("{}:", default_label));
            self.emit_statement(default_body, indent)?;
            if !Self::stmt_is_terminator(default_body) {
                self.emit_indent(indent + 1, &format!("br label %{}", switch_end));
            }
        }

        // Switch end
        self.emit_indent(indent, &format!("{}:", switch_end));

        Ok(())
    }

    /// 生成表达式，返回结果寄存器和类型
    fn emit_expression(&mut self, expr: &Expression) -> Result<(String, Type), LlvmError> {
        match expr {
            Expression::Literal(lit) => self.emit_literal(lit),
            Expression::Variable(name) => {
                // Clone the name and pointer to avoid borrow issues
                let name = name.clone();
                if let Some(ptr) = self.local_vars.get(&name).cloned() {
                    // Get the type from our type tracking
                    let ty = self
                        .local_var_types
                        .get(&name)
                        .cloned()
                        .unwrap_or(Type::Int);
                    let llvm_ty = self.llvm_type(&ty)?;
                    let result = self.new_temp();
                    self.emit_indent(2, &format!("{} = load {}, ptr {}", result, llvm_ty, ptr));
                    Ok((result, ty))
                } else {
                    // 可能是全局变量
                    let ty = Type::Int;
                    let result = self.new_temp();
                    let llvm_ty = self.llvm_type(&ty)?;
                    self.emit_indent(2, &format!("{} = load {}, ptr @{}", result, llvm_ty, name));
                    Ok((result, ty))
                }
            }
            Expression::Binary(op, left, right) => self.emit_binary_op(*op, left, right),
            Expression::Unary(op, expr) => self.emit_unary_op(*op, expr),
            Expression::Call(func, args) => self.emit_call(func, args),
            Expression::Assign(target, value) => {
                let (value_reg, value_ty) = self.emit_expression(value)?;
                let value_llvm_ty = self.llvm_type(&value_ty)?;

                if let Expression::Variable(name) = target.as_ref() {
                    if let Some(ptr) = self.local_vars.get(name).cloned() {
                        // Use the variable's declared type for the pointer; bitcast
                        // the value if it doesn't match.
                        let var_ty = self
                            .local_var_types
                            .get(name)
                            .cloned()
                            .unwrap_or(value_ty.clone());
                        let var_llvm_ty = self.llvm_type(&var_ty)?;
                        if value_llvm_ty == var_llvm_ty {
                            self.emit_indent(
                                2,
                                &format!("store {} {}, ptr {}", var_llvm_ty, value_reg, ptr),
                            );
                        } else if matches!(var_ty, Type::Pointer(_))
                            && !matches!(value_ty, Type::Pointer(_))
                        {
                            // integer -> pointer: use inttoptr
                            let cast_temp = self.new_temp();
                            self.emit_indent(
                                2,
                                &format!(
                                    "{} = inttoptr {} {} to ptr",
                                    cast_temp, value_llvm_ty, value_reg
                                ),
                            );
                            self.emit_indent(2, &format!("store ptr {}, ptr {}", cast_temp, ptr));
                        } else if matches!(value_ty, Type::Pointer(_))
                            && !matches!(var_ty, Type::Pointer(_))
                        {
                            // pointer -> integer: use ptrtoint
                            let cast_temp = self.new_temp();
                            self.emit_indent(
                                2,
                                &format!(
                                    "{} = ptrtoint {} {} to {}",
                                    cast_temp, value_llvm_ty, value_reg, var_llvm_ty
                                ),
                            );
                            self.emit_indent(
                                2,
                                &format!("store {} {}, ptr {}", var_llvm_ty, cast_temp, ptr),
                            );
                        } else if Self::is_integer_ty(&var_ty) && Self::is_integer_ty(&value_ty) {
                            // integer -> integer: use zext/sext/trunc
                            let from_bits = self.type_bits(&value_ty)?;
                            let to_bits = self.type_bits(&var_ty)?;
                            let cast_temp = self.new_temp();
                            if to_bits > from_bits {
                                if matches!(value_ty, Type::Bool) {
                                    self.emit_indent(
                                        2,
                                        &format!(
                                            "{} = zext {} {} to {}",
                                            cast_temp, value_llvm_ty, value_reg, var_llvm_ty
                                        ),
                                    );
                                } else {
                                    self.emit_indent(
                                        2,
                                        &format!(
                                            "{} = sext {} {} to {}",
                                            cast_temp, value_llvm_ty, value_reg, var_llvm_ty
                                        ),
                                    );
                                }
                            } else if to_bits < from_bits {
                                self.emit_indent(
                                    2,
                                    &format!(
                                        "{} = trunc {} {} to {}",
                                        cast_temp, value_llvm_ty, value_reg, var_llvm_ty
                                    ),
                                );
                            } else {
                                // Same size - should not happen if types differ, but use bitcast as fallback
                                self.emit_indent(
                                    2,
                                    &format!(
                                        "{} = bitcast {} {} to {}",
                                        cast_temp, value_llvm_ty, value_reg, var_llvm_ty
                                    ),
                                );
                            }
                            self.emit_indent(
                                2,
                                &format!("store {} {}, ptr {}", var_llvm_ty, cast_temp, ptr),
                            );
                        } else {
                            let cast_temp = self.new_temp();
                            self.emit_indent(
                                2,
                                &format!(
                                    "{} = bitcast {} {} to {}",
                                    cast_temp, value_llvm_ty, value_reg, var_llvm_ty
                                ),
                            );
                            self.emit_indent(
                                2,
                                &format!("store {} {}, ptr {}", var_llvm_ty, cast_temp, ptr),
                            );
                        }
                    }
                } else if let Expression::PointerMember(ptr_expr, field_name) = target.as_ref() {
                    // *(ptr).field = value: compute field pointer via GEP, then store.
                    let (ptr_val, ptr_ty) = self.emit_expression(ptr_expr)?;
                    // Look up the struct type to find the correct field index and type.
                    let resolved = match &ptr_ty {
                        Type::Pointer(inner) => {
                            if let Type::Named(sname) = inner.as_ref() {
                                self.resolve_struct_field(sname, field_name)
                                    .map(|(_, idx, ty)| (sname.clone(), idx, ty))
                            } else {
                                None
                            }
                        }
                        _ => None,
                    };
                    if let Some((struct_name, field_idx, field_ty)) = resolved {
                        let field_llvm_ty = self.llvm_type(&field_ty)?;
                        let field_ptr = self.new_temp();
                        self.emit_indent(
                            2,
                            &format!(
                                "{} = getelementptr inbounds %struct.{}, ptr {}, i32 0, i32 {}",
                                field_ptr, struct_name, ptr_val, field_idx
                            ),
                        );
                        if value_llvm_ty == field_llvm_ty {
                            self.emit_indent(
                                2,
                                &format!(
                                    "store {} {}, ptr {}",
                                    field_llvm_ty, value_reg, field_ptr
                                ),
                            );
                        } else {
                            let cast_temp = self.new_temp();
                            self.emit_indent(
                                2,
                                &format!(
                                    "{} = bitcast {} {} to {}",
                                    cast_temp, value_llvm_ty, value_reg, field_llvm_ty
                                ),
                            );
                            self.emit_indent(
                                2,
                                &format!(
                                    "store {} {}, ptr {}",
                                    field_llvm_ty, cast_temp, field_ptr
                                ),
                            );
                        }
                    } else {
                        // Fallback: assume i8* storage and store value bits via ptrtoint.
                        let field_ptr = self.new_temp();
                        self.emit_indent(
                            2,
                            &format!(
                                "{} = getelementptr inbounds i8, ptr {}, i32 0",
                                field_ptr, ptr_val
                            ),
                        );
                        if matches!(value_ty, Type::Pointer(_)) {
                            // pointer value: ptrtoint then store as i64
                            let int_val = self.new_temp();
                            self.emit_indent(
                                2,
                                &format!(
                                    "{} = ptrtoint {} {} to i64",
                                    int_val, value_llvm_ty, value_reg
                                ),
                            );
                            let cast_ptr = self.new_temp();
                            self.emit_indent(
                                2,
                                &format!("{} = bitcast ptr {} to i64*", cast_ptr, field_ptr),
                            );
                            self.emit_indent(
                                2,
                                &format!("store i64 {}, ptr {}", int_val, cast_ptr),
                            );
                        } else {
                            let val_llvm = self.llvm_type(&value_ty)?;
                            let cast_ptr = self.new_temp();
                            self.emit_indent(
                                2,
                                &format!(
                                    "{} = bitcast ptr {} to {}",
                                    cast_ptr, field_ptr, val_llvm
                                ),
                            );
                            self.emit_indent(
                                2,
                                &format!("store {} {}, ptr {}", val_llvm, value_reg, cast_ptr),
                            );
                        }
                    }
                }
                Ok((value_reg, value_ty))
            }
            Expression::AssignOp(op, target, value) => {
                // AssignOp: target = target op value
                let (value_reg, value_ty) = self.emit_expression(value)?;
                let llvm_ty = self.llvm_type(&value_ty)?;

                // 获取目标的当前值
                if let Expression::Variable(name) = target.as_ref() {
                    // 克隆 ptr 以避免借用问题
                    let ptr = self.local_vars.get(name).cloned();
                    if let Some(ptr) = ptr {
                        // 加载当前值
                        let current_val = self.new_temp();
                        self.emit_indent(
                            2,
                            &format!("{} = load {}, ptr {}", current_val, llvm_ty, ptr),
                        );

                        // 执行运算
                        let result = self.new_temp();
                        let is_float =
                            matches!(value_ty, Type::Float | Type::Double | Type::LongDouble);

                        let instruction = match op {
                            BinaryOp::Add => {
                                if is_float {
                                    format!(
                                        "{} = fadd {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                } else {
                                    format!(
                                        "{} = add {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                }
                            }
                            BinaryOp::Subtract => {
                                if is_float {
                                    format!(
                                        "{} = fsub {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                } else {
                                    format!(
                                        "{} = sub {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                }
                            }
                            BinaryOp::Multiply => {
                                if is_float {
                                    format!(
                                        "{} = fmul {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                } else {
                                    format!(
                                        "{} = mul {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                }
                            }
                            BinaryOp::Divide => {
                                if is_float {
                                    format!(
                                        "{} = fdiv {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                } else {
                                    format!(
                                        "{} = sdiv {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                }
                            }
                            BinaryOp::Modulo => {
                                if is_float {
                                    format!(
                                        "{} = frem {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                } else {
                                    format!(
                                        "{} = srem {} {}, {}",
                                        result, llvm_ty, current_val, value_reg
                                    )
                                }
                            }
                            BinaryOp::BitAnd => {
                                format!(
                                    "{} = and {} {}, {}",
                                    result, llvm_ty, current_val, value_reg
                                )
                            }
                            BinaryOp::BitOr => {
                                format!(
                                    "{} = or {} {}, {}",
                                    result, llvm_ty, current_val, value_reg
                                )
                            }
                            BinaryOp::BitXor => {
                                format!(
                                    "{} = xor {} {}, {}",
                                    result, llvm_ty, current_val, value_reg
                                )
                            }
                            BinaryOp::LeftShift => {
                                format!(
                                    "{} = shl {} {}, {}",
                                    result, llvm_ty, current_val, value_reg
                                )
                            }
                            BinaryOp::RightShift => {
                                format!(
                                    "{} = lshr {} {}, {}",
                                    result, llvm_ty, current_val, value_reg
                                )
                            }
                            BinaryOp::RightShiftArithmetic => {
                                format!(
                                    "{} = ashr {} {}, {}",
                                    result, llvm_ty, current_val, value_reg
                                )
                            }
                            _ => {
                                return Err(LlvmError::Unimplemented(format!(
                                    "AssignOp with operator {:?}",
                                    op
                                )));
                            }
                        };

                        self.emit_indent(2, &instruction);

                        // 存储结果
                        self.emit_indent(2, &format!("store {} {}, ptr {}", llvm_ty, result, ptr));

                        return Ok((result, value_ty));
                    }
                }
                Err(LlvmError::Unimplemented(
                    "AssignOp target must be a variable".to_string(),
                ))
            }
            Expression::Cast(ty, expr) => {
                let (value, expr_ty) = self.emit_expression(expr)?;
                let target_ty = self.llvm_type(ty)?;
                let source_ty = self.llvm_type(&expr_ty)?;

                let result = self.new_temp();

                // Same-type conversion is a no-op (e.g. `trunc i8 to i8`
                // would be invalid IR).
                if self.llvm_type(&expr_ty)? == target_ty {
                    return Ok((value, ty.clone()));
                }

                // 判断是否为浮点或整数类型
                let is_from_float =
                    matches!(expr_ty, Type::Float | Type::Double | Type::LongDouble);
                let is_to_float = matches!(ty, Type::Float | Type::Double | Type::LongDouble);
                let is_from_integer = Self::is_integer_ty(&expr_ty);
                let is_to_integer = Self::is_integer_ty(ty);

                // 确定转换类型
                if is_from_float && is_to_integer {
                    // 浮点转整数
                    self.emit_indent(
                        2,
                        &format!(
                            "{} = fptosi {} {} to {}",
                            result, source_ty, value, target_ty
                        ),
                    );
                } else if is_from_integer && is_to_float {
                    // 整数转浮点
                    self.emit_indent(
                        2,
                        &format!(
                            "{} = sitofp {} {} to {}",
                            result, source_ty, value, target_ty
                        ),
                    );
                } else if is_from_integer && is_to_integer {
                    // 整数扩展/截断
                    let from_bits = self.type_bits(&expr_ty)?;
                    let to_bits = self.type_bits(ty)?;
                    if to_bits > from_bits {
                        // Use zext for bool (i1) to int, sext for signed integers
                        if matches!(expr_ty, Type::Bool) {
                            self.emit_indent(
                                2,
                                &format!(
                                    "{} = zext {} {} to {}",
                                    result, source_ty, value, target_ty
                                ),
                            );
                        } else {
                            self.emit_indent(
                                2,
                                &format!(
                                    "{} = sext {} {} to {}",
                                    result, source_ty, value, target_ty
                                ),
                            );
                        }
                    } else {
                        self.emit_indent(
                            2,
                            &format!(
                                "{} = trunc {} {} to {}",
                                result, source_ty, value, target_ty
                            ),
                        );
                    }
                } else if matches!(expr_ty, Type::Pointer(_)) && is_to_integer {
                    // pointer -> integer: use ptrtoint
                    self.emit_indent(
                        2,
                        &format!("{} = ptrtoint ptr {} to {}", result, value, target_ty),
                    );
                } else if is_from_integer && matches!(ty, Type::Pointer(_)) {
                    // integer -> pointer: use inttoptr
                    self.emit_indent(
                        2,
                        &format!("{} = inttoptr {} {} to ptr", result, source_ty, value),
                    );
                } else if matches!(expr_ty, Type::Pointer(_)) && matches!(ty, Type::Pointer(_)) {
                    // pointer -> pointer: no-op with opaque pointers, both are `ptr`.
                    return Ok((value, ty.clone()));
                } else {
                    // 位转换
                    self.emit_indent(
                        2,
                        &format!(
                            "{} = bitcast {} {} to {}",
                            result, source_ty, value, target_ty
                        ),
                    );
                }

                Ok((result, ty.clone()))
            }
            Expression::AddressOf(expr) => {
                if let Expression::Variable(name) = expr.as_ref() {
                    if let Some(ptr) = self.local_vars.get(name) {
                        return Ok((ptr.clone(), Type::Pointer(Box::new(Type::Int))));
                    }
                }
                Err(LlvmError::Unimplemented(
                    "AddressOf for non-variables".to_string(),
                ))
            }
            Expression::Dereference(expr) => {
                let (ptr, _ptr_ty) = self.emit_expression(expr)?;
                let ty = Type::Int;
                let llvm_ty = self.llvm_type(&ty)?;
                let result = self.new_temp();
                self.emit_indent(2, &format!("{} = load {}, ptr {}", result, llvm_ty, ptr));
                Ok((result, ty))
            }
            Expression::Member(obj, name) => {
                let (obj_ptr, _obj_ty) = self.emit_expression(obj)?;
                // 简化：假设字段偏移为 0
                let field_ptr = self.new_temp();
                let ty = Type::Int;
                let llvm_ty = self.llvm_type(&ty)?;
                self.emit_indent(
                    2,
                    &format!(
                        "{} = getelementptr inbounds %struct.{} {}, i32 0, i32 0",
                        field_ptr, name, obj_ptr
                    ),
                );
                let result = self.new_temp();
                self.emit_indent(
                    2,
                    &format!("{} = load {}, ptr {}", result, llvm_ty, field_ptr),
                );
                Ok((result, ty))
            }
            Expression::PointerMember(ptr, field_name) => {
                // ptr->field 等价于 (*ptr).field
                let (ptr_val, ptr_ty) = self.emit_expression(ptr)?;
                // Try to resolve the struct type from the pointer's pointee type.
                let resolved = match &ptr_ty {
                    Type::Pointer(inner) => {
                        if let Type::Named(sname) = inner.as_ref() {
                            self.resolve_struct_field(sname, field_name)
                                .map(|(_, idx, ty)| (sname.clone(), idx, ty))
                        } else {
                            None
                        }
                    }
                    _ => None,
                };
                if let Some((struct_name, field_idx, field_ty)) = resolved {
                    let field_llvm_ty = self.llvm_type(&field_ty)?;
                    let field_ptr = self.new_temp();
                    self.emit_indent(
                        2,
                        &format!(
                            "{} = getelementptr inbounds %struct.{}, ptr {}, i32 0, i32 {}",
                            field_ptr, struct_name, ptr_val, field_idx
                        ),
                    );
                    let result = self.new_temp();
                    self.emit_indent(
                        2,
                        &format!("{} = load {}, ptr {}", result, field_llvm_ty, field_ptr),
                    );
                    return Ok((result, field_ty));
                }
                // Fallback: assume opaque pointer, load from offset 0 as i64.
                let field_ptr = self.new_temp();
                self.emit_indent(
                    2,
                    &format!(
                        "{} = getelementptr inbounds i8, ptr {}, i32 0",
                        field_ptr, ptr_val
                    ),
                );
                let cast_ptr = self.new_temp();
                self.emit_indent(
                    2,
                    &format!("{} = bitcast ptr {} to i64*", cast_ptr, field_ptr),
                );
                let result = self.new_temp();
                self.emit_indent(2, &format!("{} = load i64, ptr {}", result, cast_ptr));
                Ok((result, Type::Int))
            }
            Expression::Index(arr, idx) => {
                let (arr_ptr, arr_ty) = self.emit_expression(arr)?;
                let (idx_val, idx_ty) = self.emit_expression(idx)?;
                // Element type follows the pointee: indexing a `char*`
                // buffer must step by 1 byte (i8), not by 8 (i64).
                let ty = match &arr_ty {
                    Type::Pointer(inner) => inner.as_ref().clone(),
                    Type::Array(inner, _) => inner.as_ref().clone(),
                    _ => Type::Int,
                };
                let llvm_ty = self.llvm_type(&ty)?;
                let idx_llvm_ty = self.llvm_type(&idx_ty)?;
                let elem_ptr = self.new_temp();
                self.emit_indent(
                    2,
                    &format!(
                        "{} = getelementptr inbounds {}, ptr {}, {} {}",
                        elem_ptr, llvm_ty, arr_ptr, idx_llvm_ty, idx_val
                    ),
                );
                let result = self.new_temp();
                self.emit_indent(
                    2,
                    &format!("{} = load {}, ptr {}", result, llvm_ty, elem_ptr),
                );
                Ok((result, ty))
            }
            Expression::Ternary(cond, then_expr, else_expr) => {
                let (cond_val, _) = self.emit_expression(cond)?;

                let result = self.new_temp();
                let result_ty = self.infer_expr_type(then_expr);
                let llvm_ty = self.llvm_type(&result_ty)?;

                let then_label = self.new_label("ternary.then");
                let else_label = self.new_label("ternary.else");
                let end_label = self.new_label("ternary.end");

                self.emit_indent(
                    2,
                    &format!(
                        "br i1 {}, label %{}, label %{}",
                        cond_val, then_label, else_label
                    ),
                );

                // Then 分支
                self.emit_indent(1, &format!("{}:", then_label));
                let (then_val, _) = self.emit_expression(then_expr)?;
                self.emit_indent(2, &format!("br label %{}", end_label));

                // Else 分支
                self.emit_indent(1, &format!("{}:", else_label));
                let (else_val, _) = self.emit_expression(else_expr)?;
                self.emit_indent(2, &format!("br label %{}", end_label));

                // End - PHI 指令
                self.emit_indent(1, &format!("{}:", end_label));
                self.emit_indent(
                    2,
                    &format!(
                        "{} = phi {} [ {}, %{} ], [ {}, %{} ]",
                        result, llvm_ty, then_val, then_label, else_val, else_label
                    ),
                );

                Ok((result, result_ty))
            }
            Expression::SizeOf(ty) => {
                let _llvm_ty = self.llvm_type(ty)?;
                let result = self.new_temp();
                let size = self.type_size(ty);
                self.emit_indent(2, &format!("{} = inttoptr i64 {} to i8*", result, size));
                // 实际上我们需要返回 size 本身
                let size_result = self.new_temp();
                self.emit_indent(2, &format!("{} = add i64 {}, 0", size_result, size));
                Ok((size_result, Type::Ulong))
            }
            Expression::SizeOfExpr(expr) => {
                // sizeof(expr) 获取表达式结果类型的大小
                let (_expr_val, expr_ty) = self.emit_expression(expr)?;
                let result = self.new_temp();
                let size = self.type_size(&expr_ty);
                self.emit_indent(2, &format!("{} = add i64 {}, 0", result, size));
                Ok((result, Type::Ulong))
            }
            Expression::AlignOf(ty) => {
                let align = self.type_align(ty);
                let result = self.new_temp();
                self.emit_indent(2, &format!("{} = add i64 {}, 0", result, align));
                Ok((result, Type::Ulong))
            }
            Expression::Comma(exprs) => {
                // 逗号表达式：按顺序求值所有表达式，返回最后一个的值
                let mut last_val = String::new();
                let mut last_ty = Type::Int;
                for expr in exprs {
                    let (val, ty) = self.emit_expression(expr)?;
                    last_val = val;
                    last_ty = ty;
                }
                Ok((last_val, last_ty))
            }
            Expression::Parenthesized(expr) => {
                // 括号表达式只是对内部表达式的包装
                self.emit_expression(expr)
            }
            Expression::InitializerList(inits) => {
                // 初始化列表：分配栈空间并逐个初始化
                let elem_ty = Type::Int;
                let llvm_ty = self.llvm_type(&elem_ty)?;
                let ptr = self.new_temp();
                self.emit_indent(2, &format!("{} = alloca {}", ptr, llvm_ty));

                // 简化处理：只初始化第一个元素
                if let Some(init) = inits.first() {
                    if let Initializer::Expression(expr) = init {
                        let (val, _val_ty) = self.emit_expression(expr)?;
                        self.emit_indent(2, &format!("store {} {}, ptr {}", llvm_ty, val, ptr));
                    }
                }
                Ok((ptr, Type::Pointer(Box::new(elem_ty))))
            }
            Expression::CompoundLiteral(ty, inits) => {
                // 复合字面量：在栈上创建并初始化
                let llvm_ty = self.llvm_type(ty)?;
                let ptr = self.new_temp();
                self.emit_indent(2, &format!("{} = alloca {}", ptr, llvm_ty));

                // 简化处理
                if let Some(init) = inits.first() {
                    if let Initializer::Expression(expr) = init {
                        let (val, _val_ty) = self.emit_expression(expr)?;
                        self.emit_indent(2, &format!("store {} {}, ptr {}", llvm_ty, val, ptr));
                    }
                }
                Ok((ptr, Type::Pointer(Box::new(ty.clone()))))
            }
        }
    }

    /// 生成字面量
    fn emit_literal(&mut self, lit: &Literal) -> Result<(String, Type), LlvmError> {
        match lit {
            Literal::Integer(n) => Ok((n.to_string(), Type::Int)),
            Literal::UnsignedInteger(n) => Ok((n.to_string(), Type::Uint)),
            Literal::Long(n) => Ok((n.to_string(), Type::Long)),
            Literal::UnsignedLong(n) => Ok((n.to_string(), Type::Ulong)),
            Literal::LongLong(n) => Ok((n.to_string(), Type::LongLong)),
            Literal::UnsignedLongLong(n) => Ok((n.to_string(), Type::UlongLong)),
            Literal::Float(n) => {
                let result = self.new_temp();
                self.emit_indent(2, &format!("{} = fptrunc double {} to float", result, n));
                Ok((result, Type::Float))
            }
            Literal::Double(n) => {
                let result = self.new_temp();
                // 使用十六进制表示浮点数以避免精度问题
                let bits = n.to_bits();
                self.emit_indent(
                    2,
                    &format!(
                        "{} = fadd double 0x{:016X}, 0x0000000000000000",
                        result, bits
                    ),
                );
                Ok((result, Type::Double))
            }
            Literal::Char(c) => Ok(((*c as u32).to_string(), Type::Char)),
            Literal::String(s) => {
                let name = self.get_or_create_string_constant(s);
                let len = s.len() + 1;
                let result = self.new_temp();
                // 获取字符串指针
                self.emit_indent(
                    2,
                    &format!(
                        "{} = getelementptr [{} x i8], [{} x i8]* {}, i32 0, i32 0",
                        result, len, len, name
                    ),
                );
                Ok((result, Type::Pointer(Box::new(Type::Char))))
            }
            Literal::Bool(b) => Ok((if *b { "1" } else { "0" }.to_string(), Type::Bool)),
            Literal::NullPointer => Ok(("null".to_string(), Type::Pointer(Box::new(Type::Void)))),
        }
    }

    /// 生成二元运算
    /// Helper to detect pointer-like types (including Qualified)
    fn is_ptr_ty(ty: &Type) -> bool {
        match ty {
            Type::Pointer(_) => true,
            Type::Qualified(_, inner) => Self::is_ptr_ty(inner),
            _ => false,
        }
    }

    /// Helper to detect integer-like types (including Qualified)
    fn is_integer_ty(ty: &Type) -> bool {
        match ty {
            Type::Bool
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
            | Type::Size
            | Type::Ptrdiff
            | Type::Intptr
            | Type::Uintptr => true,
            Type::Qualified(_, inner) => Self::is_integer_ty(inner),
            _ => false,
        }
    }

    fn emit_binary_op(
        &mut self,
        op: BinaryOp,
        left: &Expression,
        right: &Expression,
    ) -> Result<(String, Type), LlvmError> {
        let (left_val, left_ty) = self.emit_expression(left)?;
        let (right_val, right_ty) = self.emit_expression(right)?;

        // If comparing pointers for equality/inequality, ptrtoint both to i64
        // so the comparison is well-defined in LLVM 22's opaque pointer model.
        let (left_val, left_ty, right_val, _right_ty) =
            if Self::is_ptr_ty(&left_ty) && Self::is_ptr_ty(&right_ty) {
                let left_int = self.new_temp();
                let right_int = self.new_temp();
                self.emit_indent(
                    2,
                    &format!("{} = ptrtoint ptr {} to i64", left_int, left_val),
                );
                self.emit_indent(
                    2,
                    &format!("{} = ptrtoint ptr {} to i64", right_int, right_val),
                );
                (left_int, Type::Int, right_int, Type::Int)
            } else if Self::is_ptr_ty(&left_ty) {
                let int_val = self.new_temp();
                self.emit_indent(
                    2,
                    &format!("{} = ptrtoint ptr {} to i64", int_val, left_val),
                );
                (int_val, Type::Int, right_val, right_ty)
            } else if Self::is_ptr_ty(&right_ty) {
                let int_val = self.new_temp();
                self.emit_indent(
                    2,
                    &format!("{} = ptrtoint ptr {} to i64", int_val, right_val),
                );
                (left_val, left_ty, int_val, Type::Int)
            } else {
                (left_val, left_ty, right_val, right_ty)
            };

        let result = self.new_temp();
        let llvm_ty = self.llvm_type(&left_ty)?;

        let is_float = matches!(left_ty, Type::Float | Type::Double | Type::LongDouble);

        let instruction = match op {
            BinaryOp::Add => {
                if is_float {
                    format!("{} = fadd {} {}, {}", result, llvm_ty, left_val, right_val)
                } else {
                    format!("{} = add {} {}, {}", result, llvm_ty, left_val, right_val)
                }
            }
            BinaryOp::Subtract => {
                if is_float {
                    format!("{} = fsub {} {}, {}", result, llvm_ty, left_val, right_val)
                } else {
                    format!("{} = sub {} {}, {}", result, llvm_ty, left_val, right_val)
                }
            }
            BinaryOp::Multiply => {
                if is_float {
                    format!("{} = fmul {} {}, {}", result, llvm_ty, left_val, right_val)
                } else {
                    format!("{} = mul {} {}, {}", result, llvm_ty, left_val, right_val)
                }
            }
            BinaryOp::Divide => {
                if is_float {
                    format!("{} = fdiv {} {}, {}", result, llvm_ty, left_val, right_val)
                } else {
                    // 使用有符号除法
                    format!("{} = sdiv {} {}, {}", result, llvm_ty, left_val, right_val)
                }
            }
            BinaryOp::Modulo => {
                if is_float {
                    format!("{} = frem {} {}, {}", result, llvm_ty, left_val, right_val)
                } else {
                    format!("{} = srem {} {}, {}", result, llvm_ty, left_val, right_val)
                }
            }
            BinaryOp::LeftShift => {
                format!("{} = shl {} {}, {}", result, llvm_ty, left_val, right_val)
            }
            BinaryOp::RightShift => {
                format!("{} = lshr {} {}, {}", result, llvm_ty, left_val, right_val)
            }
            BinaryOp::RightShiftArithmetic => {
                format!("{} = ashr {} {}, {}", result, llvm_ty, left_val, right_val)
            }
            BinaryOp::LessThan => {
                if is_float {
                    format!(
                        "{} = fcmp olt {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                } else {
                    format!(
                        "{} = icmp slt {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                }
            }
            BinaryOp::LessThanEqual => {
                if is_float {
                    format!(
                        "{} = fcmp ole {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                } else {
                    format!(
                        "{} = icmp sle {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                }
            }
            BinaryOp::GreaterThan => {
                if is_float {
                    format!(
                        "{} = fcmp ogt {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                } else {
                    format!(
                        "{} = icmp sgt {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                }
            }
            BinaryOp::GreaterThanEqual => {
                if is_float {
                    format!(
                        "{} = fcmp oge {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                } else {
                    format!(
                        "{} = icmp sge {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                }
            }
            BinaryOp::Equal => {
                if is_float {
                    format!(
                        "{} = fcmp oeq {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                } else {
                    format!(
                        "{} = icmp eq {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                }
            }
            BinaryOp::NotEqual => {
                if is_float {
                    format!(
                        "{} = fcmp one {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                } else {
                    format!(
                        "{} = icmp ne {} {}, {}",
                        result, llvm_ty, left_val, right_val
                    )
                }
            }
            BinaryOp::BitAnd => {
                format!("{} = and {} {}, {}", result, llvm_ty, left_val, right_val)
            }
            BinaryOp::BitOr => {
                format!("{} = or {} {}, {}", result, llvm_ty, left_val, right_val)
            }
            BinaryOp::BitXor => {
                format!("{} = xor {} {}, {}", result, llvm_ty, left_val, right_val)
            }
            BinaryOp::LogicalAnd | BinaryOp::LogicalOr => {
                // 短路求值需要基本块，这里简化处理
                let op_str = if matches!(op, BinaryOp::LogicalAnd) {
                    "and"
                } else {
                    "or"
                };
                format!("{} = {} i1 {}, {}", result, op_str, left_val, right_val)
            }
        };

        self.emit_indent(2, &instruction);

        let result_ty = if matches!(
            op,
            BinaryOp::LessThan
                | BinaryOp::LessThanEqual
                | BinaryOp::GreaterThan
                | BinaryOp::GreaterThanEqual
                | BinaryOp::Equal
                | BinaryOp::NotEqual
                | BinaryOp::LogicalAnd
                | BinaryOp::LogicalOr
        ) {
            Type::Bool
        } else {
            left_ty
        };

        Ok((result, result_ty))
    }

    /// 生成一元运算
    fn emit_unary_op(
        &mut self,
        op: UnaryOp,
        expr: &Expression,
    ) -> Result<(String, Type), LlvmError> {
        let (val, ty) = self.emit_expression(expr)?;
        let result = self.new_temp();
        let llvm_ty = self.llvm_type(&ty)?;

        let is_float = matches!(ty, Type::Float | Type::Double | Type::LongDouble);

        let instruction = match op {
            UnaryOp::Minus => {
                if is_float {
                    format!("{} = fneg {} {}", result, llvm_ty, val)
                } else {
                    format!("{} = sub {} 0, {}", result, llvm_ty, val)
                }
            }
            UnaryOp::Not => {
                format!("{} = xor i1 {}, 1", result, val)
            }
            UnaryOp::BitNot => {
                format!("{} = xor {} {}, -1", result, llvm_ty, val)
            }
            UnaryOp::PreIncrement => {
                // ++x: load, add 1, store, return new value
                // `val` is already the loaded value from emit_expression
                // We need the address to store back - look it up from the expression
                if let Expression::Variable(name) = expr {
                    let name = name.clone();
                    if let Some(ptr) = self.local_vars.get(&name).cloned() {
                        let ty = self
                            .local_var_types
                            .get(&name)
                            .cloned()
                            .unwrap_or(Type::Int);
                        let lt = self.llvm_type(&ty)?;
                        let is_fp = matches!(ty, Type::Float | Type::Double | Type::LongDouble);
                        let new_val = self.new_temp();
                        if is_fp {
                            self.emit_indent(2, &format!("{} = fadd {} {}, 1.0", new_val, lt, val));
                        } else {
                            self.emit_indent(2, &format!("{} = add {} {}, 1", new_val, lt, val));
                        }
                        self.emit_indent(2, &format!("store {} {}, ptr {}", lt, new_val, ptr));
                        return Ok((new_val, ty));
                    }
                }
                return Err(LlvmError::Unimplemented(
                    "PreIncrement on non-variable".to_string(),
                ));
            }
            UnaryOp::PreDecrement => {
                // --x: load, sub 1, store, return new value
                if let Expression::Variable(name) = expr {
                    let name = name.clone();
                    if let Some(ptr) = self.local_vars.get(&name).cloned() {
                        let ty = self
                            .local_var_types
                            .get(&name)
                            .cloned()
                            .unwrap_or(Type::Int);
                        let lt = self.llvm_type(&ty)?;
                        let is_fp = matches!(ty, Type::Float | Type::Double | Type::LongDouble);
                        let new_val = self.new_temp();
                        if is_fp {
                            self.emit_indent(2, &format!("{} = fsub {} {}, 1.0", new_val, lt, val));
                        } else {
                            self.emit_indent(2, &format!("{} = sub {} {}, 1", new_val, lt, val));
                        }
                        self.emit_indent(2, &format!("store {} {}, ptr {}", lt, new_val, ptr));
                        return Ok((new_val, ty));
                    }
                }
                return Err(LlvmError::Unimplemented(
                    "PreDecrement on non-variable".to_string(),
                ));
            }
            UnaryOp::PostIncrement => {
                // x++: load (old), add 1, store new, return old value
                if let Expression::Variable(name) = expr {
                    let name = name.clone();
                    if let Some(ptr) = self.local_vars.get(&name).cloned() {
                        let ty = self
                            .local_var_types
                            .get(&name)
                            .cloned()
                            .unwrap_or(Type::Int);
                        let lt = self.llvm_type(&ty)?;
                        let is_fp = matches!(ty, Type::Float | Type::Double | Type::LongDouble);
                        // val already holds the old value
                        let new_val = self.new_temp();
                        if is_fp {
                            self.emit_indent(2, &format!("{} = fadd {} {}, 1.0", new_val, lt, val));
                        } else {
                            self.emit_indent(2, &format!("{} = add {} {}, 1", new_val, lt, val));
                        }
                        self.emit_indent(2, &format!("store {} {}, ptr {}", lt, new_val, ptr));
                        return Ok((val, ty)); // return old value
                    }
                }
                return Err(LlvmError::Unimplemented(
                    "PostIncrement on non-variable".to_string(),
                ));
            }
            UnaryOp::PostDecrement => {
                // x--: load (old), sub 1, store new, return old value
                if let Expression::Variable(name) = expr {
                    let name = name.clone();
                    if let Some(ptr) = self.local_vars.get(&name).cloned() {
                        let ty = self
                            .local_var_types
                            .get(&name)
                            .cloned()
                            .unwrap_or(Type::Int);
                        let lt = self.llvm_type(&ty)?;
                        let is_fp = matches!(ty, Type::Float | Type::Double | Type::LongDouble);
                        let new_val = self.new_temp();
                        if is_fp {
                            self.emit_indent(2, &format!("{} = fsub {} {}, 1.0", new_val, lt, val));
                        } else {
                            self.emit_indent(2, &format!("{} = sub {} {}, 1", new_val, lt, val));
                        }
                        self.emit_indent(2, &format!("store {} {}, ptr {}", lt, new_val, ptr));
                        return Ok((val, ty)); // return old value
                    }
                }
                return Err(LlvmError::Unimplemented(
                    "PostDecrement on non-variable".to_string(),
                ));
            }
            UnaryOp::Plus => {
                return Ok((val, ty));
            }
            // References - just return the value since it's already a pointer
            UnaryOp::Reference => {
                return Ok((val, ty));
            }
            UnaryOp::MutableReference => {
                return Ok((val, ty));
            }
        };

        self.emit_indent(2, &instruction);
        Ok((result, ty))
    }

    /// 生成函数调用
    fn emit_call(
        &mut self,
        func: &Expression,
        args: &[Expression],
    ) -> Result<(String, Type), LlvmError> {
        let func_name = match func {
            Expression::Variable(name) => name.clone(),
            _ => {
                return Err(LlvmError::Unimplemented(
                    "Indirect function calls".to_string(),
                ))
            }
        };

        // 映射内置函数到标准库函数
        let llvm_func_name = match func_name.as_str() {
            "println" | "print" => "printf",
            "eprintln" | "eprintln!" => "printf",
            _ => func_name.as_str(),
        };

        // 评估参数
        let mut arg_values = Vec::new();
        let mut arg_types = Vec::new();
        for arg in args {
            let (val, ty) = self.emit_expression(arg)?;
            arg_values.push(val);
            arg_types.push(self.llvm_type(&ty)?);
        }

        // 确定返回类型
        let ret_type = self.infer_call_return_type(&func_name);
        let llvm_ret = self.llvm_type(&ret_type)?;

        let result = self.new_temp();

        // The runtime bit cast preserves all 64 bits, including NaN payloads.
        if func_name == "x_float_bits"
            && self.extern_decls.contains_key(&func_name)
            && arg_types.len() == 1
            && arg_types[0] == "double"
            && llvm_ret == "i64"
        {
            self.emit_indent(
                2,
                &format!("{result} = bitcast double {} to i64", arg_values[0]),
            );
            return Ok((result, ret_type));
        }

        // 构建参数列表
        let args_str: Vec<String> = arg_types
            .iter()
            .zip(arg_values.iter())
            .map(|(ty, val)| format!("{} {}", ty, val))
            .collect();

        if args_str.is_empty() {
            if llvm_ret == "void" {
                self.emit_indent(2, &format!("call {} @{}()", llvm_ret, llvm_func_name));
                return Ok(("".to_string(), ret_type));
            }
            self.emit_indent(
                2,
                &format!("{} = call {} @{}()", result, llvm_ret, llvm_func_name),
            );
        } else {
            if llvm_ret == "void" {
                self.emit_indent(
                    2,
                    &format!(
                        "call {} @{}({})",
                        llvm_ret,
                        llvm_func_name,
                        args_str.join(", ")
                    ),
                );
                return Ok(("".to_string(), ret_type));
            }
            self.emit_indent(
                2,
                &format!(
                    "{} = call {} @{}({})",
                    result,
                    llvm_ret,
                    llvm_func_name,
                    args_str.join(", ")
                ),
            );
        }

        Ok((result, ret_type))
    }

    /// 推断表达式类型（简化实现）
    fn infer_expr_type(&self, expr: &Expression) -> Type {
        match expr {
            Expression::Literal(lit) => match lit {
                Literal::Integer(_) => Type::Int,
                Literal::UnsignedInteger(_) => Type::Uint,
                Literal::Long(_) => Type::Long,
                Literal::UnsignedLong(_) => Type::Ulong,
                Literal::LongLong(_) => Type::LongLong,
                Literal::UnsignedLongLong(_) => Type::UlongLong,
                Literal::Float(_) => Type::Float,
                Literal::Double(_) => Type::Double,
                Literal::Char(_) => Type::Char,
                Literal::String(_) => Type::Pointer(Box::new(Type::Char)),
                Literal::Bool(_) => Type::Bool,
                Literal::NullPointer => Type::Pointer(Box::new(Type::Void)),
            },
            Expression::Binary(op, _, _) => {
                if matches!(
                    *op,
                    BinaryOp::LessThan
                        | BinaryOp::LessThanEqual
                        | BinaryOp::GreaterThan
                        | BinaryOp::GreaterThanEqual
                        | BinaryOp::Equal
                        | BinaryOp::NotEqual
                        | BinaryOp::LogicalAnd
                        | BinaryOp::LogicalOr
                ) {
                    Type::Bool
                } else {
                    Type::Int
                }
            }
            Expression::Cast(ty, _) => ty.clone(),
            Expression::SizeOf(_) | Expression::AlignOf(_) => Type::Ulong,
            Expression::Ternary(_, then_expr, _) => self.infer_expr_type(then_expr),
            _ => Type::Int,
        }
    }

    /// 推断函数返回类型（简化实现）。
    /// 对于 C 库函数（printf/puts 等），返回 CInt 以在 LLVM IR 中保留 i32 宽度。
    fn infer_call_return_type(&self, func_name: &str) -> Type {
        // Look up user-defined functions first.
        if let Some(ty) = self.fn_return_types.get(func_name) {
            return ty.clone();
        }
        match func_name {
            "printf" | "puts" => Type::CInt,
            "malloc" => Type::Pointer(Box::new(Type::Void)),
            "free" => Type::Void,
            "strlen" => Type::Ulong,
            // For unknown functions, default to i64 (X integer).
            _ => Type::Int,
        }
    }

    /// 获取类型大小（字节）
    fn type_size(&self, ty: &Type) -> u64 {
        match ty {
            Type::Bool => 1,
            Type::Char | Type::Schar | Type::Uchar => 1,
            Type::Short | Type::Ushort => 2,
            Type::Int | Type::Uint => 8,
            Type::CInt => 4,
            Type::Long | Type::Ulong | Type::LongLong | Type::UlongLong => 8,
            Type::Float => 4,
            Type::Double => 8,
            Type::LongDouble => 16,
            Type::Size | Type::Uintptr | Type::Ptrdiff | Type::Intptr => 8,
            Type::Pointer(_) => 8,
            Type::Array(inner, size) => {
                let inner_size = self.type_size(inner);
                inner_size * size.unwrap_or(1)
            }
            Type::Tuple(items) => items.iter().map(|item| self.type_size(item)).sum(),
            _ => 8,
        }
    }

    /// 获取类型对齐（字节）
    fn type_align(&self, ty: &Type) -> u64 {
        match ty {
            Type::Bool => 1,
            Type::Char | Type::Schar | Type::Uchar => 1,
            Type::Short | Type::Ushort => 2,
            Type::Int | Type::Uint => 8,
            Type::CInt => 4,
            Type::Long | Type::Ulong | Type::LongLong | Type::UlongLong => 8,
            Type::Float => 4,
            Type::Double => 8,
            Type::LongDouble => 16,
            Type::Pointer(_) => 8,
            Type::Tuple(items) => items
                .iter()
                .map(|item| self.type_align(item))
                .max()
                .unwrap_or(1),
            _ => 8,
        }
    }

    /// 生成全局变量
    fn emit_global(&mut self, global: &GlobalVar) {
        let ty = self
            .llvm_type(&global.type_)
            .unwrap_or_else(|_| "i32".to_string());
        let name = format!("@{}", global.name);
        // `stdin`/`stdout` are C library globals (FILE*): reference them
        // instead of defining our own (a local zeroinitializer would make
        // getline/fflush dereference null and segfault).
        if matches!(global.name.as_str(), "stdin" | "stdout") {
            self.emit(&format!("{} = external global {}", name, ty));
            return;
        }

        let mut decl = format!("{} = ", name);
        if global.is_static {
            decl.push_str("internal ");
        }
        decl.push_str("global ");

        if let Some(init) = &global.initializer {
            if let Expression::Literal(lit) = init {
                match lit {
                    Literal::Integer(n) => decl.push_str(&format!("i64 {}", n)),
                    Literal::Long(n) => decl.push_str(&format!("i64 {}", n)),
                    Literal::Double(n) => {
                        let bits = n.to_bits();
                        decl.push_str(&format!("double 0x{:016X}", bits));
                    }
                    Literal::Bool(b) => decl.push_str(&format!("i1 {}", if *b { 1 } else { 0 })),
                    Literal::String(s) => {
                        let str_name = self.get_or_create_string_constant(s);
                        let len = s.len() + 1;
                        decl.push_str(&format!("[{} x i8]* {}", len, str_name));
                    }
                    _ => decl.push_str(&format!("{} zeroinitializer", ty)),
                }
            } else {
                decl.push_str(&format!("{} zeroinitializer", ty));
            }
        } else {
            decl.push_str(&format!("{} zeroinitializer", ty));
        }

        self.emit(&decl);
    }

    /// 从 LIR 程序生成 LLVM IR
    pub fn generate_from_lir_program(&mut self, lir: &Program) -> Result<CodegenOutput, LlvmError> {
        // 重置状态
        self.output.clear();
        self.string_counter = 0;
        self.string_constants.clear();
        self.extern_decls.clear();
        self.fn_return_types.clear();
        // 收集用户定义函数和外部函数的返回类型
        for decl in &lir.declarations {
            match decl {
                Declaration::Function(f) => {
                    self.fn_return_types
                        .insert(f.name.clone(), f.return_type.clone());
                }
                Declaration::ExternFunction(ef) => {
                    self.fn_return_types
                        .insert(ef.name.clone(), ef.return_type.clone());
                }
                _ => {}
            }
        }

        // 生成模块头部
        self.emit_module_header();

        // 第一遍：收集字符串常量和外部函数声明
        for decl in &lir.declarations {
            match decl {
                Declaration::ExternFunction(extern_func) => {
                    self.emit_extern_function(
                        &extern_func.name,
                        &extern_func.return_type,
                        &extern_func.parameters,
                    );
                }
                Declaration::Global(global) => {
                    if let Some(Expression::Literal(Literal::String(s))) = &global.initializer {
                        self.get_or_create_string_constant(s);
                    }
                }
                Declaration::Struct(struct_def) => {
                    let fields: Vec<(String, Type)> = struct_def
                        .fields
                        .iter()
                        .map(|f| (f.name.clone(), f.type_.clone()))
                        .collect();
                    self.add_struct_def(struct_def.name.clone(), fields);
                }
                Declaration::Class(class_def) => {
                    // Class is like Struct but with an optional vtable pointer as first field
                    let mut fields: Vec<(String, Type)> = Vec::new();
                    if class_def.has_vtable {
                        // First field is a pointer to the vtable struct
                        fields.push((
                            "__vtable".to_string(),
                            Type::Pointer(Box::new(Type::Named(format!(
                                "vtable.{}",
                                class_def.name
                            )))),
                        ));
                    }
                    for f in &class_def.fields {
                        fields.push((f.name.clone(), f.type_.clone()));
                    }
                    self.add_struct_def(class_def.name.clone(), fields);
                }
                Declaration::Enum(enum_def) => {
                    // Enums are represented as i32 constants; we record them for
                    // documentation but the type itself is just i32.
                    // Register as a named type alias so Named("EnumName") resolves.
                    // We emit named constants in the second pass.
                    let _ = enum_def; // collected below
                }
                Declaration::Newtype(newtype_def) => {
                    // Newtype is a single-field wrapper struct
                    let inner_ty = newtype_def.type_.clone();
                    self.add_struct_def(
                        newtype_def.name.clone(),
                        vec![("__inner".to_string(), inner_ty)],
                    );
                }
                Declaration::VTable(vtable_def) => {
                    // VTable struct type: a struct of function pointers
                    let fields: Vec<(String, Type)> = vtable_def
                        .entries
                        .iter()
                        .map(|entry| {
                            let fn_ptr_ty = Type::FunctionPointer(
                                Box::new(entry.function_type.return_type.clone()),
                                entry.function_type.param_types.clone(),
                            );
                            (entry.method_name.clone(), fn_ptr_ty)
                        })
                        .collect();
                    self.add_struct_def(format!("vtable.{}", vtable_def.class_name), fields);
                }
                // These declarations don't produce types in the first pass
                Declaration::TypeAlias(_)
                | Declaration::Trait(_)
                | Declaration::Effect(_)
                | Declaration::Impl(_)
                | Declaration::Import(_)
                | Declaration::Function(_) => {}
            }
        }

        // 第二遍：生成代码
        self.emit_stdlib_decls();

        // 生成结构体定义
        self.emit_struct_defs();

        // 生成全局变量
        let has_globals = lir
            .declarations
            .iter()
            .any(|d| matches!(d, Declaration::Global(_)));
        if has_globals {
            self.emit("; Global variables");
            for decl in &lir.declarations {
                if let Declaration::Global(global) = decl {
                    self.emit_global(global);
                }
            }
            self.emit("");
        }

        // 生成函数（这可能会添加新的字符串常量）
        for decl in &lir.declarations {
            match decl {
                Declaration::Function(func) => {
                    self.emit_function(func)?;
                }
                Declaration::Enum(enum_def) => {
                    // Emit enum variants as named i64 constants (X Int is i64).
                    self.emit(&format!("; Enum {}", enum_def.name));
                    for (i, variant) in enum_def.variants.iter().enumerate() {
                        let val = variant.value.unwrap_or(i as i64);
                        self.emit(&format!(
                            "@{}.{} = private unnamed_addr constant i64 {}",
                            enum_def.name, variant.name, val
                        ));
                    }
                    self.emit("");
                }
                Declaration::VTable(vtable_def) => {
                    // Emit vtable as a global constant struct with function pointers
                    let struct_name = format!("vtable.{}", vtable_def.class_name);

                    let entries_str: Vec<String> = vtable_def
                        .entries
                        .iter()
                        .map(|entry| {
                            let ret_ty = self
                                .llvm_type(&entry.function_type.return_type)
                                .unwrap_or_else(|_| "i32".to_string());
                            let param_tys: Vec<String> = entry
                                .function_type
                                .param_types
                                .iter()
                                .map(|t| self.llvm_type(t).unwrap_or_else(|_| "ptr".to_string()))
                                .collect();
                            let _fn_ty = format!("{} ({})", ret_ty, param_tys.join(", "));
                            // Reference the method function by name: @ClassName.methodName
                            format!(
                                "{} ({})* @{}.{}",
                                ret_ty,
                                param_tys.join(", "),
                                vtable_def.class_name,
                                entry.method_name
                            )
                        })
                        .collect();

                    self.emit(&format!(
                        "@{} = private unnamed_addr constant %struct.{} {{ {} }}",
                        vtable_def.name,
                        struct_name,
                        entries_str.join(", ")
                    ));
                    self.emit("");
                }
                Declaration::TypeAlias(alias) => {
                    // Type aliases: register as a comment in the IR.
                    // LLVM doesn't have type aliases per se; the struct_defs or
                    // direct type usage handles resolution.
                    let target_ty = self
                        .llvm_type(&alias.type_)
                        .unwrap_or_else(|_| "ptr".to_string());
                    self.emit(&format!("; TypeAlias {} = {}", alias.name, target_ty));
                }
                Declaration::Trait(trait_def) => {
                    // Traits are resolved at compile time; no runtime representation needed
                    self.emit(&format!(
                        "; Trait {} (resolved at compile time)",
                        trait_def.name
                    ));
                }
                Declaration::Effect(effect_def) => {
                    // Effects are resolved at compile time via algebraic effect handlers
                    self.emit(&format!(
                        "; Effect {} (resolved at compile time)",
                        effect_def.name
                    ));
                }
                Declaration::Impl(impl_def) => {
                    // Impl blocks: methods are already emitted as standalone functions.
                    // Emit the methods that come with the impl.
                    self.emit(&format!(
                        "; Impl {} for {} (methods emitted as functions)",
                        impl_def.trait_name,
                        self.llvm_type(&impl_def.target_type)
                            .unwrap_or_else(|_| "?".to_string())
                    ));
                    for method in &impl_def.methods {
                        self.emit_function(method)?;
                    }
                }
                Declaration::Import(import) => {
                    // Imports are resolved at the module level before codegen
                    self.emit(&format!(
                        "; Import from {} (resolved before codegen)",
                        import.module_path
                    ));
                }
                // Already handled above or in first pass
                Declaration::Global(_)
                | Declaration::Struct(_)
                | Declaration::Class(_)
                | Declaration::Newtype(_)
                | Declaration::ExternFunction(_) => {}
            }
        }

        // 生成 main 函数包装器（如果没有）
        let has_main = lir
            .declarations
            .iter()
            .any(|d| matches!(d, Declaration::Function(f) if f.name == "main"));

        if !has_main {
            self.emit_main_wrapper();
        }

        // 生成字符串常量（在函数之后，以便捕获所有字符串）
        self.emit_string_constants();

        // 创建输出文件
        let output_file = OutputFile {
            path: PathBuf::from(format!("{}.ll", self.config.module_name)),
            content: self.output.as_bytes().to_vec(),
            file_type: FileType::LlvmIr,
        };

        Ok(CodegenOutput {
            files: vec![output_file],
            dependencies: vec![],
        })
    }

    /// 生成默认的 main 函数包装器
    fn emit_main_wrapper(&mut self) {
        self.emit("; Default main function");
        self.emit("define i32 @main() {");
        self.emit_indent(1, "entry:");
        self.emit_indent(2, "ret i32 0");
        self.emit("}");
    }
}

impl CodeGenerator for LlvmBackend {
    type Config = LlvmBackendConfig;
    type Error = LlvmError;

    fn new(config: Self::Config) -> Self {
        Self::new(config)
    }

    fn generate_from_lir(&mut self, lir: &Program) -> Result<CodegenOutput, Self::Error> {
        self.generate_from_lir_program(lir)
    }
}

// ============================================================================
// 单元测试
// ============================================================================

#[cfg(test)]
mod tests {
    use super::*;
    use x_lir::Parameter;

    #[test]
    fn test_llvm_type_mapping() {
        let backend = LlvmBackend::new(LlvmBackendConfig::default());

        assert_eq!(backend.llvm_type(&Type::Void).unwrap(), "void");
        assert_eq!(backend.llvm_type(&Type::Bool).unwrap(), "i1");
        assert_eq!(backend.llvm_type(&Type::Char).unwrap(), "i8");
        assert_eq!(backend.llvm_type(&Type::Int).unwrap(), "i64");
        assert_eq!(backend.llvm_type(&Type::Long).unwrap(), "i64");
        assert_eq!(backend.llvm_type(&Type::Float).unwrap(), "float");
        assert_eq!(backend.llvm_type(&Type::Double).unwrap(), "double");
        assert_eq!(
            backend
                .llvm_type(&Type::Pointer(Box::new(Type::Int)))
                .unwrap(),
            "ptr"
        );
    }

    #[test]
    fn test_simple_function() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let lir = Program {
            declarations: vec![Declaration::Function(Function {
                name: "add".to_string(),
                type_params: Vec::new(),
                return_type: Type::Int,
                parameters: vec![
                    Parameter {
                        name: "a".to_string(),
                        type_: Type::Int,
                    },
                    Parameter {
                        name: "b".to_string(),
                        type_: Type::Int,
                    },
                ],
                body: Block {
                    statements: vec![Statement::Return(Some(Expression::Binary(
                        BinaryOp::Add,
                        Box::new(Expression::Variable("a".to_string())),
                        Box::new(Expression::Variable("b".to_string())),
                    )))],
                },
                is_static: false,
                is_inline: false,
            })],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let output = result.unwrap();
        assert_eq!(output.files.len(), 1);
        assert_eq!(output.files[0].file_type, FileType::LlvmIr);

        let content = String::from_utf8(output.files[0].content.clone()).unwrap();
        assert!(content.contains("define i64 @add"));
        assert!(content.contains("add i64"));
    }

    #[test]
    fn test_main_function() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let lir = Program {
            declarations: vec![Declaration::Function(Function {
                name: "main".to_string(),
                type_params: Vec::new(),
                return_type: Type::Int,
                parameters: vec![],
                body: Block {
                    statements: vec![Statement::Return(Some(Expression::int(0)))],
                },
                is_static: false,
                is_inline: false,
            })],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("define i64 @main"));
        assert!(content.contains("ret i64 0"));
    }

    #[test]
    fn test_global_variable() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let lir = Program {
            declarations: vec![
                Declaration::Global(GlobalVar {
                    name: "counter".to_string(),
                    type_: Type::Int,
                    initializer: Some(Expression::int(42)),
                    is_static: false,
                    extern_abi: None,
                }),
                Declaration::Function(Function {
                    name: "main".to_string(),
                    type_params: Vec::new(),
                    return_type: Type::Int,
                    parameters: vec![],
                    body: Block {
                        statements: vec![Statement::Return(Some(Expression::int(0)))],
                    },
                    is_static: false,
                    is_inline: false,
                }),
            ],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("@counter"));
        assert!(content.contains("global i64 42"));
    }

    #[test]
    fn test_string_constant() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let lir = Program {
            declarations: vec![Declaration::Global(GlobalVar {
                name: "message".to_string(),
                type_: Type::Pointer(Box::new(Type::Char)),
                initializer: Some(Expression::string("Hello, World!")),
                is_static: false,
                extern_abi: None,
            })],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("@.str.0"));
        assert!(content.contains("Hello, World!"));
    }

    #[test]
    fn test_printf_call() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let message = Expression::string("Hello");
        let call = Expression::Call(
            Box::new(Expression::Variable("printf".to_string())),
            vec![message],
        );

        let lir = Program {
            declarations: vec![Declaration::Function(Function {
                name: "main".to_string(),
                type_params: Vec::new(),
                return_type: Type::Int,
                parameters: vec![],
                body: Block {
                    statements: vec![
                        Statement::Expression(call),
                        Statement::Return(Some(Expression::int(0))),
                    ],
                },
                is_static: false,
                is_inline: false,
            })],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("call i32 @printf"));
    }

    #[test]
    fn test_if_statement() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let lir = Program {
            declarations: vec![Declaration::Function(Function {
                name: "test_if".to_string(),
                type_params: Vec::new(),
                return_type: Type::Int,
                parameters: vec![],
                body: Block {
                    statements: vec![
                        Statement::Variable(
                            x_lir::Variable::new("x", Type::Int).init(Expression::int(10)),
                        ),
                        Statement::If(x_lir::IfStatement {
                            condition: Expression::Binary(
                                BinaryOp::GreaterThan,
                                Box::new(Expression::Variable("x".to_string())),
                                Box::new(Expression::int(5)),
                            ),
                            then_branch: Box::new(Statement::Return(Some(Expression::int(1)))),
                            else_branch: Some(Box::new(Statement::Return(Some(Expression::int(
                                0,
                            ))))),
                        }),
                    ],
                },
                is_static: false,
                is_inline: false,
            })],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("icmp sgt"));
        assert!(content.contains("br i1"));
    }

    #[test]
    fn test_while_loop() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let lir = Program {
            declarations: vec![Declaration::Function(Function {
                name: "count_down".to_string(),
                type_params: Vec::new(),
                return_type: Type::Int,
                parameters: vec![Parameter {
                    name: "n".to_string(),
                    type_: Type::Int,
                }],
                body: Block {
                    statements: vec![
                        Statement::While(x_lir::WhileStatement {
                            condition: Expression::Binary(
                                BinaryOp::GreaterThan,
                                Box::new(Expression::Variable("n".to_string())),
                                Box::new(Expression::int(0)),
                            ),
                            body: Box::new(Statement::Expression(Expression::Assign(
                                Box::new(Expression::Variable("n".to_string())),
                                Box::new(Expression::Binary(
                                    BinaryOp::Subtract,
                                    Box::new(Expression::Variable("n".to_string())),
                                    Box::new(Expression::int(1)),
                                )),
                            ))),
                        }),
                        Statement::Return(Some(Expression::Variable("n".to_string()))),
                    ],
                },
                is_static: false,
                is_inline: false,
            })],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("while.cond"));
        assert!(content.contains("while.body"));
    }

    #[test]
    fn test_ternary_expression() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let ternary = Expression::Ternary(
            Box::new(Expression::Binary(
                BinaryOp::GreaterThan,
                Box::new(Expression::int(5)),
                Box::new(Expression::int(3)),
            )),
            Box::new(Expression::int(1)),
            Box::new(Expression::int(0)),
        );

        let lir = Program {
            declarations: vec![Declaration::Function(Function {
                name: "test_ternary".to_string(),
                type_params: Vec::new(),
                return_type: Type::Int,
                parameters: vec![],
                body: Block {
                    statements: vec![Statement::Return(Some(ternary))],
                },
                is_static: false,
                is_inline: false,
            })],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("phi i64"));
    }

    #[test]
    fn test_float_operations() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let lir = Program {
            declarations: vec![Declaration::Function(Function {
                name: "float_add".to_string(),
                type_params: Vec::new(),
                return_type: Type::Double,
                parameters: vec![
                    Parameter {
                        name: "a".to_string(),
                        type_: Type::Double,
                    },
                    Parameter {
                        name: "b".to_string(),
                        type_: Type::Double,
                    },
                ],
                body: Block {
                    statements: vec![Statement::Return(Some(Expression::Binary(
                        BinaryOp::Add,
                        Box::new(Expression::Variable("a".to_string())),
                        Box::new(Expression::Variable("b".to_string())),
                    )))],
                },
                is_static: false,
                is_inline: false,
            })],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("fadd double"));
    }

    #[test]
    fn test_extern_function_decl() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());

        let lir = Program {
            declarations: vec![
                Declaration::ExternFunction(x_lir::ExternFunction {
                    name: "external_func".to_string(),
                    type_params: Vec::new(),
                    return_type: Type::Int,
                    parameters: vec![Type::Int, Type::Pointer(Box::new(Type::Char))],
                    abi: None,
                }),
                Declaration::Function(Function {
                    name: "main".to_string(),
                    type_params: Vec::new(),
                    return_type: Type::Int,
                    parameters: vec![],
                    body: Block {
                        statements: vec![Statement::Return(Some(Expression::int(0)))],
                    },
                    is_static: false,
                    is_inline: false,
                }),
            ],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("declare i64 @external_func"));
    }

    #[test]
    fn test_float_bits_emits_llvm_bitcast() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig::default());
        let name = "x_float_bits".to_string();
        let lir = Program {
            declarations: vec![
                Declaration::ExternFunction(x_lir::ExternFunction {
                    name: name.clone(),
                    type_params: vec![],
                    return_type: Type::Int,
                    parameters: vec![Type::Double],
                    abi: None,
                }),
                Declaration::Function(Function {
                    name: "as_bits".to_string(),
                    type_params: vec![],
                    return_type: Type::Int,
                    parameters: vec![Parameter {
                        name: "value".to_string(),
                        type_: Type::Double,
                    }],
                    body: Block {
                        statements: vec![Statement::Return(Some(Expression::Call(
                            Box::new(Expression::Variable(name)),
                            vec![Expression::Variable("value".to_string())],
                        )))],
                    },
                    is_static: false,
                    is_inline: false,
                }),
            ],
        };

        let output = backend.generate_from_lir(&lir).unwrap();
        let ir = std::str::from_utf8(&output.files[0].content).unwrap();
        assert!(ir.contains("bitcast double"), "{ir}");
        assert!(!ir.contains("call i64 @x_float_bits"), "{ir}");
    }

    #[test]
    fn test_module_header() {
        let mut backend = LlvmBackend::new(LlvmBackendConfig {
            module_name: "test_module".to_string(),
            target_triple: Some("x86_64-pc-linux-gnu".to_string()),
            ..Default::default()
        });

        let lir = Program {
            declarations: vec![],
        };

        let result = backend.generate_from_lir(&lir);
        assert!(result.is_ok());

        let content = String::from_utf8(result.unwrap().files[0].content.clone()).unwrap();
        assert!(content.contains("; ModuleID = 'test_module'"));
        assert!(content.contains("target triple = \"x86_64-pc-linux-gnu\""));
    }
}
