# X 自举编译器 stage1（X 源码骨架）

本目录用于逐步用 X 语言重写 X 编译器前端/中端/后端：由当前 stage0 编译器
（OCaml 前端 → XIR → C23 后端，`compiler/_build/default/bin/x.exe`）编译并运行
stage1 X 源码，最终达到 stage1 自编译与行为一致（词法/AST/XIR/代码生成输出对齐）。
当前阶段已完成 **stage1 编译器全部模块**（`stage1_token.x`、`stage1_lexer.x`、`stage1_layout.x`、`stage1_ast.x`、`stage1_parser.x`、`stage1_stdlib_loader.x`、`stage1_interface_check.x`、`stage1_xir.x`、`stage1_lower.x`、`stage1_codegen.x`、`stage1_driver.x`、`stage1_main.x`）及各自自测/冒烟测试；`tools/bootstrap_check.py` 已实测 stage0 → stage1 → stage1' 自举 fixed-point（emit-c 字节一致）。`stage1_main` CLI 已镜像 stage0 Wave 1（`help`、`version [--short]`、全局 `-v/-q/--color`、`env` 含 `--json`/`-json`、`check` 含 `-I` 与包 pattern 及既有 `emit-c`/`xir`），实现 stage0 Wave 2/3 的范围（`list` 含 `-m`/`--json`、`clean` 含 `-n/--dry-run` 与安全拒绝、`init`、`new`、`mod init`/`mod tidy`、`work init`/`work use`），并于 2026-12-24 增补 `build`/`run`/`test`（含 `-c/--compile-only`、`-S/--emit-asm`、`-n/--dry-run`、`-x`、`-a`、`-I`、`-v` 及 test 的 `-failfast` 等当时 stage0 已有选项），同时补齐 `build`/`run` 的 `-C <dir>` 与 C 编译器透传选项（`-D`/`-U`/`-isystem`/`-L`/`-Xlinker`/`-Wl,`/`-Wa,`/`-Wp,`/`-nostdinc`/`-pthread`/`-pipe`/`-w`），以及 `bench`/`profile`（编译并重复/单次计时运行）；同日增补 `vet`（保守静态检查，含 `--json`/`--message-format=json` 与包 pattern）、`doc`（Markdown API 文档，含 `-o`/`--all`）以及 `test` 的 `-skip`/`-shuffle`/`-short`/`-c`/`-o`/`-args`/`-exec`；2026-12-24 再次补齐 `test` 的 `-fullpath`/`-x`/`-vet off|list|all`/`-parallel <n>`/`-p <n>`（至此 `x test` 选项完整镜像 stage0，含 JSON `commands` 字段与有界并发执行）；随后补齐 `vet -C <dir>`（首选项语义、校验/chdir 与帮助）以及 `build`/`run` 的第二批 C 编译器透传选项（`-include <file>`/`-imacros <file>`/`-iquote`/`-idirafter`/`-isystem-after`/`-isysroot`/`-march=`/`-mtune=`/`-mcpu=`/`-fvisibility=` 与 16 个逐字转发的布尔 flag，含验证/顺序/argv 插入/错误/帮助）；同日稍后实现 stage1 `fmt`（`x fmt` 与独立 `xfmt` 模式、注释/trivia 保留、格式化与 diff/list/write/check/ast-check 等选项），至此 stage0 全部命令均有 stage1 实现（详见 §4 的 fmt 小节）；同日最后补齐 stage1 AST/parser/lower/codegen 的顶层 `asm`、内联 `asm(...)`/`naked_asm(...)` 与 `naked function` 支持，以及 `x test -outputdir <dir>`/`-outputdir=<dir>` 镜像（见 §4 的 asm 与 outputdir 小节）。

> 路径约束：本目录之外的主仓库文件（`compiler/lib`、`compiler/bin`、`stdlib`、
> `test`、`doc`、`formal`、`benchmarks` 等）不得修改；这里只描述现状与计划。

## 1. 目录与模块地图

| stage1 路径 | 对应 OCaml 模块 | 状态 |
| --- | --- | --- |
| `src/stage1_token.x` | `compiler/lib/lexer.ml` 中 `raw_frag` / `kind` / `token` | 已实现 |
| `src/stage1_lexer.x` | `compiler/lib/lexer.ml` 中扫描器、转义、字符串/原始字符串/字符字面量、数字、运算符、错误诊断 | 已实现（原始 token 流水线；布局 pass 待做） |
| `src/stage1_layout.x` | `compiler/lib/lexer.ml` 中 `layout` / `can_end_statement` | 已实现（`apply_layout(tokens)`：括号深度、`}` 后 `else/catch/finally` 续行、`.` 后关键字、`;` 去重；差分 0 失配） |
| `src/stage1_ast.x` | `compiler/lib/ast.ml` | 已实现（核心子集 + 确定性 `stage1_ast_dump`；内联/全局汇编 `e_inline_asm`/`d_global_asm` 已建模） |
| `src/stage1_parser.x` | `compiler/lib/parser.ml` | 已实现（递归下降，内部调 `stage1_lexer`+`stage1_layout`；`stage1_parser_parse(source) -> Result<Stage1AstProgram, Stage1ParseError>`） |
| `src/stage1_interface_check.x` | `compiler/lib/interface_check.ml` | 已实现（`stage1_interface_check_program(program) -> Result<unit, Stage1InterfaceError>`；接口重名/方法签名/`<I>Impl` 约定检查，保守兼容泛型/别名/`Self`/`any`；selftest 与模块冒烟通过） |
| `src/stage1_xir.x` | `compiler/lib/xir.ml` | 已实现（`Stage1XirTypetest`/`Stage1XirSliceStart`/`Stage1XirSliceStop`/`Stage1XirScalarKind`/`Stage1XirInstr` 全部 67 个构造子及 payload 记录、`Stage1XirFunc`/`Stage1XirRecordMeta`/`Stage1XirVariantMeta`/`Stage1XirChoiceMeta`/`Stage1XirProgram`；`stage1_xir_typetest_text`/`stage1_xir_instr_text`/`stage1_xir_dump_function`/`stage1_xir_dump_program` 与 OCaml `xir.ml` 文本逐字节对齐，含 `%S` 转义与 40 字节截断；selftest 与模块冒烟通过） |
| `src/stage1_lower.x` | `compiler/lib/lower.ml` | 已实现（7,770 行；`stage1_lower_lower_program(program) -> Stage1XirProgram` / `_result` 包装，`Stage1LowerError(message, line, column)`；覆盖信息表与可见性/重复检测、名字与可变性检查、基础类型推断与槽位类型、常量/全局初始化、槽位与标签分配、模式匹配与 `when`、循环/标签 break/continue、闭包捕获与装箱、默认/命名参数、记录/choice/元组/列表/map/索引/切片、方法调用与 builtin（495 条运行时元数表）、try/catch/finally 清理、concurrently/wait for any 与通道、标量槽位种类推断；与 OCaml `x xir` 在 9/9 `lower_codegen` 正例 fixture 上逐字节一致（含加载真实 stdlib 后 12,054 行的 `module_constants`），另有 24 个语言/解析正例逐字节一致；selftest 与模块冒烟通过；内联/全局汇编按 OCaml `lower_inline_asm`/`DGlobalAsm` 实现（输出/输入/`clobbers` 校验、naked 函数体约束与诊断、`global_asm` 按声明顺序收集；与 OCaml `x xir` 在含 asm 的 fixture 与 `asmx_test.x` 等上逐字节一致）） |
| `src/stage1_runtime_c.x`（生成文件） | `compiler/lib/runtime_source.ml` + `unicode_data.ml` 的 `{xc|...|xc}` 负载 | 已实现（`tools/generate_runtime_c.py` 生成：`STAGE1_RUNTIME_C` 810,221 字符、`STAGE1_UNICODE_DATA` 253,520 字符；运行时负载按反引号拆为 73 段原始字符串拼接，字节与 OCaml 负载一致） |
| `src/stage1_codegen.x` | `compiler/lib/codegen.ml` | 已实现（2,685 行；`stage1_codegen_emit_program(program) -> string`：元数据/原型/闭包描述、XFrame GC 根与标量 `ti/tf/tb/tc` 槽位、全部指令、builtin 表达式、类型化字段缓存（复刻 OCaml Hashtbl 遍历顺序以对齐 `xrc_` 声明顺序）、活跃性死槽清零、全局/裸函数/内联汇编、内嵌运行时与 Unicode 拼接；与 OCaml `Codegen.emit_program` 在全部 9 个 `lower_codegen` 正例 fixture 上逐字节一致（含内联/裸/全局汇编的 `asmx_test.x` 与导入 `gowinffi` 的测试亦逐字节一致）；selftest 与差分工具见下） |
| `src/stage1_stdlib_loader.x` | `compiler/lib/stdlib_loader.ml` | 已实现（`stage1_stdlib_loader_load_imports(program) -> Stage1AstProgram`，另有 `_result` 包装；`X_STDLIB`/祖先 `stdlib/` 搜索、扁平与层级递归（≤16 层）、唯一基础文件名、循环/重名/别名/声明名/解析错误诊断、`fmodule` 标记与依赖声明拼接；另提供 `*_with_dirs(program, extra_dirs)` 以复刻 `-I` 的前置搜索目录；selftest 与模块冒烟通过） |
| `src/stage1_driver.x` / `src/stage1_main.x` | `compiler/lib/driver.ml` + `bin/x.ml` | 已实现（`stage1_driver_compile_source`/`stage1_driver_emit_c_file`/`stage1_driver_lower_source` 实现 parse→loader→interface→lower→codegen 全流水线并返回 `Result<_, Stage1DriverError>`，`Stage1DriverError(message, line, column)`；`stage1_driver_format_error` 复刻 `bin/x.ml` `report_error` 的 `file:line:col: error: msg` + 源行 + `^` 定位（LF；无位置错误按 `file: error: msg`），列按 UTF-8 字节裁剪；`stage1_main` CLI 已镜像 stage0 Wave 1（见本节下文与 §4 的 CLI 对齐小节），文件用 `filesystem.write_text` 读写，`emit-c`/`xir` 错误写 stderr 并 `os.exit(2)`；`driver_selftest.x`、`driver_module_smoke.x` 通过；`tools/bootstrap_check.py` 验证 stage0 编译 stage1、9 个 `lower_codegen` 正例 + 5 个语言正例 emit-c 逐字节一致、stage1 自编译 emit-c 与 stage0 逐字节一致、stage1' 由 stage1 生成的 C 编译后自编译输出与 stage1 逐字节一致，并执行 CLI 对齐检查（`version --short`、`help`、`env` 键、`check` 正负例人类/JSON 与缺文件）。CLI 已镜像 stage0 Wave 1：`help [command]`/`<cmd> --help|-h`/`--help|-h`/无参数用法、`version [--short]`/`--version`/`-V`、全局 `-v/--verbose`、`-q/--quiet`、`--color=auto|always|never`（非法值 exit 2）、`env [NAME...]`（固定 9 项顺序）与 `env [NAME...] [--json|-json]`（按名排序的 JSON 对象、可选 NAME 过滤与去重）、`check <file.x>... [--json|--message-format=json]`（仅 parse→loader→interface→lower，另含 `-I <dir>`/`-Idir` 与包 pattern 展开）以及保留的 `emit-c`/`xir`（`-o`/stdout）；`stage1_driver.x` 新增可测辅助函数（版本文本、JSON 转义/渲染、环境计算、参数解析），并新增 Wave 2/3 有界子集辅助函数（全局过滤、`list`/`clean`/`init` 参数解析、`x.mod` 解析/渲染、`list` 收集/排序、`clean` 安全判定、`init`/`new` 脚手架、`env` JSON 排序渲染），以及 `mod`/`work`/`bench`/`profile` 辅助函数（`mod init`/`tidy` 参数与 tidy 依赖解析/包计数、`work` 目录解析/校验/渲染/去重、`bench`/`profile` 参数解析/计时统计/JSON 与人类输出），以及 `vet`/`doc` 与 test 新选项辅助函数（`stage1_driver_parse_vet_args`/`stage1_driver_vet_source`/`stage1_driver_vet_collect`、`stage1_driver_parse_doc_args`/`stage1_driver_doc_source`/`stage1_driver_doc_render`、`stage1_driver_parse_test_args` 扩展字段/`stage1_driver_test_shuffle_tests`/`stage1_driver_test_render_json_with_seed`/`stage1_driver_test_resolve_exe_path`）；`driver_selftest_body.x`/`driver_module_smoke.x` 已扩展。已实现 stage0 Wave 2/3 范围（`list [path] [-m] [--json]`、`clean [-n|--dry-run]`、`init [dir] [--force]`、`new <dir> [--force]`、`mod init|tidy`、`work init|use`），与 stage0 做过差分抽检（文本命令输出/退出码/文件树一致，行尾归一化）；CLI 仍在 `help` 命令列表与各命令 `--help` 中体现（帮助文本与 stage0 对应命令逐字节一致）。限制：`build`/`run`/`test` 已于 2026-12-24 实现（含 `build`/`run` 的 `-C` 与 C 编译器透传选项，见 §4 的 build/run/test 小节；`run` 的 stdin 不继承、子进程输出经捕获后回放，测试超时依赖 `_runtime_process_*` 原语）；`mod`/`work`/`bench`/`profile` 已于 2026-12-24 实现（见 §4 的对应小节；`bench`/`profile` 用 `time.monotonic` 计时与 `_runtime_process_*` 超时，缺 C 编译器时的 spawn 错误文案来自 X 运行时）；`vet`/`doc` 与 test 的 `-skip`/`-shuffle`/`-short`/`-c`/`-o`/`-args`/`-exec` 已于 2026-12-24 补齐，并再补齐 `-fullpath`/`-x`/`-vet`/`-parallel`/`-p`、帮助文本与 outcome `commands`/有界并发执行（见 §4 的 vet/doc 与 test 完整选项小节；`vet` 的字节偏移回溯与 `doc` 的 `--all`/export 过滤在支持语法上与 stage0 对齐；内联/全局汇编与 test `-outputdir` 已在其后补齐，见 §4 新小节）；并补齐 `vet -C <dir>` 与 `build`/`run` 第二批 C 编译器透传选项（`-include`/`-imacros`/`-iquote`/`-idirafter`/`-isystem-after`/`-isysroot`/`-march=`/`-mtune=`/`-mcpu=`/`-fvisibility=` 与 16 个布尔 flag；首选项语义/校验/顺序/argv 插入/帮助与 stage0 对齐，见 §4 的 vet -C 与第二批透传小节）；并实现 `fmt`（`x fmt` 与独立 `xfmt` 模式，含注释保留、格式化/差分/列表/写回/检查/ast-check，见 §4 的 fmt 小节）；至此 stage0 CLI 命令全部镜像） |

辅助文件：

- `tests/lexer_selftest_body.x`：断言模板（前缀化函数名，无 `import` 依赖）。
- `tests/lexer_selftest.x`：**生成文件**，由 `tools/generate_selftest.py` 把
  `src/stage1_token.x`、`src/stage1_lexer.x` 与 selftest 模板拼成单文件自包含
  测试（无需 `X_STDLIB` 即可运行；因为 stage0 的 import 加载器只扫描 stdlib
  目录，不支持相对路径本地模块）。
- `tests/lexer_module_smoke.x`：模块布局冒烟（通过 `X_STDLIB=compiler/stage1/src`
  使用 `import stage1_lexer` / `import stage1_token` 的限定调用）。
- `tools/generate_selftest.py`：重新生成 `tests/lexer_selftest.x`。
- `tools/layout_generate_selftest.py`：重新生成 `tests/layout_selftest.x`（模板 `layout_selftest_body.x`）。
- `tools/parser_generate_selftest.py`：重新生成 `tests/parser_selftest.x`（模板 `parser_selftest_body.x`，bundle token+lexer+layout+ast+parser）。
- `tests/stdlib_loader_selftest_body.x` / `tests/stdlib_loader_selftest.x`：标准库加载器断言模板与生成的自包含 bundle（bundle token+lexer+layout+ast+parser+stdlib_loader）；在临时目录构造 `core`/`platform`/`ext`/扁平模块 fixture，覆盖简单/层级/别名导入、重复 basename、未知模块、循环导入、模块名冲突、声明名不匹配、别名重复、解析错误包装、`fmodule` 标记、声明顺序、`module_imports`/`constant_modules`/`module_exports`/`module_symbols`，并通过 `X_STDLIB` 加载真实 `stdlib` 的 `errors`/`limits` 模块；结束时清理临时目录。
- `tests/stdlib_loader_module_smoke.x`：模块布局冒烟（通过 `X_STDLIB=compiler/stage1/src` 使用 `import stage1_stdlib_loader` 等限定调用）。
- `tools/stdlib_loader_generate_selftest.py`：重新生成 `tests/stdlib_loader_selftest.x`。
- `tests/xir_selftest_body.x` / `tests/xir_selftest.x`：XIR 断言模板与生成的自包含 bundle（bundle token+lexer+layout+ast+parser+xir；banner 额外 `import bytes` 以按原始字节复刻 OCaml `%S` 转义）；覆盖全部 67 个指令构造子、`%S` 转义（引号/反斜杠/控制字符/`\x01`/`\x7f`/`\xff`/Unicode）、40 字节截断（含多字节与原始字节边界）、`%Ld`/`%Lx` 格式、函数与程序 dump，以及来自 `lower_codegen` 正例 fixture 的典型行。
- `tests/xir_module_smoke.x`：模块布局冒烟（通过 `X_STDLIB=compiler/stage1/src` 使用 `import stage1_xir` 等限定调用，检查小程序的 `dump_program` 输出）。
- `tools/xir_generate_selftest.py`：重新生成 `tests/xir_selftest.x`。
- `tests/interface_check_selftest_body.x` / `tests/interface_check_selftest.x`：接口检查断言模板与生成的 bundle（bundle 至 parser+interface_check）；覆盖接口重名、重复方法/类型参数/参数、`self` 位置与重复、`<I>Impl` 满足/缺失方法/参数与返回类型不匹配、泛型/别名/`Self`/`any` 保守兼容、非 `Impl` 记录忽略；含精确消息与行列位置。
- `tests/interface_check_module_smoke.x`：模块布局冒烟（`X_STDLIB=compiler/stage1/src`）。
- `tools/interface_check_generate_selftest.py`：重新生成 `tests/interface_check_selftest.x`。
- `tests/lower_selftest_body.x` / `tests/lower_selftest.x`：降级断言模板与生成的自包含 bundle（bundle token+lexer+layout+ast+parser+xir+stdlib_loader+interface_check+lower；banner 额外导入 `bytes`/`errors`/`filesystem`/`floattext`/`lists`/`maps`/`math`/`os`/`path`/`strings`/`testing`）；内嵌 8 个 `lower_codegen` 无 import 正例（mutability、records、closure_shared、finally_paths、when_choice、defaults_named、generics、slices_builder）与 7 个语言/解析正例（closures、exceptions、concurrency、syntax_control_flow、syntax_declarations、syntax_types、局部常量）的源码及 OCaml `x xir` 期望输出，逐字节比较 `stage1_xir_dump_program`；负例覆盖 11 个 `lower_codegen` 降级错误（精确行列与消息）、missing_then 解析错误、unhandled_throw/when_no_match 的 XIR 指令检查，以及 10 个额外边界错误（重复记录/变体字段、缺失字段、不可变 `self`/方法、模式重复绑定、未知模块类型、未知函数）。`module_constants` 依赖真实 stdlib，未嵌入此自包含 bundle；其降级输出在开发期用 `stage1_stdlib_loader_load_imports_result` 加载标准库后与 OCaml `x xir` 比较，12,054 行逐字节一致。
- `tests/lower_module_smoke.x`：模块布局冒烟（`X_STDLIB=compiler/stage1/src` 通过 `import stage1_lower` 等限定调用，检查小程序 dump 与一条不可变赋值错误）。
- `tools/lower_generate_selftest.py`：重新生成 `tests/lower_selftest.x`（模板 `lower_selftest_body.x`，bundle 至 interface_check+lower）。
- `tools/generate_runtime_c.py`：从 `compiler/lib/runtime_source.ml` 与 `unicode_data.ml` 的
  `{xc|...|xc}` 负载重新生成 `src/stage1_runtime_c.x`（UTF-8 无 BOM、LF）。
- `tests/codegen_selftest_body.x` / `tests/codegen_selftest.x`：codegen 断言模板与生成的自包含
  bundle（bundle token+lexer+layout+ast+parser+xir+runtime_c+stdlib_loader+interface_check+lower+codegen；
  因含 lower 与 1MB 运行时文本，单次 `x run` 约 1 分钟）；检查运行时/Unicode 负载长度与 djb2 哈希、
  `emit_metadata` 精确文本、手写 main-only XIR 的完整 C 输出逐字节期望（含运行时注入前缀与后缀）、
  naked/global asm 片段，以及 parse→loader→interface→lower→codegen 流水线与确定性。
- `tests/codegen_fixture_diff.x`：模块布局差分驱动（以 `X_STDLIB=compiler/stage1/src` 编译，
  运行时对单个 fixture 执行 stage1 全流水线并写出 `--emit-c` 结果）。
- `tools/codegen_diff.py`：构建上述驱动并对 `compiler/tests/lower_codegen/fixtures/positive/*.x`
  逐一比较 stage0 `x build --emit-c` 与 stage1 输出的字节一致性，随后用与 stage0 相同的 C 编译器
  参数编译 stage1 生成的 C 并运行，断言退出码 0 且 stdout 与 `.out` 一致；当前 9/9 通过。
- `tools/codegen_generate_selftest.py`：重新生成 `tests/codegen_selftest.x`。
- `tests/driver_selftest_body.x` / `tests/driver_selftest.x`：driver 断言模板与生成的自包含
  bundle（bundle token+lexer+layout+ast+parser+xir+runtime_c+stdlib_loader+interface_check+lower+codegen+driver；
  因含 lower 与 1MB 运行时文本，单次 `x run` 约 1 分钟）；检查 `compile_source` 生成 C 的头/运行时与
  Unicode 注入/关键函数原型与 builtin、确定性、`emit_c_file` 别名一致、手动
  parse→loader→interface→lower→codegen 流水线与 driver 一致、`lower_source` 一致，
  parse/loader/interface/lower 错误的行列、消息和 stage0 `report_error` 风格格式化（含越界行、
  无位置错误、UTF-8 字节列裁剪），以及 CLI 辅助函数（版本文本、JSON 转义/控制字符/UTF-8 透传与
  `render` 精确输出、环境值计算与覆盖/target 组合、全局/help/version/env/check/emit 参数解析），
  以及 Wave 2/3 有界子集辅助函数（`filter_globals`；`list`/`clean`/`init` 参数解析；
  路径规范化/绝对化/拼接与 `x.mod` 解析/渲染/JSON 输出、`list` 递归收集与排序、
  `clean` 安全路径判定、`init`/`new` 脚手架在临时目录创建/覆盖/拒绝与 `x.mod` 查找）；
  环境覆盖测试在结束时还原 `X_STDLIB`/`X_CACHE`/`X_CC`/`X_CFLAGS`。
- `tests/driver_module_smoke.x`：模块布局冒烟（`X_STDLIB=compiler/stage1/src` 通过
  `import stage1_driver` 的限定调用运行 `compile_source`/`emit_c_file`/`lower_source` 与错误格式化，
  并覆盖版本/JSON 转义与渲染/环境值/参数解析辅助函数）。
- `tools/driver_generate_selftest.py`：重新生成 `tests/driver_selftest.x`。
- `tools/bootstrap_check.py`：自举验证脚本（仅标准库、临时目录、每子进程默认 1800 s 超时）：
  用 stage0 构建 `stage1_main.x`；step 1b CLI 对齐：校验 stage1 `version --short` 与 stage0 一致、
  `help`/无参数/各命令 `--help` 退出 0 并列出命令、`env` 与 stage0 同名同序键、`check` 正例静默
  成功与 `--json` 字节一致、负例 `unknown_name.x` 的人类诊断（行/列/消息与源行 `^`）和 JSON 诊断
  与 stage0 一致、缺文件 exit 2 与 JSON line/column 0；随后对 9 个 `lower_codegen` 正例与
  5 个 `test/language` 正例比较 stage0/stage1 的 emit-c 字节一致性；再让 stage1 自编译
  `stage1_main.x` 并与 stage0 输出比对，按 stage0 相同的 C 编译器配方编译这份 C 得到 stage1'，
  校验 stage1' 的 `version`、自编译 emit-c、14 个样例的 emit-c 以及一个 fixture 的 `xir` 输出；
  实测结果见 §4。

codegen 限制（诚实范围）：`stage1_ast`/`stage1_parser` 已支持内联 `asm(...)`/`naked_asm(...)`、
`naked function` 与顶层 `asm` 声明，`stage1_lower`/`stage1_codegen` 在 `asmx_test.x`、
`gosyswin_test.x` 与 `platform_research_fixes_test.x` 上的 emit-c 与 stage0 `x build --emit-c`
逐字节一致；剩余的语法限制见 §3 与 §4 的 fmt 小节。`stage1_driver.x` / `stage1_main.x` 已实现，
`tests/codegen_fixture_diff.x` 与 `tools/bootstrap_check.py` 构成端到端差分/固定点验证。

## 2. 已实现词法范围

`stage1_lexer.tokenize(source) -> Result<[Stage1Token], Stage1LexError>`（也可调用
`stage1_lexer_tokenize`）：

- **Token 模型**（`stage1_token.x`，choice/record）：
  - `Stage1TokenKind`：`keyword`、`identifier`、`integer_literal`、`float_literal`、
    `character_literal`、`string_literal(fragments)`、`raw_string_literal`、
    `operator`、`underscore`、`newline`、`statement_separator`（保留给布局 pass，
    当前 lexer 不产出）、`eof`。
  - `Stage1StringFragment`：`literal(text)`（解码后的字面片段）与
    `interpolation(source, line, column, offset)`（`{...}` 内原始源码及起始位置；
    不递归 tokenize，留给 parser）。
  - `Stage1Token`：`kind`、`line`、`column`、`offset`；`Stage1LexError` 同结构。
  - `Result.ok/error` 代替 error token；`Stage1LexError` 含 `message`、`line`
    （1 基）、`column`（1 基 UTF-8 字节列，与 `lexer.ml` 一致）、`offset`
    （0 基 Unicode 标量偏移，X 字符串下标单位）。
- **关键字**：与 `lexer.ml` 完全相同的 48 个关键字（含 `naked`/`naked_asm`/
  `concurrently`/`wait`/`any` 等）；单独 `_` 为 `underscore`。
- **标识符**：ASCII 字母/数字/`_`，以及任何非 ASCII 标量（数学符号区间除外），
  与 `compiler/lib/lexer.ml` 的 `ident_start_cp`/`ident_continue_cp` 一致。
- **数字**：十进制（禁止前导零，如 `0123` 报错）、`0x`/`0X`、`0b`/`0B`、
  `0o`/`0O`、数字间单下划线、浮点 `1.5` / `1.5e3` / `2e-3`；`1.` 切成整数 1 +
  `.`；基数字面量 64 位回绕（到 `0xFFFFFFFFFFFFFFFF`）且超过 64 位有效位报错；
  十进制超过 INT64_MAX 报错；浮点解析经 stdlib `floattext.parse` 精确十进制
  转换，溢出转 `inf`、下溢转 `0.0`（与 `float_of_string` 探测结果一致）。
- **字符串**（双引号）：普通转义 `\n \r \t \\ \" \' \0 \a \b \f \v`、`\xHH`、
  `\uHHHH`、`\UHHHHHHHH`（无 `\u{...}`，与 X 实际语法一致）；`{{` / `}}` 表示
  字面花括号，单个 `}` 报错；`{expr}` 插值扫描（跳过嵌套 `{}`、嵌套双引号字符串、
  字符字面量、原始字符串、`//` 与 `/* */` 注释）；禁止跨行；
- **原始字符串**（反引号）：无转义、无插值，可跨行，CRLF 归一化为 `\n`。
- **字符字面量**：`'x'`、转义与 Unicode 标量；空/多字符/跨行报错。
- **注释**：`//` 单行、`/* ... */` 非嵌套块注释，跳过不产出 token；未闭合报错。
- **运算符/标点**：按 stage0 列表最长匹配（`<<=`、`>>=`、`..<`、`..=`、`=>`、
  `->`、`==`、`!=`、`<=`、`>=`、复合赋值、移位等）；单字符
  `+-*/%<>=&|^~.,:;()[]{}`。对被 X 禁止的拼写复刻 stage0 诊断（`&&`、`||`、
  `++`、`--`、`..`/`..<`/`..=`/`...`、`<>`、`::`、`:=`、`<-`、`&^`、单个 `!`、
  反引号外的 `\`）；数学符号（U+2190..U+22FF、U+2A00..U+2AFF 等）给出与
  stage0 相同的提示。
- **换行与位置**：`\r\n`/`\n`/`\r` 各自产出一个 `newline` token；行号 1 基、
  列号按 UTF-8 字节计数；可选 UTF-8 BOM 被忽略（不改变行 1 列 1）。
- **错误返回**：`tokenize` 内部捕获 `Stage1LexError` 并返回
  `Result.error(problem: e)`，不向调用者抛出异常。

### 未实现 / 限制（词法部分）

- **Layout pass 未做**：当前输出原始 `newline` token，`;` 仍为 `operator`;
  将换行按“前一个 token 能否结束语句”、括号/方括号内换行忽略、`}` 后接
  `else`/`catch`/`finally` 不终止等规则折叠为 `statement_separator` 的工作
  属于 parser 层的 `stage1_layout`（后续里程碑）；`Stage1TokenKind.statement_separator`
  已预留。
- 标识符采用 stage0 实现规则（非 ASCII 除数学符号外均接受），并非 EBNF 草案
  里严格的 UNICODE_XID_START/XID_CONTINUE（这是 stage0 当前行为对齐的保守实现）。
- 插值表达式只保存源码片段 + 起始位置，不在此阶段递归词法化；解析器按需对
  片段再次调用 tokenizer。
- `\xHH` 追加原始字节（对应 X 运行时 `\xFF` 字节串语义），而 `\uHHHH` 按
  Unicode 标量 UTF-8 编码，二者不同（已在自测中覆盖）。
- 不支持 `\u{...}`（X 语法无此形式）；不支持嵌套块注释（与 stage0 一致，首个
  `*/` 结束注释）。
- 错误列号与 stage0 相同按 UTF-8 字节计；BOM 不计入列但计入标量 `offset`。
- 本阶段不检查 Unicode 标识符的 XID 类别、不做规范化（NFC/NFD 不统一），
  由源码原样保留。

## 3. X 语言当前缺口（stage1 编写中观察到的现状）

- `export` 可见性 / 模块私有符号强制与 `interface` 一致性检查：**进行中，由其它
  工作流处理**，本目录不假设已完成；stage1 模块目前所有函数/类型按公共名字
  前缀约定编写。
- 导入加载器只搜索 stdlib 目录（`X_STDLIB`、可执行文件祖先目录、cwd 祖先目录），
  不支持源文件相对目录的本地模块解析；因此本目录用 `generate_selftest.py`
  生成单文件 bundle 做零配置测试，模块导入路径通过 `X_STDLIB=compiler/stage1/src`
  验证。待加载器支持本地相对导入后，可去掉 bundle 步骤。
- 泛型仅为运行时动态类型（无静态单态化/约束检查）；默认参数仅支持下层的
  命名函数默认参数（匿名函数/函数值尚不支持默认参数值）；记录方法不能作为
  一等函数值；记录字段本身不能声明 `mutable`（可变性通过 `let mutable` 绑定 +
  `mutable self`/`mutable` 参数表达）。
- 字符串字面量里单个 `{`/`}` 须写成 `{{`/`}}`（词法与运行时的实际规则），
  写含花括号的测试期望值时须注意源码转义。
- 本目录源码通常不直接调用 `_runtime_*` 原语；例外：`stage1_main.x` 为 `x test`
  的 120 秒编译超时与每测试超时直接调用 `_runtime_process_{spawn_ex,close_stdin,try_wait,kill_tree,wait,read_stdout,read_stderr,destroy}`
  （stdlib `process.run` 不支持超时/杀进程树，且 stage1 前端尚不能实例化 `exec_ext`
  默认参数中的 `bytes`），其余模块仍不调用 `_runtime_*`。

## 4. 当前运行命令

在仓库根目录 `x-lang/` 下：

```bash
# 1) 零配置运行自包含 selftest（不需要 X_STDLIB）
./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lexer_selftest.x
# Unix 下可执行文件为 ./compiler/_build/default/bin/x

# 2) 修改 src 或模板后重新生成 bundle
python -I compiler/stage1/tools/generate_selftest.py
python -I compiler/stage1/tools/layout_generate_selftest.py
python -I compiler/stage1/tools/parser_generate_selftest.py
python -I compiler/stage1/tools/stdlib_loader_generate_selftest.py
python -I compiler/stage1/tools/driver_generate_selftest.py

# 3) 模块布局冒烟（验证 import stage1_lexer / stage1_token 与限定调用）
X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lexer_module_smoke.x

# 4) 标准库加载器 selftest 与模块冒烟
./compiler/_build/default/bin/x.exe run compiler/stage1/tests/stdlib_loader_selftest.x
X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/stdlib_loader_module_smoke.x

# 5) 降级 selftest 与模块冒烟
./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lower_selftest.x
X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lower_module_smoke.x

# 6) driver selftest 与模块冒烟（driver selftest 约 1 分钟）
./compiler/_build/default/bin/x.exe run compiler/stage1/tests/driver_selftest.x
X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/driver_module_smoke.x

# 7) 自举 fixed-point 验证（stage0 → stage1 → stage1'，约 2.5 分钟）
python -I compiler/stage1/tools/bootstrap_check.py
```

最近一次运行结果（2026-12-23）：`lexer_selftest.x` 退出码 0，输出：

```text
ok empty/eof
ok keywords
ok identifiers
ok numbers
ok strings
ok characters/raw
ok operators
ok comments/whitespace
smoke tokens: 7121, 857, 13191
stage1 lexer selftest: all checks passed
```

`lexer_module_smoke.x` 同样退出码 0（`stage1 lexer module smoke: all checks passed`）。
其中 smoke 部分通过 stdlib `filesystem.read_text` 读取
`compiler/stage1/src/stage1_lexer.x`、`stage1_token.x` 及 `tests/lexer_selftest.x`
并 tokenize（当前分别 7121 / 857 / 13191 个 token，>=1 且无错误）；若文件不可读
则退回内嵌源码片段仍做简化检查。

`stdlib_loader_selftest.x` 与 `stdlib_loader_module_smoke.x` 同样退出码 0（分别输出
`stage1 stdlib loader selftest: all checks passed` 与
`stage1 stdlib loader module smoke: all checks passed`）。

`lower_selftest.x`（约 31 秒，无 `X_STDLIB`）与 `lower_module_smoke.x` 同样退出码 0
（分别输出 `stage1 lower selftest: all checks passed` 与
`stage1 lower module smoke: all checks passed`）。开发期差分另覆盖
`compiler/tests/lexer_parser/fixtures/positive/*.x` 全部 19 个正例与
`test/language/*.x` 全部 5 个文件（含 `runtime_primitives_test.x`），与 OCaml `x xir`
输出逐字节一致。

`driver_selftest.x`（约 1 分钟，无 `X_STDLIB`）与 `driver_module_smoke.x`
（`X_STDLIB=compiler/stage1/src`）退出码 0（分别输出
`stage1 driver selftest: all checks passed` 与 `stage1 driver module smoke: all checks passed`）。
`driver_selftest.x` 还包含 `ok cli wave2 helpers` 段（`filter_globals`、`list`/`clean`/`init`
参数解析、路径与 `x.mod` 解析/渲染/JSON、`list` 收集、`clean` 安全判定、`init`/`new`
脚手架在临时目录的行为）、`ok build/run/test helpers` 段，以及本次新增的
`ok extended cli helpers`（`env` JSON 参数/排序/去重/转义、`clean -n`、`mod`/`work`
参数解析与工作区/tidy 辅助函数）和 `ok bench/profile helpers`（选项解析、计时文本/JSON
渲染、统计与 `json_failure`）段。

Wave 2/3 有界子集差分抽检（2026-12-24，stage0 构建的 stage1 可执行文件 vs `x.exe`，
文本经 CRLF/CR→LF 归一化；68/68 一致）：`list` 默认/JSON/自定义 `X_STDLIB`/目录/文件/
缺失路径/缺 stdlib/未知选项/多余参数/全局选项；`list -m` 根与嵌套查找/JSON/无 version/
缺失/格式错误（6 类）/-m 带 path；`clean` 不安全路径（cwd、`.`、空串、仓库根、stdlib 根、
盘符根、祖先）/非目录/不存在/`--dry-run`/删除/再次清理/符号链接拒绝/选项错误；`init`/`new`
默认/嵌套/尾随斜杠/空目录/非空拒绝/`--force`/文件目标/带空格目录/选项与全局选项/帮助。

### build/run/test 实现与差分（2026-12-24）

`stage1_main.x` / `stage1_driver.x` 在既有 CLI 基础上实现了 stage0 的 `build`、`run`、
`test`（含当时 stage0 新增的选项；stage0 文件在实现期间更新过，以下按更新后的行为对齐）：

- **`x build <file.x|pattern>`**：`-o`、`--emit c|xir|exe`、`--emit-c`、`--emit-xir`、
  `-O`/`--opt`（0/1/2/3/s）、`-g`/`--debug`、`--release`、`--target`（host 或五个支持的
  triple，否则 `unsupported target`）、`--cc`、`--cflags`、`--json`/`--message-format=json`、
  `-c/--compile-only`（默认 `<base>.o`）、`-S/--emit-asm`（默认 `<base>.s`）、
  `-n/--dry-run`、`-x`、`-a`（兼容空操作）、`-I <dir>`（前置导入搜索目录，可重复、
  校验目录存在）、`-v/--verbose`、`-h/--help`；参数错误/帮助文本与 stage0 逐字节一致
  （LF 归一化）。
- **C 编译器调用**：按 stage0 `Xcli_env.compile_argv` 配方生成 argv（默认 `zig cc`/`cc`，
  `X_CC`/`X_CFLAGS`，`-std=c23 -O<opt> -ffp-contract=off`，`-g`，用户 cflags，
  `-c`/`-S` 模式参数，非 host 时 `-target <triple>`，Windows/Unix 链接库）；`-n` 不调用
  C 编译器且不写输出（`--emit-c` 也不写）；`-x`/`-v`/全局 `-v` 按 stage0 规则打印命令，
  `--json` 在 `-n`/`-x`/verbose 时于成功末尾输出 `{"ok":true,"commands":[...]}`；临时
  C 文件目录用后删除；编译失败返回 C 编译器退出码（JSON 模式输出诊断）。
- **`x run <file.x>`**：`--` 后参数透传、旧式文件后裸参数透传、`--cc`、`--cflags`、
  `-O`/`--opt`、`-g`/`--debug`、`--release`、`-x`、`-I <dir>`、`-v/--verbose`、`-h/--help`；
  在临时目录生成 C/可执行文件，编译后运行并转发 stdout/stderr，返回程序退出码，
  结束清理临时目录。
- **`x test [paths...]`**：默认发现当前目录下 `*_test.x`（排序，跳过 `_build`/`.xcache`/`.git`），
  显式文件/目录递归，含 `...` 的参数按包 pattern 展开（跳过 `.`/`_` 开头目录）；支持
  `-run`/`-k`、`-skip <pattern>`（`-run` 之后按 basename/stem/module 排除）、
  `-shuffle off|on|seed`（Park-Miller Fisher-Yates 确定性洗牌；`on` 用单调时钟+进程号
  取 0..999999999 种子；人类模式首行 `-test.shuffle <seed>`，JSON 在 `failed` 后加
  `"shuffle_seed"` 字段，`-list` 按洗牌顺序打印）、`-short`（子进程环境
  `X_TEST_SHORT=1`，父进程临时设置并在子进程结束后恢复原值）、`-json`/`--json`/
  `--message-format=json`、`-timeout`、`-count`、`-list`、`-failfast`、
  `-c`（仅编译到当前目录 `<stem>.test[.exe]`，不运行、不比较 `.out`；成功人类行
  `ok   <file> -> <out> (Nms)`，JSON 条目多 `"output"` 字段；同名默认输出/`-o` 多选/
  `-o` 非文件路径等用法错误 exit 2）、`-o <path>`（仅配合 `-c`、要求恰好一个测试）、
  `-args [args...]`（停止选项解析，剩余参数原样传给每个测试程序）、
  `-exec "<prog> [args...]"`（按空格拆分，执行 `<prog> [args...] <test-exe> [test-args...]`；
  空命令/缺值 exit 2）、`-I <dir>`、`-v/--verbose`、`-q`（忽略）、`-h/--help`；每个测试经同一
  frontend/codegen/cc 管线，按 sibling `<name>.out` 归一化换行比较 stdout，无 `.out`
  时要求 exit 0，超时杀进程树（`_runtime_process_*` 原语），输出 JSON/人类摘要与失败消息
  格式对齐 stage0。全局选项过滤在首个 `-args` 前停止（`-args` 之后的内容不当作选项）。
- **验证结果**：
  - `driver_selftest.x`（重新生成）退出码 0，新增 `ok build/run/test helpers` 段，
    输出 `stage1 driver selftest: all checks passed`；`driver_module_smoke.x` 退出码 0，
    输出 `stage1 driver module smoke: all checks passed`。
  - 旧有 69 项 build/run 差分脚本在更新后仍 69/69 通过（错误/JSON/目标/emit-c/xir/
    probe argv/真实运行等）；新的扩展差分脚本 123/123 通过（build 新选项、模式、dry-run、
    JSON commands、`-x`/`-v`、多文件、legacy emit-c/xir、`-I` 导入；run 的 `-x`/`-v`/`-I`、
    参数与错误；test 的全部 fixture、filter、JSON、timeout、count、failfast、verbose、
    编译错误、路径与包 pattern 等，比较时归一化 CRLF、临时路径与 duration_ms）；另有
    5 项 test 编译错误/显式非 X 路径与 7 项 test 包 pattern 检查一致。
  - **已知限制**：`x run` 的子进程 stdin 不继承（`process.run` 传空 stdin），stdout/stderr
    先捕获后整体回放而非流式交替；找不到 C 编译器时 stage0 抛未捕获的 `Unix_error`，
    stage1 在 build/run 输出 `x: <message>` 并 exit 2，在 test 作为 `error: ...` 测试失败
    消息（运行时错误文案随 OS/locale 可能不同）；临时文件命名不同（stage0 `xcc*.c`/`xrun*.c`，
    stage1 `x-tmpdir-*/xcc.c`/`xrun.c`/`test.c`）；Windows 上 stage0 输出 CRLF、stage1 LF；
    test 捕获的非法 UTF-8 输出会变为空串；`x test` 的编译超时固定 120 秒；`check` 的包 pattern/`-I`、`mod`/`work`、`bench`/`profile` 与 `env --json`/`clean -n` 已补齐，见下一小节；`vet`/`doc` 与 test 新选项见下一小节；`fmt` 见 §4 的 fmt 小节。

### build/run `-C` 与 C 编译器透传选项（2026-12-24）

`stage1_driver.x` / `stage1_main.x` 补齐了 stage0 `build`/`run` 新增的 `-C <dir>` 与 C 编译器
透传选项（纯解析/argv 逻辑在 `stage1_driver.x`，文件 I/O 与进程执行仍留在 `stage1_main.x`；
未新增模块）：

- **`-C <dir>`**：复刻 `compiler/bin/x.ml` `parse_chdir`：仅接受为第一个命令选项（全局
  `-v/-q/--color` 可前置，包括顶层 `x -v build -C ...`），在选项解析期立即
  `os.change_directory`，因此后续 `-I`/`-isystem`/`-L` 相对目录校验、输入文件/包 pattern
  展开、`-o`/`--emit-c` 等输出路径、临时 C 文件输出与 `x run` 程序继承的 cwd 都以 `<dir>`
  为基准。错误文案与顺序逐字节对齐：缺值 ``option `-C` requires a value``、重复
  ``option `-C` may only be specified once``、非首位 ``option `-C` must be the first option``、
  空白值 ``option `-C` requires a non-empty directory``、不存在/非目录
  ``working directory `<dir>` does not exist or is not a directory``，chdir 系统调用失败为
  ``cannot change directory to `<dir>`: <runtime message>``；全部经 `fail_cmd`（stderr +
  命令帮助，exit 2）。
- **C 编译器透传**：复刻 `parse_c_passthrough` 的匹配顺序与校验：`-nostdinc`、`-pthread`、
  `-pipe`、`-w`；`-D`/`-U` 及其附着形式（非空 macro，规范化为单独 `-D <v>`/`-U <v>`）；
  `-isystem <dir>`（已存在系统包含目录）；`-L <dir>` 与 `-L<dir>`（已存在库目录，规范化
  为 `-L <v>`）；`-Xlinker <arg>`（非空 argument）；`-Wl,<arg>`/`-Wa,<arg>`/`-Wp,<arg>`
  （payload 非空，保留原 token）。空值/缺值/非目录等错误文案（含 `-D` 的 non-empty macro、
  `-isystem` 的 system include directory、`-L` 的 library directory、`-Wl,<arg>` 等）
  与 stage0 一致；透传参数按出现顺序累积。
- **argv 插入**：`stage1_driver_compile_argv_mode_passthrough`（及 link 包装
  `stage1_driver_compile_argv_passthrough`）严格按 `Xcli_env.compile_argv`：
  `pre @ target @ -std=c23 -O<opt> -ffp-contract=off [-g] @ cflags @ c_compile_args @ [-c|-S] @ <c_file> -o <out_file> @ c_link_args @ link libs`；
  `-c`/`-S` 模式下 link 透传参数也放在 `-o <out_file>` 之后（只是不追加默认链接库）。原有
  `stage1_driver_compile_argv_mode`/`stage1_driver_compile_argv` 保留为无透传包装，
  供 `test`/`bench`/`profile` 继续使用。
- **帮助**：`build --help`/`run --help` 更新为 stage0 当前文本（新增 `-C`、全部透传选项
  与末尾说明段；LF 归一化后逐字节一致）。
- **验证**：临时目录差分 86 项与 stage0 全部一致（`help build`/`build --help`/`run --help`/
  `-h`；build/run 的 25 组透传解析错误；`-n -x` 下带全部透传选项、`-c`、`-S`、`--target`、
  自定义 `--cc`/`--cflags` 的 C 编译器命令行逐字节一致；JSON 命令输出；`-C` 的缺值/空白/
  缺失/文件/非首位/重复/透传选项后等错误；`-C` 后相对 `-I` 校验、`--emit xir` 与包
  pattern 展开；`x run -C` 程序读取 `<dir>` 下相对文件；实际 `build -C` 产物写入 `<dir>`
  且可运行）；另验证实际 `build`/`run` 带 `-D`/`-w`/`-isystem`/`-L`/`-Xlinker`/`-Wl,`
  成功、`run` 程序 cwd 为 `<dir>`。`driver_selftest.x`（重新生成）新增透传解析/校验/
  argv 插入与 `-C` 解析/chdir/恢复断言，退出码 0；`driver_module_smoke.x` 退出码 0。
  限制：`-C` chdir 失败文案中的系统错误来自 X 运行时（与 stage0 `Sys_error` 在常见
  OS 上措辞可能不同，且非英文 locale 下本地化）；stage1 与 stage0 的临时 C 文件路径不同
  （仅影响实际失败诊断中的文件名）；stage0 的 `check`/`test` 本身不支持
  `-C` 或 C 透传选项，故这些命令保持原样（`fmt` 见 §4 的 fmt 小节）。
- **自举复验**：本次修改后重跑 `python -I compiler/stage1/tools/bootstrap_check.py`
  （2026-12-24，退出码 0，输出 `bootstrap check: all checks passed`）：stage0 构建
  `stage1_main.x` 64.29 s（C 16,987,035 字节，sha256 `5d349b92c5356368...`，可执行文件
  4,705,792 字节）；既有 step 1b CLI 对齐、14 个样例 emit-c 逐字节一致、stage1 自编译
  `stage1_main.x` 与 stage0 逐字节一致（7.33 s，16,987,035 字节）、用 stage1 生成的 C
  编译出 stage1'（61.64 s，4,705,792 字节）并再次自编译逐字节一致，以及 `xir` 逐字节一致
  均通过。`bootstrap_check.py` 仍只做既有 Wave 1 CLI 对齐，不直接覆盖本次 `-C`/透传选项
  （由上述差分与 selftest 覆盖）。

### vet -C 与第二批 C 编译器透传选项（2026-12-24）

本批补齐 stage0 剩余的两个易对齐 CLI 缺口（纯解析/argv 逻辑在 `stage1_driver.x`，帮助文本
与退出码在 `stage1_main.x`；未新增模块）：

- **`x vet -C <dir>`**：`stage1_driver_parse_vet_args` 复用 `stage1_driver_parse_chdir_step`
  （与 build/run 相同的校验/chdir 实现），复刻 `compiler/lib/xcli_vet.ml` 的解析顺序：
  `-C` 仅接受为第一个命令选项（全局 `-v`/`-q`/`--color` 由 `stage1_driver_filter_globals`
  预先剥离，可前置），在任何文件、`--json` 或 `--message-format` 参数之后出现报
  ``option `-C` must be the first option``；重复报 ``option `-C` may only be specified once``；
  缺值 ``option `-C` requires a value``；空/空白值 ``option `-C` requires a non-empty directory``；
  不存在/非目录 ``working directory `<dir>` does not exist or is not a directory``（chdir
  系统调用失败为 ``cannot change directory to `<dir>`: <runtime message>``）。校验成功立即
  `os.change_directory`，之后包 pattern 展开（重新读取 cwd）与输入文件读取均以 `<dir>` 为
  基准；错误经 `fail_cmd`（stderr + `vet --help`，exit 2），`-h`/`--help` 先出现时优先于
  后续错误。`stage1_main_vet_help` 更新为 stage0 当前文本（LF 归一化后逐字节一致），
  通用用法中的 `x vet` 行同步加上 `[-C <dir>]`。
- **第二批 C 编译器透传**（`build` 与 `run` 共用 `stage1_driver_parse_c_passthrough_step`）：
  严格复刻 `compiler/bin/x.ml` `parse_c_passthrough` 的匹配顺序与校验：
  - `-include <file>`/`-imacros <file>`：非空且必须存在且不是目录（空值
    ``option `-include` requires a non-empty file``；缺失/目录为
    ``include file `<v>` does not exist or is not a file`` /
    ``macro include file `<v>` does not exist or is not a file``）；
  - `-iquote`/`-idirafter`/`-isystem-after`/`-isysroot <dir>`：非空且为已存在目录（错误
    ``quote include directory ...``/``after include directory ...``/
    ``system include after directory ...``/``sysroot directory ...``）；
  - `-march=<v>`/`-mtune=<v>`/`-mcpu=<v>`/`-fvisibility=<v>`：`<v>` trim 后非空（错误
    ``option `-march=<value>` requires a non-empty value`` 等），原 token 逐字转发；缺少
    `=` 的裸形式（`-march`/`-mtune`/`-mcpu`/`-fvisibility`，即使后面跟了值）报
    ``option `-march` requires a value (use -march=<value>)`` 等；
  - 16 个布尔 flag（`-ffreestanding`、`-fno-builtin`、`-fcommon`、`-fno-common`、
    `-fomit-frame-pointer`、`-fstack-protector`、`-fstack-protector-strong`、
    `-fstack-protector-all`、`-fno-stack-protector`、`-nostdlibinc`、`-nobuiltininc`、
    `-ffunction-sections`、`-fdata-sections`、`-fno-plt`、`-pedantic`、
    `-Qunused-arguments`，大小写敏感）逐字转发；
  - 全部选项按出现顺序逐一验证，任一项失败立即 exit 2；转发参数按出现顺序累积进
    `c_compile_args`，在 `compile_argv_mode_passthrough` 中插入到用户 `--cflags` 之后、生成
    的 C 输入之前（`-L`/`-Xlinker`/`-Wl,` 等 link 透传仍位于 `-o <out>` 之后）；`run` 中
    `--` 之后的同名参数仍作为程序参数，不参与透传解析。
- **帮助**：`build --help`/`run --help`/`vet --help`（及 `help <cmd>`）更新为 stage0 当前
  文本：`-C <dir>` 行、第二批选项/布尔 flag 段与末尾说明段在 LF 归一化后逐字节一致
  （LF 归一化后 build 6,812 字节、run 4,100 字节、vet 1,476 字节；Windows 上 stage0 原文
  为 CRLF，对应 6,927/4,171/1,508 字节，stage1 输出 LF）。
- **验证**：临时目录差分抽检共 148 项（stage0 `x.exe` vs stage0 构建的 stage1 可执行文件，
  统一 CRLF→LF、临时 C 文件路径归一化后比较退出码/stdout/stderr，全部一致）：
  - `vet -C` 26 项：成功静默/JSON/警告/解析错误/缺文件、`-C` 后包 pattern（`.`、`./...`、
    `./none...`、深层目录）、相对路径解析、`-C` 前后的全局 `-v`/`--color=never`、非法
    `--color`、`--json`/`--message-format`/文件之后的非首位错误、重复、缺值、空/空白、
    不存在/普通文件路径、`--bogus`、`-C -h`（把 `-h` 当作目录值）以及 `-h` 与错误相对顺序；
  - 透传 122 项：全部 16 个布尔 flag 单独与组合（`build`/`run` 解析各一轮）、10 个新选项
    单独/混合顺序/重复、`build` 与 `run` 的缺值/空值/缺失/目录-文件错配/`=` 空值/裸形式带值
    错误、`--` 后不解析、`-C` 后相对 `-include`/`-iquote` 等校验与解析、`-n -x` 下混合新旧
    透传的完整命令行逐字节一致、`run -x` 实际编译运行命令与输出一致（临时路径归一化）。
  - `driver_selftest.x`（重新生成）退出码 0：`ok build/run/test helpers` 新增第二批透传的
    全量解析/顺序/argv 插入/16 flag 循环/逐项校验错误与 `run` 行为断言，`ok vet/doc helpers`
    新增 `-C` 解析/错误次序/chdir 应用与恢复断言；`driver_module_smoke.x` 退出码 0。
- **自举复验**：本批修改后重跑 `python -I compiler/stage1/tools/bootstrap_check.py`（2026-12-24，
  退出码 0，输出 `bootstrap check: all checks passed`）：stage0 构建 `stage1_main.x` 67.37 s
  （C 17,170,112 字节，sha256 `08a20a3d0b5e64cb...`，可执行文件 4,777,472 字节）；step 1b
  既有 CLI 对齐（`version --short`、`help`、`env` 键、`check` 正负例人类/JSON 与缺文件）
  全部通过；9 个 `lower_codegen` 正例 + 5 个 `test/language` 正例 emit-c 与 stage0 逐字节
  一致；固定点：stage1 `emit-c stage1_main.x` 8.32 s 生成 17,170,112 字节（与 stage0 同
  sha256），编译该 C 68.04 s 得到 stage1'（4,777,472 字节，`version` 为 `x 0.1.0 (stage1 X)`），
  stage1' 再次 `emit-c stage1_main.x` 8.31 s 与 stage1 逐字节一致（同 sha256），14 个样例
  emit-c 与 `xir mutability.x`（1,731 字节）在 stage0/stage1/stage1' 间逐字节一致。
  `bootstrap_check.py` 未修改，其 step 1b 仍不直接覆盖本批 `vet -C`/透传选项（由差分与
  selftest 覆盖）。
- **限制**：`-C` chdir 失败文案中的系统错误来自 X 运行时（与 stage0 `Sys_error` 在常见平台
  一致，非英文 locale 下可能本地化）；临时 C 文件路径命名仍不同（仅影响实际失败诊断中的
  文件名）；stage0 的 `check`/`test`/`doc` 等命令本身不支持 `-C` 或 C 透传选项，保持原样；
  `bootstrap_check.py` 的 CLI 对齐检查（step 1b）仍未
  直接覆盖本批选项（由上述差分与 selftest 覆盖）；`fmt` 在后续实现，见 §4 的 fmt 小节。

### vet/doc 与 test 新选项实现与差分（2026-12-24）

`stage1_driver.x` / `stage1_main.x` 在同日补齐了 stage0 的 `vet`、`doc` 与 `test` 新选项
（纯逻辑放在 `stage1_driver.x` 以便打包进 `driver_selftest.x`，文件 I/O/进程执行与退出码
留在 `stage1_main.x`；未新增模块）：

- **`x vet <file.x|pattern>... [--json]`**（随后补充 `-C <dir>`，见上一小节）：复刻 `compiler/lib/xcli_vet.ml` 的解析参数
  （`--json`、`--message-format json`/`--message-format=json`、`-h/--help`、非法格式/未知选项/
  缺文件 exit 2）、包 pattern 展开（`xcli_pkg.is_pattern_arg`/`expand_files`，pattern 错误或空
  匹配 `x vet: ...` 写 stderr 并 exit 2，JSON 模式同样如此）和逐文件处理（读取失败为
  `had_missing` 诊断 line 0/column 0，人类模式 `x: <path>: <reason>`，exit 2；解析错误
  按 `report_error` 格式/JSON error 诊断，exit 1；警告写 `file:line:col: warning: msg`，
  JSON 为 `{"ok":...,"diagnostics":[...]}`，exit 0/1/2）。规则完整覆盖 `xcli_vet.ml`：
  混合优先级链（移位与加减、位运算与移位、位运算与比较、`and`/`or`；左右子节点均检查；
  嵌套比较仅对 `< <= > >=` 外层检查，`in`/`==` 等只参与嵌套判断）、不可达语句（每个块
  `return`/`throw`/`break`/`continue` 后仅报告第一条，仍继续遍历该语句内部；`labeled`、
  `if`/`when`/`try`/`for`/`while`/`loop`/`concurrently`/`wait for any`、匿名函数、默认参数、
  record/interface 方法、常量、字符串插值、map/list/tuple/slice/调用参数等全部 AST 路径与
  遍历顺序一致），并按 `(line, column)` 稳定排序、保持同位置发现顺序。括号回溯按 UTF-8
  **字节**构造行首偏移（`bytes.from_string` + `bytes.get`），与 OCaml 的 `String.length`/
  字节列语义一致（含非 ASCII 行前/行内偏移与 CRLF 源码）。
- **`x doc <file.x> [-o out.md] [--all]`**：复刻 `compiler/lib/xcli_doc.ml`：参数
  （`--all`、`-o` 缺值/未知选项/多余参数/缺文件 exit 2；`-h/--help`）、读取/解析错误格式
  与退出码（读取失败 `x: <path>: <reason>` exit 2；解析错误 `file:line:col: error:` + 源行 +
  `^` exit 1）、`--all`/模块 `export` 列表过滤（`decl_exports` 为空即 legacy 全公开；
  函数/record/choice/interface 用各自 export 标志，newtype/alias/constant 查 `decl_exports`）、
  Markdown 结构（`# module <name>`、`Summary: N declarations (...)`、`## <kind> <name>`、
  ` ```x ` 签名块、段落间空行与末尾 LF）、签名渲染（类型用 `stage1_ast_type_text`，与
  `Ast.string_of_type` 对齐；表达式覆盖字面量/字符串转义与插值/字符 `'\u{HEX}'`/浮点 `%g`/
  raw string/list/tuple/map/slice `from`/`until`/`through`/range `until`/`through`/call 命名参数/
  method/member/index/unary/is/as/anon func/Channel；`%g` 复用并扩展到带符号的
  `stage1_driver_doc_float_text`）、紧邻声明上方的连续 `///`/`//` 注释提取（OCaml
  `String.trim` 的 ASCII 空白集、去 `///`/`//` 后最多去一个空格、首尾空文档行去除、保留
  中间空行、非注释/空行终止）。
- **`x test` 新选项**：`-skip`（`-run` 后过滤；全被跳过报
  `all tests skipped by pattern ...`）、`-shuffle off|on|seed`（`off` 默认；`seed` 用
  Park-Miller + Fisher-Yates（`(48271*state) mod 2147483647`）与 stage0 逐项一致；`on` 在
  stage1 用 `time.monotonic().nanoseconds + os.process_id()` 取模 1e9 生成种子；`-list` 打印
  洗牌顺序；人类先打 `-test.shuffle <seed>`，JSON 在 `failed` 后插 `"shuffle_seed"`；非法值
  消息与 stage0 一致）、`-short`（子进程 `X_TEST_SHORT=1`；因为 X 运行时 spawn 继承父环境，
  在每次运行子进程前临时 `os.set_environment("X_TEST_SHORT","1")` 并保存/恢复原值（覆盖
  父环境已有 `0`/`1`；`-c` 不设置；不影响编译 cc 子进程））、`-c`（`compile_only_test` 与
  `execute_test` 共用 `stage1_main_test_compile`，默认输出 `<stem>.test[.exe]` 于 cwd，
  `-o <path>` 仅配合 `-c` 且要求单个测试、空路径/目录路径/重复默认输出均 exit 2；输出
  人类 `ok   <file> -> <out> (Nms)` 与 JSON `"output"` 字段）、`-args`（停止选项解析，剩余
  参数原样进入 `program_args`；`stage1_main_handle_test` 的全局选项过滤也在首个 `-args` 停止，
  保证 `-args -v --bogus x` 不被消费）、`-exec "<prog> [args...]"`（用
  `stage1_driver_split_words` 按 stage0 `Xcli_env.split_words` 拆分，空命令/缺值 exit 2；
  执行 `<prog> [args...] <test-exe> [test-args...]`，verbose `run <file>: <command_line>`
  含完整命令）。`parse_test_args` 新增字段并保持值校验顺序（先输出校验，再 `-c`+`-list`
  冲突），`Stage1DriverTestOutcome` 增加 `has_output`/`output`，JSON/人类渲染相应扩展。
- **帮助与 CLI**：`stage1_main_usage_text` 增列 `vet`/`doc` 命令与说明；`help_for` 注册
  `vet`/`doc`；`test`/`vet`/`doc` 的帮助文本从 stage0 当前输出逐字节复制（按 LF 归一化
  比较；先前 `test --help` 中的 “stage0-only (not mirrored by stage1)” 陈旧说明已从
  stage0 与 stage1 帮助中同步移除）。`vet`/`doc` 分发前用 `filter_globals` 处理
  `-v/-q/--color`（非法全局选项 exit 2 并打印对应命令帮助），`test` 在 `-args` 前处理。
- **差分结果**（比较前把 CRLF/CR 归一化为 LF；JSON 归一化 `duration_ms`，文本归一化
  `(Nms)` 与临时目录/包装日志路径）：`vet` 在 `clean`/`warn`/`unreachable`、综合 AST fixture
  （54 条警告，覆盖所有规则/表达式/语句/插值/默认参数/方法/常量）、UTF-8 与 CRLF fixture、
  29 项参数/pattern/JSON/缺文件/多文件/错误、4 项相对 cwd pattern 上全部一致（含退出码、
  stderr/stdout、JSON 字节）；`doc` 在 `api.x`（默认/`--all`/`-o`）、复杂 fixture（38 个声明、
  各种表达式/字面量/导出/legacy/空模块/CRLF/Unicode/`--all`）、22 项 CLI/错误、13 项类型签名
  与 `-o` 边界、以及浮点 `%g`/字符/字符串边界 fixture 上全部一致；`test` 的列表/过滤/洗牌
  26 项、精确种子置换 4 组、`-short` 13 项、`-args`/全局选项 5 项、`-exec` 6 项+缺失包装
  结构检查（FAIL + `error:`）、`-c` 18 项（含默认/`-o`/JSON/多文件/编译失败/重复输出/用法
  校验/洗牌/`-short` 忽略/verbose 及生成二进制运行）、timeout 3 项、skip/run/shuffle-on
  结构检查全部一致；仅 `duration_ms` 数值、临时目录名、`-shuffle on` 随机种子、
  `-exec` 缺失包装时运行时 OS 错误文案（Windows 非 UTF-8 locale 下 stage1 运行时消息
  乱码，stage0 为 `No such file or directory (create_process ...)`）不同。
- **自测**：`driver_selftest.x`（重新生成）新增 `ok vet/doc helpers` 段，退出码 0，
  输出 `stage1 driver selftest: all checks passed`（覆盖 vet 参数/规则/括号与非 ASCII 字节列/
  解析错误、doc 参数/渲染/注释/导出/`--all`/字面量转义与浮点/解析错误、test 新选项解析/
  洗牌置换/输出字段/JSON `shuffle_seed`）；`driver_module_smoke.x` 退出码 0 输出
  `stage1 driver module smoke: all checks passed`。
- **已知限制（vet/doc/测试新选项）**：stage1 解析器现已支持内联 `asm(...)`/`naked_asm(...)`
  表达式与顶层 `asm` 声明：`vet` 遍历内联汇编的 outputs/inputs 操作数，`doc` 解析并忽略
  顶层 `asm`，并把内联汇编渲染为 `asm("...")`（与 stage0 的 `DGlobalAsm`/`EInlineAsm`
  行为对齐）；`vet` 的 `Failure`/`Sys_error` 分支在 stage1 解析返回 `Result` 模型下不可达；
  CRLF 源码的 `vet` 解析错误源行在 Windows 上 stage0 文本模式输出 `\r\r\n`、stage1 输出
  `\r\n`（`tr -d '\r'` 后一致，属于既有行尾差异）；stage1 用 `filesystem.read_text` 读取
  源码要求有效 UTF-8，stage0 按原始字节解析，非法 UTF-8 源文件的诊断可能不同；`-shuffle on`
  的随机种子来源与 stage0 `Random.self_init` 不同，但范围相同且同一运行内与置换一致；
  `-short` 通过临时修改父进程环境实现，测试顺序执行时安全；`-c` 生成的默认/`-o` 产物留在
  cwd（与 stage0 相同），`-outputdir` 见 §4 新小节；JSON/人类输出的 `output` 路径按平台
  `.exe` 规则解析。

本次增补（vet/doc/test 新选项）后重跑 `python -I compiler/stage1/tools/bootstrap_check.py`
（2026-12-24，退出码 0，`bootstrap check: all checks passed`）：

- stage0 构建 `stage1_main.x`：59.91 s，`--emit-c` 输出 16,879,793 字节（sha256
  `f0bb7f8a015fd7f9...`），可执行文件 4,666,368 字节；step 1b 既有 CLI 对齐检查全部通过；
- 9 个 `lower_codegen` 正例 + 5 个 `test/language` 正例的 emit-c 与 stage0 仍逐字节一致；
- 固定点：stage1 `emit-c stage1_main.x` 7.30 s 生成 16,879,793 字节（与 stage0 逐字节一致）；
  编译该 C 58.45 s 得到 stage1'（4,666,368 字节，`version` 为 `x 0.1.0 (stage1 X)`）；
  stage1' 再次 `emit-c stage1_main.x` 7.12 s 与 stage1 逐字节一致（同一 sha256），14 个样例的
  emit-c 与 `xir mutability.x`（1,731 字节）在 stage0/stage1/stage1' 间逐字节一致。

自举验证（2026-12-24，`python -I compiler/stage1/tools/bootstrap_check.py`，退出码 0，全部通过）：

- stage0 构建 `stage1_main.x`（`X_STDLIB=compiler/stage1/src`，cwd=仓库根）：54.71 s，
  `--emit-c` 输出 15,057,035 字节（sha256 `f3257679636a5728...`），可执行文件 3,785,216 字节；
- CLI 对齐（step 1b，全部通过，比较前把行尾归一化为 LF）：`version --short` 与 stage0 一致；
  `help` 退出 0 且列出 `emit-c`/`xir`/`check`/`env`/`version`/`help`，无参数输出与 `help`
  相同，`help <cmd>` 与 `<cmd> --help` 相同（`help help` 输出 `x help [command]`）；`env`
  键与 stage0 同名同序（`XROOT,XVERSION,XSTDLIB,XCACHE,XCC,XCFLAGS,XOS,XARCH,XTARGET`）；
  `check` 正例 `mutability.x` 静默 exit 0，`--json`/`--message-format=json` 与 stage0 字节一致
  （`{"ok":true,"diagnostics":[]}\n`）；负例 `unknown_name.x` 人类 stderr 与 stage0 逐字节一致
  （`2:11`，消息为 `unknown name` 加 `does_not_exist`，含源行与 `^`），JSON 与 stage0 逐字节一致
  （line 2, column 11）；缺文件人类模式 exit 2（`x: <path>: <reason>`，含 `No such file`），
  JSON 模式 exit 2 且诊断为 line 0/column 0；
- 9 个 `lower_codegen` 正例 + 5 个 `test/language` 正例（共 14 个）：stage1 `emit-c` 与
  stage0 `build --emit-c` 逐字节一致（C 大小 1,074,550–1,789,768 字节；stage1 单次 0.02–0.17 s，
  stage0 0.03–0.12 s）；
- 固定点：stage1 `emit-c stage1_main.x` 6.76 s 生成 15,057,035 字节 C，与 stage0 输出逐字节一致；
  用 stage0 同配方 `zig cc -std=c23 -O3 -ffp-contract=off` 编译该 C 52.14 s 得到 stage1'
  （3,785,216 字节），stage1' `version` 输出 `x 0.1.0 (stage1 X)`；stage1' 再次
  `emit-c stage1_main.x`（6.93 s）与 stage1 输出逐字节一致（同一 sha256），对上述 14 个样例的
  `emit-c` 亦与 stage0/stage1 逐字节一致；`xir` 对 `mutability.x` 在 stage0/stage1/stage1'
  逐字节一致（1,731 字节）。

实现 `build`/`run`/`test` 后的重跑（2026-12-24，`python -I compiler/stage1/tools/bootstrap_check.py`，
退出码 0，`bootstrap check: all checks passed`；此前数字为加入 build/run/test 前的旧记录）：

- stage0 构建 `stage1_main.x`：61.99 s，`--emit-c` 输出 15,825,026 字节
  （sha256 `a0a61830998e694e...`），stage1 可执行文件 4,158,976 字节；step 1b 的既有 CLI
  对齐检查全部通过；
- 9 个 `lower_codegen` 正例 + 5 个 `test/language` 正例的 `emit-c` 与 stage0 仍逐字节一致；
- 固定点：stage1 `emit-c stage1_main.x` 7.67 s 生成 15,825,026 字节 C，与 stage0 逐字节一致；
  用 stage0 同配方编译 59.97 s 得到 stage1'（4,158,976 字节，`version` 为 `x 0.1.0 (stage1 X)`）；
  stage1' 再次 `emit-c stage1_main.x` 7.38 s 与 stage1 输出逐字节一致（同一 sha256），
  14 个样例的 `emit-c` 与 `xir`（`mutability.x`，1,731 字节）与 stage0/stage1 逐字节一致。

### test 完整选项（-fullpath/-x/-vet/-parallel/-p）实现与差分（2026-12-24）

`stage1_driver.x` / `stage1_main.x` 补齐 stage0 `x test` 剩余选项；至此 `x test`
的选项与 stage0 当前实现一致，`test --help` 文本按 LF 归一化逐字节相同：

- **`-fullpath`**：在发现/过滤/空集检查之后、`-c` 输出校验与洗牌之前，将每个选中测试的
  `display` 替换为 `stage1_driver_absolute_posix(tc.fs_path)`（源路径/`.out` 查找不变），
  因此 `-list`、人类 `ok`/`FAIL` 行、`-x`/`-v` 命令行的 `compile <file>`/`run <file>`、
  JSON `"file"` 字段、`-vet` 诊断文件与 `-c` 重复默认输出错误信息均使用绝对路径。
- **`-x`**：新增 `Stage1DriverTestArgs.print_commands`；`Stage1DriverTestOutcome` 新增
  `commands` 字段，编译前记录 `compile <file>: <cc command line>`、每次运行前记录
  `run <file>: <command line>`（记录时间顺序；编译失败/运行失败也保留已记录命令）。
  人类模式在 `-v` 或 `-x` 且非 `--json` 时打印命令行（`-x` 不打印捕获输出块，`-v` 仍打印）；
  `--json` 且 `-x` 时每个测试条目在 `output`（若有）之后追加 `"commands":[...]`（空数组
  也输出，字段顺序与 stage0 相同）；`stage1_driver_test_render_json_with_seed` 新增
  `include_commands` 参数（`render_json` 包装保持 false）。
- **`-vet off|list|all` / `-vet=value`**：新增 `Stage1DriverVetMode`（默认 `vet_off`）与
  参数解析（非法值 `invalid vet value \`<v>\` (expected off, list, or all)`、缺值
  `option \`-vet\` requires a value`）。`stage1_driver_test_vet_check` 复刻
  `xcli_test.ml` `vet_check`：先 `stage1_parser_parse`，解析错误为
  `vet: <display>:<line>:<col>: error: <msg>`；否则调用
  `stage1_driver_vet_collect`，每条诊断按 `file:line:col: severity: message` 用 `\n`
  连接，整串只前缀一次 `vet: `（与 stage0 相同：仅首行带 `vet: ` 前缀）。在
  `execute_test`/`compile_only_test` 创建临时目录与编译**之前**检查；任何诊断使测试失败
  （`exit_code` -1，JSON `message` 为该 `vet:` 文本，人类 `FAIL` 行缩进列出），
  `-list` 不执行 vet，`off` 不读文件；`list`/`all` 同义运行全部解析规则。
- **`-parallel <n>` / `-p <n>`（及 `-parallel=n` / `-p=n`）**：解析用
  `stage1_driver_parse_positive_option`（复刻 `int_of_string_opt` 后 `>=1` 及
  `invalid -parallel value ...`/`invalid -p value ...` 文案与缺值错误，默认 1）。
  `parallel == 1` 保持原顺序执行；`parallel > 1` 走 `stage1_main_execute_parallel`：
  启动 `min(n, tests.length())` 个 X `concurrently` 工作线程，共享运行在运行时锁下的
  单调 `next_index` 领取测试编号（按选择顺序启动、最多 n 个在途），每个工作线程调用同一
  个 `execute_test`/`compile_only_test`（含 vet、`-x`/`-v` 命令记录、`.out` 比较、超时与
  `_runtime_process_*` 捕获），结果写入按索引预分配的共享数组并通过 `Channel<integer>`
  发送完成编号；主线程收齐全部 `-1` 哨兵后按 0..started-1 输出，因此人类/JSON 结果顺序
  始终为选择顺序。`-failfast` 由共享 `stop_now` 在完成失败后阻止新测试领取（已运行测试
  完成并输出）；支持 `-c`、`-vet`、`-x`、`-fullpath`。与 stage0 相同，`total`/摘要只
  统计已启动/完成的测试。
- **帮助与 CLI**：`stage1_main_test_help` 逐字节更新为 stage0 当前 `x test --help` 文本
  （含 `-fullpath`/`-x`/`-vet`/`-parallel`/`-p` 与 JSON/vet/-x 说明）；
  `test --help`、`test -h`、`help test` 三者在 LF 归一化后与 stage0 逐字节一致
  （6,078 字节）。
- **自测与验证**：
  - `tests/driver_selftest_body.x` 扩展并重新生成 `tests/driver_selftest.x`：覆盖默认
    字段（`fullpath`/`print_commands`/`vet_mode=off`/`parallel=1`）、各新选项解析与精确
    错误文案（`-vet` 缺值/非法/`-vet=` 空值、`-parallel` 缺值/零/附着非法、
    `-p` 缺值/负数、`-parallel=`/`-p=` 附着、vet enabled 三态）、outcome JSON 的
    `commands`（空/非空、紧随 `output`）、`render_json_with_seed(..., include_commands)`、
    `stage1_driver_test_vet_check` 多行 warning（仅首行 `vet: ` 前缀）/解析错误/clean
    无诊断；退出码 0，输出 `stage1 driver selftest: all checks passed`。
    `driver_module_smoke.x` 退出码 0，输出 `stage1 driver module smoke: all checks passed`。
  - 临时目录差分 32 项（`-list`/`-list -fullpath`、普通与 `-fullpath` JSON、`-x` 人类与
    JSON、`-v`、`-vet off/list/all` 警告/解析错误/clean/`-list` 不 vet、失败与编译错误的
    `-fullpath`/`-x` JSON、`-parallel 2`/`-p 3`/`-parallel=2` 的 JSON/`-x`/`-fullpath`、
    `-parallel 2 -c` 人类与 JSON、`-c -o`、全部缺值/非法值 usage 错误与混合组合），在
    CRLF、`duration_ms`、`(Nms)`、临时目录名与 cc 临时路径（`xtest*`/`x-tmpdir-*`）归一化
    后，stage0/stage1 的退出码、stdout、stderr **0 失配**；另有 `-parallel 2 -failfast`
    对 `[fail_test, slow1..4]` 均输出 `total=2`（fail + slow1，slow2..4 未启动）且归一化
    后逐字节一致。
  - 真实并发现测（stage1）：4 个简单测试（无 import）`-parallel 1` 4.37 s、
    `-parallel 2` 2.45 s、`-parallel 4` 1.51 s；4 个 `import time` 慢测试
    `-parallel 1` 22.64 s、`-parallel 4` 17.41 s（frontend 占主导，见下方限制）。
  - 用 stage0 一次性构建 stage1 可执行文件（`X_STDLIB=compiler/stage1/src x build
    compiler/stage1/src/stage1_main.x --emit-c <tmp>/stage1.c -o <tmp>/stage1.exe`，
    66.6 s，C 17,076,788 字节，exe 4,745,728 字节）后：
    `X_BIN=<stage1.exe> python -I test/language/run.py` **8/8 通过**（5 正例 +
    3 负例，含 `concurrency_test.x` 与负例诊断）；精选 8 个 `test/stdlib` 测试经
    stage1 `x test ... -parallel 2 -json` **8/8 通过**（`asctab_test`、`cmp_test`、
    `doclink_test`、`hash_more_test`、`html_test`、`testx_test`、`unicodex_test`、
    `verify_adler32_test`，退出码 0，结果按选择顺序输出）。
  - 完整 `test/stdlib`（2026-12-24，stage1 构建 72 s，exe 5,080,576 字节）：`X_BIN=<stage1.exe>
    python -I -u test/stdlib/run.py` **431/434 通过**（3702 s）；3 个失败均为已记录的
    stage1 解析器限制——不支持顶层 `asm` 声明（`asmx_test` 自身，`gosyswin_test` 与
    `platform_research_fixes_test` 经 `gowinffi.x:63` 的顶层 `asm`）；stage0 下三者均通过。
    随后 2026-12-24 实现顶层/内联/裸汇编后，这 3 项经最终 stage1 构建单独复验全部通过
    （`ok 3  failed 0`），且其 stage1 emit-c 与 stage0 逐字节一致。随后用最终 stage1
    构建（C 18,074,426 字节、exe 5,156,864 字节）重跑完整 `test/stdlib`：
    `X_BIN=<stage1.exe> python -I -u test/stdlib/run.py` **434/434 通过**（2026-12-24，
    约 60 分钟，退出码 0）。
  - 自举：`python -I compiler/stage1/tools/bootstrap_check.py` 退出码 0
    （`bootstrap check: all checks passed`）：stage0 构建 62.48 s，C 17,076,788 字节
    （sha256 `8a467e5acde13c96...`），exe 4,745,728 字节；step 1b 既有 CLI 对齐通过；
    14 个样例 `emit-c` 逐字节一致；stage1 `emit-c stage1_main.x` 7.36 s 与 stage0
    逐字节一致，编译 stage1' 61.57 s（4,745,728 字节），stage1' 自编译 C 7.68 s 同一
    sha256，14 个样例与 `xir mutability.x`（1,731 字节）逐字节一致。
- **限制与已知差异**：X 运行时是单 GIL（阻塞 I/O/等待时释放），`concurrently` 工作线程
  的 frontend lower/codegen 等纯 X 计算被 GIL 串行化（stage0 也在单个调度进程同步做
  frontend，这一点一致），C 编译器子进程、测试进程与流读取线程可并发运行；因此
  frontend 占比高的测试并行加速有限，且并行模式 `duration_ms` 可能包含等待 GIL 的
  时间（stage0 并行 `duration_ms` 也非确定值，差分时已归一化）。并行 `-x` 的命令行由
  各工作线程直接写 stdout（`io.write_text` 每次写整行），极端大输出下理论上存在字节级
  交错风险（stage0 单进程打印不会交错）；结果顺序、计数、错误文案与命令内容一致。
  `-vet` 读文件失败文案来自 X 运行时 `Error.message`（stage0 为 `Sys_error`，常见平台
  一致）；内联/全局汇编与 `-vet` 的交互已在后续 asm 支持批次补齐（见 §4 新小节）；
  `vet -C <dir>` 在下一批补齐（见 §4 的 vet -C 与第二批透传小节），此处当时的 `x vet`
  仍是原语法的 `x vet <file.x>... [--json]`；`fmt` 随后实现，见 §4 的 fmt 小节。

### env JSON / clean -n / check 扩展 / mod / work / bench / profile（2026-12-24）

- **`x env [NAME...] [--json|-json]`**：`-json` 与 `--json` 等价，可出现在 NAME 前后；
  JSON 为单行对象（键按 `String.compare` 排序并去重，值经 `xcli_json.escape` 转义，
  尾随 LF）；无 NAME 输出全部 9 项，NAME 只输出所给值（排序/去重后），未知变量按
  `fail_cmd` 写 `x env: unknown variable ...` + `env --help` 并 exit 2；帮助文本与
  stage0 逐字节一致。同时修复 `stage1_driver_env_ancestors` 在盘符根（如 `C:\`）后
  多追加 `.` 候选的问题（Windows 上从仓库根运行时会误把 `XROOT` 解析成 `.`）；
  现在 `x env`/`--json` 的 `XROOT`/`XCACHE`/`XSTDLIB` 与 stage0 一致。
- **`x clean -n`**：`-n` 为 `--dry-run` 别名（可重复）；帮助文本改为 stage0 的
  `-n, --dry-run` 行并对齐 `-h, --help` 缩进。
- **`x check -I <dir>` 与包 pattern**：`-I dir`/`-Idir` 可重复（空值/非目录/缺值错误
  与 stage0 一致，去重后传入 `lower_source_with_dirs`）；输入支持 `.`、目录、
  `./...`/`...`、`dir/...`（经最近 `x.mod` 或 `x.work` 模块根展开，跳过 `.`/`_`
  开头目录），匹配空与展开错误按 stage0 的 `fail_pattern` 输出（人类 `x check: ...`，
  JSON `{"ok":false,"diagnostics":[...]}` exit 2）；检查包含测试文件，成功静默
  exit 0；帮助文本与 stage0 逐字节一致。
- **`x mod init [path]` / `x mod tidy`**：`init` 默认模块名按当前目录 basename 清洗，
  校验路径、拒绝已存在 `x.mod`，写 `module <path>\n\nx 0.1.0\n` 并打印
  `created x.mod (module <path>)`；`tidy` 读取当前 `x.mod`（缺失/格式错误 exit 2），
  逐个校验 `require`（匹配最近 `x.work` 中各模块 `x.mod` 声明的模块路径，或最后一个
  `/` 段在 `X_STDLIB`/默认 stdlib 中唯一命中一个 `.x` basename），未解析 require
  每行报错 exit 1；随后对当前目录跳过 `.`/`_` 开头目录与 `_test.x` 的所有 `.x` 文件
  执行 frontend lower，错误按 `report_error` 格式输出（exit 1），成功输出
  `tidy ok (<N> packages, <M> files)`（单复数与 stage0 一致）；不修改 `x.mod`、不联网。
- **`x work init [dirs...]` / `x work use [dirs...]`**：按 stage0 规则校验目录 token
  （去尾斜杠/反斜杠、反斜杠转 `/`、拒绝空白与空串）、要求每个目录含 `x.mod`、校验前
  不写文件、去重基于解析后的目录键（Windows 忽略大小写）；`init` 已有 `x.work` 拒绝，
  无参数时当前目录有 `x.mod` 写 `use .` 否则写仅含 UTF-8 em dash 头注释的空工作区；
  `use` 保留既有顺序、以 `use <dir>`/`already used <dir>` 报告、无参数时打印既有行
  （缺文件则先创建空工作区），重写时使用规范格式（头注释 + 空行 + 每行 `use <dir>`，
  LF）。
- **`x bench <file.x>` / `x profile <file.x>`**：实现 stage0 全部选项解析与帮助/错误
  文本：`bench` 支持 `-n/--count`（含 `--count=`）、`--warmup`（含 `=`）、
  `-timeout/--timeout`（含 `=`）、`--cc`、`--cflags`、`-O/--opt`（含 `-O` 附着与
  `--opt=`）、`-g/--debug`、`--release`、`--json`、`--`（不接受程序参数）、
  `-h/--help`；`profile` 支持 `--cc`、`--cflags`、`-O/--opt`、`-g/--debug`、
  `--release`、`--json`、`--`、`-h/--help`。执行路径：读取源（缺文件
  `x bench/profile: <path>: ...` exit 2，不输出 JSON）→ stage1 frontend/codegen →
  临时目录写 `bench.c`/`profile.c` → `stage1_driver_compile_argv` 调用 C 编译器 →
  `stage1_main_run_capture` 捕获/超时/杀进程树（编译 300 s，`bench` 每运行
  `-timeout`，`profile` 运行固定 120 s）→ `bench` 先 warmup 再计时
  （`time.monotonic` 纳秒转 0.1 ms，四舍五入），按 stage0 输出人类或 JSON（键顺序
  一致，失败对象 `{"ok":false,"file":...,"error":...}`）；`profile` 分阶段计时
  lower/codegen/cc/run/total 并输出同形 JSON/人类行，`-v` 回放捕获输出。临时目录在
  所有退出路径清理。

**验证结果（2026-12-24）**：

- 临时目录差分（LF 源文件、行尾归一化；mod tidy 的 stdlib require 设 `X_STDLIB`
  指向仓库 stdlib，以排除 stage1 临时构建可执行文件所在位置导致的查找根差异）：
  `clean`（`-n`/`--dry-run`/重复/帮助/实际删除/不存在/文件/选项错误/绝对路径）
  12+2 项与 `env --json`/`-json`/NAME 顺序与去重/未知变量/帮助/env 全部值 7 项均与
  stage0 一致（`XROOT` 盘符根修复后 `env` 全量与 `env --json` 字节一致）；`check` 的
  `-I`（分离/附着/重复/缺值/空值/不存在）、单文件/JSON/缺失文件、`.`/`./...`/目录/
  `dir/...`/工作区 pattern、pattern 失败与空匹配 29 项全部一致；`mod/work` 的 init/
  use/tidy/错误/去重/workspace/stdlib require/隐藏与测试文件跳过/前端错误等（49 + 5 +
  22 项抽检，除 CRLF 源行与临时构建 stdlib 根差异外按 LF 源文件和最终构建逐字节一致，
  包括 `x.mod` 为目录的不可读错误）；`bench/profile` 的帮助、用法错误、缺失输入、
  前端错误、程序非零退出、bench 超时（含 `0.001`/`1e-3` 文本）、C 编译器非零退出
  （含 stderr 诊断与 JSON 失败对象）逐字节一致；成功运行只比较 JSON 键顺序/字段/人类
  行格式与退出码（毫秒数值本身不同），`--cc` 指向假编译器（退出 7、stderr 一行）时
  `bench`/`profile` 的人类与 JSON 失败输出 4/4 逐字节一致。
- `driver_selftest.x`（重新生成）退出码 0，新增 `ok extended cli helpers` 与
  `ok bench/profile helpers` 段，输出 `stage1 driver selftest: all checks passed`；
  `driver_module_smoke.x` 退出码 0，输出 `stage1 driver module smoke: all checks passed`。

### stage1 CLI（stage0 Wave 1 对齐 + Wave 2/3 子集 + build/run/test + 新命令）

`stage1_main.x` 的 CLI 已覆盖 stage1 支持的命令（帮助/错误文本中程序名沿用 stage0 的
`x` 约定，实际可执行文件由 `stage1_main.x` 构建）：

| 命令/选项 | 形式 | 行为 |
| --- | --- | --- |
| `help` | `x help [command]`、`x <command> --help\|-h`、`x --help\|-h`、无参数 | 打印通用或命令特定帮助（`build`/`run`/`bench`/`profile`/`test`/`emit-c`/`xir`/`check`/`env`/`list`/`clean`/`init`/`new`/`mod`/`work`/`version`/`help`）；未知主题或多余参数 exit 2 |
| `version` | `x version [--short]`、`x --version\|-V [--short]`、`version -h` | 普通输出 `x 0.1.0 (stage1 X)`；`--short` 输出 `0.1.0`；未知选项/多余参数 exit 2 |
| 全局选项 | `-v/--verbose`、`-q/--quiet`、`--color=auto\|always\|never`（也可 `--color VALUE`） | 命令前后均可接受并校验；非法值或缺值 exit 2 |
| `env` | `x env [NAME...] [--json\|-json]` | 无参数按固定顺序输出 `XROOT`、`XVERSION`、`XSTDLIB`、`XCACHE`、`XCC`、`XCFLAGS`、`XOS`、`XARCH`、`XTARGET` 的 `NAME=value`；指定 `NAME` 仅输出对应值（每行一个）；`--json`/`-json` 输出按名排序去重的单行 JSON 对象（全部或指定 NAME）；未知变量 exit 2 |
| `check` | `x check <file.x\|pattern>... [--json\|--message-format=json]` | 仅运行 parse→loader→interface→lower（不生成 C、不调用 C 编译器）；支持 `-I <dir>`/`-Idir`（可重复、去重）与 `.`/目录/`./...`/`dir/...` 包 pattern（经最近 `x.mod`/`x.work` 展开，pattern 失败/空匹配 exit 2，JSON 诊断 line/column 0）；成功静默 exit 0；人类诊断按 `file:line:col: error: msg` + 源行 + `^` 写 stderr 并 exit 1；JSON 写 stdout（`{"ok":...,"diagnostics":[...]}`）；缺文件 exit 2（JSON 诊断 line 0/column 0）；支持多文件 |
| `list` | `x list [path] [--json]`、`x list -m [--json]` | 无 path 递归扫描 `X_STDLIB`（默认 `<XROOT>/stdlib`）的 `*.x`，按相对路径去 `.x` 排序输出模块名；目录 path 列出相对路径（保留 `.x`）；文件 path 输出去 `.x` 的 basename；`--json` 输出 JSON 字符串数组；`-m` 从 cwd 向上查找最近 `x.mod`，输出模块路径（`--json` 为 `{"path":...,"dir":...,"version":...}`，无 version 时空串）；缺失路径/缺 `x.mod`/格式错误/用法错误 exit 2 |
| `clean` | `x clean [-n\|--dry-run]` | 删除解析后的 `XCACHE`（`X_CACHE`，否则 `<XROOT>/.xcache`）：`removed <path>`、不存在时 `nothing to clean`、`-n`/`--dry-run` 为 `would remove <path>`；不安全路径（空、`.`、`/` 或盘符根、仓库根、stdlib 根、cwd 及这些路径的祖先）拒绝并以 exit 2 退出；符号链接顶路径拒绝（exit 2，不跟随），非目录 exit 2，删除失败 exit 1 |
| `init` / `new` | `x init [dir] [--force]`、`x new <dir> [--force]` | 创建 `main.x`（hello 程序）与 `x.mod`（`module <dirname>` + `x 0.1.0`，`<dirname>` 按 `xcli_mod.default_module_name` 规则清洗 basename）；`init` 默认 cwd，`new` 必须给出目录；目录不存在则创建；非空目录未加 `--force` 拒绝（exit 2）；目标存在但不是目录 exit 2；逐条输出 `created <path>`；`--force` 覆盖 `main.x`/`x.mod` 但保留其他文件 |
| `mod` | `x mod init [path]`、`x mod tidy` | `init` 创建 `x.mod`（默认模块名取自 cwd basename，路径校验失败/已存在 exit 2），打印 `created x.mod (module <path>)`；`tidy` 校验 x.mod（缺失/格式错误 exit 2）、解析 require（最近 `x.work` 模块路径或唯一 stdlib basename，未解析 exit 1）、检查非测试 `.x`（跳过 `.`/`_` 目录，frontend 错误 exit 1），成功打印 `tidy ok (<N> packages, <M> files)`；不修改 x.mod、不联网 |
| `work` | `x work init [dirs...]`、`x work use [dirs...]` | 管理当前目录 `x.work`（UTF-8 em dash 头注释 + `use <dir>` 行，LF）；`init` 已存在拒绝，校验每个目录含 `x.mod`，默认有 `x.mod` 时写 `use .` 否则空工作区；`use` 校验后按解析路径去重追加，打印 `use <dir>`/`already used <dir>`，无参数打印既有行；空白/空目录/缺 x.mod 等错误与 stage0 对齐 |
| `bench` | `x bench <file.x> [options]` | 编译一次并在临时目录重复计时运行；支持 `-n/--count`（含 `=`）、`--warmup`（含 `=`）、`-timeout/--timeout`（含 `=`）、`--cc`、`--cflags`、`-O/--opt`、`-g/--debug`、`--release`、`--json`、`--`、`-h/--help`；输出人类 `bench <file> n=.. min=..ms mean=..ms median=..ms`（`-v` 加 `run <i>: ..ms`）或 JSON（`ok/file/runs/durations_ms/min_ms/mean_ms/median_ms`，失败对象 `ok/file/error`）；程序非零退出/超时按 stage0 退出码与文案 |
| `profile` | `x profile <file.x> [options]` | 编译并运行一次，分阶段计时 lower/codegen/cc/run/total（0.1 ms 分辨率）；支持 `--cc`、`--cflags`、`-O/--opt`、`-g/--debug`、`--release`、`--json`、`--`、`-h/--help`；输出 5 行 `<phase>: <x>ms` 或 JSON（`ok/file/lower_ms/codegen_ms/cc_ms/run_ms/total_ms`，失败对象 `ok/file/error`）；`-v` 回放捕获的编译器/程序输出；程序超时固定 120 s |
| `build` | `x build <file.x\|pattern> [options]` | 经 stage1 frontend/codegen 生成 C 并调用 C 编译器；支持 `-o`、`--emit c\|xir\|exe`、`--emit-c`/`--emit-xir`、`-O/--opt`、`-g/--debug`、`--release`、`--target`、`--cc`、`--cflags`、`--json`/`--message-format=json`、`-c/--compile-only`、`-S/--emit-asm`、`-n/--dry-run`、`-x`、`-a`、`-C <dir>`（首选项）、`-I`、C 透传 `-D`/`-U`/`-isystem`/`-include`/`-imacros`/`-iquote`/`-idirafter`/`-isystem-after`/`-isysroot`/`-march=`/`-mtune=`/`-mcpu=`/`-fvisibility=`、16 个布尔 flag（`-ffreestanding` 等）、`-L`/`-Xlinker`/`-Wl,`/`-Wa,`/`-Wp,`/`-nostdinc`/`-pthread`/`-pipe`/`-w`、`-v/--verbose`、`-h/--help`；帮助/选项错误与 stage0 对齐（见 §4 build/run/test、`-C` 与 vet -C/第二批透传小节） |
| `run` | `x run <file.x> [options] [-- args...]` | stage1 frontend/codegen + 临时目录编译运行；支持 `--` 与旧式裸参数透传、`--cc`、`--cflags`、`-O/--opt`、`-g/--debug`、`--release`、`-x`、`-C <dir>`（首选项）、`-I`、C 透传 `-D`/`-U`/`-isystem`/`-include`/`-imacros`/`-iquote`/`-idirafter`/`-isystem-after`/`-isysroot`/`-march=`/`-mtune=`/`-mcpu=`/`-fvisibility=`、16 个布尔 flag（`-ffreestanding` 等）、`-L`/`-Xlinker`/`-Wl,`/`-Wa,`/`-Wp,`/`-nostdinc`/`-pthread`/`-pipe`/`-w`、`-v/--verbose`、`-h/--help`；返回程序退出码 |
| `test` | `x test [paths...] [options]` | 发现并逐个编译运行 `*_test.x`；支持 `-run`/`-k`、`-skip`、`-shuffle off\|on\|seed`、`-short`、`-json`/`--json`/`--message-format=json`、`-timeout`、`-count`、`-list`、`-failfast`、`-fullpath`、`-x`、`-vet off\|list\|all`、`-parallel <n>`/`-p <n>`、`-c`、`-o`、`-outputdir <dir>`/`-outputdir=<dir>`（含 stem 消歧与目录创建）、`-args ...`、`-exec "..."`、`-I`、`-v/--verbose`、`-q`、`-h/--help`；比较 sibling `.out`，JSON/人类摘要（含 `output`/`shuffle_seed`/`commands` 字段与选择顺序）与 stage0 对齐 |
| `vet` | `x vet [-C <dir>] <file.x\|pattern>... [--json]` | 仅解析的保守静态检查：混合优先级二元链（`<<`/`>>` 与 `+`/`-`、位运算与移位/比较、`and`/`or`）、嵌套比较、不可达语句；源位置回溯判断括号；支持 `-C <dir>`（首选项，校验并 chdir 后展开 pattern/读取文件）、`--json`/`--message-format=json`、`-h/--help`、包 pattern（失败/空匹配 exit 2）；warnings 写 stderr、parse errors 按 `file:line:col: error:`，退出码 0/1/2 |
| `doc` | `x doc <file.x> [-o out.md] [--all]` | 仅解析生成 Markdown API 文档：`# module <name>`、Summary 行、各导出声明签名代码块与紧邻 `///`/`//` 注释文本；`--all` 含私有声明；`-o` 写文件；错误/退出码与 stage0 对齐 |
| `fmt` | `x fmt [options] [file.x ...]` | 复刻 stage0 `xfmt` 格式化（保留注释/trivia，按 `xfmt.ml` 规则重排）：支持 `-w/--write`、`-l/--list`、`--check`、`-d/--diff`、`--ast-check`、`-h/--help`、`--`、`-`（按文件路径）与无文件 stdin→stdout；同一可执行文件以 argv0 文件名 `xfmt` 调用时进入独立 `xfmt` 模式（见 §4 的 fmt 小节） |
| `emit-c` | `x emit-c <file.x> [-o out.c]` | 保留既有行为：缺省写 stdout，`-o` 写文件；驱动错误按 stage0 `report_error` 格式写 stderr 并 exit 2 |
| `xir` | `x xir <file.x> [-o out.xir]` | 保留既有行为：缺省写 stdout，`-o` 写文件；驱动错误写 stderr 并 exit 2 |

明确**未实现、不声称对齐**：无（原唯一缺口 `fmt` 已实现，见 §4 的 fmt 小节；其验证范围与限制见该小节）。
`build`/`run`/`test`/`vet`/`doc`/`mod`/`work`/`bench`/`profile`/`check` 扩展均已实现，选项与错误
文本按当前 stage0 对齐（见 §4 对应小节）；`env` 中的 `XCC`/`XCFLAGS` 仅用于报告，但
`build`/`run`/`test`/`bench`/`profile` 会实际调用 C 编译器。`list`/`clean`/`init`/`new`
的帮助文本、错误文本、退出码与输出已与 stage0 做差分测试（行尾归一化）；`mod`/`work`
复用 stage1 内的 `x.mod`/`x.work` 解析/渲染辅助函数（`stage1_driver_mod_*`/`stage1_driver_work_*`）。

实现位置：`stage1_driver.x` 提供可测辅助函数（`stage1_driver_version_short`/`_text`、
`stage1_driver_json_escape`/`_render`/`_error_diag`、`stage1_driver_env_*` 含 JSON 排序渲染、
`stage1_driver_parse_*`/`cli_*`、`stage1_driver_filter_globals`、`stage1_driver_parse_{list,clean,init,check}_args`、
`stage1_driver_mod_*`（含 `init`/`tidy` 解析、workspace/stdlib require 解析、包计数）、
`stage1_driver_work_*`（解析/校验/去重/渲染）、`stage1_driver_parse_{bench,profile}_args`、
`stage1_driver_bench_*`/`profile_*`/`json_failure`/`format_tenths`/`tenths_from_ns`、
`stage1_driver_list_*`、`stage1_driver_clean_*`、`stage1_driver_scaffold*`、`stage1_driver_vet_*`/`stage1_driver_parse_vet_args`、`stage1_driver_doc_*`/`stage1_driver_parse_doc_args`、test 选项（`stage1_driver_parse_test_args` 扩展、`Stage1DriverVetMode`、`stage1_driver_parse_test_vet_mode`、`stage1_driver_parse_positive_option`、`stage1_driver_test_vet_enabled`/`stage1_driver_test_vet_check`、`stage1_driver_test_shuffle_tests`、`stage1_driver_test_outcome_json_with_commands`、`stage1_driver_test_render_json_with_seed`、`stage1_driver_test_resolve_exe_path`）与路径辅助函数，以及 build/run/vet 的 `stage1_driver_parse_c_passthrough_step`/`stage1_driver_cpass_dir_error`/`stage1_driver_cpass_file_error`/`stage1_driver_cpass_forward_equals`/`stage1_driver_cpass_is_bool_flag`/`stage1_driver_parse_chdir_step`/`stage1_driver_compile_argv_mode_passthrough`/`stage1_driver_compile_argv_passthrough`/`stage1_driver_ascii_trim_empty`；`stage1_driver_parse_vet_args` 复用 `parse_chdir_step` 实现 `-C`），
`stage1_main.x` 负责命令分发、文件 I/O、进程执行与退出码（`clean` 通过 `osx.lstat`
区分符号链接并递归删除，不跟随链接；`bench`/`profile` 通过 `stage1_main_run_capture`
捕获/超时；`test` 的 `-fullpath`/`-vet`/`-x` 命令记录与 `-parallel` 工作线程调度
`stage1_main_execute_parallel` 也在此实现）。
`check` 直接调用 `stage1_driver_lower_source_with_dirs`（无 `-I` 时等价于 `lower_source`）；
JSON 转义复刻 `xcli_json.ml`（`"`、`\`、`\n`、`\r`、`\t`、`\b`、`\f`，其余 `< 0x20` 为
小写 `\uXXXX`，UTF-8 原样透传）；`env` 计算复刻 `xcli_env.ml`（`XROOT` 为 exe 目录优先、
再 cwd 的最多 12 层祖先中含 `stdlib` 目录者，否则 cwd；祖先链在 `C:\`/`/` 等根停止，
不把 `.` 当作根的后代；`X_STDLIB`/`X_CACHE`/`X_CC` 取非空环境变量否则默认值；`X_CFLAGS`
原样；`XOS` 由 `os.is_windows/is_linux/is_macos` 得出，否则 `unix`；Windows `XARCH` 取
`PROCESSOR_ARCHITECTURE`（缺省 `unknown`），非 Windows 取 `os.platform().architecture`
并归一化为 `amd64`/`arm64`/`x86` 等）。

`tools/bootstrap_check.py` 的 step 1b 对 stage1 构建产物执行以下对齐检查（文本统一把
CRLF/CR 归一化为 LF 后比较）：

- `version --short` 与 stage0 输出一致；
- `help` 退出 0 且提及 `emit-c`/`xir`/`check`/`env`/`version`/`help`；无参数输出与 `help`
  一致；`help <cmd>` 与 `<cmd> --help` 一致（`help help` 检查 `x help [command]`）；
- `env` 输出与 stage0 `x env` 同名同序的 `NAME=` 键；
- `check` 正例 `compiler/tests/lower_codegen/fixtures/positive/mutability.x`：静默 exit 0；
  `--json` 与 `--message-format=json` 输出与 stage0 逐字节一致
  （`{"ok":true,"diagnostics":[]}\n`）；
- `check` 负例 `compiler/tests/lower_codegen/fixtures/negative/unknown_name.x`：exit 1，
  人类 stderr（行列、`unknown name` 消息、源行与 `^`）与 stage0 逐字节一致，
  JSON 诊断字段与字节一致（line 2, column 11）；
- `check` 缺文件：人类模式 exit 2（`x: <path>: <reason>`，含 `No such file`），JSON 模式
  exit 2 且诊断为 line 0/column 0。

已知差异/例外：

- 普通 `version` 输出：stage1 为 `x 0.1.0 (stage1 X)`，stage0 为
  `x 0.1.0 (frontend OCaml <version>)`；`version --short` 一致（`0.1.0`）。
- 行尾：stage0（OCaml）在 Windows 输出 CRLF；stage1 的 X 运行时按 LF 写出；对齐比较统一
  归一化行尾。
- `emit-c`/`xir` 驱动错误退出码沿用 stage1 既有行为 2；stage0 `xir` 对前端/降级错误退出 1
  （stage1 的 `check` 遵循 stage0 的 1/2 退出码语义）。
- `env` 的 XARCH 在非 Windows 上由 `os.platform().architecture` 归一化而非调用 `uname -m`；
  常规平台上结果一致（如 `x86_64` → `amd64`）。
- `check` 缺文件原因来自 X 运行时 `strerror`，与 stage0 `Sys_error` 文案在常见平台一致
  （均含 `No such file`），非英文 locale 下措辞可能不同。
- `fmt` 的实现/验证细节与限制见 §4 的 fmt 小节；`build`/`run`/`test` 的已知限制（stdin 不继承、输出
  捕获回放、临时文件名/CRLF 差异、非法 UTF-8 输出等）见 §4 build/run/test 小节；`vet`/`doc`
  与 test 选项（含 `-fullpath`/`-x`/`-vet`/`-parallel`）的限制见 §4 的 vet/doc 与 test 完整选项小节；
  `vet -C` 与第二批 C 透传选项的限制见 §4 的 vet -C 与第二批透传小节。
- `bench`/`profile` 用 `time.monotonic` 计时（stage0 用 `Unix.gettimeofday` 墙钟），
  成功运行的毫秒数值与 stage0 不可逐字节比较（格式、键顺序、退出码与失败文案一致）；
  `bench` 重复运行与 warmup 顺序、0.1 ms 舍入、JSON/人类行格式与 stage0 对齐。
  找不到 C 编译器时 stage1 的 spawn 错误文本来自 X 运行时，Windows 非英文 locale 下为
  本地化系统错误（stage0 为 `No such file or directory`）；C 编译器以非零状态退出
  （含 stderr 诊断、JSON 失败对象）已差分一致。临时目录命名与 stage0 不同
  （`x-tmpdir-*` vs stage0 `xbench*`/`xprofile*`），使用后清理。
- `mod tidy` 的 stdlib basename 解析与 frontend lower 使用 stage1 的搜索根（优先
  `X_STDLIB`，否则可执行文件/cwd 祖先中的 `stdlib`）；当 stage1 可执行文件位于仓库外且
  未设 `X_STDLIB`、又在无 `stdlib` 祖先的临时目录运行时，其可用 stdlib 集合与装在仓库内
  的 stage0 `x.exe` 不同（差分测试对 stdlib require 设置 `X_STDLIB`）。`x.mod`/`x.work`
  读错误路径文案中的分隔符/重复路径来自各自路径拼接（常见平台语义一致）。
- `list`/`clean`/`init`/`new` 帮助文本与 stage0 对应命令逐字节一致（文本统一 LF 归一化
  后比较），输出/退出码/创建文件树经 68 项差分抽检一致；`clean -n`/help、`env --json`
  又经 21 项差分对比一致（含 dry-run/删除/拒绝/未知变量/帮助）。`mod`/`work` 帮助文本
  与 stage0 一致；本地临时目录差分覆盖 init/use/tidy/错误/去重/workspace/stdlib require/
  隐藏与测试目录跳过等，LF 源文件与最终构建下逐字节一致。差异仅在行尾（Windows 上
  stage0 CRLF、stage1 LF；CRLF 源文件的前端错误源行受 stage0 文本模式翻译影响）与文件
  错误文案来源（X 运行时 `Error.message`，与 OCaml `Sys_error` 在常见平台一致）。
  `list -m` 与 `x mod`/`x work` 共享同一套 `x.mod`/`x.work` 解析辅助函数。

### x fmt / 独立 xfmt 实现与差分（2026-12-24）

`stage1_lexer.x` / `stage1_driver.x` / `stage1_main.x` 补齐了 stage0 最后一项命令 `fmt`
（对应 `compiler/lib/xfmt.ml`、`bin/x.ml` `handle_fmt` 与独立 `bin/xfmt.ml`；
格式化逻辑放在 `stage1_driver.x`，I/O、stdin、写回与退出码在 `stage1_main.x`；未新增
`stage1_fmt.x`）：

- **词法保留注释/trivia**：`stage1_token.x` 新增 `Stage1LexCommentKind`
  (`line_comment`/`doc_comment`/`block_comment`)、`Stage1LexComment`
  (`ckind`/`ctext`/`line`/`column`/`offset`/`cend_offset`/`cend_line`)、
  `Stage1LexTokenSpan` (`ts_token`/`ts_start`/`ts_end`/`ts_end_line`) 与
  `Stage1LexScan` (`tokens`/`spans`/`comments`)；`stage1_lexer.x` 新增
  `stage1_lexer_scan_source(source) -> Result<Stage1LexScan, Stage1LexError>`，
  在不改动既有 `tokenize`/`tokenize_raw` 行为的前提下复用同一扫描流程，记录每个
  token 的标量起止偏移/结束行，以及 `//`（`///` 记为 `doc_comment`）、`/* ... */`
  注释的原文、行列与偏移（BOM 跳过、CRLF/CR 归一化、未闭合块注释报错与既有诊断一致）。
- **格式化管线**：`stage1_fmt_format_source(source) -> Result<string, Stage1DriverError>`
  复刻 `xfmt.ml`：先 `stage1_driver_normalize_newlines`、`scan_source`、
  `stage1_layout_apply_layout`，并在源码不含 `asm`/`naked_asm` 关键字时于 token
  浅拷贝上调用 `stage1_parser_parse_program_tokens` 做解析校验；随后运行移植自
  `xfmt.ml` 的 token 标注 pass（括号种类 `fb_block`/`fb_record`/`fb_choice`/
  `fb_interface`/`fb_map`、泛型 `<>`、类型/表达式/模式/语句/声明上下文、
  `member_end`/`member_sep`），把 token 与注释按偏移交织为 atoms，计算分组多行
  状态，按 `xfmt.ml` 的间距/换行/缩进/注释/块注释/末尾空行规则打印并归一化为单个
  尾随 LF（空输入返回 `""`）。标注/打印覆盖 `xfmt.ml` 的各语法路径（声明/记录/
  choice/interface、函数/参数/默认与命名参数、泛型/where、闭包/方法、全部表达式
  优先级链、模式/when、let/assign/if/for/while/loop/try/catch/finally/
  concurrently/wait、通道/切片/元组/map/list、内联 asm 等）。
- **`x fmt` CLI**：`stage1_main.x` 新增 `fmt` 分发与 `stage1_main_fmt_help`（帮助
  文本与 stage0 `fmt_help` 逐字节一致，含前导换行与反引号原文）；
  `stage1_driver_parse_fmt_args` 复刻 `bin/x.ml` `handle_fmt` 的参数解析：
  `-w/--write`、`-l/--list`、`--check`、`-d/--diff`、`--ast-check`、`-h/--help`、
  `--`（保留 stage0 当前顺序语义）、`-` 按普通文件路径处理（不特殊解释为 stdin）、
  文件列表；无文件时读取 stdin 并写 stdout。默认 stdout；`-w` 仅改动时写回；`-l`/`--check` 列出需改动文件并在
  有改动时 exit 1；`-d` 输出与 `bin/x.ml` `print_fmt_diff` 一致的 diff（
  `--- path`/`+++ path`/`@@ -a,b +c,d @@`/`-`/`+` 行）；`--ast-check` 仅做解析校验
  不输出格式化文本。参数/读文件错误按 stage0 写 stderr 并 exit 2；语法错误按
  `stage1_driver_format_error`（stage0 `report_error` 格式）exit 1；全局选项
  `-v/-q/--color` 沿用 `filter_globals`。
- **独立 `xfmt` 模式**：`stage1_main.x` 入口检测 `os.program_name()` 的
  `path.file_stem(path.base_name(...)) == "xfmt"`，命中时走
  `stage1_main_run_xfmt`（无需单独二进制；将 stage1 可执行文件复制/命名为
  `xfmt.exe` 即得到独立 CLI）。`stage1_driver_parse_xfmt_args` 复刻 `bin/xfmt.ml`：
  `Usage: xfmt ...` 帮助（无前导换行）、小写错误前缀 `xfmt: ...`（错误时不追加
  帮助）、顺序扫描全部参数（记录首个非法选项但后续 `-h/--help` 仍生效）、`--`/
  `-`/`-w` 无文件报错（`xfmt: -w requires at least one file argument`）等。
- **自测**：`tests/driver_selftest_body.x` 新增 `ok fmt helpers` 段（`fmt`/`xfmt`
  参数解析、diff 文本、简单格式化、注释保留与幂等、`naked_asm` 格式化、语法错误
  行列/消息、注释-only 输入尾随换行），并重新生成 `driver_selftest.x`；
  `driver_selftest.x` 退出码 0（`stage1 driver selftest: all checks passed`），
  `driver_module_smoke.x` 退出码 0（`stage1 driver module smoke: all checks passed`）。
- **验证结果**（stage0 构建的 stage1 可执行文件；文本比较前 CRLF/CR→LF 归一化；
  临时文件均在仓库外）：
  - 8/8 个 `compiler/tests/xfmt/fixtures/*.x` golden 逐字节一致且 stdin 再次格式化
    幂等；stdlib `core/lang/errors.x` 与 `core/text/strings.x` 幂等（
    `test_stage1_fmt.py`：10 ok, 0 fail）；
  - `compiler/tests/xfmt/run.py`（`XFMT_BIN` 指向 stage1 可执行文件复制为
    `xfmt.exe` 的独立模式、`X_BIN` 指向 stage0 `x.exe`）32/32 检查通过：8 个
    fixture 的 golden/幂等/XIR 等价、`expressions`/`literals` 运行检查、stdlib
    `errors.x`/`strings.x`、`cli/stdin_encoding`/`list_check_diff`/`write`/
    `errors_help`；
  - 差分抽检：`xfmt` fixtures（8）+ `test/language/*.x`（5）+ lower_codegen
    正例（9）+ lower_codegen 负例（14）共 36 个源文件的格式化输出与 stage0
    `x fmt` 逐字节一致；21 组 `x fmt` CLI 用例（stdin/文件、`-l`/`--check`/`-d`/
    `-w`/`--ast-check`、缺失文件、未知选项、`-h`/`--help`、`--`、`-`、全局选项、
    语法错误等）退出码/stdout/stderr 一致（合计 57 项 0 失配）；
  - `compiler/tests/toolchain_cli/run.py` 的 `fmt/format_modes`、`help/no_args`、
    `help/command_topics` 单独以 stage1 可执行文件运行全部 PASS；
  - **自举复验**：`python -I compiler/stage1/tools/bootstrap_check.py` 退出码 0
    （`bootstrap check: all checks passed`）：stage0 构建 `stage1_main.x` 64.37 s，
    `--emit-c` 17,907,527 字节（sha256 `485b4cbfe0d4c608...`），可执行文件
    5,080,576 字节；step 1b 既有 CLI 对齐全部通过；14 个样例（9 positive + 5
    language）emit-c 与 stage0 逐字节一致；固定点：stage1 `emit-c stage1_main.x`
    7.44 s 生成同字节/同 sha256，编译该 C 63.14 s 得到 stage1'（5,080,576 字节，
    `version` 为 `x 0.1.0 (stage1 X)`），stage1' 再次自编译 7.54 s 同一 sha256，
    14 个样例 emit-c 与 `xir mutability.x`（1,731 字节）在 stage0/stage1/stage1'
    间逐字节一致。
- **限制**：
  - `stage1_parser` 现已支持内联/全局汇编；`stage1_fmt_format_source` 在源码含
    `asm`/`naked_asm` 关键字时仍保守跳过 parse 校验（`--ast-check` 对这些文件不做解析
    验证，属历史行为）；`[T; N]` 数组类型等其它未建模语法的解析诊断/校验可能与 stage0
    不同。
  - 差分覆盖为既有 xfmt fixtures、语言测试、lower_codegen 正负例与 CLI 用例，
    未对仓库全部源码穷举差分（stdlib 抽样 `errors.x`/`strings.x` 幂等）。
  - 独立 `xfmt` 仅由同一 stage1 可执行文件的 argv0 文件名触发（复制/命名为
    `xfmt.exe`），未新增独立构建产物；以其他文件名调用仍按 `x` 命令分发。
  - Windows 上 stage0 输出 CRLF、stage1 输出 LF（比较按行尾归一化）；stage1
    一律写 LF。
  - `bootstrap_check.py` 未修改，其 step 1b 仍不直接覆盖 fmt 的 CLI；fmt 由
    `xfmt/run.py`、差分测试、`toolchain_cli` 的 fmt/help 检查与 `driver_selftest.x`
    覆盖。

### 顶层/内联汇编与 `x test -outputdir`（2026-12-24）

**汇编支持**（修复完整 `test/stdlib` 套件最后 3 个失败：`asmx_test.x` 与经 `gowinffi.x:63`
顶层 `asm` 导入的 `gosyswin_test.x`/`platform_research_fixes_test.x`）：

- **AST（`stage1_ast.x`）**：新增 `Stage1AstAsmOperand`（`ao_constraint`/`ao_expr`/`ao_pos`）、
  `Stage1AstInlineAsm`（`ia_template`/`ia_outputs`/`ia_inputs`/`ia_clobbers`/`ia_naked`/`ia_pos`）、
  `Stage1AstExprDesc.e_inline_asm` 与 `Stage1AstDecl.d_global_asm`；`stage1_ast_expr_text`/
  `stage1_ast_dump_decl` 增加确定性 dump（`inline_asm("...", outs[[...]], ins[[...]],
  clobbers["..."], naked=false)` 与 `global_asm("...")`）。
- **Parser（`stage1_parser.x`）**：新增 `parse_asm_string`（反引号原始字符串或无插值双引号
  字符串，插值报 `an asm string literal cannot contain interpolation`）、`parse_asm_operands`、
  `parse_asm_clobbers`、`parse_inline_asm`（`outputs:`/`inputs:`/`clobbers:` 后缀，重复/未知
  后缀诊断与 stage0 相同），`parse_primary` 支持 `asm(...)`/`naked_asm(...)`，顶层 `asm(...)`
  （`export asm` 与额外 `,` 模板诊断、位置与 stage0 一致）。
- **Lower（`stage1_lower.x`）**：`stage1_lower_lower_inline_asm` 复刻 OCaml
  `lower_inline_asm`：`naked_asm` 仅限 `naked function`、naked 函数体不得有操作数/clobbers、
  输出约束 trim（OCaml `String.trim` 的 space/tab/LF/FF/CR 集合）后非空且以 `=`/`+` 开头、
  输出必须是当前作用域 `let mutable` 变量（不可为捕获装箱变量）、输入表达式降级后槽位类型
  必须是 integer/float/boolean/character（或未推断）、clobber trim 非空、结果槽位类型 unit、
  发出 `i_inline_asm`；free-var/anon/const-refs/常量类型推断等遍历均覆盖汇编操作数；naked
  函数体约束与诊断按 OCaml；`DGlobalAsm` 在收集信息时忽略、在 `lower_program` 中按声明顺序
  收集到 `Stage1XirProgram.global_asm`；stdlib loader 保留导入模块的 `d_global_asm`。
- **Codegen/Driver**：既有 `i_inline_asm`/naked/global asm 代码生成分支经真实前端端到端
  验证（无需改动）；`stage1_driver.x` 的 vet 遍历内联汇编 outputs/inputs，doc 忽略顶层 `asm`
  并渲染内联汇编为 `asm("...")`（与 stage0 `xcli_vet.ml`/`xcli_doc.ml` 一致）；公共 AST 匹配
  点均补齐新变体。

**`x test -outputdir`**（镜像 stage0 `xcli_test.ml` 当前实现）：

- `Stage1DriverTestArgs` 新增 `has_output_dir`/`output_dir`/`compile_outputs`；解析
  `-outputdir <dir>` 与 `-outputdir=<dir>`（缺值/空值/已存在非目录错误、`-o` 与 `-outputdir`
  冲突错误顺序与 stage0 一致），帮助文本更新为 stage0 当前 `test --help`（LF 归一化后与
  stage0 7,473 字节文本逐字节一致）。
- `stage1_driver.x` 新增 `stage1_driver_test_relative_path_stem`/`path_qualified_stem`/
  `join_output_dir`/`collision_key`/`default_compile_output_for`/
  `resolve_compile_outputs`/`mkdir_p`/`ensure_output_dir`：无 `-outputdir` 时保持原有
  `<stem>.test` 重复检测；有 `-outputdir` 时默认输出放 `<dir>/<stem>.test`，共享 stem 的测试
  改用相对 cwd 路径的清洗 stem（非法字符替换 `_`；Windows 冲突键忽略大小写），资格化后仍冲突
  报 duplicate default output exit 2；目录在 discovery/选择后按 stage0 顺序校验/递归创建
  （含 run 模式与 `-list` 也创建，错误前缀与 `fail_cmd`/`fail_io` 对齐）。
- `stage1_main.x` 在 fullpath、选择后调用 resolver 并写入 `parsed.compile_outputs`，随后
  `ensure_output_dir`；`-c` 默认/`-o`/JSON `output`/`-x` 命令/并行 worker 全部使用解析后的
  输出路径。

**验证结果（2026-12-24，最终 stage1 构建）**：

- 3 个原失败 stdlib 测试经 stage1 `x test` 全部通过：`ok   test/stdlib/asmx_test.x (1193ms)`、
  `ok   test/stdlib/gosyswin_test.x (16107ms)`、`ok   test/stdlib/platform_research_fixes_test.x
  (16056ms)`，`ok 3  failed 0`；3 个测试的 stage1 `emit-c` 与 stage0 `x build --emit-c`
  **逐字节一致**（`asmx_test.x` 1,138,419 字节、`gosyswin_test.x` 5,228,245 字节、
  `platform_research_fixes_test.x` 8,713,438 字节）。
- 汇编差分（临时目录）：含顶层 asm、naked_asm、带 outputs/inputs/clobbers 内联 asm 的
  fixture `xir` 与 stage0 `x xir` 逐字节一致，emit-c 逐字节一致；13/13 个内联汇编/裸函数
  降级错误诊断（行列与消息）与 stage0 `x check` 逐字节一致；vet/doc 对含 asm 源文件的
  输出/诊断与 stage0 一致。
- `-outputdir` 差分（临时目录，27 项主差分 + 4 项补充）：27 项中 26 项退出码/stdout/stderr/
  生成文件树归一化后与 stage0 完全一致（含帮助、解析/冲突错误、目录创建、`-c` 默认/附着/
  尾斜杠/嵌套/`-c -o` 互斥、`-c` JSON/`-x`/`-parallel`、同 stem 资格化与冲突报错、
  `-fullpath`、嵌套 cwd 相对路径、无 `-outputdir` legacy 重复检测、现有文件/nested file、
  run/list 目录创建），4 项补充（默认目录发现 `-c -outputdir`/JSON、绝对路径 outputdir、
  `-list -outputdir`）全部一致；唯一差异为 `-x` 输出中已知的临时 C 文件名
  （stage0 `xtest*` vs stage1 `x-tmpdir-*`），输出目录/文件名/JSON 字段均一致。
- 自测：`parser_selftest.x`（新增 asm 正例/负例，退出码 0）、`lower_selftest.x`（新增 asm
  XIR/global_asm 正例与 13 个降级错误，退出码 0）、`driver_selftest.x`（新增 asm 端到端
  C/Vet/Doc 断言与 outputdir 解析/消歧/目录创建断言，退出码 0）、`driver_module_smoke.x`
  （退出码 0）、`stdlib_loader_selftest.x`/`xir_selftest.x`/`interface_check_selftest.x`/
  `codegen_selftest.x` 通过；所有对应 selftest bundle 已重新生成。
- 自举：`python -I compiler/stage1/tools/bootstrap_check.py` 退出码 0（`bootstrap check: all checks passed`）：
  stage0 构建 `stage1_main.x` 70.04 s，C 18,074,426 字节（sha256 `6150c846bb14980e...`），
  exe 5,156,864 字节；step 1b 既有 CLI 对齐通过；14 个样例 emit-c 逐字节一致；固定点：
  stage1 `emit-c stage1_main.x` 7.92 s 生成同字节/同 sha256，编译该 C 66.83 s 得到 stage1'
  （5,156,864 字节，`version` 为 `x 0.1.0 (stage1 X)`），stage1' 再次自编译 7.91 s 同一 sha256，
  14 个样例 emit-c 与 `xir mutability.x`（1,731 字节）在 stage0/stage1/stage1' 间逐字节一致。
- 完整验证：已用最终 stage1 构建（exe 5,156,864 字节）重跑完整 434 项 `test/stdlib`，
  **434/434 通过**（2026-12-24，约 60 分钟）；`X_BIN=<stage1.exe> python -I
  compiler/tools/stage0_check.py --smoke` 退出码 0（`RESULT: PASS`：closure budget、emit-c
  determinism 2 fixtures、`core_test`、language 8/8）。
- 限制：`fmt` 对含 `asm`/`naked_asm` 关键字的源码仍保守跳过 parse 校验（见 fmt 小节）；
  stage1 与 stage0 的临时 C 文件名不同（仅影响 `-x`/失败诊断中的文件名）；`-outputdir`
  创建目录/权限错误的系统错误文案来自 X 运行时（与 stage0 `Sys_error`/`Unix_error` 在常见
  平台一致，非英文 locale 下可能本地化）；`-outputdir` 在 Windows 上与 stage0 一样使用
  反斜杠连接。

## 5. 后续计划与里程碑

- **M1 词法分析（已完成）**：`stage1_token`/`stage1_lexer` + selftest + 模块冒烟；
  与 `compiler/tests/lexer_parser/fixtures/positive/*` 中的词法用例覆盖对齐。
- **M2 布局 pass（已完成）**：`stage1_layout` 实现换行→`statement_separator`、括号深度、
  `}` 后 `else/catch/finally` 例外、`.` 后关键字、`;` 去重，并与 OCaml `Lexer.layout`
  对 75 fixtures / 84 边界用例做差分测试（0 失配）；`layout_selftest.x` 通过。
- **M3 AST + Parser（已完成）**：`stage1_ast.x`（1,232 行）与 `stage1_parser.x`（2,318 行）
  覆盖 OCaml `ast.ml`/`parser.ml` 核心子集；`parser_selftest.x`（32 正例精确 dump + 31 负例，
  另含 asm 正/负例）位置/关键字断言全部通过，并与 `compiler/tests/lexer_parser/fixtures`
  全部正例和负例交叉验证。内联 `asm`/`naked_asm` 与顶层 `asm` 已在 2026-12-24 后续批次补齐
  （见 §4）；`[T; N]` 数组类型仍受 layout 层限制。
- **M4 模块加载与驱动（已完成）**：`stage1_stdlib_loader` 已实现（模块解析、`X_STDLIB`/祖先
  搜索、扁平与层级递归、唯一基础文件名、循环/重名/别名/声明名/解析错误诊断、
  `fmodule` 标记与依赖声明拼接；`stdlib_loader_selftest.x` 与
  `stdlib_loader_module_smoke.x` 通过）；`stage1_driver` 与 `stage1_main` 已实现
  （`stage1_driver_compile_source`/`_emit_c_file`/`_lower_source`/`format_error` 与 CLI
  `emit-c`/`xir`/`check`/`env`/`version`/`help` 及全局选项），`driver_selftest.x`、
  `driver_module_smoke.x` 通过；`tools/bootstrap_check.py` 固定点验证与 CLI 对齐检查通过
  （结果见 §4）。限制：`stage1_main` 已在 2026-12-24 实现 `build`/`run`/`test`、`check`
  的 `-I`/包 pattern、`mod`/`work`、`bench`/`profile` 与 `env --json`/`clean -n`（含 C
  编译器调用与 stage0 选项），以及 `vet`/`doc` 与 test 的 `-skip`/`-shuffle`/`-short`/
  `-c`/`-o`/`-args`/`-exec` 与再补齐的 `-fullpath`/`-x`/`-vet`/`-parallel`/`-p`（详见 §4）；
  `fmt` 已在后续批次实现（见 §4 的 fmt 小节）；`vet -C` 与第二批 C 透传选项已在后续批次补齐（见 §4）；
  2026-12-24 最后补齐顶层/内联汇编与 `test -outputdir`（见 §4 新小节）。
- **M5 Lowering + XIR（已完成）**：`stage1_xir.x` 已实现并与 OCaml `xir.ml` 文本逐字节对齐（含 `%S` 转义与 40 字节截断），selftest 通过；`stage1_lower.x`（7,770 行）实现 `stage1_lower_lower_program` / `_result`，覆盖名字解析/可变性/类型推断、模式匹配与循环、闭包捕获/装箱、异常显式传播、通道/并发、builtin 元数表（495 条）与标量槽位种类推断；与 OCaml `x xir` 在 9/9 `lower_codegen` 正例 fixture（`module_constants` 加载真实 stdlib 后 12,054 行）、24 个语言/解析正例及含 asm 的 fixture 上逐字节一致，`lower_selftest.x`（15 正例精确 + 24 负例检查，另含 asm XIR/global_asm 正例与 13 个 asm 降级错误诊断）与 `lower_module_smoke.x` 通过。
- **M6 Codegen 与自举验证（已完成）**：`stage1_codegen` 生成 C23；`stage1_driver` /
  `stage1_main` 已实现；`python -I compiler/stage1/tools/bootstrap_check.py` 实测
  stage0 → stage1 → stage1' 固定点通过（stage1 与 stage1' 对 `stage1_main.x` 以及
  9 个 `lower_codegen` 正例 + 5 个语言正例的 emit-c 与 stage0 逐字节一致，`xir` 一致；
  详见 §4 实测数字）。同时验证了 stage1 CLI 的 Wave 1 对齐（`version --short`、`help`、
  `env` 键、`check` 正负例人类/JSON 与缺文件）。同时 Wave 2/3 范围
  （`list`/`clean`/`init`/`new`/`mod`/`work`）与 `env --json`、`check -I`/pattern、
  `bench`/`profile` 已与 stage0 做临时目录差分抽检（见 §4 各小节）。`bootstrap_check.py`
  仍只直接执行 Wave 1 CLI 对齐检查（未修改其脚本，也不覆盖新命令的额外差分项）。
  2026-12-24 实现 `build`/`run`/`test` 后另以临时目录差分抽检覆盖新行为（见 §4
  build/run/test 小节），`driver_selftest.x` 与 `driver_module_smoke.x` 通过；
  `bootstrap_check.py` 后来重跑验证 stage0 → stage1 → stage1' fixed-point、emit-c/xir 与
  既有 CLI 对齐（最新结果见 §4）；2026-12-24 另对 `vet`/`doc` 与 test 新选项做了
  临时目录差分（见 §4 vet/doc 与 test 新选项小节），并补齐 test 的 `-fullpath`/`-x`/
  `-vet`/`-parallel`/`-p`：32 项差分 0 失配、真实并发计时与 `-parallel 2 -failfast`
  对比通过、`bootstrap_check.py` 再次全部通过（见 §4 test 完整选项小节）；随后补齐
  `vet -C <dir>` 与第二批 C 透传选项，148 项临时目录差分 0 失配、`driver_selftest.x`/
  `driver_module_smoke.x` 通过，`bootstrap_check.py` 再次全部通过（见 §4 vet -C 与第二批
  透传小节）。已用 stage1
  自身替代 `x.exe` 运行 `test/language/run.py`（8/8 通过）及 8 个精选 `test/stdlib`
  测试（8/8 通过）；随后已运行完整 434 项 `test/stdlib/` 并 **434/434 通过**（2026-12-24，
  最终 stage1 构建 exe 5,156,864 字节，约 60 分钟）；`X_BIN=<stage1.exe> python -I
  compiler/tools/stage0_check.py --smoke` 也已通过（2026-12-24，退出码 0，`RESULT: PASS`，
  含 `core_test`、language 8/8 与 emit-c 确定性 2 fixtures 一致）。
  2026-12-24 最后补齐汇编与 `test -outputdir` 后，3 个原失败 stdlib 测试、emit-c 差分、
  相关 selftest 与 `bootstrap_check.py` 均通过（详见 §4 新小节），完整 434 项套件随后
  已重跑通过 434/434。
