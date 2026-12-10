# CLAUDE.md — x-codegen-llvm

**LLVM IR 后端**：生成 **LLVM IR 文本**（不依赖 `inkwell`，直接 `write!` 拼接）。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 主要类型（`src/lib.rs`）

- **`LlvmBackend`**、**`LlvmBackendConfig`**（`target_triple`、`module_name` 等）。
- **`impl x_codegen::CodeGenerator for LlvmBackend`**：从 **LIR** 与 AST 路径发射；大量 `use x_lir::{...}` 解构指令级结构。

后续用 **`llc` / `clang`** 等外部工具将 `.ll` 转为目标文件（由调用方/CLI 决定）。

## XIR 发射器（`src/xir.rs`，M5 Tier1 文本后端）

- **`emit_module(context, module)`**：XIR → LLVM IR 文本（标量 + 动态集合 + 堆聚合子集）。控制流优先 relooper 树（旋转循环：head/check/body/exit 块直跳；边赋值先全载后存保并行 phi 语义），不可证形状快照回退 dispatch 状态机。值经 alloca 槽位；`%XValue = { i32, i64, double, i1, ptr }` 带标签联合（tag 5/6/7/8 = list/map/char/aggregate-ptr）+ `__x_from_*`/`__x_as_*`/打印/字符串助手前导；字符串字面量为私有全局。
- 动态集合：`%XList`/`%XMap` 头（len/cap/data|entries）+ `%XMapEntry`，前导含 `__x_list_new/push/len/get`、`__x_map_new/put/get`、`__x_index`/`__x_index_str`、`__x_from_char` 与递归打印 `__x_print_value_inline`/`__x_print_list`/`__x_print_map`（`__x_print_value` 补换行）；`__x_as_str` 按 xrt 格式化（Int/Float/Bool/Unit/Char，List/Map 暂为 `""`，与 Native 一致）。`x.mir.dup` 为值拷贝、`x.core.cast` 经 `adapt`。执行 oracle 已接入（见下 CLI 条）：conformance 104/105 例经 `zig cc` 实编译运行通过（仅空程序无 `main` 跳过）。
- 堆聚合（`x.rc.alloc`/`set_field`/`field`）：`*struct T`（T≠XValue）值类 `Class::Ptr`、LLVM 类型 `ptr`（`*struct XValue` 句柄保持 `%XValue` 值类型）；块由前导 `@__x_alloc(size, tid)`（malloc+memset+type_id 头字）分配，字段经 i8 GEP 按声明表偏移（8 对齐，模块序即 type_id，与 Native 同布局）类型化存取；`x_from_ptr` 装箱为 tag 8（int 载荷 type_id、ptr 载荷块指针；`x_from_ptr_owned` 同臂），`x_as_ptr` 为其反箱（`extractvalue` 索引 4 取 `ptr` 后按 Pointer 存储），边赋值/返回/调用参数在 XValue↔Ptr 接缝经 `convert` 装箱/拆箱；打印走生成的 `@__x_print_ptr`（枚举 `T.V(...)`/对象 `T{f: v, ...}`，内联打印机 tag 8 分支）。`x.core.const` 对 `%XValue` 槽装箱（tag+载荷聚合常量）。全局引用按声明类分发（`global_classes` 与声明 XIR 类型同行登记）。结构断言测试 `aggregate_alloc_field_and_print_ptr_emit` 覆盖。
- 闭包间接调用：按堆块头字（声明序 type_id）`switch` 分发到同名提升函数（`__Closure…` 结构体声明即函数名），捕获字段经 GEP 载入并按签名 `convert`，结果 stores 回结果槽后汇合块继续。
- 模块全局已支持：模块级 `x.core.global` 发射为 `@g_<name> = global <声明类型> <字面量初值>`（XValue 声明构造带标签聚合常量，String 初值登记 `@.str`，Unit/缺省 `zeroinitializer`）；函数内引用经 `ty`/`place` 有效类型重定向直接读写 `@g_<name>`，槽位分配不变（名称已重定向，alloca 成为死槽）。
- 整数除/模零显式分支到 `__x_fail`（exit 1）；浮点打印整数值走 `%.1f`（与解释器一致）；入口 `main` 发射为 `__x_main`，`@main` wrapper 截断返回码。
- 同时实现 `x_codegen::Backend`（`LlvmXirBackend`，Tier1）供 registry 选择；legalize 挂载共享 pass + 内建选择 + 窄化 cast 选择 + 比较选择（`select_target_cmps`），发射器接受 `trunc*` op（与 `cast` 同臂，`convert` 发射真 `trunc`），target cmp 经短名命中既有 cmp 臂；`link` 为 Unsupported（外部 clang/lld）。
- CLI：`x compile --emit llvm-xir` 打印文本；`x compile <file> --xir --target llvm` 走 XIR 主路径（`LlvmXirBackend` 经 `BackendRegistry` legalize→emit），CLI 保留 `.ll` 并用 `zig cc -target <宿主三元组>` 编译链接（`--no-link` 只写 `.ll`；`Backend::link` 仍为 Unsupported）。conformance `LlvmXirOracle` 已接入：`emit_module` → 临时 `.ll` → `zig cc -target <host>`（zig 内置 clang 接受 `.ll` 输入，无需本机装 LLVM）→ 运行；`suite.rs` 有交叉门禁（支持数 ≥40）。接入时经真实编译修复的发射缺陷：`noreturn` 误置于返回值位、`@__x_index_str` 块标签与 `%len` 值同名、打印助手 phi 前驱误标 `%body`、旋转循环 head 块缺 `br` 到 check、命名类型（`TYPE_DEFS`）须先于全局定义、Unit 值无槽位时 load/store 须空转、浮点常量 `2e0` 缺小数点、`__x_fail` 改走 `write(2)` 写 stderr、整数算术/比较对 opaque 操作数先拆箱 i64（与 Zig 同款接缝）。

## 测试

```bash
cd compiler && cargo test -p x-codegen-llvm
```
