# X 工具链逐项对应表：Zig 0.17.1 工具链

> 审计日期：2026-12-24 · 基线：Zig 0.17.1 · 由 `compiler/tools/toolchain_coverage/gen_tables.py` 从 `data/zig_inventory.json` 与 `map_zig.py` 生成；请勿手工编辑。

- 来源项总数：**1567**
- 有 X 对应（✅）：**898**
- 未覆盖缺口（☐）：**0**
- 非目标/不适用（—）：**669**
- 覆盖率（✅/(✅+☐)，不含非目标）：**100.00%**（898/898）

状态口径：**✅** 表示 X 工具链已有经 `x_cli_catalog.py` 登记并由 `compiler/tests/toolchain_cli/run.py` 或 stage1 parity 验证的对应；**☐** 为尚未实现/未核对的缺口；**—** 为非目标或不适用（说明列逐条给出理由，不计入覆盖率分母）。

## 统计

| 类别 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 总计 | 1567 | 898 | 0 | 669 |

### 按类型

| 类型 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 命令 (`command`) | 30 | 21 | 0 | 9 |
| 选项 (`option`) | 1508 | 862 | 0 | 646 |
| 环境变量 (`env`) | 29 | 15 | 0 | 14 |

### 分组分布

| 分组 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| `zig` | 31 | 22 | 0 | 9 |
| `zig ar` | 8 | 8 | 0 | 0 |
| `zig ast-check` | 4 | 4 | 0 | 0 |
| `zig build` | 64 | 60 | 0 | 4 |
| `zig build-exe` | 195 | 106 | 0 | 89 |
| `zig build-lib` | 195 | 106 | 0 | 89 |
| `zig build-obj` | 195 | 106 | 0 | 89 |
| `zig cache-cat` | 1 | 0 | 0 | 1 |
| `zig env` | 29 | 15 | 0 | 14 |
| `zig fetch` | 9 | 0 | 0 | 9 |
| `zig fmt` | 8 | 7 | 0 | 1 |
| `zig init` | 2 | 2 | 0 | 0 |
| `zig libc` | 3 | 0 | 0 | 3 |
| `zig objcopy` | 15 | 15 | 0 | 0 |
| `zig objdump` | 18 | 18 | 0 | 0 |
| `zig ranlib` | 5 | 5 | 0 | 0 |
| `zig reduce` | 5 | 0 | 0 | 5 |
| `zig run` | 195 | 106 | 0 | 89 |
| `zig test` | 195 | 106 | 0 | 89 |
| `zig test-obj` | 195 | 106 | 0 | 89 |
| `zig translate-c` | 195 | 106 | 0 | 89 |

## 完整项表（1567 行）

| 状态 | 分组 | 来源项 | 类型 | X 对应 | 说明 |
| --- | --- | --- | --- | --- | --- |
| ✅ | `zig` | `-h` | 选项 | `x -h` | -h/--help 打印帮助，对应 x -h / x --help |
| ✅ | `zig` | `ar` | 命令 | `x zig ar` | 调整：x zig ar 转发宿主 zig ar（X 原生归档器为 x ar） |
| ✅ | `zig` | `ast-check` | 命令 | `x check` | 调整：zig ast-check 只检查语法树；x check 运行完整前端（parse+loader+interface+lower）且不调用 C 编译器 |
| ✅ | `zig` | `build` | 命令 | `x zig build` | 调整：x zig build 要求 build.zig 存在后转发宿主 zig build（X 自身构建为 x build） |
| ✅ | `zig` | `build-exe` | 命令 | `x build` | X 编译 X 源文件为可执行文件（经 C23 后端与外部 C 编译器）；Zig 的构建缓存/目标选项多数仍为缺口 |
| ✅ | `zig` | `build-lib` | 命令 | `x zig build-lib` | 调整：x zig build-lib 转发宿主 zig build-lib（X 不单独构建库，可用 x build -c 产出对象） |
| ✅ | `zig` | `build-obj` | 命令 | `x build -c` | 调整：zig build-obj 从源码只生成目标文件而不链接；x build -c 先把 X 源码 lower 为 C23 再调用外部 C 编译器 -c 产出对象文件（不链接） |
| — | `zig` | `c++` | 命令 | — | zig c++ 是 drop-in C++ 编译器驱动；X 不实现 C++，非目标 |
| — | `zig` | `cache-cat` | 命令 | — | Zig 内部缓存文件查看器（cache-cat），针对 Zig 缓存布局，非 X 工具链目标 |
| ✅ | `zig` | `cc` | 命令 | `x zig cc` | 调整：x zig cc 校验参数后转发宿主 zig cc（X 自身的 C 驱动为 x cc） |
| — | `zig` | `dlltool` | 命令 | — | Zig 提供的 Windows dlltool 替代工具，属外部 binutils 生态，非 X 工具链目标 |
| ✅ | `zig` | `env` | 命令 | `x env` | 调整：zig env 输出 Zig 路径/缓存与环境 zon；x env 输出 X 解析的 XROOT/XVERSION/XSTDLIB/XCACHE/XCC/XCFLAGS/XOS/XARCH/XTARGET |
| — | `zig` | `fetch` | 命令 | — | 从网络拉取包并写入 build.zig.zon 依赖，属网络包管理器生态；X 零第三方依赖、不做网络获取 |
| ✅ | `zig` | `fmt` | 命令 | `x fmt` | 调整：zig fmt 格式化 .zig 源码；x fmt 以规范风格格式化 .x 源码（保留注释、幂等） |
| ✅ | `zig` | `help` | 命令 | `x help` | 打印总帮助，对应 x help / x --help |
| ✅ | `zig` | `init` | 命令 | `x init` | 调整：zig init 生成 build.zig 与 src/main.zig；x init 在目录中生成最小 main.x（暂无 x.mod/build 脚本） |
| — | `zig` | `lib` | 命令 | — | Zig 提供的 Windows lib.exe 替代工具，属外部 binutils 生态，非 X 工具链目标 |
| — | `zig` | `libc` | 命令 | — | 打印 Zig 捆绑的 libc 头文件/glibc 版本信息；X 不捆绑 libc，非目标 |
| ✅ | `zig` | `objcopy` | 命令 | `x zig objcopy` | 调整：x zig objcopy 转发宿主 zig objcopy（X 原生对象裁剪为 x strip） |
| ✅ | `zig` | `objdump` | 命令 | `x zig objdump` | 调整：x zig objdump 转发宿主 zig objdump（X 原生对象检查为 x objdump） |
| ✅ | `zig` | `ranlib` | 命令 | `x zig ranlib` | 调整：x zig ranlib 转发宿主 zig ranlib（X 原生归档索引为 x ar s） |
| — | `zig` | `rc` | 命令 | — | Zig 提供的 Windows rc.exe 替代工具，属外部资源编译工具，非 X 工具链目标 |
| — | `zig` | `reduce` | 命令 | — | Zig 编译器 bug 报告最小化工具，针对 Zig 编译器开发流程，非 X 工具链目标 |
| ✅ | `zig` | `run` | 命令 | `x run` | 编译到临时可执行文件并运行，程序参数经 `--` 透传 |
| — | `zig` | `std` | 命令 | — | 在浏览器打开 Zig 标准库文档，属 Zig 文档浏览器集成，非 X 工具链目标 |
| ✅ | `zig` | `targets` | 命令 | `x zig targets` | 调整：x zig targets 原生列出支持的架构/OS/ABI（--json 输出 JSON 对象） |
| ✅ | `zig` | `test` | 命令 | `x test` | 调整：zig test 编译并运行文件内 test 块；x test 发现并编译运行 *_test.x（比较 .out 与退出码） |
| ✅ | `zig` | `test-obj` | 命令 | `x zig test-obj` | 调整：x zig test-obj 转发宿主 zig test-obj（构建测试对象不链接） |
| ✅ | `zig` | `translate-c` | 命令 | `x zig translate-c` | 调整：x zig translate-c 转发宿主 zig translate-c（C 到 Zig 迁移工具，非 X 语言目标） |
| ✅ | `zig` | `version` | 命令 | `x version` | 打印工具链版本；x --version/-V 为别名 |
| ✅ | `zig` | `zen` | 命令 | `x zig zen` | 调整：x zig zen 原生打印 Zig 格言（兼容命令） |
| ✅ | `zig ar` | `--format` | 选项 | `x zig ar` | 调整：x zig ar 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ar` | `--output` | 选项 | `x zig ar` | 调整：x zig ar 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ar` | `--plugin=<string>` | 选项 | `x zig ar` | 调整：x zig ar 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ar` | `--rsp-quoting` | 选项 | `x zig ar` | 调整：x zig ar 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ar` | `--thin` | 选项 | `x zig ar` | 调整：x zig ar 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ar` | `--version` | 选项 | `x zig ar` | 调整：x zig ar 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ar` | `-h` | 选项 | `x zig ar` | 调整：x zig ar 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ar` | `-X{32\|64\|32_64\|any}` | 选项 | `x zig ar` | 调整：x zig ar 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ast-check` | `--color` | 选项 | `x --color` | 调整：--color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never |
| ✅ | `zig ast-check` | `--zon` | 选项 | `x zig ast-check` | 调整：x zig ast-check 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ast-check` | `-h` | 选项 | `x zig ast-check` | 调整：x zig ast-check 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ast-check` | `-t` | 选项 | `x zig ast-check` | 调整：x zig ast-check 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--build-file` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--build-id[=style]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--cache-dir` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--cache-poison[=mode]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--color` | 选项 | `x --color` | 调整：zig build --color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never |
| ✅ | `zig build` | `--debounce` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build` | `--debug-log` | 选项 | — | Zig 编译器调试日志，非目标 |
| ✅ | `zig build` | `--debug-pkg-config` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--error-limit` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--error-style` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--fetch[=mode]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--fork=[path]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--fuzz[=limit]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--libc` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--libc-runtimes` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--listen=-` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--maxrss` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--multiline-errors` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--prefix-exe-dir` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--prefix-include-dir` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--prefix-lib-dir` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--print-configuration` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--print-configuration-path` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--release[=mode]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--search-prefix` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--seed` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--skip-oom-steps` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--summary` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--sysroot` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--system` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--test-timeout` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--time-report` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--verbose` | 选项 | `x build -x` | 调整：zig build --verbose 在执行前打印构建命令；x build -x 在执行前打印 C 编译器命令行 |
| — | `zig build` | `--verbose-air` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig build` | `--verbose-cc` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--verbose-cimport` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--verbose-link` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build` | `--verbose-llvm-cpu-features` | 选项 | — | LLVM CPU 特性调试输出，非目标 |
| — | `zig build` | `--verbose-llvm-ir` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig build` | `--watch` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--webui[=ip]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `--zig-lib=[arg]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-Dcpu=[string]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-Ddynamic-linker=[string]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-Dofmt=[string]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-Doptimize=[enum]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-Dtarget=[string]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fallow-so-scripts` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fdarling` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fincremental` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fno-allow-so-scripts` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fno-incremental` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fno-reference-trace` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fno-sys=[name]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fqemu` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-freference-trace[=num]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-frosetta` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fsys=[name]` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fwasmtime` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-fwine` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-h` | 选项 | `x build -h` | 打印 build 帮助，对应 x build -h/--help（调整：Zig build 需 build.zig） |
| ✅ | `zig build` | `-j<N>` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-l` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build` | `-p` | 选项 | `x zig build` | 调整：x zig build 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--build-id[=style]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--build-root` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--cache-dir` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--color` | 选项 | `x --color` | 调整：zig build-exe --color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never |
| ✅ | `zig build-exe` | `--compress-debug-sections=[e]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--debug-compile-errors` | 选项 | — | Zig 编译器内部崩溃诊断，非目标 |
| — | `zig build-exe` | `--debug-incremental` | 选项 | — | Zig 增量编译内部调试，非目标 |
| — | `zig build-exe` | `--debug-link-snapshot` | 选项 | — | Zig 链接器内部状态转储，非目标 |
| — | `zig build-exe` | `--debug-log` | 选项 | — | Zig 编译器调试日志，非目标 |
| — | `zig build-exe` | `--debug-rt[=mode]` | 选项 | — | Zig compiler-rt 调试构建开关，非目标 |
| ✅ | `zig build-exe` | `--dep` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--disable-new-dtags` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--dynamic-linker` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--eh-frame-hdr` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--embed-dir=[dir]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--emit-relocs` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--enable-new-dtags` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--entitlements` | 选项 | — | Darwin 代码签名 entitlements，非目标 |
| ✅ | `zig build-exe` | `--error-limit` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--export-memory` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig build-exe` | `--export-table` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig build-exe` | `--export=[value]` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| ✅ | `zig build-exe` | `--force_undefined` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--gc-sections` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--global-base=[addr]` | 选项 | — | WebAssembly 全局数据基址，非目标 |
| ✅ | `zig build-exe` | `--global-cache-dir` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--growable-table` | 选项 | — | WebAssembly 函数表增长选项，非目标 |
| ✅ | `zig build-exe` | `--image-base` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--import-memory` | 选项 | — | WebAssembly 内存导入，非目标 |
| — | `zig build-exe` | `--import-symbols` | 选项 | — | WebAssembly 符号导入，非目标 |
| — | `zig build-exe` | `--import-table` | 选项 | — | WebAssembly 函数表导入，非目标 |
| — | `zig build-exe` | `--initial-memory=[bytes]` | 选项 | — | WebAssembly 初始线性内存大小，非目标 |
| ✅ | `zig build-exe` | `--libc` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--max-memory=[bytes]` | 选项 | — | WebAssembly 最大线性内存大小，非目标 |
| ✅ | `zig build-exe` | `--name` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--no-dynamic-linker` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--no-eh-frame-hdr` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--no-gc-sections` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--no-undefined-version` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--shared-memory` | 选项 | — | WebAssembly 共享内存，非目标 |
| ✅ | `zig build-exe` | `--show-builtin` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--sort-section=[value]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--stack` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--subsystem` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--sysroot` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--test-cmd` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--test-cmd-bin` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--test-execve` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--test-filter` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--test-no-exec` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--test-runner` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--time-report` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--undefined-version` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--verbose-air` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig build-exe` | `--verbose-cc` | 选项 | `x build -x` | 调整：Zig 显示 C 编译器调用；x build -x 在执行前打印 C 编译器命令行 |
| ✅ | `zig build-exe` | `--verbose-cimport` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `--verbose-generic-instances` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| — | `zig build-exe` | `--verbose-intern-pool` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig build-exe` | `--verbose-link` | 选项 | `x build -x` | 调整：Zig 显示链接器调用；x build -x 打印的 C 编译器命令行包含链接步骤 |
| — | `zig build-exe` | `--verbose-llvm-bc=[path]` | 选项 | — | LLVM bitcode 调试输出，非目标 |
| — | `zig build-exe` | `--verbose-llvm-cpu-features` | 选项 | — | LLVM CPU 特性调试输出，非目标 |
| — | `zig build-exe` | `--verbose-llvm-ir[=path]` | 选项 | — | LLVM IR 调试输出，非目标 |
| ✅ | `zig build-exe` | `--version` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--version-script` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `--zig-lib-dir` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-Bsymbolic` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-cflags` | 选项 | — | 仅对后续 C 源文件生效的额外 C 编译选项（Zig 混合编译 C），X 用 x cc --cflags，非目标 |
| — | `zig build-exe` | `-D[macro]=[value]` | 选项 | — | Zig 混合编译 C 源文件时的 C 宏定义；X 的 C 宏用 x cc -D 或 x build -D，非目标 |
| — | `zig build-exe` | `-dead_strip` | 选项 | — | Darwin/macOS 专属链接选项（-dead_strip），非 X 工具链目标 |
| — | `zig build-exe` | `-dead_strip_dylibs` | 选项 | — | Darwin/macOS 专属链接选项，非目标 |
| ✅ | `zig build-exe` | `-dynamic` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-F[dir]` | 选项 | — | Darwin framework 搜索目录，非目标 |
| ✅ | `zig build-exe` | `-fallow-shlib-undefined` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fallow-so-scripts` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fasync-unwind-tables` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fbuiltin` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fclang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标（x cc 已转发宿主 clang） |
| — | `zig build-exe` | `-fcompiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig build-exe` | `-fdata-sections` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fdll-export-fns` | 选项 | — | Windows DLL 导出标记，非目标 |
| — | `zig build-exe` | `-feach-lib-rpath` | 选项 | — | 逐动态库 rpath，非目标 |
| ✅ | `zig build-exe` | `-femit-asm[=path]` | 选项 | `x build -S` | 调整：Zig -femit-asm 产出 .s 汇编（可与可执行产物并存）；x build -S 让外部 C 编译器把生成的 C23 编译为 .s 汇编（不链接） |
| ✅ | `zig build-exe` | `-femit-bin[=path]` | 选项 | `x build -o` | 输出机器码路径对应 x build -o output（调整：X 由外部 C 编译器生成最终可执行文件） |
| — | `zig build-exe` | `-femit-docs[=path]` | 选项 | — | Zig 内建 HTML 文档产出，X 文档为 x doc，非目标 |
| — | `zig build-exe` | `-femit-h[=path]` | 选项 | — | Zig 生成 C 头文件（.h），X 不生成 C 头文件，非目标 |
| — | `zig build-exe` | `-femit-implib[=path]` | 选项 | — | Windows DLL 导入库生成，非目标 |
| — | `zig build-exe` | `-femit-llvm-bc[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig build-exe` | `-femit-llvm-ir[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| ✅ | `zig build-exe` | `-fentry` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fentry=[name]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-ferror-tracing` | 选项 | — | Zig 错误回溯插桩，非目标 |
| ✅ | `zig build-exe` | `-ffunction-sections` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-ffuzz` | 选项 | — | Zig fuzz 插桩，非目标 |
| ✅ | `zig build-exe` | `-fincremental` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-flibllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig build-exe` | `-flld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig build-exe` | `-fllvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig build-exe` | `-flto` | 选项 | — | Zig LLVM LTO 开关，非 X 工具链目标（X 后端为 C23） |
| ✅ | `zig build-exe` | `-fno-allow-shlib-undefined` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-allow-so-scripts` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-builtin` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fno-clang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标 |
| — | `zig build-exe` | `-fno-compiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig build-exe` | `-fno-data-sections` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fno-dll-export-fns` | 选项 | — | Windows DLL 导出标记开关，非目标 |
| — | `zig build-exe` | `-fno-each-lib-rpath` | 选项 | — | 逐动态库 rpath 开关，非目标 |
| ✅ | `zig build-exe` | `-fno-emit-asm` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-emit-bin` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fno-emit-docs` | 选项 | — | Zig 内建 HTML 文档产出开关，非目标 |
| — | `zig build-exe` | `-fno-emit-h` | 选项 | — | Zig 生成 C 头文件开关，非目标 |
| — | `zig build-exe` | `-fno-emit-implib` | 选项 | — | Windows DLL 导入库生成开关，非目标 |
| — | `zig build-exe` | `-fno-emit-llvm-bc` | 选项 | — | LLVM bitcode 产出开关，非目标 |
| — | `zig build-exe` | `-fno-emit-llvm-ir` | 选项 | — | LLVM IR 产出开关，非目标 |
| ✅ | `zig build-exe` | `-fno-entry` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fno-error-tracing` | 选项 | — | Zig 错误回溯插桩开关，非目标 |
| ✅ | `zig build-exe` | `-fno-function-sections` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fno-fuzz` | 选项 | — | Zig fuzz 插桩开关，非目标 |
| ✅ | `zig build-exe` | `-fno-incremental` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fno-libllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig build-exe` | `-fno-lld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig build-exe` | `-fno-llvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig build-exe` | `-fno-lto` | 选项 | — | Zig LLVM LTO 开关，非目标 |
| ✅ | `zig build-exe` | `-fno-omit-frame-pointer` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-PIC` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-PIE` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-reference-trace` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fno-sanitize-c` | 选项 | — | Zig C UB 检测插桩开关，非目标 |
| — | `zig build-exe` | `-fno-sanitize-thread` | 选项 | — | ThreadSanitizer 插桩开关，非目标 |
| ✅ | `zig build-exe` | `-fno-single-threaded` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-soname` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-stack-check` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-stack-protector` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fno-strip` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fno-ubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig build-exe` | `-fno-unwind-tables` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fno-valgrind` | 选项 | — | Valgrind 客户端请求插桩开关，非目标 |
| ✅ | `zig build-exe` | `-fomit-frame-pointer` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fopt-bisect-limit=[limit]` | 选项 | — | LLVM 优化 pass 二分限制，非目标 |
| — | `zig build-exe` | `-fpatchable-function-entry=[num]` | 选项 | — | LLVM 函数入口补丁 NOP，非目标 |
| ✅ | `zig build-exe` | `-fPIC` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fPIE` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-framework` | 选项 | — | Darwin framework 链接，非目标 |
| ✅ | `zig build-exe` | `-freference-trace[=num]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fsanitize-c[=mode]` | 选项 | — | Zig C UB 检测插桩，非目标 |
| — | `zig build-exe` | `-fsanitize-thread` | 选项 | — | ThreadSanitizer 插桩，非目标 |
| — | `zig build-exe` | `-fsingle-threaded` | 选项 | — | Zig 单线程假设，非目标 |
| ✅ | `zig build-exe` | `-fsoname[=name]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fstack-check` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-fstack-protector` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fstack-report` | 选项 | — | Zig 栈大小诊断报告，非目标 |
| ✅ | `zig build-exe` | `-fstrip` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig build-exe` | `-funwind-tables` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-fvalgrind` | 选项 | — | Valgrind 客户端请求插桩，非目标 |
| ✅ | `zig build-exe` | `-h` | 选项 | `x build -h` | 打印 build-exe 帮助，对应 x build -h/--help |
| — | `zig build-exe` | `-headerpad` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| — | `zig build-exe` | `-headerpad_max_install_names` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| ✅ | `zig build-exe` | `-I[dir]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-idirafter` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-install_name=[value]` | 选项 | — | Darwin dylib install name，非目标 |
| ✅ | `zig build-exe` | `-isystem` | 选项 | `x build -isystem` | 调整：Zig -isystem [dir] 添加 SYSTEM 头搜索目录；x build -isystem <dir> 校验目录存在后向外部 C 编译器透传（-I 仍是 X 模块搜索路径） |
| ✅ | `zig build-exe` | `-j<N>` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-L[d]` | 选项 | `x build -L` | 调整：Zig -L[d] 添加库搜索路径；x build -L <dir> 校验目录存在后向外部 C 编译器转发 -L <dir>（置于 -o 之后与默认链接库之前；X 不做 Zig 库解析） |
| ✅ | `zig build-exe` | `-l[lib]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-M[name][=src]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-mcmodel=[model]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-mcpu` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-mexec-model=[value]` | 选项 | — | WASI 执行模型，非目标 |
| ✅ | `zig build-exe` | `-mno-red-zone` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-mred-zone` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-municode` | 选项 | — | Windows 专属 wmain/wWinMain 入口选项，非目标 |
| ✅ | `zig build-exe` | `-needed-l[lib]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-needed_framework` | 选项 | — | Darwin needed framework，非目标 |
| — | `zig build-exe` | `-needed_library` | 选项 | — | Darwin needed library，非目标 |
| ✅ | `zig build-exe` | `-O` | 选项 | `x build -O` | 调整：Zig 的 -O [Debug\|ReleaseSafe\|ReleaseFast\|ReleaseSmall] 与 X 的 -O <0\|1\|2\|3\|s> 语义不同，均为优化级别选择 |
| — | `zig build-exe` | `-ObjC` | 选项 | — | Darwin Objective-C 静态库强制加载，非目标 |
| ✅ | `zig build-exe` | `-ofmt=[fmt]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-pagezero_size` | 选项 | — | Darwin __PAGEZERO 段大小，非目标 |
| — | `zig build-exe` | `-rcflags` | 选项 | — | Windows 资源编译选项，非目标 |
| — | `zig build-exe` | `-rcincludes=[type]` | 选项 | — | Windows 资源编译包含类型，非目标 |
| ✅ | `zig build-exe` | `-rdynamic` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-rpath` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-search_dylibs_first` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig build-exe` | `-search_dylibs_only` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig build-exe` | `-search_paths_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig build-exe` | `-search_paths_first_static` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig build-exe` | `-search_static_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig build-exe` | `-search_static_only` | 选项 | — | Darwin 库搜索规则，非目标 |
| ✅ | `zig build-exe` | `-static` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-T[script]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-target` | 选项 | `x build --target` | 调整：X 仅支持 host 与列出的 5 个三元组（<arch>-<os>-<abi> 形式不同）；不支持任意 Zig target 语法 |
| ✅ | `zig build-exe` | `-weak-l[lib]` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-exe` | `-weak_framework` | 选项 | — | Darwin weak framework 链接，非目标 |
| ✅ | `zig build-exe` | `-x` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-exe` | `-z` | 选项 | `x zig build-exe` | 调整：x zig build-exe 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--build-id[=style]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--build-root` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--cache-dir` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--color` | 选项 | `x --color` | 调整：--color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never |
| ✅ | `zig build-lib` | `--compress-debug-sections=[e]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--debug-compile-errors` | 选项 | — | Zig 编译器内部崩溃诊断，非目标 |
| — | `zig build-lib` | `--debug-incremental` | 选项 | — | Zig 增量编译内部调试，非目标 |
| — | `zig build-lib` | `--debug-link-snapshot` | 选项 | — | Zig 链接器内部状态转储，非目标 |
| — | `zig build-lib` | `--debug-log` | 选项 | — | Zig 编译器调试日志，非目标 |
| — | `zig build-lib` | `--debug-rt[=mode]` | 选项 | — | Zig compiler-rt 调试构建开关，非目标 |
| ✅ | `zig build-lib` | `--dep` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--disable-new-dtags` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--dynamic-linker` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--eh-frame-hdr` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--embed-dir=[dir]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--emit-relocs` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--enable-new-dtags` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--entitlements` | 选项 | — | Darwin 代码签名 entitlements，非目标 |
| ✅ | `zig build-lib` | `--error-limit` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--export-memory` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig build-lib` | `--export-table` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig build-lib` | `--export=[value]` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| ✅ | `zig build-lib` | `--force_undefined` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--gc-sections` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--global-base=[addr]` | 选项 | — | WebAssembly 全局数据基址，非目标 |
| ✅ | `zig build-lib` | `--global-cache-dir` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--growable-table` | 选项 | — | WebAssembly 函数表增长选项，非目标 |
| ✅ | `zig build-lib` | `--image-base` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--import-memory` | 选项 | — | WebAssembly 内存导入，非目标 |
| — | `zig build-lib` | `--import-symbols` | 选项 | — | WebAssembly 符号导入，非目标 |
| — | `zig build-lib` | `--import-table` | 选项 | — | WebAssembly 函数表导入，非目标 |
| — | `zig build-lib` | `--initial-memory=[bytes]` | 选项 | — | WebAssembly 初始线性内存大小，非目标 |
| ✅ | `zig build-lib` | `--libc` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--max-memory=[bytes]` | 选项 | — | WebAssembly 最大线性内存大小，非目标 |
| ✅ | `zig build-lib` | `--name` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--no-dynamic-linker` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--no-eh-frame-hdr` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--no-gc-sections` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--no-undefined-version` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--shared-memory` | 选项 | — | WebAssembly 共享内存，非目标 |
| ✅ | `zig build-lib` | `--show-builtin` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--sort-section=[value]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--stack` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--subsystem` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--sysroot` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--test-cmd` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--test-cmd-bin` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--test-execve` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--test-filter` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--test-no-exec` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--test-runner` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--time-report` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--undefined-version` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--verbose-air` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig build-lib` | `--verbose-cc` | 选项 | `x build -x` | 调整：Zig 显示 C 编译器调用；x build -x 在执行前打印 C 编译器命令行 |
| ✅ | `zig build-lib` | `--verbose-cimport` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `--verbose-generic-instances` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| — | `zig build-lib` | `--verbose-intern-pool` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig build-lib` | `--verbose-link` | 选项 | `x build -x` | 调整：Zig 显示链接器调用；x build -x 打印的 C 编译器命令行包含链接步骤 |
| — | `zig build-lib` | `--verbose-llvm-bc=[path]` | 选项 | — | LLVM bitcode 调试输出，非目标 |
| — | `zig build-lib` | `--verbose-llvm-cpu-features` | 选项 | — | LLVM CPU 特性调试输出，非目标 |
| — | `zig build-lib` | `--verbose-llvm-ir[=path]` | 选项 | — | LLVM IR 调试输出，非目标 |
| ✅ | `zig build-lib` | `--version` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--version-script` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `--zig-lib-dir` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-Bsymbolic` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-cflags` | 选项 | — | 仅对后续 C 源文件生效的额外 C 编译选项（Zig 混合编译 C），X 用 x cc --cflags，非目标 |
| — | `zig build-lib` | `-D[macro]=[value]` | 选项 | — | Zig 混合编译 C 源文件时的 C 宏定义；X 的 C 宏用 x cc -D 或 x build -D，非目标 |
| — | `zig build-lib` | `-dead_strip` | 选项 | — | Darwin/macOS 专属链接选项（-dead_strip），非 X 工具链目标 |
| — | `zig build-lib` | `-dead_strip_dylibs` | 选项 | — | Darwin/macOS 专属链接选项，非目标 |
| ✅ | `zig build-lib` | `-dynamic` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-F[dir]` | 选项 | — | Darwin framework 搜索目录，非目标 |
| ✅ | `zig build-lib` | `-fallow-shlib-undefined` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fallow-so-scripts` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fasync-unwind-tables` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fbuiltin` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fclang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标（x cc 已转发宿主 clang） |
| — | `zig build-lib` | `-fcompiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig build-lib` | `-fdata-sections` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fdll-export-fns` | 选项 | — | Windows DLL 导出标记，非目标 |
| — | `zig build-lib` | `-feach-lib-rpath` | 选项 | — | 逐动态库 rpath，非目标 |
| ✅ | `zig build-lib` | `-femit-asm[=path]` | 选项 | `x build -S` | 调整：Zig -femit-asm 产出 .s 汇编；x build -S 经外部 C 编译器把生成的 C23 编译为 .s 汇编（X 不单独构建库） |
| ✅ | `zig build-lib` | `-femit-bin[=path]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-femit-docs[=path]` | 选项 | — | Zig 内建 HTML 文档产出，X 文档为 x doc，非目标 |
| — | `zig build-lib` | `-femit-h[=path]` | 选项 | — | Zig 生成 C 头文件（.h），X 不生成 C 头文件，非目标 |
| — | `zig build-lib` | `-femit-implib[=path]` | 选项 | — | Windows DLL 导入库生成，非目标 |
| — | `zig build-lib` | `-femit-llvm-bc[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig build-lib` | `-femit-llvm-ir[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| ✅ | `zig build-lib` | `-fentry` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fentry=[name]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-ferror-tracing` | 选项 | — | Zig 错误回溯插桩，非目标 |
| ✅ | `zig build-lib` | `-ffunction-sections` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-ffuzz` | 选项 | — | Zig fuzz 插桩，非目标 |
| ✅ | `zig build-lib` | `-fincremental` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-flibllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig build-lib` | `-flld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig build-lib` | `-fllvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig build-lib` | `-flto` | 选项 | — | Zig LLVM LTO 开关，非 X 工具链目标（X 后端为 C23） |
| ✅ | `zig build-lib` | `-fno-allow-shlib-undefined` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-allow-so-scripts` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-builtin` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fno-clang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标 |
| — | `zig build-lib` | `-fno-compiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig build-lib` | `-fno-data-sections` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fno-dll-export-fns` | 选项 | — | Windows DLL 导出标记开关，非目标 |
| — | `zig build-lib` | `-fno-each-lib-rpath` | 选项 | — | 逐动态库 rpath 开关，非目标 |
| ✅ | `zig build-lib` | `-fno-emit-asm` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-emit-bin` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fno-emit-docs` | 选项 | — | Zig 内建 HTML 文档产出开关，非目标 |
| — | `zig build-lib` | `-fno-emit-h` | 选项 | — | Zig 生成 C 头文件开关，非目标 |
| — | `zig build-lib` | `-fno-emit-implib` | 选项 | — | Windows DLL 导入库生成开关，非目标 |
| — | `zig build-lib` | `-fno-emit-llvm-bc` | 选项 | — | LLVM bitcode 产出开关，非目标 |
| — | `zig build-lib` | `-fno-emit-llvm-ir` | 选项 | — | LLVM IR 产出开关，非目标 |
| ✅ | `zig build-lib` | `-fno-entry` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fno-error-tracing` | 选项 | — | Zig 错误回溯插桩开关，非目标 |
| ✅ | `zig build-lib` | `-fno-function-sections` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fno-fuzz` | 选项 | — | Zig fuzz 插桩开关，非目标 |
| ✅ | `zig build-lib` | `-fno-incremental` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fno-libllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig build-lib` | `-fno-lld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig build-lib` | `-fno-llvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig build-lib` | `-fno-lto` | 选项 | — | Zig LLVM LTO 开关，非目标 |
| ✅ | `zig build-lib` | `-fno-omit-frame-pointer` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-PIC` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-PIE` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-reference-trace` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fno-sanitize-c` | 选项 | — | Zig C UB 检测插桩开关，非目标 |
| — | `zig build-lib` | `-fno-sanitize-thread` | 选项 | — | ThreadSanitizer 插桩开关，非目标 |
| ✅ | `zig build-lib` | `-fno-single-threaded` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-soname` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-stack-check` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-stack-protector` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fno-strip` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fno-ubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig build-lib` | `-fno-unwind-tables` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fno-valgrind` | 选项 | — | Valgrind 客户端请求插桩开关，非目标 |
| ✅ | `zig build-lib` | `-fomit-frame-pointer` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fopt-bisect-limit=[limit]` | 选项 | — | LLVM 优化 pass 二分限制，非目标 |
| — | `zig build-lib` | `-fpatchable-function-entry=[num]` | 选项 | — | LLVM 函数入口补丁 NOP，非目标 |
| ✅ | `zig build-lib` | `-fPIC` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fPIE` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-framework` | 选项 | — | Darwin framework 链接，非目标 |
| ✅ | `zig build-lib` | `-freference-trace[=num]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fsanitize-c[=mode]` | 选项 | — | Zig C UB 检测插桩，非目标 |
| — | `zig build-lib` | `-fsanitize-thread` | 选项 | — | ThreadSanitizer 插桩，非目标 |
| — | `zig build-lib` | `-fsingle-threaded` | 选项 | — | Zig 单线程假设，非目标 |
| ✅ | `zig build-lib` | `-fsoname[=name]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fstack-check` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-fstack-protector` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fstack-report` | 选项 | — | Zig 栈大小诊断报告，非目标 |
| ✅ | `zig build-lib` | `-fstrip` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig build-lib` | `-funwind-tables` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-fvalgrind` | 选项 | — | Valgrind 客户端请求插桩，非目标 |
| ✅ | `zig build-lib` | `-h` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-headerpad` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| — | `zig build-lib` | `-headerpad_max_install_names` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| ✅ | `zig build-lib` | `-I[dir]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-idirafter` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-install_name=[value]` | 选项 | — | Darwin dylib install name，非目标 |
| ✅ | `zig build-lib` | `-isystem` | 选项 | `x build -isystem` | 调整：Zig -isystem [dir] 添加 SYSTEM 头搜索目录；x build -isystem <dir> 校验目录存在后向外部 C 编译器透传（X 不单独构建库，-I 仍是 X 模块搜索路径） |
| ✅ | `zig build-lib` | `-j<N>` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-L[d]` | 选项 | `x build -L` | 调整：Zig -L[d] 添加库搜索路径；x build -L <dir> 校验目录存在后向外部 C 编译器转发 -L <dir>（X 不单独链接库） |
| ✅ | `zig build-lib` | `-l[lib]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-M[name][=src]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-mcmodel=[model]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-mcpu` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-mexec-model=[value]` | 选项 | — | WASI 执行模型，非目标 |
| ✅ | `zig build-lib` | `-mno-red-zone` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-mred-zone` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-municode` | 选项 | — | Windows 专属 wmain/wWinMain 入口选项，非目标 |
| ✅ | `zig build-lib` | `-needed-l[lib]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-needed_framework` | 选项 | — | Darwin needed framework，非目标 |
| — | `zig build-lib` | `-needed_library` | 选项 | — | Darwin needed library，非目标 |
| ✅ | `zig build-lib` | `-O` | 选项 | `x build -O` | 调整：Zig 的 -O [Debug\|ReleaseSafe\|ReleaseFast\|ReleaseSmall] 与 X 的 -O <0\|1\|2\|3\|s> 语义不同，均为优化级别选择（X 不单独构建库） |
| — | `zig build-lib` | `-ObjC` | 选项 | — | Darwin Objective-C 静态库强制加载，非目标 |
| ✅ | `zig build-lib` | `-ofmt=[fmt]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-pagezero_size` | 选项 | — | Darwin __PAGEZERO 段大小，非目标 |
| — | `zig build-lib` | `-rcflags` | 选项 | — | Windows 资源编译选项，非目标 |
| — | `zig build-lib` | `-rcincludes=[type]` | 选项 | — | Windows 资源编译包含类型，非目标 |
| ✅ | `zig build-lib` | `-rdynamic` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-rpath` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-search_dylibs_first` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig build-lib` | `-search_dylibs_only` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig build-lib` | `-search_paths_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig build-lib` | `-search_paths_first_static` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig build-lib` | `-search_static_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig build-lib` | `-search_static_only` | 选项 | — | Darwin 库搜索规则，非目标 |
| ✅ | `zig build-lib` | `-static` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-T[script]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-target` | 选项 | `x build --target` | 调整：X 仅支持 host 与列出的 5 个三元组（<arch>-<os>-<abi> 形式不同）；不支持任意 Zig target 语法（X 不单独构建库） |
| ✅ | `zig build-lib` | `-weak-l[lib]` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-lib` | `-weak_framework` | 选项 | — | Darwin weak framework 链接，非目标 |
| ✅ | `zig build-lib` | `-x` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-lib` | `-z` | 选项 | `x zig build-lib` | 调整：x zig build-lib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--build-id[=style]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--build-root` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--cache-dir` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--color` | 选项 | `x --color` | 调整：--color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never |
| ✅ | `zig build-obj` | `--compress-debug-sections=[e]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--debug-compile-errors` | 选项 | — | Zig 编译器内部崩溃诊断，非目标 |
| — | `zig build-obj` | `--debug-incremental` | 选项 | — | Zig 增量编译内部调试，非目标 |
| — | `zig build-obj` | `--debug-link-snapshot` | 选项 | — | Zig 链接器内部状态转储，非目标 |
| — | `zig build-obj` | `--debug-log` | 选项 | — | Zig 编译器调试日志，非目标 |
| — | `zig build-obj` | `--debug-rt[=mode]` | 选项 | — | Zig compiler-rt 调试构建开关，非目标 |
| ✅ | `zig build-obj` | `--dep` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--disable-new-dtags` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--dynamic-linker` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--eh-frame-hdr` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--embed-dir=[dir]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--emit-relocs` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--enable-new-dtags` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--entitlements` | 选项 | — | Darwin 代码签名 entitlements，非目标 |
| ✅ | `zig build-obj` | `--error-limit` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--export-memory` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig build-obj` | `--export-table` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig build-obj` | `--export=[value]` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| ✅ | `zig build-obj` | `--force_undefined` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--gc-sections` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--global-base=[addr]` | 选项 | — | WebAssembly 全局数据基址，非目标 |
| ✅ | `zig build-obj` | `--global-cache-dir` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--growable-table` | 选项 | — | WebAssembly 函数表增长选项，非目标 |
| ✅ | `zig build-obj` | `--image-base` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--import-memory` | 选项 | — | WebAssembly 内存导入，非目标 |
| — | `zig build-obj` | `--import-symbols` | 选项 | — | WebAssembly 符号导入，非目标 |
| — | `zig build-obj` | `--import-table` | 选项 | — | WebAssembly 函数表导入，非目标 |
| — | `zig build-obj` | `--initial-memory=[bytes]` | 选项 | — | WebAssembly 初始线性内存大小，非目标 |
| ✅ | `zig build-obj` | `--libc` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--max-memory=[bytes]` | 选项 | — | WebAssembly 最大线性内存大小，非目标 |
| ✅ | `zig build-obj` | `--name` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--no-dynamic-linker` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--no-eh-frame-hdr` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--no-gc-sections` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--no-undefined-version` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--shared-memory` | 选项 | — | WebAssembly 共享内存，非目标 |
| ✅ | `zig build-obj` | `--show-builtin` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--sort-section=[value]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--stack` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--subsystem` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--sysroot` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--test-cmd` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--test-cmd-bin` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--test-execve` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--test-filter` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--test-no-exec` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--test-runner` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--time-report` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--undefined-version` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--verbose-air` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig build-obj` | `--verbose-cc` | 选项 | `x build -x` | 调整：Zig 显示 C 编译器调用；x build -x 打印 C 编译器命令行（编译对象时可与 -c 同用） |
| ✅ | `zig build-obj` | `--verbose-cimport` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--verbose-generic-instances` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| — | `zig build-obj` | `--verbose-intern-pool` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig build-obj` | `--verbose-link` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `--verbose-llvm-bc=[path]` | 选项 | — | LLVM bitcode 调试输出，非目标 |
| — | `zig build-obj` | `--verbose-llvm-cpu-features` | 选项 | — | LLVM CPU 特性调试输出，非目标 |
| — | `zig build-obj` | `--verbose-llvm-ir[=path]` | 选项 | — | LLVM IR 调试输出，非目标 |
| ✅ | `zig build-obj` | `--version` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--version-script` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `--zig-lib-dir` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-Bsymbolic` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-cflags` | 选项 | — | 仅对后续 C 源文件生效的额外 C 编译选项（Zig 混合编译 C），X 用 x cc --cflags，非目标 |
| — | `zig build-obj` | `-D[macro]=[value]` | 选项 | — | Zig 混合编译 C 源文件时的 C 宏定义；X 的 C 宏用 x cc -D 或 x build -D，非目标 |
| — | `zig build-obj` | `-dead_strip` | 选项 | — | Darwin/macOS 专属链接选项（-dead_strip），非 X 工具链目标 |
| — | `zig build-obj` | `-dead_strip_dylibs` | 选项 | — | Darwin/macOS 专属链接选项，非目标 |
| ✅ | `zig build-obj` | `-dynamic` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-F[dir]` | 选项 | — | Darwin framework 搜索目录，非目标 |
| ✅ | `zig build-obj` | `-fallow-shlib-undefined` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fallow-so-scripts` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fasync-unwind-tables` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fbuiltin` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fclang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标（x cc 已转发宿主 clang） |
| — | `zig build-obj` | `-fcompiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig build-obj` | `-fdata-sections` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fdll-export-fns` | 选项 | — | Windows DLL 导出标记，非目标 |
| — | `zig build-obj` | `-feach-lib-rpath` | 选项 | — | 逐动态库 rpath，非目标 |
| ✅ | `zig build-obj` | `-femit-asm[=path]` | 选项 | `x build -S` | 调整：Zig -femit-asm 产出 .s 汇编；x build -S 经外部 C 编译器把生成的 C23 编译为 .s 汇编 |
| ✅ | `zig build-obj` | `-femit-bin[=path]` | 选项 | `x build -c / x build -o` | 调整：zig build-obj -femit-bin=path 指定目标文件输出路径；x build -c 经外部 C 编译器只编译为对象文件（不链接），-o <path> 指定输出文件或目录 |
| — | `zig build-obj` | `-femit-docs[=path]` | 选项 | — | Zig 内建 HTML 文档产出，X 文档为 x doc，非目标 |
| — | `zig build-obj` | `-femit-h[=path]` | 选项 | — | Zig 生成 C 头文件（.h），X 不生成 C 头文件，非目标 |
| — | `zig build-obj` | `-femit-implib[=path]` | 选项 | — | Windows DLL 导入库生成，非目标 |
| — | `zig build-obj` | `-femit-llvm-bc[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig build-obj` | `-femit-llvm-ir[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| ✅ | `zig build-obj` | `-fentry` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fentry=[name]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-ferror-tracing` | 选项 | — | Zig 错误回溯插桩，非目标 |
| ✅ | `zig build-obj` | `-ffunction-sections` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-ffuzz` | 选项 | — | Zig fuzz 插桩，非目标 |
| ✅ | `zig build-obj` | `-fincremental` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-flibllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig build-obj` | `-flld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig build-obj` | `-fllvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig build-obj` | `-flto` | 选项 | — | Zig LLVM LTO 开关，非 X 工具链目标（X 后端为 C23） |
| ✅ | `zig build-obj` | `-fno-allow-shlib-undefined` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-allow-so-scripts` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-builtin` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fno-clang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标 |
| — | `zig build-obj` | `-fno-compiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig build-obj` | `-fno-data-sections` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fno-dll-export-fns` | 选项 | — | Windows DLL 导出标记开关，非目标 |
| — | `zig build-obj` | `-fno-each-lib-rpath` | 选项 | — | 逐动态库 rpath 开关，非目标 |
| ✅ | `zig build-obj` | `-fno-emit-asm` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-emit-bin` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fno-emit-docs` | 选项 | — | Zig 内建 HTML 文档产出开关，非目标 |
| — | `zig build-obj` | `-fno-emit-h` | 选项 | — | Zig 生成 C 头文件开关，非目标 |
| — | `zig build-obj` | `-fno-emit-implib` | 选项 | — | Windows DLL 导入库生成开关，非目标 |
| — | `zig build-obj` | `-fno-emit-llvm-bc` | 选项 | — | LLVM bitcode 产出开关，非目标 |
| — | `zig build-obj` | `-fno-emit-llvm-ir` | 选项 | — | LLVM IR 产出开关，非目标 |
| ✅ | `zig build-obj` | `-fno-entry` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fno-error-tracing` | 选项 | — | Zig 错误回溯插桩开关，非目标 |
| ✅ | `zig build-obj` | `-fno-function-sections` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fno-fuzz` | 选项 | — | Zig fuzz 插桩开关，非目标 |
| ✅ | `zig build-obj` | `-fno-incremental` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fno-libllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig build-obj` | `-fno-lld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig build-obj` | `-fno-llvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig build-obj` | `-fno-lto` | 选项 | — | Zig LLVM LTO 开关，非目标 |
| ✅ | `zig build-obj` | `-fno-omit-frame-pointer` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-PIC` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-PIE` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-reference-trace` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fno-sanitize-c` | 选项 | — | Zig C UB 检测插桩开关，非目标 |
| — | `zig build-obj` | `-fno-sanitize-thread` | 选项 | — | ThreadSanitizer 插桩开关，非目标 |
| ✅ | `zig build-obj` | `-fno-single-threaded` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-soname` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-stack-check` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-stack-protector` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fno-strip` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fno-ubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig build-obj` | `-fno-unwind-tables` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fno-valgrind` | 选项 | — | Valgrind 客户端请求插桩开关，非目标 |
| ✅ | `zig build-obj` | `-fomit-frame-pointer` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fopt-bisect-limit=[limit]` | 选项 | — | LLVM 优化 pass 二分限制，非目标 |
| — | `zig build-obj` | `-fpatchable-function-entry=[num]` | 选项 | — | LLVM 函数入口补丁 NOP，非目标 |
| ✅ | `zig build-obj` | `-fPIC` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fPIE` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-framework` | 选项 | — | Darwin framework 链接，非目标 |
| ✅ | `zig build-obj` | `-freference-trace[=num]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fsanitize-c[=mode]` | 选项 | — | Zig C UB 检测插桩，非目标 |
| — | `zig build-obj` | `-fsanitize-thread` | 选项 | — | ThreadSanitizer 插桩，非目标 |
| — | `zig build-obj` | `-fsingle-threaded` | 选项 | — | Zig 单线程假设，非目标 |
| ✅ | `zig build-obj` | `-fsoname[=name]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fstack-check` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-fstack-protector` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fstack-report` | 选项 | — | Zig 栈大小诊断报告，非目标 |
| ✅ | `zig build-obj` | `-fstrip` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig build-obj` | `-funwind-tables` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-fvalgrind` | 选项 | — | Valgrind 客户端请求插桩，非目标 |
| ✅ | `zig build-obj` | `-h` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-headerpad` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| — | `zig build-obj` | `-headerpad_max_install_names` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| ✅ | `zig build-obj` | `-I[dir]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-idirafter` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-install_name=[value]` | 选项 | — | Darwin dylib install name，非目标 |
| ✅ | `zig build-obj` | `-isystem` | 选项 | `x build -isystem` | 调整：Zig -isystem [dir] 添加 SYSTEM 头搜索目录；x build -isystem <dir> 校验目录存在后向外部 C 编译器透传（生成 C 编译时生效） |
| ✅ | `zig build-obj` | `-j<N>` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-L[d]` | 选项 | `x build -L` | 调整：Zig -L[d] 添加库搜索路径；x build -L <dir> 校验目录存在后向外部 C 编译器转发 -L <dir>（X 在 -c 模式同样转发链接选项） |
| ✅ | `zig build-obj` | `-l[lib]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-M[name][=src]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-mcmodel=[model]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-mcpu` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-mexec-model=[value]` | 选项 | — | WASI 执行模型，非目标 |
| ✅ | `zig build-obj` | `-mno-red-zone` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-mred-zone` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-municode` | 选项 | — | Windows 专属 wmain/wWinMain 入口选项，非目标 |
| ✅ | `zig build-obj` | `-needed-l[lib]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-needed_framework` | 选项 | — | Darwin needed framework，非目标 |
| — | `zig build-obj` | `-needed_library` | 选项 | — | Darwin needed library，非目标 |
| ✅ | `zig build-obj` | `-O` | 选项 | `x build -O` | 调整：Zig 的 -O [Debug\|ReleaseSafe\|ReleaseFast\|ReleaseSmall] 与 X 的 -O <0\|1\|2\|3\|s> 语义不同，均为优化级别选择 |
| — | `zig build-obj` | `-ObjC` | 选项 | — | Darwin Objective-C 静态库强制加载，非目标 |
| ✅ | `zig build-obj` | `-ofmt=[fmt]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-pagezero_size` | 选项 | — | Darwin __PAGEZERO 段大小，非目标 |
| — | `zig build-obj` | `-rcflags` | 选项 | — | Windows 资源编译选项，非目标 |
| — | `zig build-obj` | `-rcincludes=[type]` | 选项 | — | Windows 资源编译包含类型，非目标 |
| ✅ | `zig build-obj` | `-rdynamic` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-rpath` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-search_dylibs_first` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig build-obj` | `-search_dylibs_only` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig build-obj` | `-search_paths_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig build-obj` | `-search_paths_first_static` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig build-obj` | `-search_static_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig build-obj` | `-search_static_only` | 选项 | — | Darwin 库搜索规则，非目标 |
| ✅ | `zig build-obj` | `-static` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-T[script]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-target` | 选项 | `x build --target` | 调整：X 仅支持 host 与列出的 5 个三元组（<arch>-<os>-<abi> 形式不同）；不支持任意 Zig target 语法 |
| ✅ | `zig build-obj` | `-weak-l[lib]` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig build-obj` | `-weak_framework` | 选项 | — | Darwin weak framework 链接，非目标 |
| ✅ | `zig build-obj` | `-x` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig build-obj` | `-z` | 选项 | `x zig build-obj` | 调整：x zig build-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig cache-cat` | `-h` | 选项 | — | 属于非目标命令 `zig cache-cat`（Zig 内部缓存查看器） |
| — | `zig env` | `C_INCLUDE_PATH` | 环境变量 | — | 宿主 C 编译器头搜索环境变量（zig env 报告），X 通过 x cc -I/--cflags 控制，非目标 |
| ✅ | `zig env` | `CC` | 环境变量 | `env X_CC` | C 编译器命令：调整：Zig 的 CC 环境变量与 X 的 X_CC 都指定构建使用的 C 编译器 |
| — | `zig env` | `CLICOLOR_FORCE` | 环境变量 | — | 第三方 clicolor 约定环境变量（zig env 报告），X 用 --color，非目标 |
| — | `zig env` | `CPLUS_INCLUDE_PATH` | 环境变量 | — | 宿主 C++ 头搜索环境变量（zig env 报告），X 不实现 C++，非目标 |
| — | `zig env` | `HOME` | 环境变量 | — | 宿主主目录环境变量（zig env 报告），非 X 配置项，非目标 |
| — | `zig env` | `HOMEBREW_PREFIX` | 环境变量 | — | macOS Homebrew 前缀（zig env 报告），非目标 |
| — | `zig env` | `LIBRARY_PATH` | 环境变量 | — | 宿主动态库搜索环境变量（zig env 报告），非 X 配置项，非目标 |
| — | `zig env` | `LOCALAPPDATA` | 环境变量 | — | Windows 本地应用数据目录（zig env 报告），非 X 配置项，非目标 |
| — | `zig env` | `NIX_CFLAGS_COMPILE` | 环境变量 | — | Nix 构建环境变量（zig env 报告），非目标 |
| — | `zig env` | `NIX_CFLAGS_LINK` | 环境变量 | — | Nix 构建环境变量（zig env 报告），非目标 |
| — | `zig env` | `NIX_LDFLAGS` | 环境变量 | — | Nix 构建环境变量（zig env 报告），非目标 |
| — | `zig env` | `NO_COLOR` | 环境变量 | — | no-color.org 约定环境变量（zig env 报告），X 用 --color，非目标 |
| — | `zig env` | `PKG_CONFIG` | 环境变量 | — | pkg-config 工具路径（zig env 报告），X 不调用 pkg-config，非目标 |
| — | `zig env` | `PROGRAMDATA` | 环境变量 | — | Windows ProgramData 目录（zig env 报告），非 X 配置项，非目标 |
| — | `zig env` | `XDG_CACHE_HOME` | 环境变量 | — | XDG 缓存目录约定（zig env 报告），X 缓存用 X_CACHE，非目标 |
| ✅ | `zig env` | `ZIG_BUILD_ERROR_STYLE` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_BUILD_ERROR_STYLE 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_BUILD_MULTILINE_ERRORS` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_BUILD_MULTILINE_ERRORS 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_BUILD_SUMMARY` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_BUILD_SUMMARY 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_DEBUG_CMD` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_DEBUG_CMD 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_GLOBAL_CACHE_DIR` | 环境变量 | `env X_CACHE` | 调整：Zig 全局缓存目录环境变量与 X 的 X_CACHE/XCACHE 缓存目录概念对应（位置/布局不同） |
| ✅ | `zig env` | `ZIG_IS_AVOIDING_CALLING_ITSELF` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_IS_AVOIDING_CALLING_ITSELF 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_IS_DETECTING_LIBC_PATHS` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_IS_DETECTING_LIBC_PATHS 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_LIB_DIR` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_LIB_DIR 等条目由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_LIBC` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_LIBC 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_LOCAL_CACHE_DIR` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_LOCAL_CACHE_DIR 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_LOCAL_PKG_DIR` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_LOCAL_PKG_DIR 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_VERBOSE_CC` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_VERBOSE_CC 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_VERBOSE_CMD` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_VERBOSE_CMD 由宿主 zig 输出） |
| ✅ | `zig env` | `ZIG_VERBOSE_LINK` | 环境变量 | `x zig env` | 调整：x zig env 转发宿主 zig env（ZIG_VERBOSE_LINK 由宿主 zig 输出） |
| — | `zig fetch` | `--cache-dir` | 选项 | — | 属于非目标命令 `zig fetch`（网络包获取） |
| — | `zig fetch` | `--debug-hash` | 选项 | — | 属于非目标命令 `zig fetch`（网络包获取） |
| — | `zig fetch` | `--debug-log` | 选项 | — | 属于非目标命令 `zig fetch`（网络包获取） |
| — | `zig fetch` | `--pkg-dir` | 选项 | — | 属于非目标命令 `zig fetch`（网络包获取） |
| — | `zig fetch` | `--save` | 选项 | — | 属于非目标命令 `zig fetch`（网络包获取） |
| — | `zig fetch` | `--save-exact` | 选项 | — | 属于非目标命令 `zig fetch`（网络包获取） |
| — | `zig fetch` | `--save-exact=[name]` | 选项 | — | 属于非目标命令 `zig fetch`（网络包获取） |
| — | `zig fetch` | `--save=[name]` | 选项 | — | 属于非目标命令 `zig fetch`（网络包获取） |
| — | `zig fetch` | `-h` | 选项 | — | 属于非目标命令 `zig fetch`（网络包获取） |
| ✅ | `zig fmt` | `--ast-check` | 选项 | `x fmt --ast-check` | 仅做解析检查，不输出格式化结果 |
| ✅ | `zig fmt` | `--check` | 选项 | `x fmt --check` | 检查格式是否有差异（有差异退出 1） |
| ✅ | `zig fmt` | `--color` | 选项 | `x --color` | 调整：zig fmt --color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never（off≈never, on≈always） |
| ✅ | `zig fmt` | `--complexity` | 选项 | `x zig fmt` | 调整：x zig fmt 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig fmt` | `--exclude` | 选项 | `x zig fmt` | 调整：x zig fmt 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig fmt` | `--stdin` | 选项 | `x fmt` | 调整：zig fmt --stdin 从标准输入读取；x fmt 无文件参数时默认读取 stdin 写到 stdout |
| — | `zig fmt` | `--zon` | 选项 | — | 格式化 build.zig.zon 清单；X 不使用 ZON 清单格式，非目标 |
| ✅ | `zig fmt` | `-h` | 选项 | `x fmt -h` | 打印 fmt 帮助，对应 x fmt -h/--help |
| ✅ | `zig init` | `-h` | 选项 | `x init -h` | 打印 init 帮助，对应 x init -h/--help |
| ✅ | `zig init` | `-m` | 选项 | `x zig init` | 调整：zig init -m/--minimal 只写 src/main.zig（不写 build.zig/build.zig.zon）；x zig init -m/--minimal 同样只写 src/main.zig |
| — | `zig libc` | `-h` | 选项 | — | 属于非目标命令 `zig libc`（打印 Zig 捆绑 libc 信息） |
| — | `zig libc` | `-includes` | 选项 | — | 属于非目标命令 `zig libc`（打印 Zig 捆绑 libc 信息） |
| — | `zig libc` | `-target` | 选项 | — | 属于非目标命令 `zig libc`（打印 Zig 捆绑 libc 信息） |
| ✅ | `zig objcopy` | `--add-gnu-debuglink=<file>` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--add-section` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--compress-debug-sections` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--extract-to` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--only-keep-debug` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--only-section=<section>` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--output-target=<value>` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--pad-to` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--set-section-alignment` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--set-section-flags` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--strip-all` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `--strip-debug` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `-h` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `-j` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objcopy` | `-O` | 选项 | `x zig objcopy` | 调整：x zig objcopy 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--all-headers` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--elements=[e1],[e2],-[e3],...` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--exports[=sort]` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--file-headers` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--imports` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--linker-member[=1\|2\|longnames]` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--member-headers` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--only-member=[name]` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--only-section=[name]` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--only-symbol=[name]` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--redact=[kind]` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--relocs` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--section-headers` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--strings` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--symbols` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `--tls` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `-h` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig objdump` | `-s` | 选项 | `x zig objdump` | 调整：x zig objdump 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ranlib` | `-D` | 选项 | `x zig ranlib` | 调整：x zig ranlib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ranlib` | `-h` | 选项 | `x zig ranlib` | 调整：x zig ranlib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ranlib` | `-U` | 选项 | `x zig ranlib` | 调整：x zig ranlib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ranlib` | `-V` | 选项 | `x zig ranlib` | 调整：x zig ranlib 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig ranlib` | `-X{32\|64\|32_64\|any}` | 选项 | `x zig ranlib` | 调整：x zig ranlib 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig reduce` | `--deps` | 选项 | — | 属于非目标命令 `zig reduce`（Zig 编译器缺陷最小化工具） |
| — | `zig reduce` | `--main-mod-path` | 选项 | — | 属于非目标命令 `zig reduce`（Zig 编译器缺陷最小化工具） |
| — | `zig reduce` | `--mod` | 选项 | — | 属于非目标命令 `zig reduce`（Zig 编译器缺陷最小化工具） |
| — | `zig reduce` | `--seed` | 选项 | — | 属于非目标命令 `zig reduce`（Zig 编译器缺陷最小化工具） |
| — | `zig reduce` | `--skip-smoke-test` | 选项 | — | 属于非目标命令 `zig reduce`（Zig 编译器缺陷最小化工具） |
| ✅ | `zig run` | `--build-id[=style]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--build-root` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--cache-dir` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--color` | 选项 | `x --color` | 调整：zig run --color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never |
| ✅ | `zig run` | `--compress-debug-sections=[e]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--debug-compile-errors` | 选项 | — | Zig 编译器内部崩溃诊断，非目标 |
| — | `zig run` | `--debug-incremental` | 选项 | — | Zig 增量编译内部调试，非目标 |
| — | `zig run` | `--debug-link-snapshot` | 选项 | — | Zig 链接器内部状态转储，非目标 |
| — | `zig run` | `--debug-log` | 选项 | — | Zig 编译器调试日志，非目标 |
| — | `zig run` | `--debug-rt[=mode]` | 选项 | — | Zig compiler-rt 调试构建开关，非目标 |
| ✅ | `zig run` | `--dep` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--disable-new-dtags` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--dynamic-linker` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--eh-frame-hdr` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--embed-dir=[dir]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--emit-relocs` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--enable-new-dtags` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--entitlements` | 选项 | — | Darwin 代码签名 entitlements，非目标 |
| ✅ | `zig run` | `--error-limit` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--export-memory` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig run` | `--export-table` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig run` | `--export=[value]` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| ✅ | `zig run` | `--force_undefined` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--gc-sections` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--global-base=[addr]` | 选项 | — | WebAssembly 全局数据基址，非目标 |
| ✅ | `zig run` | `--global-cache-dir` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--growable-table` | 选项 | — | WebAssembly 函数表增长选项，非目标 |
| ✅ | `zig run` | `--image-base` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--import-memory` | 选项 | — | WebAssembly 内存导入，非目标 |
| — | `zig run` | `--import-symbols` | 选项 | — | WebAssembly 符号导入，非目标 |
| — | `zig run` | `--import-table` | 选项 | — | WebAssembly 函数表导入，非目标 |
| — | `zig run` | `--initial-memory=[bytes]` | 选项 | — | WebAssembly 初始线性内存大小，非目标 |
| ✅ | `zig run` | `--libc` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--max-memory=[bytes]` | 选项 | — | WebAssembly 最大线性内存大小，非目标 |
| ✅ | `zig run` | `--name` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--no-dynamic-linker` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--no-eh-frame-hdr` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--no-gc-sections` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--no-undefined-version` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--shared-memory` | 选项 | — | WebAssembly 共享内存，非目标 |
| ✅ | `zig run` | `--show-builtin` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--sort-section=[value]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--stack` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--subsystem` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--sysroot` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--test-cmd` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--test-cmd-bin` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--test-execve` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--test-filter` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--test-no-exec` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--test-runner` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--time-report` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--undefined-version` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--verbose-air` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig run` | `--verbose-cc` | 选项 | `x run -x` | 调整：Zig 显示 C 编译器调用；x run -x 在编译前打印 C 编译器命令行（随后运行程序） |
| ✅ | `zig run` | `--verbose-cimport` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `--verbose-generic-instances` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| — | `zig run` | `--verbose-intern-pool` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig run` | `--verbose-link` | 选项 | `x run -x` | 调整：Zig 显示链接器调用；x run -x 打印的 C 编译器命令行包含链接步骤 |
| — | `zig run` | `--verbose-llvm-bc=[path]` | 选项 | — | LLVM bitcode 调试输出，非目标 |
| — | `zig run` | `--verbose-llvm-cpu-features` | 选项 | — | LLVM CPU 特性调试输出，非目标 |
| — | `zig run` | `--verbose-llvm-ir[=path]` | 选项 | — | LLVM IR 调试输出，非目标 |
| ✅ | `zig run` | `--version` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--version-script` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `--zig-lib-dir` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-Bsymbolic` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-cflags` | 选项 | — | 仅对后续 C 源文件生效的额外 C 编译选项（Zig 混合编译 C），X 用 x cc --cflags，非目标 |
| — | `zig run` | `-D[macro]=[value]` | 选项 | — | Zig 混合编译 C 源文件时的 C 宏定义；X 的 C 宏用 x cc -D 或 x build -D，非目标 |
| — | `zig run` | `-dead_strip` | 选项 | — | Darwin/macOS 专属链接选项（-dead_strip），非 X 工具链目标 |
| — | `zig run` | `-dead_strip_dylibs` | 选项 | — | Darwin/macOS 专属链接选项，非目标 |
| ✅ | `zig run` | `-dynamic` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-F[dir]` | 选项 | — | Darwin framework 搜索目录，非目标 |
| ✅ | `zig run` | `-fallow-shlib-undefined` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fallow-so-scripts` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fasync-unwind-tables` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fbuiltin` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fclang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标（x cc 已转发宿主 clang） |
| — | `zig run` | `-fcompiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig run` | `-fdata-sections` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fdll-export-fns` | 选项 | — | Windows DLL 导出标记，非目标 |
| — | `zig run` | `-feach-lib-rpath` | 选项 | — | 逐动态库 rpath，非目标 |
| ✅ | `zig run` | `-femit-asm[=path]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-femit-bin[=path]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-femit-docs[=path]` | 选项 | — | Zig 内建 HTML 文档产出，X 文档为 x doc，非目标 |
| — | `zig run` | `-femit-h[=path]` | 选项 | — | Zig 生成 C 头文件（.h），X 不生成 C 头文件，非目标 |
| — | `zig run` | `-femit-implib[=path]` | 选项 | — | Windows DLL 导入库生成，非目标 |
| — | `zig run` | `-femit-llvm-bc[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig run` | `-femit-llvm-ir[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| ✅ | `zig run` | `-fentry` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fentry=[name]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-ferror-tracing` | 选项 | — | Zig 错误回溯插桩，非目标 |
| ✅ | `zig run` | `-ffunction-sections` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-ffuzz` | 选项 | — | Zig fuzz 插桩，非目标 |
| ✅ | `zig run` | `-fincremental` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-flibllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig run` | `-flld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig run` | `-fllvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig run` | `-flto` | 选项 | — | Zig LLVM LTO 开关，非 X 工具链目标（X 后端为 C23） |
| ✅ | `zig run` | `-fno-allow-shlib-undefined` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-allow-so-scripts` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-builtin` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fno-clang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标 |
| — | `zig run` | `-fno-compiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig run` | `-fno-data-sections` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fno-dll-export-fns` | 选项 | — | Windows DLL 导出标记开关，非目标 |
| — | `zig run` | `-fno-each-lib-rpath` | 选项 | — | 逐动态库 rpath 开关，非目标 |
| ✅ | `zig run` | `-fno-emit-asm` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-emit-bin` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fno-emit-docs` | 选项 | — | Zig 内建 HTML 文档产出开关，非目标 |
| — | `zig run` | `-fno-emit-h` | 选项 | — | Zig 生成 C 头文件开关，非目标 |
| — | `zig run` | `-fno-emit-implib` | 选项 | — | Windows DLL 导入库生成开关，非目标 |
| — | `zig run` | `-fno-emit-llvm-bc` | 选项 | — | LLVM bitcode 产出开关，非目标 |
| — | `zig run` | `-fno-emit-llvm-ir` | 选项 | — | LLVM IR 产出开关，非目标 |
| ✅ | `zig run` | `-fno-entry` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fno-error-tracing` | 选项 | — | Zig 错误回溯插桩开关，非目标 |
| ✅ | `zig run` | `-fno-function-sections` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fno-fuzz` | 选项 | — | Zig fuzz 插桩开关，非目标 |
| ✅ | `zig run` | `-fno-incremental` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fno-libllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig run` | `-fno-lld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig run` | `-fno-llvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig run` | `-fno-lto` | 选项 | — | Zig LLVM LTO 开关，非目标 |
| ✅ | `zig run` | `-fno-omit-frame-pointer` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-PIC` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-PIE` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-reference-trace` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fno-sanitize-c` | 选项 | — | Zig C UB 检测插桩开关，非目标 |
| — | `zig run` | `-fno-sanitize-thread` | 选项 | — | ThreadSanitizer 插桩开关，非目标 |
| ✅ | `zig run` | `-fno-single-threaded` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-soname` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-stack-check` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-stack-protector` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fno-strip` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fno-ubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig run` | `-fno-unwind-tables` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fno-valgrind` | 选项 | — | Valgrind 客户端请求插桩开关，非目标 |
| ✅ | `zig run` | `-fomit-frame-pointer` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fopt-bisect-limit=[limit]` | 选项 | — | LLVM 优化 pass 二分限制，非目标 |
| — | `zig run` | `-fpatchable-function-entry=[num]` | 选项 | — | LLVM 函数入口补丁 NOP，非目标 |
| ✅ | `zig run` | `-fPIC` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fPIE` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-framework` | 选项 | — | Darwin framework 链接，非目标 |
| ✅ | `zig run` | `-freference-trace[=num]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fsanitize-c[=mode]` | 选项 | — | Zig C UB 检测插桩，非目标 |
| — | `zig run` | `-fsanitize-thread` | 选项 | — | ThreadSanitizer 插桩，非目标 |
| — | `zig run` | `-fsingle-threaded` | 选项 | — | Zig 单线程假设，非目标 |
| ✅ | `zig run` | `-fsoname[=name]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fstack-check` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-fstack-protector` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fstack-report` | 选项 | — | Zig 栈大小诊断报告，非目标 |
| ✅ | `zig run` | `-fstrip` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig run` | `-funwind-tables` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-fvalgrind` | 选项 | — | Valgrind 客户端请求插桩，非目标 |
| ✅ | `zig run` | `-h` | 选项 | `x run -h` | 打印 run 帮助，对应 x run -h/--help |
| — | `zig run` | `-headerpad` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| — | `zig run` | `-headerpad_max_install_names` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| ✅ | `zig run` | `-I[dir]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-idirafter` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-install_name=[value]` | 选项 | — | Darwin dylib install name，非目标 |
| ✅ | `zig run` | `-isystem` | 选项 | `x run -isystem` | 调整：Zig -isystem [dir] 添加 SYSTEM 头搜索目录；x run -isystem <dir> 校验目录存在后向外部 C 编译器透传 |
| ✅ | `zig run` | `-j<N>` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-L[d]` | 选项 | `x run -L` | 调整：Zig -L[d] 添加库搜索路径；x run -L <dir> 校验目录存在后向外部 C 编译器转发 -L <dir> |
| ✅ | `zig run` | `-l[lib]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-M[name][=src]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-mcmodel=[model]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-mcpu` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-mexec-model=[value]` | 选项 | — | WASI 执行模型，非目标 |
| ✅ | `zig run` | `-mno-red-zone` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-mred-zone` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-municode` | 选项 | — | Windows 专属 wmain/wWinMain 入口选项，非目标 |
| ✅ | `zig run` | `-needed-l[lib]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-needed_framework` | 选项 | — | Darwin needed framework，非目标 |
| — | `zig run` | `-needed_library` | 选项 | — | Darwin needed library，非目标 |
| ✅ | `zig run` | `-O` | 选项 | `x run -O` | 调整：Zig -O [mode] 与 X -O <0\|1\|2\|3\|s> 均为优化级别选择 |
| — | `zig run` | `-ObjC` | 选项 | — | Darwin Objective-C 静态库强制加载，非目标 |
| ✅ | `zig run` | `-ofmt=[fmt]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-pagezero_size` | 选项 | — | Darwin __PAGEZERO 段大小，非目标 |
| — | `zig run` | `-rcflags` | 选项 | — | Windows 资源编译选项，非目标 |
| — | `zig run` | `-rcincludes=[type]` | 选项 | — | Windows 资源编译包含类型，非目标 |
| ✅ | `zig run` | `-rdynamic` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-rpath` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-search_dylibs_first` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig run` | `-search_dylibs_only` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig run` | `-search_paths_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig run` | `-search_paths_first_static` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig run` | `-search_static_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig run` | `-search_static_only` | 选项 | — | Darwin 库搜索规则，非目标 |
| ✅ | `zig run` | `-static` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-T[script]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-target` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-weak-l[lib]` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig run` | `-weak_framework` | 选项 | — | Darwin weak framework 链接，非目标 |
| ✅ | `zig run` | `-x` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig run` | `-z` | 选项 | `x zig run` | 调整：x zig run 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--build-id[=style]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--build-root` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--cache-dir` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--color` | 选项 | `x --color` | 调整：zig test --color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never |
| ✅ | `zig test` | `--compress-debug-sections=[e]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--debug-compile-errors` | 选项 | — | Zig 编译器内部崩溃诊断，非目标 |
| — | `zig test` | `--debug-incremental` | 选项 | — | Zig 增量编译内部调试，非目标 |
| — | `zig test` | `--debug-link-snapshot` | 选项 | — | Zig 链接器内部状态转储，非目标 |
| — | `zig test` | `--debug-log` | 选项 | — | Zig 编译器调试日志，非目标 |
| — | `zig test` | `--debug-rt[=mode]` | 选项 | — | Zig compiler-rt 调试构建开关，非目标 |
| ✅ | `zig test` | `--dep` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--disable-new-dtags` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--dynamic-linker` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--eh-frame-hdr` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--embed-dir=[dir]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--emit-relocs` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--enable-new-dtags` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--entitlements` | 选项 | — | Darwin 代码签名 entitlements，非目标 |
| ✅ | `zig test` | `--error-limit` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--export-memory` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig test` | `--export-table` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig test` | `--export=[value]` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| ✅ | `zig test` | `--force_undefined` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--gc-sections` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--global-base=[addr]` | 选项 | — | WebAssembly 全局数据基址，非目标 |
| ✅ | `zig test` | `--global-cache-dir` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--growable-table` | 选项 | — | WebAssembly 函数表增长选项，非目标 |
| ✅ | `zig test` | `--image-base` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--import-memory` | 选项 | — | WebAssembly 内存导入，非目标 |
| — | `zig test` | `--import-symbols` | 选项 | — | WebAssembly 符号导入，非目标 |
| — | `zig test` | `--import-table` | 选项 | — | WebAssembly 函数表导入，非目标 |
| — | `zig test` | `--initial-memory=[bytes]` | 选项 | — | WebAssembly 初始线性内存大小，非目标 |
| ✅ | `zig test` | `--libc` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--max-memory=[bytes]` | 选项 | — | WebAssembly 最大线性内存大小，非目标 |
| ✅ | `zig test` | `--name` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--no-dynamic-linker` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--no-eh-frame-hdr` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--no-gc-sections` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--no-undefined-version` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--shared-memory` | 选项 | — | WebAssembly 共享内存，非目标 |
| ✅ | `zig test` | `--show-builtin` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--sort-section=[value]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--stack` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--subsystem` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--sysroot` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--test-cmd` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--test-cmd-bin` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--test-execve` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--test-filter` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--test-no-exec` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--test-runner` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--time-report` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--undefined-version` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--verbose-air` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig test` | `--verbose-cc` | 选项 | `x test -v` | 调整：Zig 显示 C 编译器调用；x test -v 打印 compile <file>: <C 编译器命令行> 与运行信息 |
| ✅ | `zig test` | `--verbose-cimport` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `--verbose-generic-instances` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| — | `zig test` | `--verbose-intern-pool` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig test` | `--verbose-link` | 选项 | `x test -v` | 调整：Zig 显示链接器调用；x test -v 打印的编译命令行包含链接步骤 |
| — | `zig test` | `--verbose-llvm-bc=[path]` | 选项 | — | LLVM bitcode 调试输出，非目标 |
| — | `zig test` | `--verbose-llvm-cpu-features` | 选项 | — | LLVM CPU 特性调试输出，非目标 |
| — | `zig test` | `--verbose-llvm-ir[=path]` | 选项 | — | LLVM IR 调试输出，非目标 |
| ✅ | `zig test` | `--version` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--version-script` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `--zig-lib-dir` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-Bsymbolic` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-cflags` | 选项 | — | 仅对后续 C 源文件生效的额外 C 编译选项（Zig 混合编译 C），X 用 x cc --cflags，非目标 |
| — | `zig test` | `-D[macro]=[value]` | 选项 | — | Zig 混合编译 C 源文件时的 C 宏定义；X 的 C 宏用 x cc -D 或 x build -D，非目标 |
| — | `zig test` | `-dead_strip` | 选项 | — | Darwin/macOS 专属链接选项（-dead_strip），非 X 工具链目标 |
| — | `zig test` | `-dead_strip_dylibs` | 选项 | — | Darwin/macOS 专属链接选项，非目标 |
| ✅ | `zig test` | `-dynamic` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-F[dir]` | 选项 | — | Darwin framework 搜索目录，非目标 |
| ✅ | `zig test` | `-fallow-shlib-undefined` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fallow-so-scripts` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fasync-unwind-tables` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fbuiltin` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fclang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标（x cc 已转发宿主 clang） |
| — | `zig test` | `-fcompiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig test` | `-fdata-sections` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fdll-export-fns` | 选项 | — | Windows DLL 导出标记，非目标 |
| — | `zig test` | `-feach-lib-rpath` | 选项 | — | 逐动态库 rpath，非目标 |
| ✅ | `zig test` | `-femit-asm[=path]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-femit-bin[=path]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-femit-docs[=path]` | 选项 | — | Zig 内建 HTML 文档产出，X 文档为 x doc，非目标 |
| — | `zig test` | `-femit-h[=path]` | 选项 | — | Zig 生成 C 头文件（.h），X 不生成 C 头文件，非目标 |
| — | `zig test` | `-femit-implib[=path]` | 选项 | — | Windows DLL 导入库生成，非目标 |
| — | `zig test` | `-femit-llvm-bc[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig test` | `-femit-llvm-ir[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| ✅ | `zig test` | `-fentry` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fentry=[name]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-ferror-tracing` | 选项 | — | Zig 错误回溯插桩，非目标 |
| ✅ | `zig test` | `-ffunction-sections` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-ffuzz` | 选项 | — | Zig fuzz 插桩，非目标 |
| ✅ | `zig test` | `-fincremental` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-flibllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig test` | `-flld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig test` | `-fllvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig test` | `-flto` | 选项 | — | Zig LLVM LTO 开关，非 X 工具链目标（X 后端为 C23） |
| ✅ | `zig test` | `-fno-allow-shlib-undefined` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-allow-so-scripts` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-builtin` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fno-clang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标 |
| — | `zig test` | `-fno-compiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig test` | `-fno-data-sections` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fno-dll-export-fns` | 选项 | — | Windows DLL 导出标记开关，非目标 |
| — | `zig test` | `-fno-each-lib-rpath` | 选项 | — | 逐动态库 rpath 开关，非目标 |
| ✅ | `zig test` | `-fno-emit-asm` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-emit-bin` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fno-emit-docs` | 选项 | — | Zig 内建 HTML 文档产出开关，非目标 |
| — | `zig test` | `-fno-emit-h` | 选项 | — | Zig 生成 C 头文件开关，非目标 |
| — | `zig test` | `-fno-emit-implib` | 选项 | — | Windows DLL 导入库生成开关，非目标 |
| — | `zig test` | `-fno-emit-llvm-bc` | 选项 | — | LLVM bitcode 产出开关，非目标 |
| — | `zig test` | `-fno-emit-llvm-ir` | 选项 | — | LLVM IR 产出开关，非目标 |
| ✅ | `zig test` | `-fno-entry` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fno-error-tracing` | 选项 | — | Zig 错误回溯插桩开关，非目标 |
| ✅ | `zig test` | `-fno-function-sections` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fno-fuzz` | 选项 | — | Zig fuzz 插桩开关，非目标 |
| ✅ | `zig test` | `-fno-incremental` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fno-libllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig test` | `-fno-lld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig test` | `-fno-llvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig test` | `-fno-lto` | 选项 | — | Zig LLVM LTO 开关，非目标 |
| ✅ | `zig test` | `-fno-omit-frame-pointer` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-PIC` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-PIE` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-reference-trace` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fno-sanitize-c` | 选项 | — | Zig C UB 检测插桩开关，非目标 |
| — | `zig test` | `-fno-sanitize-thread` | 选项 | — | ThreadSanitizer 插桩开关，非目标 |
| ✅ | `zig test` | `-fno-single-threaded` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-soname` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-stack-check` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-stack-protector` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fno-strip` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fno-ubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig test` | `-fno-unwind-tables` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fno-valgrind` | 选项 | — | Valgrind 客户端请求插桩开关，非目标 |
| ✅ | `zig test` | `-fomit-frame-pointer` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fopt-bisect-limit=[limit]` | 选项 | — | LLVM 优化 pass 二分限制，非目标 |
| — | `zig test` | `-fpatchable-function-entry=[num]` | 选项 | — | LLVM 函数入口补丁 NOP，非目标 |
| ✅ | `zig test` | `-fPIC` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fPIE` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-framework` | 选项 | — | Darwin framework 链接，非目标 |
| ✅ | `zig test` | `-freference-trace[=num]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fsanitize-c[=mode]` | 选项 | — | Zig C UB 检测插桩，非目标 |
| — | `zig test` | `-fsanitize-thread` | 选项 | — | ThreadSanitizer 插桩，非目标 |
| — | `zig test` | `-fsingle-threaded` | 选项 | — | Zig 单线程假设，非目标 |
| ✅ | `zig test` | `-fsoname[=name]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fstack-check` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-fstack-protector` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fstack-report` | 选项 | — | Zig 栈大小诊断报告，非目标 |
| ✅ | `zig test` | `-fstrip` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig test` | `-funwind-tables` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-fvalgrind` | 选项 | — | Valgrind 客户端请求插桩，非目标 |
| ✅ | `zig test` | `-h` | 选项 | `x test -h` | 打印 test 帮助，对应 x test -h/--help |
| — | `zig test` | `-headerpad` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| — | `zig test` | `-headerpad_max_install_names` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| ✅ | `zig test` | `-I[dir]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-idirafter` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-install_name=[value]` | 选项 | — | Darwin dylib install name，非目标 |
| ✅ | `zig test` | `-isystem` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-j<N>` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-L[d]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-l[lib]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-M[name][=src]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-mcmodel=[model]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-mcpu` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-mexec-model=[value]` | 选项 | — | WASI 执行模型，非目标 |
| ✅ | `zig test` | `-mno-red-zone` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-mred-zone` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-municode` | 选项 | — | Windows 专属 wmain/wWinMain 入口选项，非目标 |
| ✅ | `zig test` | `-needed-l[lib]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-needed_framework` | 选项 | — | Darwin needed framework，非目标 |
| — | `zig test` | `-needed_library` | 选项 | — | Darwin needed library，非目标 |
| ✅ | `zig test` | `-O` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-ObjC` | 选项 | — | Darwin Objective-C 静态库强制加载，非目标 |
| ✅ | `zig test` | `-ofmt=[fmt]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-pagezero_size` | 选项 | — | Darwin __PAGEZERO 段大小，非目标 |
| — | `zig test` | `-rcflags` | 选项 | — | Windows 资源编译选项，非目标 |
| — | `zig test` | `-rcincludes=[type]` | 选项 | — | Windows 资源编译包含类型，非目标 |
| ✅ | `zig test` | `-rdynamic` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-rpath` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-search_dylibs_first` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig test` | `-search_dylibs_only` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig test` | `-search_paths_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig test` | `-search_paths_first_static` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig test` | `-search_static_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig test` | `-search_static_only` | 选项 | — | Darwin 库搜索规则，非目标 |
| ✅ | `zig test` | `-static` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-T[script]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-target` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-weak-l[lib]` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test` | `-weak_framework` | 选项 | — | Darwin weak framework 链接，非目标 |
| ✅ | `zig test` | `-x` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test` | `-z` | 选项 | `x zig test` | 调整：x zig test 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--build-id[=style]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--build-root` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--cache-dir` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--color` | 选项 | `x --color` | 调整：--color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never |
| ✅ | `zig test-obj` | `--compress-debug-sections=[e]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--debug-compile-errors` | 选项 | — | Zig 编译器内部崩溃诊断，非目标 |
| — | `zig test-obj` | `--debug-incremental` | 选项 | — | Zig 增量编译内部调试，非目标 |
| — | `zig test-obj` | `--debug-link-snapshot` | 选项 | — | Zig 链接器内部状态转储，非目标 |
| — | `zig test-obj` | `--debug-log` | 选项 | — | Zig 编译器调试日志，非目标 |
| — | `zig test-obj` | `--debug-rt[=mode]` | 选项 | — | Zig compiler-rt 调试构建开关，非目标 |
| ✅ | `zig test-obj` | `--dep` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--disable-new-dtags` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--dynamic-linker` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--eh-frame-hdr` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--embed-dir=[dir]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--emit-relocs` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--enable-new-dtags` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--entitlements` | 选项 | — | Darwin 代码签名 entitlements，非目标 |
| ✅ | `zig test-obj` | `--error-limit` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--export-memory` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig test-obj` | `--export-table` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig test-obj` | `--export=[value]` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| ✅ | `zig test-obj` | `--force_undefined` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--gc-sections` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--global-base=[addr]` | 选项 | — | WebAssembly 全局数据基址，非目标 |
| ✅ | `zig test-obj` | `--global-cache-dir` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--growable-table` | 选项 | — | WebAssembly 函数表增长选项，非目标 |
| ✅ | `zig test-obj` | `--image-base` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--import-memory` | 选项 | — | WebAssembly 内存导入，非目标 |
| — | `zig test-obj` | `--import-symbols` | 选项 | — | WebAssembly 符号导入，非目标 |
| — | `zig test-obj` | `--import-table` | 选项 | — | WebAssembly 函数表导入，非目标 |
| — | `zig test-obj` | `--initial-memory=[bytes]` | 选项 | — | WebAssembly 初始线性内存大小，非目标 |
| ✅ | `zig test-obj` | `--libc` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--max-memory=[bytes]` | 选项 | — | WebAssembly 最大线性内存大小，非目标 |
| ✅ | `zig test-obj` | `--name` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--no-dynamic-linker` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--no-eh-frame-hdr` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--no-gc-sections` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--no-undefined-version` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--shared-memory` | 选项 | — | WebAssembly 共享内存，非目标 |
| ✅ | `zig test-obj` | `--show-builtin` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--sort-section=[value]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--stack` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--subsystem` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--sysroot` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--test-cmd` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--test-cmd-bin` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--test-execve` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--test-filter` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--test-no-exec` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--test-runner` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--time-report` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--undefined-version` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--verbose-air` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig test-obj` | `--verbose-cc` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--verbose-cimport` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--verbose-generic-instances` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| — | `zig test-obj` | `--verbose-intern-pool` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig test-obj` | `--verbose-link` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `--verbose-llvm-bc=[path]` | 选项 | — | LLVM bitcode 调试输出，非目标 |
| — | `zig test-obj` | `--verbose-llvm-cpu-features` | 选项 | — | LLVM CPU 特性调试输出，非目标 |
| — | `zig test-obj` | `--verbose-llvm-ir[=path]` | 选项 | — | LLVM IR 调试输出，非目标 |
| ✅ | `zig test-obj` | `--version` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--version-script` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `--zig-lib-dir` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-Bsymbolic` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-cflags` | 选项 | — | 仅对后续 C 源文件生效的额外 C 编译选项（Zig 混合编译 C），X 用 x cc --cflags，非目标 |
| — | `zig test-obj` | `-D[macro]=[value]` | 选项 | — | Zig 混合编译 C 源文件时的 C 宏定义；X 的 C 宏用 x cc -D 或 x build -D，非目标 |
| — | `zig test-obj` | `-dead_strip` | 选项 | — | Darwin/macOS 专属链接选项（-dead_strip），非 X 工具链目标 |
| — | `zig test-obj` | `-dead_strip_dylibs` | 选项 | — | Darwin/macOS 专属链接选项，非目标 |
| ✅ | `zig test-obj` | `-dynamic` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-F[dir]` | 选项 | — | Darwin framework 搜索目录，非目标 |
| ✅ | `zig test-obj` | `-fallow-shlib-undefined` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fallow-so-scripts` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fasync-unwind-tables` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fbuiltin` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fclang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标（x cc 已转发宿主 clang） |
| — | `zig test-obj` | `-fcompiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig test-obj` | `-fdata-sections` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fdll-export-fns` | 选项 | — | Windows DLL 导出标记，非目标 |
| — | `zig test-obj` | `-feach-lib-rpath` | 选项 | — | 逐动态库 rpath，非目标 |
| ✅ | `zig test-obj` | `-femit-asm[=path]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-femit-bin[=path]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-femit-docs[=path]` | 选项 | — | Zig 内建 HTML 文档产出，X 文档为 x doc，非目标 |
| — | `zig test-obj` | `-femit-h[=path]` | 选项 | — | Zig 生成 C 头文件（.h），X 不生成 C 头文件，非目标 |
| — | `zig test-obj` | `-femit-implib[=path]` | 选项 | — | Windows DLL 导入库生成，非目标 |
| — | `zig test-obj` | `-femit-llvm-bc[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig test-obj` | `-femit-llvm-ir[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| ✅ | `zig test-obj` | `-fentry` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fentry=[name]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-ferror-tracing` | 选项 | — | Zig 错误回溯插桩，非目标 |
| ✅ | `zig test-obj` | `-ffunction-sections` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-ffuzz` | 选项 | — | Zig fuzz 插桩，非目标 |
| ✅ | `zig test-obj` | `-fincremental` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-flibllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig test-obj` | `-flld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig test-obj` | `-fllvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig test-obj` | `-flto` | 选项 | — | Zig LLVM LTO 开关，非 X 工具链目标（X 后端为 C23） |
| ✅ | `zig test-obj` | `-fno-allow-shlib-undefined` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-allow-so-scripts` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-builtin` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fno-clang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标 |
| — | `zig test-obj` | `-fno-compiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig test-obj` | `-fno-data-sections` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fno-dll-export-fns` | 选项 | — | Windows DLL 导出标记开关，非目标 |
| — | `zig test-obj` | `-fno-each-lib-rpath` | 选项 | — | 逐动态库 rpath 开关，非目标 |
| ✅ | `zig test-obj` | `-fno-emit-asm` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-emit-bin` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fno-emit-docs` | 选项 | — | Zig 内建 HTML 文档产出开关，非目标 |
| — | `zig test-obj` | `-fno-emit-h` | 选项 | — | Zig 生成 C 头文件开关，非目标 |
| — | `zig test-obj` | `-fno-emit-implib` | 选项 | — | Windows DLL 导入库生成开关，非目标 |
| — | `zig test-obj` | `-fno-emit-llvm-bc` | 选项 | — | LLVM bitcode 产出开关，非目标 |
| — | `zig test-obj` | `-fno-emit-llvm-ir` | 选项 | — | LLVM IR 产出开关，非目标 |
| ✅ | `zig test-obj` | `-fno-entry` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fno-error-tracing` | 选项 | — | Zig 错误回溯插桩开关，非目标 |
| ✅ | `zig test-obj` | `-fno-function-sections` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fno-fuzz` | 选项 | — | Zig fuzz 插桩开关，非目标 |
| ✅ | `zig test-obj` | `-fno-incremental` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fno-libllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig test-obj` | `-fno-lld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig test-obj` | `-fno-llvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig test-obj` | `-fno-lto` | 选项 | — | Zig LLVM LTO 开关，非目标 |
| ✅ | `zig test-obj` | `-fno-omit-frame-pointer` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-PIC` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-PIE` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-reference-trace` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fno-sanitize-c` | 选项 | — | Zig C UB 检测插桩开关，非目标 |
| — | `zig test-obj` | `-fno-sanitize-thread` | 选项 | — | ThreadSanitizer 插桩开关，非目标 |
| ✅ | `zig test-obj` | `-fno-single-threaded` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-soname` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-stack-check` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-stack-protector` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fno-strip` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fno-ubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig test-obj` | `-fno-unwind-tables` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fno-valgrind` | 选项 | — | Valgrind 客户端请求插桩开关，非目标 |
| ✅ | `zig test-obj` | `-fomit-frame-pointer` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fopt-bisect-limit=[limit]` | 选项 | — | LLVM 优化 pass 二分限制，非目标 |
| — | `zig test-obj` | `-fpatchable-function-entry=[num]` | 选项 | — | LLVM 函数入口补丁 NOP，非目标 |
| ✅ | `zig test-obj` | `-fPIC` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fPIE` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-framework` | 选项 | — | Darwin framework 链接，非目标 |
| ✅ | `zig test-obj` | `-freference-trace[=num]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fsanitize-c[=mode]` | 选项 | — | Zig C UB 检测插桩，非目标 |
| — | `zig test-obj` | `-fsanitize-thread` | 选项 | — | ThreadSanitizer 插桩，非目标 |
| — | `zig test-obj` | `-fsingle-threaded` | 选项 | — | Zig 单线程假设，非目标 |
| ✅ | `zig test-obj` | `-fsoname[=name]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fstack-check` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-fstack-protector` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fstack-report` | 选项 | — | Zig 栈大小诊断报告，非目标 |
| ✅ | `zig test-obj` | `-fstrip` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig test-obj` | `-funwind-tables` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-fvalgrind` | 选项 | — | Valgrind 客户端请求插桩，非目标 |
| ✅ | `zig test-obj` | `-h` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-headerpad` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| — | `zig test-obj` | `-headerpad_max_install_names` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| ✅ | `zig test-obj` | `-I[dir]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-idirafter` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-install_name=[value]` | 选项 | — | Darwin dylib install name，非目标 |
| ✅ | `zig test-obj` | `-isystem` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-j<N>` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-L[d]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-l[lib]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-M[name][=src]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-mcmodel=[model]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-mcpu` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-mexec-model=[value]` | 选项 | — | WASI 执行模型，非目标 |
| ✅ | `zig test-obj` | `-mno-red-zone` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-mred-zone` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-municode` | 选项 | — | Windows 专属 wmain/wWinMain 入口选项，非目标 |
| ✅ | `zig test-obj` | `-needed-l[lib]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-needed_framework` | 选项 | — | Darwin needed framework，非目标 |
| — | `zig test-obj` | `-needed_library` | 选项 | — | Darwin needed library，非目标 |
| ✅ | `zig test-obj` | `-O` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-ObjC` | 选项 | — | Darwin Objective-C 静态库强制加载，非目标 |
| ✅ | `zig test-obj` | `-ofmt=[fmt]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-pagezero_size` | 选项 | — | Darwin __PAGEZERO 段大小，非目标 |
| — | `zig test-obj` | `-rcflags` | 选项 | — | Windows 资源编译选项，非目标 |
| — | `zig test-obj` | `-rcincludes=[type]` | 选项 | — | Windows 资源编译包含类型，非目标 |
| ✅ | `zig test-obj` | `-rdynamic` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-rpath` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-search_dylibs_first` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig test-obj` | `-search_dylibs_only` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig test-obj` | `-search_paths_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig test-obj` | `-search_paths_first_static` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig test-obj` | `-search_static_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig test-obj` | `-search_static_only` | 选项 | — | Darwin 库搜索规则，非目标 |
| ✅ | `zig test-obj` | `-static` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-T[script]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-target` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-weak-l[lib]` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig test-obj` | `-weak_framework` | 选项 | — | Darwin weak framework 链接，非目标 |
| ✅ | `zig test-obj` | `-x` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig test-obj` | `-z` | 选项 | `x zig test-obj` | 调整：x zig test-obj 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--build-id[=style]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--build-root` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--cache-dir` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--color` | 选项 | `x --color` | 调整：--color [auto\|off\|on] 对应 x 全局 --color=auto\|always\|never |
| ✅ | `zig translate-c` | `--compress-debug-sections=[e]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--debug-compile-errors` | 选项 | — | Zig 编译器内部崩溃诊断，非目标 |
| — | `zig translate-c` | `--debug-incremental` | 选项 | — | Zig 增量编译内部调试，非目标 |
| — | `zig translate-c` | `--debug-link-snapshot` | 选项 | — | Zig 链接器内部状态转储，非目标 |
| — | `zig translate-c` | `--debug-log` | 选项 | — | Zig 编译器调试日志，非目标 |
| — | `zig translate-c` | `--debug-rt[=mode]` | 选项 | — | Zig compiler-rt 调试构建开关，非目标 |
| ✅ | `zig translate-c` | `--dep` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--disable-new-dtags` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--dynamic-linker` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--eh-frame-hdr` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--embed-dir=[dir]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--emit-relocs` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--enable-new-dtags` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--entitlements` | 选项 | — | Darwin 代码签名 entitlements，非目标 |
| ✅ | `zig translate-c` | `--error-limit` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--export-memory` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig translate-c` | `--export-table` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| — | `zig translate-c` | `--export=[value]` | 选项 | — | WebAssembly 专属导出选项，非目标 |
| ✅ | `zig translate-c` | `--force_undefined` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--gc-sections` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--global-base=[addr]` | 选项 | — | WebAssembly 全局数据基址，非目标 |
| ✅ | `zig translate-c` | `--global-cache-dir` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--growable-table` | 选项 | — | WebAssembly 函数表增长选项，非目标 |
| ✅ | `zig translate-c` | `--image-base` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--import-memory` | 选项 | — | WebAssembly 内存导入，非目标 |
| — | `zig translate-c` | `--import-symbols` | 选项 | — | WebAssembly 符号导入，非目标 |
| — | `zig translate-c` | `--import-table` | 选项 | — | WebAssembly 函数表导入，非目标 |
| — | `zig translate-c` | `--initial-memory=[bytes]` | 选项 | — | WebAssembly 初始线性内存大小，非目标 |
| ✅ | `zig translate-c` | `--libc` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--max-memory=[bytes]` | 选项 | — | WebAssembly 最大线性内存大小，非目标 |
| ✅ | `zig translate-c` | `--name` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--no-dynamic-linker` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--no-eh-frame-hdr` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--no-gc-sections` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--no-undefined-version` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--shared-memory` | 选项 | — | WebAssembly 共享内存，非目标 |
| ✅ | `zig translate-c` | `--show-builtin` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--sort-section=[value]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--stack` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--subsystem` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--sysroot` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--test-cmd` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--test-cmd-bin` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--test-execve` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--test-filter` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--test-no-exec` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--test-runner` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--time-report` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--undefined-version` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--verbose-air` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig translate-c` | `--verbose-cc` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--verbose-cimport` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--verbose-generic-instances` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| — | `zig translate-c` | `--verbose-intern-pool` | 选项 | — | Zig 编译器内部 IR（AIR/InternPool/LLVM IR）调试输出；X 无对应内部表示，非目标 |
| ✅ | `zig translate-c` | `--verbose-link` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `--verbose-llvm-bc=[path]` | 选项 | — | LLVM bitcode 调试输出，非目标 |
| — | `zig translate-c` | `--verbose-llvm-cpu-features` | 选项 | — | LLVM CPU 特性调试输出，非目标 |
| — | `zig translate-c` | `--verbose-llvm-ir[=path]` | 选项 | — | LLVM IR 调试输出，非目标 |
| ✅ | `zig translate-c` | `--version` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--version-script` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `--zig-lib-dir` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-Bsymbolic` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-cflags` | 选项 | — | 仅对后续 C 源文件生效的额外 C 编译选项（Zig 混合编译 C），X 用 x cc --cflags，非目标 |
| — | `zig translate-c` | `-D[macro]=[value]` | 选项 | — | Zig 混合编译 C 源文件时的 C 宏定义；X 的 C 宏用 x cc -D 或 x build -D，非目标 |
| — | `zig translate-c` | `-dead_strip` | 选项 | — | Darwin/macOS 专属链接选项（-dead_strip），非 X 工具链目标 |
| — | `zig translate-c` | `-dead_strip_dylibs` | 选项 | — | Darwin/macOS 专属链接选项，非目标 |
| ✅ | `zig translate-c` | `-dynamic` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-F[dir]` | 选项 | — | Darwin framework 搜索目录，非目标 |
| ✅ | `zig translate-c` | `-fallow-shlib-undefined` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fallow-so-scripts` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fasync-unwind-tables` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fbuiltin` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fclang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标（x cc 已转发宿主 clang） |
| — | `zig translate-c` | `-fcompiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig translate-c` | `-fdata-sections` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fdll-export-fns` | 选项 | — | Windows DLL 导出标记，非目标 |
| — | `zig translate-c` | `-feach-lib-rpath` | 选项 | — | 逐动态库 rpath，非目标 |
| ✅ | `zig translate-c` | `-femit-asm[=path]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-femit-bin[=path]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-femit-docs[=path]` | 选项 | — | Zig 内建 HTML 文档产出，X 文档为 x doc，非目标 |
| — | `zig translate-c` | `-femit-h[=path]` | 选项 | — | Zig 生成 C 头文件（.h），X 不生成 C 头文件，非目标 |
| — | `zig translate-c` | `-femit-implib[=path]` | 选项 | — | Windows DLL 导入库生成，非目标 |
| — | `zig translate-c` | `-femit-llvm-bc[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig translate-c` | `-femit-llvm-ir[=path]` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| ✅ | `zig translate-c` | `-fentry` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fentry=[name]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-ferror-tracing` | 选项 | — | Zig 错误回溯插桩，非目标 |
| ✅ | `zig translate-c` | `-ffunction-sections` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-ffuzz` | 选项 | — | Zig fuzz 插桩，非目标 |
| ✅ | `zig translate-c` | `-fincremental` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-flibllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig translate-c` | `-flld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig translate-c` | `-fllvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig translate-c` | `-flto` | 选项 | — | Zig LLVM LTO 开关，非 X 工具链目标（X 后端为 C23） |
| ✅ | `zig translate-c` | `-fno-allow-shlib-undefined` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-allow-so-scripts` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-builtin` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fno-clang` | 选项 | — | 强制使用 Clang 作为 C 后端，非目标 |
| — | `zig translate-c` | `-fno-compiler-rt` | 选项 | — | compiler-rt 链接开关，非目标 |
| ✅ | `zig translate-c` | `-fno-data-sections` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fno-dll-export-fns` | 选项 | — | Windows DLL 导出标记开关，非目标 |
| — | `zig translate-c` | `-fno-each-lib-rpath` | 选项 | — | 逐动态库 rpath 开关，非目标 |
| ✅ | `zig translate-c` | `-fno-emit-asm` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-emit-bin` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fno-emit-docs` | 选项 | — | Zig 内建 HTML 文档产出开关，非目标 |
| — | `zig translate-c` | `-fno-emit-h` | 选项 | — | Zig 生成 C 头文件开关，非目标 |
| — | `zig translate-c` | `-fno-emit-implib` | 选项 | — | Windows DLL 导入库生成开关，非目标 |
| — | `zig translate-c` | `-fno-emit-llvm-bc` | 选项 | — | LLVM bitcode 产出开关，非目标 |
| — | `zig translate-c` | `-fno-emit-llvm-ir` | 选项 | — | LLVM IR 产出开关，非目标 |
| ✅ | `zig translate-c` | `-fno-entry` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fno-error-tracing` | 选项 | — | Zig 错误回溯插桩开关，非目标 |
| ✅ | `zig translate-c` | `-fno-function-sections` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fno-fuzz` | 选项 | — | Zig fuzz 插桩开关，非目标 |
| ✅ | `zig translate-c` | `-fno-incremental` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fno-libllvm` | 选项 | — | 直接使用 LLVM API 的后端开关，非目标 |
| — | `zig translate-c` | `-fno-lld` | 选项 | — | 强制使用 LLD 链接器，非目标 |
| — | `zig translate-c` | `-fno-llvm` | 选项 | — | Zig LLVM 后端专属选项；X 后端固定生成 C23 再交外部 C 编译器，不选择 LLVM 后端也不产出 LLVM IR/BC，非目标 |
| — | `zig translate-c` | `-fno-lto` | 选项 | — | Zig LLVM LTO 开关，非目标 |
| ✅ | `zig translate-c` | `-fno-omit-frame-pointer` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-PIC` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-PIE` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-reference-trace` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fno-sanitize-c` | 选项 | — | Zig C UB 检测插桩开关，非目标 |
| — | `zig translate-c` | `-fno-sanitize-thread` | 选项 | — | ThreadSanitizer 插桩开关，非目标 |
| ✅ | `zig translate-c` | `-fno-single-threaded` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-soname` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-stack-check` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-stack-protector` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fno-strip` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fno-ubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig translate-c` | `-fno-unwind-tables` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fno-valgrind` | 选项 | — | Valgrind 客户端请求插桩开关，非目标 |
| ✅ | `zig translate-c` | `-fomit-frame-pointer` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fopt-bisect-limit=[limit]` | 选项 | — | LLVM 优化 pass 二分限制，非目标 |
| — | `zig translate-c` | `-fpatchable-function-entry=[num]` | 选项 | — | LLVM 函数入口补丁 NOP，非目标 |
| ✅ | `zig translate-c` | `-fPIC` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fPIE` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-framework` | 选项 | — | Darwin framework 链接，非目标 |
| ✅ | `zig translate-c` | `-freference-trace[=num]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fsanitize-c[=mode]` | 选项 | — | Zig C UB 检测插桩，非目标 |
| — | `zig translate-c` | `-fsanitize-thread` | 选项 | — | ThreadSanitizer 插桩，非目标 |
| — | `zig translate-c` | `-fsingle-threaded` | 选项 | — | Zig 单线程假设，非目标 |
| ✅ | `zig translate-c` | `-fsoname[=name]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fstack-check` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-fstack-protector` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fstack-report` | 选项 | — | Zig 栈大小诊断报告，非目标 |
| ✅ | `zig translate-c` | `-fstrip` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fubsan-rt` | 选项 | — | ubsan 运行时链接开关，非目标 |
| ✅ | `zig translate-c` | `-funwind-tables` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-fvalgrind` | 选项 | — | Valgrind 客户端请求插桩，非目标 |
| ✅ | `zig translate-c` | `-h` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-headerpad` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| — | `zig translate-c` | `-headerpad_max_install_names` | 选项 | — | Darwin 加载命令头部填充，非目标 |
| ✅ | `zig translate-c` | `-I[dir]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-idirafter` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-install_name=[value]` | 选项 | — | Darwin dylib install name，非目标 |
| ✅ | `zig translate-c` | `-isystem` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-j<N>` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-L[d]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-l[lib]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-M[name][=src]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-mcmodel=[model]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-mcpu` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-mexec-model=[value]` | 选项 | — | WASI 执行模型，非目标 |
| ✅ | `zig translate-c` | `-mno-red-zone` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-mred-zone` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-municode` | 选项 | — | Windows 专属 wmain/wWinMain 入口选项，非目标 |
| ✅ | `zig translate-c` | `-needed-l[lib]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-needed_framework` | 选项 | — | Darwin needed framework，非目标 |
| — | `zig translate-c` | `-needed_library` | 选项 | — | Darwin needed library，非目标 |
| ✅ | `zig translate-c` | `-O` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-ObjC` | 选项 | — | Darwin Objective-C 静态库强制加载，非目标 |
| ✅ | `zig translate-c` | `-ofmt=[fmt]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-pagezero_size` | 选项 | — | Darwin __PAGEZERO 段大小，非目标 |
| — | `zig translate-c` | `-rcflags` | 选项 | — | Windows 资源编译选项，非目标 |
| — | `zig translate-c` | `-rcincludes=[type]` | 选项 | — | Windows 资源编译包含类型，非目标 |
| ✅ | `zig translate-c` | `-rdynamic` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-rpath` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-search_dylibs_first` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig translate-c` | `-search_dylibs_only` | 选项 | — | Darwin 动态库优先搜索规则，非目标 |
| — | `zig translate-c` | `-search_paths_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig translate-c` | `-search_paths_first_static` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig translate-c` | `-search_static_first` | 选项 | — | Darwin 库搜索规则，非目标 |
| — | `zig translate-c` | `-search_static_only` | 选项 | — | Darwin 库搜索规则，非目标 |
| ✅ | `zig translate-c` | `-static` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-T[script]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-target` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-weak-l[lib]` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| — | `zig translate-c` | `-weak_framework` | 选项 | — | Darwin weak framework 链接，非目标 |
| ✅ | `zig translate-c` | `-x` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
| ✅ | `zig translate-c` | `-z` | 选项 | `x zig translate-c` | 调整：x zig translate-c 校验参数后转发宿主 zig（保持原选项语义） |
