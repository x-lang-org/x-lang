//! XIR → x86_64 机器码发射器（M5 Native 后端消费 XIR 的第一步）
//!
//! 与 TS/Zig/LLVM XIR 发射器同子集、同 dispatch 形态，但直接产出
//! `MachineObject`（经既有 ELF/COFF 写出器成目标文件），不经 LIR。
//! 每个 SSA 值占一个栈槽（`[rbp+disp]`），`XValue` 为 40 字节带标签结构
//! （tag@0、int@8、float@16、bool@24、str@32）；块参数经 `structure_region`
//! 的槽位表解析，边赋值先写临时槽再落目标槽（并行 phi 语义）。
//!
//! 调用约定：SysV（Linux/macOS，ELF/Mach-O）与 Microsoft x64（Windows，
//! COFF）。跨类型适配与其它发射器一致：`XValue` ⇄ 标量经载荷槽读写，
//! 整型 ⇄ 浮点经 `cvtsi2sd`/`cvttsd2si`。函数返回 `XValue` 时按双 ABI
//! 的 sret 约定多取一个隐藏指针参数（自洽约定）；`XValue` 参数按指针传递。

use std::collections::{HashMap, HashSet};
use std::fmt;

use x_abi::{Arch, Os, TargetSpec};
use x_xir::{reloop_region, Block, BlockId, Context, Module, Operation, Type, TypeId, ValueId};

fn attr_symbol<'c>(context: &'c Context, op: &Operation, key: &str) -> Option<&'c str> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            if let x_xir::AttrValue::Symbol(sym) = value {
                return context.resolve(*sym);
            }
        }
    }
    None
}

use crate::arch::{TargetArch, X86Register};
use crate::encoding::{Condition, X86_64Encoder};
use crate::machine::{MachineObject, ObjReloc, ObjSymbol, RelKind, RelTarget, SecKind};

// ---------------------------------------------------------------------------
// 错误与配置
// ---------------------------------------------------------------------------

/// XIR 发射错误（子集外硬报错，绝不生成错误代码）。
#[derive(Debug)]
pub enum EmitError {
    /// 不支持的操作。
    UnsupportedOp(String),
    /// 不支持的被调函数（非内建、非模块内定义）。
    UnsupportedCallee(String),
    /// 操作数个数不足。
    OperandCount { op: String, expected: usize },
    /// 不支持的目标（非 x86_64 桌面 ABI）。
    UnsupportedTarget(String),
    /// 结构化失败。
    Structure(x_xir::StructureError),
    /// 目标文件写出失败。
    Write(String),
}

impl fmt::Display for EmitError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            EmitError::UnsupportedOp(op) => write!(f, "不支持的 XIR 操作: {op}"),
            EmitError::UnsupportedCallee(c) => write!(f, "不支持的被调函数: {c}"),
            EmitError::OperandCount { op, expected } => {
                write!(f, "操作 {op} 需要至少 {expected} 个操作数")
            }
            EmitError::UnsupportedTarget(t) => write!(f, "不支持的目标: {t}"),
            EmitError::Structure(e) => write!(f, "结构化控制流失败: {e}"),
            EmitError::Write(e) => write!(f, "目标文件写出失败: {e}"),
        }
    }
}

impl std::error::Error for EmitError {}

type Result<T> = std::result::Result<T, EmitError>;

impl From<x_xir::StructureError> for EmitError {
    fn from(e: x_xir::StructureError) -> Self {
        EmitError::Structure(e)
    }
}

/// 目标 ABI（由 `TargetSpec` 决定）。
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum NativeAbi {
    /// System V AMD64（Linux/macOS）。
    SysV,
    /// Microsoft x64（Windows）。
    Win64,
}

/// Native XIR 发射配置。
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct NativeXirConfig {
    /// 目标 ABI。
    pub abi: NativeAbi,
    /// 完整目标规格（写出 ELF/COFF/Mach-O 时用）。
    pub target: TargetSpec,
}

impl NativeXirConfig {
    /// 从 `TargetSpec` 构造；仅 x86_64 的 Linux/Windows/macOS 受支持。
    pub fn from_target(target: &TargetSpec) -> Result<Self> {
        if target.arch != Arch::X86_64 {
            return Err(EmitError::UnsupportedTarget(format!(
                "native XIR 发射器仅支持 x86_64，当前架构 {:?}",
                target.arch
            )));
        }
        let abi = match target.os {
            Os::Windows => NativeAbi::Win64,
            Os::Linux | Os::Macos => NativeAbi::SysV,
            Os::Wasi => {
                return Err(EmitError::UnsupportedTarget(
                    "wasm32-wasi 不走直出机器码路径".to_string(),
                ))
            }
        };
        Ok(Self {
            abi,
            target: *target,
        })
    }

    /// x86_64 Linux（SysV + ELF）。
    #[must_use]
    pub fn x86_64_linux() -> Self {
        Self::from_target(&TargetSpec::x86_64_linux()).unwrap_or_else(|_| Self {
            abi: NativeAbi::SysV,
            target: TargetSpec::x86_64_linux(),
        })
    }

    /// x86_64 Windows（Microsoft x64 + COFF）。
    #[must_use]
    pub fn x86_64_windows() -> Self {
        Self::from_target(&TargetSpec::x86_64_windows()).unwrap_or_else(|_| Self {
            abi: NativeAbi::Win64,
            target: TargetSpec::x86_64_windows(),
        })
    }
}

impl Default for NativeXirConfig {
    fn default() -> Self {
        Self::x86_64_linux()
    }
}

// ---------------------------------------------------------------------------
// 值分类与类型辅助（与其它 XIR 发射器同语义）
// ---------------------------------------------------------------------------

/// XValue 内存布局（40 字节）：tag@0(i32)、int@8、float@16、bool@24、str@32。
/// 单一来源为 `x_abi::WideValueLayout`（64 位目标），此处仅派生常量。
const XVALUE_LAYOUT: x_abi::WideValueLayout = x_abi::WideValueLayout::for_pointer_width(64);
const XVALUE_SIZE: i32 = XVALUE_LAYOUT.size as i32;
const XV_TAG: i32 = XVALUE_LAYOUT.tag as i32;
const XV_INT: i32 = XVALUE_LAYOUT.int as i32;
const XV_FLOAT: i32 = XVALUE_LAYOUT.float as i32;
const XV_BOOL: i32 = XVALUE_LAYOUT.bool as i32;
const XV_STR: i32 = XVALUE_LAYOUT.string as i32;
const TAG_INT: i64 = x_abi::WideValueLayout::tags()[0].1;
const TAG_FLOAT: i64 = x_abi::WideValueLayout::tags()[1].1;
const TAG_BOOL: i64 = x_abi::WideValueLayout::tags()[2].1;
const TAG_STR: i64 = x_abi::WideValueLayout::tags()[3].1;
const TAG_UNIT: i64 = x_abi::WideValueLayout::tags()[4].1;
/// 动态列表（载荷为 XList 头指针，见 `emit_helpers`）。
const TAG_LIST: i64 = x_abi::WideValueLayout::tags()[5].1;
/// 动态映射（载荷为 XMap 头指针）。
const TAG_MAP: i64 = x_abi::WideValueLayout::tags()[6].1;
/// 字符（int 载荷为码点；与 xrt `x_from_char` 一致。字符串索引须保留
/// Char 标签才能让 `x_as_int` 取码点、`x_as_str` 取字形）。
const TAG_CHAR: i64 = x_abi::WideValueLayout::tags()[7].1;
/// 聚合堆指针（int 载荷为声明 type_id，str 载荷为堆块指针；块首 8 字节亦为
/// type_id，与 int 载荷一致，便于 `__x_print_ptr` 双路读取）。
const TAG_PTR: i64 = x_abi::WideValueLayout::tags()[8].1;

/// 动态集合布局常量派生自 `x_abi::CollectionLayout::native()`（见 `x-abi`）：
/// 列表头 32B、映射头 24B、条目 80B（key@0 / val@40）、新列表初始容量 16、
/// 新映射初始容量 8，均派生自 `x-abi` 的 `CollectionLayout`。列表元素
/// 步长仍以 lea 链计算（5×8=40，等于 `WideValueLayout` 尺寸）；映射条目
/// 步长改用 `imul` 立即数（`map_entry_size`），改布局只需改 `x-abi`。
const COLLECTION_LAYOUT: x_abi::CollectionLayout = x_abi::CollectionLayout::native();
const LIST_HEADER_SIZE: i32 = COLLECTION_LAYOUT.list_header_size as i32;
const MAP_HEADER_SIZE: i32 = COLLECTION_LAYOUT.map_header_size as i32;
const MAP_ENTRY_KEY: i32 = COLLECTION_LAYOUT.map_entry_key as i32;
const MAP_ENTRY_VAL: i32 = COLLECTION_LAYOUT.map_entry_val as i32;
const MAP_ENTRY_SIZE: i32 = COLLECTION_LAYOUT.map_entry_size as i32;
const INITIAL_LIST_CAPACITY: i32 = COLLECTION_LAYOUT.initial_capacity as i32;
const MAP_INITIAL_CAPACITY: i32 = COLLECTION_LAYOUT.map_initial_capacity as i32;
/// 集合头字段偏移（助手内 len/cap/data|entries 读写；与 `x-abi` 同源）。
const LIST_LEN_OFF: i32 = COLLECTION_LAYOUT.list_header_len as i32;
const LIST_CAP_OFF: i32 = COLLECTION_LAYOUT.list_header_cap as i32;
const LIST_DATA_OFF: i32 = COLLECTION_LAYOUT.list_header_data as i32;
const MAP_LEN_OFF: i32 = COLLECTION_LAYOUT.map_header_len as i32;
const MAP_CAP_OFF: i32 = COLLECTION_LAYOUT.map_header_cap as i32;
const MAP_ENTRIES_OFF: i32 = COLLECTION_LAYOUT.map_header_entries as i32;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Class {
    Void,
    Bool,
    Int,
    Float,
    Str,
    XValue,
    /// `*struct T` 聚合堆指针（8 字节槽，指向 `x.rc.alloc` 堆块）。
    Ptr,
}

impl Class {
    fn slot_width(self) -> i32 {
        match self {
            Class::Void => 0,
            Class::XValue => XVALUE_SIZE,
            _ => 8,
        }
    }
}

fn type_of(context: &Context, value: ValueId) -> Option<Type> {
    context
        .value_type(value)
        .and_then(|ty| context.types.get(ty).cloned())
}

/// `*struct XValue` 是 MIR 列表/映射句柄的类型（XValue 按指针传递的约定），
/// 不是聚合堆指针——必须保持 XValue 类回退，否则 40B 句柄会被 8B 裸指针替代。
fn is_xvalue_ptr(context: &Context, inner: TypeId) -> bool {
    matches!(
        context.types.get(inner),
        Some(Type::Struct { name, .. }) if context.resolve(*name) == Some("XValue")
    )
}

fn classify(context: &Context, float_values: &HashSet<ValueId>, value: ValueId) -> Class {
    match type_of(context, value) {
        Some(Type::Unit) => Class::Void,
        Some(Type::Bool) => Class::Bool,
        Some(Type::Int(_)) => Class::Int,
        Some(Type::Float(_)) => Class::Float,
        Some(Type::Opaque(sym)) if context.resolve(sym) == Some("string") => Class::Str,
        Some(Type::Struct { .. }) => Class::XValue,
        // 仅 `*struct T`（T ≠ XValue）走裸堆指针类；其余指针保持既有回退（XValue 40B）。
        Some(Type::Pointer(inner))
            if matches!(context.types.get(inner), Some(Type::Struct { .. }))
                && !is_xvalue_ptr(context, inner) =>
        {
            Class::Ptr
        }
        _ => {
            if float_values.contains(&value) {
                Class::Float
            } else {
                Class::XValue
            }
        }
    }
}

fn is_float(context: &Context, float_values: &HashSet<ValueId>, value: ValueId) -> bool {
    float_values.contains(&value) || matches!(type_of(context, value), Some(Type::Float(64)))
}

fn attr_value<'c>(context: &Context, op: &'c Operation, key: &str) -> Option<&'c x_xir::AttrValue> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            return Some(value);
        }
    }
    None
}

/// 全局声明类型 → 值类（`x.core.global` 定义的 `type` 属性）。
fn decl_class(context: &Context, ty: &Type) -> Class {
    match ty {
        Type::Unit => Class::Void,
        Type::Bool => Class::Bool,
        Type::Int(_) => Class::Int,
        Type::Float(_) => Class::Float,
        Type::Opaque(sym) if context.resolve(*sym) == Some("string") => Class::Str,
        Type::Pointer(inner)
            if matches!(context.types.get(*inner), Some(Type::Struct { .. }))
                && !is_xvalue_ptr(context, *inner) =>
        {
            Class::Ptr
        }
        _ => Class::XValue,
    }
}

/// `x.core.struct` 模块声明的机器布局（`x.rc.alloc` 堆块布局；与 TS/Zig 发射器同语义）。
#[derive(Clone, Debug)]
struct NativeStructDecl {
    name: String,
    fields: Vec<NativeField>,
    variants: Vec<String>,
    size: i32,
}

/// 单个字段：名、8 对齐偏移、槽宽、存储类、声明类型（类字段递归打印定 type_id 用）。
#[derive(Clone, Debug)]
struct NativeField {
    name: String,
    offset: i32,
    width: i32,
    class: Class,
    ty: Type,
}

fn attr_string_array(context: &Context, op: &Operation, key: &str) -> Vec<String> {
    match attr_value(context, op, key) {
        Some(x_xir::AttrValue::StringArray(items)) => items.clone(),
        _ => Vec::new(),
    }
}

/// 字段槽宽：标量/指针 8，XValue 40，unit 0，嵌套值结构按已解析声明大小（未知回退 40）。
fn field_width(context: &Context, ty: &Type, decls: &[NativeStructDecl]) -> i32 {
    match ty {
        Type::Unit => 0,
        Type::Int(_) | Type::Float(_) | Type::Bool | Type::Pointer(_) | Type::Opaque(_) => 8,
        Type::Struct { name, .. } => {
            let resolved = context.resolve(*name).unwrap_or("");
            if resolved == "XValue" {
                XVALUE_SIZE
            } else {
                decls
                    .iter()
                    .find(|d| d.name == resolved)
                    .map(|d| d.size)
                    .unwrap_or(XVALUE_SIZE)
            }
        }
        _ => 8,
    }
}

fn field_class_of(context: &Context, ty: &Type) -> Class {
    match ty {
        Type::Unit => Class::Void,
        Type::Bool => Class::Bool,
        Type::Int(_) => Class::Int,
        Type::Float(_) => Class::Float,
        Type::Opaque(sym) if context.resolve(*sym) == Some("string") => Class::Str,
        Type::Opaque(_) => Class::Int,
        Type::Pointer(inner) if matches!(context.types.get(*inner), Some(Type::Struct { .. })) => {
            Class::Ptr
        }
        Type::Pointer(_) => Class::Int,
        Type::Struct { .. } => Class::XValue,
        _ => Class::Int,
    }
}

/// 解析一个 `x.core.struct` 模块 op；嵌套值结构大小按已解析声明回退（声明序遍历）。
fn parse_struct_decl(
    context: &Context,
    op: &Operation,
    decls: &[NativeStructDecl],
) -> Option<NativeStructDecl> {
    let name = attr_symbol(context, op, "name")?.to_string();
    let field_names = attr_string_array(context, op, "field_names");
    // `fields` 属性为 `Type(Tuple(field_tys))`（x-xir lower_struct 盖章）。
    let field_type_ids = match attr_value(context, op, "fields") {
        Some(x_xir::AttrValue::Type(tid)) => match context.types.get(*tid) {
            Some(Type::Tuple(ids)) => ids.clone(),
            _ => Vec::new(),
        },
        _ => Vec::new(),
    };
    let variants = attr_string_array(context, op, "variants");
    let mut fields = Vec::new();
    let mut offset: i32 = 0;
    for (i, &fid) in field_type_ids.iter().enumerate() {
        let ty = context.types.get(fid).cloned().unwrap_or(Type::Unit);
        let width = field_width(context, &ty, decls);
        offset = (offset + 7) & !7;
        let fname = field_names.get(i).cloned().unwrap_or_default();
        fields.push(NativeField {
            name: fname,
            offset,
            width,
            class: field_class_of(context, &ty),
            ty,
        });
        offset += width;
    }
    let size = (offset + 7) & !7;
    Some(NativeStructDecl {
        name,
        fields,
        variants,
        size,
    })
}

/// 收集函数内 `x.core.global` 引用：值 → 全局名（仅已声明模块全局）。
fn collect_global_refs(
    context: &Context,
    blocks: &[Block],
    decls: &HashMap<String, GlobalInfo>,
) -> HashMap<ValueId, String> {
    let mut refs: HashMap<ValueId, String> = HashMap::new();
    for block in blocks {
        for op in &block.ops {
            if context.resolve(op.name.dialect) == Some(x_xir::DIALECT_CORE)
                && context.resolve(op.name.op) == Some("global")
            {
                if let (Some(result), Some(name)) =
                    (op.results.first(), attr_symbol(context, op, "name"))
                {
                    if decls.contains_key(name) {
                        refs.insert(*result, name.to_string());
                    }
                }
            }
        }
    }
    refs
}

/// 有效类：全局引用以声明类为准（其 XIR 类型为 opaque-global，
/// `classify` 会误判为 XValue）；其余值走 `classify`。
fn eff_class_of(
    context: &Context,
    float_values: &HashSet<ValueId>,
    refs: &HashMap<ValueId, String>,
    decls: &HashMap<String, GlobalInfo>,
    value: ValueId,
) -> Class {
    match refs.get(&value).and_then(|name| decls.get(name)) {
        Some(info) => info.class,
        None => classify(context, float_values, value),
    }
}

fn fn_return_class(
    context: &Context,
    float_values: &HashSet<ValueId>,
    blocks: &[Block],
    refs: &HashMap<ValueId, String>,
    decls: &HashMap<String, GlobalInfo>,
) -> Class {
    for block in blocks {
        if let Some(term) = &block.terminator {
            if context.resolve(term.name.op) == Some("ret") {
                return term
                    .operands
                    .first()
                    .map(|&v| eff_class_of(context, float_values, refs, decls, v))
                    .unwrap_or(Class::Void);
            }
        }
    }
    Class::Void
}

/// 浮点值传播（与其它发射器相同的 fixpoint：种子=f64 类型，
/// 经算术/assign/已知数学 callee/边赋值传播）。
fn compute_float_values(
    context: &Context,
    blocks: &[Block],
    flow: &x_xir::StructuredFlow,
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
                if dialect != x_xir::DIALECT_CORE {
                    continue;
                }
                let operand_float = op.operands.iter().any(|o| floats.contains(o));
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
                    floats.insert(result);
                    changed = true;
                }
            }
        }
        for state in &flow.states {
            let edges: Vec<&x_xir::Edge> = match &state.transition {
                x_xir::Transition::Goto(edge) => vec![edge],
                x_xir::Transition::CondBranch {
                    then_edge,
                    else_edge,
                    ..
                } => vec![then_edge, else_edge],
                x_xir::Transition::Switch { cases, default, .. } => {
                    cases.iter().map(|(_, e)| e).chain([default]).collect()
                }
                x_xir::Transition::Return { .. } | x_xir::Transition::Unreachable => Vec::new(),
            };
            for edge in edges {
                for assignment in &edge.assignments {
                    if floats.contains(&assignment.value) {
                        if let Some(&arg) = slot_arg.get(&assignment.slot) {
                            if floats.insert(arg) {
                                changed = true;
                            }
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

// ---------------------------------------------------------------------------
// 模块级发射状态
// ---------------------------------------------------------------------------

/// 模块级可变全局（`x.core.global` 模块作用域定义）：.bss 偏移 + 声明类 + 字面量初值。
#[derive(Clone, Debug)]
struct GlobalInfo {
    offset: u64,
    class: Class,
    /// 声明类型（全局基址的字段布局解析备用：引用值本身类型为 opaque-global）。
    decl_ty: Type,
    init: Option<InitLit>,
}

/// 可静态初始化的字面量（进主包装初始化代码；缺省/Unit 为 .bss 零值）。
#[derive(Clone, Debug)]
enum InitLit {
    Int(i64),
    Bool(bool),
    Float(f64),
    Str(String),
}

struct Emitter<'c> {
    context: &'c mut Context,
    config: &'c NativeXirConfig,
    obj: MachineObject,
    enc: X86_64Encoder,
    labels: HashMap<String, u64>,
    fixups: Vec<(u64, String)>,
    rodata_index: HashMap<Vec<u8>, u64>,
    externs: HashSet<String>,
    defined: HashMap<String, (Vec<Class>, Class)>,
    /// 模块全局声明：名 → .bss 布局（`emit_machine_object` 入口登记）。
    globals: HashMap<String, GlobalInfo>,
    /// `x.core.struct` 声明表（模块序即 type_id 下标序；alloc/字段/打印布局源）。
    structs: Vec<NativeStructDecl>,
    /// rodata 偏移（标准格式串在 emit_object 入口预登记）。
    fmt_lld: u64,
    fmt_f1: u64,
    fmt_g: u64,
    fmt_s: u64,
    /// 无尾换行格式（集合元素递归打印与 `__x_as_str` 格式化用）。
    fmt_lld_nl: u64,
    fmt_f1_nl: u64,
    fmt_g_nl: u64,
    str_true: u64,
    str_false: u64,
    str_unit: u64,
    str_empty: u64,
    str_lb: u64,
    str_rb: u64,
    str_comma: u64,
    str_lbrace: u64,
    str_rbrace: u64,
    str_colon: u64,
    msg_div0: u64,
    msg_mod0: u64,
    msg_oom: u64,
    msg_unreach: u64,
}

impl<'c> Emitter<'c> {
    fn new(context: &'c mut Context, config: &'c NativeXirConfig) -> Self {
        Self {
            context,
            config,
            obj: MachineObject::default(),
            enc: X86_64Encoder::new(),
            labels: HashMap::new(),
            fixups: Vec::new(),
            rodata_index: HashMap::new(),
            externs: HashSet::new(),
            defined: HashMap::new(),
            globals: HashMap::new(),
            structs: Vec::new(),
            fmt_lld: 0,
            fmt_f1: 0,
            fmt_g: 0,
            fmt_s: 0,
            fmt_lld_nl: 0,
            fmt_f1_nl: 0,
            fmt_g_nl: 0,
            str_true: 0,
            str_false: 0,
            str_unit: 0,
            str_empty: 0,
            str_lb: 0,
            str_rb: 0,
            str_comma: 0,
            str_lbrace: 0,
            str_rbrace: 0,
            str_colon: 0,
            msg_div0: 0,
            msg_mod0: 0,
            msg_oom: 0,
            msg_unreach: 0,
        }
    }

    /// 登记 rodata 内容（去重），返回偏移。
    fn rodata_add(&mut self, bytes: &[u8]) -> u64 {
        if let Some(&off) = self.rodata_index.get(bytes) {
            return off;
        }
        let off = self.obj.rodata.len() as u64;
        self.obj.rodata.extend_from_slice(bytes);
        self.obj.rodata.push(0);
        self.rodata_index.insert(bytes.to_vec(), off);
        off
    }

    fn rodata_str(&mut self, text: &str) -> u64 {
        self.rodata_add(text.as_bytes())
    }

    /// 发射一条指令（编码器逐条清空重用，文本流归 `obj.text` 所有）。
    fn ins(&mut self, emit: impl FnOnce(&mut X86_64Encoder)) {
        self.enc.clear();
        emit(&mut self.enc);
        let bytes = self.enc.result().to_vec();
        self.obj.text.extend_from_slice(&bytes);
    }

    fn here(&self) -> u64 {
        self.obj.text.len() as u64
    }

    fn define_label(&mut self, name: &str) {
        self.labels.insert(name.to_string(), self.here());
    }

    /// 发射 `jmp label`（rel32 待回填）。
    fn jmp_label(&mut self, label: &str) {
        self.ins(|e| {
            e.jmp_rel32(0);
        });
        self.fixups.push((self.here() - 4, label.to_string()));
    }

    /// 发射 `jcc cond, label`。
    fn jcc_label(&mut self, cond: Condition, label: &str) {
        self.ins(|e| {
            e.jcc(cond, 0);
        });
        self.fixups.push((self.here() - 4, label.to_string()));
    }

    /// 发射裸 `jp label`（Condition 枚举无 P/N/O 之外的奇偶位变体）。
    fn jp_label(&mut self, label: &str) {
        self.ins(|e| {
            e.emit_byte(0x0F);
            e.emit_byte(0x8A);
            e.emit_dword(0);
        });
        self.fixups.push((self.here() - 4, label.to_string()));
    }

    /// 发射 `call label`（模块内标签）。
    fn call_label(&mut self, label: &str) {
        self.ins(|e| {
            e.call_rel32(0);
        });
        self.fixups.push((self.here() - 4, label.to_string()));
    }

    /// 发射 `call extern`（PLT32 重定位）。
    fn call_extern(&mut self, name: &str) {
        if self.externs.insert(name.to_string()) {
            self.obj.symbols.push(ObjSymbol {
                name: name.to_string(),
                section: None,
                value: 0,
                size: 0,
                is_func: true,
                is_global: true,
            });
        }
        self.ins(|e| {
            e.call_rel32(0);
        });
        self.obj.relocations.push(ObjReloc {
            offset: self.here() - 4,
            target: RelTarget::Symbol(name.to_string()),
            kind: RelKind::Plt32,
            addend: -4,
        });
    }

    /// 发射 `lea reg, [rip + rodata_off]`（PC32 重定位）。
    fn lea_rodata(&mut self, reg: X86Register, off: u64) {
        self.ins(|e| {
            e.lea_reg_rip(reg, 0);
        });
        self.obj.relocations.push(ObjReloc {
            offset: self.here() - 4,
            target: RelTarget::Section(SecKind::Rodata),
            kind: RelKind::Pc32,
            addend: off as i64 - 4,
        });
    }

    /// 发射 `lea reg, [rip + bss_off]`（PC32 重定位；模块全局）。
    fn lea_bss(&mut self, reg: X86Register, off: u64) {
        self.ins(|e| {
            e.lea_reg_rip(reg, 0);
        });
        self.obj.relocations.push(ObjReloc {
            offset: self.here() - 4,
            target: RelTarget::Section(SecKind::Bss),
            kind: RelKind::Pc32,
            addend: off as i64 - 4,
        });
    }

    /// 发射 `mov reg, [rip + symbol]`（PC32 重定位；SysV 的 `stderr` 变量）。
    fn mov_load_symbol(&mut self, reg: X86Register, name: &str) {
        if !self.obj.symbols.iter().any(|s| s.name == name) {
            self.obj.symbols.push(ObjSymbol {
                name: name.to_string(),
                section: None,
                value: 0,
                size: 0,
                is_func: false,
                is_global: true,
            });
        }
        let (num, _) = X86_64Encoder::reg_number(reg);
        let rex = 0x48u8 | if num >= 8 { 0x05 } else { 0 };
        let modrm = ((num & 0x07) << 3) | 0x05;
        self.ins(|e| {
            e.emit_byte(rex);
            e.emit_byte(0x8B);
            e.emit_byte(modrm);
            e.emit_dword(0);
        });
        self.obj.relocations.push(ObjReloc {
            offset: self.here() - 4,
            target: RelTarget::Symbol(name.to_string()),
            kind: RelKind::Pc32,
            addend: -4,
        });
    }

    /// 回填内部 fixup（相对位移 = 目标 − (字段位置 + 4)）。
    fn apply_fixups(&mut self) -> Result<()> {
        for (field, label) in &self.fixups {
            let target = self
                .labels
                .get(label)
                .ok_or_else(|| EmitError::Write(format!("内部标签未定义: {label}")))?;
            let disp = *target as i64 - (*field as i64 + 4);
            let at = *field as usize;
            self.obj.text[at..at + 4].copy_from_slice(&(disp as i32).to_le_bytes());
        }
        Ok(())
    }
}

// ---------------------------------------------------------------------------
// 函数级发射
// ---------------------------------------------------------------------------

const SYSV_INT_REGS: [X86Register; 6] = [
    X86Register::Rdi,
    X86Register::Rsi,
    X86Register::Rdx,
    X86Register::Rcx,
    X86Register::R8,
    X86Register::R9,
];
const WIN64_INT_REGS: [X86Register; 4] = [
    X86Register::Rcx,
    X86Register::Rdx,
    X86Register::R8,
    X86Register::R9,
];

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Payload {
    Int,
    Float,
    Bool,
    Str,
    Unit,
}

struct FnEmitter<'m, 'c> {
    em: &'m mut Emitter<'c>,
    slots: HashMap<ValueId, i32>,
    classes: HashMap<ValueId, Class>,
    /// 函数内全局引用：值 → (全局名, 声明类)。
    globals: HashMap<ValueId, (String, Class)>,
    float_values: HashSet<ValueId>,
    ret_class: Class,
    fn_label: String,
    state_disp: i32,
    temps: Vec<i32>,
    scratch_xv: i32,
    sret_temp: i32,
    ptr_a: i32,
    ptr_b: i32,
    /// sret 指针独立栈槽（XValue 返回时；与 params[0] 内容槽分离：首参为 XValue 时
    /// 解引用落地会覆盖 params[0] 槽，指针须另存）。
    sret_ptr_disp: i32,
    label_seq: u32,
}

impl<'m, 'c> FnEmitter<'m, 'c> {
    fn abi(&self) -> NativeAbi {
        self.em.config.abi
    }

    fn arg0(&self) -> X86Register {
        match self.abi() {
            NativeAbi::SysV => X86Register::Rdi,
            NativeAbi::Win64 => X86Register::Rcx,
        }
    }

    fn arg1(&self) -> X86Register {
        match self.abi() {
            NativeAbi::SysV => X86Register::Rsi,
            NativeAbi::Win64 => X86Register::Rdx,
        }
    }

    fn arg2(&self) -> X86Register {
        match self.abi() {
            NativeAbi::SysV => X86Register::Rdx,
            NativeAbi::Win64 => X86Register::R8,
        }
    }

    fn fresh(&mut self, kind: &str) -> String {
        self.label_seq += 1;
        format!("{}.{}{}", self.fn_label, kind, self.label_seq)
    }

    /// 有效类：全局引用以声明类为准，其余走 `classify`。
    fn eff_class(&self, value: ValueId) -> Class {
        match self.globals.get(&value) {
            Some((_, c)) => *c,
            None => classify(self.em.context, &self.float_values, value),
        }
    }

    fn class(&mut self, value: ValueId) -> Class {
        if let Some(&c) = self.classes.get(&value) {
            return c;
        }
        let c = self.eff_class(value);
        self.classes.insert(value, c);
        c
    }

    fn disp(&self, value: ValueId) -> Result<i32> {
        self.slots
            .get(&value)
            .copied()
            .ok_or_else(|| EmitError::Write(format!("值 {} 无栈槽", value.raw())))
    }

    fn ins(&mut self, emit: impl FnOnce(&mut X86_64Encoder)) {
        self.em.ins(emit);
    }

    // -- 基本读写 -----------------------------------------------------------

    /// 把值作为整数装入寄存器：Int/Bool/Str 直读槽，Float 截断，XValue 取 int 载荷。
    fn load_int(&mut self, value: ValueId, reg: X86Register) -> Result<()> {
        let class = self.class(value);
        let disp = self.disp(value)?;
        match class {
            Class::Float => {
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rbp, disp);
                    e.cvttsd2si(reg, 0);
                });
            }
            Class::XValue => {
                self.ins(|e| {
                    e.mov_reg_mem(reg, X86Register::Rbp, disp + XV_INT);
                });
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(reg, X86Register::Rbp, disp);
                });
            }
        }
        Ok(())
    }

    /// 把值作为 f64 装入 xmm：Float 直读，Int/Bool 转换，XValue 取 float 载荷。
    fn load_float(&mut self, value: ValueId, xmm: u8) -> Result<()> {
        let class = self.class(value);
        let disp = self.disp(value)?;
        match class {
            Class::Float => {
                self.ins(|e| {
                    e.movsd_xmm_mem(xmm, X86Register::Rbp, disp);
                });
            }
            Class::XValue => {
                self.ins(|e| {
                    e.movsd_xmm_mem(xmm, X86Register::Rbp, disp + XV_FLOAT);
                });
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, disp);
                    e.cvtsi2sd(xmm, X86Register::Rax);
                });
            }
        }
        Ok(())
    }

    /// 把值作为字符串指针装入寄存器。
    fn load_str(&mut self, value: ValueId, reg: X86Register) -> Result<()> {
        let class = self.class(value);
        let disp = self.disp(value)?;
        match class {
            Class::XValue => {
                self.ins(|e| {
                    e.mov_reg_mem(reg, X86Register::Rbp, disp + XV_STR);
                });
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(reg, X86Register::Rbp, disp);
                });
            }
        }
        Ok(())
    }

    fn store_int(&mut self, value: ValueId, reg: X86Register) -> Result<()> {
        let disp = self.disp(value)?;
        self.ins(|e| {
            e.mov_mem_reg(X86Register::Rbp, disp, reg);
        });
        Ok(())
    }

    fn store_float(&mut self, value: ValueId, xmm: u8) -> Result<()> {
        let disp = self.disp(value)?;
        self.ins(|e| {
            e.movsd_mem_xmm(X86Register::Rbp, disp, xmm);
        });
        Ok(())
    }

    /// 按类的宽度从源槽拷到目标 disp（XValue 40 字节逐 qword）。
    fn copy_slot_to(&mut self, src_disp: i32, dst_disp: i32, class: Class) {
        match class {
            Class::Void => {}
            Class::Float => {
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rbp, src_disp);
                    e.movsd_mem_xmm(X86Register::Rbp, dst_disp, 0);
                });
            }
            Class::XValue => {
                for off in [0, 8, 16, 24, 32] {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp + off);
                        e.mov_mem_reg(X86Register::Rbp, dst_disp + off, X86Register::Rax);
                    });
                }
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
        }
    }

    fn copy_value(&mut self, value: ValueId, dst_disp: i32) -> Result<()> {
        let class = self.class(value);
        let src = self.disp(value)?;
        self.copy_slot_to(src, dst_disp, class);
        Ok(())
    }

    fn copy_to_value(&mut self, src_disp: i32, value: ValueId) -> Result<()> {
        let class = self.class(value);
        let dst = self.disp(value)?;
        self.copy_slot_to(src_disp, dst, class);
        Ok(())
    }

    /// 在 disp 处构造 XValue：载荷已在 rax（Int/Bool/Str）或 xmm0（Float）。
    fn build_xvalue_at(&mut self, disp: i32, payload: Payload) {
        let (tag, payload_off, float_payload) = match payload {
            Payload::Int => (TAG_INT, XV_INT, false),
            Payload::Float => (TAG_FLOAT, XV_FLOAT, true),
            Payload::Bool => (TAG_BOOL, XV_BOOL, false),
            Payload::Str => (TAG_STR, XV_STR, false),
            Payload::Unit => (TAG_UNIT, -1, false),
        };
        self.ins(|e| {
            e.xor_reg_reg(X86Register::Rcx, X86Register::Rcx);
        });
        for off in [XV_INT, XV_FLOAT, XV_BOOL, XV_STR] {
            if off == payload_off {
                if float_payload {
                    self.ins(|e| {
                        e.movsd_mem_xmm(X86Register::Rbp, disp + off, 0);
                    });
                } else {
                    self.ins(|e| {
                        e.mov_mem_reg(X86Register::Rbp, disp + off, X86Register::Rax);
                    });
                }
            } else {
                self.ins(|e| {
                    e.mov_mem_reg(X86Register::Rbp, disp + off, X86Register::Rcx);
                });
            }
        }
        self.ins(|e| {
            e.mov_reg_imm32(X86Register::Eax, tag as i32);
            e.mov_mem_reg(X86Register::Rbp, disp + XV_TAG, X86Register::Rax);
        });
    }

    /// 类型 → 声明表下标（`struct T` / `*struct T` 解包后按名匹配）。
    fn decl_index_of(&self, ty: &Type) -> Option<usize> {
        let ctx: &Context = self.em.context;
        let name = match ty {
            Type::Pointer(inner) => match ctx.types.get(*inner) {
                Some(Type::Struct { name, .. }) => ctx.resolve(*name)?,
                _ => return None,
            },
            Type::Struct { name, .. } => ctx.resolve(*name)?,
            _ => return None,
        };
        self.em.structs.iter().position(|d| d.name == name)
    }

    /// 基址值 → (声明下标, 声明克隆)：先按值类型 `*struct T`/`struct T`，
    /// 回退全局引用声明类型（引用本身类型为 opaque-global）。
    fn base_decl(&self, base: ValueId) -> Result<(usize, NativeStructDecl)> {
        let ctx: &Context = self.em.context;
        let mut ty = type_of(ctx, base);
        let needs_fallback = match &ty {
            Some(t) => self.decl_index_of(t).is_none(),
            None => true,
        };
        if needs_fallback {
            if let Some((gname, _)) = self.globals.get(&base) {
                if let Some(info) = self.em.globals.get(gname) {
                    ty = Some(info.decl_ty.clone());
                }
            }
        }
        let ty = ty
            .ok_or_else(|| EmitError::UnsupportedOp("field access on non-aggregate".to_string()))?;
        let idx = self.decl_index_of(&ty).ok_or_else(|| {
            EmitError::UnsupportedOp("field access on undeclared struct".to_string())
        })?;
        Ok((idx, self.em.structs[idx].clone()))
    }

    /// 指针值的声明 type_id（装箱 TAG_PTR 用；不可解析为 0）。
    fn ptr_type_id(&self, value: ValueId) -> i64 {
        self.base_decl(value).map_or(0, |(i, _)| i as i64)
    }

    /// 基址指针装入寄存器（Ptr 直读槽；XValue 取 str 载荷）。
    fn load_base_ptr(&mut self, base: ValueId, reg: X86Register) -> Result<()> {
        let class = self.class(base);
        let disp = self.disp(base)?;
        match class {
            Class::XValue => {
                self.ins(|e| {
                    e.mov_reg_mem(reg, X86Register::Rbp, disp + XV_STR);
                });
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(reg, X86Register::Rbp, disp);
                });
            }
        }
        Ok(())
    }

    /// 在 disp 处构造 TAG_PTR XValue：rax 已持堆指针（其余载荷清零，int 载荷为 type_id）。
    fn build_ptr_xvalue_at(&mut self, disp: i32, type_id: i64) {
        self.ins(|e| {
            e.mov_mem_reg(X86Register::Rbp, disp + XV_STR, X86Register::Rax);
            e.xor_reg_reg(X86Register::Rcx, X86Register::Rcx);
            e.mov_mem_reg(X86Register::Rbp, disp + XV_FLOAT, X86Register::Rcx);
            e.mov_mem_reg(X86Register::Rbp, disp + XV_BOOL, X86Register::Rcx);
            e.mov_reg_imm32(X86Register::Eax, type_id as i32);
            e.mov_mem_reg(X86Register::Rbp, disp + XV_INT, X86Register::Rax);
            e.mov_reg_imm32(X86Register::Eax, TAG_PTR as i32);
            e.mov_mem_reg(X86Register::Rbp, disp + XV_TAG, X86Register::Rax);
        });
    }

    /// 把任意值物化为 scratch XValue（已是 XValue 则拷贝）。
    fn materialize_xvalue(&mut self, value: ValueId) -> Result<()> {
        let class = self.class(value);
        let scratch = self.scratch_xv;
        match class {
            Class::XValue => {
                let src = self.disp(value)?;
                self.copy_slot_to(src, scratch, Class::XValue);
            }
            Class::Float => {
                self.load_float(value, 0)?;
                self.build_xvalue_at(scratch, Payload::Float);
            }
            Class::Int => {
                self.load_int(value, X86Register::Rax)?;
                self.build_xvalue_at(scratch, Payload::Int);
            }
            Class::Bool => {
                self.load_int(value, X86Register::Rax)?;
                self.build_xvalue_at(scratch, Payload::Bool);
            }
            Class::Str => {
                self.load_str(value, X86Register::Rax)?;
                self.build_xvalue_at(scratch, Payload::Str);
            }
            Class::Ptr => {
                self.load_int(value, X86Register::Rax)?;
                let tid = self.ptr_type_id(value);
                self.build_ptr_xvalue_at(scratch, tid);
            }
            Class::Void => {
                self.build_xvalue_at(scratch, Payload::Unit);
            }
        }
        Ok(())
    }

    /// `__x_fail(msg)`：msg_rodata 偏移。
    fn fail_call(&mut self, msg_off: u64) {
        let a0 = self.arg0();
        self.em.lea_rodata(a0, msg_off);
        self.em.call_label("__x_fail");
    }

    /// 把 rax 归一化为 bool（0/1）就地写回 rax（mov 不扰动标志）。
    fn bool_normalize_rax(&mut self) {
        self.ins(|e| {
            e.test_reg_reg(X86Register::Rax, X86Register::Rax);
            e.mov_reg_imm32(X86Register::Ecx, 0);
            e.setcc(Condition::NE, X86Register::Cl);
            e.mov_reg_reg(X86Register::Rax, X86Register::Rcx);
        });
    }

    /// 把 SSA 值按目标类写入目标栈槽（调用边界适配）。
    fn convert_to_slot(&mut self, value: ValueId, to: Class, dst_disp: i32) -> Result<()> {
        if to == Class::Void {
            return Ok(());
        }
        let from = self.class(value);
        if to == Class::XValue {
            if from == Class::XValue {
                let src = self.disp(value)?;
                self.copy_slot_to(src, dst_disp, Class::XValue);
            } else {
                match from {
                    Class::Float => {
                        self.load_float(value, 0)?;
                        self.build_xvalue_at(dst_disp, Payload::Float);
                    }
                    Class::Int => {
                        self.load_int(value, X86Register::Rax)?;
                        self.build_xvalue_at(dst_disp, Payload::Int);
                    }
                    Class::Bool => {
                        self.load_int(value, X86Register::Rax)?;
                        self.build_xvalue_at(dst_disp, Payload::Bool);
                    }
                    Class::Str => {
                        self.load_str(value, X86Register::Rax)?;
                        self.build_xvalue_at(dst_disp, Payload::Str);
                    }
                    Class::Void => {
                        self.build_xvalue_at(dst_disp, Payload::Unit);
                    }
                    Class::Ptr => {
                        self.load_int(value, X86Register::Rax)?;
                        let tid = self.ptr_type_id(value);
                        self.build_ptr_xvalue_at(dst_disp, tid);
                    }
                    Class::XValue => {
                        // 已由上方分支处理（from==XValue 时直拷），此处不会到达。
                        let src = self.disp(value)?;
                        self.copy_slot_to(src, dst_disp, Class::XValue);
                    }
                }
            }
            return Ok(());
        }
        match (from, to) {
            (Class::XValue, Class::Float) => {
                let src = self.disp(value)?;
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rbp, src + XV_FLOAT);
                    e.movsd_mem_xmm(X86Register::Rbp, dst_disp, 0);
                });
            }
            (Class::XValue, Class::Int) => {
                let src = self.disp(value)?;
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src + XV_INT);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (Class::XValue, Class::Bool) => {
                let src = self.disp(value)?;
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src + XV_BOOL);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (Class::XValue, Class::Str) => {
                let src = self.disp(value)?;
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src + XV_STR);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (Class::XValue, Class::Ptr) => {
                let src = self.disp(value)?;
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src + XV_STR);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (_, Class::Float) => {
                self.load_float(value, 0)?;
                self.ins(|e| {
                    e.movsd_mem_xmm(X86Register::Rbp, dst_disp, 0);
                });
            }
            (Class::Float, Class::Int) | (Class::Float, Class::Str) => {
                self.load_int(value, X86Register::Rax)?;
                self.ins(|e| {
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (Class::Float, Class::Bool) => {
                self.load_float(value, 0)?;
                self.ins(|e| {
                    e.cvttsd2si(X86Register::Rax, 0);
                });
                self.bool_normalize_rax();
                self.ins(|e| {
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (_, Class::Bool) => {
                self.load_int(value, X86Register::Rax)?;
                self.bool_normalize_rax();
                self.ins(|e| {
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            _ => {
                // Int/Bool/Str 之间直拷。
                self.load_int(value, X86Register::Rax)?;
                self.ins(|e| {
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
        }
        Ok(())
    }
}

impl<'m, 'c> FnEmitter<'m, 'c> {
    fn operands2(&self, op: &Operation) -> Result<(ValueId, ValueId)> {
        if op.operands.len() < 2 {
            return Err(EmitError::OperandCount {
                op: format!("x.core.{}", self.op_name(op)),
                expected: 2,
            });
        }
        Ok((op.operands[0], op.operands[1]))
    }

    fn op_name(&self, op: &Operation) -> String {
        self.em
            .context
            .resolve(op.name.op)
            .unwrap_or("")
            .to_string()
    }

    fn result_value(&self, op: &Operation) -> Result<ValueId> {
        op.results
            .first()
            .copied()
            .ok_or_else(|| EmitError::OperandCount {
                op: format!("x.core.{}", self.op_name(op)),
                expected: 1,
            })
    }

    /// disp-based 类间转换（字段读用）：src_disp 处已按 `from` 类存放，写入 dst_disp 的 `to` 类槽。
    /// `ptr_tid` 仅 from==Ptr 且 to==XValue 时用于 TAG_PTR 装箱。
    fn convert_disp_to_slot(
        &mut self,
        src_disp: i32,
        from: Class,
        to: Class,
        dst_disp: i32,
        ptr_tid: i64,
    ) {
        if to == Class::Void {
            return;
        }
        if to == Class::XValue {
            match from {
                Class::XValue => self.copy_slot_to(src_disp, dst_disp, Class::XValue),
                Class::Float => {
                    self.ins(|e| {
                        e.movsd_xmm_mem(0, X86Register::Rbp, src_disp);
                    });
                    self.build_xvalue_at(dst_disp, Payload::Float);
                }
                Class::Int => {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp);
                    });
                    self.build_xvalue_at(dst_disp, Payload::Int);
                }
                Class::Bool => {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp);
                    });
                    self.build_xvalue_at(dst_disp, Payload::Bool);
                }
                Class::Str => {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp);
                    });
                    self.build_xvalue_at(dst_disp, Payload::Str);
                }
                Class::Ptr => {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp);
                    });
                    self.build_ptr_xvalue_at(dst_disp, ptr_tid);
                }
                Class::Void => self.build_xvalue_at(dst_disp, Payload::Unit),
            }
            return;
        }
        match (from, to) {
            (Class::XValue, Class::Float) => {
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rbp, src_disp + XV_FLOAT);
                    e.movsd_mem_xmm(X86Register::Rbp, dst_disp, 0);
                });
            }
            (Class::XValue, Class::Int) => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp + XV_INT);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (Class::XValue, Class::Bool) => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp + XV_BOOL);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (Class::XValue, Class::Str) | (Class::XValue, Class::Ptr) => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp + XV_STR);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (_, Class::Float) => {
                if from == Class::Float {
                    self.ins(|e| {
                        e.movsd_xmm_mem(0, X86Register::Rbp, src_disp);
                        e.movsd_mem_xmm(X86Register::Rbp, dst_disp, 0);
                    });
                } else {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp);
                        e.cvtsi2sd(0, X86Register::Rax);
                        e.movsd_mem_xmm(X86Register::Rbp, dst_disp, 0);
                    });
                }
            }
            (Class::Float, Class::Int)
            | (Class::Float, Class::Str)
            | (Class::Float, Class::Ptr) => {
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rbp, src_disp);
                    e.cvttsd2si(X86Register::Rax, 0);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (Class::Float, Class::Bool) => {
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rbp, src_disp);
                    e.cvttsd2si(X86Register::Rax, 0);
                });
                self.bool_normalize_rax();
                self.ins(|e| {
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            (_, Class::Bool) => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp);
                });
                self.bool_normalize_rax();
                self.ins(|e| {
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp);
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
            }
        }
    }

    /// `x.rc.alloc {type = *struct T, size = N}`：malloc + memset 零填充；
    /// 块首 8 字节写 type_id（与 TAG_PTR 装箱 int 载荷一致），结果以 Ptr 类存槽。
    fn emit_alloc(&mut self, op: &Operation) -> Result<()> {
        let dst = self.result_value(op)?;
        if self.class(dst) == Class::Void {
            return Ok(());
        }
        let tid = match attr_value(self.em.context, op, "type") {
            Some(x_xir::AttrValue::Type(id)) => {
                let idx = self
                    .em
                    .context
                    .types
                    .get(*id)
                    .and_then(|ty| self.decl_index_of(ty))
                    .unwrap_or(0);
                idx as i64
            }
            _ => 0,
        };
        let size = self
            .em
            .structs
            .get(tid as usize)
            .map(|d| d.size)
            .unwrap_or(8);
        let (a0, a1, a2) = (self.arg0(), self.arg1(), self.arg2());
        self.ins(|e| {
            e.mov_reg_imm32(X86Register::Eax, size.max(8));
        });
        self.set_arg(a0, X86Register::Rax);
        self.em.call_extern("malloc");
        let lok = self.fresh("allocok");
        self.ins(|e| {
            e.test_reg_reg(X86Register::Rax, X86Register::Rax);
        });
        self.em.jcc_label(Condition::NE, &lok);
        let oom = self.em.msg_oom;
        self.fail_call(oom);
        self.em.define_label(&lok);
        self.ins(|e| {
            e.mov_reg_reg(a0, X86Register::Rax);
            e.mov_reg_imm32(a1, 0);
            e.mov_reg_imm32(a2, size);
        });
        self.em.call_extern("memset");
        // memset 返回 dest 于 rax；type_id 是编译期常量，调用后重新装载写头
        // （切勿在调用前装入 rcx——会覆盖已置好的 a0=rcx 目标指针）。
        self.ins(|e| {
            e.mov_reg_imm32(X86Register::Ecx, tid as i32);
            e.mov_mem_reg(X86Register::Rax, 0, X86Register::Rcx);
        });
        self.store_int(dst, X86Register::Rax)
    }

    /// `x.core.set_field base value {field}`：按声明布局把值写入堆块字段槽。
    fn emit_set_field(&mut self, op: &Operation) -> Result<()> {
        let base = op
            .operands
            .first()
            .copied()
            .ok_or_else(|| EmitError::OperandCount {
                op: "x.core.set_field".to_string(),
                expected: 2,
            })?;
        let value = op
            .operands
            .get(1)
            .copied()
            .ok_or_else(|| EmitError::OperandCount {
                op: "x.core.set_field".to_string(),
                expected: 2,
            })?;
        let fname = attr_symbol(self.em.context, op, "field")
            .ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.set_field (missing field)".to_string())
            })?
            .to_string();
        let (_, decl) = self.base_decl(base)?;
        let field = decl
            .fields
            .iter()
            .find(|f| f.name == fname)
            .cloned()
            .ok_or_else(|| {
                EmitError::UnsupportedOp(format!("x.core.set_field (unknown field {fname})"))
            })?;
        if field.class == Class::Void || field.width == 0 {
            return Ok(());
        }
        let temp = *self
            .temps
            .first()
            .ok_or_else(|| EmitError::Write("x.core.set_field: 参数临时槽不足".to_string()))?;
        if self.class(value) == Class::Void {
            if field.class == Class::XValue {
                self.build_xvalue_at(temp, Payload::Unit);
            } else {
                self.ins(|e| {
                    e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
                    e.mov_mem_reg(X86Register::Rbp, temp, X86Register::Rax);
                });
            }
        } else {
            self.convert_to_slot(value, field.class, temp)?;
        }
        self.load_base_ptr(base, X86Register::Rax)?;
        match field.class {
            Class::XValue => {
                for off in [0, 8, 16, 24, 32] {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rcx, X86Register::Rbp, temp + off);
                        e.mov_mem_reg(X86Register::Rax, field.offset + off, X86Register::Rcx);
                    });
                }
            }
            Class::Float => {
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rbp, temp);
                    e.movsd_mem_xmm(X86Register::Rax, field.offset, 0);
                });
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rcx, X86Register::Rbp, temp);
                    e.mov_mem_reg(X86Register::Rax, field.offset, X86Register::Rcx);
                });
            }
        }
        Ok(())
    }

    /// `x.core.field base {field}`：按声明布局读字段并适配到结果类。
    fn emit_field(&mut self, op: &Operation) -> Result<()> {
        let base = op
            .operands
            .first()
            .copied()
            .ok_or_else(|| EmitError::OperandCount {
                op: "x.core.field".to_string(),
                expected: 1,
            })?;
        let dst = self.result_value(op)?;
        let fname = attr_symbol(self.em.context, op, "field")
            .ok_or_else(|| EmitError::UnsupportedOp("x.core.field (missing field)".to_string()))?
            .to_string();
        let (_, decl) = self.base_decl(base)?;
        let field = decl
            .fields
            .iter()
            .find(|f| f.name == fname)
            .cloned()
            .ok_or_else(|| {
                EmitError::UnsupportedOp(format!("x.core.field (unknown field {fname})"))
            })?;
        let dst_class = self.class(dst);
        if dst_class == Class::Void {
            return Ok(());
        }
        let dst_disp = self.disp(dst)?;
        if field.class == Class::Void || field.width == 0 {
            if dst_class == Class::XValue {
                self.build_xvalue_at(dst_disp, Payload::Unit);
            }
            return Ok(());
        }
        let temp = *self
            .temps
            .first()
            .ok_or_else(|| EmitError::Write("x.core.field: 参数临时槽不足".to_string()))?;
        self.load_base_ptr(base, X86Register::Rax)?;
        match field.class {
            Class::XValue => {
                for off in [0, 8, 16, 24, 32] {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rcx, X86Register::Rax, field.offset + off);
                        e.mov_mem_reg(X86Register::Rbp, temp + off, X86Register::Rcx);
                    });
                }
            }
            Class::Float => {
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rax, field.offset);
                    e.movsd_mem_xmm(X86Register::Rbp, temp, 0);
                });
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rcx, X86Register::Rax, field.offset);
                    e.mov_mem_reg(X86Register::Rbp, temp, X86Register::Rcx);
                });
            }
        }
        let ptr_tid = self.decl_index_of(&field.ty).map_or(0, |i| i as i64);
        self.convert_disp_to_slot(temp, field.class, dst_class, dst_disp, ptr_tid);
        Ok(())
    }

    fn emit_op(&mut self, op: &Operation) -> Result<()> {
        let dialect = self
            .em
            .context
            .resolve(op.name.dialect)
            .unwrap_or("")
            .to_string();
        let raw_name = self.op_name(op);
        if dialect == "x.mir" && raw_name == "drop" {
            return Ok(());
        }
        // `x.mir.dup`：Perceus 复制——值拷贝（列表/映射拷句柄，多处别名可观察，
        // 与执行器/TS 发射器同语义）。
        if dialect == "x.mir" && raw_name == "dup" {
            let src = op
                .operands
                .first()
                .copied()
                .ok_or_else(|| EmitError::OperandCount {
                    op: "x.mir.dup".to_string(),
                    expected: 1,
                })?;
            let dst = self.result_value(op)?;
            if self.class(dst) == Class::Void {
                return Ok(());
            }
            let dst_disp = self.disp(dst)?;
            return self.copy_value(src, dst_disp);
        }
        // `x.rc.alloc`：堆聚合分配（malloc + memset 零填充 + type_id 头）。
        if dialect == "x.rc" && raw_name == "alloc" {
            return self.emit_alloc(op);
        }
        // Legalized `x.target.<arch>.<intrinsic>` reuses the intrinsic arms.
        let is_target = dialect == x_xir::DIALECT_TARGET;
        let name: &str = if is_target {
            raw_name.rsplit('.').next().unwrap_or(&raw_name)
        } else {
            &raw_name
        };
        if !is_target && dialect != x_xir::DIALECT_CORE {
            return Err(EmitError::UnsupportedOp(format!("{dialect}.{raw_name}")));
        }
        match name {
            "const" => self.emit_const(op),
            "assign" => {
                let src = op
                    .operands
                    .first()
                    .copied()
                    .ok_or_else(|| EmitError::OperandCount {
                        op: "x.core.assign".to_string(),
                        expected: 1,
                    })?;
                let dst = self.result_value(op)?;
                // unit 结果无栈槽、纯拷贝无副作用（与 Zig 发射器对齐）。
                if self.class(dst) == Class::Void {
                    return Ok(());
                }
                let dst_disp = self.disp(dst)?;
                // 目标槽类可能与源不同（如 `*struct` 存入 opaque unknown
                // 槽）：经 convert_to_slot 装箱/拆箱，而非按源宽直拷。
                let dst_class = self.class(dst);
                self.convert_to_slot(src, dst_class, dst_disp)
            }
            "global" => self.emit_global_load(op),
            "store" => self.emit_global_store(op),
            "set_field" => self.emit_set_field(op),
            "field" => self.emit_field(op),
            "add" | "sub" | "mul" => self.emit_arith(op, name),
            "div" => self.emit_divrem(op, false),
            "rem" => self.emit_divrem(op, true),
            "bitand" | "bitor" | "xor" | "and" | "or" => self.emit_int_binary(op, name),
            "shl" | "shr" => self.emit_shift(op, name),
            "neg" => self.emit_neg(op),
            "not" => {
                let (value, _) = (op.operands.first().copied(), ());
                let value = value.ok_or_else(|| EmitError::OperandCount {
                    op: "x.core.not".to_string(),
                    expected: 1,
                })?;
                let dst = self.result_value(op)?;
                self.load_int(value, X86Register::Rax)?;
                self.ins(|e| {
                    e.xor_reg_imm32(X86Register::Rax, 1);
                });
                self.store_int(dst, X86Register::Rax)
            }
            "bitnot" => {
                let value =
                    op.operands
                        .first()
                        .copied()
                        .ok_or_else(|| EmitError::OperandCount {
                            op: "x.core.bitnot".to_string(),
                            expected: 1,
                        })?;
                let dst = self.result_value(op)?;
                self.load_int(value, X86Register::Rax)?;
                self.ins(|e| {
                    e.not_reg(X86Register::Rax);
                });
                self.store_int(dst, X86Register::Rax)
            }
            "cast" | "trunc8" | "trunc16" | "trunc32" => {
                // `trunc*` is the selected form of cast (legalize::select_target_casts);
                // it keeps the `to` attribute, so this body applies as-is.
                if name != "cast" && !is_target {
                    return Err(EmitError::UnsupportedOp(format!("x.core.{name}")));
                }
                let src = op
                    .operands
                    .first()
                    .copied()
                    .ok_or_else(|| EmitError::OperandCount {
                        op: "x.core.cast".to_string(),
                        expected: 1,
                    })?;
                let dst = self.result_value(op)?;
                let to_ty = match attr_value(self.em.context, op, "to") {
                    Some(x_xir::AttrValue::Type(id)) => {
                        self.em.context.types.get(*id).cloned().ok_or_else(|| {
                            EmitError::UnsupportedOp("x.core.cast (unknown to)".to_string())
                        })?
                    }
                    _ => {
                        return Err(EmitError::UnsupportedOp(
                            "x.core.cast (missing to)".to_string(),
                        ));
                    }
                };
                let to_class = decl_class(self.em.context, &to_ty);
                if to_class == Class::Void || self.class(dst) == Class::Void {
                    return Ok(());
                }
                // cast 结果类型即 `to`，故目标槽宽与 to_class 一致（IR 验证保证）；
                // 经参数临时槽走统一的类间转换（XValue 拆装箱在此完成）。
                let temp = *self
                    .temps
                    .first()
                    .ok_or_else(|| EmitError::Write("x.core.cast: 参数临时槽不足".to_string()))?;
                self.convert_to_slot(src, to_class, temp)?;
                // 窄整数 cast 回绕：Int 槽恒 8 字节宽，convert_to_slot 只搬
                // 全宽 i64；Int(8|16|32) 须就地截断符号扩展（执行器语义）。
                if let Type::Int(bits) = &to_ty {
                    if matches!(bits, 8 | 16 | 32) && to_class == Class::Int {
                        let shift = (64 - *bits) as u8;
                        self.ins(|e| {
                            e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, temp);
                            e.shl_reg_imm8(X86Register::Rax, shift);
                            e.sar_reg_imm8(X86Register::Rax, shift);
                            e.mov_mem_reg(X86Register::Rbp, temp, X86Register::Rax);
                        });
                    }
                }
                let dst_disp = self.disp(dst)?;
                self.copy_slot_to(temp, dst_disp, to_class);
                Ok(())
            }
            "cmp" => self.emit_cmp(op),
            "sqrt" | "floor" | "ceil" | "fabs" | "pow" | "abs" if is_target => {
                self.emit_intrinsic(op, name)
            }
            "call" => self.emit_call(op),
            other => Err(EmitError::UnsupportedOp(format!("x.core.{other}"))),
        }
    }

    /// 查全局引用 (bss 偏移, 声明类)；未声明/非全局目标硬报错（子集外）。
    fn global_slot_of(&self, value: ValueId, err: &'static str) -> Result<(u64, Class)> {
        let Some((name, _)) = self.globals.get(&value) else {
            return Err(EmitError::UnsupportedOp(err.to_string()));
        };
        match self.em.globals.get(name) {
            Some(info) => Ok((info.offset, info.class)),
            None => Err(EmitError::UnsupportedOp(err.to_string())),
        }
    }

    /// `x.core.global`：从 .bss 快照到结果槽（声明类宽；XValue 逐 qword）。
    fn emit_global_load(&mut self, op: &Operation) -> Result<()> {
        let result = self.result_value(op)?;
        let (offset, decl_class) =
            self.global_slot_of(result, "x.core.global (undeclared global)")?;
        if decl_class == Class::Void {
            return Ok(());
        }
        let dst = self.disp(result)?;
        self.em.lea_bss(X86Register::Rax, offset);
        match decl_class {
            Class::XValue => {
                for off in [0, 8, 16, 24, 32] {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rcx, X86Register::Rax, off);
                        e.mov_mem_reg(X86Register::Rbp, dst + off, X86Register::Rcx);
                    });
                }
            }
            Class::Float => {
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rax, 0);
                    e.movsd_mem_xmm(X86Register::Rbp, dst, 0);
                });
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rcx, X86Register::Rax, 0);
                    e.mov_mem_reg(X86Register::Rbp, dst, X86Register::Rcx);
                });
            }
        }
        Ok(())
    }

    /// `x.core.store`：把值写回模块全局（操作数 0 为全局引用）。
    fn emit_global_store(&mut self, op: &Operation) -> Result<()> {
        let (reference, value) = self.operands2(op)?;
        let (offset, decl_class) =
            self.global_slot_of(reference, "x.core.store (non-global target)")?;
        if decl_class == Class::Void {
            return Ok(());
        }
        // 值类与声明类不一致（如 `*struct` 存入 opaque unknown 全局）时
        // 先转换进临时槽，避免按声明宽裸拷源槽错位内容。
        let src = if self.class(value) != decl_class {
            let temp = *self
                .temps
                .first()
                .ok_or_else(|| EmitError::Write("x.core.store: 参数临时槽不足".to_string()))?;
            self.convert_to_slot(value, decl_class, temp)?;
            temp
        } else {
            self.disp(value)?
        };
        self.em.lea_bss(X86Register::Rax, offset);
        match decl_class {
            Class::XValue => {
                for off in [0, 8, 16, 24, 32] {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rcx, X86Register::Rbp, src + off);
                        e.mov_mem_reg(X86Register::Rax, off, X86Register::Rcx);
                    });
                }
            }
            Class::Float => {
                self.ins(|e| {
                    e.movsd_xmm_mem(0, X86Register::Rbp, src);
                    e.movsd_mem_xmm(X86Register::Rax, 0, 0);
                });
            }
            _ => {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rcx, X86Register::Rbp, src);
                    e.mov_mem_reg(X86Register::Rax, 0, X86Register::Rcx);
                });
            }
        }
        Ok(())
    }

    fn emit_const(&mut self, op: &Operation) -> Result<()> {
        let dst = self.result_value(op)?;
        // XValue 类槽必须装箱（tag+载荷）——类由 classify 决定（opaque unknown
        // 回退 XValue），裸写槽基会让 __x_value_cmp/load_int 读到错位内容。
        let boxed = self.class(dst) == Class::XValue;
        let disp = if boxed { self.disp(dst)? } else { 0 };
        match attr_value(self.em.context, op, "value") {
            Some(x_xir::AttrValue::Integer(number)) => {
                // 混合算术把整型常量按结果类型标宽（`: f64`）：Float 类槽
                // 须存转换后的位模式，否则读侧按 f64 解读为次正规数。
                let n = if !boxed && self.class(dst) == Class::Float {
                    (*number as f64).to_bits()
                } else {
                    *number as u64
                };
                self.ins(|e| {
                    e.mov_reg_imm64(X86Register::Rax, n);
                });
                if boxed {
                    self.build_xvalue_at(disp, Payload::Int);
                    Ok(())
                } else {
                    self.store_int(dst, X86Register::Rax)
                }
            }
            Some(x_xir::AttrValue::Bool(flag)) => {
                let n = i32::from(*flag);
                self.ins(|e| {
                    e.mov_reg_imm32(X86Register::Eax, n);
                });
                if boxed {
                    self.build_xvalue_at(disp, Payload::Bool);
                    Ok(())
                } else {
                    self.store_int(dst, X86Register::Rax)
                }
            }
            Some(x_xir::AttrValue::Float(number)) => {
                // 对称情形：浮点常量标宽为整型槽时截断转换（与执行器
                // as_int 一致），不得存原始位模式。
                let bits = if !boxed && self.class(dst) == Class::Int {
                    (*number as i64) as u64
                } else {
                    number.to_bits()
                };
                self.ins(|e| {
                    e.mov_reg_imm64(X86Register::Rax, bits);
                });
                if boxed {
                    self.ins(|e| {
                        e.movq_xmm_gpr(0, X86Register::Rax);
                    });
                    self.build_xvalue_at(disp, Payload::Float);
                    Ok(())
                } else {
                    self.store_int(dst, X86Register::Rax)
                }
            }
            Some(x_xir::AttrValue::String(text)) => {
                let text = text.clone();
                let off = self.em.rodata_str(&text);
                self.em.lea_rodata(X86Register::Rax, off);
                if boxed {
                    self.build_xvalue_at(disp, Payload::Str);
                    Ok(())
                } else {
                    self.store_int(dst, X86Register::Rax)
                }
            }
            Some(x_xir::AttrValue::Unit) => {
                if boxed {
                    self.build_xvalue_at(disp, Payload::Unit);
                }
                Ok(())
            }
            _ => Err(EmitError::UnsupportedOp(
                "x.core.const (unsupported value)".to_string(),
            )),
        }
    }

    fn float_arith(&mut self, op: &Operation) -> Result<bool> {
        let (a, b) = self.operands2(op)?;
        Ok(self.eff_class(a) == Class::Float || self.eff_class(b) == Class::Float)
    }

    fn emit_arith(&mut self, op: &Operation, name: &str) -> Result<()> {
        let (a, b) = self.operands2(op)?;
        let dst = self.result_value(op)?;
        if self.float_arith(op)? {
            self.load_float(a, 0)?;
            self.load_float(b, 1)?;
            self.ins(|e| match name {
                "add" => {
                    e.addsd(0, 1);
                }
                "sub" => {
                    e.subsd(0, 1);
                }
                _ => {
                    e.mulsd(0, 1);
                }
            });
            // 结果槽类与运算域不一致（MIR 按声明类型标宽）时在写槽前
            // 转换：槽位布局由结果类决定，裸存另一域位模式会被读侧误读。
            if self.class(dst) == Class::Int {
                self.ins(|e| {
                    e.cvttsd2si(X86Register::Rax, 0);
                });
                self.store_int(dst, X86Register::Rax)
            } else {
                self.store_float(dst, 0)
            }
        } else {
            self.load_int(a, X86Register::Rax)?;
            self.load_int(b, X86Register::Rcx)?;
            self.ins(|e| match name {
                "add" => {
                    e.add_reg_reg(X86Register::Rax, X86Register::Rcx);
                }
                "sub" => {
                    e.sub_reg_reg(X86Register::Rax, X86Register::Rcx);
                }
                _ => {
                    e.imul_reg_reg(X86Register::Rax, X86Register::Rcx);
                }
            });
            if self.class(dst) == Class::Float {
                self.ins(|e| {
                    e.cvtsi2sd(0, X86Register::Rax);
                });
                self.store_float(dst, 0)
            } else {
                self.store_int(dst, X86Register::Rax)
            }
        }
    }

    fn emit_divrem(&mut self, op: &Operation, is_rem: bool) -> Result<()> {
        let (a, b) = self.operands2(op)?;
        let dst = self.result_value(op)?;
        let msg = if is_rem {
            self.em.msg_mod0
        } else {
            self.em.msg_div0
        };
        if self.float_arith(op)? {
            self.load_float(a, 0)?;
            self.load_float(b, 1)?;
            if is_rem {
                self.em.call_extern("fmod");
            } else {
                self.ins(|e| {
                    e.divsd(0, 1);
                });
            }
            if self.class(dst) == Class::Int {
                self.ins(|e| {
                    e.cvttsd2si(X86Register::Rax, 0);
                });
                self.store_int(dst, X86Register::Rax)
            } else {
                self.store_float(dst, 0)
            }
        } else {
            let lok = self.fresh("divok");
            self.load_int(b, X86Register::Rcx)?;
            self.ins(|e| {
                e.cmp_reg_imm32(X86Register::Rcx, 0);
            });
            self.em.jcc_label(Condition::NE, &lok);
            self.fail_call(msg);
            self.em.define_label(&lok);
            self.load_int(a, X86Register::Rax)?;
            self.ins(|e| {
                e.cqo();
                e.idiv_reg(X86Register::Rcx);
            });
            if is_rem {
                self.ins(|e| {
                    e.mov_reg_reg(X86Register::Rax, X86Register::Rdx);
                });
            }
            if self.class(dst) == Class::Float {
                self.ins(|e| {
                    e.cvtsi2sd(0, X86Register::Rax);
                });
                self.store_float(dst, 0)
            } else {
                self.store_int(dst, X86Register::Rax)
            }
        }
    }

    fn emit_int_binary(&mut self, op: &Operation, name: &str) -> Result<()> {
        let (a, b) = self.operands2(op)?;
        let dst = self.result_value(op)?;
        self.load_int(a, X86Register::Rax)?;
        self.load_int(b, X86Register::Rcx)?;
        self.ins(|e| match name {
            "bitand" | "and" => {
                e.and_reg_reg(X86Register::Rax, X86Register::Rcx);
            }
            "bitor" | "or" => {
                e.or_reg_reg(X86Register::Rax, X86Register::Rcx);
            }
            _ => {
                e.xor_reg_reg(X86Register::Rax, X86Register::Rcx);
            }
        });
        self.store_int(dst, X86Register::Rax)
    }

    fn emit_shift(&mut self, op: &Operation, name: &str) -> Result<()> {
        let (a, b) = self.operands2(op)?;
        let dst = self.result_value(op)?;
        self.load_int(b, X86Register::Rcx)?;
        self.ins(|e| {
            e.and_reg_imm32(X86Register::Rcx, 63);
        });
        self.load_int(a, X86Register::Rax)?;
        self.ins(|e| {
            if name == "shl" {
                e.shl_reg_cl(X86Register::Rax);
            } else {
                e.sar_reg_cl(X86Register::Rax);
            }
        });
        self.store_int(dst, X86Register::Rax)
    }

    fn emit_neg(&mut self, op: &Operation) -> Result<()> {
        let value = op
            .operands
            .first()
            .copied()
            .ok_or_else(|| EmitError::OperandCount {
                op: "x.core.neg".to_string(),
                expected: 1,
            })?;
        let dst = self.result_value(op)?;
        if is_float(self.em.context, &self.float_values, value) {
            self.load_float(value, 0)?;
            self.ins(|e| {
                e.movq_gpr_xmm(X86Register::Rax, 0);
                e.mov_reg_imm64(X86Register::Rcx, 0x8000_0000_0000_0000);
                e.xor_reg_reg(X86Register::Rax, X86Register::Rcx);
                e.movq_xmm_gpr(0, X86Register::Rax);
            });
            self.store_float(dst, 0)
        } else {
            self.load_int(value, X86Register::Rax)?;
            self.ins(|e| {
                e.neg_reg(X86Register::Rax);
            });
            self.store_int(dst, X86Register::Rax)
        }
    }

    /// cmp rax,rcx 已置标志后把条件物化为 0/1 存入 dst（mov 不扰动标志）。
    fn setcc_store(&mut self, cond: Condition, dst: ValueId) -> Result<()> {
        self.ins(|e| {
            e.mov_reg_imm32(X86Register::Eax, 0);
            e.setcc(cond, X86Register::Al);
        });
        self.store_int(dst, X86Register::Rax)
    }

    fn emit_cmp(&mut self, op: &Operation) -> Result<()> {
        let (a, b) = self.operands2(op)?;
        let dst = self.result_value(op)?;
        let predicate = attr_symbol(self.em.context, op, "predicate")
            .unwrap_or("eq")
            .to_string();
        if !matches!(predicate.as_str(), "eq" | "ne" | "lt" | "le" | "gt" | "ge") {
            return Err(EmitError::UnsupportedOp(format!("x.core.cmp {predicate}")));
        }
        let signed = match predicate.as_str() {
            "eq" => Condition::E,
            "ne" => Condition::NE,
            "lt" => Condition::L,
            "le" => Condition::LE,
            "gt" => Condition::G,
            _ => Condition::GE,
        };
        if self.eff_class(a) == Class::Str && self.eff_class(b) == Class::Str {
            let (a0, a1) = (self.arg0(), self.arg1());
            self.load_str(a, a0)?;
            self.load_str(b, a1)?;
            self.em.call_extern("strcmp");
            self.ins(|e| {
                e.cmp_reg_imm32(X86Register::Rax, 0);
            });
            return self.setcc_store(signed, dst);
        }
        if self.eff_class(a) == Class::XValue && self.eff_class(b) == Class::XValue {
            let (da, db) = (self.disp(a)?, self.disp(b)?);
            let (a0, a1) = (self.arg0(), self.arg1());
            self.ins(|e| {
                e.lea_reg_mem(a0, X86Register::Rbp, da);
                e.lea_reg_mem(a1, X86Register::Rbp, db);
            });
            self.em.call_label("__x_value_cmp");
            self.ins(|e| {
                e.cmp_reg_imm32(X86Register::Rax, 0);
            });
            return self.setcc_store(signed, dst);
        }
        if self.eff_class(a) == Class::Float || self.eff_class(b) == Class::Float {
            let unsigned = match predicate.as_str() {
                "eq" => Condition::E,
                "ne" => Condition::NE,
                "lt" => Condition::B,
                "le" => Condition::BE,
                "gt" => Condition::A,
                _ => Condition::AE,
            };
            let lunord = self.fresh("unord");
            let ldone = self.fresh("cmpdone");
            self.load_float(a, 0)?;
            self.load_float(b, 1)?;
            self.ins(|e| {
                e.ucomisd(0, 1);
            });
            self.em.jp_label(&lunord);
            self.setcc_store(unsigned, dst)?;
            self.em.jmp_label(&ldone);
            self.em.define_label(&lunord);
            let v = i32::from(predicate == "ne");
            self.ins(|e| {
                e.mov_reg_imm32(X86Register::Eax, v);
            });
            self.store_int(dst, X86Register::Rax)?;
            self.em.define_label(&ldone);
            return Ok(());
        }
        self.load_int(a, X86Register::Rax)?;
        self.load_int(b, X86Register::Rcx)?;
        self.ins(|e| {
            e.cmp_reg_reg(X86Register::Rax, X86Register::Rcx);
        });
        self.setcc_store(signed, dst)
    }

    fn emit_intrinsic(&mut self, op: &Operation, name: &str) -> Result<()> {
        let dst = self.result_value(op)?;
        match name {
            "pow" => {
                let (a, b) = self.operands2(op)?;
                self.load_float(a, 0)?;
                self.load_float(b, 1)?;
                self.em.call_extern("pow");
                self.store_float(dst, 0)
            }
            "sqrt" => {
                let a = op
                    .operands
                    .first()
                    .copied()
                    .ok_or_else(|| EmitError::OperandCount {
                        op: "x.target.sqrt".to_string(),
                        expected: 1,
                    })?;
                self.load_float(a, 0)?;
                self.ins(|e| {
                    e.sqrtsd(0, 0);
                });
                self.store_float(dst, 0)
            }
            "floor" | "ceil" | "fabs" => {
                let a = op
                    .operands
                    .first()
                    .copied()
                    .ok_or_else(|| EmitError::OperandCount {
                        op: format!("x.target.{name}"),
                        expected: 1,
                    })?;
                self.load_float(a, 0)?;
                self.em.call_extern(name);
                self.store_float(dst, 0)
            }
            "abs" => {
                let a = op
                    .operands
                    .first()
                    .copied()
                    .ok_or_else(|| EmitError::OperandCount {
                        op: "x.target.abs".to_string(),
                        expected: 1,
                    })?;
                if is_float(self.em.context, &self.float_values, a) {
                    self.load_float(a, 0)?;
                    self.em.call_extern("fabs");
                    self.store_float(dst, 0)
                } else {
                    self.emit_abs_int(a, dst)
                }
            }
            _ => Err(EmitError::UnsupportedOp(format!("x.target.{name}"))),
        }
    }

    fn emit_abs_int(&mut self, value: ValueId, dst: ValueId) -> Result<()> {
        let ldone = self.fresh("absdone");
        self.load_int(value, X86Register::Rax)?;
        self.ins(|e| {
            e.mov_reg_reg(X86Register::Rcx, X86Register::Rax);
            e.neg_reg(X86Register::Rcx);
            e.test_reg_reg(X86Register::Rax, X86Register::Rax);
        });
        self.em.jcc_label(Condition::NS, &ldone);
        self.ins(|e| {
            e.mov_reg_reg(X86Register::Rax, X86Register::Rcx);
        });
        self.em.define_label(&ldone);
        self.store_int(dst, X86Register::Rax)
    }
}

impl<'m, 'c> FnEmitter<'m, 'c> {
    fn first_operand(&self, op: &Operation, callee: &str) -> Result<ValueId> {
        op.operands
            .first()
            .copied()
            .ok_or_else(|| EmitError::OperandCount {
                op: format!("x.core.call {callee}"),
                expected: 1,
            })
    }

    /// 间接调用（闭包）：首操作数是 `__Closure…` 值，堆块头字 = 声明序
    /// type_id。按头字 cmp 链分发到同名提升函数；捕获字段载入参数临时
    /// 槽（`__fn_id` 之后），再走统一定义调用序列。
    fn emit_indirect_call(&mut self, op: &Operation) -> Result<()> {
        let (callee, explicit) = op.operands.split_first().ok_or(EmitError::OperandCount {
            op: "x.core.call (indirect)".to_string(),
            expected: 1,
        })?;
        let callee = *callee;
        let dst = op.results.first().copied();
        let end_label = self.fresh("closure_end");
        let fail_label = self.fresh("closure_fail");
        // 头字（type_id）→ rcx。
        self.load_base_ptr(callee, X86Register::Rax)?;
        self.ins(|e| {
            e.mov_reg_mem(X86Register::Rcx, X86Register::Rax, 0);
        });
        let closure_decls: Vec<(usize, NativeStructDecl)> = self
            .em
            .structs
            .iter()
            .enumerate()
            .filter(|(_, d)| d.name.starts_with("__Closure"))
            .map(|(i, d)| (i, d.clone()))
            .collect();
        let mut any = false;
        for (tid, decl) in &closure_decls {
            let tid = *tid;
            let Some((params, _ret)) = self.em.defined.get(&decl.name).cloned() else {
                continue;
            };
            any = true;
            let next_label = self.fresh("closure_next");
            self.ins(|e| {
                e.cmp_reg_imm32(X86Register::Rcx, tid as i64);
            });
            self.em.jcc_label(Condition::NE, &next_label);
            let ncaps = decl.fields.len().saturating_sub(1);
            // 参数 0 = 闭包自身（按签名类适配进 temps[0]）。
            if let (Some(&p0), Some(&t0)) = (params.first(), self.temps.first()) {
                let t0 = t0;
                self.convert_to_slot(callee, p0, t0)?;
            }
            // 捕获字段 → temps[1..]（已就位，不再经 convert_to_slot）。
            for i in 0..ncaps {
                let field = &decl.fields[i + 1];
                let Some(&temp) = self.temps.get(1 + i) else {
                    return Err(EmitError::Write("参数临时槽不足（closure）".to_string()));
                };
                let param_class = params.get(1 + i).copied().unwrap_or(Class::XValue);
                if field.class == Class::Void || field.width == 0 {
                    if param_class == Class::XValue {
                        self.build_xvalue_at(temp, Payload::Unit);
                    }
                    continue;
                }
                self.load_base_ptr(callee, X86Register::Rax)?;
                match field.class {
                    Class::XValue => {
                        for off in [0, 8, 16, 24, 32] {
                            self.ins(|e| {
                                e.mov_reg_mem(
                                    X86Register::Rcx,
                                    X86Register::Rax,
                                    field.offset + off,
                                );
                                e.mov_mem_reg(X86Register::Rbp, temp + off, X86Register::Rcx);
                            });
                        }
                    }
                    Class::Float => {
                        self.ins(|e| {
                            e.movsd_xmm_mem(0, X86Register::Rax, field.offset);
                            e.movsd_mem_xmm(X86Register::Rbp, temp, 0);
                        });
                    }
                    _ => {
                        self.ins(|e| {
                            e.mov_reg_mem(X86Register::Rcx, X86Register::Rax, field.offset);
                            e.mov_mem_reg(X86Register::Rbp, temp, X86Register::Rcx);
                        });
                    }
                }
                if param_class != field.class {
                    let ptr_tid = self.decl_index_of(&field.ty).map_or(0, |i| i as i64);
                    self.convert_disp_to_slot(temp, field.class, param_class, temp, ptr_tid);
                }
            }
            let mut sources: Vec<Option<ValueId>> = vec![Some(callee)];
            sources.extend(std::iter::repeat_n(None, ncaps));
            sources.extend(explicit.iter().map(|&v| Some(v)));
            self.emit_defined_call_args(&decl.name, &sources, dst)?;
            self.em.jmp_label(&end_label);
            self.em.define_label(&next_label);
        }
        if !any {
            return Err(EmitError::UnsupportedCallee("indirect call".to_string()));
        }
        self.em.jmp_label(&fail_label);
        self.em.define_label(&fail_label);
        let msg = self.em.msg_oom;
        self.fail_call(msg);
        self.em.define_label(&end_label);
        Ok(())
    }

    fn emit_call(&mut self, op: &Operation) -> Result<()> {
        let Some(callee) = attr_symbol(self.em.context, op, "callee") else {
            return self.emit_indirect_call(op);
        };
        let callee = callee.to_string();
        match callee.as_str() {
            "x_from_ptr" | "x_from_ptr_owned" => {
                let value = self.first_operand(op, &callee)?;
                let dst = self.result_value(op)?;
                let dst_disp = self.disp(dst)?;
                if self.class(value) == Class::XValue {
                    return self.copy_value(value, dst_disp);
                }
                self.load_int(value, X86Register::Rax)?;
                let tid = self.ptr_type_id(value);
                self.build_ptr_xvalue_at(dst_disp, tid);
                Ok(())
            }
            "x_as_ptr" => {
                // 取 XValue 的 ptr 载荷（XV_STR 槽）为裸堆指针；已为
                // Ptr 类的操作数经 load_str 的回退同样取槽内指针。
                let value = self.first_operand(op, &callee)?;
                let dst = self.result_value(op)?;
                let dst_disp = self.disp(dst)?;
                self.load_str(value, X86Register::Rax)?;
                self.ins(|e| {
                    e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                });
                Ok(())
            }
            "x_from_int" | "x_from_float" | "x_from_double" | "x_from_bool" | "x_from_str" => {
                let value = self.first_operand(op, &callee)?;
                let dst = self.result_value(op)?;
                let dst_disp = self.disp(dst)?;
                if self.class(value) == Class::XValue {
                    return self.copy_value(value, dst_disp);
                }
                match callee.as_str() {
                    "x_from_int" => {
                        self.load_int(value, X86Register::Rax)?;
                        self.build_xvalue_at(dst_disp, Payload::Int);
                    }
                    "x_from_float" | "x_from_double" => {
                        self.load_float(value, 0)?;
                        self.build_xvalue_at(dst_disp, Payload::Float);
                    }
                    "x_from_bool" => {
                        self.load_int(value, X86Register::Rax)?;
                        self.build_xvalue_at(dst_disp, Payload::Bool);
                    }
                    _ => {
                        self.load_str(value, X86Register::Rax)?;
                        self.build_xvalue_at(dst_disp, Payload::Str);
                    }
                }
                Ok(())
            }
            "x_print" => {
                let value = self.first_operand(op, &callee)?;
                self.materialize_xvalue(value)?;
                let a0 = self.arg0();
                let scratch = self.scratch_xv;
                self.ins(|e| {
                    e.lea_reg_mem(a0, X86Register::Rbp, scratch);
                });
                self.em.call_label("__x_print_value");
                Ok(())
            }
            "puts" => {
                let value = self.first_operand(op, &callee)?;
                match self.class(value) {
                    Class::Str => {
                        let a0 = self.arg0();
                        self.load_str(value, a0)?;
                        self.em.call_extern("puts");
                        Ok(())
                    }
                    _ => {
                        self.materialize_xvalue(value)?;
                        let a0 = self.arg0();
                        let scratch = self.scratch_xv;
                        self.ins(|e| {
                            e.lea_reg_mem(a0, X86Register::Rbp, scratch);
                        });
                        self.em.call_label("__x_print_value");
                        Ok(())
                    }
                }
            }
            "x_str_concat" => {
                let (a, b) = self.operands2(op)?;
                let dst = self.result_value(op)?;
                self.emit_str_concat(a, b, dst)
            }
            "strlen" => {
                let value = self.first_operand(op, &callee)?;
                let dst = self.result_value(op)?;
                let a0 = self.arg0();
                self.load_str(value, a0)?;
                self.em.call_extern("strlen");
                self.store_int(dst, X86Register::Rax)
            }
            "sqrt" => {
                let value = self.first_operand(op, &callee)?;
                let dst = self.result_value(op)?;
                self.load_float(value, 0)?;
                self.ins(|e| {
                    e.sqrtsd(0, 0);
                });
                self.store_float(dst, 0)
            }
            "floor" | "ceil" | "fabs" => {
                let value = self.first_operand(op, &callee)?;
                let dst = self.result_value(op)?;
                self.load_float(value, 0)?;
                self.em.call_extern(&callee);
                self.store_float(dst, 0)
            }
            "pow" => {
                let (a, b) = self.operands2(op)?;
                let dst = self.result_value(op)?;
                self.load_float(a, 0)?;
                self.load_float(b, 1)?;
                self.em.call_extern("pow");
                self.store_float(dst, 0)
            }
            "abs" => {
                let value = self.first_operand(op, &callee)?;
                let dst = self.result_value(op)?;
                if is_float(self.em.context, &self.float_values, value) {
                    self.load_float(value, 0)?;
                    self.em.call_extern("fabs");
                    self.store_float(dst, 0)
                } else {
                    self.emit_abs_int(value, dst)
                }
            }
            "x_substring" => {
                if op.operands.len() < 3 {
                    return Err(EmitError::OperandCount {
                        op: "x.core.call x_substring".to_string(),
                        expected: 3,
                    });
                }
                let dst = self.result_value(op)?;
                self.emit_substring(op.operands[0], op.operands[1], op.operands[2], dst)
            }
            // 动态集合与转换助手：签名见 `emit_machine_object` 注入表，
            // 助手体由 `emit_helpers` 发射（标签 `fn.__x_*`）。
            "x_list_new" | "x_list_new_kind" => self.emit_defined_call("__x_list_new", op),
            "x_list_push" | "x_list_push_double" | "x_list_push_str" => {
                self.emit_defined_call("__x_list_push", op)
            }
            "x_list_push_int" => self.emit_defined_call("__x_list_push_int", op),
            "x_list_len" | "x_map_len" => self.emit_defined_call("__x_list_len", op),
            "x_list_get" => self.emit_defined_call("__x_list_get", op),
            "__index__" => {
                let container =
                    op.operands
                        .first()
                        .copied()
                        .ok_or_else(|| EmitError::OperandCount {
                            op: "__index__".to_string(),
                            expected: 2,
                        })?;
                if self.class(container) == Class::Str {
                    self.emit_defined_call("__x_index_str", op)
                } else {
                    self.emit_defined_call("__x_index", op)
                }
            }
            "x_map_new" => self.emit_defined_call("__x_map_new", op),
            "x_map_put" => self.emit_defined_call("__x_map_put", op),
            "x_map_get" => self.emit_defined_call("__x_map_get", op),
            "x_as_int" => self.emit_defined_call("__x_as_int", op),
            "x_as_float" | "x_as_double" => self.emit_defined_call("__x_as_float", op),
            "x_as_bool" => self.emit_defined_call("__x_as_bool", op),
            "x_as_str" | "x_to_str" => self.emit_defined_call("__x_as_str", op),
            "x_from_char" => self.emit_defined_call("__x_from_char", op),
            _ => {
                let defined = self.em.defined.contains_key(callee.as_str());
                if !defined {
                    return Err(EmitError::UnsupportedCallee(callee));
                }
                self.emit_defined_call(&callee, op)
            }
        }
    }

    fn set_arg(&mut self, reg: X86Register, from: X86Register) {
        if reg != from {
            self.ins(|e| {
                e.mov_reg_reg(reg, from);
            });
        }
    }

    fn emit_str_concat(&mut self, a: ValueId, b: ValueId, dst: ValueId) -> Result<()> {
        let (a0, a1) = (self.arg0(), self.arg1());
        let ptr_b = self.ptr_b;
        let result_disp = dst;
        // push rbx + r12（16 字节保持 rsp 16 字节对齐）。
        self.ins(|e| {
            e.push_reg(X86Register::Rbx);
            e.push_reg(X86Register::R12);
        });
        self.load_str(a, X86Register::Rax)?;
        self.set_arg(a0, X86Register::Rax);
        self.em.call_extern("strlen");
        self.ins(|e| {
            e.mov_reg_reg(X86Register::Rbx, X86Register::Rax);
        });
        self.load_str(b, X86Register::Rax)?;
        self.ins(|e| {
            e.mov_mem_reg(X86Register::Rbp, ptr_b, X86Register::Rax);
        });
        self.set_arg(a0, X86Register::Rax);
        self.em.call_extern("strlen");
        self.ins(|e| {
            e.add_reg_reg(X86Register::Rbx, X86Register::Rax);
            e.mov_reg_reg(X86Register::Rax, X86Register::Rbx);
        });
        self.ins(|e| {
            e.add_reg_imm32(X86Register::Rax, 1);
        });
        self.set_arg(a0, X86Register::Rax);
        self.em.call_extern("malloc");
        let lok = self.fresh("allocok");
        self.ins(|e| {
            e.test_reg_reg(X86Register::Rax, X86Register::Rax);
        });
        self.em.jcc_label(Condition::NE, &lok);
        let oom = self.em.msg_oom;
        self.fail_call(oom);
        self.em.define_label(&lok);
        self.ins(|e| {
            e.mov_reg_reg(X86Register::R12, X86Register::Rax);
            e.mov_reg_reg(a0, X86Register::R12);
        });
        self.load_str(a, a1)?;
        self.em.call_extern("strcpy");
        self.ins(|e| {
            e.mov_reg_reg(a0, X86Register::R12);
            e.mov_reg_mem(a1, X86Register::Rbp, ptr_b);
        });
        self.em.call_extern("strcat");
        self.ins(|e| {
            e.mov_reg_reg(X86Register::Rax, X86Register::R12);
        });
        self.store_int(result_disp, X86Register::Rax)?;
        self.ins(|e| {
            e.pop_reg(X86Register::R12);
            e.pop_reg(X86Register::Rbx);
        });
        Ok(())
    }

    fn emit_substring(
        &mut self,
        s: ValueId,
        start: ValueId,
        end: ValueId,
        dst: ValueId,
    ) -> Result<()> {
        let (a0, a1, a2) = (self.arg0(), self.arg1(), self.arg2());
        self.ins(|e| {
            e.push_reg(X86Register::Rbx);
            e.push_reg(X86Register::R12);
        });
        self.load_str(s, a0)?;
        self.em.call_extern("strlen");
        self.ins(|e| {
            e.mov_reg_reg(X86Register::Rbx, X86Register::Rax);
        });
        // lo = clamp(start, 0, len) 于 r12。
        self.load_int(start, X86Register::Rax)?;
        self.ins(|e| {
            e.mov_reg_reg(X86Register::R12, X86Register::Rax);
            e.cmp_reg_imm32(X86Register::R12, 0);
        });
        let l1 = self.fresh("lo1");
        self.em.jcc_label(Condition::GE, &l1);
        self.ins(|e| {
            e.mov_reg_imm32(X86Register::R12d, 0);
        });
        self.em.define_label(&l1);
        self.ins(|e| {
            e.cmp_reg_reg(X86Register::R12, X86Register::Rbx);
        });
        let l2 = self.fresh("lo2");
        self.em.jcc_label(Condition::LE, &l2);
        self.ins(|e| {
            e.mov_reg_reg(X86Register::R12, X86Register::Rbx);
        });
        self.em.define_label(&l2);
        // hi = clamp(end, 0, len) 于 rax。
        self.load_int(end, X86Register::Rax)?;
        self.ins(|e| {
            e.cmp_reg_imm32(X86Register::Rax, 0);
        });
        let l3 = self.fresh("hi1");
        self.em.jcc_label(Condition::GE, &l3);
        self.ins(|e| {
            e.mov_reg_imm32(X86Register::Eax, 0);
        });
        self.em.define_label(&l3);
        self.ins(|e| {
            e.cmp_reg_reg(X86Register::Rax, X86Register::Rbx);
        });
        let l4 = self.fresh("hi2");
        self.em.jcc_label(Condition::LE, &l4);
        self.ins(|e| {
            e.mov_reg_reg(X86Register::Rax, X86Register::Rbx);
        });
        self.em.define_label(&l4);
        let lok = self.fresh("substr_ok");
        self.ins(|e| {
            e.cmp_reg_reg(X86Register::Rax, X86Register::R12);
        });
        self.em.jcc_label(Condition::GE, &lok);
        let empty = self.em.str_empty;
        self.em.lea_rodata(X86Register::Rax, empty);
        self.store_int(dst, X86Register::Rax)?;
        let lret = self.fresh("substr_ret");
        self.em.jmp_label(&lret);
        self.em.define_label(&lok);
        // ptr_a = hi，ptr_b = lo，rbx = hi-lo。
        let (ptr_a, ptr_b) = (self.ptr_a, self.ptr_b);
        self.ins(|e| {
            e.mov_mem_reg(X86Register::Rbp, ptr_a, X86Register::Rax);
            e.mov_mem_reg(X86Register::Rbp, ptr_b, X86Register::R12);
            e.sub_reg_reg(X86Register::Rax, X86Register::R12);
            e.mov_reg_reg(X86Register::Rbx, X86Register::Rax);
            e.add_reg_imm32(X86Register::Rax, 1);
        });
        self.set_arg(a0, X86Register::Rax);
        self.em.call_extern("malloc");
        let lok2 = self.fresh("substr_alloc");
        self.ins(|e| {
            e.test_reg_reg(X86Register::Rax, X86Register::Rax);
        });
        self.em.jcc_label(Condition::NE, &lok2);
        let oom = self.em.msg_oom;
        self.fail_call(oom);
        self.em.define_label(&lok2);
        self.ins(|e| {
            e.mov_reg_reg(X86Register::R12, X86Register::Rax);
            e.mov_reg_reg(a0, X86Register::R12);
        });
        self.load_str(s, X86Register::Rax)?;
        // lo 经 r10 中转：Win64 的 arg0=rcx 正持有 dst，不可借用。
        self.ins(|e| {
            e.mov_reg_mem(X86Register::R10, X86Register::Rbp, ptr_b);
            e.add_reg_reg(X86Register::Rax, X86Register::R10);
            e.mov_reg_reg(a1, X86Register::Rax);
            e.mov_reg_reg(a2, X86Register::Rbx);
        });
        self.em.call_extern("memcpy");
        self.ins(|e| {
            e.mov_reg_reg(X86Register::Rax, X86Register::R12);
            e.add_reg_reg(X86Register::Rax, X86Register::Rbx);
            e.xor_reg_reg(X86Register::Rcx, X86Register::Rcx);
            e.mov_mem0_reg8(X86Register::Rax, X86Register::Cl);
            e.mov_reg_reg(X86Register::Rax, X86Register::R12);
        });
        self.store_int(dst, X86Register::Rax)?;
        self.em.define_label(&lret);
        self.ins(|e| {
            e.pop_reg(X86Register::R12);
            e.pop_reg(X86Register::Rbx);
        });
        Ok(())
    }

    /// 按目标类把实参转换成临时槽（temps[i]），返回物理参数分类序列。
    fn emit_defined_call(&mut self, callee: &str, op: &Operation) -> Result<()> {
        let sources: Vec<Option<ValueId>> = op.operands.iter().map(|&v| Some(v)).collect();
        self.emit_defined_call_args(callee, &sources, op.results.first().copied())
    }

    /// 通用定义函数调用：`sources[i] = None` 表示该参数槽已由调用方预填
    /// （间接调用时捕获字段直接载入 temps）。
    fn emit_defined_call_args(
        &mut self,
        callee: &str,
        sources: &[Option<ValueId>],
        dst: Option<ValueId>,
    ) -> Result<()> {
        let (params, ret) = self
            .em
            .defined
            .get(callee)
            .cloned()
            .ok_or_else(|| EmitError::UnsupportedCallee(callee.to_string()))?;
        let need_sret = ret == Class::XValue;
        for (i, operand) in sources.iter().enumerate() {
            let Some(&param_class) = params.get(i) else {
                break;
            };
            let Some(&temp) = self.temps.get(i) else {
                return Err(EmitError::Write(format!("参数临时槽不足（{callee}）")));
            };
            if let Some(value) = operand {
                self.convert_to_slot(*value, param_class, temp)?;
            }
        }
        // 物理布局：(类别, 来源 disp 或 sret 标记)
        #[derive(Clone, Copy)]
        enum Src {
            Temp(usize),
            Sret,
        }
        let mut phys: Vec<(Class, Src)> = Vec::new();
        if need_sret {
            phys.push((Class::Int, Src::Sret));
        }
        for (i, &pc) in params.iter().enumerate() {
            if i < sources.len() {
                phys.push((pc, Src::Temp(i)));
            }
        }
        // 寄存器/栈分配。
        struct Place {
            xmm: Option<u8>,
            ireg: Option<X86Register>,
            stack_off: Option<i32>,
        }
        let mut places: Vec<Place> = Vec::new();
        #[allow(unused_assignments)]
        let out_size: i32;
        match self.abi() {
            NativeAbi::SysV => {
                let (mut ni, mut nf, mut ns) = (0usize, 0usize, 0usize);
                for (class, _) in &phys {
                    if *class == Class::Float && nf < 8 {
                        places.push(Place {
                            xmm: Some(nf as u8),
                            ireg: None,
                            stack_off: None,
                        });
                        nf += 1;
                    } else if *class != Class::Float && ni < 6 {
                        places.push(Place {
                            xmm: None,
                            ireg: Some(SYSV_INT_REGS[ni]),
                            stack_off: None,
                        });
                        ni += 1;
                    } else if *class == Class::Float {
                        places.push(Place {
                            xmm: None,
                            ireg: None,
                            stack_off: Some(8 * ns as i32),
                        });
                        ns += 1;
                    } else {
                        places.push(Place {
                            xmm: None,
                            ireg: None,
                            stack_off: Some(8 * ns as i32),
                        });
                        ns += 1;
                    }
                }
                out_size = 8 * ns as i32;
            }
            NativeAbi::Win64 => {
                let mut ns = 0usize;
                for (pos, (class, _)) in phys.iter().enumerate() {
                    if pos < 4 {
                        if *class == Class::Float {
                            places.push(Place {
                                xmm: Some(pos as u8),
                                ireg: None,
                                stack_off: None,
                            });
                        } else {
                            places.push(Place {
                                xmm: None,
                                ireg: Some(WIN64_INT_REGS[pos]),
                                stack_off: None,
                            });
                        }
                    } else {
                        places.push(Place {
                            xmm: None,
                            ireg: None,
                            stack_off: Some(32 + 8 * ns as i32),
                        });
                        ns += 1;
                    }
                }
                out_size = 32 + 8 * ns as i32;
            }
        }
        let out_aligned = (out_size + 15) / 16 * 16;
        if out_aligned > 0 {
            self.ins(|e| {
                e.sub_reg_imm32(X86Register::Rsp, out_aligned);
            });
        }
        let sret_temp = self.sret_temp;
        for ((class, src), place) in phys.iter().zip(places.iter()) {
            let load_to = |fe: &mut Self, reg: X86Register| -> Result<()> {
                match src {
                    Src::Sret => {
                        fe.ins(|e| {
                            e.lea_reg_mem(reg, X86Register::Rbp, sret_temp);
                        });
                    }
                    Src::Temp(i) => {
                        let d = fe.temps[*i];
                        if *class == Class::XValue {
                            fe.ins(|e| {
                                e.lea_reg_mem(reg, X86Register::Rbp, d);
                            });
                        } else if *class == Class::Float {
                            fe.ins(|e| {
                                e.movsd_xmm_mem(0, X86Register::Rbp, d);
                                e.movq_gpr_xmm(reg, 0);
                            });
                        } else {
                            fe.ins(|e| {
                                e.mov_reg_mem(reg, X86Register::Rbp, d);
                            });
                        }
                    }
                }
                Ok(())
            };
            if let Some(xmm) = place.xmm {
                match src {
                    Src::Temp(i) => {
                        let d = self.temps[*i];
                        self.ins(|e| {
                            e.movsd_xmm_mem(xmm, X86Register::Rbp, d);
                        });
                    }
                    Src::Sret => {
                        return Err(EmitError::Write(
                            "sret 隐藏指针不应占 XMM 寄存器".to_string(),
                        ));
                    }
                }
            } else if let Some(reg) = place.ireg {
                load_to(self, reg)?;
            } else if let Some(off) = place.stack_off {
                match src {
                    Src::Sret => {
                        self.ins(|e| {
                            e.lea_reg_mem(X86Register::Rax, X86Register::Rbp, sret_temp);
                            e.mov_mem_reg(X86Register::Rsp, off, X86Register::Rax);
                        });
                    }
                    Src::Temp(i) => {
                        let d = self.temps[*i];
                        if *class == Class::Float {
                            self.ins(|e| {
                                e.movsd_xmm_mem(0, X86Register::Rbp, d);
                                e.movsd_mem_xmm(X86Register::Rsp, off, 0);
                            });
                        } else if *class == Class::XValue {
                            self.ins(|e| {
                                e.lea_reg_mem(X86Register::Rax, X86Register::Rbp, d);
                                e.mov_mem_reg(X86Register::Rsp, off, X86Register::Rax);
                            });
                        } else {
                            self.ins(|e| {
                                e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, d);
                                e.mov_mem_reg(X86Register::Rsp, off, X86Register::Rax);
                            });
                        }
                    }
                }
            }
        }
        let label = format!("fn.{callee}");
        self.em.call_label(&label);
        if out_aligned > 0 {
            self.ins(|e| {
                e.add_reg_imm32(X86Register::Rsp, out_aligned);
            });
        }
        let Some(dst) = dst else {
            return Ok(());
        };
        let dst_class = self.class(dst);
        if dst_class == Class::Void {
            return Ok(());
        }
        let dst_disp = self.disp(dst)?;
        match ret {
            Class::Void => Ok(()),
            Class::XValue => {
                match dst_class {
                    Class::XValue => {
                        self.copy_slot_to(sret_temp, dst_disp, Class::XValue);
                    }
                    Class::Float => {
                        self.ins(|e| {
                            e.movsd_xmm_mem(0, X86Register::Rbp, sret_temp + XV_FLOAT);
                            e.movsd_mem_xmm(X86Register::Rbp, dst_disp, 0);
                        });
                    }
                    Class::Int => {
                        self.ins(|e| {
                            e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, sret_temp + XV_INT);
                            e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                        });
                    }
                    Class::Bool => {
                        self.ins(|e| {
                            e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, sret_temp + XV_BOOL);
                            e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                        });
                    }
                    Class::Str => {
                        self.ins(|e| {
                            e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, sret_temp + XV_STR);
                            e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                        });
                    }
                    Class::Ptr => {
                        self.ins(|e| {
                            e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, sret_temp + XV_STR);
                            e.mov_mem_reg(X86Register::Rbp, dst_disp, X86Register::Rax);
                        });
                    }
                    Class::Void => {}
                }
                Ok(())
            }
            Class::Float => {
                if dst_class == Class::XValue {
                    self.build_xvalue_at(dst_disp, Payload::Float);
                } else if dst_class == Class::Float {
                    self.store_float(dst, 0)?;
                } else {
                    self.ins(|e| {
                        e.cvttsd2si(X86Register::Rax, 0);
                    });
                    if dst_class == Class::Bool {
                        self.bool_normalize_rax();
                    }
                    self.store_int(dst, X86Register::Rax)?;
                }
                Ok(())
            }
            _ => {
                // 整数类返回（rax）。
                if dst_class == Class::XValue {
                    if ret == Class::Ptr {
                        let tid = self.ptr_type_id(dst);
                        self.build_ptr_xvalue_at(dst_disp, tid);
                    } else {
                        let payload = match ret {
                            Class::Bool => Payload::Bool,
                            Class::Str => Payload::Str,
                            _ => Payload::Int,
                        };
                        self.build_xvalue_at(dst_disp, payload);
                    }
                } else if dst_class == Class::Float {
                    self.ins(|e| {
                        e.cvtsi2sd(0, X86Register::Rax);
                    });
                    self.store_float(dst, 0)?;
                } else {
                    if dst_class == Class::Bool {
                        self.bool_normalize_rax();
                    }
                    self.store_int(dst, X86Register::Rax)?;
                }
                Ok(())
            }
        }
    }
}

// ---------------------------------------------------------------------------
// 边/过渡、函数与模块入口
// ---------------------------------------------------------------------------

impl<'m, 'c> FnEmitter<'m, 'c> {
    fn dispatch_label(&self) -> String {
        format!("{}.dispatch", self.fn_label)
    }

    fn ret_label(&self) -> String {
        format!("{}.ret", self.fn_label)
    }

    fn emit_edge(&mut self, edge: &x_xir::Edge) -> Result<()> {
        let mut pending: Vec<(usize, ValueId)> = Vec::new();
        for (i, assignment) in edge.assignments.iter().enumerate() {
            if self.class(assignment.value) == Class::Void {
                continue;
            }
            let Some(&temp) = self.temps.get(i) else {
                return Err(EmitError::Write("边临时槽不足".to_string()));
            };
            let slot_class = self.class(assignment.slot);
            self.convert_to_slot(assignment.value, slot_class, temp)?;
            pending.push((i, assignment.slot));
        }
        for (i, slot) in pending {
            let temp = self.temps[i];
            self.copy_to_value(temp, slot)?;
        }
        let state_disp = self.state_disp;
        let target = edge.target.index() as i32;
        self.ins(|e| {
            e.mov_reg_imm32(X86Register::Eax, target);
            e.mov_mem_reg(X86Register::Rbp, state_disp, X86Register::Rax);
        });
        let dl = self.dispatch_label();
        self.em.jmp_label(&dl);
        Ok(())
    }

    fn emit_transition(&mut self, state: &x_xir::StructuredState) -> Result<()> {
        match &state.transition {
            x_xir::Transition::Goto(edge) => self.emit_edge(edge),
            x_xir::Transition::CondBranch {
                condition,
                then_edge,
                else_edge,
            } => {
                let lthen = self.fresh("then");
                self.load_int(*condition, X86Register::Rax)?;
                self.ins(|e| {
                    e.test_reg_reg(X86Register::Rax, X86Register::Rax);
                });
                self.em.jcc_label(Condition::NE, &lthen);
                self.emit_edge(else_edge)?;
                self.em.define_label(&lthen);
                self.emit_edge(then_edge)
            }
            x_xir::Transition::Switch {
                value,
                cases,
                default,
            } => {
                let ptr_a = self.ptr_a;
                self.load_int(*value, X86Register::Rax)?;
                self.ins(|e| {
                    e.mov_mem_reg(X86Register::Rbp, ptr_a, X86Register::Rax);
                });
                let mut case_labels: Vec<String> = Vec::new();
                for _ in cases {
                    case_labels.push(self.fresh("case"));
                }
                for ((label_value, _), clabel) in cases.iter().zip(case_labels.iter()) {
                    self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, ptr_a);
                    });
                    let lv = *label_value;
                    self.ins(|e| {
                        e.cmp_reg_imm32(X86Register::Rax, lv);
                    });
                    self.em.jcc_label(Condition::E, clabel);
                }
                self.emit_edge(default)?;
                for ((_, edge), clabel) in cases.iter().zip(case_labels.iter()) {
                    self.em.define_label(clabel);
                    self.emit_edge(edge)?;
                }
                Ok(())
            }
            x_xir::Transition::Return { value } => {
                if let Some(v) = value {
                    if self.ret_class != Class::Void {
                        self.emit_return_value(*v)?;
                    }
                }
                let rl = self.ret_label();
                self.em.jmp_label(&rl);
                Ok(())
            }
            x_xir::Transition::Unreachable => {
                let msg = self.em.msg_unreach;
                self.fail_call(msg);
                let rl = self.ret_label();
                self.em.jmp_label(&rl);
                Ok(())
            }
        }
    }

    fn emit_return_value(&mut self, value: ValueId) -> Result<()> {
        // sret：XValue 返回——隐藏指针是物理参数 0，落独立槽 sret_ptr_disp
        //（与 params[0] 内容槽分离，避免首参为 XValue 时互相覆盖）。
        if self.ret_class == Class::XValue {
            let ptr_disp = self.sret_ptr_disp;
            let src_disp = self.disp(value)?;
            self.ins(|e| {
                e.mov_reg_mem(X86Register::R10, X86Register::Rbp, ptr_disp);
            });
            for off in [0, 8, 16, 24, 32] {
                self.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src_disp + off);
                    e.mov_mem_reg(X86Register::R10, off, X86Register::Rax);
                });
            }
            self.ins(|e| {
                e.mov_reg_reg(X86Register::Rax, X86Register::R10);
            });
            return Ok(());
        }
        match self.class(value) {
            Class::Void => Ok(()),
            Class::Float => self.load_float(value, 0),
            Class::XValue => {
                let src = self.disp(value)?;
                match self.ret_class {
                    Class::Float => self.ins(|e| {
                        e.movsd_xmm_mem(0, X86Register::Rbp, src + XV_FLOAT);
                    }),
                    Class::Bool => {
                        self.ins(|e| {
                            e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src + XV_BOOL);
                        });
                    }
                    Class::Str => self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src + XV_STR);
                    }),
                    _ => self.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, src + XV_INT);
                    }),
                }
                Ok(())
            }
            _ => {
                if self.ret_class == Class::Float {
                    self.load_float(value, 0)
                } else {
                    self.load_int(value, X86Register::Rax)?;
                    if self.ret_class == Class::Bool {
                        self.bool_normalize_rax();
                    }
                    Ok(())
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------
// Relooper 树发射（直跳布局）
// ---------------------------------------------------------------------------
// `reloop_region` 证明 CFG 可归约/结构化时，按树序平铺发射基本块：
// 落通即物理相邻，循环经旋转（头 ops 前置、底边重算头 ops 后跳回
// 条件检查点），`continue` = 边赋值 + 头 ops + 跳检查点，`break` = 跳
// 循环出口边。任一节点形状不可证即整体回退 dispatch（调用方快照回滚），
// 绝不近似。

#[derive(Clone, Copy, PartialEq, Eq)]
enum TreeEdgeControl {
    Fallthrough,
    ContinueHeader { depth: usize },
    BreakLoop { depth: usize },
}

/// 循环栈条目：头块、出口目标块，以及检查点/出口标签。
struct TreeLoopInfo {
    header: BlockId,
    exit: BlockId,
    check_label: String,
    exit_label: String,
}

/// 节点序列的终结方式：落通到下一序列，或所有路径已转移控制
/// （continue/break/return/unreachable），尾随代码不可达。
#[derive(Clone, Copy, PartialEq, Eq)]
enum TreeEnd {
    Fallthrough,
    Terminated,
}

/// 按外层循环栈（最内层在尾）分类边目标；`None` = 需要 dispatch 回退。
fn tree_edge_control(
    target: BlockId,
    loops: &[TreeLoopInfo],
    branch_nonempty: bool,
) -> Option<TreeEdgeControl> {
    let innermost = loops.len().saturating_sub(1);
    for (depth, info) in loops.iter().enumerate() {
        let is_header = target == info.header;
        let is_exit = target == info.exit;
        if is_header || is_exit {
            if depth != innermost || branch_nonempty {
                return None;
            }
            return Some(if is_header {
                TreeEdgeControl::ContinueHeader { depth }
            } else {
                TreeEdgeControl::BreakLoop { depth }
            });
        }
    }
    Some(TreeEdgeControl::Fallthrough)
}

impl<'m, 'c> FnEmitter<'m, 'c> {
    fn emit_tree_block_ops(&mut self, blocks: &[Block], block: BlockId) -> Result<()> {
        for op in &blocks[block.index()].ops {
            self.emit_op(op)?;
        }
        Ok(())
    }

    /// 边赋值（临时槽中转保并行 phi 语义），不跳转让位。
    fn emit_tree_assignments(&mut self, edge: &x_xir::Edge) -> Result<()> {
        let mut pending: Vec<(usize, ValueId)> = Vec::new();
        for (i, assignment) in edge.assignments.iter().enumerate() {
            if self.class(assignment.value) == Class::Void {
                continue;
            }
            let Some(&temp) = self.temps.get(i) else {
                return Err(EmitError::Write("边临时槽不足".to_string()));
            };
            let slot_class = self.class(assignment.slot);
            self.convert_to_slot(assignment.value, slot_class, temp)?;
            pending.push((i, assignment.slot));
        }
        for (i, slot) in pending {
            let temp = self.temps[i];
            self.copy_to_value(temp, slot)?;
        }
        Ok(())
    }

    /// 边赋值 + 循环控制；`None` = 需要 dispatch 回退。
    fn emit_tree_edge(
        &mut self,
        blocks: &[Block],
        loops: &[TreeLoopInfo],
        edge: &x_xir::Edge,
        branch_nonempty: bool,
    ) -> Result<Option<TreeEdgeControl>> {
        let Some(control) = tree_edge_control(edge.target, loops, branch_nonempty) else {
            return Ok(None);
        };
        self.emit_tree_assignments(edge)?;
        match control {
            TreeEdgeControl::Fallthrough => {}
            TreeEdgeControl::BreakLoop { depth } => {
                let label = loops[depth].exit_label.clone();
                self.em.jmp_label(&label);
            }
            TreeEdgeControl::ContinueHeader { depth } => {
                let header = loops[depth].header;
                let check = loops[depth].check_label.clone();
                self.emit_tree_block_ops(blocks, header)?;
                self.em.jmp_label(&check);
            }
        }
        Ok(Some(control))
    }

    fn emit_tree_nodes(
        &mut self,
        blocks: &[Block],
        nodes: &[x_xir::Reloop],
        loops: &mut Vec<TreeLoopInfo>,
    ) -> Result<Option<TreeEnd>> {
        use x_xir::Reloop;
        for node in nodes {
            let node_end = match node {
                Reloop::Step { block, edge } => {
                    self.emit_tree_block_ops(blocks, *block)?;
                    match self.emit_tree_edge(blocks, loops, edge, false)? {
                        Some(TreeEdgeControl::Fallthrough) => TreeEnd::Fallthrough,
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
                    self.emit_tree_block_ops(blocks, *block)?;
                    let lelse = self.fresh("else");
                    let lend = self.fresh("endif");
                    self.load_int(*condition, X86Register::Rax)?;
                    self.ins(|e| {
                        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
                    });
                    self.em.jcc_label(Condition::E, &lelse);
                    let then_control = match self.emit_tree_edge(
                        blocks,
                        loops,
                        then_edge,
                        !then_branch.is_empty(),
                    )? {
                        Some(c) => c,
                        None => return Ok(None),
                    };
                    let then_end = match self.emit_tree_nodes(blocks, then_branch, loops)? {
                        Some(end) => end,
                        None => return Ok(None),
                    };
                    let then_total = if then_control == TreeEdgeControl::Fallthrough {
                        then_end
                    } else {
                        TreeEnd::Terminated
                    };
                    let need_end = then_total == TreeEnd::Fallthrough;
                    if need_end {
                        self.em.jmp_label(&lend);
                    }
                    self.em.define_label(&lelse);
                    let else_control = match self.emit_tree_edge(
                        blocks,
                        loops,
                        else_edge,
                        !else_branch.is_empty(),
                    )? {
                        Some(c) => c,
                        None => return Ok(None),
                    };
                    let else_end = match self.emit_tree_nodes(blocks, else_branch, loops)? {
                        Some(end) => end,
                        None => return Ok(None),
                    };
                    let else_total = if else_control == TreeEdgeControl::Fallthrough {
                        else_end
                    } else {
                        TreeEnd::Terminated
                    };
                    if need_end {
                        self.em.define_label(&lend);
                    }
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
                    let check_label = self.fresh("loopcheck");
                    let exit_label = self.fresh("loopexit");
                    // 头 ops 落通进入；检查点在其后（底边重算头 ops 后跳回此处）。
                    self.emit_tree_block_ops(blocks, *header)?;
                    self.em.define_label(&check_label);
                    self.load_int(*condition, X86Register::Rax)?;
                    self.ins(|e| {
                        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
                    });
                    self.em.jcc_label(Condition::E, &exit_label);
                    self.emit_tree_assignments(body_edge)?;
                    loops.push(TreeLoopInfo {
                        header: *header,
                        exit: exit_edge.target,
                        check_label: check_label.clone(),
                        exit_label: exit_label.clone(),
                    });
                    let body_end = self.emit_tree_nodes(blocks, body, loops)?;
                    loops.pop();
                    let body_end = match body_end {
                        Some(end) => end,
                        None => return Ok(None),
                    };
                    if body_end == TreeEnd::Fallthrough {
                        // 旋转循环：底边重算头 ops，跳回检查点。
                        self.emit_tree_block_ops(blocks, *header)?;
                        self.em.jmp_label(&check_label);
                    }
                    self.em.define_label(&exit_label);
                    match self.emit_tree_edge(blocks, loops, exit_edge, false)? {
                        Some(TreeEdgeControl::Fallthrough) => TreeEnd::Fallthrough,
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
                    self.emit_tree_block_ops(blocks, *block)?;
                    let ptr_a = self.ptr_a;
                    self.load_int(*value, X86Register::Rax)?;
                    self.ins(|e| {
                        e.mov_mem_reg(X86Register::Rbp, ptr_a, X86Register::Rax);
                    });
                    let lend = self.fresh("swend");
                    let mut case_labels: Vec<String> = Vec::new();
                    for _ in cases {
                        case_labels.push(self.fresh("case"));
                    }
                    for ((label_value, _, _), clabel) in cases.iter().zip(case_labels.iter()) {
                        self.ins(|e| {
                            e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, ptr_a);
                        });
                        let lv = *label_value;
                        self.ins(|e| {
                            e.cmp_reg_imm32(X86Register::Rax, lv);
                        });
                        self.em.jcc_label(Condition::E, clabel);
                    }
                    let mut all_terminated = true;
                    let mut any_jump_to_end = false;
                    // default 落通臂。
                    let default_control = match self.emit_tree_edge(
                        blocks,
                        loops,
                        &default.0,
                        !default.1.is_empty(),
                    )? {
                        Some(c) => c,
                        None => return Ok(None),
                    };
                    let default_end = match self.emit_tree_nodes(blocks, &default.1, loops)? {
                        Some(end) => end,
                        None => return Ok(None),
                    };
                    if default_control == TreeEdgeControl::Fallthrough
                        && default_end == TreeEnd::Fallthrough
                    {
                        all_terminated = false;
                        any_jump_to_end = true;
                        self.em.jmp_label(&lend);
                    }
                    for ((_, edge, branch), clabel) in cases.iter().zip(case_labels.iter()) {
                        self.em.define_label(clabel);
                        let control =
                            match self.emit_tree_edge(blocks, loops, edge, !branch.is_empty())? {
                                Some(c) => c,
                                None => return Ok(None),
                            };
                        let branch_end = match self.emit_tree_nodes(blocks, branch, loops)? {
                            Some(end) => end,
                            None => return Ok(None),
                        };
                        if control == TreeEdgeControl::Fallthrough
                            && branch_end == TreeEnd::Fallthrough
                        {
                            all_terminated = false;
                            any_jump_to_end = true;
                            self.em.jmp_label(&lend);
                        }
                    }
                    if any_jump_to_end {
                        self.em.define_label(&lend);
                    }
                    if all_terminated {
                        TreeEnd::Terminated
                    } else {
                        TreeEnd::Fallthrough
                    }
                }
                Reloop::Return { block, value } => {
                    self.emit_tree_block_ops(blocks, *block)?;
                    if let Some(v) = value {
                        if self.ret_class != Class::Void {
                            self.emit_return_value(*v)?;
                        }
                    }
                    let rl = self.ret_label();
                    self.em.jmp_label(&rl);
                    TreeEnd::Terminated
                }
                Reloop::Unreachable { block } => {
                    self.emit_tree_block_ops(blocks, *block)?;
                    let msg = self.em.msg_unreach;
                    self.fail_call(msg);
                    let rl = self.ret_label();
                    self.em.jmp_label(&rl);
                    TreeEnd::Terminated
                }
            };
            if node_end == TreeEnd::Terminated {
                // 本序列其余节点不可达。
                return Ok(Some(TreeEnd::Terminated));
            }
        }
        Ok(Some(TreeEnd::Fallthrough))
    }
}

/// 发射一个 XIR 函数；返回 (符号名, text 起点, 大小)。
fn emit_function(
    em: &mut Emitter<'_>,
    name: &str,
    blocks: &[Block],
    flow: &x_xir::StructuredFlow,
    max_temps: usize,
) -> Result<(String, u64, u64)> {
    let context: &Context = em.context;
    let mut arg_slots: HashMap<ValueId, ValueId> = HashMap::new();
    let mut slot_arg: HashMap<ValueId, ValueId> = HashMap::new();
    for (block, state) in blocks.iter().zip(flow.states.iter()) {
        for (&arg, slot) in block.args.iter().zip(state.args.iter()) {
            arg_slots.insert(arg, *slot);
            slot_arg.insert(*slot, arg);
        }
    }
    let float_values = compute_float_values(context, blocks, flow, &slot_arg);
    let global_refs = collect_global_refs(context, blocks, &em.globals);
    let fn_globals: HashMap<ValueId, (String, Class)> = global_refs
        .iter()
        .map(|(&v, n)| {
            (
                v,
                (
                    n.clone(),
                    em.globals
                        .get(n)
                        .map(|info| info.class)
                        .unwrap_or(Class::XValue),
                ),
            )
        })
        .collect();
    let ret_class = fn_return_class(context, &float_values, blocks, &global_refs, &em.globals);
    let fn_label = if name == "main" {
        "fn.__x_main".to_string()
    } else {
        format!("fn.{name}")
    };
    let symbol_name = if name == "main" {
        "__x_main".to_string()
    } else {
        name.to_string()
    };

    // 槽位分配（全部按类宽 8 对齐）。
    let mut fe = FnEmitter {
        em,
        slots: HashMap::new(),
        classes: HashMap::new(),
        globals: fn_globals,
        float_values,
        ret_class,
        fn_label: fn_label.clone(),
        state_disp: 0,
        temps: Vec::new(),
        scratch_xv: 0,
        sret_temp: 0,
        ptr_a: 0,
        ptr_b: 0,
        sret_ptr_disp: 0,
        label_seq: 0,
    };
    let mut cursor: i32 = 0;
    let mut alloc = |width: i32| -> i32 {
        cursor += width;
        -cursor
    };
    for state in &flow.states {
        for &slot in &state.args {
            let c = fe.eff_class(slot);
            let w = c.slot_width();
            if w > 0 {
                let d = alloc(w);
                fe.slots.insert(slot, d);
                fe.classes.insert(slot, c);
            }
        }
    }
    for block in blocks {
        for &arg in &block.args {
            if let Some(&slot) = arg_slots.get(&arg) {
                if let Some(&d) = fe.slots.get(&slot) {
                    fe.slots.insert(arg, d);
                }
                if let Some(&c) = fe.classes.get(&slot) {
                    fe.classes.insert(arg, c);
                }
            }
        }
        for op in &block.ops {
            for &result in &op.results {
                let c = fe.eff_class(result);
                let w = c.slot_width();
                if w > 0 && !fe.slots.contains_key(&result) {
                    let d = alloc(w);
                    fe.slots.insert(result, d);
                    fe.classes.insert(result, c);
                }
            }
        }
    }
    fe.state_disp = alloc(8);
    for _ in 0..max_temps {
        let d = alloc(XVALUE_SIZE);
        fe.temps.push(d);
    }
    fe.scratch_xv = alloc(XVALUE_SIZE);
    fe.sret_temp = alloc(XVALUE_SIZE);
    fe.sret_ptr_disp = alloc(8);
    fe.ptr_a = alloc(8);
    fe.ptr_b = alloc(8);
    let frame = (cursor + 15) / 16 * 16;

    let abi = fe.abi();
    let fn_start = fe.em.here();
    fe.em.define_label(&fn_label);
    fe.ins(|e| {
        e.push_reg(X86Register::Rbp);
        e.mov_reg_reg(X86Register::Rbp, X86Register::Rsp);
    });
    if frame > 0 {
        fe.ins(|e| {
            e.sub_reg_imm32(X86Register::Rsp, frame);
        });
    }
    // 参数落槽（sret 隐藏指针作为物理参数 0）。
    // 物理参数：sret 隐藏指针为首（类 Int，落 sret_ptr_disp 独立槽），
    // 其余为真实参数（落参数槽）。XValue 参数按指针传递，落地时整取
    // 40B 到参数槽——否则槽内只有 caller 临时槽的指针，内容读取错位。
    #[derive(Clone, Copy)]
    enum PhysDst {
        Sret,
        Param(ValueId),
    }
    let mut phys: Vec<(Class, PhysDst)> = Vec::new();
    if ret_class == Class::XValue {
        phys.push((Class::Int, PhysDst::Sret));
    }
    for &p in &flow.params {
        phys.push((fe.class(p), PhysDst::Param(p)));
    }
    match abi {
        NativeAbi::SysV => {
            let (mut ni, mut nf, mut ns) = (0usize, 0usize, 0usize);
            for (class, dst) in phys.iter() {
                let sdisp = match dst {
                    PhysDst::Sret => fe.sret_ptr_disp,
                    PhysDst::Param(v) => match fe.slots.get(v) {
                        Some(&d) => d,
                        None => continue,
                    },
                };
                let is_param = matches!(dst, PhysDst::Param(_));
                if *class == Class::Float {
                    if nf < 8 {
                        let xmm = nf as u8;
                        fe.ins(|e| {
                            e.movsd_mem_xmm(X86Register::Rbp, sdisp, xmm);
                        });
                        nf += 1;
                    } else {
                        // 栈参在 [rbp+16+8k]，经 xmm0 中转。
                        let off = 16 + 8 * ns as i32;
                        fe.ins(|e| {
                            e.movsd_xmm_mem(0, X86Register::Rbp, off);
                            e.movsd_mem_xmm(X86Register::Rbp, sdisp, 0);
                        });
                        ns += 1;
                    }
                } else if ni < 6 {
                    let reg = SYSV_INT_REGS[ni];
                    fe.ins(|e| {
                        e.mov_mem_reg(X86Register::Rbp, sdisp, reg);
                    });
                    if is_param && *class == Class::XValue {
                        fe.ins(|e| {
                            e.mov_reg_reg(X86Register::R10, reg);
                        });
                        for o in [0, 8, 16, 24, 32] {
                            fe.ins(|e| {
                                e.mov_reg_mem(X86Register::Rax, X86Register::R10, o);
                                e.mov_mem_reg(X86Register::Rbp, sdisp + o, X86Register::Rax);
                            });
                        }
                    }
                    ni += 1;
                } else {
                    let off = 16 + 8 * ns as i32;
                    fe.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, off);
                        e.mov_mem_reg(X86Register::Rbp, sdisp, X86Register::Rax);
                    });
                    if is_param && *class == Class::XValue {
                        fe.ins(|e| {
                            e.mov_reg_reg(X86Register::R10, X86Register::Rax);
                        });
                        for o in [0, 8, 16, 24, 32] {
                            fe.ins(|e| {
                                e.mov_reg_mem(X86Register::Rax, X86Register::R10, o);
                                e.mov_mem_reg(X86Register::Rbp, sdisp + o, X86Register::Rax);
                            });
                        }
                    }
                    ns += 1;
                }
            }
        }
        NativeAbi::Win64 => {
            for (pos, (class, dst)) in phys.iter().enumerate() {
                let sdisp = match dst {
                    PhysDst::Sret => fe.sret_ptr_disp,
                    PhysDst::Param(v) => match fe.slots.get(v) {
                        Some(&d) => d,
                        None => continue,
                    },
                };
                let is_param = matches!(dst, PhysDst::Param(_));
                if *class == Class::Float {
                    if pos < 4 {
                        let xmm = pos as u8;
                        fe.ins(|e| {
                            e.movsd_mem_xmm(X86Register::Rbp, sdisp, xmm);
                        });
                    } else {
                        let off = 16 + 8 * pos as i32;
                        fe.ins(|e| {
                            e.movsd_xmm_mem(0, X86Register::Rbp, off);
                            e.movsd_mem_xmm(X86Register::Rbp, sdisp, 0);
                        });
                    }
                } else if pos < 4 {
                    let reg = WIN64_INT_REGS[pos];
                    fe.ins(|e| {
                        e.mov_mem_reg(X86Register::Rbp, sdisp, reg);
                    });
                    if is_param && *class == Class::XValue {
                        fe.ins(|e| {
                            e.mov_reg_reg(X86Register::R10, reg);
                        });
                        for o in [0, 8, 16, 24, 32] {
                            fe.ins(|e| {
                                e.mov_reg_mem(X86Register::Rax, X86Register::R10, o);
                                e.mov_mem_reg(X86Register::Rbp, sdisp + o, X86Register::Rax);
                            });
                        }
                    }
                } else {
                    let off = 16 + 8 * pos as i32;
                    fe.ins(|e| {
                        e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, off);
                        e.mov_mem_reg(X86Register::Rbp, sdisp, X86Register::Rax);
                    });
                    if is_param && *class == Class::XValue {
                        fe.ins(|e| {
                            e.mov_reg_reg(X86Register::R10, X86Register::Rax);
                        });
                        for o in [0, 8, 16, 24, 32] {
                            fe.ins(|e| {
                                e.mov_reg_mem(X86Register::Rax, X86Register::R10, o);
                                e.mov_mem_reg(X86Register::Rbp, sdisp + o, X86Register::Rax);
                            });
                        }
                    }
                }
            }
        }
    }
    // 优先 relooper 树发射（直跳平铺布局）；形状不可证时快照回滚，
    // 整函数改走 dispatch 状态机（回滚截断 text/fixups/relocations 并
    // 恢复标签表；期间追加的 rodata 内容与 extern 符号记录无害，但
    // reloc 的 text 偏移在截断后失效，必须一并截断，否则链接器会把
    // 分发代码中当偏移处的字节当作重定位字段修补）。
    let mut tree_ok = false;
    if let Some(tree) = reloop_region(flow) {
        let text_len = fe.em.obj.text.len();
        let fixups_len = fe.em.fixups.len();
        let relocs_len = fe.em.obj.relocations.len();
        let labels_snapshot = fe.em.labels.clone();
        let seq_snapshot = fe.label_seq;
        let mut loops: Vec<TreeLoopInfo> = Vec::new();
        match fe.emit_tree_nodes(blocks, &tree, &mut loops)? {
            Some(_) => tree_ok = true,
            None => {
                fe.em.obj.text.truncate(text_len);
                fe.em.fixups.truncate(fixups_len);
                fe.em.obj.relocations.truncate(relocs_len);
                fe.em.labels = labels_snapshot;
                fe.label_seq = seq_snapshot;
            }
        }
    }
    if !tree_ok {
        // state = 0（入口块索引 0；structure_region 的 states[0] 即入口）。
        let entry_index = flow.entry.index();
        let (sstate_disp, sdisp_label) = (fe.state_disp, fe.dispatch_label());
        fe.ins(|e| {
            e.mov_reg_imm32(X86Register::Eax, entry_index as i32);
            e.mov_mem_reg(X86Register::Rbp, sstate_disp, X86Register::Rax);
        });
        fe.em.define_label(&sdisp_label);
        fe.ins(|e| {
            e.mov_reg_mem(X86Register::Rax, X86Register::Rbp, sstate_disp);
        });
        for (i, _) in flow.states.iter().enumerate() {
            fe.ins(|e| {
                e.cmp_reg_imm32(X86Register::Rax, i as i64);
            });
            let slabel = format!("{}.s{}", fe.fn_label, i);
            fe.em.jcc_label(Condition::E, &slabel);
        }
        let unreach = fe.em.msg_unreach;
        fe.fail_call(unreach);
        for (i, state) in flow.states.iter().enumerate() {
            let slabel = format!("{}.s{}", fe.fn_label, i);
            fe.em.define_label(&slabel);
            for op in &blocks[i].ops {
                fe.emit_op(op)?;
            }
            fe.emit_transition(state)?;
        }
    }
    let rlabel = fe.ret_label();
    fe.em.define_label(&rlabel);
    fe.ins(|e| {
        e.mov_reg_reg(X86Register::Rsp, X86Register::Rbp);
        e.pop_reg(X86Register::Rbp);
        e.ret();
    });
    let size = fe.em.here() - fn_start;
    Ok((symbol_name, fn_start, size))
}

// ---------------------------------------------------------------------------
// 运行时助手（同一 .text 内的私有标签，仅内部调用）
// ---------------------------------------------------------------------------

/// Win64 影子空间（32B）：CRT 函数入口会把 rcx/rdx/r8/r9 存进
/// 调用方栈顶的 32B 保留区（varargs 家）。助手直接调用 CRT
/// （printf/malloc/realloc…）时，该保留区必须落在 rsp 之下、
/// 不得覆盖已保存的寄存器槽：序言预留 48B（16 对齐 + 32 影子），
/// 分支内再压寄存器者于其上另加 32B 垫片（见各分支 sub）。
/// SysV 无影子空间，垫片仅为栈空间且保持 16 对齐。
fn helper_prologue(em: &mut Emitter<'_>) {
    em.ins(|e| {
        e.push_reg(X86Register::Rbp);
        e.mov_reg_reg(X86Register::Rbp, X86Register::Rsp);
        e.push_reg(X86Register::Rbx);
        e.push_reg(X86Register::R12);
        e.sub_reg_imm32(X86Register::Rsp, 48);
    });
}

fn helper_epilogue(em: &mut Emitter<'_>) {
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 48);
        e.pop_reg(X86Register::R12);
        e.pop_reg(X86Register::Rbx);
        e.mov_reg_reg(X86Register::Rsp, X86Register::Rbp);
        e.pop_reg(X86Register::Rbp);
        e.ret();
    });
}

/// `printf("%s", s)`：s 约定已在 a1 中（SysV 需置 eax=0）。
fn printf_s_at(em: &mut Emitter<'_>, a0: X86Register, abi: NativeAbi) {
    let fmt_s = em.fmt_s;
    em.lea_rodata(a0, fmt_s);
    if abi == NativeAbi::SysV {
        em.ins(|e| {
            e.mov_reg_imm32(X86Register::Eax, 0);
        });
    }
    em.call_extern("printf");
}

/// 打印堆块字段（基址在 rbx；Ptr 字段经 __x_print_ptr 栈帧临时 XValue 槽装箱）。
/// 仅被 `__x_print_ptr` 生成代码调用，临时槽约定为 `[rsp+8]`（40B）。
fn print_field_at(
    em: &mut Emitter<'_>,
    base: X86Register,
    field: &NativeField,
    decls: &[NativeStructDecl],
) {
    let abi = em.config.abi;
    let (a0, a1) = match abi {
        NativeAbi::SysV => (X86Register::Rdi, X86Register::Rsi),
        NativeAbi::Win64 => (X86Register::Rcx, X86Register::Rdx),
    };
    match field.class {
        Class::Void => {
            let unit = em.str_unit;
            em.lea_rodata(a1, unit);
            printf_s_at(em, a0, abi);
        }
        Class::XValue => {
            em.ins(|e| {
                e.lea_reg_mem(a0, base, field.offset);
            });
            em.call_label("__x_print_value_inline");
        }
        Class::Int => {
            let fmt = em.fmt_lld_nl;
            em.lea_rodata(a0, fmt);
            em.ins(|e| {
                e.mov_reg_mem(a1, base, field.offset);
            });
            if abi == NativeAbi::SysV {
                em.ins(|e| {
                    e.mov_reg_imm32(X86Register::Eax, 0);
                });
            }
            em.call_extern("printf");
        }
        Class::Float => {
            let sfx = em.here();
            let lg = format!("__x_print_ptr.f{sfx}.g");
            let lprf = format!("__x_print_ptr.f{sfx}.prf");
            em.ins(|e| {
                e.movsd_xmm_mem(0, base, field.offset);
                e.cvttsd2si(X86Register::Rax, 0);
                e.cvtsi2sd(1, X86Register::Rax);
                e.ucomisd(0, 1);
            });
            em.jp_label(&lg);
            em.jcc_label(Condition::NE, &lg);
            let f1 = em.fmt_f1_nl;
            em.lea_rodata(X86Register::Rax, f1);
            em.jmp_label(&lprf);
            em.define_label(&lg);
            let fg = em.fmt_g_nl;
            em.lea_rodata(X86Register::Rax, fg);
            em.define_label(&lprf);
            match abi {
                NativeAbi::SysV => {
                    em.ins(|e| {
                        e.mov_reg_reg(X86Register::Rdi, X86Register::Rax);
                        e.mov_reg_imm32(X86Register::Eax, 1);
                    });
                }
                NativeAbi::Win64 => {
                    em.ins(|e| {
                        e.mov_reg_reg(X86Register::Rcx, X86Register::Rax);
                        e.movapd_reg_reg(1, 0);
                        e.movq_gpr_xmm(X86Register::Rdx, 0);
                    });
                }
            }
            em.call_extern("printf");
        }
        Class::Bool => {
            let sfx = em.here();
            let lf = format!("__x_print_ptr.b{sfx}.false");
            let ld = format!("__x_print_ptr.b{sfx}.done");
            em.ins(|e| {
                e.mov_reg_mem(X86Register::Rax, base, field.offset);
                e.cmp_reg_imm32(X86Register::Rax, 0);
            });
            em.jcc_label(Condition::E, &lf);
            let t = em.str_true;
            em.lea_rodata(a1, t);
            printf_s_at(em, a0, abi);
            em.jmp_label(&ld);
            em.define_label(&lf);
            let f = em.str_false;
            em.lea_rodata(a1, f);
            printf_s_at(em, a0, abi);
            em.define_label(&ld);
        }
        Class::Str => {
            let sfx = em.here();
            let lgo = format!("__x_print_ptr.s{sfx}.go");
            em.ins(|e| {
                e.mov_reg_mem(a1, base, field.offset);
                e.test_reg_reg(a1, a1);
            });
            em.jcc_label(Condition::NE, &lgo);
            let empty = em.str_empty;
            em.lea_rodata(a1, empty);
            em.define_label(&lgo);
            printf_s_at(em, a0, abi);
        }
        Class::Ptr => {
            let tid = {
                let ctx: &Context = em.context;
                let name = match &field.ty {
                    Type::Pointer(inner) => match ctx.types.get(*inner) {
                        Some(Type::Struct { name, .. }) => ctx.resolve(*name).map(str::to_string),
                        _ => None,
                    },
                    _ => None,
                };
                name.and_then(|n| decls.iter().position(|d| d.name == n))
                    .map_or(0i64, |i| i as i64)
            };
            em.ins(|e| {
                e.mov_reg_mem(X86Register::Rax, base, field.offset);
                e.mov_mem_reg(X86Register::Rsp, 8 + XV_STR, X86Register::Rax);
                e.mov_reg_imm32(X86Register::Ecx, tid as i32);
                e.mov_mem_reg(X86Register::Rsp, 8 + XV_INT, X86Register::Rcx);
                e.xor_reg_reg(X86Register::Rcx, X86Register::Rcx);
                e.mov_mem_reg(X86Register::Rsp, 8 + XV_FLOAT, X86Register::Rcx);
                e.mov_mem_reg(X86Register::Rsp, 8 + XV_BOOL, X86Register::Rcx);
                e.mov_reg_imm32(X86Register::Eax, TAG_PTR as i32);
                e.mov_mem_reg(X86Register::Rsp, 8 + XV_TAG, X86Register::Rax);
                e.lea_reg_mem(a0, X86Register::Rsp, 8);
            });
            em.call_label("__x_print_value_inline");
        }
    }
}

fn emit_helpers(em: &mut Emitter<'_>) {
    let abi = em.config.abi;
    let (a0, a1) = match abi {
        NativeAbi::SysV => (X86Register::Rdi, X86Register::Rsi),
        NativeAbi::Win64 => (X86Register::Rcx, X86Register::Rdx),
    };
    // __x_fail(msg)：fprintf(stderr, "%s", msg) 后 exit(1)（错误走 stderr，与解释器一致）。
    em.define_label("__x_fail");
    helper_prologue(em);
    em.ins(|e| {
        e.mov_reg_reg(X86Register::R12, a0);
    });
    match abi {
        NativeAbi::SysV => {
            em.mov_load_symbol(X86Register::Rbx, "stderr");
        }
        NativeAbi::Win64 => {
            em.ins(|e| {
                e.mov_reg_imm32(X86Register::Ecx, 2);
            });
            em.call_extern("__acrt_iob_func");
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rbx, X86Register::Rax);
            });
        }
    }
    let fmt_s = em.fmt_s;
    match abi {
        NativeAbi::SysV => {
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rdi, X86Register::Rbx);
            });
            em.lea_rodata(X86Register::Rsi, fmt_s);
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rdx, X86Register::R12);
                e.mov_reg_imm32(X86Register::Eax, 0);
            });
        }
        NativeAbi::Win64 => {
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rcx, X86Register::Rbx);
            });
            em.lea_rodata(X86Register::Rdx, fmt_s);
            em.ins(|e| {
                e.mov_reg_reg(X86Register::R8, X86Register::R12);
            });
        }
    }
    em.call_extern("fprintf");
    let exit_arg = match abi {
        NativeAbi::SysV => X86Register::Edi,
        NativeAbi::Win64 => X86Register::Ecx,
    };
    em.ins(|e| {
        e.mov_reg_imm32(exit_arg, 1);
    });
    em.call_extern("exit");
    em.ins(|e| {
        e.emit_byte(0xCC);
    });
    // __x_print_value_inline(ptr)：无尾换行打印（集合元素递归用）；
    // __x_print_value 在其后补一个换行（调用点保持不变）。
    em.define_label("__x_print_value_inline");
    helper_prologue(em);
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_TAG);
    });
    let (lint, lfloat, lbool, lstr, lunit, llist, lmap, lchar, lptr, ldone) = (
        "__x_print_value_inline.int",
        "__x_print_value_inline.float",
        "__x_print_value_inline.bool",
        "__x_print_value_inline.str",
        "__x_print_value_inline.unit",
        "__x_print_value_inline.list",
        "__x_print_value_inline.map",
        "__x_print_value_inline.char",
        "__x_print_value_inline.ptr",
        "__x_print_value_inline.done",
    );
    for (tag, label) in [
        (0i64, lint),
        (1, lfloat),
        (2, lbool),
        (3, lstr),
        (4, lunit),
        (TAG_LIST, llist),
        (TAG_MAP, lmap),
        (TAG_CHAR, lchar),
        (TAG_PTR, lptr),
    ] {
        em.ins(|e| {
            e.cmp_reg_imm32(X86Register::Rax, tag);
        });
        em.jcc_label(Condition::E, label);
    }
    em.jmp_label(ldone);
    // int
    em.define_label(lint);
    let fmt_lld = em.fmt_lld_nl;
    em.lea_rodata(a0, fmt_lld);
    em.ins(|e| {
        e.mov_reg_mem(a1, X86Register::Rbx, XV_INT);
    });
    if abi == NativeAbi::SysV {
        em.ins(|e| {
            e.mov_reg_imm32(X86Register::Eax, 0);
        });
    }
    em.call_extern("printf");
    em.jmp_label(ldone);
    // float
    em.define_label(lfloat);
    em.ins(|e| {
        e.movsd_xmm_mem(0, X86Register::Rbx, XV_FLOAT);
        e.cvttsd2si(X86Register::Rax, 0);
        e.cvtsi2sd(1, X86Register::Rax);
        e.ucomisd(0, 1);
    });
    let lg = "__x_print_value.g";
    let lprf = "__x_print_value.prf";
    em.jp_label(lg);
    em.jcc_label(Condition::NE, lg);
    let fmt_f1 = em.fmt_f1_nl;
    em.lea_rodata(X86Register::Rax, fmt_f1);
    em.jmp_label(lprf);
    em.define_label(lg);
    let fmt_g = em.fmt_g_nl;
    em.lea_rodata(X86Register::Rax, fmt_g);
    em.define_label(lprf);
    match abi {
        NativeAbi::SysV => {
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rdi, X86Register::Rax);
                e.mov_reg_imm32(X86Register::Eax, 1);
            });
        }
        NativeAbi::Win64 => {
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rcx, X86Register::Rax);
                e.movapd_reg_reg(1, 0);
                e.movq_gpr_xmm(X86Register::Rdx, 0);
            });
        }
    }
    em.call_extern("printf");
    em.jmp_label(ldone);
    // printf("%s", s)：s 约定已在 a1 中（SysV 需置 eax=0）。
    let printf_s = |em: &mut Emitter<'_>| {
        let fmt_s = em.fmt_s;
        em.lea_rodata(a0, fmt_s);
        if abi == NativeAbi::SysV {
            em.ins(|e| {
                e.mov_reg_imm32(X86Register::Eax, 0);
            });
        }
        em.call_extern("printf");
    };
    // bool
    em.define_label(lbool);
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_BOOL);
        e.cmp_reg_imm32(X86Register::Rax, 0);
    });
    let lfalse = "__x_print_value_inline.false";
    em.jcc_label(Condition::E, lfalse);
    let str_true = em.str_true;
    em.lea_rodata(a1, str_true);
    printf_s(em);
    em.jmp_label(ldone);
    em.define_label(lfalse);
    let str_false = em.str_false;
    em.lea_rodata(a1, str_false);
    printf_s(em);
    em.jmp_label(ldone);
    // str（空指针按 "" 打印，与 `__x_as_str` 一致）
    em.define_label(lstr);
    em.ins(|e| {
        e.mov_reg_mem(a1, X86Register::Rbx, XV_STR);
        e.test_reg_reg(a1, a1);
    });
    let lstrgo = "__x_print_value_inline.strgo";
    em.jcc_label(Condition::NE, lstrgo);
    let str_empty = em.str_empty;
    em.lea_rodata(a1, str_empty);
    em.define_label(lstrgo);
    printf_s(em);
    em.jmp_label(ldone);
    // unit
    em.define_label(lunit);
    let str_unit = em.str_unit;
    em.lea_rodata(a1, str_unit);
    printf_s(em);
    em.jmp_label(ldone);
    // char：putchar(码点)
    em.define_label(lchar);
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_INT);
        e.mov_reg_reg(a0, X86Register::Rax);
    });
    em.call_extern("putchar");
    em.jmp_label(ldone);
    // ptr（TAG_PTR）：块指针与 type_id 交 `__x_print_ptr` 按声明打印。
    em.define_label(lptr);
    em.ins(|e| {
        e.mov_reg_mem(a1, X86Register::Rbx, XV_INT);
        e.mov_reg_mem(a0, X86Register::Rbx, XV_STR);
    });
    em.call_label("__x_print_ptr");
    em.jmp_label(ldone);
    // list：元素为 40B XValue 数组（r13=data，r14=len，r15=i）。
    em.define_label(llist);
    em.ins(|e| {
        e.push_reg(X86Register::R13);
        e.push_reg(X86Register::R14);
        e.push_reg(X86Register::R15);
        e.sub_reg_imm32(X86Register::Rsp, 40);
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_STR);
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "__x_print_value_inline.lempty");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::R13, X86Register::Rax, LIST_DATA_OFF);
        e.mov_reg_mem(X86Register::R14, X86Register::Rax, LIST_LEN_OFF);
    });
    em.jmp_label("__x_print_value_inline.lhave");
    em.define_label("__x_print_value_inline.lempty");
    em.ins(|e| {
        e.xor_reg_reg(X86Register::R13, X86Register::R13);
        e.xor_reg_reg(X86Register::R14, X86Register::R14);
    });
    em.define_label("__x_print_value_inline.lhave");
    em.ins(|e| {
        e.xor_reg_reg(X86Register::R15, X86Register::R15);
    });
    let str_lb = em.str_lb;
    em.lea_rodata(a1, str_lb);
    printf_s(em);
    em.define_label("__x_print_value_inline.loop");
    em.ins(|e| {
        e.cmp_reg_reg(X86Register::R15, X86Register::R14);
    });
    em.jcc_label(Condition::AE, "__x_print_value_inline.end");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::R15, 0);
    });
    em.jcc_label(Condition::E, "__x_print_value_inline.elem");
    let str_comma = em.str_comma;
    em.lea_rodata(a1, str_comma);
    printf_s(em);
    em.define_label("__x_print_value_inline.elem");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rax, X86Register::R15);
        e.lea_reg_base_idx_scaled(X86Register::Rax, X86Register::Rax, X86Register::Rax, 4, 0);
        e.lea_reg_base_idx_scaled(a0, X86Register::R13, X86Register::Rax, 8, 0);
    });
    em.call_label("__x_print_value_inline");
    em.ins(|e| {
        e.inc_reg(X86Register::R15);
    });
    em.jmp_label("__x_print_value_inline.loop");
    em.define_label("__x_print_value_inline.end");
    let str_rb = em.str_rb;
    em.lea_rodata(a1, str_rb);
    printf_s(em);
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 40);
        e.pop_reg(X86Register::R15);
        e.pop_reg(X86Register::R14);
        e.pop_reg(X86Register::R13);
    });
    em.jmp_label(ldone);
    // map：条目 80B（key@0，val@40），格式 `{k: v, ...}`（r13=entries，r14=len，r15=i）。
    em.define_label(lmap);
    em.ins(|e| {
        e.push_reg(X86Register::R13);
        e.push_reg(X86Register::R14);
        e.push_reg(X86Register::R15);
        e.sub_reg_imm32(X86Register::Rsp, 40);
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_STR);
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "__x_print_value_inline.mempty");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::R13, X86Register::Rax, MAP_ENTRIES_OFF);
        e.mov_reg_mem(X86Register::R14, X86Register::Rax, MAP_LEN_OFF);
    });
    em.jmp_label("__x_print_value_inline.mhave");
    em.define_label("__x_print_value_inline.mempty");
    em.ins(|e| {
        e.xor_reg_reg(X86Register::R13, X86Register::R13);
        e.xor_reg_reg(X86Register::R14, X86Register::R14);
    });
    em.define_label("__x_print_value_inline.mhave");
    em.ins(|e| {
        e.xor_reg_reg(X86Register::R15, X86Register::R15);
    });
    let str_lbrace = em.str_lbrace;
    em.lea_rodata(a1, str_lbrace);
    printf_s(em);
    em.define_label("__x_print_value_inline.mloop");
    em.ins(|e| {
        e.cmp_reg_reg(X86Register::R15, X86Register::R14);
    });
    em.jcc_label(Condition::AE, "__x_print_value_inline.mend");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::R15, 0);
    });
    em.jcc_label(Condition::E, "__x_print_value_inline.melem");
    let str_comma = em.str_comma;
    em.lea_rodata(a1, str_comma);
    printf_s(em);
    em.define_label("__x_print_value_inline.melem");
    em.ins(|e| {
        e.imul_reg_imm32(X86Register::Rax, X86Register::R15, MAP_ENTRY_SIZE);
        e.lea_reg_base_idx_scaled(a0, X86Register::R13, X86Register::Rax, 1, MAP_ENTRY_KEY);
    });
    em.call_label("__x_print_value_inline");
    let str_colon = em.str_colon;
    em.lea_rodata(a1, str_colon);
    printf_s(em);
    em.ins(|e| {
        e.imul_reg_imm32(X86Register::Rax, X86Register::R15, MAP_ENTRY_SIZE);
        e.lea_reg_base_idx_scaled(a0, X86Register::R13, X86Register::Rax, 1, MAP_ENTRY_VAL);
    });
    em.call_label("__x_print_value_inline");
    em.ins(|e| {
        e.inc_reg(X86Register::R15);
    });
    em.jmp_label("__x_print_value_inline.mloop");
    em.define_label("__x_print_value_inline.mend");
    let str_rbrace = em.str_rbrace;
    em.lea_rodata(a1, str_rbrace);
    printf_s(em);
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 40);
        e.pop_reg(X86Register::R15);
        e.pop_reg(X86Register::R14);
        e.pop_reg(X86Register::R13);
    });
    em.jmp_label(ldone);
    em.define_label(ldone);
    helper_epilogue(em);
    // __x_print_value(ptr)：inline + 换行（既有调用点不变）。
    em.define_label("__x_print_value");
    helper_prologue(em);
    em.call_label("__x_print_value_inline");
    let nl_arg = match abi {
        NativeAbi::SysV => X86Register::Edi,
        NativeAbi::Win64 => X86Register::Ecx,
    };
    em.ins(|e| {
        e.mov_reg_imm32(nl_arg, 10);
    });
    em.call_extern("putchar");
    helper_epilogue(em);
    // __x_print_ptr(box_ptr a0, type_id a1)：按声明打印聚合（无尾换行）；
    // 枚举打 `Type.Variant(payloads...)`、类/记录打 `Type{f: v, ...}`（与解释器一致）。
    // 栈帧：prologue 后 push r13（started 标志）+ sub rsp,88（56 本地
    // + 32 Win64 影子空间；[rsp+8] 为 Ptr 字段装箱临时 XValue）；
    // done 标签统一回收后走公共 epilogue。
    {
        let decls = em.structs.clone();
        let done = "__x_print_ptr.done";
        em.define_label("__x_print_ptr");
        helper_prologue(em);
        em.ins(|e| {
            e.mov_reg_reg(X86Register::Rbx, a0);
            e.mov_reg_reg(X86Register::R12, a1);
            e.push_reg(X86Register::R13);
            e.sub_reg_imm32(X86Register::Rsp, 88);
        });
        for i in 0..decls.len() {
            em.ins(|e| {
                e.cmp_reg_imm32(X86Register::R12, i as i64);
            });
            em.jcc_label(Condition::E, &format!("__x_print_ptr.arm{i}"));
        }
        em.jmp_label("__x_print_ptr.default");
        em.define_label("__x_print_ptr.default");
        let lt_ptr = em.rodata_str("<ptr>");
        em.lea_rodata(a1, lt_ptr);
        printf_s_at(em, a0, abi);
        em.jmp_label(done);
        for (i, decl) in decls.iter().enumerate() {
            em.define_label(&format!("__x_print_ptr.arm{i}"));
            if !decl.variants.is_empty() {
                let type_dot = em.rodata_str(&format!("{}.", decl.name));
                em.lea_rodata(a1, type_dot);
                printf_s_at(em, a0, abi);
                let have = format!("__x_print_ptr.a{i}.have");
                let unknown = em.rodata_str("?");
                em.ins(|e| {
                    e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, 0);
                });
                for v in 0..decl.variants.len() {
                    em.ins(|e| {
                        e.cmp_reg_imm32(X86Register::Rax, v as i64);
                    });
                    em.jcc_label(Condition::E, &format!("__x_print_ptr.a{i}.v{v}"));
                }
                em.lea_rodata(a1, unknown);
                em.jmp_label(&have);
                for (v, vname) in decl.variants.iter().enumerate() {
                    em.define_label(&format!("__x_print_ptr.a{i}.v{v}"));
                    let off = em.rodata_str(vname);
                    em.lea_rodata(a1, off);
                    em.jmp_label(&have);
                }
                em.define_label(&have);
                printf_s_at(em, a0, abi);
                let lany = format!("__x_print_ptr.a{i}.any");
                let lnone = format!("__x_print_ptr.a{i}.none");
                for f in decl.fields.iter().skip(1) {
                    if f.class == Class::XValue {
                        em.ins(|e| {
                            e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, f.offset);
                            e.cmp_reg_imm32(X86Register::Rax, TAG_UNIT);
                        });
                        em.jcc_label(Condition::NE, &lany);
                    } else {
                        em.jmp_label(&lany);
                    }
                }
                em.jmp_label(&lnone);
                em.define_label(&lany);
                let lparen = em.rodata_str("(");
                em.lea_rodata(a1, lparen);
                printf_s_at(em, a0, abi);
                em.ins(|e| {
                    e.xor_reg_reg(X86Register::R13, X86Register::R13);
                });
                for (j, f) in decl.fields.iter().skip(1).enumerate() {
                    let lskip = format!("__x_print_ptr.a{i}.p{j}.skip");
                    let lsep = format!("__x_print_ptr.a{i}.p{j}.sep");
                    let lnext = format!("__x_print_ptr.a{i}.p{j}.next");
                    if f.class == Class::XValue {
                        em.ins(|e| {
                            e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, f.offset);
                            e.cmp_reg_imm32(X86Register::Rax, TAG_UNIT);
                        });
                        em.jcc_label(Condition::E, &lskip);
                    }
                    em.ins(|e| {
                        e.test_reg_reg(X86Register::R13, X86Register::R13);
                    });
                    em.jcc_label(Condition::NE, &lsep);
                    if f.class == Class::XValue {
                        em.ins(|e| {
                            e.lea_reg_mem(a0, X86Register::Rbx, f.offset);
                        });
                        em.call_label("__x_print_value_inline");
                    } else {
                        print_field_at(em, X86Register::Rbx, f, &decls);
                    }
                    em.ins(|e| {
                        e.mov_reg_imm32(X86Register::R13, 1);
                    });
                    em.jmp_label(&lnext);
                    em.define_label(&lsep);
                    let comma = em.str_comma;
                    em.lea_rodata(a1, comma);
                    printf_s_at(em, a0, abi);
                    if f.class == Class::XValue {
                        em.ins(|e| {
                            e.lea_reg_mem(a0, X86Register::Rbx, f.offset);
                        });
                        em.call_label("__x_print_value_inline");
                    } else {
                        print_field_at(em, X86Register::Rbx, f, &decls);
                    }
                    em.ins(|e| {
                        e.mov_reg_imm32(X86Register::R13, 1);
                    });
                    em.define_label(&lnext);
                    em.define_label(&lskip);
                }
                let rparen = em.rodata_str(")");
                em.lea_rodata(a1, rparen);
                printf_s_at(em, a0, abi);
                em.define_label(&lnone);
            } else {
                let lbrace = em.rodata_str(&format!("{}{{", decl.name));
                em.lea_rodata(a1, lbrace);
                printf_s_at(em, a0, abi);
                for (j, f) in decl.fields.iter().enumerate() {
                    if j > 0 {
                        let comma = em.str_comma;
                        em.lea_rodata(a1, comma);
                        printf_s_at(em, a0, abi);
                    }
                    let noff = em.rodata_str(&f.name);
                    em.lea_rodata(a1, noff);
                    printf_s_at(em, a0, abi);
                    let colon = em.str_colon;
                    em.lea_rodata(a1, colon);
                    printf_s_at(em, a0, abi);
                    print_field_at(em, X86Register::Rbx, f, &decls);
                }
                let rbrace = em.str_rbrace;
                em.lea_rodata(a1, rbrace);
                printf_s_at(em, a0, abi);
            }
            em.jmp_label(done);
        }
        em.define_label(done);
        em.ins(|e| {
            e.add_reg_imm32(X86Register::Rsp, 88);
            e.pop_reg(X86Register::R13);
        });
        helper_epilogue(em);
    }
    // __x_value_cmp(a_ptr, b_ptr) -> rax ∈ {-1,0,1}
    em.define_label("__x_value_cmp");
    helper_prologue(em);
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_reg(X86Register::R12, a1);
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_TAG);
        e.mov_reg_mem(X86Register::Rcx, X86Register::R12, XV_TAG);
        e.cmp_reg_reg(X86Register::Rax, X86Register::Rcx);
    });
    let (ltageq, lzero, lfcmp, lsignu, lsigns, ldone2) = (
        "__x_value_cmp.tageq",
        "__x_value_cmp.zero",
        "__x_value_cmp.fcmp",
        "__x_value_cmp.signu",
        "__x_value_cmp.signs",
        "__x_value_cmp.done",
    );
    em.jcc_label(Condition::E, ltageq);
    // 跨 int/float：a.tag==0 && b.tag==1。
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, 0);
    });
    em.jcc_label(Condition::NE, lzero);
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rcx, 1);
    });
    em.jcc_label(Condition::NE, lzero);
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_INT);
        e.cvtsi2sd(0, X86Register::Rax);
        e.movsd_xmm_mem(1, X86Register::R12, XV_FLOAT);
    });
    em.jmp_label(lfcmp);
    em.define_label(ltageq);
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, 0);
    });
    let lti = "__x_value_cmp.ti";
    em.jcc_label(Condition::E, lti);
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, 1);
    });
    let ltf = "__x_value_cmp.tf";
    em.jcc_label(Condition::E, ltf);
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, 2);
    });
    let ltb = "__x_value_cmp.tb";
    em.jcc_label(Condition::E, ltb);
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, 3);
    });
    let lts = "__x_value_cmp.ts";
    em.jcc_label(Condition::E, lts);
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_CHAR);
    });
    let ltc = "__x_value_cmp.tc";
    em.jcc_label(Condition::E, ltc);
    em.jmp_label(lzero);
    // ti/tb：整数有符号比较 → signs。
    let emit_int_cmp = |em: &mut Emitter<'_>, off: i32, signs: &str| {
        em.ins(|e| {
            e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, off);
            e.mov_reg_mem(X86Register::Rcx, X86Register::R12, off);
            e.cmp_reg_reg(X86Register::Rax, X86Register::Rcx);
        });
        em.jmp_label(signs);
    };
    em.define_label(lti);
    emit_int_cmp(em, XV_INT, lsigns);
    em.define_label(ltb);
    emit_int_cmp(em, XV_BOOL, lsigns);
    // tc：字符比较（码点同 Int 载荷）。
    em.define_label(ltc);
    emit_int_cmp(em, XV_INT, lsigns);
    // tf：浮点比较（ucomisd）→ signu（无序→0）。
    em.define_label(ltf);
    em.ins(|e| {
        e.movsd_xmm_mem(0, X86Register::Rbx, XV_FLOAT);
        e.movsd_xmm_mem(1, X86Register::R12, XV_FLOAT);
        e.ucomisd(0, 1);
    });
    em.jp_label(lzero);
    em.define_label(lfcmp);
    em.jmp_label(lsignu);
    // ts：strcmp → signs（signext 后比较）。
    em.define_label(lts);
    em.ins(|e| {
        e.mov_reg_mem(a0, X86Register::Rbx, XV_STR);
        e.mov_reg_mem(a1, X86Register::R12, XV_STR);
    });
    em.call_extern("strcmp");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, 0);
    });
    em.jmp_label(lsigns);
    // signu：flags 为 ucomisd 结果。result = (a>b) - (a<b)。
    em.define_label(lsignu);
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Ecx, 0);
        e.setcc(Condition::A, X86Register::Cl);
        e.mov_reg_imm32(X86Register::R8d, 0);
        e.setcc(Condition::B, X86Register::R8b);
        e.mov_reg_reg(X86Register::Rax, X86Register::Rcx);
        e.sub_reg_reg(X86Register::Rax, X86Register::R8);
    });
    em.jmp_label(ldone2);
    // signs：flags 为 cmp 结果。result = (a>b) - (a<b)。
    em.define_label(lsigns);
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Ecx, 0);
        e.setcc(Condition::G, X86Register::Cl);
        e.mov_reg_imm32(X86Register::R8d, 0);
        e.setcc(Condition::L, X86Register::R8b);
        e.mov_reg_reg(X86Register::Rax, X86Register::Rcx);
        e.sub_reg_reg(X86Register::Rax, X86Register::R8);
    });
    em.jmp_label(ldone2);
    em.define_label(lzero);
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Eax, 0);
    });
    em.define_label(ldone2);
    helper_epilogue(em);

    // ------------------------------------------------------------------
    // 动态列表/映射与转换助手（标签 `fn.__x_*`，签名见 emit_machine_object）。
    //
    // 布局（与 xrt 动态列表语义一致，仅内部布局自洽）：
    //   XList 头 32B：len@0、cap@8、data@16（40B XValue 数组，初容 16）；
    //   XMap 头 24B：len@0、cap@8、entries@16（80B 条目：key@0，val@40，初容 8）。
    // 越界读 → Int 0（列表）/ Unit（映射缺失）/ ""（字符串越界），非集合读 → 0；
    // 写非集合为空操作。与 xrt.c 的 `x_list_*`/`x_map_*`/`__index__` 对齐。
    // 助手序言使 rsp 16 字节对齐；额外保存的寄存器须配平（含补齐垫）。
    // ------------------------------------------------------------------
    let a2 = match abi {
        NativeAbi::SysV => X86Register::Rdx,
        NativeAbi::Win64 => X86Register::R8,
    };
    // arg0 置立即数（malloc 等单参调用）。
    let arg0_imm = |em: &mut Emitter<'_>, v: i32| {
        let reg = match abi {
            NativeAbi::SysV => X86Register::Edi,
            NativeAbi::Win64 => X86Register::Ecx,
        };
        em.ins(|e| {
            e.mov_reg_imm32(reg, v);
        });
    };
    // 40 字节 XValue 拷贝：dst/src 为任意 GPR（rsi/rdi 经保存后借用，DF=0 由 ABI 保证）。
    let copy40 = |em: &mut Emitter<'_>, dst: X86Register, src: X86Register| {
        em.ins(|e| {
            e.push_reg(X86Register::Rsi);
            e.push_reg(X86Register::Rdi);
            e.mov_reg_reg(X86Register::Rsi, src);
            e.mov_reg_reg(X86Register::Rdi, dst);
            e.mov_reg_imm32(X86Register::Ecx, XVALUE_SIZE);
            e.emit_byte(0xF3); // rep
            e.emit_byte(0xA4); // movsb
            e.pop_reg(X86Register::Rdi);
            e.pop_reg(X86Register::Rsi);
        });
    };
    // 在 [base] 构造 Int 0 的 XValue（tag=0 且载荷全零）。
    let build_int0 = |em: &mut Emitter<'_>, base: X86Register| {
        em.ins(|e| {
            e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
            e.mov_mem_reg(base, XV_INT, X86Register::Rax);
            e.mov_mem_reg(base, XV_FLOAT, X86Register::Rax);
            e.mov_mem_reg(base, XV_BOOL, X86Register::Rax);
            e.mov_mem_reg(base, XV_STR, X86Register::Rax);
            e.mov_mem_reg(base, XV_TAG, X86Register::Rax);
        });
    };
    // 映射条目地址 → rdi（r15=hdr，r14=i）。步长取
    // x_abi::CollectionLayout::map_entry_size，val 偏移见 MAP_ENTRY_VAL。
    let entry_addr = |em: &mut Emitter<'_>| {
        em.ins(|e| {
            e.mov_reg_mem(X86Register::Rdi, X86Register::R15, MAP_ENTRIES_OFF);
            e.imul_reg_imm32(X86Register::Rax, X86Register::R14, MAP_ENTRY_SIZE);
            e.lea_reg_base_idx(X86Register::Rdi, X86Register::Rdi, X86Register::Rax);
        });
    };
    // __x_list_new(sret)：新建空动态列表。
    em.define_label("fn.__x_list_new");
    helper_prologue(em);
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rbx, a0);
    });
    arg0_imm(em, LIST_HEADER_SIZE);
    em.call_extern("malloc");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_list_new.oom");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::R12, X86Register::Rax);
        e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_mem_reg(X86Register::R12, LIST_LEN_OFF, X86Register::Rax);
        e.mov_mem_reg(X86Register::R12, LIST_CAP_OFF, X86Register::Rax);
        e.mov_mem_reg(X86Register::R12, LIST_DATA_OFF, X86Register::Rax);
    });
    arg0_imm(em, INITIAL_LIST_CAPACITY * XVALUE_SIZE);
    em.call_extern("malloc");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_list_new.oom");
    em.ins(|e| {
        e.mov_mem_reg(X86Register::R12, LIST_DATA_OFF, X86Register::Rax);
        e.mov_reg_imm32(X86Register::Eax, INITIAL_LIST_CAPACITY);
        e.mov_mem_reg(X86Register::R12, LIST_CAP_OFF, X86Register::Rax);
        e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_INT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_FLOAT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_BOOL, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_STR, X86Register::R12);
        e.mov_reg_imm32(X86Register::Eax, TAG_LIST as i32);
        e.mov_mem_reg(X86Register::Rbx, XV_TAG, X86Register::Rax);
    });
    em.jmp_label("fn.__x_list_new.done");
    em.define_label("fn.__x_list_new.oom");
    let oom = em.msg_oom;
    em.lea_rodata(a0, oom);
    em.call_label("__x_fail");
    em.ins(|e| {
        e.emit_byte(0xCC);
    });
    em.define_label("fn.__x_list_new.done");
    helper_epilogue(em);
    // __x_list_push(list*, item*)：非列表/空头为 no-op；满时扩容（×2）。
    em.define_label("fn.__x_list_push");
    helper_prologue(em);
    em.ins(|e| {
        e.push_reg(X86Register::R13);
        e.sub_reg_imm32(X86Register::Rsp, 40);
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_reg(X86Register::R12, a1);
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_LIST);
    });
    em.jcc_label(Condition::NE, "fn.__x_list_push.done");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::R13, X86Register::Rbx, XV_STR);
        e.test_reg_reg(X86Register::R13, X86Register::R13);
    });
    em.jcc_label(Condition::E, "fn.__x_list_push.done");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::R13, LIST_LEN_OFF);
        e.mov_reg_mem(X86Register::Rcx, X86Register::R13, LIST_CAP_OFF);
        e.cmp_reg_reg(X86Register::Rax, X86Register::Rcx);
    });
    em.jcc_label(Condition::B, "fn.__x_list_push.append");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rcx, X86Register::Rcx);
    });
    em.jcc_label(Condition::NE, "fn.__x_list_push.cap2");
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Edx, INITIAL_LIST_CAPACITY);
    });
    em.jmp_label("fn.__x_list_push.size");
    em.define_label("fn.__x_list_push.cap2");
    em.ins(|e| {
        e.lea_reg_base_idx(X86Register::Rdx, X86Register::Rcx, X86Register::Rcx);
    });
    em.define_label("fn.__x_list_push.size");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::R8, X86Register::Rdx);
        e.lea_reg_base_idx_scaled(X86Register::Rax, X86Register::Rdx, X86Register::Rdx, 4, 0);
        e.xor_reg_reg(X86Register::Rcx, X86Register::Rcx);
        e.lea_reg_base_idx_scaled(X86Register::Rax, X86Register::Rcx, X86Register::Rax, 8, 0);
        e.mov_reg_reg(a1, X86Register::Rax);
        e.mov_reg_mem(a0, X86Register::R13, LIST_DATA_OFF);
    });
    em.call_extern("realloc");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_list_push.oom");
    em.ins(|e| {
        e.mov_mem_reg(X86Register::R13, LIST_DATA_OFF, X86Register::Rax);
        e.mov_mem_reg(X86Register::R13, LIST_CAP_OFF, X86Register::R8);
    });
    em.define_label("fn.__x_list_push.append");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::R13, LIST_LEN_OFF);
        e.lea_reg_base_idx_scaled(X86Register::Rax, X86Register::Rax, X86Register::Rax, 4, 0);
        e.mov_reg_mem(X86Register::Rdi, X86Register::R13, LIST_DATA_OFF);
        e.lea_reg_base_idx_scaled(X86Register::Rdi, X86Register::Rdi, X86Register::Rax, 8, 0);
    });
    copy40(em, X86Register::Rdi, X86Register::R12);
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::R13, LIST_LEN_OFF);
        e.inc_reg(X86Register::Rax);
        e.mov_mem_reg(X86Register::R13, LIST_LEN_OFF, X86Register::Rax);
    });
    em.jmp_label("fn.__x_list_push.done");
    em.define_label("fn.__x_list_push.oom");
    let oom = em.msg_oom;
    em.lea_rodata(a0, oom);
    em.call_label("__x_fail");
    em.ins(|e| {
        e.emit_byte(0xCC);
    });
    em.define_label("fn.__x_list_push.done");
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 40);
        e.pop_reg(X86Register::R13);
    });
    helper_epilogue(em);
    // __x_list_push_int(list*, value)：栈上构造 Int XValue 后转调 push。
    em.define_label("fn.__x_list_push_int");
    helper_prologue(em);
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_reg(X86Register::R12, a1);
        e.sub_reg_imm32(X86Register::Rsp, 48);
        e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rsp, XV_FLOAT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rsp, XV_BOOL, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rsp, XV_STR, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rsp, XV_TAG, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rsp, XV_INT, X86Register::R12);
        e.mov_reg_reg(a0, X86Register::Rbx);
        e.lea_reg_mem(a1, X86Register::Rsp, 0);
    });
    em.call_label("fn.__x_list_push");
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 48);
    });
    helper_epilogue(em);
    // __x_list_len(list*) -> rax：列表/映射取头长，其余 0（叶函数）。
    em.define_label("fn.__x_list_len");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_LIST);
    });
    em.jcc_label(Condition::E, "fn.__x_list_len.ok");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_MAP);
    });
    em.jcc_label(Condition::E, "fn.__x_list_len.ok");
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Eax, 0);
        e.ret();
    });
    em.define_label("fn.__x_list_len.ok");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_STR);
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_list_len.zero");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::Rax, LIST_LEN_OFF);
        e.ret();
    });
    em.define_label("fn.__x_list_len.zero");
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Eax, 0);
        e.ret();
    });
    // __x_list_get(sret, list*, idx)：越界/非列表 → Int 0（返回拷贝）。
    em.define_label("fn.__x_list_get");
    helper_prologue(em);
    em.ins(|e| {
        e.push_reg(X86Register::R13);
        e.push_reg(X86Register::R14);
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_reg(X86Register::R12, a1);
        e.mov_reg_reg(X86Register::R13, a2);
        e.mov_reg_mem(X86Register::Rax, X86Register::R12, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_LIST);
    });
    em.jcc_label(Condition::NE, "fn.__x_list_get.zero");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::R14, X86Register::R12, XV_STR);
        e.test_reg_reg(X86Register::R14, X86Register::R14);
    });
    em.jcc_label(Condition::E, "fn.__x_list_get.zero");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::R13, 0);
    });
    em.jcc_label(Condition::L, "fn.__x_list_get.zero");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::R14, LIST_LEN_OFF);
        e.cmp_reg_reg(X86Register::R13, X86Register::Rax);
    });
    em.jcc_label(Condition::AE, "fn.__x_list_get.zero");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rax, X86Register::R13);
        e.lea_reg_base_idx_scaled(X86Register::Rax, X86Register::Rax, X86Register::Rax, 4, 0);
        e.mov_reg_mem(X86Register::Rsi, X86Register::R14, LIST_DATA_OFF);
        e.lea_reg_base_idx_scaled(X86Register::Rsi, X86Register::Rsi, X86Register::Rax, 8, 0);
    });
    copy40(em, X86Register::Rbx, X86Register::Rsi);
    em.jmp_label("fn.__x_list_get.done");
    em.define_label("fn.__x_list_get.zero");
    build_int0(em, X86Register::Rbx);
    em.define_label("fn.__x_list_get.done");
    em.ins(|e| {
        e.pop_reg(X86Register::R14);
        e.pop_reg(X86Register::R13);
    });
    helper_epilogue(em);
    // __x_index_str(sret, chars, idx)：字节序字符 → Char XValue（XV_STR 同步
    // 写入 1 字节字符串，使 Str 类目标解箱亦可得字形）；越界/空 → Str ""。
    em.define_label("fn.__x_index_str");
    helper_prologue(em);
    em.ins(|e| {
        e.push_reg(X86Register::R13);
        e.push_reg(X86Register::R14);
        e.sub_reg_imm32(X86Register::Rsp, 32);
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_reg(X86Register::R12, a1);
        e.mov_reg_reg(X86Register::R13, a2);
        e.test_reg_reg(X86Register::R12, X86Register::R12);
    });
    em.jcc_label(Condition::E, "fn.__x_index_str.empty");
    em.ins(|e| {
        e.mov_reg_reg(a0, X86Register::R12);
    });
    em.call_extern("strlen");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::R13, 0);
    });
    em.jcc_label(Condition::L, "fn.__x_index_str.empty");
    em.ins(|e| {
        e.cmp_reg_reg(X86Register::R13, X86Register::Rax);
    });
    em.jcc_label(Condition::AE, "fn.__x_index_str.empty");
    em.ins(|e| {
        e.lea_reg_base_idx(X86Register::Rax, X86Register::R12, X86Register::R13);
        e.movzx_r64_m8(X86Register::Rax, X86Register::Rax);
        e.mov_reg_reg(X86Register::R14, X86Register::Rax);
    });
    arg0_imm(em, 8);
    em.call_extern("malloc");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_index_str.empty");
    em.ins(|e| {
        e.mov_mem_reg(X86Register::Rax, 0, X86Register::R14);
        e.mov_mem_reg(X86Register::Rbx, XV_INT, X86Register::R14);
        e.mov_mem_reg(X86Register::Rbx, XV_STR, X86Register::Rax);
        e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_FLOAT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_BOOL, X86Register::Rax);
        e.mov_reg_imm32(X86Register::Eax, TAG_CHAR as i32);
        e.mov_mem_reg(X86Register::Rbx, XV_TAG, X86Register::Rax);
    });
    em.jmp_label("fn.__x_index_str.done");
    em.define_label("fn.__x_index_str.empty");
    em.ins(|e| {
        e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_INT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_FLOAT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_BOOL, X86Register::Rax);
        e.mov_reg_imm32(X86Register::Eax, TAG_STR as i32);
        e.mov_mem_reg(X86Register::Rbx, XV_TAG, X86Register::Rax);
    });
    let empty = em.str_empty;
    em.lea_rodata(X86Register::Rax, empty);
    em.ins(|e| {
        e.mov_mem_reg(X86Register::Rbx, XV_STR, X86Register::Rax);
    });
    em.define_label("fn.__x_index_str.done");
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 32);
        e.pop_reg(X86Register::R14);
        e.pop_reg(X86Register::R13);
    });
    helper_epilogue(em);
    // __x_index(sret, coll*, key*)：按 tag 分派 list/str/map，其余 → Int 0。
    em.define_label("fn.__x_index");
    helper_prologue(em);
    em.ins(|e| {
        e.push_reg(X86Register::R13);
        e.sub_reg_imm32(X86Register::Rsp, 40);
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_reg(X86Register::R12, a1);
        e.mov_reg_reg(X86Register::R13, a2);
        e.mov_reg_mem(X86Register::Rax, X86Register::R12, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_LIST);
    });
    em.jcc_label(Condition::E, "fn.__x_index.list");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_STR);
    });
    em.jcc_label(Condition::E, "fn.__x_index.str");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_MAP);
    });
    em.jcc_label(Condition::E, "fn.__x_index.map");
    build_int0(em, X86Register::Rbx);
    em.jmp_label("fn.__x_index.done");
    em.define_label("fn.__x_index.list");
    em.ins(|e| {
        e.mov_reg_reg(a0, X86Register::Rbx);
        e.mov_reg_reg(a1, X86Register::R12);
        e.mov_reg_mem(a2, X86Register::R13, XV_INT);
    });
    em.call_label("fn.__x_list_get");
    em.jmp_label("fn.__x_index.done");
    em.define_label("fn.__x_index.str");
    em.ins(|e| {
        e.mov_reg_reg(a0, X86Register::Rbx);
        e.mov_reg_mem(a1, X86Register::R12, XV_STR);
        e.mov_reg_mem(a2, X86Register::R13, XV_INT);
    });
    em.call_label("fn.__x_index_str");
    em.jmp_label("fn.__x_index.done");
    em.define_label("fn.__x_index.map");
    em.ins(|e| {
        e.sub_reg_imm32(X86Register::Rsp, 48);
    });
    copy40(em, X86Register::Rsp, X86Register::R13);
    em.ins(|e| {
        e.mov_reg_reg(a0, X86Register::Rbx);
        e.mov_reg_reg(a1, X86Register::R12);
        e.lea_reg_mem(a2, X86Register::Rsp, 0);
    });
    em.call_label("fn.__x_map_get");
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 48);
    });
    em.define_label("fn.__x_index.done");
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 40);
        e.pop_reg(X86Register::R13);
    });
    helper_epilogue(em);
    // __x_from_char(sret, code)。
    em.define_label("fn.__x_from_char");
    helper_prologue(em);
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_mem_reg(X86Register::Rbx, XV_INT, a1);
        e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_FLOAT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_BOOL, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_STR, X86Register::Rax);
        e.mov_reg_imm32(X86Register::Eax, TAG_CHAR as i32);
        e.mov_mem_reg(X86Register::Rbx, XV_TAG, X86Register::Rax);
    });
    helper_epilogue(em);
    // __x_map_new(sret)：新建空映射。
    em.define_label("fn.__x_map_new");
    helper_prologue(em);
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rbx, a0);
    });
    arg0_imm(em, MAP_HEADER_SIZE);
    em.call_extern("malloc");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_map_new.oom");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::R12, X86Register::Rax);
        e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_mem_reg(X86Register::R12, MAP_LEN_OFF, X86Register::Rax);
        e.mov_mem_reg(X86Register::R12, MAP_CAP_OFF, X86Register::Rax);
        e.mov_mem_reg(X86Register::R12, MAP_ENTRIES_OFF, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_INT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_FLOAT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_BOOL, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_STR, X86Register::R12);
        e.mov_reg_imm32(X86Register::Eax, TAG_MAP as i32);
        e.mov_mem_reg(X86Register::Rbx, XV_TAG, X86Register::Rax);
    });
    em.jmp_label("fn.__x_map_new.done");
    em.define_label("fn.__x_map_new.oom");
    let oom = em.msg_oom;
    em.lea_rodata(a0, oom);
    em.call_label("__x_fail");
    em.ins(|e| {
        e.emit_byte(0xCC);
    });
    em.define_label("fn.__x_map_new.done");
    helper_epilogue(em);
    // __x_map_put(map*, key*, val*)：线性查找（key 相等替换），未命中追加。
    em.define_label("fn.__x_map_put");
    helper_prologue(em);
    em.ins(|e| {
        e.push_reg(X86Register::R13);
        e.push_reg(X86Register::R14);
        e.push_reg(X86Register::R15);
        e.sub_reg_imm32(X86Register::Rsp, 40);
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_reg(X86Register::R12, a1);
        e.mov_reg_reg(X86Register::R13, a2);
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_MAP);
    });
    em.jcc_label(Condition::NE, "fn.__x_map_put.done");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::R15, X86Register::Rbx, XV_STR);
        e.test_reg_reg(X86Register::R15, X86Register::R15);
    });
    em.jcc_label(Condition::E, "fn.__x_map_put.done");
    em.ins(|e| {
        e.xor_reg_reg(X86Register::R14, X86Register::R14);
    });
    em.define_label("fn.__x_map_put.scan");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::R15, MAP_LEN_OFF);
        e.cmp_reg_reg(X86Register::R14, X86Register::Rax);
    });
    em.jcc_label(Condition::AE, "fn.__x_map_put.grow");
    entry_addr(em);
    em.ins(|e| {
        e.mov_reg_reg(a0, X86Register::Rdi);
        e.mov_reg_reg(a1, X86Register::R12);
    });
    em.call_label("__x_value_cmp");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::NE, "fn.__x_map_put.next");
    entry_addr(em);
    em.ins(|e| {
        e.lea_reg_mem(X86Register::Rdi, X86Register::Rdi, MAP_ENTRY_VAL);
    });
    copy40(em, X86Register::Rdi, X86Register::R13);
    em.jmp_label("fn.__x_map_put.done");
    em.define_label("fn.__x_map_put.next");
    em.ins(|e| {
        e.inc_reg(X86Register::R14);
    });
    em.jmp_label("fn.__x_map_put.scan");
    em.define_label("fn.__x_map_put.grow");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::R15, MAP_CAP_OFF);
        e.mov_reg_mem(X86Register::Rcx, X86Register::R15, MAP_LEN_OFF);
        e.cmp_reg_reg(X86Register::Rcx, X86Register::Rax);
    });
    em.jcc_label(Condition::B, "fn.__x_map_put.append");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::NE, "fn.__x_map_put.cap2");
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Edx, MAP_INITIAL_CAPACITY);
    });
    em.jmp_label("fn.__x_map_put.size");
    em.define_label("fn.__x_map_put.cap2");
    em.ins(|e| {
        e.lea_reg_base_idx(X86Register::Rdx, X86Register::Rax, X86Register::Rax);
    });
    em.define_label("fn.__x_map_put.size");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::R8, X86Register::Rdx);
        e.imul_reg_imm32(X86Register::Rax, X86Register::Rdx, MAP_ENTRY_SIZE);
        e.mov_reg_reg(a1, X86Register::Rax);
        e.mov_reg_mem(a0, X86Register::R15, MAP_ENTRIES_OFF);
    });
    em.call_extern("realloc");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_map_put.oom");
    em.ins(|e| {
        e.mov_mem_reg(X86Register::R15, MAP_ENTRIES_OFF, X86Register::Rax);
        e.mov_mem_reg(X86Register::R15, MAP_CAP_OFF, X86Register::R8);
    });
    em.define_label("fn.__x_map_put.append");
    entry_addr(em);
    copy40(em, X86Register::Rdi, X86Register::R12);
    em.ins(|e| {
        e.lea_reg_mem(X86Register::Rdi, X86Register::Rdi, MAP_ENTRY_VAL);
    });
    copy40(em, X86Register::Rdi, X86Register::R13);
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::R15, MAP_LEN_OFF);
        e.inc_reg(X86Register::Rax);
        e.mov_mem_reg(X86Register::R15, MAP_LEN_OFF, X86Register::Rax);
    });
    em.jmp_label("fn.__x_map_put.done");
    em.define_label("fn.__x_map_put.oom");
    let oom = em.msg_oom;
    em.lea_rodata(a0, oom);
    em.call_label("__x_fail");
    em.ins(|e| {
        e.emit_byte(0xCC);
    });
    em.define_label("fn.__x_map_put.done");
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 40);
        e.pop_reg(X86Register::R15);
        e.pop_reg(X86Register::R14);
        e.pop_reg(X86Register::R13);
    });
    helper_epilogue(em);
    // __x_map_get(sret, map*, key*)：未命中 → Unit。
    em.define_label("fn.__x_map_get");
    helper_prologue(em);
    em.ins(|e| {
        e.push_reg(X86Register::R13);
        e.push_reg(X86Register::R14);
        e.push_reg(X86Register::R15);
        e.sub_reg_imm32(X86Register::Rsp, 40);
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_reg(X86Register::R13, a2);
        e.mov_reg_mem(X86Register::Rax, a1, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_MAP);
    });
    em.jcc_label(Condition::NE, "fn.__x_map_get.unit");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::R15, a1, XV_STR);
        e.test_reg_reg(X86Register::R15, X86Register::R15);
    });
    em.jcc_label(Condition::E, "fn.__x_map_get.unit");
    em.ins(|e| {
        e.xor_reg_reg(X86Register::R14, X86Register::R14);
    });
    em.define_label("fn.__x_map_get.scan");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::R15, MAP_LEN_OFF);
        e.cmp_reg_reg(X86Register::R14, X86Register::Rax);
    });
    em.jcc_label(Condition::AE, "fn.__x_map_get.unit");
    entry_addr(em);
    em.ins(|e| {
        e.mov_reg_reg(a0, X86Register::Rdi);
        e.mov_reg_reg(a1, X86Register::R13);
    });
    em.call_label("__x_value_cmp");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::NE, "fn.__x_map_get.next");
    entry_addr(em);
    em.ins(|e| {
        e.lea_reg_mem(X86Register::Rsi, X86Register::Rdi, MAP_ENTRY_VAL);
    });
    copy40(em, X86Register::Rbx, X86Register::Rsi);
    em.jmp_label("fn.__x_map_get.done");
    em.define_label("fn.__x_map_get.next");
    em.ins(|e| {
        e.inc_reg(X86Register::R14);
    });
    em.jmp_label("fn.__x_map_get.scan");
    em.define_label("fn.__x_map_get.unit");
    em.ins(|e| {
        e.xor_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_INT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_FLOAT, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_BOOL, X86Register::Rax);
        e.mov_mem_reg(X86Register::Rbx, XV_STR, X86Register::Rax);
        e.mov_reg_imm32(X86Register::Eax, TAG_UNIT as i32);
        e.mov_mem_reg(X86Register::Rbx, XV_TAG, X86Register::Rax);
    });
    em.define_label("fn.__x_map_get.done");
    em.ins(|e| {
        e.add_reg_imm32(X86Register::Rsp, 40);
        e.pop_reg(X86Register::R15);
        e.pop_reg(X86Register::R14);
        e.pop_reg(X86Register::R13);
    });
    helper_epilogue(em);
    // __x_as_int(xv*) -> rax：Int/Char 取载荷，Float 截断，Bool 取值，其余 0（叶函数）。
    em.define_label("fn.__x_as_int");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_INT);
    });
    em.jcc_label(Condition::E, "fn.__x_as_int.int");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_CHAR);
    });
    em.jcc_label(Condition::E, "fn.__x_as_int.int");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_FLOAT);
    });
    em.jcc_label(Condition::E, "fn.__x_as_int.float");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_BOOL);
    });
    em.jcc_label(Condition::E, "fn.__x_as_int.bool");
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Eax, 0);
        e.ret();
    });
    em.define_label("fn.__x_as_int.int");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_INT);
        e.ret();
    });
    em.define_label("fn.__x_as_int.float");
    em.ins(|e| {
        e.movsd_xmm_mem(0, a0, XV_FLOAT);
        e.cvttsd2si(X86Register::Rax, 0);
        e.ret();
    });
    em.define_label("fn.__x_as_int.bool");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_BOOL);
        e.ret();
    });
    // __x_as_float(xv*) -> xmm0：Float 原样，Int/Char/Bool 转换，其余 0.0（叶函数）。
    em.define_label("fn.__x_as_float");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_FLOAT);
    });
    em.jcc_label(Condition::E, "fn.__x_as_float.float");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_INT);
    });
    em.jcc_label(Condition::E, "fn.__x_as_float.int");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_CHAR);
    });
    em.jcc_label(Condition::E, "fn.__x_as_float.int");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_BOOL);
    });
    em.jcc_label(Condition::E, "fn.__x_as_float.bool");
    em.ins(|e| {
        e.emit_byte(0x66);
        e.emit_byte(0x0F);
        e.emit_byte(0xEF);
        e.emit_byte(0xC0);
        e.ret();
    });
    em.define_label("fn.__x_as_float.float");
    em.ins(|e| {
        e.movsd_xmm_mem(0, a0, XV_FLOAT);
        e.ret();
    });
    em.define_label("fn.__x_as_float.int");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_INT);
        e.cvtsi2sd(0, X86Register::Rax);
        e.ret();
    });
    em.define_label("fn.__x_as_float.bool");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_BOOL);
        e.cvtsi2sd(0, X86Register::Rax);
        e.ret();
    });
    // __x_as_bool(xv*) -> rax：Bool 归一化，Int/Char 非零，Float 非零（NaN 为真），
    // 其余假（叶函数；mov 不扰动标志，setcc 须紧随比较）。
    em.define_label("fn.__x_as_bool");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_BOOL);
    });
    em.jcc_label(Condition::E, "fn.__x_as_bool.bool");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_INT);
    });
    em.jcc_label(Condition::E, "fn.__x_as_bool.int");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_CHAR);
    });
    em.jcc_label(Condition::E, "fn.__x_as_bool.int");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_FLOAT);
    });
    em.jcc_label(Condition::E, "fn.__x_as_bool.float");
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Eax, 0);
        e.ret();
    });
    em.define_label("fn.__x_as_bool.bool");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_BOOL);
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_reg_imm32(X86Register::Ecx, 0);
        e.setcc(Condition::NE, X86Register::Cl);
        e.mov_reg_reg(X86Register::Rax, X86Register::Rcx);
        e.ret();
    });
    em.define_label("fn.__x_as_bool.int");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, a0, XV_INT);
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
        e.mov_reg_imm32(X86Register::Ecx, 0);
        e.setcc(Condition::NE, X86Register::Cl);
        e.mov_reg_reg(X86Register::Rax, X86Register::Rcx);
        e.ret();
    });
    em.define_label("fn.__x_as_bool.float");
    em.ins(|e| {
        e.movsd_xmm_mem(0, a0, XV_FLOAT);
        e.emit_byte(0x66);
        e.emit_byte(0x0F);
        e.emit_byte(0xEF);
        e.emit_byte(0xC9);
        e.ucomisd(0, 1);
        e.mov_reg_imm32(X86Register::Eax, 0);
        e.setcc(Condition::NE, X86Register::Eax);
    });
    em.jp_label("fn.__x_as_bool.true");
    em.ins(|e| {
        e.ret();
    });
    em.define_label("fn.__x_as_bool.true");
    em.ins(|e| {
        e.mov_reg_imm32(X86Register::Eax, 1);
        e.ret();
    });
    // __x_as_str(xv*) -> rax 指针（与 xrt `x_as_str`/`x_to_str` 对齐）：Str 原样
    //（空则 ""），Char 取已建字符串或现建（码点 <256 单字节+NUL），Int/Float
    // 格式化到新缓冲（Float 整数值走 %.1f，与解释器一致），Bool/Unit 为字面量，
    // 其余（List/Map）→ ""——递归格式化需可变缓冲，属已知限制，当前用例未覆盖。
    em.define_label("fn.__x_as_str");
    helper_prologue(em);
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rbx, a0);
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_TAG);
        e.cmp_reg_imm32(X86Register::Rax, TAG_STR);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.str");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_CHAR);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.char");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_INT);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.int");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_FLOAT);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.float");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_BOOL);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.bool");
    em.ins(|e| {
        e.cmp_reg_imm32(X86Register::Rax, TAG_UNIT);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.unit");
    let empty = em.str_empty;
    em.lea_rodata(X86Register::Rax, empty);
    em.jmp_label("fn.__x_as_str.done");
    em.define_label("fn.__x_as_str.str");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_STR);
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::NE, "fn.__x_as_str.done");
    let empty = em.str_empty;
    em.lea_rodata(X86Register::Rax, empty);
    em.jmp_label("fn.__x_as_str.done");
    em.define_label("fn.__x_as_str.unit");
    let unit = em.str_unit;
    em.lea_rodata(X86Register::Rax, unit);
    em.jmp_label("fn.__x_as_str.done");
    em.define_label("fn.__x_as_str.bool");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_BOOL);
        e.cmp_reg_imm32(X86Register::Rax, 0);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.false");
    let tru = em.str_true;
    em.lea_rodata(X86Register::Rax, tru);
    em.jmp_label("fn.__x_as_str.done");
    em.define_label("fn.__x_as_str.false");
    let fals = em.str_false;
    em.lea_rodata(X86Register::Rax, fals);
    em.jmp_label("fn.__x_as_str.done");
    em.define_label("fn.__x_as_str.char");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::Rax, X86Register::Rbx, XV_STR);
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::NE, "fn.__x_as_str.done");
    em.ins(|e| {
        e.mov_reg_mem(X86Register::R12, X86Register::Rbx, XV_INT);
    });
    arg0_imm(em, 8);
    em.call_extern("malloc");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.oom");
    em.ins(|e| {
        e.mov_mem_reg(X86Register::Rax, 0, X86Register::R12);
    });
    em.jmp_label("fn.__x_as_str.done");
    em.define_label("fn.__x_as_str.int");
    arg0_imm(em, 32);
    em.call_extern("malloc");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.oom");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::R12, X86Register::Rax);
    });
    match abi {
        NativeAbi::SysV => {
            let fmt = em.fmt_lld_nl;
            em.lea_rodata(X86Register::Rsi, fmt);
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rdi, X86Register::R12);
                e.mov_reg_mem(X86Register::Rdx, X86Register::Rbx, XV_INT);
                e.mov_reg_imm32(X86Register::Eax, 0);
            });
        }
        NativeAbi::Win64 => {
            let fmt = em.fmt_lld_nl;
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rcx, X86Register::R12);
                e.mov_reg_mem(X86Register::R8, X86Register::Rbx, XV_INT);
            });
            em.lea_rodata(X86Register::Rdx, fmt);
        }
    }
    em.call_extern("sprintf");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rax, X86Register::R12);
    });
    em.jmp_label("fn.__x_as_str.done");
    em.define_label("fn.__x_as_str.float");
    arg0_imm(em, 64);
    em.call_extern("malloc");
    em.ins(|e| {
        e.test_reg_reg(X86Register::Rax, X86Register::Rax);
    });
    em.jcc_label(Condition::E, "fn.__x_as_str.oom");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::R12, X86Register::Rax);
        e.movsd_xmm_mem(0, X86Register::Rbx, XV_FLOAT);
        e.cvttsd2si(X86Register::Rax, 0);
        e.cvtsi2sd(1, X86Register::Rax);
        e.ucomisd(0, 1);
    });
    em.jp_label("fn.__x_as_str.fgen");
    em.jcc_label(Condition::NE, "fn.__x_as_str.fgen");
    let fmt1 = em.fmt_f1_nl;
    em.lea_rodata(X86Register::Rax, fmt1);
    em.jmp_label("fn.__x_as_str.fsprintf");
    em.define_label("fn.__x_as_str.fgen");
    let fmtg = em.fmt_g_nl;
    em.lea_rodata(X86Register::Rax, fmtg);
    em.define_label("fn.__x_as_str.fsprintf");
    match abi {
        NativeAbi::SysV => {
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rdi, X86Register::R12);
                e.mov_reg_reg(X86Register::Rsi, X86Register::Rax);
                e.mov_reg_imm32(X86Register::Eax, 1);
            });
        }
        NativeAbi::Win64 => {
            // Win64 变参约定：浮点实参须同时写入对应 GP 寄存器影子位
            // （与 float 打印路径一致，缺失时 sprintf 读到未初始化槽）。
            em.ins(|e| {
                e.mov_reg_reg(X86Register::Rcx, X86Register::R12);
                e.mov_reg_reg(X86Register::Rdx, X86Register::Rax);
                e.movapd_reg_reg(2, 0);
                e.movq_gpr_xmm(X86Register::R8, 0);
            });
        }
    }
    em.call_extern("sprintf");
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rax, X86Register::R12);
    });
    em.jmp_label("fn.__x_as_str.done");
    em.define_label("fn.__x_as_str.oom");
    let oom = em.msg_oom;
    em.lea_rodata(a0, oom);
    em.call_label("__x_fail");
    em.ins(|e| {
        e.emit_byte(0xCC);
    });
    em.define_label("fn.__x_as_str.done");
    helper_epilogue(em);
}

/// `main` 包装：调用 __x_main 并把结果截为退出码。
/// 主包装入口处写全局字面量初值（.bss 已零初始化；String 指针与
/// XValue 声明的字面量需运行期构造：先载荷后 tag，同 `build_xvalue_at` 布局）。
fn emit_global_init(em: &mut Emitter<'_>, info: &GlobalInfo) {
    use X86Register::{Eax, Rax, Rcx};
    let Some(init) = &info.init else {
        return;
    };
    em.lea_bss(Rcx, info.offset);
    if info.class == Class::XValue {
        let (tag, payload_off) = match init {
            InitLit::Int(_) => (TAG_INT, XV_INT),
            InitLit::Float(_) => (TAG_FLOAT, XV_FLOAT),
            InitLit::Bool(_) => (TAG_BOOL, XV_BOOL),
            InitLit::Str(_) => (TAG_STR, XV_STR),
        };
        match init {
            InitLit::Int(n) => {
                let n = *n as u64;
                em.ins(|e| {
                    e.mov_reg_imm64(Rax, n);
                    e.mov_mem_reg(Rcx, payload_off, Rax);
                });
            }
            InitLit::Bool(b) => {
                let n = i32::from(*b);
                em.ins(|e| {
                    e.mov_reg_imm32(Eax, n);
                    e.mov_mem_reg(Rcx, payload_off, Rax);
                });
            }
            InitLit::Float(f) => {
                let bits = f.to_bits();
                em.ins(|e| {
                    e.mov_reg_imm64(Rax, bits);
                    e.mov_mem_reg(Rcx, payload_off, Rax);
                });
            }
            InitLit::Str(s) => {
                let s = s.clone();
                let off = em.rodata_str(&s);
                em.lea_rodata(Rax, off);
                em.ins(|e| {
                    e.mov_mem_reg(Rcx, payload_off, Rax);
                });
            }
        }
        let tag = tag as i32;
        em.ins(|e| {
            e.mov_reg_imm32(Eax, tag);
            e.mov_mem_reg(Rcx, 0, Rax);
        });
        return;
    }
    match init {
        InitLit::Int(n) => {
            let n = *n as u64;
            em.ins(|e| {
                e.mov_reg_imm64(Rax, n);
                e.mov_mem_reg(Rcx, 0, Rax);
            });
        }
        InitLit::Bool(b) => {
            let n = i32::from(*b);
            em.ins(|e| {
                e.mov_reg_imm32(Eax, n);
                e.mov_mem_reg(Rcx, 0, Rax);
            });
        }
        InitLit::Float(f) => {
            let bits = f.to_bits();
            em.ins(|e| {
                e.mov_reg_imm64(Rax, bits);
                e.mov_mem_reg(Rcx, 0, Rax);
            });
        }
        InitLit::Str(s) => {
            let s = s.clone();
            let off = em.rodata_str(&s);
            em.lea_rodata(Rax, off);
            em.ins(|e| {
                e.mov_mem_reg(Rcx, 0, Rax);
            });
        }
    }
}

fn emit_main_wrapper(em: &mut Emitter<'_>, ret: Class) {
    let abi = em.config.abi;
    let start = em.here();
    em.define_label("fn.main_wrap");
    em.ins(|e| {
        e.push_reg(X86Register::Rbp);
        e.mov_reg_reg(X86Register::Rbp, X86Register::Rsp);
    });
    // 模块全局字面量初始化（在 `__x_main` 调用前、参数寄存器设置前）。
    let mut decls: Vec<GlobalInfo> = em.globals.values().cloned().collect();
    decls.sort_by_key(|info| info.offset);
    for info in &decls {
        emit_global_init(em, info);
    }
    match ret {
        Class::XValue => {
            em.ins(|e| {
                e.sub_reg_imm32(X86Register::Rsp, 64);
            });
            let a0 = match abi {
                NativeAbi::SysV => X86Register::Rdi,
                NativeAbi::Win64 => X86Register::Rcx,
            };
            em.ins(|e| {
                e.lea_reg_mem(a0, X86Register::Rsp, 0);
            });
            em.call_label("fn.__x_main");
            let lzero = "fn.main_wrap.zero";
            let ldone = "fn.main_wrap.done";
            em.ins(|e| {
                e.mov_reg_mem(X86Register::Rax, X86Register::Rsp, XV_TAG);
                e.cmp_reg_imm32(X86Register::Rax, 0);
            });
            em.jcc_label(Condition::NE, lzero);
            em.ins(|e| {
                e.mov_reg_mem(X86Register::Rax, X86Register::Rsp, XV_INT);
                e.mov_r32_r32(X86Register::Eax, X86Register::Eax);
            });
            em.jmp_label(ldone);
            em.define_label(lzero);
            em.ins(|e| {
                e.mov_reg_imm32(X86Register::Eax, 0);
            });
            em.define_label(ldone);
        }
        _ => {
            em.ins(|e| {
                e.sub_reg_imm32(X86Register::Rsp, 16);
            });
            em.call_label("fn.__x_main");
            match ret {
                Class::Float => {
                    em.ins(|e| {
                        e.cvttsd2si(X86Register::Rax, 0);
                        e.mov_r32_r32(X86Register::Eax, X86Register::Eax);
                    });
                }
                Class::Int | Class::Bool => {
                    em.ins(|e| {
                        e.mov_r32_r32(X86Register::Eax, X86Register::Eax);
                    });
                }
                _ => {
                    em.ins(|e| {
                        e.mov_reg_imm32(X86Register::Eax, 0);
                    });
                }
            }
        }
    }
    em.ins(|e| {
        e.mov_reg_reg(X86Register::Rsp, X86Register::Rbp);
        e.pop_reg(X86Register::Rbp);
        e.ret();
    });
    let size = em.here() - start;
    em.obj.symbols.push(ObjSymbol {
        name: "main".to_string(),
        section: Some(SecKind::Text),
        value: start,
        size,
        is_func: true,
        is_global: true,
    });
}

// ---------------------------------------------------------------------------
// 对外入口
// ---------------------------------------------------------------------------

/// XIR 模块 → `MachineObject`（目标文件字节由写出器产出）。
///
/// # Errors
///
/// 子集外操作/被调函数、结构化失败或内部标签错误时返回 [`EmitError`]。
pub fn emit_machine_object(
    context: &mut Context,
    module: &Module,
    config: &NativeXirConfig,
) -> Result<MachineObject> {
    let mut em = Emitter::new(context, config);
    em.fmt_lld = em.rodata_str("%lld\n");
    em.fmt_f1 = em.rodata_str("%.1f\n");
    em.fmt_g = em.rodata_str("%g\n");
    em.fmt_s = em.rodata_str("%s");
    em.fmt_lld_nl = em.rodata_str("%lld");
    em.fmt_f1_nl = em.rodata_str("%.1f");
    em.fmt_g_nl = em.rodata_str("%g");
    em.str_true = em.rodata_str("true");
    em.str_false = em.rodata_str("false");
    em.str_unit = em.rodata_str("()");
    em.str_empty = em.rodata_str("");
    em.str_lb = em.rodata_str("[");
    em.str_rb = em.rodata_str("]");
    em.str_comma = em.rodata_str(", ");
    em.str_lbrace = em.rodata_str("{");
    em.str_rbrace = em.rodata_str("}");
    em.str_colon = em.rodata_str(": ");
    em.msg_div0 = em.rodata_str("除以零\n");
    em.msg_mod0 = em.rodata_str("模除零\n");
    em.msg_oom = em.rodata_str("out of memory\n");
    em.msg_unreach = em.rodata_str("unreachable\n");

    // 模块级全局（`x.core.global` 定义）：.bss 布局 + 字面量初值登记。
    // 初值进制外的部分由主包装在 `__x_main` 前写回（见 emit_global_init）。
    {
        let mut cursor: u64 = 0;
        for op in &module.ops {
            let dialect = em.context.resolve(op.name.dialect).unwrap_or("");
            let op_name = em.context.resolve(op.name.op).unwrap_or("");
            if dialect != x_xir::DIALECT_CORE || op_name != "global" {
                continue;
            }
            let Some(name) = attr_symbol(em.context, op, "name") else {
                continue;
            };
            let name = name.to_string();
            let decl_ty = match attr_value(em.context, op, "type") {
                Some(x_xir::AttrValue::Type(type_id)) => em
                    .context
                    .types
                    .get(*type_id)
                    .cloned()
                    .unwrap_or(Type::Opaque(em.context.intern("unknown"))),
                _ => Type::Opaque(em.context.intern("unknown")),
            };
            let class = decl_class(em.context, &decl_ty);
            if class == Class::Void {
                return Err(EmitError::UnsupportedOp(
                    "x.core.global (unit global)".to_string(),
                ));
            }
            let init = match attr_value(em.context, op, "init") {
                None | Some(x_xir::AttrValue::Unit) => None,
                Some(x_xir::AttrValue::Integer(number)) => Some(InitLit::Int(*number)),
                Some(x_xir::AttrValue::Bool(flag)) => Some(InitLit::Bool(*flag)),
                Some(x_xir::AttrValue::Float(number)) => Some(InitLit::Float(*number)),
                Some(x_xir::AttrValue::String(text)) => Some(InitLit::Str(text.clone())),
                Some(_) => {
                    return Err(EmitError::UnsupportedOp(
                        "x.core.global (unsupported init)".to_string(),
                    ));
                }
            };
            cursor = (cursor + 7) & !7;
            let offset = cursor;
            cursor += class.slot_width() as u64;
            em.globals.insert(
                name,
                GlobalInfo {
                    offset,
                    class,
                    decl_ty,
                    init,
                },
            );
        }
        em.obj.bss_size = cursor;
    }

    // `x.core.struct` 声明表（模块序即 type_id 下标；alloc/字段/打印布局源）。
    {
        let mut decls: Vec<NativeStructDecl> = Vec::new();
        for op in &module.ops {
            if em.context.resolve(op.name.dialect) != Some(x_xir::DIALECT_CORE)
                || em.context.resolve(op.name.op) != Some("struct")
            {
                continue;
            }
            if let Some(decl) = parse_struct_decl(em.context, op, &decls) {
                decls.push(decl);
            }
        }
        em.structs = decls;
    }

    // 收集函数与签名（参数/返回值类），并为每个函数做结构化。
    struct FnJob {
        name: String,
        flow: x_xir::StructuredFlow,
    }
    let mut jobs: Vec<FnJob> = Vec::new();
    let mut max_temps = 2usize;
    let empty: HashSet<ValueId> = HashSet::new();
    for op in &module.ops {
        let Some(region) = op.regions.first() else {
            continue; // extern 声明：调用点按内建/外部处理
        };
        let Some(name) = attr_symbol(em.context, op, "sym") else {
            continue;
        };
        let name = name.to_string();
        let flow = x_xir::structure_region(em.context, region)?;
        let params: Vec<Class> = flow
            .params
            .iter()
            .map(|&p| classify(em.context, &empty, p))
            .collect();
        max_temps = max_temps.max(params.len());
        for state in &flow.states {
            let n = match &state.transition {
                x_xir::Transition::Goto(e) => e.assignments.len(),
                x_xir::Transition::CondBranch {
                    then_edge,
                    else_edge,
                    ..
                } => then_edge.assignments.len().max(else_edge.assignments.len()),
                x_xir::Transition::Switch { cases, default, .. } => cases
                    .iter()
                    .map(|(_, e)| e.assignments.len())
                    .chain([default.assignments.len()])
                    .max()
                    .unwrap_or(0),
                _ => 0,
            };
            max_temps = max_temps.max(n);
        }
        let fn_refs = collect_global_refs(em.context, &region.blocks, &em.globals);
        let ret = fn_return_class(em.context, &empty, &region.blocks, &fn_refs, &em.globals);
        em.defined.insert(name.clone(), (params, ret));
        jobs.push(FnJob { name, flow });
    }

    // 运行时助手签名：助手体由 `emit_helpers` 以 `fn.__x_*` 标签发射，
    // 调用点经 `emit_defined_call`（sret/按指针传 XValue 的自洽约定）到达。
    // 用户函数同名时用户签名优先（助手体仍发射但不可达，无害）。
    for (name, params, ret) in [
        ("__x_list_new", Vec::new(), Class::XValue),
        (
            "__x_list_push",
            vec![Class::XValue, Class::XValue],
            Class::Void,
        ),
        (
            "__x_list_push_int",
            vec![Class::XValue, Class::Int],
            Class::Void,
        ),
        ("__x_list_len", vec![Class::XValue], Class::Int),
        (
            "__x_list_get",
            vec![Class::XValue, Class::Int],
            Class::XValue,
        ),
        (
            "__x_index",
            vec![Class::XValue, Class::XValue],
            Class::XValue,
        ),
        ("__x_index_str", vec![Class::Str, Class::Int], Class::XValue),
        ("__x_from_char", vec![Class::Int], Class::XValue),
        ("__x_map_new", Vec::new(), Class::XValue),
        (
            "__x_map_put",
            vec![Class::XValue, Class::XValue, Class::XValue],
            Class::Void,
        ),
        (
            "__x_map_get",
            vec![Class::XValue, Class::XValue],
            Class::XValue,
        ),
        ("__x_as_int", vec![Class::XValue], Class::Int),
        ("__x_as_float", vec![Class::XValue], Class::Float),
        ("__x_as_bool", vec![Class::XValue], Class::Bool),
        ("__x_as_str", vec![Class::XValue], Class::Str),
    ] {
        em.defined.entry(name.to_string()).or_insert((params, ret));
    }
    // 助手调用最多 3 个参数临时槽（`__x_map_put`）。
    max_temps = max_temps.max(3);

    // 无 main 入口时主包装不存在：需要运行期初值的全局无法初始化，
    // 硬报错而不是静默零初始化（.bss 零值不足以表达非平凡字面量）。
    let needs_init = em.globals.values().any(|info| match &info.init {
        Some(InitLit::Int(n)) => *n != 0,
        Some(InitLit::Bool(b)) => *b,
        Some(InitLit::Float(f)) => *f != 0.0,
        Some(InitLit::Str(_)) => true,
        None => false,
    });
    if needs_init && !em.defined.contains_key("main") {
        return Err(EmitError::UnsupportedOp(
            "x.core.global (init without main)".to_string(),
        ));
    }

    let has_main = em.defined.contains_key("main");
    if has_main {
        let ret = em
            .defined
            .get("main")
            .map(|(_, r)| *r)
            .unwrap_or(Class::Void);
        emit_main_wrapper(&mut em, ret);
    }
    for job in &jobs {
        // 按名字从 module.ops 重新定位同名函数 op 取其 blocks。
        let op = module
            .ops
            .iter()
            .find(|op| {
                !op.regions.is_empty()
                    && attr_symbol(em.context, op, "sym") == Some(job.name.as_str())
            })
            .ok_or_else(|| EmitError::Write(format!("函数 {} 丢失", job.name)))?;
        let (symbol_name, start, size) = emit_function(
            &mut em,
            &job.name,
            &op.regions[0].blocks,
            &job.flow,
            max_temps,
        )?;
        em.obj.symbols.push(ObjSymbol {
            name: symbol_name,
            section: Some(SecKind::Text),
            value: start,
            size,
            is_func: true,
            is_global: true,
        });
    }
    emit_helpers(&mut em);
    em.apply_fixups()?;
    Ok(em.obj)
}

/// XIR 模块 → 目标文件字节（按配置写 ELF/COFF/Mach-O）。
///
/// # Errors
///
/// 发射或写出失败时返回 [`EmitError`]。
pub fn emit_object_bytes(
    context: &mut Context,
    module: &Module,
    config: &NativeXirConfig,
) -> Result<Vec<u8>> {
    let obj = emit_machine_object(context, module, config)?;
    let bytes = match config.target.os {
        Os::Windows => crate::emitter_coff::write_coff(&obj, TargetArch::X86_64),
        Os::Macos => crate::emitter_macho::write_macho(&obj, TargetArch::X86_64),
        _ => crate::emitter::write_relocatable_elf_for(&obj, TargetArch::X86_64),
    }
    .map_err(|e| EmitError::Write(e.to_string()))?;
    Ok(bytes)
}

/// [`x_codegen::Backend`] adapter for the native XIR emitter (Tier1).
///
/// `emit` writes the relocatable object bytes; `link` writes the object
/// to a sibling `.o`/`.obj` file and drives `zig cc` (preferred) or the
/// system `cc`. Legalization is the shared `x_xir` target pass.
#[derive(Clone, Debug)]
pub struct NativeXirBackend {
    /// 发射配置（ABI 与目标格式）。
    pub config: NativeXirConfig,
}

impl Default for NativeXirBackend {
    fn default() -> Self {
        Self {
            config: NativeXirConfig::default(),
        }
    }
}

impl NativeXirBackend {
    /// 以给定配置构造。
    #[must_use]
    pub fn new(config: NativeXirConfig) -> Self {
        Self { config }
    }
}

impl x_codegen::Backend for NativeXirBackend {
    type Config = NativeXirConfig;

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
        target: &TargetSpec,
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
        let bytes = emit_object_bytes(&mut context, module, &self.config).map_err(|error| {
            x_codegen::BackendError::Emit {
                message: error.to_string(),
            }
        })?;
        out.write_all(&bytes)
            .map_err(|error| x_codegen::BackendError::io(&error))?;
        Ok(x_codegen::EmitOutput {
            primary: Some(x_codegen::Artifact::new(
                "main.o",
                bytes,
                x_codegen::ArtifactKind::Object,
            )),
            ..x_codegen::EmitOutput::default()
        })
    }

    fn link(
        &self,
        inputs: &[x_codegen::Artifact],
        out: &std::path::Path,
        _options: &x_codegen::LinkOptions,
    ) -> std::result::Result<(), x_codegen::BackendError> {
        use std::process::Command;
        let object = inputs
            .first()
            .ok_or_else(|| x_codegen::BackendError::Link {
                message: "没有可链接的目标文件".to_string(),
            })?;
        let obj_path = out.with_extension("xir.o");
        std::fs::write(&obj_path, &object.bytes)
            .map_err(|error| x_codegen::BackendError::io(&error))?;
        let mut last_err = String::new();
        for tool in ["zig", "cc", "clang", "gcc"] {
            let mut cmd = Command::new(tool);
            if tool == "zig" {
                cmd.arg("cc");
            }
            cmd.arg(&obj_path).arg("-o").arg(out);
            match cmd.output() {
                Ok(output) if output.status.success() => return Ok(()),
                Ok(output) => {
                    last_err = String::from_utf8_lossy(&output.stderr).to_string();
                }
                Err(e) => last_err = e.to_string(),
            }
        }
        Err(x_codegen::BackendError::Link {
            message: format!("链接失败（zig cc/cc 均不可用或出错）: {last_err}"),
        })
    }
}

#[cfg(test)]
mod tests {
    use x_mir::{
        MirBinOp, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
        SsaTerminator, SsaValue, SsaValueKind,
    };
    use x_xir::{lower_ssa_function, Context, Module};

    use super::*;

    /// 集合步长与 `x-abi` 布局钉死：列表元素 lea 链（5×8）省略了因子 5，
    /// 若宽值尺寸变化会静默错位；映射条目 imul 立即数与 key/val 偏移同理。
    #[test]
    fn collection_strides_match_abi_layout() {
        let layout = x_abi::CollectionLayout::native();
        assert_eq!(XVALUE_SIZE, 40);
        assert_eq!(layout.map_entry_size as i32, 2 * XVALUE_SIZE);
        assert_eq!(MAP_ENTRY_SIZE, layout.map_entry_size as i32);
        assert_eq!(MAP_ENTRY_KEY, 0);
        assert_eq!(MAP_ENTRY_VAL, XVALUE_SIZE);
        assert_eq!(LIST_LEN_OFF, 0);
        assert_eq!(MAP_LEN_OFF, 0);
    }

    fn value(ty: MirType, block: usize, kind: SsaValueKind) -> SsaValue {
        SsaValue { ty, block, kind }
    }

    fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
        value(MirType::Int(64), block, kind)
    }

    /// pick(a, b) = if a == b { 10 } else { 20 }（与 TS/Zig 发射器同一 fixture 形态）。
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
                value(MirType::Bool, 0, SsaValueKind::Instruction),
                int_value(1, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(3, SsaValueKind::Phi),
            ],
        }
    }

    /// main：print(pick(3,3))、print(pick(3,4))（x_from_int + x_print，与真实下降一致）。
    fn main_ssa() -> SsaFunction {
        let call = |dest: usize, func: &str, args: Vec<usize>| SsaInstruction::Call {
            dest: Some(dest),
            func: SsaOperand::Global(func.to_string()),
            args: args.into_iter().map(SsaOperand::Value).collect(),
        };
        SsaFunction {
            name: "main".to_string(),
            parameters: Vec::new(),
            parameter_types: Vec::new(),
            return_type: MirType::Unit,
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![
                    SsaInstruction::Assign {
                        dest: 0,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(3)),
                    },
                    SsaInstruction::Assign {
                        dest: 1,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(3)),
                    },
                    call(2, "pick", vec![0, 1]),
                    call(3, "x_from_int", vec![2]),
                    SsaInstruction::Call {
                        dest: None,
                        func: SsaOperand::Global("x_print".to_string()),
                        args: vec![SsaOperand::Value(3)],
                    },
                    SsaInstruction::Assign {
                        dest: 4,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(4)),
                    },
                    call(5, "pick", vec![0, 4]),
                    call(6, "x_from_int", vec![5]),
                    SsaInstruction::Call {
                        dest: None,
                        func: SsaOperand::Global("x_print".to_string()),
                        args: vec![SsaOperand::Value(6)],
                    },
                ],
                terminator: SsaTerminator::Return { value: None },
            }],
            values: vec![
                int_value(0, SsaValueKind::Instruction),
                int_value(0, SsaValueKind::Instruction),
                int_value(0, SsaValueKind::Instruction),
                value(MirType::Unknown, 0, SsaValueKind::Instruction),
                int_value(0, SsaValueKind::Instruction),
                int_value(0, SsaValueKind::Instruction),
                value(MirType::Unknown, 0, SsaValueKind::Instruction),
            ],
        }
    }

    fn build_module() -> (Context, Module) {
        let mut context = Context::new();
        let mut module = Module::new();
        for f in [diamond_ssa(), main_ssa()] {
            let op = lower_ssa_function(&mut context, &f).expect("lowers");
            module.add(op);
        }
        (context, module)
    }

    fn zig_available() -> bool {
        std::process::Command::new("zig")
            .arg("version")
            .output()
            .map(|o| o.status.success())
            .unwrap_or(false)
    }

    #[test]
    fn emitted_object_has_main_and_pick_symbols() {
        let (mut context, module) = build_module();
        for config in [
            NativeXirConfig::x86_64_linux(),
            NativeXirConfig::x86_64_windows(),
        ] {
            let obj = emit_machine_object(&mut context, &module, &config).expect("emits");
            let names: Vec<&str> = obj.symbols.iter().map(|s| s.name.as_str()).collect();
            assert!(names.contains(&"main"), "missing main: {names:?}");
            assert!(names.contains(&"pick"), "missing pick: {names:?}");
            assert!(!obj.text.is_empty());
            let bytes = emit_object_bytes(&mut context, &module, &config).expect("writes");
            assert!(!bytes.is_empty());
        }
    }

    #[test]
    fn emitted_program_runs_and_prints() {
        let (mut context, module) = build_module();
        let bytes = emit_object_bytes(&mut context, &module, &NativeXirConfig::x86_64_windows())
            .expect("emits");
        if !zig_available() {
            eprintln!("zig unavailable; object checked structurally only");
            return;
        }
        let dir = std::env::temp_dir();
        let obj_path = dir.join(format!("x-xir-native-test-{}.obj", std::process::id()));
        let exe_path = dir.join(format!("x-xir-native-test-{}.exe", std::process::id()));
        std::fs::write(&obj_path, &bytes).expect("writes obj");
        let linked = std::process::Command::new("zig")
            .args(["cc"])
            .arg(&obj_path)
            .args(["-o"])
            .arg(&exe_path)
            .output()
            .expect("zig cc runs");
        assert!(
            linked.status.success(),
            "zig cc failed: {}",
            String::from_utf8_lossy(&linked.stderr)
        );
        let run = std::process::Command::new(&exe_path)
            .output()
            .expect("exe runs");
        let _ = std::fs::remove_file(&obj_path);
        let _ = std::fs::remove_file(&exe_path);
        assert!(
            run.status.success(),
            "exe failed: {}",
            String::from_utf8_lossy(&run.stderr)
        );
        // Windows 文本模式会把 \n 转成 \r\n，归一化后比较。
        let stdout = String::from_utf8_lossy(&run.stdout).replace("\r\n", "\n");
        assert_eq!(stdout, "10\n20\n");
    }

    #[test]
    fn selected_trunc_cast_program_runs_and_prints() {
        let ssa = SsaFunction {
            name: "main".to_string(),
            parameters: Vec::new(),
            parameter_types: Vec::new(),
            return_type: MirType::Int(64),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![
                    SsaInstruction::Assign {
                        dest: 0,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(300)),
                    },
                    SsaInstruction::Cast {
                        dest: 1,
                        value: SsaOperand::Value(0),
                        ty: MirType::Int(8),
                    },
                    SsaInstruction::Call {
                        dest: None,
                        func: SsaOperand::Global("x_print".to_string()),
                        args: vec![SsaOperand::Value(1)],
                    },
                    SsaInstruction::Assign {
                        dest: 2,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(0)),
                    },
                ],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(2)),
                },
            }],
            values: vec![
                value(MirType::Int(64), 0, SsaValueKind::Instruction),
                value(MirType::Int(8), 0, SsaValueKind::Instruction),
                value(MirType::Int(64), 0, SsaValueKind::Instruction),
            ],
        };
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &ssa).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        x_xir::select_target_casts(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cast selection verifies");
        let bytes = emit_object_bytes(&mut context, &module, &NativeXirConfig::x86_64_windows())
            .expect("emits");
        if !zig_available() {
            eprintln!("zig unavailable; object checked structurally only");
            return;
        }
        let dir = std::env::temp_dir();
        let obj_path = dir.join(format!(
            "x-xir-native-test-{}-trunc.obj",
            std::process::id()
        ));
        let exe_path = dir.join(format!(
            "x-xir-native-test-{}-trunc.exe",
            std::process::id()
        ));
        std::fs::write(&obj_path, &bytes).expect("writes obj");
        let linked = std::process::Command::new("zig")
            .args(["cc"])
            .arg(&obj_path)
            .args(["-o"])
            .arg(&exe_path)
            .output()
            .expect("zig cc runs");
        assert!(
            linked.status.success(),
            "zig cc failed: {}",
            String::from_utf8_lossy(&linked.stderr)
        );
        let run = std::process::Command::new(&exe_path)
            .output()
            .expect("exe runs");
        let _ = std::fs::remove_file(&obj_path);
        let _ = std::fs::remove_file(&exe_path);
        assert!(
            run.status.success(),
            "exe failed: {}",
            String::from_utf8_lossy(&run.stderr)
        );
        let stdout = String::from_utf8_lossy(&run.stdout).replace("\r\n", "\n");
        assert_eq!(stdout, "44\n");
    }

    #[test]
    fn selected_cmp_program_runs_and_prints() {
        let (mut context, mut module) = build_module();
        x_xir::select_target_cmps(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cmp selection verifies");
        let bytes = emit_object_bytes(&mut context, &module, &NativeXirConfig::x86_64_windows())
            .expect("emits");
        if !zig_available() {
            eprintln!("zig unavailable; object checked structurally only");
            return;
        }
        let dir = std::env::temp_dir();
        let obj_path = dir.join(format!("x-xir-native-test-{}-cmp.obj", std::process::id()));
        let exe_path = dir.join(format!("x-xir-native-test-{}-cmp.exe", std::process::id()));
        std::fs::write(&obj_path, &bytes).expect("writes obj");
        let linked = std::process::Command::new("zig")
            .args(["cc"])
            .arg(&obj_path)
            .args(["-o"])
            .arg(&exe_path)
            .output()
            .expect("zig cc runs");
        assert!(
            linked.status.success(),
            "zig cc failed: {}",
            String::from_utf8_lossy(&linked.stderr)
        );
        let run = std::process::Command::new(&exe_path)
            .output()
            .expect("exe runs");
        let _ = std::fs::remove_file(&obj_path);
        let _ = std::fs::remove_file(&exe_path);
        assert!(
            run.status.success(),
            "exe failed: {}",
            String::from_utf8_lossy(&run.stderr)
        );
        // Windows 文本模式会把 \n 转成 \r\n，归一化后比较。
        let stdout = String::from_utf8_lossy(&run.stdout).replace("\r\n", "\n");
        assert_eq!(stdout, "10\n20\n");
    }

    #[test]
    fn backend_registry_legalizes_and_emits() {
        use x_codegen::BackendRegistry;

        let (mut context, mut module) = build_module();
        let mut registry = BackendRegistry::new();
        registry.register(
            "native-xir",
            NativeXirBackend::new(NativeXirConfig::x86_64_windows()),
        );
        assert_eq!(
            registry
                .capabilities("native-xir")
                .expect("capabilities")
                .tier,
            x_codegen::Tier::Tier1
        );
        let backend = registry.get_mut("native-xir").expect("registered backend");
        backend
            .legalize(&mut context, &mut module, &TargetSpec::x86_64_windows())
            .expect("legalizes");
        let mut out: Vec<u8> = Vec::new();
        let output = backend.emit(&context, &module, &mut out).expect("emits");
        assert!(!out.is_empty());
        assert_eq!(output.primary.expect("primary artifact").name, "main.o");
    }
}
