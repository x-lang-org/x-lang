# CLBG 基准测试集：X 与 C、Go、Zig、Rust 对照

本目录使用 **CLBG（The Computer Language Benchmarks Game）** 的基准项目、标准输入规模和测量流程，在 X 与 C、Go、Zig、Rust 单线程实现之间做对照。

## 基准项目与 CLBG 标准输入

| 基准 | 测试内容 | CLBG 标准输入 | 缩减输入（仅快速冒烟测试） |
| --- | --- | ---: | ---: |
| `binarytrees` | 递归建树/销毁与节点计数 | 21 | 16 |
| `fannkuchredux` | 排列翻转与 checksum | 12 | 10 |
| `fasta` | 伪随机序列生成与输出 | 25,000,000 | 1,000,000 |
| `mandelbrot` | 位图计算，输出二进制 PBM | 16,000 | 1,024 |
| `nbody` | 5 体引力模拟 | 50,000,000 | 1,000,000 |
| `spectralnorm` | 矩阵幂迭代求谱范数 | 5,500 | 500 |
| `knucleotide` | FASTA 的 `THREE` 序列 k-mer 哈希表计数与排序 | 25,000,000（输入 254,166,745 字节） | 100,000 |
| `pidigits` | 逐步 spigot 算法输出 π 的 N 位数字 | 10,000 | 1,000 |
| `regexredux` | FASTA 正则计数与 5 次正则替换 | 5,000,000（输入 50,833,411 字节） | 100,000 |
| `revcomp` | FASTA 反向互补（60 列输出） | 100,000,001（输入 1,016,666,756 字节） | 1,000,000 |

说明：

- 默认使用 CLBG 标准输入（与当前 CLBG 测量表格一致，例如 `binarytrees` 为 N=21）。
- `--sizes reduced` 只用于本地快速冒烟测试，**不是 CLBG 基准结果**。
- 十个项目全部纳入：`knucleotide`、`regexredux`、`revcomp` 从标准输入读取 FASTA 数据；`pidigits` 接收命令行 N 并打印前 N 位 π。`knucleotide`、`regexredux`、`revcomp` 的 stdin 文件分别由 C `fasta` 参考程序以 N=25,000,000、5,000,000、100,000,001 生成；标准文件内容、大小和 SHA-256 已固定在 runner 中，生成缓存到 `--input-dir`（默认在当前临时 build 目录下），需要约 1.3 GB 磁盘，**生成的大输入文件不进入仓库**。
- 官方 CLBG 的部分 C 实现使用 OpenMP、pthread、PCRE2、GMP 或多线程；本测试组的 C、Go、Zig、Rust、X 对照统一为单线程实现，全部为通用实现或各自语言标准库/自包含源码实现，不使用只覆盖基准模式的专用实现，也不使用任何第三方库或外部依赖。C `knucleotide` 在源码内实现通用开放寻址哈希表；C `regexredux` 内置通用正则引擎（字节码回溯，支持字面量/转义、字符类与范围/否定、`\d`/`\w`/`\s` 等简写、分组、分支、锚点与贪婪量词，不支持反向引用/前后瞻等扩展语法），C `pidigits` 内置完整的通用任意精度整数（base 10^9，含一般乘法和 Knuth D 长除法），`revcomp` 使用标准 C 缓冲读写；Zig `pidigits` 使用标准库 `std.math.big.int`，Zig `regexredux` 同样是通用字节码正则引擎。Go 使用标准库 `regexp`、`math/big` 与 `map`；Rust 的 `regexredux` 使用源码内的通用正则引擎 `Rust/regex_engine.rs`，`pidigits` 使用源码内的通用任意精度整数 `Rust/bigint.rs`，其余 Rust 实现只使用标准库。
- X 语言尚未内建的通用能力以 **X 标准库源码**（仓库 `stdlib/regex.x`、`stdlib/bigint.x`）实现，`regexredux` 使用 `import regex`，`pidigits` 使用 `import bigint`：`regex.x` 是通用贪婪正则表达式引擎（分组、分支、字符类、锚点与量词），`bigint.x` 是完整的有符号任意精度整数（含一般乘法与 Knuth D 除法）；没有在运行时或编译器中为基准添加专用快捷函数或模式分支。

## 目录结构

```text
benchmarks/clbg/
  run.py                构建、校验与 CLBG 测量 runner（仅使用 Python 标准库）
  X/                    X 语言实现（10 个基准）
  C/                    C 单线程参考/对照实现（10 个基准，无外部头文件）
  Go/                   单线程 Go 实现（仅标准库，10 个基准）
  Zig/                  单线程 Zig 实现（Zig 0.17 标准库，10 个基准）
  Rust/                 单线程 Rust 实现（10 个基准）
  Rust/regex_engine.rs  Rust regexredux 使用的自包含通用正则引擎
  Rust/bigint.rs        Rust pidigits 使用的自包含通用任意精度整数
```

仓库根目录另有 `stdlib/`：X 标准库源码模块（`regex.x`、`bigint.x` 与说明 `README.md`），由编译器 `import` 机制载入。

- 原有 6 个 `C/` 实现为 CLBG 官方 `gcc-#` 单线程实现的原始代码；`C/mandelbrot.c` 仅在 Windows 下增加了 `_setmode(stdout, _O_BINARY)`，避免 CRT 文本模式把 PBM 二进制载荷中的 `0x0A` 扩成 `0x0D 0x0A`；`C/fasta.c` 同样在 Windows 下将 stdout 设为二进制模式，保证生成的 FASTA 标准输入使用 LF 换行并与官方文件字节一致。新增的 4 个 C 控制实现遵循 `--sizes`/CLBG 标准输入和输出格式，全部单线程、自包含；其中 `regexredux` 与 `pidigits` 内置完整通用正则/大整数实现。
- `Go/`、`Zig/`、`Rust/` 均为单线程实现，避免与 X 当前的单线程执行模型进行多核不公平比较；五语言所有基准均不引入第三方依赖：Go 使用标准库，Zig 的通用正则引擎为自包含实现且大整数使用标准库，Rust 的通用正则引擎和大整数实现位于 `Rust/regex_engine.rs`、`Rust/bigint.rs`，C 的哈希表/正则/大整数均在源码内实现。
- X 运行时在 Windows 上把标准输出切换为二进制模式，因此文本基准输出 LF，Mandelbrot 输出合法 PBM。
- 新增 4 个基准在标准大小的输出形式：`knucleotide` 为 259 字节文本，`regexredux` 为 298 字节文本，`pidigits` N=10000 为 16,893 字节文本，`revcomp` 为 1,016,666,756 字节 FASTA 文本。

## CLBG 测量方法

`run.py` 按 CLBG 官方说明（<https://benchmarksgame-team.pages.debian.net/benchmarksgame/how-programs-are-measured.html>）的流程实现：

1. **编译（make time）**：构建每个实现并记录编译耗时（秒）。
2. **验证运行**：以标准输入运行程序，stdout 重定向到文件，与期望输出比较；第 1 次运行的耗时也计入测量。
   - 标准输入下，runner 内置了全部 10 个基准的期望输出 SHA-256 与规范化字节数（其中来自官方样例/页面的输出已逐行核对，`revcomp` 为同一算法在官方标准输入上的确定输出），先校验 C 参考输出本身，再用它校验其他语言。
   - 文本基准将 `\r\n` 规范化为 `\n` 后比较 SHA-256 与字节数；`mandelbrot` 的 PBM 头部两行规范化换行，像素载荷按原始字节比较。
3. **后续计时运行**：若验证运行在 cutoff 内完成，再运行 11 次（共 12 次），stdout 重定向到空设备（Windows `NUL`，Unix `/dev/null`）。
4. **报告指标**（对应 CLBG 表格的 `secs`、`cpu secs`、`mem`、`gz` 以及编译 `make`）：
   - `secs` / `Lowest elapsed`：全部 12 次测量中的最低墙钟耗时（CLBG 的主要指标）；
   - `cpu secs` / `CPU mean ±95% CI`：排除首次验证运行后的 11 次测量的 CPU 时间（user+sys）均值与 95% t 分布置信区间；若 cutoff 外只有单次测量，则报告该次 CPU；
   - `mem` / `Peak RSS`：所有运行中的最高峰值常驻内存；
   - `gz`：按 CLBG 定义，去掉源码注释并折叠重复空白后，用最高压缩级别 gzip（level 9）压缩得到的源码字节数；runner 统计每个基准自身的实现源码（Rust 的 `regex_engine.rs`/`bigint.rs` 同目录模块计入；X `import` 的语言标准库与 Go/Zig 标准库不计入）；
   - `Make`：编译每个实现的耗时（秒），也记录在 JSON 与汇总表中。
5. **Cutoff 规则**：验证运行耗时超过 `--cutoff`（默认 600 秒，CLBG 通常为 5 或 10 分钟）时，按 CLBG 规则只保留这一次测量，不再重复运行。单进程硬超时默认 1 小时（`--timeout 3600`，`0` 表示不限制）。

与本机环境有关的差异（无法由纯 Python runner 在 Windows 上复现）需要说明：

- 官方 CLBG 使用 BenchExec 在隔离、无其他负载的 Linux 主机上测量，并在程序之间清理文件系统缓存和 swap、变化 UNIX 环境大小；本 runner 在当前普通 Windows 主机顺序运行所有程序，不执行这些主机级隔离/清理操作。
- Windows 的进程 CPU 时间由 `GetProcessTimes` 读取，计时分辨率为系统时钟粒度（约 15.6 ms）；短时间基准的 CPU 统计会出现该粒度的量化。峰值内存由 `GetProcessMemoryInfo` 读取。Unix 下使用 `os.wait4` 的 `rusage`。
- CLBG 官方还会检查多线程利用率等指标；本测试组全部为单线程实现，未报告线程利用率。
- 编译命令：X 通过自带编译器（OCaml 5.5.2 前端 → XIR → C23，默认 `zig cc -O3 -ffp-contract=off`），C 为 `-O3 -std=c23 -ffp-contract=off`，Go 为 `go build`，Rust 为 `rustc -O`，Zig 为 `zig build-exe -O ReleaseFast`。这些命令和 make time 会记录在输出 JSON 与汇总表中。

## 环境

本地已验证工具链（Windows 11, amd64）：

- X 编译器：`x 0.1.0 (frontend OCaml 5.5.2)`，位于 `compiler/_build/default/bin/x.exe`（Unix 下为 `.../x`）
- C 编译器：`zig cc`（zig 0.17.1；runner 也会自动探测 `cc`/`gcc`/`clang` 或使用环境变量 `CC`）
- Go：`go1.27.5 windows/amd64`
- Zig：`0.17.1`
- Rust：`rustc 1.99.1`（所有基准均直接以 `rustc -O` 编译，不需要 `cargo` 或任何外部 crate）
- Python：3.14（仅使用标准库）

先用 dune 构建 X 编译器（需要 OCaml 5.5.2）：

```bash
cd compiler
dune build
cd ..
```

如果 X 编译器不在默认位置，可用 `--compiler <path>` 或环境变量 `X_BIN` 指定。所有语言都在系统临时目录中构建和运行，不会把可执行文件、Go 缓存、Zig 缓存或 C 对象文件写入仓库。

## 运行

在仓库根目录执行：

```bash
# 完整的 CLBG 流程（标准输入；1 次验证 + 11 次重定向到空设备）
python benchmarks/clbg/run.py

# 只做标准输入的验证运行（每种语言/基准运行 1 次）
python benchmarks/clbg/run.py --validate-only

# 快速冒烟测试（缩减输入；不是 CLBG 结果）
python benchmarks/clbg/run.py --sizes reduced --runs 3

# 只测 X 和 C
python benchmarks/clbg/run.py --languages X,C

# 输出 JSON 结果到指定文件
python benchmarks/clbg/run.py --json /tmp/clbg-results.json
```

常用参数：`--languages C,Go,Zig,Rust,X`、`--benchmarks binarytrees,fannkuchredux,...,knucleotide,pidigits,regexredux,revcomp`、`--sizes standard|reduced`（默认 `standard`）、`--runs N`（默认 12，包含第 1 次验证运行）、`--cutoff 秒`（默认 600）、`--timeout 秒`（默认 3600）、`--size BENCH=N`、`--validate-only`、`--keep-build`、`--build-dir DIR`、`--input-dir DIR`。

生成/复用标准输入示例（把约 1.3 GB 的缓存放在仓库之外的持久目录）：

```bash
python benchmarks/clbg/run.py --input-dir C:/Users/ixion/workspace/tmp/clbg-inputs --validate-only
```

完整标准流程耗时提示：十项标准输入中，X 单次验证运行合计约 3.5 分钟量级（2026-12-23 实测：`knucleotide` 51.7 秒、`fannkuchredux` 45.4 秒、`pidigits` 26.8 秒、`binarytrees` 24.1 秒、`revcomp` 21.3 秒、`mandelbrot` 13.6 秒、`regexredux` 7.8 秒、`fasta` 5.8 秒、`nbody` 4.2 秒、`spectralnorm` 4.1 秒），五语言 × 十项的单次验证约 10 分钟量级，而 CLBG 默认要求每个程序进行 12 次测量，因此整套默认运行（5 种语言 × 10 基准 × 12 次）耗时很长。2026-12-23 按基准分批实测：X 单语言 10 项完整 12 次流程耗时约 44 分钟（10:53:06–11:37:31 UTC），C+Zig 两对照 10 项完整 12 次流程约 39 分钟（11:38:44–12:17:48 UTC）。建议先用 `--validate-only` 校验输出，或在后台运行完整测试。任意构建失败、校验不一致、超时或运行错误都会让 runner 返回非零退出码，并在校验失败时中止计时。

## 验证状态与当前结果

- **标准输入验证（5 种语言 × 10 个基准，全部通过）**：50 个“语言 × 基准”组合均通过验证，各语言输出与 runner 内置的官方期望输出哈希一致。新增 4 项标准输出的规范化字节数与 SHA-256（五语言一致）：`knucleotide` 259 字节 / `f8c042fe…`、`pidigits` 16,893 字节 / `bdfa7b6c…`、`regexredux` 298 字节 / `a37e6da1…`、`revcomp` 1,016,666,756 字节 / `015394eb…`。下表为单次验证运行（stdout 写文件）的墙钟耗时，来自不同批次的测量，仅供量级参考：

| 基准 | 标准 N | C (s) | Go (s) | Zig (s) | Rust (s) | X (s) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| binarytrees | 21 | 19.291 | 9.028 | 9.885 | 21.943 | 22.919 |
| fannkuchredux | 12 | 25.591 | 25.007 | 23.347 | 26.898 | 50.673 |
| fasta | 25,000,000 | 3.084 | 3.225 | 2.559 | 2.612 | 5.570 |
| mandelbrot | 16,000 | 13.852 | 14.088 | 12.342 | 12.232 | 12.922 |
| nbody | 50,000,000 | 2.369 | 2.686 | 1.575 | 1.910 | 4.065 |
| spectralnorm | 5,500 | 1.246 | 1.547 | 1.301 | 1.354 | 1.426 |
| knucleotide | 25,000,000 | 8.945 | 8.121 | 4.365 | 7.877 | 46.426 |
| pidigits | 10,000 | 7.050 | 1.345 | 2.648 | 12.110 | 41.032 |
| regexredux | 5,000,000 | 5.356 | 23.290 | 8.907 | 10.083 | 28.371 |
| revcomp | 100,000,001 | 2.369 | 1.352 | 1.095 | 1.586 | 17.647 |

其中前 6 项的 C、Go、Zig、Rust 数据来自标准输入对照验证批次，X 数据来自 X 标准输入验证批次；后 4 项中 Go/Zig/X 数据来自 C/Zig/X 通用实现批次，C/Rust 数据来自零第三方依赖改造后的标准输入验证批次（各批次五语言输出全部通过，耗时均以 stdout 写文件方式测得）。以上验证批次的 JSON 同时记录了编译耗时、验证运行的 CPU 时间与峰值内存以及源码 gz 字节数。

- **源码 gz 指标（字节，去注释/重复空白后 gzip level 9）**：

| 基准 | C | Go | Zig | Rust | X |
| --- | ---: | ---: | ---: | ---: | ---: |
| binarytrees | 612 | 473 | 805 | 475 | 431 |
| fannkuchredux | 472 | 477 | 782 | 511 | 473 |
| fasta | 1,199 | 1,031 | 1,304 | 1,231 | 1,059 |
| mandelbrot | 453 | 465 | 644 | 475 | 386 |
| nbody | 1,100 | 1,125 | 1,343 | 1,169 | 1,110 |
| spectralnorm | 366 | 411 | 637 | 397 | 408 |
| knucleotide | 2,172 | 1,012 | 1,409 | 1,210 | 1,187 |
| pidigits | 2,818 | 557 | 893 | 3,500 | 572 |
| regexredux | 5,255 | 540 | 4,549 | 4,425 | 392 |
| revcomp | 904 | 546 | 738 | 689 | 526 |

其中 C、Zig 的 `regexredux`/`pidigits` 和 Rust 的 `regex_engine.rs`/`bigint.rs` 源码计入对应基准的 gz；X 的通用正则与大整数位于语言标准库 `stdlib/`，不计入单个基准源码大小。

- **标准输入完整 CLBG 12 次测量结果（2026-12-23，X 与 C、Zig 对照）**：在 Windows 11 / AMD Ryzen 5 7500F（6 核 12 线程）主机上，按基准分批后台运行 `python -I benchmarks/clbg/run.py --languages X --benchmarks <bench> --runs 12 --input-dir C:/Users/ixion/workspace/tmp/clbg-inputs`，以及 `--languages C,Zig` 的对应批次。每条记录均完成 1 次输出到文件的验证运行 + 11 次输出到 `NUL` 的计时运行，共 12 次；全部 30 条“语言 × 基准”记录验证通过且均未触发 600 s cutoff。Go 与 Rust 的完整标准输入 12 次流程本次未运行（仅有前述标准输入单次验证数据）。原始 JSON、日志与解析脚本位于仓库外 `C:/Users/ixion/workspace/tmp/clbg_stage0/`（`x_<bench>_standard12.json`、`controls_<bench>_standard12.json`、`host_load.log`、`aggregate.py`）。

| 基准 | N | 语言 | Lowest elapsed (s) | CPU mean ±95% CI (s) | Peak RSS (MiB) | gz (bytes) | Make (s) | 测量次数 | 运行日期 |
| --- | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| binarytrees | 21 | C | 21.696 | 27.178 ± 2.688 | 262.1 | 612 | 0.46 | 12 | 2026-12-23 |
| binarytrees | 21 | Zig | 7.955 | 9.798 ± 0.695 | 131.9 | 805 | 8.50 | 12 | 2026-12-23 |
| binarytrees | 21 | X | 20.915 | 21.470 ± 0.463 | 723.2 | 431 | 1.00 | 12 | 2026-12-23 |
| fannkuchredux | 12 | C | 25.376 | 26.246 ± 0.600 | 4.9 | 472 | 0.14 | 12 | 2026-12-23 |
| fannkuchredux | 12 | Zig | 24.074 | 25.256 ± 0.965 | 3.9 | 782 | 8.87 | 12 | 2026-12-23 |
| fannkuchredux | 12 | X | 44.872 | 45.472 ± 0.594 | 4.8 | 473 | 1.18 | 12 | 2026-12-23 |
| fasta | 25,000,000 | C | 3.221 | 3.909 ± 0.032 | 4.9 | 1199 | 0.12 | 12 | 2026-12-23 |
| fasta | 25,000,000 | Zig | 2.407 | 2.413 ± 0.018 | 4.0 | 1304 | 9.34 | 12 | 2026-12-23 |
| fasta | 25,000,000 | X | 5.578 | 5.871 ± 0.132 | 24.1 | 1059 | 1.31 | 12 | 2026-12-23 |
| mandelbrot | 16,000 | C | 13.790 | 22.855 ± 0.126 | 4.9 | 453 | 0.14 | 12 | 2026-12-23 |
| mandelbrot | 16,000 | Zig | 13.007 | 12.952 ± 0.120 | 3.9 | 644 | 9.43 | 12 | 2026-12-23 |
| mandelbrot | 16,000 | X | 13.732 | 14.071 ± 0.165 | 67.6 | 386 | 1.24 | 12 | 2026-12-23 |
| nbody | 50,000,000 | C | 2.519 | 2.486 ± 0.031 | 4.9 | 1100 | 0.13 | 12 | 2026-12-23 |
| nbody | 50,000,000 | Zig | 1.741 | 1.702 ± 0.024 | 3.9 | 1343 | 9.07 | 12 | 2026-12-23 |
| nbody | 50,000,000 | X | 4.482 | 4.486 ± 0.033 | 4.8 | 1110 | 1.28 | 12 | 2026-12-23 |
| spectralnorm | 5,500 | C | 1.252 | 1.254 ± 0.024 | 5.0 | 366 | 0.16 | 12 | 2026-12-23 |
| spectralnorm | 5,500 | Zig | 1.261 | 1.261 ± 0.021 | 4.0 | 637 | 10.41 | 12 | 2026-12-23 |
| spectralnorm | 5,500 | X | 3.860 | 4.097 ± 0.146 | 4.9 | 408 | 1.21 | 12 | 2026-12-23 |
| knucleotide | 25,000,000 | C | 8.946 | 9.213 ± 0.211 | 1253.6 | 2172 | 0.12 | 12 | 2026-12-23 |
| knucleotide | 25,000,000 | Zig | 4.223 | 4.435 ± 0.340 | 177.0 | 1409 | 10.64 | 12 | 2026-12-23 |
| knucleotide | 25,000,000 | X | 51.968 | 57.531 ± 3.631 | 503.4 | 1187 | 1.46 | 12 | 2026-12-23 |
| pidigits | 10,000 | C | 6.874 | 6.895 ± 0.038 | 5.4 | 2818 | 0.12 | 12 | 2026-12-23 |
| pidigits | 10,000 | Zig | 2.697 | 2.727 ± 0.029 | 5.2 | 893 | 7.76 | 12 | 2026-12-23 |
| pidigits | 10,000 | X | 27.013 | 27.445 ± 0.806 | 21.4 | 572 | 1.83 | 12 | 2026-12-23 |
| regexredux | 5,000,000 | C | 4.892 | 4.920 ± 0.029 | 184.6 | 5255 | 0.12 | 12 | 2026-12-23 |
| regexredux | 5,000,000 | Zig | 5.248 | 5.317 ± 0.101 | 197.0 | 4549 | 7.35 | 12 | 2026-12-23 |
| regexredux | 5,000,000 | X | 7.718 | 7.797 ± 0.116 | 358.6 | 392 | 2.58 | 12 | 2026-12-23 |
| revcomp | 100,000,001 | C | 1.877 | 1.884 ± 0.025 | 518.4 | 904 | 0.11 | 12 | 2026-12-23 |
| revcomp | 100,000,001 | Zig | 0.809 | 0.814 ± 0.006 | 708.3 | 738 | 6.88 | 12 | 2026-12-23 |
| revcomp | 100,000,001 | X | 22.289 | 27.774 ± 3.897 | 3017.2 | 526 | 1.30 | 12 | 2026-12-23 |

X 相对 C/Zig 中最快者（按 Lowest elapsed）的比值：`mandelbrot` 1.06x、`regexredux` 1.58x、`fannkuchredux` 1.86x、`fasta` 2.32x、`nbody` 2.57x、`binarytrees` 2.63x、`spectralnorm` 3.08x、`pidigits` 10.01x、`knucleotide` 12.31x、`revcomp` 27.56x。`mandelbrot` 的 C 数据受前快后慢影响明显（首次验证运行 13.790 s，后续 11 次约 22.5–23.7 s，CPU mean 22.855 s），而 Zig/X 全部 12 次稳定在 13–14.6 s 区间。

宿主负载与测量限制（如实记录）：

- 测量期间主机并非空闲：约每 30 秒采样一次整机 CPU 使用率（`host_load.log` 共 160 次），中位数 41.1%、均值 47.6%、最大 100%；45 次 ≥50%、18 次 ≥99%。X 批次（10:53–11:37 UTC）采样中位数 37.8%、最大 100%；C/Zig 对照批次（11:38–12:17 UTC）中位数 47.5%、最大 100%。同机存在 ToDesk、MsMpEng、System、dwm 及其他进程负载。因此本表不满足官方 CLBG 的隔离空闲主机条件，数值存在明显噪声与尾部异常：例如 C `binarytrees` 单次最高 71.988 s、Zig `fannkuchredux` 单次最高 52.085 s、X `knucleotide` 单次 53.2–69.6 s、X `revcomp` 后段升至 30.7–38.6 s（`Lowest elapsed` 均取 12 次中的最小值，CPU 均值按 CLBG 口径排除首次验证运行）。
- 逐基准命令与每轮耗时见 `C:/Users/ixion/workspace/tmp/clbg_stage0/` 下的 `x_<bench>_standard12.log`、`controls_<bench>_standard12.log` 和同目录 JSON；X 完整 12 次流程耗时约 44 分钟，C+Zig 对照完整 12 次流程约 39 分钟。
- 仅 X、C、Zig 执行了完整的标准输入 12 次流程；Go、Rust 尚未执行完整标准输入 12 次测量（Go/Rust 仅有上方验证表的单次验证数据）。缩减输入表仅用于快速趋势参考，不是 CLBG 结果。

- **缩减输入五语言完整流程（`--sizes reduced --runs 3`，5 种语言 × 10 个基准全部通过）**：验证输出一致，并完成每种程序 3 次运行（1 次验证 + 2 次空设备）与指标汇总；仅作 runner 自检与快速趋势参考，不是 CLBG 正式结果：

| 基准 | N | C (s) | Go (s) | Zig (s) | Rust (s) | X (s) | X / 最快对照 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| binarytrees | 16 | 0.468 | 0.231 | 0.190 | 0.592 | 0.472 | 2.49x |
| fannkuchredux | 10 | 0.176 | 0.173 | 0.152 | 0.173 | 0.323 | 2.13x |
| fasta | 1,000,000 | 0.153 | 0.134 | 0.099 | 0.101 | 0.190 | 1.91x |
| mandelbrot | 1,024 | 0.097 | 0.065 | 0.056 | 0.057 | 0.058 | 1.03x |
| nbody | 1,000,000 | 0.052 | 0.069 | 0.040 | 0.045 | 0.100 | 2.48x |
| spectralnorm | 500 | 0.016 | 0.021 | 0.014 | 0.017 | 0.019 | 1.40x |
| knucleotide | 100,000 | 0.040 | 0.062 | 0.033 | 0.062 | 0.231 | 6.96x |
| pidigits | 1,000 | 0.064 | 0.024 | 0.021 | 0.103 | 0.643 | 30.85x |
| regexredux | 100,000 | 0.135 | 0.530 | 0.163 | 0.193 | 0.601 | 4.45x |
| revcomp | 1,000,000 | 0.038 | 0.032 | 0.016 | 0.027 | 0.274 | 16.78x |

- **结论与限制**：十项 CLBG 基准均已在 X 与四个对照语言（每语言单线程实现）完成标准输入验证；所有基准实现、X 编译器以及 X 标准库均为通用实现，且没有任何第三方依赖：C 的哈希表/正则/大整数、Zig 的通用正则引擎和 Rust 的 `Rust/regex_engine.rs`/`Rust/bigint.rs`（Zig 大整数使用标准库 `std.math.big.int`）均在仓库源码内实现，X 的 `regexredux` 与 `pidigits` 分别依赖 X 标准库源码 `stdlib/regex.x`、`stdlib/bigint.x`，编译器与运行时中不包含基准专用捷径或专用函数。除基准用例外，C/Zig/X/Rust 的通用正则引擎还对照 Python `re` 验证了通用模式，通用大整数对照 Python 验证了随机多位数运算。2026-12-23 已在标准输入上完成 X 单语言全部 10 项的完整 CLBG 12 次测量流程，以及 C、Zig 两个对照语言全部 10 项的完整 12 次流程（共 30 条记录，全部验证通过、未触发 cutoff），正式结果见上表；Go、Rust 的完整标准输入 12 次流程尚未运行（仅有验证运行数据），且本次测量在非空闲 Windows 主机上进行、未做 CLBG 官方的缓存清理/隔离，存在宿主负载噪声，后续如需更可靠的对照可在空闲主机上补测 Go、Rust 并复测。
