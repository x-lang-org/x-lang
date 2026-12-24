# X 语言编译器（OCaml 前端 → XIR → C23 后端）

本目录是 X 语言的可执行原型编译器，采用三阶段结构：

1. **前端（OCaml 5.5.2）**：`lexer.ml` 负责 Unicode 标识符、数字/字符串/字符字面量、字符串插值与基于换行的布局规则；`parser.ml` 是递归下降解析器，生成 `ast.ml` 中的 AST；`lower.ml` 完成名字解析、可变性检查、类型测试/别名处理、模式匹配和循环降级。
2. **中端（XIR）**：`xir.ml` 定义线性、显式临时量与槽位的中间表示（标签、算术/比较/逻辑/位运算、列表/映射/元组/记录/choice、索引/切片/字段访问、调用、闭包与装箱槽位、显式异常传播、通道收发、迭代器、控制流、返回值与运行时失败）。
3. **后端（C23）**：`codegen.ml` 把 XIR 翻译成 C23；`runtime_source.ml` 内嵌自包含运行时：
   - 64 位 NaN-boxed 值（double、48 位整数、Unicode 字符、布尔、unit、none、对象指针）；
   - 精确标记-清除 GC（根来自所有已注册线程的显式 `XFrame` 槽位、待处理异常值和全局变量；运行时使用可重入全局锁协调多线程对 GC 与对象的访问）；
   - 字符串（含 UTF-8 切片与 ASCII 快路径）、列表、开放寻址映射、区间、记录、choice、元组、可增长字符串构建器、int64、迭代器、闭包描述符与函数值对象、装箱变量（`K_BOX`）、无缓冲同步通道（`K_CHANNEL`）与任务组（`K_TASKGROUP`）；
   - 内建函数、方法调度、字符串插值、类型描述符元数据、`argument_integer` 等命令行辅助函数；
   - 通用平台原语（Windows 与 POSIX 分支隔离）：标准流/文件句柄 I/O、文件系统与目录、环境/进程、单调与墙上时钟、系统随机源、真实 OS 同步原语（互斥/读写锁/原子/WaitGroup/Once）、OS 线程创建与任务组等待（Windows `CreateThread`/`WaitForSingleObject`，POSIX `pthread_create`/`pthread_join`）、信号待处理标志与阻塞套接字（TCP/UDP/DNS）；
   - 编译器内嵌的 Unicode 16.0.0 数据表（由 `unicode_data.ml` 提供类别/大小写属性，自包含实现，不依赖系统 locale）；
   - Windows 上将 stdout/stdin 设为二进制模式，避免文本换行转换破坏二进制输出；链接 `ws2_32` 与 `bcrypt` 系统库，POSIX 链接 `pthread` 与数学库，不引入第三方依赖。

## 性能优化架构

当前原型已经包含一组通用优化（对良类型程序保持语言语义与输出一致；所有优化均基于通用语言构造，不包含针对特定基准名称、输入数据或输出格式的特殊分支）：

- **未装箱标量槽位**：中端根据类型推断为每个槽位记录标量种类（integer/float/boolean/character），C23 后端把已知标量槽位放入原生 `int64_t`/`double`/`bool`/`uint32_t` 数组并直接生成原生运算、比较、控制流、调用与返回；标量函数参数与返回值也使用原生 C 类型。未知槽位继续使用 NaN-boxed `XVal` 与 `XFrame` 根。
- **类型化字段与列表指令**：降低阶段在静态类型已知时生成 `TypedFieldGet/Set`（记录类型 id + 字段下标）、`TypedIndexGet/Set`、`TypedStringGet` 以及列表长度/构建器方法的专用 XIR 指令；记录访问按函数槽位缓存已验证的对象指针，列表索引快路径避免下标装箱。
- **标量专用列表存储**：运行时为同质标量列表引入 `K_ILIST/K_FLIST/K_CLIST/K_BLIST` 未装箱元素表示；对静态类型已知的索引读写直接访问原始 `int64_t`/`double`/`uint32_t`/`uint8_t` 数组，遇到混合类型元素时透明地转回通用 `XVal` 列表以保持动态语义。
- **紧凑对象头与 GC 优化**：`XObj` 头压缩为 16 字节（5 位 kind、1 位 mark、15 位类型 id、11 位 variant/nfields 位域），选择类型/记录/元组通过类型描述符或位域取得字段数；字符串构建器、字符串与容器辅助函数提供 inline 快路径，`always_inline` 避免热路径辅助函数未被内联。
- **活性分析与根清理**：后端对每个函数做 CFG 活性分析，在 `XVal` 槽位最后一次使用后清空槽位，使大对象（例如递归建树产生的临时树）能及时被精确标记-清除 GC 回收；GC 阈值随存活字节数调整。
- **常量与全局缓存**：常量初始化表达式会推断标量类型，标量全局值同时缓存在原生类型数组中，避免热循环反复拆箱；`constant` 初始化仍按声明顺序在模块初始化阶段求值。
- **其他**：序列化数字/字符串格式化、builder 追加 ASCII/字符/整数、Windows 二进制 stdout 等均有专门快路径。

## 构建

依赖 OCaml 5.5.2 与 dune（本机 dune 3.25.0）：

```bash
cd compiler
dune build
./_build/default/bin/x.exe version   # Windows；Unix 下为 ./_build/default/bin/x
```

预期输出：`x 0.1.0 (frontend OCaml 5.5.2)`。

C 编译器选择：

- Unix 默认 `cc`，Windows 默认 `zig cc`；
- 可用 `X_CC` 环境变量或 `--cc "..."` 覆盖；
- `X_CFLAGS` / `--cflags "..."` 追加编译选项；
- 默认使用 `-std=c23 -O3 -ffp-contract=off ... -lm`；`x build`/`x run` 的 C 透传选项在用户 `--cflags` 之后、生成 C 输入之前插入编译/汇编/预处理参数，在 `-o <out>` 之后、默认链接库之前插入链接参数。

## 使用

```text
x version [--short]                    # 打印版本（--short 仅打印版本号）
x --version | -V                       # version 别名
x help [command]                       # 通用帮助或指定命令帮助（x <command> --help 同义）
x env [NAME...] [--json]               # 打印工具链环境（无参数输出全部 NAME=value，指定名称仅输出值；--json/-json 输出按名排序的 JSON 对象）
x xir <file.x>                         # 打印 XIR
x check <file.x>... [--json] [-I dir]  # 仅运行前端（解析/导入/接口检查/降低），不生成 C、不调用 C 编译器（也接受 ./... 包模式）
x build <file.x> [-o output]           # 生成可执行文件（-o 可为已存在目录或以 / 或 \ 结尾的路径；也接受 ./... 包模式）
x build ./...                          # 编译模块/工作区根下全部包的非测试 .x 文件
x build <file.x> --emit-c out.c        # 同时生成 C23 源码
x build <file.x> --emit-xir out.xir    # 同时生成 XIR 文本
x build <file.x> --emit c|xir|exe      # 仅生成指定产物（c/xir 默认写到 <base>.c/.xir，可用 -o）
x build <file.x> [-O 0|1|2|3|s] [-g] [--release] [--target host|...] [--json]
x build <file.x> -c|--compile-only     # 经外部 C 编译器 -c 只产出目标文件（<base>.o，不链接）
x build <file.x> -S|--emit-asm         # 经外部 C 编译器 -S 产出汇编（<base>.s，不链接）
x build <file.x> -n|--dry-run          # 前端/代码生成后打印 C 编译器命令行但不执行、不写产物（--json 输出 {ok,commands}）
x build <file.x> -x                    # 执行前打印 C 编译器命令行（-v/--verbose 打印 compile <file>: <command>）
x build <file.x> -a                    # 强制重建（X 无构建缓存，每次构建都全量重编；接受并保持该语义）
x build <file.x> -I <dir>              # 把目录加入 X 模块 import 搜索路径（先于标准库根；可重复）
x build -C <dir> <file.x>              # 先切换工作目录（必须是首个命令选项）再解析输入/包模式/输出
x build <file.x> -D/-U/-isystem/-include/-L ... # 校验后向外部 C 编译器透传 C 编译/链接选项（x build --help）
x run <file.x> [--cc ...] [--cflags ...] [-O ...] [-g] [--release] [-x|-v] [-I dir] [-C dir] [-D/-U/-isystem/-include/-imacros/-iquote/-idirafter/-isystem-after/-isysroot/-march=.../-mtune=.../-mcpu=.../-fvisibility=.../-L/-Xlinker/-Wl,/-Wa,/-Wp,/-nostdinc/-pthread/-pipe/-w] [-- args...]
x test [paths...] [-v] [-run PAT|-k PAT] [-skip PAT] [-shuffle off|on|N] [-short] [-c [-o FILE] [-outputdir DIR]] [-args ...] [-exec CMD] [-fullpath] [-x] [-vet off|list|all] [-parallel N|-p N] [--json] [-timeout S] [-count N] [-list] [-failfast] [-I dir]
x test ./...                           # 按包模式展开为目录/模块下的 *_test.x
x list [path] [--json]                 # 默认列出 X_STDLIB 模块名；目录列出 .x 相对路径；文件输出模块名
x list -m [--json]                     # 打印最近 x.mod 的模块路径（--json 输出 {path,dir,version}）
x clean [--dry-run|-n]                 # 删除解析后的 XCACHE 目录（拒绝不安全路径）；--dry-run/-n 仅显示
x init [dir] [--force]                 # 在目录（默认当前目录）生成 hello 的 main.x 与 x.mod；--force 允许非空目录
x new <dir> [--force]                  # 新建目录并生成 main.x 与 x.mod
x vet [-C <dir>] <file.x>... [--json]  # 解析 AST 的保守静态检查（混合优先级、比较链、不可达语句；也接受 ./... 包模式）
x doc <file.x> [-o out.md] [--all]     # 从 AST 生成 Markdown API 文档（紧邻声明的 /// 或 // 注释）
x fmt [options] [file.x ...]           # 规范风格格式化（-w/--write、-l/--list、--check、-d/--diff、--ast-check；无文件读 stdin）
x mod init [path] | tidy               # 创建 x.mod；校验清单与全部包的前端可解析性（不联网、不改写清单）
x work init [dirs...] | use [dirs...]  # 创建 x.work；向工作区添加模块目录（无参数列出 use 行）
x bench <file.x> [-n N] [--warmup N] [-timeout S] [--json]   # 编译一次后多次运行并统计墙钟耗时
x profile <file.x> [--json]            # 编译/运行阶段耗时拆解（lower/codegen/cc/run/total）
```

全局选项：`-v/--verbose`、`-q/--quiet`、`--color=auto|always|never`（可放在子命令前后）。
`--target` 支持 `host` 及 `x86_64-windows-gnu`、`x86_64-linux-gnu`、`aarch64-linux-gnu`、`aarch64-macos`、`x86_64-macos`。
`x build` 的 `-c/--compile-only`（外部 C 编译器 `-c` 产出 `<base>.o`）与 `-S/--emit-asm`（`-S` 产出 `<base>.s`）不链接、输出可用 `-o` 指定文件或目录，取代默认可执行产物且不能与 `--emit c|xir` 同用；`-n/--dry-run` 运行前端与代码生成、打印 C 编译器命令行但不执行也不写产物（不能与 `--emit c|xir` 同用，`--json` 输出 `{"ok":true,"commands":[...]}`）；`-x` 在执行前打印命令行；`-v/--verbose` 打印 `compile <file>: <command>`（`--json` 时改为输出上面的 commands 对象）；`-a` 接受并保持全量重建语义（X 无构建缓存）；`-I <dir>` 把目录加入 X 模块 import 搜索路径（先于标准库根，可重复；`x check`/`x run`/`x test` 同样支持 `-I`）。`x build`/`x run` 的 `-C <dir>`（必须是首个命令选项，全局 `-v`/`-q`/`--color` 之后）在校验目录存在且为目录后切换工作目录，再解析输入文件/包模式、`-o` 与其余相对路径，缺失/非目录/重复/非首位退出 2；`-D <macro>`/`-U <macro>`（也接受 `-D<macro>`/`-U<macro>`）、`-isystem <dir>`、`-nostdinc`、`-pthread`、`-pipe`、`-w`、`-Wp,<arg>`、`-Wa,<arg>` 校验后插入生成 C 输入之前，`-L <dir>`（也接受 `-L<dir>`）、`-Xlinker <arg>`、`-Wl,<arg>` 插入 `-o` 之后与默认链接库之前，均透传给外部 C 编译器 argv；`-I` 仍是 X 模块搜索路径而不是 C 头路径（C 头路径用 `-isystem` 或 `--cflags`）；这些选项在 stage0 与 stage1 均已实现（stage1 镜像）。`x run -x`/`-v` 打印 C 编译器命令行后运行程序；`x env --json`/`-json` 输出键按名称排序的 JSON 对象（可跟 NAME 过滤）；`x test -failfast` 在首个失败后停止运行剩余测试（摘要仅计已运行测试）；`x clean -n` 为 `--dry-run` 别名；`x test` 的 `-skip`/`-shuffle`/`-short`/`-c`/`-o`/`-outputdir`/`-args`/`-exec` 以及 `-fullpath`/`-x`/`-vet`/`-parallel`/`-p` 同样在 stage0 与 stage1 均已实现（stage1 镜像）。第二批 C 透传选项同样在 stage0 与 stage1 均已实现（stage1 镜像）：`-include <file>`/`-imacros <file>` 校验文件存在，`-iquote <dir>`/`-idirafter <dir>`/`-isystem-after <dir>`/`-isysroot <dir>` 校验目录存在，`-march=<value>`/`-mtune=<value>`/`-mcpu=<value>`/`-fvisibility=<value>` 校验值非空，另有 16 个无值开关（`-ffreestanding`/`-fno-builtin`/`-fcommon`/`-fno-common`/`-fomit-frame-pointer`/`-fstack-protector`/`-fstack-protector-strong`/`-fstack-protector-all`/`-fno-stack-protector`/`-nostdlibinc`/`-nobuiltininc`/`-ffunction-sections`/`-fdata-sections`/`-fno-plt`/`-pedantic`/`-Qunused-arguments`），均在生成 C 输入之前按给出顺序透传给外部 C 编译器；`x vet -C <dir>`（首个命令选项，切换 cwd 后再解析输入文件/包模式）同样在 stage0 与 stage1 均已实现。
`x env` 名称：`XROOT`、`XVERSION`、`XSTDLIB`、`XCACHE`、`XCC`、`XCFLAGS`、`XOS`、`XARCH`、`XTARGET`（`XCACHE` 未设置 `X_CACHE` 时为 `<XROOT>/.xcache`）。

`x test` 默认递归发现当前目录下的 `*_test.x`（排序并跳过 `_build`、`.xcache`、`.git`），逐项使用与 `x run` 相同的编译管线编译运行；存在同名 `.out` 文件时要求退出码为 0 且 stdout 匹配，否则要求退出码为 0。`-run`/`-k` 按文件名/词干/模块名子串过滤；`-skip <pattern>` 在 `-run` 之后排除同样按子串匹配的测试（被跳过文件不编译；全部被跳过退出 2）；`-shuffle off|on|<seed>` 以固定 Park-Miller 种子确定性打乱顺序（`on` 取随机种子；`-list` 按打乱顺序列路径且不打印种子行；非 `--json` 运行时首行打印 `-test.shuffle <seed>`，`--json` 增加 `shuffle_seed` 字段）；`-short` 在测试子进程环境设置 `X_TEST_SHORT=1`（覆盖继承值，其余环境保留；测试程序经 `os.environment` 读取，X 无 testing 框架）；`-c` 将每个选中测试经 C 编译器编译为可执行文件（默认当前目录 `<stem>.test`，Windows 加 `.exe`）而不执行、不比对 `.out`（`--json` 条目增加 `output` 字段）；`-o <path>` 仅与 `-c` 及单个选中测试同用，指定输出文件路径（Windows 缺 `.exe` 时自动追加；缺 `-c`、多测试、目录路径、与 `-list` 或 `-outputdir` 同用退出 2）；`-outputdir <dir>`（也可 `-outputdir=<dir>`）校验并在缺失时递归创建输出目录（空值、已存在但不是目录或创建失败退出 2）；与 `-c` 同用时默认输出文件写到该目录下 `<stem>.test`（Windows 加 `.exe`；人类输出行与 `--json` 条目 `output` 路径一致），多个选中测试同名词干时按清洗后的相对路径词干消歧（如 `a/same_test.x` -> `a_same_test.test`），消歧后仍碰撞退出 2；无 `-c` 的运行模式仍校验/创建目录，但测试二进制为临时文件并在结束后删除、不在该目录留存产物；该选项在 stage0 与 stage1 均已实现（stage1 镜像）；`-args [args...]` 停止选项解析，将余下参数原样作为 argv 传给每个测试程序；`-exec "<prog> [args...]"` 按空格拆分命令（同 `--cc`），以 `<prog> [args...] <test-exe> [test-args...]` 经包装程序执行测试；`-fullpath` 将输出行、`-list`、verbose/`-x` 命令与 JSON `file` 字段中的显示路径转为绝对 POSIX 路径（仅显示变化，源码解析与过滤不变）；`-x` 在执行前打印每个测试的 `compile <file>: <C 编译器命令>` 与 `run <file>: <命令>` 行（不打印捕获输出；与 `-v` 同用不重复命令行，`-v` 仍打印输出块），`--json` 时每个条目在 `message`/`output` 之后增加 `commands` 字符串数组；`-vet off|list|all`（也可 `-vet=value`）在编译前对每个选中测试运行 `x vet` 的解析期规则，默认 `off`（X 保留既有行为，与 Go 默认 `list` 不同；X 无精选规则子集，`list` 与 `all` 同义运行全部规则，`off` 禁用），任何诊断使该测试在编译前失败（退出码 1，`--json` 中 `exit_code` 为 -1），`-list` 不运行 vet；`-parallel <n>`（默认 1 顺序执行）与 `-p <n>` 别名（也接受 `-parallel=n`/`-p=n`）最多并发编译/运行 n 个测试程序（C 编译器与测试进程作为子进程并发，单调度进程轮询 `waitpid`；结果行与 JSON 条目保持选择顺序，`-x` 命令行在每条命令开始时打印，`-failfast` 在已完成测试失败后停止启动新测试并等待已运行测试完成，支持 `-c`）；`--json` 输出 `{ok,total,passed,failed,tests:[{name,file,passed,exit_code,duration_ms,message}]}`（shuffle 时含 `shuffle_seed`，`-c` 条目含 `output`，`-x` 条目含 `commands`，`exit_code` 在编译/vet 失败或超时时为 -1）；无匹配或用法错误退出 2，失败退出 1，全部通过退出 0。
`x init`/`x new` 生成 `main.x` 与 `x.mod`（`module <目录名>`、`x 0.1.0`）。`x.mod` 格式为行式清单（`module <path>` 必需一次；`x <version>` 可选；`require <module-path>` 可多次，仅解析 `x.work` 工作区模块或唯一标准库模块名），`x.work` 为 `use <dir>` 列表；详见 `../doc/x-modules.md`。`x mod init [path]` 在当前目录写 `x.mod`；`x mod tidy` 校验当前 `x.mod` 并对全部非测试 `.x` 运行前端检查（不联网、不改写清单），成功输出 `tidy ok (<包数> packages, <文件数> files)`；`x work init [dirs...]` 创建 `x.work`，`x work use [dirs...]` 添加模块目录（先校验全部目录再写；无参数打印现有 `use` 行）。
包模式：`./...`（或 `...`）、`./dir/...`、`.` 与目录路径会从最近 `x.mod` 模块根（若最近为 `x.work` 则按工作区 `use` 目录）发现包目录（含 `.x` 文件的目录，跳过 `_build`/`.xcache`/`.git` 与 `.`/`_` 开头目录）；`x build` 跳过 `*_test.x`，`x check`/`x vet` 包含全部 `.x`，`x test` 仅对含 `...` 的参数做模式展开。`x build` 多文件模式默认写到当前目录或 `-o <目录>`，`-o` 非目录或同时给多个 `--emit-c`/`--emit-xir` 时退出 2，按排序遇错即停。
`x bench` 编译一次后运行程序 N 次（默认 5，`--warmup` 次预热不计时，`-timeout` 单次超时秒数默认 60），输出 `bench <file> n=<N> min=<x.x>ms mean=<x.x>ms median=<x.x>ms`（`-v` 追加每次 `run i: <x.x>ms`），`--json` 输出 `{ok,file,runs,durations_ms,min_ms,mean_ms,median_ms}`（失败为 `{ok:false,file,error}`）；这是整程序墙钟计时工具而非基准函数框架。`x profile` 分别计时 `lower`（前端到 XIR）、`codegen`（XIR→C23）、`cc`（C 编译器）与 `run`（单次运行），输出五行 `lower:/codegen:/cc:/run:/total:` 或 `--json` 对象 `{ok,file,lower_ms,codegen_ms,cc_ms,run_ms,total_ms}`；这是阶段耗时拆解而非采样剖析器（不产出 pprof）。两者程序非零退出时返回该退出码，前端/编译错误退出 1，缺文件/用法错误退出 2。
`x vet` 仅解析 AST，不检查导入与类型；有警告或错误退出 1，用法/IO 错误退出 2。`-C <dir>` 必须是首个命令选项（全局 `-v`/`-q`/`--color` 之后），校验目录存在后切换工作目录再解析输入文件/包模式；缺失/非目录/重复/非首位退出 2（stage0 与 stage1 均已实现）。
`x doc` 仅解析；模块含显式 `export` 列表时仅文档化导出声明（`--all` 包含私有），解析错误退出 1，缺文件/用法错误退出 2。
`x fmt` 与独立工具 `xfmt` 共用 `compiler/lib/xfmt.ml`（分词流 + 语法注解打印，保留全部注释与字面量拼写，格式化幂等）；`-l`/`--check` 列出有差异的文件并在有差异时退出 1，`-w` 原地写回，`-d` 打印简化统一风格差异，`--ast-check` 只解析检查；语法错误退出 1（`file:line:col: error: ...`），用法/缺文件退出 2。

## 当前语言特性与限制

已支持的主要特性包括：

- `let` / `let mutable` / 常量、可变参数与赋值、复合赋值；
- 记录（`record`）、choice（`choice`）与 `when` 模式匹配（包括带字段的构造器、tuple 模式与守卫）、类型测试/转换；
- 列表、映射、元组、区间、`for`/`while`/`loop`（含标签、`break`/`continue`）、索引与切片；
- 字符串插值、转义、原始字符串、字符串构建器与常用内置函数；
- 标准库模块导入：`import unicode`、`import filesystem`、`import http` 等 455 个标准库模块按 C/Go/Zig/Rust 领域层级组织为标准库目录（`stdlib/core/{lang,math,text,data,encoding,algorithms}/`、`stdlib/platform/{io,fs,os,process,time,sync,net}/`、`stdlib/ext/{crypto,tls,http,compression,debug,image,arch,database,system,compat-c,compat-go,compat-zig,compat-rust}/`，分别 90 / 54 / 311 个模块）；加载器同时兼容旧的平铺路径 `stdlib/<模块名>.x` 与各层平铺位置，并在 `core/`、`platform/`、`ext/` 下递归（最多 16 层）按唯一文件名查找，要求简单导入基础文件名全局唯一，重复基础文件名会报歧义错误；也支持限定路径导入（`core.math`、`platform.io`、`ext.net.http` 或 `"ext/net/http"`）。模块导出符号使用 `<模块名>_` 前缀，`regex.count(...)`、`bigint.from_integer(...)` 等限定调用会降低为对应前缀函数调用；模块常量支持 `limits.INTEGER_MAX` 形式的限定访问（降低为 `LIMITS_INTEGER_MAX`）。可用 `X_STDLIB` 指定标准库目录；找不到模块、重复基础文件名或循环导入会报编译错误；
- 递归函数、参数按名称或位置传递，以及带线程安全根集合的动态运行时（运行时提供真实 OS 同步/套接字原语与语言并发原语）；
- 函数值与闭包：匿名 `function (...) -> ... { ... }`、命名函数作为一等函数值、按词法作用域捕获变量、可变捕获共享（自动装箱为 `K_BOX`，闭包与外层函数看到同一可变状态）、函数值支持位置与命名实参调用、闭包作为参数/返回值/容器元素，以及闭包内异常向外传播；
- 异常：`try` / `catch name: Type` / 无类型 `catch` / `finally` / `throw`；采用显式传播（不使用 `setjmp`/`longjmp`），支持按运行时类型选择 `catch` 分支、嵌套 `try`、`finally` 在正常结束、`throw`、`return`、`break`、`continue` 路径执行（`return` 的值在求值时快照），未捕获的 `throw` 由运行时报告 `unhandled throw` 并以非零状态退出；运行时 panic（越界、除零、整数溢出等）仍不可捕获；
- 语言能力扩展：任意类型 `any`；`threads` 的 spawn/join/detach 与 `sync` 条件变量/栅栏/原子操作；内联与裸汇编：语句/表达式 `asm("模板", outputs: [["=r", mutable变量]], inputs: [["r", 表达式]], clobbers: ["memory"])`、模块级全局 `asm("...")`、`naked function` 与 `naked_asm("...")`（输出约束须为 `=`/`+`，带操作数模板用 `%0`/`%%rax` 等 GCC 占位符）；C ABI FFI（`_runtime_ffi_load/lookup/lookup_ordinal/close/call0..8`、`_runtime_ffi_callback/callback_release`、`_runtime_mem_*` 内存读写与 UTF-16/UTF-8 字符串辅助）；套接字/地址选项/`io_from_fd`/Unix 域套接字/DNS 解析/9 字段网络接口枚举（含 MTU 与多播）、栈回溯与符号化（Windows DbgHelp PDB 行号、POSIX `dladdr`）、CPU/线程剖析、`_runtime_cpu_feature_detected` 与 x86 硬件指令原语（cpuid/rdtsc/rdrand/rdseed/mxcsr/xgetbv/xsetbv/缓存刷新/fxsave/fxrstor/xsave/xrstor/事务扩展/cmpxchg16b/AMX），阻塞套接字与文件 I/O 在阻塞期间释放运行时锁；`StringBuilder` 容量/预留通过 `_runtime_builder_capacity`/`_runtime_builder_reserve` 暴露；
- 并发：`Channel<T>`、`Channel<send: T>`、`Channel<receive: T>`（无缓冲同步通道，`.send(value)` 阻塞到被接收、`.receive()` 阻塞到有值；方向类型在类型检查阶段限制可用操作；`Channel()` 可省略静态元素类型），`concurrently { ... }` 启动并发任务，`wait for any { let pattern = channel.receive() => { ... } ... channel.send(value) => { ... } }` 按源码顺序选择首个就绪的通信子句（发送与接收子句均可，多个通信同时就绪按源码顺序；`wait for any` 的接收子句会登记可接收意向以便与另一线程的发送子句配对）。每个函数为其 `concurrently` 任务维护一个任务组，并在函数正常返回、提前 `return`、显式 `throw` 或未捕获异常离开函数前等待全部任务完成；`return` 的值在运行 `finally` 与等待任务之前求值并快照；任务中的未捕获 `throw` 在汇合点传播给所在函数。运行时使用可重入全局运行时锁（GIL）序列化 X 代码并协调多线程 GC；通道等待、任务 `join`、休眠/让出和 `sync` 阻塞原语在阻塞期间释放运行时锁，因此任务可互相推进；但当前实现不提供 CPU 级并行、任务取消或抢占式调度。

当前原型已补充 `export` 可见性强制（含 `export` 的模块，未标记 `export` 的顶层声明为私有，跨模块调用报错；无 `export` 的旧模块保持自动公开以兼容现有标准库）和 `interface` 静态一致性检查（重复接口/方法/参数，以及按约定 `<I>Impl` 记录的接口实现与签名检查；语言语法尚无 `record ... implements ...`）。当前原型仍未实现的局部能力：匿名函数与函数值尚不支持默认参数值，记录方法尚不能作为一等函数值引用，泛型仍以运行时动态类型为主。运行时保持动态类型检查与 NaN-boxed 通用值表示；上述优化只对中端能够静态证明类型/容器形状的槽位与操作生成原生快速路径，其他情况回退到通用运行时。

## 测试与基准

- 功能冒烟测试覆盖了列表/映射、记录、choice、`when`、循环、字符串构建器、字符串插值与时间函数。
- 编译器级回归测试位于 `compiler/tests/`：`lexer_parser/`（65 项）、`lower_codegen/`（40 项）、`interface/`（17 项）、`export_visibility/`（13 项）、`toolchain_cli/`（79 项，覆盖 `x` 全部子命令/选项/帮助/env/check/build/run/xir/test/fmt/vet/doc/list/clean/init/new/mod/work/bench/profile、包模式、新增 build/run/check/test/env/clean 选项（含 build/run 的 `-C` 与两批 C 编译器透传（首批 `-D`/`-U`/`-isystem`/`-L`/`-Xlinker`/`-Wl,`/`-Wa,`/`-Wp,`/`-nostdinc`/`-pthread`/`-pipe`/`-w`，第二批 `-include`/`-imacros`/`-iquote`/`-idirafter`/`-isystem-after`/`-isysroot`/`-march=`/`-mtune=`/`-mcpu=`/`-fvisibility=` 与 16 个无值开关）、`x vet -C`，test `-skip`/`-shuffle`/`-short`/`-c`/`-o`/`-outputdir`/`-args`/`-exec`/`-fullpath`/`-x`/`-vet`/`-parallel`/`-p`）与错误退出码）、`xfmt/`（32 项，黄金/幂等/XIR 与运行等价/CLI 模式），均可 `python -I compiler/tests/<suite>/run.py` 运行；统一入口 `python -I compiler/tests/run_all.py`（支持 `--suite NAME`、`--json OUT`、`--x-bin PATH`，按序运行六个套件并汇总 PASS/FAIL/耗时）；stage0 统一验证 `python -I compiler/tools/stage0_verify.py --quick`（快速分层：stage0_check、stage0_runtime、language；去掉 `--quick` 追加 compiler/tests/run_all.py 与 stage1 自测，`--full` 可选运行 verify_all.py）；stage0 就绪检查 `python -I compiler/tools/stage0_check.py [--smoke]`；编译时间测绘 `python -I compiler/tools/compile_time.py`；stage1 词法骨架及自测在 `compiler/stage1/`；stage0 运行时核心规格/原型在 `doc/x-stage0-runtime-core.md` 与 `compiler/stage0_runtime/`；自举计划见 `../doc/x-bootstrap-plan.md`。
- 语言特性测试位于 `../test/language/`：`closures_test.x`、`exceptions_test.x`、`concurrency_test.x`、`control_flow_test.x`、`runtime_primitives_test.x` 以及 `negative/` 下的方向类型检查与未捕获异常用例；运行方式为 `python -I test/language/run.py`（当前 8/8 通过）。
- 标准库源码位于 `../stdlib/`，当前共 455 个模块全部已实现并可 `import`（按目录树统计：`core/` 90 个、`platform/` 54 个、`ext/` 311 个，分别组织在 `lang/math/text/data/encoding/algorithms`、`io/fs/os/process/time/sync/net`、`crypto/tls/http/compression/debug/image/arch/database/system/compat-*` 子目录）：包括设计基线的 `core/text/regex.x` 通用贪婪正则表达式引擎、`core/math/bigint.x` 任意精度整数（含一般乘法与 Knuth D 长除法）等 45 个模块，以及为逐项覆盖 C23、Go 1.27、Zig 0.17、Rust 1.99 标准库 API 新增的核心/平台/扩展模块（完整清单、各目录模块说明与函数/记录/choice/常量计数见 `../stdlib/README.md`）。逐项 API 对应表见 `../doc/api-coverage/`（四语言均 100% 有对应）。模块均以 X 源码实现（复杂数值/解析、字节缓冲区、平台与网络原语经运行时通用原语支撑），零第三方依赖；各模块受限范围与平台适配详见 `../stdlib/README.md` 与模块源码注释。标准库测试位于 `../test/stdlib/`（当前 434 个 `*_test.x`），运行方式为 `python -I test/stdlib/run.py`（可用 `X_BIN` 指定编译器）。
- CLBG 基准测试集位于 `../benchmarks/clbg/`，包含全部十个 CLBG 基准的 X 与 C、Go、Zig、Rust 单线程实现、按 CLBG 方法执行的 runner、FASTA 标准输入生成与输出校验。运行：

```bash
# 在仓库根目录
python benchmarks/clbg/run.py --validate-only   # 标准输入的单次输出校验
python benchmarks/clbg/run.py                  # 完整 CLBG 流程（默认 12 次测量）
python benchmarks/clbg/run.py --sizes reduced --runs 3   # 快速冒烟测试
python benchmarks/clbg/run.py --input-dir <持久缓存目录>  # 复用标准 FASTA 输入文件
```

详见 `../benchmarks/clbg/README.md`。
