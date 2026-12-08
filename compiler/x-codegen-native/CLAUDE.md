# CLAUDE.md — x-codegen-native

**Native 后端（直出机器码）**：**LIR → 机器码字节 + 重定位 → 可重定位目标文件**，再交系统链接器链接为可执行文件。**不依赖外部汇编器**。当前支持 **x86_64 Linux（System V AMD64 + ELF）**、**x86_64 Windows（Microsoft x64 + COFF）** 与 **x86_64 macOS（Mach-O）**；AArch64/RISC-V 仅 Linux。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 模块布局（`src/lib.rs` 导出）

| 模块 | 作用 |
|------|------|
| `arch` | 架构相关常量与 ABI 辅助、寄存器/指令定义 |
| `encoding` | `X86_64Encoder`：把单条 x86-64 指令编码为字节 |
| `machine` | `machine/x86_64.rs` 的 `MachineCodeGen`：LIR → `.text` 字节，函数内 label fixup、字符串入 `.rodata`、全局入 `.bss`、收集符号与重定位（`machine/mod.rs` 为共享模型） |
| `emitter` | `write_relocatable_elf`：把 `MachineObject` 写为 `ET_REL` ELF64 目标文件 |
| `emitter_coff` | `write_coff`：写 PE/COFF 目标文件（`.text`/`.rdata`/`.data`/`.bss` + 符号/字符串/重定位表） |
| `emitter_macho` | `write_macho`：写 Mach-O 目标文件 |

## 主要类型

- **`NativeBackend`**、**`NativeBackendConfig`**：`TargetArch`、`TargetOS`、`OutputFormat`。
- **`MachineCodeGen`** / **`MachineObject`**：直出机器码核心与产物（`text`/`rodata`/`bss_size`/`symbols`/`relocations`）。
- **`impl x_codegen::CodeGenerator for NativeBackend`**：以 **`generate_from_lir`** 为主；CLI `compile` 默认 **`Target::Native`** 走此后端，返回 `FileType::ObjectFile`。

## ABI 约定

- **System V（Linux/macOS）**：整型实参 `rdi,rsi,rdx,rcx,r8,r9`，浮点 `xmm0..7`，按类别独立计数；某个类别的寄存器用尽后，该类别的后续实参进入栈实参区（另一类别仍可继续用寄存器）。带分类的调用会先为栈实参预留区域，弹出临时值后再写回；`al` = 使用的向量寄存器数。
- **Microsoft x64（Windows）**：实参**按位置**映射——位置 0..3 的整型用 `rcx,rdx,r8,r9`、浮点用 `xmm0..3`；位置 ≥4 由调用者放在栈上（`[rbp+48]` 起，中间隔 32 字节 shadow space）。每次调用预留 32 字节 shadow space；可变参数中的浮点值同时复制到同位置的整型寄存器。
- **间接调用（函数指针）**：被调者的静态类型为 `FunctionPointer(ret, params)` 时，按参数类型区分 GPR/XMM（Win64 按位置、SysV 按类别），浮点返回值从 `xmm0` 搬到 `rax` 的 f64 位；System V 下 `al` 设为进入 XMM 的浮点实参数（可变参数函数指针需要），超出寄存器容量的混合实参显式返回 `Unimplemented`，不生成错误代码。
- **内存编码**：`[rsp+disp]`/`[r12+disp]` 的 ModR/M `r/m=100` 必须紧跟 SIB 字节，`mov_reg_mem`/`mov_mem_reg`/`lea_reg_mem` 已统一处理。
- **字段偏移**：枚举在 LIR 中类型为 `Named(T)`、运行时是堆指针；`->field` 解析同时接受 `Pointer(Named(T))` 与 `Named(T)`，按 `T` 的布局取偏移（避免 `tag`/`payload0` 跨枚举同名歧义）。
- Windows 的 `stdin/stdout/stderr` 是 CRT 宏，没有可链接符号：机器码层改用运行时访问器 `xrt_stdin/xrt_stdout/xrt_stderr`；`getline` 映射为 `x_getline`；`eprintln` 的 `dprintf` 映射为 `fprintf(stderr, ...)`。
- 函数名作为值使用时（函数指针/高阶函数）通过 `lea reg, [rip+symbol]` + 符号重定位取地址。

## 维护注意

- Windows 目标仅实现 x86_64；x86_64 之外的 Windows 目标返回 `NativeError::Unimplemented`。
- ELF 重定位约定：字符串/全局用 `R_X86_64_PC32`（指向 section 符号，addend = 段内偏移 − 4）；外部调用用 `R_X86_64_PLT32`（addend = −4）；函数内跳转/内部调用直接回填 rel32（标签为函数局部，按函数清空避免同名冲突）。
- COFF 的 REL32 没有显式 addend：`emitter_coff` 把 `addend + 4` 写入被修补的 4 字节字段，并按 `VirtualAddress` 升序排序重定位。
- 链接在 **`tools/x-cli/src/commands/compile.rs`**：Linux 主机用 `link_object_linux`（`cc`/`clang`/`gcc`），交叉或 Windows 主机用 `link_object_zig`（`zig cc -target <triple>`，运行时 `xrt.c` 一并编译）。

## 代码生成优化（仅依据 IR 形状/类型，无 benchmark 特判）

- **XMM 浮点表达式树**：`gen_binary_float` 的算术运算走 `gen_float_binary_xmm` / `gen_float_to_xmm`。中间结果留在 `xmm0..xmm14`（不再每个二元运算做 `rax↔xmm` 位模式往返与 push/pop）；叶子的字段/局部变量用 `movsd` 直接装入。右子树若可能调用（函数调用、列表索引慢路径）会先溢出左值到帧槽；深度超限时右子树退回通用路径。整数操作数就地 `cvtsi2sd`。比较运算仍走原路径。
- **短字面量字符串比较**：`gen_cstr_compare` 在 `==`/`!=` 且一侧是 ≤8 字节字符串字面量时，直接逐字节比较并检查终止符，省去 `strcmp` 调用（其余情况仍调用 `strcmp`）。
- **字符串构建器**：`x_sb_append` 在循环中内联；单字符追加有独立快路径（不扫描长度、16 位存储写字符+NUL）。运行时 `x_sb_append` 同样先判单字符再 `strlen`。
- **热局部提升**：`plan_promotion` 用活跃区间分析把热标量放进 callee-saved 寄存器池：GPR `rbx/r12-r15`（Win64 未启用列表指针池时再加 `rsi/rdi`），浮点 `xmm6..15`（SysV `xmm12..15`）；区间不重叠的变量共用一个“家”，`&x`/`*x` 取地址的变量被禁用提升。函数入口按 64 字节对齐，稳定热循环的指令布局。
- **内联点提升**：`try_inline_user_call` 展开的内联体单独跑一次活跃区间分析，短生命周期临时量放进未被外层占用的提升寄存器；内联点按需保存/恢复，函数内未被函数级提升占用的池寄存器在序言/尾声统一保存。
- **区间守卫循环**：循环版化——进入循环前一次性检查归纳量与列表下标的上下界，通过则执行无边界检查的快速版本，否则回退到原检查式版本。
- **小函数语句级内联**：`try_inline_user_call` 在裁剪未读声明后按 ≤40 条语句判断；含 `Match`/`Try` 的函数不内联，内联深度 ≤3。
- **类型化列表访问**：`try_emit_list_primitive` 内联 `x_list_get_*`/`x_list_set_*/push_*`（tag/kind/边界检查 + 直接 8 字节槽读写），kind 不符时回退调用运行时 helper。
- **分配**：LIR `use_arena_alloc` 把编译器生成的 `malloc` 改到运行时 bump arena `x_alloc_bytes`（Perceus release 为 no-op，语义等价）。

## 测试

```bash
cd compiler && cargo test -p x-codegen-native
```

`tests/benchmarks_game/smoke.py --backend native` 在 Windows 上可跑通全部 10 个 Benchmark Game 用例（需 `zig` 在 PATH 中用于链接）。
