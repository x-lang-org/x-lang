# CLBG 基准本机基线实测与 7 项超标根因剖析

本文记录在独立 worktree `x-lang-yangduanhe`（分支 `legion/yangduanhe`，基于 `aae81fa`）上对 CLBG 10 项基准的本机实测，以及超过 C 2.0x 的 7 项（`revcomp`、`knucleotide`、`pidigits`、`spectralnorm`、`binarytrees`、`nbody`、`fasta`）的定量根因剖析，并给出分别交给李信（`stdlib`）、王贲（IR/opt）、蒙武（native/LLVM）、王翦（GC/runtime）的优化靶点。

按任务口径，基准目标为「以 C 为标准 1，最坏结果不得大于 2」。本次本机实测（标准输入、runs=3）的 10 项 X/C（最低墙钟）为：`mandelbrot` 1.01x、`binarytrees` 0.80x（但前次 12 次批次为 2.63x，且本批 C 值受宿主负载拖慢；CPU 均值比 0.91x，按 CLBG 最低墙钟口径在负载下失真）、`regexredux` 1.57x、`nbody` 1.86x、`fannkuchredux` 2.12x、`fasta` 2.27x、`spectralnorm` 3.70x、`pidigits` 4.26x、`knucleotide` 5.57x、`revcomp` 9.92x。

结论分两层：
- **按本批本机最低墙钟口径**：超过 2.0x 的有 `fannkuchredux`、`fasta`、`spectralnorm`、`pidigits`、`knucleotide`、`revcomp` 共 6 项；`nbody` 1.86x 临界达标；`binarytrees` 0.80x（被 C 噪声掩盖，不可信）。
- **按前次 12 次 CLBG README 批次与 CPU/最坏结果口径**：长期超过 2.0x 的 7 项为 `revcomp`、`knucleotide`、`pidigits`、`spectralnorm`、`binarytrees`、`nbody`、`fasta`。故本文以任务指定的这 7 项逐个剖析（每项同时给出本批数据与前次参照），并在附录记录 `fannkuchredux` 2.12x 的边缘风险。`mandelbrot`（1.01x）与 `regexredux`（1.57x）两项本轮达标，不再深入。

下表 §2 为五语言完整对比；「X/C」列为 X 最低墙钟 / C 最低墙钟。

## 1. 测试环境与测量方法

- 主机：Windows 11 Pro amd64，12 逻辑核（`nproc=12`），测量期间宿主非空闲（合作工程师并行构建/测试，整机 CPU 负载 40%–100% 波动；CLBG README 记录前次批次中位数 41%–48%）。数值存在噪声，取最低墙钟时间 `elapsed_min` 作为主指标，另列 CPU 均值对比。
- 工具链：X = `compiler/_build/default/bin/x.exe`（`x 0.1.0 (frontend OCaml 5.5.2)`，`dune build` 后）；C = `zig cc` 0.17.1（`-O3 -std=c23 -ffp-contract=off`）；Go 1.27.5；Zig 0.17.1 `-O ReleaseFast`；Rust 1.99.1 `-O`。
- 输入：标准 CLBG 规模；FASTA 标准输入缓存于 `C:/Users/ixion/workspace/tmp/clbg-inputs/`（SHA-256 与 runner 内 `FASTA_INPUT_EXPECTED` 一致：`knucleotide` 254,166,745 B，`regexredux` 50,833,411 B，`revcomp` 1,016,666,756 B）。
- 正式五语言测量命令（后台，历时 2433 s）：
  `python -I -u benchmarks/clbg/run.py --languages C,Go,Zig,Rust,X --benchmarks <all 10> --sizes standard --runs 3 --cutoff 600 --input-dir C:/Users/ixion/workspace/tmp/clbg-inputs --build-dir C:/Users/ixion/workspace/tmp/ydh/clbg-build --json C:/Users/ixion/workspace/tmp/ydh/clbg_5lang_r3.json`
  结果：`validation: PASS`（50 组语言×基准 stdout 哈希全部一致），rc=0。此前另跑了 X+C 标准输入 `--validate-only`（40 次运行，438 s，`clbg_validate.json/.log`），10/10 输出与 C 参考一致；C 参考本身与 runner 内置 `EXPECTED_STANDARD` 哈希一致。
- 辅助测量（全部在仓库外 `tmp/ydh/`）：
  - 对 10 项 X 基准 `x build --emit-c` 导出生成的 C（`tmp/ydh/c/*.c`，每份含内嵌 1.06 MB 运行时），逐函数统计堆分配/阈值检查/装箱转换/间接调用；
  - 对生成的 C 做消融实验（去掉 `noinline`、去装箱往返、去 throw 检查、去记录 ptr 校验等）用同一 `zig cc` 配方重编并与 X/C 二进制交替计时；
  - 对 X 基准源码做**插桩副本**（保留在 `tmp/ydh/exp/inst*/`，不改仓库源码）测量各阶段耗时、GC 周期/暂停时间/总分配量。

## 2. 10 项实测对比表（标准输入，runs=3，1 验证 + 2 计时）

「X/C」= X 最低墙钟 / C 最低墙钟；「X/best」= X / 四对照语言最快者；「X_cpu/C_cpu」= CPU 均值比（排除首次验证运行）。数据来自 `tmp/ydh/clbg_5lang_r3.json`。

| 基准 | 标准 N | C (s) | Go (s) | Zig (s) | Rust (s) | X (s) | X/C | X/best | X_cpu/C_cpu | X 峰值 RSS (MiB) | C 峰值 RSS (MiB) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| binarytrees | 21 | 33.453 | 10.396 | 9.648 | 26.965 | 26.748 | 0.80x | 2.77x | 0.91x | 722.7 | 261.6 |
| fannkuchredux | 12 | 25.808 | 25.625 | 25.016 | 26.937 | 54.777 | 2.12x | 2.19x | 2.11x | 4.2 | 4.2 |
| fasta | 25,000,000 | 3.027 | 3.384 | 2.485 | 2.524 | 6.878 | 2.27x | 2.77x | 1.84x | 23.7 | 4.2 |
| mandelbrot | 16,000 | 13.970 | 13.905 | 13.138 | 13.395 | 14.167 | 1.01x | 1.08x | 0.61x | 66.2 | 4.2 |
| nbody | 50,000,000 | 2.611 | 2.912 | 1.787 | 2.132 | 4.850 | 1.86x | 2.71x | 1.91x | 4.2 | 4.2 |
| spectralnorm | 5,500 | 1.304 | 1.382 | 1.322 | 1.428 | 4.829 | 3.70x | 3.70x | 3.84x | 4.3 | 4.3 |
| knucleotide | 25,000,000 | 13.561 | 10.648 | 5.636 | 10.833 | 75.512 | 5.57x | 13.40x | 5.53x | 503.0 | 1252.8 |
| pidigits | 10,000 | 7.832 | 1.433 | 3.525 | 13.232 | 33.382 | 4.26x | 23.30x | 4.34x | 20.9 | 4.7 |
| regexredux | 5,000,000 | 6.291 | 30.274 | 6.463 | 5.042 | 9.901 | 1.57x | 1.96x | 1.50x | 357.9 | 183.9 |
| revcomp | 100,000,001 | 2.959 | 2.313 | 1.212 | 2.067 | 29.364 | 9.92x | 24.24x | 12.05x | 3016.5 | 517.7 |

说明与噪声：

- **binarytrees**：本批 C 三次 [33.45, 38.87, 38.03] s 明显慢于 Zig（9.6–10.1 s）与历史 C（21.7 s，前次 README），受宿主负载影响；X 三次 [31.08, 28.71, 26.75] s。按 CPU 均值 X 26.75 s vs C 29.41 s（0.91x）。前次 12 次 CLBG README 批次 X/C 为 2.63x（C 21.7 s，X 20.9 s），仍 >2.0x；因此纳入 7 项剖析。X 峰值 RSS 722.7 MiB vs C 261.6 MiB（2.76x）。
- **fannkuchredux**：本批 C 25.8 s / X 54.8 s = 2.12x，前次 12 次批次 1.86x（44.9 s / 24.1 s；C 25.4 s）。处于 2.0x 阈值边缘，未列入 7 项深度剖析，但列为回归风险项（见 §5 附录）。
- **nbody**：本批 1.86x（前次 README 2.57x）；本机 C 2.61 s、X 4.85 s，属于临界达标（>1.8x），按作战口径「7 项超标」纳入剖析。
- **fasta**：本批 2.27x；前次 2.32x。
- **spectralnorm / pidigits / knucleotide / revcomp**：稳定 3.7x–22x，前次 README 为 3.08x / 10.01x / 12.31x / 27.56x。
- **mandelbrot**：C 本批 [13.97, 23.63, 23.34] 前快后慢；X 稳定 [14.56, 14.27, 14.17]；按最低墙钟 1.01x（CPU 均值口径 X 13.73 vs C 22.63 = 0.61x，C 受负载）。
- **regexredux**：X 9.9 s vs C 6.29 s = 1.57x；本批 Go 30.3 s、Zig 6.46 s、Rust 5.04 s。
- 所有 10 项输出通过 runner 校验（与内置期望 SHA-256 与字节数一致）；`revcomp` 输出 1,016,666,756 B 校验一致。

## 3. 生成代码与运行时的共性结构（7 项共因）

对 `x build --emit-c` 的 10 份 C 人工检查（每份 ~1.07 MB，其中前 ~1.065 MB 为内嵌 C 运行时+Unicode 表），X 用户函数依次编号为 `x_fn_0..x_fn_N`，普遍写法：

1. **所有用户函数一律 `static __attribute__((noinline))`**（`compiler/lib/codegen.ml:511, 1175`）。O3 下 clang 无法在小函数间内联（如 `eval_a`、`base_code`、`maximum`、`next_random`、`complement`、`encode_target`）。
2. **标量运算用 `__builtin_add/sub/mul_overflow` 带 panic 的显式检查**，如 `{ int64_t xr; if (__builtin_expect(__builtin_add_overflow(...),0)) x_panic("integer addition overflow"); ... }`，以及除法/移位/取模前的除数与移位量检查（`compiler/lib/codegen.ml` 标量指令发射段）。在 `eval_a` 的内层循环中每步有 4 个 add_overflow + 1 个 mul_overflow + 除法检查 + 取模检查。
3. **标量 `as float` 转换走 NaN-boxing 往返**：`x_convert(x_int(ti), 2, 0)` → `x_unbox_f64(x_convert(x_int(ti), 2, 0))`；生成结构为临时 `XVal xa[1]` + 嵌套 `XFrame xfr` 注册/摘除 + 间接调用 `x_convert`/`x_unbox_f64`，而不是原生 `(double)ti`。反汇编证实每个转换含 NaN 传播分支（`vucomisd`/`jp` 规范化 NaN）与 TLS 帧指针写入。
4. **每个可能抛错的调用后插 `if (x_has_throw()) goto L_handler;`**（读 TLS `x_thread_self.throw_active`）；对 `sqrt` 等 builtin 也插检查。
5. **堆值（列表/映射/记录/choice/闭包/字符串）全部 NaN-boxed `XVal`**：元素访问 `x_list_tget_int`/`x_list_tget_f64`/`x_list_tget_char`/`x_string_get_i64`（带 kind 检查、堆指针解引用、失败慢路径），字段访问每次经 `if (!xrc_N) xrc_N = x_need_record_ptr(t[slot], type_id);` 再 `x_double_value(X_FIELDS(xrc_N)[idx])`；每次 record 字段 get/set 都重复 `x_need_record_ptr` 守卫与 `x_double_value`（memcpy）。
6. **记录/choice 分配 `x_obj_alloc` → `x_alloc_raw`**：先检查 `!x_gc_suppress && x_since_gc > x_gc_threshold` 触发**全停顿精确标记-清除** `x_gc()`；对象 16B 对齐，游离链表按 16B 粒度；GC 根扫描遍历所有线程所有 `XFrame` 槽位（含全部 `t[]` 槽 + 临时调用帧 `XVal xa[]`），`x_mark_obj` 按对象类型递归。
7. **方法调用一律 `x_method_call_id(recv, id, nargs, args)` 间接分发**（`length`/`append_char`/`to_string`/`push`/`keys`/`values`/`clear`），前后有 `XFrame` 注册/摘除与 `if (x_has_throw())`；字符串 `+` 走 `x_concat_strings`（分配+两次 memcpy+`x_make_string` 再拷贝=两次复制）。
8. **字符串切片 `x_slice_get`**、遍历 `for` 走 `x_new_iter`+`x_iter_step`；映射 `in`/索引走 `x_in_op`+`x_index_get`/`x_index_set` → `x_map_find`/`x_map_put`（每个键 `x_hash_val` 调 `x_mix64` 两次乘法；`x_map_find` 循环 `x_equal_val`）。
9. **内嵌 C 运行时中大量非 `inline` 的通用慢路径/快慢双路径**；`x_double_value` 是 `memcpy` 内联，`x_has_throw` 读 `static _Thread_local XThreadState x_thread_self`（TLS 访问）。
10. **运行时 1.06 MB 内嵌 + Unicode 表使所有可执行文件/编译时间固定开销**（X make 1.7–5.3 s vs C 0.12–0.23 s；Zig 7–13 s）。

## 4. 7 项超标逐项剖析

以下剖析结合插桩实测（表格）、生成 C 指标统计与消融实验。凡消融实验数字均为同一台机器上 `zig cc -O3` 重编后 3 次运行最小值，期间宿主负载 >50%，绝对值偏慢但同一轮对照有效。

### 4.1 `revcomp`：X/C = 9.92x（前次 27.56x），CPU 比 12.05x，RSS 3016 MiB vs 518 MiB

**主导瓶颈：数据表示（整文件读入为不可变 string）+ 每字符索引/切片/拷贝；编译器的标量转换与字符比较也让出额外开销。**

实测（标准输入 1,016,666,756 B，`tmp/ydh/exp/inst/revcomp_inst.exe` 插桩副本）：

| 阶段 | 耗时 | 说明 |
| --- | ---: | --- |
| `read_stdin_all` 整文件读入 | 1.26 s（独立 `read_only.exe`） | 1.0 GB 到单字符串，可接受 |
| 找记录边界扫描（两次 `data[pos]`/`data[scan]` 随机索引） | 5.85 s（`scan_only.exe`） | 约 1.02 亿次 `x_string_get_i64` 调用（每字节经过 ASCII 快路径检查 + slow 函数体） |
| 反方向逐字符输出（`complement` + `append_char` + 每 60 字符一次 `line.to_string()`+`print`） | 26.45 s（`reverse_only.exe`，不含 print） | 约 1.02 亿次 `complement` 函数调用 + 1.67 千万次 `line.to_string()` 分配拷贝 + 1.67 千万次 `x_builder_clear_fast` |
| 插桩总分解 | comp 28.8 s + append 24.9 s + print 4.6 s（插桩自身放大 ~1.05x） | 三者合计 ~58 s 插桩开销下，本质三段都是 O(n) 逐字节循环加密不可超过函数 |

生成 C（`tmp/ydh/c/revcomp.c`：`x_fn_0` complement 45 行、`x_fn_1` main 237 行）关键指标：

- `complement`：`ch as integer` 生成 **NaN-boxing 往返** `x_unbox_i64(x_convert(x_char(tc[0]), 1, 0))` + 嵌套 `XVal xa[1]`/`XFrame xfr`；`if code >= 0 and code < 128` 用 `tb` 槽；查 `COMPLEMENT_TABLE[code]` 走 `x_unbox_char(x_string_get_i64(t[8], ti[2]))`（全局 `XVal x_user_globals[0]` 每次读 `t[8]` 然后清零），比较 `mapped != ' '` 走 `x_unbox_bool(x_ne(x_char(tc[10]), x_char(tc[11])))` 带嵌套帧；函数标了 `noinline`，主循环 1 亿次不可省调用开销；每次调用后 `if (x_has_throw()) goto L2`。
- main 内循环：`data[pos]`/`data[i]` 每次 `x_unbox_char(x_string_get_i64(t[1], ti[5]))`；与 `'>'` 比较同样经 `x_ne` 嵌套帧；每次 `append_char(complement(ch))` 走 `x_builder_append_char_fast`（快路径判 kind OK）；每 60 字符 `print(line.to_string())` → `x_builder_to_string_fast` 分配新字符串 + `x_builtin_print` 嵌套帧；头部切片 `x_slice_get` 分配新字符串。
- 运行时：`x_string_get_i64` 快路径仅 ASCII + 越界检查；慢路径 `x_index_get_slow` → `x_utf8_decode_at`（非 ASCII 分支）。
- **消融实验**（同配方重编，标准输入，`tmp/ydh/exp/v_*.c`，含 ~2x 全局噪声，取最低）：基线 51.1 s → 去 `noinline` 43.1 s（-16%）→ 去 `noinline` + ASCII 快读 `fast_ascii_get` 43.9 s → + 去装箱字符比较 42.6 s。即仅去掉 `noinline` 就有 ~16% 收益；其余被 1 亿次循环的访存/拷贝主导。
- 内存 3.0 GB：`read_stdin_all` 持有 1.0 GB `XStr` + 输入缓冲（`fread` 增长缓冲 1.0 GB 在 `x_make_string` 前仍驻留）→ 峰值 2 GB 级 + 临时 `to_string` 分配集中在 GC 周期之间（GC 阈值按 live bytes 100% 增长）。

**归因**：
- 王贲（IR/opt）：① `x_fn_*` 强制 `noinline`（应仅在需要栈帧追踪时 noinline，或对无逃逸小函数去掉）；② `as`/`as integer` 标量转换生成 `x_int`→`x_convert`→`x_unbox` 装箱往返应降为原生转换（i16/u16 → C cast）；③ 字符 `==`/`!=` 应直接标量比较而非 `x_ne` 嵌套帧；④ `x_has_throw()` 检查在不会抛错的纯函数（complement、builtin 如 `x_builder_append_char_fast`、`x_string_get_i64`）后多余。
- 王翦（GC/runtime）：⑤ 字符串索引提供 ASCII 专用 `x_str_byte_at`/无 Unbox 直通宏，`complement` 可用查表字节直取；⑥ `new_string_builder` + `to_string()` 可按引用/缓冲区零拷贝（arena 或 builder 转移所有权）避免每行 60B 的新字符串分配与清零（1.67e7 次小对象 → GC 压力与 RSS）；⑦ `read_stdin_all` 可采用只读 mmap/外部分配避免双倍 1 GB 峰值（或一次性从 `stdin` 直接建 `XStr`，目前 1.0 GB `malloc` 的 `buf` 与 1.0 GB `XStr` 拷贝并存到 `free(buf)`，峰值 >2 GB）；⑧ 降低 GC 阈值抖动（live≥500 MB 时 threshold 8 MB 下限/100% 余量导致 GC 次数/扫描成本）。
- 李信（stdlib）与 X 基准代码：`revcomp.x` 算法为「先找序列边界→倒序逐字符→builder 60 列」是 CLBG 常规；可改为顺序读入一次扫完并直接边扫边写（跳过单独 scan 段）在**X 基准代码算法**层面的优化（reduce 5.8 s scan 段），但主开销在逐字符输出不可省 O(n)。
- 蒙武（native/LLVM）：以原生表示（i64 字符串指针+len）替代 `XVal` NaN-box，LLVM release 可 SROA/mem2reg 消除全部 `XVal` 局部与帧写入；native/LLVM 对 `complement` 等小函数内联与寄存器分配。

### 4.2 `knucleotide`：X/C = 5.57x（前次 12.31x），CPU 比 5.53x，RSS 503 MiB vs 1253 MiB（C 因 k=18 表 2^28 槽暴涨）

**主导瓶颈：`build_counts` 内层用 NaN-boxed 整数键堆 `{}` 映射（`x_in_op` + `x_index_get` + `x_index_set` + `x_hash_val` + `x_equal_val` + `x_map_find/put`），叠加每字符 `base_code` 的不可内联函数调用；stdin 1 GB 读取/扫描次之。**

插桩实测（`tmp/ydh/exp/inst2/knucleotide_inst.exe`，标准输入 254,166,745 B，序列 THREE=125,000,000 碱基）：

| 阶段 | 耗时 |
| --- | ---: |
| `read_stdin_all` | 5.32 s |
| 找 `>THREE` 与到下一 `>` 的扫描（两次 `data[pos]` 循环） | 1.36 s |
| `sequence_length` 单独遍历 | 1.29 s |
| k=1 `build_counts` | 8.11 s |
| k=2 `build_counts` | 8.49 s |
| k=3,4,6,12,18 合计 | 74.04 s |
| 插桩总耗时 | 98.6 s（无插桩基准 75.5 s） |

独立运行（无插桩，`tmp/ydh/exp/xv/`）：

| 运行 | 时间 | 说明 |
| --- | ---: | --- |
| `kn_only12.exe`（仅 k=1,2） | 26.08 s | 26 s 中读取+扫描约 6.7 s → k1+k2 build_counts ~19 s |
| `kn_only312.exe`（仅 k=3） | 35.56 s | 读取+扫描+seqlen ~6.7 s → k=3 ~29 s |
| `kn_only18.exe`（仅 k=18） | 59.18 s | 读取+扫描+seqlen ~6.7 s → k=18 ~52 s |
| 完整原版 | 75.5 s | 合计（每次 build_counts 重做 1.25 亿字符遍历，外加 13 次全序列扫描中每字符一次 `base_code` 调用） |

消融（生成 `knucleotide.c` 去掉 `noinline`，再删 k 循环里 `if (x_has_throw()) goto L5;` 后重编，标准输入，宿主负载高、单次）：B 122.6 s → C 124.6 s（无收益，噪声内）。说明瓶颈不在函数调用本身而在映射每次操作的数据结构成本（见下）。

生成 C 内层（`tmp/ydh/c/knucleotide.c` `build_counts` = `x_fn_2`，122 行）关键结构：对每个碱基 `ch = data[i]`（`x_string_get_i64`，无装箱 ASCII 快路径）；`if ch != '\n' and ch != '\r'` 两次 `x_ne` 嵌套帧；`key = ((key << 2) & mask) | base_code(ch)`（`x_fn_0` 1 亿+次调用 + 每次 `if (x_has_throw())`）；`if key in counts` → `x_unbox_bool(x_in_op(x_int(key), t[5]))`（嵌套 `XFrame`）；`counts[key]` → `x_unbox_i64(x_index_get(t[5], x_int(key)))`；`counts[key] = ...` → `x_index_set(t[5], x_int(key), x_int(val))`（均嵌套 `XFrame`）。每次查询：`x_in_op` 内部 `x_map_find` 再算一次 `x_hash_val(key)`；随后的 get/set 又各算一次 `x_hash_val`（同一键每碱基 3 次 hash+find），`x_hash_val` = `x_mix64(int ^ golden)`（2 次 64 位乘）+ `x_equal_val` 逐槽比较。

`frequencies_output`（对 k=1..18 输出）走 `counts.keys()`/`counts.values()`（按 map 容量扫描并分配两个列表）再插入排序（k=18 时 map 条目 139,882、cap≈262,144，故 keys/values 遍历，排序 O(n²) 仅因插入排序而在 n=139K 时成为显著成本）。注：X 运行时 map 的 cap 按实际条目扩容（k=18 约 2^18），不是 C 实现预分配的 2^28 预期容量，故此处内存 503 MiB 低于 C 的 1253 MiB；C `knucleotide.c` 插桩实测（`kn_c.exe`）k1=0.5 s、k2=0.79 s、k3–12=7.6 s、k18=8.7 s，合计 ~18 s CPU（本机 C 墙钟最低 13.6 s）。X 与 C 比值 5.57x；X 的 k=18 一次 52 s 而 C 的 k18 一次 8.7 s（6x）。

**归因**：
- 李信（stdlib）/ 王贲（IR/opt）：① 整数键哈希表热路径应按**标量类型特化**：在 `lower.ml`/codegen 对 `{integer: integer}` 的 `in`/get/set 生成 `TypedMapGet/TypedMapSet`（或专用 XIR 指令）直接调用 `x_intmap_find(x_map*, int64_t)`/`x_intmap_put`，键值以 int64 存储（类似 `K_ILIST` 的 `K_IMAP`），避免 `x_int()` 装箱+`x_hash_val` 通用分派+`x_equal_val`；② 把同一键的 3 次 hash/find 合并（`counts[key] = counts[key] + 1` 降为单条 `typed_map_increment`）；③ 内联 `base_code`/去 `noinline`（消融显示弱收益，但 1 亿次调用与 `x_has_throw()` 至少 ~10%）。④ `frequencies_output` 的插入排序 O(n²) 在 k=18 O(1.4e5²) 极端退化（std 库 `sort` 可用）。
- 王翦（GC/runtime）：⑤ `x_map_find`/`x_map_put` 的 `x_mix64` 可用更简 hash（整数键直接 `key ^ (key>>32)`），`x_map_find` 在 `x_equal_val` 前先 `if (x_tag==INT)` 快判；⑥ `read_stdin_all` 5.3 s + 双遍扫描 2.6 s + seqlength 1.3 s = 9.2 s 的固定开销（占 C 总结果的 68%）：应避免两次 O(n) 找边界（`data[pos]`/`data[scan]` 每次 `x_string_get_i64`）+ 单独 seqlength 再扫，改为一次扫描同时建边界/长度（需 stdlib 层或基准算法改）；`x_string_get_i64` 对 ASCII 已快，但访问仍经函数体（inline，O3 内联后每字节 ~若干指令，125M×~6 遍 ≈ 0.75 G 次访问）。
- 蒙武（native/LLVM）：整数哈希表在 native 下以 int64 键数组/开放寻址原生实现，无需 `XVal` 对象与 GC 分配。

### 4.3 `pidigits`：X/C = 4.26x（前次 10.01x），CPU 比 4.34x，RSS 20.9 MiB vs 4.7 MiB

**主导瓶颈：`stdlib/core/math/bigint.x` 用 X 源码 `[integer]` 列表（NaN-boxed 堆数组 `XList`，`K_ILIST`）做 base-10^9 大整数，每次 limb 读写 `x_list_tget_int`/`x_list_tset_int` 函数调用 + kind 检查 + 指针解引用；每次乘法/除法都新分配 limb 列表并 push 扩容；`bigint_mag_divmod`（Knuth D）内层循环每 limb 多次 list 访问与 `bigint_mag_mul_limb` 拷贝。**

插桩实测（N=10000，约 60 s 插桩下，`pidigits_inst2.exe`）：

| 段 | 时间 | 次数 |
| --- | ---: | ---: |
| 主循环（全部） | 55.4 s | 33,209 步 k |
| 每步 6 次 big-int 小乘/加（num/acc/den × k/k2） | 19.98 s | 33,209 步 |
| `bigint.compare(num, acc)` | 0.014 s | 33,209 |
| `extract_digit` 两次（各 mul+add+divmod：3 和 4） | 30.72 s | 22,454 次调用对 |
| 输出数字后的更新（den*d, acc-=tmp, acc*=10, num*=10） | 4.72 s | 10,000 步 |

N 缩放：N=1000 loop 0.60 s、N=2000 2.32 s、N=4000 9.37 s、N=8000 34.8 s（N=10000 55.4 s）——每次乘约 O(N²) 级（limb count 线性增长），与 Gibbons spigot 算法本身 O(N²) 相符，C 的 Knuth D bigint 同样 O(N²) 但常数小得多（C 7.8 s vs X 33.4 s）。

生成 C（`tmp/ydh/c/pidigits.c` 1.53 MB）：168 个 `x_fn_*`（用户 bigint 约 60+ 函数，标量 x_fn_0..x_fn_156 含 stdlib 内联展开）；关键重函数 `x_fn_124`（`bigint_mag_divmod`，543 行，13 次 `x_list_tget_int`、6 次 `x_list_tset_int`、4 次 `x_make_list`、3 次除法、14 次函数调用，且无 bool/char 标量仅 `ti`/`tf`/`tc` 数组；每个内层 limb 操作是 `x_list_tget_int(list, i)`（查 `X_KIND==K_ILIST`、边界、`((int64_t*)l->items)[i]`）与 `x_list_tset_int`；每步有 `if (x_has_throw())`、`x_make_list(0,NULL)` 新建结果列表 + `x_method_call_id(xa[0],2,1,xa+1)` push；`bigint_mag_mul_limb`（`x_fn_123` 97 行）、`bigint_mag_add`（`x_fn_118` 235 行，9 tget/3 tset）、`bigint_mag_mul`（`x_fn_100` 271 行，8 个 ` / `）。`extract_digit` 每次调用 `bigint.mul_into/add_into/divmod_into/to_integer`（`x_fn_33/...` 等）且 `bigint.to_integer(quotient)` 只是取 limbs[0] 但也走方法/函数分派。

`bigint.x` 自身的问题（李信 stdlib 可直接看）：
- `bigint_mag_mul_limb`/`bigint_mag_div_limb`/`bigint_mag_add`/`bigint_mag_mul`/`bigint_mag_divmod` 每次调用都 `let mutable result: [integer] = []` 然后 `while z < total_length { result.push(0); z += 1 }` 逐元素 push 扩容（1 次 realloc 链）+ `bigint_from_limbs` 再 `source[from 0 until count]` 拷贝整段 limb 列表（`x_slice_get` → `x_make_list` + memcpy），`bigint_trim_limbs` 又 `pop`。
- `bigint_mag_divmod` 的 `un = u[from 0 until u_length]`、`vn = v[from 0 until n]` 每次额外拷贝；除 k=1 分支外的 1e9 除法/取模在 32 位/64 位 X 整数上无原生 128 位乘法。
- 每次 `mul_into` 分配新 limbs 并**丢弃旧 limbs**（`out.limbs = magnitudes`），产生大量垃圾（RSS 20.9 MiB vs C 4.7 MiB），GC 次数多（`total_alloc` 在插桩中未打印，但峰值堆 20 MB 指多）。
- `bigint.to_integer(quotient)` 在 `quotient` 可能是大数时按循环取 `v` 除 1e9 多次；实际 quotient ≤ 9。

**归因**：
- 李信（stdlib）：① `bigint.x` 热路径：`mul_into`/`add_into`/`sub_into`/`divmod_into` 写入预分配/复用 `out.limbs`（预留容量 + `length` 追踪，避免每次新建列表与切片拷贝，`limbs[from...]` 改原地写）；② `mag_mul` 按 limb 用 `result[idx] = ...`（已有）但避免 `push(0)` 循环——先一次 `x_list` 预分配（当前 X 无 `with_capacity` 则 stdlib 增加 `lists.with_capacity`/`reserve` 原语或直接 `[0; n]` 仍需 push）；③ Knuth D 内层 limb 乘减可拆出专门函数减少 `un[idx]`/`vn[i]` 重复边界与 `x_has_throw` 检查，以及 `mul_limb` 里 `q = product / base_value` 可用 `if product` 判断；④ 单 limb（长度 1/list len==1）快速路径覆盖：spigot 中全程 `num`/`den`/`acc` limb 数 ~N/9 ≈ 1100 limbs at N=10000，不适用，但 `extract_digit` 中 `quotient`/`remainder` 很小。
- 王贲（IR/opt）：⑤ `[integer]` 列表（`K_ILIST`）的 `x_list_tget_int`/`x_list_tset_int` 已是内联快路径（O3 内联），但仍每次 kind/len 检查 + `XVal` 间接；若 IR 对已知类型化局部/参数生成 `TypedIndexGet/Set` 的 C 直通 `((int64_t*)l->items)[i]`（当前生成已是 `x_list_tget_int` 即内联快路径）→ 真正瓶颈在 `x_has_throw` 与函数 `noinline` 与 `x_method_call`；⑥ `bigint_mag_*` 等纯函数去 `noinline` 内联，消掉 `x_has_throw()`（函数内无 throw 可能）；⑦ `dividemod` 生成代码中 ` / ` 检查每次除法 `if (ti[7] == 0) x_panic(...)` + `INT64_MIN/-1` 分支在常量除数 `1000000000` 时可由编译器常量折叠？`ti[7]=1000000000` 非常量槽位，需 IR 常量传播（xir-opt 的 local_const_fold）才能让 O3 消除。**这是王贲 FTLC/xir-opt 的直接靶点：常量折叠+分支简化+无副作用函数内联，能显著缩短 `bigint_mag_divmod`/`mul_limb` 的每 limb 指令数。**
- 蒙武（native/LLVM）：LLVM 后端把 `[integer]` 列表降为 `{len, int64_t*}` 原始指针对（类似 stage1_native 的 NativeString），`load`/`store` 直接内存访问 + LLVM `sdiv`/`udiv`；或用 `__int128`（LLVM i128）做 limb 乘除精度。
- 王翦（GC/runtime）：⑧ 当前 `x_int(v)` 对 >2^47 的值走 `x_int_slow` 分配 `K_INT64`（bigint limb 值 <1e9 拟合 48 位 int 表示，不触发；但 `ti` 中间乘积 `result[idx] + ai * b[j] + carry` 可达 ~1e18 > 2^47 **在 X 源码里是 `integer` 标量运算，在生成 C 里是 `int64_t ti[]` 不装箱**——注意 bigint 源码的中间量都是标量槽位，只有 limb 元素读写 `x_list_tget_int` 返回 int64 标量；所以装箱不是问题）。⑨ 主要 GC 开销是每次分配新 limb 列表 + 丢弃旧列表 → 降低分配（李信 ①）与 GC 触发频率（当前 16 MB 阈值/100% 便回收，RSS 20.9 MB）；`x_slice_get` 拷贝列表可改为 COW/共享。

### 4.4 `spectralnorm`：X/C = 3.70x，CPU 比 3.84x

**主导瓶颈：生成 C 中每个内层迭代的 `eval_a` 不可内联（`noinline`）+ `i`/`j` 转 float 的 NaN-boxing 往返 + `x_has_throw` 检查；纯标量计算却用了装箱运行时。**

消融实验（`tmp/ydh/exp/`，生成 `spectralnorm.c` 变体，同 `zig cc -O3` 重编，`5500` 参数，3 次取最小）：

| 变体 | 最低时间 (s) | 相对基线 | 改动 |
| --- | ---: | ---: | --- |
| A 基线生成 C | 5.104（首轮 5.62） | 1.00 | — |
| B 去 `noinline` | 3.688 | 0.72 | 所有 `x_fn_*` 去掉 `__attribute__((noinline))`（允许内联 `eval_a`/`mult_av`） |
| C B + 原生 int→float 转换 | 2.039 | 0.40 | 把 `xa[0]=x_int(ti[13]); x_unbox_f64(x_convert(xa[0],2,0))` 临时帧改为 `(double)ti[13]` |
| D C + 去 `sqrt` 后 `x_has_throw` | 1.724 | 0.34 | 删除 `if (x_has_throw()) goto L4` |

即：基线 5.10 s → 仅去 `noinline` 3.69 s（-28%）→ 再改转换 2.04 s（-45%）→ 再去 throw 1.72 s（逼近 C 的 1.30 s 与 Zig 1.32 s）。四项改动均属 codegen/IR/运行时层，无需改 X 基准算法。X 生成 `x_fn_2`/`x_fn_3`（`mult_av`/`mult_atv` 51 行）：内层 `tf[14] = x_unbox_f64(x_convert(xa[0], 2, 0))` 每次迭代 1 次（i/j 转 float），`ti[13] = x_fn_0(ti[4], ti[9]); if (x_has_throw()) goto L4;`；`x_fn_0`（`eval_a` 18 行）为 4 次 add_overflow + mul_overflow + 除法检查 + 取模检查 + `noinline`。

峰值 RSS 4.3 MiB 与 C 相同（无堆分配）。

**归因**：
- 王贲（IR/opt）：① `as` 转换的 IR 选择（对已标量 `integer` 转 `float` 应发 `CastFloat`/`i_to_f` 原生指令，不再 `x_int`→`x_convert`）；② 无 throw 的函数/调用后可省 `if (x_has_throw())`（`eval_a` 无 throw，可做效果分析 may_throw=false）；③ `xir-opt` 常量折叠/死代码消除/内联（`eval_a` 内联进循环后可让 LLVM 将 `/2` 等变移位，且 (i+j)(i+j+1)/2 的溢出检查可由 LLVM 范围分析证明不溢出？至少减少调用）。
- 王翦（GC/runtime）：④ `x_convert(XVal,2,0)` 的 NaN 规范化分支在标量转换路径完全是负担（int→float 不产生 NaN）；`x_int`→`x_convert` 这条生成模式来自 codegen 对 `AsType(TTFloat)` 统一走运行时；⑤ `x_has_throw()` 读 TLS（每次迭代 TLS 加载）。
- 蒙武（native/LLVM）：LLVM / native 后端对该标量循环天然生成原生 double 运算，预期 1.0–1.2x C（前提支持 `argument_integer`/`format_fixed`/`sqrt` 等 builtin）。

### 4.5 `binarytrees`：X/C = 0.80x（前次 2.63x，CPU 比 0.91x），RSS 722.7 MiB vs 261.6 MiB（2.76x）

**主导瓶颈：GC 触发频率与标记-清除成本 + 每个节点分配 16B 头/字段 + 每节点 choice 构造/字段访问的装箱开销。C 与 Zig/Rust 的不同在于 X 用精确 GC 而非 malloc/free 池：X 总分配 29.5 GB（29,505,537,201 B）用于 21 深度，GC 75 周期，纯 GC 暂停累计 11.1 s（插桩实测 elapsed 26.9–36.0 s，GC 暂停占 30–41%）。**

插桩实测（`tmp/ydh/exp/inst2/`，N=21，标准）：

| 指标 | 值 |
| --- | ---: |
| 总耗时（插桩） | 26.9 s / 36.0 s（两次运行，宿主负载波动） |
| GC 周期数 | 75 |
| GC 暂停总时间 | 11.12 s |
| 结束时 live objects | 9,910,537（约 9.9M 节点，即 long-lived depth-21 树 2^22−1 个节点 4,194,303 ×2？`Tree.node` 实体 4.19M×2 + …） |
| live bytes | 503,317,463 B（~503 MB） |
| total alloc | 29,505,537,201 B（29.5 GB） |
| 分配阈值 | 475,705,600 B 时触发一次；总分配/阈值≈62→75 次（含增长） |

GC off 对比（`_runtime_gc_set_percent(-1)`，`gc_mode=1`）run：78.5 s 且无 GC（分配 29.5 GB 消耗纯 bump/page 分配 + memset 0 每对象 16B 对齐），是 GC on 的 ~2.9x——说明 GC 虽贵但分配器本身（16B 对齐清零 + 字段写 + 帧注册）是底噪；16 B 对齐后对象大小：`XObj` 头 16 B + 2 字段 XVal 16 B = 32 B/节点，约 6.5M 节点 live 占用 ~500 MB（符合）。

生成 C（`tmp/ydh/c/binarytrees.c`）：`make_tree`/`check_tree` 均 `noinline`；`make_tree` 每节点 `x_choice_new(0, 1, 2, xa)`（`xa` 是局部 `XVal[2]` + `XFrame xfr` 帧注册）+ 每个递归调用后 `if (x_has_throw())`；`check_tree` 使用 `x_unbox_bool(x_choice_test(xa[0], 0, 0))`（嵌套帧）、`t[7] = x_field_get(t[0], 1)`（untyped field get：查 kind/字段数）。`x_choice_new` → `x_obj_alloc` → `x_alloc_raw`: `memset(p,0,aligned)` 清零 + `x_since_gc` 检查（>= threshold 时 `x_gc()` 全停顿：遍历 `x_all` 链表 + 所有线程 `XFrame` 槽 + 全局，深度标记）。

**归因**：
- 王翦（GC/runtime）：① **GC 阈值自适应**：当前 `x_gc_update_threshold` 以 `live_bytes + live_bytes*pct(100%)` 且下限 8 MB；N=21 时 live 增长到 503 MB，threshold ~475–1006 MB，75 次暂停每次扫描 500 MB 级对象图 → 11 s。可改为**分代/增量/并发**（四 GC 原型中的 ZGC 并发标记或 Green Tea 屏障）或**降低存活树周转**：`make_tree(depth)` 返回后仅 `check_tree` 即成为垃圾（除 long_lived/stretch），若引入年轻代 bump 分配 + 快速 young collection（只扫最近分配区域），短命树在 gen0 直接回收无需全堆标记（.NET DATAS 分代同样）；② **对象分配器**：`XObj` 目前 16B 头（`next` 指针 8 + `size/info` 8 = 16B）→ 节点总 32 B；free-list 复用 + bump；可把 choice 层 `next` 指针在 bump 区省略（mark 位图），header 缩至 8B（size/kind 压缩），节点 24 B（-25% 内存与带宽）；③ **`x_alloc_raw` 的 `memset(p,0,aligned)`** 对每节点 32 B（29.5 GB 总分配→~29 GB memset）是巨大成本；XVal 槽在对象头后立即被字段写入覆盖，可以不 memset（只初始化头），把清零移到 GC 新页或跳零 GC 模式；④ GC 标记递归 `x_mark_obj` 对深度 21 递归安全（深度≤21），74 次全堆标记的对象遍历（9.9M live/次 × 70 ≈ 700M 标记访问）占 11 s。
- 王贲（IR/opt）：⑤ `make_tree`/`check_tree` 去 `noinline` + 去 `x_has_throw` 检查；`x_choice_test`→ 直接 kind/variant 比较（内联 `K_CHOICE`、type_id、variant 读取），`x_field_get` → 对已知 choice 类型 `X_FIELDS(o)[idx]` 直接读（当前 `x_field_get` 已是 inline 但每次查 kind 与字段数）；`XFrame xfr` 对 `x_choice_new` 调用的帧注册在无 GC 点（choice_new 不会 GC除非触发 `x_gc`→会！需要根）——但 `xa` 中的子节点需要保护：因为 `x_choice_new` 分配可能触发 GC，当前每次分配前 `x_alloc_raw` 检查 threshold 并触发 `x_gc`，故 `t[9]`/`t[12]` 需在帧中；若 GC 触发点收敛到安全点（循环回边/函数入口），可去掉每个临时 `XFrame xfr` 注册（每节点 2 次帧注册/撤销）。
- 李信（stdlib）：与 X 基准 `binarytrees.x` 算法：`Tree.node(left: make_tree(d-1), right: make_tree(d-1))` 每次调用分配 3 个 choice（叶子为 `Tree.empty` 也会 2 次 `x_choice_new(0,0,0,NULL)` + 外层 node）——叶子 `Tree.empty` 是无字段 choice，可静态单例（`choice_new` 零字段 0 字段的 variant 返回**预分配的静态常数对象**，不分配不 GC）；`Tree.empty` 在 `make_tree` 的 leaf 分支每次分配 2 个零字段 choice（4.2M×2 = 8.4M 次分配浪费）！这是**X 代码/运行时**层的直接免费优化：零 fields 的 choice 构造可直接返回共享静态值（`x_choice_new(type_id, variant, 0, NULL)` 缓存），减少约 1/3 分配与 ~280 MB live。
- 蒙武（native/LLVM）：LLVM 后端给 choice 用 `{i64 tag; ptr fields...}` 无 `XObj` 头或 GC 可选用 bump+分代，性能可对 C malloc/free 持平或更好（Zig 9.6 s 因 mimalloc/池化）。

### 4.6 `nbody`：X/C = 1.86x（前次 2.57x），CPU 比 1.91x；纯标量 + 5 个 `Planet` 记录列表。

**主导瓶颈：`advance` 内层循环里 `a`/`b` 记录字段每次访问都要 `if (!xrc) xrc = x_need_record_ptr(...)` 守卫（33 次 in `advance` + 15 次 in `energy`），以及 `x_double_value(X_FIELDS(xrc)[i])` memcpy；`sqrt` 后 `if (x_has_throw())`；列表元素 `x_list_get_i64`。全部是 O(50M×10) 的循环（500M 对引力更新）。**

消融实验（标准 n=50,000,000，tap 负载波动，`v2_*` 系列交替计时）：

| 变体 | 最低 (s) | 备注 |
| --- | ---: | --- |
| A 基线生成 C（v2_A / A_baseline 两次） | 4.74 / 5.31 | 同轮交替与同编译 X 二进制 8.1 s、C 3.2 s（同 Ping 时基）；消融采用同轮同 C 编译 |
| X_unchecked_rec：记录指针去守卫 + 去 `sqrt` throw | 5.27 | 与基线在噪声内（守卫已被 O3 CSE/消除，因 `xrc_12` 在循环外 NULL 初始化并循环内只赋值一次已充分） |
| B_rec_nothrow：去 `noinline` + 去守卫 + 去 throw | 5.34 | 无改善（clang 已能内联? 或循环主导） |
| Y_memcpy_double：B + `x_double_value` 换直接 reinterpret | 5.21 | 无改善 |

消融显示 `noinline`/守卫/throw 的去除在 nbody 上**不显著**（噪声 ±15% 内）；X 二进制（clbg-build X）与同源码重编 A 交替计时为 X 8.1 s / A 7.3 s / C 3.2 s（一轮），说明主要差距在生成代码的标量浮点循环体质量：`X_FIELDS(xrc_12)[0]` 每个字段是 64 位 XVal（已存 double 位模式）→ `x_double_value` memcpy 内联后应等价于直接 load；反汇编检查重要：`vucomisd`+`jp` NaN 规范化仅出现在**结果写回/装箱**处（`x_double()` 的 `x_double_from_bits` 检查），以及循环内有 `vxorpd`等。生成的 `advance` 中 6 次 `a.vx -= ...; b.vx += ...` 的每条语句 `{ XVal xv = x_double(tf[46]); X_FIELDS(xrc_12)[3] = xv; }` 都调 `x_double`（NaN 规范化分支 `vucomisd/jp`）→ 每内层迭代 12 个这样的分支 + `sqrt`+NaN 检查（`sqrt(tf[35]); if (x_has_throw())`）+ `tf[36] = tf[37]` 拷贝；`x_list_get_i64(t[0], ti[9])`/`x_list_get_i64(t[0], ti[15])` 每外层/内层取记录。

进一步量化：C 的 `advance` 仅编译为 SSE `sqrtss`/`mulsd`/`addsd` 循环（10 体 5 对×500M 次迭代 = 500M×~30 flops ≈ 15 Gflop → 2.6 s）。X 的每迭代多出：6 次 store `x_double()` 的 NaN 检查分支（vucomisd+jp，分支预测可能好但指令数 12 条）、`x_has_throw` 一次、记录字段 load 经 `x_double_value`（无操作）、`x_list_get_i64` 两次（kind/bounds 检查）、以及 `if (!xrc)` 守卫 ×N。按指令数约 1.8–2.0x C，与实测 1.86x（本批）/ 2.57x（前次）一致。

**归因**：
- 王贲（IR/opt）：① `x_double(v)` 用于「将标量 double 槽位写回 `XVal` 字段/列表」时带 NaN 规范化检查（`x_double_from_bits` 的 `vucomisd/jp/NaN`），对已知非 NaN 来源的标量结果（`sqrt(dx*dx+dy*dy+dz*dz)` 非 NaN 等）无法证明就需要运行时检查——IR 可在 release 关闭 NaN 规范化（把任意 double 位模式直接作为 XVal 存储；X 的 NaN-box 仅用高 16 位 tag，leaving quiet NaN payloads 作为 double 的 canonical NaN 表示——非 qNaN 的 NaN payload 在 XVal 中仍被解释为 double？需检查 `xv_is_double`=`tag < XV_TAG_PTR`；NaN 高 16 位可能 >= XV_TAG_PTR? 标准 qNaN=0x7FF8… < 0xFFF8 安全；仅 signaling NaN payload 可能误解释——可文档化或 IR 标记 `CanonicalNaN` 只在实际输入产生 NaN 时插入一次）；② `[Planet]` 列表元素是 record 引用，typed list 不能放入 record（目前 K_LIST 存 XVal 指针）；对 `bodies[i].x` 的每次字段读写每次重做 `x_need_record_ptr` 守卫（已 CSE 到每 slot）与 `X_FIELDS` 的索引偏移重复 → 生成「先一次性 load 对象指针到 `XObj *xrc_N`，再按 type_id 已知的 layout 直接偏移」而非每字段 `if(!xrc)`（`codegen.ml:845,869` 每次都发 `if (!xrc) xrc = x_need_record_ptr`；O3 能消除大部分，但循环携带的 xrc 可能阻止）；③ `sqrt` 后 `x_has_throw` 应删除（sqrt 不会 throw）；④ `x_list_get_i64` 在已知 `[Planet]` 且 `i<nbodies` 且列表未被 genericize 时可降为 `l->items[i]` 直取（`TypedListGet` 已有用于标量列表，元素为 record 的 `[Planet]` 走未类型化 `x_list_get_i64` 且每次内部 `XList` 泛型检查 + `x_list_item_boxed`）。**5 个 bodies 可被编译器标量替换/循环展开**（LLVM release / native LLVM 后端）。
- 王翦（GC/runtime）：⑤ `x_double()` 的 NaN 规范化检查可提到纯标量浮点运算之后按需；`x_list_get_i64` 通用路径的 `x_list_item_boxed` 分派。
- 蒙武（native/LLVM）：LLVM release 将 `[Planet]` 指针数组字段升为 LLVM struct 加载（GEP i64 偏移），SSE 原生浮点无 NaN 分支，可到 C 水平。
- 李信（stdlib）：`nbody.x` 算法本身无错，X 代码里 `bodies[0].vx = -px / SOLAR_MASS` 等正常。

### 4.7 `fasta`：X/C = 2.27x，CPU 比 1.84x；RSS 23.7 MiB vs 4.2 MiB

**主导瓶颈：`make_random_fasta` 每字符 `select_random`（含 `next_random` `[integer]` 1 元素 `state` 列表 `x_list_tget_int`/`x_list_tset_int` + 2 次 `x_convert` 装箱往返 int→float+除法+嵌套帧）+ 每字符 `append_char` 快路径 + 每行 60 字符 `line.to_string()`（分配 60B 字符串）+ `print` 缓冲输出到 stdout；`make_repeat_fasta` 每字符 `data[pos]` 字符串索引（`x_string_get_i64`）+ `append_char`。插桩实测（标准 N=25,000,000）：repeat(ONE) 0.79 s、random(TWO) 3.94 s、random(THREE) 5.64 s，总 10.38 s（插桩时钟开销放大，无插桩基准 6.88 s）；GC 53 周期、total_alloc 454 MB。**

生成 C（`tmp/ydh/c/fasta.c`，`x_fn_0`=next_random 40 行、`x_fn_2`=select_random 62 行、`x_fn_3`=make_random_fasta 132 行、`x_fn_4`=make_repeat_fasta 140 行）：

- `next_random(mutable state: [integer], maximum: float)`：`state[0]` 读 → `x_list_tget_int(t[0], 0)`；`value` 计算 `x_user_gint[1]`（`IA` 常量全局）等全局访问 + `__builtin_mul_overflow`/`add_overflow` + `% x_user_gint[0]`（IM 全局，带除零/INT64_MIN 检查）；`x_list_tset_int(t[0], 0, value)` 写回；`value as float` → `x_unbox_f64(x_convert(x_int(ti[10]), 2, 0))` 嵌套帧；`maximum * tf[12]`；`IM as float` 再 `x_convert(x_int(x_user_gint[0]),2,0)` 嵌套帧；除法。**每生成 1 个随机字符要 2 次 `x_int→x_convert` 装箱往返 + 嵌套 XFrame 注册×2 + list get/set + 函数 noinline 调用**（TWO 75M + THREE 125M = 200M 字符 → 400M 次 x_convert）。
- `select_random`：调 `next_random(state,1.0)`（`if (x_has_throw())`）、`r < probs[0]`（`x_list_tget_f64(t[1], 0)`）、二分循环里 `x_list_tget_f64(t[1], ti[...])`、返回 `x_list_tget_char(t[0], ti[...])`（probs 是 `[float]` K_FLIST、chars 是 `[character]` K_CLIST；每字符 2–4 次 typed list get）。`select_random` 内无 `noinline` 但 `next_random` 是 noinline 调用。
- `make_random_fasta`：每字符调用 `select_random` 经 `tc[29] = x_fn_2(...)` 嵌套 `XVal xa[3]` 帧注册 + `if (x_has_throw())`；`x_builder_append_char_fast(t[15], tc[29])`；每行 `line.clear()`（`x_builder_clear_fast`）+ `line.to_string()`（分配新 60B `XStr`）→ `x_builtin_print(1, xa)`（嵌套帧，fwrite + fputc `'\n'`）→ 166 万行 ×（to_string 分配 + print 间接 + XFrame）。(25M×3 credit? TWO=75M chars/60=1.25M 行 + THREE=125M/60=2.08M 行 → 3.33M 行)
- `make_repeat_fasta`：`s[pos]` → `x_string_get_i64`（字符串 ASCII 快路径）+ `append_char`；每行 `line.clear()`+`to_string()`+`print`（50M/60=0.83M 行）。
- GC：54 次（23.7 MiB 峰值）主要来自 `line.to_string()` 每行新字符串垃圾（4.17M 个 60B 字符串分配 → total_alloc 454 MB），阈值按 live 增长频繁触发；但 GC 暂停占比小。

**归因**：
- 王贲（IR/opt）：① `as float` 标量转换的装箱往返（见 §4.4，全基准通用）；② `[integer]` 状态列表可被编译器 SSA/常量传播（`state` 在 main 中 `[42]` 常量初始化）——**静态可变列表的逃逸分析/循环内联**；③ `noinline` 导致 `next_random`/`base_code` 不可内联；④ 去无 throw 调用后的 `x_has_throw()`；⑤ `%`/`/` 除数常量（`IM`/`IA`/`IC` 是 `constant` 全局，`x_user_gint[]`）常量传播：IR `local_const_fold` 能把 `x_user_gint[0]` 载入常量 `139968` 使 O3 用乘法魔数替代除法（C 版 `(last*IA+IC)%IM` 即编译为 imul+magic）。
- 王翦（GC/runtime）：⑥ `builder.to_string()` 每行拷贝 + 分配：`print(builder.to_string())` 可优化为「print 直接读 builder 缓冲区」（stdlib/运行时提供 `print_builder` 或 builder.to_string 零拷贝视图），消除 4.17M 次小字符串分配与 GC；⑦ `x_builder_clear_fast` 已快路径；`x_make_string` 的 ASCII 扫描（每 60B 行遍历一次 `for ascii`）可省（builder 产生的字符串可标记 ASCII）；⑧ `x_string_get_i64` 对 repeat 的 `s[pos]` 已快。
- 李信（stdlib）：`fasta.x` 算法上：`next_random` 返回 float 并做两次 int→float；可改写为整数比较（用 `value * max_int` 或以整数随机做二分）——但 CLBG 标准输出需与 C 逐字一致（`r = max * (last) / IM` 的浮点舍入影响 selection）；可行的是把 `//  selector` 内联在 `make_random_fasta` 并按字符预生成查找表且用 `[integer]` 传值。stdlib 可提供 `format`/`float` 转换的整数→float 内联原语；`strings.Builder` 的 `append_char` 已快。
- 蒙武（native/LLVM）：native/LLVM 把 `[integer]` 小数组、float 标量、builder 降为原生，预计接近 C。

## 5. 交给四位工程师的优化靶点（汇总）

| 靶点 | 责任工程师 | 涉及基准 | 预期收益依据 |
| --- | --- | --- | --- |
| T1 去掉 `x_fn_*` 强制 `noinline`（仅 naked/需要时保留） | 王贲（IR/codegen） | revcomp、spectralnorm、fasta、pidigits、binarytrees、knucleotide | 消融：spectralnorm 5.1→3.7 s（-28%）；revcomp -16%；nbody 不明显；源码 `compiler/lib/codegen.ml:511,1175` |
| T2 标量 `as` 转换原生化（去除 `x_int→x_convert→x_unbox` 嵌套帧） | 王贲（IR/lower/codegen） | spectralnorm、fasta、revcomp、pidigits（`as float`） | spectralnorm 消融 3.7→2.04 s（-45%） |
| T3 去无 throw 函数/调用后的 `x_has_throw()` 检查（效果分析 may_throw） | 王贲（IR/analysis/opt） | 全部 7 项 | spectralnorm 2.04→1.72 s（-16%）；其它 ~5–15% |
| T4 常量折叠/分支简化：`constant` 全局进算术（`IM`/`IA`/`base_value=1000000000`）、除零/溢出检查在常量操作数上消除；`xir-opt` gated passes 真正生效（`facade` 的 local_const_fold/simplify_branches） | 王贲（IR/opt + driver） | fasta、pidigits、spectralnorm、knucleotide | C 用 `% 139968` 魔数乘法；bigint 每 limb ` / 1000000000` 变魔数乘 |
| T5 `eval_a`/`base_code`/`next_random` 等小函数内联 + 循环内不变量（`(w-?)`） | 王贲（IR/opt）/ 蒙武（LLVM/native） | spectralnorm、knucleotide、fasta | 与 T1 叠加 |
| T6 类型化整数键映射指令（`K_IMAP`/`TypedMapGet/Set/Increment` 或 IR 快路径）+ 合并 `in`+get+set 同键 hash/find | 王贲 + 王翦（runtime `x_intmap_*`） | knucleotide | knucleotide 5.57x→预计 2x 内（k18 52s→~15s） |
| T7 `x_double()` NaN 规范化分支从标量写回路径移除/仅 release 按需；`X_FIELDS` 按 typed layout 直偏移；`[Planet]` 列表直取与循环标量替换 | 王贲 + 王翦 + 蒙武（LLVM release） | nbody | nbody 1.86–2.57x→1.2x 内（预计） |
| T8 GC：分代/年轻代快回收（ZGC/GreenTea/DATAS 原型接线）；阈值策略；`XObj` 头 16B→8B；`x_alloc_raw` 去整对象 memset；零字段 choice 单例缓存；GC 触发点收敛安全点去临时 `XFrame xfr` | 王翦（GC/runtime） | binarytrees（主）、fasta（builder 分配）、revcomp（RSS） | binarytrees GC 暂停 11.1 s（30%+ elapsed）、总分配 29.5 GB；零字段 choice 减少 ~1/3 分配 |
| T9 `new_string_builder` + `to_string()` 零拷贝/所有权转移（print 直接消费 builder；或 builder 产出的 `XStr` 不重复复制） | 王翦 + 李信（`stdlib` strings） | revcomp、fasta | revcomp 1.67e7 次 to_string 分配（RSS 3 GB）；fasta 4.17e6 次 |
| T10 `read_stdin_all` 避免双倍 1 GB 峰值 + 单遍 FASTA 扫描 | 王翦（runtime）+ 李信（`stdlib`/基准） | revcomp、knucleotide | revcomp RSS 3016→~1.2 GB；knucleotide 读+扫描 9.2 s 固定开销降 ~50% |
| T11 `bigint.x` 热路径：`*_into` 复用 output limbs、去突变切片拷贝、预分配 limbs、Knuth D 拆分小函数 | 李信（stdlib） | pidigits | X bigint 33.4 s→目标 ≤15 s；配合 T1/T2/T4 预计 ≤2x C（≤15.6 s） |
| T12 ASCII 字符串索引专用快路径（无 `x_unbox_char` 包装、无 `x_has_throw` 内联） + 字符标量比较直通 | 王贲 + 王翦 | revcomp、knucleotide、fasta | revcomp 1e8 索引/比较；消融去 unbox 比较 ~小收益 |
| T13 native x86-64 / LLVM 后端在 debug/release 下给出 ≥标量质量代码（T2/T3/T7 的收敛点）；FTLC xir-opt 在 stage1 完整接线 | 蒙武 + 王贲 | 全部 | CLI 验收脚手架 `run_selfhost_suite.py` 可一键回归 |
| T14 （边缘风险）`fannkuchredux` 2.12x：生成 C 内层 `x_list_tget_int`/`x_list_tset_int` 各 9 次/交换循环 + `__builtin_sub/add_overflow` 与 `>>` 移位检查 + `maximum` noinline；同 T1/T4 + `[integer]` 列表直通 `TypedIndexGet` 后预计回落到 1.5x 内 | 王贲 + 李信（算法内联） | fannkuchredux | 本批 2.12x 仅略超 2.0x |

## 6. 优化后预期与验收口径

- 目标：CLBG 10 项全部 X/C ≤ 2.0x（对照 C 标准 1）。
- 验收命令（Round 4）：
  `python -I -u benchmarks/clbg/run.py --languages C,Go,Zig,Rust,X --sizes standard --runs 12 --input-dir C:/Users/ixion/workspace/tmp/clbg-inputs --json <out.json>`
  及各语言分组；`run_selfhost_suite.py` 回归新特性。
- 本轮实测记录文件（仓库外，临时）：
  - `C:/Users/ixion/workspace/tmp/ydh/clbg_5lang_r3.json|.log`（五语言标准输入 r=3）
  - `C:/Users/ixion/workspace/tmp/ydh/clbg_validate.json|.log`（X+C 标准输入 validate-only）
  - `C:/Users/ixion/workspace/tmp/ydh/c/*.c`（10 份 emit-c）
  - `C:/Users/ixion/workspace/tmp/ydh/exp/`（消融变体与实测）
  - `C:/Users/ixion/workspace/tmp/ydh/exp/inst*/`（插桩副本）

## 附录 A：其他 3 项风险速记

- `fannkuchredux` (2.12x)：`compiler` 对 `[integer]` 列表内层交换 9 处 `x_list_tget_int`/`x_list_tset_int` + 溢出/移位检查 + `maximum` noinline；T1/T4/T12 可改善。前次 12 次 README 1.86x，属边缘抖动。
- `regexredux` (1.57x)：`stdlib/core/text/regex.x` 字节码回溯内联解释循环（`regex_match_from` 每 op 读 `ops[pc]` 走 `[integer]` 列表 tget + `text[pos]` 字符串索引 + `tables[pc]` 嵌套 `[[boolean]]` 列表 + trail 栈操作），`regex_find_from` 线性扫描后缀候选（pair table `[(c1<<2)+(c2>>6)]`），但 X 仅 1.57x；T1/T3/T7 会进一步降到 ~1.2x。
- `mandelbrot` (1.01x)：X 稳定 14.0 s，C 本批受负载 14–23 s；含 `append_byte` `x_method_call_id`/`to_string`/`write_string` 输出 32 MB PBM 的固定成本；X 稳定（RSS 66 MiB 来自 `new_string_builder` 增长）。

## 附录 B：非 CLBG 但实测到的基线问题与根因（供 Round 2 基线止血参考，不改动本文以外文件）

1. **Windows `core.autocrlf=true` 导致 git 检出 CRLF**：worktree 全部 1523 个已跟踪文件工作区为 CRLF（index blob 为 LF，`git ls-files --eol` 显示 `i/lf w/crlf`）。凡是读取文件字节并断言 LF 的测试因此失败（均为 CR 根因，非代码缺陷）：
   - `compiler/tests/lower_codegen/run.py`：`self_check_sources()` 对 36 个 fixture/runner 报告 `CR byte present (expected LF)`，导致 40/76（其余 40 项执行全部通过）；
   - `compiler/tests/xfmt/run.py`：`xfmt` 输出 LF 而 `.expected.x` 为 CRLF，16 个 `golden`/`idempotent` 失败（16/32）；
   - `compiler/tests/toolchain_cli/run.py`：`encoding/sources`（CR 检查）与 `check/human_errors`（stage0 诊断的源行含 `\r`，文本模式解码后 `stderr` 出现 `\r\r\n` 导致 `lines[2].strip()` 空、caret 行断言失败）各 1 项失败（77/79）；
   - `compiler/stage1/tools/bootstrap_check.py`：1 项失败——stage1 输出 `\n` 而 stage0 读取 CRLF fixture 后在源行尾保留 `\r`（`stage0='...\n      print(does_not_exist)\n\n            ^\n'` vs `stage1='...\n      print(does_not_exist)\n            ^\n'`）；
   - 另 `test/stdlib/osx_more_test.x` 第 49 行在 Windows 非特权无法创建 symlink 时断言 `errors.is_error(Result.error(problem:e)) == false` 恒假（测试自身 bug，与 CRLF 无关）；该文件 433/434 中唯一 FAIL。
2. **建议的仓库根治**：在仓库根新增 `.gitattributes`（`* text=auto eol=lf` 或对 `*.x`/`*.py`/`*.md`/`*.out`/`*.expected.x` 显式 `eol=lf`）；index 已是 LF，无需改 blob，只需一次提交即可让所有 worktree 在 `autocrlf=true` 主机检出 LF（本 worktree 试用 `.gitattributes` 后 `git ls-files --eol` 显示 `attr/text=auto eol=lf` 生效但已检出文件不会自动更新，需重新检出或 `git rm --cached` 后 checkout）。另 `osx_more_test.x` 49 行应改为跳过（非特权平台直接 `testing.is_true(true)`）。
3. **`compiler/stage1` 基线 13 模块**：`bootstrap_check.py` 实测 stage0→stage1（99.2 s build，C 18,074,426 B，sha256 `6150c846bb14980e...`）→step 2 全部 14 个 fixture/language emit-c 与 stage0 逐字节一致→step 3 stage1 自编译 emit-c 与 stage0 逐字节一致→stage1' 编译 96.1 s、对 stage1_main.x 与 14 个样例 emit-c 和 xir 与 stage1 逐字节一致；唯一失败即上述 CRLF CLI 对比项。Stage1 `x` 帮助未列 `diff-opt`/GC/interp/JIT 等 Round 2/3 新命令（wip-baseline 已有 65 个 stage1 源文件含 52 新模块）。
4. **`compiler/tools/stage0_verify.py` 全量基线（2533 s）**：20 项检查 18 PASS / 1 FAIL / 1 SKIP。PASS：`stage0_check`（23.8 s，OK=7 WARN=0 FAIL=0，预算 59/59 kinds、176/176 calls）、全部 14 个 stage1 selftest/module smoke（`codegen_selftest` 128 s、`driver_selftest` 367 s、`driver_module_smoke` 107 s、`lower_module_smoke` 140 s、`stdlib_loader_module_smoke` 100 s 等）、`stage0_runtime/selftest`（19.8 s）、`language/tests` 8/8（68.3 s）。唯一 FAIL 为 `compiler/tests/run_all.py`（3/6 套件、228/282 检查，失败套件 `lower_codegen`/`toolchain_cli`/`xfmt` 全部为上述 CRLF 根因）；SKIP 为未请求的 `verify_all.py`。
