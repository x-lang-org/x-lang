# CLAUDE.md — x-codegen-zig

**Zig 后端**：从 **AST**（及 trait 中的 HIR/LIR 路径）生成 **Zig 0.16** 风格源码，再由系统 **`zig`** 编译为本机或 Wasm。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 主要类型（`src/lib.rs`）

- **`ZigBackend`** + **`ZigBackendConfig`**（`output_dir`、`optimize`、`debug_info`、**`target: ZigTarget`**）。
- **`ZigTarget`**：`Native`、`Wasm32Wasi`、`Wasm32Freestanding` → `as_zig_target()` / `output_extension()`。
- 实现 **`x_codegen::CodeGenerator`**（文件末尾 `impl CodeGenerator for ZigBackend`）：主路径为 **`generate_from_lir`**（AST 路径已移除）；生成前会做 `transform_xvalue_method_calls`（含 `fuse_list_get_unbox` 把 `__index__` + 解箱融合为 `x_list_get_double/int`）。
- typed-list 前导的 `__XValueLayout`/`__XListLayout`、`comptime` 检查，以及 `__x_tag_list`/`__x_kind_*` 常量（运行时 `XTag`/`XKind` 值）全部由 **`x-abi::emit_zig_layout_helpers`** 生成；快速路径不再写 `tag == 6`/`kind == 1..4` 字面量。`ZigBackend::abi_target()` 把 `ZigTarget` 映射为 `TargetSpec`（Native 按宿主指针宽度/OS 选择，Wasm 用 `wasm32_wasi`）。不要再在 `src/lib.rs` 写死布局常量。

## 优化说明

`x compile` 默认使用 **ReleaseFast**（`ZigBackendConfig::optimize`）；`--debug` 生成未优化版本。数值循环在 Debug 下会慢约 20 倍。

代码生成会按 IR 形状/类型做以下通用优化（不含任何 benchmark 特判）：

- **循环内列表视图提升**（`src/list_view.rs`）：循环里对同一列表的反复 `xs[i]` 读写在进入循环前解析一次句柄（`__x_list_data` + `x_list_len`），循环体内改走 `__x_lv_{get,set}_<kind>d(data, len, i)`，省去每元素的 tag/kind 检查与指针链。仅在 LIR 形状可证明时开启：接收者是单次赋值且由 `x_list_new_kind(<kind>)` 构造的局部、或只通过同一 kind 槽助手访问的形参；循环体不增长该列表（无 `array_push`/`x_list_push*`，调用本模块函数时该句柄不作为实参传入）；句柄不逃逸（只作为槽助手接收者出现；`array_length` 不算逃逸）。越界语义保持（读 → 0/""/0.0，写 → no-op）。`__x_lv_*` 访问器的参数与局部量全部带 `__x_` 前缀（`__x_d`/`__x_l`/`__x_i`/`__x_x`/`__x_ok`/`__x_s`）：Zig 拒绝局部/参数遮蔽容器级声明，此前短名 `i`/`s`/`d`/`l`/`x`/`ok` 会让任何声明了同名顶层 `let` 的程序编译失败（声明的助手总是发射，与是否实际提升无关）。
- **列表读写融合**：`transform_xvalue_method_calls` 中的 `fuse_list_get_unbox` 把相邻的 `__index__` + `x_as_double`/`x_as_int` 改写为 `x_list_get_double`/`x_list_get_int`；类型化列表路径另有 `__x_list_get_*`/`__x_list_set_*` 辅助函数。
- **整数指针类型**：`Pointer(Long)` 发射为 `*i64`，不是可空 `?*anyopaque`。`&capacity` 这类真实 `long*` 必须能传给 extern 的 `*i64` 形参；把整类整数指针放宽成可空不透明指针会让 `x_getline(..., *i64, ...)` 在调用点报 `'?*anyopaque' could have null values`。空指针字面量（`null`/`NULL`）按接收位置单独处理，不改变指针类型本身。
- **短字面量字符串比较**：`==`/`!=` 一侧为字符串字面量时生成 `xStrEqLit(__s, __lit)`，直接按字节比较并检查 NUL 终止符，避免通用字符串比较的间接调用。
- **浮点/整数混合算术**：当浮点表达式的一侧是整数变量或整数字面量时，对非浮点操作数生成 `@as(f64, @floatFromInt(...))`，避免 Zig 类型错误。
- **字符串构建器**：pipeline 的 `string_builder` 选项传入后，循环内 `s = s + rhs` 走 `x_sb_append`（运行时摊还 O(1)）。

内部大量使用 **`x_codegen::CodeBuffer`**、`x_codegen::headers`，并匹配 **`x_parser::ast`** 的 `ExpressionKind`、`StatementKind` 等。

## XIR 发射器（`src/xir.rs`，M5 第一个 Tier1 XIR 后端）

- **`emit_module(context, module) -> Result<String, EmitError>`**：XIR → 自包含 Zig 程序文本（标量 + 动态集合 + 堆聚合子集，与参考执行器/TS 发射器同子集）。控制流优先 relooper 树（标签 `while` + `break :L`/`continue :L`、switch prong 块），证明不了的形状整函数回退 dispatch 状态机；值保留 XIR 类型（`i64`/`f64`/`bool`/`[]const u8`），`XValue` 成为前导中的 tagged union；`x_from_*`/`x_print`/数学 extern 内联为助手函数。
- 聚合（`x.rc.alloc`/`set_field`/`field`）：堆块为 `__x_alloc(size, type_id)` 分配的 `__XBox`（type_id 头 + `[]XValue` 字段槽；unit 字段宽 0），`*struct T` 值即 `XValue.ptr` 零拷贝视图，`x_from_ptr` 仅贴 tag 不再拷贝（`x_from_ptr_owned` 同臂恒等；`x_as_ptr` 亦恒等——聚合值本就 XValue 包裹，两向装箱在子集内身份）；块布局由模块 `x.core.struct` 声明表按 8 对齐推导（与 Native 同布局），枚举/对象打印经生成的 `__x_append_ptr` 路由（`T.V(...)` / `T{f: v, ...}`）。
- 调用点按签名表适配类型（下降结果常标 `opaque unknown`、被调函数返回具体标量）：`XValue` ⇄ 标量经 `__x_as_*`/`__x_from_*`，整数宽度经 `@intCast`/`@as`，`@abs` 有符号结果为无符号孪生需回转。
- 整数除/模零显式 `__x_fail`（exit 1）；浮点打印整数值输出 `3.0` 形态（与解释器一致）；入口 `main` 发射为 `__x_main`，`pub fn main` wrapper 用 `std.Io.Threaded` 驱动 stdout 并把 `__x_main` 的整数返回值按低 8 位作为进程退出码（`@as(u8, @truncate(@as(u64, @bitCast(__code))))`，与 Native/TS/Python 及解释器一致；`@truncate` 不收有符号源，先位转 u64）。
- 模块全局已支持：模块级 `x.core.global` 发射为 `var g_<name>: <声明类型> = <字面量初值>`（无初值时零值）；函数内引用按声明类型物化（`eff_type`），算术/比较/调用适配均以声明类型为准，不经 `XValue` 中转。用户函数名发射为 `@"xfn.<name>"`（`main` 仍为 `__x_main`），与 preamble 助手及生成局部变量永不重名（Zig 拒绝局部遮蔽容器级声明）。
- 闭包间接调用：callee 的 XIR 类型若指向 `__Closure…` 结构体则**直接调用**唯一同名提升函数（不再过 switch）；类型为 `opaque` 的动态 callee 才按 `__XBox.type_id`（声明序）switch，且只发射**与调用点显式实参个数相同**的臂——闭包类型固定参数个数，异 arity 臂会向提升函数传错个数（Zig 报 `expected N argument(s), found M`），静态 callee 混入不同返回类型的臂还会导致 `i64`/`bool` 失配。捕获字段经 `fields[1..]` 按签名适配传入；`adapt` 补齐 bool↔整数（`@intFromBool` / `!= 0`）以适配动态闭包臂的返回类型。回归测试 `indirect_call_arms_only_cover_the_call_site_arity`、`adapt_converts_bool_and_integer_call_results`；`examples/functional/lambdas.x` 经 `--xir --target zig` 编译运行与解释器逐行一致。add/sub/mul 对 `opaque unknown` 操作数按结果类型拆箱（与 div/rem 同款）；结果槽为 `f64` 而两侧操作数均为整型时（MIR 按声明返回类型标宽）先在整型域运算再 `@as(f64, @floatFromInt(...))`，div/rem 的整型路径同款（避免 i64 结果直接赋 f64 的类型错误，且不经双舍入）。
- CLI：`x compile --emit zig-xir` 直接打印发射文本。conformance `ZigXirOracle` 消费：104/105 例通过（`zig run`；含 list/map/char 前导、堆聚合、闭包、try/catch（MIR 错误标志降级）与 `dup`/`cast`，空程序因无 `main` 硬报错跳过——平凡 `pub fn main` 会与库式消费方的自带 main 冲突）。
- 同时实现 `x_codegen::Backend`（`ZigXirBackend`，Tier1）供 registry 选择：emit 克隆 `Context`（`structure_region` 需 `&mut` 分配槽位）；legalize 走共享 pass + 内建选择 + 窄化 cast 选择 + 比较选择（`select_target_cmps`）；`link` 为 Unsupported（用 `zig build-exe` 外部编译）。发射器接受合法化后的 `x.target.*` 内建与 `trunc*` op（cast 臂对窄化整型走 `@truncate` 回绕，与执行器截断语义一致，不用 `@intCast`——溢出值如 `300 as i8` 在 Debug 下会陷阱）；target cmp 经短名命中既有 cmp 臂。

## 已知缺口（LIR 旧路径）

闭包（lambda）在默认 LIR → Zig 路径仍不可编译：MIR 让闭包结构体与提升函数同名（`__Closure_*`），Zig 容器作用域不允许同名声明（`duplicate struct member name`），且 LIR 调用点把闭包对象当函数调用。M5 的 XIR 路径（`--xir --target zig`）已完整支持闭包并与解释器逐行一致；默认路径切到 XIR 后此问题自然消失，在此之前对含 lambda 的程序使用 `--xir --target zig`。native 的 LIR 路径不受影响。

## 环境与 CLI

- 本机需 **Zig 0.16+**（当前在 0.17.1 上测试）；CLI 在 `tools/x-cli/src/commands/compile.rs` 中在 Zig 目标下构造 `ZigBackend` 并调用 `zig build-exe` 等。生成代码已对齐 0.16+ stdlib API（如小写 `@typeInfo` 标签 `.pointer`、`std.net.Server`）。

## 测试

```bash
cd compiler && cargo test -p x-codegen-zig
```
