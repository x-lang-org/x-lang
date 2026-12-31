# Ichor Telemetry 零作弊基准与正确性测试集（X / C 对等移植）

本目录把 [https://ichorlang.org/#telemetry](https://ichorlang.org/#telemetry) 展示的
Ichor Telemetry 基准测试（上游仓库：[github.com/yetone/ichor](https://github.com/yetone/ichor)）
逐项、按原算法与原参数规模忠实移植为 **纯 X** 与 **C** 两套等价实现，并提供自包含、
可复现、带 stdout 逐字节校验和与峰值 RSS 的测量驱动。

- 上游来源（只读核对）：`yetone/ichor` 仓库 `bench/` 目录，审计时上游提交
  `c538c50f36e7a04204fe3200613d7ecc784ebb51`（v0.12.0）。
  核对文件：`bench/results_strict.json`、`bench/results_3way.json`、
  `bench/run_strict_bench.ichor`、`bench/run_3way_bench.ichor`、
  `bench/codegen/*.ichor`、`bench/std_ichor/*.ichor`、`docs/VS_GRACE.md`、
  以及官网源码 `site/app.ichor` 的 `mount_benchmarks`（`#telemetry` 区块）。
- 上游 Telemetry 页面完整测试项 = **Track A 纯标量/代码生成 9 项**（`bench/codegen/`）
  + **Track B 标准库 9 项**（`bench/std_ichor/`），共 **18 项**；`results_strict.json`
  的 6 项 Track A 与 `results_3way.json` 的 5 项 Track 1 均为这 9 项代码生成基准的子集/别名
  （`tail_lcg` 即 `bench/codegen/tailcall.ichor`，`quicksort_2m` 即 `bench/codegen/quicksort.ichor`）。
  页面上的 "Minimal ELF64 240 B" 与 "Cold Builds" 属于编译器产物体积/编译耗时指标，
  不是运行期算法负载，未作为独立算力测试项移植；`minimal elf` 构建能力沿用上游说明。

## 1. 完整测试项清单（18/18）

| # | 名称 (`--only` 名) | Track | 上游源码 | 算法与参数规模 | 期望 stdout（上游校验和） |
|---:|---|---|---|---|---|
| 1 | `collatz` | A | `bench/codegen/collatz.ichor` | 1..1,000,000 的 Collatz 总步数（纯整数循环） | `131434424` |
| 2 | `mandelbrot` | A | `bench/codegen/mandelbrot.ichor` | 2000×2000，max_iter=200，IEEE-754 f64 | `329048732` |
| 3 | `nbody` | A | `bench/codegen/nbody.ichor` | 5-body 辛欧拉太阳系，5,000,000 步 f64（`sqrt`） | `-33815829` |
| 4 | `spectral_norm` | A | `bench/codegen/spectral_norm.ichor` | Benchmarks Game spectral-norm，N=2000，10 次迭代 | `1274224152` |
| 5 | `quicksort_2m` | A | `bench/codegen/quicksort.ichor` | 用户级 Hoare 原地快排，2,000,000 个 LCG `i64` | `529663518` |
| 6 | `sum_proved` | A | `bench/codegen/sum_proved.ichor` | 100,000,000 个 `(i*13+7)&255` 填充并求和 | `12750000000` |
| 7 | `tail_lcg` | A | `bench/codegen/tailcall.ichor` | 50,000,000 次 LCG `acc=(acc*1103515245+12345)&2147483647` | `1042931114` |
| 8 | `vec_sum` | A | `bench/codegen/vec_sum.ichor` | 1,000,000 元素 `(i*17+3)%997`，500 轮全量求和 | `248998078500` |
| 9 | `sieve_50m` | A | `bench/codegen/sieve_50m.ichor` | Eratosthenes 筛至 50,000,000（1 字节缓冲），输出 `count ^ sum` | `72619546875435` |
| 10 | `base64` | B | `bench/std_ichor/base64.ichor` | 32 MiB 缓冲（`(i*13+5)&255` 每 4096 字节置位），标准 Base64 编码→解码→采样求和 | `33595392` |
| 11 | `churn` | B | `bench/std_ichor/churn.ichor` | 500 轮 × 1,000,000 向量填充 `(i*17+r)%997` 并求和（4 GB 分配总量） | `248999187750` |
| 12 | `crc32c` | B | `bench/std_ichor/crc32c.ichor` | 100 MB 缓冲（`(i*19+7)&255` 每 4096 字节置位），CRC-32C（Castagnoli 0x82F63B78） | `2380675165` |
| 13 | `heap` | B | `bench/std_ichor/heap.ichor` | 1,000,000 次 LCG 入堆 + 1,000,000 次弹出（降序校验 + 31 乘校验和） | `1701327552` |
| 14 | `json` | B | `bench/std_ichor/json.ichor` | 解析 100,000 条 RFC 8259 记录 payload，输出顶层数组长度 | `100000` |
| 15 | `json_strict` | B | `bench/std_ichor/json_strict.ichor` | 同一 payload 全字段解析并累加每条记录的 `score` 字段 | `499950000` |
| 16 | `mapint` | B | `bench/std_ichor/mapint.ichor` | 1M 插入 + 1M 查询 + 500k 删除（key=`(i*2654435761)&2147483647`），输出 `acc+len` | `1500006000000` |
| 17 | `sha256` | B | `bench/std_ichor/sha256.ichor` | 64 MiB 缓冲（`(i*31+17)&255` 每 4096 字节置位），SHA-256 十六进制摘要 | `c46af5afefd58e2679edfeb6c3823706b8796e6494d8c9c76d3d8dfdde43fc11` |
| 18 | `sort` | B | `bench/std_ichor/sort.ichor` | 2,000,000 个 LCG `i64`（种子 42）升序排序（11-bit 3 趟 LSD 基数排序）并校验/求和 | `529663518` |

所有期望值均与上游 `bench/results_strict.json` 和 `bench/results_3way.json` 的
`checksum` 字段完全一致。

## 2. 算法对等声明（零作弊）

- **Track A（9 项）**：`X/` 与 `C/` 逐行对应上游 `bench/codegen/*.ichor`（及
  `run_strict_bench.ichor` 内嵌 C 参考实现）的算法、常量和规模，未使用任何预计算、
  查表捷径、算法降阶或输入特化。`nbody`/`spectral_norm`/`mandelbrot` 保持 IEEE-754
  `f64` 运算顺序；C 使用 `-ffp-contract=off` 禁止 FMA 收缩，X 由 LLVM 从 XIR 直接
  生成严格 `fmul/fadd`。`tail_lcg` 在上游是 `become` 尾调用链，X 以等价的
  `while` 迭代循环实现同样的 50,000,000 次 LCG 递推（C 参考本身也是循环）。
- **Track B（9 项）**：上游只提供 Ichor 标准库实现与期望校验和，没有内嵌 C 参考；
  本目录为每一项编写了与上游标准库语义/算法对等的 C 参考实现，并让 X 采用与 C
  **完全同构的纯 X 算法**（X 与 C 的输出逐字节一致）：
  - `crc32c`：标准 CRC-32C（反射多项式 `0x82F63B78`，初值/终值异或 `0xFFFFFFFF`），
    C/X 同为 256 项查表法；100 MB 缓冲模式与上游相同。
  - `sha256`：FIPS 180-4 标准标量 SHA-256（与上游 ARMv8 硬件指令实现结果等价）。
  - `base64`：RFC 4648 标准字母表（`+/`、`=` 填充）编码与解码，解码后校验长度。
  - `sort`：稳定 LSD 基数排序，11-bit 数字（2048 桶）3 趟覆盖 31-bit 值，
    对应上游 "11-bit L1-hot 3-pass Adaptive Radix Sort"。
  - `heap`：二叉最大堆的 push/pop，弹出序列为降序，校验和算法与上游一致。
  - `mapint`：开放寻址线性探测哈希表（2^21 槽、key+1 存储、-1 墓碑），
    与上游 SwissTable 语义（插入/查询/删除/len）等价，校验和只依赖查询结果与最终长度。
  - `churn`、`vec_sum`、`sum_proved`：X 的 `[integer]` 列表对应上游
    `Vec[i64]`（XVal 为 8 字节，内存布局与 C 的 `int64_t[]` 同阶）；`sieve_50m`、
    `base64`、`crc32c`、`sha256` 使用 X `Bytes` 对应上游 `Bytes`（1 字节缓冲）。
  - `json` / `json_strict`：C 与 X 共用一个完整的流式递归下降 JSON 校验/解析器
    （支持全部 JSON 值类型、转义、`\uXXXX`、数字语法与嵌套结构；`score` 字段名按
    解码后字节精确比较，非 payload 特化），解析全程校验语法并在解析每个顶层对象时
    累加 `score`；`json` 输出顶层元素个数，`json_strict` 输出 `score` 总和，等价于
    上游 "先解析为文档再取 len / 查询 score"。payload 由 `run.py` 按上游
    `ensure_json_payload()` 逐字节生成（100,000 条，见下）。
- **X 侧纯 X 声明**：`X/*.x` 只使用 X 语言与标准库（`bytes`、`filesystem`、`os`、
  `math` 等），不使用内联汇编、硬件 intrinsic、`_runtime_*` 原生内置或外部 C 代码。
- **C 侧**：`C/*.c` 只使用标准 C 库（`math.h` 的 `sqrt`、`stdio`/`stdlib`/`stdint`）；
  Windows 下仅额外调用 `_setmode(_fileno(stdout), _O_BINARY)` 使 stdout 为 LF，
  保证与 X 逐字节可比。

## 3. 运行方法

要求 PATH 中包含 opam x552/bin、opam cygwin root/bin、LLVM/bin 与 `zig`
（用于 C 参考的 `zig cc`）；X 编译器为 Stage 1 自举编译器（可由 Stage 0 构建）：

```sh
export PATH="$LOCALAPPDATA/opam/x552/bin:$LOCALAPPDATA/opam/.cygwin/root/bin:/c/Program Files/LLVM/bin:$PATH"
dune build --root compiler
# 临时 stage1 编译器（Stage 0 零 C native 构建）
X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe build --native \
    compiler/stage1/src/stage1_main.x -o /tmp/stage1.exe
python -I benchmarks/ichor_telemetry/run.py \
    --compiler /tmp/stage1.exe --languages X,C --runs 7
```

`run.py` 参数：

- `--compiler PATH`：X compiler 可执行文件（必需）。
- `--languages X,C`：语言子集（默认 `X,C`；可写 `X` 或 `C`）。
- `--runs N`：计时轮数（默认 7，与上游 strict 基准一致；奇数 `N` 的 ABBA 顺序在
  第 0/2/4… 轮为 X→C，第 1/3/5… 轮为 C→X）。
- `--quick`：烟测模式（0 次预热 + 1 轮计时，仍跑全部 18 项、不缩小参数规模）。
- `--json [PATH]`：不带 PATH 或 `-` 时向 stdout 输出 JSON 报告；带文件路径时写入
  JSON 并仍打印人类可读表格。
- `--only a,b`（可选调试用）：仅运行指定项；`--keep-work` 保留临时目录。
- `--build-timeout`/`--run-timeout`：单次构建/运行超时秒数（默认 900）。

隔离与零 C 保证（`run.py` 自动完成）：

- 每次调用创建独立临时目录，`X_STDLIB=<repo>/stdlib`，`X_CACHE=<tmp>/xcache`，
  `X_CC=disabled_no_c_allowed`，`ZIG_GLOBAL_CACHE_DIR`/`ZIG_LOCAL_CACHE_DIR` 指向
  `<tmp>/zig-cache`，`ICHOR_TELEMETRY_PAYLOAD` 指向 `<tmp>/payload.json`。
- X 编译：`<compiler> build --release X/<name>.x -o bin/X_<name>[.exe]`
  （`--release` 走零 C 的 LLVM IR 后端；`X_CC=disabled_no_c_allowed` 使任何回退到
  C 后端的路径立即失败）。
- C 编译：`zig cc -O3 -std=c11 -ffp-contract=off C/<name>.c -o bin/C_<name>[.exe] -lm`。
- 计时：Python 单调时钟 `time.perf_counter_ns()` 包住整个子进程生命周期；
  峰值 RSS 为子进程自身峰值（Windows：`psapi.GetProcessMemoryInfo` 的
  `PeakWorkingSetSize`；POSIX：`posix_spawn` + `wait4` 的 `ru_maxrss`）。
- 校验：每次运行（含预热）都要求退出码 0 且 stdout 字节**逐字节等于**
  `<expected>\n`；另外比较 X 与 C 的 stdout 字节完全一致；表格同时给出 stdout
  SHA-256 与比值 `X/C`（>2.0 标记为慢，供后续通用优化定位瓶颈）。
- 报告字段：`items[].languages.{X,C}.{median_ms,min_ms,max_ms,samples_ms,rss_bytes,
  rss_mib,stdout,stdout_sha256,ok}`、`ratio_x_over_c`、`slow_vs_2x`、`parity`、
  `status`、`all_ok`。

## 4. JSON payload 精确格式

`run.py` 在临时目录写入（与上游 `bench/run_strict_bench.ichor::ensure_json_payload` 一致）：

```
[{"id":0,"name":"user_0","score":0,"active":true,"tags":["a","b"]},
 {"id":1,"name":"user_1","score":37,"active":false,"tags":["a","b"]},
 ... 共 100,000 条（score=(i*37)%10000，active=i 为偶数）]
```

## 5. 目录结构

```
benchmarks/ichor_telemetry/
├── README.md
├── run.py            # 自包含运行器（支持 python -I；仅标准库）
├── C/                # 18 个 C 参考实现（Track A 9 + Track B 9）
└── X/                # 18 个纯 X 对等实现（与 C 同名）
```
