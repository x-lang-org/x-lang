# X CLI 目录（工具链审计基线）

> 审计日期：2026-12-24 · 由 `compiler/tools/toolchain_coverage/gen_tables.py` 从 `x_cli_catalog.py` 生成；`CATALOG` 中的每个 token 都有实现与测试对应，四张工具链表中的 ✅ 对应项必须引用这里的 token。

| 类别 | 条目 | 说明 |
| --- | --- | --- |
| 环境变量 | `env X_CACHE` | 缓存目录（x env XCACHE 默认 <XROOT>/.xcache） |
| 环境变量 | `env X_CC` | C 编译器命令（默认 cc；Windows 默认 zig cc） |
| 环境变量 | `env X_CFLAGS` | 额外 C 编译器选项 |
| 环境变量 | `env X_STDLIB` | 标准库根目录搜索路径 |
| 清单 | `manifest x.mod module` | x.mod 的 module <path> 指令（必需，唯一） |
| 清单 | `manifest x.mod require` | x.mod 的 require <module-path> 指令（只能解析到 x.work 模块或 stdlib 模块） |
| 清单 | `manifest x.mod x` | x.mod 的 x <version> 指令（可选，X 编译器/语言兼容版本） |
| 清单 | `manifest x.work use` | x.work 的 use <dir> 指令（工作区模块目录） |
| X CLI | `x --color` | 颜色模式 --color=auto\|always\|never（校验取值） |
| X CLI | `x --help` | 打印帮助（--help） |
| X CLI | `x --quiet` | quiet 模式（接受并校验） |
| X CLI | `x --verbose` | verbose 模式（接受并校验） |
| X CLI | `x --version` | 打印编译器版本（--version 别名） |
| X CLI | `x -V` | 打印编译器版本（-V 别名） |
| X CLI | `x -h` | 打印帮助（-h） |
| X CLI | `x -q` | quiet 模式（接受并校验） |
| X CLI | `x -v` | verbose 模式（接受并校验） |
| X CLI | `x bench` | 编译一次后多次运行 X 程序并统计墙钟耗时（x bench <file.x>[-n N]） |
| X CLI | `x bench --` | 结束选项解析（其后不接受参数） |
| X CLI | `x bench --cc` | 指定 C 编译器命令 |
| X CLI | `x bench --cflags` | 追加 C 编译器选项 |
| X CLI | `x bench --count` | 计时运行次数（--count <count>） |
| X CLI | `x bench --debug` | 向 C 编译器追加 -g（--debug 别名） |
| X CLI | `x bench --help` | 打印 bench 帮助 |
| X CLI | `x bench --json` | 输出单行 JSON 计时对象 |
| X CLI | `x bench --opt` | 优化级别 --opt <0\|1\|2\|3\|s> |
| X CLI | `x bench --release` | 使用默认发布优化级别（3） |
| X CLI | `x bench --timeout` | 单次运行超时秒数（--timeout <seconds>） |
| X CLI | `x bench --warmup` | 不计时的预热运行次数（--warmup <count>） |
| X CLI | `x bench -O` | 优化级别 -O <0\|1\|2\|3\|s> |
| X CLI | `x bench -g` | 向 C 编译器追加 -g |
| X CLI | `x bench -h` | 打印 bench 帮助 |
| X CLI | `x bench -n` | 计时运行次数（-n <count>，默认 5） |
| X CLI | `x bench -timeout` | 单次运行超时秒数（-timeout/--timeout <seconds>，默认 60） |
| X CLI | `x build` | 编译 X 源文件为可执行文件（x build <file.x>） |
| X CLI | `x build --cc` | 指定 C 编译器命令（--cc "cc command"） |
| X CLI | `x build --cflags` | 追加 C 编译器选项（--cflags "flags"） |
| X CLI | `x build --compile-only` | 只编译为对象文件（--compile-only 别名） |
| X CLI | `x build --debug` | 向 C 编译器追加 -g（--debug 别名） |
| X CLI | `x build --dry-run` | 打印 C 编译器命令行但不执行（--dry-run 别名） |
| X CLI | `x build --emit` | 只生成产物：--emit c\|xir\|exe |
| X CLI | `x build --emit-asm` | 产出汇编 .s（--emit-asm 别名） |
| X CLI | `x build --emit-c` | 同时生成 C23 源文件（--emit-c file.c） |
| X CLI | `x build --emit-xir` | 同时生成 XIR 文本（--emit-xir file.xir） |
| X CLI | `x build --help` | 打印 build 帮助 |
| X CLI | `x build --json` | 诊断以 JSON 输出到 stdout；配合 -n/-x/verbose 时输出 {"ok":true,"commands":[...]} |
| X CLI | `x build --message-format=json` | 诊断以 JSON 输出到 stdout（--message-format json） |
| X CLI | `x build --opt` | 优化级别 --opt <0\|1\|2\|3\|s> |
| X CLI | `x build --release` | 使用默认发布优化级别（3） |
| X CLI | `x build --target` | 目标三元组（host 与列出的 5 个受支持目标；其余报错） |
| X CLI | `x build --verbose` | verbose 构建（--verbose 别名） |
| X CLI | `x build -C` | 先切换工作目录再解析输入/包模式/输出并构建（必须是首个命令选项；缺目录或非目录退出 2；stage0 与 stage1 均实现） |
| X CLI | `x build -D` | 校验非空宏并向外部 C 编译器透传 -D <macro>（也接受 -D<macro>；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -I` | 把目录加入 X 模块 import 搜索路径（先于标准库根；可重复） |
| X CLI | `x build -L` | 校验目录存在并向外部 C 编译器透传 -L <dir>（库搜索目录；也接受 -L<dir>；置于 -o 之后与默认链接库之前；stage0 与 stage1 均实现） |
| X CLI | `x build -O` | 优化级别 -O <0\|1\|2\|3\|s>（也接受 -O<n>） |
| X CLI | `x build -Qunused-arguments` | 向外部 C 编译器透传 -Qunused-arguments（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -S` | 由外部 C 编译器把生成的 C23 编译为汇编 .s（不链接；默认 <base>.s） |
| X CLI | `x build -U` | 校验非空宏并向外部 C 编译器透传 -U <macro>（也接受 -U<macro>；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -Wa,<arg>` | 向外部 C 编译器透传 -Wa,<arg>（汇编器参数；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -Wl,<arg>` | 向外部 C 编译器透传 -Wl,<arg>（链接器参数；置于 -o 之后与默认链接库之前；stage0 与 stage1 均实现） |
| X CLI | `x build -Wp,<arg>` | 向外部 C 编译器透传 -Wp,<arg>（预处理器参数；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -Xlinker` | 向外部 C 编译器透传 -Xlinker <arg>（链接器参数；置于 -o 之后与默认链接库之前；stage0 与 stage1 均实现） |
| X CLI | `x build -a` | 强制重建（X 无构建缓存，每次 build 都全量重建；接受并保持该语义） |
| X CLI | `x build -c` | 只编译为对象文件（外部 C 编译器 -c，不链接；默认输出 <base>.o） |
| X CLI | `x build -fcommon` | 向外部 C 编译器透传 -fcommon（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fdata-sections` | 向外部 C 编译器透传 -fdata-sections（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -ffreestanding` | 向外部 C 编译器透传 -ffreestanding（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -ffunction-sections` | 向外部 C 编译器透传 -ffunction-sections（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fno-builtin` | 向外部 C 编译器透传 -fno-builtin（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fno-common` | 向外部 C 编译器透传 -fno-common（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fno-plt` | 向外部 C 编译器透传 -fno-plt（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fno-stack-protector` | 向外部 C 编译器透传 -fno-stack-protector（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fomit-frame-pointer` | 向外部 C 编译器透传 -fomit-frame-pointer（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fstack-protector` | 向外部 C 编译器透传 -fstack-protector（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fstack-protector-all` | 向外部 C 编译器透传 -fstack-protector-all（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fstack-protector-strong` | 向外部 C 编译器透传 -fstack-protector-strong（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -fvisibility=<value>` | 校验值非空并向外部 C 编译器原样透传 -fvisibility=<value>（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -g` | 向 C 编译器追加 -g |
| X CLI | `x build -h` | 打印 build 帮助 |
| X CLI | `x build -idirafter` | 校验目录存在并向外部 C 编译器透传 -idirafter <dir>（后置包含搜索目录；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -imacros` | 校验文件存在并向外部 C 编译器透传 -imacros <file>（前置宏包含文件；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -include` | 校验文件存在并向外部 C 编译器透传 -include <file>（前置包含文件；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -iquote` | 校验目录存在并向外部 C 编译器透传 -iquote <dir>（引号包含搜索目录；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -isysroot` | 校验目录存在并向外部 C 编译器透传 -isysroot <dir>（系统根目录；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -isystem` | 校验目录存在并向外部 C 编译器透传 -isystem <dir>（系统头搜索目录；-I 仍是 X 模块搜索路径；stage0 与 stage1 均实现） |
| X CLI | `x build -isystem-after` | 校验目录存在并向外部 C 编译器透传 -isystem-after <dir>（系统包含搜索路径末尾目录；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -march=<value>` | 校验值非空并向外部 C 编译器原样透传 -march=<value>（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -mcpu=<value>` | 校验值非空并向外部 C 编译器原样透传 -mcpu=<value>（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -mtune=<value>` | 校验值非空并向外部 C 编译器原样透传 -mtune=<value>（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -n` | 运行前端/代码生成并打印 C 编译器命令行，但不执行也不写产物 |
| X CLI | `x build -nobuiltininc` | 向外部 C 编译器透传 -nobuiltininc（禁用内建头目录；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -nostdinc` | 向外部 C 编译器透传 -nostdinc（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -nostdlibinc` | 向外部 C 编译器透传 -nostdlibinc（仅禁用标准系统头目录；置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -o` | 指定输出文件/目录路径（-o output） |
| X CLI | `x build -pedantic` | 向外部 C 编译器透传 -pedantic（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -pipe` | 向外部 C 编译器透传 -pipe（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -pthread` | 向外部 C 编译器透传 -pthread（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -v` | verbose 构建：打印 compile <file>: <command> |
| X CLI | `x build -w` | 向外部 C 编译器透传 -w 抑制 C 编译警告（置于生成的 C 输入之前；stage0 与 stage1 均实现） |
| X CLI | `x build -x` | 执行前打印每个 C 编译器命令行（-x） |
| X CLI | `x check` | 仅运行前端流水线（parse/loader/interface/lower，不调用 C 编译器） |
| X CLI | `x check --help` | 打印 check 帮助 |
| X CLI | `x check --json` | 诊断以 JSON 输出到 stdout |
| X CLI | `x check --message-format=json` | 诊断以 JSON 输出到 stdout（--message-format json） |
| X CLI | `x check -I` | 把目录加入 X 模块 import 搜索路径 |
| X CLI | `x check -h` | 打印 check 帮助 |
| X CLI | `x clean` | 删除解析后的 XCACHE 目录（x clean [--dry-run]） |
| X CLI | `x clean --dry-run` | 只打印将删除的路径而不删除（-n 为其别名） |
| X CLI | `x clean --help` | 打印 clean 帮助 |
| X CLI | `x clean -h` | 打印 clean 帮助 |
| X CLI | `x clean -n` | 只打印将删除的路径而不删除（--dry-run 别名） |
| X CLI | `x doc` | 从 X 源文件生成 Markdown API 文档（x doc <file.x> [-o out.md] [--all]） |
| X CLI | `x doc --all` | 包含未导出声明 |
| X CLI | `x doc --help` | 打印 doc 帮助 |
| X CLI | `x doc -h` | 打印 doc 帮助 |
| X CLI | `x doc -o` | 将 Markdown 写入指定路径（-o <path>） |
| X CLI | `x env` | 打印解析后的工具链环境变量（x env [NAME...]） |
| X CLI | `x env --help` | 打印 env 帮助 |
| X CLI | `x env --json` | 以 JSON 对象输出环境变量（键按名称排序，可跟 NAME 过滤） |
| X CLI | `x env -h` | 打印 env 帮助 |
| X CLI | `x env -json` | 同 --json（-json 别名） |
| X CLI | `x fmt` | 以规范风格格式化 X 源码（x fmt [options] [file.x ...]） |
| X CLI | `x fmt --` | 结束选项解析，其后均视为文件路径 |
| X CLI | `x fmt --ast-check` | 仅做解析检查，不输出格式化结果 |
| X CLI | `x fmt --check` | --list 的别名 |
| X CLI | `x fmt --diff` | 打印统一风格行差异（--diff） |
| X CLI | `x fmt --help` | 打印 fmt 帮助 |
| X CLI | `x fmt --list` | 列出格式与规范不同的文件（--list） |
| X CLI | `x fmt --write` | 原地写回格式化结果（--write） |
| X CLI | `x fmt -d` | 打印统一风格行差异（-d/--diff） |
| X CLI | `x fmt -h` | 打印 fmt 帮助 |
| X CLI | `x fmt -l` | 列出格式与规范不同的文件（-l/--list，有差异退出 1） |
| X CLI | `x fmt -w` | 原地写回格式化结果（-w/--write） |
| X CLI | `x help` | 打印总帮助或子命令帮助（x help [command]） |
| X CLI | `x help <command>` | 打印指定子命令的帮助（x help build\|run\|xir\|check\|env\|test\|list\|clean\|init\|new\|vet\|doc\|fmt\|mod\|work\|bench\|profile\|version\|help） |
| X CLI | `x init` | 在目录中创建最小 main.x 工程（x init [dir] [--force]） |
| X CLI | `x init --force` | 允许向非空目录写入 main.x |
| X CLI | `x init --help` | 打印 init 帮助 |
| X CLI | `x init -h` | 打印 init 帮助 |
| X CLI | `x list` | 列出标准库模块或路径下的 .x 文件（x list [path] [--json]） |
| X CLI | `x list --help` | 打印 list 帮助 |
| X CLI | `x list --json` | 输出 JSON 字符串数组 |
| X CLI | `x list -h` | 打印 list 帮助 |
| X CLI | `x list -m` | 打印最近 x.mod 的模块路径（x list -m） |
| X CLI | `x list -m --json` | 以 JSON 对象打印模块信息（x list -m --json） |
| X CLI | `x mod` | x.mod 模块清单管理（x mod init\|tidy） |
| X CLI | `x mod --help` | 打印 mod 帮助 |
| X CLI | `x mod -h` | 打印 mod 帮助 |
| X CLI | `x mod init` | 在当前目录创建 x.mod（x mod init [path]） |
| X CLI | `x mod init --help` | 打印 mod init 帮助 |
| X CLI | `x mod init -h` | 打印 mod init 帮助 |
| X CLI | `x mod tidy` | 校验 x.mod 与全部包的前端可解析性（不联网、不改写清单） |
| X CLI | `x mod tidy --help` | 打印 mod tidy 帮助 |
| X CLI | `x mod tidy -h` | 打印 mod tidy 帮助 |
| X CLI | `x new` | 创建含最小 main.x 的新目录（x new <dir> [--force]） |
| X CLI | `x new --force` | 允许向非空目录写入 main.x |
| X CLI | `x new --help` | 打印 new 帮助 |
| X CLI | `x new -h` | 打印 new 帮助 |
| X CLI | `x profile` | 编译与运行阶段耗时拆解（lower/codegen/cc/run/total，x profile <file.x>） |
| X CLI | `x profile --` | 结束选项解析（其后不接受参数） |
| X CLI | `x profile --cc` | 指定 C 编译器命令 |
| X CLI | `x profile --cflags` | 追加 C 编译器选项 |
| X CLI | `x profile --debug` | 向 C 编译器追加 -g（--debug 别名） |
| X CLI | `x profile --help` | 打印 profile 帮助 |
| X CLI | `x profile --json` | 输出单行 JSON 阶段耗时对象 |
| X CLI | `x profile --opt` | 优化级别 --opt <0\|1\|2\|3\|s> |
| X CLI | `x profile --release` | 使用默认发布优化级别（3） |
| X CLI | `x profile -O` | 优化级别 -O <0\|1\|2\|3\|s> |
| X CLI | `x profile -g` | 向 C 编译器追加 -g |
| X CLI | `x profile -h` | 打印 profile 帮助 |
| X CLI | `x run` | 编译并运行 X 源文件（x run <file.x>） |
| X CLI | `x run --` | 向被运行程序透传参数（x run <file.x> -- args...） |
| X CLI | `x run --cc` | 指定 C 编译器命令 |
| X CLI | `x run --cflags` | 追加 C 编译器选项 |
| X CLI | `x run --debug` | 向 C 编译器追加 -g（--debug 别名） |
| X CLI | `x run --help` | 打印 run 帮助 |
| X CLI | `x run --opt` | 优化级别 --opt <level> |
| X CLI | `x run --release` | 使用默认发布优化级别 |
| X CLI | `x run --verbose` | verbose 运行（--verbose 别名） |
| X CLI | `x run -C` | 先切换工作目录再解析输入并编译运行程序（必须是首个命令选项；缺目录或非目录退出 2；stage0 与 stage1 均实现） |
| X CLI | `x run -D` | 校验非空宏并向外部 C 编译器透传 -D <macro>（也接受 -D<macro>；stage0 与 stage1 均实现） |
| X CLI | `x run -I` | 把目录加入 X 模块 import 搜索路径 |
| X CLI | `x run -L` | 校验目录存在并向外部 C 编译器透传 -L <dir>（也接受 -L<dir>；stage0 与 stage1 均实现） |
| X CLI | `x run -O` | 优化级别 -O <level> |
| X CLI | `x run -Qunused-arguments` | 向外部 C 编译器透传 -Qunused-arguments（stage0 与 stage1 均实现） |
| X CLI | `x run -U` | 校验非空宏并向外部 C 编译器透传 -U <macro>（也接受 -U<macro>；stage0 与 stage1 均实现） |
| X CLI | `x run -Wa,<arg>` | 向外部 C 编译器透传 -Wa,<arg>（汇编器参数；stage0 与 stage1 均实现） |
| X CLI | `x run -Wl,<arg>` | 向外部 C 编译器透传 -Wl,<arg>（链接器参数；stage0 与 stage1 均实现） |
| X CLI | `x run -Wp,<arg>` | 向外部 C 编译器透传 -Wp,<arg>（预处理器参数；stage0 与 stage1 均实现） |
| X CLI | `x run -Xlinker` | 向外部 C 编译器透传 -Xlinker <arg>（链接器参数；stage0 与 stage1 均实现） |
| X CLI | `x run -fcommon` | 向外部 C 编译器透传 -fcommon（stage0 与 stage1 均实现） |
| X CLI | `x run -fdata-sections` | 向外部 C 编译器透传 -fdata-sections（stage0 与 stage1 均实现） |
| X CLI | `x run -ffreestanding` | 向外部 C 编译器透传 -ffreestanding（stage0 与 stage1 均实现） |
| X CLI | `x run -ffunction-sections` | 向外部 C 编译器透传 -ffunction-sections（stage0 与 stage1 均实现） |
| X CLI | `x run -fno-builtin` | 向外部 C 编译器透传 -fno-builtin（stage0 与 stage1 均实现） |
| X CLI | `x run -fno-common` | 向外部 C 编译器透传 -fno-common（stage0 与 stage1 均实现） |
| X CLI | `x run -fno-plt` | 向外部 C 编译器透传 -fno-plt（stage0 与 stage1 均实现） |
| X CLI | `x run -fno-stack-protector` | 向外部 C 编译器透传 -fno-stack-protector（stage0 与 stage1 均实现） |
| X CLI | `x run -fomit-frame-pointer` | 向外部 C 编译器透传 -fomit-frame-pointer（stage0 与 stage1 均实现） |
| X CLI | `x run -fstack-protector` | 向外部 C 编译器透传 -fstack-protector（stage0 与 stage1 均实现） |
| X CLI | `x run -fstack-protector-all` | 向外部 C 编译器透传 -fstack-protector-all（stage0 与 stage1 均实现） |
| X CLI | `x run -fstack-protector-strong` | 向外部 C 编译器透传 -fstack-protector-strong（stage0 与 stage1 均实现） |
| X CLI | `x run -fvisibility=<value>` | 校验值非空并向外部 C 编译器原样透传 -fvisibility=<value>（stage0 与 stage1 均实现） |
| X CLI | `x run -g` | 向 C 编译器追加 -g |
| X CLI | `x run -h` | 打印 run 帮助 |
| X CLI | `x run -idirafter` | 校验目录存在并向外部 C 编译器透传 -idirafter <dir>（后置包含搜索目录；stage0 与 stage1 均实现） |
| X CLI | `x run -imacros` | 校验文件存在并向外部 C 编译器透传 -imacros <file>（前置宏包含文件；stage0 与 stage1 均实现） |
| X CLI | `x run -include` | 校验文件存在并向外部 C 编译器透传 -include <file>（前置包含文件；stage0 与 stage1 均实现） |
| X CLI | `x run -iquote` | 校验目录存在并向外部 C 编译器透传 -iquote <dir>（引号包含搜索目录；stage0 与 stage1 均实现） |
| X CLI | `x run -isysroot` | 校验目录存在并向外部 C 编译器透传 -isysroot <dir>（系统根目录；stage0 与 stage1 均实现） |
| X CLI | `x run -isystem` | 校验目录存在并向外部 C 编译器透传 -isystem <dir>（-I 仍是 X 模块搜索路径；stage0 与 stage1 均实现） |
| X CLI | `x run -isystem-after` | 校验目录存在并向外部 C 编译器透传 -isystem-after <dir>（系统包含搜索路径末尾目录；stage0 与 stage1 均实现） |
| X CLI | `x run -march=<value>` | 校验值非空并向外部 C 编译器原样透传 -march=<value>（stage0 与 stage1 均实现） |
| X CLI | `x run -mcpu=<value>` | 校验值非空并向外部 C 编译器原样透传 -mcpu=<value>（stage0 与 stage1 均实现） |
| X CLI | `x run -mtune=<value>` | 校验值非空并向外部 C 编译器原样透传 -mtune=<value>（stage0 与 stage1 均实现） |
| X CLI | `x run -nobuiltininc` | 向外部 C 编译器透传 -nobuiltininc（禁用内建头目录；stage0 与 stage1 均实现） |
| X CLI | `x run -nostdinc` | 向外部 C 编译器透传 -nostdinc（stage0 与 stage1 均实现） |
| X CLI | `x run -nostdlibinc` | 向外部 C 编译器透传 -nostdlibinc（仅禁用标准系统头目录；stage0 与 stage1 均实现） |
| X CLI | `x run -pedantic` | 向外部 C 编译器透传 -pedantic（stage0 与 stage1 均实现） |
| X CLI | `x run -pipe` | 向外部 C 编译器透传 -pipe（stage0 与 stage1 均实现） |
| X CLI | `x run -pthread` | 向外部 C 编译器透传 -pthread（stage0 与 stage1 均实现） |
| X CLI | `x run -v` | verbose 运行：打印 compile <file>: <command> 后运行程序 |
| X CLI | `x run -w` | 向外部 C 编译器透传 -w 抑制 C 编译警告（stage0 与 stage1 均实现） |
| X CLI | `x run -x` | 编译前打印 C 编译器命令行 |
| X CLI | `x test` | 编译并运行 X 测试程序（*_test.x，比较 .out 与退出码） |
| X CLI | `x test --help` | 打印 test 帮助 |
| X CLI | `x test --json` | 输出 JSON 摘要（--json） |
| X CLI | `x test --message-format` | 输出 JSON 摘要（--message-format json） |
| X CLI | `x test --message-format=json` | 输出 JSON 摘要（--message-format=json） |
| X CLI | `x test --verbose` | 显示编译/运行命令与捕获输出 |
| X CLI | `x test -I` | 把目录加入 X 模块 import 搜索路径 |
| X CLI | `x test -args` | 停止选项解析并把余下参数原样传给测试程序（-args [args...]） |
| X CLI | `x test -c` | 只编译每个选中测试为可执行文件而不运行（-c，默认 <stem>.test(.exe)） |
| X CLI | `x test -count` | 每个测试重复运行次数（默认 1） |
| X CLI | `x test -exec` | 通过包装命令执行测试二进制（-exec "<prog> [args...]"） |
| X CLI | `x test -failfast` | 首个测试失败后停止运行剩余测试（摘要仅计已运行测试） |
| X CLI | `x test -fullpath` | 输出/-list/verbose/-x/JSON file 字段显示绝对路径（-fullpath；stage0 与 stage1 均实现） |
| X CLI | `x test -h` | 打印 test 帮助 |
| X CLI | `x test -json` | 输出 JSON 摘要（-json） |
| X CLI | `x test -k` | 按模式过滤测试（-k <pattern>，-run 别名） |
| X CLI | `x test -list` | 只列出匹配的测试路径而不运行 |
| X CLI | `x test -o` | 指定 -c 的测试二进制输出路径（-o <path>，仅单个测试且须为文件路径，不可与 -outputdir 同用） |
| X CLI | `x test -outputdir` | 指定 -c 默认测试可执行文件输出目录（-outputdir <dir> / -outputdir=<dir>；缺失时自动创建，非目录/空值/创建失败退出 2；多测试同名词干按清洗后的相对路径词干消歧，仍碰撞退出 2；运行模式仅校验/创建目录，测试二进制仍为临时文件并删除；stage0 与 stage1 均实现） |
| X CLI | `x test -p` | -parallel 的别名（-p <n>，把 Go 的包并行调整为测试程序并行；stage0 与 stage1 均实现） |
| X CLI | `x test -parallel` | 最多并发编译/运行 n 个测试程序（-parallel <n>，默认 1；结果保持选择顺序；stage0 与 stage1 均实现） |
| X CLI | `x test -run` | 按模式过滤测试（-run <pattern>） |
| X CLI | `x test -short` | 在测试子进程环境设置 X_TEST_SHORT=1（-short） |
| X CLI | `x test -shuffle` | 按 off\|on\|seed 确定性打乱测试顺序（-shuffle <off\|on\|N>） |
| X CLI | `x test -skip` | 排除文件名/词干/模块名包含模式的测试（-skip <pattern>，在 -run 之后过滤） |
| X CLI | `x test -timeout` | 单测试运行超时秒数（默认 120） |
| X CLI | `x test -v` | 显示编译/运行命令与捕获输出（-v 别名） |
| X CLI | `x test -vet` | 编译前对选中测试运行 x vet 解析期规则（-vet off\|list\|all；默认 off，list/all 同义；失败退出 1；stage0 与 stage1 均实现） |
| X CLI | `x test -x` | 执行前打印每个测试的 compile/run 命令行；--json 条目增加 commands 数组（-x；stage0 与 stage1 均实现） |
| X CLI | `x version` | 打印编译器版本（x version） |
| X CLI | `x version --help` | 打印 version 帮助 |
| X CLI | `x version --short` | 仅输出版本号（0.1.0） |
| X CLI | `x version -h` | 打印 version 帮助 |
| X CLI | `x vet` | 对 X 源文件运行保守静态检查（x vet <file.x>... [--json]） |
| X CLI | `x vet --help` | 打印 vet 帮助 |
| X CLI | `x vet --json` | 诊断以 JSON 输出到 stdout |
| X CLI | `x vet --message-format=json` | 诊断以 JSON 输出到 stdout（--message-format json） |
| X CLI | `x vet -C` | 先切换工作目录再解析输入文件/包模式并运行 vet（必须是首个命令选项；缺目录或非目录退出 2；stage0 与 stage1 均实现） |
| X CLI | `x vet -h` | 打印 vet 帮助 |
| X CLI | `x work` | x.work 工作区清单管理（x work init\|use） |
| X CLI | `x work --help` | 打印 work 帮助 |
| X CLI | `x work -h` | 打印 work 帮助 |
| X CLI | `x work init` | 创建工作区清单 x.work（x work init [dirs...]） |
| X CLI | `x work init --help` | 打印 work init 帮助 |
| X CLI | `x work init -h` | 打印 work init 帮助 |
| X CLI | `x work use` | 向 x.work 添加模块目录并列出已用目录（x work use [dirs...]） |
| X CLI | `x work use --help` | 打印 work use 帮助 |
| X CLI | `x work use -h` | 打印 work use 帮助 |
| X CLI | `x xir` | 打印 X 源文件的 XIR（x xir <file.x>） |
| X CLI | `x xir --help` | 打印 xir 帮助 |
| X CLI | `x xir -h` | 打印 xir 帮助 |
