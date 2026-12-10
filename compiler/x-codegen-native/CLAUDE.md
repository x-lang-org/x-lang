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

## XIR 发射器（`src/xir.rs`，M5 Native 消费 XIR）

- **`emit_machine_object(context, module, config) -> Result<MachineObject>`** / **`emit_object_bytes`**：XIR → x86_64 机器码（与 TS/Zig/LLVM 发射器同标量 + 动态集合 + 堆聚合子集），不经 LIR；复用 `encoding` 编码层与 `emitter`/`emitter_coff`/`emitter_macho` 写出器。`NativeXirConfig::from_target` 按 `TargetSpec` 选 SysV（Linux/macOS）/Win64（Windows），非 x86_64 硬报错。控制流优先 relooper 树直跳平铺布局（旋转循环 + 检查点/出口标签直跳，`emit_tree_nodes`），形状不可证时快照回滚（截断 text/fixups、恢复标签表）整函数改走 dispatch。
- 聚合（`x.rc.alloc`/`set_field`/`field`）：`*struct T`（T≠XValue）为 `Class::Ptr` 裸堆指针类（8 字节槽；`*struct XValue` 句柄保持 XValue 40B 回退不变，否则列表长度等辅助调用错位）；块布局由模块 `x.core.struct` 声明表解析（8 对齐，模块序即 type_id），alloc 为内联 malloc+memset（返回指针在 rax，type_id 须在 memset 后装载写头——调用前装入 rcx 会覆盖 a0 目标指针）；tag-8 XValue 装箱与 `__x_print_ptr` 生成式枚举/对象打印机（内联打印机 tag 8 分支）。`x.core.const` 对 XValue 类槽装箱（`opaque unknown` 回退 XValue 的无标注参数/常量否则 payload 错位）。
- 每 SSA 值一栈槽，`XValue` 为 40 字节布局（tag@0、int@8、float@16、bool@24、str@32；常量派生自 `x_abi::WideValueLayout::for_pointer_width(64)`，tag 常量派生自其 `tags()`，改布局先改 `x-abi`）；`XValue` 返回走双 ABI sret 隐藏指针、`XValue` 参数按指针传递（自洽约定），落地时从 caller 临时槽整取 40B；sret 隐藏指针落独立槽（`sret_ptr_disp`），与首参为 XValue 时的内容槽分离；调用边界按类适配（载荷提取/`cvtsi2sd`/`cvttsd2si`）。运行时助手（`__x_fail` 经 `fprintf(stderr,…)`、`__x_print_value`/`__x_print_value_inline`、`__x_value_cmp`，及集合助手 `fn.__x_list_new/push/push_int/len/get`、`fn.__x_index/__x_index_str`、`fn.__x_map_new/put/get`、`fn.__x_from_char`、`fn.__x_as_int/float/bool/str`）以私有标签同 text 发射；助手签名注入 `defined` 表经 `emit_defined_call` 调用。集合布局：XList 头 32B（len/cap/data，40B 元素数组）、XMap 头 24B（80B 条目 key@0/val@40）（尺寸/偏移/含助手头字段位移/key/val 偏移/条目步长（`imul` 立即数）/列表与映射初始容量均派生自 `x_abi::CollectionLayout::native()`；列表元素步长仍以 lea 链计算，由单测 `collection_strides_match_abi_layout` 钉死 5×8=40 与宽值尺寸一致）；越界读与 xrt 一致（Int 0/`""`/Unit）；`__x_as_str` 对 List/Map 暂返回 `""`（需可变缓冲的递归格式化为已知限制）；整数除/模零显式失败（消息与解释器一致：除以零/模除零）。`x_from_ptr_owned` 与 `x_from_ptr` 同臂（恒等装箱）；`x_as_ptr` 取 XValue 的 XV_STR 槽为裸堆指针（`load_str` 对 Ptr 类同槽回退）。
- 助手栈帧与 Win64 影子空间：CRT 函数入口把 `rcx/rdx/r8/r9` 存进调用方栈顶 32B（varargs 家），故 `helper_prologue` 预留 48B（16 对齐 + 32B 影子），分支内再 push 寄存器者于其上垫 32–40B，保证影子区永不覆盖已保存的 rbx/r12/r13–r15——此前 printf/realloc 的 arg-home 写穿压栈保存槽，嵌套集合打印恢复垃圾循环寄存器即崩溃（pt22 曾实测）。常量按目标槽类转换：整型常量写入 Float 类槽、浮点常量写入 Int 类槽时在 `emit_const` 换位模式；`emit_arith`/`emit_divrem` 结果槽类与运算域不一致时在写槽前 `cvtsi2sd`/`cvttsd2si`（MIR 混合算术按声明类型标宽，如 `-> integer` 的 f64 结果槽）。编码器 REX 是单指令状态：`emit_prefixes` 消费后复位（`self.rex.take()`），否则条件式 `set_rex` 的 SSE 指令（如 `movsd_xmm_mem`）会继承上一指令扩展位、落到错误基址。
- 同时实现 `x_codegen::Backend`（`NativeXirBackend`，Tier1）：legalize 走共享 pass + 内建选择 + 窄化 cast 选择 + 比较选择（`select_target_cmps`，发射器接受 `trunc*` op，与 `cast` 同臂；target cmp 经短名命中既有 `emit_cmp` 臂）；cast 臂对窄化整型（Int8/16/32）在全宽搬运后就地截断符号扩展回绕（`shl`/`sar`），与执行器语义一致；emit 写目标字节；link 写临时 `.o` 后驱动 `zig cc`（回退系统 cc）。
- 模块全局已支持：模块级 `x.core.global` 在 `.bss` 按声明类布局（标量 8 字节、XValue 40 字节，引用 XIR 类型为 opaque-global 故按有效类 `eff_class` 分配槽与读写）；字面量初值由主包装在 `__x_main` 前写回（String 指针需 `lea .rodata`、XValue 声明先写载荷后写 tag）；无 `main` 而初值非平凡时硬报错。函数内引用快照/写回经 `emit_global_load`/`emit_global_store`。
- 闭包间接调用按堆块头字（声明序 type_id）cmp 链分发到同名提升函数（捕获字段直接载入参数临时槽，`emit_defined_call_args` 的预填槽位）；`assign`/边赋值/全局 store 在源类与目标类不一致时经 `convert_to_slot` 装箱/拆箱（`*struct` ↔ XValue 接缝）。
- CLI：`x compile --emit native-xir` 写源同名 `.o`/`.obj`。conformance `NativeXirOracle` 消费：104/105 例通过（与 Zig 持平；TS/执行器 105，差空程序一例——无 `main` 按硬报错设计）。主编译路径（`--target native`）仍走 LIR，XIR 发射为并行路径。
- 树发射回滚须截断 `obj.relocations`：树尝试期间追加的重定位记录偏移在 text 截断后失效，进入 dispatch 代码会被链接器误修补（`continue` 用例曾实际崩溃于野跳转）。

## ABI 约定

- **System V（Linux/macOS）**：整型实参 `rdi,rsi,rdx,rcx,r8,r9`，浮点 `xmm0..7`，按类别独立计数；某个类别的寄存器用尽后，该类别的后续实参进入栈实参区（另一类别仍可继续用寄存器）。带分类的调用会先为栈实参预留区域，弹出临时值后再写回；`al` = 使用的向量寄存器数。
- **Microsoft x64（Windows）**：实参**按位置**映射——位置 0..3 的整型用 `rcx,rdx,r8,r9`、浮点用 `xmm0..3`；位置 ≥4 由调用者放在栈上（`[rbp+48]` 起，中间隔 32 字节 shadow space）。每次调用预留 32 字节 shadow space；可变参数中的浮点值同时复制到同位置的整型寄存器。
- **间接调用（函数指针）**：被调者的静态类型为 `FunctionPointer(ret, params)` 时，按参数类型区分 GPR/XMM（Win64 按位置、SysV 按类别），浮点返回值从 `xmm0` 搬到 `rax` 的 f64 位；System V 下 `al` 设为进入 XMM 的浮点实参数（可变参数函数指针需要），超出寄存器容量的混合实参显式返回 `Unimplemented`，不生成错误代码。
- **内存编码**：ModR/M `r/m=100`（rsp/r12）在 mod=00 下必须紧跟 SIB 字节；`r/m=101`（rbp/r13）在 mod=00 下是 RIP 相对，必须退化为 mod=01 + disp8=0。所有 mod=00 形式（`mov_reg_mem0`/`mov_mem0_reg`/`mov_mem0_reg8/16/32`/`movzx_r64_m8/m16`/`movsxd_r64_m32`/`mov_r32_m32`）统一经 `emit_mem0_modrm` 发射。此前这些函数直接写 ModR/M、漏发 SIB：提升家为 r12 时 `mov r12,[r12]` 的下一条指令首字节被解码器当成 SIB，世界模拟的块函数因此崩溃（非法指针）。`mov_reg_mem`/`mov_mem_reg`/`lea_reg_mem` 等 disp32 形式由 `emit_base_sib` 处理。
- **字段偏移**：枚举在 LIR 中类型为 `Named(T)`、运行时是堆指针；`->field` 解析同时接受 `Pointer(Named(T))` 与 `Named(T)`，按 `T` 的布局取偏移（避免 `tag`/`payload0` 跨枚举同名歧义）。
- Windows 的 `stdin/stdout/stderr` 是 CRT 宏，没有可链接符号：机器码层改用运行时访问器 `xrt_stdin/xrt_stdout/xrt_stderr`；`getline` 映射为 `x_getline`；`eprintln` 的 `dprintf` 映射为 `fprintf(stderr, ...)`。
- 函数名作为值使用时（函数指针/高阶函数）通过 `lea reg, [rip+symbol]` + 符号重定位取地址。

## 维护注意

- Windows 目标仅实现 x86_64；x86_64 之外的 Windows 目标返回 `NativeError::Unimplemented`。
- ELF 重定位约定：字符串/全局用 `R_X86_64_PC32`（指向 section 符号，addend = 段内偏移 − 4）；外部调用用 `R_X86_64_PLT32`（addend = −4）；函数内跳转/内部调用直接回填 rel32（标签为函数局部，按函数清空避免同名冲突）。
- COFF 的 REL32 没有显式 addend：`emitter_coff` 把 `addend + 4` 写入被修补的 4 字节字段，并按 `VirtualAddress` 升序排序重定位。
- 链接在 **`tools/x-cli/src/commands/compile.rs`**：Linux 主机用 `link_object_linux`（`cc`/`clang`/`gcc`），交叉或 Windows 主机用 `link_object_zig`（`zig cc -target <triple>`，运行时 `xrt.c` 一并编译）。

## 代码生成优化（仅依据 IR 形状/类型，无 benchmark 特判）

- **XMM 浮点表达式树**：`gen_binary_float` 的算术运算走 `gen_float_binary_xmm` / `gen_float_to_xmm`。中间结果留在 `xmm0..xmm14`（不再每个二元运算做 `rax↔xmm` 位模式往返与 push/pop）；叶子的字段/局部变量用 `movsd` 直接装入（字段偏移折叠进 `[base+disp]`，不再先 `add` 基址）。右子树若可能调用（函数调用、列表索引慢路径）会先溢出左值到帧槽；深度超限时右子树退回通用路径。整数操作数就地 `cvtsi2sd`。比较运算仍走原路径。浮点叶子比较（条件跳转与 `setcc` 物化两条路径共用 `emit_float_leaf_compare`）时，左值若已在 XMM 提升家里就直接作为 `ucomisd` 的第一操作数，右值用寄存器/帧槽/rip 常量操作数，不再先 `movapd` 到 xmm0/xmm1。无分支浮点选择在比较两侧/结果值已是提升家时直接引用家寄存器作为 `vcmpsd`/`vblendvpd` 源；成对除法的除数用 `vmovddup` 直接从家寄存器复制，省掉一次 `movapd`。
- **内联数学内建**：`sqrt`/`fabs` 作为 XMM 一等操作求值——`sqrt` 直接 `SQRTSD`；`fabs` 用 `VANDPD` 与常量池的 16 字节符号位掩码（VEX 内存操作数不要求对齐）。`float_expr_may_clobber` 认识这两个内建（只有参数求值可能破坏 XMM），右侧出现 `fabs`/`sqrt` 不再触发整窗口溢出——旧行为每个 `fabs` 要保存/恢复 12 个 XMM 并做 `movq` 位模式往返，一个 SAT 轴 6 个 `fabs`，代价极高。`fabs` 按位清符号位，与 libc 语义一致（含 ±0、NaN 符号位）。
- **SWAR popcount 惯用式**：`classify_popcount_fns` 在程序级按函数体形状识别标准 SWAR popcount（`v -= (v>>1)&M1; v=(v&M2)+((v>>2)&M2); v=(v+(v>>4))&M4; return ((v*MUL)&0xFFFFFFFF)>>24` 或 64 位无掩码 `>>56`），调用点直接发射一条 `POPCNT`（32 位先 `mov eax,eax` 零扩展低 32 位；各步位运算不会把高位带入结果，与 SWAR 逐位一致）。识别需要宿主机 CPUID 的 POPCNT 特性位（`host_has_popcnt`，与 AVX 判定同机制），不支持的机器上函数体照常编译。函数体本身仍生成，供函数指针等间接调用使用。
- **短字面量字符串比较**：`gen_cstr_compare` 在 `==`/`!=` 且一侧是 ≤8 字节字符串字面量时，直接逐字节比较并检查终止符，省去 `strcmp` 调用（其余情况仍调用 `strcmp`）。
- **字符串构建器**：`x_sb_append` 在循环中内联；单字符追加有独立快路径（不扫描长度、16 位存储写字符+NUL）。运行时 `x_sb_append` 同样先判单字符再 `strlen`。
- **热局部提升**：`plan_promotion` 用活跃区间分析把热标量放进 callee-saved 寄存器池：GPR `rbx/r12-r15`（Win64 未启用列表指针池时再加 `rsi/rdi`），浮点 `xmm6..15`（SysV `xmm12..15`）；区间不重叠的变量共用一个“家”，`&x`/`*x` 取地址的变量被禁用提升。浮点家不够时自适应启用易失的 xmm4/5（12 家、暂存池缩小到 xmm0..3），易失家只在调用点存/取保护，不参与序言保存。函数入口按 64 字节对齐，稳定热循环的指令布局。循环提升（`begin_loop_hoist`）已把列表句柄的读取移出热循环体时，句柄本身在热路径上不再被读取（访问走池化的元素数据指针），`plan_promotion` 把它的使用得分降到 1/8（`HOIST_HANDLE_DIV`），避免长区间句柄挤占循环内标量的寄存器家；句柄留在帧槽，入口/回退路径各读一次。循环提升的入口装载（句柄 → `XList*` → len/data）只在外层循环做一次；内层循环若提升同一句柄，直接继承外层帧槽里的 data/len（外层“不增长”证明覆盖整个外层循环体，值在本循环内仍有效），入口退化为一条帧槽装载而不是重新解析句柄链（islands 的两个 find 内层循环各少 4 条装载；只继承帧槽形式，外层持有池寄存器时跳过）。
- **整数就地更新**：`v = v op rhs`（`v` 是提升的整数家，`rhs` 不写 `v`）直接对家寄存器发射二操作数指令，不经 `rax` 往返：立即数 `op reg, imm32`；超出 imm32 的 64 位常量先 `movabs rcx,C` 再 `op reg,rcx`（家不会是 rcx）；常量移位 `v = v << k / >> k` 直接 `shl/shr/sar reg, k`（0 ≤ k < 64）。此前后端只对 `+ - * & | ^`（且仅 imm32）就地更新，移位与 64 位魔术乘子常量都退化为 `mov rax,v; …; mov v,rax`。
- **提升家直写**：`home = 叶子` 与 `home = 叶子 op 常量`（`try_gen_home_assign`）直接发射进提升寄存器，省掉“先算到 rax 再搬回 home”的往返。叶子包括局部/提升变量、全局、字面量；`叶子 ± imm32` 折成 `add/sub reg,imm`；`叶子 * c` 中 2 的幂折成 `shl`、3/5/9 折成单条 `lea reg,[reg+reg*2/4/8]`（`lea_reg_base_idx_scaled` 的 scale 参数是因子本身，不是 log2）、其余 i32 常量用三操作数 `imul`，超出 i32 经 `movabs rcx,C; imul`；常量移位直接 `shl/shr/sar reg,k`。全局叶子走 `lea home,[rip+global]; mov home,[home]`（依赖 mod=00 的 SIB 修正）。值表达式为浮点、或左侧读取目标变量自身时不做该优化，回退通用路径。
- **反向求值顺序**：`gen_binary` 的左操作数是可直接装入的叶子、右操作数不是叶子且求值安全时，先求右侧（结果进 rcx）再装左叶子（进 rax），省去通用路径的左值 push/pop。右侧的“安全”由 `expr_reorder_safe` 判定：无赋值/自增等写入，且调用只允许纯读的运行时列表读取原语（`x_list_get_{int,int_unchecked,double,double_unchecked,ptr,str}`）——这些 helper 只读内存，与左叶子的读取交换顺序不可观察。此前任何调用（包括这些纯读 get）都会阻止重排，`1 - s[x]` 这类形态每次都要 `push rax; …; pop rax`（surface 的区间守卫内循环里占 12 条指令）。
- **内联点提升**：`try_inline_user_call` 展开的内联体单独跑一次活跃区间分析，短生命周期临时量放进未被外层占用的提升寄存器。函数体内存在可内联的用户函数调用时，未被函数级提升占用的 GPR 与 XMM 家在序言统一保存（`inline_reserve_gprs` / `inline_reserve_xmm`），内联点直接借用、零重复备份；仍被函数级/外层内联占用的家逐点备份并恢复。故热循环里的内联体不再逐次保存整个 XMM 家集合。
- **区间守卫循环**：循环版化——进入循环前一次性检查归纳量与列表下标的上下界，通过则执行无边界检查的快速版本，否则回退到原检查式版本。归纳量除顶层自增外还允许“迭代末尾”的额外自增副本（写入之后只剩 `continue`/`break`/`empty`，例如 `lower_guard_flags` 把 `i = i + 1; continue` 复制到各个失败分支）：这类写入后本次迭代不会再执行受守卫的访问，下一轮循环头重新检查，界证明不变；写入之后仍有代码则仍要求只有一次写入。
- **循环头融合、旋转与相位填充**：结构化 LIR 把 `while (c)` 降为 `while (true) { if (!c) break; body }`。`gen_while_generic_with` 在循环体首语句恰为无 else 的 `if (cond) break` 时做循环旋转（与 LLVM 对 C/Zig while 的旋转一致）：入口处测试一次 `gen_cond_jump(cond, true, end)`（不满足直接退出），随后把条件测试移到循环体末尾 `gen_cond_jump(cond, false, start)`——每轮只剩一次比较 + 一条条件分支，回边不再需要无条件跳转；`continue` 跳到末尾测试（label 栈压入 `(cond_label, end_label)`，语义与顶部测试一致）。旋转前后循环体都先经 `strip_trailing_continue` 去掉末尾 `continue`（其目标就是顺序落入的测试点/回边），否则每轮会多发射一条 `jmp`，抵消旋转收益。循环中段的提前退出保持原钻石布局。融合后头部测试长度随条件形状变化，循环体起点的 16 字节相位随之漂移（同一条循环因 ±2 字节可波动 6–13%）；`insert_text_pad` 在循环头标签**之前**插入多字节 NOP，并同步平移其后所有标签、`jump_fixups`/`call_fixups` 与 `relocations` 位置，使循环体起点对齐到 16 字节。重定位也必须平移：旋转的入口测试在填充之前发射，其中的全局/字符串/常量池引用已登记重定位，漏平移会让链接器修补到别的字段——全局读取退化成 `lea rax,[rip+0]` 读 .text，入口测试拿到垃圾值后整段循环被跳过，其它形态还可能改写调用位移直接崩溃（回归测试 `rotated_loop_entry_test_keeps_valid_global_relocations` 钉死；此前只用局部/提升量做条件时不会触发）。填充位于标签前：顺序进入执行一次，回边直接跳到填充后的标签，不进入每次迭代的指令流（曾把填充放在测试之后，长循环每次多执行 1–2 条 NOP，particles 这类小热循环慢 5%）。旋转后的入口测试紧跟循环入口装载，因此 `begin_loop_hoist` 发射装载后清空 `rax_holds`/`rax_pending`——曾因复用上一条语句留在 rax 的归纳量（而入口装载已改写 rax）让首次测试比较了错误的值，整段循环被跳过。此前非旋转路径的测试前面有 `define_label`（会清空该候选），旋转把它挪到了语句边界之后才暴露。
- **融合列表矩阵乘**：`match_fused_list_matmul` 识别“`列表→定长数组` 拷贝 + 4×4 行循环乘 + `定长数组→列表` 拷贝”三元组，用一段手写 AVX 内核代替：B 的四行直接从源列表载入 `ymm2..5`（四行全部读完才写结果行，源/目标区间重叠时仍与原序一致），A 的元素用内存形式 `VBROADCASTSD` 广播（避免 16 次 `VPERMPD` 占满 shuffle 端口），结果行直接写回目标列表，两个中间栈数组不再物化。要求中间语句为纯标量赋值/常量数组初始化、两个数组在片段之外只出现整数组常量初始化、且未被取地址；归纳变量与两个拷贝临时量的终值照常写回。暂存池不足 6 个（Win64 自适应 12 家）时，核前/核后经调用点溢出槽保存/恢复 xmm4/5 提升家。矩阵乘的 4 项点积只匹配左结合加法链（`flatten_add_left`），右结合树的舍入顺序不同，不融合。
- **成对浮点除法**：语句间连续两条“同一除数的标量除法赋值”（`a = n1 / d; b = n2 / d`，或 `a /= d; b /= d`，中间至多隔 3 条且不写参与变量）打包为 `vunpcklpd` + `vmovddup` + 单条 `vdivpd`。逐 lane 的 IEEE 结果与两次 `vdivsd` 完全一致；除数为字面量/局部量时可用，除数的求值无副作用且两侧分子不含对 `a` 的读取。更一般的“互惠对”`a = C/x; b = C/y`（同一常量分子、不同除数）同样打包：常量广播到 xmm2，两个除数 `vunpcklpd` 到 xmm0，再 `vdivpd xmm0,xmm2,xmm0`。互惠对的除数还允许无检查列表直读（`x_list_get_double[_unchecked](list, idx)`）；这类形态可能访存，要求与第一道除法紧邻（无中间语句），第二个除数也不得读第一个结果变量——打包求值在写回 `a` 之前算完两道除法，否则会读到旧值。第二个除数若可能破坏 XMM（下标求值里有调用），先把 xmm0 溢出到帧槽。
- **相邻两道打包（SLP）**：两个相邻列表槽的更新合并为 128 位打包运算。两种语句形态：连续两条 `list[i] = expr1; list[i + 1] = expr2`（直接写），或“`def t0 = …; set list[i] = t0; def t1 = …; set list[i+1] = t1`”且两个临时量各只被读一次（`var_read_counts` 统计、赋值目标不算读，单个临时量与 `i + 1` 处的表达式可吸收进打包）。`expr1`/`expr2` 必须同构（深度 ≤3 的 `+ - * /` 树，叶子可不同）；叶子可为相邻的无检查列表直读（`list[i]`/`list[i+1]`，用提升下标寄存器 + disp 8 的 `vmovupd`）、标量寄存器/帧槽/常量（`vunpcklpd`、`vmovhpd` 组合，寄存器对只用一条 `vunpcklpd`）、或广播值（`vmovddup`）。打包树按 `vaddpd`/`vsubpd`/`vmulpd`/`vdivpd` 发射，高道用 `vmovhpd` 取出。要求至少一侧叶子是相邻列表直读（Mem 叶），否则两个纯标量赋值不值得打包（实测会拖慢）；打包在写回前算完，`expr2` 不得读 `list[i]` 的目标槽（打包求值会先算完两侧）。逐 lane 的 IEEE 结果与两次标量运算一致。
- **索引求和 LEA**：下标表达式 `a + b` 的两个操作数都是提升 GPR 家（非 rsp/rbp）时，直接 `lea dst,[ra+rb]` 一步算完，省掉先加后搬。
- **无分支浮点选择/钳制**：单条件单赋值的 `if` 且目标是浮点局部量（非全局、未被提升为 GPR 家）时，生成 `vcmpsd` + `vblendvpd` 而不跳转；当语义恰为 `max`/`min`（`if v > t { t = v }`、`if v < t { v = t }` 等）时直接 `vmaxsd`/`vminsd`。利用 IEEE 无序比较“比较为假时保留第二源操作数”的语义保持 NaN 行为，与标量分支逐位一致，且省去分支误预测。
- **常数除法魔术数**：`x / c` / `x % c`（c 为 i32 范围内非零常量）不再 `cqo; idiv`。2 的幂走移位；其余用 Grannlund–Montgomery 魔术数——先试 round-up 形式 `mulhi(x, M) >> s`，不满足时用加法形式 `(((x − h) >> 1) + h) >> k`（h = mulhi(x, m')，m' 为 65 位乘子的低 64 位），`mulhi` 由 `mul` 指令（rdx:rax）提供。有符号商 = 符号掩码取 |x| → 魔术数商 → 符号还原（截断语义，与 idiv 一致）；取模为 `x − q·|c|`，负除数同样成立。被除数可证明非负时（非负字面量、逻辑右移 ≥1 位、与可证明非负值按位与——见 `expr_is_non_negative`）走无符号序列，省去约 6 条符号掩码/还原指令；`x % 2^k` 直接 `and rax, 2^k−1`。
- **小函数语句级内联**：`try_inline_user_call` 在裁剪未读声明后按 ≤40 条语句判断；含 `Match`/`Try` 的函数不内联，内联深度 ≤3。全程序只有一个直接调用点的用户函数（`compute_single_call_fns` 统计所有函数体的 `Call(Variable(f), …)`）放宽到 ≤256 条语句，但只在顶层真实函数体（`active_inlines` 为空）展开：函数体只存在一份内联拷贝，总代码量不增，省去每次调用的序言/尾声现场保存（例如每帧调用 8192 次的 195 语句 SAT 辅助函数）。
- **类型化列表访问**：`try_emit_list_primitive` 内联 `x_list_get_*`/`x_list_set_*/push_*`（tag/kind/边界检查 + 直接 8 字节槽读写），kind 不符时回退调用运行时 helper。布局常量（payload、data/len/cap/kind 四偏移、`XTag::X_LIST` 与 `XKind::XK_*`）派生自 `x_abi::runtime_layout(...)` 的 `RuntimeConstants` 与具名关联常量（`XVALUE_TAG_*` / `ELEM_KIND_*`），本文件不再持有字面量；`xrt.h` 的 `_Static_assert` 与 x-abi 漂移单测互锁。检查式 `x_list_get_ptr` 与整型读取同样内联（指针槽按原样返回，与 helper 逐位一致）；此前只有整型（和带 XMM 目标的 double）走内联，指针读取退化为函数调用。赋值目标是提升 GPR 家时，`try_emit_list_primitive_into` 的 `gpr_dest` 把整型/指针读取直接载入该家（`mov home,[data+idx*8]`，不再经 rax 中转）；快路径不成立时返回 false 而不发射任何指令，调用方回退通用路径并在helper 返回后补一次 `mov home,rax`。无检查访问的下标就地求值到 rax（SIB 允许 dst==index；数据指针基址为 rsi/rdi/rcx，不会与 rax 冲突），`emit_index_disp` 在 dst 已是 rax 时省掉自搬运；提升家赋值直读下标时直接引用家寄存器。提升家的无检查存储若值本身也是提升家且下标是叶子，直接把该家作为源寄存器（不再先搬 r9）。
- **循环头对齐**：`align_text(32)` 在 `while`/`for`/`do-while` 的循环头标签前用 Intel 推荐的多字节 NOP 填充到 32 字节边界（函数入口按 64 字节对齐）。循环头落在 64 字节取指/分支预测窗口中的相位会显著影响热循环吞吐：仅用 NOP 平移循环头就能让 anim 的键区间扫描循环在 16.7ms/19.6ms 之间波动（相位 0x10 最差）；实际代码里提升家直写少了一条 `mov` 恰好把该循环推到 0x10，整体慢 20%。对齐到 32 后循环头只能落在 0x00/0x20 两个相位（实测都快），消除该退化；对齐到 64 也能消除，但额外的填充在整组基准上略差于 32。填充在顺序落入时只执行一次，回边直接跳到对齐后的标签。
- **分配**：LIR `use_arena_alloc` 把编译器生成的 `malloc` 改到运行时 bump arena `x_alloc_bytes`（Perceus release 为 no-op，语义等价）。

## 测试

```bash
cd compiler && cargo test -p x-codegen-native
```

`tests/benchmarks_game/smoke.py --backend native` 在 Windows 上可跑通全部 10 个 Benchmark Game 用例（需 `zig` 在 PATH 中用于链接）。
