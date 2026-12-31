# X CLI 目录（工具链审计基线）

> 审计日期：2026-12-24 · 由 `compiler/tools/toolchain_coverage/gen_tables.py` 从 `x_cli_catalog.py` 生成；`CATALOG` 中的每个 token 都有实现与测试对应，四张工具链表中的 ✅ 对应项必须引用这里的 token。

| 类别 | 条目 | 说明 |
| --- | --- | --- |
| 环境变量 | `env X_CACHE` | 缓存目录（x env XCACHE 默认 <XROOT>/.xcache） |
| 环境变量 | `env X_CARGO` | x cargo 使用的宿主 cargo 命令（默认 cargo） |
| 环境变量 | `env X_CC` | C 编译器命令（默认 cc；Windows 默认 zig cc） |
| 环境变量 | `env X_CFLAGS` | 额外 C 编译器选项 |
| 环境变量 | `env X_CLIPPY` | x clippy / x cargo clippy 使用的宿主命令（默认 cargo） |
| 环境变量 | `env X_GO` | x go 使用的宿主 go 命令（默认 go） |
| 环境变量 | `env X_RUSTC` | x rustc 使用的宿主 rustc 命令（默认 rustc） |
| 环境变量 | `env X_RUSTDOC` | x rustdoc 使用的宿主 rustdoc 命令（默认 rustdoc） |
| 环境变量 | `env X_RUSTFMT` | x rustfmt 使用的宿主 rustfmt 命令（默认 rustfmt） |
| 环境变量 | `env X_STDLIB` | 标准库根目录搜索路径 |
| 环境变量 | `env X_ZIG` | x zig 使用的宿主 zig 命令（默认 zig） |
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
| X CLI | `x ar` | 原生 ar 归档工具：创建/列举/提取/删除/打印静态库（GNU ar 格式 + 符号索引，不调用外部 ar/ranlib） |
| X CLI | `x ar --deterministic` | 确定性归档：零时间戳/属主（默认；D 修饰符） |
| X CLI | `x ar --help` | 打印帮助（-h/--help） |
| X CLI | `x ar --json` | 机器可读输出（t/x/s/r） |
| X CLI | `x ar --version` | 打印版本（-V/--version） |
| X CLI | `x ar -o` | 提取目录（-o <dir> / --output <dir>） |
| X CLI | `x ar -v` | verbose 输出（-v/--verbose） |
| X CLI | `x ar U` | 非确定性归档（U 修饰符） |
| X CLI | `x ar d` | 删除成员（d） |
| X CLI | `x ar p` | 把成员内容打印到 stdout（p） |
| X CLI | `x ar q` | 快速追加成员（q） |
| X CLI | `x ar r` | 创建/替换成员（r/rc/rcs） |
| X CLI | `x ar s` | 重建符号索引（s，ranlib 等价） |
| X CLI | `x ar t` | 列出成员名（t） |
| X CLI | `x ar x` | 提取成员（x，可配 -o <dir>） |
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
| X CLI | `x build --cache` | 启用内容寻址构建缓存（--cache；X_CACHE/stage0） |
| X CLI | `x build --cc` | 指定 C 编译器命令（--cc "cc command"） |
| X CLI | `x build --cflags` | 追加 C 编译器选项（--cflags "flags"） |
| X CLI | `x build --compile-only` | 只编译为对象文件（--compile-only 别名） |
| X CLI | `x build --debug` | 向 C 编译器追加 -g（--debug 别名） |
| X CLI | `x build --dry-run` | 打印 C 编译器命令行但不执行（--dry-run 别名） |
| X CLI | `x build --emit` | 只生成产物：--emit c\|xir\|exe |
| X CLI | `x build --emit-asm` | 产出汇编 .s（--emit-asm 别名） |
| X CLI | `x build --emit-c` | 同时生成 C23 源文件（--emit-c file.c） |
| X CLI | `x build --emit-llvm` | 输出 LLVM IR 文本到指定文件（--emit-llvm <file.ll> / --emit-llvm=<file.ll>；Round 4 接入） |
| X CLI | `x build --emit-xir` | 同时生成 XIR 文本（--emit-xir file.xir） |
| X CLI | `x build --facts` | 写出逐函数流水线 facts JSON（--facts <file.json>，单输入） |
| X CLI | `x build --gc` | 选择 GC：--gc lxr\|zgc\|greentea\|datas（也接受 --gc=<name>；默认 lxr） |
| X CLI | `x build --help` | 打印 build 帮助 |
| X CLI | `x build --interp` | 通过纯 X 解释器运行程序（--interp；Round 4 接入） |
| X CLI | `x build --jit` | 通过 JIT 后端运行程序（--jit；Round 4 接入） |
| X CLI | `x build --jobs` | 流水线并行 worker 上限（--jobs <n>） |
| X CLI | `x build --json` | 诊断以 JSON 输出到 stdout；配合 -n/-x/verbose 时输出 {"ok":true,"commands":[...]} |
| X CLI | `x build --legacy-c` | 选择 C23 后端（--legacy-c；默认后端，显式声明） |
| X CLI | `x build --message-format=json` | 诊断以 JSON 输出到 stdout（--message-format json） |
| X CLI | `x build --native` | 选择进程内 x86_64 原生后端（--native；Round 3 默认 C23 后端，原生后端由 Round 4 接入） |
| X CLI | `x build --no-cache` | 禁用构建缓存查找/写入（--no-cache，覆盖环境变量） |
| X CLI | `x build --opt` | 优化级别 --opt <0\|1\|2\|3\|s> |
| X CLI | `x build --pipeline` | XIR 优化流水线：legacy/none（默认）、xir-opt/default/gated/release/all 或逗号分隔 pass 列表（--pipeline <spec>） |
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
| X CLI | `x build -j` | 流水线并行 worker 上限（-j <n> / --jobs <n>） |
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
| X CLI | `x cargo` | Rust 工具链驱动：new/init/clean/tree/metadata/pkg/version 原生，其余校验后转发宿主 cargo（X_CARGO 覆盖） |
| X CLI | `x cargo bench` | 运行基准（转发宿主 cargo bench） |
| X CLI | `x cargo build` | 编译当前包（转发宿主 cargo build） |
| X CLI | `x cargo check` | 类型检查不产出二进制（转发宿主 cargo check） |
| X CLI | `x cargo clean` | 删除 target 目录（原生，--dry-run/--json） |
| X CLI | `x cargo clippy` | 运行 Clippy lint（转发宿主 cargo clippy） |
| X CLI | `x cargo doc` | 构建文档（转发宿主 cargo doc） |
| X CLI | `x cargo fmt` | 格式化 Rust 源码（转发宿主 cargo fmt / rustfmt） |
| X CLI | `x cargo help` | 打印 x cargo 帮助或子命令帮助 |
| X CLI | `x cargo init` | 在已有目录创建 Cargo 包（原生） |
| X CLI | `x cargo lint` | cargo clippy 的别名 |
| X CLI | `x cargo metadata` | 输出包元数据 JSON（原生，从 Cargo.toml/Cargo.lock） |
| X CLI | `x cargo new` | 创建 Cargo 包（原生：Cargo.toml、src/main.rs 或 --lib、.gitignore、.git/HEAD） |
| X CLI | `x cargo pkg` | 本地清单与锁文件工作流（add/remove/update/search/publish，不联网） |
| X CLI | `x cargo pkg add` | 向 Cargo.toml 添加依赖并记录到 Cargo.lock（原生） |
| X CLI | `x cargo pkg publish` | 校验 Cargo.toml 并生成确定性本地 .crate 归档与 .sha256（原生，不联网） |
| X CLI | `x cargo pkg remove` | 从 Cargo.toml 与 Cargo.lock 移除依赖（原生） |
| X CLI | `x cargo pkg search` | 在本地清单/锁文件条目中搜索（原生） |
| X CLI | `x cargo pkg update` | 按 Cargo.toml 要求刷新 Cargo.lock（原生） |
| X CLI | `x cargo run` | 运行本地包二进制（转发宿主 cargo run） |
| X CLI | `x cargo test` | 运行单元/集成测试（转发宿主 cargo test） |
| X CLI | `x cargo tree` | 显示依赖树（原生，从 Cargo.toml/Cargo.lock） |
| X CLI | `x cargo version` | 打印 Cargo 版本（宿主 cargo --version，缺失时回退） |
| X CLI | `x cc` | C 编译器驱动：校验/规范化常用开发选项后转发宿主 C 编译器（默认 X_CC，否则 Windows zig cc / Unix cc） |
| X CLI | `x cc --cc` | 覆盖 C 编译器命令（--cc <command>） |
| X CLI | `x cc --json` | 输出 {"ok":true,"command":"...","exit_code":N}（配合 -n 只输出 command） |
| X CLI | `x cc --target` | 目标三元组（--target <triple> / --target=<triple>） |
| X CLI | `x cc --version` | 打印宿主 C 编译器版本（--version） |
| X CLI | `x cc -D` | 定义预处理宏（-D <macro>[=<value>] / -D<macro>） |
| X CLI | `x cc -E` | 只预处理（-E） |
| X CLI | `x cc -I` | 头文件包含搜索目录（-I <dir> / -I<dir>） |
| X CLI | `x cc -L` | 库搜索目录（-L <dir> / -L<dir>） |
| X CLI | `x cc -O` | 优化级别 -O0/-O1/-O2/-O3/-Os/-Oz 或 -O <level> |
| X CLI | `x cc -Qunused-arguments` | 透传 -Qunused-arguments |
| X CLI | `x cc -S` | 只编译为汇编 .s（-S） |
| X CLI | `x cc -U` | 取消预处理宏（-U <macro> / -U<macro>） |
| X CLI | `x cc -W<warning>` | 任意 -W* 警告开关（如 -Wpedantic/-Wno-unused/-Wshadow/-Wconversion） |
| X CLI | `x cc -Wa,<arg>` | 透传 -Wa,<arg> |
| X CLI | `x cc -Wall` | 启用常用警告（-Wall） |
| X CLI | `x cc -Werror` | 警告视为错误（-Werror） |
| X CLI | `x cc -Wextra` | 启用额外警告（-Wextra） |
| X CLI | `x cc -Wl,<arg>` | 透传 -Wl,<arg> |
| X CLI | `x cc -Wp,<arg>` | 透传 -Wp,<arg> |
| X CLI | `x cc -Xlinker` | 透传 -Xlinker <arg> |
| X CLI | `x cc -c` | 只编译汇编为对象文件，不链接（-c） |
| X CLI | `x cc -f<flag>` | 任意 -f* 代码生成开关原样透传（如 -fno-strict-aliasing/-fwrapv/-fno-exceptions） |
| X CLI | `x cc -fPIC` | 透传 -fPIC |
| X CLI | `x cc -fPIE` | 透传 -fPIE |
| X CLI | `x cc -fcommon` | 透传 -fcommon |
| X CLI | `x cc -fdata-sections` | 透传 -fdata-sections |
| X CLI | `x cc -ffreestanding` | 透传 -ffreestanding |
| X CLI | `x cc -ffunction-sections` | 透传 -ffunction-sections |
| X CLI | `x cc -fno-builtin` | 透传 -fno-builtin |
| X CLI | `x cc -fno-common` | 透传 -fno-common |
| X CLI | `x cc -fno-omit-frame-pointer` | 透传 -fno-omit-frame-pointer |
| X CLI | `x cc -fno-plt` | 透传 -fno-plt |
| X CLI | `x cc -fno-stack-protector` | 透传 -fno-stack-protector |
| X CLI | `x cc -fomit-frame-pointer` | 透传 -fomit-frame-pointer |
| X CLI | `x cc -fstack-protector` | 透传 -fstack-protector |
| X CLI | `x cc -fstack-protector-all` | 透传 -fstack-protector-all |
| X CLI | `x cc -fstack-protector-strong` | 透传 -fstack-protector-strong |
| X CLI | `x cc -fvisibility=` | 透传 -fvisibility=<value> |
| X CLI | `x cc -g` | 生成调试信息（-g/-g0..-g3/-ggdb/-gdwarf） |
| X CLI | `x cc -h` | 打印 x cc 帮助（-h/--help） |
| X CLI | `x cc -idirafter` | 透传 -idirafter <dir> |
| X CLI | `x cc -imacros` | 透传 -imacros <file> |
| X CLI | `x cc -include` | 透传 -include <file> |
| X CLI | `x cc -iquote` | 透传 -iquote <dir> |
| X CLI | `x cc -isysroot` | 透传 -isysroot <dir> |
| X CLI | `x cc -isystem` | 透传 -isystem <dir> |
| X CLI | `x cc -isystem-after` | 透传 -isystem-after <dir> |
| X CLI | `x cc -l` | 链接库（-l <lib> / -l<lib>） |
| X CLI | `x cc -m32` | 透传 -m32 |
| X CLI | `x cc -m64` | 透传 -m64 |
| X CLI | `x cc -march=` | 透传 -march=<value> |
| X CLI | `x cc -mcpu=` | 透传 -mcpu=<value> |
| X CLI | `x cc -mtune=` | 透传 -mtune=<value> |
| X CLI | `x cc -n` | 只打印命令行不执行（-n / --dry-run） |
| X CLI | `x cc -no-pie` | 透传 -no-pie |
| X CLI | `x cc -nobuiltininc` | 透传 -nobuiltininc |
| X CLI | `x cc -nostdinc` | 透传 -nostdinc |
| X CLI | `x cc -nostdlib` | 透传 -nostdlib |
| X CLI | `x cc -nostdlibinc` | 透传 -nostdlibinc |
| X CLI | `x cc -o` | 指定输出文件（-o <file>） |
| X CLI | `x cc -pedantic` | 透传 -pedantic |
| X CLI | `x cc -pie` | 透传 -pie |
| X CLI | `x cc -pipe` | 透传 -pipe |
| X CLI | `x cc -pthread` | 透传 -pthread |
| X CLI | `x cc -rdynamic` | 透传 -rdynamic |
| X CLI | `x cc -shared` | 透传 -shared |
| X CLI | `x cc -static` | 透传 -static |
| X CLI | `x cc -std=` | 语言标准（-std=<standard> 或 -std <standard>） |
| X CLI | `x cc -v` | 执行前打印命令行（-v / --verbose） |
| X CLI | `x cc -w` | 透传 -w（抑制警告） |
| X CLI | `x cc -x` | 按指定语言处理输入（-x <language>） |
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
| X CLI | `x clippy` | Clippy lint 驱动：等价 x cargo clippy（X_CLIPPY 覆盖） |
| X CLI | `x diff-opt` | 以 -O0 与 -O3 各编译一次并比较退出码/stdout/stderr（x diff-opt <file.x> [-- args...]） |
| X CLI | `x diff-opt --` | 向被比较程序透传参数（x diff-opt <file.x> -- args...） |
| X CLI | `x diff-opt --cc` | 指定 diff-opt 使用的 C 编译器命令 |
| X CLI | `x diff-opt --cflags` | 追加 diff-opt 的 C 编译器选项 |
| X CLI | `x diff-opt --help` | 打印 diff-opt 帮助 |
| X CLI | `x diff-opt --json` | 以 JSON 输出 diff-opt 比较结果 |
| X CLI | `x diff-opt -I` | 把目录加入 diff-opt 的 X 模块 import 搜索路径 |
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
| X CLI | `x go` | Go 工具链驱动：项目状态命令原生实现，其余校验后转发宿主 go（X_GO 覆盖） |
| X CLI | `x go build` | 编译包与依赖（转发宿主 go build） |
| X CLI | `x go clean` | 清理 Go 构建/测试缓存（原生，-n 干跑） |
| X CLI | `x go doc` | 显示包/符号文档（转发宿主 go doc） |
| X CLI | `x go env` | 打印 Go 环境信息（转发宿主 go env） |
| X CLI | `x go fix` | 更新包以使用新 API（转发宿主 go fix） |
| X CLI | `x go fmt` | 格式化包源码（转发宿主 go fmt） |
| X CLI | `x go generate` | 处理源码生成 Go 文件（转发宿主 go generate） |
| X CLI | `x go help` | 打印 x go 帮助或子命令帮助 |
| X CLI | `x go list` | 列出包或模块（转发宿主 go list） |
| X CLI | `x go mod` | 模块维护（init/tidy/verify/graph 原生；download/edit/vendor/why 转发） |
| X CLI | `x go mod download` | 下载模块到本地缓存（转发宿主 go mod download） |
| X CLI | `x go mod graph` | 打印模块依赖图（原生，--json） |
| X CLI | `x go mod init` | 在当前目录创建 go.mod（原生） |
| X CLI | `x go mod tidy` | 校验 go.mod 并扫描 .go 导入（原生，--json） |
| X CLI | `x go mod verify` | 校验 go.sum 条目完整性（原生，--json） |
| X CLI | `x go run` | 编译并运行 Go 程序（转发宿主 go run） |
| X CLI | `x go test` | 测试包（转发宿主 go test） |
| X CLI | `x go tool` | 运行指定 go 工具（转发宿主 go tool） |
| X CLI | `x go version` | 打印 Go 版本（转发宿主 go version） |
| X CLI | `x go vet` | 报告包中可疑构造（转发宿主 go vet） |
| X CLI | `x go work` | 工作区维护（init/use 原生；edit/sync/vendor 转发） |
| X CLI | `x go work init` | 创建 go.work（原生） |
| X CLI | `x go work use` | 向 go.work 添加模块目录（原生） |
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
| X CLI | `x nm` | 原生符号表工具：列出 COFF/ELF64 对象、归档与可执行文件符号（不调用外部 nm） |
| X CLI | `x nm --defined-only` | 只显示已定义符号（--defined-only） |
| X CLI | `x nm --json` | 机器可读输出 |
| X CLI | `x nm --no-demangle` | 不反修饰符号名（--no-demangle，默认） |
| X CLI | `x nm --quiet` | 抑制文件头行（--quiet） |
| X CLI | `x nm --size-sort` | 按符号大小排序（--size-sort） |
| X CLI | `x nm -A` | 每个符号前加文件名（-A/-o/--print-file-name） |
| X CLI | `x nm -C` | 反修饰 C++ 符号名（-C/--demangle） |
| X CLI | `x nm -D` | 显示动态符号（-D/--dynamic，ELF .dynsym） |
| X CLI | `x nm -S` | 打印符号大小（-S/--print-size） |
| X CLI | `x nm -U` | 只显示已定义符号（-U/--defined-only） |
| X CLI | `x nm -V` | 打印版本（-V/--version） |
| X CLI | `x nm -a` | 包含调试符号（-a/--debug-syms） |
| X CLI | `x nm -g` | 只显示外部（全局）符号（-g/--extern-only） |
| X CLI | `x nm -h` | 打印帮助（-h/--help） |
| X CLI | `x nm -j` | 只打印符号名（-j/--just-symbols） |
| X CLI | `x nm -n` | 按地址数值排序（-n/--numeric-sort） |
| X CLI | `x nm -o` | 每个符号前加文件名（-o） |
| X CLI | `x nm -p` | 不排序（-p/--no-sort） |
| X CLI | `x nm -u` | 只显示未定义符号（-u/--undefined-only） |
| X CLI | `x objdump` | 原生对象检查工具：显示 COFF/ELF64 节头、符号表与 x86-64 反汇编摘要（不调用外部 objdump） |
| X CLI | `x objdump --help` | 打印帮助（--help） |
| X CLI | `x objdump --json` | 机器可读输出 |
| X CLI | `x objdump -D` | 反汇编全部节（-D/--disassemble-all） |
| X CLI | `x objdump -V` | 打印版本（-V/--version） |
| X CLI | `x objdump -d` | 反汇编可执行节（-d/--disassemble） |
| X CLI | `x objdump -f` | 显示文件头摘要（-f/--file-headers） |
| X CLI | `x objdump -h` | 显示节头（-h/--section-headers/--headers） |
| X CLI | `x objdump -j` | 限定节（-j <name>/--section=<name>） |
| X CLI | `x objdump -t` | 显示符号表（-t/--syms/--symbols） |
| X CLI | `x objdump -x` | 显示全部头信息（-x/--all-headers） |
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
| X CLI | `x run --cache` | 启用构建缓存（--cache） |
| X CLI | `x run --cc` | 指定 C 编译器命令 |
| X CLI | `x run --cflags` | 追加 C 编译器选项 |
| X CLI | `x run --debug` | 向 C 编译器追加 -g（--debug 别名） |
| X CLI | `x run --facts` | 写出逐函数流水线 facts JSON（--facts <file.json>） |
| X CLI | `x run --gc` | 选择 GC：--gc lxr\|zgc\|greentea\|datas（默认 lxr） |
| X CLI | `x run --help` | 打印 run 帮助 |
| X CLI | `x run --interp` | 通过纯 X 解释器运行程序（--interp；Round 4 接入） |
| X CLI | `x run --jit` | 通过 JIT 后端运行程序（--jit；Round 4 接入） |
| X CLI | `x run --jobs` | 流水线并行 worker 上限（--jobs <n>） |
| X CLI | `x run --legacy-c` | 选择 C23 后端（--legacy-c；默认） |
| X CLI | `x run --native` | 通过原生后端构建并运行（--native；Round 4 接入） |
| X CLI | `x run --no-cache` | 禁用构建缓存（--no-cache） |
| X CLI | `x run --opt` | 优化级别 --opt <level> |
| X CLI | `x run --pipeline` | XIR 优化流水线（--pipeline <spec>） |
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
| X CLI | `x run -j` | 流水线并行 worker 上限（-j <n> / --jobs <n>） |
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
| X CLI | `x rustc` | Rust 编译器驱动：校验常用选项后转发宿主 rustc（X_RUSTC 覆盖） |
| X CLI | `x rustc -C` | 代码生成选项 -C <flag>（转发宿主 rustc） |
| X CLI | `x rustdoc` | Rust 文档生成器驱动：转发宿主 rustdoc（X_RUSTDOC 覆盖） |
| X CLI | `x rustfmt` | Rust 格式化器驱动：转发宿主 rustfmt（X_RUSTFMT 覆盖） |
| X CLI | `x strip` | 原生对象裁剪工具：移除 COFF/ELF64 调试节（不调用外部 strip） |
| X CLI | `x strip --json` | 机器可读输出 |
| X CLI | `x strip --keep-section=` | 保留指定节（--keep-section=<name>） |
| X CLI | `x strip -V` | 打印版本（-V/--version） |
| X CLI | `x strip -g` | 只移除调试节（-g/-S/--strip-debug，默认） |
| X CLI | `x strip -h` | 打印帮助（-h/--help） |
| X CLI | `x strip -o` | 写入指定输出文件（-o <file>，仅单输入） |
| X CLI | `x strip -s` | 移除全部符号与调试节（-s/--strip-all） |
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
| X CLI | `x zig` | Zig 工具链驱动：init/targets/env/zen/version 原生，其余校验后转发宿主 zig（X_ZIG 覆盖） |
| X CLI | `x zig ar` | 归档工具（转发宿主 zig ar） |
| X CLI | `x zig ast-check` | 解析并校验 Zig 源码语法（转发宿主 zig ast-check） |
| X CLI | `x zig build` | 按 build.zig 构建项目（转发宿主 zig build；要求 build.zig） |
| X CLI | `x zig build-exe` | 从源码构建可执行文件（转发宿主 zig build-exe） |
| X CLI | `x zig build-lib` | 从源码构建库（转发宿主 zig build-lib） |
| X CLI | `x zig build-obj` | 从源码构建对象文件（转发宿主 zig build-obj） |
| X CLI | `x zig cc` | C 编译器驱动（转发宿主 zig cc） |
| X CLI | `x zig env` | 打印 Zig 环境信息（宿主 zig env，缺失时原生回退） |
| X CLI | `x zig fmt` | 格式化 Zig 源文件（转发宿主 zig fmt） |
| X CLI | `x zig help` | 打印 x zig 帮助或子命令帮助 |
| X CLI | `x zig init` | 初始化 Zig 项目：build.zig、build.zig.zon、src/main.zig（原生） |
| X CLI | `x zig objcopy` | 对象复制/裁剪工具（转发宿主 zig objcopy） |
| X CLI | `x zig objdump` | 对象检查工具（转发宿主 zig objdump） |
| X CLI | `x zig ranlib` | 归档索引工具（转发宿主 zig ranlib） |
| X CLI | `x zig run` | 构建并运行（转发宿主 zig run） |
| X CLI | `x zig targets` | 列出支持的目标架构/OS/ABI（原生，--json） |
| X CLI | `x zig test` | 构建并运行单元测试（转发宿主 zig test） |
| X CLI | `x zig test-obj` | 构建测试对象文件不链接（转发宿主 zig test-obj） |
| X CLI | `x zig translate-c` | 把 C 代码转换为 Zig 代码（转发宿主 zig translate-c） |
| X CLI | `x zig version` | 打印 Zig 版本（宿主 zig version，缺失时原生回退） |
| X CLI | `x zig zen` | 打印 Zig 格言（原生） |
