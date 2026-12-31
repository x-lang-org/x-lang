# X 语言 stage0 成熟化与自举计划

本文档定义 X 语言 `stage0`（当前 OCaml 前端 → XIR → C23 编译器）的成熟度标准、现有管线与 stage1（X 自举编译器）的模块地图、从 19 模块 / 76 原语闭包落地的运行时核心方案、自举配方（stage0 编译 stage1、stage1' 定点比对与回退），以及当前缺口与里程碑 M0–M4 的具体验收命令。

- 基线：`doc/x-standard-library-design.md` §8.5（自举边界与运行时原语收敛）；
- 运行时核心规格与原型：`doc/x-stage0-runtime-core.md`（76 原语逐项表、stage0 ABI、原型范围与限制、平台差异、分阶段顺序）；
- 就绪检查工具：`compiler/tools/stage0_check.py`（本文档中的统计数字均可用它重算）；
- 编译耗时工具：`compiler/tools/compile_time.py`。

> 本文档只描述设计与验证计划，**不**修改 `stdlib/`、`test/`、`compiler/lib/`、`formal/` 或任何实现文件。文中所有数字都是本仓库当前工作树的实测值，改动后用 `python -I compiler/tools/stage0_check.py` 复核。

---

## 1. stage0 成熟度定义与验收标准

### 1.1 术语

| 术语 | 含义 |
| --- | --- |
| **stage0** | 当前随仓库构建的 OCaml 编译器 `compiler/_build/default/bin/x.exe`（`x 0.1.0 (frontend OCaml 5.5.2)`）。它把 X 源码经 OCaml 前端降到 XIR，再经 C23 后端生成自包含 C 并调用 C 编译器产出可执行文件。 |
| **stage1** | 用 X 语言本身重写的编译器源码，位于 `compiler/stage1/`，最终能编译自己与标准库闭包。 |
| **stage1'** | 用 stage1 编译 stage1 源码得到的第二版 stage1 编译器。 |
| **fixed-point（定点）** | stage1 与 stage1' 对同一输入产出字节一致的 `--emit-c` 输出，且行为（运行输出、退出码、错误诊断）一致；正如 GCC 的 stage2/stage3 比对。 |
| **stage0 闭包** | 编译器源码（stage1）自身依赖的标准库模块及其传递 `import` 闭包，当前为 19 个模块（见 §3）。 |
| **runtime 核心** | 支撑 stage0 闭包运行的 76 个 `_runtime_*` 原语的最小实现，分为字节缓冲区（12）、平台 ABI（63）、并行度查询（1）三类；panic 已由纯 X `errors.panic` 承担，闭包中 `_runtime_fail` 为 0。 |

### 1.2 stage0 成熟度定义（M4 完成时的目标状态）

stage0 成熟意味着以下六条**同时**成立：

1. **统计冻结**：闭包保持 19 模块 / 76 原语种类 / 82 调用点（或任何增长都显式评审并记录在 §3.4）；必须为 0 的高层原语系列（`_runtime_math_`、`_runtime_binary_`、`_runtime_bits_`、`_runtime_unicode_`、`_runtime_format_`、`_runtime_parse_float`）保持 0。
2. **自动化就绪检查通过**：`python -I compiler/tools/stage0_check.py --smoke` 退出码 0；输出的 C 在两个 fixture 上两次生成字节一致且非空；`test/stdlib/core_test.x` 与 `test/language/run.py` 全部通过。
3. **编译器级测试到位**：`compiler/tests/` 至少覆盖词法/语法、lower/XIR、codegen、emit-c 确定性、负例诊断，并有可执行的 `run.py` 入口（当前已有 `export_visibility`、`interface`、`lexer_parser`、`lower_codegen`、`toolchain_cli`、`xfmt` 六个子套件）。
4. **运行时核心原型通过真实自测**：`compiler/stage0_runtime/stage0_runtime_selftest.x` 通过，且 76 原语在 stage0 运行时中各有明确实现（不再依赖 `_runtime_ffi_*` / `_runtime_mem_*` 桥接；`compiler/stage0_runtime/` 原型当前覆盖 45 个旧平台原语 + 12 个字节原语 + 1 个并行度查询 = 58/76，尚缺 18 个新平台原语，见 §6.5）。
5. **stage1 自编译**：stage0 能编译 `compiler/stage1/` 的完整 X 编译器源码，stage1 能编译自己生成 stage1'，stage1 与 stage1' 的 `--emit-c` 输出达到 fixed-point。
6. **可回退**：任何一步失败都能回退到前一已通过阶段（见 §4.4），且仓库保持 stage0 可构建、可运行全部现有测试。

### 1.3 stage0 就绪验收命令（可执行）

```bash
# 在仓库根目录；要求已执行 `cd compiler && dune build`
python -I compiler/tools/stage0_check.py --smoke
python -I compiler/tools/stage0_check.py           # 不带 --smoke 的快速检查
python -I compiler/tools/stage0_check.py --json /tmp/stage0-check.json
python -I compiler/tools/stage0_check.py --no-emit-c-determinism   # 仅统计时跳过 emit-c
python -I compiler/tools/stage0_check.py --allow-budget-change      # 预算变化仅警告
```

脚本检查项、阈值与输出格式见附录 A。

### 1.4 当前实测基线（2026-12-27，`legion/wip-baseline` WIP 基线）

用 `python -I compiler/tools/stage0_check.py` 重算的真实数据（上一版 2026-12-23 基线为 455 模块 / 59 种 / 176 调用点；2026-12-27 WIP 基线把 panic 迁移到纯 X `errors.panic` 并集中了原始句柄边界，按用户拍板口径以实测最小集更新阈值与文档）：

| 指标 | 实测值 | 备注 |
| --- | ---: | --- |
| 编译器版本 | `x 0.1.0 (frontend OCaml 5.5.2)` | `x version`；WIP 基线 `dune build` 通过 |
| stdlib 模块总数 | 457 | `core` 92 / `platform` 54 / `ext` 311；无重复基础文件名 |
| stdlib 总行数 | 327,108 | 全部 `stdlib/**/*.x` |
| stdlib 测试文件 | 434 个 `*_test.x`（59,499 行） | `test/stdlib/run.py`；`core_test` 经 `x run` 实测通过 |
| language 测试 | 5 正例 + 3 负例 = 8 个（803 行） | `test/language/run.py`，8/8 通过 |
| 编译器 OCaml 源码 | 43 个文件，51,695 行（递归含 `lib/{driver,ir,support}/`） | 前端+驱动 28,383 行；内嵌 runtime/unicode 23,312 行 |
| 内嵌 C 运行时 | `runtime_source.ml` 816,859 字节 / 17,889 行（负载 816,713 字节 / 17,885 行） | 另有 `unicode_data.ml` 253,780 字节 / 5,423 行（负载 253,520 字节 / 5,417 行） |
| `compiler/tests/` 子套件 | 6 个（`export_visibility`、`interface`、`lexer_parser`、`lower_codegen`、`toolchain_cli`、`xfmt`，125 fixtures / 1,626 行） | 均有 `run.py`，见 §6.1 |
| 闭包模块数 | **19** | 16 种子 + 3 个纯 X 依赖 `bigint`、`floattext`、`unicode_data16` |
| 闭包原语 | **76 种 / 82 调用点** | 与 `stage0_check.py` 阈值 `BUDGET_KINDS=76` / `BUDGET_CALLS=82` 一致；原始正则 77/90 |
| 闭包原语分类 | 平台 ABI 63/68、bytes 12/13、fail 0/0、thread 1/1 | 见 §3.3 |
| 全库 stdlib 原语 | 378 种 / 692 点（去注释字符串）；385/725（原始正则） | 见 §3.5 |
| 必须为 0 的高层原语系列 | **全部为 0** | 6 个系列，整个 stdlib 源码 |
| emit-c 确定性 | hello 1,072,088 字节；list/record/closure 1,075,959 字节 | 两次生成字节一致（`x build --emit-c`，桩 `--cc`） |

---

## 2. 现有 OCaml 前端 → XIR → C23 管线

### 2.1 管线总览

```text
X 源码 (.x)
   │
   ▼  compiler/lib/lexer.ml      655 行   Unicode 标识符、字面量、字符串插值、基于换行的布局规则
   │
   ▼  compiler/lib/parser.ml    1249 行   递归下降解析 → Ast.program (compiler/lib/ast.ml, 202 行)
   │
   ▼  compiler/lib/stdlib_loader.ml 375 行  递归加载 stdlib 模块（core/platform/ext，最多 16 层，按唯一基础文件名）
   │                                      并展开模块前缀 / 模块常量 / 循环导入检查
   ▼  compiler/lib/interface_check.ml 279 行  接口声明一致性检查（可选的 `<I>Impl` 约定）
   │
   ▼  compiler/lib/lower.ml     3456 行   名字解析、可变性检查、类型推断、模式匹配、循环降级、
   │                                      闭包/装箱、异常显式传播、通道/并发、内联/裸汇编、builtin 元数表
   │                                      → Xir.program (compiler/lib/xir.ml, 294 行，67 种指令)
   ▼  compiler/lib/codegen.ml   1253 行   CFG 活性分析、标量专用槽位、类型化字段/列表/字符串指令、
   │                                      对象元数据、选用内嵌 C 运行时与 Unicode 表 → C23 源文本
   ▼  compiler/lib/runtime_source.ml 17780 行   内嵌自包含 C23 运行时（NaN-boxed 值、精确标记-清除 GC、
   │                                      字符串/列表/映射/记录/choice/元组/构建器/int64/迭代器/闭包/装箱/通道/任务组、
   │                                      Windows/POSIX 平台层、线程/同步/套接字/FFI/汇编原语）
   │  compiler/lib/unicode_data.ml 5423 行       内嵌 Unicode 16.0.0 数据表 C 源
   ▼
C23 源文本 → 默认 `zig cc -std=c23 -O3 -ffp-contract=off`（Unix 用 `cc`；可用 X_CC/--cc/X_CFLAGS 覆盖）
   ▼
可执行文件
```

驱动入口 `compiler/lib/driver.ml`（12 行）：

- `parse_source`：`Lexer → Parser`；
- `lower_source`：`parse_source → Stdlib_loader.load_imports → Interface_check.check_program → Lower.lower_program`；
- `compile_to_c`：`Codegen.emit_program (lower_source src)`。

CLI 入口 `compiler/bin/x.ml`（185 行）：`x version`、`x build <file.x> [-o out] [--emit-c file.c] [--emit-xir file.xir] [--cc ...] [--cflags ...]`、`x run <file.x> [-- args...]`、`x xir <file.x>`。

### 2.2 OCaml 模块依赖图（从源码 `Module.` 引用实测）

```text
ast ◄─ lexer ◄─ parser ◄─ stdlib_loader ─┐
ast ◄─ lower ──► xir                    ├─► driver ─► x
ast ◄─ interface_check ─────────────────┤
xir ◄─ codegen ──► {runtime_source, unicode_data} ─┘
```

（`x.ml` 另直接调用 `Driver`、`Codegen`、`Xir`、`Ast`。）

### 2.3 各模块职责与规模

| 模块 | 文件 | 行数 | 职责 | 是否需 stage1 重写 |
| --- | --- | ---: | --- | --- |
| 词法 | `lexer.ml` | 655 | Unicode 标识符、数字/字符串/字符字面量、字符串插值、`//` 与 `/* */` 注释、反引号原始字符串、换行布局 | 是（stage1 已实现 `stage1_token.x` + `stage1_lexer.x` + `stage1_layout.x`，自测全过） |
| 语法/AST | `parser.ml` / `ast.ml` | 1249 / 202 | 递归下降解析、类型表达式、模式、`when`、`try/catch/finally`、`import`/`module`/`export`、`interface`、`asm`/`naked` | 是（stage1 已实现 `stage1_ast.x` + `stage1_parser.x`，自测 32 正例 + 31 负例全过；`asm` 未建模） |
| 标准库加载 | `stdlib_loader.ml` | 375 | `X_STDLIB`/祖先目录查找；扁平与层级递归；唯一基础文件名；模块前缀；循环导入诊断 | 是（但不依赖平台） |
| 接口检查 | `interface_check.ml` | 279 | 接口重名/方法签名/`<I>Impl` 约定检查（保守兼容泛型/别名/`any`） | 是（小模块，可先做纯 X 版） |
| 降级 | `lower.ml` | 3456 | 名字解析、可变性、类型推断、模式匹配与循环降级、闭包捕获与装箱、异常显式传播、通道/并发、内联/裸汇编、495 条 `_runtime_*` builtin 元数表、标量槽位种类推断 | 是（最大头，按子阶段拆） |
| 中端 IR | `xir.ml` | 294 | 线性槽位指令（67 种 `instr`）、函数/记录/choice/程序元数据 | 是 |
| C23 后端 | `codegen.ml` | 1253 | CFG 活性分析、标量槽位专用 C 类型、类型化字段/列表/字符串指令、方法调度与元数据、内嵌运行时拼接 | 是 |
| 内嵌 C 运行时 | `runtime_source.ml` | 17889 | NaN-boxed 值、GC、字符串/列表/映射/记录/choice/元组/构建器/int64/迭代器/闭包/装箱/通道/任务组、FS/IO/OS/进程/时间/网络/同步/线程/FFI/汇编（Windows 与 POSIX 分支） | 是（stage0 侧用 X 重写 76 原语子集，其余由 stage1 生成器输出） |
| Unicode 数据 | `unicode_data.ml` | 5423 | Unicode 16.0.0 类别/大小写数据表（C 源） | 是（stage0 闭包改用纯 X `unicode_data16.x`） |
| CLI 驱动 | `bin/x.ml` | 185 | 命令行解析、调用 OCaml 编译器、启动 C 编译器与子进程 | 是（独立于语言核心，先薄封装） |

### 2.4 XIR 指令面（67 种，`xir.ml`）

按族划分：常量（`ConstInt/FloatBits/Bool/Char/String/Unit/None`）、移动/一元/二元、范围（`MakeRange`）、类型测试/转换（`IsType/AsType/ToStringValue`）、字符串（`ConcatString`）、容器（`MakeList/MakeMap/MakeTuple/IndexGet/IndexSet/TypedIndexGet/TypedIndexSet/TypedStringGet/TypedListLength`）、构建器（`TypedBuilder*`）、切片（`SliceGet`）、字段（`FieldGet/FieldSet/TypedFieldGet/TypedFieldSet/MemberGet/MemberSet`）、记录/choice/元组（`RecordNew/ChoiceNew/ChoiceTest/TupleGet`）、调用与闭包（`Call/CallClosure/MakeClosure`）、装箱（`BoxNew/BoxGet/BoxSet`）、通道（`ChannelNew/ChannelSend/ChannelReceive`）、builtin 与内联汇编（`Builtin/InlineAsm/MethodCall`）、迭代器（`IterNew/IterStep`）、全局（`GetGlobal/SetGlobal`）、控制流（`Jump/JumpIfFalse/JumpIfTrue/Return/Throw/SetThrow/ClearThrow/GetThrown/JumpIfThrow/Rethrow/Fail/Label/Nop`）。

stage1 重写时，`xir.ml` 的 `typetest`、`slice_start`、`slice_stop`、`scalar_kind`、`func`、`record_meta`、`variant_meta`、`choice_meta`、`program` 可直接映射为 X 的 `record`/`choice` 类型；`instr` 变为 `choice` 并配 `xir_dump`。

---

## 3. stage1 用 X 重写的模块地图与依赖顺序

### 3.1 模块地图（按建议实施顺序）

| 顺序 | stage1 模块（X 文件） | 对应 OCaml | 依赖的闭包模块 | 说明 |
| ---: | --- | --- | --- | --- |
| 1 | `compiler/stage1/src/stage1_token.x` + `stage1_lexer.x` + `stage1_layout.x` | `lexer.ml` | `errors`、`limits`、`unicode`、`unicode_data16`、`strings` | Token/位置类型、Unicode 标识符、数字/字符串/字符/插值、布局规则。**已完成**：`stage1_lexer.tokenize` 返回 `Result<[Stage1Token], Stage1LexError>`；`stage1_layout.apply_layout` 复刻 OCaml 布局（75 fixtures/84 边界差分 0 失配）；`lexer_selftest.x`/`layout_selftest.x` 通过 |
| 2 | `compiler/stage1/src/stage1_ast.x` | `ast.ml` | `errors`、`limits`、`strings` | **已完成**：`Stage1AstPos`/`Typ`（含联合/泛型/函数类型）/`Literal`/`Expr`/`Pattern`/`Stmt`/`Decl`/`Program` 与确定性 dump（1,161 行；`asm` 与 `[T; N]` 数组类型暂未建模/布局仍限制） |
| 3 | `compiler/stage1/src/stage1_parser.x` | `parser.ml` | `ast`、`lexer`、`errors`、`strings` | **已完成**：递归下降，内部调 `stage1_lexer`+`stage1_layout`，`stage1_parser_parse(source)` 返回 `Result<Stage1AstProgram, Stage1ParseError>`；`parser_selftest.x` 32 正例 + 31 负例通过，与 `lexer_parser` fixtures 的错误位置/关键字一致（2,149 行） |
| 4 | `compiler/stage1/src/stage1_stdlib_loader.x` | `stdlib_loader.ml` | `filesystem`、`path`、`os`、`errors`、`lists`、`maps`、`strings`、`stage1_ast`、`stage1_parser` | **已完成**：`stage1_stdlib_loader_load_imports(program) -> Stage1AstProgram`（另有 `_result` 包装）复刻 `X_STDLIB` 与祖先 `stdlib/` 查找、层级递归（≤16 层）、唯一基础文件名、循环/重名/别名/声明名/解析错误诊断、`fmodule` 标记与依赖声明拼接；`stdlib_loader_selftest.x`（临时 fixture 树 + 真实 `errors`/`limits` 模块）与 `stdlib_loader_module_smoke.x` 通过 |
| 5 | `compiler/stage1/src/stage1_interface_check.x` | `interface_check.ml` | `ast`、`errors`、`lists`、`maps` | **已完成**：接口声明一致性校验（重名/方法签名/`<I>Impl` 约定，保守兼容泛型/别名/`Self`/`any`；`stage1_interface_check_program` 返回 `Result<unit, Stage1InterfaceError>`，selftest 与模块冒烟通过） |
| 6 | `compiler/stage1/src/stage1_xir.x` | `xir.ml` | `errors`、`bytes`、`stage1_ast` | **已完成**：IR 类型（`Stage1XirTypetest`/`SliceStart`/`SliceStop`/`ScalarKind`/`Instr` 全部 67 个构造子及 payload 记录、`Func`/`RecordMeta`/`VariantMeta`/`ChoiceMeta`/`Program`）与 `stage1_xir_typetest_text`/`instr_text`/`dump_function`/`dump_program`；与 OCaml XIR 文本逐字节兼容（含 `%S` 转义、`%Ld`/`%Lx` 与 40 字节截断）；`xir_selftest.x` 与 `xir_module_smoke.x` 通过 |
| 7 | `compiler/stage1/src/stage1_lower.x` | `lower.ml` | `maps`、`math`、`stage1_ast`、`stage1_xir` | **已完成**：7,574 行，公开 `stage1_lower_lower_program(program) -> Stage1XirProgram` 与 `stage1_lower_lower_program_result`（`Stage1LowerError(message, line, column)`）；覆盖信息表/类型 id 与记录/choice 元数据、模块可见性与声明/局部重复检测、名字解析与可变性/常量赋值检查、基础类型检查与槽位类型推断、常量/全局初始化、槽位/标签分配、模式匹配与 `when`、循环与标签 break/continue、闭包捕获/装箱与匿名函数、默认/命名参数、记录/choice/元组/列表/map/索引/切片、方法调用与 builtin（495 条运行时元数表）、try/catch/finally 显式清理、concurrently/wait for any 与通道、标量槽位种类推断。与 OCaml `x xir` 在 9/9 `lower_codegen` 正例 fixture 上逐字节一致（`module_constants` 经加载真实 stdlib 后 12,054 行亦一致），另在 24 个语言/解析正例上逐字节一致；`lower_selftest.x`（15 个正例精确比较 + 24 项负例/指令检查）与 `lower_module_smoke.x` 通过。限制：stage1 AST 未建模内联/全局汇编，`global_asm` 恒为空，naked 函数按 OCaml 缺少 asm 诊断 |
| 8 | `compiler/stage1/src/stage1_runtime_c.x` + `stage1_codegen.x` | `codegen.ml` + `runtime_source.ml` + `unicode_data.ml` 的拼接 | `xir`、`bytes`、`stage1_runtime_c` | **已完成**：`stage1_runtime_c.x` 由 `tools/generate_runtime_c.py` 从两个 OCaml `{xc|...|xc}` 负载生成（810,221 / 253,520 字符，运行时负载按反引号拆为 73 段原始字符串）；`stage1_codegen.x`（2,685 行）实现 `stage1_codegen_emit_program`：类型/变体/choice 元数据、原型与闭包描述、init/functions/wrappers/main、全部 67 指令的标量 `ti/tf/tb/tc` 与装箱 `t` 槽位、XFrame GC 根、builtin 表达式、类型化字段缓存（复刻 OCaml Hashtbl 遍历顺序以对齐 `xrc_` 声明顺序）、活跃性死槽清零、全局/裸函数/内联汇编及运行时/Unicode 拼接。与 OCaml `Codegen.emit_program` 在 9/9 `lower_codegen` 正例 fixture 上 `--emit-c` 逐字节一致（`tools/codegen_diff.py`，并编译运行 stage1 生成 C，9/9 stdout 匹配 `.out`）；`codegen_selftest.x` 通过（手写 XIR 精确 C 期望 + parse→loader→interface→lower→codegen 流水线）。限制：stage1 AST/parser 已建模内联/裸函数/顶层 `asm`（2026-12-24），仍未建模 `[T; N]` 数组长度类型，相应代码生成分支仅由手写 XIR 覆盖；`stage1_driver`/`stage1_main` 见第 9 行 |
| 9 | `compiler/stage1/src/stage1_driver.x` 与 `stage1_main.x` | `driver.ml` + `bin/x.ml` | `errors`、`bytes`、`strings`、`filesystem`、`io`、`os`、`stage1_*` | **已完成**：`stage1_driver` 提供 `stage1_driver_compile_source` / `stage1_driver_emit_c_file` / `stage1_driver_lower_source`（parse→loader→interface→lower→codegen 全流水线，返回 `Result<_, Stage1DriverError>`；`Stage1DriverError(message, line, column)`），`stage1_driver_format_error` 复刻 `bin/x.ml` `report_error`（`file:line:col: error: msg` + 源行 + `^`，列按 UTF-8 字节裁剪；无位置错误输出 `file: error: msg`）；`stage1_main` 已镜像全部 stage0 CLI 与选项（含 `x test -outputdir`、顶层/内联/裸函数 `asm`、`fmt`、`-C`、两批 C 透传、`x vet -C`、`x test` 全部选项、Wave 1、`build`/`run`/`test` 含 `-c`/`-S`/`-n`/`-x`/`-v`/`-a`/`-I` 与 test `-failfast`/`-I`/`-skip`/`-shuffle`/`-short`/`-c`/`-o`/`-args`/`-exec`/`...` 包模式、`list` 含 `-m`/`--json`、`clean` 含 `--dry-run|-n` 与安全拒绝、`init`、`new`、`mod init|tidy`、`work init|use`、`bench`、`profile`、`vet`、`doc`、`env --json`、`check -I`/包模式）：`help [command]`/`<cmd> --help|-h`/无参数用法、`version [--short]`/`--version`/`-V`、全局 `-v/--verbose`、`-q/--quiet`、`--color=auto|always|never`、`env [NAME...]`（固定 9 项）、`check <file.x>... [--json|--message-format=json]`，并保留 `emit-c <file.x> [-o out.c]`、`xir <file.x> [-o out.xir]`（缺省写 stdout）；文件用 `filesystem.write_text` 读写，`emit-c`/`xir` 错误写 stderr 并 `os.exit(2)`；`driver_selftest.x`（含 `cli helpers`、`cli wave2 helpers`、`build/run/test helpers`）与 `driver_module_smoke.x` 通过。`tools/bootstrap_check.py` 实测通过（2026-12-24）：最近一次 stage1 C 17,907,527 字节、sha256 `485b4cbfe0d4c608...`、exe 5,080,576 字节，stage1/stage1' emit-c 逐字节一致（stage0 构建 64.37 s）；另用 stage1 可执行文件运行 `test/language/run.py` 8/8 通过、完整 `test/stdlib` **434/434 通过**（2026-12-24 最终 stage1 构建 exe 5,156,864 字节，约 60 分钟；此前曾为 431/434，3 项顶层 `asm` 支持后修复：`asmx_test`/`gosyswin_test`/`platform_research_fixes_test`）、`xfmt/run.py` 32/32 通过、fmt 差分 57/57 一致；CLI parity 全部一致（`version --short`、`help`、`env` 键、`check` 正负例人类/JSON 与缺文件），新增命令另做 stage0/stage1 差分抽检：`list`/`clean`/`init`/`new` 68 项（帮助文本、输出、退出码、文件树一致，行尾归一化；`clean` 安全拒绝覆盖 cwd/根/stdlib/符号链接）；`build`/`run` 旧有 69 项 + 扩展 123/123 项与 5 项编译错误/路径、7 项 test 包模式检查（`build` 新选项/模式/dry-run/JSON commands/`-x`/`-v`/多文件/`-I`；`run` 参数与错误；`test` 发现/filter/JSON/timeout/count/failfast/verbose/编译错误/包模式）；9 个 `lower_codegen` 正例 + 5 个 `test/language` 正例（共 14 个）emit-c 与 stage0 逐字节一致；stage1 自编译 stage1_main emit-c 与 stage0 逐字节一致；用 stage0 同配方编译该 C 得到 stage1'，stage1' 自编译 emit-c 与 stage1 逐字节一致，14 个样例 emit-c 与 stage0/stage1 一致，`mutability.x` 的 `xir` 三方一致（1,731 字节）。限制：stage1 已镜像全部 stage0 CLI 命令；`fmt` 对含 `asm`/`naked_asm` 的源码跳过解析校验与 `--ast-check`，独立 `xfmt` 由可执行文件名 stem 选择（无独立二进制目标），视觉差异见 stage1 README；stage1 已支持内联/顶层/裸函数 `asm`（`vet`/`doc` 已同步处理，见 stage1 README）；`bench`/`profile` 用单调时钟，成功运行毫秒数与 stage0 墙钟数值不同但格式/键/退出码/失败路径一致；`mod tidy` 的 stdlib 根解析与 frontend lowering 依赖 stage1 搜索根；`x run` 不继承 stdin、stdout/stderr 先捕获后回放，找不到 C 编译器时文本与 stage0 不同，临时文件命名不同；`x test` 编译超时固定 120 秒、非法 UTF-8 输出变为空串；`list -m` 做最近 `x.mod` 解析；`clean` 的 Symlink 判定依赖 `osx.lstat`，非普通文件/目录条目保守视为链接；`stage1 version` 文本为 `x 0.1.0 (stage1 X)`（与 stage0 的 OCaml 版本文本不同，`--short` 一致）；Windows 下诊断输出为 LF（stage0 OCaml 文本模式 stderr 为 CRLF） |

**依赖顺序（可执行的拓扑顺序）**：`lexer → ast → parser → stdlib_loader → interface_check → xir → lower → codegen → driver/main`。对应标准库闭包模块的内部顺序（由 `stage0_check.py` 计算的 DFS 后序）：

```text
errors → bytes → io → os → path → unicode_data16 → unicode → bigint → floattext → strings → format
→ limits → time → filesystem → lists → maps → parse → process → testing
```

该顺序是合法的依赖拓扑（每个模块出现在其依赖之后），可直接作为 stage1 编译/加载顺序与运行时自测顺序。

### 3.2 stage1 需要从 OCaml 版本保留的可直接翻译约定

- 错误位置格式：`<file>:<line>:<col>: error: <msg>` + 源码行 + `^` 指示（`bin/x.ml` `report_error`）；
- 标量类型基础名：`integer`、`float`、`boolean`、`character`、`string`、`unit`；
- 模块符号前缀：`<module>_`；模块常量 `<MODULE>_<CONST>`；`module.fn` 降级为 `module_fn`；
- 导入路径语法：简单名、`core.math`、`ext/net/http`、`"ext/http"`、`as` 别名；
- 布局规则：基于换行（末尾表达式规则、`{` 后同/换行、续行），与 `lexer.ml` 的 `layout` 严格一致；
- 字符串插值与 raw 字符串（反引号）、`//` 与 `/* */` 注释、字符字面量不跨行。

### 3.3 闭包原语清单（19 模块、76 种、82 调用点）

实测来自 `python -I compiler/tools/stage0_check.py`（扫描前先去注释/字符串；闭包结果 76/82，原始正则为 77/90，差异仅在 `errors.x` 与 `time.x` 的注释里提到原语名）：

| 类别 | 种类 | 调用点 | 说明 |
| --- | ---: | ---: | --- |
| 平台 ABI（`fs`/`io`/`os`/`process`/`time`） | 63 | 68 | `fs` 12/14、`io` 17/20、`os` 12/12、`process` 17/17、`time` 5/5 |
| 字节缓冲区（`bytes_*`） | 12 | 13 | `bytes_from_string` 2（`bytes.x`、`errors.x` 各 1），其余 11 个各 1 处（`bytes.x`） |
| panic（`_runtime_fail`） | 0 | 0 | WIP 基线改为纯 X `errors.panic`（闭包内 63 处调用：`strings` 18、`testing` 12、`lists` 11、`bigint` 8、`time` 4、`format` 3、`io` 3、`bytes` 2、`parse` 1、`floattext` 1；整个 stdlib 代码文本 465 处） |
| 并行度查询（`_runtime_thread_available_parallelism`） | 1 | 1 | `os.available_parallelism()` |
| **合计** | **76** | **82** | 与 `stage0_check.py` 阈值 `BUDGET_KINDS=76` / `BUDGET_CALLS=82` 一致 |

逐模块（kinds / calls；逐模块 kinds 求和为 79，因 `bytes_from_string`、`io_flush`、`io_write` 被两个模块共享而比唯一原语数 76 多 3）：

| 模块 | 文件 | 行数 | kinds | calls | 原语 |
| --- | --- | ---: | ---: | ---: | --- |
| `bytes` | `stdlib/core/data/bytes.x` | 868 | 12 | 12 | 12 个 `bytes_*`（单一 `bytes_at` 边界；其他模块经 `bytes.at`/`bytes.length` 调用纯 X 包装） |
| `errors` | `stdlib/core/lang/errors.x` | 275 | 3 | 4 | `io_flush`×2、`io_write`×1、`bytes_from_string`×1（纯 X `errors.panic` 的 stderr/退出边界） |
| `filesystem` | `stdlib/platform/fs/filesystem.x` | 548 | 17 | 19 | `fs_*` 11（`fs_temp_directory` 在 `os.x`）+ `io_seek/tell/eof/error/clear_error/ungetc` + `fs_write_all`×3 |
| `io` | `stdlib/platform/io/io.x` | 545 | 11 | 11 | `io_stdin/stdout/stderr/read/write/flush/close/is_closed/read_line` + `io_from_fd`、`io_fd` |
| `os` | `stdlib/platform/os/os.x` | 138 | 14 | 14 | `os_*` 12 + `fs_temp_directory` + `thread_available_parallelism` |
| `process` | `stdlib/platform/process/process.x` | 364 | 17 | 17 | `process_run`、`process_shell` + 15 个原始句柄边界适配器（`process_raw_*`，见下方说明） |
| `time` | `stdlib/platform/time/time.x` | 1,672 | 5 | 5 | 单一时间边界：`time_monotonic_ns`、`wall_ns`、`sleep_ns`、`local_parts`、`utc_parts` |
| `bigint`、`floattext`、`format`、`limits`、`lists`、`maps`、`parse`、`path`、`strings`、`testing`、`unicode`、`unicode_data16` | 见运行时文档 §1.1 | 1269/580/65/126/954/246/118/770/1400/98/449/249 | 0 | 0 | 零原语（panic 走纯 X `errors.panic`） |
| **合计** | | **10,734** | **76**（唯一种类） | **82** | |

完整的 76 个原语名（按用途）：

- **`bytes_*`（12）**：`_runtime_bytes_new`、`_runtime_bytes_from_string`、`_runtime_bytes_to_string`、`_runtime_bytes_length`、`_runtime_bytes_copy`、`_runtime_bytes_get`、`_runtime_bytes_set`、`_runtime_bytes_append_byte`、`_runtime_bytes_append_bytes`、`_runtime_bytes_append_string`、`_runtime_bytes_slice`、`_runtime_bytes_clear`。
- **`fs_*`（12）**：`_runtime_fs_open`、`_runtime_fs_read_all`、`_runtime_fs_write_all`、`_runtime_fs_exists`、`_runtime_fs_metadata`、`_runtime_fs_list_directory`、`_runtime_fs_create_directory`、`_runtime_fs_create_directories`、`_runtime_fs_remove_file`、`_runtime_fs_remove_directory`、`_runtime_fs_rename`、`_runtime_fs_temp_directory`。
- **`io_*`（17）**：`_runtime_io_stdin`、`_runtime_io_stdout`、`_runtime_io_stderr`、`_runtime_io_read`、`_runtime_io_write`、`_runtime_io_flush`、`_runtime_io_close`、`_runtime_io_is_closed`、`_runtime_io_read_line`、`_runtime_io_seek`、`_runtime_io_tell`、`_runtime_io_eof`、`_runtime_io_error`、`_runtime_io_clear_error`、`_runtime_io_ungetc`、`_runtime_io_from_fd`、`_runtime_io_fd`。
- **`os_*`（12）**：`_runtime_os_program_name`、`_runtime_os_arguments`、`_runtime_os_environment`、`_runtime_os_set_environment`、`_runtime_os_remove_environment`、`_runtime_os_current_directory`、`_runtime_os_change_directory`、`_runtime_os_home_directory`、`_runtime_os_executable_path`、`_runtime_os_process_id`、`_runtime_os_platform_info`、`_runtime_os_exit`。
- **`process_*`（17）**：`_runtime_process_run`、`_runtime_process_shell`、`_runtime_process_spawn`、`_runtime_process_spawn_ex`、`_runtime_process_id`、`_runtime_process_read_stdout`、`_runtime_process_read_stderr`、`_runtime_process_write_stdin`、`_runtime_process_close_stdin`、`_runtime_process_wait`、`_runtime_process_try_wait`、`_runtime_process_kill`、`_runtime_process_kill_tree`、`_runtime_process_group_leader`、`_runtime_process_signal_group`、`_runtime_process_setpgid`、`_runtime_process_destroy`。
- **`time_*`（5）**：`_runtime_time_monotonic_ns`、`_runtime_time_wall_ns`、`_runtime_time_sleep_ns`、`_runtime_time_local_parts`、`_runtime_time_utc_parts`。
- **其他（1）**：`_runtime_thread_available_parallelism`（`_runtime_fail` 已不在闭包中）。

> **关于 `process_raw_*` 与新增边界的核对（2026-12-27）**：`process.x` 的 15 个 `process_raw_*` 适配器（`process_raw_spawn/spawn_ex/pid/read_stdout/read_stderr/write_stdin/close_stdin/wait/try_wait/kill/kill_tree/group_leader/signal_group/setpgid/destroy`）在仓库内**当前没有调用方**（`grep` 仅在 `process.x` 自身命中；注释称供 “pure-X XIR interpreter” 使用，但该解释器尚未出现在仓库中）；`io_from_fd`/`io_fd` 已被 `netext.x`、`netconn.x`、`netfile.x`、`netraw.x`、`netunix.x` 调用（`netext.x` 在基线直接调 `_runtime_io_*`，WIP 集中到 `io.x`），`time_utc_parts` 已被 `golog.x`、`tls.x` 调用（若保留则必须留在闭包）。它们是否保留由 Round 3 决定：保留则维持 76/82 实测最小集兼容；若删除 15 个 `process_raw_*`，闭包将降到 61 种 / 67 调用点，需要同步更新本表与 `stage0_check.py` 阈值。

### 3.4 闭包与阈值规则

- **默认预算**：`kinds <= 76` 且 `calls <= 82`（`stage0_check.py` 常量 `BUDGET_KINDS`/`BUDGET_CALLS`）。超出时默认 **FAIL** 并退出非 0；仅当传入 `--allow-budget-change` 时降级为 **WARN**（仍足以退出 0）。
- **2026-12-27 预算变更记录（59/176 → 76/82）**：按用户拍板“按实测最小集更新文档与 check 脚本”：① `_runtime_fail` 由纯 X `errors.panic` 取代（fail 1/62 → 0/0，`errors.panic` 探针实测 stderr 输出 `X runtime error: <message>` 且 exit 1）；② `bytes.x` 把 40 处 `_runtime_bytes_get` 收敛为单一 `bytes_at`，其他模块改调 `bytes.at`/`bytes.length`（bytes 调用 64 → 13）；③ `io.x` 新增 `io_from_fd`/`io_fd` 边界（io 15/15 → 17/20）；④ `time.x` 新增 `time_utc_parts` 并把 5 个原语收敛为单一边界（time 4/6 → 5/5）；⑤ `process.x` 新增 15 个 `process_raw_*` 原始句柄适配器（process 2/2 → 17/17）。合计平台 ABI 45/49 → 63/68，总数 59/176 → 76/82。
- **变更流程**：若要增加闭包原语（新模块依赖或新 `_runtime_*` 调用），必须同时：① 在 `doc/x-standard-library-design.md` §8.5 更新统计与理由；② 在 `doc/x-bootstrap-plan.md` §3.3 更新逐项表；③ 同步 `compiler/tools/stage0_check.py` 的 `BUDGET_KINDS`/`BUDGET_CALLS`；④ 运行 `--smoke` 全绿。任何不更新预算常量的闭包增长会被脚本拦截。
- **禁止系列（必须恒为 0）**：`_runtime_math_`、`_runtime_binary_`、`_runtime_bits_`、`_runtime_unicode_`、`_runtime_format_`、`_runtime_parse_float`。脚本对整个 `stdlib/` 的**代码文本**（剥离注释与字符串）扫描，任何命中都是 **FAIL**（`--allow-budget-change` 也不能豁免）。当前全部为 0；差分测试文件（`test/stdlib/*_diff_test.x`）以这些旧原语为参考 oracle，不在 `stdlib/` 扫描范围。

### 3.5 全库原语规模对照（为什么闭包足够小）

| 层 | 文件数 | 代码原语种类 | 代码调用点 | 说明 |
| --- | ---: | ---: | ---: | --- |
| `core/` | 92 | 18 | 25 | 12 个 `bytes_*` + `io_flush/io_write` + `_runtime_backtrace_capture`、`_runtime_gc_stats` 等 |
| `platform/` | 54 | 221 | 320 | FS/IO/OS/进程/时间/同步/网络/FFI/syscall |
| `ext/` | 311 | 166 | 347 | FFI、arch、crypto、网络兼容层等，自举不需要 |
| **全库** | **457** | **378** | **692** | 原始正则（含注释/字符串）= 385 / 725 |

全库原语主要集中在 `_runtime_linux_iouring_enter`（84）、`_runtime_gc_stats`（15）、`_runtime_cpu_feature_detected`（14）、`_runtime_linux_iouring_register`（13）、`_runtime_x86_cpuid`（12）、`_runtime_native_ffi_lookup`（9）、`_runtime_native_ffi_call1`/`_runtime_process_destroy`/`_runtime_sync_destroy`（各 7）等；`_runtime_fail` 在 stdlib 代码文本中仅剩 2 处注释（`errors.x`、`panicx.x`），代码调用为 0；panic 改用纯 X `errors.panic`（465 处）。这些大多在 `ext/`，不影响自举。

---

## 4. 每类原语的 X stage0 运行时核心落地方案

详细逐项规格见 `doc/x-stage0-runtime-core.md`（含 ABI 签名与结果形状约定、错误码映射、所有权/GC 约定、76 原语表）。本节给出实现策略与对照。

### 4.1 字节缓冲区（12 个 `bytes_*`，13 调用点）

**当前状态**：`compiler/stage0_runtime/stage0_bytes.x` 已提供纯 X 原型——`Stage0ByteBuf` 用 `[integer]` 列表作后备存储，实现 12 个语义（`get` 越界抛 `throw`、`to_string` 返回 `(ok, text)`、`new(capacity)` 校验上限 1 GiB），不调用任何 `_runtime_bytes_*`，也不依赖编译器内建 `Bytes` 类型。

**最终方案**：

- 用 stage0 自己的分配器（bump/arena 或标记-清除 GC；不移动）分配连续字节缓冲；记录 `data`、`length`、`capacity`，容量翻倍增长（初始容量 16/64），上限 1 GiB；
- `slice` 复制产出新缓冲；`append_bytes` 支持自追加（先复制源范围或临时缓冲）；`from_string`/`to_string` 做 UTF-8 校验（与当前 C 运行时一致，无效 UTF-8 返回错误）；
- 越界/非法容量走不可捕获的 panic（`_runtime_fail` 语义，见 §4.3），不是可 `catch` 的 `throw`；
- 与 C 运行时做差分测试（12 项原语 + 边界）。
- 对照：Go `[]byte`/`append`；Zig `std.ArrayList(u8)`；Rust `Vec<u8>`/`RawVec`；C 运行时自建可变字节缓冲。

### 4.2 平台 ABI（63 个：`fs_*` 12、`io_*` 17、`os_*` 12、`process_*` 17、`time_*` 5；68 调用点）

**当前状态**：`compiler/stage0_runtime/stage0_platform.x` 通过**薄 FFI 桥接**（`_runtime_ffi_load/lookup/call0..2`、`_runtime_mem_*`、`_runtime_bytes_get`）在 Windows x64 上实现了 45 个旧平台函数（time 4、fs 12、io 15、os 12、process 2）与 1 个并行度辅助函数，POSIX 分支已写但未在 Windows 本机运行；桥接原语不属于 76 闭包，**必须在最终阶段移除**。WIP 基线新增的 18 个平台原语（`io_from_fd`、`io_fd`、15 个 `process_*` 原始句柄原语、`time_utc_parts`）尚未在原型中实现（58/76）。

**分层落地方案**（对应 `doc/x-stage0-runtime-core.md` 阶段 1–4）：

1. **句柄表**：统一 `handle -> { kind, owned, closed, OS 原始 handle/fd }`；标准流固定 1/2/3 非拥有；Windows 启动时 `_setmode(_O_BINARY)`；关闭后操作返回 status 11（closed）。
2. **Windows x64（本机优先）**：先以薄 Win32/ntdll FFI（`kernel32`/`ucrtbase` 导出，之后可选解析 ntdll SSN 生成 `naked_asm` 存根）。`CreateProcessW` + 管道 + 读线程（避免大输出死锁）+ `WaitForSingleObject`；`QueryPerformanceCounter`/`GetSystemTimePreciseAsFileTime` 替换原型里的 `GetTickCount64` 与 `Sleep` 细节；路径 UTF-8 ↔ UTF-16 转换（`MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS)` / `_wfopen` 等）。
3. **Linux x86-64**：`naked function` + `naked_asm` 直接 `syscall`（RAX 号、RDI/RSI/RDX/R10/R8/R9 参数、RCX/R11 破坏；常用号：`read 0`、`write 1`、`close 3`、`lseek 8`、`nanosleep 35`、`getpid 39`、`unlink 87`、`mkdir 83`、`rmdir 84`、`rename 82`、`getcwd 79`、`chdir 80`、`openat 257`、`newfstatat 262`、`getdents64 217`、`clock_gettime 228`、`exit_group 231`、`pipe2 293`、`fork 57`、`execve 59`、`wait4 61`、`dup2 33`、`sched_getaffinity 204` 等）。
4. **Linux AArch64**：`svc #0`（X8 号、X0..X5 参数、负值 `-errno`）；注意 AArch64 无 `getcwd` 系统调用（经 `/proc/self/cwd` 或 `readlinkat` 处理）。
5. **错误模型**：每个 OS 原语立即捕获 `errno`/Win32 DWORD 映射为统一 status，并保留原始码（当前 `Error` 暂未携带 code，后续扩展）；`invalid_input`/`permission_denied`/`already_exists`/`out_of_range`/`interrupted`/`unsupported` 等。
6. **进程**：`process_run` 无 shell（argv 引用、cwd、stdin 全量写入、stdout/stderr 读线程收集、非零退出码/信号 kind）；`process_shell` 显式 shell；`process_spawn/_ex`（flags 位 0/1/2 管道、位 3 独立进程组/job）、`process_id`、`process_read_stdout/stderr`、`process_write_stdin/close_stdin`、`process_wait/try_wait`、`process_kill/kill_tree`、`process_group_leader`、`process_signal_group`、`process_setpgid`、`process_destroy` 为原始句柄原语（C 运行时已实现，原型待补）；POSIX 分支 `fork/execvp/pipe/dup2/waitpid`，Windows `CreateProcessW`。
7. **本地时间**：`localtime_r` + `tm_gmtoff`（Windows `GetTimeZoneInformation`），不依赖 `LC_*`；返回 `offset_seconds`；时区数据能力后续规划。
8. **`thread_available_parallelism`**：`GetActiveProcessorCount` / `sysconf(_SC_NPROCESSORS_ONLN)` 或 `sched_getaffinity`；只回报可用 CPU 数，阶段 0 单线程运行时不使用它做调度。

**对照**：

| 生态 | 对应组件 | X stage0 对应 |
| --- | --- | --- |
| Go `runtime` + asm | 按 GOOS/GOARCH 的 `runtime/sys_*.s`、`internal/syscall/unix`、`syscall` 包、`runtime.NumCPU` | 45 平台原语 ≈ Go syscall 汇编存根；`thread_available_parallelism` ≈ `runtime.NumCPU`/`sched_getaffinity` |
| Zig `compiler_rt` + `std.posix` | `std.posix`/`std.os.linux`/`std.os.windows`（直接 syscall/`kernel32`）、`std.time` | `stage0_platform` ≈ `std.posix`/`std.os.windows` 薄封装；`naked_asm` syscall ≈ `std.os.linux` raw syscall 包装 |
| Rust `compiler_builtins` + `std::sys` | `std::sys::pal::{unix,windows}`、`std::fs/io/env/time/process`、`available_parallelism` | 45 平台原语 ≈ `std::sys::pal`；先 FFI/libc 后 raw syscall 的演进与 Rust std 默认经 libc 的路径一致 |
| C `libc` + `libgcc` | `stdio`、`stat/opendir/mkdir/rename/getenv/setenv`、`time/clock_gettime/nanosleep`、`fork/execvp/waitpid` | 当前 `runtime_source.ml` 是 C23 薄包 libc/Win32；stage0 最终等价于从“依赖 libc 的 C 运行时”过渡到“自带 syscall 层的 musl/bare-metal 风格运行时” |

### 4.3 panic（`_runtime_fail`：闭包内 0 调用点；纯 X `errors.panic`）与并行度查询（1 个）

- **`_runtime_fail(msg)`**：不可 `catch` 的致命错误；语义为 `fflush(stdout)` 后向 stderr 写 `X runtime error: <msg>\n` 并 `exit(1)`（与当前 `x_panic` 一致）。WIP 基线已让整个 stdlib 不再引用 `_runtime_fail`，改由 `stdlib/core/lang/errors.x` 的纯 X `errors_panic(message)` 承担：`_runtime_io_flush(2)`（刷新 stdout）→ `_runtime_bytes_from_string("X runtime error: " + message + "\n")` → `_runtime_io_write(3, data)` → `_runtime_io_flush(3)` → `exit_program(1)`（闭包内 63 处调用；探针实测 stderr 输出 `X runtime error: probe message` 且 exit 1）。因此 panic 在闭包中不再占用独立原语，只通过已有的 io/bytes 边界实现；`stage0_bytes` 原型的 `throw` 只是原型模拟，最终须换为不可捕获 panic。
- **`_runtime_thread_available_parallelism()`**：返回 `>= 1` 的 CPU 数（见 §4.2 第 8 项）；在阶段 0 单线程运行时中固定返回 1 也是合法实现，但建议按 OS 真实查询以与当前 C 运行时行为一致。

### 4.4 必须为 0 的高层原语系列与保留在 stage0 C 运行时中的部分

- **必须为 0（整个 stdlib 源码）**：`_runtime_math_*`、`_runtime_binary_*`、`_runtime_bits_*`、`_runtime_unicode_*`、`_runtime_format_*`、`_runtime_parse_float*`。它们已由纯 X 实现替代：`math.x`、`bits.x`、`binary.x`、`unicode.x`/`unicode_data16.x`、`format.x`/`floattext.x`、`parse.x`；差分测试（`math_*_diff_test.x`、`bits_diff_test.x`、`floattext_diff_test.x`、`unicode_diff_test.x` 等）仍把它们当参考 oracle，不纳入 `stdlib/` 代码扫描。
- **闭包外的原语**（C 运行时仍保留，对 stage0 编译器源码禁用）：`_runtime_ffi_*`、`_runtime_mem_*`、`_runtime_sync_*`、`_runtime_thread_spawn/join/...`、`_runtime_gc_*`、`_runtime_profile_*`、`_runtime_net_*`、`_runtime_socket_*`、`_runtime_linux_*`、`_runtime_x86_*`、`_runtime_posix_*`、`_runtime_win_*`、`_runtime_fenv_*`、`_runtime_builder_*` 等——它们是当前 stage0 C 运行时为全标准库（尤其 `ext/` 的 311 个模块）提供的，stage1 编译器源码**不得**依赖（闭包统计会自动发现任何引入）。
- **桥接原语**：`stage0_platform.x` 原型暂用的 `_runtime_ffi_load/lookup/call*`、`_runtime_mem_*`、`_runtime_bytes_get` 必须在 stage0 最终运行时中移除；阶段 2–4 收口时 `stage0_check.py` 之外也应加一项扫描（见 §8 建议）。
- **闭包外原语**：WIP 基线新增的 `_runtime_native_ffi_call9/10/12/15/18`、`_runtime_native_ffi_last_r2`、`_runtime_native_mem_write_u32` 仅出现在 `ext/system/gowinffi.x`、`platform/os/winffi.x`，不在闭包中，不违反此规则。

### 4.5 运行时核心与 stage1 代码生成的关系

- stage1 的 `codegen.x` 生成的 C 程序必须包含 stage0 运行时核心的 C 文本（或调用 stage0 运行时核心模块）。为了 stage1 自举，运行时核心应以 **X 模块 + 固定 C 模板** 的混合形式存在：
  - 值表示/GC/对象头/字符串/列表/映射/记录/choice/元组/闭包/装箱/异常/通道/任务组等语言级运行时（`runtime_source.ml` 的大部分）继续由 C 运行时模板提供（它不依赖 76 原语，且是 stage1 生成代码的运行基础）；
  - 76 原语中的字节缓冲区与平台 ABI 由 stage0 运行时核心（`compiler/stage0_runtime/` 的最终形态）以 X + 薄 asm/FFI 实现，并在生成 C 时作为可替换的支撑层；
  - `unicode_data.ml` 的表不再进入 stage0 闭包（改用纯 X `unicode_data16.x`），但当前 C 运行时保留它以支持全标准库。
- 最终自举判定以 `--emit-c` 字节一致与行为一致为准（§5）。

---

## 5. Bootstrap 配方（编译阶段与 fixed-point）

### 5.1 三个阶段

```text
Stage 0 (种子):  OCaml 编译器 x.exe  ──编译──►  stage1 (X 编译器源码)
Stage 1 (自举):  stage1             ──编译──►  stage1' (用 X 编译器编译自己)
Stage 2 (校验):  stage1'            ──编译──►  stage1'' (可选，用于三方比对)
```

具体流程（在仓库根目录，使用临时目录；已由 `compiler/stage1/tools/bootstrap_check.py` 自动化）：

```bash
# 一键验证（仅标准库、临时目录、每子进程默认 1800 s 超时）
python -I compiler/stage1/tools/bootstrap_check.py

# 脚本等价步骤（stage1 入口为 stage1_main.x；stage1 CLI 只提供 emit-c/xir/version）
X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe build \
    compiler/stage1/src/stage1_main.x \
    --emit-c <tmp>/stage1_by_stage0.c -o <tmp>/stage1_by_stage0.exe

X_STDLIB=compiler/stage1/src <tmp>/stage1_by_stage0.exe emit-c \
    compiler/stage1/src/stage1_main.x -o <tmp>/stage1_by_stage1.c
# 按 stage0 同样的 C 编译器配方（-std=c23 -O3 -ffp-contract=off + 平台链接库；Windows 默认 zig cc）
<cc> -std=c23 -O3 -ffp-contract=off <tmp>/stage1_by_stage1.c \
    -o <tmp>/stage1_by_stage1.exe <libs>

X_STDLIB=compiler/stage1/src <tmp>/stage1_by_stage1.exe emit-c \
    compiler/stage1/src/stage1_main.x -o <tmp>/stage1_by_stage1_again.c

# fixed-point 比对：stage0 / stage1 / stage1' 对 stage1_main.x 的 emit-c 字节一致
cmp <tmp>/stage1_by_stage0.c <tmp>/stage1_by_stage1.c
cmp <tmp>/stage1_by_stage1.c <tmp>/stage1_by_stage1_again.c
```

**当前状态（2026-12-24）**：`python -I compiler/stage1/tools/bootstrap_check.py` 已在仓库根目录实测通过（退出码 0）：最近一次 stage1 C 18,074,426 字节、sha256 `6150c846bb14980e...`、exe 5,156,864 字节，stage1/stage1' emit-c 逐字节一致（stage0 构建 70.04 s；stage1 自编译 `emit-c` 7.92 s、编译该 C 66.83 s 得 stage1'、stage1' 再自编译 7.91 s 同一 sha256）；stage1 运行 `test/language` 8/8、完整 `test/stdlib` **434/434 通过**（最终 stage1 构建 exe 5,156,864 字节，约 60 分钟；此前 431/434 的 3 项顶层 `asm` 限制已修复，3 项 emit-c 与 stage0 逐字节一致）与 `xfmt/run.py` 32/32 通过；step 1b CLI parity 全部通过（`version --short`、`help`/无参数/命令帮助主题、`env` 9 个键、`check` 正例静默与 JSON 字节一致、`check` 负例人类诊断 2:11 与 JSON 字节一致、缺文件人类/JSON 退出 2）；9 个 `lower_codegen` 正例与 5 个 `test/language` 正例（共 14 个）的 stage1 `emit-c` 与 stage0 `build --emit-c` 逐字节一致；stage1 自编译 `stage1_main.x` 的 `emit-c` 与 stage0 输出逐字节一致；编译该 C 得到 stage1'，其 `version` 输出 `x 0.1.0 (stage1 X)`，自编译 `emit-c` 与 stage1 输出逐字节一致（同一 sha256），14 个样例的 `emit-c` 与 stage0/stage1 一致，`mutability.x` 的 `xir` 输出在 stage0/stage1/stage1' 逐字节一致（1,731 字节）。§5.2 第 3/4 项：stage1 已实际运行 `test/language/run.py` 8/8 与完整 `test/stdlib` **434/434 通过**（最终 stage1 构建，2026-12-24）；`X_BIN=<stage1.exe> python -I compiler/tools/stage0_check.py --smoke` 已通过（退出码 0，`RESULT: PASS`，含 `core_test` 与 language 8/8、emit-c 确定性 2 fixtures 一致）；stage1 的 `version` 文本与 stage0 不同（不含 OCaml 版本），Windows 下 `format_error`/CLI 诊断输出为 LF（stage0 OCaml 文本模式 stderr 为 CRLF）；stage0 侧 2026-12-24 已实现 Wave 1–4 全部 CLI 命令（见 `doc/x-toolchain-coverage.md`），stage1 已镜像全部 stage0 CLI 命令与选项（含 `x test -outputdir`、顶层/内联/裸函数汇编、`fmt`、`-C`、两批 C 透传、`x vet -C`、`vet`/`doc`、`mod`/`work`/`bench`/`profile`、`env --json`、`clean -n`、`check -I`/包模式、`x test` 全部选项）。

**WIP 基线状态（2026-12-27，`legion/wip-baseline`）**：`python -I compiler/stage1/tools/bootstrap_check.py` 当前在 step 1 失败：`compiler/stage1/src/stage1_main.x: error: native backend: call to undefined function __xrt_br_process_kill_tree`。原因：WIP `compiler/bin/x.ml` 把 `native = ref true` 设为 `x build` 默认后端（`--legacy-c` 可切回 C23 后端），而 `compiler/lib/native_runtime.x` 只提供 95 个 `__xrt_br_*` 桥、缺闭包 76 原语中的 39 个（`io_*` 全 17 个、`fs_open`/`fs_list_directory`/`fs_rename`、`os_arguments/change_directory/current_directory/executable_path/exit/home_directory/program_name`、`process_run/shell/kill_tree/group_leader/signal_group/setpgid`、`time_*` 全 5 个、`thread_available_parallelism`），因此默认 `x build`（包括 `--emit-c ... -o exe` 分支）在 native 后端报未定义函数（例如导入 `errors` 的最小程序即报 `__xrt_br_io_flush`）。绕行：`x build --legacy-c` 可走回 C23 后端（已实测 `X_STDLIB=compiler/stage1/src x build --legacy-c compiler/stage1/src/stage1_main.x --emit-c ...` 成功产出 18,207,155 字节 C；`x run` 仍走 C23 后端）。此外 `compiler/stage1/src/stage1_runtime_c.x` 尚未用 `compiler/stage1/tools/generate_runtime_c.py` 从新 `runtime_source.ml`（+6,492 字节负载：`ffi_call9/10/12/15/18`、`ffi_last_r2`、`mem_write_u32`）重新生成，stage1 侧内置运行时/`codegen_selftest.x` 的负载长度与哈希断言（810,221 字符 / djb2 1410984061）已过期；`stage1_lower.x` 的 builtin 元数表也未列 `_runtime_native_ffi_call9/10/12/15/18`、`_runtime_native_ffi_last_r2`、`_runtime_native_mem_write_u32`（stage1 自身编译 stage1 不受影响，但 stage1 编译引用这些原语的 ext 模块会少元数）。修复默认后端桥接或让 `bootstrap_check.py`/`x build --emit-c` 组合走 C 后端后，再复核 fixed-point。

### 5.2 判定标准

1. **emit-c 字节一致**：`stage1_by_stage1.c` 与 `stage1_by_stage2.c` 字节完全相同（`sha256` 相等）；
2. **XIR 文本一致**：`--emit-xir` 对同一输入（`test/language/*_test.x` 与 `compiler/tests/` fixtures）输出字节一致；
3. **行为一致**：stage1 与 stage1' 编译并运行 `test/language/run.py` 全部 8 项、`test/stdlib/core_test.x` 输出一致、退出码 0；`test/stdlib/` 434 项（或 stage0 闭包相关子集）一致；
4. **自举编译器本身通过**：`stage0_check.py --smoke` 在 stage1/stage1' 产出的编译器上同样通过（用 `X_BIN=<stage1>` 重新运行 `test/language/run.py` 与 `core_test`）。

### 5.3 失败回退（fail-safe）

- **阶段 1 失败**（stage0 无法编译 stage1）：回退到最近一次可编译的 stage1 检查点；不得修改 stage0 闭包预算或引入禁止原语来“绕过”；问题记录在 §6 的缺口清单。
- **阶段 2 失败**（stage1 无法编译 stage1）：缩小为子集（例如仅 lexer+parser 或仅 `--emit-c`），以 `--emit-xir` 与 OCaml 版本逐项 diff 定位；stage1 必须仍能被 stage0 编译并运行现有测试。
- **fixed-point 不一致**：保存两份 C 文本的 diff 与生成它们的编译器 `--version`/`sha256`；优先判定是生成器不确定（哈希表/映射遍历顺序）还是语义差异（类型化指令推断顺序、元数据顺序、错误消息）；修复后重跑 §5.1。
- **回退原则**：任何阶段失败时，仓库默认分支保持 `compiler/lib` OCaml 编译器可 `dune build` 且 `python -I compiler/tools/stage0_check.py --smoke` 退出 0；stage1 源文件可以存在但不得让 `dune build` 或现有测试失败。

### 5.4 确定性要点（保证 fixed-point）

- 生成器中的所有遍历必须按稳定顺序：函数声明顺序、全局按声明顺序、记录/choice id 按首次出现顺序；哈希表仅用于查重，输出前按排序键遍历；
- 浮点常量按位（`ConstFloatBits`）输出；字符串转义规则固定；
- 错误诊断包含确定性位置（行:列）与消息文本；
- 运行时 C 模板与 Unicode 表按固定字节拼接（当前 `codegen.emit_program` 已如此）；
- `--emit-c` 不写依赖当前时间/路径/环境变量的内容（`x.exe` 当前在两次生成中已验证字节一致）。

---

## 6. 当前缺口（诚实清单）

### 6.1 编译器级测试

- `compiler/tests/` 已有四个子套件：`export_visibility`（13 项，`export` 模块私有/公开与 legacy 自动公开）、`interface`（17 项接口检查，纯临时目录 fixtures）、`lexer_parser`（67 个 `.x` fixtures，620 行，65 项通过）、`lower_codegen`（26 个 fixtures，351 行，40 项通过；含 9 正例 + 14 负例 + 循环导入 + emit-c 确定性 + emit-xir 断言）；统一入口 `compiler/tests/run_all.py`（135/135 通过，支持 `--suite`/`--json`/`--x-bin`/`--retries`）与总入口 `compiler/tools/stage0_verify.py`（分层输出 PASS/FAIL/SKIP）。`stage0_check.py` 会报告其存在性与 runner。
- 仍缺：C 运行时级单元测试（GC 压力、线程安全、字符串/映射边界、格式化/解析差分）；`--emit-xir` 与 OCaml 版本历史兼容性基线；负例诊断的精确文本锁定（目前只断言关键字）。
- 测试基建：`test/language/run.py` 仅 5 正例 + 3 负例（覆盖闭包、并发、控制流、异常、运行时原语）；`test/stdlib/` 434 个文件全部由 `x.exe run` 编译执行；`verify_all.py` 已提供并行/超时运行器，但缺少“仅前端（emit-c）快速模式”的子集。

### 6.2 语言与语义收敛

- 匿名函数与函数值尚不支持默认参数值；
- 记录方法尚不能作为一等函数值引用；
- `interface` 声明目前仅做保守一致性检查（`<I>Impl` 约定），没有 `record ... implements ...` 语法与完整静态分派；
- 静态泛型仍以运行时动态类型为主（`<T>` 元数在 lower 中擦除/实例化有限）；
- 扁平模块加载器已强制执行 `export` 可见性与模块私有符号（`export_visibility` 13/13，兼容无 `export` 旧模块）；
- 任务取消、CPU 级并行（无 GIL）、`thread.spawn`/`join` 句柄 API、抢占式调度尚未实现；
- 标准库层面仍有 `collections` 自定义比较器、`sort.SearchResult<T>`、`bigint` checked 解析/零除数契约、`regex` 编译缓存与错误定位、`process` 异步句柄、`signal` 异步回调、HTTP/2 多路复用等（见 `doc/x-standard-library-design.md` §9）。
- stage1 语言面必须先覆盖：记录/choice/`when`（含带字段构造器与守卫）、闭包/函数值、异常（`try/catch/finally/throw` 显式传播）、列表/映射/元组/区间、字符串插值与 raw 字符串、`for/while/loop` 标签、`Result`/`Option`、简单的可变装箱；这些是闭包模块实际使用的全部构造（`test/language/` 的 5 个正例文件是当前可执行的最小覆盖基线）。

### 6.3 编译器与运行时性能

- 编译耗时（`compile_time.py --repeats 1` 实测）：`hello` emit-c 约 55 ms、`x run` 约 1.35 s；`core_test` emit-c 约 425 ms、`x run` 约 5.38 s；`api_extensions_test` emit-c 约 739 ms、`x run` 约 9.34 s；`closures_test` emit-c 约 57 ms、`x run` 约 1.56 s。每次 `--emit-c` 生成的 C 都含完整内嵌运行时与 Unicode 表：`hello` 为 1,065,506 字节（运行时 810,221 字节，约占 76%；Unicode 表 253,520 字节，约占 24%），前端重复拼接是主要固定成本。
- `x run` 的双次编译开销（OCaml→C + `zig cc -O3`）主导了编译时间；stage1 需要 `--emit-c` 快速路径 + 增量/缓存编译，且运行时模板应支持按需裁剪（stage0 闭包无需 Unicode C 表，可缩到纯 X `unicode_data16.x`）。
- 运行性能：CLBG 已于 2026-12-23 完成 **X 全部 10 项 + C/Zig 对照全部 10 项**的标准输入完整 12 次测量流程（每项 1 次验证 + 11 次计时，30 条记录全部验证通过、未触发 600 s cutoff）；Go/Rust 尚未跑完整 12 次（仅有单次验证数据）。结果表与宿主负载限制见 `benchmarks/clbg/README.md`。X 相对 C/Zig 最快者的 Lowest elapsed 比值：mandelbrot 1.06x、regexredux 1.58x、fannkuchredux 1.86x、fasta 2.32x、nbody 2.57x、binarytrees 2.63x、spectralnorm 3.08x、pidigits 10.01x、knucleotide 12.31x、revcomp 27.56x（X 最低耗时：binarytrees 20.915 s、fannkuchredux 44.872 s、fasta 5.578 s、mandelbrot 13.732 s、nbody 4.482 s、spectralnorm 3.860 s、knucleotide 51.968 s、pidigits 27.013 s、regexredux 7.718 s、revcomp 22.289 s；峰值 RSS 尤其 revcomp 达 3017 MiB）。字符串/regex/大整数/IO 密集基准（revcomp/knucleotide/pidigits）仍是主要优化目标（`stdlib` 纯 X 实现、GC 与字符串快路径）。
- 基准数据缺口：Go/Rust 的完整标准输入 12 次流程未运行；测量在非空闲 Windows 主机上进行（`host_load.log` 中位 41.1%、最大 100%），正式结果需在空闲主机上复测/补测。

### 6.4 Lean 证明边界

- `formal/` 有 148 个 `XDesign/*.lean` 文件（138 个 `Stdlib*.lean`、5 个 `Lang*.lean`，以及 `Stage1XIR` 与 `Core`/`TM`/`Turing`/`Feasibility` 等），共 **26,733 个 `theorem`/`lemma` 声明**（`XDesign.lean` 汇总导入 147 个 `XDesign.*` 模块，其中 143 个 `Lang*`/`Stdlib*` 模块（5 个 `Lang*` + 138 个 `Stdlib*`）；`Stdlib*` 文件 26,587 个；`lake build` 301 jobs 通过；`StdlibBytes.lean` 78、`StdlibTesting.lean` 37、`StdlibOS.lean` 29、`Stage1XIR.lean` 49（XIR 良构与确定性渲染）、`StdlibBytesMore.lean` 50、`StdlibFormatParseMore.lean` 50、`StdlibBigintMore.lean` 49、`StdlibIOFSMore.lean` 42、`StdlibListMapMore.lean` 49、`StdlibProcessTimeMore.lean` 50、`StdlibStringsUnicodeMore.lean` 49、`StdlibPathMore.lean` 45、`StdlibLangDataMore.lean` 49、`StdlibCompatCMore.lean` 49、`StdlibCompatGoMore.lean` 49、`StdlibCompatZigMoreA.lean` 50、`StdlibTimeNetTextMore.lean` 46、`StdlibF16More.lean` 47、`StdlibF128More.lean` 50、`StdlibInt128More.lean` 49、`StdlibRuntimeContract.lean` 44、`StdlibSysDebugMore.lean` 49、`StdlibHTTPSmallMore.lean` 45、`StdlibPlatformSmallMore.lean` 50、`StdlibCompatZigMoreB.lean` 50、`StdlibCompatZigMoreC.lean` 50、`StdlibCryptoCoreMore.lean` 49、`StdlibCompatGoMoreB.lean` 49、`StdlibCoreMore.lean` 49、`StdlibCompatRustMore.lean` 49、`StdlibCryptoMore.lean` 49、`StdlibHTTPPlatformMore.lean` 49、`StdlibCompatGoMoreC.lean` 49、`StdlibCompatGoMoreD.lean` 50、`StdlibCompatZigMoreD.lean` 50、`StdlibCompatZigMoreE.lean` 50、`StdlibCoreMathMore.lean` 48、`StdlibNetOsDebugMore.lean` 49、`StdlibArchMore.lean` 49、`StdlibArchMoreB.lean` 47、`StdlibCompatRustMoreB.lean` 49、`StdlibTLSSQLUnicodeMore.lean` 49、`StdlibCompatZigMoreF.lean` 49、`StdlibCompatZigMoreG.lean` 43、`StdlibCompatCIntrMore.lean` 49、`StdlibPlatformSyncMore.lean` 50、`StdlibCompatGoMoreE.lean` 47、`StdlibCompatRustMoreC.lean` 49、`StdlibCompatGoReflectMore.lean` 44、`StdlibCryptoMoreB.lean` 48、`StdlibNetHTTPMoreB.lean` 50、`StdlibCompatZigMoreH.lean` 50、`StdlibNetHTTPMoreC.lean` 49、`StdlibArchMoreC.lean` 49、`StdlibArchMoreD.lean` 40、`StdlibCompatZigMoreI.lean` 50、`StdlibPlatformNetPathMore.lean` 50、`StdlibHTTPMoreC.lean` 49、`StdlibCoreDataMore.lean` 45、`StdlibSystemMoreB.lean` 49、`StdlibDebugPlatformMore.lean` 45、`StdlibCoreMathMoreB.lean` 49、`StdlibNetHTTPMoreD.lean` 49、`StdlibArchMoreE.lean` 45、`StdlibCompatRustMoreD.lean` 50、`StdlibTLSSQLDebugMoreB.lean` 50、`StdlibCompatZigMoreK.lean` 50、`StdlibCompatGoReflectMoreB.lean` 45、`StdlibCompatZigMoreJ.lean` 46 定理，`StdlibCompatRustMoreE.lean` 50、`StdlibNetHTTPMoreE.lean` 49、`StdlibCryptoCoreMoreB.lean` 50、`StdlibPlatformMoreB.lean` 49、`StdlibArchMoreF.lean` 47、`StdlibCoreTextMoreB.lean` 35（+13 私有）、`StdlibCompatZigMoreL.lean` 41、`StdlibCompatGoMoreF.lean` 31 定理，`StdlibNetHTTPMoreF.lean` 49、`StdlibCompatRustMoreF.lean` 45、`StdlibArchMoreG.lean` 49、`StdlibCompatGoMoreG.lean` 115 定理，`StdlibPlatformMoreC.lean` 47 定理，`StdlibCoreTextMoreC.lean` 72 定理，`StdlibCompatGoMoreH.lean` 39 定理，`StdlibCoreAlgMoreD.lean` 29 定理，`StdlibCompatGoMoreI.lean` 26 定理，`StdlibCompatGoMoreJ.lean` 22 定理，`StdlibCompatGoMoreK.lean` 24 定理，`StdlibCompatGoMoreL.lean` 13 定理，`StdlibCryptoMoreC.lean` 22 定理，`StdlibCompatZigMoreM.lean` 14 定理，另含 `StdlibUnicodeData16.lean` 100、`StdlibCString.lean` 182、`StdlibChannel.lean` 90、`StdlibFloattext.lean` 45、`StdlibMathFloat.lean` 87 定理）。剥离 Lean 注释后扫描：源码中 0 个 `sorry`、0 个 `admit`、0 个自定义 `axiom` 声明（注释里出现的是“no `sorry`”之类的说明文字）；公理依赖结论以 `lake build` 与 `#print axioms` 复核（README 记录 `exec_deterministic` 不依赖任何公理，其余仅依赖 `propext`/`Classical.choice`/`Quot.sound`）。
- 覆盖的是核心片段（类型检查器可靠性/完备性、类型保持、确定性、图灵完备）与标准库**纯算法/协议解析/常量表**的契约模型；**不覆盖**操作系统 I/O、FFI、网络、加密安全假设、硬件、并发调度、运行时交互、编译器实现与形式模型的一致性。全部 455 个模块约 2.9 万个函数中，仅有相当一部分核心/算法/解析被建模（各 `ProofLedger*.md` 逐项列出未覆盖函数与假设）。
- 与 stage0 的关联：Lean 证明是“规范层”的可信锚点；stage0 闭包模块的纯 X 算法（`bytes`/`errors`/`lists`/`maps`/`strings`/`unicode`/`bigint`/`floattext` 等）已有部分契约证明（`StdlibErrors`、`StdlibUtf8`、`StdlibBigint`、`StdlibFloattext`、`StdlibCollections` 等），但 **stage1 编译器本身**（lexer/parser/lower/codegen）和运行时 59 原语**尚无**形式化模型或精化证明。M4 不要求完整精化证明；K 里程碑可在 proto 编译器语义/关键不变量（如 XIR 良构、槽位类型一致、`--emit-c` 确定性）上增量建模。

### 6.5 其他

- `compiler/stage1/` 已完成 `src/stage1_token.x`、`stage1_lexer.x`、`stage1_layout.x`、`stage1_ast.x`、`stage1_parser.x`、`stage1_stdlib_loader.x`、`stage1_interface_check.x`、`stage1_xir.x`、`stage1_lower.x`、`stage1_codegen.x`、`stage1_driver.x`、`stage1_main.x`（全部零 `_runtime_*` 依赖）与对应 selftest/冒烟/生成工具；`tools/bootstrap_check.py` 已验证 stage0→stage1→stage1' 的 emit-c 固定点（见 §3.1 第 9 行、§5.1 当前状态与 `compiler/stage1/README.md`）。`compiler/stage0_runtime/` 已有 `stage0_bytes.x`（12 个字节原语纯 X 原型）、`stage0_platform.x`（45/45 旧平台原语均经 Windows x64 FFI 桥接实现，POSIX 分支未在本机运行且 POSIX `process.run` 返回 unsupported；WIP 基线新增的 18 个平台原语未实现）、`stage0_runtime_selftest.x`（123 项通过，退出码 0；详见 `doc/x-stage0-runtime-core.md` §1.2 的诚实限制声明：仍依赖 `_runtime_ffi_*`/`_runtime_mem_*` 桥接原语与 x64 naked asm 存根，process 为单线程降级）；
- `compiler/README.md` 尚未提及 `compiler/tests/`、`compiler/stage0_runtime/`、`doc/x-stage0-runtime-core.md` 与本文档（本轮不得修改它，见交付说明）；
- `compiler/tests/lower_codegen` 的 `cycle` fixture 与部分负例依赖错误消息关键字，消息文本变化需同步测试。

---

## 7. 里程碑 M0–M4

每个里程碑给出目标、交付物与**可执行验证命令**。命令均在仓库根目录运行。

### M0 — 测试基建与自动化检查（当前，已完成/进行中）

**目标**：可重复、零第三方依赖的就绪检查；编译器级测试子套件；闭包与原语基准被脚本锁定。

**交付物**：

- `compiler/tools/stage0_check.py`：中文/英文摘要、`--root`、`--json OUT`、默认开启的 `--emit-c-determinism`（两个 fixture：hello、list/record/closure；临时目录、清理、超时保护、UTF-8）、默认关闭的 `--smoke`、`--allow-budget-change`；
- `compiler/tests/` 子套件（并行任务交付：`interface`、`lexer_parser`、`lower_codegen`）；
- `compiler/tools/compile_time.py`（并行任务交付）；
- 本计划文档（`doc/x-bootstrap-plan.md`）与运行时核心文档（`doc/x-stage0-runtime-core.md`）。

**验证**：

```bash
python -I compiler/tools/stage0_check.py --smoke
python -I compiler/tools/stage0_check.py
python -I compiler/tests/interface/run.py
python -I compiler/tests/export_visibility/run.py
python -I compiler/tests/lexer_parser/run.py
python -I compiler/tests/lower_codegen/run.py
python -I compiler/tools/compile_time.py --repeats 1
```

当前结果：`stage0_check` 两种模式均 `PASS`（退出码 0）；四个子套件分别为 `export_visibility` 13/13、`interface` 17/17、`lexer_parser` 65/65、`lower_codegen` 40/40（`run_all.py` 135/135）；`stage0_runtime_selftest.x` 123 项全通过；`stage0_verify.py` 标准层 8 PASS / 0 FAIL / 1 SKIP（`verify_all` 需 `--full`），`stage1` 自测 lexer/layout/parser/stdlib_loader/interface_check/xir 全部通过。

### M1 — 运行时核心原型（进行中，原型已交付）

**目标**：76 原语有可运行的 stage0 运行时核心（纯 X + 薄 asm/FFI），能与当前 C 运行时做差分。

**交付物**：

- `compiler/stage0_runtime/stage0_bytes.x`（12 个字节原语原型，已完成；需升级为带容量/真实分配器的最终表示）；
- `compiler/stage0_runtime/stage0_platform.x`（45 个旧平台原语；**45/45 均已经桥接实现并在 Windows x64 实测**；WIP 基线新增的 18 个平台原语 `io_from_fd`/`io_fd`、15 个 `process_*` 原始句柄原语、`time_utc_parts` 待补；下一步需逐项替换 `_runtime_ffi_*`/`_runtime_mem_*` 桥接为 `naked_asm`/syscall 或自有薄 Win32 shim，并验证 POSIX 分支）；
- `compiler/stage0_runtime/stage0_runtime_selftest.x`（**123 项自测通过**，覆盖 12 个 bytes 原语、45 个平台原语与 available_parallelism；`_runtime_fail` 与 `_runtime_thread_available_parallelism` 中后者已覆盖、前者仍为语言级 throw 模拟；需在最终运行时实现 panic 与差分 oracle）；
- 差分测试：以当前 C 运行时为 oracle 比较 status/payload 语义（mtime 精度、目录顺序、错误消息文本等已知差异写入文档）。

**验证命令**：

```bash
# 原型自测（零配置）
./compiler/_build/default/bin/x.exe run compiler/stage0_runtime/stage0_runtime_selftest.x

# 模块路径导入自测（临时驱动）
X_STDLIB=compiler/stage0_runtime ./compiler/_build/default/bin/x.exe run <tmp>/module_smoke.x

# 运行时核心不得调用闭包外桥接原语（阶段 2 起为硬性检查，见 §6.4 建议）
python -I compiler/tools/stage0_check.py --no-emit-c-determinism
```

验收：selftest 退出码 0 且全部 76 原语有对应测试（当前原型覆盖 58/76，缺 18 个新平台原语）；Windows x64 与 Linux x86-64 通过；`stage0_bytes` 零 `_runtime_bytes_*`；`stage0_platform` 最终版零 `_runtime_ffi_*`/`_runtime_mem_*`。

### M2 — 语义收敛（语言与标准库接口）

**目标**：补齐 stage1 编译器所需的全部语言构造与闭包模块契约，使 stage1 源码本身类型/语义稳定，同时锁定接口检查与模块可见性。

**交付物**（按设计文档 §8.4 与 §6.2）：

- 静态泛型与接口检查（`record ... implements ...` 或明确约定）+ `export` 可见性/模块私有符号强制（已实现）；
- 匿名函数默认参数值、记录方法作为函数值、`Result<T, Error>` 单态/动态泛型契约；
- 标准库缺口（`collections` 比较器、`sort.SearchResult<T>`、`bigint` checked 解析/零除数、`regex` 编译缓存/错误定位、`process` 异步句柄）按需收敛，尤其要保证 19 闭包模块的行为在 stage1 下可复现；
- 差分测试与 `test/stdlib/` 全量回归。

**验证命令**：

```bash
python -I compiler/tools/stage0_check.py --smoke
python -I test/stdlib/run.py
python -I compiler/tests/lexer_parser/run.py
python -I compiler/tests/lower_codegen/run.py
```

### M3 — stage1 X 编译器

**目标**：用 X 重写完整 stage1 编译器（§3.1 的 9 个模块），stage0 能编译它，并在 `test/language/` 与 `compiler/tests/` 上达到与 OCaml 编译器行为一致。

**交付物**：

- `compiler/stage1/src/{lexer,ast,parser,stdlib_loader,interface_check,xir,lower,codegen,driver,main}.x`（独立 `module` 命名空间；`import` 仅使用 19 闭包模块）；
- stage1 的 `--emit-c` 与 `--emit-xir` 输出与 OCaml 版本对同一输入按构造 diff（首轮允许格式差异，收敛到字节一致）；
- 入口固定为 `compiler/stage1/src/stage1_main.x`，文档记录构建命令。

**验证命令**（示意，入口名以 M3 实际交付为准）：

```bash
# stage0 编译 stage1
X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe build \
    compiler/stage1/src/stage1_main.x -o <tmp>/stage1.exe
# 用 stage1 跑语言测试与核心标准库测试（待 stage1 CLI 提供 build/run 子命令）
# X_BIN=<tmp>/stage1.exe python -I test/language/run.py
# X_BIN=<tmp>/stage1.exe python -I test/stdlib/run.py
# 闭包约束：stage1 源码不得引入闭包外原语
python -I compiler/tools/stage0_check.py --smoke
```

**当前状态（2026-12-24）**：§3.1 的全部 9 组模块已实现，入口为 `compiler/stage1/src/stage1_main.x`（`help`/`version [--short]`/`env`/`check`/`emit-c`/`xir`、`build`/`run`/`test`、`list`/`clean`/`init`/`new`/`mod`/`work`/`bench`/`profile`、`env --json`/`clean -n`/`check -I` 与包模式；全部 stage0 选项（含 `x test -outputdir`）均已镜像；经 bootstrap fixed-point 与 68/69/123 项及 mod/work/bench/profile/env/clean/check 差分抽检）；`stage1_driver`/`stage1_main` 见 §3.1 第 9 行与 §5.1。stage1 已实际运行 `test/language/run.py` 8/8 与完整 `test/stdlib` **434/434 通过**（最终 stage1 构建，2026-12-24）；`X_BIN=<stage1.exe> python -I compiler/tools/stage0_check.py --smoke` 已通过（2026-12-24，退出码 0，`RESULT: PASS`）；已验证 CLI parity、emit-c/xir 字节一致与 fixed-point（§5.1 当前状态）。`stage1_driver_env_ancestors` 已修复在仓库根运行时追加 `.` 候选导致 `XROOT`/`XCACHE`/`XSTDLIB` 解析错误的问题。

### M4 — 自编译 fixed-point 与验收

**目标**：stage1 编译自己得到 stage1'，stage1 vs stage1' 的 `--emit-c` 字节一致、行为一致；正式运行 CLBG 12 次基线；完成 stage0 成熟度验收。

**交付物**：

- fixed-point 脚本已落地为 `compiler/stage1/tools/bootstrap_check.py`（仅标准库、临时目录、每子进程默认 1800 s 超时），实测通过（见 §5.1 当前状态与下方状态段）；`compiler/tools/bootstrap_check.py` 未创建（脚本位于 stage1 工具目录）；
- 正式 CLBG 12 次数据（后台运行，写入 `benchmarks/clbg/` 的汇总 JSON，不改动现有说明的结构）；
- 验收记录：编译器 `sha256`、闭包统计、测试通过数、emit-c 确定性哈希。

**验证命令**：

```bash
# 1) 就绪检查（stage0 自带）
python -I compiler/tools/stage0_check.py --smoke --json <tmp>/stage0-check.json

# 2) fixed-point（实际脚本；等价步骤见 §5.1，可用 --keep-temp 保留临时目录）
python -I compiler/stage1/tools/bootstrap_check.py

# 3) 行为一致（待 stage1 CLI 提供 run/build 子命令后启用）
# <tmp>/s1p.exe run test/stdlib/core_test.x
# X_BIN=<tmp>/s1p.exe python -I test/language/run.py

# 4) 运行时核心
./compiler/_build/default/bin/x.exe run compiler/stage0_runtime/stage0_runtime_selftest.x

# 5) CLBG 正式 12 次（需要空闲主机与约 1.3 GB 输入缓存）
python benchmarks/clbg/run.py --validate-only
python benchmarks/clbg/run.py --input-dir <缓存目录>
```

**当前状态（2026-12-24）**：fixed-point 脚本（`compiler/stage1/tools/bootstrap_check.py`）已实测通过：stage0→stage1 构建 58.98 s，stage1 自编译 `stage1_main.x` 的 `--emit-c`（14,229,898 字节，sha256 `aaa91622cd352505...`）与 stage0 逐字节一致，stage1 生成的 C 用 stage0 同配方编译 51.96 s 得到 stage1'，stage1' 再次自编译 `emit-c` 与 stage1 输出逐字节一致；14 个 fixture/语言正例的 `emit-c` 与 `mutability.x` 的 `xir` 在 stage0/stage1/stage1' 逐字节一致；step 1b CLI parity 全部通过。**尚未验证**：§5.2 第 3/4 项（`stage1` 自身的 `run test/language/run.py`、`test/stdlib/` 与 `stage0_check.py --smoke`）因 stage1 CLI 尚无 `run`/`build` 子命令；CLBG 正式 12 次记录见 `benchmarks/clbg/README.md`。

---

## 8. 建议后续工作

1. **fixed-point 脚本**：已落地为 `compiler/stage1/tools/bootstrap_check.py`（零第三方依赖、临时目录、超时保护），把 §5.1 自动化并实测通过（含 stage0/stage1 CLI parity；stage1 已镜像全部 stage0 CLI 命令与 Wave 2–4 子命令，含顶层/内联汇编与 `x test -outputdir`）；stage1 已用于 `test/language/run.py` 8/8 与完整 `test/stdlib` **434/434 通过**（最终 stage1 构建，约 60 分钟），`X_BIN=<stage1.exe> python -I compiler/tools/stage0_check.py --smoke` 已通过（2026-12-24，退出码 0，`RESULT: PASS`）。
2. **闭包外桥接扫描**：在 `stage0_check.py` 增加一项可选检查：`compiler/stage0_runtime/*.x`（最终形态）不得出现 `_runtime_ffi_*`、`_runtime_mem_*`、`_runtime_bytes_get`（原型期可加 `--allow-bridge` 开关）。
3. **stage1 入口约定（已确定）**：入口为 `compiler/stage1/src/stage1_main.x`（模块清单见 §3.1；CLI 支持全部 stage0 命令与选项，含 `x test -outputdir` 与顶层/内联汇编）。
4. **运行时核心第二阶段**：优先完成 `stage0_bytes` 真实分配器 + `_runtime_fail`/`_runtime_os_exit`，然后按 `doc/x-stage0-runtime-core.md` 阶段 1–4 推进；Windows 本机通过后再补 Linux x86-64/AArch64 真机测试。
5. **性能**：把 `compile_time.py` 的 emit-c 固定成本（运行时模板 76%）通过按需裁剪/缓存降低；运行性能重点看 CLBG 的 `knucleotide`/`pidigits`/`regexredux`/`revcomp`（纯 X 实现 + 字符串/regex/大整数优化），并在空闲主机完成正式 12 次基线。
6. **Lean 边界**：stage0 闭包模块中 `bytes` 缓冲区不变量已建模（`formal/XDesign/StdlibBytes.lean`，`ProofLedgerBytes.md`，78 定理：`Inv` 不变量、`set`/append/append_bytes/append_string/slice/copy/clear/truncate/fill/map` 的长度与不变量保持、`get` 读回、`equal`/`starts_with`/`repeat`/`find` 健全性、`append_char` UTF-8 分支长度上界），`unicode_data16` 表（100 定理）、`floattext` 进位（45 定理）与 `math` 浮点内核（87 定理）已有模型；`os`（`StdlibOS.lean`，`ProofLedgerOS.md`，29 定理：`Env` 查找/set 遮蔽/remove 与平台判别互斥）与 `testing`（`StdlibTesting.lean`，`ProofLedgerTesting.md`，37 定理：断言通过充要条件、消息分支、容差定律、`runAll` 短路）也已有纯契约模型；运行时状态到 ErrorKind 映射、`(status,payload)` 解包与 `_runtime_fail` 抽象中止短路已建模（`StdlibRuntimeContract.lean`，44 定理），但仍不覆盖 C 运行时函数体、panic 的 stderr/退出码副作用与分配失败本身。stage1 XIR 已有代表性子集的良构与确定性文本渲染模型（`formal/XDesign/Stage1XIR.lean`，`ProofLedgerStage1XIR.md`，49 定理：16 类代表指令、槽位范围/标签解析/类型种类检查可靠完备、`render*` 追加与长度律、加宽保持），但未覆盖全部 67 个 XIR 构造子、元数据/跨函数全局检查与 `--emit-c` 代码生成确定性；455 个标准库模块的函数级 1:1 覆盖仍未达到（各账本诚实列出缺口）。
7. **文档同步**：`compiler/README.md` 的测试与目录说明尚未包含 `compiler/tests/`、`compiler/stage0_runtime/`、`doc/x-stage0-runtime-core.md` 与本文档；待授权维护者更新（本轮严格限制只改 `compiler/tools/stage0_check.py` 与 `doc/x-bootstrap-plan.md`）。

---

## 附录 A：`stage0_check.py` 输出与退出码

| 项 | 行为 |
| --- | --- |
| 编译器信息 | 输出 `compiler/_build/default/bin/x.exe` 路径（或 `X_BIN`/Unix 的 `x`）、`x version` 输出、二进制 `sha256` 与字节数 |
| stdlib 统计 | 模块总数与 `core`/`platform`/`ext` 分桶、总行数、重复基础文件名警告 |
| 测试计数 | `test/stdlib/*_test.x` 数与行数、`test/language/*_test.x` 正例数、`negative/*.x` 负例数、总行数与 runner 存在性 |
| 编译器源码 | 递归 `compiler/lib/**/*.ml` + `compiler/bin/**/*.ml` 文件数、总行数、前端+驱动行数、内嵌运行时+Unicode 行数 |
| 闭包统计 | 16 种子 + 传递导入闭包模块列表与数量、`_runtime_*` 种类/调用点、按类别（platform_abi/bytes/fail/thread/other）与按前缀（bytes/fs/io/os/process/time/thread）拆分、逐模块 kinds/calls、全库代码/原始统计 |
| 阈值 | 默认 `kinds <= 76`、`calls <= 82`；超出打印 `FAIL` 并退出非 0；`--allow-budget-change` 仅打印 `WARN` |
| 禁止系列 | `_runtime_math_`、`_runtime_binary_`、`_runtime_bits_`、`_runtime_unicode_`、`_runtime_format_`、`_runtime_parse_float` 在**整个 stdlib 代码文本**必须为 0（注释/字符串剥离后统计），否则 `FAIL` |
| `--emit-c-determinism`（默认开） | 临时目录生成 hello 与 list/record/closure 两个 fixture；各运行 `x build --emit-c` 两次（用无副作用的桩 `--cc`，Windows `cmd /c exit 0`，Unix `true`），比较字节一致（`sha256`）、非空；临时文件自动清理；超时默认 180 秒（`--timeout` 可调） |
| `--smoke`（默认关） | 运行 `./compiler/_build/default/bin/x.exe run test/stdlib/core_test.x`（要求退出码 0 且输出含 `core ok`）与 `python -I test/language/run.py`（要求退出码 0 且 `N/N language tests passed`） |
| `--root PATH` | 指定仓库根（默认脚本上两级目录）；可在任意工作目录用 `python -I` 调用 |
| `--json OUT` | 写出完整 JSON：`compiler`、`stdlib`、`tests`、`compiler_source`、`compiler_tests`、`closure`（含 `budget`、`forbidden`）、`emit_c_determinism`、`smoke`、`failures`、`warnings`、`status` |
| 退出码 | 0 = 全部通过（允许 WARN）；1 = 任一 FAIL；2 = 根目录不存在 |
| 子进程与编码 | 全部使用列表参数（无 shell 字符串）、`subprocess.run` 带超时、UTF-8 捕获（`errors="replace"`）、Windows 路径用绝对字符串 |

## 附录 B：数据复算方法

```bash
python -I compiler/tools/stage0_check.py --json <tmp>/stage0.json
python -I - <<'EOF'
import json, os
d = json.load(open(os.path.join(os.environ['TEMP'], 'stage0.json'), encoding='utf-8'))
c = d['closure']
print(c['module_count'], c['kinds'], c['calls'], c['categories'])
print(c['module_stats']['bytes'])
EOF
```

所有正文数字以此脚本输出为准；若 `doc/x-standard-library-design.md` §8.5 或本文档数字与脚本不同，以脚本实测为准并同步修正文档。
