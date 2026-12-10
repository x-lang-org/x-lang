//! x86-64 直出机器码生成器 (System V AMD64 / Microsoft x64 ABI)
//!
//! 把 LIR 直接降级为 `.text` 机器码字节，并收集字符串/全局数据、符号表与
//! 重定位。函数内跳转/调用以 fixup 记录、布局完成后回填；外部调用与
//! 字符串/全局引用以重定位（ELF 或 COFF）交给链接器。

use std::collections::{HashMap, HashSet};

use crate::arch::X86Register;
use crate::encoding::{Condition, X86_64Encoder};
use crate::{NativeError, NativeResult, TargetOS};
use x_lir as lir;

use super::{MachineObject, ObjReloc, ObjSymbol, RelKind, RelTarget, SecKind};

/// 发射一条指令的字节到 `.text`
macro_rules! emit {
    ($self:ident, $($call:tt)*) => {{
        let mut __enc = X86_64Encoder::new();
        __enc.$($call)*;
        $self.text.extend_from_slice(__enc.result());
    }};
}

/// 实参寄存器类别（System V AMD64）
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum ArgClass {
    Int,
    Sse,
}

/// SSE 参数寄存器编号（xmm0..xmm7）
const SSE_ARG_REGS: [u8; 8] = [0, 1, 2, 3, 4, 5, 6, 7];

/// printf 打印种类（按实参静态类型选择）
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum PrintKind {
    Int,
    Float,
    Str,
    Char,
    Bool,
    Ptr,
}

impl PrintKind {
    fn spec(self) -> &'static str {
        match self {
            PrintKind::Int => "%lld",
            PrintKind::Float => "%g",
            PrintKind::Str => "%s",
            PrintKind::Char => "%c",
            PrintKind::Bool => "%s",
            PrintKind::Ptr => "%p",
        }
    }

    fn from_type(ty: &lir::Type) -> Self {
        use lir::Type;
        let ty = match ty {
            Type::Qualified(_, inner) => inner.as_ref(),
            t => t,
        };
        match ty {
            Type::Bool => PrintKind::Bool,
            Type::Float | Type::Double | Type::LongDouble => PrintKind::Float,
            Type::Char | Type::Schar | Type::Uchar => PrintKind::Char,
            Type::Pointer(inner) => {
                let inner = match inner.as_ref() {
                    Type::Qualified(_, i) => i.as_ref(),
                    t => t,
                };
                if matches!(inner, Type::Char | Type::Schar | Type::Uchar) {
                    PrintKind::Str
                } else {
                    PrintKind::Ptr
                }
            }
            Type::Int
            | Type::Uint
            | Type::Short
            | Type::Ushort
            | Type::Long
            | Type::Ulong
            | Type::LongLong
            | Type::UlongLong
            | Type::Size
            | Type::Ptrdiff
            | Type::Intptr
            | Type::Uintptr => PrintKind::Int,
            _ => PrintKind::Int,
        }
    }
}

const ARG_REGS_SYSV: [X86Register; 6] = [
    X86Register::Rdi,
    X86Register::Rsi,
    X86Register::Rdx,
    X86Register::Rcx,
    X86Register::R8,
    X86Register::R9,
];

/// Microsoft x64：前四个参数按位置使用 RCX/RDX/R8/R9（浮点用同位置的 XMM）。
const ARG_REGS_WIN64: [X86Register; 4] = [
    X86Register::Rcx,
    X86Register::Rdx,
    X86Register::R8,
    X86Register::R9,
];

/// Microsoft x64：调用者为被调用者预留的 32 字节 home/shadow space。
const WIN64_SHADOW_SPACE: usize = 32;

/// 循环提升列表数据指针可用的 callee-saved 寄存器池。仅在 Microsoft x64
/// 上启用：rsi/rdi 由被调方保存且本后端不把它们用作临时/实参寄存器。
/// System V 上两者是调用者保存的实参寄存器，不能常驻。
const HOIST_POOL: [X86Register; 2] = [X86Register::Rsi, X86Register::Rdi];

/// 函数级与内联点局部提升共用的 callee-saved 整型寄存器池。这些寄存器
/// 在调用前后保持不变，提升后的局部量可以跨越调用存活。
const PROMOTED_GPRS: [X86Register; 5] = [
    X86Register::Rbx,
    X86Register::R12,
    X86Register::R13,
    X86Register::R14,
    X86Register::R15,
];

/// 内联 `x_sb_append` 快速路径（调试时可关闭）。
const TRY_SB_INLINE: bool = true;

/// 同一个 GPR 的 32 位视图：写 32 位寄存器自动清零高半，`mov r32,r32`
/// 即“零扩展到 64 位”。
fn reg32_of(reg: X86Register) -> X86Register {
    match reg {
        X86Register::Rax => X86Register::Eax,
        X86Register::Rbx => X86Register::Ebx,
        X86Register::Rcx => X86Register::Ecx,
        X86Register::Rdx => X86Register::Edx,
        X86Register::Rsi => X86Register::Esi,
        X86Register::Rdi => X86Register::Edi,
        X86Register::Rbp => X86Register::Ebp,
        X86Register::Rsp => X86Register::Esp,
        X86Register::R8 => X86Register::R8d,
        X86Register::R9 => X86Register::R9d,
        X86Register::R10 => X86Register::R10d,
        X86Register::R11 => X86Register::R11d,
        X86Register::R12 => X86Register::R12d,
        X86Register::R13 => X86Register::R13d,
        X86Register::R14 => X86Register::R14d,
        X86Register::R15 => X86Register::R15d,
        other => other,
    }
}

/// 已被循环提升移出热循环体的列表句柄，其使用得分除以该值。/// 这类句柄在热路径上不再被读取（元素数据指针已池化），不应挤占
/// 循环内标量的寄存器家。
const HOIST_HANDLE_DIV: u64 = 8;

/// 函数内跳转修补（rel32 指向某个标签）
struct JumpFixup {
    field: usize,
    label: String,
}

/// 调用修补（rel32 指向某个函数，可能是内部或外部）
struct CallFixup {
    field: usize,
    callee: String,
}

/// SWAR popcount 惯用式的位宽（调用点用单条 POPCNT 替代整段位运算）。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum PopcountKind {
    Bits32,
    Bits64,
}

/// 全局变量槽（位于 .data 或 .bss）
struct GlobalSlot {
    offset: u64,
    section: SecKind,
}

/// 已定义函数符号（.text 内）
struct FuncSym {
    name: String,
    offset: u64,
    size: u64,
}

/// 局部寄存器提升的扫描结果。
#[derive(Default)]
struct PromotionScan {
    /// 变量名 -> 加权使用次数（循环越深权重越高）
    uses: HashMap<String, u64>,
    /// 变量名 -> 声明次数（参数也算一次）
    decls: HashMap<String, u32>,
    /// 被取地址等无法放进寄存器的变量
    banned: HashSet<String>,
}

/// 内联点局部提升的已生效内容：哪些 callee-saved 寄存器被借用、需要在
/// 体内结束后恢复原值；插入了 `promoted`/`promoted_xmm` 的名字；以及该
/// 内联点的重命名前缀（体结束后把该前缀的临时映射清掉，避免残留条目
/// 阻塞后续内联点）。
#[derive(Default)]
struct InlinePromotion {
    /// (寄存器, 保存槽偏移)：借用前备份到帧槽的 GPR 原值。
    gpr_saves: Vec<(X86Register, i32)>,
    /// (XMM 家, 保存槽偏移)：借用前备份到帧槽的 XMM 原值。
    xmm_saves: Vec<(u8, i32)>,
    names: Vec<String>,
    prefix: String,
}

/// 循环内已证明（tag/kind 不变、不增长）的列表局部。
///
/// `data_slot` 是该列表元素数组指针的帧槽，`len_slot` 是长度的帧槽：
/// 进入循环时一次性解析 `XValue -> XList* -> {len, data}`，循环体内直接
/// `[data + index*8]`（有检查访问只比较已提升的长度），省去每次访问的
/// 依赖载入。`kind` 保持运行时 `XKind` 码。Windows x64 上数据指针还可以
/// 常驻一个未被后端使用的 callee-saved 寄存器（`data_reg`），省去帧槽载入。
/// 可作为一条 SSE/AVX 指令操作数的浮点叶子。
#[derive(Clone, Copy)]
enum XmmOperand {
    /// 已驻留 XMM 的值（提升寄存器）
    Reg(u8),
    /// [rbp - disp] 栈槽
    RbpMem(i32),
    /// [rbp + index*8 + disp] 定长栈数组元素（index 为提升整数寄存器）
    RbpIdxMem(X86Register, i32),
    /// 常量池里的 f64 位模式（位模式本身，发射时驻留）
    RipConst(u64),
}

/// 打包成对求值的一对“道”叶子（lane0 = 低道，lane1 = 高道）。
enum PackLeaf<'a> {
    /// 同一列表、同一提升下标寄存器、相邻槽的一对无检查读取。
    Mem {
        list: &'a str,
        idx_reg: X86Register,
        disp: i32,
    },
    /// 两个各自可装入 XMM 低道的标量叶子（变量/常量/定长数组元素）。
    Scalar(&'a lir::Expression, &'a lir::Expression),
    /// 两条完全相同的纯标量叶子（如两道的同一质量），广播到两个道。
    Broadcast(&'a lir::Expression),
}

#[derive(Debug, Clone)]
struct HoistedFact {
    kind: i64,
    data_slot: Option<i32>,
    len_slot: i32,
    data_reg: Option<X86Register>,
    /// Field receivers: the expression that re-materialises the handle for
    /// slow paths (e.g. `base->field`). `None` for plain list locals.
    receiver: Option<lir::Expression>,
}

/// 定长栈数组元素存储的下标形态（元素 8 字节）。
#[derive(Debug, Clone, Copy)]
enum FixedStoreIdx {
    /// `[rbp + disp]` 常量下标。
    Const(i32),
    /// `[base + reg*8 + disp]`：单个提升整数寄存器下标。
    Reg(X86Register, i32),
    /// `[base + (a + b)*8]`：两个提升整数寄存器相加（先 lea）。
    Sum(X86Register, X86Register),
    /// `[base + (reg*k + d)*8]`：提升寄存器乘小常量再加常量（先 imul）。
    Scaled(X86Register, i64, i32),
}

/// 块拷贝循环的元素类别（两侧必须一致才能按 8 字节原样搬运）。
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum CopyElemKind {
    Float,
    Int,
}

/// 块拷贝循环的一侧：定长栈数组或运行时列表。
#[derive(Debug, Clone)]
enum CopyRegion {
    /// 定长栈数组：变量名、帧槽偏移、是否数组形参、元素个数、元素类别。
    Fixed {
        name: String,
        off: i32,
        is_param: bool,
        len: i64,
        kind: CopyElemKind,
    },
    /// 运行时列表：变量名与元素类别。
    List { name: String, kind: CopyElemKind },
}

impl CopyRegion {
    fn kind(&self) -> CopyElemKind {
        match self {
            CopyRegion::Fixed { kind, .. } | CopyRegion::List { kind, .. } => *kind,
        }
    }
}

/// 识别出的“按计数逐元素复制”循环（元素 8 字节，顺序一致、不重叠）。
#[derive(Debug, Clone)]
struct CopyLoopPlan {
    src: CopyRegion,
    dst: CopyRegion,
    /// 源下标的循环不变部分：源下标 = base + iv（None 表示就是 iv）。
    src_base: Option<lir::Expression>,
    dst_base: Option<lir::Expression>,
    /// 归纳变量。
    iv: String,
    /// 迭代次数（条件 `iv < count`）。
    count: i64,
    /// 循环体内承接元素值的临时变量（循环结束后保存最后一个元素）。
    tmp: Option<String>,
}

/// 识别出的 4×4 双精度矩阵乘行更新（列循环）：
/// `dst[rr+col] = Σ_k a[rr+k] * b[4k+col]`，col 从 0 到 3。
#[derive(Debug, Clone)]
struct MatmulPlan {
    off_a: i32,
    off_b: i32,
    off_dst: i32,
    dst_name: String,
    rr: String,
    col: String,
}

/// “列表 → 定长数组拷贝 + 4×4 行循环乘 + 数组 → 列表拷贝”三元组。
///
/// 中间的两个栈数组只在本段内使用（调用方已证明），因此可以完全不物化：
/// 直接从源列表的内存读入 B 的四行、把结果行直接写回目标列表。
#[derive(Debug, Clone)]
struct FusedListMatmul {
    /// 源列表（父矩阵所在区域）。
    in_region: CopyRegion,
    in_base: lir::Expression,
    /// 目标列表（结果写回的区域）。
    out_region: CopyRegion,
    out_base: lir::Expression,
    /// 本地矩阵 A 的帧偏移（字节，正值）。
    a_off: i32,
    /// 行循环体内的行/列临时与行归纳变量。
    rr: String,
    col: String,
    row_iv: String,
    /// 两段拷贝循环共用的归纳变量。
    iv: String,
    /// 两段拷贝循环的“最后读到元素”临时变量。
    in_tmp: Option<String>,
    out_tmp: Option<String>,
    /// 矩阵乘行循环与拷贝回循环在本块中的语句下标。
    w2_ix: usize,
    w3_ix: usize,
}

pub struct MachineCodeGen {
    #[allow(dead_code)]
    os: TargetOS,
    /// 运行时 `XValue`/`XList` 布局常量，唯一来源 `x-abi`（与
    /// `library/runtime/xrt.h` 的 `_Static_assert` 和漂移单测互锁）。
    runtime: x_abi::RuntimeConstants,

    text: Vec<u8>,
    rodata: Vec<u8>,
    data: Vec<u8>,
    bss_size: u64,

    /// 字符串 -> .rodata 偏移
    string_offsets: HashMap<String, u64>,
    /// 浮点常量位模式 -> .rodata 偏移（8 字节对齐，内容去重）
    f64_offsets: HashMap<u64, u64>,
    /// fabs 的 16 字节符号位掩码（两个 lane）在 .rodata 的偏移
    abs_mask_off: Option<u64>,
    /// 全局变量名 -> .bss/.data 槽
    globals: HashMap<String, GlobalSlot>,
    /// `extern "c" var` 等：不分配本地存储，链接期解析
    extern_globals: HashSet<String>,
    /// Windows：stdin/stdout/stderr 在 CRT 头文件里是宏，没有可链接的
    /// 全局符号；改为调用运行时访问器。
    stdio_globals: HashSet<String>,
    /// 全局变量名 -> 静态类型
    global_types: HashMap<String, lir::Type>,
    /// 函数名 -> 返回类型（用于浮点返回值搬运）
    func_return_types: HashMap<String, lir::Type>,
    /// 字段静态类型 StructName::field -> 类型
    field_types: HashMap<String, lir::Type>,

    /// 本函数局部/参数 -> [rbp - offset]（offset 为正）
    local_offsets: HashMap<String, i32>,
    /// 本函数被提升到 callee-saved 寄存器的局部/参数 -> 寄存器
    promoted: HashMap<String, X86Register>,
    /// 被提升寄存器原值的保存槽：(寄存器, [rbp - offset])
    promoted_saves: Vec<(X86Register, i32)>,
    /// 定长数组参数名（其槽存放指向元素的指针，而非内联数组）。
    array_params: std::collections::HashSet<String>,
    /// 当前函数是定长数组返回值：隐藏 sret 指针的参数槽偏移。
    array_ret_slot: Option<i32>,
    /// 当前函数是否返回定长数组。
    current_fn_returns_array: bool,
    /// 返回定长数组的 (元素类型, 长度)。
    array_ret_shape: Option<(lir::Type, usize)>,
    /// 本函数单次赋值、来自类字段的局部（`t = arg0.field`）。
    hoist_field_aliases: std::collections::HashMap<String, String>,
    /// 本函数循环提升的列表事实（每进入一个循环扫描其循环体）。
    #[allow(
        clippy::type_complexity,
        reason = "three parallel maps form one loop-hoist fact set"
    )]
    hoist_facts: Option<(
        std::collections::HashMap<String, usize>,
        std::collections::HashMap<String, i64>,
        std::collections::HashMap<String, String>,
    )>,
    /// 当前循环体中被提升的列表：局部名 -> 元素数组指针帧槽与 kind。
    /// 仅在该循环体内有效；嵌套循环会压栈保存/恢复。
    hoisted: std::collections::HashMap<String, HoistedFact>,
    /// 语句级内联形参 -> 调用方变量（`__inlN_f_argK` -> `argK`）：形参持有
    /// 调用方同一个对象，内联体里的 `param.field` 接收者因此可以命中调用方
    /// 循环预先提升的 `base.field` 事实。
    inline_base_aliases: std::collections::HashMap<String, String>,
    /// 内联体内单次赋值、来自字段读取的临时量：临时名 -> (base, field)。
    inline_field_temps: std::collections::HashMap<String, (String, String)>,
    /// 当前函数体里每个局部名的读取次数（目标位置不算读）。单次读取的
    /// 标量临时量被打包更新整段吸收时可以安全跳过它的正常写回。
    var_read_counts: std::collections::HashMap<String, usize>,
    /// 当前循环范围守卫覆盖的列表：局部名 -> kind 码。循环版本化的快速
    /// 版本中，这些列表的检查式访问按无检查发射；守卫失败走检查式版本。
    /// 范围守卫快速版本：接收者 -> (kind 码, 已证明的下标表达式)。
    /// 只有这些下标表达式在快速版本里改写成无检查访问。
    range_guarded: HashMap<String, (i64, Vec<lir::Expression>)>,
    /// 本函数是否使用 `rsi`/`rdi` 常驻列表数据指针（仅 Win64，二者是
    /// callee-saved 且后端不作其它用途）。入口保存原值、尾声恢复。
    use_hoist_pool: bool,
    /// 已占用的池寄存器数量：嵌套循环从该下标之后分配，内层不会覆盖
    /// 外层仍在使用的数据指针。
    hoist_regs_active: usize,
    /// 内层热循环抢占池寄存器时，外层数据的保存槽（循环退出后恢复）。
    hoist_spills: Vec<(X86Register, i32)>,
    /// 当前语句的定长数组整体赋值可跳过的元素掩码（帧槽偏移 + 掩码）。
    dead_array_init: Option<(i32, Vec<bool>)>,
    /// 当前块内直线路径上的“局部量 = 整型字面量”事实（仅标量局部量，
    /// 控制流/取地址/其它写入会保守失效）。常量计数循环展开据此取得
    /// 归纳量的初值；随 `gen_block` 保存/恢复，作用域即块。
    literal_bindings: HashMap<String, i64>,
    /// 函数内取过地址（或作为数组实参传递）的定长数组局部名。
    addr_taken_arrays: HashSet<String>,
    /// 池寄存器原值的保存槽：(寄存器, [rbp - offset])
    hoist_pool_saves: Vec<(X86Register, i32)>,
    /// 函数内取过地址的标量局部：其值可能被指针写入改变，不能作为
    /// 范围守卫的循环不变基址量。
    address_taken_scalars: HashSet<String>,
    /// 已定义用户函数集合（用于增长判定）。
    defined_fn_names: std::collections::HashSet<String>,
    /// 浮点局部/参数 -> XMM 寄存器家。单寄存家：被提升的浮点量只存于
    /// XMM（栈槽不复读写），省去每层运算的 GPR↔XMM 与 rax 位型往返。
    /// 要求该名字未被取地址（plan_promotion 已排除）；被调方保存的
    /// xmm6..15 可直接使用，易失的 xmm4/5 由调用点存/取保护。
    promoted_xmm: HashMap<String, u8>,
    /// 被提升 XMM 原值的保存槽：(xmm 编号, [rbp - offset])
    promoted_xmm_saves: Vec<(u8, i32)>,
    /// 调用点保护的易失 XMM 提升家：(xmm 编号, 专用溢出槽)。扩展池后
    /// Win64 的 xmm4/5（以及 SysV 的 xmm12..15）不属于被调方保存寄存器，
    /// 调用指令会破坏它们；每次 call 前后各做一次存/取，值原样往返，
    /// 与当前占用该寄存器的变量名无关。
    call_saved_xmm: Vec<(u8, i32)>,
    /// 函数级内联点 GPR 预留：函数体里存在可内联的用户函数调用时，未被
    /// 函数级提升占用的 callee-saved GPR 在序言保存、尾声恢复。内联点
    /// 直接借用这些寄存器，省去每个调用点的存/取；已被外层内联点或
    /// 函数级提升占用的寄存器不可借用，因此借用的值不会互相覆盖。
    inline_reserve_gprs: Vec<X86Register>,
    /// 函数级内联点 XMM 预留：与 GPR 同理。内联点提升借用的 XMM 家若未
    /// 被函数级提升占用，就在序言统一保存、尾声恢复；内联点直接使用，
    /// 不必在每个内联体（可能位于热循环里）逐次存/取。
    inline_reserve_xmm: Vec<u8>,
    /// 浮点表达式求值可用的暂存 XMM 上界（不含）：xmm0..limit-1。提升寄存器
    /// 从该值开始编号，两池永不重叠；Win64 上提升到 xmm4..15（12 个，暂存
    /// xmm0..3），SysV 上暂只提升到 xmm12..15（12 个暂存）。
    float_scratch_limit: u8,
    /// 宿主是否支持 AVX：支持时浮点运算使用 VEX 三操作数编码，避免 SSE
    /// 两操作数形式为保留源操作数而生成的 movapd，并允许把常量/栈槽作为
    /// 内存操作数直接并入一条指令。生成目标与宿主一致（native 后端）。
    avx: bool,
    /// 当前栈帧已用字节
    stack_size: usize,
    /// 当前临时压栈深度（8 字节槽数），用于在 call 前对齐 rsp 到 16 字节
    stack_depth: i32,
    /// 当前函数返回类型是否为浮点（决定返回值是否搬到 xmm0）
    current_ret_float: bool,
    /// 当前函数参数与局部变量静态类型
    local_and_param_types: HashMap<String, lir::Type>,
    /// 字段偏移 StructName::field -> 字节
    field_offsets: HashMap<String, usize>,

    /// 标签 -> .text 绝对偏移
    labels: HashMap<String, usize>,
    label_counter: usize,
    jump_fixups: Vec<JumpFixup>,
    call_fixups: Vec<CallFixup>,
    loop_labels: Vec<(String, String)>,

    /// 上一条赋值语句把某个整数栈槽局部的值留在了 rax：紧随语句的第一
    /// 次读取可直接复用，省去重复载入。仅在无标签定义/无中间发射时有效。
    rax_holds: Option<String>,
    /// 当前语句入口从 `rax_holds` 接过的候选；只有整条表达式恰好从该
    /// 变量开始求值时才消费。
    rax_pending: Option<String>,
    /// 当前正在生成的语句是整条赋值表达式（语句级），只有这种语句结束
    /// 后才允许把 rax 中的值记为 `rax_holds`。
    stmt_assign: bool,

    /// 本程序定义的函数名集合
    defined_functions: HashSet<String>,
    /// 正在生成/内联展开的函数名（禁止把函数内联进自身）
    current_function: String,
    /// 本程序函数体（纯表达式函数内联用）
    func_defs: HashMap<String, lir::Function>,
    /// 全程序只有一个直接调用点的用户函数。这种函数的函数体内联后只存在
    /// 一份拷贝（且仅限顶层函数体），不增加总代码量，因此可以突破小函数
    /// 内联的语句数上限，省去调用与序言/尾声的现场保存。
    single_call_fns: HashSet<String>,
    /// 经 SWAR popcount 惯用式识别的函数：调用点直接发射 POPCNT
    /// （函数体本身照常生成，供函数指针等间接调用使用）。
    popcount_fns: HashMap<String, PopcountKind>,
    /// 宿主机是否支持 POPCNT（不支持的机器上不做惯用式识别）。
    has_popcnt: bool,
    /// 正在内联展开的函数名（防止递归展开爆炸）
    active_inlines: Vec<String>,
    /// 内联展开中的 return 目标：(结束标签, 返回值槽)
    inline_returns: Vec<(String, i32)>,
    /// 内联实例计数器（生成唯一前缀）
    inline_seq: u64,
    func_offsets: HashMap<String, u64>,
    func_syms: Vec<FuncSym>,

    relocations: Vec<ObjReloc>,
    external_syms: Vec<String>,
}

impl MachineCodeGen {
    pub fn new(os: TargetOS) -> Self {
        // 本机代码后端只发射 x86_64，指针宽度恒为 64；OS 只影响 C ABI
        // 分类，不影响运行时布局。
        let runtime = x_abi::runtime_layout(&x_abi::TargetSpec {
            arch: x_abi::Arch::X86_64,
            os: match os {
                TargetOS::Linux => x_abi::Os::Linux,
                TargetOS::Windows => x_abi::Os::Windows,
                TargetOS::MacOS => x_abi::Os::Macos,
            },
            pointer_width: 64,
            endian: x_abi::Endian::Little,
        })
        .constants;
        Self {
            os,
            runtime,
            text: Vec::new(),
            rodata: Vec::new(),
            data: Vec::new(),
            bss_size: 0,
            string_offsets: HashMap::new(),
            f64_offsets: HashMap::new(),
            abs_mask_off: None,
            globals: HashMap::new(),
            extern_globals: HashSet::new(),
            stdio_globals: HashSet::new(),
            global_types: HashMap::new(),
            func_return_types: HashMap::new(),
            field_types: HashMap::new(),
            local_offsets: HashMap::new(),
            promoted: HashMap::new(),
            promoted_saves: Vec::new(),
            promoted_xmm: HashMap::new(),
            array_params: std::collections::HashSet::new(),
            array_ret_slot: None,
            current_fn_returns_array: false,
            array_ret_shape: None,
            hoist_field_aliases: std::collections::HashMap::new(),
            hoist_facts: None,
            hoisted: std::collections::HashMap::new(),
            inline_base_aliases: std::collections::HashMap::new(),
            inline_field_temps: std::collections::HashMap::new(),
            var_read_counts: std::collections::HashMap::new(),
            range_guarded: HashMap::new(),
            use_hoist_pool: false,
            hoist_regs_active: 0,
            hoist_spills: Vec::new(),
            hoist_pool_saves: Vec::new(),
            dead_array_init: None,
            literal_bindings: HashMap::new(),
            addr_taken_arrays: std::collections::HashSet::new(),
            address_taken_scalars: std::collections::HashSet::new(),
            defined_fn_names: std::collections::HashSet::new(),
            promoted_xmm_saves: Vec::new(),
            call_saved_xmm: Vec::new(),
            inline_reserve_gprs: Vec::new(),
            inline_reserve_xmm: Vec::new(),
            float_scratch_limit: 12,
            avx: Self::host_has_avx(),
            stack_size: 0,
            stack_depth: 0,
            current_ret_float: false,
            local_and_param_types: HashMap::new(),
            field_offsets: HashMap::new(),
            labels: HashMap::new(),
            label_counter: 0,
            jump_fixups: Vec::new(),
            call_fixups: Vec::new(),
            loop_labels: Vec::new(),
            rax_holds: None,
            rax_pending: None,
            stmt_assign: false,
            defined_functions: HashSet::new(),
            func_defs: HashMap::new(),
            single_call_fns: HashSet::new(),
            popcount_fns: HashMap::new(),
            has_popcnt: Self::host_has_popcnt(),
            current_function: String::new(),
            active_inlines: Vec::new(),
            inline_returns: Vec::new(),
            inline_seq: 0,
            func_offsets: HashMap::new(),
            func_syms: Vec::new(),
            relocations: Vec::new(),
            external_syms: Vec::new(),
        }
    }

    /// 目标是否使用 Microsoft x64 调用约定。
    fn is_windows(&self) -> bool {
        self.os == TargetOS::Windows
    }

    /// Windows CRT 把 stdin/stdout/stderr 定义为宏（`__acrt_iob_func`），
    /// 没有可链接的全局符号；运行时提供等价访问器。
    fn win64_stdio_accessor(name: &str) -> Option<&'static str> {
        match name {
            "stdin" => Some("xrt_stdin"),
            "stdout" => Some("xrt_stdout"),
            "stderr" => Some("xrt_stderr"),
            _ => None,
        }
    }

    /// 整型实参寄存器（按 ABI）。
    fn int_arg_regs(&self) -> &'static [X86Register] {
        if self.is_windows() {
            &ARG_REGS_WIN64
        } else {
            &ARG_REGS_SYSV
        }
    }

    /// 主入口：生成完整的机器码对象
    pub fn generate(&mut self, program: &lir::Program) -> NativeResult<MachineObject> {
        self.collect_layout(program);

        for decl in &program.declarations {
            if let lir::Declaration::Function(func) = decl {
                self.defined_functions.insert(func.name.clone());
                self.defined_fn_names.insert(func.name.clone());
                self.func_defs.insert(func.name.clone(), func.clone());
            }
        }
        self.compute_single_call_fns();
        self.classify_popcount_fns();

        for decl in &program.declarations {
            if let lir::Declaration::Function(func) = decl {
                self.gen_function(func)?;
            }
        }

        self.resolve_calls()?;

        if log::log_enabled!(log::Level::Debug) {
            let mut fs: Vec<_> = self
                .func_syms
                .iter()
                .map(|f| (f.offset, f.size, f.name.as_str()))
                .collect();
            fs.sort();
            for (off, size, name) in fs {
                log::debug!("native func {} off={:#x} size={:#x}", name, off, size);
            }
        }

        let mut symbols: Vec<ObjSymbol> = Vec::new();
        for f in &self.func_syms {
            symbols.push(ObjSymbol {
                name: f.name.clone(),
                section: Some(SecKind::Text),
                value: f.offset,
                size: f.size,
                is_func: true,
                is_global: true,
            });
        }
        for ext in &self.external_syms {
            symbols.push(ObjSymbol {
                name: ext.clone(),
                section: None,
                value: 0,
                size: 0,
                is_func: false,
                is_global: true,
            });
        }

        Ok(MachineObject {
            text: std::mem::take(&mut self.text),
            rodata: std::mem::take(&mut self.rodata),
            data: std::mem::take(&mut self.data),
            bss_size: self.bss_size,
            symbols,
            relocations: std::mem::take(&mut self.relocations),
        })
    }

    // ========================================================================
    // 布局收集：全局变量 (.bss)、结构体字段偏移
    // ========================================================================

    fn collect_layout(&mut self, program: &lir::Program) {
        for decl in &program.declarations {
            match decl {
                lir::Declaration::Global(global) => {
                    self.global_types
                        .insert(global.name.clone(), global.type_.clone());

                    // libc 等外部变量：只登记未定义符号，禁止本地 .bss 占位（否则 stdin 等为 NULL）
                    if global.extern_abi.is_some() && global.initializer.is_none() {
                        // Windows 的 stdin/stdout/stderr 是 CRT 宏（__acrt_iob_func），
                        // 没有可链接的全局符号；登记后由 gen_expr 改为运行时访问器。
                        if self.is_windows() && Self::win64_stdio_accessor(&global.name).is_some() {
                            self.stdio_globals.insert(global.name.clone());
                            continue;
                        }
                        self.extern_globals.insert(global.name.clone());
                        if !self.external_syms.iter().any(|s| s == &global.name) {
                            self.external_syms.push(global.name.clone());
                        }
                        continue;
                    }

                    let size = self.type_size(&global.type_).max(8);
                    let slot = round_up(size, 8) as u64;

                    // 常量初始化器 → .data；否则 → .bss（零初始化）
                    let init_bytes = global
                        .initializer
                        .as_ref()
                        .and_then(|e| self.const_init_bytes(&global.type_, e));

                    if let Some(mut bytes) = init_bytes {
                        let offset = round_up(self.data.len(), 8) as u64;
                        while (self.data.len() as u64) < offset {
                            self.data.push(0);
                        }
                        bytes.resize(slot as usize, 0);
                        self.data.extend_from_slice(&bytes);
                        self.globals.insert(
                            global.name.clone(),
                            GlobalSlot {
                                offset,
                                section: SecKind::Data,
                            },
                        );
                    } else {
                        let offset = round_up(self.bss_size as usize, 8) as u64;
                        self.globals.insert(
                            global.name.clone(),
                            GlobalSlot {
                                offset,
                                section: SecKind::Bss,
                            },
                        );
                        self.bss_size = offset + slot;
                    }
                }
                lir::Declaration::Struct(strct) => {
                    self.collect_fields(&strct.name, &strct.fields);
                }
                lir::Declaration::Class(cls) => {
                    self.collect_fields(&cls.name, &cls.fields);
                }
                lir::Declaration::Function(f) => {
                    self.func_return_types
                        .insert(f.name.clone(), f.return_type.clone());
                }
                lir::Declaration::ExternFunction(f) => {
                    self.func_return_types
                        .insert(f.name.clone(), f.return_type.clone());
                }
                _ => {}
            }
        }
    }

    fn collect_fields(&mut self, name: &str, fields: &[lir::Field]) {
        let mut current_offset = 0usize;
        for field in fields {
            let align = self.type_align(&field.type_);
            if !current_offset.is_multiple_of(align) {
                current_offset += align - (current_offset % align);
            }
            let size = self.type_size(&field.type_);
            self.field_offsets
                .insert(format!("{}::{}", name, field.name), current_offset);
            self.field_types
                .insert(format!("{}::{}", name, field.name), field.type_.clone());
            current_offset += size;
        }
    }

    // ========================================================================
    // 字符串与数据
    // ========================================================================

    fn intern_string(&mut self, s: &str) -> u64 {
        if let Some(&off) = self.string_offsets.get(s) {
            return off;
        }
        let off = self.rodata.len() as u64;
        self.rodata.extend_from_slice(s.as_bytes());
        self.rodata.push(0);
        self.string_offsets.insert(s.to_string(), off);
        off
    }

    /// 把 f64 位模式放进 .rodata 常量池（按 8 字节对齐并去重），返回段内
    /// 偏移。浮点字面量因此只需一条 `movsd xmm,[rip+off]`，不再
    /// `movabs`+`movq` 两条指令和 10 字节立即数。
    fn intern_f64(&mut self, bits: u64) -> u64 {
        if let Some(&off) = self.f64_offsets.get(&bits) {
            return off;
        }
        while !self.rodata.len().is_multiple_of(8) {
            self.rodata.push(0);
        }
        let off = self.rodata.len() as u64;
        self.rodata.extend_from_slice(&bits.to_le_bytes());
        self.f64_offsets.insert(bits, off);
        off
    }

    /// 发射 `movsd xmm,[rip+常量池槽]`，登记指向 .rodata 的 PC32 重定位。
    fn emit_movsd_const(&mut self, xmm: u8, bits: u64) {
        let off = self.intern_f64(bits);
        emit!(self, movsd_xmm_rip(xmm, 0));
        let field = self.text.len() - 4;
        self.relocations.push(ObjReloc {
            offset: field as u64,
            target: RelTarget::Section(SecKind::Rodata),
            kind: RelKind::Pc32,
            addend: off as i64 - 4,
        });
    }

    /// `dest = |dest|`：VANDPD 与 16 字节符号位掩码常量（两个 lane 均为
    /// 0x7fff…）。VEX 内存操作数不要求对齐，掩码按 8 字节对齐即可。
    fn emit_float_abs(&mut self, dest: u8) {
        let off = match self.abs_mask_off {
            Some(off) => off,
            None => {
                let off = self.rodata.len() as u64;
                self.rodata
                    .extend_from_slice(&0x7fff_ffff_ffff_ffffu64.to_le_bytes());
                self.rodata
                    .extend_from_slice(&0x7fff_ffff_ffff_ffffu64.to_le_bytes());
                self.abs_mask_off = Some(off);
                off
            }
        };
        emit!(self, vandpd_xmm_rip(dest, dest, 0));
        let field = self.text.len() - 4;
        self.relocations.push(ObjReloc {
            offset: field as u64,
            target: RelTarget::Section(SecKind::Rodata),
            kind: RelKind::Pc32,
            addend: off as i64 - 4,
        });
    }

    // ========================================================================
    // 标签 / fixup / 重定位
    // ========================================================================

    /// 把代码对齐到 `align` 字节边界（Intel 推荐的多字节 NOP 填充）。
    ///
    /// 热循环吞吐对循环头落在取指/解码窗口中的位置很敏感：循环之前的
    /// 无关代码增删几个字节，就会让整个循环相对窗口平移，实测同一函数
    /// 可波动 8%。函数入口已按 64 字节对齐，这里把循环头也对齐，使
    /// 循环体布局与前置代码的微小变化解耦。顺序落入时 NOP 只执行一次，
    /// 回边跳转直接落在对齐后的标签上。
    fn align_text(&mut self, align: usize) {
        let pad = (align - self.text.len() % align) % align;
        let mut left = pad;
        while left > 0 {
            let n = left.min(9);
            self.text.extend_from_slice(Self::MULTI_NOPS[n]);
            left -= n;
        }
    }

    /// Intel SDM 推荐的多字节 NOP（长度 1..9）。
    const MULTI_NOPS: [&'static [u8]; 10] = [
        &[],
        &[0x90],
        &[0x66, 0x90],
        &[0x0F, 0x1F, 0x00],
        &[0x0F, 0x1F, 0x40, 0x00],
        &[0x0F, 0x1F, 0x44, 0x00, 0x00],
        &[0x66, 0x0F, 0x1F, 0x44, 0x00, 0x00],
        &[0x0F, 0x1F, 0x80, 0x00, 0x00, 0x00, 0x00],
        &[0x0F, 0x1F, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00],
        &[0x66, 0x0F, 0x1F, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00],
    ];

    /// 在 .text 的 `at` 偏移处插入 `n` 字节 NOP，并同步平移其后所有
    /// 标签、跳转修补与重定位位置。用于循环头相位填充：填充放在循环头
    /// 标签之前，顺序进入时只执行一次，回边直接跳到填充之后的标签，不进入
    /// 每次迭代的指令流。
    fn insert_text_pad(&mut self, at: usize, n: usize) {
        if n == 0 {
            return;
        }
        let mut bytes = Vec::with_capacity(n);
        let mut left = n;
        while left > 0 {
            let k = left.min(9);
            bytes.extend_from_slice(Self::MULTI_NOPS[k]);
            left -= k;
        }
        self.text.splice(at..at, bytes);
        for v in self.labels.values_mut() {
            if *v >= at {
                *v += n;
            }
        }
        for f in &mut self.jump_fixups {
            if f.field >= at {
                f.field += n;
            }
        }
        for f in &mut self.call_fixups {
            if f.field >= at {
                f.field += n;
            }
        }
        // 旋转循环的入口测试在插入填充之前发射：其中的全局/字符串/常量池
        // 引用已登记重定位，填充后其目标字段随 text 一起后移。漏掉这一步
        // 会让链接器修补到别的指令（入口测试的全局读取退化为当前 RIP，
        // 循环被整段跳过；其它形态则可能改写调用位移直接崩溃）。
        for r in &mut self.relocations {
            if r.offset >= at as u64 {
                r.offset += n as u64;
            }
        }
    }

    /// 循环头对齐：`align_text(32)`。
    ///
    /// 循环头在 64 字节取指/分支预测窗口中的相位会显著影响热循环吞吐：
    /// 对齐到 16 时同一循环可因前置代码增删几字节落入相位 0x10 而慢 20%
    /// （anim 实测 20.1ms vs 16.1ms）。对齐到 32 后循环头只可能落在
    /// 0x00/0x20 两个相位（实测都快），全量基准几何平均还略优于 16。
    fn loop_head_align(&mut self) {
        self.align_text(32);
    }

    fn new_label(&mut self, prefix: &str) -> String {
        let label = format!("L_{}_{}", prefix, self.label_counter);
        self.label_counter += 1;
        label
    }

    fn define_label(&mut self, label: &str) {
        // 标签处的 rax 可能来自不同路径，不能假定仍持有某个局部量的值。
        self.rax_holds = None;
        self.rax_pending = None;
        self.labels.insert(label.to_string(), self.text.len());
    }

    fn emit_jmp(&mut self, label: &str) {
        emit!(self, jmp_rel32(0));
        let field = self.text.len() - 4;
        self.jump_fixups.push(JumpFixup {
            field,
            label: label.to_string(),
        });
    }

    fn emit_jcc(&mut self, cond: Condition, label: &str) {
        emit!(self, jcc(cond, 0));
        let field = self.text.len() - 4;
        self.jump_fixups.push(JumpFixup {
            field,
            label: label.to_string(),
        });
    }

    /// 发射 call rel32（占位），交由 finalize 决定内部回填还是外部重定位。
    /// 调用会破坏易失 XMM 提升家，因此先存后取（见 call_saved_xmm）。
    fn emit_call_named(&mut self, callee: &str) {
        let saved = self.call_saved_xmm.clone();
        for &(home, off) in &saved {
            emit!(self, movsd_mem_xmm(X86Register::Rbp, -off, home));
        }
        emit!(self, call_rel32(0));
        let field = self.text.len() - 4;
        self.call_fixups.push(CallFixup {
            field,
            callee: callee.to_string(),
        });
        for &(home, off) in &saved {
            emit!(self, movsd_xmm_mem(home, X86Register::Rbp, -off));
        }
    }

    /// lea reg, [rip + str]，登记指向 .rodata 的 PC32 重定位
    fn emit_lea_string(&mut self, dest: X86Register, s: &str) {
        let off = self.intern_string(s);
        emit!(self, lea_reg_rip(dest, 0));
        let field = self.text.len() - 4;
        self.relocations.push(ObjReloc {
            offset: field as u64,
            target: RelTarget::Section(SecKind::Rodata),
            kind: RelKind::Pc32,
            addend: off as i64 - 4,
        });
    }

    /// lea reg, [rip + global]，登记指向 .data/.bss 或外部符号的 PC32 重定位
    fn emit_lea_global(&mut self, dest: X86Register, name: &str) -> NativeResult<()> {
        if self.extern_globals.contains(name) {
            emit!(self, lea_reg_rip(dest, 0));
            let field = self.text.len() - 4;
            self.relocations.push(ObjReloc {
                offset: field as u64,
                target: RelTarget::Symbol(name.to_string()),
                kind: RelKind::Pc32,
                addend: -4,
            });
            return Ok(());
        }
        let (off, section) = self
            .globals
            .get(name)
            .map(|g| (g.offset, g.section))
            .ok_or_else(|| NativeError::CodegenError(format!("未知全局变量: {}", name)))?;
        emit!(self, lea_reg_rip(dest, 0));
        let field = self.text.len() - 4;
        self.relocations.push(ObjReloc {
            offset: field as u64,
            target: RelTarget::Section(section),
            kind: RelKind::Pc32,
            addend: off as i64 - 4,
        });
        Ok(())
    }

    /// lea reg, [rip + 函数符号]，登记符号重定位（函数作为值使用）。
    fn emit_lea_func(&mut self, dest: X86Register, name: &str) {
        let defined = self.defined_functions.contains(name);
        if !defined && !self.external_syms.iter().any(|s| s == name) {
            self.external_syms.push(name.to_string());
        }
        emit!(self, lea_reg_rip(dest, 0));
        let field = self.text.len() - 4;
        self.relocations.push(ObjReloc {
            offset: field as u64,
            target: RelTarget::Symbol(name.to_string()),
            kind: if defined {
                RelKind::Pc32
            } else {
                RelKind::Plt32
            },
            addend: -4,
        });
    }

    fn is_global_var(&self, name: &str) -> bool {
        self.globals.contains_key(name) || self.extern_globals.contains(name)
    }

    /// 尝试把全局变量的常量初始化器编码为字节（小端）。仅支持标量字面量。
    fn const_init_bytes(&self, ty: &lir::Type, e: &lir::Expression) -> Option<Vec<u8>> {
        use lir::{Expression, Literal};
        let e = match e {
            Expression::Parenthesized(i) => i.as_ref(),
            Expression::Cast(_, i) => i.as_ref(),
            other => other,
        };
        let lit = match e {
            Expression::Literal(l) => l,
            _ => return None,
        };
        let size = self.type_size(ty).max(1);
        let int_bytes = |v: i64, n: usize| -> Vec<u8> {
            let le = v.to_le_bytes();
            le[..n.min(8)].to_vec()
        };
        let bytes = match lit {
            Literal::Integer(v) | Literal::Long(v) | Literal::LongLong(v) => int_bytes(*v, size),
            Literal::UnsignedInteger(v)
            | Literal::UnsignedLong(v)
            | Literal::UnsignedLongLong(v) => int_bytes(*v as i64, size),
            Literal::Bool(b) => vec![*b as u8],
            Literal::Char(c) => int_bytes(*c as i64, size),
            // 原生后端统一以 8 字节 f64 存储浮点
            Literal::Float(f) => {
                let _ = ty;
                (*f as f64).to_le_bytes().to_vec()
            }
            Literal::Double(f) => f.to_le_bytes().to_vec(),
            Literal::NullPointer => int_bytes(0, size),
            Literal::String(_) => return None,
        };
        Some(bytes)
    }

    fn write_i32(&mut self, at: usize, val: i32) {
        self.text[at..at + 4].copy_from_slice(&val.to_le_bytes());
    }

    /// 在函数布局完成后回填函数内跳转（标签为函数局部，避免跨函数串名）
    fn resolve_jumps(&mut self) -> NativeResult<()> {
        let jumps = std::mem::take(&mut self.jump_fixups);
        for jf in jumps {
            let target = *self
                .labels
                .get(&jf.label)
                .ok_or_else(|| NativeError::CodegenError(format!("未定义标签: {}", jf.label)))?;
            let rel = target as i64 - (jf.field as i64 + 4);
            self.write_i32(jf.field, rel as i32);
        }
        Ok(())
    }

    fn resolve_calls(&mut self) -> NativeResult<()> {
        let calls = std::mem::take(&mut self.call_fixups);
        for cf in calls {
            if let Some(&off) = self.func_offsets.get(&cf.callee) {
                let rel = off as i64 - (cf.field as i64 + 4);
                self.write_i32(cf.field, rel as i32);
            } else {
                if !self.external_syms.iter().any(|s| s == &cf.callee) {
                    self.external_syms.push(cf.callee.clone());
                }
                self.relocations.push(ObjReloc {
                    offset: cf.field as u64,
                    target: RelTarget::Symbol(cf.callee.clone()),
                    kind: RelKind::Plt32,
                    addend: -4,
                });
            }
        }
        Ok(())
    }

    // ========================================================================
    // 栈帧辅助
    // ========================================================================

    /// 若 `arr` 是定长数组局部，把它的基址（栈地址）放入 rax 并返回 true。
    /// 定长数组在栈上是内联值存储，不能像标量那样“加载值”。
    fn gen_fixed_array_base(&mut self, arr: &lir::Expression) -> NativeResult<bool> {
        if let lir::Expression::Variable(name) = arr {
            if let Some(lir::Type::Array(_, Some(_))) = self.local_and_param_types.get(name) {
                if let Some(&offset) = self.local_offsets.get(name) {
                    if self.array_params.contains(name) {
                        // 形参槽存放指向元素的指针（调用方数组或其副本）。
                        self.load_local(X86Register::Rax, offset);
                    } else {
                        emit!(
                            self,
                            lea_reg_mem(X86Register::Rax, X86Register::Rbp, -offset)
                        );
                    }
                    return Ok(true);
                }
            }
        }
        Ok(false)
    }

    /// 表达式是否包含函数调用（调用会破坏调用者保存寄存器，索引重排需回避）。
    fn expr_has_call(e: &lir::Expression) -> bool {
        use lir::Expression;
        match e {
            Expression::Call(..) => true,
            Expression::Binary(_, a, b) => Self::expr_has_call(a) || Self::expr_has_call(b),
            Expression::Unary(_, a) | Expression::Cast(_, a) | Expression::Parenthesized(a) => {
                Self::expr_has_call(a)
            }
            Expression::Index(a, i) => Self::expr_has_call(a) || Self::expr_has_call(i),
            Expression::Ternary(c, a, b) => {
                Self::expr_has_call(c) || Self::expr_has_call(a) || Self::expr_has_call(b)
            }
            Expression::Assign(a, b) | Expression::AssignOp(_, a, b) => {
                Self::expr_has_call(a) || Self::expr_has_call(b)
            }
            Expression::Member(o, _) | Expression::PointerMember(o, _) => Self::expr_has_call(o),
            Expression::Dereference(p) => Self::expr_has_call(p),
            Expression::AddressOf(p) => Self::expr_has_call(p),
            Expression::Comma(items) => items.iter().any(Self::expr_has_call),
            _ => false,
        }
    }

    /// 右侧表达式是否只含纯读调用（运行时类型化列表读取原语）：这些
    /// helper 只读内存、无副作用，可以与其左侧的纯叶子交换求值顺序，
    /// 从而省去一次 push/pop（`1 - x_list_get_int(...)` 这类热形态）。
    fn expr_reorder_safe(&self, e: &lir::Expression) -> bool {
        use lir::Expression;
        match e {
            Expression::Call(callee, args) => {
                let Expression::Variable(name) = Self::strip_parens(callee) else {
                    return false;
                };
                if self.local_offsets.contains_key(name)
                    || self.promoted.contains_key(name)
                    || self.promoted_xmm.contains_key(name)
                    || self.is_global_var(name)
                {
                    return false;
                }
                matches!(
                    name.as_str(),
                    "x_list_get_int"
                        | "x_list_get_int_unchecked"
                        | "x_list_get_double"
                        | "x_list_get_double_unchecked"
                        | "x_list_get_ptr"
                        | "x_list_get_str"
                ) && args.iter().all(|a| self.expr_reorder_safe(a))
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
                self.expr_reorder_safe(a) && self.expr_reorder_safe(b)
            }
            Expression::Unary(op, a) => {
                use lir::UnaryOp;
                !matches!(
                    op,
                    UnaryOp::PreIncrement
                        | UnaryOp::PreDecrement
                        | UnaryOp::PostIncrement
                        | UnaryOp::PostDecrement
                ) && self.expr_reorder_safe(a)
            }
            Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::Dereference(a)
            | Expression::AddressOf(a)
            | Expression::SizeOfExpr(a) => self.expr_reorder_safe(a),
            Expression::Ternary(c, a, b) => {
                self.expr_reorder_safe(c) && self.expr_reorder_safe(a) && self.expr_reorder_safe(b)
            }
            Expression::Member(a, _) | Expression::PointerMember(a, _) => self.expr_reorder_safe(a),
            Expression::Assign(..)
            | Expression::AssignOp(..)
            | Expression::Comma(_)
            | Expression::InitializerList(_)
            | Expression::CompoundLiteral(..) => false,
            _ => true,
        }
    }

    /// 定长数组索引的高效地址计算：先算下标（无调用时），再取基址，
    /// 省去一次 push/pop。返回 true 表示地址已在 rax。
    fn gen_fixed_array_index_addr(
        &mut self,
        arr: &lir::Expression,
        idx: &lir::Expression,
        elem_size: usize,
    ) -> NativeResult<bool> {
        let lir::Expression::Variable(name) = arr else {
            return Ok(false);
        };
        if !matches!(
            self.local_and_param_types.get(name),
            Some(lir::Type::Array(_, Some(_)))
        ) || Self::expr_has_call(idx)
        {
            return Ok(false);
        }
        self.gen_expr(idx)?;
        emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
        self.scale_reg(X86Register::Rcx, elem_size);
        if !self.gen_fixed_array_base(arr)? {
            return Ok(false);
        }
        emit!(self, add_reg_reg(X86Register::Rax, X86Register::Rcx));
        Ok(true)
    }

    /// 定长数组元素读取直接进入 XMM：`xmm = arr[idx]`（元素 8 字节）。
    ///
    /// 只接受不会中途放弃的形态：下标是编译期常量或提升整数寄存器
    /// （`rr`、`4 + col` 等）。成功返回 true，未发射任何指令时返回 false。
    fn gen_fixed_array_index_to_xmm(
        &mut self,
        arr: &lir::Expression,
        idx: &lir::Expression,
        dest: u8,
    ) -> NativeResult<bool> {
        let lir::Expression::Variable(name) = arr else {
            return Ok(false);
        };
        if !matches!(
            self.local_and_param_types.get(name),
            Some(lir::Type::Array(_, Some(_)))
        ) {
            return Ok(false);
        }
        let Some(&off) = self.local_offsets.get(name) else {
            return Ok(false);
        };
        let elem_size = self
            .index_elem_type(arr)
            .map(|t| self.type_size(&t))
            .unwrap_or(8);
        if elem_size != 8 {
            return Ok(false);
        }
        enum Form {
            Const(i32),
            Indexed(X86Register, i32),
            Scaled(X86Register, i64, i32),
        }
        let form = if let Some(k) = Self::int_literal_value(idx) {
            match k.checked_mul(8).and_then(|v| i32::try_from(v).ok()) {
                Some(d) => Form::Const(d),
                None => return Ok(false),
            }
        } else if let Some((reg, disp)) = self.promoted_index_reg(idx) {
            Form::Indexed(reg, disp)
        } else if let Some((reg, k, d)) = self.promoted_scaled_index(idx) {
            if k <= 1 {
                return Ok(false);
            }
            let d = match i32::try_from(d).ok().and_then(|d| d.checked_mul(8)) {
                Some(d) => d,
                None => return Ok(false),
            };
            Form::Scaled(reg, k, d)
        } else {
            return Ok(false);
        };
        let is_param = self.array_params.contains(name);
        let base = if is_param {
            // 数组形参槽存放元素指针。
            self.load_local(X86Register::R10, off);
            X86Register::R10
        } else {
            X86Register::Rbp
        };
        let base_disp = if is_param { 0 } else { -off };
        match form {
            Form::Const(d) => emit!(self, movsd_xmm_mem(dest, base, base_disp.wrapping_add(d))),
            Form::Indexed(reg, d) => emit!(
                self,
                movsd_xmm_mem_idx8_disp(dest, base, reg, base_disp.wrapping_add(d))
            ),
            Form::Scaled(reg, k, d) => {
                emit!(self, imul_reg_imm32(X86Register::Rcx, reg, k as i32));
                emit!(
                    self,
                    movsd_xmm_mem_idx8_disp(
                        dest,
                        base,
                        X86Register::Rcx,
                        base_disp.wrapping_add(d)
                    )
                );
            }
        }
        Ok(true)
    }

    /// 定长栈数组常量下标元素的直接帧槽位移（`[rbp + disp]`，8 字节元素）。
    /// 数组形参（槽里是元素指针）返回 None。
    fn fixed_array_const_disp(
        &self,
        arr: &lir::Expression,
        idx: &lir::Expression,
        elem_size: usize,
    ) -> Option<i32> {
        if elem_size != 8 {
            return None;
        }
        let lir::Expression::Variable(name) = arr else {
            return None;
        };
        if !matches!(
            self.local_and_param_types.get(name),
            Some(lir::Type::Array(_, Some(_)))
        ) || self.array_params.contains(name)
        {
            return None;
        }
        let &off = self.local_offsets.get(name)?;
        let k = Self::int_literal_value(idx)?;
        let d = k.checked_mul(8).and_then(|v| i32::try_from(v).ok())?;
        Some(-off + d)
    }

    /// 两个提升整数寄存器相加的下标：`a + b`（两侧均为提升局部量）。
    fn promoted_sum_regs(&self, e: &lir::Expression) -> Option<(X86Register, X86Register)> {
        use lir::{BinaryOp, Expression};
        if let Expression::Parenthesized(inner) = e {
            return self.promoted_sum_regs(inner);
        }
        let Expression::Binary(BinaryOp::Add, left, right) = e else {
            return None;
        };
        let a = match left.as_ref() {
            Expression::Variable(n) => self.promoted.get(n).copied()?,
            _ => return None,
        };
        let b = match right.as_ref() {
            Expression::Variable(n) => self.promoted.get(n).copied()?,
            _ => return None,
        };
        Some((a, b))
    }

    /// 提升寄存器乘小常量再加常量的下标：`reg*k + d`（元素单位，k ≥ 2）。
    /// 形如 `i*3`、`i*3 + 1`、`9 + j*3` 的下标由调用方乘出字节偏移
    /// 后直接用 SIB 索引，避免通用表达式路径的 push/pop 与反复寻址。
    fn promoted_scaled_index(&self, e: &lir::Expression) -> Option<(X86Register, i64, i64)> {
        use lir::{BinaryOp, Expression};
        match e {
            Expression::Parenthesized(inner) => self.promoted_scaled_index(inner),
            Expression::Variable(name) => self
                .promoted
                .get(name)
                .copied()
                .filter(|r| !matches!(r, X86Register::Rsp | X86Register::Rbp))
                .map(|r| (r, 1, 0)),
            Expression::Binary(BinaryOp::Multiply, a, b) => {
                let (k, inner) = if let Some(k) = Self::int_literal_value(a) {
                    (k, b.as_ref())
                } else {
                    (Self::int_literal_value(b)?, a.as_ref())
                };
                if !(2..=64).contains(&k) {
                    return None;
                }
                let (reg, k0, d) = self.promoted_scaled_index(inner)?;
                if k0 != 1 || d != 0 {
                    return None;
                }
                Some((reg, k, 0))
            }
            Expression::Binary(BinaryOp::Add, a, b) => {
                let (lit, inner) = if let Some(l) = Self::int_literal_value(b) {
                    (l, a.as_ref())
                } else {
                    (Self::int_literal_value(a)?, b.as_ref())
                };
                let (reg, k, d) = self.promoted_scaled_index(inner)?;
                Some((reg, k, d.checked_add(lit)?))
            }
            _ => None,
        }
    }

    /// 定长栈数组元素存储形态：返回 (是否数组形参, 槽偏移, 下标形态)。
    /// 只接受能一次性发射存储的形态（元素 8 字节）。
    fn fixed_array_store_form(
        &self,
        arr: &lir::Expression,
        idx: &lir::Expression,
        elem_size: usize,
    ) -> Option<(bool, i32, FixedStoreIdx)> {
        if elem_size != 8 {
            return None;
        }
        let lir::Expression::Variable(name) = arr else {
            return None;
        };
        if !matches!(
            self.local_and_param_types.get(name),
            Some(lir::Type::Array(_, Some(_)))
        ) {
            return None;
        }
        let &off = self.local_offsets.get(name)?;
        let is_param = self.array_params.contains(name);
        let form = if let Some(k) = Self::int_literal_value(idx) {
            FixedStoreIdx::Const(k.checked_mul(8).and_then(|v| i32::try_from(v).ok())?)
        } else if let Some((reg, disp)) = self.promoted_index_reg(idx) {
            FixedStoreIdx::Reg(reg, disp)
        } else if let Some((a, b)) = self.promoted_sum_regs(idx) {
            FixedStoreIdx::Sum(a, b)
        } else if let Some((reg, k, d)) = self.promoted_scaled_index(idx) {
            if k <= 1 {
                return None;
            }
            let d = i32::try_from(d).ok()?.checked_mul(8)?;
            FixedStoreIdx::Scaled(reg, k, d)
        } else {
            return None;
        };
        Some((is_param, off, form))
    }

    /// 把 XMM 中的值直接存入定长栈数组元素（SIB 寻址，不经过 rax/push）。
    fn emit_fixed_array_store_xmm(&mut self, form: (bool, i32, FixedStoreIdx), src: u8) {
        let (is_param, off, idx) = form;
        let (base, base_disp) = if is_param {
            self.load_local(X86Register::R10, off);
            (X86Register::R10, 0)
        } else {
            (X86Register::Rbp, -off)
        };
        match idx {
            FixedStoreIdx::Const(d) => {
                emit!(self, movsd_mem_xmm(base, base_disp.wrapping_add(d), src))
            }
            FixedStoreIdx::Reg(reg, d) => emit!(
                self,
                movsd_mem_idx8_disp_xmm(base, reg, base_disp.wrapping_add(d), src)
            ),
            FixedStoreIdx::Sum(a, b) => {
                emit!(self, lea_reg_base_idx(X86Register::Rcx, a, b));
                emit!(
                    self,
                    movsd_mem_idx8_disp_xmm(base, X86Register::Rcx, base_disp, src)
                );
            }
            FixedStoreIdx::Scaled(reg, k, d) => {
                emit!(self, imul_reg_imm32(X86Register::Rcx, reg, k as i32));
                emit!(
                    self,
                    movsd_mem_idx8_disp_xmm(base, X86Register::Rcx, base_disp.wrapping_add(d), src)
                );
            }
        }
    }

    /// 把定长数组实参的地址放入 rax（调用方按地址传参，被调方按需复制）。
    fn gen_array_arg_address(&mut self, e: &lir::Expression) -> NativeResult<()> {
        if let lir::Expression::Variable(name) = e {
            if let Some(lir::Type::Array(_, Some(_))) = self.local_and_param_types.get(name) {
                if let Some(&offset) = self.local_offsets.get(name) {
                    if self.array_params.contains(name) {
                        self.load_local(X86Register::Rax, offset);
                    } else {
                        emit!(
                            self,
                            lea_reg_mem(X86Register::Rax, X86Register::Rbp, -offset)
                        );
                    }
                    return Ok(());
                }
            }
        }
        Err(NativeError::Unimplemented(
            "定长数组实参目前只支持局部变量".to_string(),
        ))
    }

    /// 块拷贝循环的元素类别（两侧必须一致才能按 8 字节原样搬运）。
    fn copy_fixed_region(&self, name: &str) -> Option<CopyRegion> {
        let lir::Type::Array(elem, Some(n)) = self.local_and_param_types.get(name)? else {
            return None;
        };
        if self.type_size(elem) != 8 {
            return None;
        }
        let kind = match Self::strip_parens_type(elem) {
            lir::Type::Float | lir::Type::Double | lir::Type::LongDouble => CopyElemKind::Float,
            _ => CopyElemKind::Int,
        };
        let &off = self.local_offsets.get(name)?;
        Some(CopyRegion::Fixed {
            name: name.to_string(),
            off,
            is_param: self.array_params.contains(name),
            len: i64::try_from(*n).ok()?,
            kind,
        })
    }

    fn strip_parens_type(ty: &lir::Type) -> &lir::Type {
        match ty {
            lir::Type::Qualified(_, inner) => Self::strip_parens_type(inner),
            t => t,
        }
    }

    /// 列表句柄能否在不调用的情况下物化到寄存器（块拷贝需要）。
    fn copy_list_handle_ok(&self, name: &str) -> bool {
        self.promoted.contains_key(name)
            || self.local_offsets.contains_key(name)
            || self.is_global_var(name)
    }

    /// 识别“按计数逐元素复制”的循环：
    /// `while iv < N { dst[b2+iv] = src[b1+iv]; iv += 1 }`（元素 8 字节，
    /// 源/目标至少一侧是定长栈数组，保证两块内存不重叠）。命中后整段发
    /// 一次 16 字节块拷贝，返回 true。
    fn try_emit_copy_loop(&mut self, w: &lir::WhileStatement) -> NativeResult<bool> {
        let Some(plan) = self.match_copy_loop(w) else {
            return Ok(false);
        };
        self.emit_copy_loop(&plan)?;
        Ok(true)
    }

    fn match_copy_loop(&self, w: &lir::WhileStatement) -> Option<CopyLoopPlan> {
        use lir::{BinaryOp, Expression, Literal, Statement, UnaryOp};

        if !matches!(&w.condition, Expression::Literal(Literal::Bool(true))) {
            return None;
        }
        let Statement::Compound(body) = w.body.as_ref() else {
            return None;
        };
        let mut stmts: Vec<&Statement> = body.statements.iter().collect();
        if matches!(stmts.last(), Some(Statement::Continue)) {
            stmts.pop();
        }
        if stmts.len() < 2 {
            return None;
        }
        let Statement::If(head) = stmts.remove(0) else {
            return None;
        };
        if head.else_branch.is_some() || !matches!(head.then_branch.as_ref(), Statement::Break) {
            return None;
        }
        let cond = match Self::strip_parens(&head.condition) {
            Expression::Unary(UnaryOp::Not, inner) => Self::strip_parens(inner),
            _ => return None,
        };
        let (iv, count) = match cond {
            Expression::Binary(BinaryOp::LessThan, l, r) => {
                let Expression::Variable(v) = Self::strip_parens(l) else {
                    return None;
                };
                (v.clone(), Self::int_literal_value(r)?)
            }
            Expression::Binary(BinaryOp::GreaterThan, l, r) => {
                let Expression::Variable(v) = Self::strip_parens(r) else {
                    return None;
                };
                (v.clone(), Self::int_literal_value(l)?)
            }
            _ => return None,
        };
        if !(1..=1 << 24).contains(&count) {
            return None;
        }
        if !self.promoted.contains_key(&iv) && !self.local_offsets.contains_key(&iv) {
            return None;
        }
        // 末尾必须是 `iv = iv + 1`。
        let (inc, rest) = stmts.split_last()?;
        let Statement::Expression(Expression::Assign(target, value)) = inc else {
            return None;
        };
        if !matches!(target.as_ref(), Expression::Variable(v) if *v == iv) {
            return None;
        }
        let Expression::Binary(BinaryOp::Add, a, b) = Self::strip_parens(value) else {
            return None;
        };
        let one = Expression::Literal(Literal::Integer(1));
        let inc_ok = (matches!(Self::strip_parens(a), Expression::Variable(v) if *v == iv)
            && Self::strip_parens(b) == &one)
            || (matches!(Self::strip_parens(b), Expression::Variable(v) if *v == iv)
                && Self::strip_parens(a) == &one);
        if !inc_ok {
            return None;
        }
        // `{ tmp = src; dst = tmp }` 或 `{ dst = src }`。
        let (tmp, src_override, set_stmt) = match rest {
            [first, set_stmt] => match first {
                Statement::Variable(var) => {
                    (Some(var.name.as_str()), var.initializer.as_ref(), set_stmt)
                }
                Statement::Expression(Expression::Assign(target, src)) => {
                    let Expression::Variable(v) = target.as_ref() else {
                        return None;
                    };
                    (Some(v.as_str()), Some(src.as_ref()), set_stmt)
                }
                _ => return None,
            },
            [set_stmt] => (None, None, set_stmt),
            _ => return None,
        };
        let Statement::Expression(set_expr) = set_stmt else {
            return None;
        };
        let (dst, dst_idx, value): (CopyRegion, &Expression, &Expression) = match set_expr {
            Expression::Call(callee, args) => {
                let Expression::Variable(name) = callee.as_ref() else {
                    return None;
                };
                let kind = match name.as_str() {
                    "x_list_set_double_unchecked" => CopyElemKind::Float,
                    "x_list_set_int_unchecked" => CopyElemKind::Int,
                    _ => return None,
                };
                if args.len() != 3 || self.defined_functions.contains(name) {
                    return None;
                }
                let Expression::Variable(recv) = &args[0] else {
                    return None;
                };
                if !self.copy_list_handle_ok(recv) {
                    return None;
                }
                (
                    CopyRegion::List {
                        name: recv.clone(),
                        kind,
                    },
                    &args[1],
                    &args[2],
                )
            }
            Expression::Assign(target, value) => {
                let Expression::Index(arr, idx) = target.as_ref() else {
                    return None;
                };
                let Expression::Variable(name) = arr.as_ref() else {
                    return None;
                };
                (self.copy_fixed_region(name)?, idx.as_ref(), value.as_ref())
            }
            _ => return None,
        };
        // 源：临时变量赋值的右值，或语句值本身。
        let (src_expr, tmp) = match tmp {
            Some(tmp) => {
                if !matches!(value, Expression::Variable(v) if v == tmp) {
                    return None;
                }
                (src_override?, Some(tmp.to_string()))
            }
            None => (value, None),
        };
        let (src, src_idx): (CopyRegion, &Expression) = match src_expr {
            Expression::Call(callee, args) => {
                let Expression::Variable(name) = callee.as_ref() else {
                    return None;
                };
                let kind = match name.as_str() {
                    "x_list_get_double_unchecked" => CopyElemKind::Float,
                    "x_list_get_int_unchecked" => CopyElemKind::Int,
                    _ => return None,
                };
                if args.len() != 2 || self.defined_functions.contains(name) {
                    return None;
                }
                let Expression::Variable(recv) = &args[0] else {
                    return None;
                };
                if !self.copy_list_handle_ok(recv) {
                    return None;
                }
                (
                    CopyRegion::List {
                        name: recv.clone(),
                        kind,
                    },
                    &args[1],
                )
            }
            Expression::Index(arr, idx) => {
                let Expression::Variable(name) = arr.as_ref() else {
                    return None;
                };
                (self.copy_fixed_region(name)?, idx.as_ref())
            }
            _ => return None,
        };
        // 至少一侧是列表：栈数组之间可能重叠，列表在堆上不会。
        if matches!(src, CopyRegion::Fixed { .. }) && matches!(dst, CopyRegion::Fixed { .. }) {
            return None;
        }
        if src.kind() != dst.kind() {
            return None;
        }
        let src_base = self.copy_split_index(src_idx, &iv)?;
        let dst_base = self.copy_split_index(dst_idx, &iv)?;
        // 定长数组侧的下标必须静态可证在界内。
        for (region, base) in [(&src, &src_base), (&dst, &dst_base)] {
            if let CopyRegion::Fixed { len, .. } = region {
                match base {
                    None => {
                        if count > *len {
                            return None;
                        }
                    }
                    Some(b) => {
                        let k = Self::int_literal_value(b)?;
                        if k < 0 || k.checked_add(count)? > *len {
                            return None;
                        }
                    }
                }
            }
        }
        Some(CopyLoopPlan {
            src,
            dst,
            src_base,
            dst_base,
            iv,
            count,
            tmp,
        })
    }

    /// 下标拆成“循环不变部分 + iv”：`iv` 或 `base + iv`（base 纯整数运算）。
    fn copy_split_index(&self, idx: &lir::Expression, iv: &str) -> Option<Option<lir::Expression>> {
        use lir::{BinaryOp, Expression};
        let idx = Self::strip_parens(idx);
        if matches!(idx, Expression::Variable(v) if v == iv) {
            return Some(None);
        }
        let Expression::Binary(BinaryOp::Add, a, b) = idx else {
            return None;
        };
        let (a, b) = (Self::strip_parens(a), Self::strip_parens(b));
        let (base, iv_side) = if matches!(b, Expression::Variable(v) if v == iv) {
            (a, b)
        } else {
            (b, a)
        };
        if !matches!(iv_side, Expression::Variable(v) if v == iv) {
            return None;
        }
        if Self::expr_contains_var(base, iv) || !Self::copy_base_ok(base) {
            return None;
        }
        if Self::int_literal_value(base) == Some(0) {
            return Some(None);
        }
        Some(Some(base.clone()))
    }

    /// 下标基址只允许纯整数运算（可安全地只求值一次）。
    fn copy_base_ok(e: &lir::Expression) -> bool {
        use lir::{BinaryOp, Expression, UnaryOp};
        match e {
            Expression::Literal(_) | Expression::Variable(_) => true,
            Expression::Parenthesized(inner) => Self::copy_base_ok(inner),
            Expression::Unary(UnaryOp::Minus | UnaryOp::Plus | UnaryOp::BitNot, inner) => {
                Self::copy_base_ok(inner)
            }
            Expression::Binary(
                BinaryOp::Add
                | BinaryOp::Subtract
                | BinaryOp::Multiply
                | BinaryOp::LeftShift
                | BinaryOp::RightShift
                | BinaryOp::BitAnd
                | BinaryOp::BitOr
                | BinaryOp::BitXor,
                l,
                r,
            ) => Self::copy_base_ok(l) && Self::copy_base_ok(r),
            _ => false,
        }
    }

    /// 生成 `region[base + iv]` 的起始地址（元素 8 字节）到 dest。
    fn emit_copy_region_addr(
        &mut self,
        region: &CopyRegion,
        base: &Option<lir::Expression>,
        iv_expr: &lir::Expression,
        dest: X86Register,
    ) -> NativeResult<()> {
        match base {
            Some(b) => {
                self.gen_expr(iv_expr)?;
                emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                self.gen_expr(b)?;
                emit!(self, add_reg_reg(X86Register::Rax, X86Register::Rcx));
            }
            None => self.gen_expr(iv_expr)?,
        }
        match region {
            CopyRegion::Fixed { off, is_param, .. } => {
                if *is_param {
                    self.load_local(X86Register::Rcx, *off);
                    emit!(
                        self,
                        lea_reg_base_idx_scaled(dest, X86Register::Rcx, X86Register::Rax, 8, 0)
                    );
                } else {
                    emit!(
                        self,
                        lea_reg_base_idx_scaled(dest, X86Register::Rbp, X86Register::Rax, 8, -*off)
                    );
                }
            }
            CopyRegion::List { name, .. } => {
                if !self
                    .emit_leaf_to_reg(&lir::Expression::Variable(name.clone()), X86Register::Rcx)?
                {
                    return Err(NativeError::CodegenError(format!(
                        "块拷贝列表句柄无法解析: {name}"
                    )));
                }
                emit!(self, mov_reg_mem(X86Register::Rcx, X86Register::Rcx, 8));
                emit!(self, mov_reg_mem0(X86Register::Rcx, X86Register::Rcx));
                emit!(
                    self,
                    lea_reg_base_idx_scaled(dest, X86Register::Rcx, X86Register::Rax, 8, 0)
                );
            }
        }
        Ok(())
    }

    /// 发一段连续的 16 字节块拷贝：r10 源、r11 目标、rdx 元素个数（正数）。
    fn emit_copy_loop(&mut self, plan: &CopyLoopPlan) -> NativeResult<()> {
        use lir::{BinaryOp, Expression, Literal};
        let iv_expr = Expression::Variable(plan.iv.clone());
        self.emit_copy_region_addr(&plan.src, &plan.src_base, &iv_expr, X86Register::R10)?;
        self.emit_copy_region_addr(&plan.dst, &plan.dst_base, &iv_expr, X86Register::R11)?;
        self.gen_expr(&iv_expr)?;
        emit!(self, mov_reg_imm(X86Register::Rdx, plan.count));
        emit!(self, sub_reg_reg(X86Register::Rdx, X86Register::Rax));
        let done = self.new_label("copy_done");
        let finish = self.new_label("copy_finish");
        let loop32 = self.new_label("copy32");
        let tail16 = self.new_label("copy16");
        let tail1 = self.new_label("copy1");
        // 快速路径：循环尚未推进（iv == 0，整段复制）且长度是编译期常量时，
        // 直接展开定长拷贝。通用 Duff 分块路径每次迭代要 8 条指令做地址
        // 推进与长度判断，而这类循环绝大多数都是从头复制整段。
        let unroll = (1..=32).contains(&plan.count);
        if unroll {
            let generic = self.new_label("copy_duff");
            emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
            self.emit_jcc(Condition::NE, &generic);
            let mut off: i32 = 0;
            let mut n = plan.count;
            while n >= 2 {
                emit!(self, movupd_xmm_mem(0, X86Register::R10, off));
                emit!(self, movupd_mem_xmm(X86Register::R11, off, 0));
                off += 16;
                n -= 2;
            }
            if n == 1 {
                emit!(self, movsd_xmm_mem(0, X86Register::R10, off));
                emit!(self, movsd_mem_xmm(X86Register::R11, off, 0));
            }
            self.emit_jmp(&finish);
            self.define_label(&generic);
        }
        emit!(self, test_reg_reg(X86Register::Rdx, X86Register::Rdx));
        self.emit_jcc(Condition::LE, &done);
        emit!(self, cmp_reg_imm32(X86Register::Rdx, 4));
        self.emit_jcc(Condition::B, &tail16);
        self.define_label(&loop32);
        emit!(self, movupd_xmm_mem(0, X86Register::R10, 0));
        emit!(self, movupd_xmm_mem(1, X86Register::R10, 16));
        emit!(self, movupd_mem_xmm(X86Register::R11, 0, 0));
        emit!(self, movupd_mem_xmm(X86Register::R11, 16, 1));
        emit!(self, add_reg_imm32(X86Register::R10, 32));
        emit!(self, add_reg_imm32(X86Register::R11, 32));
        emit!(self, sub_reg_imm32(X86Register::Rdx, 4));
        emit!(self, cmp_reg_imm32(X86Register::Rdx, 4));
        self.emit_jcc(Condition::AE, &loop32);
        self.define_label(&tail16);
        emit!(self, cmp_reg_imm32(X86Register::Rdx, 2));
        self.emit_jcc(Condition::B, &tail1);
        emit!(self, movupd_xmm_mem(0, X86Register::R10, 0));
        emit!(self, movupd_mem_xmm(X86Register::R11, 0, 0));
        emit!(self, add_reg_imm32(X86Register::R10, 16));
        emit!(self, add_reg_imm32(X86Register::R11, 16));
        emit!(self, sub_reg_imm32(X86Register::Rdx, 2));
        self.define_label(&tail1);
        emit!(self, test_reg_reg(X86Register::Rdx, X86Register::Rdx));
        self.emit_jcc(Condition::E, &done);
        emit!(self, movsd_xmm_mem(0, X86Register::R10, 0));
        emit!(self, movsd_mem_xmm(X86Register::R11, 0, 0));
        self.define_label(&finish);
        // 循环变量终值：iv = count（与原循环 `iv += 1` 的终值一致）。
        self.gen_assign(&iv_expr, &Expression::Literal(Literal::Integer(plan.count)))?;
        // 临时变量保存最后一次读到的元素（仅当循环至少执行一次）。
        if let Some(tmp) = &plan.tmp {
            let idx = match &plan.src_base {
                Some(b) => Expression::Binary(
                    BinaryOp::Add,
                    Box::new(b.clone()),
                    Box::new(Expression::Literal(Literal::Integer(plan.count - 1))),
                ),
                None => Expression::Literal(Literal::Integer(plan.count - 1)),
            };
            let read = match &plan.src {
                CopyRegion::List { name, .. } => Expression::Call(
                    Box::new(Expression::Variable(
                        "x_list_get_double_unchecked".to_string(),
                    )),
                    vec![Expression::Variable(name.clone()), idx],
                ),
                CopyRegion::Fixed { name, .. } => {
                    Expression::Index(Box::new(Expression::Variable(name.clone())), Box::new(idx))
                }
            };
            // 列表按元素类别选读取内建（int 列表用 int 版本）。
            let read = match (&plan.src, read) {
                (
                    CopyRegion::List {
                        kind: CopyElemKind::Int,
                        ..
                    },
                    Expression::Call(_, args),
                ) => Expression::Call(
                    Box::new(Expression::Variable("x_list_get_int_unchecked".to_string())),
                    args,
                ),
                (_, read) => read,
            };
            self.gen_assign(&Expression::Variable(tmp.clone()), &read)?;
        }
        self.define_label(&done);
        Ok(())
    }

    /// `iv = iv + 1` / `iv = 1 + iv`。
    fn matmul_is_inc(value: &lir::Expression, iv: &str) -> bool {
        use lir::{BinaryOp, Expression, Literal};
        let Expression::Binary(BinaryOp::Add, a, b) = Self::strip_parens(value) else {
            return false;
        };
        let one = Expression::Literal(Literal::Integer(1));
        let (a, b) = (Self::strip_parens(a), Self::strip_parens(b));
        (matches!(a, Expression::Variable(v) if v == iv) && b == &one)
            || (matches!(b, Expression::Variable(v) if v == iv) && a == &one)
    }

    /// `Index(Variable(arr), rr + k)`（rr 为指定变量），返回 (数组名, k)。
    fn matmul_a_index(&self, e: &lir::Expression, rr: &str) -> Option<(String, i64)> {
        use lir::{BinaryOp, Expression};
        let Expression::Index(base, idx) = Self::strip_parens(e) else {
            return None;
        };
        let Expression::Variable(arr) = base.as_ref() else {
            return None;
        };
        let idx = Self::strip_parens(idx);
        if let Expression::Variable(v) = idx {
            return (v == rr).then(|| (arr.clone(), 0));
        }
        let Expression::Binary(BinaryOp::Add, l, r) = idx else {
            return None;
        };
        let (l, r) = (Self::strip_parens(l), Self::strip_parens(r));
        let k = match (l, r) {
            (Expression::Variable(v), lit) if v == rr => Self::int_literal_value(lit)?,
            (lit, Expression::Variable(v)) if v == rr => Self::int_literal_value(lit)?,
            _ => return None,
        };
        Some((arr.clone(), k))
    }

    /// `Index(Variable(arr), 4k + col)`（col 为归纳变量），返回 (数组名, 4k)。
    fn matmul_b_index(&self, e: &lir::Expression, col: &str) -> Option<(String, i64)> {
        use lir::{BinaryOp, Expression};
        let Expression::Index(base, idx) = Self::strip_parens(e) else {
            return None;
        };
        let Expression::Variable(arr) = base.as_ref() else {
            return None;
        };
        let idx = Self::strip_parens(idx);
        if let Expression::Variable(v) = idx {
            return (v == col).then(|| (arr.clone(), 0));
        }
        let Expression::Binary(BinaryOp::Add, l, r) = idx else {
            return None;
        };
        let (l, r) = (Self::strip_parens(l), Self::strip_parens(r));
        let k = match (l, r) {
            (lit, Expression::Variable(v)) if v == col => Self::int_literal_value(lit)?,
            (Expression::Variable(v), lit) if v == col => Self::int_literal_value(lit)?,
            _ => return None,
        };
        Some((arr.clone(), k))
    }

    /// 把左结合加法链展开成项列表（保持顺序）。
    /// 按左结合链展开 `(((t0 + t1) + t2) + t3)`。右子树再出现加法时返回
    /// false：原式的结合顺序不同，按左结合重排会改变浮点舍入。
    fn flatten_add_left<'a>(e: &'a lir::Expression, out: &mut Vec<&'a lir::Expression>) -> bool {
        use lir::{BinaryOp, Expression};
        let e = Self::strip_parens(e);
        if let Expression::Binary(BinaryOp::Add, l, r) = e {
            if !Self::flatten_add_left(l, out) {
                return false;
            }
            let r = Self::strip_parens(r);
            if matches!(r, Expression::Binary(BinaryOp::Add, ..)) {
                return false;
            }
            out.push(r);
            true
        } else {
            out.push(e);
            true
        }
    }

    fn fixed_off(region: &CopyRegion) -> Option<i32> {
        match region {
            CopyRegion::Fixed { off, .. } => Some(*off),
            CopyRegion::List { .. } => None,
        }
    }

    fn match_matmul_loop(&self, w: &lir::WhileStatement) -> Option<MatmulPlan> {
        use lir::{BinaryOp, Expression, Literal, Statement, UnaryOp};
        if !matches!(&w.condition, Expression::Literal(Literal::Bool(true))) {
            return None;
        }
        let Statement::Compound(body) = w.body.as_ref() else {
            return None;
        };
        let mut stmts: Vec<&Statement> = body.statements.iter().collect();
        if matches!(stmts.last(), Some(Statement::Continue)) {
            stmts.pop();
        }
        if stmts.len() != 3 {
            return None;
        }
        let Statement::If(head) = stmts[0] else {
            return None;
        };
        if head.else_branch.is_some() || !matches!(head.then_branch.as_ref(), Statement::Break) {
            return None;
        }
        let cond = match Self::strip_parens(&head.condition) {
            Expression::Unary(UnaryOp::Not, inner) => Self::strip_parens(inner),
            _ => return None,
        };
        let (col, count) = match cond {
            Expression::Binary(BinaryOp::LessThan, l, r) => {
                let Expression::Variable(v) = Self::strip_parens(l) else {
                    return None;
                };
                (v.clone(), Self::int_literal_value(r)?)
            }
            _ => return None,
        };
        if count != 4 {
            return None;
        }
        if !self.promoted.contains_key(&col) && !self.local_offsets.contains_key(&col) {
            return None;
        }
        // 末尾：col = col + 1
        let Statement::Expression(Expression::Assign(t, v)) = stmts[2] else {
            return None;
        };
        if !matches!(t.as_ref(), Expression::Variable(x) if *x == col)
            || !Self::matmul_is_inc(v, &col)
        {
            return None;
        }
        // 唯一存储：dst[rr + col] = Σ ...
        let Statement::Expression(Expression::Assign(target, value)) = stmts[1] else {
            return None;
        };
        let Expression::Index(dst_base, dst_idx) = target.as_ref() else {
            return None;
        };
        let Expression::Variable(dst_name) = dst_base.as_ref() else {
            return None;
        };
        let Expression::Binary(BinaryOp::Add, l, r) = Self::strip_parens(dst_idx) else {
            return None;
        };
        let (l, r) = (Self::strip_parens(l), Self::strip_parens(r));
        let (rr_expr, iv_side) = if matches!(r, Expression::Variable(v) if *v == col) {
            (l, r)
        } else {
            (r, l)
        };
        if !matches!(iv_side, Expression::Variable(v) if *v == col)
            || Self::expr_contains_var(rr_expr, &col)
        {
            return None;
        }
        let Expression::Variable(rr) = rr_expr else {
            return None;
        };
        if !self.promoted.contains_key(rr) && !self.local_offsets.contains_key(rr) {
            return None;
        }
        let mut terms = Vec::new();
        if !Self::flatten_add_left(value, &mut terms) {
            return None;
        }
        if terms.len() != 4 {
            return None;
        }
        let mut a_name: Option<String> = None;
        let mut b_name: Option<String> = None;
        for (k, term) in terms.iter().enumerate() {
            let Expression::Binary(BinaryOp::Multiply, l, r) = Self::strip_parens(term) else {
                return None;
            };
            let (l, r) = (Self::strip_parens(l), Self::strip_parens(r));
            let (a, b) = match (self.matmul_a_index(l, rr), self.matmul_b_index(r, &col)) {
                (Some(a), Some(b)) => (a, b),
                _ => match (self.matmul_a_index(r, rr), self.matmul_b_index(l, &col)) {
                    (Some(a), Some(b)) => (a, b),
                    _ => return None,
                },
            };
            if a.1 != k as i64 || b.1 != 4 * k as i64 {
                return None;
            }
            if a_name.as_ref().is_none_or(|n| *n == a.0) {
                a_name = Some(a.0);
            } else {
                return None;
            }
            if b_name.as_ref().is_none_or(|n| *n == b.0) {
                b_name = Some(b.0);
            } else {
                return None;
            }
        }
        let a_name = a_name?;
        let b_name = b_name?;
        let dst_name = dst_name.clone();
        if a_name == b_name || a_name == dst_name || b_name == dst_name {
            return None;
        }
        let fa = self.copy_fixed_region(&a_name)?;
        let fb = self.copy_fixed_region(&b_name)?;
        let fd = self.copy_fixed_region(&dst_name)?;
        for region in [&fa, &fb, &fd] {
            match region {
                CopyRegion::Fixed {
                    len,
                    kind: CopyElemKind::Float,
                    is_param: false,
                    ..
                } if *len == 16 => {}
                _ => return None,
            }
        }
        Some(MatmulPlan {
            off_a: Self::fixed_off(&fa)?,
            off_b: Self::fixed_off(&fb)?,
            off_dst: Self::fixed_off(&fd)?,
            dst_name,
            rr: rr.clone(),
            col,
        })
    }

    /// 4×4 双精度矩阵乘的列循环：一条 AVX 256 位内核算出一整行，
    /// 列入口非 0 时回退到通用代码。
    fn try_emit_matmul_loop(&mut self, w: &lir::WhileStatement) -> NativeResult<bool> {
        if !self.avx {
            return Ok(false);
        }
        let Some(plan) = self.match_matmul_loop(w) else {
            return Ok(false);
        };
        use lir::{Expression, Literal};
        let fallback = self.new_label("mm_fallback");
        let done = self.new_label("mm_done");
        self.gen_expr(&Expression::Variable(plan.col.clone()))?;
        emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
        self.emit_jcc(Condition::NE, &fallback);
        self.gen_expr(&Expression::Variable(plan.rr.clone()))?;
        emit!(self, mov_reg_reg(X86Register::Rdx, X86Register::Rax));
        let a = -plan.off_a;
        let b = -plan.off_b;
        let d = -plan.off_dst;
        emit!(
            self,
            vbroadcastsd_ymm_idx8(0, X86Register::Rbp, X86Register::Rdx, a)
        );
        emit!(self, vmulpd_ymm_mem(0, 0, X86Register::Rbp, b));
        emit!(
            self,
            vbroadcastsd_ymm_idx8(1, X86Register::Rbp, X86Register::Rdx, a + 8)
        );
        emit!(self, vmulpd_ymm_mem(1, 1, X86Register::Rbp, b + 32));
        emit!(self, vaddpd_ymm_rr(0, 0, 1));
        emit!(
            self,
            vbroadcastsd_ymm_idx8(1, X86Register::Rbp, X86Register::Rdx, a + 16)
        );
        emit!(self, vmulpd_ymm_mem(1, 1, X86Register::Rbp, b + 64));
        emit!(self, vaddpd_ymm_rr(0, 0, 1));
        emit!(
            self,
            vbroadcastsd_ymm_idx8(1, X86Register::Rbp, X86Register::Rdx, a + 24)
        );
        emit!(self, vmulpd_ymm_mem(1, 1, X86Register::Rbp, b + 96));
        emit!(self, vaddpd_ymm_rr(0, 0, 1));
        emit!(
            self,
            vmovupd_idx8_ymm(X86Register::Rbp, X86Register::Rdx, d, 0)
        );
        // 之后整段函数仍在用传统 SSE 标量指令：先清空 ymm 上半状态，
        // 否则每次过渡都有几十个周期的惩罚。
        emit!(self, vzeroupper());
        self.gen_assign(
            &Expression::Variable(plan.col.clone()),
            &Expression::Literal(Literal::Integer(4)),
        )?;
        self.emit_jmp(&done);
        self.define_label(&fallback);
        self.gen_while_generic(w)?;
        self.define_label(&done);
        Ok(true)
    }

    /// 4×4 矩阵乘的整个行循环：四条 AVX 内核直写 16 个元素，省去行循环
    /// 的下标计算、守卫与回边开销。入口 iv 非 0 时回退到通用循环。
    fn try_emit_matmul_row_loop(&mut self, w: &lir::WhileStatement) -> NativeResult<bool> {
        if !self.avx {
            return Ok(false);
        }
        let Some((iv, plan)) = self.match_matmul_row(w) else {
            return Ok(false);
        };
        use lir::{Expression, Literal};
        let fallback = self.new_label("mmr_fallback");
        let done = self.new_label("mmr_done");
        self.gen_expr(&Expression::Variable(iv.clone()))?;
        emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
        self.emit_jcc(Condition::NE, &fallback);
        let a = -plan.off_a;
        let b = -plan.off_b;
        let d = -plan.off_dst;
        for r in 0..4i32 {
            let row = r * 4;
            emit!(self, vbroadcastsd_ymm_mem(0, X86Register::Rbp, a + row * 8));
            emit!(self, vmulpd_ymm_mem(0, 0, X86Register::Rbp, b));
            for k in 1..4i32 {
                emit!(
                    self,
                    vbroadcastsd_ymm_mem(1, X86Register::Rbp, a + (row + k) * 8)
                );
                emit!(self, vmulpd_ymm_mem(1, 1, X86Register::Rbp, b + k * 32));
                emit!(self, vaddpd_ymm_rr(0, 0, 1));
            }
            emit!(self, vmovupd_ymm_mem(X86Register::Rbp, d + r * 32, 0));
        }
        // 清空 ymm 上半状态后再回到传统 SSE 代码。
        emit!(self, vzeroupper());
        // 循环结束后归纳量的最终值与原循环一致。
        self.gen_assign(
            &Expression::Variable(plan.rr.clone()),
            &Expression::Literal(Literal::Integer(12)),
        )?;
        self.gen_assign(
            &Expression::Variable(plan.col.clone()),
            &Expression::Literal(Literal::Integer(4)),
        )?;
        self.gen_assign(
            &Expression::Variable(iv),
            &Expression::Literal(Literal::Integer(4)),
        )?;
        self.emit_jmp(&done);
        self.define_label(&fallback);
        self.gen_while_generic(w)?;
        self.define_label(&done);
        Ok(true)
    }

    /// 融合段内允许的纯标量值：不调用、不写内存、不取地址。
    fn fused_pure_value(&self, e: &lir::Expression) -> bool {
        use lir::Expression;
        match e {
            Expression::Literal(_)
            | Expression::Variable(_)
            | Expression::SizeOf(_)
            | Expression::AlignOf(_) => true,
            Expression::Unary(_, inner)
            | Expression::Cast(_, inner)
            | Expression::Parenthesized(inner) => self.fused_pure_value(inner),
            Expression::Binary(_, a, b) => self.fused_pure_value(a) && self.fused_pure_value(b),
            Expression::Ternary(a, b, c) => {
                self.fused_pure_value(a) && self.fused_pure_value(b) && self.fused_pure_value(c)
            }
            // 定长栈数组的纯下标读取不触碰堆，也不影响重排。
            Expression::Index(base, idx) => {
                let Expression::Variable(name) = base.as_ref() else {
                    return false;
                };
                self.copy_fixed_region(name).is_some() && self.fused_pure_value(idx)
            }
            _ => false,
        }
    }

    /// 全字面量定长数组初始化（死存储，跳过它不影响语义）。
    fn fused_const_array_init(e: &lir::Expression) -> bool {
        use lir::{Expression, Initializer};
        let items = match e {
            Expression::CompoundLiteral(_, items) | Expression::InitializerList(items) => items,
            _ => return false,
        };
        !items.is_empty()
            && items.len() <= 256
            && items.iter().all(
                |item| matches!(item, Initializer::Expression(x) if Self::const_literal_expr(x)),
            )
    }

    /// 语句是否是 `name = {全字面量}` 的定长数组初始化。
    fn is_const_array_init_of(stmt: &lir::Statement, name: &str) -> bool {
        use lir::{Expression, Statement};
        let Statement::Expression(Expression::Assign(target, value)) = stmt else {
            return false;
        };
        matches!(target.as_ref(), Expression::Variable(n) if n == name)
            && Self::fused_const_array_init(value)
    }

    /// 融合段中间允许越过的语句：不调用、不写堆/指针，只写标量、定长数组
    /// 元素或着全字面量数组初始化。
    fn fused_middle_stmt_ok(&self, stmt: &lir::Statement) -> bool {
        use lir::{Expression, Statement};
        match stmt {
            Statement::Empty => true,
            Statement::Variable(v) => v
                .initializer
                .as_ref()
                .is_none_or(|init| self.fused_pure_value(init)),
            Statement::Expression(Expression::Assign(target, value)) => match target.as_ref() {
                Expression::Variable(name) => {
                    if matches!(
                        self.local_and_param_types.get(name),
                        Some(lir::Type::Array(_, Some(_)))
                    ) {
                        Self::fused_const_array_init(value)
                    } else {
                        self.fused_pure_value(value)
                    }
                }
                Expression::Index(base, idx) => {
                    let Expression::Variable(name) = base.as_ref() else {
                        return false;
                    };
                    self.copy_fixed_region(name).is_some()
                        && self.fused_pure_value(idx)
                        && self.fused_pure_value(value)
                }
                _ => false,
            },
            _ => false,
        }
    }

    /// 匹配“列表 → 定长数组拷贝 + 4×4 行循环乘 + 数组 → 列表拷贝”三元组。
    ///
    /// 两个中间栈数组在片段之外的引用只允许整数组常量初始化（只写不读，
    /// 且随后会被片段完整覆盖），中间语句也不得改写源基址、源列表句柄或
    /// 拷贝归纳变量——这样融合后直接读源列表、写目标列表，跳过两个栈数组
    /// 的物化仍保持可观察行为。
    fn match_fused_list_matmul(
        &self,
        stmts: &[lir::Statement],
        i: usize,
    ) -> Option<FusedListMatmul> {
        use lir::{Expression, Statement};
        let Statement::While(w1) = stmts.get(i)? else {
            return None;
        };
        let plan1 = self.match_copy_loop(w1)?;
        let iv = Self::zero_assigned_var(stmts.get(i.checked_sub(1)?)?)?;
        if plan1.iv != iv || plan1.count != 16 || plan1.dst_base.is_some() {
            return None;
        }
        let (in_list, in_base) = match (&plan1.src, &plan1.src_base) {
            (
                CopyRegion::List {
                    name,
                    kind: CopyElemKind::Float,
                },
                Some(b),
            ) => (name.clone(), b.clone()),
            _ => return None,
        };
        let b_name = match &plan1.dst {
            CopyRegion::Fixed {
                name,
                len: 16,
                kind: CopyElemKind::Float,
                ..
            } => name.clone(),
            _ => return None,
        };
        let b_off = Self::fixed_off(&plan1.dst)?;
        let Expression::Variable(in_base_var) = &in_base else {
            return None;
        };
        // 扫描到矩阵乘行循环：中间只能是简单赋值。
        let mut j = i + 1;
        while j < stmts.len() && self.fused_middle_stmt_ok(&stmts[j]) {
            j += 1;
        }
        let Statement::While(w2) = stmts.get(j)? else {
            return None;
        };
        let (row_iv, plan2) = self.match_matmul_row(w2)?;
        let d_name = plan2.dst_name.clone();
        if plan2.off_b != b_off
            || plan2.off_a == b_off
            || plan2.off_dst == b_off
            || plan2.off_a == plan2.off_dst
        {
            return None;
        }
        // W2 之后必须恰好是 `iv = 0` 与拷贝回循环。
        if j + 2 >= stmts.len() || Self::zero_assigned_var(&stmts[j + 1])? != iv {
            return None;
        }
        let Statement::While(w3) = &stmts[j + 2] else {
            return None;
        };
        let plan3 = self.match_copy_loop(w3)?;
        if plan3.iv != iv || plan3.count != 16 || plan3.src_base.is_some() {
            return None;
        }
        let d_off = match &plan3.src {
            CopyRegion::Fixed {
                name,
                off,
                len: 16,
                kind: CopyElemKind::Float,
                ..
            } if *name == d_name => *off,
            _ => {
                return None;
            }
        };
        if d_off != plan2.off_dst {
            return None;
        }
        if !matches!(
            &plan3.dst,
            CopyRegion::List {
                kind: CopyElemKind::Float,
                ..
            }
        ) {
            return None;
        }
        let out_base = plan3.dst_base.clone()?;
        let Expression::Variable(out_base_var) = &out_base else {
            return None;
        };
        // 融合代码在 W2 终值赋值与 `iv = 0` 之前计算目标基址；目标基址若
        // 引用这些位置会被改写的变量，原序中 W3 看到的值与此处不同。
        if out_base_var == iv
            || out_base_var == &row_iv
            || out_base_var == &plan2.rr
            || out_base_var == &plan2.col
            || plan1.tmp.as_ref() == Some(out_base_var)
        {
            return None;
        }
        // 中间语句不得改写源基址/源列表句柄/拷贝归纳变量，也不得读取源拷贝
        // 的临时变量（它在融合代码里才赋值）；对两个中间栈数组的引用只允许
        // 目标数组的全字面量初始化。
        for s in &stmts[i + 1..j] {
            for name in [in_base_var.as_str(), in_list.as_str(), iv] {
                if Self::stmt_references_var(s, name) {
                    return None;
                }
            }
            if let Some(tmp) = &plan1.tmp {
                if Self::stmt_references_var(s, tmp) {
                    return None;
                }
            }
            if Self::stmt_references_var(s, &b_name)
                || (Self::stmt_references_var(s, &d_name)
                    && !Self::is_const_array_init_of(s, &d_name))
            {
                return None;
            }
        }
        if self.addr_taken_arrays.contains(&b_name) || self.addr_taken_arrays.contains(&d_name) {
            return None;
        }
        // 两个中间栈数组在片段之外的引用只允许“整数组常量初始化”（只写不
        // 读）；数组是块内局部，块外不可能引用它们。
        for (k, s) in stmts.iter().enumerate() {
            if k >= i && k < j + 3 {
                continue;
            }
            for name in [&b_name, &d_name] {
                if Self::stmt_references_var(s, name) && !Self::is_const_array_init_of(s, name) {
                    return None;
                }
            }
        }
        Some(FusedListMatmul {
            in_region: plan1.src.clone(),
            in_base,
            out_region: plan3.dst.clone(),
            out_base,
            a_off: plan2.off_a,
            rr: plan2.rr.clone(),
            col: plan2.col.clone(),
            row_iv,
            iv: iv.to_string(),
            in_tmp: plan1.tmp.clone(),
            out_tmp: plan3.tmp.clone(),
            w2_ix: j,
            w3_ix: j + 2,
        })
    }

    /// 发射融合矩阵乘：从源列表直接读 B 的四行到 ymm2..5，A 的每个元素
    /// 用内存形式 VBROADCASTSD 广播（不占 shuffle 端口），结果行直接
    /// 写回目标列表。
    fn emit_fused_list_matmul(&mut self, f: &FusedListMatmul) -> NativeResult<()> {
        use lir::{BinaryOp, Expression, Literal};
        debug_assert!(self.float_scratch_limit >= 4);
        let zero = Expression::Literal(Literal::Integer(0));
        // r10 = 源列表数据 + 基址，r11 = 目标列表数据 + 基址。
        self.emit_copy_region_addr(
            &f.in_region,
            &Some(f.in_base.clone()),
            &zero,
            X86Register::R10,
        )?;
        self.emit_copy_region_addr(
            &f.out_region,
            &Some(f.out_base.clone()),
            &zero,
            X86Register::R11,
        )?;
        // 暂存池小于 6 时（Win64 自适应 12 家的情形，暂存 xmm0..3），融合
        // 核用到的 ymm4/5 可能是函数级提升家。它们在调用点已有专用溢出槽
        // （call_saved_xmm）：核前存入，核后取回；核内没有调用，槽不会被
        // 其他代码复用。终值赋值在取回之后发射，不会覆盖新的终值。
        let home_saves: Vec<(u8, i32)> = if self.float_scratch_limit < 6 {
            self.call_saved_xmm
                .iter()
                .copied()
                .filter(|(home, _)| *home < 6)
                .collect()
        } else {
            Vec::new()
        };
        for &(home, off) in &home_saves {
            emit!(self, movsd_mem_xmm(X86Register::Rbp, -off, home));
        }
        // 先把 B 的四行全部读入 ymm2..5，再写结果行：源/目标区间相同时
        // 语义仍与原循环一致（原循环也是先整体读入再整体写回）。
        for r in 0..4u8 {
            emit!(
                self,
                vmovupd_mem_ymm(2 + r, X86Register::R10, r as i32 * 32)
            );
        }
        let a = -f.a_off;
        for r in 0..4i32 {
            // 行 r 的四个元素在 A 的 [a + r*32, a + r*32 + 32)。广播走
            // VBROADCASTSD 内存形式（纯加载端口），避免 16 次 VPERMPD
            // 全部压在 shuffle 端口上；累加顺序与原式一致。
            let disp = a + r * 32;
            emit!(self, vbroadcastsd_ymm_mem(0, X86Register::Rbp, disp));
            emit!(self, vmulpd_ymm_rr(0, 0, 2));
            emit!(self, vbroadcastsd_ymm_mem(1, X86Register::Rbp, disp + 8));
            emit!(self, vmulpd_ymm_rr(1, 1, 3));
            emit!(self, vaddpd_ymm_rr(0, 0, 1));
            emit!(self, vbroadcastsd_ymm_mem(1, X86Register::Rbp, disp + 16));
            emit!(self, vmulpd_ymm_rr(1, 1, 4));
            emit!(self, vaddpd_ymm_rr(0, 0, 1));
            emit!(self, vbroadcastsd_ymm_mem(1, X86Register::Rbp, disp + 24));
            emit!(self, vmulpd_ymm_rr(1, 1, 5));
            emit!(self, vaddpd_ymm_rr(0, 0, 1));
            emit!(self, vmovupd_ymm_mem(X86Register::R11, r * 32, 0));
        }
        emit!(self, vzeroupper());
        for &(home, off) in &home_saves {
            emit!(self, movsd_xmm_mem(home, X86Register::Rbp, -off));
        }
        // 归纳量终值与原循环一致。
        self.gen_assign(
            &Expression::Variable(f.iv.clone()),
            &Expression::Literal(Literal::Integer(16)),
        )?;
        self.gen_assign(
            &Expression::Variable(f.rr.clone()),
            &Expression::Literal(Literal::Integer(12)),
        )?;
        self.gen_assign(
            &Expression::Variable(f.col.clone()),
            &Expression::Literal(Literal::Integer(4)),
        )?;
        self.gen_assign(
            &Expression::Variable(f.row_iv.clone()),
            &Expression::Literal(Literal::Integer(4)),
        )?;
        // 源拷贝循环的临时变量保存最后一次读到的元素。
        if let Some(tmp) = &f.in_tmp {
            let CopyRegion::List { name, .. } = &f.in_region else {
                unreachable!("融合的源必须是列表");
            };
            let idx = Expression::Binary(
                BinaryOp::Add,
                Box::new(f.in_base.clone()),
                Box::new(Expression::Literal(Literal::Integer(15))),
            );
            let read = Expression::Call(
                Box::new(Expression::Variable(
                    "x_list_get_double_unchecked".to_string(),
                )),
                vec![Expression::Variable(name.clone()), idx],
            );
            self.gen_assign(&Expression::Variable(tmp.clone()), &read)?;
        }
        Ok(())
    }

    /// 尝试发射融合三元组；成功时返回三元组之后的下一条语句下标。
    fn try_emit_fused_list_matmul(
        &mut self,
        block: &lir::Block,
        i: usize,
        masks: &HashMap<usize, (i32, Vec<bool>)>,
    ) -> NativeResult<Option<usize>> {
        if !self.avx || self.float_scratch_limit < 4 {
            return Ok(None);
        }
        let Some(f) = self.match_fused_list_matmul(&block.statements, i) else {
            return Ok(None);
        };
        log::debug!(
            "native: fused list matmul at stmt {i} in {}",
            self.current_function
        );
        // 中间语句照常发射：目标基址赋值、数组初始化与行计数清零。
        for j in i + 1..f.w2_ix {
            self.dead_array_init = masks.get(&j).cloned();
            let r = self.gen_statement(&block.statements[j]);
            self.dead_array_init = None;
            r?;
        }
        self.emit_fused_list_matmul(&f)?;
        // W2 与 W3 之间只有 `iv = 0`。
        for j in f.w2_ix + 1..f.w3_ix {
            self.dead_array_init = masks.get(&j).cloned();
            let r = self.gen_statement(&block.statements[j]);
            self.dead_array_init = None;
            r?;
        }
        // 拷贝回循环的终值：归纳变量与“最后读到元素”的临时变量。
        use lir::{BinaryOp, Expression, Literal};
        self.gen_assign(
            &Expression::Variable(f.iv.clone()),
            &Expression::Literal(Literal::Integer(16)),
        )?;
        if let Some(tmp) = &f.out_tmp {
            let CopyRegion::List { name, .. } = &f.out_region else {
                unreachable!("融合的目标必须是列表");
            };
            let idx = Expression::Binary(
                BinaryOp::Add,
                Box::new(f.out_base.clone()),
                Box::new(Expression::Literal(Literal::Integer(15))),
            );
            let read = Expression::Call(
                Box::new(Expression::Variable(
                    "x_list_get_double_unchecked".to_string(),
                )),
                vec![Expression::Variable(name.clone()), idx],
            );
            self.gen_assign(&Expression::Variable(tmp.clone()), &read)?;
        }
        Ok(Some(f.w3_ix + 1))
    }

    // ========================================================================
    // 同除数除法对融合
    // ========================================================================

    /// 语句是否为“局部变量 = 浮点除法”。返回 (目标, 分子, 除数)。
    fn float_div_assign(
        stmt: &lir::Statement,
    ) -> Option<(&String, &lir::Expression, &lir::Expression)> {
        use lir::{BinaryOp, Expression, Statement};
        let (name, value) = match stmt {
            Statement::Expression(Expression::Assign(target, value)) => {
                let Expression::Variable(name) = Self::strip_parens(target) else {
                    return None;
                };
                (name, value.as_ref())
            }
            Statement::Variable(v) => {
                let init = v.initializer.as_ref()?;
                (&v.name, init)
            }
            _ => return None,
        };
        let Expression::Binary(BinaryOp::Divide, num, den) = Self::strip_parens(value) else {
            return None;
        };
        Some((name, num.as_ref(), den.as_ref()))
    }

    /// 两个除数是否同一个量：同名字变量或同一位模式的浮点字面量。
    fn same_div_den(a: &lir::Expression, b: &lir::Expression) -> bool {
        use lir::{Expression, Literal};
        match (Self::strip_parens(a), Self::strip_parens(b)) {
            (Expression::Variable(x), Expression::Variable(y)) => x == y,
            (Expression::Literal(lx), Expression::Literal(ly)) => {
                let bits = |l: &Literal| match l {
                    Literal::Double(f) => Some(f.to_bits()),
                    Literal::Float(f) => Some((*f as f64).to_bits()),
                    _ => None,
                };
                matches!((bits(lx), bits(ly)), (Some(x), Some(y)) if x == y)
            }
            _ => false,
        }
    }

    /// 浮点字面量的 f64 位模式（Float 先提升到 f64）。
    fn float_literal_bits(e: &lir::Expression) -> Option<u64> {
        use lir::{Expression, Literal};
        match Self::strip_parens(e) {
            Expression::Literal(Literal::Float(f)) => Some((*f as f64).to_bits()),
            Expression::Literal(Literal::Double(f)) => Some(f.to_bits()),
            _ => None,
        }
    }

    /// 除数资格：非全局、未取地址的浮点局部量，或浮点字面量。
    fn div_pair_den_ok(&self, den: &lir::Expression) -> bool {
        use lir::{Expression, Literal};
        match Self::strip_parens(den) {
            Expression::Literal(Literal::Double(_)) | Expression::Literal(Literal::Float(_)) => {
                true
            }
            Expression::Variable(name) => {
                !self.is_global_var(name)
                    && !self.address_taken_scalars.contains(name)
                    && self.local_and_param_types.get(name).is_some_and(|t| {
                        matches!(
                            Self::peel_qualified_ty(t),
                            lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
                        )
                    })
                    && (self.promoted_xmm.contains_key(name)
                        || self.local_offsets.contains_key(name))
            }
            _ => false,
        }
    }

    /// 合并目标资格：f64 局部量（提升家或帧槽），非全局、未取地址。
    fn div_pair_target_ok(&self, name: &str) -> bool {
        !self.is_global_var(name)
            && !self.address_taken_scalars.contains(name)
            && !self.promoted.contains_key(name)
            && self
                .local_and_param_types
                .get(name)
                .is_some_and(Self::is_f64_local_type)
    }

    /// 互惠打包除法可用的除数形态：列表元素直读
    /// `x_list_get_double[_unchecked](list, idx)`（必须是运行时助手，未被
    /// 用户函数遮蔽）。这类读取无可见副作用，但可能访存，调用方要求它
    /// 与第一道除法紧邻，避免中间语句改变可观察顺序。
    fn list_get_den_ok(&self, den: &lir::Expression) -> bool {
        use lir::Expression;
        let Expression::Call(callee, args) = Self::strip_parens(den) else {
            return false;
        };
        let Expression::Variable(name) = callee.as_ref() else {
            return false;
        };
        matches!(
            name.as_str(),
            "x_list_get_double" | "x_list_get_double_unchecked"
        ) && args.len() == 2
            && !self.defined_functions.contains(name)
    }

    /// 除法分子/除数的受限形态：浮点字面量、局部标量变量、类型转换与
    /// 四则运算。不含调用与内存访问，读到的变量都是非全局、未取地址的
    /// 局部量；把这类子表达式推迟几条规定顺序的纯赋值之后再求值，不会
    /// 改变任何可观察行为。
    fn collect_div_operand_vars(&self, e: &lir::Expression, out: &mut HashSet<String>) -> bool {
        use lir::{BinaryOp, Expression};
        match Self::strip_parens(e) {
            Expression::Literal(_) => true,
            Expression::Variable(name) => {
                if self.is_global_var(name) || self.address_taken_scalars.contains(name) {
                    return false;
                }
                out.insert(name.clone());
                true
            }
            Expression::Unary(op, inner) => {
                matches!(op, lir::UnaryOp::Plus | lir::UnaryOp::Minus)
                    && self.collect_div_operand_vars(inner, out)
            }
            Expression::Cast(_, inner) => self.collect_div_operand_vars(inner, out),
            Expression::Binary(op, l, r) => {
                matches!(
                    op,
                    BinaryOp::Add | BinaryOp::Subtract | BinaryOp::Multiply | BinaryOp::Divide
                ) && self.collect_div_operand_vars(l, out)
                    && self.collect_div_operand_vars(r, out)
            }
            _ => false,
        }
    }

    /// 中间的赋值是否触碰受保护集合（被推迟求值的分子读到的量、第一个
    /// 结果变量、除数）。帧槽按名字区分；提升寄存器家可能被活跃区间不
    /// 重叠的变量复用，因此还要比较家位：共用同一个家的写入会把延迟
    /// 求值前的值冲掉。
    fn div_pair_protected_write(&self, name: &str, protected: &HashSet<String>) -> bool {
        if protected.contains(name) {
            return true;
        }
        let fx = self.promoted_xmm.get(name).copied();
        let gpr = self.promoted.get(name).copied();
        if fx.is_none() && gpr.is_none() {
            return false;
        }
        protected.iter().any(|r| {
            (fx.is_some() && fx == self.promoted_xmm.get(r).copied())
                || (gpr.is_some() && gpr == self.promoted.get(r).copied())
        })
    }

    /// 中间的纯赋值/带调用的单目标赋值：返回 (目标, 值)。
    fn simple_single_assign(stmt: &lir::Statement) -> Option<(&String, &lir::Expression)> {
        use lir::{Expression, Statement};
        match stmt {
            Statement::Expression(Expression::Assign(target, value)) => {
                match Self::strip_parens(target) {
                    Expression::Variable(name) => Some((name, value.as_ref())),
                    _ => None,
                }
            }
            Statement::Variable(v) => {
                let init = v.initializer.as_ref()?;
                Some((&v.name, init))
            }
            _ => None,
        }
    }

    /// 把 `a = n1 / d; <少量中间赋值>; b = n2 / d` 发射成一次 128 位
    /// VDIVPD：两道各得到一个商，逐位结果与两条标量除法相同，除以器的
    /// 吞吐只付一次。成功时返回配对语句之后的下标。
    ///
    /// 除数的两种组合：同一除数的“正向对”；同一常量分子的“互惠对”
    /// （`a = C/x; b = C/y`，分子广播后除数打包）。互惠对的除数可以是
    /// 列表元素直读（`x_list_get_double[_unchecked](list, idx)`），但这类
    /// 形态可能访存，必须与第一道除法紧邻（无中间语句），保证求值顺序。
    ///
    /// 中间语句至多 3 条单目标赋值；不得读第一个结果变量、不得写受保护
    /// 集合（见 `div_pair_protected_write`），值内不得含赋值。分子必须
    /// 通过 `collect_div_operand_vars` 的受限形态检查。
    fn try_emit_paired_divide(
        &mut self,
        block: &lir::Block,
        i: usize,
    ) -> NativeResult<Option<usize>> {
        if !self.avx || self.float_scratch_limit < 3 {
            return Ok(None);
        }
        let Some((a_name, a_num, a_den)) = Self::float_div_assign(&block.statements[i]) else {
            return Ok(None);
        };
        let a_den_basic = self.div_pair_den_ok(a_den);
        if !self.div_pair_target_ok(a_name) || !(a_den_basic || self.list_get_den_ok(a_den)) {
            return Ok(None);
        }
        let mut protected: HashSet<String> = HashSet::new();
        if !self.collect_div_operand_vars(a_num, &mut protected) {
            return Ok(None);
        }
        protected.insert(a_name.clone());
        if let lir::Expression::Variable(d) = Self::strip_parens(a_den) {
            protected.insert(d.clone());
        }
        let mut between: Vec<usize> = Vec::new();
        let mut j = i + 1;
        while j < block.statements.len() && between.len() <= 3 {
            if let Some((b_name, b_num, b_den)) = Self::float_div_assign(&block.statements[j]) {
                if b_name == a_name
                    || !self.div_pair_target_ok(b_name)
                    || Self::expr_reads_var(b_num, a_name)
                    // 打包求值在写回 a 之前算完两道除法；b 的除数若读 a，
                    // 会拿到旧值，与原序（先写 a 再算 b）不一致。
                    || Self::expr_reads_var(b_den, a_name)
                {
                    return Ok(None);
                }
                // 正向对：同一除数。互惠对：同一常量分子（C/x、C/y），
                // 不同除数也能打包——分子广播到 xmm2，除数打包到 xmm0。
                let recip_bits = if Self::same_div_den(a_den, b_den) {
                    None
                } else {
                    match (
                        Self::float_literal_bits(a_num),
                        Self::float_literal_bits(b_num),
                    ) {
                        (Some(x), Some(y)) if x == y => Some(x),
                        _ => return Ok(None),
                    }
                };
                let b_den_basic = self.div_pair_den_ok(b_den);
                match recip_bits {
                    Some(_) => {
                        // 互惠对的除数若不是纯标量叶子（即列表直读），
                        // 必须紧邻；否则访存/求值顺序可能被中间语句改变。
                        if !(a_den_basic && b_den_basic)
                            && (j != i + 1
                                || !self.list_get_den_ok(a_den)
                                || !self.list_get_den_ok(b_den))
                        {
                            return Ok(None);
                        }
                    }
                    None => {
                        if !b_den_basic {
                            return Ok(None);
                        }
                    }
                }
                // 第二个分子读到的变量若是中间语句写过的量，说明原序里它
                // 本来就取新值，打包求值同样取新值——无需额外限制。
                let mut b_reads = HashSet::new();
                if !self.collect_div_operand_vars(b_num, &mut b_reads) {
                    return Ok(None);
                }
                for &k in &between {
                    self.dead_array_init = None;
                    self.gen_statement(&block.statements[k])?;
                }
                log::debug!(
                    "native: paired divide at stmt {i} in {}",
                    self.current_function
                );
                match recip_bits {
                    Some(bits) => {
                        self.emit_reciprocal_divide(a_name, bits, a_den, b_name, b_den)?
                    }
                    None => self.emit_paired_divide(a_name, a_num, a_den, b_name, b_num)?,
                }
                self.rax_pending = None;
                self.rax_holds = None;
                return Ok(Some(j + 1));
            }
            let Some((dst, value)) = Self::simple_single_assign(&block.statements[j]) else {
                return Ok(None);
            };
            if Self::expr_has_write(value)
                || Self::expr_reads_var(value, a_name)
                || self.div_pair_protected_write(dst, &protected)
            {
                return Ok(None);
            }
            between.push(j);
            j += 1;
        }
        Ok(None)
    }

    /// 发射打包除法：分子分别求到 xmm0/xmm1，除数广播到 xmm2，打包相除，
    /// 再把两道结果写回两个目标。
    fn emit_paired_divide(
        &mut self,
        a_name: &str,
        a_num: &lir::Expression,
        a_den: &lir::Expression,
        b_name: &str,
        b_num: &lir::Expression,
    ) -> NativeResult<()> {
        use lir::Expression;
        // 打包发射会重写 GPR，上一条语句留在 rax 的缓存不再可信。
        self.rax_holds = None;
        self.rax_pending = None;
        self.gen_float_to_xmm(a_num, 0)?;
        // 求第二个分子时 xmm0 是 dest-1 的活跃窗口，溢出路径会先保存再恢复。
        self.gen_float_to_xmm(b_num, 1)?;
        match Self::strip_parens(a_den) {
            Expression::Variable(name) => {
                if let Some(&home) = self.promoted_xmm.get(name) {
                    // VMOVDDUP 直接复制源寄存器低 64 位到两个 lane，无需
                    // 先搬进 xmm2 再 dup。
                    emit!(self, vmovddup_xmm(2, home));
                } else if let Some(&offset) = self.local_offsets.get(name) {
                    emit!(self, vmovddup_mem(2, X86Register::Rbp, -offset));
                } else {
                    return Err(NativeError::CodegenError(format!(
                        "打包除法的除数没有存储位置: {}",
                        name
                    )));
                }
            }
            Expression::Literal(lit) => {
                let bits = match lit {
                    lir::Literal::Float(f) => (*f as f64).to_bits(),
                    lir::Literal::Double(f) => f.to_bits(),
                    _ => {
                        return Err(NativeError::CodegenError(
                            "打包除法的除数必须是浮点字面量".to_string(),
                        ))
                    }
                };
                self.emit_movsd_const(2, bits);
                emit!(self, vmovddup_xmm(2, 2));
            }
            _ => {
                return Err(NativeError::CodegenError(
                    "打包除法的除数形态不受支持".to_string(),
                ))
            }
        }
        emit!(self, vunpcklpd_xmm(0, 0, 1));
        emit!(self, vdivpd_xmm(0, 0, 2));
        self.emit_store_low_xmm(a_name, 0);
        emit!(self, vunpckhpd_xmm(1, 0, 0));
        self.emit_store_low_xmm(b_name, 1);
        Ok(())
    }

    /// 发射互惠打包除法：`a = C / da; b = C / db`（同一常量分子 C、
    /// 不同除数）。两个除数装入 xmm0/xmm1，C 广播到 xmm2，`vunpcklpd`
    /// 组出 {da, db}，一条 `vdivpd` 得到 {C/da, C/db}，再分道写回。
    /// 逐 lane 的 IEEE 结果与两次 `vdivsd` 相同（C 为编译期常量，
    /// 不存在分子求值顺序问题）。
    fn emit_reciprocal_divide(
        &mut self,
        a_name: &str,
        const_bits: u64,
        a_den: &lir::Expression,
        b_name: &str,
        b_den: &lir::Expression,
    ) -> NativeResult<()> {
        self.rax_holds = None;
        self.rax_pending = None;
        if !self.gen_float_leaf_to_xmm(a_den, 0)? {
            return Err(NativeError::CodegenError(
                "互惠打包除法的除数无法直接装入 XMM".to_string(),
            ));
        }
        // 列表直读的下标/句柄求值可能调用（检查式慢路径内部会自行
        // 保存 xmm[0..1)，但参数求值发生在它之前），先把 xmm0 里的第一
        // 个除数溢出到帧槽，避免被第二次求值破坏。
        let saved = if self.float_expr_may_clobber(b_den) {
            self.stack_size += 8;
            let slot = self.stack_size as i32;
            emit!(self, movsd_mem_xmm(X86Register::Rbp, -slot, 0));
            Some(slot)
        } else {
            None
        };
        if !self.gen_float_leaf_to_xmm(b_den, 1)? {
            return Err(NativeError::CodegenError(
                "互惠打包除法的除数无法直接装入 XMM".to_string(),
            ));
        }
        if let Some(slot) = saved {
            emit!(self, movsd_xmm_mem(0, X86Register::Rbp, -slot));
        }
        self.emit_movsd_const(2, const_bits);
        emit!(self, vmovddup_xmm(2, 2));
        emit!(self, vunpcklpd_xmm(0, 0, 1));
        // xmm0 = {da, db}，xmm2 = {C, C} → {C/da, C/db}
        emit!(self, vdivpd_xmm(0, 2, 0));
        self.emit_store_low_xmm(a_name, 0);
        emit!(self, vunpckhpd_xmm(1, 0, 0));
        self.emit_store_low_xmm(b_name, 1);
        Ok(())
    }

    /// 把 XMM 低道写回一个 f64 局部量（提升家或帧槽；无槽时惰性分配）。
    fn emit_store_low_xmm(&mut self, name: &str, reg: u8) {
        if let Some(&home) = self.promoted_xmm.get(name) {
            if home != reg {
                emit!(self, movapd_reg_reg(home, reg));
            }
            return;
        }
        let offset = match self.local_offsets.get(name) {
            Some(&offset) => offset,
            None => {
                self.stack_size += 8;
                let offset = self.stack_size as i32;
                self.local_offsets.insert(name.to_string(), offset);
                offset
            }
        };
        emit!(self, movsd_mem_xmm(X86Register::Rbp, -offset, reg));
    }

    // ---- 相邻两道的打包更新（SLP：x/y 两道的 SOA 元素） ----
    //
    // 世界模拟一类的热循环逐元素处理三元组 (x, y, z)：相邻两道的语句形状
    // 完全相同，只是列表下标相差 1。把前两道合并成一次 128 位载入、一条
    // 打包运算和一次 16 字节存储，减少指令数与存储端口压力；第三道保持
    // 标量。逐道结果与标量版本逐位一致（加/减/乘/除均按道独立舍入）。

    /// `x_list_get_double[_unchecked](list, idx)` 的分解。
    fn list_get_double_parts(e: &lir::Expression) -> Option<(&str, &str, &lir::Expression)> {
        use lir::Expression;
        let Expression::Call(callee, args) = Self::strip_parens(e) else {
            return None;
        };
        let Expression::Variable(name) = callee.as_ref() else {
            return None;
        };
        if !matches!(
            name.as_str(),
            "x_list_get_double" | "x_list_get_double_unchecked"
        ) || args.len() != 2
        {
            return None;
        }
        let Expression::Variable(list) = Self::strip_parens(&args[0]) else {
            return None;
        };
        Some((name, list, &args[1]))
    }

    /// `x_list_set_double[_unchecked](list, idx, value)` 的分解。
    fn list_set_double_parts(
        stmt: &lir::Statement,
    ) -> Option<(&str, &str, &lir::Expression, &lir::Expression)> {
        use lir::{Expression, Statement};
        let Statement::Expression(Expression::Call(callee, args)) = stmt else {
            return None;
        };
        let Expression::Variable(name) = callee.as_ref() else {
            return None;
        };
        if !matches!(
            name.as_str(),
            "x_list_set_double" | "x_list_set_double_unchecked"
        ) || args.len() != 3
        {
            return None;
        }
        let Expression::Variable(list) = Self::strip_parens(&args[0]) else {
            return None;
        };
        Some((name, list, &args[1], &args[2]))
    }

    /// 列表浮点访问在当前位置是否按无检查发射（与 `try_emit_list_primitive_into`
    /// 的判定一致：显式 unchecked，或该下标在范围守卫的已证明列表里）。
    fn double_access_unchecked(&self, func: &str, list: &str, index: &lir::Expression) -> bool {
        if self.defined_functions.contains(func) {
            return false;
        }
        if func.ends_with("_unchecked") {
            return true;
        }
        match self.range_guarded.get(list) {
            Some((kind, indexes)) => *kind == 2 && indexes.iter().any(|e| e == index),
            None => false,
        }
    }

    /// 表达式结构相等（只覆盖打包合适的子集；保守返回 false）。
    fn expr_identical(a: &lir::Expression, b: &lir::Expression) -> bool {
        use lir::{Expression, Literal};
        match (Self::strip_parens(a), Self::strip_parens(b)) {
            (Expression::Literal(x), Expression::Literal(y)) => match (x, y) {
                (Literal::Integer(x), Literal::Integer(y))
                | (Literal::Long(x), Literal::Long(y))
                | (Literal::LongLong(x), Literal::LongLong(y)) => x == y,
                (Literal::UnsignedInteger(x), Literal::UnsignedInteger(y))
                | (Literal::UnsignedLong(x), Literal::UnsignedLong(y))
                | (Literal::UnsignedLongLong(x), Literal::UnsignedLongLong(y)) => x == y,
                (Literal::Float(x), Literal::Float(y)) => x.to_bits() == y.to_bits(),
                (Literal::Double(x), Literal::Double(y)) => x.to_bits() == y.to_bits(),
                (Literal::Char(x), Literal::Char(y)) => x == y,
                (Literal::String(x), Literal::String(y)) => x == y,
                (Literal::Bool(x), Literal::Bool(y)) => x == y,
                (Literal::NullPointer, Literal::NullPointer) => true,
                _ => false,
            },
            (Expression::Variable(x), Expression::Variable(y)) => x == y,
            (Expression::Unary(ox, ax), Expression::Unary(oy, ay)) => {
                ox == oy && Self::expr_identical(ax, ay)
            }
            (Expression::Binary(ox, lx, rx), Expression::Binary(oy, ly, ry)) => {
                ox == oy && Self::expr_identical(lx, ly) && Self::expr_identical(rx, ry)
            }
            (Expression::Index(bx, ix), Expression::Index(by, iy)) => {
                Self::expr_identical(bx, by) && Self::expr_identical(ix, iy)
            }
            (Expression::Call(fx, axs), Expression::Call(fy, ays)) => {
                Self::expr_identical(fx, fy)
                    && axs.len() == ays.len()
                    && axs
                        .iter()
                        .zip(ays.iter())
                        .all(|(x, y)| Self::expr_identical(x, y))
            }
            _ => false,
        }
    }

    /// 解析一对道的叶子；不可打包时返回 None（不发射任何指令）。
    fn pack_pair_leaf<'a>(
        &self,
        lo: &'a lir::Expression,
        hi: &'a lir::Expression,
    ) -> Option<PackLeaf<'a>> {
        use lir::Expression;
        let lo = Self::strip_parens(lo);
        let hi = Self::strip_parens(hi);
        let get_lo = Self::list_get_double_parts(lo);
        let get_hi = Self::list_get_double_parts(hi);
        if get_lo.is_some() || get_hi.is_some() {
            // 任意一侧是列表读取时，必须两侧都是同列表的相邻读取。
            let (n0, l0, i0) = get_lo?;
            let (n1, l1, i1) = get_hi?;
            if l0 != l1
                || !self.double_access_unchecked(n0, l0, i0)
                || !self.double_access_unchecked(n1, l1, i1)
            {
                return None;
            }
            let fact = self.hoisted.get(l0)?;
            if fact.kind != 2 || (fact.data_reg.is_none() && fact.data_slot.is_none()) {
                return None;
            }
            let (r0, d0) = self.promoted_index_reg(i0)?;
            let (r1, d1) = self.promoted_index_reg(i1)?;
            if r0 != r1 || d1 != d0.wrapping_add(8) {
                return None;
            }
            return Some(PackLeaf::Mem {
                list: l0,
                idx_reg: r0,
                disp: d0,
            });
        }
        if !self.expr_is_float(lo) || !self.expr_is_float(hi) {
            return None;
        }
        if Self::expr_identical(lo, hi)
            && matches!(lo, Expression::Literal(_) | Expression::Variable(_))
            && self.float_leaf_operand(lo).is_some()
        {
            return Some(PackLeaf::Broadcast(lo));
        }
        if self.float_leaf_operand(lo).is_some() && self.float_leaf_operand(hi).is_some() {
            return Some(PackLeaf::Scalar(lo, hi));
        }
        None
    }

    /// 两条同形浮点表达式能否按道打包（纯检查，不发射）。
    fn pack_pair_ok(&self, lo: &lir::Expression, hi: &lir::Expression, depth: usize) -> bool {
        use lir::{BinaryOp, Expression};
        if depth > 3 || !self.expr_is_float(lo) || !self.expr_is_float(hi) {
            return false;
        }
        if self.pack_pair_leaf(lo, hi).is_some() {
            return true;
        }
        if let (Expression::Binary(a, l0, r0), Expression::Binary(b, l1, r1)) =
            (Self::strip_parens(lo), Self::strip_parens(hi))
        {
            if a == b
                && matches!(
                    a,
                    BinaryOp::Add | BinaryOp::Subtract | BinaryOp::Multiply | BinaryOp::Divide
                )
            {
                return self.pack_pair_ok(l0, l1, depth + 1)
                    && self.pack_pair_ok(r0, r1, depth + 1);
            }
        }
        false
    }

    /// 道对表达式里是否至少有一个列表内存叶子；没有内存叶子时打包
    /// 不会减少访存指令（寄存器/常量道对与标量序列代价相当），不融合。
    fn pack_pair_has_mem(&self, lo: &lir::Expression, hi: &lir::Expression) -> bool {
        use lir::Expression;
        if let Some(PackLeaf::Mem { .. }) = self.pack_pair_leaf(lo, hi) {
            return true;
        }
        if let (Expression::Binary(a, l0, r0), Expression::Binary(b, l1, r1)) =
            (Self::strip_parens(lo), Self::strip_parens(hi))
        {
            if a == b
                && matches!(
                    a,
                    lir::BinaryOp::Add
                        | lir::BinaryOp::Subtract
                        | lir::BinaryOp::Multiply
                        | lir::BinaryOp::Divide
                )
            {
                return self.pack_pair_has_mem(l0, l1) || self.pack_pair_has_mem(r0, r1);
            }
        }
        false
    }

    /// 发射一对道的打包求值到 `dest`（低道 = lo，高道 = hi）。
    /// 调用前必须已通过 `pack_pair_ok`；右侧子树用 `dest + 1`。
    fn emit_packed_pair_expr(
        &mut self,
        lo: &lir::Expression,
        hi: &lir::Expression,
        dest: u8,
    ) -> NativeResult<()> {
        use lir::Expression;
        if let Some(leaf) = self.pack_pair_leaf(lo, hi) {
            return self.emit_pack_pair_leaf(&leaf, dest);
        }
        let (Expression::Binary(op, l0, r0), Expression::Binary(_, l1, r1)) =
            (Self::strip_parens(lo), Self::strip_parens(hi))
        else {
            return Err(NativeError::CodegenError(
                "打包成对表达式缺少同形结构".to_string(),
            ));
        };
        self.emit_packed_pair_expr(l0, l1, dest)?;
        self.emit_packed_pair_expr(r0, r1, dest + 1)?;
        match op {
            lir::BinaryOp::Add => emit!(self, vaddpd_xmm(dest, dest, dest + 1)),
            lir::BinaryOp::Subtract => emit!(self, vsubpd_xmm(dest, dest, dest + 1)),
            lir::BinaryOp::Multiply => emit!(self, vmulpd_xmm(dest, dest, dest + 1)),
            lir::BinaryOp::Divide => emit!(self, vdivpd_xmm(dest, dest, dest + 1)),
            _ => {
                return Err(NativeError::CodegenError(
                    "打包成对表达式包含不支持的运算符".to_string(),
                ))
            }
        }
        Ok(())
    }

    fn emit_pack_pair_leaf(&mut self, leaf: &PackLeaf, dest: u8) -> NativeResult<()> {
        match leaf {
            PackLeaf::Mem {
                list,
                idx_reg,
                disp,
            } => {
                let fact = self.hoisted.get(*list).cloned().ok_or_else(|| {
                    NativeError::CodegenError(format!("打包读取的列表未提升: {list}"))
                })?;
                let base = match fact.data_reg {
                    Some(reg) => reg,
                    None => {
                        self.load_local(
                            X86Register::Rcx,
                            fact.data_slot.expect("hoisted data slot"),
                        );
                        X86Register::Rcx
                    }
                };
                emit!(self, vmovupd_xmm_idx8(dest, base, *idx_reg, *disp));
            }
            PackLeaf::Scalar(lo, hi) => {
                let a = self.float_leaf_operand(lo);
                let b = self.float_leaf_operand(hi);
                match (a, b) {
                    // 两个叶子都在 XMM 提升家里：一条 VUNPCKLPD 完成打包。
                    (Some(XmmOperand::Reg(ha)), Some(XmmOperand::Reg(hb))) => {
                        if hb == dest {
                            if ha != dest + 1 {
                                emit!(self, movapd_reg_reg(dest + 1, ha));
                            }
                            emit!(self, vunpcklpd_xmm(dest, dest + 1, dest));
                        } else {
                            emit!(self, vunpcklpd_xmm(dest, ha, hb));
                        }
                    }
                    (Some(op), Some(op2)) => {
                        self.emit_pack_low_lane(dest, &op)?;
                        self.emit_pack_high_lane(dest, &op2)?;
                    }
                    _ => {
                        return Err(NativeError::CodegenError(
                            "打包成对标量叶子无法装入 XMM".to_string(),
                        ))
                    }
                }
            }
            PackLeaf::Broadcast(e) => match self.float_leaf_operand(e) {
                Some(XmmOperand::Reg(h)) => emit!(self, vmovddup_xmm(dest, h)),
                Some(XmmOperand::RbpMem(off)) => {
                    emit!(self, vmovddup_mem(dest, X86Register::Rbp, off))
                }
                Some(XmmOperand::RbpIdxMem(idx, off)) => {
                    emit!(
                        self,
                        movsd_xmm_mem_idx8_disp(dest, X86Register::Rbp, idx, off)
                    );
                    emit!(self, vmovddup_xmm(dest, dest));
                }
                Some(XmmOperand::RipConst(bits)) => {
                    self.emit_movsd_const(dest, bits);
                    emit!(self, vmovddup_xmm(dest, dest));
                }
                None => {
                    if !self.gen_float_leaf_to_xmm(e, dest)? {
                        return Err(NativeError::CodegenError(
                            "打包广播叶子无法装入 XMM".to_string(),
                        ));
                    }
                    emit!(self, vmovddup_xmm(dest, dest));
                }
            },
        }
        Ok(())
    }

    /// 把叶子的低道装进 `dest`。
    fn emit_pack_low_lane(&mut self, dest: u8, op: &XmmOperand) -> NativeResult<()> {
        match op {
            XmmOperand::Reg(h) => {
                if *h != dest {
                    emit!(self, movapd_reg_reg(dest, *h));
                }
            }
            XmmOperand::RbpMem(off) => {
                emit!(self, movsd_xmm_mem(dest, X86Register::Rbp, *off))
            }
            XmmOperand::RbpIdxMem(idx, off) => {
                emit!(
                    self,
                    movsd_xmm_mem_idx8_disp(dest, X86Register::Rbp, *idx, *off)
                )
            }
            XmmOperand::RipConst(bits) => self.emit_movsd_const(dest, *bits),
        }
        Ok(())
    }

    /// 把叶子的低道装进 `dest` 的高 64 位（低道保持 `dest` 原值）。
    fn emit_pack_high_lane(&mut self, dest: u8, op: &XmmOperand) -> NativeResult<()> {
        match op {
            XmmOperand::Reg(h) => {
                // 高道取 h[0]；h == dest 时高道就是刚装入的低道值。
                emit!(self, vunpcklpd_xmm(dest, dest, *h))
            }
            XmmOperand::RbpMem(off) => {
                emit!(self, vmovhpd_xmm_mem(dest, dest, X86Register::Rbp, *off))
            }
            XmmOperand::RbpIdxMem(idx, off) => {
                emit!(
                    self,
                    vmovhpd_xmm_idx8(dest, dest, X86Register::Rbp, *idx, *off)
                )
            }
            XmmOperand::RipConst(bits) => self.emit_vmovhpd_const(dest, *bits),
        }
        Ok(())
    }

    /// VMOVHPD dest, dest, [rip+常量池偏移]。
    fn emit_vmovhpd_const(&mut self, dest: u8, bits: u64) {
        let off = self.intern_f64(bits);
        emit!(self, vmovhpd_xmm_rip(dest, dest, 0));
        let field = self.text.len() - 4;
        self.relocations.push(ObjReloc {
            offset: field as u64,
            target: RelTarget::Section(SecKind::Rodata),
            kind: RelKind::Pc32,
            addend: off as i64 - 4,
        });
    }

    /// 第二道表达式的列表读取是否触及目标列表的第一道下标：打包会把
    /// 第二道的读取提到第一道存储之前，原序里它会读到刚写入的新值。
    fn expr_reads_target_low(
        &self,
        e: &lir::Expression,
        target: &str,
        low_reg: X86Register,
        low_disp: i32,
    ) -> bool {
        use lir::Expression;
        match Self::strip_parens(e) {
            Expression::Literal(_) | Expression::Variable(_) => false,
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a)
            | Expression::SizeOfExpr(a) => self.expr_reads_target_low(a, target, low_reg, low_disp),
            Expression::Binary(_, a, b) => {
                self.expr_reads_target_low(a, target, low_reg, low_disp)
                    || self.expr_reads_target_low(b, target, low_reg, low_disp)
            }
            Expression::Index(a, b) => {
                self.expr_reads_target_low(a, target, low_reg, low_disp)
                    || self.expr_reads_target_low(b, target, low_reg, low_disp)
            }
            Expression::Member(a, _) | Expression::PointerMember(a, _) => {
                self.expr_reads_target_low(a, target, low_reg, low_disp)
            }
            Expression::Call(callee, args) => {
                if let Some((_, list, idx)) = Self::list_get_double_parts(e) {
                    if list == target {
                        if let Some((r, d)) = self.promoted_index_reg(idx) {
                            if r == low_reg && d == low_disp {
                                return true;
                            }
                        }
                    }
                }
                self.expr_reads_target_low(callee, target, low_reg, low_disp)
                    || args
                        .iter()
                        .any(|a| self.expr_reads_target_low(a, target, low_reg, low_disp))
            }
            Expression::Ternary(a, b, c) => {
                self.expr_reads_target_low(a, target, low_reg, low_disp)
                    || self.expr_reads_target_low(b, target, low_reg, low_disp)
                    || self.expr_reads_target_low(c, target, low_reg, low_disp)
            }
            Expression::Assign(a, b) | Expression::AssignOp(_, a, b) => {
                self.expr_reads_target_low(a, target, low_reg, low_disp)
                    || self.expr_reads_target_low(b, target, low_reg, low_disp)
            }
            _ => false,
        }
    }

    /// 一对相邻道写入的合法性检查（不发射）。
    fn packed_lane_pair_ok(
        &self,
        list: &str,
        idx0: &lir::Expression,
        expr0: &lir::Expression,
        idx1: &lir::Expression,
        expr1: &lir::Expression,
    ) -> bool {
        let Some(fact) = self.hoisted.get(list) else {
            return false;
        };
        if fact.kind != 2 || (fact.data_reg.is_none() && fact.data_slot.is_none()) {
            return false;
        }
        let Some((r0, d0)) = self.promoted_index_reg(idx0) else {
            return false;
        };
        let Some((r1, d1)) = self.promoted_index_reg(idx1) else {
            return false;
        };
        if r0 != r1 || d1 != d0.wrapping_add(8) {
            return false;
        }
        if !self.pack_pair_ok(expr0, expr1, 0) {
            return false;
        }
        // 只有右值里含相邻列表读取（内存叶子）时才打包：打包把两道的两次
        // 载入合并成一次 128 位载入，必然减少访存指令；纯寄存器/常量的
        // 道对与标量序列代价相当，实测还会因额外 shuffle 变慢。
        if !self.pack_pair_has_mem(expr0, expr1) {
            return false;
        }
        // 第二道表达式不得读目标列表的第一道下标（打包读取提前到存储之前）。
        !self.expr_reads_target_low(expr1, list, r0, d0)
    }

    /// 发射一对相邻道写入：打包求值到 xmm0，再一次 16 字节存储。
    fn emit_packed_lane_pair(
        &mut self,
        list: &str,
        idx0: &lir::Expression,
        expr0: &lir::Expression,
        expr1: &lir::Expression,
    ) -> NativeResult<()> {
        let (r0, d0) = self
            .promoted_index_reg(idx0)
            .expect("packed lane index checked");
        self.rax_holds = None;
        self.rax_pending = None;
        self.emit_packed_pair_expr(expr0, expr1, 0)?;
        // 值求值可能把帧槽载入 Rcx 作内存基址；存储基址在其后重新解析。
        let fact = self.hoisted.get(list).cloned().expect("hoisted list");
        let base = match fact.data_reg {
            Some(reg) => reg,
            None => {
                self.load_local(X86Register::Rcx, fact.data_slot.expect("hoisted data slot"));
                X86Register::Rcx
            }
        };
        emit!(self, vmovupd_idx8_mem(base, r0, d0, 0));
        Ok(())
    }

    /// 直接形式：`a[i] = e0; a[i+1] = e1` 两条相邻列表写入。
    fn try_emit_packed_store_pair(
        &mut self,
        block: &lir::Block,
        i: usize,
    ) -> NativeResult<Option<usize>> {
        if !self.avx || self.float_scratch_limit < 4 {
            return Ok(None);
        }
        let s = &block.statements;
        if i + 1 >= s.len() {
            return Ok(None);
        }
        let Some((n0, l0, idx0, v0)) = Self::list_set_double_parts(&s[i]) else {
            return Ok(None);
        };
        let Some((n1, l1, idx1, v1)) = Self::list_set_double_parts(&s[i + 1]) else {
            return Ok(None);
        };
        if l0 != l1
            || !self.double_access_unchecked(n0, l0, idx0)
            || !self.double_access_unchecked(n1, l1, idx1)
        {
            return Ok(None);
        }
        if !self.packed_lane_pair_ok(l0, idx0, v0, idx1, v1) {
            return Ok(None);
        }
        log::debug!(
            "native: packed store pair at stmt {i} of {} (list {l0}): {}",
            self.current_function,
            block.statements[i]
        );
        self.emit_packed_lane_pair(l0, idx0, v0, v1)?;
        Ok(Some(i + 2))
    }

    /// 临时量形式：`t0 = e0; a[i] = t0; t1 = e1; a[i+1] = t1` 四条相邻语句。
    /// 两个临时量在函数内只被各自的写入语句读取时才可吸收其定义。
    fn try_emit_packed_lane_update(
        &mut self,
        block: &lir::Block,
        i: usize,
    ) -> NativeResult<Option<usize>> {
        if !self.avx || self.float_scratch_limit < 4 {
            return Ok(None);
        }
        let s = &block.statements;
        if i + 3 >= s.len() {
            return Ok(None);
        }
        let Some((t0, e0)) = Self::simple_single_assign(&s[i]) else {
            return Ok(None);
        };
        let Some((n0, l0, idx0, v0)) = Self::list_set_double_parts(&s[i + 1]) else {
            return Ok(None);
        };
        let Some((t1, e1)) = Self::simple_single_assign(&s[i + 2]) else {
            return Ok(None);
        };
        let Some((n1, l1, idx1, v1)) = Self::list_set_double_parts(&s[i + 3]) else {
            return Ok(None);
        };
        let lir::Expression::Variable(v0n) = Self::strip_parens(v0) else {
            return Ok(None);
        };
        let lir::Expression::Variable(v1n) = Self::strip_parens(v1) else {
            return Ok(None);
        };
        if t0 != v0n || t1 != v1n || t0 == t1 || l0 != l1 {
            return Ok(None);
        }
        if !self.double_access_unchecked(n0, l0, idx0)
            || !self.double_access_unchecked(n1, l1, idx1)
        {
            return Ok(None);
        }
        if self.var_read_counts.get(t0).copied() != Some(1)
            || self.var_read_counts.get(t1).copied() != Some(1)
        {
            return Ok(None);
        }
        if !self.packed_lane_pair_ok(l0, idx0, e0, idx1, e1) {
            return Ok(None);
        }
        log::debug!(
            "native: packed lane update at stmt {i} of {} ({t0}/{t1}, list {l0}): {}",
            self.current_function,
            block.statements[i]
        );
        self.emit_packed_lane_pair(l0, idx0, e0, e1)?;
        Ok(Some(i + 4))
    }

    /// 表达式里的变量读取次数累计（目标位置不算读）。
    fn count_reads_expr(
        e: &lir::Expression,
        counts: &mut std::collections::HashMap<String, usize>,
    ) {
        use lir::Expression;
        match e {
            Expression::Variable(n) => *counts.entry(n.clone()).or_insert(0) += 1,
            Expression::Literal(_) | Expression::SizeOf(_) | Expression::AlignOf(_) => {}
            Expression::Unary(op, a) => {
                let _ = op;
                Self::count_reads_expr(a, counts);
            }
            Expression::Binary(_, a, b)
            | Expression::AssignOp(_, a, b)
            | Expression::Index(a, b) => {
                Self::count_reads_expr(a, counts);
                Self::count_reads_expr(b, counts);
            }
            Expression::Assign(target, value) => {
                Self::count_reads_target(target, counts);
                Self::count_reads_expr(value, counts);
            }
            Expression::Ternary(a, b, c) => {
                Self::count_reads_expr(a, counts);
                Self::count_reads_expr(b, counts);
                Self::count_reads_expr(c, counts);
            }
            Expression::Call(f, args) => {
                Self::count_reads_expr(f, counts);
                for a in args {
                    Self::count_reads_expr(a, counts);
                }
            }
            Expression::Member(o, _)
            | Expression::PointerMember(o, _)
            | Expression::AddressOf(o)
            | Expression::Dereference(o)
            | Expression::SizeOfExpr(o)
            | Expression::Parenthesized(o)
            | Expression::Cast(_, o) => Self::count_reads_expr(o, counts),
            Expression::Comma(items) => {
                for item in items {
                    Self::count_reads_expr(item, counts);
                }
            }
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                for item in items {
                    Self::count_reads_initializer(item, counts);
                }
            }
        }
    }

    fn count_reads_target(
        e: &lir::Expression,
        counts: &mut std::collections::HashMap<String, usize>,
    ) {
        use lir::Expression;
        // 裸变量目标只写不读；带下标的/成员的/解引用的目标仍读取其余部分。
        if matches!(Self::strip_parens(e), Expression::Variable(_)) {
            return;
        }
        Self::count_reads_expr(e, counts);
    }

    fn count_reads_initializer(
        init: &lir::Initializer,
        counts: &mut std::collections::HashMap<String, usize>,
    ) {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::count_reads_expr(e, counts),
            Initializer::List(items) => {
                for item in items {
                    Self::count_reads_initializer(item, counts);
                }
            }
            Initializer::Named(_, inner) => Self::count_reads_initializer(inner, counts),
            Initializer::Indexed(idx, inner) => {
                Self::count_reads_expr(idx, counts);
                Self::count_reads_initializer(inner, counts);
            }
        }
    }

    fn count_reads_stmt(s: &lir::Statement, counts: &mut std::collections::HashMap<String, usize>) {
        use lir::Statement;
        match s {
            Statement::Expression(e) => Self::count_reads_expr(e, counts),
            Statement::Variable(v) => {
                if let Some(init) = &v.initializer {
                    Self::count_reads_expr(init, counts);
                }
            }
            Statement::Return(Some(e)) => Self::count_reads_expr(e, counts),
            Statement::Return(None)
            | Statement::Break
            | Statement::Continue
            | Statement::Goto(_)
            | Statement::Label(_)
            | Statement::Empty
            | Statement::Declaration(_) => {}
            Statement::If(i) => {
                Self::count_reads_expr(&i.condition, counts);
                Self::count_reads_stmt(&i.then_branch, counts);
                if let Some(e) = &i.else_branch {
                    Self::count_reads_stmt(e, counts);
                }
            }
            Statement::While(w) => {
                Self::count_reads_expr(&w.condition, counts);
                Self::count_reads_stmt(&w.body, counts);
            }
            Statement::DoWhile(d) => {
                Self::count_reads_stmt(&d.body, counts);
                Self::count_reads_expr(&d.condition, counts);
            }
            Statement::For(f) => {
                if let Some(init) = &f.initializer {
                    Self::count_reads_stmt(init, counts);
                }
                if let Some(cond) = &f.condition {
                    Self::count_reads_expr(cond, counts);
                }
                if let Some(inc) = &f.increment {
                    Self::count_reads_expr(inc, counts);
                }
                Self::count_reads_stmt(&f.body, counts);
            }
            Statement::Switch(sw) => {
                Self::count_reads_expr(&sw.expression, counts);
                for case in &sw.cases {
                    Self::count_reads_expr(&case.value, counts);
                    Self::count_reads_stmt(&case.body, counts);
                }
                if let Some(d) = &sw.default {
                    Self::count_reads_stmt(d, counts);
                }
            }
            Statement::Match(m) => {
                Self::count_reads_expr(&m.scrutinee, counts);
                for case in &m.cases {
                    if let Some(g) = &case.guard {
                        Self::count_reads_expr(g, counts);
                    }
                    Self::count_reads_block(&case.body, counts);
                }
            }
            Statement::Try(t) => {
                Self::count_reads_block(&t.body, counts);
                for c in &t.catch_clauses {
                    Self::count_reads_block(&c.body, counts);
                }
                if let Some(f) = &t.finally_block {
                    Self::count_reads_block(f, counts);
                }
            }
            Statement::Compound(b) => Self::count_reads_block(b, counts),
        }
    }

    fn count_reads_block(b: &lir::Block, counts: &mut std::collections::HashMap<String, usize>) {
        for s in &b.statements {
            Self::count_reads_stmt(s, counts);
        }
    }

    /// 循环范围守卫 + 循环版本化：
    /// `while iv < bound { ... xs[m*iv + c] ... }`（xs 已证明可提升）进入
    /// 循环前检查一次 `iv >= 0`、每个下标下界非负、上界
    /// `m*(bound-1) + c < len`，通过则执行无边界检查的快速版本，否则回退
    /// 到原来的检查式版本。守卫为假的情况（如负初始值）保持原语义。
    fn try_emit_range_guarded_while(&mut self, w: &lir::WhileStatement) -> NativeResult<bool> {
        use crate::list_view::GuardBound;
        use lir::{Expression, Literal};
        if !matches!(&w.condition, Expression::Literal(Literal::Bool(true))) {
            return Ok(false);
        }
        let Some((writes, constructions, aliases)) = self.hoist_facts.clone() else {
            return Ok(false);
        };
        let lists = crate::list_view::scan_loop(
            &self.hoist_field_aliases.clone(),
            &w.body,
            &self.defined_fn_names,
            &writes,
            &constructions,
            &aliases,
            None,
        );
        if lists.is_empty() {
            return Ok(false);
        }
        log::debug!(
            "range-guard: candidate loop in {} with lists {:?}",
            self.current_function,
            lists
                .iter()
                .map(|l| (l.name.as_str(), l.kind.code()))
                .collect::<Vec<_>>()
        );
        let Some(plan) =
            crate::list_view::plan_range_guard(&w.body, &lists, &|n| self.base_invariant_ok(n))
        else {
            return Ok(false);
        };
        // 发射前的全部可失败检查（一旦开始发射就不能再回退）。
        let iv_expr = Expression::Variable(plan.iv.clone());
        if !self.loadable_leaf(&iv_expr) {
            return Ok(false);
        }
        let bound_expr = match &plan.bound {
            GuardBound::Var(name) => {
                let e = Expression::Variable(name.clone());
                if !self.loadable_leaf(&e) {
                    return Ok(false);
                }
                Some(e)
            }
            GuardBound::Literal(_) => None,
        };
        for r in &plan.receivers {
            if !self.loadable_leaf(&Expression::Variable(r.name.clone())) {
                return Ok(false);
            }
        }
        let literal_max = |m: i64, c: i64| -> Option<i64> {
            let GuardBound::Literal(b) = plan.bound else {
                return None;
            };
            m.checked_mul(b.checked_add(plan.upper_delta)?)?
                .checked_add(c)
        };
        // 守卫。
        self.rax_pending = None;
        let fail = self.new_label("rg_fail");
        let done = self.new_label("rg_done");
        if !self.emit_leaf_to_reg(&iv_expr, X86Register::Rax)? {
            return Ok(false);
        }
        emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
        self.emit_jcc(Condition::S, &fail);
        if let Some(e) = &bound_expr {
            if !self.emit_leaf_to_reg(e, X86Register::R11)? {
                return Err(NativeError::CodegenError(format!(
                    "范围守卫无法解析循环上界: {}",
                    plan.iv
                )));
            }
        }
        // 循环不变基址量必须可解析（一旦开始发射就不能再回退）。
        for r in &plan.receivers {
            for a in &r.accesses {
                for (base, _) in &a.form.bases {
                    if !self.loadable_leaf(&Expression::Variable(base.clone())) {
                        return Ok(false);
                    }
                }
            }
        }
        for r in &plan.receivers {
            let handle = Expression::Variable(r.name.clone());
            if !self.emit_leaf_to_reg(&handle, X86Register::R9)? {
                return Err(NativeError::CodegenError(format!(
                    "范围守卫无法解析列表句柄: {}",
                    r.name
                )));
            }
            emit!(self, mov_reg_mem(X86Register::R9, X86Register::R9, 8));
            emit!(self, mov_reg_mem(X86Register::R9, X86Register::R9, 8));
            for a in &r.accesses {
                let (m, c) = (a.form.m, a.form.c);
                // 下界：m * iv + c + Σ q*base >= 0。iv >= 0、m > 0；
                // c >= 0 且没有基址量时必然成立。
                if c < 0 || !a.form.bases.is_empty() {
                    if m == 1 {
                        emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                    } else if let Ok(mi) = i32::try_from(m) {
                        emit!(self, imul_reg_imm32(X86Register::Rcx, X86Register::Rax, mi));
                    } else {
                        emit!(self, mov_reg_imm64(X86Register::Rcx, m as u64));
                        emit!(self, imul_reg_reg(X86Register::Rcx, X86Register::Rax));
                    }
                    if c != 0 {
                        if let Ok(ci) = i32::try_from(c) {
                            emit!(self, add_reg_imm32(X86Register::Rcx, ci));
                        } else {
                            emit!(self, mov_reg_imm64(X86Register::Rdx, c as u64));
                            emit!(self, add_reg_reg(X86Register::Rcx, X86Register::Rdx));
                        }
                    }
                    for (base, q) in &a.form.bases {
                        if !self.emit_leaf_to_reg(
                            &Expression::Variable(base.clone()),
                            X86Register::Rdx,
                        )? {
                            return Ok(false);
                        }
                        if *q != 1 {
                            if let Ok(qi) = i32::try_from(*q) {
                                emit!(self, imul_reg_imm32(X86Register::Rdx, X86Register::Rdx, qi));
                            } else {
                                emit!(self, mov_reg_imm64(X86Register::R8, *q as u64));
                                emit!(self, imul_reg_reg(X86Register::Rdx, X86Register::R8));
                            }
                        }
                        emit!(self, add_reg_reg(X86Register::Rcx, X86Register::Rdx));
                    }
                    emit!(self, test_reg_reg(X86Register::Rcx, X86Register::Rcx));
                    self.emit_jcc(Condition::S, &fail);
                }
                // 上界：m * (bound + upper_delta) + c + Σ q*base < len。
                if let Some(max) = literal_max(m, c) {
                    emit!(self, mov_reg_imm64(X86Register::R8, max as u64));
                } else {
                    emit!(self, mov_reg_reg(X86Register::R8, X86Register::R11));
                    if plan.upper_delta != 0 {
                        emit!(
                            self,
                            sub_reg_imm32(X86Register::R8, -plan.upper_delta as i32)
                        );
                    }
                    if m == 1 {
                        // 已是 bound 值。
                    } else if let Ok(mi) = i32::try_from(m) {
                        emit!(self, imul_reg_imm32(X86Register::R8, X86Register::R8, mi));
                    } else {
                        emit!(self, mov_reg_imm64(X86Register::Rcx, m as u64));
                        emit!(self, imul_reg_reg(X86Register::R8, X86Register::Rcx));
                    }
                    if c != 0 {
                        if let Ok(ci) = i32::try_from(c) {
                            emit!(self, add_reg_imm32(X86Register::R8, ci));
                        } else {
                            emit!(self, mov_reg_imm64(X86Register::Rcx, c as u64));
                            emit!(self, add_reg_reg(X86Register::R8, X86Register::Rcx));
                        }
                    }
                }
                for (base, q) in &a.form.bases {
                    if !self
                        .emit_leaf_to_reg(&Expression::Variable(base.clone()), X86Register::Rdx)?
                    {
                        return Ok(false);
                    }
                    if *q != 1 {
                        if let Ok(qi) = i32::try_from(*q) {
                            emit!(self, imul_reg_imm32(X86Register::Rdx, X86Register::Rdx, qi));
                        } else {
                            emit!(self, mov_reg_imm64(X86Register::Rcx, *q as u64));
                            emit!(self, imul_reg_reg(X86Register::Rdx, X86Register::Rcx));
                        }
                    }
                    emit!(self, add_reg_reg(X86Register::R8, X86Register::Rdx));
                }
                emit!(self, cmp_reg_reg(X86Register::R9, X86Register::R8));
                self.emit_jcc(Condition::LE, &fail);
            }
        }
        // 快速版本（无边界检查）与回退版本。
        let mut guard_map = HashMap::new();
        for r in &plan.receivers {
            let indexes: Vec<lir::Expression> =
                r.accesses.iter().map(|a| a.index.clone()).collect();
            guard_map.insert(r.name.clone(), (r.kind.code(), indexes));
        }
        self.gen_while_generic_with(w, Some(guard_map))?;
        self.emit_jmp(&done);
        self.define_label(&fail);
        self.gen_while_generic_with(w, None)?;
        self.define_label(&done);
        Ok(true)
    }

    /// `break;`（允许外层包一层只含 break/empty 的复合语句）。
    fn stmt_is_break(s: &lir::Statement) -> bool {
        match s {
            lir::Statement::Break => true,
            lir::Statement::Compound(block) => {
                let mut it = block
                    .statements
                    .iter()
                    .filter(|s| !matches!(s, lir::Statement::Empty));
                matches!(it.next(), Some(lir::Statement::Break)) && it.next().is_none()
            }
            _ => false,
        }
    }

    /// 去掉循环体末尾的 `continue`（及其前后的 `Empty`）：末尾 continue 的
    /// 目标与顺序落入回边相同，发射出来只是一条多余的无条件跳转。旋转后的
    /// 循环体直接落到末尾条件测试；未旋转的循环体直接落到回边 `jmp`。
    fn strip_trailing_continue(stmts: &[lir::Statement]) -> &[lir::Statement] {
        let mut n = stmts.len();
        loop {
            while n > 0 && matches!(stmts[n - 1], lir::Statement::Empty) {
                n -= 1;
            }
            if n > 0 && matches!(stmts[n - 1], lir::Statement::Continue) {
                n -= 1;
                continue;
            }
            break;
        }
        &stmts[..n]
    }

    /// 通用 while 循环代码生成（未命中整段拷贝/矩阵乘内核时使用）。
    fn gen_while_generic(&mut self, while_stmt: &lir::WhileStatement) -> NativeResult<()> {
        self.gen_while_generic_with(while_stmt, None)
    }

    /// `guarded`: 本循环快速版本的范围守卫列表（局部名 -> kind 码）。
    /// 进入本循环时清空外层守卫（嵌套循环不继承），退出时恢复。
    fn gen_while_generic_with(
        &mut self,
        while_stmt: &lir::WhileStatement,
        guarded: Option<HashMap<String, (i64, Vec<lir::Expression>)>>,
    ) -> NativeResult<()> {
        // 小常量上界计数循环：完全展开（语义与循环逐次执行一致）。范围
        // 守卫的快速版本（guarded 为 Some）保留循环形态，回退版本照常展开。
        if guarded.is_none() && self.try_emit_unrolled_while(while_stmt)? {
            return Ok(());
        }
        let saved_guarded = std::mem::take(&mut self.range_guarded);
        self.range_guarded = guarded.unwrap_or_default();
        let start_label = self.new_label("while_start");
        let end_label = self.new_label("while_end");
        // Hoist proven list data pointers once per loop entry, before
        // the condition. The proof requires the handle's only write to
        // be outside the scanned body, so it is live at loop entry.
        // Keeping the loads on the back edge would repeat them every
        // iteration. Inner loops inherit the outer loop's frame-slot
        // facts (same handle), so they enter with one slot load instead
        // of re-resolving the handle chain; pool registers taken by
        // inner loops start after the outer's.
        let hoist_start = self.hoist_regs_active;
        let saved_hoisted = std::mem::take(&mut self.hoisted);
        self.hoist_spills.clear();
        self.begin_loop_hoist(&while_stmt.body, &saved_hoisted)?;
        // 本循环抢占的池寄存器在外层循环中的原值（循环退出后恢复）。
        let spilled = std::mem::take(&mut self.hoist_spills);
        // `while true`（LIR 结构化循环的常见形态）不需要条件测试。
        let always = matches!(
            &while_stmt.condition,
            lir::Expression::Literal(lir::Literal::Bool(true))
        );
        // 循环头融合 + 旋转：结构化 LIR 把 `while (c)` 降为
        // `while (true) { if (!c) break; body }`。首语句若是无 else 的
        // `if (cond) break`，在入口处测试一次 cond（不满足直接退出），
        // 随后把条件测试移到循环体末尾，每轮只剩一次比较 + 一条条件分支。
        // 仅限循环体首语句——循环中段的提前退出保持原钻石布局，避免改变
        // 热路径分支的 taken 方向。
        let mut header_break: Option<(&lir::Expression, &[lir::Statement])> = None;
        if always {
            if let lir::Statement::Compound(block) = &*while_stmt.body {
                if let Some(lir::Statement::If(head)) = block.statements.first() {
                    if head.else_branch.is_none() && Self::stmt_is_break(head.then_branch.as_ref())
                    {
                        header_break = Some((&head.condition, &block.statements[1..]));
                    }
                }
            }
        }
        if let Some((cond, rest)) = header_break {
            // 循环旋转（loop rotation）：入口处测试一次 cond，随后把条件
            // 测试移到循环体末尾——每次迭代只剩一次比较 + 一条条件分支，
            // 回边不再需要无条件跳转；continue 跳到末尾测试（重新求值条件，
            // 与顶部测试的语义一致）。LLVM 对 C/Zig 的 while 循环都做旋转。
            let cond_label = self.new_label("while_cond");
            self.loop_labels
                .push((cond_label.clone(), end_label.clone()));
            self.loop_head_align();
            let head_off = self.text.len();
            if !self.gen_cond_jump(cond, true, &end_label)? {
                self.gen_expr(cond)?;
                emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                self.emit_jcc(Condition::NE, &end_label);
            }
            // 把填充放到入口测试之前：循环体起点对齐到 16（消除头部
            // 测试长度差异带来的相位漂移），而回边直接跳到填充之后的
            // 循环体，填充不进入每次迭代的指令流。
            let pad = (16 - self.text.len() % 16) % 16;
            self.insert_text_pad(head_off, pad);
            self.define_label(&start_label);
            // 保持复合语句形态：语句级优化（相邻两道打包的 SLP、成对除法等）
            // 按块内连续语句匹配，逐条发射会绕过它们。
            let rest_block = lir::Block {
                statements: Self::strip_trailing_continue(rest).to_vec(),
            };
            self.gen_statement(&lir::Statement::Compound(rest_block))?;
            self.define_label(&cond_label);
            if !self.gen_cond_jump(cond, false, &start_label)? {
                self.gen_expr(cond)?;
                emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                self.emit_jcc(Condition::E, &start_label);
            }
            self.hoisted = saved_hoisted;
            self.hoist_regs_active = hoist_start;
            self.define_label(&end_label);
            for (reg, off) in spilled {
                emit!(self, mov_reg_mem(reg, X86Register::Rbp, -off));
            }
            self.loop_labels.pop();
            self.range_guarded = saved_guarded;
            return Ok(());
        }
        self.loop_labels
            .push((start_label.clone(), end_label.clone()));
        self.loop_head_align();
        self.define_label(&start_label);
        if !always && !self.gen_cond_jump(&while_stmt.condition, false, &end_label)? {
            self.gen_expr(&while_stmt.condition)?;
            emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
            self.emit_jcc(Condition::E, &end_label);
        }
        match &*while_stmt.body {
            lir::Statement::Compound(block) => {
                let stmts = Self::strip_trailing_continue(&block.statements);
                if stmts.len() != block.statements.len() {
                    let trimmed = lir::Block {
                        statements: stmts.to_vec(),
                    };
                    self.gen_statement(&lir::Statement::Compound(trimmed))?;
                } else {
                    self.gen_statement(&while_stmt.body)?;
                }
            }
            _ => self.gen_statement(&while_stmt.body)?,
        }
        self.hoisted = saved_hoisted;
        self.hoist_regs_active = hoist_start;
        self.emit_jmp(&start_label);
        self.define_label(&end_label);
        for (reg, off) in spilled {
            emit!(self, mov_reg_mem(reg, X86Register::Rbp, -off));
        }
        self.loop_labels.pop();
        self.range_guarded = saved_guarded;
        Ok(())
    }

    // ========================================================================
    // 小常量上界计数循环的完全展开
    // ========================================================================

    /// 展开分析的路径状态位：自增前 / 自增后（0 = 不可达）。
    const IV_PRE: u8 = 1;
    const IV_POST: u8 = 2;
    /// 完全展开的最大迭代次数与总语句数（代码体积上限）。
    const UNROLL_MAX_TRIPS: i64 = 64;
    const UNROLL_MAX_STMTS: usize = 800;

    /// 结构化 LIR 的 `while (v < N) body` 总是 `while (true) { if (!(v < N)) break; body }`。
    /// 当 `v` 在循环前被赋过整型字面量（`literal_bindings`）、`N` 是字面量、
    /// 循环体不含嵌套循环/switch/goto 且满足读写纪律时，把循环体按
    /// `v = 起始值 + i*步长` 逐份展开：所有以 `v` 为下标/偏移的访问都变成
    /// 常量地址（位移直接折进指令），也不再需要循环头测试与回边。
    /// 这与 LLVM 对定长计数循环做的完全展开一致。展开发生在代码生成阶段，
    /// 不改变 LIR 语句数，因此不影响内联判定。
    ///
    /// 读写纪律（对每条到达循环体末尾/continue 的路径）：
    /// - `v` 只被 `v = v + k`（k > 0，全循环同一步长）写入，且写入前不得
    ///   读取过 `v`，写入后不得再读取 `v`；
    /// - 到达回边（顺序落入下一轮）或 `continue` 的路径必须恰好自增一次；
    /// - `v` 不被取地址，循环体不含嵌套循环/switch/match/try/label/goto。
    ///
    /// 展开后的副本保留自增语句（把字面量写回 `v`），所以循环结束后 `v`
    /// 的值与逐次执行完全一致；`break` 跳到循环出口，`continue` 跳到下一
    /// 份副本（最后一份跳到出口）。
    fn try_emit_unrolled_while(&mut self, w: &lir::WhileStatement) -> NativeResult<bool> {
        use lir::{BinaryOp, Expression, Literal, Statement, UnaryOp};
        if !matches!(&w.condition, Expression::Literal(Literal::Bool(true))) {
            return Ok(false);
        }
        let Statement::Compound(block) = &*w.body else {
            return Ok(false);
        };
        let Some(head_idx) = block
            .statements
            .iter()
            .position(|s| !matches!(s, Statement::Empty))
        else {
            return Ok(false);
        };
        let Statement::If(head) = &block.statements[head_idx] else {
            return Ok(false);
        };
        if head.else_branch.is_some() || !Self::stmt_is_break(head.then_branch.as_ref()) {
            return Ok(false);
        }
        let Expression::Unary(UnaryOp::Not, inner) = Self::strip_parens(&head.condition) else {
            return Ok(false);
        };
        let Expression::Binary(op, lhs, rhs) = Self::strip_parens(inner) else {
            return Ok(false);
        };
        let (iv, inclusive) = match op {
            BinaryOp::LessThan => (Self::strip_parens(lhs), false),
            BinaryOp::LessThanEqual => (Self::strip_parens(lhs), true),
            _ => return Ok(false),
        };
        let Expression::Variable(iv) = iv else {
            return Ok(false);
        };
        let Some(bound) = Self::int_literal_value(rhs) else {
            return Ok(false);
        };
        // 初值必须来自同一块内直线路径上的整型字面量赋值。
        let Some(&start) = self.literal_bindings.get(iv) else {
            return Ok(false);
        };
        if self.is_global_var(iv) || self.address_taken_scalars.contains(iv) {
            return Ok(false);
        }
        let Some(iv_ty) = self.local_and_param_types.get(iv) else {
            return Ok(false);
        };
        if !matches!(
            Self::peel_qualified_ty(iv_ty),
            lir::Type::Bool
                | lir::Type::Char
                | lir::Type::Schar
                | lir::Type::Uchar
                | lir::Type::Short
                | lir::Type::Ushort
                | lir::Type::Int
                | lir::Type::CInt
                | lir::Type::Uint
                | lir::Type::Long
                | lir::Type::Ulong
                | lir::Type::LongLong
                | lir::Type::UlongLong
        ) {
            return Ok(false);
        }
        // 迭代次数上界所需的总跨度（浮点/无符号溢出都被小上限排除）。
        let span = if inclusive {
            bound.saturating_add(1).saturating_sub(start)
        } else {
            bound.saturating_sub(start)
        };
        // 循环条件在入口即为假：整个循环体不会执行，直接省略。
        if span <= 0 {
            log::debug!(
                "native: unroll skip (never runs) loop over {} in {}",
                iv,
                self.current_function
            );
            return Ok(true);
        }
        // 读写纪律检查（确定步长，且每条路径恰好自增一次）。
        let rest = &block.statements[head_idx + 1..];
        let mut step = None;
        let mut state = Self::IV_PRE;
        for stmt in rest {
            let Some(next) = Self::iv_check_stmt(stmt, iv, state, &mut step) else {
                return Ok(false);
            };
            state = next;
        }
        if state != Self::IV_POST && state != 0 {
            return Ok(false);
        }
        let Some(step) = step else {
            return Ok(false);
        };
        // trips = ceil(span / step)，step > 0。
        let trips = (span - 1) / step + 1;
        if trips > Self::UNROLL_MAX_TRIPS {
            return Ok(false);
        }
        let stmt_count: usize = rest.iter().map(Self::unroll_stmt_count).sum();
        if trips as usize * stmt_count > Self::UNROLL_MAX_STMTS {
            return Ok(false);
        }
        log::debug!(
            "native: unroll {} x loop over {} in {} (start {}, bound {}, step {}, {} stmts)",
            trips,
            iv,
            self.current_function,
            start,
            bound,
            step,
            stmt_count
        );
        let saved_guarded = std::mem::take(&mut self.range_guarded);
        // 循环不变列表的数据/长度指针在入口装载一次，供所有副本共用。
        let hoist_start = self.hoist_regs_active;
        let saved_hoisted = std::mem::take(&mut self.hoisted);
        self.hoist_spills.clear();
        self.begin_loop_hoist(&w.body, &saved_hoisted)?;
        let spilled = std::mem::take(&mut self.hoist_spills);
        let end_label = self.new_label("unroll_end");
        let mut pending_label: Option<String> = None;
        for i in 0..trips {
            let val = start + i * step;
            let here = pending_label.take();
            let next = if i + 1 < trips {
                Some(self.new_label("unroll_next"))
            } else {
                None
            };
            if let Some(l) = &here {
                self.define_label(l);
            }
            let cont = next.clone().unwrap_or_else(|| end_label.clone());
            self.loop_labels.push((cont, end_label.clone()));
            // 末尾 continue 与顺序落入下一份副本等价，去掉可省一条跳转。
            let mut stmts: Vec<lir::Statement> = rest
                .iter()
                .map(|s| Self::subst_iv_stmt(s, iv, val))
                .collect();
            while matches!(stmts.last(), Some(Statement::Continue | Statement::Empty)) {
                stmts.pop();
            }
            self.gen_statement(&Statement::Compound(lir::Block { statements: stmts }))?;
            self.loop_labels.pop();
            pending_label = next;
        }
        self.hoisted = saved_hoisted;
        self.hoist_regs_active = hoist_start;
        self.define_label(&end_label);
        for (reg, off) in spilled {
            emit!(self, mov_reg_mem(reg, X86Register::Rbp, -off));
        }
        self.range_guarded = saved_guarded;
        Ok(true)
    }

    /// 表达式是否读取 `iv`（裸变量作为赋值目标不算读；自增目标只写不读）。
    fn iv_expr_reads(e: &lir::Expression, iv: &str) -> bool {
        use lir::{Expression, UnaryOp};
        match e {
            Expression::Literal(_) | Expression::SizeOf(_) | Expression::AlignOf(_) => false,
            Expression::Variable(n) => n == iv,
            Expression::Unary(op, inner) => match op {
                UnaryOp::PreIncrement
                | UnaryOp::PreDecrement
                | UnaryOp::PostIncrement
                | UnaryOp::PostDecrement => match Self::strip_parens(inner) {
                    // 自增/自减的裸目标只写不读（该写入由分析器拒绝）。
                    Expression::Variable(_) => false,
                    other => Self::iv_expr_reads(other, iv),
                },
                _ => Self::iv_expr_reads(inner, iv),
            },
            Expression::Binary(_, a, b) => Self::iv_expr_reads(a, iv) || Self::iv_expr_reads(b, iv),
            Expression::Ternary(c, a, b) => {
                Self::iv_expr_reads(c, iv)
                    || Self::iv_expr_reads(a, iv)
                    || Self::iv_expr_reads(b, iv)
            }
            Expression::Assign(t, v) => {
                let target_read = match Self::strip_parens(t) {
                    Expression::Variable(_) => false,
                    other => Self::iv_expr_reads(other, iv),
                };
                target_read || Self::iv_expr_reads(v, iv)
            }
            Expression::AssignOp(_, t, v) => {
                Self::iv_expr_reads(t, iv) || Self::iv_expr_reads(v, iv)
            }
            Expression::Call(f, args) => {
                let callee_read = match Self::strip_parens(f) {
                    Expression::Variable(n) => n == iv,
                    other => Self::iv_expr_reads(other, iv),
                };
                callee_read || args.iter().any(|a| Self::iv_expr_reads(a, iv))
            }
            Expression::Index(a, i) => Self::iv_expr_reads(a, iv) || Self::iv_expr_reads(i, iv),
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::iv_expr_reads(o, iv)
            }
            Expression::AddressOf(inner)
            | Expression::Dereference(inner)
            | Expression::SizeOfExpr(inner)
            | Expression::Cast(_, inner)
            | Expression::Parenthesized(inner) => Self::iv_expr_reads(inner, iv),
            Expression::Comma(items) => items.iter().any(|i| Self::iv_expr_reads(i, iv)),
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                items.iter().any(|i| Self::iv_init_reads(i, iv))
            }
        }
    }

    fn iv_init_reads(init: &lir::Initializer, iv: &str) -> bool {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::iv_expr_reads(e, iv),
            Initializer::List(items) => items.iter().any(|i| Self::iv_init_reads(i, iv)),
            Initializer::Named(_, inner) => Self::iv_init_reads(inner, iv),
            Initializer::Indexed(idx, inner) => {
                Self::iv_expr_reads(idx, iv) || Self::iv_init_reads(inner, iv)
            }
        }
    }

    /// 表达式是否写入 `iv`（赋值/复合赋值/自增自减的裸目标）。
    fn iv_expr_writes(e: &lir::Expression, iv: &str) -> bool {
        use lir::{Expression, UnaryOp};
        match e {
            Expression::Literal(_) | Expression::SizeOf(_) | Expression::AlignOf(_) => false,
            Expression::Variable(_) => false,
            Expression::Unary(op, inner) => {
                (matches!(
                    op,
                    UnaryOp::PreIncrement
                        | UnaryOp::PreDecrement
                        | UnaryOp::PostIncrement
                        | UnaryOp::PostDecrement
                ) && matches!(Self::strip_parens(inner), Expression::Variable(n) if n == iv))
                    || Self::iv_expr_writes(inner, iv)
            }
            Expression::Binary(_, a, b) => {
                Self::iv_expr_writes(a, iv) || Self::iv_expr_writes(b, iv)
            }
            Expression::Ternary(c, a, b) => {
                Self::iv_expr_writes(c, iv)
                    || Self::iv_expr_writes(a, iv)
                    || Self::iv_expr_writes(b, iv)
            }
            Expression::Assign(t, v) | Expression::AssignOp(_, t, v) => {
                matches!(Self::strip_parens(t), Expression::Variable(n) if n == iv)
                    || Self::iv_expr_writes(t, iv)
                    || Self::iv_expr_writes(v, iv)
            }
            Expression::Call(f, args) => {
                Self::iv_expr_writes(f, iv) || args.iter().any(|a| Self::iv_expr_writes(a, iv))
            }
            Expression::Index(a, i) => Self::iv_expr_writes(a, iv) || Self::iv_expr_writes(i, iv),
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::iv_expr_writes(o, iv)
            }
            Expression::AddressOf(inner)
            | Expression::Dereference(inner)
            | Expression::SizeOfExpr(inner)
            | Expression::Cast(_, inner)
            | Expression::Parenthesized(inner) => Self::iv_expr_writes(inner, iv),
            Expression::Comma(items) => items.iter().any(|i| Self::iv_expr_writes(i, iv)),
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                items.iter().any(|i| Self::iv_init_writes(i, iv))
            }
        }
    }

    fn iv_init_writes(init: &lir::Initializer, iv: &str) -> bool {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::iv_expr_writes(e, iv),
            Initializer::List(items) => items.iter().any(|i| Self::iv_init_writes(i, iv)),
            Initializer::Named(_, inner) => Self::iv_init_writes(inner, iv),
            Initializer::Indexed(idx, inner) => {
                Self::iv_expr_writes(idx, iv) || Self::iv_init_writes(inner, iv)
            }
        }
    }

    /// 表达式是否对 `iv` 取地址（指针可能被调用点写入归纳量）。
    fn iv_expr_escapes(e: &lir::Expression, iv: &str) -> bool {
        use lir::{Expression, UnaryOp};
        match e {
            Expression::Literal(_) | Expression::SizeOf(_) | Expression::AlignOf(_) => false,
            Expression::Variable(_) => false,
            Expression::AddressOf(inner) => {
                matches!(Self::strip_parens(inner), Expression::Variable(n) if n == iv)
                    || Self::iv_expr_escapes(inner, iv)
            }
            Expression::Unary(op, inner) => {
                (matches!(op, UnaryOp::Reference | UnaryOp::MutableReference)
                    && matches!(Self::strip_parens(inner), Expression::Variable(n) if n == iv))
                    || Self::iv_expr_escapes(inner, iv)
            }
            Expression::Binary(_, a, b) => {
                Self::iv_expr_escapes(a, iv) || Self::iv_expr_escapes(b, iv)
            }
            Expression::Ternary(c, a, b) => {
                Self::iv_expr_escapes(c, iv)
                    || Self::iv_expr_escapes(a, iv)
                    || Self::iv_expr_escapes(b, iv)
            }
            Expression::Assign(t, v) | Expression::AssignOp(_, t, v) => {
                Self::iv_expr_escapes(t, iv) || Self::iv_expr_escapes(v, iv)
            }
            Expression::Call(f, args) => {
                Self::iv_expr_escapes(f, iv) || args.iter().any(|a| Self::iv_expr_escapes(a, iv))
            }
            Expression::Index(a, i) => Self::iv_expr_escapes(a, iv) || Self::iv_expr_escapes(i, iv),
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::iv_expr_escapes(o, iv)
            }
            Expression::Dereference(inner)
            | Expression::SizeOfExpr(inner)
            | Expression::Cast(_, inner)
            | Expression::Parenthesized(inner) => Self::iv_expr_escapes(inner, iv),
            Expression::Comma(items) => items.iter().any(|i| Self::iv_expr_escapes(i, iv)),
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                items.iter().any(|i| Self::iv_init_escapes(i, iv))
            }
        }
    }

    fn iv_init_escapes(init: &lir::Initializer, iv: &str) -> bool {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::iv_expr_escapes(e, iv),
            Initializer::List(items) => items.iter().any(|i| Self::iv_init_escapes(i, iv)),
            Initializer::Named(_, inner) => Self::iv_init_escapes(inner, iv),
            Initializer::Indexed(idx, inner) => {
                Self::iv_expr_escapes(idx, iv) || Self::iv_init_escapes(inner, iv)
            }
        }
    }

    /// `iv = iv + k`（k > 0）的步长。
    fn iv_increment_step(value: &lir::Expression, iv: &str) -> Option<i64> {
        use lir::{BinaryOp, Expression};
        let Expression::Binary(BinaryOp::Add, a, b) = Self::strip_parens(value) else {
            return None;
        };
        let k = match (Self::strip_parens(a), Self::strip_parens(b)) {
            (Expression::Variable(n), other) if n == iv => Self::int_literal_value(other)?,
            (other, Expression::Variable(n)) if n == iv => Self::int_literal_value(other)?,
            _ => return None,
        };
        (k > 0).then_some(k)
    }

    /// 逐语句检查归纳量纪律。`state` 是到达该语句的路径状态集合
    /// （`IV_PRE` / `IV_POST` 的位或，0 = 不可达）；返回顺序落入下一语句
    /// 的状态集合，`None` 表示不能展开。
    fn iv_check_stmt(
        stmt: &lir::Statement,
        iv: &str,
        state: u8,
        step: &mut Option<i64>,
    ) -> Option<u8> {
        use lir::Statement;
        if state == 0 {
            return Some(0);
        }
        match stmt {
            Statement::Empty => Some(state),
            Statement::Break => Some(0),
            Statement::Return(expr) => {
                if let Some(e) = expr {
                    if Self::iv_expr_writes(e, iv) || Self::iv_expr_escapes(e, iv) {
                        return None;
                    }
                    if Self::iv_expr_reads(e, iv) && state != Self::IV_PRE {
                        return None;
                    }
                }
                Some(0)
            }
            Statement::Continue => {
                // continue 回到循环头：路径必须已自增，否则原循环不会前进。
                if state == Self::IV_POST {
                    Some(0)
                } else {
                    None
                }
            }
            Statement::Expression(e) => Self::iv_check_expr(e, iv, state, step),
            Statement::Variable(var) => {
                if var.name == iv {
                    return None;
                }
                if let Some(init) = &var.initializer {
                    if Self::iv_expr_writes(init, iv) || Self::iv_expr_escapes(init, iv) {
                        return None;
                    }
                    if Self::iv_expr_reads(init, iv) && state != Self::IV_PRE {
                        return None;
                    }
                }
                Some(state)
            }
            Statement::If(i) => {
                if Self::iv_expr_writes(&i.condition, iv) || Self::iv_expr_escapes(&i.condition, iv)
                {
                    return None;
                }
                if Self::iv_expr_reads(&i.condition, iv) && state != Self::IV_PRE {
                    return None;
                }
                let then_state = Self::iv_check_stmt(&i.then_branch, iv, state, step)?;
                let else_state = match &i.else_branch {
                    Some(b) => Self::iv_check_stmt(b, iv, state, step)?,
                    None => state,
                };
                Some(then_state | else_state)
            }
            Statement::Compound(block) => {
                let mut s = state;
                for st in &block.statements {
                    s = Self::iv_check_stmt(st, iv, s, step)?;
                }
                Some(s)
            }
            // 嵌套循环的 break/continue 属于内层结构；switch/match/try 与
            // goto/label 的控制流无法按顺序分析：一律拒绝。
            _ => None,
        }
    }

    fn iv_check_expr(
        e: &lir::Expression,
        iv: &str,
        state: u8,
        step: &mut Option<i64>,
    ) -> Option<u8> {
        use lir::Expression;
        if state == 0 {
            return Some(0);
        }
        if let Expression::Assign(target, value) = e {
            if matches!(Self::strip_parens(target), Expression::Variable(n) if n == iv) {
                // `iv = iv + k`：只能在自增前出现，步长全循环一致。
                if state != Self::IV_PRE {
                    return None;
                }
                let k = Self::iv_increment_step(value, iv)?;
                match step {
                    Some(prev) if *prev != k => return None,
                    Some(_) => {}
                    None => *step = Some(k),
                }
                return Some(Self::IV_POST);
            }
        }
        if Self::iv_expr_writes(e, iv) || Self::iv_expr_escapes(e, iv) {
            return None;
        }
        // 自增之后（IV_POST）不得再读取 iv：副本里读到的值会被常量替换。
        if Self::iv_expr_reads(e, iv) && state != Self::IV_PRE {
            return None;
        }
        Some(state)
    }

    /// 展开副本的语句数（代码体积上限用）。
    fn unroll_stmt_count(stmt: &lir::Statement) -> usize {
        use lir::Statement;
        match stmt {
            Statement::Empty => 0,
            Statement::If(i) => {
                1 + Self::unroll_stmt_count(&i.then_branch)
                    + i.else_branch
                        .as_ref()
                        .map_or(0, |b| Self::unroll_stmt_count(b))
            }
            Statement::Compound(b) => b.statements.iter().map(Self::unroll_stmt_count).sum(),
            _ => 1,
        }
    }

    /// 把表达式里对 `iv` 的读取替换为字面量 `val`。赋值目标/取地址操作数
    /// 里的裸 `iv` 保留原样（其运行时值本来就等于 `val`，保留只是不折常量）。
    fn subst_iv_expr(e: &lir::Expression, iv: &str, val: i64) -> lir::Expression {
        use lir::{Expression, UnaryOp};
        match e {
            Expression::Variable(n) if n == iv => Expression::Literal(lir::Literal::Integer(val)),
            Expression::Literal(l) => Expression::Literal(l.clone()),
            Expression::Variable(n) => Expression::Variable(n.clone()),
            Expression::Unary(op, inner) => {
                let inner = match op {
                    UnaryOp::PreIncrement
                    | UnaryOp::PreDecrement
                    | UnaryOp::PostIncrement
                    | UnaryOp::PostDecrement => Self::subst_iv_target(inner, iv, val),
                    _ => Self::subst_iv_expr(inner, iv, val),
                };
                Expression::Unary(*op, Box::new(inner))
            }
            Expression::Binary(op, a, b) => Expression::Binary(
                *op,
                Box::new(Self::subst_iv_expr(a, iv, val)),
                Box::new(Self::subst_iv_expr(b, iv, val)),
            ),
            Expression::Ternary(c, a, b) => Expression::Ternary(
                Box::new(Self::subst_iv_expr(c, iv, val)),
                Box::new(Self::subst_iv_expr(a, iv, val)),
                Box::new(Self::subst_iv_expr(b, iv, val)),
            ),
            Expression::Assign(t, v) => Expression::Assign(
                Box::new(Self::subst_iv_target(t, iv, val)),
                Box::new(Self::subst_iv_expr(v, iv, val)),
            ),
            Expression::AssignOp(op, t, v) => Expression::AssignOp(
                *op,
                Box::new(Self::subst_iv_target(t, iv, val)),
                Box::new(Self::subst_iv_expr(v, iv, val)),
            ),
            Expression::Call(f, args) => Expression::Call(
                Box::new(Self::subst_iv_target(f, iv, val)),
                args.iter()
                    .map(|a| Self::subst_iv_expr(a, iv, val))
                    .collect(),
            ),
            Expression::Index(a, i) => Expression::Index(
                Box::new(Self::subst_iv_expr(a, iv, val)),
                Box::new(Self::subst_iv_expr(i, iv, val)),
            ),
            Expression::Member(o, name) => {
                Expression::Member(Box::new(Self::subst_iv_expr(o, iv, val)), name.clone())
            }
            Expression::PointerMember(o, name) => {
                Expression::PointerMember(Box::new(Self::subst_iv_expr(o, iv, val)), name.clone())
            }
            Expression::AddressOf(inner) => {
                Expression::AddressOf(Box::new(Self::subst_iv_target(inner, iv, val)))
            }
            Expression::Dereference(inner) => {
                Expression::Dereference(Box::new(Self::subst_iv_expr(inner, iv, val)))
            }
            Expression::Cast(ty, inner) => {
                Expression::Cast(ty.clone(), Box::new(Self::subst_iv_expr(inner, iv, val)))
            }
            Expression::SizeOf(ty) => Expression::SizeOf(ty.clone()),
            Expression::SizeOfExpr(inner) => {
                Expression::SizeOfExpr(Box::new(Self::subst_iv_target(inner, iv, val)))
            }
            Expression::AlignOf(ty) => Expression::AlignOf(ty.clone()),
            Expression::Comma(items) => Expression::Comma(
                items
                    .iter()
                    .map(|i| Self::subst_iv_expr(i, iv, val))
                    .collect(),
            ),
            Expression::Parenthesized(inner) => {
                Expression::Parenthesized(Box::new(Self::subst_iv_expr(inner, iv, val)))
            }
            Expression::InitializerList(items) => Expression::InitializerList(
                items
                    .iter()
                    .map(|i| Self::subst_iv_init(i, iv, val))
                    .collect(),
            ),
            Expression::CompoundLiteral(ty, items) => Expression::CompoundLiteral(
                ty.clone(),
                items
                    .iter()
                    .map(|i| Self::subst_iv_init(i, iv, val))
                    .collect(),
            ),
        }
    }

    fn subst_iv_target(t: &lir::Expression, iv: &str, val: i64) -> lir::Expression {
        match Self::strip_parens(t) {
            lir::Expression::Variable(n) if n == iv => t.clone(),
            _ => Self::subst_iv_expr(t, iv, val),
        }
    }

    fn subst_iv_init(init: &lir::Initializer, iv: &str, val: i64) -> lir::Initializer {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Initializer::Expression(Self::subst_iv_expr(e, iv, val)),
            Initializer::List(items) => Initializer::List(
                items
                    .iter()
                    .map(|i| Self::subst_iv_init(i, iv, val))
                    .collect(),
            ),
            Initializer::Named(name, inner) => {
                Initializer::Named(name.clone(), Box::new(Self::subst_iv_init(inner, iv, val)))
            }
            Initializer::Indexed(idx, inner) => Initializer::Indexed(
                Self::subst_iv_expr(idx, iv, val),
                Box::new(Self::subst_iv_init(inner, iv, val)),
            ),
        }
    }

    /// 语句里对 `iv` 的读取替换为字面量（赋值目标保留）。
    fn subst_iv_stmt(stmt: &lir::Statement, iv: &str, val: i64) -> lir::Statement {
        use lir::Statement;
        match stmt {
            Statement::Expression(e) => Statement::Expression(Self::subst_iv_expr(e, iv, val)),
            Statement::Variable(var) => {
                let mut var = var.clone();
                var.initializer = var
                    .initializer
                    .as_ref()
                    .map(|i| Self::subst_iv_expr(i, iv, val));
                Statement::Variable(var)
            }
            Statement::If(i) => Statement::If(lir::IfStatement {
                condition: Self::subst_iv_expr(&i.condition, iv, val),
                then_branch: Box::new(Self::subst_iv_stmt(&i.then_branch, iv, val)),
                else_branch: i
                    .else_branch
                    .as_ref()
                    .map(|b| Box::new(Self::subst_iv_stmt(b, iv, val))),
            }),
            Statement::Compound(block) => Statement::Compound(lir::Block {
                statements: block
                    .statements
                    .iter()
                    .map(|s| Self::subst_iv_stmt(s, iv, val))
                    .collect(),
            }),
            Statement::Return(Some(e)) => Statement::Return(Some(Self::subst_iv_expr(e, iv, val))),
            Statement::Return(None) => Statement::Return(None),
            Statement::Break => Statement::Break,
            Statement::Continue => Statement::Continue,
            Statement::Empty => Statement::Empty,
            // 纪律检查已拒绝的形态（嵌套循环/switch/goto 等）；原样保留时
            // 运行时读取的 iv 值仍然正确，只是没有折成常量。
            other => other.clone(),
        }
    }

    fn array_call_signature(&self, name: &str) -> (Vec<bool>, bool) {
        match self.func_defs.get(name) {
            Some(f) => (
                f.parameters
                    .iter()
                    .map(|p| matches!(p.type_, lir::Type::Array(_, Some(_))))
                    .collect(),
                matches!(f.return_type, lir::Type::Array(_, Some(_))),
            ),
            None => (Vec::new(), false),
        }
    }

    /// 生成“返回定长数组”的直接调用：目标槽地址作为隐藏 sret 实参，
    /// 被调方把结果元素写回该槽。
    fn gen_array_call(
        &mut self,
        name: &str,
        args: &[lir::Expression],
        dst_offset: i32,
    ) -> NativeResult<()> {
        let nargs = args.len();
        let mut classes: Vec<ArgClass> = args
            .iter()
            .map(|a| {
                if self.expr_is_float(a) {
                    ArgClass::Sse
                } else {
                    ArgClass::Int
                }
            })
            .collect();
        classes.push(ArgClass::Int); // hidden sret pointer
        let (array_params, _) = self.array_call_signature(name);
        let is_array_arg = |i: usize| array_params.get(i).copied().unwrap_or(false);
        let all_int = classes.iter().all(|c| *c == ArgClass::Int);
        let emit_arg = |s: &mut Self, i: usize| -> NativeResult<()> {
            if i == nargs {
                emit!(
                    s,
                    lea_reg_mem(X86Register::Rax, X86Register::Rbp, -dst_offset)
                );
                Ok(())
            } else if is_array_arg(i) {
                s.gen_array_arg_address(&args[i])
            } else {
                s.gen_expr(&args[i])
            }
        };
        if all_int {
            self.emit_named_call_values(name, nargs + 1, 0, emit_arg)?;
        } else {
            self.emit_named_call_classified(name, &classes, false, emit_arg)?;
        }
        Ok(())
    }

    /// 把复合字面量逐元素写入定长数组的栈槽（`base_offset` 是数组首元素偏移）。
    fn gen_fixed_array_init(
        &mut self,
        base_offset: i32,
        elem: &lir::Type,
        init: &lir::Expression,
        skip: Option<&[bool]>,
    ) -> NativeResult<()> {
        let elem_size = self.type_size(elem);
        let slot = |i: usize| base_offset - (i * elem_size) as i32;
        let items = match init {
            lir::Expression::CompoundLiteral(_, items)
            | lir::Expression::InitializerList(items) => items,
            // 整体复制 `b = a`：值语义，逐元素拷贝（按元素宽度读写）。
            lir::Expression::Variable(src)
                if matches!(
                    self.local_and_param_types.get(src),
                    Some(lir::Type::Array(_, Some(_)))
                ) =>
            {
                let (src_offset, len) = match (
                    self.local_offsets.get(src).copied(),
                    self.local_and_param_types.get(src),
                ) {
                    (Some(off), Some(lir::Type::Array(_, Some(n)))) => (off, *n as i32),
                    _ => return Ok(()),
                };
                for i in 0..len {
                    let soff = src_offset - i * elem_size as i32;
                    emit!(self, lea_reg_mem(X86Register::Rax, X86Register::Rbp, -soff));
                    self.emit_sized_load(Some(elem), elem_size);
                    emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                    let doff = slot(i as usize);
                    emit!(self, lea_reg_mem(X86Register::Rax, X86Register::Rbp, -doff));
                    self.emit_sized_store(elem_size);
                }
                return Ok(());
            }
            other => {
                self.gen_expr(other)?;
                emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                emit!(
                    self,
                    lea_reg_mem(X86Register::Rax, X86Register::Rbp, -base_offset)
                );
                self.emit_sized_store(elem_size);
                return Ok(());
            }
        };
        for (i, item) in items.iter().enumerate() {
            if skip.is_some_and(|s| s.get(i).copied().unwrap_or(false)) {
                continue;
            }
            let lir::Initializer::Expression(e) = item else {
                continue;
            };
            let off = slot(i);
            if elem_size == 8 {
                // 元素由 rax 直接写入帧槽（值已在 rax），省去 lea+中转寄存器。
                self.gen_expr(e)?;
                emit!(self, mov_mem_reg(X86Register::Rbp, -off, X86Register::Rax));
                continue;
            }
            self.gen_expr(e)?;
            emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
            emit!(self, lea_reg_mem(X86Register::Rax, X86Register::Rbp, -off));
            self.emit_sized_store(elem_size);
        }
        Ok(())
    }

    /// 函数体是否写入（赋值或下标写）指定变量。
    fn block_writes_variable(block: &lir::Block, name: &str) -> bool {
        block
            .statements
            .iter()
            .any(|s| Self::stmt_writes_variable(s, name))
    }

    fn stmt_writes_variable(stmt: &lir::Statement, name: &str) -> bool {
        use lir::Statement;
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

    fn expr_writes_variable(e: &lir::Expression, name: &str) -> bool {
        use lir::Expression;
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

    fn assigns_variable(target: &lir::Expression, name: &str) -> bool {
        use lir::Expression;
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

    /// 表达式任何位置（含赋值目标、取地址操作数）是否出现变量 `name`。
    fn expr_contains_var(e: &lir::Expression, name: &str) -> bool {
        use lir::Expression;
        match e {
            Expression::Literal(_)
            | Expression::SizeOf(_)
            | Expression::AlignOf(_)
            | Expression::SizeOfExpr(_) => false,
            Expression::Variable(n) => n == name,
            Expression::Unary(_, inner)
            | Expression::Cast(_, inner)
            | Expression::Parenthesized(inner)
            | Expression::Dereference(inner)
            | Expression::AddressOf(inner) => Self::expr_contains_var(inner, name),
            Expression::Binary(_, a, b) => {
                Self::expr_contains_var(a, name) || Self::expr_contains_var(b, name)
            }
            Expression::Ternary(a, b, c) => {
                Self::expr_contains_var(a, name)
                    || Self::expr_contains_var(b, name)
                    || Self::expr_contains_var(c, name)
            }
            Expression::Assign(t, v) | Expression::AssignOp(_, t, v) => {
                Self::expr_contains_var(t, name) || Self::expr_contains_var(v, name)
            }
            Expression::Call(f, args) => {
                Self::expr_contains_var(f, name)
                    || args.iter().any(|a| Self::expr_contains_var(a, name))
            }
            Expression::Index(a, i) => {
                Self::expr_contains_var(a, name) || Self::expr_contains_var(i, name)
            }
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::expr_contains_var(o, name)
            }
            Expression::Comma(items) => items.iter().any(|i| Self::expr_contains_var(i, name)),
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => items
                .iter()
                .any(|i| Self::initializer_contains_var(i, name)),
        }
    }

    fn initializer_contains_var(init: &lir::Initializer, name: &str) -> bool {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::expr_contains_var(e, name),
            Initializer::List(items) => items
                .iter()
                .any(|i| Self::initializer_contains_var(i, name)),
            Initializer::Named(_, inner) => Self::initializer_contains_var(inner, name),
            Initializer::Indexed(idx, inner) => {
                Self::expr_contains_var(idx, name) || Self::initializer_contains_var(inner, name)
            }
        }
    }

    /// 表达式是否写入 `name` 本身或取其地址（内联形参别名到调用者局部后，
    /// 这类操作会作用到调用者的变量上，破坏按值传参语义）。
    fn expr_param_unsafe(e: &lir::Expression, name: &str) -> bool {
        use lir::Expression;
        match e {
            Expression::Assign(t, v) | Expression::AssignOp(_, t, v) => {
                Self::assign_target_writes_var(t, name) || Self::expr_param_unsafe(v, name)
            }
            Expression::AddressOf(inner) => Self::expr_contains_var(inner, name),
            Expression::Unary(op, inner) => {
                (matches!(
                    op,
                    lir::UnaryOp::PreIncrement
                        | lir::UnaryOp::PreDecrement
                        | lir::UnaryOp::PostIncrement
                        | lir::UnaryOp::PostDecrement
                ) && Self::assign_target_writes_var(inner, name))
                    || Self::expr_param_unsafe(inner, name)
            }
            Expression::Binary(_, a, b) => {
                Self::expr_param_unsafe(a, name) || Self::expr_param_unsafe(b, name)
            }
            Expression::Ternary(a, b, c) => {
                Self::expr_param_unsafe(a, name)
                    || Self::expr_param_unsafe(b, name)
                    || Self::expr_param_unsafe(c, name)
            }
            Expression::Call(f, args) => {
                Self::expr_param_unsafe(f, name)
                    || args.iter().any(|a| Self::expr_param_unsafe(a, name))
            }
            Expression::Index(a, i) => {
                Self::expr_param_unsafe(a, name) || Self::expr_param_unsafe(i, name)
            }
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::expr_param_unsafe(o, name)
            }
            Expression::Comma(items) => items.iter().any(|i| Self::expr_param_unsafe(i, name)),
            Expression::Cast(_, inner)
            | Expression::Parenthesized(inner)
            | Expression::Dereference(inner)
            | Expression::SizeOfExpr(inner) => Self::expr_param_unsafe(inner, name),
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => items
                .iter()
                .any(|i| Self::initializer_param_unsafe(i, name)),
            _ => false,
        }
    }

    /// 赋值目标是否写入 `name` 本身（而不是通过它的值所指向的内存）。
    /// `p->field = v` / `p[i] = v` / `*p = v` 在 `p` 是形参时写到形参指向
    /// 的对象，与按值传参语义一致；只有直接写变量或对其取地址才破坏别名。
    fn assign_target_writes_var(t: &lir::Expression, name: &str) -> bool {
        use lir::Expression;
        match t {
            Expression::Variable(n) => n == name,
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::expr_param_unsafe(o, name)
            }
            Expression::Index(a, i) => {
                Self::expr_param_unsafe(a, name) || Self::expr_param_unsafe(i, name)
            }
            Expression::Dereference(p) => Self::expr_param_unsafe(p, name),
            Expression::Comma(items) => items
                .iter()
                .any(|i| Self::assign_target_writes_var(i, name)),
            Expression::Parenthesized(inner) => Self::assign_target_writes_var(inner, name),
            _ => Self::expr_contains_var(t, name),
        }
    }

    fn initializer_param_unsafe(init: &lir::Initializer, name: &str) -> bool {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::expr_param_unsafe(e, name),
            Initializer::List(items) => items
                .iter()
                .any(|i| Self::initializer_param_unsafe(i, name)),
            Initializer::Named(_, inner) => Self::initializer_param_unsafe(inner, name),
            Initializer::Indexed(idx, inner) => {
                Self::expr_param_unsafe(idx, name) || Self::initializer_param_unsafe(inner, name)
            }
        }
    }

    fn stmt_param_unsafe(stmt: &lir::Statement, name: &str) -> bool {
        use lir::Statement;
        match stmt {
            Statement::Expression(e) => Self::expr_param_unsafe(e, name),
            // 同名局部声明（遮蔽）与形参重名时，别名字形有歧义，按不安全处理。
            Statement::Variable(v) => {
                v.name == name
                    || v.initializer
                        .as_ref()
                        .is_some_and(|i| Self::expr_param_unsafe(i, name))
            }
            Statement::Return(Some(e)) => Self::expr_param_unsafe(e, name),
            Statement::Return(None) => false,
            Statement::If(i) => {
                Self::expr_param_unsafe(&i.condition, name)
                    || Self::stmt_param_unsafe(&i.then_branch, name)
                    || i.else_branch
                        .as_ref()
                        .is_some_and(|b| Self::stmt_param_unsafe(b, name))
            }
            Statement::While(w) => {
                Self::expr_param_unsafe(&w.condition, name)
                    || Self::stmt_param_unsafe(&w.body, name)
            }
            Statement::DoWhile(d) => {
                Self::stmt_param_unsafe(&d.body, name)
                    || Self::expr_param_unsafe(&d.condition, name)
            }
            Statement::For(f) => {
                f.initializer
                    .as_ref()
                    .is_some_and(|s| Self::stmt_param_unsafe(s, name))
                    || f.condition
                        .as_ref()
                        .is_some_and(|e| Self::expr_param_unsafe(e, name))
                    || f.increment
                        .as_ref()
                        .is_some_and(|e| Self::expr_param_unsafe(e, name))
                    || Self::stmt_param_unsafe(&f.body, name)
            }
            Statement::Switch(sw) => {
                Self::expr_param_unsafe(&sw.expression, name)
                    || sw.cases.iter().any(|c| {
                        Self::expr_param_unsafe(&c.value, name)
                            || Self::stmt_param_unsafe(&c.body, name)
                    })
                    || sw
                        .default
                        .as_ref()
                        .is_some_and(|d| Self::stmt_param_unsafe(d, name))
            }
            Statement::Compound(b) => Self::block_param_unsafe(b, name),
            Statement::Match(m) => {
                Self::expr_param_unsafe(&m.scrutinee, name)
                    || m.cases.iter().any(|c| {
                        c.guard
                            .as_ref()
                            .is_some_and(|g| Self::expr_param_unsafe(g, name))
                            || Self::block_param_unsafe(&c.body, name)
                    })
            }
            Statement::Try(t) => {
                Self::block_param_unsafe(&t.body, name)
                    || t.catch_clauses
                        .iter()
                        .any(|c| Self::block_param_unsafe(&c.body, name))
                    || t.finally_block
                        .as_ref()
                        .is_some_and(|b| Self::block_param_unsafe(b, name))
            }
            _ => false,
        }
    }

    fn block_param_unsafe(block: &lir::Block, name: &str) -> bool {
        block
            .statements
            .iter()
            .any(|s| Self::stmt_param_unsafe(s, name))
    }

    fn store_local(&mut self, offset: i32, src: X86Register) {
        emit!(self, mov_mem_reg(X86Register::Rbp, -offset, src));
    }

    fn load_local(&mut self, dest: X86Register, offset: i32) {
        emit!(self, mov_reg_mem(dest, X86Register::Rbp, -offset));
    }

    /// 压入一个临时值（跟踪栈深度，供 call 对齐）
    fn push(&mut self, reg: X86Register) {
        emit!(self, push_reg(reg));
        self.stack_depth += 1;
    }

    /// 弹出一个临时值
    fn pop(&mut self, reg: X86Register) {
        emit!(self, pop_reg(reg));
        self.stack_depth -= 1;
    }

    // ========================================================================
    // 函数
    // ========================================================================

    fn gen_function(&mut self, func: &lir::Function) -> NativeResult<()> {
        // 函数入口按 64 字节对齐：热循环在函数内的相对偏移固定时，其所在
        // 缓存行/取指周期不再随前面函数的微小尺寸变化而漂移；也给分支
        // 目标一个整齐的位置。填充字节不会被任何路径执行。
        while !self.text.len().is_multiple_of(64) {
            self.text.push(0x90);
        }
        let start = self.text.len() as u64;
        self.func_offsets.insert(func.name.clone(), start);

        self.local_offsets.clear();
        self.stack_size = 0;
        self.stack_depth = 0;
        self.current_function = func.name.clone();
        self.inline_returns.clear();
        self.current_ret_float = matches!(
            Self::peel_qualified_ty(&func.return_type),
            lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
        );
        self.local_and_param_types.clear();
        self.loop_labels.clear();
        // 标签是函数局部的：清空，避免跨函数同名（如 "bb0"）冲突
        self.labels.clear();
        self.jump_fixups.clear();

        for p in &func.parameters {
            self.local_and_param_types
                .insert(p.name.clone(), p.type_.clone());
        }
        for stmt in &func.body.statements {
            Self::collect_var_types_stmt(stmt, &mut self.local_and_param_types);
        }
        // 定长数组逃逸分析：整个函数内取过地址（或按数组实参传递）的数组
        // 可能被别处通过指针读取，死初始化消除对这些名字一律放弃。
        self.addr_taken_arrays.clear();
        Self::collect_array_escapes(
            &func.body,
            &self.local_and_param_types,
            &mut self.addr_taken_arrays,
        );

        // Drop temporaries that are declared without an initializer and never
        // read: they would otherwise each cost a stack slot plus a zero-fill
        // store in the prologue. This is the same pruning the statement
        // inliner applies, now applied to every function body.
        let mut pruned_body = func.body.clone();
        Self::prune_unread_declarations(&mut pruned_body);

        // 读取次数预扫描：打包的相邻两道更新会吸收临时量的定义，只有
        // “全局恰好读一次”（即只被那条已吸收的语句读取）的临时量才能
        // 跳过写回；否则其它位置的读者会看到旧值。
        self.var_read_counts.clear();
        Self::count_reads_block(&pruned_body, &mut self.var_read_counts);

        // 热局部提升：分析使用频次与活跃区间，把热标量放进 callee-saved
        // 寄存器池（GPR 5–7 个、XMM 12 个）；原值保存在独立帧槽中，
        // 入口保存、每次 return 前恢复。
        let module_funcs: Vec<lir::Function> = self.func_defs.values().cloned().collect();
        let facts = crate::list_view::function_facts(func, &module_funcs);
        let field_aliases = crate::list_view::field_aliases_of(func, &facts.0);
        // 预扫描：函数里存在可提升列表的循环时才启用 rsi/rdi 池，避免给
        // 没有循环的小函数增加入口/尾声保存开销。
        self.use_hoist_pool = self.is_windows()
            && Self::loop_may_hoist(&func.body, &field_aliases, &self.defined_fn_names, &facts);
        self.hoist_regs_active = 0;
        self.hoist_pool_saves.clear();
        self.hoist_field_aliases = field_aliases;
        self.hoist_facts = Some(facts);
        self.hoisted.clear();
        self.inline_base_aliases.clear();
        self.inline_field_temps.clear();
        let (promoted, promoted_xmm, scratch_limit) = self.plan_promotion(func);
        self.promoted = promoted;
        self.promoted_xmm = promoted_xmm;
        self.float_scratch_limit = scratch_limit;
        self.promoted_saves.clear();
        self.promoted_xmm_saves.clear();
        // 内联点寄存器预留：体内有对用户函数（非自身）的调用时，把函数级
        // 提升未占用的 callee-saved GPR 在序言保存。内联点借用它们时无需
        // 逐点存/取；被函数级提升或外层内联点占用的寄存器仍逐点备份。
        self.inline_reserve_gprs.clear();
        self.inline_reserve_xmm.clear();
        let calls_user_fn =
            |name: &str| name != self.current_function && self.func_defs.contains_key(name);
        let reserve_needed = Self::block_calls_matching(&pruned_body, &calls_user_fn);
        if reserve_needed {
            for reg in self.promotion_gpr_pool() {
                if !self.promoted.values().any(|r| *r == reg) {
                    self.inline_reserve_gprs.push(reg);
                }
            }
            // 浮点侧同理：函数级提升未占用的内联点 XMM 家预先保存一次，
            // 内联体在循环里反复执行时不再逐次备份这些寄存器。
            let (base, count): (u8, usize) = if self.is_windows() { (6, 10) } else { (12, 4) };
            for k in 0..count as u8 {
                let home = base + k;
                if !self.promoted_xmm.values().any(|h| *h == home) {
                    self.inline_reserve_xmm.push(home);
                }
            }
        }

        // 序言
        emit!(self, push_reg(X86Register::Rbp));
        emit!(self, mov_reg_reg(X86Register::Rbp, X86Register::Rsp));
        emit!(self, sub_reg_imm32(X86Register::Rsp, 0));
        let frame_patch = self.text.len() - 4;

        // 参数落栈：System V 按类别使用寄存器，Windows x64 按参数位置使用
        // 寄存器（第 5 个及之后的参数由调用者放在栈上）。所有寄存器参数先
        // 复制到本地槽，函数体只通过 [rbp-offset] 访问参数。
        let nparams = func.parameters.len();
        self.stack_size = nparams * 8;
        let win64 = self.is_windows();
        let mut gi = 0usize;
        let mut si = 0usize;
        let mut stack_args = 0usize;
        for (i, param) in func.parameters.iter().enumerate() {
            let offset = ((i + 1) * 8) as i32;
            self.local_offsets.insert(param.name.clone(), offset);
            let is_float = matches!(
                Self::peel_qualified_ty(&param.type_),
                lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
            );
            let in_register = if win64 {
                i < ARG_REGS_WIN64.len()
            } else if is_float {
                si < SSE_ARG_REGS.len()
            } else {
                gi < ARG_REGS_SYSV.len()
            };
            if in_register {
                if is_float {
                    let xmm = if win64 { i as u8 } else { SSE_ARG_REGS[si] };
                    emit!(self, movq_gpr_xmm(X86Register::Rax, xmm));
                    self.store_local(offset, X86Register::Rax);
                } else {
                    let reg = if win64 {
                        ARG_REGS_WIN64[i]
                    } else {
                        ARG_REGS_SYSV[gi]
                    };
                    self.store_local(offset, reg);
                }
            } else {
                // 栈参数：SysV 位于返回地址之上；Win64 与返回地址之间还有
                // 调用者预留的 32 字节 shadow space，因此从 [rbp+48] 起。
                let src = if win64 {
                    48 + 8 * stack_args as i32
                } else {
                    16 + 8 * stack_args as i32
                };
                emit!(self, mov_reg_mem(X86Register::Rax, X86Register::Rbp, src));
                self.store_local(offset, X86Register::Rax);
                stack_args += 1;
            }
            if is_float {
                si += 1;
            } else {
                gi += 1;
            }
        }

        // ── 定长数组 ABI ────────────────────────────────────────────────
        // 形参槽存放指向元素的指针；返回值经隐藏 sret 指针写回调用方。
        self.array_params.clear();
        for p in &func.parameters {
            if matches!(p.type_, lir::Type::Array(_, Some(_))) {
                self.array_params.insert(p.name.clone());
            }
        }
        self.current_fn_returns_array = matches!(func.return_type, lir::Type::Array(_, Some(_)));
        self.array_ret_shape = match &func.return_type {
            lir::Type::Array(e, Some(n)) => Some(((**e).clone(), *n as usize)),
            _ => None,
        };
        self.array_ret_slot = None;
        if self.current_fn_returns_array {
            let offset = ((nparams + 1) * 8) as i32;
            if (offset as usize) > self.stack_size {
                self.stack_size = offset as usize;
            }
            if win64 {
                if nparams < ARG_REGS_WIN64.len() {
                    self.store_local(offset, ARG_REGS_WIN64[nparams]);
                } else {
                    let src = 48 + 8 * (nparams - ARG_REGS_WIN64.len()) as i32;
                    emit!(self, mov_reg_mem(X86Register::Rax, X86Register::Rbp, src));
                    self.store_local(offset, X86Register::Rax);
                }
            } else if gi < ARG_REGS_SYSV.len() {
                self.store_local(offset, ARG_REGS_SYSV[gi]);
            } else {
                let src = 16 + 8 * stack_args as i32;
                emit!(self, mov_reg_mem(X86Register::Rax, X86Register::Rbp, src));
                self.store_local(offset, X86Register::Rax);
            }
            self.array_ret_slot = Some(offset);
        }

        // 被调方修改的数组形参：复制到自己的帧槽（值语义）。
        for param in &func.parameters {
            let (elem, n) = match &param.type_ {
                lir::Type::Array(e, Some(n)) => ((**e).clone(), *n as usize),
                _ => continue,
            };
            let esize = self.type_size(&elem);
            if esize != 8 {
                return Err(NativeError::Unimplemented(
                    "定长数组跨函数传递暂只支持 8 字节元素".to_string(),
                ));
            }
            if !Self::block_writes_variable(&func.body, &param.name) {
                continue;
            }
            let size = esize * n;
            self.stack_size += size;
            let copy_off = self.stack_size as i32;
            let Some(&param_off) = self.local_offsets.get(&param.name) else {
                continue;
            };
            self.load_local(X86Register::Rdx, param_off);
            for k in 0..n {
                let disp = (k * esize) as i32;
                emit!(self, mov_reg_mem(X86Register::Rax, X86Register::Rdx, disp));
                emit!(
                    self,
                    mov_mem_reg(X86Register::Rbp, -copy_off + disp, X86Register::Rax)
                );
            }
            emit!(
                self,
                lea_reg_mem(X86Register::Rax, X86Register::Rbp, -copy_off)
            );
            self.store_local(param_off, X86Register::Rax);
        }

        // 提升寄存器原值保存槽（帧内，不影响调用对齐）。
        let mut used_regs: Vec<X86Register> = Vec::new();
        for reg in self.promotion_gpr_pool() {
            if self.promoted.values().any(|r| *r == reg) || self.inline_reserve_gprs.contains(&reg)
            {
                used_regs.push(reg);
            }
        }
        for reg in used_regs {
            self.stack_size += 8;
            let off = self.stack_size as i32;
            self.store_local(off, reg);
            self.promoted_saves.push((reg, off));
        }
        // 被提升的参数：从落栈槽装入寄存器。
        for p in &func.parameters {
            if let Some(reg) = self.promoted.get(&p.name).copied() {
                if let Some(&off) = self.local_offsets.get(&p.name) {
                    self.load_local(reg, off);
                }
            }
            if let Some(&home) = self.promoted_xmm.get(&p.name) {
                if let Some(&off) = self.local_offsets.get(&p.name) {
                    emit!(self, movsd_xmm_mem(home, X86Register::Rbp, -off));
                }
            }
        }

        // 被调方保存的 XMM 提升寄存器：入口保存原值，尾声恢复。Win64 的
        // xmm6..15 由被调方保存；易失的 xmm4/5（自适应扩池时）以及 SysV
        // 的 xmm12..15 无需在此保存——调用点存/取已保护它们。
        let volatile_xmm: &[u8] = if self.is_windows() {
            &[4, 5]
        } else {
            &[12, 13, 14, 15]
        };
        let mut used_xmm: Vec<u8> = self.promoted_xmm.values().copied().collect();
        used_xmm.sort_unstable();
        used_xmm.dedup();
        for home in used_xmm {
            if volatile_xmm.contains(&home) {
                continue;
            }
            self.stack_size += 8;
            let off = self.stack_size as i32;
            emit!(self, movsd_mem_xmm(X86Register::Rbp, -off, home));
            self.promoted_xmm_saves.push((home, off));
        }
        // 内联点预留家：与函数级提升无关，内联体反复执行时不再逐次备份。
        for home in self.inline_reserve_xmm.clone() {
            self.stack_size += 8;
            let off = self.stack_size as i32;
            emit!(self, movsd_mem_xmm(X86Register::Rbp, -off, home));
            self.promoted_xmm_saves.push((home, off));
        }

        // 易失浮点提升家：调用者保存规则会在每次 call 时破坏它们。为实际
        // 用到的家分配专用溢出槽，emit_call_named / 间接调用在 call 前后
        // 存/取；冷路径的调用只在真正执行时才付这份代价。
        self.call_saved_xmm.clear();
        for &home in volatile_xmm {
            if self.promoted_xmm.values().any(|h| *h == home) {
                self.stack_size += 8;
                let off = self.stack_size as i32;
                self.call_saved_xmm.push((home, off));
            }
        }

        // rsi/rdi 池：保存原值，尾声恢复（Microsoft x64 要求被调方保存）。
        if self.use_hoist_pool {
            for reg in HOIST_POOL {
                self.stack_size += 8;
                let off = self.stack_size as i32;
                self.store_local(off, reg);
                self.hoist_pool_saves.push((reg, off));
            }
        }

        // 函数体
        self.gen_block(&pruned_body)?;

        // 兜底尾声（落空时）
        self.gen_epilogue();

        // 函数内跳转回填（标签局部）
        self.resolve_jumps()?;

        // 回填栈帧大小（16 字节对齐）
        let frame = round_up(self.stack_size, 16) as i32;
        self.write_i32(frame_patch, frame);

        let size = self.text.len() as u64 - start;
        self.func_syms.push(FuncSym {
            name: func.name.clone(),
            offset: start,
            size,
        });
        Ok(())
    }

    fn gen_epilogue(&mut self) {
        // 恢复调用者保存的 callee-saved 寄存器。
        let saves = self.promoted_saves.clone();
        for (reg, off) in saves {
            emit!(self, mov_reg_mem(reg, X86Register::Rbp, -off));
        }
        let hoist_saves = self.hoist_pool_saves.clone();
        for (reg, off) in hoist_saves {
            emit!(self, mov_reg_mem(reg, X86Register::Rbp, -off));
        }
        let xsaves = self.promoted_xmm_saves.clone();
        for (home, off) in xsaves {
            emit!(self, movsd_xmm_mem(home, X86Register::Rbp, -off));
        }
        emit!(self, mov_reg_reg(X86Register::Rsp, X86Register::Rbp));
        emit!(self, pop_reg(X86Register::Rbp));
        emit!(self, ret());
    }

    /// Before emitting a loop body, prove which list locals are statically a
    /// single `x_list_new_kind(<kind>)` construction that never grows. For
    /// those, `tag == X_LIST` and the element kind hold at every access, so the
    /// list fast path can skip both checks (bounds are kept).
    ///
    /// The element array pointer of each proven list is resolved once here and
    /// spilled to a dedicated frame slot, so each access inside the loop is a
    /// single indexed load/store instead of re-reading
    /// `XValue -> XList* -> data` every time. The pointer stays valid because
    /// the proof requires that the list never grows or escapes in the body.
    fn begin_loop_hoist(
        &mut self,
        body: &lir::Statement,
        outer: &HashMap<String, HoistedFact>,
    ) -> NativeResult<()> {
        self.hoisted.clear();
        let Some((writes, constructions, aliases)) = self.hoist_facts.clone() else {
            return Ok(());
        };
        let defined = self.defined_fn_names.clone();
        let lists = crate::list_view::scan_loop(
            &self.hoist_field_aliases.clone(),
            body,
            &defined,
            &writes,
            &constructions,
            &aliases,
            Some(&self.func_defs),
        );
        if !lists.is_empty() {
            log::debug!(
                "native: loop hoist in {}: {:?}",
                self.current_function,
                lists
                    .iter()
                    .map(|l| (l.name.as_str(), l.kind.code()))
                    .collect::<Vec<_>>()
            );
        }
        let hoisted_any = !lists.is_empty();
        // 池寄存器优先给最内层循环：含嵌套循环的外层循环若占用寄存器，
        // 内层热循环反而无寄存器可用。外层循环继续用帧槽（其直接访问通常
        // 很少），内层循环从下标 0 开始分配。
        let nested_loop = Self::contains_loop(body);
        // 内层真正的热循环（可能由语句级内联展开进来）优先使用池寄存器：
        // 外层循环已占用时先把寄存器原值存入帧槽，本循环退出后恢复。
        let wants_pool = self.use_hoist_pool && !nested_loop && !lists.is_empty();
        if wants_pool && self.hoist_regs_active > 0 {
            let active = self.hoist_regs_active.min(HOIST_POOL.len());
            for &reg in &HOIST_POOL[..active] {
                self.stack_size += 8;
                let off = self.stack_size as i32;
                self.store_local(off, reg);
                self.hoist_spills.push((reg, off));
            }
            self.hoist_regs_active = 0;
        }
        // scan_loop 已按循环体内访问次数降序返回：池寄存器优先分给最热的
        // 接收者（复读数据指针最多的那个），其余接收者的 data 指针进帧槽。
        for l in lists {
            // 外层循环已提升同一句柄时直接继承其结果：外层证明覆盖整个
            // 外层循环体（含本循环），data/len 帧槽里的值在本循环内仍然
            // 有效，省去重新解析 XValue -> XList* -> data/len 的链式装载。
            // 只继承帧槽形式（外层若持有池寄存器，说明外层没有嵌套循环，
            // 不会出现这种局面；保守跳过）。
            if let Some(f) = outer.get(&l.name).filter(|f| {
                f.kind == l.kind.code() && f.data_reg.is_none() && f.data_slot.is_some()
            }) {
                let data_reg = if self.use_hoist_pool
                    && !nested_loop
                    && self.hoist_regs_active < HOIST_POOL.len()
                {
                    let reg = HOIST_POOL[self.hoist_regs_active];
                    self.hoist_regs_active += 1;
                    self.load_local(reg, f.data_slot.expect("inherited data slot"));
                    Some(reg)
                } else {
                    None
                };
                self.hoisted.insert(
                    l.name.clone(),
                    HoistedFact {
                        kind: l.kind.code(),
                        data_slot: if data_reg.is_none() {
                            f.data_slot
                        } else {
                            None
                        },
                        len_slot: f.len_slot,
                        data_reg,
                        receiver: f.receiver.clone(),
                    },
                );
                continue;
            }
            // Resolve the handle (register-cached or frame slot), then its
            // payload (XList*), length and data pointer. The length stays in a
            // frame slot; the data pointer goes to a pool register when one is
            // free, otherwise to a frame slot.
            let handle = match &l.receiver {
                Some(r) => r.clone(),
                None => lir::Expression::Variable(l.name.clone()),
            };
            if !self.emit_leaf_to_reg(&handle, X86Register::Rax)? {
                continue;
            }
            let data_reg =
                if self.use_hoist_pool && !nested_loop && self.hoist_regs_active < HOIST_POOL.len()
                {
                    let reg = HOIST_POOL[self.hoist_regs_active];
                    self.hoist_regs_active += 1;
                    Some(reg)
                } else {
                    None
                };
            // 句柄 -> payload（XList*）-> len/data 的字段偏移来自 `x-abi`。
            let payload_off = self.runtime.value_payload as i32;
            let len_off = self.runtime.list_len as i32;
            let data_off = self.runtime.list_data as i32;
            emit!(
                self,
                mov_reg_mem(X86Register::Rax, X86Register::Rax, payload_off)
            );
            emit!(
                self,
                mov_reg_mem(X86Register::Rdx, X86Register::Rax, len_off)
            );
            self.stack_size += 8;
            let len_slot = self.stack_size as i32;
            self.store_local(len_slot, X86Register::Rdx);
            let data_slot = match data_reg {
                Some(reg) => {
                    emit!(self, mov_reg_mem(reg, X86Register::Rax, data_off));
                    None
                }
                None => {
                    emit!(
                        self,
                        mov_reg_mem(X86Register::Rax, X86Register::Rax, data_off)
                    );
                    self.stack_size += 8;
                    let slot = self.stack_size as i32;
                    self.store_local(slot, X86Register::Rax);
                    Some(slot)
                }
            };
            self.hoisted.insert(
                l.name.clone(),
                HoistedFact {
                    kind: l.kind.code(),
                    data_slot,
                    len_slot,
                    data_reg,
                    receiver: l.receiver.clone(),
                },
            );
        }
        // 入口的句柄/长度/数据指针装载会改写 rax（及其上的候选值）；
        // 循环条件不能复用上一条语句留在 rax 里的局部量。
        if hoisted_any {
            self.rax_holds = None;
            self.rax_pending = None;
        }
        Ok(())
    }

    /// 预扫描函数体：是否有任一循环能提升列表（从而需要 rsi/rdi 池）。
    #[allow(
        clippy::type_complexity,
        reason = "three parallel maps form one hoist fact set"
    )]
    fn loop_may_hoist(
        body: &lir::Block,
        field_aliases: &HashMap<String, String>,
        defined: &HashSet<String>,
        facts: &(
            HashMap<String, usize>,
            HashMap<String, i64>,
            HashMap<String, String>,
        ),
    ) -> bool {
        type Facts = (
            HashMap<String, usize>,
            HashMap<String, i64>,
            HashMap<String, String>,
        );
        fn block_has(
            block: &lir::Block,
            field_aliases: &HashMap<String, String>,
            defined: &HashSet<String>,
            facts: &Facts,
        ) -> bool {
            block
                .statements
                .iter()
                .any(|s| stmt_has(s, field_aliases, defined, facts))
        }
        fn stmt_has(
            stmt: &lir::Statement,
            field_aliases: &HashMap<String, String>,
            defined: &HashSet<String>,
            facts: &Facts,
        ) -> bool {
            use lir::Statement;
            match stmt {
                Statement::While(w) => {
                    !crate::list_view::scan_loop(
                        field_aliases,
                        &w.body,
                        defined,
                        &facts.0,
                        &facts.1,
                        &facts.2,
                        None,
                    )
                    .is_empty()
                        || stmt_has(&w.body, field_aliases, defined, facts)
                }
                Statement::DoWhile(w) => stmt_has(&w.body, field_aliases, defined, facts),
                Statement::For(f) => stmt_has(&f.body, field_aliases, defined, facts),
                Statement::If(i) => {
                    stmt_has(&i.then_branch, field_aliases, defined, facts)
                        || i.else_branch
                            .as_ref()
                            .is_some_and(|e| stmt_has(e, field_aliases, defined, facts))
                }
                Statement::Switch(s) => {
                    s.cases
                        .iter()
                        .any(|c| stmt_has(&c.body, field_aliases, defined, facts))
                        || s.default
                            .as_ref()
                            .is_some_and(|d| stmt_has(d, field_aliases, defined, facts))
                }
                Statement::Match(m) => m
                    .cases
                    .iter()
                    .any(|c| block_has(&c.body, field_aliases, defined, facts)),
                Statement::Try(t) => {
                    block_has(&t.body, field_aliases, defined, facts)
                        || t.catch_clauses
                            .iter()
                            .any(|c| block_has(&c.body, field_aliases, defined, facts))
                        || t.finally_block
                            .as_ref()
                            .is_some_and(|f| block_has(f, field_aliases, defined, facts))
                }
                Statement::Compound(b) => block_has(b, field_aliases, defined, facts),
                _ => false,
            }
        }
        block_has(body, field_aliases, defined, facts)
    }

    /// 语句内部是否还包含循环（用于把寄存器池留给最内层循环）。
    fn contains_loop(body: &lir::Statement) -> bool {
        use lir::Statement;
        fn block_walk(b: &lir::Block) -> bool {
            b.statements.iter().any(walk)
        }
        fn walk(stmt: &Statement) -> bool {
            match stmt {
                Statement::While(_) | Statement::DoWhile(_) | Statement::For(_) => true,
                Statement::If(i) => {
                    walk(&i.then_branch) || i.else_branch.as_ref().is_some_and(|e| walk(e))
                }
                Statement::Switch(s) => {
                    s.cases.iter().any(|c| walk(&c.body))
                        || s.default.as_ref().is_some_and(|d| walk(d))
                }
                Statement::Match(m) => m.cases.iter().any(|c| block_walk(&c.body)),
                Statement::Try(t) => {
                    block_walk(&t.body)
                        || t.catch_clauses.iter().any(|c| block_walk(&c.body))
                        || t.finally_block.as_ref().is_some_and(|f| block_walk(f))
                }
                Statement::Compound(b) => block_walk(b),
                _ => false,
            }
        }
        walk(body)
    }

    /// 函数体内是否有满足 `pred` 的用户函数调用。用于决定是否在序言里
    /// 预留 callee-saved 寄存器给内联点使用；保守扫描整棵语句/表达式树。
    fn block_calls_matching(block: &lir::Block, pred: &dyn Fn(&str) -> bool) -> bool {
        block
            .statements
            .iter()
            .any(|s| Self::stmt_calls_matching(s, pred))
    }

    fn stmt_calls_matching(stmt: &lir::Statement, pred: &dyn Fn(&str) -> bool) -> bool {
        use lir::Statement;
        match stmt {
            Statement::Expression(e) | Statement::Return(Some(e)) => {
                Self::expr_calls_matching(e, pred)
            }
            Statement::Variable(v) => v
                .initializer
                .as_ref()
                .is_some_and(|e| Self::expr_calls_matching(e, pred)),
            Statement::If(i) => {
                Self::expr_calls_matching(&i.condition, pred)
                    || Self::stmt_calls_matching(&i.then_branch, pred)
                    || i.else_branch
                        .as_ref()
                        .is_some_and(|s| Self::stmt_calls_matching(s, pred))
            }
            Statement::While(w) => {
                Self::expr_calls_matching(&w.condition, pred)
                    || Self::stmt_calls_matching(&w.body, pred)
            }
            Statement::DoWhile(d) => {
                Self::expr_calls_matching(&d.condition, pred)
                    || Self::stmt_calls_matching(&d.body, pred)
            }
            Statement::For(f) => {
                f.initializer
                    .as_ref()
                    .is_some_and(|s| Self::stmt_calls_matching(s, pred))
                    || f.condition
                        .as_ref()
                        .is_some_and(|e| Self::expr_calls_matching(e, pred))
                    || f.increment
                        .as_ref()
                        .is_some_and(|e| Self::expr_calls_matching(e, pred))
                    || Self::stmt_calls_matching(&f.body, pred)
            }
            Statement::Switch(s) => {
                Self::expr_calls_matching(&s.expression, pred)
                    || s.cases.iter().any(|c| {
                        Self::expr_calls_matching(&c.value, pred)
                            || Self::stmt_calls_matching(&c.body, pred)
                    })
                    || s.default
                        .as_ref()
                        .is_some_and(|d| Self::stmt_calls_matching(d, pred))
            }
            Statement::Match(m) => {
                Self::expr_calls_matching(&m.scrutinee, pred)
                    || m.cases.iter().any(|c| {
                        c.guard
                            .as_ref()
                            .is_some_and(|g| Self::expr_calls_matching(g, pred))
                            || Self::block_calls_matching(&c.body, pred)
                    })
            }
            Statement::Try(t) => {
                Self::block_calls_matching(&t.body, pred)
                    || t.catch_clauses
                        .iter()
                        .any(|c| Self::block_calls_matching(&c.body, pred))
                    || t.finally_block
                        .as_ref()
                        .is_some_and(|f| Self::block_calls_matching(f, pred))
            }
            Statement::Compound(b) => Self::block_calls_matching(b, pred),
            Statement::Declaration(lir::Declaration::Function(f)) => {
                Self::block_calls_matching(&f.body, pred)
            }
            _ => false,
        }
    }

    fn expr_calls_matching(e: &lir::Expression, pred: &dyn Fn(&str) -> bool) -> bool {
        use lir::Expression;
        match e {
            Expression::Call(callee, args) => {
                matches!(callee.as_ref(), Expression::Variable(n) if pred(n))
                    || Self::expr_calls_matching(callee, pred)
                    || args.iter().any(|a| Self::expr_calls_matching(a, pred))
            }
            Expression::Unary(_, a)
            | Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::SizeOfExpr(a)
            | Expression::AddressOf(a)
            | Expression::Dereference(a) => Self::expr_calls_matching(a, pred),
            Expression::Binary(_, a, b)
            | Expression::Assign(a, b)
            | Expression::AssignOp(_, a, b)
            | Expression::Index(a, b) => {
                Self::expr_calls_matching(a, pred) || Self::expr_calls_matching(b, pred)
            }
            Expression::Ternary(a, b, c) => {
                Self::expr_calls_matching(a, pred)
                    || Self::expr_calls_matching(b, pred)
                    || Self::expr_calls_matching(c, pred)
            }
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::expr_calls_matching(o, pred)
            }
            Expression::Comma(items) => items.iter().any(|e| Self::expr_calls_matching(e, pred)),
            Expression::InitializerList(items) => items
                .iter()
                .any(|i| Self::initializer_calls_matching(i, pred)),
            Expression::CompoundLiteral(_, items) => items
                .iter()
                .any(|i| Self::initializer_calls_matching(i, pred)),
            _ => false,
        }
    }

    fn initializer_calls_matching(i: &lir::Initializer, pred: &dyn Fn(&str) -> bool) -> bool {
        use lir::Initializer;
        match i {
            Initializer::Expression(e) => Self::expr_calls_matching(e, pred),
            Initializer::List(items) => items
                .iter()
                .any(|i| Self::initializer_calls_matching(i, pred)),
            Initializer::Named(_, inner) => Self::initializer_calls_matching(inner, pred),
            Initializer::Indexed(idx, inner) => {
                Self::expr_calls_matching(idx, pred)
                    || Self::initializer_calls_matching(inner, pred)
            }
        }
    }

    fn gen_block(&mut self, block: &lir::Block) -> NativeResult<()> {
        // 定长数组字面量初始化的死存储：元素在首次读取前就被常量下标写入
        // 覆盖（或整段被块拷贝覆盖）时，跳过对应的初始化存储。
        let masks = self.dead_array_init_masks(block);
        // 字面量绑定随块保存/恢复：嵌套块的赋值不能泄漏给外层块的循环展开。
        let saved_literals = std::mem::take(&mut self.literal_bindings);
        let mut i = 0;
        while i < block.statements.len() {
            // 列表拷贝 + 4×4 行循环乘 + 拷贝回：直接读源列表、写目标列表，
            // 省去两个中间栈数组的物化。
            if let Some(next) = self.try_emit_fused_list_matmul(block, i, &masks)? {
                self.literal_bindings.clear();
                i = next;
                continue;
            }
            // 同除数的两条标量除法合并为一条打包除法。
            if let Some(next) = self.try_emit_paired_divide(block, i)? {
                self.literal_bindings.clear();
                i = next;
                continue;
            }
            // 相邻两道的列表元素更新（x/y 两道）合并为 128 位打包运算。
            if let Some(next) = self.try_emit_packed_lane_update(block, i)? {
                self.literal_bindings.clear();
                i = next;
                continue;
            }
            if let Some(next) = self.try_emit_packed_store_pair(block, i)? {
                self.literal_bindings.clear();
                i = next;
                continue;
            }
            self.dead_array_init = masks.get(&i).cloned();
            let stmt = &block.statements[i];
            let result = self.gen_statement(stmt);
            self.dead_array_init = None;
            if let Err(e) = result {
                self.literal_bindings = saved_literals;
                return Err(e);
            }
            self.record_literal_binding(stmt);
            i += 1;
        }
        self.literal_bindings = saved_literals;
        Ok(())
    }

    /// 记录刚生成的语句留下的“局部量 = 整型字面量”事实。只跟踪非全局
    /// 标量局部量；任何引用该名字的其它语句、控制流或取地址都保守失效。
    fn record_literal_binding(&mut self, stmt: &lir::Statement) {
        use lir::{Expression, Statement};
        if matches!(stmt, Statement::Label(_) | Statement::Goto(_)) {
            // 标签处控制流可能来自任意位置，直线事实不再成立。
            self.literal_bindings.clear();
            return;
        }
        let direct = match stmt {
            Statement::Expression(Expression::Assign(t, v)) => match t.as_ref() {
                Expression::Variable(n) => Self::int_literal_value(v).map(|k| (n.clone(), k)),
                _ => None,
            },
            Statement::Variable(var) => var
                .initializer
                .as_ref()
                .and_then(Self::int_literal_value)
                .map(|k| (var.name.clone(), k)),
            _ => None,
        };
        if let Statement::Variable(var) = stmt {
            // 同名声明可能是遮蔽，旧绑定作废。
            self.literal_bindings.remove(&var.name);
        }
        self.literal_bindings
            .retain(|n, _| !Self::stmt_references_var(stmt, n));
        if let Some((n, k)) = direct {
            if !self.is_global_var(&n)
                && self.local_and_param_types.contains_key(&n)
                && self.literal_bindings.len() < 128
            {
                self.literal_bindings.insert(n, k);
            }
        }
    }

    /// 语句是否（可能）读写指定变量（含嵌套块）。
    fn stmt_references_var(stmt: &lir::Statement, name: &str) -> bool {
        use lir::Statement;
        match stmt {
            Statement::Expression(e) => Self::expr_contains_var(e, name),
            Statement::Variable(v) => {
                v.name == name
                    || v.initializer
                        .as_ref()
                        .is_some_and(|i| Self::expr_contains_var(i, name))
            }
            Statement::Return(Some(e)) => Self::expr_contains_var(e, name),
            Statement::Return(None) | Statement::Break | Statement::Continue => false,
            Statement::If(i) => {
                Self::expr_contains_var(&i.condition, name)
                    || Self::stmt_references_var(&i.then_branch, name)
                    || i.else_branch
                        .as_ref()
                        .is_some_and(|b| Self::stmt_references_var(b, name))
            }
            Statement::While(w) => {
                Self::expr_contains_var(&w.condition, name)
                    || Self::stmt_references_var(&w.body, name)
            }
            Statement::DoWhile(d) => {
                Self::stmt_references_var(&d.body, name)
                    || Self::expr_contains_var(&d.condition, name)
            }
            Statement::For(f) => {
                f.initializer
                    .as_ref()
                    .is_some_and(|s| Self::stmt_references_var(s, name))
                    || f.condition
                        .as_ref()
                        .is_some_and(|e| Self::expr_contains_var(e, name))
                    || f.increment
                        .as_ref()
                        .is_some_and(|e| Self::expr_contains_var(e, name))
                    || Self::stmt_references_var(&f.body, name)
            }
            Statement::Switch(sw) => {
                Self::expr_contains_var(&sw.expression, name)
                    || sw.cases.iter().any(|c| {
                        Self::expr_contains_var(&c.value, name)
                            || Self::stmt_references_var(&c.body, name)
                    })
                    || sw
                        .default
                        .as_ref()
                        .is_some_and(|d| Self::stmt_references_var(d, name))
            }
            Statement::Compound(b) => b
                .statements
                .iter()
                .any(|s| Self::stmt_references_var(s, name)),
            Statement::Match(m) => {
                Self::expr_contains_var(&m.scrutinee, name)
                    || m.cases.iter().any(|c| {
                        c.guard
                            .as_ref()
                            .is_some_and(|g| Self::expr_contains_var(g, name))
                            || c.body
                                .statements
                                .iter()
                                .any(|s| Self::stmt_references_var(s, name))
                    })
            }
            Statement::Try(t) => {
                t.body
                    .statements
                    .iter()
                    .any(|s| Self::stmt_references_var(s, name))
                    || t.catch_clauses.iter().any(|c| {
                        c.body
                            .statements
                            .iter()
                            .any(|s| Self::stmt_references_var(s, name))
                    })
                    || t.finally_block.as_ref().is_some_and(|b| {
                        b.statements
                            .iter()
                            .any(|s| Self::stmt_references_var(s, name))
                    })
            }
            _ => false,
        }
    }

    /// 语句是“定长数组 + 常量下标”的写入且值不读取该数组时，返回下标。
    fn fixed_const_store_index(stmt: &lir::Statement, name: &str) -> Option<usize> {
        use lir::{Expression, Statement};
        let Statement::Expression(Expression::Assign(target, value)) = stmt else {
            return None;
        };
        if Self::expr_contains_var(value, name) {
            return None;
        }
        let Expression::Index(base, idx) = target.as_ref() else {
            return None;
        };
        let Expression::Variable(n) = base.as_ref() else {
            return None;
        };
        if n != name {
            return None;
        }
        usize::try_from(Self::int_literal_value(idx)?).ok()
    }

    /// 不会转移控制流的普通语句（可以安全地越过继续扫描）。
    fn straight_line_stmt(stmt: &lir::Statement) -> bool {
        matches!(
            stmt,
            lir::Statement::Expression(_) | lir::Statement::Variable(_) | lir::Statement::Empty
        )
    }

    /// 纯字面量（可安全跳过其存储，不影响副作用）。
    fn const_literal_expr(e: &lir::Expression) -> bool {
        use lir::{Expression, UnaryOp};
        match e {
            Expression::Literal(_) => true,
            Expression::Unary(UnaryOp::Plus | UnaryOp::Minus, inner)
            | Expression::Parenthesized(inner)
            | Expression::Cast(_, inner) => Self::const_literal_expr(inner),
            _ => false,
        }
    }

    /// 块拷贝循环是否从 0 开始、恰好覆盖 `n` 个元素并写入指定数组。
    fn copy_loop_covers(&self, w: &lir::WhileStatement, name: &str, n: u64) -> bool {
        let Some(plan) = self.match_copy_loop(w) else {
            return false;
        };
        plan.count == n as i64
            && plan.dst_base.is_none()
            && matches!(&plan.dst, CopyRegion::Fixed { name: dst, .. } if dst == name)
    }

    /// 4×4 矩阵乘的行循环：`while (true) { if (!(iv < 4)) break; rr = iv*4;
    /// col = 0; <列循环>; iv = iv + 1; }`。返回 (iv, 列循环计划)。
    fn match_matmul_row(&self, w: &lir::WhileStatement) -> Option<(String, MatmulPlan)> {
        use lir::{BinaryOp, Expression, Literal, Statement, UnaryOp};
        if !matches!(&w.condition, Expression::Literal(Literal::Bool(true))) {
            return None;
        }
        let Statement::Compound(body) = w.body.as_ref() else {
            return None;
        };
        let mut stmts: Vec<&Statement> = body.statements.iter().collect();
        if matches!(stmts.last(), Some(Statement::Continue)) {
            stmts.pop();
        }
        if stmts.len() != 5 {
            return None;
        }
        // 头部：if (!(iv < 4)) break;
        let Statement::If(head) = stmts[0] else {
            return None;
        };
        if head.else_branch.is_some() || !matches!(head.then_branch.as_ref(), Statement::Break) {
            return None;
        }
        let cond = match Self::strip_parens(&head.condition) {
            Expression::Unary(UnaryOp::Not, inner) => Self::strip_parens(inner),
            _ => return None,
        };
        let iv = match cond {
            Expression::Binary(BinaryOp::LessThan, l, r)
                if Self::int_literal_value(r) == Some(4) =>
            {
                match Self::strip_parens(l) {
                    Expression::Variable(v) => v.clone(),
                    _ => return None,
                }
            }
            _ => return None,
        };
        if !self.promoted.contains_key(&iv) && !self.local_offsets.contains_key(&iv) {
            return None;
        }
        // 尾部：iv = iv + 1
        let Statement::Expression(Expression::Assign(t, v)) = stmts[4] else {
            return None;
        };
        if !matches!(t.as_ref(), Expression::Variable(x) if *x == iv)
            || !Self::matmul_is_inc(v, &iv)
        {
            return None;
        }
        let Statement::While(inner) = stmts[3] else {
            return None;
        };
        let plan = self.match_matmul_loop(inner)?;
        // 行体前两条赋值：rr = iv * 4 与 col = 0（顺序任意）。
        let mut rr_ok = false;
        let mut col_ok = false;
        for s in [stmts[1], stmts[2]] {
            let Statement::Expression(Expression::Assign(t, v)) = s else {
                return None;
            };
            let Expression::Variable(var) = t.as_ref() else {
                return None;
            };
            if *var == plan.rr {
                // rr = iv * 4 / rr = 4 * iv
                let Expression::Binary(BinaryOp::Multiply, l, r) = Self::strip_parens(v) else {
                    return None;
                };
                let (l, r) = (Self::strip_parens(l), Self::strip_parens(r));
                let ok = (matches!(l, Expression::Variable(x) if *x == iv)
                    && Self::int_literal_value(r) == Some(4))
                    || (matches!(r, Expression::Variable(x) if *x == iv)
                        && Self::int_literal_value(l) == Some(4));
                if !ok || rr_ok {
                    return None;
                }
                rr_ok = true;
            } else if *var == plan.col {
                if Self::int_literal_value(v) != Some(0) || col_ok {
                    return None;
                }
                col_ok = true;
            } else {
                return None;
            }
        }
        (rr_ok && col_ok).then_some((iv, plan))
    }

    /// 4×4 矩阵乘的行循环是否恰好写满 `name` 的全部 `n` 个元素。
    ///
    /// 形态：`iv = 0` 后进入行循环，内层循环每行写入 `dst[rr..rr+4)`，
    /// 行数 4 与列数 4 相乘覆盖 `0..16`。
    fn matmul_row_covers(&self, w: &lir::WhileStatement, iv: &str, name: &str, n: u64) -> bool {
        if n != 16 {
            return false;
        }
        let Some((row_iv, plan)) = self.match_matmul_row(w) else {
            return false;
        };
        row_iv == iv && plan.dst_name == name
    }

    /// 扫描块内“字面量数组整体赋值 + 紧接的覆盖写”，给出可跳过的元素掩码。
    fn dead_array_init_masks(&self, block: &lir::Block) -> HashMap<usize, (i32, Vec<bool>)> {
        use lir::{Expression, Statement};
        let mut out = HashMap::new();
        for (i, stmt) in block.statements.iter().enumerate() {
            let Statement::Expression(Expression::Assign(target, init)) = stmt else {
                continue;
            };
            let Expression::Variable(name) = target.as_ref() else {
                continue;
            };
            if self.addr_taken_arrays.contains(name) {
                continue;
            }
            let Some(lir::Type::Array(elem, Some(n))) = self.local_and_param_types.get(name) else {
                continue;
            };
            if self.type_size(elem) != 8 || *n == 0 || *n > 256 {
                continue;
            }
            let items = match init.as_ref() {
                Expression::CompoundLiteral(_, items) | Expression::InitializerList(items) => items,
                _ => continue,
            };
            if items.len() != *n as usize {
                continue;
            }
            let mut exprs = Vec::with_capacity(items.len());
            for item in items {
                let lir::Initializer::Expression(e) = item else {
                    break;
                };
                if !Self::const_literal_expr(e) {
                    exprs.clear();
                    break;
                }
                exprs.push(e);
            }
            if exprs.len() != *n as usize {
                continue;
            }
            let Some(&off) = self.local_offsets.get(name) else {
                continue;
            };
            let mut dead = vec![false; *n as usize];
            let mut any = false;
            for (j, later) in block.statements.iter().enumerate().skip(i + 1) {
                if let Some(k) = Self::fixed_const_store_index(later, name) {
                    if let Some(d) = dead.get_mut(k) {
                        if !*d {
                            *d = true;
                            any = true;
                        }
                    }
                    continue;
                }
                if !Self::stmt_references_var(later, name) {
                    if Self::straight_line_stmt(later) {
                        continue;
                    }
                    break;
                }
                // 整段覆盖：紧邻前面的 `iv = 0` 且块拷贝恰好覆盖全部元素，
                // 或 4×4 矩阵乘行循环写满全部元素。
                if let Statement::While(w) = later {
                    if j > i {
                        if let Some(iv) = Self::zero_assigned_var(&block.statements[j - 1]) {
                            if self.copy_loop_covers(w, name, *n)
                                || self.matmul_row_covers(w, iv, name, *n)
                            {
                                dead.iter_mut().for_each(|d| *d = true);
                                any = true;
                            }
                        }
                    }
                }
                break;
            }
            if any {
                out.insert(i, (off, dead));
            }
        }
        out
    }

    /// `x = 0`（整数字面量零）的变量名。
    fn zero_assigned_var(stmt: &lir::Statement) -> Option<&str> {
        use lir::{Expression, Statement};
        let Statement::Expression(Expression::Assign(target, value)) = stmt else {
            return None;
        };
        let Expression::Variable(v) = target.as_ref() else {
            return None;
        };
        (Self::int_literal_value(value) == Some(0)).then_some(v.as_str())
    }

    /// 收集函数内取过地址或按数组实参传递的定长数组局部名。
    fn collect_array_escapes(
        block: &lir::Block,
        types: &HashMap<String, lir::Type>,
        out: &mut HashSet<String>,
    ) {
        use lir::{Expression, Initializer, Statement};
        fn is_array(types: &HashMap<String, lir::Type>, name: &str) -> bool {
            matches!(types.get(name), Some(lir::Type::Array(_, Some(_))))
        }
        fn walk_expr(
            e: &Expression,
            types: &HashMap<String, lir::Type>,
            out: &mut HashSet<String>,
        ) {
            match e {
                Expression::AddressOf(inner) => {
                    if let Expression::Variable(n) = inner.as_ref() {
                        if is_array(types, n) {
                            out.insert(n.clone());
                        }
                    }
                    walk_expr(inner, types, out);
                }
                Expression::Call(callee, args) => {
                    for a in args {
                        if let Expression::Variable(n) = a {
                            if is_array(types, n) {
                                out.insert(n.clone());
                            }
                        }
                        walk_expr(a, types, out);
                    }
                    walk_expr(callee, types, out);
                }
                Expression::Literal(_)
                | Expression::Variable(_)
                | Expression::SizeOf(_)
                | Expression::AlignOf(_) => {}
                Expression::SizeOfExpr(inner)
                | Expression::Unary(_, inner)
                | Expression::Cast(_, inner)
                | Expression::Parenthesized(inner)
                | Expression::Dereference(inner)
                | Expression::Member(inner, _)
                | Expression::PointerMember(inner, _) => walk_expr(inner, types, out),
                Expression::Binary(_, a, b)
                | Expression::Assign(a, b)
                | Expression::AssignOp(_, a, b) => {
                    walk_expr(a, types, out);
                    walk_expr(b, types, out);
                }
                Expression::Ternary(a, b, c) => {
                    walk_expr(a, types, out);
                    walk_expr(b, types, out);
                    walk_expr(c, types, out);
                }
                Expression::Index(a, b) => {
                    walk_expr(a, types, out);
                    walk_expr(b, types, out);
                }
                Expression::Comma(items) => {
                    for i in items {
                        walk_expr(i, types, out);
                    }
                }
                Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                    for i in items {
                        walk_init(i, types, out);
                    }
                }
            }
        }
        fn walk_init(
            init: &Initializer,
            types: &HashMap<String, lir::Type>,
            out: &mut HashSet<String>,
        ) {
            match init {
                Initializer::Expression(e) => walk_expr(e, types, out),
                Initializer::List(items) => {
                    for i in items {
                        walk_init(i, types, out);
                    }
                }
                Initializer::Named(_, i) => walk_init(i, types, out),
                Initializer::Indexed(e, i) => {
                    walk_expr(e, types, out);
                    walk_init(i, types, out);
                }
            }
        }
        fn walk_stmt(s: &Statement, types: &HashMap<String, lir::Type>, out: &mut HashSet<String>) {
            match s {
                Statement::Expression(e) => walk_expr(e, types, out),
                Statement::Variable(v) => {
                    if let Some(i) = &v.initializer {
                        walk_expr(i, types, out);
                    }
                }
                Statement::Return(Some(e)) => walk_expr(e, types, out),
                Statement::Return(None)
                | Statement::Break
                | Statement::Continue
                | Statement::Goto(_)
                | Statement::Label(_)
                | Statement::Declaration(_)
                | Statement::Empty => {}
                Statement::If(i) => {
                    walk_expr(&i.condition, types, out);
                    walk_stmt(&i.then_branch, types, out);
                    if let Some(b) = &i.else_branch {
                        walk_stmt(b, types, out);
                    }
                }
                Statement::While(w) => {
                    walk_expr(&w.condition, types, out);
                    walk_stmt(&w.body, types, out);
                }
                Statement::DoWhile(d) => {
                    walk_stmt(&d.body, types, out);
                    walk_expr(&d.condition, types, out);
                }
                Statement::For(f) => {
                    if let Some(s) = &f.initializer {
                        walk_stmt(s, types, out);
                    }
                    if let Some(e) = &f.condition {
                        walk_expr(e, types, out);
                    }
                    if let Some(e) = &f.increment {
                        walk_expr(e, types, out);
                    }
                    walk_stmt(&f.body, types, out);
                }
                Statement::Switch(sw) => {
                    walk_expr(&sw.expression, types, out);
                    for c in &sw.cases {
                        walk_expr(&c.value, types, out);
                        walk_stmt(&c.body, types, out);
                    }
                    if let Some(d) = &sw.default {
                        walk_stmt(d, types, out);
                    }
                }
                Statement::Compound(b) => walk_block(b, types, out),
                Statement::Match(m) => {
                    walk_expr(&m.scrutinee, types, out);
                    for c in &m.cases {
                        if let Some(g) = &c.guard {
                            walk_expr(g, types, out);
                        }
                        walk_block(&c.body, types, out);
                    }
                }
                Statement::Try(t) => {
                    walk_block(&t.body, types, out);
                    for c in &t.catch_clauses {
                        walk_block(&c.body, types, out);
                    }
                    if let Some(b) = &t.finally_block {
                        walk_block(b, types, out);
                    }
                }
            }
        }
        fn walk_block(
            b: &lir::Block,
            types: &HashMap<String, lir::Type>,
            out: &mut HashSet<String>,
        ) {
            for s in &b.statements {
                walk_stmt(s, types, out);
            }
        }
        walk_block(block, types, out);
    }

    fn gen_statement(&mut self, stmt: &lir::Statement) -> NativeResult<()> {
        // 语句边界：上一语句留在 rax 的局部量值可供本语句的第一个读取复用。
        self.rax_pending = self.rax_holds.take();
        let simple_assign = matches!(
            stmt,
            lir::Statement::Expression(lir::Expression::Assign(..))
        );
        let prev = self.stmt_assign;
        self.stmt_assign = prev || simple_assign;
        let result = self.gen_statement_impl(stmt);
        self.stmt_assign = prev;
        if !simple_assign {
            self.rax_holds = None;
        }
        result
    }

    fn gen_statement_impl(&mut self, stmt: &lir::Statement) -> NativeResult<()> {
        use lir::Statement;
        match stmt {
            Statement::Expression(expr) => {
                // 语句级赋值直接进入赋值生成：值为裸变量时可以复用上一条
                // 语句留在 rax 中的值（gen_expr 的 Assign 分支会清空候选）。
                match expr {
                    lir::Expression::Assign(target, value) => self.gen_assign(target, value)?,
                    lir::Expression::AssignOp(op, target, value) => {
                        self.gen_assign_op(*op, target, value)?
                    }
                    _ => self.gen_expr(expr)?,
                }
            }
            Statement::Variable(var) => {
                // 定长数组 `[T; N]`：栈上值存储（N*elem_size 字节）。
                if let lir::Type::Array(elem, Some(n)) = &var.type_ {
                    let elem_size = self.type_size(elem);
                    let size = elem_size * (*n as usize);
                    self.stack_size += size;
                    let offset = self.stack_size as i32;
                    self.local_offsets.insert(var.name.clone(), offset);
                    if let Some(init) = &var.initializer {
                        let elem = elem.clone();
                        self.gen_fixed_array_init(offset, &elem, init, None)?;
                    }
                    return Ok(());
                }
                if let Some(&home) = self.promoted_xmm.get(&var.name) {
                    if let Some(init) = &var.initializer {
                        if self.expr_is_float(init) {
                            // 叶子形态可以直接落进 home，省掉 xmm0 中转。
                            if !self.gen_float_leaf_to_xmm(init, home)? {
                                if self.avx {
                                    // 三元 VEX 路径：直接以 home 为结果寄存器，
                                    // 暂存使用 xmm0..，无需最后再搬一次。
                                    self.gen_float_to_xmm(init, home)?;
                                } else {
                                    self.gen_float_to_xmm(init, 0)?;
                                    emit!(self, movapd_reg_reg(home, 0));
                                }
                            }
                        } else {
                            self.gen_expr(init)?;
                            self.emit_cvtsi2sd_clean(home, X86Register::Rax);
                        }
                    }
                    return Ok(());
                }
                if let Some(reg) = self.promoted.get(&var.name).copied() {
                    if let Some(init) = &var.initializer {
                        if self.try_gen_home_assign(init, reg)? {
                            return Ok(());
                        }
                        self.gen_expr(init)?;
                        if reg != X86Register::Rax {
                            emit!(self, mov_reg_reg(reg, X86Register::Rax));
                        }
                    }
                    // 无初始化器的声明只是占位符，MIR 保证使用前一定赋值
                    // （与帧槽路径一致），这里补零只会浪费一条存储。
                } else {
                    self.stack_size += 8;
                    let offset = self.stack_size as i32;
                    self.local_offsets.insert(var.name.clone(), offset);
                    match &var.initializer {
                        Some(init) => {
                            if Self::is_f64_local_type(&var.type_) && self.expr_is_float(init) {
                                // 双精度局部量直接以 XMM 存储，省去
                                // `movq rax,xmm` 的位模式往返。
                                self.gen_float_to_xmm(init, 0)?;
                                emit!(self, movsd_mem_xmm(X86Register::Rbp, -offset, 0));
                            } else {
                                self.gen_expr(init)?;
                                self.store_local(offset, X86Register::Rax);
                            }
                        }
                        // A declaration without an initializer is a place
                        // holder the MIR always assigns before use; writing a
                        // zero here is a wasted store in every prologue.
                        None => {}
                    }
                }
            }
            Statement::Return(Some(expr)) => {
                if self.current_fn_returns_array && self.inline_returns.is_empty() {
                    // 定长数组返回：元素写回隐藏 sret 缓冲区，rax 返回其指针。
                    let (elem, n) = self
                        .array_ret_shape
                        .clone()
                        .expect("array return shape recorded");
                    let esize = self.type_size(&elem);
                    if esize != 8 {
                        return Err(NativeError::Unimplemented(
                            "定长数组跨函数传递暂只支持 8 字节元素".to_string(),
                        ));
                    }
                    let sret_off = self.array_ret_slot.expect("sret slot recorded");
                    // 直接返回复合字面量：逐元素求值并写入 sret 缓冲区。
                    if let lir::Expression::CompoundLiteral(_, items)
                    | lir::Expression::InitializerList(items) = expr
                    {
                        for (k, item) in items.iter().enumerate() {
                            let lir::Initializer::Expression(e) = item else {
                                continue;
                            };
                            self.gen_expr(e)?;
                            self.load_local(X86Register::Rdx, sret_off);
                            emit!(
                                self,
                                mov_mem_reg(X86Register::Rdx, (k * esize) as i32, X86Register::Rax)
                            );
                        }
                        self.load_local(X86Register::Rax, sret_off);
                        self.gen_epilogue();
                        return Ok(());
                    }
                    if !self.gen_fixed_array_base(expr)? {
                        return Err(NativeError::Unimplemented(format!(
                            "返回定长数组仅支持返回数组变量或字面量（函数 {}）",
                            self.current_function
                        )));
                    }
                    emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                    self.load_local(X86Register::Rdx, sret_off);
                    for k in 0..n {
                        let disp = (k * esize) as i32;
                        emit!(self, mov_reg_mem(X86Register::Rax, X86Register::Rcx, disp));
                        emit!(self, mov_mem_reg(X86Register::Rdx, disp, X86Register::Rax));
                    }
                    emit!(self, mov_reg_reg(X86Register::Rax, X86Register::Rdx));
                    self.gen_epilogue();
                } else if let Some((label, slot)) = self.inline_returns.last().cloned() {
                    self.gen_expr(expr)?;
                    self.store_local(slot, X86Register::Rax);
                    self.emit_jmp(&label);
                } else {
                    self.gen_expr(expr)?;
                    if self.current_ret_float {
                        emit!(self, movq_xmm_gpr(0, X86Register::Rax));
                    }
                    self.gen_epilogue();
                }
            }
            Statement::Return(None) => {
                if let Some((label, slot)) = self.inline_returns.last().cloned() {
                    emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax));
                    self.store_local(slot, X86Register::Rax);
                    self.emit_jmp(&label);
                } else {
                    emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax));
                    self.gen_epilogue();
                }
            }
            Statement::If(if_stmt) => {
                if self.try_gen_branchless_if(if_stmt)? {
                    return Ok(());
                }
                // 尾转移布局：`if (cond) break/continue;`（无 else）把条件
                // 为真的分支直接发往循环出口/回边，条件为假的路径顺序落入
                // 后续语句。省去 then 分支的无条件跳转，热路径上的条件分支
                // 不再 taken（与 C 编译器的循环布局一致）。
                let else_label = self.new_label("else");
                let end_label = self.new_label("endif");
                if !self.gen_cond_jump(&if_stmt.condition, false, &else_label)? {
                    self.gen_expr(&if_stmt.condition)?;
                    emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                    self.emit_jcc(Condition::E, &else_label);
                }
                self.gen_statement(&if_stmt.then_branch)?;
                // Without an else branch the then-branch falls straight into
                // the end label, so the jump is redundant.
                if if_stmt.else_branch.is_some() {
                    self.emit_jmp(&end_label);
                }
                self.define_label(&else_label);
                if let Some(else_branch) = &if_stmt.else_branch {
                    self.gen_statement(else_branch)?;
                }
                self.define_label(&end_label);
            }
            Statement::While(while_stmt) => {
                // 计数式逐元素复制（定长栈数组 ↔ 列表）：整段发块拷贝，
                // 避免每次迭代的逐元素下标/边界/存取开销。
                if self.try_emit_copy_loop(while_stmt)? {
                    return Ok(());
                }
                // 4×4 双精度矩阵乘的列循环：一条 AVX 内核算完整行。
                if self.try_emit_matmul_row_loop(while_stmt)? {
                    return Ok(());
                }
                if self.try_emit_matmul_loop(while_stmt)? {
                    return Ok(());
                }
                if self.try_emit_range_guarded_while(while_stmt)? {
                    return Ok(());
                }
                self.gen_while_generic(while_stmt)?;
            }
            Statement::DoWhile(do_while) => {
                let start_label = self.new_label("do_start");
                let cond_label = self.new_label("do_cond");
                let end_label = self.new_label("do_end");
                self.loop_labels
                    .push((cond_label.clone(), end_label.clone()));
                self.loop_head_align();
                self.define_label(&start_label);
                self.gen_statement(&do_while.body)?;
                self.define_label(&cond_label);
                if !self.gen_cond_jump(&do_while.condition, true, &start_label)? {
                    self.gen_expr(&do_while.condition)?;
                    emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                    self.emit_jcc(Condition::NE, &start_label);
                }
                self.define_label(&end_label);
                self.loop_labels.pop();
            }
            Statement::For(for_stmt) => {
                let start_label = self.new_label("for_start");
                let end_label = self.new_label("for_end");
                if let Some(init) = &for_stmt.initializer {
                    self.gen_statement(init)?;
                }
                self.loop_labels
                    .push((start_label.clone(), end_label.clone()));
                self.loop_head_align();
                self.define_label(&start_label);
                if let Some(cond) = &for_stmt.condition {
                    if !self.gen_cond_jump(cond, false, &end_label)? {
                        self.gen_expr(cond)?;
                        emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                        self.emit_jcc(Condition::E, &end_label);
                    }
                }
                self.gen_statement(&for_stmt.body)?;
                if let Some(inc) = &for_stmt.increment {
                    self.gen_expr(inc)?;
                }
                self.emit_jmp(&start_label);
                self.define_label(&end_label);
                self.loop_labels.pop();
            }
            Statement::Compound(block) => {
                self.gen_block(block)?;
            }
            Statement::Break => {
                if let Some((_c, b)) = self.loop_labels.last() {
                    let b = b.clone();
                    self.emit_jmp(&b);
                }
            }
            Statement::Continue => {
                if let Some((c, _b)) = self.loop_labels.last() {
                    let c = c.clone();
                    self.emit_jmp(&c);
                }
            }
            Statement::Label(name) => {
                self.define_label(name);
            }
            Statement::Goto(name) => {
                let name = name.clone();
                self.emit_jmp(&name);
            }
            Statement::Switch(sw) => {
                self.gen_switch(sw)?;
            }
            Statement::Match(m) => {
                self.gen_match(m)?;
            }
            Statement::Declaration(_) => {
                log::debug!("native: 暂不支持函数内嵌套声明");
            }
            Statement::Empty => {}
            _ => {
                log::debug!("native: 未支持的语句 {:?}", std::mem::discriminant(stmt));
            }
        }
        Ok(())
    }

    /// switch 语句：整型比较链。
    ///
    /// MIR 生成的 switch 各分支体是 `goto <block>`，会直接跳出 switch，
    /// 因此不能把被测值长期压栈（跳出时不会执行配对的 pop，导致栈失衡 →
    /// 后续调用栈未对齐而崩溃）。这里改为每个分支各自独立地求值被测值与
    /// 分支常量并比较，push/pop 在单次比较内严格配对，不跨越任何跳转。
    fn gen_switch(&mut self, sw: &lir::SwitchStatement) -> NativeResult<()> {
        let end = self.new_label("switch_end");
        self.loop_labels.push((end.clone(), end.clone()));

        let case_labels: Vec<String> = (0..sw.cases.len())
            .map(|_| self.new_label("case"))
            .collect();
        let default_label = self.new_label("switch_default");

        for (i, case) in sw.cases.iter().enumerate() {
            // rcx = 分支常量
            self.gen_expr(&case.value)?;
            self.push(X86Register::Rax);
            // rax = 被测值（重新求值，避免跨跳转的栈残留）
            self.gen_expr(&sw.expression)?;
            self.pop(X86Register::Rcx);
            emit!(self, cmp_reg_reg(X86Register::Rax, X86Register::Rcx));
            self.emit_jcc(Condition::E, &case_labels[i]);
        }
        self.emit_jmp(&default_label);

        for (i, case) in sw.cases.iter().enumerate() {
            self.define_label(&case_labels[i]);
            self.gen_statement(&case.body)?;
            // Prevent C-style fallthrough into the next case / default.
            self.emit_jmp(&end);
        }
        self.define_label(&default_label);
        if let Some(def) = &sw.default {
            self.gen_statement(def)?;
        }
        self.define_label(&end);
        self.loop_labels.pop();
        Ok(())
    }

    /// match 语句：支持 Wildcard / Variable(绑定到被测值) / Literal 模式。
    /// Constructor/Tuple/Record 等需要 ADT 运行时表示，暂不支持。
    fn gen_match(&mut self, m: &lir::MatchStatement) -> NativeResult<()> {
        use lir::Pattern;
        let end = self.new_label("match_end");
        self.gen_expr(&m.scrutinee)?;
        self.push(X86Register::Rax); // 栈顶保存被测值

        for case in &m.cases {
            let next = self.new_label("match_next");
            match &case.pattern {
                Pattern::Wildcard => {}
                Pattern::Variable(name) => {
                    // 绑定被测值到该变量（若已有槽）
                    if let Some(&off) = self.local_offsets.get(name) {
                        emit!(self, mov_reg_mem(X86Register::Rax, X86Register::Rsp, 0));
                        self.store_local(off, X86Register::Rax);
                    }
                }
                Pattern::Literal(lit) => {
                    self.gen_literal(lit)?;
                    emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                    emit!(self, mov_reg_mem(X86Register::Rax, X86Register::Rsp, 0));
                    emit!(self, cmp_reg_reg(X86Register::Rax, X86Register::Rcx));
                    self.emit_jcc(Condition::NE, &next);
                }
                _ => {
                    // 不支持的模式：跳过该分支
                    self.emit_jmp(&next);
                }
            }
            if let Some(guard) = &case.guard {
                self.gen_expr(guard)?;
                emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                self.emit_jcc(Condition::E, &next);
            }
            self.gen_block(&case.body)?;
            self.emit_jmp(&end);
            self.define_label(&next);
        }
        self.define_label(&end);
        self.pop(X86Register::Rax);
        Ok(())
    }

    // ========================================================================
    // 表达式（结果入 rax）
    // ========================================================================

    fn gen_expr(&mut self, expr: &lir::Expression) -> NativeResult<()> {
        use lir::{Expression, UnaryOp};
        // rax 候选只在“求值确实从该变量开始、此前未发射指令”的形态下保留：
        // 括号与整数算术/位运算先求左子式，其余形态立即失效。
        let keep = match expr {
            Expression::Variable(_) | Expression::Parenthesized(_) => true,
            Expression::Binary(op, _, _) if !self.expr_is_float(expr) => matches!(
                op,
                lir::BinaryOp::Add
                    | lir::BinaryOp::Subtract
                    | lir::BinaryOp::Multiply
                    | lir::BinaryOp::BitAnd
                    | lir::BinaryOp::BitOr
                    | lir::BinaryOp::BitXor
                    | lir::BinaryOp::LeftShift
                    | lir::BinaryOp::RightShift
                    | lir::BinaryOp::RightShiftArithmetic
            ),
            _ => false,
        };
        if !keep {
            self.rax_pending = None;
        }
        match expr {
            Expression::Literal(lit) => self.gen_literal(lit),
            Expression::Variable(name) => {
                // 上一条赋值语句刚把该局部量的值留在 rax：直接复用。
                if let Some(pending) = self.rax_pending.take() {
                    if pending == *name && self.rax_cacheable_local(name) {
                        return Ok(());
                    }
                }
                if self.is_windows() && self.stdio_globals.contains(name) {
                    let accessor = Self::win64_stdio_accessor(name)
                        .expect("stdio_globals 仅记录已知的 stdio 名称");
                    return self.emit_named_call_values(accessor, 0, 0, |_, _| Ok(()));
                }
                if let Some(&home) = self.promoted_xmm.get(name) {
                    emit!(self, movq_gpr_xmm(X86Register::Rax, home));
                } else if let Some(reg) = self.promoted.get(name).copied() {
                    if reg != X86Register::Rax {
                        emit!(self, mov_reg_reg(X86Register::Rax, reg));
                    }
                } else if let Some(&offset) = self.local_offsets.get(name) {
                    self.load_local(X86Register::Rax, offset);
                } else if self.is_global_var(name) {
                    self.emit_lea_global(X86Register::Rax, name)?;
                    emit!(self, mov_reg_mem0(X86Register::Rax, X86Register::Rax));
                } else if self.defined_functions.contains(name)
                    || self.func_return_types.contains_key(name)
                {
                    // 函数名作为值使用（函数指针/高阶函数实参）
                    self.emit_lea_func(X86Register::Rax, name);
                } else {
                    return Err(NativeError::CodegenError(format!("未定义变量: {}", name)));
                }
                Ok(())
            }
            Expression::Unary(op, e) => {
                match op {
                    UnaryOp::Minus => {
                        self.gen_expr(e)?;
                        if self.expr_is_float(e) {
                            // Flip IEEE-754 sign bit (integer `neg` corrupts float bit patterns).
                            emit!(self, mov_reg_imm64(X86Register::Rcx, 0x8000_0000_0000_0000));
                            emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rcx));
                        } else {
                            emit!(self, neg_reg(X86Register::Rax));
                        }
                    }
                    UnaryOp::BitNot => {
                        self.gen_expr(e)?;
                        emit!(self, not_reg(X86Register::Rax));
                    }
                    UnaryOp::Plus => {
                        self.gen_expr(e)?;
                    }
                    UnaryOp::Not => {
                        self.gen_expr(e)?;
                        emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                        emit!(self, setcc(Condition::E, X86Register::Al));
                        emit!(self, movzx_r64_r8(X86Register::Rax, X86Register::Al));
                    }
                    UnaryOp::Reference | UnaryOp::MutableReference => {
                        return self.gen_expr(&Expression::AddressOf(e.clone()));
                    }
                    UnaryOp::PreIncrement | UnaryOp::PreDecrement => {
                        let delta = if matches!(op, UnaryOp::PreIncrement) {
                            1
                        } else {
                            -1
                        };
                        self.gen_inc_dec(e, delta, true)?;
                    }
                    UnaryOp::PostIncrement | UnaryOp::PostDecrement => {
                        let delta = if matches!(op, UnaryOp::PostIncrement) {
                            1
                        } else {
                            -1
                        };
                        self.gen_inc_dec(e, delta, false)?;
                    }
                }
                Ok(())
            }
            Expression::Binary(op, left, right) => self.gen_binary(*op, left, right),
            Expression::Call(func, args) => self.gen_call(func, args),
            Expression::Assign(target, value) => self.gen_assign(target, value),
            Expression::AssignOp(op, target, value) => self.gen_assign_op(*op, target, value),
            Expression::SizeOf(ty) => {
                let size = self.type_size(ty) as i64;
                emit!(self, mov_reg_imm(X86Register::Rax, size));
                Ok(())
            }
            Expression::SizeOfExpr(_) => {
                emit!(self, mov_reg_imm(X86Register::Rax, 8));
                Ok(())
            }
            Expression::AlignOf(ty) => {
                let align = self.type_align(ty) as i64;
                emit!(self, mov_reg_imm(X86Register::Rax, align));
                Ok(())
            }
            Expression::Ternary(cond, then, else_) => {
                let else_label = self.new_label("tern_else");
                let end_label = self.new_label("tern_end");
                self.gen_expr(cond)?;
                emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                self.emit_jcc(Condition::E, &else_label);
                self.gen_expr(then)?;
                self.emit_jmp(&end_label);
                self.define_label(&else_label);
                self.gen_expr(else_)?;
                self.define_label(&end_label);
                Ok(())
            }
            Expression::Cast(target_ty, inner) => {
                self.gen_expr(inner)?;
                let to_float = matches!(
                    Self::peel_qualified_ty(target_ty),
                    lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
                );
                let from_float = self.expr_is_float(inner);
                if to_float && !from_float {
                    // int -> double
                    self.emit_cvtsi2sd_clean(0, X86Register::Rax);
                    emit!(self, movq_gpr_xmm(X86Register::Rax, 0));
                } else if !to_float && from_float {
                    // double -> int（截断）
                    emit!(self, movq_xmm_gpr(0, X86Register::Rax));
                    emit!(self, cvttsd2si(X86Register::Rax, 0));
                }
                Ok(())
            }
            Expression::Parenthesized(inner) => self.gen_expr(inner),
            Expression::AddressOf(inner) => match inner.as_ref() {
                Expression::Variable(name) => {
                    if let Some(&offset) = self.local_offsets.get(name) {
                        emit!(
                            self,
                            lea_reg_mem(X86Register::Rax, X86Register::Rbp, -offset)
                        );
                        Ok(())
                    } else if self.is_global_var(name) {
                        self.emit_lea_global(X86Register::Rax, name)
                    } else {
                        self.gen_expr(inner)
                    }
                }
                _ => self.gen_expr(inner),
            },
            Expression::Dereference(inner) => {
                self.gen_expr(inner)?;
                emit!(self, mov_reg_mem0(X86Register::Rax, X86Register::Rax));
                Ok(())
            }
            Expression::Index(arr, idx) => {
                let elem_ty = self.index_elem_type(arr);
                let elem_size = elem_ty.as_ref().map(|t| self.type_size(t)).unwrap_or(8);
                if !self.gen_fixed_array_index_addr(arr, idx, elem_size)? {
                    if self.gen_fixed_array_base(arr)? {
                        // base address already in rax; skip loading the value.
                    } else {
                        self.gen_expr(arr)?;
                    }
                    self.push(X86Register::Rax);
                    self.gen_expr(idx)?;
                    emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                    self.pop(X86Register::Rax);
                    self.scale_reg(X86Register::Rcx, elem_size);
                    emit!(self, add_reg_reg(X86Register::Rax, X86Register::Rcx));
                }
                self.emit_sized_load(elem_ty.as_ref(), elem_size);
                Ok(())
            }
            Expression::Member(obj, field) => {
                self.gen_expr(obj)?;
                let offset = self.resolve_field_offset(obj, field, false).unwrap_or(0);
                emit!(
                    self,
                    mov_reg_mem(X86Register::Rax, X86Register::Rax, offset as i32)
                );
                Ok(())
            }
            Expression::PointerMember(obj, field) => {
                // `ptr->field`: `obj` is already the address of the struct
                // (e.g. `*Body` from malloc). Do not dereference before adding
                // the field offset.
                self.gen_expr(obj)?;
                let offset = self.resolve_field_offset(obj, field, true).unwrap_or(0);
                emit!(
                    self,
                    mov_reg_mem(X86Register::Rax, X86Register::Rax, offset as i32)
                );
                Ok(())
            }
            Expression::Comma(exprs) => {
                for e in exprs {
                    self.gen_expr(e)?;
                }
                Ok(())
            }
            _ => {
                log::debug!("native: 未支持的表达式 {:?}", std::mem::discriminant(expr));
                emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax));
                Ok(())
            }
        }
    }

    fn gen_literal(&mut self, lit: &lir::Literal) -> NativeResult<()> {
        use lir::Literal;
        match lit {
            Literal::Integer(n) => emit!(self, mov_reg_imm(X86Register::Rax, *n)),
            Literal::UnsignedInteger(n) => {
                emit!(self, mov_reg_imm64(X86Register::Rax, *n as u64))
            }
            Literal::Long(n) => emit!(self, mov_reg_imm(X86Register::Rax, *n)),
            Literal::UnsignedLong(n) => {
                emit!(self, mov_reg_imm64(X86Register::Rax, *n as u64))
            }
            Literal::LongLong(n) => emit!(self, mov_reg_imm(X86Register::Rax, *n as i64)),
            Literal::UnsignedLongLong(n) => {
                emit!(self, mov_reg_imm64(X86Register::Rax, *n as u64))
            }
            Literal::Bool(b) => {
                emit!(self, mov_reg_imm(X86Register::Rax, if *b { 1 } else { 0 }))
            }
            // 浮点字面量：把 f64 位模式装入 rax（值模型为“rax 中的 8 字节位”）
            Literal::Float(f) => {
                emit!(self, mov_reg_imm64(X86Register::Rax, (*f as f64).to_bits()))
            }
            Literal::Double(f) => {
                emit!(self, mov_reg_imm64(X86Register::Rax, f.to_bits()))
            }
            Literal::Char(c) => emit!(self, mov_reg_imm(X86Register::Rax, *c as i64)),
            Literal::String(s) => {
                let s = s.clone();
                self.emit_lea_string(X86Register::Rax, &s);
            }
            Literal::NullPointer => {
                emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax))
            }
        }
        Ok(())
    }

    fn gen_binary(
        &mut self,
        op: lir::BinaryOp,
        left: &lir::Expression,
        right: &lir::Expression,
    ) -> NativeResult<()> {
        use lir::BinaryOp;

        // 短路运算单独处理
        match op {
            BinaryOp::LogicalAnd => {
                let end = self.new_label("land_end");
                self.gen_expr(left)?;
                emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                self.emit_jcc(Condition::E, &end);
                self.gen_expr(right)?;
                emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                emit!(self, setcc(Condition::NE, X86Register::Al));
                emit!(self, movzx_r64_r8(X86Register::Rax, X86Register::Al));
                self.define_label(&end);
                return Ok(());
            }
            BinaryOp::LogicalOr => {
                let set_one = self.new_label("lor_one");
                let end = self.new_label("lor_end");
                self.gen_expr(left)?;
                emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                self.emit_jcc(Condition::NE, &set_one);
                self.gen_expr(right)?;
                emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
                self.emit_jcc(Condition::NE, &set_one);
                emit!(self, mov_reg_imm(X86Register::Rax, 0));
                self.emit_jmp(&end);
                self.define_label(&set_one);
                emit!(self, mov_reg_imm(X86Register::Rax, 1));
                self.define_label(&end);
                return Ok(());
            }
            _ => {}
        }

        let lf = self.expr_is_float(left);
        let rf = self.expr_is_float(right);
        if lf || rf {
            return self.gen_binary_float(op, left, right, lf, rf);
        }

        // C strings must use strcmp — pointer equality is wrong for heap substrings.
        if matches!(op, BinaryOp::Equal | BinaryOp::NotEqual)
            && (self.expr_is_cstr(left) || self.expr_is_cstr(right))
        {
            return self.gen_cstr_compare(op, left, right);
        }

        // 交换律下把常量字面量挪到右侧：`9 + x`、`3 * i` 走立即数路径，
        // 避免先 mov 常量、push、再 pop 的求值顺序开销（常量无副作用）。
        let (left, right) = match op {
            BinaryOp::Add
            | BinaryOp::Multiply
            | BinaryOp::BitAnd
            | BinaryOp::BitOr
            | BinaryOp::BitXor
                if Self::int_literal_value(left).is_some()
                    && Self::int_literal_value(right).is_none() =>
            {
                (right, left)
            }
            _ => (left, right),
        };

        // 常量右操作数 / 算术强度削弱：避免通用 push/pop 与 64 位 idiv。
        let imm = Self::int_literal_value(right);
        // `v & 0xFFFFFFFF` 等价于零扩展低 32 位：一条 32 位自传送即可，
        // 常量 0xFFFFFFFF 放不进有符号 imm32，否则要走 movabs + and。
        let imm_zero_ext32 = matches!(op, BinaryOp::BitAnd) && imm == Some(0xFFFF_FFFF);
        // `(x >>> k) & 0xFFFFFFFF`（k ≥ 32）：逻辑右移后高 32 位已清零，
        // 掩码是多余的，直接求值左操作数。
        let zero_ext_redundant = imm_zero_ext32 && Self::logical_shr_at_least32(left);
        // 被除数可证明非负时（逻辑右移、与正掩码按位与等，见
        // expr_is_non_negative），常量除法/取模走无符号序列，省去
        // emit_magic_div 的符号修正指令。
        let lhs_nonneg = Self::expr_is_non_negative(left);
        let imm_fits = imm.map(|v| v >= i32::MIN as i64 && v <= i32::MAX as i64);
        let imm_div_pow2 = imm.and_then(pow2_shift);
        // 非 2 的幂常数的有符号除法魔术数：mulhi 后移位代替 idiv。
        let imm_div_magic = imm.filter(|d| {
            let ad = d.unsigned_abs();
            *d != i64::MIN && (2..=i32::MAX as u64).contains(&ad) && magic_div_u64(ad).is_some()
        });
        let imm_shift = imm.filter(|v| *v >= 0 && *v < 64);
        let imm_op = match op {
            BinaryOp::Add
            | BinaryOp::Subtract
            | BinaryOp::Multiply
            | BinaryOp::BitAnd
            | BinaryOp::BitOr
            | BinaryOp::BitXor
            | BinaryOp::Equal
            | BinaryOp::NotEqual
            | BinaryOp::LessThan
            | BinaryOp::LessThanEqual
            | BinaryOp::GreaterThan
            | BinaryOp::GreaterThanEqual => imm_fits == Some(true),
            BinaryOp::Divide | BinaryOp::Modulo => {
                imm_div_pow2.is_some() || imm_div_magic.is_some() || imm == Some(1)
            }
            BinaryOp::LeftShift | BinaryOp::RightShift | BinaryOp::RightShiftArithmetic => {
                imm_shift.is_some()
            }
            _ => false,
        };

        // 左操作数是可直接装入的叶子、右操作数不是叶子且求值安全（无写入，
        // 仅允许纯读的列表读取原语）时，先求右侧再装左叶子：叶子求值无
        // 副作用，顺序不可观察，省去一次 push/pop（`1 - s[x]` 这类热路径）。
        let reverse_order = !imm_op
            && !imm_zero_ext32
            && self.loadable_leaf(left)
            && !self.loadable_leaf(right)
            && self.expr_reorder_safe(right);
        if reverse_order {
            self.gen_expr(right)?;
            emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
            if !self.emit_leaf_to_reg(left, X86Register::Rax)? {
                // 结构预判失败时回退：右值压栈，重新求值左叶子。
                emit!(self, mov_reg_reg(X86Register::Rax, X86Register::Rcx));
                self.push(X86Register::Rax);
                self.gen_expr(left)?;
                emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                self.pop(X86Register::Rax);
            }
        } else {
            self.gen_expr(left)?;
            if !imm_op && !imm_zero_ext32 {
                // 右操作数是叶子时直接装入 rcx，省去 push/pop 往返。
                if !self.emit_leaf_to_reg(right, X86Register::Rcx)? {
                    self.push(X86Register::Rax);
                    self.gen_expr(right)?;
                    emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                    self.pop(X86Register::Rax);
                }
            }
        }

        let imm_val = imm.unwrap_or(0);
        match op {
            BinaryOp::Add => {
                if imm_op {
                    emit!(self, add_reg_imm32(X86Register::Rax, imm_val as i32));
                } else {
                    emit!(self, add_reg_reg(X86Register::Rax, X86Register::Rcx));
                }
            }
            BinaryOp::Subtract => {
                if imm_op {
                    emit!(self, sub_reg_imm32(X86Register::Rax, imm_val as i32));
                } else {
                    emit!(self, sub_reg_reg(X86Register::Rax, X86Register::Rcx));
                }
            }
            BinaryOp::Multiply => {
                if imm_op {
                    self.emit_mul_const_to(X86Register::Rax, X86Register::Rax, imm_val);
                } else {
                    emit!(self, imul_reg_reg(X86Register::Rax, X86Register::Rcx));
                }
            }
            BinaryOp::Divide => {
                if imm_op {
                    if lhs_nonneg && imm_val > 0 {
                        self.emit_unsigned_div_by_const(imm_val);
                    } else {
                        self.emit_signed_div_by_const(imm_val);
                    }
                } else {
                    emit!(self, cqo());
                    emit!(self, idiv_reg(X86Register::Rcx));
                }
            }
            BinaryOp::Modulo => {
                if imm_op {
                    if lhs_nonneg && imm_val > 0 {
                        self.emit_unsigned_mod_by_const(imm_val);
                    } else {
                        self.emit_signed_mod_by_const(imm_val);
                    }
                } else {
                    emit!(self, cqo());
                    emit!(self, idiv_reg(X86Register::Rcx));
                    emit!(self, mov_reg_reg(X86Register::Rax, X86Register::Rdx));
                }
            }
            BinaryOp::BitAnd => {
                if imm_zero_ext32 {
                    if !zero_ext_redundant {
                        emit!(self, mov_r32_r32(X86Register::Eax, X86Register::Eax));
                    }
                } else if imm_op {
                    emit!(self, and_reg_imm32(X86Register::Rax, imm_val as i32));
                } else {
                    emit!(self, and_reg_reg(X86Register::Rax, X86Register::Rcx));
                }
            }
            BinaryOp::BitOr => {
                if imm_op {
                    emit!(self, or_reg_imm32(X86Register::Rax, imm_val as i32));
                } else {
                    emit!(self, or_reg_reg(X86Register::Rax, X86Register::Rcx));
                }
            }
            BinaryOp::BitXor => {
                if imm_op {
                    emit!(self, xor_reg_imm32(X86Register::Rax, imm_val as i32));
                } else {
                    emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rcx));
                }
            }
            BinaryOp::LeftShift => {
                if imm_op {
                    emit!(self, shl_reg_imm8(X86Register::Rax, imm_val as u8));
                } else {
                    emit!(self, shl_reg_cl(X86Register::Rax));
                }
            }
            BinaryOp::RightShift => {
                if imm_op {
                    emit!(self, shr_reg_imm8(X86Register::Rax, imm_val as u8));
                } else {
                    emit!(self, shr_reg_cl(X86Register::Rax));
                }
            }
            BinaryOp::RightShiftArithmetic => {
                if imm_op {
                    emit!(self, sar_reg_imm8(X86Register::Rax, imm_val as u8));
                } else {
                    emit!(self, sar_reg_cl(X86Register::Rax));
                }
            }
            BinaryOp::Equal
            | BinaryOp::NotEqual
            | BinaryOp::LessThan
            | BinaryOp::LessThanEqual
            | BinaryOp::GreaterThan
            | BinaryOp::GreaterThanEqual => {
                if imm_op {
                    emit!(self, cmp_reg_imm32(X86Register::Rax, imm_val));
                } else {
                    emit!(self, cmp_reg_reg(X86Register::Rax, X86Register::Rcx));
                }
                let cond = match op {
                    BinaryOp::Equal => Condition::E,
                    BinaryOp::NotEqual => Condition::NE,
                    BinaryOp::LessThan => Condition::L,
                    BinaryOp::LessThanEqual => Condition::LE,
                    BinaryOp::GreaterThan => Condition::G,
                    BinaryOp::GreaterThanEqual => Condition::GE,
                    _ => unreachable!(),
                };
                emit!(self, setcc(cond, X86Register::Al));
                emit!(self, movzx_r64_r8(X86Register::Rax, X86Register::Al));
            }
            BinaryOp::LogicalAnd | BinaryOp::LogicalOr => unreachable!(),
        }
        Ok(())
    }

    /// 有符号除以常量：向零截断（与 idiv 一致）。
    ///
    /// 幂次走移位；|d| ∈ [2, 2^31) 的非幂次走魔术数乘法（`mulhi` 后移位），
    /// 其余（含 i64::MIN、超出 i32 的除数）回退 idiv。
    fn emit_signed_div_by_const(&mut self, d: i64) {
        let Some(k) = pow2_shift(d) else {
            let ad = d.unsigned_abs();
            if d != i64::MIN {
                if let Some((m, shift, add)) = magic_div_u64(ad) {
                    self.emit_magic_div(m, shift, add);
                    if d < 0 {
                        emit!(self, neg_reg(X86Register::Rax));
                    }
                    return;
                }
            }
            // 非常量幂：回退到 idiv（除数在 rcx）。
            emit!(self, cqo());
            emit!(self, idiv_reg(X86Register::Rcx));
            return;
        };
        if k == 0 {
            return;
        }
        emit!(self, mov_reg_reg(X86Register::R10, X86Register::Rax));
        emit!(self, sar_reg_imm8(X86Register::R10, 63));
        emit!(self, shr_reg_imm8(X86Register::R10, (64 - k) as u8));
        emit!(self, add_reg_reg(X86Register::Rax, X86Register::R10));
        emit!(self, sar_reg_imm8(X86Register::Rax, k as u8));
    }

    /// 有符号取模常量：r = x - trunc(x / d) * d。
    ///
    /// 非幂次常数用魔术数商：r = x - trunc(x / |d|) * |d|（对负 d 同样成立）。
    fn emit_signed_mod_by_const(&mut self, d: i64) {
        let Some(k) = pow2_shift(d) else {
            let ad = d.unsigned_abs();
            if d != i64::MIN {
                if let Some((m, shift, add)) = magic_div_u64(ad) {
                    emit!(self, mov_reg_reg(X86Register::R8, X86Register::Rax));
                    self.emit_magic_div(m, shift, add);
                    emit!(
                        self,
                        imul_reg_imm32(X86Register::Rax, X86Register::Rax, ad as i32)
                    );
                    emit!(self, sub_reg_reg(X86Register::R8, X86Register::Rax));
                    emit!(self, mov_reg_reg(X86Register::Rax, X86Register::R8));
                    return;
                }
            }
            emit!(self, cqo());
            emit!(self, idiv_reg(X86Register::Rcx));
            emit!(self, mov_reg_reg(X86Register::Rax, X86Register::Rdx));
            return;
        };
        if k == 0 {
            emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax));
            return;
        }
        emit!(self, mov_reg_reg(X86Register::R10, X86Register::Rax));
        emit!(self, mov_reg_reg(X86Register::R11, X86Register::Rax));
        emit!(self, sar_reg_imm8(X86Register::R11, 63));
        emit!(self, shr_reg_imm8(X86Register::R11, (64 - k) as u8));
        emit!(self, add_reg_reg(X86Register::R11, X86Register::Rax));
        emit!(self, sar_reg_imm8(X86Register::R11, k as u8));
        emit!(self, shl_reg_imm8(X86Register::R11, k as u8));
        emit!(self, sub_reg_reg(X86Register::R10, X86Register::R11));
        emit!(self, mov_reg_reg(X86Register::Rax, X86Register::R10));
    }

    /// rax = trunc(rax / ad)，其中 ad 的魔术数为 (m, shift, add)：
    /// 符号掩码取 |x|，用魔术数乘求出无符号商，再还原符号。
    fn emit_magic_div(&mut self, m: u64, shift: u8, add: bool) {
        emit!(self, mov_reg_reg(X86Register::R10, X86Register::Rax));
        emit!(self, sar_reg_imm8(X86Register::R10, 63));
        emit!(self, xor_reg_reg(X86Register::Rax, X86Register::R10));
        emit!(self, sub_reg_reg(X86Register::Rax, X86Register::R10));
        self.emit_magic_mul(m, shift, add);
        emit!(self, xor_reg_reg(X86Register::Rax, X86Register::R10));
        emit!(self, sub_reg_reg(X86Register::Rax, X86Register::R10));
    }

    /// rax = mulhi(rax, m)（可选加法修正）>> shift：无符号商的核心序列。
    /// `add` 形式：q = (((n - h) >> 1) + h) >> shift，h = mulhi(n, m)。
    fn emit_magic_mul(&mut self, m: u64, shift: u8, add: bool) {
        if add {
            emit!(self, mov_reg_reg(X86Register::R9, X86Register::Rax));
        }
        emit!(self, mov_reg_imm64(X86Register::R11, m));
        emit!(self, mul_reg(X86Register::R11));
        if add {
            emit!(self, mov_reg_reg(X86Register::Rax, X86Register::Rdx));
            emit!(self, sub_reg_reg(X86Register::R9, X86Register::Rax));
            emit!(self, shr_reg_imm8(X86Register::R9, 1));
            emit!(self, add_reg_reg(X86Register::Rax, X86Register::R9));
        } else {
            emit!(self, mov_reg_reg(X86Register::Rax, X86Register::Rdx));
        }
        if shift > 0 {
            emit!(self, shr_reg_imm8(X86Register::Rax, shift));
        }
    }

    /// 非负被除数 / 正常量：有符号商与无符号商一致，省去符号修正。
    fn emit_unsigned_div_by_const(&mut self, d: i64) {
        if let Some(k) = pow2_shift(d) {
            if k > 0 {
                emit!(self, shr_reg_imm8(X86Register::Rax, k as u8));
            }
            return;
        }
        if let Some((m, shift, add)) = magic_div_u64(d as u64) {
            self.emit_magic_mul(m, shift, add);
            return;
        }
        // 不可达（imm_op 只对幂次/魔术数常量成立）；保守回退 idiv。
        emit!(self, cqo());
        emit!(self, idiv_reg(X86Register::Rcx));
    }

    /// 非负被除数 % 正常量：为 2 的幂时直接与掩码按位与。
    fn emit_unsigned_mod_by_const(&mut self, d: i64) {
        if let Some(k) = pow2_shift(d) {
            if k == 0 {
                emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax));
                return;
            }
            let mask = d - 1;
            if let Ok(mask) = i32::try_from(mask) {
                emit!(self, and_reg_imm32(X86Register::Rax, mask));
            } else {
                emit!(self, mov_reg_imm64(X86Register::R11, mask as u64));
                emit!(self, and_reg_reg(X86Register::Rax, X86Register::R11));
            }
            return;
        }
        let Some((m, shift, add)) = magic_div_u64(d as u64) else {
            emit!(self, cqo());
            emit!(self, idiv_reg(X86Register::Rcx));
            emit!(self, mov_reg_reg(X86Register::Rax, X86Register::Rdx));
            return;
        };
        emit!(self, mov_reg_reg(X86Register::R8, X86Register::Rax));
        self.emit_magic_mul(m, shift, add);
        emit!(
            self,
            imul_reg_imm32(X86Register::Rax, X86Register::Rax, d as i32)
        );
        emit!(self, sub_reg_reg(X86Register::R8, X86Register::Rax));
        emit!(self, mov_reg_reg(X86Register::Rax, X86Register::R8));
    }

    /// 可证明非负的整型表达式（符号位必为 0，与运行时值无关）：
    /// 非负字面量、逻辑右移 ≥1 位、与可证明非负值按位与、两侧都非负的
    /// 按位或/异或。用于常量除法/取模选择无符号序列。
    fn expr_is_non_negative(e: &lir::Expression) -> bool {
        use lir::{BinaryOp, Expression, Literal};
        match e {
            Expression::Parenthesized(inner) => Self::expr_is_non_negative(inner),
            Expression::Literal(Literal::Integer(v))
            | Expression::Literal(Literal::Long(v))
            | Expression::Literal(Literal::LongLong(v)) => *v >= 0,
            Expression::Literal(Literal::Char(_)) | Expression::Literal(Literal::Bool(_)) => true,
            // 逻辑右移 ≥1 位后符号位必为 0；移位量越界或非字面量时不成立。
            Expression::Binary(BinaryOp::RightShift, _, shift) => {
                matches!(Self::int_literal_value(shift), Some(k) if (1..64).contains(&k))
            }
            // 与一个非负值按位与，结果符号位必为 0；或/异或要求两侧都非负。
            Expression::Binary(BinaryOp::BitAnd, a, b) => {
                Self::expr_is_non_negative(a) || Self::expr_is_non_negative(b)
            }
            Expression::Binary(BinaryOp::BitOr | BinaryOp::BitXor, a, b) => {
                Self::expr_is_non_negative(a) && Self::expr_is_non_negative(b)
            }
            _ => false,
        }
    }

    /// 去掉括号（原位更新/提升分析用）。
    fn strip_parens(e: &lir::Expression) -> &lir::Expression {
        match e {
            lir::Expression::Parenthesized(inner) => Self::strip_parens(inner),
            other => other,
        }
    }

    /// 表达式里是否含赋值/自增自减。原位更新据此避开“右侧嵌套写同一变量”
    /// 时的求值顺序差异。
    fn expr_has_write(e: &lir::Expression) -> bool {
        use lir::{Expression, UnaryOp};
        match e {
            Expression::Assign(..) | Expression::AssignOp(..) => true,
            Expression::Unary(op, a) => {
                matches!(
                    op,
                    UnaryOp::PreIncrement
                        | UnaryOp::PreDecrement
                        | UnaryOp::PostIncrement
                        | UnaryOp::PostDecrement
                ) || Self::expr_has_write(a)
            }
            Expression::Cast(_, a)
            | Expression::Parenthesized(a)
            | Expression::Dereference(a)
            | Expression::AddressOf(a)
            | Expression::SizeOfExpr(a) => Self::expr_has_write(a),
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
                Self::expr_has_write(a) || Self::expr_has_write(b)
            }
            Expression::Ternary(a, b, c) => {
                Self::expr_has_write(a) || Self::expr_has_write(b) || Self::expr_has_write(c)
            }
            Expression::Call(callee, args) => {
                Self::expr_has_write(callee) || args.iter().any(Self::expr_has_write)
            }
            Expression::Member(a, _) | Expression::PointerMember(a, _) => Self::expr_has_write(a),
            Expression::Comma(items) => items.iter().any(Self::expr_has_write),
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                items.iter().any(Self::init_has_write)
            }
            _ => false,
        }
    }

    fn init_has_write(i: &lir::Initializer) -> bool {
        match i {
            lir::Initializer::Expression(e) => Self::expr_has_write(e),
            lir::Initializer::List(items) => items.iter().any(Self::init_has_write),
            lir::Initializer::Named(_, i) | lir::Initializer::Indexed(_, i) => {
                Self::init_has_write(i)
            }
        }
    }

    /// 原位更新：`x = x <op> rhs` 且 x 已提升到寄存器时，直接在目标寄存器
    /// 上读改写，省去“搬到 rax、算、再搬回”的两次搬运。右侧先求值，保持
    /// 原求值顺序；右侧含赋值时放弃，避免嵌套写同一变量的顺序差异。
    fn try_gen_inplace_update(
        &mut self,
        name: &str,
        value: &lir::Expression,
    ) -> NativeResult<bool> {
        use lir::BinaryOp;
        let lir::Expression::Binary(op, left, right) = Self::strip_parens(value) else {
            return Ok(false);
        };
        let lir::Expression::Variable(lhs) = Self::strip_parens(left) else {
            return Ok(false);
        };
        if lhs != name || Self::expr_has_write(right) {
            return Ok(false);
        }
        if self.expr_is_float(value) {
            if !self.avx {
                return Ok(false);
            }
            let Some(&home) = self.promoted_xmm.get(name) else {
                return Ok(false);
            };
            if !matches!(
                op,
                BinaryOp::Add | BinaryOp::Subtract | BinaryOp::Multiply | BinaryOp::Divide
            ) {
                return Ok(false);
            }
            let op = *op;
            if let Some(operand) = self.float_leaf_operand(right) {
                self.emit_avx_op(op, home, home, operand);
            } else {
                self.gen_float_to_xmm(right, 0)?;
                self.emit_avx_op_reg(op, home, home, 0);
            }
            return Ok(true);
        }
        let Some(reg) = self.promoted.get(name).copied() else {
            // 未提升的 8 字节栈槽局部量：`v = v op rhs` 同样可以就地更新，
            // 省去通用路径的重复载入与 push/pop。RHS 只接受不发射调用、
            // 不破坏 rax 的形态（立即数 / `v >> k` / 叶子）。
            let Some(&offset) = self.local_offsets.get(name) else {
                return Ok(false);
            };
            if self.expr_is_float(value)
                || self.promoted_xmm.contains_key(name)
                || self.local_and_param_types.get(name).is_some_and(|t| {
                    self.type_size(t) != 8
                        || matches!(Self::peel_qualified_ty(t), lir::Type::Pointer(_))
                })
                || !matches!(
                    op,
                    BinaryOp::Add
                        | BinaryOp::Subtract
                        | BinaryOp::Multiply
                        | BinaryOp::BitAnd
                        | BinaryOp::BitOr
                        | BinaryOp::BitXor
                )
            {
                return Ok(false);
            }
            enum RhsForm {
                Imm(i32),
                ShiftSelf(lir::BinaryOp, u8),
                Leaf,
            }
            let form = Self::int_literal_value(right)
                .and_then(|v| i32::try_from(v).ok())
                .map(RhsForm::Imm)
                .or_else(|| {
                    // `v >> k` / `v << k`：v 已在 rax，移位结果进 rcx。
                    if let lir::Expression::Binary(shift_op, l, r) = Self::strip_parens(right) {
                        if matches!(
                            shift_op,
                            BinaryOp::LeftShift
                                | BinaryOp::RightShift
                                | BinaryOp::RightShiftArithmetic
                        ) {
                            if matches!(Self::strip_parens(l), lir::Expression::Variable(v) if v == name)
                            {
                                if let Some(k) = Self::int_literal_value(r) {
                                    if (0..64).contains(&k) {
                                        return Some(RhsForm::ShiftSelf(*shift_op, k as u8));
                                    }
                                }
                            }
                        }
                    }
                    None
                })
                .or_else(|| {
                    (matches!(Self::strip_parens(right), lir::Expression::Variable(_))
                        && self.can_emit_leaf_to_reg(right))
                    .then_some(RhsForm::Leaf)
                });
            let Some(form) = form else {
                return Ok(false);
            };
            // 上一条语句已把该变量的值留在 rax：跳过重复载入。
            let rax_has_value = self.rax_pending.take().as_deref() == Some(name);
            if !rax_has_value {
                self.load_local(X86Register::Rax, offset);
            }
            match form {
                RhsForm::Imm(imm) => match op {
                    BinaryOp::Add => emit!(self, add_reg_imm32(X86Register::Rax, imm)),
                    BinaryOp::Subtract => emit!(self, sub_reg_imm32(X86Register::Rax, imm)),
                    BinaryOp::Multiply => emit!(
                        self,
                        imul_reg_imm32(X86Register::Rax, X86Register::Rax, imm)
                    ),
                    BinaryOp::BitAnd => emit!(self, and_reg_imm32(X86Register::Rax, imm)),
                    BinaryOp::BitOr => emit!(self, or_reg_imm32(X86Register::Rax, imm)),
                    BinaryOp::BitXor => emit!(self, xor_reg_imm32(X86Register::Rax, imm)),
                    _ => unreachable!(),
                },
                RhsForm::ShiftSelf(shift_op, k) => {
                    emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                    match shift_op {
                        BinaryOp::LeftShift => emit!(self, shl_reg_imm8(X86Register::Rcx, k)),
                        BinaryOp::RightShiftArithmetic => {
                            emit!(self, sar_reg_imm8(X86Register::Rcx, k))
                        }
                        _ => emit!(self, shr_reg_imm8(X86Register::Rcx, k)),
                    }
                    match op {
                        BinaryOp::Add => {
                            emit!(self, add_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::Subtract => {
                            emit!(self, sub_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::Multiply => {
                            emit!(self, imul_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::BitAnd => {
                            emit!(self, and_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::BitOr => {
                            emit!(self, or_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::BitXor => {
                            emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        _ => unreachable!(),
                    }
                }
                RhsForm::Leaf => {
                    if !self.emit_leaf_to_reg(right, X86Register::Rcx)? {
                        return Ok(false);
                    }
                    match op {
                        BinaryOp::Add => {
                            emit!(self, add_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::Subtract => {
                            emit!(self, sub_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::Multiply => {
                            emit!(self, imul_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::BitAnd => {
                            emit!(self, and_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::BitOr => {
                            emit!(self, or_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        BinaryOp::BitXor => {
                            emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rcx))
                        }
                        _ => unreachable!(),
                    }
                }
            }
            self.store_local(offset, X86Register::Rax);
            if self.stmt_assign && self.rax_cacheable_local(name) {
                self.rax_holds = Some(name.to_string());
            }
            return Ok(true);
        };
        // 指针算术可能带元素缩放，保持通用路径。
        if self
            .local_and_param_types
            .get(name)
            .is_some_and(|t| matches!(Self::peel_qualified_ty(t), lir::Type::Pointer(_)))
        {
            return Ok(false);
        }
        let op = *op;
        // 原地移位：`v = v >> k`（k 为 0..64 字面量）可直接作用于提升家，
        // 不必经 rax 往返。变量移位量需要 cl，仍走通用路径。
        if matches!(
            op,
            BinaryOp::LeftShift | BinaryOp::RightShift | BinaryOp::RightShiftArithmetic
        ) {
            let Some(k) = Self::int_literal_value(right) else {
                return Ok(false);
            };
            if !(0..64).contains(&k) {
                return Ok(false);
            }
            match op {
                BinaryOp::LeftShift => emit!(self, shl_reg_imm8(reg, k as u8)),
                BinaryOp::RightShift => emit!(self, shr_reg_imm8(reg, k as u8)),
                _ => emit!(self, sar_reg_imm8(reg, k as u8)),
            }
            return Ok(true);
        }
        if !matches!(
            op,
            BinaryOp::Add
                | BinaryOp::Subtract
                | BinaryOp::Multiply
                | BinaryOp::BitAnd
                | BinaryOp::BitOr
                | BinaryOp::BitXor
        ) {
            return Ok(false);
        }
        if let Some(imm) = Self::int_literal_value(right) {
            if op == BinaryOp::BitAnd && imm == 0xFFFF_FFFF {
                // `v & 0xFFFFFFFF`：32 位自传送零扩展低 32 位。
                let r32 = reg32_of(reg);
                emit!(self, mov_r32_r32(r32, r32));
                return Ok(true);
            }
            if let Ok(imm) = i32::try_from(imm) {
                match op {
                    BinaryOp::Add => emit!(self, add_reg_imm32(reg, imm)),
                    BinaryOp::Subtract => emit!(self, sub_reg_imm32(reg, imm)),
                    BinaryOp::Multiply => emit!(self, imul_reg_imm32(reg, reg, imm)),
                    BinaryOp::BitAnd => emit!(self, and_reg_imm32(reg, imm)),
                    BinaryOp::BitOr => emit!(self, or_reg_imm32(reg, imm)),
                    BinaryOp::BitXor => emit!(self, xor_reg_imm32(reg, imm)),
                    _ => unreachable!(),
                }
                return Ok(true);
            }
            // 超出 imm32 的常量：movabs 到 rcx 后与家寄存器原地运算，省去
            // 经 rax 的两次搬运。提升家只能来自 {rbx,r12-r15,rsi,rdi}，
            // 不会是 rcx。
            emit!(self, mov_reg_imm64(X86Register::Rcx, imm as u64));
            match op {
                BinaryOp::Add => emit!(self, add_reg_reg(reg, X86Register::Rcx)),
                BinaryOp::Subtract => emit!(self, sub_reg_reg(reg, X86Register::Rcx)),
                BinaryOp::Multiply => emit!(self, imul_reg_reg(reg, X86Register::Rcx)),
                BinaryOp::BitAnd => emit!(self, and_reg_reg(reg, X86Register::Rcx)),
                BinaryOp::BitOr => emit!(self, or_reg_reg(reg, X86Register::Rcx)),
                BinaryOp::BitXor => emit!(self, xor_reg_reg(reg, X86Register::Rcx)),
                _ => unreachable!(),
            }
            return Ok(true);
        }
        self.gen_expr(right)?;
        match op {
            BinaryOp::Add => emit!(self, add_reg_reg(reg, X86Register::Rax)),
            BinaryOp::Subtract => emit!(self, sub_reg_reg(reg, X86Register::Rax)),
            BinaryOp::Multiply => emit!(self, imul_reg_reg(reg, X86Register::Rax)),
            BinaryOp::BitAnd => emit!(self, and_reg_reg(reg, X86Register::Rax)),
            BinaryOp::BitOr => emit!(self, or_reg_reg(reg, X86Register::Rax)),
            BinaryOp::BitXor => emit!(self, xor_reg_reg(reg, X86Register::Rax)),
            _ => unreachable!(),
        }
        Ok(true)
    }

    /// 逻辑右移至少 32 位：结果必小于 2^32，`& 0xFFFFFFFF` 是多余的。
    fn logical_shr_at_least32(e: &lir::Expression) -> bool {
        use lir::{BinaryOp, Expression};
        match Self::strip_parens(e) {
            Expression::Binary(BinaryOp::RightShift, _, r) => {
                Self::int_literal_value(r).is_some_and(|k| (32..64).contains(&k))
            }
            _ => false,
        }
    }

    /// 整型字面量值（用作立即数优化）。
    fn int_literal_value(e: &lir::Expression) -> Option<i64> {
        use lir::{Expression, Literal};
        match e {
            Expression::Parenthesized(inner) => Self::int_literal_value(inner),
            Expression::Literal(Literal::Integer(n))
            | Expression::Literal(Literal::Long(n))
            | Expression::Literal(Literal::LongLong(n)) => Some(*n),
            Expression::Literal(Literal::UnsignedInteger(n))
            | Expression::Literal(Literal::UnsignedLong(n))
            | Expression::Literal(Literal::UnsignedLongLong(n)) => i64::try_from(*n).ok(),
            Expression::Literal(Literal::Char(c)) => Some(*c as i64),
            Expression::Literal(Literal::Bool(b)) => Some(if *b { 1 } else { 0 }),
            _ => None,
        }
    }

    /// 该名字是否是“普通整数栈槽局部量”（可作为 rax 复用候选）。
    fn rax_cacheable_local(&self, name: &str) -> bool {
        self.local_offsets.contains_key(name)
            && !self.promoted.contains_key(name)
            && !self.promoted_xmm.contains_key(name)
            && !self.is_global_var(name)
            && self.local_and_param_types.get(name).is_some_and(|t| {
                matches!(
                    Self::peel_qualified_ty(t),
                    lir::Type::Bool
                        | lir::Type::Char
                        | lir::Type::Schar
                        | lir::Type::Uchar
                        | lir::Type::Short
                        | lir::Type::Ushort
                        | lir::Type::Int
                        | lir::Type::CInt
                        | lir::Type::Uint
                        | lir::Type::Long
                        | lir::Type::Ulong
                        | lir::Type::LongLong
                        | lir::Type::UlongLong
                        | lir::Type::Size
                        | lir::Type::Ptrdiff
                        | lir::Type::Intptr
                        | lir::Type::Uintptr
                )
            })
    }

    /// `emit_leaf_to_reg` 是否会成功（不发射指令的判定版本）。两者必须保持
    /// 同一形状，调用方在已经发射其它指令后不能再回退。
    fn can_emit_leaf_to_reg(&self, e: &lir::Expression) -> bool {
        use lir::Expression;
        match e {
            Expression::Parenthesized(inner) => self.can_emit_leaf_to_reg(inner),
            Expression::Variable(name) => {
                !(self.is_windows() && self.stdio_globals.contains(name))
                    && (self.promoted_xmm.contains_key(name)
                        || self.promoted.contains_key(name)
                        || self.local_offsets.contains_key(name)
                        || self.is_global_var(name))
            }
            Expression::Literal(_) => true,
            Expression::Binary(op, l, r)
                if matches!(op, lir::BinaryOp::Add | lir::BinaryOp::Subtract) =>
            {
                let fits = |lit: &lir::Expression| {
                    Self::int_literal_value(lit)
                        .is_some_and(|v| v >= i32::MIN as i64 && v <= i32::MAX as i64)
                };
                if fits(r) && self.can_emit_leaf_to_reg(l) {
                    return true;
                }
                matches!(op, lir::BinaryOp::Add) && fits(l) && self.can_emit_leaf_to_reg(r)
            }
            _ => false,
        }
    }

    /// 把叶子表达式（变量/字面量/括号）直接装入指定寄存器，不经过 rax。
    /// 返回 false 表示不是叶子，调用方走通用求值路径。
    /// `emit_leaf_to_reg` 是否一定能处理该表达式（用于在求值顺序调整前
    /// 判断操作数形态；不发射指令）。
    fn loadable_leaf(&self, e: &lir::Expression) -> bool {
        use lir::{BinaryOp, Expression};
        match e {
            Expression::Parenthesized(inner) => self.loadable_leaf(inner),
            Expression::Variable(name) => {
                !(self.is_windows() && self.stdio_globals.contains(name))
                    && (self.promoted_xmm.contains_key(name)
                        || self.promoted.contains_key(name)
                        || self.local_offsets.contains_key(name)
                        || self.is_global_var(name))
            }
            Expression::Literal(_) => true,
            Expression::Binary(op, l, r) if matches!(op, BinaryOp::Add | BinaryOp::Subtract) => {
                let fits = |x: &lir::Expression| {
                    Self::int_literal_value(x)
                        .is_some_and(|v| v >= i32::MIN as i64 && v <= i32::MAX as i64)
                };
                (fits(r) && self.loadable_leaf(l))
                    || (matches!(op, BinaryOp::Add) && fits(l) && self.loadable_leaf(r))
            }
            _ => false,
        }
    }

    /// 整数叶子变量若已提升到 GPR，返回该寄存器（用于直接比较/测试）。
    fn int_leaf_gpr(&self, e: &lir::Expression) -> Option<X86Register> {
        use lir::Expression;
        match e {
            Expression::Parenthesized(inner) => self.int_leaf_gpr(inner),
            Expression::Variable(name) => {
                if self.expr_is_float(e) {
                    return None;
                }
                self.promoted.get(name).copied()
            }
            _ => None,
        }
    }

    /// Follow inline parameter aliases to the caller's variable.
    fn canonical_inline_base<'a>(&'a self, name: &'a str) -> &'a str {
        let mut cur = name;
        for _ in 0..8 {
            match self.inline_base_aliases.get(cur) {
                Some(next) => cur = next,
                None => break,
            }
        }
        cur
    }

    /// Hoisted-fact keys that may describe this receiver, most specific first.
    fn hoisted_receiver_keys(&self, e: &lir::Expression) -> Vec<String> {
        use lir::Expression;
        match Self::strip_parens(e) {
            Expression::Variable(n) => {
                let mut keys = vec![n.clone()];
                if let Some((base, field)) = self.inline_field_temps.get(n) {
                    let canonical = self.canonical_inline_base(base);
                    if canonical != base.as_str() {
                        keys.push(format!("{}.{}", base, field));
                    }
                    keys.push(format!("{}.{}", canonical, field));
                }
                keys
            }
            Expression::Member(obj, field) | Expression::PointerMember(obj, field) => {
                let Expression::Variable(base) = Self::strip_parens(obj) else {
                    return Vec::new();
                };
                let mut keys = vec![format!("{}.{}", base, field)];
                let canonical = self.canonical_inline_base(base);
                if canonical != base.as_str() {
                    keys.push(format!("{}.{}", canonical, field));
                }
                keys
            }
            _ => Vec::new(),
        }
    }

    /// Hoisted fact for a typed-list receiver, the expression that
    /// re-materialises its handle (slow paths), and whether that handle is
    /// directly loadable (checked accesses need it for the slow path).
    fn lookup_hoisted(&self, e: &lir::Expression) -> Option<(lir::Expression, HoistedFact, bool)> {
        let keys = self.hoisted_receiver_keys(e);
        if log::log_enabled!(log::Level::Debug) && keys.iter().any(|k| k.contains('.')) {
            let found = keys.iter().find(|k| self.hoisted.contains_key(*k));
            log::debug!(
                "native: hoist lookup {:?} keys={:?} found={:?} facts={:?} in {}",
                e,
                keys,
                found,
                self.hoisted.keys().collect::<Vec<_>>(),
                self.current_function
            );
        }
        for key in keys {
            if let Some(fact) = self.hoisted.get(&key) {
                let handle = fact
                    .receiver
                    .clone()
                    .unwrap_or(lir::Expression::Variable(key));
                let handle_ok = self.leaf_resolvable(&handle);
                return Some((handle, fact.clone(), handle_ok));
            }
        }
        None
    }

    fn leaf_resolvable(&self, e: &lir::Expression) -> bool {
        match Self::strip_parens(e) {
            lir::Expression::Variable(n) => {
                self.promoted.contains_key(n)
                    || self.local_offsets.contains_key(n)
                    || self.is_global_var(n)
            }
            lir::Expression::Member(obj, _) | lir::Expression::PointerMember(obj, _) => {
                self.leaf_resolvable(obj)
            }
            _ => false,
        }
    }

    fn emit_leaf_to_reg(&mut self, e: &lir::Expression, dst: X86Register) -> NativeResult<bool> {
        use lir::{Expression, Literal};
        match e {
            Expression::Parenthesized(inner) => self.emit_leaf_to_reg(inner, dst),
            Expression::Variable(name) => {
                if self.is_windows() && self.stdio_globals.contains(name) {
                    return Ok(false);
                }
                if let Some(&home) = self.promoted_xmm.get(name) {
                    emit!(self, movq_gpr_xmm(dst, home));
                } else if let Some(reg) = self.promoted.get(name).copied() {
                    if reg != dst {
                        emit!(self, mov_reg_reg(dst, reg));
                    }
                } else if let Some(&offset) = self.local_offsets.get(name) {
                    self.load_local(dst, offset);
                } else if self.is_global_var(name) {
                    self.emit_lea_global(dst, name)?;
                    emit!(self, mov_reg_mem0(dst, dst));
                } else {
                    return Ok(false);
                }
                Ok(true)
            }
            Expression::Member(obj, field) | Expression::PointerMember(obj, field) => {
                let via_pointer = matches!(e, Expression::PointerMember(..));
                if !self.emit_leaf_to_reg(obj, dst)? {
                    return Ok(false);
                }
                let offset = self
                    .resolve_field_offset(obj, field, via_pointer)
                    .unwrap_or(0);
                emit!(self, mov_reg_mem(dst, dst, offset as i32));
                Ok(true)
            }
            Expression::Literal(Literal::Integer(n))
            | Expression::Literal(Literal::Long(n))
            | Expression::Literal(Literal::LongLong(n)) => {
                emit!(self, mov_reg_imm(dst, *n));
                Ok(true)
            }
            Expression::Literal(Literal::UnsignedInteger(n))
            | Expression::Literal(Literal::UnsignedLong(n))
            | Expression::Literal(Literal::UnsignedLongLong(n)) => {
                emit!(self, mov_reg_imm64(dst, *n));
                Ok(true)
            }
            Expression::Literal(Literal::Bool(b)) => {
                emit!(self, mov_reg_imm(dst, if *b { 1 } else { 0 }));
                Ok(true)
            }
            Expression::Literal(Literal::Char(c)) => {
                emit!(self, mov_reg_imm(dst, *c as i64));
                Ok(true)
            }
            Expression::Literal(Literal::Float(f)) => {
                emit!(self, mov_reg_imm64(dst, (*f as f64).to_bits()));
                Ok(true)
            }
            Expression::Literal(Literal::Double(f)) => {
                emit!(self, mov_reg_imm64(dst, f.to_bits()));
                Ok(true)
            }
            Expression::Literal(Literal::String(s)) => {
                let s = s.clone();
                self.emit_lea_string(dst, &s);
                Ok(true)
            }
            Expression::Literal(Literal::NullPointer) => {
                emit!(self, xor_reg_reg(dst, dst));
                Ok(true)
            }
            // `leaf ± 常量`（列表下标最常见的形状）：装入叶子后就地加减，
            // 省去整棵 gen_expr 的 rax 往返与一次搬运。
            Expression::Binary(op, l, r)
                if matches!(op, lir::BinaryOp::Add | lir::BinaryOp::Subtract) =>
            {
                let imm = Self::int_literal_value(r)
                    .filter(|v| *v >= i32::MIN as i64 && *v <= i32::MAX as i64);
                if let Some(v) = imm {
                    if self.emit_leaf_to_reg(l, dst)? {
                        if matches!(op, lir::BinaryOp::Add) {
                            emit!(self, add_reg_imm32(dst, v as i32));
                        } else {
                            emit!(self, sub_reg_imm32(dst, v as i32));
                        }
                        return Ok(true);
                    }
                }
                if matches!(op, lir::BinaryOp::Add) {
                    if let Some(v) = Self::int_literal_value(l)
                        .filter(|v| *v >= i32::MIN as i64 && *v <= i32::MAX as i64)
                    {
                        if self.emit_leaf_to_reg(r, dst)? {
                            emit!(self, add_reg_imm32(dst, v as i32));
                            return Ok(true);
                        }
                    }
                }
                Ok(false)
            }
            _ => Ok(false),
        }
    }

    /// 求值列表下标，并把 `leaf ± 常量` 中的常量折进寻址位移。
    ///
    /// 返回 `Some(disp)` 时，`dst` 中保存的是**折叠后**的下标（原始下标
    /// 减去位移对应的元素数），实际元素地址是 `[base + dst*8 + disp]`。
    /// 仅用于无边界检查的访问（没有越界回退需要原始下标）。无法折进位移
    /// 时按普通求值，位移为 0。
    fn emit_index_disp(
        &mut self,
        e: &lir::Expression,
        dst: X86Register,
    ) -> NativeResult<Option<i32>> {
        use lir::{BinaryOp, Expression};
        if let Expression::Parenthesized(inner) = e {
            return self.emit_index_disp(inner, dst);
        }
        if let Expression::Binary(op, left, right) = e {
            if matches!(op, BinaryOp::Add | BinaryOp::Subtract) {
                // 位移必须在递归前确定，否则递归已发射的指令会让“放弃
                // 折叠”变成重复求值。限制常量幅度，超出即不折叠。
                let literal_side = if Self::int_literal_value(right).is_some() {
                    Some((right.as_ref(), left.as_ref(), false))
                } else if matches!(op, BinaryOp::Add) && Self::int_literal_value(left).is_some() {
                    Some((left.as_ref(), right.as_ref(), true))
                } else {
                    None
                };
                if let Some((lit_expr, inner_expr, swapped)) = literal_side {
                    let k = Self::int_literal_value(lit_expr).unwrap_or(0);
                    let delta = k
                        .checked_mul(8)
                        .filter(|v| v.abs() <= (1 << 20))
                        .and_then(|v| i32::try_from(v).ok())
                        .and_then(|v| {
                            if matches!(op, BinaryOp::Subtract) && !swapped {
                                v.checked_neg()
                            } else {
                                Some(v)
                            }
                        });
                    if let Some(delta) = delta {
                        let inner = self.emit_index_disp(inner_expr, dst)?;
                        return Ok(Some(inner.unwrap_or(0).wrapping_add(delta)));
                    }
                }
            }
        }
        // 两个提升整数寄存器之和（`base + k` 形态的列表下标）：单条 LEA
        // 直接形成索引，省去 mov/mov/add/mov 的通用求值序列。
        if let Expression::Binary(BinaryOp::Add, left, right) = e {
            if let (Expression::Variable(a), Expression::Variable(b)) =
                (Self::strip_parens(left), Self::strip_parens(right))
            {
                if let (Some(&ra), Some(&rb)) = (self.promoted.get(a), self.promoted.get(b)) {
                    if !matches!(ra, X86Register::Rsp | X86Register::Rbp)
                        && !matches!(rb, X86Register::Rsp | X86Register::Rbp)
                    {
                        emit!(self, lea_reg_base_idx_scaled(dst, ra, rb, 1, 0));
                        return Ok(Some(0));
                    }
                }
            }
        }
        if self.emit_leaf_to_reg(e, dst)? {
            Ok(Some(0))
        } else {
            self.gen_expr(e)?;
            if dst != X86Register::Rax {
                emit!(self, mov_reg_reg(dst, X86Register::Rax));
            }
            Ok(Some(0))
        }
    }

    /// Compare two C strings via `strcmp` (0 → equal).
    /// 下标表达式本身就是（或加减常量后的）提升整数寄存器时，返回该
    /// 寄存器与折算成字节的常量位移，让列表访问直接用它作 SIB 索引，
    /// 免去每次访问的 `mov r10, home`。
    fn promoted_index_reg(&self, e: &lir::Expression) -> Option<(X86Register, i32)> {
        use lir::{BinaryOp, Expression};
        if let Expression::Parenthesized(inner) = e {
            return self.promoted_index_reg(inner);
        }
        if let Expression::Binary(op, left, right) = e {
            if matches!(op, BinaryOp::Add | BinaryOp::Subtract) {
                let literal_side = if Self::int_literal_value(right).is_some() {
                    Some((right.as_ref(), left.as_ref(), false))
                } else if matches!(op, BinaryOp::Add) && Self::int_literal_value(left).is_some() {
                    Some((left.as_ref(), right.as_ref(), true))
                } else {
                    None
                };
                if let Some((lit_expr, inner_expr, swapped)) = literal_side {
                    let k = Self::int_literal_value(lit_expr).unwrap_or(0);
                    let delta = k
                        .checked_mul(8)
                        .filter(|v| v.abs() <= (1 << 20))
                        .and_then(|v| i32::try_from(v).ok())
                        .and_then(|v| {
                            if matches!(op, BinaryOp::Subtract) && !swapped {
                                v.checked_neg()
                            } else {
                                Some(v)
                            }
                        });
                    if let Some(delta) = delta {
                        if let Some((reg, base_disp)) = self.promoted_index_reg(inner_expr) {
                            return Some((reg, base_disp.wrapping_add(delta)));
                        }
                    }
                }
            }
        }
        if let Expression::Variable(name) = e {
            if let Some(&reg) = self.promoted.get(name) {
                if !matches!(reg, X86Register::Rsp | X86Register::Rbp) {
                    return Some((reg, 0));
                }
            }
        }
        None
    }

    fn gen_cstr_compare(
        &mut self,
        op: lir::BinaryOp,
        left: &lir::Expression,
        right: &lir::Expression,
    ) -> NativeResult<()> {
        use lir::BinaryOp;
        // 与短字符串字面量比较：长度已知，直接逐字节比较并检查终止符，
        // 省去 strcmp 调用（逐字符分类的热路径上每个字符都要比较多次）。
        if matches!(op, BinaryOp::Equal | BinaryOp::NotEqual) {
            if let Some((lit, other)) = Self::cstr_literal_operand(left, right) {
                if let Some(bytes) = lit.as_bytes().get(..) {
                    let n = bytes.len();
                    if n <= 8 && !bytes.contains(&0) {
                        self.gen_expr(other)?;
                        let fail = self.new_label("streq_lit_fail");
                        let end = self.new_label("streq_lit_end");
                        for (i, b) in bytes.iter().enumerate() {
                            emit!(
                                self,
                                movzx_r64_m8_disp(X86Register::Rcx, X86Register::Rax, i as i32)
                            );
                            emit!(self, cmp_reg_imm32(X86Register::Rcx, *b as i64));
                            self.emit_jcc(Condition::NE, &fail);
                        }
                        emit!(
                            self,
                            movzx_r64_m8_disp(X86Register::Rcx, X86Register::Rax, n as i32)
                        );
                        emit!(self, test_reg_reg(X86Register::Rcx, X86Register::Rcx));
                        self.emit_jcc(Condition::NE, &fail);
                        let eq_value: i64 = if matches!(op, BinaryOp::Equal) { 1 } else { 0 };
                        emit!(self, mov_reg_imm(X86Register::Rax, eq_value));
                        self.emit_jmp(&end);
                        self.define_label(&fail);
                        emit!(self, mov_reg_imm(X86Register::Rax, 1 - eq_value));
                        self.define_label(&end);
                        return Ok(());
                    }
                }
            }
        }
        self.emit_named_call_values("strcmp", 2, 0, |s, i| {
            if i == 0 {
                s.gen_expr(left)
            } else {
                s.gen_expr(right)
            }
        })?;
        emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
        let cond = match op {
            BinaryOp::Equal => Condition::E,
            BinaryOp::NotEqual => Condition::NE,
            _ => Condition::E,
        };
        emit!(self, setcc(cond, X86Register::Al));
        emit!(self, movzx_r64_r8(X86Register::Rax, X86Register::Al));
        Ok(())
    }

    /// 若比较的一侧是字符串字面量，返回 (字面量, 另一侧)。
    fn cstr_literal_operand<'a>(
        left: &'a lir::Expression,
        right: &'a lir::Expression,
    ) -> Option<(&'a str, &'a lir::Expression)> {
        use lir::Expression;
        fn as_str_lit(e: &Expression) -> Option<&str> {
            match e {
                Expression::Literal(lir::Literal::String(s)) => Some(s.as_str()),
                Expression::Parenthesized(inner) => as_str_lit(inner),
                _ => None,
            }
        }
        if let Some(lit) = as_str_lit(left) {
            return Some((lit, right));
        }
        as_str_lit(right).map(|lit| (lit, left))
    }

    /// 条件跳转：比较表达式直接 `cmp` + `jcc`，省去 setcc/movzx/test。
    /// 只处理比较/取反比较；返回 false 时不发射任何指令，调用方回退。
    /// `gen_cond_jump` 能否直接为该条件生成分支（不经过布尔值物化）。
    /// 短路组合在递归生成前先整树确认，避免生成到一半才发现某个子条件
    /// 不受支持。
    fn cond_jump_supported(&self, expr: &lir::Expression) -> bool {
        use lir::{BinaryOp, Expression, UnaryOp};
        let mut e = expr;
        while let Expression::Parenthesized(inner) = e {
            e = inner;
        }
        if let Expression::Unary(UnaryOp::Not, inner) = e {
            return self.cond_jump_supported(inner);
        }
        let Expression::Binary(op, left, right) = e else {
            return !self.expr_is_float(e) && !self.expr_is_cstr(e) && Self::expr_is_pure(e);
        };
        match op {
            BinaryOp::LogicalAnd | BinaryOp::LogicalOr => {
                self.cond_jump_supported(left) && self.cond_jump_supported(right)
            }
            BinaryOp::Equal
            | BinaryOp::NotEqual
            | BinaryOp::LessThan
            | BinaryOp::LessThanEqual
            | BinaryOp::GreaterThan
            | BinaryOp::GreaterThanEqual => {
                let lf = self.expr_is_float(left);
                let rf = self.expr_is_float(right);
                // 字符串相等比较走 gen_cstr_compare，条件分支不支持。
                !(!lf
                    && !rf
                    && matches!(op, BinaryOp::Equal | BinaryOp::NotEqual)
                    && (self.expr_is_cstr(left) || self.expr_is_cstr(right)))
            }
            _ => false,
        }
    }

    /// 两侧都是浮点叶子时直接发射 ucomisd：左值在提升家时作为第一操作
    /// 数，右值用寄存器/帧槽/rip 常量操作数，省去搬进 xmm0/xmm1 的
    /// movapd。调用方负责随后发射 jcc 或 setcc；返回 false 表示操作数
    /// 不是可比较的叶子，调用方回退到通用求值路径。
    fn emit_float_leaf_compare(&mut self, left: &lir::Expression, right: &lir::Expression) -> bool {
        let (Some(lo), Some(ro)) = (
            self.float_leaf_operand(left),
            self.float_leaf_operand(right),
        ) else {
            return false;
        };
        let base = match lo {
            XmmOperand::Reg(r) => r,
            XmmOperand::RbpMem(disp) => {
                emit!(self, movsd_xmm_mem(0, X86Register::Rbp, disp));
                0
            }
            XmmOperand::RbpIdxMem(idx, disp) => {
                emit!(
                    self,
                    movsd_xmm_mem_idx8_disp(0, X86Register::Rbp, idx, disp)
                );
                0
            }
            XmmOperand::RipConst(bits) => {
                self.emit_movsd_const(0, bits);
                0
            }
        };
        match ro {
            XmmOperand::Reg(r) => emit!(self, ucomisd(base, r)),
            XmmOperand::RbpMem(disp) => {
                emit!(self, ucomisd_mem(base, X86Register::Rbp, disp))
            }
            XmmOperand::RbpIdxMem(idx, disp) => {
                emit!(self, ucomisd_mem_idx8(base, X86Register::Rbp, idx, disp))
            }
            XmmOperand::RipConst(bits) => {
                if self.avx {
                    let off = self.intern_f64(bits);
                    emit!(self, vucomisd_rip(base, 0));
                    let field = self.text.len() - 4;
                    self.relocations.push(ObjReloc {
                        offset: field as u64,
                        target: RelTarget::Section(SecKind::Rodata),
                        kind: RelKind::Pc32,
                        addend: off as i64 - 4,
                    });
                } else {
                    self.emit_movsd_const(1, bits);
                    emit!(self, ucomisd(base, 1));
                }
            }
        }
        true
    }

    fn gen_cond_jump(
        &mut self,
        expr: &lir::Expression,
        jump_if_true: bool,
        label: &str,
    ) -> NativeResult<bool> {
        use lir::{BinaryOp, Expression, UnaryOp};
        let mut e = expr;
        while let Expression::Parenthesized(inner) = e {
            e = inner;
        }
        if let Expression::Unary(UnaryOp::Not, inner) = e {
            return self.gen_cond_jump(inner, !jump_if_true, label);
        }
        // A bare boolean value (local/field) tests directly: `test reg,reg`.
        if !matches!(e, Expression::Binary(..)) {
            if !self.expr_is_float(e) && !self.expr_is_cstr(e) && !Self::expr_is_pure(e) {
                return Ok(false);
            }
            self.gen_expr(e)?;
            emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
            self.emit_jcc(
                if jump_if_true {
                    Condition::NE
                } else {
                    Condition::E
                },
                label,
            );
            return Ok(true);
        }
        let Expression::Binary(op, left, right) = e else {
            return Ok(false);
        };
        // 逻辑与/或条件：短路求值，直接生成真假分支，避免把布尔值物化，
        // 也避免每轮重新做 setcc/movzx 归一化。
        if matches!(op, BinaryOp::LogicalAnd | BinaryOp::LogicalOr) {
            if !self.cond_jump_supported(e) {
                return Ok(false);
            }
            let is_and = matches!(op, BinaryOp::LogicalAnd);
            let short_value = !is_and;
            if jump_if_true == short_value {
                // 命中短路值即可直接分支：两个操作数各自按同一方向分支。
                self.gen_cond_jump(left, jump_if_true, label)?;
                self.gen_cond_jump(right, jump_if_true, label)?;
            } else {
                // 左操作数命中短路值时跳过右操作数。
                let skip = self.new_label("cond_skip");
                self.gen_cond_jump(left, short_value, &skip)?;
                self.gen_cond_jump(right, jump_if_true, label)?;
                self.define_label(&skip);
            }
            return Ok(true);
        }
        let is_cmp = matches!(
            op,
            BinaryOp::Equal
                | BinaryOp::NotEqual
                | BinaryOp::LessThan
                | BinaryOp::LessThanEqual
                | BinaryOp::GreaterThan
                | BinaryOp::GreaterThanEqual
        );
        if !is_cmp {
            return Ok(false);
        }
        let lf = self.expr_is_float(left);
        let rf = self.expr_is_float(right);
        if !lf && !rf {
            if matches!(op, BinaryOp::Equal | BinaryOp::NotEqual)
                && (self.expr_is_cstr(left) || self.expr_is_cstr(right))
            {
                return Ok(false);
            }
            // 左值已在提升寄存器里时直接比较，省去搬进 rax 的一次移动。
            // 右值同样已提升时用寄存器-寄存器比较；否则右值若是 32 位
            // 立即数，直接与左寄存器比较。
            if let Some(lreg) = self.int_leaf_gpr(left) {
                let imm = Self::int_literal_value(right)
                    .filter(|v| *v >= i32::MIN as i64 && *v <= i32::MAX as i64);
                if let Some(v) = imm {
                    emit!(self, cmp_reg_imm32(lreg, v));
                    self.emit_jcc(Self::branch_cond_int(*op, jump_if_true), label);
                    return Ok(true);
                }
                if let Some(rreg) = self.int_leaf_gpr(right) {
                    emit!(self, cmp_reg_reg(lreg, rreg));
                    self.emit_jcc(Self::branch_cond_int(*op, jump_if_true), label);
                    return Ok(true);
                }
            }
            self.gen_expr(left)?;
            let imm = Self::int_literal_value(right)
                .filter(|v| *v >= i32::MIN as i64 && *v <= i32::MAX as i64);
            if let Some(v) = imm {
                emit!(self, cmp_reg_imm32(X86Register::Rax, v));
            } else if self.emit_leaf_to_reg(right, X86Register::Rcx)? {
                emit!(self, cmp_reg_reg(X86Register::Rax, X86Register::Rcx));
            } else {
                self.push(X86Register::Rax);
                self.gen_expr(right)?;
                emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                self.pop(X86Register::Rax);
                emit!(self, cmp_reg_reg(X86Register::Rax, X86Register::Rcx));
            }
            self.emit_jcc(Self::branch_cond_int(*op, jump_if_true), label);
            return Ok(true);
        }
        // 浮点比较：ucomisd 的标志位按无符号比较语义解释（与 gen_binary_float 一致）。
        // 两侧都是浮点叶子时直接把右值作为内存/寄存器操作数比较，省去
        // rax↔xmm 位模式往返；左值若已在 XMM 提升家里就直接作为第一操作数，
        // 不再先搬到 xmm0。
        if lf && rf && self.emit_float_leaf_compare(left, right) {
            self.emit_jcc(Self::branch_cond_float(*op, jump_if_true), label);
            return Ok(true);
        }
        // 非叶浮点操作数：左右各求值到 xmm0/xmm1 后直接比较，避免把
        // 位模式搬到 rax/rcx 再搬回 XMM。右子树（后求值）必须不破坏
        // 调用者保存的 XMM（无运行时慢路径），左值才能留在 xmm0。
        if !self.float_expr_may_clobber(right) {
            self.gen_float_to_xmm(left, 0)?;
            self.gen_float_to_xmm(right, 1)?;
            emit!(self, ucomisd(0, 1));
            self.emit_jcc(Self::branch_cond_float(*op, jump_if_true), label);
            return Ok(true);
        }
        self.gen_expr(left)?;
        if !self.emit_leaf_to_reg(right, X86Register::Rcx)? {
            self.push(X86Register::Rax);
            self.gen_expr(right)?;
            emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
            self.pop(X86Register::Rax);
        }
        if lf {
            emit!(self, movq_xmm_gpr(0, X86Register::Rax));
        } else {
            self.emit_cvtsi2sd_clean(0, X86Register::Rax);
        }
        if rf {
            emit!(self, movq_xmm_gpr(1, X86Register::Rcx));
        } else {
            self.emit_cvtsi2sd_clean(1, X86Register::Rcx);
        }
        emit!(self, ucomisd(0, 1));
        self.emit_jcc(Self::branch_cond_float(*op, jump_if_true), label);
        Ok(true)
    }

    /// 分支消除（条件传送）：把循环内
    /// `if (c1) { if (c2) { x = pure_expr } }`（各层均无 else）编译为
    /// 无分支序列——求每个条件的布尔值并合取到 r10，无条件求右值，
    /// 最后 `cmovne` 条件写回目标。仅当条件与右值都可安全推测执行
    /// （无调用、无内存访问、无除/取模等可能陷阱的运算）且目标是标量
    /// 局部量时启用，保证提前求值不会引入原本不存在的故障。
    fn try_gen_branchless_if(&mut self, if_stmt: &lir::IfStatement) -> NativeResult<bool> {
        use lir::{Expression, Statement};
        // 只在循环体内启用：冷代码保留分支减少代码体积与无条件求值。
        if self.loop_labels.is_empty() || if_stmt.else_branch.is_some() {
            return Ok(false);
        }
        let mut conds: Vec<&Expression> = vec![&if_stmt.condition];
        let mut body: &Statement = if_stmt.then_branch.as_ref();
        let (name, value) = loop {
            match body {
                Statement::If(inner) => {
                    if inner.else_branch.is_some() {
                        return Ok(false);
                    }
                    conds.push(&inner.condition);
                    body = inner.then_branch.as_ref();
                }
                Statement::Compound(block) => {
                    let mut stmts = block
                        .statements
                        .iter()
                        .filter(|s| !matches!(s, Statement::Empty));
                    let Some(only) = stmts.next() else {
                        return Ok(false);
                    };
                    if stmts.next().is_some() {
                        return Ok(false);
                    }
                    body = only;
                }
                Statement::Expression(Expression::Assign(target, value)) => {
                    let Expression::Variable(name) = Self::strip_parens(target) else {
                        return Ok(false);
                    };
                    break (name, value);
                }
                _ => return Ok(false),
            }
        };
        if self.float_branchless_target(name) {
            if conds.len() == 1 {
                return self.try_gen_branchless_float_if(name, value, conds[0]);
            }
            return Ok(false);
        }
        if !self.branchless_scalar_target(name)
            || self.expr_is_float(value)
            || !conds
                .iter()
                .all(|c| self.branchless_safe_expr(c) && !Self::expr_has_logical(c))
            || !self.branchless_safe_expr(value)
        {
            return Ok(false);
        }

        // 合取所有条件到 r10（0/1 布尔值）。
        self.gen_expr(conds[0])?;
        emit!(self, mov_reg_reg(X86Register::R10, X86Register::Rax));
        for cond in &conds[1..] {
            self.gen_expr(cond)?;
            emit!(self, and_reg_reg(X86Register::R10, X86Register::Rax));
        }
        // 无条件求右值；条件为假时 cmov 不落槽。掩码在 r10，
        // branchless_safe_expr 已排除会写 r10 的除法/调用/内存路径。
        self.gen_expr(value)?;
        emit!(self, test_reg_reg(X86Register::R10, X86Register::R10));
        if let Some(reg) = self.promoted.get(name).copied() {
            if reg != X86Register::Rax {
                emit!(self, cmovcc_reg_reg(Condition::NE, reg, X86Register::Rax));
            }
        } else {
            let offset = match self.local_offsets.get(name) {
                Some(&offset) => offset,
                None => {
                    // 声明被裁剪/尚未落槽：按需分配帧槽（与通用赋值一致）。
                    self.stack_size += 8;
                    let offset = self.stack_size as i32;
                    self.local_offsets.insert(name.clone(), offset);
                    offset
                }
            };
            self.load_local(X86Register::Rcx, offset);
            emit!(
                self,
                cmovcc_reg_reg(Condition::NE, X86Register::Rcx, X86Register::Rax)
            );
            self.store_local(offset, X86Register::Rcx);
        }
        Ok(true)
    }

    /// `if v > t { t = v }` / `if t < v { t = v }` 等钳制形态识别。
    /// 返回 Some(true) 表示取较大值、Some(false) 表示取较小值。
    fn clamp_float_select(
        name: &str,
        value: &lir::Expression,
        op: lir::BinaryOp,
        lhs: &lir::Expression,
        rhs: &lir::Expression,
    ) -> Option<bool> {
        use lir::{BinaryOp, Expression};
        let is_target = |e: &lir::Expression| matches!(Self::strip_parens(e), Expression::Variable(v) if v == name);
        let is_value = |e: &lir::Expression| Self::strip_parens(e) == Self::strip_parens(value);
        match op {
            // v > t，或 t < v：目标取两者较大值。
            BinaryOp::GreaterThan if is_value(lhs) && is_target(rhs) => Some(true),
            BinaryOp::LessThan if is_target(lhs) && is_value(rhs) => Some(true),
            // v < t，或 t > v：目标取两者较小值。
            BinaryOp::LessThan if is_value(lhs) && is_target(rhs) => Some(false),
            BinaryOp::GreaterThan if is_target(lhs) && is_value(rhs) => Some(false),
            _ => None,
        }
    }

    /// 用一条 VMAXSD/VMINSD 完成钳制：`t = max(v, t)` 或 `t = min(v, t)`。
    /// 第二源固定为旧值——任一侧为 NaN 时指令返回旧值，与原分支的
    /// “比较为假则保持原值”一致。
    fn emit_float_clamp(
        &mut self,
        name: &str,
        value: &lir::Expression,
        is_max: bool,
    ) -> NativeResult<()> {
        use lir::Expression;
        let vreg = match Self::strip_parens(value) {
            Expression::Variable(v) if self.promoted_xmm.contains_key(v) => self.promoted_xmm[v],
            _ => {
                self.gen_float_to_xmm(value, 0)?;
                0
            }
        };
        let emit_op = |cg: &mut Self, dest: u8, src: u8, old: u8| {
            if is_max {
                emit!(cg, vmaxsd_rr(dest, src, old));
            } else {
                emit!(cg, vminsd_rr(dest, src, old));
            }
        };
        if let Some(&home) = self.promoted_xmm.get(name) {
            emit_op(self, home, vreg, home);
            return Ok(());
        }
        let offset = match self.local_offsets.get(name) {
            Some(&offset) => offset,
            None => {
                self.stack_size += 8;
                let offset = self.stack_size as i32;
                self.local_offsets.insert(name.to_string(), offset);
                offset
            }
        };
        let slot = if vreg == 1 { 0 } else { 1 };
        emit!(self, movsd_xmm_mem(slot, X86Register::Rbp, -offset));
        emit_op(self, slot, vreg, slot);
        emit!(self, movsd_mem_xmm(X86Register::Rbp, -offset, slot));
        Ok(())
    }

    /// 无分支 if 的浮点目标资格：非全局的 f64 局部量（提升家或帧槽）。
    fn float_branchless_target(&self, name: &str) -> bool {
        if self.is_global_var(name) || self.promoted.contains_key(name) {
            return false;
        }
        self.local_and_param_types.get(name).is_some_and(|t| {
            matches!(
                Self::peel_qualified_ty(t),
                lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
            )
        })
    }

    /// 浮点无分支选择：`if a < b { t = v }` → 比较掩码 + VBLENDVPD。
    ///
    /// 有序比较谓词在无序（NaN）时为假，与原分支的条件语义一致；混合指令
    /// 保留旧值。比较两侧与结果值都要求是纯算术表达式（无调用、内存访问、
    /// 除法与赋值），因此无条件求值不会引入异常或可观察副作用。
    fn try_gen_branchless_float_if(
        &mut self,
        name: &str,
        value: &lir::Expression,
        cond: &lir::Expression,
    ) -> NativeResult<bool> {
        use lir::{BinaryOp, Expression};
        if self.float_scratch_limit < 4 {
            return Ok(false);
        }
        let Expression::Binary(op, l, r) = Self::strip_parens(cond) else {
            return Ok(false);
        };
        // 比较本身的类型是 Bool；要求两侧都是浮点表达式。
        if !self.expr_is_float(l) || !self.expr_is_float(r) {
            return Ok(false);
        }
        // `a > b` 等价于 `b < a`；取有序谓词：1 = LT、2 = LE。
        let (pred, lhs, rhs) = match op {
            BinaryOp::LessThan => (1u8, l.as_ref(), r.as_ref()),
            BinaryOp::LessThanEqual => (2u8, l.as_ref(), r.as_ref()),
            BinaryOp::GreaterThan => (1u8, r.as_ref(), l.as_ref()),
            BinaryOp::GreaterThanEqual => (2u8, r.as_ref(), l.as_ref()),
            _ => return Ok(false),
        };
        if !self.expr_is_float(value)
            || !self.branchless_safe_expr(lhs)
            || !self.branchless_safe_expr(rhs)
            || !self.branchless_safe_expr(value)
        {
            return Ok(false);
        }
        // `if v > t { t = v }` / `if v < t { t = v }` 这类钳制：无序
        // 时 VMAXSD/VMINSD 返回第二源（旧值），与“比较为假则不改写”的
        // 语义逐位一致，可收缩成一条指令。
        // 注意用未交换的原始操作数：后面为比较谓词把 `a > b` 重排成 `b < a`。
        if let Some(is_max) = Self::clamp_float_select(name, value, *op, l.as_ref(), r.as_ref()) {
            self.emit_float_clamp(name, value, is_max)?;
            return Ok(true);
        }
        // 比较两侧若已是提升家里的变量，直接用其家寄存器作为 VCMPSD 源，
        // 不再搬进暂存 xmm0/xmm1（暂存区 xmm0..3 与提升家不相交）。
        let lhs_reg = match self.promoted_float_home(lhs) {
            Some(home) => home,
            None => {
                self.gen_float_to_xmm(lhs, 0)?;
                0
            }
        };
        let rhs_reg = match self.promoted_float_home(rhs) {
            Some(home) => home,
            None => {
                self.gen_float_to_xmm(rhs, 1)?;
                1
            }
        };
        // 结果值恰好就是某个比较操作数（或已是提升家）时直接复用寄存器。
        let value_reg = if *value == *lhs {
            lhs_reg
        } else if *value == *rhs {
            rhs_reg
        } else if let Some(home) = self.promoted_float_home(value) {
            home
        } else {
            self.gen_float_to_xmm(value, 2)?;
            2
        };
        emit!(self, vcmpsd_pred(3, lhs_reg, rhs_reg, pred));
        if let Some(&home) = self.promoted_xmm.get(name) {
            emit!(self, vblendvpd_xmm(home, home, value_reg, 3));
        } else {
            let offset = match self.local_offsets.get(name) {
                Some(&offset) => offset,
                None => {
                    // 声明被裁剪/尚未落槽：按需分配帧槽（与通用赋值一致）。
                    self.stack_size += 8;
                    let offset = self.stack_size as i32;
                    self.local_offsets.insert(name.to_string(), offset);
                    offset
                }
            };
            // 目标可能在比较或结果值中被读取，旧值此时仍未被覆盖。
            let old = if value_reg == 0 { 1 } else { 0 };
            emit!(self, movsd_xmm_mem(old, X86Register::Rbp, -offset));
            emit!(self, vblendvpd_xmm(old, old, value_reg, 3));
            emit!(self, movsd_mem_xmm(X86Register::Rbp, -offset, old));
        }
        Ok(true)
    }

    /// 无分支 if 转换的目标检查：标量局部量（提升寄存器或 8 字节栈槽），
    /// 排除浮点 XMM home、数组/结构体等聚合类型与全局量。
    fn branchless_scalar_target(&self, name: &str) -> bool {
        if self.promoted_xmm.contains_key(name) || self.is_global_var(name) {
            return false;
        }
        let Some(ty) = self.local_and_param_types.get(name) else {
            return true;
        };
        fn scalar(ty: &lir::Type) -> bool {
            match ty {
                lir::Type::Qualified(_, inner) => scalar(inner),
                lir::Type::Void
                | lir::Type::Float
                | lir::Type::Double
                | lir::Type::LongDouble
                | lir::Type::Array(..)
                | lir::Type::Tuple(_)
                | lir::Type::FunctionPointer(..)
                | lir::Type::Named(_) => false,
                _ => true,
            }
        }
        scalar(ty)
    }

    /// 推测执行安全性：表达式中不含调用、内存读写、赋值/自增自减、
    /// 除/取模（除零会触发 #DE），也不含取地址等副作用形式。
    fn branchless_safe_expr(&self, e: &lir::Expression) -> bool {
        use lir::{BinaryOp, Expression, UnaryOp};
        match e {
            Expression::Literal(_) | Expression::Variable(_) => true,
            Expression::Parenthesized(inner) => self.branchless_safe_expr(inner),
            Expression::Unary(op, a) => {
                matches!(
                    op,
                    UnaryOp::Plus | UnaryOp::Minus | UnaryOp::Not | UnaryOp::BitNot
                ) && self.branchless_safe_expr(a)
            }
            Expression::Binary(op, l, r) => {
                !matches!(op, BinaryOp::Divide | BinaryOp::Modulo)
                    && self.branchless_safe_expr(l)
                    && self.branchless_safe_expr(r)
            }
            Expression::Cast(_, inner) => self.branchless_safe_expr(inner),
            _ => false,
        }
    }

    /// 条件表达式是否含逻辑与/或。把这类条件物化成 0/1 布尔值需要逐项
    /// setcc 与归一化；`gen_cond_jump` 的短路分支路径明显更省，故无分支
    /// if 转换只接受不含逻辑运算符的条件。
    fn expr_has_logical(e: &lir::Expression) -> bool {
        use lir::{BinaryOp, Expression, UnaryOp};
        match e {
            Expression::Parenthesized(inner) => Self::expr_has_logical(inner),
            Expression::Unary(UnaryOp::Not, inner) => Self::expr_has_logical(inner),
            Expression::Binary(op, l, r) => {
                matches!(op, BinaryOp::LogicalAnd | BinaryOp::LogicalOr)
                    || Self::expr_has_logical(l)
                    || Self::expr_has_logical(r)
            }
            Expression::Cast(_, inner) => Self::expr_has_logical(inner),
            _ => false,
        }
    }

    fn branch_cond_int(op: lir::BinaryOp, take_on_true: bool) -> Condition {
        use lir::BinaryOp::*;
        match (op, take_on_true) {
            (Equal, true) | (NotEqual, false) => Condition::E,
            (Equal, false) | (NotEqual, true) => Condition::NE,
            (LessThan, true) | (GreaterThanEqual, false) => Condition::L,
            (LessThan, false) | (GreaterThanEqual, true) => Condition::GE,
            (LessThanEqual, true) | (GreaterThan, false) => Condition::LE,
            (LessThanEqual, false) | (GreaterThan, true) => Condition::G,
            _ => Condition::E,
        }
    }

    fn branch_cond_float(op: lir::BinaryOp, take_on_true: bool) -> Condition {
        use lir::BinaryOp::*;
        match (op, take_on_true) {
            (Equal, true) | (NotEqual, false) => Condition::E,
            (Equal, false) | (NotEqual, true) => Condition::NE,
            (LessThan, true) | (GreaterThanEqual, false) => Condition::B,
            (LessThan, false) | (GreaterThanEqual, true) => Condition::AE,
            (LessThanEqual, true) | (GreaterThan, false) => Condition::BE,
            (LessThanEqual, false) | (GreaterThan, true) => Condition::A,
            _ => Condition::E,
        }
    }

    /// 表达式静态类型是否为浮点
    fn expr_is_float(&self, e: &lir::Expression) -> bool {
        fn unwrap_ty(ty: &lir::Type) -> &lir::Type {
            match ty {
                lir::Type::Qualified(_, inner) => unwrap_ty(inner),
                other => other,
            }
        }
        matches!(
            self.infer_expr_type(e).as_ref().map(unwrap_ty),
            Some(lir::Type::Float) | Some(lir::Type::Double) | Some(lir::Type::LongDouble)
        )
    }

    /// 整数 → double：先清零目标寄存器再转换。
    ///
    /// `cvtsi2sd xmm, r64` 只写低 64 位，目标高位的旧值构成对目标寄存器的
    /// 假依赖（微架构会等待上一次写该寄存器）。标量浮点运算只读取低 64 位，
    /// 因此先清零不改变语义，却能让相邻的独立转换/除法并行发射。
    fn emit_cvtsi2sd_clean(&mut self, dest: u8, gpr: X86Register) {
        emit!(self, xorps(dest, dest));
        emit!(self, cvtsi2sd(dest, gpr));
    }

    /// 求值浮点表达式树，结果放入 `xmm[dest]`。
    ///
    /// 与累加器约定（结果在 rax 的 f64 位模式）不同，中间结果留在 XMM
    /// 寄存器，避免每个二元运算的 rax↔xmm `movq` 往返与 push/pop。
    /// 整数子表达式就地 `cvtsi2sd`。仅依据 IR 形状与类型选择路径。
    ///
    /// 调用者保证：`xmm[0..dest)` 中的活跃值已由调用方按需溢出。
    /// 求值浮点表达式树，结果放入 `xmm[dest]`。AVX 可用时走三操作数路径。
    fn gen_float_to_xmm(&mut self, e: &lir::Expression, dest: u8) -> NativeResult<()> {
        // 浮点求值路径会发生中间发射，rax 复用候选立即失效。
        self.rax_pending = None;
        if self.avx {
            let cursor = if dest < self.float_scratch_limit {
                dest + 1
            } else {
                0
            };
            self.gen_float_to_xmm_avx(e, dest, cursor)
        } else {
            self.gen_float_to_xmm_sse(e, dest)
        }
    }

    fn gen_float_to_xmm_sse(&mut self, e: &lir::Expression, dest: u8) -> NativeResult<()> {
        self.rax_pending = None;
        use lir::Expression;
        let is_float = self.expr_is_float(e);
        match e {
            Expression::Literal(lit) if is_float => {
                let bits = match lit {
                    lir::Literal::Float(f) => (*f as f64).to_bits(),
                    lir::Literal::Double(f) => f.to_bits(),
                    _ => 0,
                };
                self.emit_movsd_const(dest, bits);
            }
            Expression::Literal(_) => {
                self.gen_expr(e)?;
                self.emit_cvtsi2sd_clean(dest, X86Register::Rax);
            }
            Expression::Parenthesized(inner) => self.gen_float_to_xmm(inner, dest)?,
            Expression::Variable(name) if is_float => {
                if let Some(&home) = self.promoted_xmm.get(name) {
                    if home != dest {
                        emit!(self, movapd_reg_reg(dest, home));
                    }
                } else if let Some(reg) = self.promoted.get(name).copied() {
                    emit!(self, movq_xmm_gpr(dest, reg));
                } else if let Some(&offset) = self.local_offsets.get(name) {
                    emit!(self, movsd_xmm_mem(dest, X86Register::Rbp, -offset));
                } else {
                    self.gen_expr(e)?;
                    emit!(self, movq_xmm_gpr(dest, X86Register::Rax));
                }
            }
            Expression::Member(obj, field) | Expression::PointerMember(obj, field) if is_float => {
                self.gen_expr(obj)?;
                let via_pointer = matches!(e, Expression::PointerMember(..));
                let offset = self
                    .resolve_field_offset(obj, field, via_pointer)
                    .unwrap_or(0);
                emit!(self, movsd_xmm_mem(dest, X86Register::Rax, offset as i32));
            }
            Expression::Dereference(ptr) if is_float => {
                self.gen_expr(ptr)?;
                emit!(self, movsd_xmm_mem(dest, X86Register::Rax, 0));
            }
            Expression::Index(arr, idx) if is_float => {
                if !self.gen_fixed_array_index_to_xmm(arr, idx, dest)? {
                    self.gen_expr(e)?;
                    emit!(self, movq_xmm_gpr(dest, X86Register::Rax));
                }
            }
            Expression::Binary(op, left, right)
                if is_float
                    && matches!(
                        op,
                        lir::BinaryOp::Add
                            | lir::BinaryOp::Subtract
                            | lir::BinaryOp::Multiply
                            | lir::BinaryOp::Divide
                    ) =>
            {
                self.gen_float_binary_xmm(*op, left, right, dest)?;
            }
            Expression::Unary(lir::UnaryOp::Plus, inner) if is_float => {
                self.gen_float_to_xmm(inner, dest)?;
            }
            Expression::Cast(_, inner) if is_float => {
                if self.expr_is_float(inner) {
                    self.gen_float_to_xmm(inner, dest)?;
                } else {
                    self.gen_expr(inner)?;
                    self.emit_cvtsi2sd_clean(dest, X86Register::Rax);
                }
            }
            Expression::Call(callee, args) if is_float => {
                if let Expression::Variable(f) = callee.as_ref() {
                    // sqrt 内联为单条 SQRTSD，避免 rax 位模式往返。
                    if f == "sqrt" && args.len() == 1 && self.expr_is_float(&args[0]) {
                        self.gen_float_to_xmm_sse(&args[0], dest)?;
                        emit!(self, sqrtsd(dest, dest));
                        return Ok(());
                    }
                    // 已证明列表的无检查 double 读取可以直接落进目标 XMM，
                    // 省去“槽 → rax → xmm”的位模式搬运。
                    if (f == "x_list_get_double_unchecked" || f == "x_list_get_double")
                        && self.try_emit_list_primitive_into(f, args, Some(dest), None)?
                    {
                        return Ok(());
                    }
                }
                self.gen_expr(e)?;
                emit!(self, movq_xmm_gpr(dest, X86Register::Rax));
            }
            _ => {
                // 通用回退：gen_expr 把值留在 rax 的 f64 位模式里。
                // 整数子表达式（混合算术）需要转换为 double。
                self.gen_expr(e)?;
                if is_float {
                    emit!(self, movq_xmm_gpr(dest, X86Register::Rax));
                } else {
                    self.emit_cvtsi2sd_clean(dest, X86Register::Rax);
                }
            }
        }
        Ok(())
    }

    // ========================================================================
    // AVX（VEX 三元）浮点求值
    // ========================================================================

    fn host_has_avx() -> bool {
        #[cfg(target_arch = "x86_64")]
        {
            std::arch::is_x86_feature_detected!("avx")
        }
        #[cfg(not(target_arch = "x86_64"))]
        {
            false
        }
    }

    fn host_has_popcnt() -> bool {
        #[cfg(target_arch = "x86_64")]
        {
            std::arch::is_x86_feature_detected!("popcnt")
        }
        #[cfg(not(target_arch = "x86_64"))]
        {
            false
        }
    }

    /// 全程序扫描：把函数体符合 SWAR popcount 惯用式的函数登记下来，
    /// 调用点发射单条 POPCNT。
    fn classify_popcount_fns(&mut self) {
        if !self.has_popcnt {
            return;
        }
        let mut hits = Vec::new();
        for (name, f) in &self.func_defs {
            if let Some(kind) = Self::popcount_kind(f) {
                hits.push((name.clone(), kind));
            }
        }
        for (name, kind) in hits {
            self.popcount_fns.insert(name, kind);
        }
    }

    /// 匹配 SWAR popcount 惯用式，返回位宽。
    ///
    /// 形态（LIR 语句序列，`v` 为同一局部量）：
    /// ```text
    /// v = x;
    /// v = v - ((v >>> 1) & M1);
    /// v = (v & M2) + ((v >>> 2) & M2);
    /// v = (v + (v >>> 4)) & M4;
    /// return ((v * MUL) & 0xFFFFFFFF) >>> 24;   // 32 位
    /// return (v * MUL) >>> 56;                   // 64 位
    /// ```
    /// 该惯用式的值与“对低 32/64 位做 popcount”逐位一致（各步按位运算
    /// 不会把高位带入结果），因此调用点可以用一条 POPCNT 替代。
    fn popcount_kind(f: &lir::Function) -> Option<PopcountKind> {
        use lir::{Expression, Statement};
        if f.parameters.len() != 1 {
            return None;
        }
        let param = &f.parameters[0].name;
        let mut v: Option<&str> = None;
        let mut step = 0usize;
        let mut ret: Option<&Expression> = None;
        for stmt in &f.body.statements {
            match stmt {
                Statement::Empty => {}
                Statement::Variable(d) if d.initializer.is_none() => {}
                Statement::Expression(Expression::Assign(target, value)) => {
                    let Expression::Variable(name) = Self::strip_parens(target) else {
                        return None;
                    };
                    if step == 0 {
                        let Expression::Variable(p) = Self::strip_parens(value) else {
                            return None;
                        };
                        if p != param {
                            return None;
                        }
                        v = Some(name.as_str());
                    } else {
                        let v = v?;
                        if name != v {
                            return None;
                        }
                        let matched = match step {
                            1 => {
                                Self::pc_step1(value, v, 0x5555_5555_5555_5555)
                                    || Self::pc_step1(value, v, 0x5555_5555)
                            }
                            2 => {
                                Self::pc_step2(value, v, 0x3333_3333_3333_3333)
                                    || Self::pc_step2(value, v, 0x3333_3333)
                            }
                            3 => {
                                Self::pc_step3(value, v, 0x0F0F_0F0F_0F0F_0F0F)
                                    || Self::pc_step3(value, v, 0x0F0F_0F0F)
                            }
                            _ => return None,
                        };
                        if !matched {
                            return None;
                        }
                    }
                    step += 1;
                }
                Statement::Return(Some(e)) if ret.is_none() => ret = Some(e),
                _ => return None,
            }
        }
        if step != 4 {
            return None;
        }
        let v = v?;
        let ret = ret?;
        if Self::pc_final(ret, v, 0x0101_0101, Some(0xFFFF_FFFF), 24) {
            Some(PopcountKind::Bits32)
        } else if Self::pc_final(ret, v, 0x0101_0101_0101_0101, None, 56) {
            Some(PopcountKind::Bits64)
        } else {
            None
        }
    }

    fn pc_var(e: &lir::Expression, v: &str) -> bool {
        matches!(Self::strip_parens(e), lir::Expression::Variable(n) if n == v)
    }

    fn pc_shift(e: &lir::Expression, v: &str, k: i64) -> bool {
        use lir::{BinaryOp, Expression};
        let Expression::Binary(op, a, b) = Self::strip_parens(e) else {
            return false;
        };
        matches!(op, BinaryOp::RightShift | BinaryOp::RightShiftArithmetic)
            && Self::pc_var(a, v)
            && Self::int_literal_value(b) == Some(k)
    }

    /// `v - ((v >>> 1) & M1)`
    fn pc_step1(e: &lir::Expression, v: &str, m1: i64) -> bool {
        use lir::{BinaryOp, Expression};
        let Expression::Binary(BinaryOp::Subtract, a, b) = Self::strip_parens(e) else {
            return false;
        };
        if !Self::pc_var(a, v) {
            return false;
        }
        let Expression::Binary(BinaryOp::BitAnd, s, m) = Self::strip_parens(b) else {
            return false;
        };
        Self::pc_shift(s, v, 1) && Self::int_literal_value(m) == Some(m1)
    }

    /// `(v & M2) + ((v >>> 2) & M2)`
    fn pc_step2(e: &lir::Expression, v: &str, m2: i64) -> bool {
        use lir::{BinaryOp, Expression};
        let Expression::Binary(BinaryOp::Add, l, r) = Self::strip_parens(e) else {
            return false;
        };
        let Expression::Binary(BinaryOp::BitAnd, a, am) = Self::strip_parens(l) else {
            return false;
        };
        let Expression::Binary(BinaryOp::BitAnd, b, bm) = Self::strip_parens(r) else {
            return false;
        };
        if Self::int_literal_value(am) != Some(m2) || Self::int_literal_value(bm) != Some(m2) {
            return false;
        }
        (Self::pc_var(a, v) && Self::pc_shift(b, v, 2))
            || (Self::pc_var(b, v) && Self::pc_shift(a, v, 2))
    }

    /// `(v + (v >>> 4)) & M4`
    fn pc_step3(e: &lir::Expression, v: &str, m4: i64) -> bool {
        use lir::{BinaryOp, Expression};
        let Expression::Binary(BinaryOp::BitAnd, a, m) = Self::strip_parens(e) else {
            return false;
        };
        let Expression::Binary(BinaryOp::Add, l, r) = Self::strip_parens(a) else {
            return false;
        };
        Self::int_literal_value(m) == Some(m4) && Self::pc_var(l, v) && Self::pc_shift(r, v, 4)
    }

    /// `((v * MUL) & MASK) >>> S`（MASK 为 None 时只匹配 `(v * MUL) >>> S`）。
    fn pc_final(e: &lir::Expression, v: &str, mul: i64, mask: Option<i64>, shift: i64) -> bool {
        use lir::{BinaryOp, Expression};
        let Expression::Binary(op, a, b) = Self::strip_parens(e) else {
            return false;
        };
        if !matches!(op, BinaryOp::RightShift | BinaryOp::RightShiftArithmetic)
            || Self::int_literal_value(b) != Some(shift)
        {
            return false;
        }
        let prod = match (mask, Self::strip_parens(a)) {
            (Some(m), Expression::Binary(BinaryOp::BitAnd, p, mk)) => {
                if Self::int_literal_value(mk) != Some(m) {
                    return false;
                }
                Self::strip_parens(p)
            }
            (None, _) => Self::strip_parens(a),
            _ => return false,
        };
        let Expression::Binary(BinaryOp::Multiply, x, y) = prod else {
            return false;
        };
        Self::pc_var(x, v) && Self::int_literal_value(y) == Some(mul)
    }

    /// 浮点叶子 → 单条指令可直接使用的操作数。仅限不会求值出临时寄存器
    /// 的形态：字面量、提升寄存器里的局部量、未提升的局部量栈槽。
    fn float_leaf_operand(&self, e: &lir::Expression) -> Option<XmmOperand> {
        use lir::Expression;
        match e {
            Expression::Parenthesized(inner) => self.float_leaf_operand(inner),
            Expression::Unary(lir::UnaryOp::Plus, inner) => self.float_leaf_operand(inner),
            Expression::Cast(_, inner) if self.expr_is_float(inner) => {
                self.float_leaf_operand(inner)
            }
            Expression::Literal(lit) => {
                let bits = match lit {
                    lir::Literal::Float(f) => (*f as f64).to_bits(),
                    lir::Literal::Double(f) => f.to_bits(),
                    _ => return None,
                };
                Some(XmmOperand::RipConst(bits))
            }
            Expression::Variable(name) if self.expr_is_float(e) => {
                if let Some(&home) = self.promoted_xmm.get(name) {
                    Some(XmmOperand::Reg(home))
                } else {
                    self.local_offsets
                        .get(name)
                        .map(|&off| XmmOperand::RbpMem(-off))
                }
            }
            // 定长栈数组 + 编译期常量下标：元素落在确定的帧槽，可直接作为
            // 内存操作数（`m[0]`、`pw[12]` 等矩阵/向量元素读取）。
            Expression::Index(arr, idx) if self.expr_is_float(e) => {
                let Expression::Variable(name) = arr.as_ref() else {
                    return None;
                };
                if !matches!(
                    self.local_and_param_types.get(name),
                    Some(lir::Type::Array(_, Some(_)))
                ) || self.array_params.contains(name)
                {
                    return None;
                }
                let &off = self.local_offsets.get(name)?;
                let elem_size = self
                    .index_elem_type(arr)
                    .map(|t| self.type_size(&t))
                    .unwrap_or(8) as i64;
                if let Some(k) = Self::int_literal_value(idx) {
                    let disp = k.checked_mul(elem_size)?;
                    let disp = i32::try_from(disp).ok()?;
                    return Some(XmmOperand::RbpMem(-off + disp));
                }
                // 动态下标：提升整数寄存器可直接作 SIB 索引。
                if elem_size != 8 {
                    return None;
                }
                let (reg, disp) = self.promoted_index_reg(idx)?;
                Some(XmmOperand::RbpIdxMem(reg, -off + disp))
            }
            _ => None,
        }
    }

    /// 裸浮点变量若在提升家里，返回其 XMM 家号（无分支选择/比较直接引用）。
    fn promoted_float_home(&self, e: &lir::Expression) -> Option<u8> {
        match Self::strip_parens(e) {
            lir::Expression::Variable(name) => self.promoted_xmm.get(name).copied(),
            _ => None,
        }
    }

    /// 表达式是否只读取状态、可在不改变语义的前提下与另一个纯叶子的读取
    /// 交换顺序。只承认编译期生成的只读运行时助手（列表直读、字符串读取）
    /// 与数学内建；用户调用和赋值一律视为不可重排。
    fn float_expr_readonly(&self, e: &lir::Expression) -> bool {
        use lir::Expression;
        match e {
            Expression::Literal(_) | Expression::Variable(_) => true,
            Expression::Parenthesized(i) | Expression::Cast(_, i) => self.float_expr_readonly(i),
            Expression::Unary(op, i) => {
                !matches!(
                    op,
                    lir::UnaryOp::PreIncrement
                        | lir::UnaryOp::PreDecrement
                        | lir::UnaryOp::PostIncrement
                        | lir::UnaryOp::PostDecrement
                ) && self.float_expr_readonly(i)
            }
            Expression::Binary(_, l, r) => {
                self.float_expr_readonly(l) && self.float_expr_readonly(r)
            }
            Expression::Member(o, _)
            | Expression::PointerMember(o, _)
            | Expression::Dereference(o) => self.float_expr_readonly(o),
            Expression::Index(a, i) => self.float_expr_readonly(a) && self.float_expr_readonly(i),
            Expression::Call(callee, args) => {
                let pure_callee = matches!(
                    callee.as_ref(),
                    Expression::Variable(name) if matches!(
                        name.as_str(),
                        "x_list_get_int"
                            | "x_list_get_int_unchecked"
                            | "x_list_get_double"
                            | "x_list_get_double_unchecked"
                            | "x_list_get_str"
                            | "x_list_get_ptr"
                            | "x_str_char_at"
                            | "strlen"
                            | "sqrt"
                            | "fabs"
                    )
                );
                pure_callee && args.iter().all(|a| self.float_expr_readonly(a))
            }
            _ => false,
        }
    }

    /// 发射 `dest = src1 <op> rhs`；rhs 可以是寄存器、栈槽或常量池。
    fn emit_avx_op(&mut self, op: lir::BinaryOp, dest: u8, src1: u8, rhs: XmmOperand) {
        use lir::BinaryOp as B;
        match rhs {
            XmmOperand::Reg(r) => self.emit_avx_op_reg(op, dest, src1, r),
            XmmOperand::RbpMem(disp) => match op {
                B::Add => emit!(self, vaddsd_rm(dest, src1, X86Register::Rbp, disp)),
                B::Subtract => emit!(self, vsubsd_rm(dest, src1, X86Register::Rbp, disp)),
                B::Multiply => emit!(self, vmulsd_rm(dest, src1, X86Register::Rbp, disp)),
                B::Divide => emit!(self, vdivsd_rm(dest, src1, X86Register::Rbp, disp)),
                _ => {}
            },
            XmmOperand::RbpIdxMem(index, disp) => match op {
                B::Add => emit!(
                    self,
                    vaddsd_rm_idx8(dest, src1, X86Register::Rbp, index, disp)
                ),
                B::Subtract => {
                    emit!(
                        self,
                        vsubsd_rm_idx8(dest, src1, X86Register::Rbp, index, disp)
                    )
                }
                B::Multiply => {
                    emit!(
                        self,
                        vmulsd_rm_idx8(dest, src1, X86Register::Rbp, index, disp)
                    )
                }
                B::Divide => {
                    emit!(
                        self,
                        vdivsd_rm_idx8(dest, src1, X86Register::Rbp, index, disp)
                    )
                }
                _ => {}
            },
            XmmOperand::RipConst(bits) => {
                let off = self.intern_f64(bits);
                match op {
                    B::Add => emit!(self, vaddsd_rip(dest, src1, 0)),
                    B::Subtract => emit!(self, vsubsd_rip(dest, src1, 0)),
                    B::Multiply => emit!(self, vmulsd_rip(dest, src1, 0)),
                    B::Divide => emit!(self, vdivsd_rip(dest, src1, 0)),
                    _ => {}
                }
                let field = self.text.len() - 4;
                self.relocations.push(ObjReloc {
                    offset: field as u64,
                    target: RelTarget::Section(SecKind::Rodata),
                    kind: RelKind::Pc32,
                    addend: off as i64 - 4,
                });
            }
        }
    }

    fn emit_avx_op_reg(&mut self, op: lir::BinaryOp, dest: u8, src1: u8, src2: u8) {
        use lir::BinaryOp as B;
        match op {
            B::Add => emit!(self, vaddsd_rr(dest, src1, src2)),
            B::Subtract => emit!(self, vsubsd_rr(dest, src1, src2)),
            B::Multiply => emit!(self, vmulsd_rr(dest, src1, src2)),
            B::Divide => emit!(self, vdivsd_rr(dest, src1, src2)),
            _ => {}
        }
    }

    /// AVX 浮点二元运算：优先把叶子操作数直接并入指令。
    ///
    /// 求值顺序保持源码的从左到右：只有左操作数是纯叶子、右子树只读时，
    /// 才先算右子树再以左侧寄存器为第一源（交换的只是无副作用的读取）。
    fn gen_float_binary_avx(
        &mut self,
        op: lir::BinaryOp,
        left: &lir::Expression,
        right: &lir::Expression,
        dest: u8,
        cursor: u8,
    ) -> NativeResult<()> {
        use lir::BinaryOp as B;
        let commutative = matches!(op, B::Add | B::Multiply);
        let limit = self.float_scratch_limit;

        let l_leaf = self.float_leaf_operand(left);
        let r_leaf = self.float_leaf_operand(right);

        // 两侧都是叶子：能直接编码成一条 VEX 指令。
        if let (Some(l), Some(r)) = (l_leaf, r_leaf) {
            match (l, r) {
                (XmmOperand::Reg(rl), _) => {
                    self.emit_avx_op(op, dest, rl, r);
                    return Ok(());
                }
                (_, XmmOperand::Reg(rr)) if commutative => {
                    self.emit_avx_op(op, dest, rr, l);
                    return Ok(());
                }
                _ => {
                    self.gen_float_to_xmm_avx(left, dest, cursor)?;
                    self.emit_avx_op(op, dest, dest, r);
                    return Ok(());
                }
            }
        }

        // 右侧是叶子：先左后右，合并为 dest = dest <op> leaf。
        if let Some(r) = r_leaf {
            self.gen_float_to_xmm_avx(left, dest, cursor)?;
            self.emit_avx_op(op, dest, dest, r);
            return Ok(());
        }

        // 左侧是叶子、右侧只读：先把右侧算进 dest（只读可安全提前），
        // 再以左侧为第一源完成三操作数运算，左叶子只求值一次。
        if let Some(l) = l_leaf {
            if self.float_expr_readonly(right) {
                match l {
                    XmmOperand::Reg(rl) => {
                        self.gen_float_to_xmm_avx(right, dest, cursor)?;
                        self.emit_avx_op_reg(op, dest, rl, dest);
                        return Ok(());
                    }
                    other if commutative => {
                        self.gen_float_to_xmm_avx(right, dest, cursor)?;
                        self.emit_avx_op(op, dest, dest, other);
                        return Ok(());
                    }
                    // 非交换且左叶子是内存/常量：右值先入 dest，再把左叶子
                    // 装入暂存 cursor 作第一源。旧路径在这里丢弃已算出的
                    // 右值并重复求值一次（子表达式可能很贵）。
                    other if cursor < limit => {
                        self.gen_float_to_xmm_avx(right, dest, cursor)?;
                        match other {
                            XmmOperand::RbpMem(disp) => {
                                emit!(self, movsd_xmm_mem(cursor, X86Register::Rbp, disp))
                            }
                            XmmOperand::RbpIdxMem(idx, disp) => emit!(
                                self,
                                movsd_xmm_mem_idx8_disp(cursor, X86Register::Rbp, idx, disp)
                            ),
                            XmmOperand::RipConst(bits) => self.emit_movsd_const(cursor, bits),
                            XmmOperand::Reg(_) => unreachable!(),
                        }
                        self.emit_avx_op_reg(op, dest, cursor, dest);
                        return Ok(());
                    }
                    _ => {}
                }
            }
        }

        // 通用：左 → dest，右 → cursor，再合并。右子树可能调用或暂存不足时
        // 走溢出路径，保证左值与祖先值不被破坏。
        if self.float_expr_may_clobber(right) || cursor >= limit {
            return self.gen_float_binary_avx_spill(op, left, right, dest, cursor);
        }
        self.gen_float_to_xmm_avx(left, dest, cursor)?;
        self.gen_float_to_xmm_avx(right, cursor, cursor + 1)?;
        self.emit_avx_op_reg(op, dest, dest, cursor);
        Ok(())
    }

    /// AVX 溢出路径：左值先入 dest（保持顺序），保存活动窗口 xmm[0..=dest]
    /// 后按通用路径求右值，用内存操作数完成运算。`cursor` 仅为接口一致保留。
    /// 活跃值只有祖先（< dest）与左值（dest）；dest+1 以上是求值暂存，无需保存。
    fn gen_float_binary_avx_spill(
        &mut self,
        op: lir::BinaryOp,
        left: &lir::Expression,
        right: &lir::Expression,
        dest: u8,
        _cursor: u8,
    ) -> NativeResult<()> {
        self.gen_float_to_xmm_avx(left, dest, _cursor)?;
        let mut saved: Vec<(u8, i32)> = Vec::with_capacity(dest as usize + 1);
        for r in 0..=dest {
            self.stack_size += 8;
            let slot = self.stack_size as i32;
            emit!(self, movsd_mem_xmm(X86Register::Rbp, -slot, r));
            saved.push((r, slot));
        }
        self.stack_size += 8;
        let rhs_slot = self.stack_size as i32;
        if self.expr_is_float(right) {
            // 浮点右值直接求值到 xmm0（左值已入槽，暂存寄存器可覆盖）。
            self.gen_float_to_xmm_avx(right, 0, 1)?;
        } else {
            self.gen_expr(right)?;
            self.emit_cvtsi2sd_clean(0, X86Register::Rax);
        }
        emit!(self, movsd_mem_xmm(X86Register::Rbp, -rhs_slot, 0));
        for (r, slot) in &saved {
            emit!(self, movsd_xmm_mem(*r, X86Register::Rbp, -*slot));
        }
        self.emit_avx_op(op, dest, dest, XmmOperand::RbpMem(-rhs_slot));
        Ok(())
    }

    /// 保存调用者可见、且位于目标寄存器之下的浮点活动窗口 `xmm[0..d)`
    /// （只含易失寄存器）。慢路径调用返回后恢复，使外层活跃的浮点中间值
    /// 不被破坏；目标寄存器本身不保存（其结果将被返回值覆盖）。
    fn save_live_xmm_below(&mut self, d: u8) -> Vec<(u8, i32)> {
        if d == 0 {
            return Vec::new();
        }
        let last = d - 1;
        let upto = if self.is_windows() { last.min(5) } else { last };
        let mut saved = Vec::with_capacity(upto as usize + 1);
        for r in 0..=upto {
            self.stack_size += 8;
            let slot = self.stack_size as i32;
            emit!(self, movsd_mem_xmm(X86Register::Rbp, -slot, r));
            saved.push((r, slot));
        }
        saved
    }

    fn restore_live_xmm(&mut self, saved: &[(u8, i32)]) {
        for (r, slot) in saved {
            emit!(self, movsd_xmm_mem(*r, X86Register::Rbp, -*slot));
        }
    }

    /// AVX 版浮点求值：与 `gen_float_to_xmm_sse` 相同的叶子/回退规则，
    /// 二元算术交给三操作数路径。`cursor` 是右子树可用的最低暂存寄存器。
    fn gen_float_to_xmm_avx(
        &mut self,
        e: &lir::Expression,
        dest: u8,
        cursor: u8,
    ) -> NativeResult<()> {
        self.rax_pending = None;
        use lir::Expression;
        let is_float = self.expr_is_float(e);
        match e {
            Expression::Literal(lit) if is_float => {
                let bits = match lit {
                    lir::Literal::Float(f) => (*f as f64).to_bits(),
                    lir::Literal::Double(f) => f.to_bits(),
                    _ => 0,
                };
                self.emit_movsd_const(dest, bits);
            }
            Expression::Literal(_) => {
                self.gen_expr(e)?;
                self.emit_cvtsi2sd_clean(dest, X86Register::Rax);
            }
            Expression::Parenthesized(inner) => self.gen_float_to_xmm_avx(inner, dest, cursor)?,
            Expression::Variable(name) if is_float => {
                if let Some(&home) = self.promoted_xmm.get(name) {
                    if home != dest {
                        emit!(self, movapd_reg_reg(dest, home));
                    }
                } else if let Some(reg) = self.promoted.get(name).copied() {
                    emit!(self, movq_xmm_gpr(dest, reg));
                } else if let Some(&offset) = self.local_offsets.get(name) {
                    emit!(self, movsd_xmm_mem(dest, X86Register::Rbp, -offset));
                } else {
                    self.gen_expr(e)?;
                    emit!(self, movq_xmm_gpr(dest, X86Register::Rax));
                }
            }
            Expression::Member(obj, field) | Expression::PointerMember(obj, field) if is_float => {
                self.gen_expr(obj)?;
                let via_pointer = matches!(e, Expression::PointerMember(..));
                let offset = self
                    .resolve_field_offset(obj, field, via_pointer)
                    .unwrap_or(0);
                emit!(self, movsd_xmm_mem(dest, X86Register::Rax, offset as i32));
            }
            Expression::Dereference(ptr) if is_float => {
                self.gen_expr(ptr)?;
                emit!(self, movsd_xmm_mem(dest, X86Register::Rax, 0));
            }
            Expression::Index(arr, idx) if is_float => {
                if !self.gen_fixed_array_index_to_xmm(arr, idx, dest)? {
                    self.gen_expr(e)?;
                    emit!(self, movq_xmm_gpr(dest, X86Register::Rax));
                }
            }
            Expression::Binary(op, left, right)
                if is_float
                    && matches!(
                        op,
                        lir::BinaryOp::Add
                            | lir::BinaryOp::Subtract
                            | lir::BinaryOp::Multiply
                            | lir::BinaryOp::Divide
                    ) =>
            {
                self.gen_float_binary_avx(*op, left, right, dest, cursor)?;
            }
            Expression::Unary(lir::UnaryOp::Plus, inner) if is_float => {
                self.gen_float_to_xmm_avx(inner, dest, cursor)?;
            }
            Expression::Cast(_, inner) if is_float => {
                if self.expr_is_float(inner) {
                    self.gen_float_to_xmm_avx(inner, dest, cursor)?;
                } else {
                    self.gen_expr(inner)?;
                    self.emit_cvtsi2sd_clean(dest, X86Register::Rax);
                }
            }
            Expression::Call(callee, args) if is_float => {
                if let Expression::Variable(f) = callee.as_ref() {
                    if f == "sqrt" && args.len() == 1 && self.expr_is_float(&args[0]) {
                        self.gen_float_to_xmm_avx(&args[0], dest, cursor)?;
                        emit!(self, sqrtsd(dest, dest));
                        return Ok(());
                    }
                    if f == "fabs"
                        && args.len() == 1
                        && self.expr_is_float(&args[0])
                        && !self.defined_functions.contains(f)
                    {
                        self.gen_float_to_xmm_avx(&args[0], dest, cursor)?;
                        self.emit_float_abs(dest);
                        return Ok(());
                    }
                    if (f == "x_list_get_double_unchecked" || f == "x_list_get_double")
                        && self.try_emit_list_primitive_into(f, args, Some(dest), None)?
                    {
                        return Ok(());
                    }
                }
                self.gen_expr(e)?;
                emit!(self, movq_xmm_gpr(dest, X86Register::Rax));
            }
            _ => {
                self.gen_expr(e)?;
                if is_float {
                    emit!(self, movq_xmm_gpr(dest, X86Register::Rax));
                } else {
                    self.emit_cvtsi2sd_clean(dest, X86Register::Rax);
                }
            }
        }
        Ok(())
    }

    /// 把“叶子形状”的浮点表达式直接求值到指定 XMM（不经过 xmm0 中转）。
    ///
    /// 只处理不会动用 dest+1 暂存的形态：字面量、变量、字段/解引用、以及
    /// 已证明列表的无检查 double 读取。其它形态返回 false，由调用方按
    /// 通用路径求值后再搬到目标寄存器。
    fn gen_float_leaf_to_xmm(&mut self, e: &lir::Expression, dest: u8) -> NativeResult<bool> {
        self.rax_pending = None;
        use lir::Expression;
        match e {
            Expression::Literal(lit) => {
                let bits = match lit {
                    lir::Literal::Float(f) => Some((*f as f64).to_bits()),
                    lir::Literal::Double(f) => Some(f.to_bits()),
                    _ => None,
                };
                match bits {
                    Some(bits) => {
                        self.emit_movsd_const(dest, bits);
                        Ok(true)
                    }
                    None => Ok(false),
                }
            }
            Expression::Parenthesized(inner) => self.gen_float_leaf_to_xmm(inner, dest),
            Expression::Unary(lir::UnaryOp::Plus, inner) => self.gen_float_leaf_to_xmm(inner, dest),
            Expression::Cast(_, inner) if self.expr_is_float(inner) => {
                self.gen_float_leaf_to_xmm(inner, dest)
            }
            Expression::Variable(name) if self.expr_is_float(e) => {
                if let Some(&home) = self.promoted_xmm.get(name) {
                    if home != dest {
                        emit!(self, movapd_reg_reg(dest, home));
                    }
                } else if let Some(reg) = self.promoted.get(name).copied() {
                    emit!(self, movq_xmm_gpr(dest, reg));
                } else if let Some(&offset) = self.local_offsets.get(name) {
                    emit!(self, movsd_xmm_mem(dest, X86Register::Rbp, -offset));
                } else {
                    return Ok(false);
                }
                Ok(true)
            }
            Expression::Member(obj, field) if self.expr_is_float(e) => {
                // 直接寻址装载：基址在 rax，字段值以 movsd 进目标 XMM。
                // （不能走 gen_expr + movq 位模式搬运。）
                self.gen_expr(obj)?;
                let offset = self.resolve_field_offset(obj, field, false).unwrap_or(0);
                emit!(self, movsd_xmm_mem(dest, X86Register::Rax, offset as i32));
                Ok(true)
            }
            Expression::PointerMember(obj, field) if self.expr_is_float(e) => {
                self.gen_expr(obj)?;
                let offset = self.resolve_field_offset(obj, field, true).unwrap_or(0);
                emit!(self, movsd_xmm_mem(dest, X86Register::Rax, offset as i32));
                Ok(true)
            }
            Expression::Dereference(ptr) if self.expr_is_float(e) => {
                self.gen_expr(ptr)?;
                emit!(self, movsd_xmm_mem(dest, X86Register::Rax, 0));
                Ok(true)
            }
            Expression::Index(arr, idx) if self.expr_is_float(e) => {
                self.gen_fixed_array_index_to_xmm(arr, idx, dest)
            }
            Expression::Call(callee, args) if self.expr_is_float(e) => {
                if let Expression::Variable(f) = callee.as_ref() {
                    if (f == "x_list_get_double_unchecked" || f == "x_list_get_double")
                        && self.try_emit_list_primitive_into(f, args, Some(dest), None)?
                    {
                        return Ok(true);
                    }
                }
                Ok(false)
            }
            _ => Ok(false),
        }
    }

    /// 二元浮点算术：left → xmm[dest]，right → xmm[dest+1]，再应用 op。
    ///
    /// 右子树若可能调用（函数调用、列表索引慢路径等会破坏调用者保存的
    /// XMM）或暂存池用尽，先把整个活动窗口 xmm[0..=dest] 溢出到帧槽：
    /// 通用求值右子树可能使用 xmm0.. 并覆盖祖先值，只保存 dest 一个不够。
    /// 右值独立入槽后恢复窗口，用寄存器-内存操作数完成运算。求值顺序
    /// 保持左到右。
    fn gen_float_binary_xmm(
        &mut self,
        op: lir::BinaryOp,
        left: &lir::Expression,
        right: &lir::Expression,
        dest: u8,
    ) -> NativeResult<()> {
        if self.avx {
            let limit = self.float_scratch_limit;
            let cursor = if dest < limit { dest + 1 } else { 0 };
            return self.gen_float_binary_avx(op, left, right, dest, cursor);
        }
        let limit = self.float_scratch_limit;
        let spill = self.float_expr_may_clobber(right) || dest + 1 >= limit;
        if !spill {
            self.gen_float_to_xmm(left, dest)?;
            self.gen_float_to_xmm(right, dest + 1)?;
        } else {
            // 求值顺序：左值先入 dest。
            self.gen_float_to_xmm(left, dest)?;
            let mut saved = Vec::with_capacity(dest as usize + 1);
            for r in 0..=dest {
                self.stack_size += 8;
                let slot = self.stack_size as i32;
                emit!(self, movsd_mem_xmm(X86Register::Rbp, -slot, r));
                saved.push(slot);
            }
            self.stack_size += 8;
            let rhs_slot = self.stack_size as i32;
            if self.expr_is_float(right) {
                // 浮点右值直接求值到 xmm0（左值已入槽，暂存寄存器可覆盖）：
                // 无检查列表直读等内联原语因此不会再退回 rax 位模式路径。
                self.gen_float_to_xmm(right, 0)?;
            } else {
                self.gen_expr(right)?;
                self.emit_cvtsi2sd_clean(0, X86Register::Rax);
            }
            emit!(self, movsd_mem_xmm(X86Register::Rbp, -rhs_slot, 0));
            for r in 0..dest {
                emit!(self, movsd_xmm_mem(r, X86Register::Rbp, -saved[r as usize]));
            }
            emit!(
                self,
                movsd_xmm_mem(dest, X86Register::Rbp, -saved[dest as usize])
            );
            match op {
                lir::BinaryOp::Add => emit!(self, addsd_mem(dest, X86Register::Rbp, -rhs_slot)),
                lir::BinaryOp::Subtract => {
                    emit!(self, subsd_mem(dest, X86Register::Rbp, -rhs_slot))
                }
                lir::BinaryOp::Multiply => {
                    emit!(self, mulsd_mem(dest, X86Register::Rbp, -rhs_slot))
                }
                lir::BinaryOp::Divide => emit!(self, divsd_mem(dest, X86Register::Rbp, -rhs_slot)),
                _ => unreachable!(),
            }
            return Ok(());
        }
        match op {
            lir::BinaryOp::Add => emit!(self, addsd(dest, dest + 1)),
            lir::BinaryOp::Subtract => emit!(self, subsd(dest, dest + 1)),
            lir::BinaryOp::Multiply => emit!(self, mulsd(dest, dest + 1)),
            lir::BinaryOp::Divide => emit!(self, divsd(dest, dest + 1)),
            _ => unreachable!(),
        }
        Ok(())
    }

    /// 该浮点表达式求值是否会破坏调用者保存的 XMM 寄存器。
    /// 调用、索引（内联原语的慢路径会调用 C helper）、三元等都视为可能。
    fn float_expr_may_clobber(&self, e: &lir::Expression) -> bool {
        use lir::Expression;
        match e {
            Expression::Literal(_) | Expression::Variable(_) => false,
            Expression::Parenthesized(inner) => self.float_expr_may_clobber(inner),
            Expression::Member(obj, _) | Expression::PointerMember(obj, _) => {
                self.float_base_may_clobber(obj)
            }
            Expression::Dereference(inner) => self.float_base_may_clobber(inner),
            // 定长栈数组读取：基址是确定性帧地址（或数组形参指针），下标是
            // 纯整数表达式时整条访问只用 GPR，不会破坏 XMM。
            Expression::Index(arr, idx) => {
                let stack_array = matches!(
                    arr.as_ref(),
                    Expression::Variable(name)
                        if matches!(
                            self.local_and_param_types.get(name),
                            Some(lir::Type::Array(_, Some(_)))
                        ) && self.local_offsets.contains_key(name)
                );
                !stack_array || self.int_expr_may_clobber_xmm(idx)
            }
            Expression::Binary(
                lir::BinaryOp::Add
                | lir::BinaryOp::Subtract
                | lir::BinaryOp::Multiply
                | lir::BinaryOp::Divide,
                l,
                r,
            ) => self.float_expr_may_clobber(l) || self.float_expr_may_clobber(r),
            // A cast is clobbering only if its inner expression can call or
            // index; a pure integer subtree (e.g. the denominator of
            // `1.0 / ((i+j)*(i+j+1)/2 + i + 1)`) cannot.
            Expression::Cast(_, inner) => {
                if self.expr_is_float(inner) {
                    self.float_expr_may_clobber(inner)
                } else {
                    !Self::expr_is_pure(inner) || self.float_expr_may_clobber(inner)
                }
            }
            Expression::Unary(lir::UnaryOp::Plus, inner) if self.expr_is_float(e) => {
                self.float_expr_may_clobber(inner)
            }
            // 内联的 double 直读：热路径不调用；慢路径在调用前后保存/
            // 恢复 xmm[0..=dest]，因此整条表达式视为不破坏 XMM。无检查
            // 直读还要求接收者命中提升事实。
            // 内联数学内建（sqrt/fabs）不发调用：只有参数求值可能破坏
            // XMM。旧代码把它们当作未知调用，右侧出现 fabs 就触发整窗口
            // 溢出（每轴 6 个 fabs → 上百条栈存取）。
            Expression::Call(callee, args) if args.len() == 1 => {
                let name = match callee.as_ref() {
                    Expression::Variable(f) => f.as_str(),
                    _ => return true,
                };
                if self.defined_functions.contains(name)
                    || !matches!(name, "sqrt" | "fabs")
                    || !self.expr_is_float(&args[0])
                {
                    return true;
                }
                self.float_expr_may_clobber(&args[0])
            }
            Expression::Call(callee, args) if args.len() == 2 => {
                let name = match callee.as_ref() {
                    Expression::Variable(f) => f.as_str(),
                    _ => return true,
                };
                if self.defined_functions.contains(name) {
                    return true;
                }
                let clean_args = !self.int_expr_may_clobber_xmm(&args[0])
                    && !self.int_expr_may_clobber_xmm(&args[1]);
                if name == "x_list_get_double" {
                    !clean_args
                } else if name == "x_list_get_double_unchecked" {
                    let safe_read = matches!(&args[0], Expression::Variable(recv)
                        if self.hoisted.get(recv).is_some_and(|f| f.kind == 2))
                        && !self.int_expr_may_clobber_xmm(&args[1]);
                    !safe_read
                } else {
                    true
                }
            }
            _ => true,
        }
    }

    /// 整数表达式求值是否可能触碰 XMM 寄存器：出现任何调用、浮点转换或
    /// 未识别形态都保守地返回 true。
    fn int_expr_may_clobber_xmm(&self, e: &lir::Expression) -> bool {
        use lir::Expression;
        match e {
            Expression::Literal(_) | Expression::Variable(_) => false,
            Expression::Parenthesized(i) | Expression::Unary(_, i) => {
                self.int_expr_may_clobber_xmm(i)
            }
            Expression::Binary(_, l, r) => {
                self.int_expr_may_clobber_xmm(l) || self.int_expr_may_clobber_xmm(r)
            }
            Expression::Cast(ty, i) => {
                matches!(
                    ty,
                    lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
                ) || self.int_expr_may_clobber_xmm(i)
            }
            Expression::Member(o, _)
            | Expression::PointerMember(o, _)
            | Expression::Dereference(o) => self.int_expr_may_clobber_xmm(o),
            Expression::Index(a, i) => {
                self.int_expr_may_clobber_xmm(a) || self.int_expr_may_clobber_xmm(i)
            }
            _ => true,
        }
    }

    /// 字段基址/指针表达式的求值是否可能破坏 XMM。
    fn float_base_may_clobber(&self, e: &lir::Expression) -> bool {
        use lir::Expression;
        match e {
            Expression::Literal(_) | Expression::Variable(_) => false,
            Expression::Parenthesized(inner) => self.float_base_may_clobber(inner),
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                self.float_base_may_clobber(o)
            }
            Expression::Dereference(inner) => self.float_base_may_clobber(inner),
            Expression::Binary(
                lir::BinaryOp::Add | lir::BinaryOp::Subtract | lir::BinaryOp::Multiply,
                l,
                r,
            ) => self.float_base_may_clobber(l) || self.float_base_may_clobber(r),
            _ => true,
        }
    }

    /// 浮点二元运算。值模型：操作数为 rax/rcx 中的 8 字节位（浮点为 f64 位，
    /// 整数为普通整数，需要时用 cvtsi2sd 提升）。结果（算术）放回 rax 的 f64 位；
    /// 比较结果为 rax 中的 0/1。
    fn gen_binary_float(
        &mut self,
        op: lir::BinaryOp,
        left: &lir::Expression,
        right: &lir::Expression,
        lf: bool,
        rf: bool,
    ) -> NativeResult<()> {
        use lir::BinaryOp;
        // 算术运算：整棵树在 XMM 寄存器中求值，避免每层二元运算的位模式
        // 往返与栈中转。比较/取模仍走下面的通用路径。
        if matches!(
            op,
            BinaryOp::Add | BinaryOp::Subtract | BinaryOp::Multiply | BinaryOp::Divide
        ) {
            self.gen_float_binary_xmm(op, left, right, 0)?;
            emit!(self, movq_gpr_xmm(X86Register::Rax, 0));
            return Ok(());
        }
        // 比较结果被物化（分支消除、逻辑运算、赋值）时，两侧直接求值到
        // XMM 再比较并 setcc，省去 rax/rcx 与 xmm 之间的位模式往返。
        // 右子树可能调用（列表慢路径等）时退回通用路径，因为调用会破坏
        // 已装入 xmm0 的左值。
        if matches!(
            op,
            BinaryOp::Equal
                | BinaryOp::NotEqual
                | BinaryOp::LessThan
                | BinaryOp::LessThanEqual
                | BinaryOp::GreaterThan
                | BinaryOp::GreaterThanEqual
        ) && !self.float_expr_may_clobber(right)
        {
            let saved_rax = self.rax_pending.take();
            // 两侧都是浮点叶子（提升家/帧槽/常量）时直接比较，省去搬进
            // xmm0/xmm1 的 movapd；混合整数/浮点仍走求值路径。
            if !(lf && rf && self.emit_float_leaf_compare(left, right)) {
                self.gen_float_to_xmm(left, 0)?;
                self.gen_float_to_xmm(right, 1)?;
                emit!(self, ucomisd(0, 1));
            }
            let cond = match op {
                BinaryOp::Equal => Condition::E,
                BinaryOp::NotEqual => Condition::NE,
                BinaryOp::LessThan => Condition::B,
                BinaryOp::LessThanEqual => Condition::BE,
                BinaryOp::GreaterThan => Condition::A,
                BinaryOp::GreaterThanEqual => Condition::AE,
                _ => unreachable!(),
            };
            emit!(self, setcc(cond, X86Register::Al));
            emit!(self, movzx_r64_r8(X86Register::Rax, X86Register::Al));
            self.rax_pending = saved_rax;
            return Ok(());
        }
        self.gen_expr(left)?;
        if !self.emit_leaf_to_reg(right, X86Register::Rcx)? {
            self.push(X86Register::Rax);
            self.gen_expr(right)?;
            emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax)); // rcx = right bits/int
            self.pop(X86Register::Rax); // rax = left bits/int
        }

        // 装入 xmm0=left, xmm1=right（必要时 int->double）
        if lf {
            emit!(self, movq_xmm_gpr(0, X86Register::Rax));
        } else {
            self.emit_cvtsi2sd_clean(0, X86Register::Rax);
        }
        if rf {
            emit!(self, movq_xmm_gpr(1, X86Register::Rcx));
        } else {
            self.emit_cvtsi2sd_clean(1, X86Register::Rcx);
        }

        match op {
            BinaryOp::Add => emit!(self, addsd(0, 1)),
            BinaryOp::Subtract => emit!(self, subsd(0, 1)),
            BinaryOp::Multiply => emit!(self, mulsd(0, 1)),
            BinaryOp::Divide => emit!(self, divsd(0, 1)),
            BinaryOp::Equal
            | BinaryOp::NotEqual
            | BinaryOp::LessThan
            | BinaryOp::LessThanEqual
            | BinaryOp::GreaterThan
            | BinaryOp::GreaterThanEqual => {
                // ucomisd 设置 CF/ZF/PF（类似无符号比较）
                emit!(self, ucomisd(0, 1));
                let cond = match op {
                    BinaryOp::Equal => Condition::E,
                    BinaryOp::NotEqual => Condition::NE,
                    BinaryOp::LessThan => Condition::B,
                    BinaryOp::LessThanEqual => Condition::BE,
                    BinaryOp::GreaterThan => Condition::A,
                    BinaryOp::GreaterThanEqual => Condition::AE,
                    _ => unreachable!(),
                };
                emit!(self, setcc(cond, X86Register::Al));
                emit!(self, movzx_r64_r8(X86Register::Rax, X86Register::Al));
                return Ok(());
            }
            _ => {
                // 取模等浮点未支持的运算：退化为加法语义占位
                emit!(self, addsd(0, 1));
            }
        }
        // 算术结果回到 rax 的 f64 位
        emit!(self, movq_gpr_xmm(X86Register::Rax, 0));
        Ok(())
    }

    /// `home = <叶子>` / `home = <叶子 op 常量>` 直接发射进提升寄存器：
    /// 省掉“先算到 rax 再搬回 home”的往返，`x * 3` 之类的下标运算还
    /// 能折成单条 LEA。形态不匹配时返回 false，且不发射任何指令。
    fn try_gen_home_assign(
        &mut self,
        value: &lir::Expression,
        home: X86Register,
    ) -> NativeResult<bool> {
        use lir::{BinaryOp, Expression};
        let value = Self::strip_parens(value);
        if self.expr_is_float(value) {
            return Ok(false);
        }
        if self.loadable_leaf(value) {
            return self.emit_leaf_to_reg(value, home);
        }
        let Expression::Binary(op, left, right) = value else {
            return Ok(false);
        };
        // 交换律下把常量挪到右侧；减法与移位不交换。
        let (left, right) = match op {
            BinaryOp::Add
            | BinaryOp::Multiply
            | BinaryOp::BitAnd
            | BinaryOp::BitOr
            | BinaryOp::BitXor
                if Self::int_literal_value(left).is_some()
                    && Self::int_literal_value(right).is_none() =>
            {
                (right.as_ref(), left.as_ref())
            }
            _ => (left.as_ref(), right.as_ref()),
        };
        let Some(imm) = Self::int_literal_value(right) else {
            return Ok(false);
        };
        if !self.loadable_leaf(left) || self.expr_is_float(left) {
            return Ok(false);
        }
        let imm32 = i32::try_from(imm).ok();
        // `home = x & 0xFFFFFFFF`：32 位自传送零扩展低 32 位，一条指令。
        let zero_ext32 = matches!(op, BinaryOp::BitAnd) && imm == 0xFFFF_FFFF;
        let usable = match op {
            BinaryOp::BitAnd => imm32.is_some() || zero_ext32,
            BinaryOp::Add | BinaryOp::Subtract | BinaryOp::BitOr | BinaryOp::BitXor => {
                imm32.is_some()
            }
            BinaryOp::Multiply => true,
            BinaryOp::LeftShift | BinaryOp::RightShift | BinaryOp::RightShiftArithmetic => {
                (0..64).contains(&imm)
            }
            _ => false,
        };
        if !usable || !self.emit_leaf_to_reg(left, home)? {
            return Ok(false);
        }
        match op {
            BinaryOp::Add => emit!(self, add_reg_imm32(home, imm32.unwrap())),
            BinaryOp::Subtract => emit!(self, sub_reg_imm32(home, imm32.unwrap())),
            BinaryOp::BitAnd => {
                if zero_ext32 {
                    let home32 = reg32_of(home);
                    emit!(self, mov_r32_r32(home32, home32));
                } else {
                    emit!(self, and_reg_imm32(home, imm32.unwrap()));
                }
            }
            BinaryOp::BitOr => emit!(self, or_reg_imm32(home, imm32.unwrap())),
            BinaryOp::BitXor => emit!(self, xor_reg_imm32(home, imm32.unwrap())),
            BinaryOp::Multiply => self.emit_mul_const_to(home, home, imm),
            BinaryOp::LeftShift => emit!(self, shl_reg_imm8(home, imm as u8)),
            BinaryOp::RightShift => emit!(self, shr_reg_imm8(home, imm as u8)),
            BinaryOp::RightShiftArithmetic => emit!(self, sar_reg_imm8(home, imm as u8)),
            _ => unreachable!(),
        }
        Ok(true)
    }

    /// `home = x_list_get_*` 且接收列表已被循环提升：把读取结果直接载入
    /// 提升家，省去“槽 → rax → home”的一次搬运。只接受直接符号调用
    /// （与 `gen_call` 的直调判定一致）和整型/指针读取原语；其它形态
    /// 返回 false 且不发射任何指令。
    fn try_gen_home_call_assign(
        &mut self,
        value: &lir::Expression,
        home: X86Register,
    ) -> NativeResult<bool> {
        use lir::Expression;
        let Expression::Call(callee, args) = Self::strip_parens(value) else {
            return Ok(false);
        };
        let Expression::Variable(name) = Self::strip_parens(callee) else {
            return Ok(false);
        };
        if self.local_offsets.contains_key(name) || self.is_global_var(name) {
            return Ok(false);
        }
        self.try_emit_list_primitive_into(name, args, None, Some(home))
    }

    /// `dst = src * imm` 的单指令形式：2 的幂 → 移位，3/5/9 → LEA，
    /// 其余 i32 常量 → 三操作数 imul；超出 i32 的常量经 movabs+imul。
    fn emit_mul_const_to(&mut self, dst: X86Register, src: X86Register, imm: i64) {
        if let Ok(imm32) = i32::try_from(imm) {
            if let Some(k) = pow2_shift(imm) {
                if dst != src {
                    emit!(self, mov_reg_reg(dst, src));
                }
                if k > 0 {
                    emit!(self, shl_reg_imm8(dst, k as u8));
                }
                return;
            }
            if matches!(imm, 3 | 5 | 9) {
                // SIB 的 scale 字段是缩放因子本身（2/4/8），不是 log2。
                let scale = match imm {
                    3 => 2u8,
                    5 => 4,
                    _ => 8,
                };
                emit!(self, lea_reg_base_idx_scaled(dst, src, src, scale, 0));
                return;
            }
            emit!(self, imul_reg_imm32(dst, src, imm32));
            return;
        }
        let tmp = if dst == X86Register::Rcx {
            X86Register::R11
        } else {
            X86Register::Rcx
        };
        emit!(self, mov_reg_imm64(tmp, imm as u64));
        if dst != src {
            emit!(self, mov_reg_reg(dst, src));
        }
        emit!(self, imul_reg_reg(dst, tmp));
    }

    fn gen_assign(
        &mut self,
        target: &lir::Expression,
        value: &lir::Expression,
    ) -> NativeResult<()> {
        use lir::Expression;
        // 语句边界候选：值表达式的第一个读取可能直接复用 rax。
        let pending = self.rax_pending.take();
        if !matches!(target, Expression::Variable(_)) {
            self.rax_pending = pending.clone();
        }
        match target {
            Expression::Variable(name) => {
                // 定长数组局部：整体赋值按元素展开（值语义，无堆分配）。
                if let Some(lir::Type::Array(elem, Some(_))) =
                    self.local_and_param_types.get(name).cloned()
                {
                    if let Some(&offset) = self.local_offsets.get(name) {
                        // 数组返回：把目标槽作为隐藏 sret 指针直接交给被调方。
                        if let Expression::Call(callee, args) = value {
                            if let Expression::Variable(fname) = callee.as_ref() {
                                let (_, returns_array) = self.array_call_signature(fname);
                                if returns_array {
                                    return self.gen_array_call(fname, args, offset);
                                }
                                // 逐元素算术：调用运行时的 SSE2 辅助函数。
                                if let Some(cfunc) = match fname.as_str() {
                                    "__x_vec_add" => Some("x_vec_add_d"),
                                    "__x_vec_sub" => Some("x_vec_sub_d"),
                                    "__x_vec_mul" => Some("x_vec_mul_d"),
                                    _ => None,
                                } {
                                    if args.len() == 2 {
                                        let Some(lir::Type::Array(_, Some(n))) =
                                            self.local_and_param_types.get(name).cloned()
                                        else {
                                            return Err(NativeError::Unimplemented(
                                                "定长数组元素运算需要已知长度".to_string(),
                                            ));
                                        };
                                        return self.emit_named_call_values(cfunc, 4, 0, |s, i| {
                                            match i {
                                                0 => {
                                                    emit!(
                                                        s,
                                                        lea_reg_mem(
                                                            X86Register::Rax,
                                                            X86Register::Rbp,
                                                            -offset
                                                        )
                                                    );
                                                    Ok(())
                                                }
                                                1 | 2 => s.gen_array_arg_address(&args[i - 1]),
                                                _ => {
                                                    emit!(
                                                        s,
                                                        mov_reg_imm(X86Register::Rax, n as i64)
                                                    );
                                                    Ok(())
                                                }
                                            }
                                        });
                                    }
                                }
                            }
                        }
                        let skip = match &self.dead_array_init {
                            Some((off, mask)) if *off == offset => Some(mask.clone()),
                            _ => None,
                        };
                        self.gen_fixed_array_init(offset, &elem, value, skip.as_deref())?;
                        return Ok(());
                    }
                }
                self.rax_pending = pending.clone();
                if self.try_gen_inplace_update(name, value)? {
                    return Ok(());
                }
                self.rax_pending = pending;
                if let Some(&home) = self.promoted_xmm.get(name) {
                    // 叶子形态直接写 home；复杂树仍走 xmm0 再搬运。
                    // 仅当右侧不读取目标变量时才允许直接以 home 为求值目的
                    // 寄存器：否则求值右子树会覆盖右侧仍在引用的旧值。
                    if self.expr_is_float(value) {
                        if !self.gen_float_leaf_to_xmm(value, home)? {
                            if self.avx && !Self::expr_reads_var(value, name) {
                                self.gen_float_to_xmm(value, home)?;
                            } else {
                                self.gen_float_to_xmm(value, 0)?;
                                emit!(self, movapd_reg_reg(home, 0));
                            }
                        }
                    } else {
                        self.gen_expr(value)?;
                        self.emit_cvtsi2sd_clean(home, X86Register::Rax);
                    }
                    return Ok(());
                }
                let f64_slot = !self.promoted.contains_key(name)
                    && !self.promoted_xmm.contains_key(name)
                    && self.expr_is_float(value)
                    && self
                        .local_and_param_types
                        .get(name)
                        .is_some_and(|t| Self::is_f64_local_type(t));
                if f64_slot {
                    if let Some(&offset) = self.local_offsets.get(name) {
                        // 双精度局部量：值留在 XMM 直接存储。
                        self.gen_float_to_xmm(value, 0)?;
                        emit!(self, movsd_mem_xmm(X86Register::Rbp, -offset, 0));
                        return Ok(());
                    }
                }
                if let Some(reg) = self.promoted.get(name).copied() {
                    if self.try_gen_home_assign(value, reg)? {
                        return Ok(());
                    }
                    if self.try_gen_home_call_assign(value, reg)? {
                        return Ok(());
                    }
                }
                self.gen_expr(value)?;
                if let Some(reg) = self.promoted.get(name).copied() {
                    if reg != X86Register::Rax {
                        emit!(self, mov_reg_reg(reg, X86Register::Rax));
                    }
                } else if let Some(&offset) = self.local_offsets.get(name) {
                    self.store_local(offset, X86Register::Rax);
                    if self.stmt_assign && self.rax_cacheable_local(name) {
                        self.rax_holds = Some(name.clone());
                    }
                } else if self.is_global_var(name) {
                    emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                    self.emit_lea_global(X86Register::Rax, name)?;
                    emit!(self, mov_mem0_reg(X86Register::Rax, X86Register::Rcx));
                } else {
                    // 声明被裁剪（无初值且从未读取）后首次写入：按需分配帧槽。
                    self.stack_size += 8;
                    let offset = self.stack_size as i32;
                    self.local_offsets.insert(name.clone(), offset);
                    self.store_local(offset, X86Register::Rax);
                    if self.stmt_assign && self.rax_cacheable_local(name) {
                        self.rax_holds = Some(name.clone());
                    }
                }
            }
            Expression::Dereference(ptr) => {
                self.gen_expr(value)?;
                self.push(X86Register::Rax);
                self.gen_expr(ptr)?;
                self.pop(X86Register::Rcx);
                emit!(self, mov_mem0_reg(X86Register::Rax, X86Register::Rcx));
            }
            Expression::Member(obj, field) => {
                self.gen_expr(value)?;
                self.push(X86Register::Rax);
                self.gen_expr(obj)?;
                let offset = self.resolve_field_offset(obj, field, false).unwrap_or(0);
                self.pop(X86Register::Rcx);
                emit!(
                    self,
                    mov_mem_reg(X86Register::Rax, offset as i32, X86Register::Rcx)
                );
            }
            Expression::PointerMember(obj, field) => {
                // `ptr->field = value`: base is the pointer itself, not *ptr.
                self.gen_expr(value)?;
                self.push(X86Register::Rax);
                self.gen_expr(obj)?;
                let offset = self.resolve_field_offset(obj, field, true).unwrap_or(0);
                self.pop(X86Register::Rcx);
                emit!(
                    self,
                    mov_mem_reg(X86Register::Rax, offset as i32, X86Register::Rcx)
                );
            }
            Expression::Index(arr, idx) => {
                let elem_ty = self.index_elem_type(arr);
                let elem_size = elem_ty.as_ref().map(|t| self.type_size(t)).unwrap_or(8);
                // 定长栈数组 + 常量下标：值求值后直接写入确定的帧槽。
                if let Some(disp) = self.fixed_array_const_disp(arr, idx, elem_size) {
                    self.gen_expr(value)?;
                    emit!(self, mov_mem_reg(X86Register::Rbp, disp, X86Register::Rax));
                    return Ok(());
                }
                // 定长栈数组 + 浮点值：值留在 XMM，下标用提升寄存器/SIB 直接存储。
                if elem_size == 8 && self.expr_is_float(value) {
                    if let Some(form) = self.fixed_array_store_form(arr, idx, elem_size) {
                        self.gen_float_to_xmm(value, 0)?;
                        self.emit_fixed_array_store_xmm(form, 0);
                        return Ok(());
                    }
                }
                self.gen_expr(value)?;
                self.push(X86Register::Rax);
                if self.gen_fixed_array_index_addr(arr, idx, elem_size)? {
                    self.pop(X86Register::Rcx);
                    self.emit_sized_store(elem_size);
                } else {
                    if !self.gen_fixed_array_base(arr)? {
                        self.gen_expr(arr)?;
                    }
                    self.push(X86Register::Rax);
                    self.gen_expr(idx)?;
                    self.scale_reg(X86Register::Rax, elem_size);
                    emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::Rax));
                    self.pop(X86Register::Rax);
                    emit!(self, add_reg_reg(X86Register::Rax, X86Register::Rcx));
                    self.pop(X86Register::Rcx);
                    self.emit_sized_store(elem_size);
                }
            }
            _ => {
                self.gen_expr(value)?;
                log::debug!("native: 未支持的赋值目标");
            }
        }
        Ok(())
    }

    fn gen_assign_op(
        &mut self,
        op: lir::BinaryOp,
        target: &lir::Expression,
        value: &lir::Expression,
    ) -> NativeResult<()> {
        // 形如 x op= v，当前仅完整支持局部/全局变量目标
        let binexpr =
            lir::Expression::Binary(op, Box::new(target.clone()), Box::new(value.clone()));
        self.gen_assign(target, &binexpr)
    }

    /// Inline scalar math intrinsics (`sqrt`, `fabs`) as SSE2 instructions.
    /// At expression boundaries a double lives in `rax` as its bit pattern;
    /// the instruction operates in `xmm0` and the result is moved back.
    /// `x_float_bits` is the runtime's bit-cast helper: the value model already
    /// keeps f64 bits in `rax`, so it needs no instruction at all.
    fn try_emit_math_intrinsic(
        &mut self,
        name: &str,
        args: &[lir::Expression],
    ) -> NativeResult<bool> {
        if args.len() != 1 || self.defined_functions.contains(name) || !self.expr_is_float(&args[0])
        {
            return Ok(false);
        }
        if name == "x_float_bits" {
            self.gen_expr(&args[0])?;
            return Ok(true);
        }
        if !matches!(name, "sqrt" | "fabs") {
            return Ok(false);
        }
        self.gen_float_to_xmm(&args[0], 0)?;
        match name {
            "sqrt" => emit!(self, sqrtsd(0, 0)),
            // AVX：符号位掩码常量 + VANDPD，一条指令清符号位。
            _ if self.avx => self.emit_float_abs(0),
            _ => {
                emit!(self, movq_gpr_xmm(X86Register::Rax, 0));
                emit!(self, mov_reg_imm64(X86Register::Rcx, 0x7fff_ffff_ffff_ffff));
                emit!(self, and_reg_reg(X86Register::Rax, X86Register::Rcx));
                return Ok(true);
            }
        }
        emit!(self, movq_gpr_xmm(X86Register::Rax, 0));
        Ok(true)
    }

    /// 类型化列表原语（`x_list_get_*` / `x_list_set_*` / `x_list_len`）的
    /// 内联快速路径。这些是运行时导出的通用原语，按运行时列表的 `kind`
    /// 字节直接访问 8 字节元素槽；任何非列表、动态列表（kind=DYN）或
    /// 跨 kind 的情形都回退到同名 C helper，语义由运行时保证。
    ///
    /// 布局常量与 `library/runtime/xrt.h` 保持一致（有 `_Static_assert`）。
    fn try_emit_list_primitive(
        &mut self,
        name: &str,
        args: &[lir::Expression],
    ) -> NativeResult<bool> {
        self.try_emit_list_primitive_into(name, args, None, None)
    }

    /// `float_dest`: 若为 Some，“已证明列表 + 无检查 double get”直接把槽值
    /// 载入该 XMM，不再经 rax 位模式；不满足直接载入条件时返回 false 且不
    /// 发射任何指令，调用方走通用求值。
    ///
    /// `gpr_dest`: 若为 Some，整型/指针读取的结果直接载入该 GPR（赋值目标
    /// 是提升家时省去 rax → home 的一次搬运）。只支持“已证明列表”快路径；
    /// 其它形态返回 false 且不发射任何指令。
    fn try_emit_list_primitive_into(
        &mut self,
        name: &str,
        args: &[lir::Expression],
        float_dest: Option<u8>,
        gpr_dest: Option<X86Register>,
    ) -> NativeResult<bool> {
        // 布局常量唯一来源：`x-abi`（`MachineCodeGen::runtime`，与
        // `library/runtime/xrt.h` 的 `_Static_assert`/漂移单测互锁）。
        const X_TAG_LIST: i64 = x_abi::RuntimeConstants::XVALUE_TAG_LIST;
        const XK_INT: i64 = x_abi::RuntimeConstants::ELEM_KIND_INT;
        const XK_FLOAT: i64 = x_abi::RuntimeConstants::ELEM_KIND_FLOAT;
        const XK_STR: i64 = x_abi::RuntimeConstants::ELEM_KIND_STR;
        const XK_PTR: i64 = x_abi::RuntimeConstants::ELEM_KIND_PTR;
        let xrt_value_payload: i32 = self.runtime.value_payload as i32;
        let xrt_list_data: i32 = self.runtime.list_data as i32;
        let xrt_list_len: i32 = self.runtime.list_len as i32;
        let xrt_list_cap: i32 = self.runtime.list_cap as i32;
        let xrt_list_kind: i32 = self.runtime.list_kind as i32;

        // 只有运行时 extern 才能内联；用户同名定义优先。
        if self.defined_functions.contains(name) {
            return Ok(false);
        }

        let mut unchecked = name.ends_with("_unchecked");
        let get_kind = match name {
            "x_list_get_int" | "x_list_get_int_unchecked" => Some(XK_INT),
            "x_list_get_double" | "x_list_get_double_unchecked" => Some(XK_FLOAT),
            "x_list_get_str" => Some(XK_STR),
            "x_list_get_ptr" => Some(XK_PTR),
            _ => None,
        };
        let set_kind = match name {
            "x_list_set_int" | "x_list_set_int_unchecked" => Some(XK_INT),
            "x_list_set_double" | "x_list_set_double_unchecked" => Some(XK_FLOAT),
            "x_list_set_str" => Some(XK_STR),
            "x_list_set_ptr" => Some(XK_PTR),
            _ => None,
        };
        // 循环范围守卫覆盖的列表：守卫已在进入循环前证明所有访问都在界内，
        // 检查式访问在快速版本中按无检查槽访问发射。
        if !unchecked {
            if let (Some(kind), Some(lir::Expression::Variable(recv))) =
                (get_kind.or(set_kind), args.first())
            {
                if let Some((k, indexes)) = self.range_guarded.get(recv) {
                    if *k == kind && indexes.iter().any(|e| e == &args[1]) {
                        unchecked = true;
                    }
                }
            }
        }

        if float_dest.is_some() {
            // 检查式与无检查的 double 读取都能把值直接落进目标 XMM；
            // 无检查读取在无提升事实时走通用守卫路径（见下）。
            let plain_double = matches!(name, "x_list_get_double" | "x_list_get_double_unchecked")
                && args.len() == 2;
            if !plain_double {
                return Ok(false);
            }
        }
        if gpr_dest.is_some() {
            // 直接载入 GPR 目标只支持整型/指针读取原语（double 走 XMM 路径，
            // 写入原语没有返回值）；其它形态保持通用求值。
            let int_get = matches!(get_kind, Some(k) if k != XK_FLOAT) && float_dest.is_none();
            if !int_get {
                return Ok(false);
            }
        }

        if let Some(kind) = get_kind {
            if args.len() != 2 {
                return Ok(false);
            }
            // Proven list with hoisted header facts: index the element array
            // directly (and compare against the hoisted length for checked
            // accesses) instead of reloading XValue -> XList* -> data each
            // time. The slow path (bounds) re-materialises the handle.
            if let Some((handle, fact, handle_ok)) = self.lookup_hoisted(&args[0]) {
                {
                    if fact.kind == kind && (unchecked || handle_ok) {
                        let slow = self.new_label("xlist_hget_slow");
                        let done = self.new_label("xlist_hget_done");
                        // 无检查访问：下标已是提升寄存器（或它 ± 常量）时
                        // 直接作为 SIB 索引并折叠位移；否则物化到 R10。
                        let (index_reg, index_disp) = if unchecked {
                            match self.promoted_index_reg(&args[1]) {
                                Some((reg, disp)) => (reg, disp),
                                _ => (
                                    X86Register::Rax,
                                    self.emit_index_disp(&args[1], X86Register::Rax)?
                                        .unwrap_or(0),
                                ),
                            }
                        } else {
                            if !self.emit_leaf_to_reg(&args[1], X86Register::R10)? {
                                self.gen_expr(&args[1])?;
                                emit!(self, mov_reg_reg(X86Register::R10, X86Register::Rax));
                            }
                            (X86Register::R10, 0)
                        };
                        // 下标求值可能调用，数据基址在其后解析。
                        let data_base = match fact.data_reg {
                            Some(reg) => reg,
                            None => {
                                self.load_local(
                                    X86Register::Rcx,
                                    fact.data_slot.expect("hoisted data slot"),
                                );
                                X86Register::Rcx
                            }
                        };
                        if !unchecked {
                            self.load_local(X86Register::R8, fact.len_slot);
                            emit!(self, cmp_reg_reg(index_reg, X86Register::R8));
                            self.emit_jcc(Condition::AE, &slow);
                        }
                        // 目标是提升家时直接载入该寄存器（gpr_dest），
                        // 省去 rax → home 的搬运；否则沿用 rax。
                        let load_dest = gpr_dest.unwrap_or(X86Register::Rax);
                        match float_dest {
                            Some(d) => emit!(
                                self,
                                movsd_xmm_mem_idx8_disp(d, data_base, index_reg, index_disp)
                            ),
                            None if index_disp == 0 => {
                                emit!(self, mov_reg_mem_idx8(load_dest, data_base, index_reg))
                            }
                            None => emit!(
                                self,
                                mov_reg_mem_idx8_disp(load_dest, data_base, index_reg, index_disp)
                            ),
                        }
                        if !unchecked {
                            self.emit_jmp(&done);
                            self.define_label(&slow);
                            if !self.emit_leaf_to_reg(&handle, X86Register::R11)? {
                                return Err(NativeError::CodegenError(format!(
                                    "提升列表无法解析句柄: {}",
                                    handle
                                )));
                            }
                            // 慢路径调用不得破坏外层活跃的浮点中间值：
                            // 保存/恢复目标寄存器之下的 XMM 活动窗口。
                            let xmm_saved = float_dest
                                .map(|d| self.save_live_xmm_below(d))
                                .unwrap_or_default();
                            self.emit_named_call_classified(
                                name,
                                &[ArgClass::Int, ArgClass::Int],
                                false,
                                |s, i| {
                                    let src = if i == 0 {
                                        X86Register::R11
                                    } else {
                                        X86Register::R10
                                    };
                                    emit!(s, mov_reg_reg(X86Register::Rax, src));
                                    Ok(())
                                },
                            )?;
                            // 整型/指针读取：慢路径结果同样落进调用者指定的
                            // GPR 目标（调用返回在 rax）。
                            if let Some(d) = gpr_dest {
                                if d != X86Register::Rax {
                                    emit!(self, mov_reg_reg(d, X86Register::Rax));
                                }
                            }
                            // double 返回值在 xmm0：先搬到调用者指定的目标，
                            // 再恢复活动窗口（窗口不含目标寄存器）。
                            if let Some(d) = float_dest {
                                if d != 0 {
                                    emit!(self, movapd_reg_reg(d, 0));
                                }
                            }
                            self.restore_live_xmm(&xmm_saved);
                        }
                        self.define_label(&done);
                        return Ok(true);
                    }
                }
            }
            // gpr_dest 只由上面“已证明列表”分支实现；其余形态不发射指令，
            // 调用方回退通用求值（结果留在 rax 再搬）。
            if gpr_dest.is_some() {
                return Ok(false);
            }
            // 未提升的检查式读取（整型结果、指针槽，或目标在 XMM 的
            // double）：内联句柄/标签/元素种类/边界检查，任一失败再调用
            // 运行时助手（保留其空句柄、负下标等语义）。值类型（int/str/
            // ptr）都按原样返回 8 字节槽，指针读取与运行时 helper 逐位一致。
            if !unchecked
                && (kind == XK_INT || kind == XK_PTR || (kind == XK_FLOAT && float_dest.is_some()))
            {
                let mut loaded = false;
                if self.emit_leaf_to_reg(&args[0], X86Register::R11)?
                    && self.emit_leaf_to_reg(&args[1], X86Register::R10)?
                {
                    loaded = true;
                }
                if !loaded {
                    self.gen_expr(&args[0])?;
                    self.push(X86Register::Rax);
                    self.gen_expr(&args[1])?;
                    self.push(X86Register::Rax);
                    self.pop(X86Register::R10);
                    self.pop(X86Register::R11);
                }
                let slow = self.new_label("xlist_get_slow");
                let done = self.new_label("xlist_get_done");
                emit!(self, test_reg_reg(X86Register::R11, X86Register::R11));
                self.emit_jcc(Condition::E, &slow);
                emit!(self, mov_r32_m32(X86Register::Rdx, X86Register::R11));
                emit!(self, cmp_reg_imm32(X86Register::Rdx, X_TAG_LIST));
                self.emit_jcc(Condition::NE, &slow);
                emit!(
                    self,
                    mov_reg_mem(X86Register::Rcx, X86Register::R11, xrt_value_payload)
                );
                emit!(
                    self,
                    movzx_r64_m8_disp(X86Register::Rdx, X86Register::Rcx, xrt_list_kind)
                );
                emit!(self, cmp_reg_imm32(X86Register::Rdx, kind));
                self.emit_jcc(Condition::NE, &slow);
                emit!(
                    self,
                    mov_reg_mem(X86Register::Rdx, X86Register::Rcx, xrt_list_len)
                );
                emit!(self, cmp_reg_reg(X86Register::R10, X86Register::Rdx));
                self.emit_jcc(Condition::AE, &slow);
                // Rcx 现在是 XList 负载指针，元素数组在 payload[0]；
                // 先取数据指针再做带下标的装载。
                emit!(self, mov_reg_mem0(X86Register::Rcx, X86Register::Rcx));
                match float_dest {
                    Some(d) => emit!(
                        self,
                        movsd_xmm_mem_idx8_disp(d, X86Register::Rcx, X86Register::R10, 0)
                    ),
                    None => emit!(
                        self,
                        mov_reg_mem_idx8(X86Register::Rax, X86Register::Rcx, X86Register::R10)
                    ),
                }
                self.emit_jmp(&done);
                self.define_label(&slow);
                let xmm_saved = float_dest
                    .map(|d| self.save_live_xmm_below(d))
                    .unwrap_or_default();
                self.emit_named_call_classified(
                    name,
                    &[ArgClass::Int, ArgClass::Int],
                    false,
                    |s, i| {
                        let src = if i == 0 {
                            X86Register::R11
                        } else {
                            X86Register::R10
                        };
                        emit!(s, mov_reg_reg(X86Register::Rax, src));
                        Ok(())
                    },
                )?;
                if kind == XK_FLOAT {
                    if let Some(d) = float_dest {
                        if d != 0 {
                            emit!(self, movapd_reg_reg(d, 0));
                        }
                    }
                }
                self.restore_live_xmm(&xmm_saved);
                self.define_label(&done);
                return Ok(true);
            }
            // 无检查读取（无提升事实）：运行时助手只做空句柄/标签守卫，
            // 元素槽本身不做种类与边界检查；内联同样的守卫和装载，
            // 省去整次运行时调用。
            if unchecked && ((kind == XK_FLOAT && float_dest.is_some()) || float_dest.is_none()) {
                let mut loaded = false;
                if self.emit_leaf_to_reg(&args[0], X86Register::R11)?
                    && self.emit_leaf_to_reg(&args[1], X86Register::R10)?
                {
                    loaded = true;
                }
                if !loaded {
                    self.gen_expr(&args[0])?;
                    self.push(X86Register::Rax);
                    self.gen_expr(&args[1])?;
                    self.push(X86Register::Rax);
                    self.pop(X86Register::R10);
                    self.pop(X86Register::R11);
                }
                let slow = self.new_label("xlist_ug_slow");
                let done = self.new_label("xlist_ug_done");
                emit!(self, test_reg_reg(X86Register::R11, X86Register::R11));
                self.emit_jcc(Condition::E, &slow);
                emit!(self, mov_r32_m32(X86Register::Rdx, X86Register::R11));
                emit!(self, cmp_reg_imm32(X86Register::Rdx, X_TAG_LIST));
                self.emit_jcc(Condition::NE, &slow);
                emit!(
                    self,
                    mov_reg_mem(X86Register::Rcx, X86Register::R11, xrt_value_payload)
                );
                emit!(self, mov_reg_mem0(X86Register::Rcx, X86Register::Rcx));
                match float_dest {
                    Some(d) => emit!(
                        self,
                        movsd_xmm_mem_idx8_disp(d, X86Register::Rcx, X86Register::R10, 0)
                    ),
                    None => emit!(
                        self,
                        mov_reg_mem_idx8(X86Register::Rax, X86Register::Rcx, X86Register::R10)
                    ),
                }
                self.emit_jmp(&done);
                self.define_label(&slow);
                let xmm_saved = float_dest
                    .map(|d| self.save_live_xmm_below(d))
                    .unwrap_or_default();
                self.emit_named_call_classified(
                    name,
                    &[ArgClass::Int, ArgClass::Int],
                    false,
                    |s, i| {
                        let src = if i == 0 {
                            X86Register::R11
                        } else {
                            X86Register::R10
                        };
                        emit!(s, mov_reg_reg(X86Register::Rax, src));
                        Ok(())
                    },
                )?;
                if kind == XK_FLOAT {
                    match float_dest {
                        Some(d) => {
                            if d != 0 {
                                emit!(self, movapd_reg_reg(d, 0));
                            }
                        }
                        None => emit!(self, movq_gpr_xmm(X86Register::Rax, 0)),
                    }
                }
                self.restore_live_xmm(&xmm_saved);
                self.define_label(&done);
                return Ok(true);
            }
        }

        if let Some(kind) = set_kind {
            if args.len() != 3 {
                return Ok(false);
            }
            // 已证明列表：直接按提升的数据基址/长度读写元素槽；
            // 越界写入（含负索引）在运行时是静默 no-op，直接跳过。
            if let Some((_handle, fact, handle_ok)) = self.lookup_hoisted(&args[0]) {
                {
                    if fact.kind == kind && (unchecked || handle_ok) {
                        let done = self.new_label("xlist_set_done");
                        // 值若是 XMM 提升寄存器可直接存储；栈槽/常量值先装入
                        // xmm0（下标求值不会调用，安全）。
                        if kind == XK_FLOAT {
                            let value_operand = self.float_leaf_operand(&args[2]);
                            if let Some(value_operand) = value_operand {
                                let data_base = match fact.data_reg {
                                    Some(reg) => reg,
                                    None => {
                                        self.load_local(
                                            X86Register::Rcx,
                                            fact.data_slot.expect("hoisted data slot"),
                                        );
                                        X86Register::Rcx
                                    }
                                };
                                let (index_reg, index_disp) = if unchecked {
                                    match self.promoted_index_reg(&args[1]) {
                                        Some((reg, disp)) if reg != data_base => (reg, disp),
                                        _ => (
                                            X86Register::R10,
                                            self.emit_index_disp(&args[1], X86Register::R10)?
                                                .unwrap_or(0),
                                        ),
                                    }
                                } else {
                                    if !self.emit_leaf_to_reg(&args[1], X86Register::R10)? {
                                        self.gen_expr(&args[1])?;
                                        emit!(
                                            self,
                                            mov_reg_reg(X86Register::R10, X86Register::Rax)
                                        );
                                    }
                                    (X86Register::R10, 0)
                                };
                                let xv = match value_operand {
                                    XmmOperand::Reg(r) => r,
                                    XmmOperand::RbpMem(off) => {
                                        emit!(self, movsd_xmm_mem(0, X86Register::Rbp, off));
                                        0
                                    }
                                    XmmOperand::RbpIdxMem(idx_reg, off) => {
                                        emit!(
                                            self,
                                            movsd_xmm_mem_idx8_disp(
                                                0,
                                                X86Register::Rbp,
                                                idx_reg,
                                                off
                                            )
                                        );
                                        0
                                    }
                                    XmmOperand::RipConst(bits) => {
                                        self.emit_movsd_const(0, bits);
                                        0
                                    }
                                };
                                if !unchecked {
                                    self.load_local(X86Register::R8, fact.len_slot);
                                    emit!(self, cmp_reg_reg(index_reg, X86Register::R8));
                                    self.emit_jcc(Condition::AE, &done);
                                }
                                emit!(
                                    self,
                                    movsd_mem_idx8_disp_xmm(data_base, index_reg, index_disp, xv)
                                );
                                if !unchecked {
                                    self.define_label(&done);
                                }
                                return Ok(true);
                            } else if self.expr_is_float(&args[2])
                                && self.can_emit_leaf_to_reg(&args[1])
                            {
                                // 非叶子浮点值：先算进 xmm0（与通用路径的
                                // 求值顺序一致：值先、下标后），再物化下标并
                                // 直接存储，避免 rax 位模式往返与 push/pop。
                                self.gen_float_to_xmm(&args[2], 0)?;
                                // 值求值可能走慢路径调用，数据基址在其后重新
                                // 解析（池寄存器在 Win64 调用中保持）。
                                let store_base = match fact.data_reg {
                                    Some(reg) => reg,
                                    None => {
                                        self.load_local(
                                            X86Register::Rcx,
                                            fact.data_slot.expect("hoisted data slot"),
                                        );
                                        X86Register::Rcx
                                    }
                                };
                                let (index_reg, index_disp) = if unchecked {
                                    match self.promoted_index_reg(&args[1]) {
                                        Some((reg, disp)) if reg != store_base => (reg, disp),
                                        _ => (
                                            X86Register::R10,
                                            self.emit_index_disp(&args[1], X86Register::R10)?
                                                .unwrap_or(0),
                                        ),
                                    }
                                } else {
                                    if !self.emit_leaf_to_reg(&args[1], X86Register::R10)? {
                                        return Err(NativeError::CodegenError(
                                            "列表写入下标叶子判定不一致".to_string(),
                                        ));
                                    }
                                    (X86Register::R10, 0)
                                };
                                if !unchecked {
                                    self.load_local(X86Register::R8, fact.len_slot);
                                    emit!(self, cmp_reg_reg(index_reg, X86Register::R8));
                                    self.emit_jcc(Condition::AE, &done);
                                }
                                emit!(
                                    self,
                                    movsd_mem_idx8_disp_xmm(store_base, index_reg, index_disp, 0)
                                );
                                if !unchecked {
                                    self.define_label(&done);
                                }
                                return Ok(true);
                            }
                        }
                        let mut index_disp = 0i32;
                        let mut index_reg = X86Register::R10;
                        // 值若是提升家且下标求值无副作用（叶子/提升寄存器），
                        // 直接以家寄存器作为存储源，省去 home → R9 的搬运。
                        let value_home = match Self::strip_parens(&args[2]) {
                            lir::Expression::Variable(n) => self.promoted.get(n).copied(),
                            _ => None,
                        };
                        let index_pure = if unchecked {
                            self.promoted_index_reg(&args[1]).is_some()
                                || self.can_emit_leaf_to_reg(&args[1])
                        } else {
                            self.can_emit_leaf_to_reg(&args[1])
                        };
                        let value_reg = if let Some(home) = value_home.filter(|_| index_pure) {
                            // 无副作用的下标求值不会改写值变量的家。
                            if unchecked {
                                match self.promoted_index_reg(&args[1]) {
                                    Some((reg, disp)) => {
                                        index_reg = reg;
                                        index_disp = disp;
                                    }
                                    _ => {
                                        index_disp = self
                                            .emit_index_disp(&args[1], X86Register::R10)?
                                            .unwrap_or(0);
                                    }
                                }
                            } else if !self.emit_leaf_to_reg(&args[1], X86Register::R10)? {
                                return Err(NativeError::CodegenError(
                                    "列表写入下标叶子判定不一致".to_string(),
                                ));
                            }
                            home
                        } else if self.emit_leaf_to_reg(&args[2], X86Register::R9)? {
                            if unchecked {
                                match self.promoted_index_reg(&args[1]) {
                                    Some((reg, disp)) => {
                                        index_reg = reg;
                                        index_disp = disp;
                                    }
                                    _ => {
                                        index_disp = self
                                            .emit_index_disp(&args[1], X86Register::R10)?
                                            .unwrap_or(0);
                                    }
                                }
                            } else if !self.emit_leaf_to_reg(&args[1], X86Register::R10)? {
                                self.gen_expr(&args[1])?;
                                emit!(self, mov_reg_reg(X86Register::R10, X86Register::Rax));
                            }
                            X86Register::R9
                        } else {
                            self.gen_expr(&args[2])?;
                            self.push(X86Register::Rax);
                            if unchecked {
                                index_disp = self
                                    .emit_index_disp(&args[1], X86Register::R10)?
                                    .unwrap_or(0);
                            } else if !self.emit_leaf_to_reg(&args[1], X86Register::R10)? {
                                self.gen_expr(&args[1])?;
                                emit!(self, mov_reg_reg(X86Register::R10, X86Register::Rax));
                            }
                            self.pop(X86Register::R9);
                            X86Register::R9
                        };
                        // 值与下标求值都可能调用，数据基址最后解析（池寄存器
                        // 在 Win64 调用中保持；槽基址装入 Rcx）。
                        let data_base = match fact.data_reg {
                            Some(reg) => reg,
                            None => {
                                self.load_local(
                                    X86Register::Rcx,
                                    fact.data_slot.expect("hoisted data slot"),
                                );
                                X86Register::Rcx
                            }
                        };
                        if !unchecked {
                            self.load_local(X86Register::R8, fact.len_slot);
                            emit!(self, cmp_reg_reg(index_reg, X86Register::R8));
                            self.emit_jcc(Condition::AE, &done);
                        }
                        if index_disp == 0 {
                            emit!(self, mov_mem_idx8_reg(data_base, index_reg, value_reg));
                        } else {
                            emit!(
                                self,
                                mov_mem_idx8_disp_reg(data_base, index_reg, index_disp, value_reg)
                            );
                        }
                        if !unchecked {
                            self.define_label(&done);
                        }
                        return Ok(true);
                    }
                }
            }
            // Leaf operands load straight into their roles (R11 list, R10
            // index, R9 value); anything else falls back to evaluate-then-pop
            // marshalling. Roles match the slow-path expectations either way.
            let mut loaded = false;
            if kind != XK_FLOAT
                && self.emit_leaf_to_reg(&args[0], X86Register::R11)?
                && self.emit_leaf_to_reg(&args[1], X86Register::R10)?
                && self.emit_leaf_to_reg(&args[2], X86Register::R9)?
            {
                loaded = true;
            }
            if !loaded {
                self.gen_expr(&args[0])?;
                self.push(X86Register::Rax);
                self.gen_expr(&args[1])?;
                self.push(X86Register::Rax);
                self.gen_expr(&args[2])?;
                self.push(X86Register::Rax);
                self.pop(X86Register::R9);
                self.pop(X86Register::R10);
                self.pop(X86Register::R11);
            }

            let proven = self
                .lookup_hoisted(&args[0])
                .is_some_and(|(_, f, _)| f.kind == kind);
            let slow = self.new_label("xlist_set_slow");
            let done = self.new_label("xlist_set_done");
            if !proven {
                emit!(self, test_reg_reg(X86Register::R11, X86Register::R11));
                self.emit_jcc(Condition::E, &slow);
                emit!(self, mov_r32_m32(X86Register::Rdx, X86Register::R11));
                emit!(self, cmp_reg_imm32(X86Register::Rdx, X_TAG_LIST));
                self.emit_jcc(Condition::NE, &slow);
            }
            emit!(
                self,
                mov_reg_mem(X86Register::Rcx, X86Register::R11, xrt_value_payload)
            );
            if !proven {
                emit!(
                    self,
                    movzx_r64_m8_disp(X86Register::Rdx, X86Register::Rcx, xrt_list_kind)
                );
                emit!(self, cmp_reg_imm32(X86Register::Rdx, kind));
                self.emit_jcc(Condition::NE, &slow);
            }
            if !unchecked {
                emit!(
                    self,
                    mov_reg_mem(X86Register::R8, X86Register::Rcx, xrt_list_len)
                );
                emit!(self, cmp_reg_reg(X86Register::R10, X86Register::R8));
                // 越界写入在运行时是静默 no-op，直接跳过（含负索引）。
                self.emit_jcc(Condition::AE, &done);
            }
            emit!(
                self,
                mov_reg_mem(X86Register::Rcx, X86Register::Rcx, xrt_list_data)
            );
            emit!(
                self,
                mov_mem_idx8_reg(X86Register::Rcx, X86Register::R10, X86Register::R9)
            );
            self.emit_jmp(&done);

            self.define_label(&slow);
            let value_class = if kind == XK_FLOAT {
                ArgClass::Sse
            } else {
                ArgClass::Int
            };
            self.emit_named_call_classified(
                name,
                &[ArgClass::Int, ArgClass::Int, value_class],
                false,
                |s, i| {
                    let src = match i {
                        0 => X86Register::R11,
                        1 => X86Register::R10,
                        _ => X86Register::R9,
                    };
                    emit!(s, mov_reg_reg(X86Register::Rax, src));
                    Ok(())
                },
            )?;
            self.define_label(&done);
            return Ok(true);
        }

        let push_kind = match name {
            "x_list_push_int" => Some(XK_INT),
            "x_list_push_double" => Some(XK_FLOAT),
            "x_list_push_str" => Some(XK_STR),
            "x_list_push_ptr" => Some(XK_PTR),
            _ => None,
        };
        if let Some(kind) = push_kind {
            if args.len() != 2 {
                return Ok(false);
            }
            // Fast path: a typed list with spare capacity stores the slot and
            // bumps the length inline; growth (or any kind mismatch) falls
            // back to the runtime helper.
            let mut loaded = false;
            if kind != XK_FLOAT
                && self.emit_leaf_to_reg(&args[0], X86Register::R11)?
                && self.emit_leaf_to_reg(&args[1], X86Register::R9)?
            {
                loaded = true;
            }
            if !loaded {
                self.gen_expr(&args[0])?;
                self.push(X86Register::Rax);
                if kind == XK_FLOAT {
                    self.gen_float_to_xmm(&args[1], 0)?;
                    self.pop(X86Register::R11);
                } else {
                    self.gen_expr(&args[1])?;
                    self.push(X86Register::Rax);
                    self.pop(X86Register::R9);
                    self.pop(X86Register::R11);
                }
            }
            let proven = self
                .lookup_hoisted(&args[0])
                .is_some_and(|(_, f, _)| f.kind == kind);
            let slow = self.new_label("xlist_push_slow");
            let done = self.new_label("xlist_push_done");
            emit!(self, mov_reg_reg(X86Register::Rcx, X86Register::R11));
            if !proven {
                emit!(self, test_reg_reg(X86Register::Rcx, X86Register::Rcx));
                self.emit_jcc(Condition::E, &slow);
                emit!(self, mov_r32_m32(X86Register::Rdx, X86Register::Rcx));
                emit!(self, cmp_reg_imm32(X86Register::Rdx, X_TAG_LIST));
                self.emit_jcc(Condition::NE, &slow);
            }
            emit!(
                self,
                mov_reg_mem(X86Register::R10, X86Register::Rcx, xrt_value_payload)
            );
            if !proven {
                emit!(
                    self,
                    movzx_r64_m8_disp(X86Register::Rdx, X86Register::R10, xrt_list_kind)
                );
                emit!(self, cmp_reg_imm32(X86Register::Rdx, kind));
                self.emit_jcc(Condition::NE, &slow);
            }
            emit!(
                self,
                mov_reg_mem(X86Register::R8, X86Register::R10, xrt_list_len)
            );
            emit!(
                self,
                mov_reg_mem(X86Register::Rdx, X86Register::R10, xrt_list_cap)
            );
            emit!(self, cmp_reg_reg(X86Register::R8, X86Register::Rdx));
            self.emit_jcc(Condition::AE, &slow);
            emit!(
                self,
                mov_reg_mem(X86Register::Rcx, X86Register::R10, xrt_list_data)
            );
            if kind == XK_FLOAT {
                emit!(self, movq_gpr_xmm(X86Register::Rax, 0));
                emit!(
                    self,
                    mov_mem_idx8_reg(X86Register::Rcx, X86Register::R8, X86Register::Rax)
                );
            } else {
                emit!(
                    self,
                    mov_mem_idx8_reg(X86Register::Rcx, X86Register::R8, X86Register::R9)
                );
            }
            emit!(self, add_reg_imm32(X86Register::R8, 1));
            emit!(
                self,
                mov_mem_reg(X86Register::R10, xrt_list_len, X86Register::R8)
            );
            self.emit_jmp(&done);

            self.define_label(&slow);
            let value_class = if kind == XK_FLOAT {
                ArgClass::Sse
            } else {
                ArgClass::Int
            };
            self.emit_named_call_classified(name, &[ArgClass::Int, value_class], false, |s, i| {
                if i == 0 {
                    emit!(s, mov_reg_reg(X86Register::Rax, X86Register::R11));
                } else if kind == XK_FLOAT {
                    emit!(s, movq_gpr_xmm(X86Register::Rax, 0));
                } else {
                    emit!(s, mov_reg_reg(X86Register::Rax, X86Register::R9));
                }
                Ok(())
            })?;
            self.define_label(&done);
            return Ok(true);
        }

        if name == "x_list_len" && args.len() == 1 {
            self.gen_expr(&args[0])?;
            let zero = self.new_label("xlist_len_zero");
            let done = self.new_label("xlist_len_done");
            emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
            self.emit_jcc(Condition::E, &zero);
            emit!(self, mov_r32_m32(X86Register::Rcx, X86Register::Rax));
            emit!(self, cmp_reg_imm32(X86Register::Rcx, X_TAG_LIST));
            self.emit_jcc(Condition::NE, &zero);
            emit!(
                self,
                mov_reg_mem(X86Register::Rax, X86Register::Rax, xrt_value_payload)
            );
            emit!(
                self,
                mov_reg_mem(X86Register::Rax, X86Register::Rax, xrt_list_len)
            );
            self.emit_jmp(&done);
            self.define_label(&zero);
            emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax));
            self.define_label(&done);
            return Ok(true);
        }

        Ok(false)
    }

    /// 表达式是否无副作用（无赋值、无自增自减、无调用）。
    fn expr_is_pure(expr: &lir::Expression) -> bool {
        use lir::{Expression, UnaryOp};
        match expr {
            Expression::Literal(_)
            | Expression::Variable(_)
            | Expression::SizeOf(_)
            | Expression::AlignOf(_) => true,
            Expression::SizeOfExpr(e) => Self::expr_is_pure(e),
            Expression::Unary(op, e) => {
                !matches!(
                    op,
                    UnaryOp::PreIncrement
                        | UnaryOp::PreDecrement
                        | UnaryOp::PostIncrement
                        | UnaryOp::PostDecrement
                ) && Self::expr_is_pure(e)
            }
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
                Self::expr_is_pure(a) && Self::expr_is_pure(b)
            }
            Expression::Ternary(a, b, c) => {
                Self::expr_is_pure(a) && Self::expr_is_pure(b) && Self::expr_is_pure(c)
            }
            Expression::Member(o, _)
            | Expression::PointerMember(o, _)
            | Expression::AddressOf(o)
            | Expression::Dereference(o)
            | Expression::Cast(_, o)
            | Expression::Parenthesized(o) => Self::expr_is_pure(o),
            Expression::Comma(items) => items.iter().all(Self::expr_is_pure),
            Expression::InitializerList(items) => items.iter().all(Self::init_is_pure),
            Expression::CompoundLiteral(_, items) => items.iter().all(Self::init_is_pure),
            Expression::Assign(..) | Expression::AssignOp(..) | Expression::Call(..) => false,
        }
    }

    fn init_is_pure(init: &lir::Initializer) -> bool {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::expr_is_pure(e),
            Initializer::List(items) => items.iter().all(Self::init_is_pure),
            Initializer::Named(_, inner) => Self::init_is_pure(inner),
            Initializer::Indexed(idx, inner) => {
                Self::expr_is_pure(idx) && Self::init_is_pure(inner)
            }
        }
    }

    fn expr_node_count(expr: &lir::Expression) -> usize {
        use lir::Expression;
        match expr {
            Expression::Literal(_)
            | Expression::Variable(_)
            | Expression::SizeOf(_)
            | Expression::AlignOf(_) => 1,
            Expression::Unary(_, e)
            | Expression::Cast(_, e)
            | Expression::Parenthesized(e)
            | Expression::Dereference(e)
            | Expression::AddressOf(e)
            | Expression::SizeOfExpr(e) => 1 + Self::expr_node_count(e),
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
                1 + Self::expr_node_count(a) + Self::expr_node_count(b)
            }
            Expression::Ternary(a, b, c) => {
                1 + Self::expr_node_count(a) + Self::expr_node_count(b) + Self::expr_node_count(c)
            }
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                1 + Self::expr_node_count(o)
            }
            Expression::Comma(items) => 1 + items.iter().map(Self::expr_node_count).sum::<usize>(),
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                1 + items.iter().map(Self::init_node_count).sum::<usize>()
            }
            Expression::Assign(a, b) | Expression::AssignOp(_, a, b) => {
                1 + Self::expr_node_count(a) + Self::expr_node_count(b)
            }
            Expression::Call(f, args) => {
                1 + Self::expr_node_count(f) + args.iter().map(Self::expr_node_count).sum::<usize>()
            }
        }
    }

    fn init_node_count(init: &lir::Initializer) -> usize {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => 1 + Self::expr_node_count(e),
            Initializer::List(items) => 1 + items.iter().map(Self::init_node_count).sum::<usize>(),
            Initializer::Named(_, inner) => 1 + Self::init_node_count(inner),
            Initializer::Indexed(idx, inner) => {
                1 + Self::expr_node_count(idx) + Self::init_node_count(inner)
            }
        }
    }

    /// 把表达式中的形参引用替换为实参表达式（只替换具名 Variable，不递归进入
    /// 代入后的表达式——实参属于调用者的作用域）。
    fn substitute_params(
        expr: &mut lir::Expression,
        params: &[lir::Parameter],
        args: &[lir::Expression],
    ) {
        use lir::Expression;
        match expr {
            Expression::Variable(name) => {
                if let Some(i) = params.iter().position(|p| &p.name == name) {
                    *expr = args[i].clone();
                }
            }
            Expression::Unary(_, e)
            | Expression::Cast(_, e)
            | Expression::Parenthesized(e)
            | Expression::Dereference(e)
            | Expression::AddressOf(e)
            | Expression::SizeOfExpr(e) => Self::substitute_params(e, params, args),
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
                Self::substitute_params(a, params, args);
                Self::substitute_params(b, params, args);
            }
            Expression::Ternary(a, b, c) => {
                Self::substitute_params(a, params, args);
                Self::substitute_params(b, params, args);
                Self::substitute_params(c, params, args);
            }
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::substitute_params(o, params, args)
            }
            Expression::Comma(items) => {
                for e in items {
                    Self::substitute_params(e, params, args);
                }
            }
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                for init in items {
                    Self::substitute_params_init(init, params, args);
                }
            }
            Expression::Assign(a, b) | Expression::AssignOp(_, a, b) => {
                Self::substitute_params(a, params, args);
                Self::substitute_params(b, params, args);
            }
            Expression::Call(f, args2) => {
                Self::substitute_params(f, params, args);
                for a in args2 {
                    Self::substitute_params(a, params, args);
                }
            }
            _ => {}
        }
    }

    fn substitute_params_init(
        init: &mut lir::Initializer,
        params: &[lir::Parameter],
        args: &[lir::Expression],
    ) {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::substitute_params(e, params, args),
            Initializer::List(items) => {
                for i in items {
                    Self::substitute_params_init(i, params, args);
                }
            }
            Initializer::Named(_, inner) => Self::substitute_params_init(inner, params, args),
            Initializer::Indexed(idx, inner) => {
                Self::substitute_params(idx, params, args);
                Self::substitute_params_init(inner, params, args);
            }
        }
    }

    /// 单表达式纯函数内联：函数体恰好是 `return <纯表达式>` 时，在调用点把
    /// 实参代入表达式直接求值。只依据 LIR 形状判断，与具体函数名/benchmark
    /// 无关；实参必须是字面量或本函数局部（无副作用、可安全重复读取），且
    /// 表达式中的自由变量不得与调用者局部同名（避免内联后捕获错误绑定）。
    fn try_inline_pure_call(&mut self, name: &str, args: &[lir::Expression]) -> NativeResult<bool> {
        use lir::Expression;
        if self.active_inlines.iter().any(|n| n == name) {
            return Ok(false);
        }
        let (params, body_expr) = {
            let Some(f) = self.func_defs.get(name) else {
                return Ok(false);
            };
            if f.parameters.len() != args.len() {
                return Ok(false);
            }
            // Real LIR bodies carry dead `tN` declarations ahead of the
            // return (the MIR emits one per temporary). Prune them first, then
            // accept the single-`return` shape.
            let mut body = f.body.clone();
            Self::prune_unread_declarations(&mut body);
            let body_expr = match body.statements.as_slice() {
                [lir::Statement::Return(Some(e))] => e.clone(),
                _ => return Ok(false),
            };
            (f.parameters.clone(), body_expr)
        };
        if !Self::expr_is_pure(&body_expr) || Self::expr_node_count(&body_expr) > 96 {
            return Ok(false);
        }
        for a in args {
            match a {
                Expression::Literal(_) => {}
                Expression::Variable(n)
                    if self.local_offsets.contains_key(n) || self.promoted.contains_key(n) => {}
                _ => return Ok(false),
            }
        }
        // 自由变量捕获检查：表达式里引用的非形参名字若在调用者中是局部名，
        // 内联后会解析到调用者局部而不是原来的全局/函数。
        let param_names: HashSet<&str> = params.iter().map(|p| p.name.as_str()).collect();
        let mut conflict = false;
        Self::walk_free_vars(&body_expr, &param_names, &mut |n| {
            if self.local_and_param_types.contains_key(n)
                || self.local_offsets.contains_key(n)
                || self.promoted.contains_key(n)
            {
                conflict = true;
            }
        });
        if conflict {
            return Ok(false);
        }
        let mut expr = body_expr;
        Self::substitute_params(&mut expr, &params, args);
        self.active_inlines.push(name.to_string());
        let result = self.gen_expr(&expr);
        self.active_inlines.pop();
        result?;
        Ok(true)
    }

    fn walk_free_vars(expr: &lir::Expression, params: &HashSet<&str>, f: &mut dyn FnMut(&str)) {
        use lir::Expression;
        match expr {
            Expression::Variable(n) => {
                if !params.contains(n.as_str()) {
                    f(n);
                }
            }
            Expression::Unary(_, e)
            | Expression::Cast(_, e)
            | Expression::Parenthesized(e)
            | Expression::Dereference(e)
            | Expression::AddressOf(e)
            | Expression::SizeOfExpr(e) => Self::walk_free_vars(e, params, f),
            Expression::Binary(_, a, b) | Expression::Index(a, b) => {
                Self::walk_free_vars(a, params, f);
                Self::walk_free_vars(b, params, f);
            }
            Expression::Ternary(a, b, c) => {
                Self::walk_free_vars(a, params, f);
                Self::walk_free_vars(b, params, f);
                Self::walk_free_vars(c, params, f);
            }
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::walk_free_vars(o, params, f)
            }
            Expression::Comma(items) => {
                for e in items {
                    Self::walk_free_vars(e, params, f);
                }
            }
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                for i in items {
                    Self::walk_free_vars_init(i, params, f);
                }
            }
            Expression::Assign(a, b) | Expression::AssignOp(_, a, b) => {
                Self::walk_free_vars(a, params, f);
                Self::walk_free_vars(b, params, f);
            }
            Expression::Call(fn_, args) => {
                Self::walk_free_vars(fn_, params, f);
                for a in args {
                    Self::walk_free_vars(a, params, f);
                }
            }
            _ => {}
        }
    }

    fn walk_free_vars_init(
        init: &lir::Initializer,
        params: &HashSet<&str>,
        f: &mut dyn FnMut(&str),
    ) {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::walk_free_vars(e, params, f),
            Initializer::List(items) => {
                for i in items {
                    Self::walk_free_vars_init(i, params, f);
                }
            }
            Initializer::Named(_, inner) => Self::walk_free_vars_init(inner, params, f),
            Initializer::Indexed(idx, inner) => {
                Self::walk_free_vars(idx, params, f);
                Self::walk_free_vars_init(inner, params, f);
            }
        }
    }

    // ========================================================================
    // 语句级小函数内联
    // ========================================================================

    /// 统计每个用户函数的直接调用点数量，记为“单调用点函数”。
    /// 直接调用指 callee 恰为函数名的 `Call`；函数名出现在其它位置（函数
    /// 指针）不影响正确性——独立函数体照常生成，内联的只是一处直接调用。
    /// 只用于放宽内联的语句数上限，不改变内联本身的判定与展开。
    fn compute_single_call_fns(&mut self) {
        use lir::{Expression as E, Initializer as I, Statement as S};

        struct CallSites {
            counts: HashMap<String, usize>,
        }

        impl CallSites {
            fn expr(&mut self, expr: &E) {
                match expr {
                    E::Call(callee, args) => {
                        if let E::Variable(name) = callee.as_ref() {
                            *self.counts.entry(name.clone()).or_insert(0) += 1;
                        } else {
                            self.expr(callee);
                        }
                        for a in args {
                            self.expr(a);
                        }
                    }
                    E::Unary(_, e)
                    | E::Cast(_, e)
                    | E::AddressOf(e)
                    | E::Dereference(e)
                    | E::SizeOfExpr(e)
                    | E::Parenthesized(e) => self.expr(e),
                    E::Binary(_, a, b)
                    | E::Assign(a, b)
                    | E::AssignOp(_, a, b)
                    | E::Index(a, b) => {
                        self.expr(a);
                        self.expr(b);
                    }
                    E::Ternary(a, b, c) => {
                        self.expr(a);
                        self.expr(b);
                        self.expr(c);
                    }
                    E::Member(e, _) | E::PointerMember(e, _) => self.expr(e),
                    E::Comma(es) => {
                        for e in es {
                            self.expr(e);
                        }
                    }
                    E::InitializerList(inits) | E::CompoundLiteral(_, inits) => {
                        for i in inits {
                            self.init(i);
                        }
                    }
                    _ => {}
                }
            }

            fn init(&mut self, init: &I) {
                match init {
                    I::Expression(e) => self.expr(e),
                    I::List(items) => {
                        for i in items {
                            self.init(i);
                        }
                    }
                    I::Named(_, inner) => self.init(inner),
                    I::Indexed(idx, inner) => {
                        self.expr(idx);
                        self.init(inner);
                    }
                }
            }

            fn stmt(&mut self, stmt: &S) {
                match stmt {
                    S::Expression(e) => self.expr(e),
                    S::Return(Some(e)) => self.expr(e),
                    S::Variable(v) => {
                        if let Some(init) = &v.initializer {
                            self.expr(init);
                        }
                    }
                    S::If(i) => {
                        self.expr(&i.condition);
                        self.stmt(&i.then_branch);
                        if let Some(e) = &i.else_branch {
                            self.stmt(e);
                        }
                    }
                    S::While(w) => {
                        self.expr(&w.condition);
                        self.stmt(&w.body);
                    }
                    S::DoWhile(d) => {
                        self.stmt(&d.body);
                        self.expr(&d.condition);
                    }
                    S::For(f) => {
                        if let Some(init) = &f.initializer {
                            self.stmt(init);
                        }
                        if let Some(cond) = &f.condition {
                            self.expr(cond);
                        }
                        if let Some(inc) = &f.increment {
                            self.expr(inc);
                        }
                        self.stmt(&f.body);
                    }
                    S::Switch(sw) => {
                        self.expr(&sw.expression);
                        for c in &sw.cases {
                            self.expr(&c.value);
                            self.stmt(&c.body);
                        }
                        if let Some(d) = &sw.default {
                            self.stmt(d);
                        }
                    }
                    S::Match(m) => {
                        self.expr(&m.scrutinee);
                        for c in &m.cases {
                            self.block(&c.body);
                            if let Some(g) = &c.guard {
                                self.expr(g);
                            }
                        }
                    }
                    S::Try(t) => {
                        self.block(&t.body);
                        for c in &t.catch_clauses {
                            self.block(&c.body);
                        }
                        if let Some(f) = &t.finally_block {
                            self.block(f);
                        }
                    }
                    S::Compound(b) => self.block(b),
                    _ => {}
                }
            }

            fn block(&mut self, block: &lir::Block) {
                for s in &block.statements {
                    self.stmt(s);
                }
            }
        }

        let mut sites = CallSites {
            counts: HashMap::new(),
        };
        for f in self.func_defs.values() {
            sites.block(&f.body);
        }
        self.single_call_fns = sites
            .counts
            .into_iter()
            .filter(|(name, count)| *count == 1 && self.func_defs.contains_key(name))
            .map(|(name, _)| name)
            .collect();
        if log::log_enabled!(log::Level::Debug) {
            let mut names: Vec<_> = self.single_call_fns.iter().cloned().collect();
            names.sort();
            log::debug!("native: single-call-site functions: {:?}", names);
        }
    }

    fn block_stmt_count(block: &lir::Block) -> usize {
        block.statements.iter().map(Self::stmt_count).sum()
    }

    fn stmt_count(stmt: &lir::Statement) -> usize {
        use lir::Statement;
        match stmt {
            Statement::If(i) => {
                1 + Self::stmt_count(&i.then_branch)
                    + i.else_branch
                        .as_ref()
                        .map(|e| Self::stmt_count(e))
                        .unwrap_or(0)
            }
            Statement::While(w) => 1 + Self::stmt_count(&w.body),
            Statement::DoWhile(d) => 1 + Self::stmt_count(&d.body),
            Statement::For(f) => {
                1 + Self::stmt_count(&f.body)
                    + f.initializer
                        .as_ref()
                        .map(|s| Self::stmt_count(s))
                        .unwrap_or(0)
            }
            Statement::Switch(sw) => {
                1 + sw
                    .cases
                    .iter()
                    .map(|c| Self::stmt_count(&c.body))
                    .sum::<usize>()
                    + sw.default
                        .as_ref()
                        .map(|d| Self::stmt_count(d))
                        .unwrap_or(0)
            }
            Statement::Compound(b) => Self::block_stmt_count(b),
            _ => 1,
        }
    }

    /// 内联禁用的语句：模式匹配与异常处理的代码生成受限，保守跳过。
    /// 语句（含嵌套块）中是否出现 `return`。用于判断内联体是否只有唯一
    /// 的尾部返回：这种形态可以省掉结果槽的存/跳/读。
    fn stmt_contains_return(stmt: &lir::Statement) -> bool {
        use lir::Statement;
        match stmt {
            Statement::Return(_) => true,
            Statement::If(i) => {
                Self::stmt_contains_return(&i.then_branch)
                    || i.else_branch
                        .as_ref()
                        .map(|e| Self::stmt_contains_return(e))
                        .unwrap_or(false)
            }
            Statement::While(w) => Self::stmt_contains_return(&w.body),
            Statement::DoWhile(d) => Self::stmt_contains_return(&d.body),
            Statement::For(f) => {
                Self::stmt_contains_return(&f.body)
                    || f.initializer
                        .as_ref()
                        .map(|s| Self::stmt_contains_return(s))
                        .unwrap_or(false)
            }
            Statement::Switch(sw) => {
                sw.cases.iter().any(|c| Self::stmt_contains_return(&c.body))
                    || sw
                        .default
                        .as_ref()
                        .map(|d| Self::stmt_contains_return(d))
                        .unwrap_or(false)
            }
            Statement::Compound(b) => b.statements.iter().any(Self::stmt_contains_return),
            _ => false,
        }
    }

    fn stmt_inline_forbidden(stmt: &lir::Statement) -> bool {
        use lir::Statement;
        match stmt {
            Statement::Match(_) | Statement::Try(_) => true,
            Statement::If(i) => {
                Self::stmt_inline_forbidden(&i.then_branch)
                    || i.else_branch
                        .as_ref()
                        .map(|e| Self::stmt_inline_forbidden(e))
                        .unwrap_or(false)
            }
            Statement::While(w) => Self::stmt_inline_forbidden(&w.body),
            Statement::DoWhile(d) => Self::stmt_inline_forbidden(&d.body),
            Statement::For(f) => {
                Self::stmt_inline_forbidden(&f.body)
                    || f.initializer
                        .as_ref()
                        .map(|s| Self::stmt_inline_forbidden(s))
                        .unwrap_or(false)
            }
            Statement::Switch(sw) => {
                sw.cases
                    .iter()
                    .any(|c| Self::stmt_inline_forbidden(&c.body))
                    || sw
                        .default
                        .as_ref()
                        .map(|d| Self::stmt_inline_forbidden(d))
                        .unwrap_or(false)
            }
            Statement::Compound(b) => b.statements.iter().any(Self::stmt_inline_forbidden),
            _ => false,
        }
    }

    fn collect_decl_types_block(block: &lir::Block, out: &mut HashMap<String, lir::Type>) {
        for s in &block.statements {
            Self::collect_decl_types_stmt(s, out);
        }
    }

    fn collect_decl_types_stmt(stmt: &lir::Statement, out: &mut HashMap<String, lir::Type>) {
        use lir::Statement;
        match stmt {
            Statement::Variable(v) => {
                out.insert(v.name.clone(), v.type_.clone());
            }
            Statement::If(i) => {
                Self::collect_decl_types_stmt(&i.then_branch, out);
                if let Some(e) = &i.else_branch {
                    Self::collect_decl_types_stmt(e, out);
                }
            }
            Statement::While(w) => Self::collect_decl_types_stmt(&w.body, out),
            Statement::DoWhile(d) => Self::collect_decl_types_stmt(&d.body, out),
            Statement::For(f) => {
                if let Some(i) = &f.initializer {
                    Self::collect_decl_types_stmt(i, out);
                }
                Self::collect_decl_types_stmt(&f.body, out);
            }
            Statement::Switch(sw) => {
                for c in &sw.cases {
                    Self::collect_decl_types_stmt(&c.body, out);
                }
                if let Some(d) = &sw.default {
                    Self::collect_decl_types_stmt(d, out);
                }
            }
            Statement::Compound(b) => Self::collect_decl_types_block(b, out),
            _ => {}
        }
    }

    fn rename_block(
        block: &mut lir::Block,
        prefix: &str,
        decls: &HashMap<String, lir::Type>,
        free: &mut dyn FnMut(&str),
        bad: &mut bool,
    ) {
        for s in &mut block.statements {
            Self::rename_stmt(s, prefix, decls, free, bad);
        }
    }

    fn rename_stmt(
        stmt: &mut lir::Statement,
        prefix: &str,
        decls: &HashMap<String, lir::Type>,
        free: &mut dyn FnMut(&str),
        bad: &mut bool,
    ) {
        use lir::Statement;
        match stmt {
            Statement::Variable(v) => {
                if decls.contains_key(v.name.as_str()) {
                    v.name = format!("{}{}", prefix, v.name);
                }
                if let Some(init) = &mut v.initializer {
                    Self::rename_expr(init, prefix, decls, free, bad);
                }
            }
            Statement::Expression(e) => Self::rename_expr(e, prefix, decls, free, bad),
            Statement::Return(Some(e)) => Self::rename_expr(e, prefix, decls, free, bad),
            Statement::If(i) => {
                Self::rename_expr(&mut i.condition, prefix, decls, free, bad);
                Self::rename_stmt(&mut i.then_branch, prefix, decls, free, bad);
                if let Some(e) = &mut i.else_branch {
                    Self::rename_stmt(e, prefix, decls, free, bad);
                }
            }
            Statement::While(w) => {
                Self::rename_expr(&mut w.condition, prefix, decls, free, bad);
                Self::rename_stmt(&mut w.body, prefix, decls, free, bad);
            }
            Statement::DoWhile(d) => {
                Self::rename_stmt(&mut d.body, prefix, decls, free, bad);
                Self::rename_expr(&mut d.condition, prefix, decls, free, bad);
            }
            Statement::For(f) => {
                if let Some(i) = &mut f.initializer {
                    Self::rename_stmt(i, prefix, decls, free, bad);
                }
                if let Some(c) = &mut f.condition {
                    Self::rename_expr(c, prefix, decls, free, bad);
                }
                if let Some(inc) = &mut f.increment {
                    Self::rename_expr(inc, prefix, decls, free, bad);
                }
                Self::rename_stmt(&mut f.body, prefix, decls, free, bad);
            }
            Statement::Switch(sw) => {
                Self::rename_expr(&mut sw.expression, prefix, decls, free, bad);
                for c in &mut sw.cases {
                    Self::rename_expr(&mut c.value, prefix, decls, free, bad);
                    Self::rename_stmt(&mut c.body, prefix, decls, free, bad);
                }
                if let Some(d) = &mut sw.default {
                    Self::rename_stmt(d, prefix, decls, free, bad);
                }
            }
            Statement::Compound(b) => Self::rename_block(b, prefix, decls, free, bad),
            Statement::Label(n) | Statement::Goto(n) => {
                *n = format!("{}{}", prefix, n);
            }
            _ => {}
        }
    }

    fn rename_expr(
        expr: &mut lir::Expression,
        prefix: &str,
        decls: &HashMap<String, lir::Type>,
        free: &mut dyn FnMut(&str),
        bad: &mut bool,
    ) {
        use lir::Expression;
        match expr {
            Expression::Variable(n) => {
                if decls.contains_key(n.as_str()) {
                    *n = format!("{}{}", prefix, n);
                } else {
                    free(n);
                }
            }
            Expression::Unary(_, e)
            | Expression::Cast(_, e)
            | Expression::Parenthesized(e)
            | Expression::Dereference(e)
            | Expression::AddressOf(e)
            | Expression::SizeOfExpr(e)
            | Expression::Member(e, _)
            | Expression::PointerMember(e, _) => Self::rename_expr(e, prefix, decls, free, bad),
            Expression::Binary(_, a, b)
            | Expression::Index(a, b)
            | Expression::Assign(a, b)
            | Expression::AssignOp(_, a, b) => {
                Self::rename_expr(a, prefix, decls, free, bad);
                Self::rename_expr(b, prefix, decls, free, bad);
            }
            Expression::Ternary(a, b, c) => {
                Self::rename_expr(a, prefix, decls, free, bad);
                Self::rename_expr(b, prefix, decls, free, bad);
                Self::rename_expr(c, prefix, decls, free, bad);
            }
            Expression::Comma(items) => {
                for e in items {
                    Self::rename_expr(e, prefix, decls, free, bad);
                }
            }
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                for i in items {
                    Self::rename_init(i, prefix, decls, free, bad);
                }
            }
            Expression::Call(func, args) => {
                let local_callee = match func.as_ref() {
                    Expression::Variable(fname) => {
                        if decls.contains_key(fname.as_str()) {
                            *bad = true;
                        } else {
                            free(fname);
                        }
                        true
                    }
                    _ => false,
                };
                if !local_callee {
                    Self::rename_expr(func, prefix, decls, free, bad);
                }
                for a in args {
                    Self::rename_expr(a, prefix, decls, free, bad);
                }
            }
            _ => {}
        }
    }

    fn rename_init(
        init: &mut lir::Initializer,
        prefix: &str,
        decls: &HashMap<String, lir::Type>,
        free: &mut dyn FnMut(&str),
        bad: &mut bool,
    ) {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::rename_expr(e, prefix, decls, free, bad),
            Initializer::List(items) => {
                for i in items {
                    Self::rename_init(i, prefix, decls, free, bad);
                }
            }
            Initializer::Named(_, inner) => Self::rename_init(inner, prefix, decls, free, bad),
            Initializer::Indexed(idx, inner) => {
                Self::rename_expr(idx, prefix, decls, free, bad);
                Self::rename_init(inner, prefix, decls, free, bad);
            }
        }
    }

    /// 语句级小函数内联（通用优化，按 IR 形状判断）：函数体 ≤40 条语句、
    /// 不含模式匹配/异常、无自递归/相互递归展开。实参依次求值到帧槽；函数
    /// 局部与形参以唯一前缀重命名；`return` 写入结果槽并跳到内联结束标签。
    /// 表达式是否读取局部 `name`：赋值的目标变量本身是写，不算读取；
    /// 下标/成员等复合目标内的基址表达式仍算读取。
    fn expr_reads_var(expr: &lir::Expression, name: &str) -> bool {
        use lir::Expression;
        match expr {
            Expression::Variable(n) => n == name,
            Expression::Assign(target, value) => {
                let target_reads = match target.as_ref() {
                    Expression::Variable(_) => false,
                    other => Self::expr_reads_var(other, name),
                };
                target_reads || Self::expr_reads_var(value, name)
            }
            Expression::AssignOp(_, target, value) => {
                Self::expr_reads_var(target, name) || Self::expr_reads_var(value, name)
            }
            Expression::Unary(_, inner)
            | Expression::Cast(_, inner)
            | Expression::Parenthesized(inner)
            | Expression::Dereference(inner)
            | Expression::AddressOf(inner)
            | Expression::SizeOfExpr(inner) => Self::expr_reads_var(inner, name),
            Expression::Binary(_, a, b) => {
                Self::expr_reads_var(a, name) || Self::expr_reads_var(b, name)
            }
            Expression::Ternary(a, b, c) => {
                Self::expr_reads_var(a, name)
                    || Self::expr_reads_var(b, name)
                    || Self::expr_reads_var(c, name)
            }
            Expression::Call(func, args) => {
                Self::expr_reads_var(func, name)
                    || args.iter().any(|a| Self::expr_reads_var(a, name))
            }
            Expression::Index(a, b) => {
                Self::expr_reads_var(a, name) || Self::expr_reads_var(b, name)
            }
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::expr_reads_var(o, name)
            }
            Expression::Comma(items) => items.iter().any(|e| Self::expr_reads_var(e, name)),
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                items.iter().any(|i| Self::initializer_reads_var(i, name))
            }
            _ => false,
        }
    }

    fn initializer_reads_var(init: &lir::Initializer, name: &str) -> bool {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::expr_reads_var(e, name),
            Initializer::List(items) => items.iter().any(|i| Self::initializer_reads_var(i, name)),
            Initializer::Named(_, inner) => Self::initializer_reads_var(inner, name),
            Initializer::Indexed(idx, inner) => {
                Self::expr_reads_var(idx, name) || Self::initializer_reads_var(inner, name)
            }
        }
    }

    /// Binding statement `t = base.field` / `t = base->field` of an inline
    /// body: `(temp, base, field)`.
    fn inline_temp_binding(stmt: &lir::Statement) -> Option<(String, String, String)> {
        use lir::{Expression, Statement};
        let (name, rhs) = match stmt {
            Statement::Variable(v) => (v.name.as_str(), v.initializer.as_ref()?),
            Statement::Expression(Expression::Assign(lhs, rhs)) => match lhs.as_ref() {
                Expression::Variable(n) => (n.as_str(), rhs.as_ref()),
                _ => return None,
            },
            _ => return None,
        };
        let (Expression::Member(obj, field) | Expression::PointerMember(obj, field)) = rhs else {
            return None;
        };
        let Expression::Variable(base) = obj.as_ref() else {
            return None;
        };
        Some((name.to_string(), base.clone(), field.clone()))
    }

    /// Temps of an inlined body bound once from a field read (`t = base.field`,
    /// at any block depth), where the binding dominates every read of the
    /// temp: accesses through them can reuse the caller loop's hoisted
    /// `base.field` facts. Bodies containing labels (arbitrary jumps) are
    /// skipped.
    fn collect_inline_field_temps(
        block: &lir::Block,
    ) -> std::collections::HashMap<String, (String, String)> {
        use std::collections::{HashMap, HashSet};
        let mut cands: HashMap<String, (String, String)> = HashMap::new();
        if Self::block_has_label(block) {
            return cands;
        }
        let writes = crate::list_view::scope_writes_block(&block.statements);
        Self::collect_field_bindings(&block.statements, &writes, &mut cands);
        if cands.is_empty() {
            return cands;
        }
        // Definite assignment: a candidate may only be replaced where its
        // (single) binding has executed on every path reaching the read.
        // Bindings inside a nested block do not dominate the enclosing level.
        let mut bad = HashSet::new();
        Self::check_binding_dominance(&block.statements, &cands, &HashSet::new(), &mut bad);
        cands.retain(|name, _| !bad.contains(name));
        cands
    }

    fn collect_field_bindings(
        stmts: &[lir::Statement],
        writes: &std::collections::HashMap<String, usize>,
        out: &mut std::collections::HashMap<String, (String, String)>,
    ) {
        use lir::Statement;
        for stmt in stmts {
            if let Some((name, base, field)) = Self::inline_temp_binding(stmt) {
                if writes.get(&name).copied().unwrap_or(0) == 1 {
                    out.insert(name, (base, field));
                }
            }
            match stmt {
                Statement::If(i) => {
                    Self::collect_field_bindings(std::slice::from_ref(&i.then_branch), writes, out);
                    if let Some(e) = &i.else_branch {
                        Self::collect_field_bindings(std::slice::from_ref(e), writes, out);
                    }
                }
                Statement::While(w) => {
                    Self::collect_field_bindings(std::slice::from_ref(&w.body), writes, out)
                }
                Statement::DoWhile(d) => {
                    Self::collect_field_bindings(std::slice::from_ref(&d.body), writes, out)
                }
                Statement::For(f) => {
                    if let Some(s) = &f.initializer {
                        Self::collect_field_bindings(std::slice::from_ref(s), writes, out);
                    }
                    Self::collect_field_bindings(std::slice::from_ref(&f.body), writes, out);
                }
                Statement::Switch(sw) => {
                    for c in &sw.cases {
                        Self::collect_field_bindings(std::slice::from_ref(&c.body), writes, out);
                    }
                    if let Some(d) = &sw.default {
                        Self::collect_field_bindings(std::slice::from_ref(d), writes, out);
                    }
                }
                Statement::Match(m) => {
                    for c in &m.cases {
                        Self::collect_field_bindings(&c.body.statements, writes, out);
                    }
                }
                Statement::Try(t) => {
                    Self::collect_field_bindings(&t.body.statements, writes, out);
                    for c in &t.catch_clauses {
                        Self::collect_field_bindings(&c.body.statements, writes, out);
                    }
                    if let Some(f) = &t.finally_block {
                        Self::collect_field_bindings(&f.statements, writes, out);
                    }
                }
                Statement::Compound(b) => Self::collect_field_bindings(&b.statements, writes, out),
                _ => {}
            }
        }
    }

    fn check_binding_dominance(
        stmts: &[lir::Statement],
        cands: &std::collections::HashMap<String, (String, String)>,
        bound: &std::collections::HashSet<String>,
        bad: &mut std::collections::HashSet<String>,
    ) {
        use lir::Statement;
        let mut bound = bound.clone();
        for stmt in stmts {
            Self::check_stmt_reads_dominance(stmt, cands, &bound, bad);
            if let Some((name, _, _)) = Self::inline_temp_binding(stmt) {
                if cands.contains_key(&name) {
                    bound.insert(name);
                }
            }
            match stmt {
                Statement::If(i) => {
                    Self::check_binding_dominance(
                        std::slice::from_ref(&i.then_branch),
                        cands,
                        &bound,
                        bad,
                    );
                    if let Some(e) = &i.else_branch {
                        Self::check_binding_dominance(std::slice::from_ref(e), cands, &bound, bad);
                    }
                }
                Statement::While(w) => {
                    Self::check_binding_dominance(
                        std::slice::from_ref(&w.body),
                        cands,
                        &bound,
                        bad,
                    );
                }
                Statement::DoWhile(d) => {
                    Self::check_binding_dominance(
                        std::slice::from_ref(&d.body),
                        cands,
                        &bound,
                        bad,
                    );
                }
                Statement::For(f) => {
                    let mut inner = bound.clone();
                    if let Some(s) = &f.initializer {
                        Self::check_stmt_reads_dominance(s, cands, &inner, bad);
                        if let Some((name, _, _)) = Self::inline_temp_binding(s) {
                            if cands.contains_key(&name) {
                                inner.insert(name);
                            }
                        }
                    }
                    if let Some(c) = &f.condition {
                        Self::check_expr_reads_dominance(c, cands, &inner, bad);
                    }
                    if let Some(i) = &f.increment {
                        Self::check_expr_reads_dominance(i, cands, &inner, bad);
                    }
                    Self::check_binding_dominance(
                        std::slice::from_ref(&f.body),
                        cands,
                        &inner,
                        bad,
                    );
                }
                Statement::Switch(sw) => {
                    for c in &sw.cases {
                        Self::check_expr_reads_dominance(&c.value, cands, &bound, bad);
                        Self::check_binding_dominance(
                            std::slice::from_ref(&c.body),
                            cands,
                            &bound,
                            bad,
                        );
                    }
                    if let Some(d) = &sw.default {
                        Self::check_binding_dominance(std::slice::from_ref(d), cands, &bound, bad);
                    }
                }
                Statement::Match(m) => {
                    for c in &m.cases {
                        if let Some(g) = &c.guard {
                            Self::check_expr_reads_dominance(g, cands, &bound, bad);
                        }
                        Self::check_binding_dominance(&c.body.statements, cands, &bound, bad);
                    }
                }
                Statement::Try(t) => {
                    Self::check_binding_dominance(&t.body.statements, cands, &bound, bad);
                    for c in &t.catch_clauses {
                        Self::check_binding_dominance(&c.body.statements, cands, &bound, bad);
                    }
                    if let Some(f) = &t.finally_block {
                        Self::check_binding_dominance(&f.statements, cands, &bound, bad);
                    }
                }
                Statement::Compound(b) => {
                    Self::check_binding_dominance(&b.statements, cands, &bound, bad)
                }
                _ => {}
            }
        }
    }

    /// Reads of candidate temps in the statement's own expressions (nested
    /// blocks are handled by the recursion in `check_binding_dominance`).
    fn check_stmt_reads_dominance(
        stmt: &lir::Statement,
        cands: &std::collections::HashMap<String, (String, String)>,
        bound: &std::collections::HashSet<String>,
        bad: &mut std::collections::HashSet<String>,
    ) {
        use lir::Statement;
        match stmt {
            Statement::Expression(e) | Statement::Return(Some(e)) => {
                Self::check_expr_reads_dominance(e, cands, bound, bad)
            }
            Statement::Variable(v) => {
                if let Some(e) = &v.initializer {
                    Self::check_expr_reads_dominance(e, cands, bound, bad);
                }
            }
            Statement::If(i) => Self::check_expr_reads_dominance(&i.condition, cands, bound, bad),
            Statement::While(w) => {
                Self::check_expr_reads_dominance(&w.condition, cands, bound, bad)
            }
            Statement::DoWhile(d) => {
                Self::check_expr_reads_dominance(&d.condition, cands, bound, bad)
            }
            Statement::Switch(sw) => {
                Self::check_expr_reads_dominance(&sw.expression, cands, bound, bad)
            }
            Statement::Match(m) => {
                Self::check_expr_reads_dominance(&m.scrutinee, cands, bound, bad)
            }
            // For is handled in `check_binding_dominance` (its initializer may
            // bind a temp that dominates the condition and body).
            _ => {}
        }
    }

    fn check_expr_reads_dominance(
        e: &lir::Expression,
        cands: &std::collections::HashMap<String, (String, String)>,
        bound: &std::collections::HashSet<String>,
        bad: &mut std::collections::HashSet<String>,
    ) {
        for name in cands.keys() {
            if !bound.contains(name) && Self::expr_reads_var(e, name) {
                bad.insert(name.clone());
            }
        }
    }

    fn stmt_has_label(stmt: &lir::Statement) -> bool {
        use lir::Statement;
        if matches!(stmt, Statement::Goto(_) | Statement::Label(_)) {
            return true;
        }
        match stmt {
            Statement::If(i) => {
                Self::stmt_has_label(&i.then_branch)
                    || i.else_branch
                        .as_ref()
                        .is_some_and(|e| Self::stmt_has_label(e))
            }
            Statement::While(w) => Self::stmt_has_label(&w.body),
            Statement::DoWhile(d) => Self::stmt_has_label(&d.body),
            Statement::For(f) => {
                f.initializer
                    .as_ref()
                    .is_some_and(|s| Self::stmt_has_label(s))
                    || Self::stmt_has_label(&f.body)
            }
            Statement::Switch(sw) => {
                sw.cases.iter().any(|c| Self::stmt_has_label(&c.body))
                    || sw.default.as_ref().is_some_and(|d| Self::stmt_has_label(d))
            }
            Statement::Match(m) => m.cases.iter().any(|c| Self::block_has_label(&c.body)),
            Statement::Try(t) => {
                Self::block_has_label(&t.body)
                    || t.catch_clauses
                        .iter()
                        .any(|c| Self::block_has_label(&c.body))
                    || t.finally_block
                        .as_ref()
                        .is_some_and(|f| Self::block_has_label(f))
            }
            Statement::Compound(b) => Self::block_has_label(b),
            _ => false,
        }
    }

    fn block_has_label(block: &lir::Block) -> bool {
        block.statements.iter().any(Self::stmt_has_label)
    }

    fn stmt_reads_var(stmt: &lir::Statement, name: &str) -> bool {
        use lir::Statement;
        match stmt {
            Statement::Expression(e) => Self::expr_reads_var(e, name),
            Statement::Variable(v) => v
                .initializer
                .as_ref()
                .is_some_and(|e| Self::expr_reads_var(e, name)),
            Statement::If(i) => {
                Self::expr_reads_var(&i.condition, name)
                    || Self::stmt_reads_var(&i.then_branch, name)
                    || i.else_branch
                        .as_ref()
                        .is_some_and(|e| Self::stmt_reads_var(e, name))
            }
            Statement::While(w) => {
                Self::expr_reads_var(&w.condition, name) || Self::stmt_reads_var(&w.body, name)
            }
            Statement::DoWhile(d) => {
                Self::stmt_reads_var(&d.body, name) || Self::expr_reads_var(&d.condition, name)
            }
            Statement::For(f) => {
                f.initializer
                    .as_ref()
                    .is_some_and(|s| Self::stmt_reads_var(s, name))
                    || f.condition
                        .as_ref()
                        .is_some_and(|e| Self::expr_reads_var(e, name))
                    || f.increment
                        .as_ref()
                        .is_some_and(|e| Self::expr_reads_var(e, name))
                    || Self::stmt_reads_var(&f.body, name)
            }
            Statement::Switch(sw) => {
                Self::expr_reads_var(&sw.expression, name)
                    || sw.cases.iter().any(|c| {
                        Self::expr_reads_var(&c.value, name) || Self::stmt_reads_var(&c.body, name)
                    })
                    || sw
                        .default
                        .as_ref()
                        .is_some_and(|d| Self::stmt_reads_var(d, name))
            }
            Statement::Match(m) => {
                Self::expr_reads_var(&m.scrutinee, name)
                    || m.cases.iter().any(|c| {
                        c.guard
                            .as_ref()
                            .is_some_and(|g| Self::expr_reads_var(g, name))
                            || Self::block_reads_var(&c.body, name)
                    })
            }
            Statement::Try(t) => {
                Self::block_reads_var(&t.body, name)
                    || t.catch_clauses
                        .iter()
                        .any(|c| Self::block_reads_var(&c.body, name))
                    || t.finally_block
                        .as_ref()
                        .is_some_and(|f| Self::block_reads_var(f, name))
            }
            Statement::Return(Some(e)) => Self::expr_reads_var(e, name),
            Statement::Compound(b) => Self::block_reads_var(b, name),
            _ => false,
        }
    }

    fn block_reads_var(block: &lir::Block, name: &str) -> bool {
        block
            .statements
            .iter()
            .any(|s| Self::stmt_reads_var(s, name))
    }

    /// 删除“无初值且从未被读取”的局部声明。这类声明只起占位作用，其写入
    /// 点会在需要时按需分配帧槽，因此删除不改变语义，只去掉冗余的置零。
    fn prune_unread_declarations(body: &mut lir::Block) {
        let snapshot = body.clone();
        body.statements.retain(|s| match s {
            lir::Statement::Variable(v) if v.initializer.is_none() => snapshot
                .statements
                .iter()
                .any(|other| Self::stmt_reads_var(other, &v.name)),
            _ => true,
        });
    }

    fn try_inline_user_call(&mut self, name: &str, args: &[lir::Expression]) -> NativeResult<bool> {
        if name == self.current_function || self.active_inlines.len() >= 3 {
            return Ok(false);
        }
        if self.active_inlines.iter().any(|n| n == name) {
            return Ok(false);
        }
        let (params, mut body) = {
            let Some(f) = self.func_defs.get(name) else {
                log::debug!("native: inline {} rejected: no definition", name);
                return Ok(false);
            };
            if f.parameters.len() != args.len() {
                log::debug!("native: inline {} rejected: arity", name);
                return Ok(false);
            }
            let mut body = f.body.clone();
            // 被内联的函数体常常带着前端的临时量声明（`Variable` 无初值、
            // 之后被其赋值覆盖）。这些声明会在每个内联点展开成一串无意义
            // 的置零存储；按“从未被读取”删除（写入点会按需分配帧槽）。
            // 先裁剪再衡量规模：否则仅凭声明就把小函数挡在阈值之外。
            Self::prune_unread_declarations(&mut body);
            let stmt_count = Self::block_stmt_count(&body);
            if stmt_count > 40 {
                // 全程序只有一个直接调用点的函数：内联后函数体只存在一份
                // 拷贝，且只在真实函数体（非内联副本）里展开，总代码量不
                // 增加；省下的调用与序言/尾声现场保存通常多于寄存器压力。
                // 上限只防病态大函数撑爆指令缓存。
                let single_call_ok = stmt_count <= 256
                    && self.active_inlines.is_empty()
                    && self.single_call_fns.contains(name);
                if !single_call_ok {
                    log::debug!(
                        "native: inline {} rejected: {} statements",
                        name,
                        stmt_count
                    );
                    return Ok(false);
                }
            }
            if body.statements.iter().any(Self::stmt_inline_forbidden) {
                log::debug!("native: inline {} rejected: forbidden statement", name);
                return Ok(false);
            }
            (f.parameters.clone(), body)
        };
        let mut decls: HashMap<String, lir::Type> = HashMap::new();
        for p in &params {
            decls.insert(p.name.clone(), p.type_.clone());
        }
        Self::collect_decl_types_block(&body, &mut decls);
        self.inline_seq += 1;
        let prefix = format!("__inl{}_{}_", self.inline_seq, name);
        let mut bad = false;
        let mut conflict = false;
        {
            let caller_names = &self.local_and_param_types;
            let caller_locals = &self.local_offsets;
            let promoted = &self.promoted;
            let mut free_cb = |n: &str| {
                if caller_names.contains_key(n)
                    || caller_locals.contains_key(n)
                    || promoted.contains_key(n)
                {
                    conflict = true;
                }
            };
            Self::rename_block(&mut body, &prefix, &decls, &mut free_cb, &mut bad);
        }
        if bad || conflict {
            log::debug!(
                "native: inline {} rejected: bad={} conflict={}",
                name,
                bad,
                conflict
            );
            return Ok(false);
        }
        for (n, ty) in &decls {
            self.local_and_param_types
                .insert(format!("{}{}", prefix, n), ty.clone());
        }
        // 内联体内“顶层单次赋值的字段句柄临时量”：访问点可复用调用方循环
        // 提升的 `base.field` 事实（见 hoisted_receiver_keys）。
        for (tmp, (base, field)) in Self::collect_inline_field_temps(&body) {
            self.inline_field_temps.insert(tmp, (base, field));
        }
        // 实参左到右求值。实参是类型一致、未被内联体写入/取地址的局部量时，
        // 直接把形参名绑定到实参的存储位置（槽或提升寄存器），省去实参槽的
        // 存/取；其余实参仍按顺序求值到帧槽。
        self.active_inlines.push(name.to_string());
        for (p, a) in params.iter().zip(args) {
            let pname = format!("{}{}", prefix, p.name);
            let mut bound = false;
            if !matches!(p.type_, lir::Type::Array(_, Some(_)))
                && !Self::block_param_unsafe(&body, &pname)
            {
                if let lir::Expression::Variable(v) = a {
                    let canonical = self.canonical_inline_base(v).to_string();
                    if canonical != pname {
                        self.inline_base_aliases.insert(pname.clone(), canonical);
                    }
                    let same_type = self
                        .local_and_param_types
                        .get(v)
                        .is_some_and(|t| *t == p.type_);
                    if same_type {
                        if let Some(&home) = self.promoted_xmm.get(v) {
                            self.promoted_xmm.insert(pname.clone(), home);
                            bound = true;
                        } else if let Some(&reg) = self.promoted.get(v) {
                            self.promoted.insert(pname.clone(), reg);
                            bound = true;
                        } else if let Some(&off) = self.local_offsets.get(v) {
                            self.local_offsets.insert(pname.clone(), off);
                            bound = true;
                        }
                    }
                }
            }
            if !bound {
                self.stack_size += 8;
                let off = self.stack_size as i32;
                if let Err(e) = self.gen_expr(a) {
                    self.active_inlines.pop();
                    return Err(e);
                }
                self.store_local(off, X86Register::Rax);
                self.local_offsets.insert(pname, off);
            }
        }
        // 单实参调用：最后一个实参的求值结果仍在 rax 中，形参槽刚写入同一
        // 值；函数体的首次读取若命中该形参，可直接沿用 rax，省去重载。
        if params.len() == 1 {
            let pname = format!("{}{}", prefix, params[0].name);
            if self.rax_cacheable_local(&pname) {
                self.rax_holds = Some(pname);
            }
        }
        // 内联体局部提升：借用调用点空闲（或已备份）的 callee-saved 寄存器。
        let promo = self.install_inline_promotion(&body, &params, &prefix);
        self.stack_size += 8;
        let ret_slot = self.stack_size as i32;
        let end_label = self.new_label("inline_end");
        let restore_label = (!promo.gpr_saves.is_empty() || !promo.xmm_saves.is_empty())
            .then(|| self.new_label("inline_promo_restore"));
        self.inline_returns.push((
            restore_label.clone().unwrap_or_else(|| end_label.clone()),
            ret_slot,
        ));
        // 唯一尾部 `return <expr>`：返回值已在 rax，无需经结果槽中转，
        // 也不需要落空路径与结果回读。
        let tail_return = match body.statements.last() {
            Some(lir::Statement::Return(_)) => {
                let head = &body.statements[..body.statements.len() - 1];
                !head.iter().any(Self::stmt_contains_return)
            }
            _ => false,
        };
        let tail = if tail_return {
            body.statements.pop()
        } else {
            None
        };
        let mut result = Ok(());
        for s in &body.statements {
            if let Err(e) = self.gen_statement(s) {
                result = Err(e);
                break;
            }
        }
        if result.is_ok() {
            if let Some(lir::Statement::Return(value)) = &tail {
                // 语句边界候选：前一条赋值留在 rax 的局部量可直接作为返回值。
                self.rax_pending = self.rax_holds.take();
                match value {
                    Some(e) => {
                        if let Err(e) = self.gen_expr(e) {
                            result = Err(e);
                        }
                    }
                    None => emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax)),
                }
                // 内联结果不是局部量：清除候选，避免调用者误用。
                self.rax_holds = None;
                self.rax_pending = None;
            }
        }
        self.inline_returns.pop();
        self.active_inlines.pop();
        result?;
        if tail_return {
            self.finish_inline_promotion(promo);
            return Ok(true);
        }
        // 未显式 return 的落空路径：结果槽置 0。
        emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax));
        self.store_local(ret_slot, X86Register::Rax);
        if let Some(label) = &restore_label {
            self.define_label(label);
        }
        self.finish_inline_promotion(promo);
        self.define_label(&end_label);
        self.load_local(X86Register::Rax, ret_slot);
        Ok(true)
    }

    /// `x_sb_append(builder, s)` 内联快速路径：builder 非空、字符串非空且
    /// 容量足够时，在机器码里扫描长度并逐字节复制（不做函数调用）；否则
    /// 调用运行时 helper（负责 null 与扩容）。XStrBuilder 布局：
    /// data@0、len@8、cap@16（与 xrt.c 一致）。
    fn try_emit_sb_append(&mut self, name: &str, args: &[lir::Expression]) -> NativeResult<bool> {
        if name != "x_sb_append" || args.len() != 2 || self.defined_functions.contains(name) {
            return Ok(false);
        }
        self.stack_size += 8;
        let b_slot = self.stack_size as i32;
        self.stack_size += 8;
        let s_slot = self.stack_size as i32;
        self.gen_expr(&args[0])?;
        self.store_local(b_slot, X86Register::Rax);
        self.gen_expr(&args[1])?;
        self.store_local(s_slot, X86Register::Rax);
        self.load_local(X86Register::Rdx, b_slot);
        self.load_local(X86Register::Rcx, s_slot);

        let slow = self.new_label("sb_append_slow");
        let done = self.new_label("sb_append_done");
        emit!(self, test_reg_reg(X86Register::Rdx, X86Register::Rdx));
        self.emit_jcc(Condition::E, &done); // 空 builder：运行时也是 no-op
        emit!(self, test_reg_reg(X86Register::Rcx, X86Register::Rcx));
        self.emit_jcc(Condition::E, &slow); // 空指针字符串交给 helper
                                            // 单字符追加是逐字符构建的热路径：不扫描长度、不进入复制循环。
                                            // 读取 s[1] 是安全的（字符串至少含其 NUL 终止符）。
        let general = self.new_label("sb_append_general");
        emit!(self, movzx_r64_m8(X86Register::Rax, X86Register::Rcx));
        emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
        self.emit_jcc(Condition::E, &done); // 空串：追加是 no-op
        emit!(
            self,
            movzx_r64_m8_disp(X86Register::R10, X86Register::Rcx, 1)
        );
        emit!(self, test_reg_reg(X86Register::R10, X86Register::R10));
        self.emit_jcc(Condition::NE, &general);
        emit!(self, mov_reg_mem(X86Register::R9, X86Register::Rdx, 8)); // len
        emit!(self, mov_reg_mem(X86Register::R10, X86Register::Rdx, 16)); // cap
        emit!(self, mov_reg_reg(X86Register::R11, X86Register::R9));
        emit!(self, add_reg_imm32(X86Register::R11, 2));
        emit!(self, cmp_reg_reg(X86Register::R11, X86Register::R10));
        self.emit_jcc(Condition::A, &slow);
        emit!(self, mov_reg_mem(X86Register::R8, X86Register::Rdx, 0)); // data
        emit!(self, add_reg_reg(X86Register::R8, X86Register::R9));
        // ax 低字节 = s[0]，高字节 = 0：一条 16 位存储写入字符与 NUL。
        emit!(self, mov_mem0_reg16(X86Register::R8, X86Register::Rax));
        emit!(self, inc_reg(X86Register::R9));
        emit!(self, mov_mem_reg(X86Register::Rdx, 8, X86Register::R9));
        self.emit_jmp(&done);
        self.define_label(&general);
        // 扫描长度：r11 扫指针，r8 计数（只用调用者保存寄存器：
        // Windows x64 的 rsi/rdi 是非易失的，不能在此破坏）。
        emit!(self, mov_reg_reg(X86Register::R11, X86Register::Rcx));
        emit!(self, xor_reg_reg(X86Register::R8, X86Register::R8));
        let scan = self.new_label("sb_scan");
        let scanned = self.new_label("sb_scanned");
        self.define_label(&scan);
        emit!(self, movzx_r64_m8(X86Register::Rax, X86Register::R11));
        emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
        self.emit_jcc(Condition::E, &scanned);
        emit!(self, inc_reg(X86Register::R11));
        emit!(self, inc_reg(X86Register::R8));
        self.emit_jmp(&scan);
        self.define_label(&scanned);
        // 容量检查：len + n + 1 <= cap
        emit!(self, mov_reg_mem(X86Register::R9, X86Register::Rdx, 8));
        emit!(self, mov_reg_mem(X86Register::R10, X86Register::Rdx, 16));
        emit!(self, mov_reg_reg(X86Register::Rax, X86Register::R9));
        emit!(self, add_reg_reg(X86Register::Rax, X86Register::R8));
        emit!(self, inc_reg(X86Register::Rax));
        emit!(self, cmp_reg_reg(X86Register::Rax, X86Register::R10));
        self.emit_jcc(Condition::A, &slow);
        emit!(self, dec_reg(X86Register::Rax));
        emit!(self, mov_reg_reg(X86Register::R10, X86Register::Rax)); // new_len
                                                                      // 复制：r11 = data + len
        emit!(self, mov_reg_mem(X86Register::R11, X86Register::Rdx, 0));
        emit!(self, add_reg_reg(X86Register::R11, X86Register::R9));
        let copy = self.new_label("sb_copy");
        let copied = self.new_label("sb_copied");
        self.define_label(&copy);
        emit!(self, test_reg_reg(X86Register::R8, X86Register::R8));
        self.emit_jcc(Condition::E, &copied);
        emit!(self, movzx_r64_m8(X86Register::Rax, X86Register::Rcx));
        emit!(self, mov_mem0_reg8(X86Register::R11, X86Register::Rax));
        emit!(self, inc_reg(X86Register::Rcx));
        emit!(self, inc_reg(X86Register::R11));
        emit!(self, dec_reg(X86Register::R8));
        self.emit_jmp(&copy);
        self.define_label(&copied);
        emit!(self, mov_reg_imm(X86Register::Rax, 0));
        emit!(self, mov_mem0_reg8(X86Register::R11, X86Register::Rax));
        emit!(self, mov_mem_reg(X86Register::Rdx, 8, X86Register::R10));
        self.emit_jmp(&done);

        self.define_label(&slow);
        self.emit_named_call_values(name, 2, 0, |s, i| {
            s.load_local(X86Register::Rax, if i == 0 { b_slot } else { s_slot });
            Ok(())
        })?;
        self.define_label(&done);
        Ok(true)
    }

    fn gen_call(&mut self, func: &lir::Expression, args: &[lir::Expression]) -> NativeResult<()> {
        use lir::Expression;

        // 仅当被调用者是“具名函数符号”（内部定义或外部 libc）时走直接调用；
        // 若被调用者是局部/全局变量（函数指针值），则走间接调用。
        let mut direct_name = match func {
            Expression::Variable(name)
                if !self.local_offsets.contains_key(name) && !self.is_global_var(name) =>
            {
                Some(name.clone())
            }
            _ => None,
        };

        // 内建打印函数：基于实参静态类型生成 printf 风格调用
        if let Some(name) = &direct_name {
            if matches!(
                name.as_str(),
                "println" | "print" | "print_inline" | "eprintln" | "eprint"
            ) {
                return self.gen_print_call(name, args);
            }
            // Runtime `__index__` expects an XValue* collection. C strings are
            // raw `char*` in LIR and must be boxed via `x_from_str` first
            // (same as Zig's `__x_index` helper).
            if name == "__index__" && args.len() == 2 {
                return self.gen_index_call(&args[0], &args[1]);
            }
            // SWAR popcount 惯用式：整段位运算用一条 POPCNT 替代。
            if args.len() == 1 {
                if let Some(kind) = self.popcount_fns.get(name).copied() {
                    self.gen_expr(&args[0])?;
                    if kind == PopcountKind::Bits32 {
                        // 只统计低 32 位：`mov eax,eax` 零扩展，32 位写入自动清高半。
                        emit!(self, mov_r32_r32(X86Register::Eax, X86Register::Eax));
                    }
                    emit!(self, popcnt_reg_reg(X86Register::Rax, X86Register::Rax));
                    return Ok(());
                }
            }
            // Scalar math intrinsics: sqrt/fabs lower to SSE2 instead of a
            // libm call (generic; skipped when the user defines the name).
            if self.try_emit_math_intrinsic(name, args)? {
                return Ok(());
            }
            // 类型化容器原语内联（通用表，与 benchmark 无关）。
            let typed_hit = self.try_emit_list_primitive(name, args)?;
            log::debug!(
                "native: call {} -> list primitive inlined={}",
                name,
                typed_hit
            );
            if typed_hit {
                return Ok(());
            }
            // 字符串构造器追加的内联快速路径（通用原语）。
            if TRY_SB_INLINE && self.try_emit_sb_append(name, args)? {
                return Ok(());
            }
            let (array_params, returns_array) = self.array_call_signature(name);
            // 定长数组签名：内联会绕过按值复制/隐藏 sret 约定，跳过。
            let array_sig = returns_array || array_params.iter().any(|b| *b);
            if !array_sig {
                // 单表达式纯函数内联：按 IR 形状（不是函数名）决定。
                if self.try_inline_pure_call(name, args)? {
                    return Ok(());
                }
                // 语句级小函数内联（通用；函数体过大/含匹配与异常时跳过）。
                if self.try_inline_user_call(name, args)? {
                    return Ok(());
                }
            }
            if returns_array {
                return Err(NativeError::Unimplemented(
                    "定长数组返回值必须直接赋给变量".to_string(),
                ));
            }
        }

        // Windows CRT 没有 getline；运行时提供同契约的 x_getline。
        if self.is_windows() && direct_name.as_deref() == Some("getline") {
            direct_name = Some("x_getline".to_string());
        }
        let variadic = matches!(
            direct_name.as_deref(),
            Some("printf" | "dprintf" | "fprintf" | "sprintf" | "snprintf")
        );

        match direct_name {
            Some(name) => {
                let nargs = args.len();
                let classes: Vec<ArgClass> = args
                    .iter()
                    .map(|a| {
                        if self.expr_is_float(a) {
                            ArgClass::Sse
                        } else {
                            ArgClass::Int
                        }
                    })
                    .collect();
                let ret_float = matches!(
                    self.func_return_types.get(&name),
                    Some(lir::Type::Float) | Some(lir::Type::Double) | Some(lir::Type::LongDouble)
                );
                let (array_params, _) = self.array_call_signature(&name);
                let is_array_arg = |i: usize| array_params.get(i).copied().unwrap_or(false);
                if classes.iter().all(|c| *c == ArgClass::Int) {
                    // 纯整型：支持寄存器之外的栈实参
                    self.emit_named_call_values(&name, nargs, 0, |s, i| {
                        if is_array_arg(i) {
                            s.gen_array_arg_address(&args[i])
                        } else {
                            s.gen_expr(&args[i])
                        }
                    })?;
                } else {
                    self.emit_named_call_classified(&name, &classes, variadic, |s, i| {
                        if is_array_arg(i) {
                            s.gen_array_arg_address(&args[i])
                        } else {
                            s.gen_expr(&args[i])
                        }
                    })?;
                }
                if ret_float {
                    // 浮点返回值在 xmm0，搬到 rax 的 f64 位
                    emit!(self, movq_gpr_xmm(X86Register::Rax, 0));
                }
            }
            None => {
                // 间接调用（函数指针）。静态类型已知时按参数类型区分 GPR/XMM；
                // Win64 用 4 个寄存器实参 + 32 字节 shadow space，两种 ABI 都
                // 支持寄存器之外的栈实参。
                let win64 = self.is_windows();
                let regs = self.int_arg_regs();
                let nargs = args.len();
                let (classes, ret_float) = match self.infer_expr_type(func) {
                    Some(lir::Type::FunctionPointer(ret, params)) => {
                        let mut classes: Vec<ArgClass> = params
                            .iter()
                            .map(|p| {
                                if matches!(
                                    Self::peel_qualified_ty(p),
                                    lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
                                ) {
                                    ArgClass::Sse
                                } else {
                                    ArgClass::Int
                                }
                            })
                            .collect();
                        classes.resize(nargs, ArgClass::Int);
                        classes.truncate(nargs);
                        let ret_float = matches!(
                            Self::peel_qualified_ty(&ret),
                            lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
                        );
                        (classes, ret_float)
                    }
                    _ => (vec![ArgClass::Int; nargs], false),
                };
                let all_int = classes.iter().all(|c| *c == ArgClass::Int);
                let int_count = classes.iter().filter(|c| **c == ArgClass::Int).count();
                let sse_count = nargs - int_count;
                // System V 的浮点/混合实参按类别计数使用寄存器；本实现只支持
                // 全部实参都能进寄存器的情形，超出时显式报错而不是错传。
                if !win64
                    && !all_int
                    && (int_count > ARG_REGS_SYSV.len() || sse_count > SSE_ARG_REGS.len())
                {
                    return Err(NativeError::Unimplemented(
                        "Native 后端暂不支持经函数指针传递超出寄存器数量的混合实参".to_string(),
                    ));
                }
                let nreg = if win64 {
                    nargs.min(ARG_REGS_WIN64.len())
                } else if all_int {
                    nargs.min(ARG_REGS_SYSV.len())
                } else {
                    nargs
                };
                let residual = nargs - nreg;
                let shadow_slots = if win64 { WIN64_SHADOW_SPACE / 8 } else { 0 };
                // 目标指针先压栈；寄存器实参弹出后，它位于剩余栈实参之上。
                let target_on_stack = residual > 0;
                let pad = if (self.stack_depth as usize
                    + residual
                    + usize::from(target_on_stack)
                    + shadow_slots)
                    % 2
                    == 1
                {
                    8
                } else {
                    0
                };
                if pad != 0 {
                    emit!(self, sub_reg_imm32(X86Register::Rsp, 8));
                }
                self.gen_expr(func)?;
                self.push(X86Register::Rax);
                for arg in args.iter().rev() {
                    self.gen_expr(arg)?;
                    self.push(X86Register::Rax);
                }
                if win64 {
                    // 位置 0..3 分别对应 RCX/RDX/R8/R9 或 XMM0..3
                    for (i, &class) in classes.iter().take(nreg).enumerate() {
                        self.pop(X86Register::Rax);
                        match class {
                            ArgClass::Int => {
                                emit!(self, mov_reg_reg(ARG_REGS_WIN64[i], X86Register::Rax));
                            }
                            ArgClass::Sse => {
                                emit!(self, movq_xmm_gpr(i as u8, X86Register::Rax));
                            }
                        }
                    }
                } else if all_int {
                    for &reg in regs.iter().take(nreg) {
                        self.pop(reg);
                    }
                } else {
                    // System V：按类别计数器分配 GPR/XMM
                    let mut gi = 0usize;
                    let mut si = 0usize;
                    for &class in classes.iter().take(nreg) {
                        self.pop(X86Register::Rax);
                        match class {
                            ArgClass::Int => {
                                emit!(self, mov_reg_reg(ARG_REGS_SYSV[gi], X86Register::Rax));
                                gi += 1;
                            }
                            ArgClass::Sse => {
                                emit!(self, movq_xmm_gpr(SSE_ARG_REGS[si], X86Register::Rax));
                                si += 1;
                            }
                        }
                    }
                }
                if target_on_stack {
                    // rsp 指向第 nreg 个实参，目标指针在 residual 个槽之后
                    emit!(self, mov_reg_reg(X86Register::R11, X86Register::Rsp));
                    emit!(self, add_reg_imm32(X86Register::R11, (residual * 8) as i32));
                    emit!(self, mov_reg_mem0(X86Register::R11, X86Register::R11));
                } else {
                    self.pop(X86Register::R11);
                }
                if win64 {
                    emit!(
                        self,
                        sub_reg_imm32(X86Register::Rsp, WIN64_SHADOW_SPACE as i32)
                    );
                }
                // System V 以 al 传递向量寄存器数，可变参数函数（如函数指针
                // 指向 printf）依赖它保存 XMM 实参；非可变函数忽略该值。
                if !win64 && sse_count > 0 {
                    emit!(self, mov_reg_imm(X86Register::Rax, sse_count as i64));
                } else {
                    emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax));
                }
                let xmm_saved = self.call_saved_xmm.clone();
                for &(home, off) in &xmm_saved {
                    emit!(self, movsd_mem_xmm(X86Register::Rbp, -off, home));
                }
                emit!(self, call_reg(X86Register::R11));
                for &(home, off) in &xmm_saved {
                    emit!(self, movsd_xmm_mem(home, X86Register::Rbp, -off));
                }
                if ret_float {
                    // 浮点返回值在 xmm0，搬到 rax 的 f64 位
                    emit!(self, movq_gpr_xmm(X86Register::Rax, 0));
                }
                let cleanup_slots = if target_on_stack { residual + 1 } else { 0 };
                let cleanup = cleanup_slots * 8 + pad + shadow_slots * 8;
                if cleanup != 0 {
                    emit!(self, add_reg_imm32(X86Register::Rsp, cleanup as i32));
                }
                self.stack_depth -= cleanup_slots as i32;
            }
        }
        Ok(())
    }

    /// 发射对具名函数的调用：参数值由 `emit_arg(self, i)` 依次产生于 rax。
    /// 负责寄存器/栈分配、16 字节栈对齐、Win64 shadow space，以及 System V
    /// 可变参数的 al(向量寄存器数)。
    fn emit_named_call_values<F>(
        &mut self,
        name: &str,
        nargs: usize,
        vec_count: u8,
        mut emit_arg: F,
    ) -> NativeResult<()>
    where
        F: FnMut(&mut Self, usize) -> NativeResult<()>,
    {
        let win64 = self.is_windows();
        let regs = self.int_arg_regs();
        let residual = nargs.saturating_sub(regs.len());
        let shadow_slots = if win64 { WIN64_SHADOW_SPACE / 8 } else { 0 };
        let pad = if (self.stack_depth as usize + residual + shadow_slots) % 2 == 1 {
            8
        } else {
            0
        };
        if pad != 0 {
            emit!(self, sub_reg_imm32(X86Register::Rsp, 8));
        }
        // 逆序压栈全部实参
        for i in (0..nargs).rev() {
            emit_arg(self, i)?;
            self.push(X86Register::Rax);
        }
        // 前 N 个弹入寄存器，其余留在栈上（顺序已正确）
        let nreg = nargs.min(regs.len());
        for &reg in regs.iter().take(nreg) {
            self.pop(reg);
        }
        // Win64：shadow space 位于寄存器实参弹出后、栈实参之下。调用指令
        // 执行时 [rsp] 起为 32 字节 shadow，[rsp+32] 起为第 5 个实参。
        if win64 {
            emit!(
                self,
                sub_reg_imm32(X86Register::Rsp, WIN64_SHADOW_SPACE as i32)
            );
        }
        if vec_count == 0 {
            emit!(self, xor_reg_reg(X86Register::Rax, X86Register::Rax));
        } else {
            emit!(self, mov_reg_imm(X86Register::Rax, vec_count as i64));
        }
        self.emit_call_named(name);
        let cleanup = (residual * 8 + pad + shadow_slots * 8) as i32;
        if cleanup != 0 {
            emit!(self, add_reg_imm32(X86Register::Rsp, cleanup));
        }
        self.stack_depth -= residual as i32;
        Ok(())
    }

    /// 带寄存器类别（Int/Sse）的具名调用。
    ///
    /// System V：按类别计数器分配 GPR/XMM，al = 使用的向量寄存器数。
    /// Win64：按参数位置分配（位置 i<4 → RCX/RDX/R8/R9 或 XMM0..3，
    /// i≥4 → 栈）；可变参数中的浮点值还要复制到同位置的整型寄存器。
    fn emit_named_call_classified<F>(
        &mut self,
        name: &str,
        classes: &[ArgClass],
        variadic: bool,
        mut emit_arg: F,
    ) -> NativeResult<()>
    where
        F: FnMut(&mut Self, usize) -> NativeResult<()>,
    {
        let win64 = self.is_windows();
        let nargs = classes.len();

        // 每个实参的落点：System V 按类别计数器分配（某个类别的寄存器用尽
        // 后，该类别后续实参进栈，另一类别仍可继续用寄存器）；Win64 按位置
        // 分配，位置 0..3 进寄存器，其余进栈。
        #[derive(Clone, Copy)]
        enum ArgHome {
            Gpr(usize),
            Xmm(usize),
            Stack(usize),
        }
        let mut homes: Vec<ArgHome> = Vec::with_capacity(nargs);
        let mut stack_args = 0usize;
        if win64 {
            for (i, &class) in classes.iter().enumerate() {
                if i < ARG_REGS_WIN64.len() {
                    homes.push(match class {
                        ArgClass::Int => ArgHome::Gpr(i),
                        ArgClass::Sse => ArgHome::Xmm(i),
                    });
                } else {
                    homes.push(ArgHome::Stack(stack_args));
                    stack_args += 1;
                }
            }
        } else {
            let mut gi = 0usize;
            let mut si = 0usize;
            for &class in classes {
                match class {
                    ArgClass::Int if gi < ARG_REGS_SYSV.len() => {
                        homes.push(ArgHome::Gpr(gi));
                        gi += 1;
                    }
                    ArgClass::Sse if si < SSE_ARG_REGS.len() => {
                        homes.push(ArgHome::Xmm(si));
                        si += 1;
                    }
                    ArgClass::Int => {
                        homes.push(ArgHome::Stack(stack_args));
                        stack_args += 1;
                        gi += 1;
                    }
                    ArgClass::Sse => {
                        homes.push(ArgHome::Stack(stack_args));
                        stack_args += 1;
                        si += 1;
                    }
                }
            }
        }
        let residual = stack_args;
        let shadow_slots = if win64 { WIN64_SHADOW_SPACE / 8 } else { 0 };
        let pad = if (self.stack_depth as usize + residual + shadow_slots) % 2 == 1 {
            8
        } else {
            0
        };
        if pad != 0 {
            emit!(self, sub_reg_imm32(X86Register::Rsp, 8));
        }
        // System V：先为栈实参预留最终位置（[rsp] 起依次为第 1、2…个栈实参），
        // 寄存器实参先压栈暂存，最后统一分配，避免跨实参求值破坏寄存器。
        if !win64 && residual > 0 {
            emit!(self, sub_reg_imm32(X86Register::Rsp, (residual * 8) as i32));
        }
        // 逆序压栈全部实参
        for i in (0..nargs).rev() {
            emit_arg(self, i)?;
            self.push(X86Register::Rax);
        }
        if win64 {
            // 顺序弹出块寄存器实参，按位置放入对应寄存器
            let nreg = nargs.min(ARG_REGS_WIN64.len());
            for (i, &class) in classes.iter().take(nreg).enumerate() {
                self.pop(X86Register::Rax);
                match class {
                    ArgClass::Int => {
                        emit!(self, mov_reg_reg(ARG_REGS_WIN64[i], X86Register::Rax));
                    }
                    ArgClass::Sse => {
                        emit!(self, movq_xmm_gpr(i as u8, X86Register::Rax));
                        if variadic {
                            // MS x64：可变参数浮点值同时复制到整型寄存器
                            emit!(self, mov_reg_reg(ARG_REGS_WIN64[i], X86Register::Rax));
                        }
                    }
                }
            }
            emit!(
                self,
                sub_reg_imm32(X86Register::Rsp, WIN64_SHADOW_SPACE as i32)
            );
        } else {
            // 顺序弹出：寄存器实参直接落位，栈实参写回预留区。
            // 弹出第 i 个实参后，暂存区还剩 nargs-i-1 个槽位，
            // 预留区起点相对 rsp 的偏移即其大小。
            let mut xmm_used = 0u8;
            for (i, &home) in homes.iter().enumerate() {
                self.pop(X86Register::Rax);
                match home {
                    ArgHome::Gpr(r) => {
                        emit!(self, mov_reg_reg(ARG_REGS_SYSV[r], X86Register::Rax));
                    }
                    ArgHome::Xmm(r) => {
                        emit!(self, movq_xmm_gpr(SSE_ARG_REGS[r], X86Register::Rax));
                        xmm_used += 1;
                    }
                    ArgHome::Stack(j) => {
                        let disp = ((nargs - i - 1 + j) * 8) as i32;
                        emit!(self, mov_mem_reg(X86Register::Rsp, disp, X86Register::Rax));
                    }
                }
            }
            emit!(self, mov_reg_imm(X86Register::Rax, xmm_used as i64)); // al = 向量寄存器数
        }
        self.emit_call_named(name);
        let cleanup = (residual * 8 + pad + shadow_slots * 8) as i32;
        if cleanup != 0 {
            emit!(self, add_reg_imm32(X86Register::Rsp, cleanup));
        }
        // Win64 的栈实参是 push 进去的（计入 depth），cleanup 已连同 shadow
        // 一起移除，因此这里要回退 residual；System V 的栈实参写入从未计入
        // depth 的预留区，暂存值全部弹出后 depth 已回到进入时的值。
        if win64 {
            self.stack_depth -= residual as i32;
        }
        Ok(())
    }

    /// `__index__(coll, idx)` — box C-string collections before calling runtime.
    fn gen_index_call(
        &mut self,
        coll: &lir::Expression,
        idx: &lir::Expression,
    ) -> NativeResult<()> {
        if self.expr_is_cstr(coll) {
            // __index__(x_from_str(coll), idx) — mirrors Zig `__x_index`.
            self.emit_named_call_values("__index__", 2, 0, |s, i| {
                if i == 0 {
                    s.emit_named_call_values("x_from_str", 1, 0, |s2, _| s2.gen_expr(coll))
                } else {
                    s.gen_expr(idx)
                }
            })
        } else {
            self.emit_named_call_values("__index__", 2, 0, |s, i| {
                if i == 0 {
                    s.gen_expr(coll)
                } else {
                    s.gen_expr(idx)
                }
            })
        }
    }

    /// True when the expression is a C string pointer (`char*` / `*character`).
    fn expr_is_cstr(&self, e: &lir::Expression) -> bool {
        fn unwrap_ty(ty: &lir::Type) -> &lir::Type {
            match ty {
                lir::Type::Qualified(_, inner) => unwrap_ty(inner),
                other => other,
            }
        }
        match self.infer_expr_type(e).as_ref().map(unwrap_ty) {
            Some(lir::Type::Pointer(inner)) => {
                matches!(
                    unwrap_ty(inner),
                    lir::Type::Char | lir::Type::Schar | lir::Type::Uchar
                )
            }
            Some(lir::Type::Array(inner, _)) => {
                matches!(
                    unwrap_ty(inner),
                    lir::Type::Char | lir::Type::Schar | lir::Type::Uchar
                )
            }
            _ => matches!(e, lir::Expression::Literal(lir::Literal::String(_))),
        }
    }

    /// 生成 println/print/eprintln 等的 printf/dprintf 调用。
    fn gen_print_call(&mut self, name: &str, args: &[lir::Expression]) -> NativeResult<()> {
        let newline = !matches!(name, "print_inline" | "eprint");
        let to_stderr = matches!(name, "eprintln" | "eprint");

        // 计算每个实参的打印种类与格式串
        let kinds: Vec<PrintKind> = args.iter().map(|a| self.print_kind_of(a)).collect();
        let mut fmt = String::new();
        for (i, k) in kinds.iter().enumerate() {
            if i > 0 {
                fmt.push(' ');
            }
            fmt.push_str(k.spec());
        }
        if newline {
            fmt.push('\n');
        }

        // 组织 printf 实参： [fmt] + args。eprintln 在 POSIX 上用
        // dprintf([2, fmt] + args)；Windows CRT 没有 dprintf，改用
        // fprintf(stderr, fmt, ...)。
        let win64 = self.is_windows();
        let callee = if !to_stderr {
            "printf"
        } else if win64 {
            "fprintf"
        } else {
            "dprintf"
        };
        let lead = if to_stderr { 2 } else { 1 }; // 引导实参数（stream/fd + fmt）

        // 实参类别：fd/fmt 为 Int，浮点实参为 Sse，其余 Int
        let mut classes: Vec<ArgClass> = Vec::with_capacity(lead + args.len());
        for _ in 0..lead {
            classes.push(ArgClass::Int);
        }
        for k in &kinds {
            classes.push(if matches!(k, PrintKind::Float) {
                ArgClass::Sse
            } else {
                ArgClass::Int
            });
        }

        let fmt_clone = fmt.clone();
        let kinds_ref = &kinds;
        self.emit_named_call_classified(callee, &classes, true, |s, i| {
            if to_stderr && i == 0 {
                if win64 {
                    // stderr 在 Windows 是 CRT 宏，由运行时访问器返回 FILE*
                    s.emit_named_call_values("xrt_stderr", 0, 0, |_, _| Ok(()))
                } else {
                    emit!(s, mov_reg_imm(X86Register::Rax, 2));
                    Ok(())
                }
            } else if i == lead - 1 {
                s.emit_lea_string(X86Register::Rax, &fmt_clone);
                Ok(())
            } else {
                let arg = &args[i - lead];
                match kinds_ref[i - lead] {
                    PrintKind::Bool => s.gen_bool_to_cstr(arg),
                    _ => s.gen_expr(arg),
                }
            }
        })
    }

    /// 计算实参在 printf 中应使用的打印种类
    fn print_kind_of(&self, e: &lir::Expression) -> PrintKind {
        match self.infer_expr_type(e) {
            Some(ty) => PrintKind::from_type(&ty),
            None => PrintKind::Int,
        }
    }

    /// 把布尔值（rax 中 0/1）转换为指向 "true"/"false" 的 C 字符串指针（结果在 rax）
    fn gen_bool_to_cstr(&mut self, e: &lir::Expression) -> NativeResult<()> {
        self.gen_expr(e)?;
        let lt = self.new_label("bt");
        let le = self.new_label("be");
        emit!(self, test_reg_reg(X86Register::Rax, X86Register::Rax));
        self.emit_jcc(Condition::NE, &lt);
        self.emit_lea_string(X86Register::Rax, "false");
        self.emit_jmp(&le);
        self.define_label(&lt);
        self.emit_lea_string(X86Register::Rax, "true");
        self.define_label(&le);
        Ok(())
    }

    // ========================================================================
    // 静态类型推断（尽力而为，用于打印/sized 访问）
    // ========================================================================

    fn lit_type(lit: &lir::Literal) -> lir::Type {
        use lir::{Literal, Type};
        match lit {
            Literal::Integer(_) | Literal::Long(_) | Literal::LongLong(_) => Type::Long,
            Literal::UnsignedInteger(_)
            | Literal::UnsignedLong(_)
            | Literal::UnsignedLongLong(_) => Type::Ulong,
            Literal::Float(_) => Type::Float,
            Literal::Double(_) => Type::Double,
            Literal::Char(_) => Type::Char,
            Literal::String(_) => Type::Pointer(Box::new(Type::Char)),
            Literal::Bool(_) => Type::Bool,
            Literal::NullPointer => Type::Pointer(Box::new(Type::Void)),
        }
    }

    fn infer_expr_type(&self, e: &lir::Expression) -> Option<lir::Type> {
        use lir::{BinaryOp, Expression, Type, UnaryOp};
        match e {
            Expression::Literal(l) => Some(Self::lit_type(l)),
            Expression::Variable(n) => self
                .local_and_param_types
                .get(n)
                .cloned()
                .or_else(|| self.global_types.get(n).cloned()),
            Expression::Cast(ty, _) => Some(ty.clone()),
            Expression::Parenthesized(i) => self.infer_expr_type(i),
            Expression::Unary(op, i) => match op {
                UnaryOp::Not => Some(Type::Bool),
                UnaryOp::Reference | UnaryOp::MutableReference => Some(Type::Pointer(Box::new(
                    self.infer_expr_type(i).unwrap_or(Type::Void),
                ))),
                _ => self.infer_expr_type(i),
            },
            Expression::Binary(op, l, _) => {
                if matches!(
                    op,
                    BinaryOp::Equal
                        | BinaryOp::NotEqual
                        | BinaryOp::LessThan
                        | BinaryOp::LessThanEqual
                        | BinaryOp::GreaterThan
                        | BinaryOp::GreaterThanEqual
                        | BinaryOp::LogicalAnd
                        | BinaryOp::LogicalOr
                ) {
                    Some(Type::Bool)
                } else {
                    self.infer_expr_type(l)
                }
            }
            Expression::AddressOf(i) => Some(Type::Pointer(Box::new(
                self.infer_expr_type(i).unwrap_or(Type::Void),
            ))),
            Expression::Dereference(i) => match self.infer_expr_type(i) {
                Some(Type::Pointer(p)) => Some(*p),
                Some(Type::Array(p, _)) => Some(*p),
                _ => None,
            },
            Expression::Index(a, _) => self.index_elem_type(a),
            Expression::Ternary(_, t, _) => self.infer_expr_type(t),
            Expression::Assign(t, _) => self.infer_expr_type(t),
            Expression::Member(o, f) => self.member_field_type(o, f, false),
            Expression::PointerMember(o, f) => self.member_field_type(o, f, true),
            // 直接调用的返回类型来自函数签名（extern 的 Double 必须被识别，
            // 否则 `float_fn() as Float` 会对裸位模式再做一次 int→double）。
            Expression::Call(func, _) => match func.as_ref() {
                Expression::Variable(name) => self.func_return_types.get(name).cloned(),
                _ => None,
            },
            _ => None,
        }
    }

    fn index_elem_type(&self, arr: &lir::Expression) -> Option<lir::Type> {
        match self.infer_expr_type(arr) {
            Some(lir::Type::Pointer(p)) => Some(*p),
            Some(lir::Type::Array(p, _)) => Some(*p),
            _ => None,
        }
    }

    fn member_field_type(
        &self,
        obj: &lir::Expression,
        field: &str,
        via_ptr: bool,
    ) -> Option<lir::Type> {
        // X class instances are heap pointers at runtime even when the LIR
        // spells the field type as the bare struct name, so a `.field` read
        // must fall back to the pointee struct when the aggregate inference
        // does not match.
        let sname = if via_ptr {
            self.infer_pointee_struct_for_expr(obj)
        } else {
            self.infer_aggregate_struct_for_expr(obj)
                .or_else(|| self.infer_pointee_struct_for_expr(obj))
        }?;
        self.field_types
            .get(&format!("{}::{}", sname, field))
            .cloned()
    }

    /// 把 reg *= size（用于 Index 偏移计算）
    fn scale_reg(&mut self, reg: X86Register, size: usize) {
        match size {
            0 | 1 => {}
            2 => emit!(self, shl_reg_imm8(reg, 1)),
            4 => emit!(self, shl_reg_imm8(reg, 2)),
            8 => emit!(self, shl_reg_imm8(reg, 3)),
            16 => emit!(self, shl_reg_imm8(reg, 4)),
            n if n.is_power_of_two() => {
                emit!(self, shl_reg_imm8(reg, n.trailing_zeros() as u8))
            }
            n => emit!(self, imul_reg_imm32(reg, reg, n as i32)),
        }
    }

    /// 从 [rax] 按元素大小加载到 rax（带符号/零扩展）
    fn emit_sized_load(&mut self, elem_ty: Option<&lir::Type>, size: usize) {
        let signed = elem_ty.map(Self::is_signed_int).unwrap_or(true);
        match size {
            1 => emit!(self, movzx_r64_m8(X86Register::Rax, X86Register::Rax)),
            2 => emit!(self, movzx_r64_m16(X86Register::Rax, X86Register::Rax)),
            4 => {
                if signed {
                    emit!(self, movsxd_r64_m32(X86Register::Rax, X86Register::Rax));
                } else {
                    emit!(self, mov_r32_m32(X86Register::Rax, X86Register::Rax));
                }
            }
            _ => emit!(self, mov_reg_mem0(X86Register::Rax, X86Register::Rax)),
        }
    }

    /// 把 rcx 中的值按大小存入 [rax]
    fn emit_sized_store(&mut self, size: usize) {
        match size {
            1 => emit!(self, mov_mem0_reg8(X86Register::Rax, X86Register::Rcx)),
            2 => emit!(self, mov_mem0_reg16(X86Register::Rax, X86Register::Rcx)),
            4 => emit!(self, mov_mem0_reg32(X86Register::Rax, X86Register::Rcx)),
            _ => emit!(self, mov_mem0_reg(X86Register::Rax, X86Register::Rcx)),
        }
    }

    fn is_signed_int(ty: &lir::Type) -> bool {
        use lir::Type;
        let ty = match ty {
            Type::Qualified(_, i) => i.as_ref(),
            t => t,
        };
        matches!(
            ty,
            Type::Char
                | Type::Schar
                | Type::Short
                | Type::Int
                | Type::Long
                | Type::LongLong
                | Type::Ptrdiff
                | Type::Intptr
        )
    }

    /// 前/后自增自减： `pre` 为真返回新值，否则返回旧值。当前支持变量目标。
    fn gen_inc_dec(&mut self, target: &lir::Expression, delta: i64, pre: bool) -> NativeResult<()> {
        use lir::Expression;
        match target {
            Expression::Variable(name) if self.promoted.contains_key(name) => {
                let reg = self.promoted[name];
                if reg != X86Register::Rax {
                    emit!(self, mov_reg_reg(X86Register::Rax, reg));
                }
                if !pre {
                    self.push(X86Register::Rax); // 保存旧值
                }
                if delta >= 0 {
                    emit!(self, add_reg_imm32(X86Register::Rax, delta as i32));
                } else {
                    emit!(self, sub_reg_imm32(X86Register::Rax, (-delta) as i32));
                }
                if reg != X86Register::Rax {
                    emit!(self, mov_reg_reg(reg, X86Register::Rax));
                }
                if !pre {
                    self.pop(X86Register::Rax); // 恢复旧值作为结果
                }
                Ok(())
            }
            Expression::Variable(name) if self.local_offsets.contains_key(name) => {
                // If the value is promoted into an XMM home, its stack slot is
                // stale; surface the live value instead.
                if self.promoted_xmm.contains_key(name) {
                    emit!(
                        self,
                        movq_gpr_xmm(X86Register::Rax, self.promoted_xmm[name])
                    );
                } else {
                    let offset = self.local_offsets[name];
                    self.load_local(X86Register::Rax, offset);
                }
                let offset = self.local_offsets[name];
                if !pre {
                    self.push(X86Register::Rax); // 保存旧值
                }
                if delta >= 0 {
                    emit!(self, add_reg_imm32(X86Register::Rax, delta as i32));
                } else {
                    emit!(self, sub_reg_imm32(X86Register::Rax, (-delta) as i32));
                }
                self.store_local(offset, X86Register::Rax);
                if !pre {
                    self.pop(X86Register::Rax); // 恢复旧值作为结果
                }
                Ok(())
            }
            _ => {
                // 退化：求值一次（不保证语义完整）
                self.gen_expr(target)?;
                if delta >= 0 {
                    emit!(self, add_reg_imm32(X86Register::Rax, delta as i32));
                } else {
                    emit!(self, sub_reg_imm32(X86Register::Rax, (-delta) as i32));
                }
                Ok(())
            }
        }
    }

    // ========================================================================
    // 类型与字段偏移（移植自原汇编生成器的纯逻辑）
    // ========================================================================

    /// 原生后端内部以 8 字节双精度表示 Float/Double 局部量。
    fn is_f64_local_type(ty: &lir::Type) -> bool {
        match ty {
            lir::Type::Float | lir::Type::Double => true,
            lir::Type::Qualified(_, inner) => Self::is_f64_local_type(inner),
            _ => false,
        }
    }

    fn type_size(&self, ty: &lir::Type) -> usize {
        use lir::Type;
        match ty {
            Type::Void => 0,
            Type::Bool => 1,
            Type::Char | Type::Schar | Type::Uchar => 1,
            Type::Short | Type::Ushort => 2,
            Type::Int | Type::Uint => 4,
            // 原生后端内部统一以 8 字节双精度处理浮点
            Type::Float | Type::Long | Type::Ulong | Type::Double | Type::Pointer(_) => 8,
            // 64 位整数与指针同宽；只有 x87 long double 才是 16 字节。
            Type::LongLong | Type::UlongLong => 8,
            Type::LongDouble => 16,
            Type::Tuple(items) => items.iter().map(Type::size_of).sum(),
            _ => 8,
        }
    }

    fn type_align(&self, ty: &lir::Type) -> usize {
        self.type_size(ty).max(1)
    }

    fn collect_var_types_stmt(stmt: &lir::Statement, types: &mut HashMap<String, lir::Type>) {
        match stmt {
            lir::Statement::Variable(var) => {
                types.insert(var.name.clone(), var.type_.clone());
            }
            lir::Statement::Compound(block) => {
                for s in &block.statements {
                    Self::collect_var_types_stmt(s, types);
                }
            }
            lir::Statement::If(if_stmt) => {
                Self::collect_var_types_stmt(&if_stmt.then_branch, types);
                if let Some(else_branch) = &if_stmt.else_branch {
                    Self::collect_var_types_stmt(else_branch, types);
                }
            }
            lir::Statement::For(for_stmt) => {
                if let Some(init) = &for_stmt.initializer {
                    Self::collect_var_types_stmt(init, types);
                }
                Self::collect_var_types_stmt(&for_stmt.body, types);
            }
            lir::Statement::While(while_stmt) => {
                Self::collect_var_types_stmt(&while_stmt.body, types);
            }
            lir::Statement::DoWhile(do_while) => {
                Self::collect_var_types_stmt(&do_while.body, types);
            }
            _ => {}
        }
    }

    fn peel_qualified_ty(ty: &lir::Type) -> &lir::Type {
        match ty {
            lir::Type::Qualified(_, inner) => Self::peel_qualified_ty(inner),
            t => t,
        }
    }

    // ========================================================================
    // 局部寄存器提升
    // ========================================================================

    /// 8 字节标量类型可以整体放进一个 GPR（浮点以 f64 位模式存放）。
    fn promotable_type(ty: &lir::Type) -> bool {
        matches!(
            Self::peel_qualified_ty(ty),
            lir::Type::Bool
                | lir::Type::Char
                | lir::Type::Schar
                | lir::Type::Uchar
                | lir::Type::Short
                | lir::Type::Ushort
                | lir::Type::Int
                | lir::Type::Uint
                | lir::Type::Long
                | lir::Type::Ulong
                | lir::Type::LongLong
                | lir::Type::UlongLong
                | lir::Type::Float
                | lir::Type::Double
                | lir::Type::Pointer(_)
        )
    }

    fn scan_expr_uses(expr: &lir::Expression, depth: u32, scan: &mut PromotionScan) {
        use lir::Expression;
        let w = 1u64 << (2 * depth.min(7));
        match expr {
            Expression::Variable(name) => {
                *scan.uses.entry(name.clone()).or_insert(0) += w;
            }
            Expression::AddressOf(inner) => {
                if let Expression::Variable(name) = &**inner {
                    scan.banned.insert(name.clone());
                }
                Self::scan_expr_uses(inner, depth, scan);
            }
            Expression::Unary(lir::UnaryOp::Reference | lir::UnaryOp::MutableReference, inner) => {
                // `&x`（MIR 用 Unary Reference 表示）：被取地址的局部必须留在
                // 栈上，否则 AddressOf 找不到帧槽（提升后寄存器里只有值）。
                if let Expression::Variable(name) = &**inner {
                    scan.banned.insert(name.clone());
                }
                Self::scan_expr_uses(inner, depth, scan);
            }
            Expression::Unary(_, inner)
            | Expression::Cast(_, inner)
            | Expression::Parenthesized(inner)
            | Expression::Dereference(inner)
            | Expression::SizeOfExpr(inner) => Self::scan_expr_uses(inner, depth, scan),
            Expression::Binary(_, a, b) | Expression::Assign(a, b) => {
                // Assign 的目标若为变量只算一次写；递归仍会统计读目标里的
                // 其它变量（如下标），但 Variable 目标本身不再重复计数。
                if let Expression::Assign(t, _) = expr {
                    if let Expression::Variable(name) = &**t {
                        *scan.uses.entry(name.clone()).or_insert(0) += w;
                    } else {
                        Self::scan_expr_uses(t, depth, scan);
                    }
                    return Self::scan_expr_uses(b, depth, scan);
                }
                Self::scan_expr_uses(a, depth, scan);
                Self::scan_expr_uses(b, depth, scan);
            }
            Expression::AssignOp(_, target, value) => {
                if let Expression::Variable(name) = &**target {
                    *scan.uses.entry(name.clone()).or_insert(0) += 2 * w;
                } else {
                    Self::scan_expr_uses(target, depth, scan);
                }
                Self::scan_expr_uses(value, depth, scan);
            }
            Expression::Ternary(a, b, c) => {
                Self::scan_expr_uses(a, depth, scan);
                Self::scan_expr_uses(b, depth, scan);
                Self::scan_expr_uses(c, depth, scan);
            }
            Expression::Call(func, args) => {
                Self::scan_expr_uses(func, depth, scan);
                for a in args {
                    Self::scan_expr_uses(a, depth, scan);
                }
            }
            Expression::Index(a, b) => {
                Self::scan_expr_uses(a, depth, scan);
                Self::scan_expr_uses(b, depth, scan);
            }
            Expression::Member(o, _) | Expression::PointerMember(o, _) => {
                Self::scan_expr_uses(o, depth, scan)
            }
            Expression::Comma(items) => {
                for e in items {
                    Self::scan_expr_uses(e, depth, scan);
                }
            }
            Expression::InitializerList(items) | Expression::CompoundLiteral(_, items) => {
                for init in items {
                    Self::scan_initializer_uses(init, depth, scan);
                }
            }
            _ => {}
        }
    }

    fn scan_initializer_uses(init: &lir::Initializer, depth: u32, scan: &mut PromotionScan) {
        use lir::Initializer;
        match init {
            Initializer::Expression(e) => Self::scan_expr_uses(e, depth, scan),
            Initializer::List(items) => {
                for i in items {
                    Self::scan_initializer_uses(i, depth, scan);
                }
            }
            Initializer::Named(_, inner) => Self::scan_initializer_uses(inner, depth, scan),
            Initializer::Indexed(idx, inner) => {
                Self::scan_expr_uses(idx, depth, scan);
                Self::scan_initializer_uses(inner, depth, scan);
            }
        }
    }

    fn scan_stmt_uses(stmt: &lir::Statement, depth: u32, scan: &mut PromotionScan) {
        use lir::Statement;
        let w = 1u64 << (2 * depth.min(7));
        match stmt {
            Statement::Variable(var) => {
                *scan.decls.entry(var.name.clone()).or_insert(0) += 1;
                *scan.uses.entry(var.name.clone()).or_insert(0) += w;
                if let Some(init) = &var.initializer {
                    Self::scan_expr_uses(init, depth, scan);
                }
            }
            Statement::Expression(e) => Self::scan_expr_uses(e, depth, scan),
            Statement::If(i) => {
                Self::scan_expr_uses(&i.condition, depth, scan);
                Self::scan_stmt_uses(&i.then_branch, depth, scan);
                if let Some(e) = &i.else_branch {
                    Self::scan_stmt_uses(e, depth, scan);
                }
            }
            Statement::While(wstmt) => {
                Self::scan_expr_uses(&wstmt.condition, depth, scan);
                Self::scan_stmt_uses(&wstmt.body, depth + 1, scan);
            }
            Statement::DoWhile(d) => {
                Self::scan_stmt_uses(&d.body, depth + 1, scan);
                Self::scan_expr_uses(&d.condition, depth, scan);
            }
            Statement::For(f) => {
                if let Some(init) = &f.initializer {
                    Self::scan_stmt_uses(init, depth, scan);
                }
                if let Some(cond) = &f.condition {
                    Self::scan_expr_uses(cond, depth, scan);
                }
                if let Some(inc) = &f.increment {
                    Self::scan_expr_uses(inc, depth, scan);
                }
                Self::scan_stmt_uses(&f.body, depth + 1, scan);
            }
            Statement::Switch(sw) => {
                Self::scan_expr_uses(&sw.expression, depth, scan);
                for c in &sw.cases {
                    Self::scan_expr_uses(&c.value, depth, scan);
                    Self::scan_stmt_uses(&c.body, depth + 1, scan);
                }
                if let Some(d) = &sw.default {
                    Self::scan_stmt_uses(d, depth + 1, scan);
                }
            }
            Statement::Match(m) => {
                Self::scan_expr_uses(&m.scrutinee, depth, scan);
                for c in &m.cases {
                    // 模式绑定由 gen_match 直接写栈槽；被同名局部提升后无法
                    // 正确绑定，保守地禁止该名字进入提升。
                    if let lir::Pattern::Variable(name) = &c.pattern {
                        scan.banned.insert(name.clone());
                    }
                    if let Some(g) = &c.guard {
                        Self::scan_expr_uses(g, depth, scan);
                    }
                    for s in &c.body.statements {
                        Self::scan_stmt_uses(s, depth + 1, scan);
                    }
                }
            }
            Statement::Compound(b) => {
                for s in &b.statements {
                    Self::scan_stmt_uses(s, depth, scan);
                }
            }
            Statement::Try(t) => {
                for s in &t.body.statements {
                    Self::scan_stmt_uses(s, depth + 1, scan);
                }
                for c in &t.catch_clauses {
                    for s in &c.body.statements {
                        Self::scan_stmt_uses(s, depth + 1, scan);
                    }
                }
                if let Some(f) = &t.finally_block {
                    for s in &f.statements {
                        Self::scan_stmt_uses(s, depth + 1, scan);
                    }
                }
            }
            Statement::Return(Some(e)) => Self::scan_expr_uses(e, depth, scan),
            _ => {}
        }
    }

    /// 选取最热的 8 字节标量局部/参数，提升到 callee-saved 寄存器。
    /// 只依据使用频次与类型，与具体程序无关。
    /// 范围守卫的循环不变基址量资格：函数内局部的标量（非全局、未取地址）。
    /// 取过地址的局部可能被循环内的调用经指针改写，守卫读取的入口值不再
    /// 代表后续迭代。
    fn base_invariant_ok(&self, name: &str) -> bool {
        self.local_and_param_types.contains_key(name)
            && !self.is_global_var(name)
            && !self.address_taken_scalars.contains(name)
    }

    /// 本函数可用的整型提升寄存器池。Win64 上 rsi/rdi 同样是非易失
    /// 寄存器；没有启用列表指针池（HOIST_POOL）时，可以把它们也用作
    /// 热标量的“家”。SysV 下 rsi/rdi 是易失的实参寄存器，不能跨调用
    /// 保存，因此只在基础池里。
    fn promotion_gpr_pool(&self) -> Vec<X86Register> {
        let mut regs = PROMOTED_GPRS.to_vec();
        if self.is_windows() && !self.use_hoist_pool {
            regs.push(X86Register::Rsi);
            regs.push(X86Register::Rdi);
        }
        regs
    }

    /// 收集函数内所有可提升列表（循环内数据指针可被提升到寄存器/帧槽的
    /// 列表句柄）。这些句柄在循环快速版本里不再被读取，句柄本身继续常驻
    /// 一个 callee-saved 寄存器的价值很低，分配时应让位给循环内真正活跃
    /// 的标量（见 `plan_promotion` 中的折扣）。
    #[allow(
        clippy::type_complexity,
        reason = "three parallel maps form one hoist fact set"
    )]
    fn collect_hoisted_handles(
        body: &lir::Block,
        field_aliases: &HashMap<String, String>,
        defined: &HashSet<String>,
        facts: &(
            HashMap<String, usize>,
            HashMap<String, i64>,
            HashMap<String, String>,
        ),
    ) -> HashSet<String> {
        type Facts = (
            HashMap<String, usize>,
            HashMap<String, i64>,
            HashMap<String, String>,
        );
        fn block_walk(
            block: &lir::Block,
            field_aliases: &HashMap<String, String>,
            defined: &HashSet<String>,
            facts: &Facts,
            out: &mut HashSet<String>,
        ) {
            for stmt in &block.statements {
                stmt_walk(stmt, field_aliases, defined, facts, out);
            }
        }
        fn stmt_walk(
            stmt: &lir::Statement,
            field_aliases: &HashMap<String, String>,
            defined: &HashSet<String>,
            facts: &Facts,
            out: &mut HashSet<String>,
        ) {
            use lir::Statement;
            match stmt {
                Statement::While(w) => {
                    for l in crate::list_view::scan_loop(
                        field_aliases,
                        &w.body,
                        defined,
                        &facts.0,
                        &facts.1,
                        &facts.2,
                        None,
                    ) {
                        out.insert(l.name);
                    }
                    stmt_walk(&w.body, field_aliases, defined, facts, out);
                }
                Statement::DoWhile(w) => stmt_walk(&w.body, field_aliases, defined, facts, out),
                Statement::For(f) => stmt_walk(&f.body, field_aliases, defined, facts, out),
                Statement::If(i) => {
                    stmt_walk(&i.then_branch, field_aliases, defined, facts, out);
                    if let Some(e) = &i.else_branch {
                        stmt_walk(e, field_aliases, defined, facts, out);
                    }
                }
                Statement::Switch(s) => {
                    for c in &s.cases {
                        stmt_walk(&c.body, field_aliases, defined, facts, out);
                    }
                    if let Some(d) = &s.default {
                        stmt_walk(d, field_aliases, defined, facts, out);
                    }
                }
                Statement::Match(m) => {
                    for c in &m.cases {
                        block_walk(&c.body, field_aliases, defined, facts, out);
                    }
                }
                Statement::Try(t) => {
                    block_walk(&t.body, field_aliases, defined, facts, out);
                    for c in &t.catch_clauses {
                        block_walk(&c.body, field_aliases, defined, facts, out);
                    }
                    if let Some(f) = &t.finally_block {
                        block_walk(f, field_aliases, defined, facts, out);
                    }
                }
                Statement::Compound(b) => block_walk(b, field_aliases, defined, facts, out),
                _ => {}
            }
        }
        let mut out = HashSet::new();
        block_walk(body, field_aliases, defined, facts, &mut out);
        out
    }

    fn plan_promotion(
        &mut self,
        func: &lir::Function,
    ) -> (HashMap<String, X86Register>, HashMap<String, u8>, u8) {
        let regs = self.promotion_gpr_pool();
        let mut scan = PromotionScan::default();
        for p in &func.parameters {
            *scan.decls.entry(p.name.clone()).or_insert(0) += 1;
        }
        for stmt in &func.body.statements {
            Self::scan_stmt_uses(stmt, 0, &mut scan);
        }
        // 循环提升会让列表句柄在热循环体内不再被读取（访问走提升后的
        // 元素数据指针）。这种句柄即使常驻寄存器，热的快速路径也用不到，
        // 只会把长区间压在其他循环真正活跃的标量上。对它们的得分打折，
        // 让分配器在区间冲突时优先保留循环内标量；未被选中的句柄照常
        // 从帧槽读取（入口一次、慢路径/回退版本各一次），代价可忽略。
        let hoisted_handles = match self.hoist_facts.clone() {
            Some(facts) => Self::collect_hoisted_handles(
                &func.body,
                &self.hoist_field_aliases.clone(),
                &self.defined_fn_names.clone(),
                &facts,
            ),
            None => HashSet::new(),
        };
        if !hoisted_handles.is_empty() {
            log::debug!(
                "native: hoisted handles in {}: {:?}",
                func.name,
                hoisted_handles
            );
        }
        let mut candidates: Vec<(u64, String)> = scan
            .uses
            .iter()
            .filter_map(|(name, &score)| {
                // 提升句柄的循环读取权重按 1/HOIST_HANDLE_DIV 计：热循环体
                // 里的读取由池化数据指针承担，句柄本身只在冷路径出现。
                let score = if hoisted_handles.contains(name) {
                    score / HOIST_HANDLE_DIV
                } else {
                    score
                };
                if score < 4
                    || scan.banned.contains(name)
                    || scan.decls.get(name).copied() != Some(1)
                {
                    return None;
                }
                let ty = self.local_and_param_types.get(name)?;
                if !Self::promotable_type(ty) {
                    return None;
                }
                Some((score, name.clone()))
            })
            .collect();
        candidates.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
        let mut int_candidates: Vec<(u64, String)> = Vec::new();
        let mut fx_candidates: Vec<(u64, String)> = Vec::new();
        for (score, name) in candidates {
            let is_float = self
                .local_and_param_types
                .get(&name)
                .map(|t| {
                    matches!(
                        Self::peel_qualified_ty(t),
                        lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
                    )
                })
                .unwrap_or(false);
            if is_float {
                fx_candidates.push((score, name));
            } else {
                int_candidates.push((score, name));
            }
        }
        log::debug!(
            "native: promo candidates in {}: ints={:?} floats={:?}",
            func.name,
            int_candidates
                .iter()
                .map(|(s, n)| (n.as_str(), *s))
                .collect::<Vec<_>>(),
            fx_candidates
                .iter()
                .map(|(s, n)| (n.as_str(), *s))
                .collect::<Vec<_>>()
        );
        let mut promoted = HashMap::new();
        // 默认浮点提升池：Win64 xmm6..15（10 个非易失家，暂存 xmm0..5）；
        // SysV xmm12..15（暂存 xmm0..11）。若 10 个家不足以覆盖同时活跃的
        // 提升候选，再把易失的 xmm4/5 纳入池中（12 家、暂存 xmm0..3）；
        // 这两个家由调用点存/取保护（见 call_saved_xmm），因此只在确实
        // 需要更多寄存器时才付缩小暂存池的代价。
        let (mut home_base, home_count): (u8, usize) =
            if self.is_windows() { (6, 10) } else { (12, 4) };
        let mut promoted_xmm = HashMap::new();
        // 活跃区间分析：两个变量的区间不重叠时共用一个寄存器家。
        // 分析失败（goto/try）时退回“按热度取前 N 名”。
        let candidate_names: HashSet<String> = int_candidates
            .iter()
            .chain(fx_candidates.iter())
            .map(|(_, n)| n.clone())
            .collect();
        log::debug!(
            "native: liveness for {} ({} candidates)",
            func.name,
            candidate_names.len()
        );
        let ranges = super::liveness::intervals(&func.body, &func.parameters, &candidate_names);
        match &ranges {
            Some(ranges) => {
                // 选取 + 区间图着色：见 liveness::allocate。
                let int_homes = super::liveness::allocate(&int_candidates, ranges, regs.len());
                for (name, slot) in int_homes {
                    promoted.insert(name, regs[slot]);
                }
                log::debug!(
                    "native: promo ranges in {}: {:?}",
                    func.name,
                    int_candidates
                        .iter()
                        .map(|(_, n)| (
                            n.as_str(),
                            ranges.get(n).copied(),
                            promoted.get(n).copied()
                        ))
                        .collect::<Vec<_>>()
                );
                let fx_eligible = fx_candidates
                    .iter()
                    .filter(|(_, n)| ranges.contains_key(n))
                    .count();
                let mut fx_homes = super::liveness::allocate(&fx_candidates, ranges, home_count);
                if self.is_windows() && fx_homes.len() < fx_eligible {
                    // 非易失家不够：加入 xmm4/5，暂存上界降到 4。
                    home_base = 4;
                    fx_homes = super::liveness::allocate(&fx_candidates, ranges, 12);
                }
                for (name, slot) in fx_homes {
                    promoted_xmm.insert(name, home_base + slot as u8);
                }
            }
            None => {
                for (i, (_, name)) in int_candidates.into_iter().take(regs.len()).enumerate() {
                    promoted.insert(name, regs[i]);
                }
                for (i, (_, name)) in fx_candidates.into_iter().take(home_count).enumerate() {
                    promoted_xmm.insert(name, home_base + i as u8);
                }
            }
        }
        if !promoted.is_empty() || !promoted_xmm.is_empty() {
            log::debug!(
                "native: promotion in {}: ints={:?} floats={:?} scratch<{}",
                func.name,
                promoted,
                promoted_xmm,
                home_base
            );
        }
        self.address_taken_scalars = scan.banned;
        (promoted, promoted_xmm, home_base)
    }

    /// 内联点局部提升。
    ///
    /// 内联体在发射期才展开，函数级 `plan_promotion` 看不到其中的临时量，
    /// 所以体内的每个临时量默认都要经帧槽中转。这里对刚重命名完的内联体
    /// 单独跑一次活跃区间分析，把短生命周期的临时量放进 callee-saved 提升
    /// 寄存器；调用者原本占用这些寄存器时，先备份到帧槽、体结束后恢复。
    /// 形参不参与分配：实参绑定已经把它们的存储位置确定好了。
    fn install_inline_promotion(
        &mut self,
        body: &lir::Block,
        params: &[lir::Parameter],
        prefix: &str,
    ) -> InlinePromotion {
        let mut promo = InlinePromotion::default();
        let param_names: HashSet<String> = params
            .iter()
            .map(|p| format!("{}{}", prefix, p.name))
            .collect();
        let mut reserved_xmm: HashSet<u8> = HashSet::new();
        // 形参已经绑定到调用者提升寄存器/槽：绑定到寄存器的形参占用该
        // 寄存器（内联体通过形参名读取），不能再借给别的局部。
        for pname in &param_names {
            if let Some(&home) = self.promoted_xmm.get(pname) {
                reserved_xmm.insert(home);
            }
        }
        let mut scan = PromotionScan::default();
        for stmt in &body.statements {
            Self::scan_stmt_uses(stmt, 0, &mut scan);
        }
        let mut candidates: Vec<(u64, String)> = scan
            .uses
            .iter()
            .filter_map(|(name, &score)| {
                if score < 4
                    || scan.banned.contains(name)
                    || scan.decls.get(name).copied() != Some(1)
                    || !name.starts_with(prefix)
                    || param_names.contains(name)
                {
                    return None;
                }
                let ty = self.local_and_param_types.get(name)?;
                if !Self::promotable_type(ty) {
                    return None;
                }
                Some((score, name.clone()))
            })
            .collect();
        if candidates.is_empty() {
            return promo;
        }
        candidates.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
        let mut int_candidates: Vec<(u64, String)> = Vec::new();
        let mut fx_candidates: Vec<(u64, String)> = Vec::new();
        for (score, name) in candidates {
            let is_float = self
                .local_and_param_types
                .get(&name)
                .map(|t| {
                    matches!(
                        Self::peel_qualified_ty(t),
                        lir::Type::Float | lir::Type::Double | lir::Type::LongDouble
                    )
                })
                .unwrap_or(false);
            if is_float {
                fx_candidates.push((score, name));
            } else {
                int_candidates.push((score, name));
            }
        }
        let renamed_params: Vec<lir::Parameter> = params
            .iter()
            .map(|p| lir::Parameter {
                name: format!("{}{}", prefix, p.name),
                type_: p.type_.clone(),
            })
            .collect();
        let candidate_names: HashSet<String> = int_candidates
            .iter()
            .chain(fx_candidates.iter())
            .map(|(_, n)| n.clone())
            .collect();
        // GPR 借用池：形参绑定的寄存器不可借用（体内要通过形参名读取）。
        // 其余 callee-saved GPR 都可以借用：属于本函数内联点预留的寄存器
        // 已在序言保存，借用零开销；被函数级提升或外层内联点占用的寄存器
        // 则逐点备份/恢复原值。
        let param_bound: HashSet<X86Register> = param_names
            .iter()
            .filter_map(|p| self.promoted.get(p).copied())
            .collect();
        let allowed_gpr: Vec<X86Register> = self
            .promotion_gpr_pool()
            .into_iter()
            .filter(|r| !param_bound.contains(r))
            .collect();

        // XMM 提升域：Win64 上 xmm6..15 都由被调方保存，SysV 上沿用
        // xmm12..15。绑定到形参的家不可借用。函数级预留的家（序言已保存）
        // 优先分配；其余被外层提升占用的家逐点备份原值后借用。
        let (home_base, home_count): (u8, usize) =
            if self.is_windows() { (6, 10) } else { (12, 4) };
        let reserved_xmm_set: HashSet<u8> = self.inline_reserve_xmm.iter().copied().collect();
        let mut allowed_xmm: Vec<u8> = (0..home_count as u8)
            .map(|k| home_base + k)
            .filter(|h| !reserved_xmm.contains(h))
            .collect();
        allowed_xmm.sort_by_key(|h| !reserved_xmm_set.contains(h));
        if (int_candidates.is_empty() || allowed_gpr.is_empty())
            && (fx_candidates.is_empty() || allowed_xmm.is_empty())
        {
            return promo;
        }
        let Some(ranges) = super::liveness::intervals(body, &renamed_params, &candidate_names)
        else {
            return promo;
        };
        // 借用前已占用这些寄存器的名字集合（函数级提升 + 外层内联点）。
        let occupied_before: HashSet<X86Register> = self.promoted.values().copied().collect();
        if !int_candidates.is_empty() && !allowed_gpr.is_empty() {
            let int_homes = super::liveness::allocate(&int_candidates, &ranges, allowed_gpr.len());
            let mut int_homes: Vec<(String, usize)> = int_homes.into_iter().collect();
            // HashMap 迭代顺序不确定；按名字排序让帧槽/备份顺序可复现。
            int_homes.sort();
            let mut gpr_saved: HashSet<X86Register> = HashSet::new();
            for (name, slot) in int_homes {
                let reg = allowed_gpr[slot];
                // 预留寄存器在序言已保存，直接借用；被其它活跃提升占用的
                // 寄存器先备份原值，体内结束后恢复。
                if (!self.inline_reserve_gprs.contains(&reg) || occupied_before.contains(&reg))
                    && gpr_saved.insert(reg)
                {
                    self.stack_size += 8;
                    let off = self.stack_size as i32;
                    self.store_local(off, reg);
                    promo.gpr_saves.push((reg, off));
                }
                self.promoted.insert(name.clone(), reg);
                promo.names.push(name);
            }
        }
        if !fx_candidates.is_empty() && !allowed_xmm.is_empty() {
            let fx_homes = super::liveness::allocate(&fx_candidates, &ranges, allowed_xmm.len());
            let mut fx_homes: Vec<(String, usize)> = fx_homes.into_iter().collect();
            fx_homes.sort();
            // 借用前已占用这些寄存器的值集合（函数级提升 + 外层内联点）。
            let occupied_xmm_before: HashSet<u8> = self.promoted_xmm.values().copied().collect();
            let mut xmm_saved: HashSet<u8> = HashSet::new();
            for (name, slot) in fx_homes {
                let home = allowed_xmm[slot];
                // 预留家在序言已保存，直接使用；被其它活跃提升占用的家
                // 先备份原值，内联体结束后恢复。
                if (!reserved_xmm_set.contains(&home) || occupied_xmm_before.contains(&home))
                    && xmm_saved.insert(home)
                {
                    self.stack_size += 8;
                    let off = self.stack_size as i32;
                    emit!(self, movsd_mem_xmm(X86Register::Rbp, -off, home));
                    promo.xmm_saves.push((home, off));
                }
                self.promoted_xmm.insert(name.clone(), home);
                promo.names.push(name);
            }
        }
        // SysV 的内联提升家 xmm12..15 是易失寄存器：函数级提升没有用到时，
        // 这里补建调用点保护槽（Win64 的内联家 xmm6..15 由被调方保存，
        // 无需处理）。
        if !self.is_windows() {
            let homes: Vec<u8> = promo
                .names
                .iter()
                .filter_map(|n| self.promoted_xmm.get(n).copied())
                .collect();
            for home in homes {
                if !self.call_saved_xmm.iter().any(|(h, _)| *h == home) {
                    self.stack_size += 8;
                    let off = self.stack_size as i32;
                    self.call_saved_xmm.push((home, off));
                }
            }
        }
        promo.prefix = prefix.to_string();
        if !promo.names.is_empty() {
            let total: u64 = promo
                .names
                .iter()
                .map(|n| scan.uses.get(n).copied().unwrap_or(0))
                .sum();
            log::debug!(
                "native: inline promotion in {}: names={:?} gpr_saves={} xmm_saves={} score={}",
                self.current_function,
                promo.names,
                promo.gpr_saves.len(),
                promo.xmm_saves.len(),
                total,
            );
        }
        promo
    }

    /// 结束内联点局部提升：撤销该内联点的全部临时映射并恢复 XMM 原值。
    fn finish_inline_promotion(&mut self, promo: InlinePromotion) {
        for name in &promo.names {
            self.promoted.remove(name);
            self.promoted_xmm.remove(name);
        }
        if !promo.prefix.is_empty() {
            // 形参绑定与其他未提升的临时名也以本内联点前缀命名；它们只
            // 在体内有效，残留会让后续内联点误以为寄存器仍被占用。
            self.promoted.retain(|n, _| !n.starts_with(&promo.prefix));
            self.promoted_xmm
                .retain(|n, _| !n.starts_with(&promo.prefix));
            self.local_offsets
                .retain(|n, _| !n.starts_with(&promo.prefix));
        }
        for (home, off) in promo.xmm_saves {
            emit!(self, movsd_xmm_mem(home, X86Register::Rbp, -off));
        }
        for (reg, off) in promo.gpr_saves {
            self.load_local(reg, off);
        }
    }

    fn struct_name_from_pointer_type(ty: &lir::Type) -> Option<String> {
        let ty = Self::peel_qualified_ty(ty);
        match ty {
            lir::Type::Pointer(inner) => {
                let inner = Self::peel_qualified_ty(inner);
                if let lir::Type::Named(s) = inner {
                    Some(s.clone())
                } else {
                    None
                }
            }
            _ => None,
        }
    }

    fn struct_name_from_aggregate_type(ty: &lir::Type) -> Option<String> {
        let ty = Self::peel_qualified_ty(ty);
        match ty {
            lir::Type::Named(s) => Some(s.clone()),
            _ => None,
        }
    }

    fn infer_pointee_struct_for_expr(&self, expr: &lir::Expression) -> Option<String> {
        match expr {
            // 枚举在 LIR 中类型为 Named(...)，运行时却是堆指针；两者都按
            // 被指向的结构体解析，否则同名字段（tag/payload0）会因跨类型
            // 歧义退化到偏移 0。
            lir::Expression::Variable(n) => self.local_and_param_types.get(n).and_then(|ty| {
                Self::struct_name_from_pointer_type(ty)
                    .or_else(|| Self::struct_name_from_aggregate_type(ty))
            }),
            lir::Expression::Cast(ty, e) => Self::struct_name_from_pointer_type(ty)
                .or_else(|| self.infer_pointee_struct_for_expr(e)),
            lir::Expression::Parenthesized(e) => self.infer_pointee_struct_for_expr(e),
            // 字段链 `a.b.c`：基址字段自身的类型（例如 `*Vec3`）决定后续
            // `.field` 的偏移与类型。没有这条，`kin[i].pos.x` 的基址
            // `kin[i].pos` 推断失败，`x` 被当作未知整数而按其位模式做
            // 整数→浮点转换。
            lir::Expression::Member(o, f) => self.member_field_struct(o, f, false),
            lir::Expression::PointerMember(o, f) => self.member_field_struct(o, f, true),
            _ => None,
        }
    }

    /// 字段 `field` 在基址 `obj` 上的声明类型，若是指向/容纳命名结构的类型
    /// 则返回该结构名（字段链推断用）。
    fn member_field_struct(
        &self,
        obj: &lir::Expression,
        field: &str,
        via_ptr: bool,
    ) -> Option<String> {
        let owner = if via_ptr {
            self.infer_pointee_struct_for_expr(obj)
        } else {
            self.infer_aggregate_struct_for_expr(obj)
                .or_else(|| self.infer_pointee_struct_for_expr(obj))
        }?;
        let ty = self.field_types.get(&format!("{}::{}", owner, field))?;
        Self::struct_name_from_pointer_type(ty)
            .or_else(|| Self::struct_name_from_aggregate_type(ty))
    }

    fn infer_aggregate_struct_for_expr(&self, expr: &lir::Expression) -> Option<String> {
        match expr {
            lir::Expression::Variable(n) => self
                .local_and_param_types
                .get(n)
                .and_then(Self::struct_name_from_aggregate_type),
            lir::Expression::Dereference(inner) => self.infer_pointee_struct_for_expr(inner),
            lir::Expression::Cast(ty, e) => Self::struct_name_from_aggregate_type(ty)
                .or_else(|| self.infer_aggregate_struct_for_expr(e)),
            lir::Expression::Parenthesized(e) => self.infer_aggregate_struct_for_expr(e),
            _ => None,
        }
    }

    fn unique_layout_field_offset(&self, field: &str) -> Option<usize> {
        let suffix = format!("::{}", field);
        let mut found: Option<usize> = None;
        for (k, &off) in &self.field_offsets {
            if k.ends_with(&suffix) {
                if found.is_some() {
                    return None;
                }
                found = Some(off);
            }
        }
        found.or_else(|| self.field_offsets.get(field).copied())
    }

    fn resolve_field_offset(
        &self,
        base: &lir::Expression,
        field: &str,
        pointer_member: bool,
    ) -> Option<usize> {
        let by_type = if pointer_member {
            self.infer_pointee_struct_for_expr(base)
        } else {
            self.infer_aggregate_struct_for_expr(base)
                .or_else(|| self.infer_pointee_struct_for_expr(base))
        };
        if let Some(s) = by_type {
            let key = format!("{}::{}", s, field);
            if let Some(&o) = self.field_offsets.get(&key) {
                return Some(o);
            }
        }
        self.unique_layout_field_offset(field)
    }
}

fn round_up(n: usize, align: usize) -> usize {
    if align == 0 {
        return n;
    }
    n.div_ceil(align) * align
}

/// 正 2 的幂常量 → 移位位数；不是正幂返回 None。
fn pow2_shift(d: i64) -> Option<u32> {
    if d <= 0 {
        return None;
    }
    let d = d as u64;
    if d & (d - 1) == 0 {
        Some(d.trailing_zeros())
    } else {
        None
    }
}

/// 常数除法的魔术数（Grannlund–Montgomery）：对非 2 的幂的 d ≥ 2，
/// 给出 `(m, shift, add)`，使无符号 x ∈ [0, 2^64) 满足
///
/// - `add == false`：`q = mulhi(x, m) >> shift`（round-up 形式，序列更短）；
/// - `add == true` ：`h = mulhi(x, m)`，
///   `q = (((x - h) >> 1) + h) >> shift`（65 位乘子的加法形式）。
///
/// 加法形式对全部 d < 2^63 均可用：取 k = floor(log2 d)、ℓ = k+1、
/// m = floor(2^(64+ℓ)/d) + 1（65 位），m' = m − 2^64、shift = k。
/// 此时余量 e = m·d − 2^(64+ℓ) ≤ d < 2^ℓ，可证 floor((x + mulhi(x, m')) / 2^ℓ)
/// 恰为 x / d。无解（极小概率或 d 超界）时返回 None，调用方回退 idiv。
fn magic_div_u64(d: u64) -> Option<(u64, u8, bool)> {
    if d < 2 || d.is_power_of_two() {
        return None;
    }
    // 先试 round-up 形式：p = 64+s、M = floor(2^p/d)+1，e = M·d − 2^p。
    // e ≤ 2^s 即可（推导：x = qd+r 时 floor(x·M/2^p) = q 需 2^64·e ≤ 2^p）。
    for s in 0..=63u8 {
        let two_p = 1u128 << (64 + s as u32);
        let m = two_p / d as u128 + 1;
        if m >= 1u128 << 64 {
            continue;
        }
        if m * d as u128 - two_p <= 1u128 << s {
            return Some((m as u64, s, false));
        }
    }
    // 回退 Grannlund–Montgomery 加法形式。
    let k = 63 - d.leading_zeros();
    let ell = k + 1;
    let m128 = (1u128 << (64 + ell)) / d as u128 + 1;
    if m128 < 1u128 << 64 {
        return Some((m128 as u64, ell as u8, false));
    }
    let mp = m128 - (1u128 << 64);
    if mp >= 1u128 << 64 {
        return None;
    }
    Some((mp as u64, k as u8, true))
}

#[cfg(test)]
mod tests {
    use super::*;
    use x_lir::{self as lir, Expression, Statement, Type};

    fn gen(program: &lir::Program) -> MachineObject {
        gen_with_os(program, TargetOS::Linux)
    }

    fn gen_with_os(program: &lir::Program, os: TargetOS) -> MachineObject {
        let mut g = MachineCodeGen::new(os);
        g.generate(program).unwrap()
    }

    /// Field-chain inference: `holder.agg.field` must resolve the type of
    /// `agg`'s `field` through the *field's* declared type, so a float leaf
    /// behind a pointer field is recognised as float. Without this, Native
    /// reinterprets an f64 bit pattern as an integer in `cvtsi2sd`.
    #[test]
    fn field_chain_through_pointer_field_resolves_float_type() {
        use x_lir::Field;

        let mut g = MachineCodeGen::new(TargetOS::Linux);
        let leaf_fields = vec![Field {
            name: "x".to_string(),
            type_: Type::Double,
        }];
        let mid_fields = vec![Field {
            name: "pos".to_string(),
            type_: Type::Pointer(Box::new(Type::Named("Leaf".to_string()))),
        }];
        g.collect_fields("Leaf", &leaf_fields);
        g.collect_fields("Mid", &mid_fields);
        g.local_and_param_types.insert(
            "m".to_string(),
            Type::Pointer(Box::new(Type::Named("Mid".to_string()))),
        );
        // m -> Mid*;  m.pos -> Leaf*;  m.pos.x -> Double
        let pos = lir::Expression::PointerMember(
            Box::new(lir::Expression::Variable("m".to_string())),
            "pos".to_string(),
        );
        let x = lir::Expression::PointerMember(Box::new(pos), "x".to_string());
        assert_eq!(
            g.infer_expr_type(&x),
            Some(Type::Double),
            "field chain through a pointer-typed field must resolve the leaf type"
        );
    }

    #[test]
    fn test_return_const_has_prologue_and_ret() {
        let mut program = lir::Program::new();
        let mut func = lir::Function::new("main", Type::Int);
        func.body
            .statements
            .push(Statement::Return(Some(Expression::int(42))));
        program.add(lir::Declaration::Function(func));

        let obj = gen(&program);
        // push rbp; mov rbp,rsp; sub rsp, imm32
        assert_eq!(obj.text[0], 0x55); // push rbp
                                       // 末字节应为 ret
        assert_eq!(*obj.text.last().unwrap(), 0xC3);
        // main 符号存在
        assert!(obj.symbols.iter().any(|s| s.name == "main" && s.is_func));
    }

    #[test]
    fn test_external_call_creates_plt_reloc_and_symbol() {
        let mut program = lir::Program::new();
        let mut func = lir::Function::new("main", Type::Int);
        func.body.statements.push(Statement::Expression(
            Expression::var("puts").call(vec![Expression::string("hi")]),
        ));
        func.body
            .statements
            .push(Statement::Return(Some(Expression::int(0))));
        program.add(lir::Declaration::Function(func));

        let obj = gen(&program);
        assert!(obj
            .symbols
            .iter()
            .any(|s| s.name == "puts" && s.section.is_none()));
        assert!(obj
            .relocations
            .iter()
            .any(|r| matches!(&r.target, RelTarget::Symbol(n) if n == "puts")
                && r.kind == RelKind::Plt32));
        // 字符串进入 .rodata
        assert!(obj.rodata.starts_with(b"hi\0"));
        // 存在指向 .rodata 的 PC32 重定位
        assert!(obj
            .relocations
            .iter()
            .any(|r| matches!(r.target, RelTarget::Section(SecKind::Rodata))
                && r.kind == RelKind::Pc32));
    }

    #[test]
    fn test_global_const_init_goes_to_data() {
        let mut program = lir::Program::new();
        program.add(lir::Declaration::Global(lir::GlobalVar {
            name: "g".into(),
            type_: Type::Long,
            initializer: Some(Expression::Literal(lir::Literal::Long(7))),
            is_static: true,
            extern_abi: None,
        }));
        let mut main = lir::Function::new("main", Type::Int);
        main.body
            .statements
            .push(Statement::Return(Some(Expression::var("g"))));
        program.add(lir::Declaration::Function(main));

        let obj = gen(&program);
        // 常量初始化写入 .data 的前 8 字节
        assert_eq!(&obj.data[0..8], &7i64.to_le_bytes());
        // 引用全局产生指向 .data 的 PC32 重定位
        assert!(obj
            .relocations
            .iter()
            .any(|r| matches!(r.target, RelTarget::Section(SecKind::Data))));
    }

    /// 循环头相位填充会把其后指令整体后移；填充之前发射的入口测试里
    /// 已登记的重定位（全局/字符串/常量池引用）必须同步平移。
    #[test]
    fn insert_text_pad_shifts_relocations() {
        let mut g = MachineCodeGen::new(TargetOS::Linux);
        g.text.extend_from_slice(&[0x90; 8]);
        let reloc = |offset: u64| ObjReloc {
            offset,
            target: RelTarget::Section(SecKind::Data),
            kind: RelKind::Pc32,
            addend: -4,
        };
        g.relocations.push(reloc(4));
        g.relocations.push(reloc(2));
        g.insert_text_pad(3, 5);
        assert_eq!(g.text.len(), 13);
        // 插入点之后的字段后移 n，之前的保持不变。
        assert_eq!(g.relocations[0].offset, 9);
        assert_eq!(g.relocations[1].offset, 2);
    }

    /// 旋转循环的入口测试（`begin_loop_hoist` 之后、填充之前发射）引用
    /// 全局量时，填充若漏掉重定位平移，全局读取会退化成 `lea rax,[rip+0]`
    /// 并读取 .text，整段循环被跳过（或修补到调用位移直接崩溃）。
    #[test]
    fn rotated_loop_entry_test_keeps_valid_global_relocations() {
        let mut program = lir::Program::new();
        program.add(lir::Declaration::Global(lir::GlobalVar {
            name: "i".into(),
            type_: Type::Long,
            initializer: Some(Expression::Literal(lir::Literal::Long(0))),
            is_static: false,
            extern_abi: None,
        }));
        let mut main = lir::Function::new("main", Type::Long);
        let cond = Expression::Unary(
            lir::UnaryOp::Not,
            Box::new(Expression::Binary(
                lir::BinaryOp::LessThan,
                Box::new(Expression::var("i")),
                Box::new(Expression::int(4)),
            )),
        );
        let body = lir::Block {
            statements: vec![
                Statement::If(lir::IfStatement {
                    condition: cond,
                    then_branch: Box::new(Statement::Break),
                    else_branch: None,
                }),
                Statement::Expression(Expression::var("i").assign(Expression::Binary(
                    lir::BinaryOp::Add,
                    Box::new(Expression::var("i")),
                    Box::new(Expression::int(1)),
                ))),
            ],
        };
        main.body
            .statements
            .push(Statement::While(lir::WhileStatement {
                condition: Expression::Literal(lir::Literal::Bool(true)),
                body: Box::new(Statement::Compound(body)),
            }));
        main.body
            .statements
            .push(Statement::Return(Some(Expression::var("i"))));
        program.add(lir::Declaration::Function(main));

        let obj = gen(&program);
        let data_relocs: Vec<&ObjReloc> = obj
            .relocations
            .iter()
            .filter(|r| matches!(r.target, RelTarget::Section(SecKind::Data)))
            .collect();
        // 入口测试读 i、循环体读/写 i、返回读 i。
        assert!(
            data_relocs.len() >= 4,
            "expected global references, got {data_relocs:?}"
        );
        for r in data_relocs {
            let off = r.offset as usize;
            assert!(off >= 3 && off + 4 <= obj.text.len());
            let rex = obj.text[off - 3];
            let op = obj.text[off - 2];
            let modrm = obj.text[off - 1];
            assert!(
                matches!(rex, 0x48 | 0x4c) && op == 0x8d && modrm & 0xC7 == 0x05,
                "relocation at {off} is not a lea rip-relative disp32 field: {:02x?}",
                &obj.text[off.saturating_sub(8)..(off + 4).min(obj.text.len())]
            );
        }
    }

    #[test]
    fn test_float_add_uses_sse() {
        let mut program = lir::Program::new();
        let mut main = lir::Function::new("main", Type::Double);
        main.body
            .statements
            .push(Statement::Return(Some(Expression::Binary(
                lir::BinaryOp::Add,
                Box::new(Expression::Literal(lir::Literal::Double(1.5))),
                Box::new(Expression::Literal(lir::Literal::Double(2.5))),
            ))));
        program.add(lir::Declaration::Function(main));
        let obj = gen(&program);
        // 含 addsd 前缀 F2 0F 58，或 AVX 主机的 VEX 编码 vaddsd（C4 .. .. 58）
        assert!(
            obj.text.windows(3).any(|w| w == [0xF2, 0x0F, 0x58])
                || obj.text.windows(4).any(|w| w[0] == 0xC4 && w[3] == 0x58)
        );
    }

    #[test]
    fn test_switch_emits_compare_chain() {
        let mut program = lir::Program::new();
        let mut main = lir::Function::new("main", Type::Int);
        main.body
            .statements
            .push(Statement::Switch(lir::SwitchStatement {
                expression: Expression::int(1),
                cases: vec![lir::SwitchCase {
                    value: Expression::int(1),
                    body: Box::new(Statement::Break),
                }],
                default: None,
            }));
        main.body
            .statements
            .push(Statement::Return(Some(Expression::int(0))));
        program.add(lir::Declaration::Function(main));
        let obj = gen(&program);
        // 生成成功且含 cmp (0x39) 指令
        assert!(obj.text.contains(&0x39));
        assert!(obj.symbols.iter().any(|s| s.name == "main"));
    }

    #[test]
    fn test_internal_call_is_resolved_directly() {
        let mut program = lir::Program::new();
        let mut helper = lir::Function::new("helper", Type::Int);
        helper
            .body
            .statements
            .push(Statement::Return(Some(Expression::int(7))));
        program.add(lir::Declaration::Function(helper));

        let mut main = lir::Function::new("main", Type::Int);
        main.body.statements.push(Statement::Return(Some(
            Expression::var("helper").call(vec![]),
        )));
        program.add(lir::Declaration::Function(main));

        let obj = gen(&program);
        // 内部调用不产生重定位、也不产生外部符号
        assert!(!obj
            .symbols
            .iter()
            .any(|s| s.name == "helper" && s.section.is_none()));
        assert!(obj.relocations.is_empty());
    }

    /// 构造不会被内联的函数体（含 match 语句使内联器保守跳过），从而保留
    /// 调用序列断言。
    fn opaque_body(func: &mut lir::Function, value: Expression, ty: Type) {
        func.body
            .statements
            .push(Statement::Variable(lir::Variable {
                name: "__callee_tmp".into(),
                type_: ty,
                initializer: Some(value),
                is_static: false,
                is_extern: false,
            }));
        func.body
            .statements
            .push(Statement::Match(lir::MatchStatement {
                scrutinee: Expression::int(0),
                cases: Vec::new(),
            }));
        func.body
            .statements
            .push(Statement::Return(Some(Expression::var("__callee_tmp"))));
    }

    #[test]
    fn test_win64_two_arg_call_uses_ms_abi() {
        let mut program = lir::Program::new();
        let mut add2 = lir::Function::new("add2", Type::Int);
        for name in ["a", "b"] {
            add2.parameters.push(lir::Parameter {
                name: name.into(),
                type_: Type::Int,
            });
        }
        opaque_body(
            &mut add2,
            Expression::Binary(
                lir::BinaryOp::Add,
                Box::new(Expression::var("a")),
                Box::new(Expression::var("b")),
            ),
            Type::Int,
        );
        program.add(lir::Declaration::Function(add2));

        let mut main = lir::Function::new("main", Type::Int);
        main.body.statements.push(Statement::Return(Some(
            Expression::var("add2").call(vec![Expression::int(1), Expression::int(2)]),
        )));
        program.add(lir::Declaration::Function(main));

        let obj = gen_with_os(&program, TargetOS::Windows);
        // 两个实参：pop rcx; pop rdx; sub rsp, 32（shadow space）
        let call_setup = [0x59u8, 0x5a, 0x48, 0x81, 0xec, 0x20, 0x00, 0x00, 0x00];
        assert!(obj.text.windows(call_setup.len()).any(|w| w == call_setup));
        // 被调者把 RCX/RDX 复制到参数槽
        let rcx_home = [0x48u8, 0x89, 0x8d, 0xf8, 0xff, 0xff, 0xff];
        let rdx_home = [0x48u8, 0x89, 0x95, 0xf0, 0xff, 0xff, 0xff];
        assert!(obj.text.windows(rcx_home.len()).any(|w| w == rcx_home));
        assert!(obj.text.windows(rdx_home.len()).any(|w| w == rdx_home));
    }

    #[test]
    fn test_win64_fifth_argument_is_read_from_stack() {
        let mut program = lir::Program::new();
        let mut sum5 = lir::Function::new("sum5", Type::Int);
        for name in ["a", "b", "c", "d", "e"] {
            sum5.parameters.push(lir::Parameter {
                name: name.into(),
                type_: Type::Int,
            });
        }
        sum5.body
            .statements
            .push(Statement::Return(Some(Expression::var("e"))));
        program.add(lir::Declaration::Function(sum5));

        let obj = gen_with_os(&program, TargetOS::Windows);
        // 第 5 个参数位于 [rbp+48]：返回地址 + 32 字节 shadow space 之后
        let load_fifth = [0x48u8, 0x8b, 0x85, 0x30, 0x00, 0x00, 0x00];
        assert!(obj.text.windows(load_fifth.len()).any(|w| w == load_fifth));
    }

    /// 构造“局部函数指针变量 + 间接调用”的程序。
    /// 被调函数返回 Double；调用结果作为表达式语句丢弃。
    fn indirect_call_program(params: &[Type], args: Vec<Expression>) -> lir::Program {
        let mut program = lir::Program::new();
        let mut callee = lir::Function::new("callee", Type::Double);
        for (i, ty) in params.iter().enumerate() {
            callee.parameters.push(lir::Parameter {
                name: format!("p{}", i),
                type_: ty.clone(),
            });
        }
        callee
            .body
            .statements
            .push(Statement::Return(Some(Expression::Literal(
                lir::Literal::Double(0.0),
            ))));
        program.add(lir::Declaration::Function(callee));

        let mut main = lir::Function::new("main", Type::Int);
        main.body
            .statements
            .push(Statement::Variable(lir::Variable {
                name: "fp".into(),
                type_: Type::FunctionPointer(Box::new(Type::Double), params.to_vec()),
                initializer: Some(Expression::var("callee")),
                is_static: false,
                is_extern: false,
            }));
        main.body
            .statements
            .push(Statement::Expression(Expression::var("fp").call(args)));
        main.body
            .statements
            .push(Statement::Return(Some(Expression::int(0))));
        program.add(lir::Declaration::Function(main));
        program
    }

    #[test]
    fn test_indirect_call_float_arg_uses_xmm() {
        let program = indirect_call_program(
            &[Type::Double],
            vec![Expression::Literal(lir::Literal::Double(1.5))],
        );
        let obj = gen(&program);
        // 浮点实参经 XMM0 传入（movq xmm0, rax）
        assert!(obj
            .text
            .windows(5)
            .any(|w| w == [0x66u8, 0x48, 0x0f, 0x6e, 0xc0]));
        // pop r11; mov rax,1（al = 使用的向量寄存器数）; call r11; movq rax,xmm0
        let tail = [
            0x41u8, 0x5b, 0x48, 0xc7, 0xc0, 0x01, 0x00, 0x00, 0x00, 0x41, 0xff, 0xd3, 0x66, 0x48,
            0x0f, 0x7e, 0xc0,
        ];
        assert!(obj.text.windows(tail.len()).any(|w| w == tail));
    }

    #[test]
    fn test_win64_indirect_call_float_arg_uses_xmm1() {
        let program = indirect_call_program(
            &[Type::Int, Type::Double],
            vec![
                Expression::int(3),
                Expression::Literal(lir::Literal::Double(1.5)),
            ],
        );
        let obj = gen_with_os(&program, TargetOS::Windows);
        // 位置 0 整型 → RCX，位置 1 浮点 → XMM1（movq xmm1, rax）
        assert!(obj
            .text
            .windows(5)
            .any(|w| w == [0x66u8, 0x48, 0x0f, 0x6e, 0xc8]));
        // pop r11; sub rsp,32; xor rax,rax; call r11; movq rax,xmm0
        let tail = [
            0x41u8, 0x5b, 0x48, 0x81, 0xec, 0x20, 0x00, 0x00, 0x00, 0x48, 0x31, 0xc0, 0x41, 0xff,
            0xd3, 0x66, 0x48, 0x0f, 0x7e, 0xc0,
        ];
        assert!(obj.text.windows(tail.len()).any(|w| w == tail));
    }

    #[test]
    fn test_sysv_call_places_overflow_args_on_stack() {
        let mut program = lir::Program::new();
        let mut callee = lir::Function::new("callee", Type::Int);
        for i in 0..8 {
            callee.parameters.push(lir::Parameter {
                name: format!("a{i}"),
                type_: Type::Int,
            });
        }
        callee.parameters.push(lir::Parameter {
            name: "x".into(),
            type_: Type::Double,
        });
        opaque_body(&mut callee, Expression::var("a0"), Type::Int);
        program.add(lir::Declaration::Function(callee));

        let mut args: Vec<Expression> = (0..8i64).map(Expression::int).collect();
        args.push(Expression::Literal(lir::Literal::Double(1.5)));
        let mut main = lir::Function::new("main", Type::Int);
        main.body
            .statements
            .push(Statement::Expression(Expression::var("callee").call(args)));
        main.body
            .statements
            .push(Statement::Return(Some(Expression::int(0))));
        program.add(lir::Declaration::Function(main));

        let obj = gen(&program);
        // 8 个整型实参：6 个进 GPR，2 个进栈；浮点仍用 XMM0。
        // 先预留 16 字节栈实参区：sub rsp, 0x10
        let reserve = [0x48u8, 0x81, 0xec, 0x10, 0x00, 0x00, 0x00];
        assert!(obj.text.windows(reserve.len()).any(|w| w == reserve));
        // 两个栈实参都写回预留区：[rsp+0x10]（rsp 随弹出移动，
        // 故两次编码的 disp 相同）。
        let store = [0x48u8, 0x89, 0x84, 0x24, 0x10, 0x00, 0x00, 0x00];
        let stores = obj
            .text
            .windows(store.len())
            .filter(|w| *w == store)
            .count();
        assert_eq!(stores, 2, "两个栈实参都应写回预留区");
        // 浮点实参进入 XMM0
        assert!(obj
            .text
            .windows(5)
            .any(|w| w == [0x66u8, 0x48, 0x0f, 0x6e, 0xc0]));
    }

    #[test]
    fn test_sysv_stack_call_keeps_depth_across_calls() {
        // 带浮点实参的调用走按类别分配的路径。7 个整型 + 1 个浮点在
        // System V 下有 1 个整型栈实参；栈实参区（sub rsp, 8）与对齐填充
        // （再 sub rsp, 8）都会在 call 前被撤销；若 stack_depth 记账把已
        // 撤销的预留区也算进去，第二次调用的对齐填充就会丢失，call 时
        // rsp 变成 8 mod 16。
        let mut program = lir::Program::new();
        let mut callee = lir::Function::new("callee", Type::Int);
        for i in 0..7 {
            callee.parameters.push(lir::Parameter {
                name: format!("a{i}"),
                type_: Type::Int,
            });
        }
        callee.parameters.push(lir::Parameter {
            name: "x".into(),
            type_: Type::Double,
        });
        opaque_body(&mut callee, Expression::var("a0"), Type::Int);
        program.add(lir::Declaration::Function(callee));

        let mut main = lir::Function::new("main", Type::Int);
        for _ in 0..2 {
            let mut args: Vec<Expression> = (0..7i64).map(Expression::int).collect();
            args.push(Expression::Literal(lir::Literal::Double(1.5)));
            main.body
                .statements
                .push(Statement::Expression(Expression::var("callee").call(args)));
        }
        main.body
            .statements
            .push(Statement::Return(Some(Expression::int(0))));
        program.add(lir::Declaration::Function(main));

        let obj = gen(&program);
        // 每次调用各有两条 sub rsp, 8：一条对齐填充，一条 8 字节栈实参预留区。
        let pad = [0x48u8, 0x81, 0xec, 0x08, 0x00, 0x00, 0x00];
        let pads = obj.text.windows(pad.len()).filter(|w| *w == pad).count();
        assert_eq!(pads, 4, "两次调用各需 8 字节对齐填充与 8 字节栈实参预留区");
    }

    #[test]
    fn test_named_enum_type_resolves_field_offset() {
        // 枚举在 LIR 中类型为 Named，与同名布局字段的另一个结构体共存时，
        // 必须按类型（而非字段名后缀）解析偏移。
        let xvalue_ptr = Type::Pointer(Box::new(Type::Named("XValue".into())));
        let mut program = lir::Program::new();
        for name in ["Option", "Result"] {
            program.add(lir::Declaration::Struct(lir::Struct {
                name: name.into(),
                fields: vec![
                    lir::Field {
                        name: "tag".into(),
                        type_: Type::Long,
                    },
                    lir::Field {
                        name: "payload0".into(),
                        type_: xvalue_ptr.clone(),
                    },
                ],
            }));
        }

        let mut main = lir::Function::new("main", Type::Int);
        main.body
            .statements
            .push(Statement::Variable(lir::Variable {
                name: "t2".into(),
                type_: Type::Named("Option".into()),
                initializer: None,
                is_static: false,
                is_extern: false,
            }));
        main.body
            .statements
            .push(Statement::Variable(lir::Variable {
                name: "t5".into(),
                type_: xvalue_ptr,
                initializer: Some(Expression::PointerMember(
                    Box::new(Expression::var("t2")),
                    "payload0".into(),
                )),
                is_static: false,
                is_extern: false,
            }));
        main.body
            .statements
            .push(Statement::Return(Some(Expression::int(0))));
        program.add(lir::Declaration::Function(main));

        let obj = gen(&program);
        // Option::payload0 位于偏移 8：字段装载直接折叠为 mov rax,[rax+8]
        let load_with_offset = [0x48u8, 0x8b, 0x80, 0x08, 0x00, 0x00, 0x00];
        assert!(obj
            .text
            .windows(load_with_offset.len())
            .any(|w| w == load_with_offset));
    }

    /// 模拟 `emit_magic_div` 生成的机器码序列：
    /// 符号掩码取 |x|，mulhi 后按 plain/add 形式求无符号商，再还原符号。
    fn sim_magic_div(x: i64, m: u64, shift: u8, add: bool) -> i64 {
        let mask = x >> 63;
        let n = ((x as u64) ^ (mask as u64)).wrapping_sub(mask as u64);
        let h = (((n as u128) * (m as u128)) >> 64) as u64;
        let q = if add {
            assert!(h <= n || n == 0, "add 形式要求 h <= n");
            ((n - h) >> 1).wrapping_add(h) >> shift
        } else {
            h >> shift
        };
        ((q as i64) ^ mask).wrapping_sub(mask)
    }

    /// 常数除法魔术数：全部非幂次除数都有解，且模拟序列与截断除法
    /// 在边界值和伪随机值上逐一相符（含负除数与 i64::MIN）。
    #[test]
    fn magic_div_matches_truncating_division() {
        for d in 2..=4096u64 {
            if d.is_power_of_two() {
                continue;
            }
            assert!(
                magic_div_u64(d).is_some(),
                "divisor {d} must have a magic number"
            );
        }
        // 伪随机除数（覆盖 i32 上限附近）与伪随机被除数。
        let mut seed = 0x243F6A8885A308D3u64;
        let mut next = || {
            seed = seed
                .wrapping_mul(6364136223846793005)
                .wrapping_add(1442695040888963407);
            seed
        };
        let mut divs: Vec<i64> = (0..120)
            .map(|_| (next() % (i32::MAX as u64)) as i64 + 2)
            .filter(|d| !((*d as u64).is_power_of_two()))
            .collect();
        divs.extend([3, 7, 10, 100, 1000, i32::MAX as i64, 2147483646, 1000000007]);
        for d in divs {
            let Some((m, shift, add)) = magic_div_u64(d as u64) else {
                panic!("divisor {d} has no magic number");
            };
            let mut samples = vec![
                0i64,
                1,
                -1,
                d - 1,
                d,
                d + 1,
                -d,
                -(d + 1),
                i64::MIN,
                i64::MIN + 1,
                i64::MAX,
                i64::MAX - 1,
                1i64 << 62,
                -(1i64 << 62),
            ];
            for _ in 0..120 {
                samples.push(next() as i64);
            }
            for x in samples {
                let q = sim_magic_div(x, m, shift, add);
                let want = (x as i128 / d as i128) as i64;
                assert_eq!(q, want, "x={x} d={d} m={m:#x} shift={shift} add={add}");
                let r = x.wrapping_sub(q.wrapping_mul(d));
                let want_r = (x as i128 % d as i128) as i64;
                assert_eq!(r, want_r, "rem x={x} d={d}");
                // 负除数：商取反；余数仍用未取反的商与 |d| 计算。
                let qn = q.wrapping_neg();
                let want_n = (x as i128 / -(d as i128)) as i64;
                assert_eq!(qn, want_n, "neg-div x={x} d={d}");
                let rn = x.wrapping_sub(q.wrapping_mul(d));
                let want_rn = (x as i128 % -(d as i128)) as i64;
                assert_eq!(rn, want_rn, "neg-rem x={x} d={d}");
            }
        }
    }

    #[test]
    fn non_negative_expression_detection() {
        use lir::{BinaryOp, Literal};
        let int = |v: i64| Expression::Literal(Literal::Integer(v));
        let var = |n: &str| Expression::Variable(n.to_string());
        let pair =
            |op, a: Expression, b: Expression| Expression::Binary(op, Box::new(a), Box::new(b));
        // 非负字面量 / 逻辑右移 ≥1 位 / 与正掩码按位与。
        assert!(MachineCodeGen::expr_is_non_negative(&int(7)));
        assert!(MachineCodeGen::expr_is_non_negative(&pair(
            BinaryOp::RightShift,
            var("x"),
            int(1)
        )));
        assert!(MachineCodeGen::expr_is_non_negative(&pair(
            BinaryOp::BitAnd,
            var("x"),
            int(0x7fff)
        )));
        // 负字面量 / 0 位移 / 算术右移 / 未知变量都不成立。
        assert!(!MachineCodeGen::expr_is_non_negative(&int(-1)));
        assert!(!MachineCodeGen::expr_is_non_negative(&pair(
            BinaryOp::RightShift,
            var("x"),
            int(0)
        )));
        assert!(!MachineCodeGen::expr_is_non_negative(&pair(
            BinaryOp::RightShiftArithmetic,
            var("x"),
            int(1)
        )));
        assert!(!MachineCodeGen::expr_is_non_negative(&var("x")));
    }
}
