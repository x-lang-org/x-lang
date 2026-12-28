# X 工具链逐项对应表：C（clang 22 驱动 + binutils 伴随工具）

> 审计日期：2026-12-24 · 基线：clang 22.1.8 (zig cc) + GNU binutils ar/ranlib/nm/objdump/strip (msys64 ucrt64) · 由 `compiler/tools/toolchain_coverage/gen_tables.py` 从 `data/c_inventory.json` 与 `map_c.py` 生成；请勿手工编辑。

- 来源项总数：**1403**
- 有 X 对应（✅）：**147**
- 未覆盖缺口（☐）：**959**
- 非目标/不适用（—）：**297**
- 覆盖率（✅/(✅+☐)，不含非目标）：**13.29%**（147/1106）

状态口径：**✅** 表示 X 工具链已有经 `x_cli_catalog.py` 登记并由 `compiler/tests/toolchain_cli/run.py` 或 stage1 parity 验证的对应；**☐** 为尚未实现/未核对的缺口；**—** 为非目标或不适用（说明列逐条给出理由，不计入覆盖率分母）。

## 统计

| 类别 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 总计 | 1403 | 147 | 959 | 297 |

### 按类型

| 类型 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 命令 (`command`) | 6 | 6 | 0 | 0 |
| 选项 (`option`) | 1397 | 141 | 959 | 297 |

### 分组分布

| 分组 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| `ar` | 32 | 18 | 0 | 14 |
| `clang` | 1225 | 93 | 959 | 173 |
| `nm` | 38 | 18 | 0 | 20 |
| `objdump` | 69 | 9 | 0 | 60 |
| `ranlib` | 8 | 2 | 0 | 6 |
| `strip` | 31 | 7 | 0 | 24 |

## 完整项表（1403 行）

| 状态 | 分组 | 来源项 | 类型 | X 对应 | 说明 |
| --- | --- | --- | --- | --- | --- |
| ✅ | `ar` | `--output` | 选项 | `x ar -o` | Adjusted: GNU ar --output=DIRNAME sets the extraction directory; x ar -o <dir>/--output <dir> does the same. |
| — | `ar` | `--plugin` | 选项 | — | GNU ar 插件（BFD plugin）机制，X 原生归档器不加载外部插件，非目标 |
| — | `ar` | `--record-libdeps` | 选项 | — | GNU ar 的 --record-libdeps 记录链接依赖文本（GNU 扩展），X 归档器不写该扩展，非目标 |
| — | `ar` | `--target` | 选项 | — | GNU ar 的 --target=BFDNAME 选择 BFD 目标格式；X 归档器只处理 COFF/ELF64 成员，非目标 |
| — | `ar` | `--thin` | 选项 | — | thin archive（只存路径引用）需要外部文件系统布局，X 归档器只写自包含归档，非目标 |
| — | `ar` | `@<file>` | 选项 | — | GNU ar 的 @file 响应文件语法，X 原生归档器不支持响应文件，非目标 |
| — | `ar` | `[a]` | 选项 | — | GNU ar 的 [a]/[b]/[i] 位置修饰符（按成员名定位插入点），X 归档器按追加/替换语义处理，非目标 |
| — | `ar` | `[b]` | 选项 | — | GNU ar 的 [a]/[b]/[i] 位置修饰符（按成员名定位插入点），X 归档器按追加/替换语义处理，非目标 |
| ✅ | `ar` | `[c]` | 选项 | `x ar r` | Adjusted: GNU ar [c] suppresses the create warning; x ar r/rc/rcs creates the archive silently. |
| ✅ | `ar` | `[D]` | 选项 | `x ar --deterministic` | Adjusted: GNU ar [D] zeroes timestamps/uids/gids (default); x ar is deterministic by default (--deterministic / D modifier). |
| — | `ar` | `[f]` | 选项 | — | GNU ar 的 [f] 截断长文件名修饰符，X 归档器保留完整成员名，非目标 |
| — | `ar` | `[l <text> ]` | 选项 | — | GNU ar 的 [l] 记录库依赖文本（GNU 扩展），非目标 |
| — | `ar` | `[N]` | 选项 | — | GNU ar 的 [N] 选择同名成员实例计数，X 归档器按成员名替换，非目标 |
| ✅ | `ar` | `[O]` | 选项 | `x ar t` | Adjusted: GNU ar [O] shows member offsets; x ar t lists member names (offsets are not printed). |
| ✅ | `ar` | `[o]` | 选项 | `x ar x` | Adjusted: GNU ar [o] preserves original dates on extraction; x ar x writes extracted members with current timestamps. |
| — | `ar` | `[P]` | 选项 | — | GNU ar 的 [P] 全路径名匹配修饰符，X 归档器按 basename 匹配成员，非目标 |
| ✅ | `ar` | `[S]` | 选项 | `x ar r` | Adjusted: GNU ar [S] skips the symbol index; x ar always writes the symbol index (no -S switch). |
| ✅ | `ar` | `[s]` | 选项 | `x ar s` | Adjusted: GNU ar [s] creates the archive index; x ar s rebuilds the symbol index (ranlib equivalent). |
| — | `ar` | `[T]` | 选项 | — | GNU ar 的 [T]（已废弃，等同 --thin），非目标 |
| ✅ | `ar` | `[U]` | 选项 | `x ar U` | Adjusted: GNU ar [U] uses real timestamps/uids/gids; x ar U disables deterministic mode. |
| — | `ar` | `[u]` | 选项 | — | GNU ar 的 [u] 仅替换较新成员（按时间戳），X 归档器为确定性输出不比较时间戳，非目标 |
| ✅ | `ar` | `[V]` | 选项 | `x ar --version` | Adjusted: GNU ar [V] prints the version; x ar -V/--version prints the version. |
| ✅ | `ar` | `[v]` | 选项 | `x ar -v` | Adjusted: GNU ar [v] is verbose; x ar -v/--verbose prints member operations. |
| ✅ | `ar` | `ar` | 命令 | `x ar` | Native pure-X ar: create/list/extract/delete/print GNU-format archives with symbol index (no external ar/ranlib). |
| ✅ | `ar` | `d` | 选项 | `x ar d` | Adjusted: GNU ar d deletes members; x ar d deletes the named members. |
| — | `ar` | `m[ab]` | 选项 | — | GNU ar 的 m 移动成员操作，X 归档器不提供成员重排，非目标 |
| ✅ | `ar` | `p` | 选项 | `x ar p` | Adjusted: GNU ar p prints member contents to stdout; x ar p prints the selected members' bytes. |
| ✅ | `ar` | `q[f]` | 选项 | `x ar q` | Adjusted: GNU ar q appends members quickly; x ar q appends members to the end of the archive. |
| ✅ | `ar` | `r[ab][f][u]` | 选项 | `x ar r` | Adjusted: GNU ar r replaces/inserts members; x ar r/rc/rcs replaces or appends members. |
| ✅ | `ar` | `s` | 选项 | `x ar s` | Adjusted: GNU ar s acts as ranlib; x ar s rebuilds the symbol index. |
| ✅ | `ar` | `t[O][v]` | 选项 | `x ar t` | Adjusted: GNU ar t lists members; x ar t lists member names (--json for machine output). |
| ✅ | `ar` | `x[o]` | 选项 | `x ar x` | Adjusted: GNU ar x extracts members; x ar x extracts into the current directory or -o <dir>. |
| ✅ | `clang` | `-###` | 选项 | `x build -n` | Adjusted: clang -### prints the commands without running them; x build -n/--dry-run runs the frontend and codegen, prints the C compiler command line, and neither executes it nor writes outputs. |
| ☐ | `clang` | `--analyze` | 选项 | — |  |
| ☐ | `clang` | `--analyzer-output` | 选项 | — |  |
| ☐ | `clang` | `--config` | 选项 | — |  |
| — | `clang` | `--cuda-compile-host-device` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--cuda-device-only` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--cuda-feature` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--cuda-host-only` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--cuda-include-ptx` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--cuda-noopt-device-debug` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--cuda-path` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--cuda-path-ignore-env` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--dxv-path` | 选项 | — | HLSL/DXC/SPIR-V shader option; outside X language scope. |
| ☐ | `clang` | `--embed-dir` | 选项 | — |  |
| ☐ | `clang` | `--emit-extension-symbol-graphs` | 选项 | — |  |
| ☐ | `clang` | `--emit-static-lib` | 选项 | — |  |
| ☐ | `clang` | `--end-no-unused-arguments` | 选项 | — |  |
| ☐ | `clang` | `--extract-api-ignores` | 选项 | — |  |
| ☐ | `clang` | `--gcc-install-dir` | 选项 | — |  |
| ☐ | `clang` | `--gcc-toolchain` | 选项 | — |  |
| ☐ | `clang` | `--gcc-triple` | 选项 | — |  |
| — | `clang` | `--gpu-bundle-output` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--gpu-instrument-lib` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--gpu-max-threads-per-block` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `--help-hidden` | 选项 | — |  |
| — | `clang` | `--hip-device-lib` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--hip-link` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--hip-path` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--hip-version` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--hipspv-pass-plugin` | 选项 | — | HLSL/DXC/SPIR-V shader option; outside X language scope. |
| — | `clang` | `--hipstdpar` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--hipstdpar-interpose-alloc` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--hipstdpar-path` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--hipstdpar-prim-path` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--hipstdpar-thrust-path` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--libclc-lib` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| ☐ | `clang` | `--libomptarget-amdgcn-bc-path` | 选项 | — |  |
| ☐ | `clang` | `--libomptarget-amdgpu-bc-path` | 选项 | — |  |
| ☐ | `clang` | `--libomptarget-nvptx-bc-path` | 选项 | — |  |
| ☐ | `clang` | `--libomptarget-spirv-bc-path` | 选项 | — |  |
| — | `clang` | `--no-cuda-include-ptx` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--no-cuda-version-check` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `--no-default-config` | 选项 | — |  |
| — | `clang` | `--no-gpu-bundle-output` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--no-offload-arch` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--no-offload-inc` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--no-offload-new-driver` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--no-offloadlib` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `--no-system-header-prefix` | 选项 | — |  |
| ☐ | `clang` | `--no-wasm-opt` | 选项 | — |  |
| — | `clang` | `--offload` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-arch` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-arch-tool` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-compress` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-device-only` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-host-device` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-host-only` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-inc` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-jobs` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-link` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-new-driver` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offload-targets` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `--offloadlib` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `--precompile` | 选项 | — |  |
| ☐ | `clang` | `--pretty-sgf` | 选项 | — |  |
| — | `clang` | `--ptxas-path` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `--rocm-device-lib-path` | 选项 | — |  |
| ☐ | `clang` | `--rocm-path` | 选项 | — |  |
| ☐ | `clang` | `--start-no-unused-arguments` | 选项 | — |  |
| ☐ | `clang` | `--symbol-graph-dir` | 选项 | — |  |
| ☐ | `clang` | `--system-header-prefix` | 选项 | — |  |
| ✅ | `clang` | `--target` | 选项 | `x build --target` | Target triple: x build --target (adjusted: only host plus the 5 listed triples are accepted; arbitrary clang target/feature syntax is not). |
| ☐ | `clang` | `--verify-debug-info` | 选项 | — |  |
| ✅ | `clang` | `--version` | 选项 | `x version` | Prints the compiler version; X exposes x version (also --version alias). |
| ☐ | `clang` | `--warning-suppression-mappings` | 选项 | — |  |
| ☐ | `clang` | `--wasm-opt` | 选项 | — |  |
| ☐ | `clang` | `-B` | 选项 | — |  |
| ☐ | `clang` | `-b` | 选项 | — |  |
| ☐ | `clang` | `-C` | 选项 | — |  |
| ✅ | `clang` | `-c` | 选项 | `x build -c` | Adjusted: clang -c stops after preprocessing/compile/assemble; x build -c generates C23 and invokes the external C compiler with -c to produce an object file (no link), default <base>.o (also --compile-only). |
| ☐ | `clang` | `-CC` | 选项 | — |  |
| — | `clang` | `-cl-denorms-are-zero` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-ext` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-fast-relaxed-math` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-finite-math-only` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-fp32-correctly-rounded-divide-sqrt` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-kernel-arg-info` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-mad-enable` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-no-signed-zeros` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-no-stdinc` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-opt-disable` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-single-precision-constant` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-std` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-strict-aliasing` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-uniform-work-group-size` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| — | `clang` | `-cl-unsafe-math-optimizations` | 选项 | — | OpenCL-only clang option; X does not target OpenCL. |
| ☐ | `clang` | `-clangir-disable-passes` | 选项 | — |  |
| ☐ | `clang` | `-clangir-disable-verifier` | 选项 | — |  |
| — | `clang` | `-cuid` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-cxx-isystem` | 选项 | — | C++-only clang option; X does not implement C++. |
| ✅ | `clang` | `-D` | 选项 | `x build -D / x run -D` | Adjusted: clang -D defines a C preprocessing macro; x build/run -D <macro> (also -D<macro>) validates a non-empty macro and forwards -D <macro> to the external C compiler before the generated C input (X has no preprocessor; the define affects only the generated C compilation). |
| ☐ | `clang` | `-darwin-target-variant` | 选项 | — |  |
| ☐ | `clang` | `-darwin-target-variant-triple` | 选项 | — |  |
| ☐ | `clang` | `-dD` | 选项 | — |  |
| ☐ | `clang` | `-dependency-dot` | 选项 | — |  |
| ☐ | `clang` | `-dependency-file` | 选项 | — |  |
| ☐ | `clang` | `-dI` | 选项 | — |  |
| ☐ | `clang` | `-dM` | 选项 | — |  |
| ☐ | `clang` | `-dsym-dir` | 选项 | — |  |
| ☐ | `clang` | `-dumpdir` | 选项 | — |  |
| ☐ | `clang` | `-dumpmachine` | 选项 | — |  |
| ☐ | `clang` | `-dumpversion` | 选项 | — |  |
| ✅ | `clang` | `-E` | 选项 | `x cc -E` | Adjusted: clang -E runs the preprocessor only; x cc -E forwards -E to the host C compiler (x cc is the C driver, not the X compiler). |
| ☐ | `clang` | `-emit-ast` | 选项 | — |  |
| ☐ | `clang` | `-emit-cir` | 选项 | — |  |
| ☐ | `clang` | `-emit-interface-stubs` | 选项 | — |  |
| ☐ | `clang` | `-emit-llvm` | 选项 | — |  |
| ☐ | `clang` | `-emit-merged-ifs` | 选项 | — |  |
| ☐ | `clang` | `-emit-symbol-graph` | 选项 | — |  |
| ☐ | `clang` | `-extract-api` | 选项 | — |  |
| ☐ | `clang` | `-F` | 选项 | — |  |
| ☐ | `clang` | `-faapcs-bitfield-load` | 选项 | — |  |
| ☐ | `clang` | `-faapcs-bitfield-width` | 选项 | — |  |
| ☐ | `clang` | `-faarch64-jump-table-hardening` | 选项 | — |  |
| ☐ | `clang` | `-faddrsig` | 选项 | — |  |
| ☐ | `clang` | `-falign-loops` | 选项 | — |  |
| — | `clang` | `-faligned-allocation` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-falloc-token-max` | 选项 | — |  |
| ☐ | `clang` | `-fallow-editor-placeholders` | 选项 | — |  |
| ☐ | `clang` | `-fallow-runtime-check-skip-hot-cutoff` | 选项 | — |  |
| ☐ | `clang` | `-faltivec-src-compat` | 选项 | — |  |
| ☐ | `clang` | `-fansi-escape-codes` | 选项 | — |  |
| ☐ | `clang` | `-fapinotes` | 选项 | — |  |
| ☐ | `clang` | `-fapinotes-modules` | 选项 | — |  |
| — | `clang` | `-fapinotes-swift-version` | 选项 | — | Swift-specific clang option; outside X language scope. |
| ☐ | `clang` | `-fapple-kext` | 选项 | — |  |
| ☐ | `clang` | `-fapple-link-rtlib` | 选项 | — |  |
| ☐ | `clang` | `-fapple-pragma-pack` | 选项 | — |  |
| ☐ | `clang` | `-fapplication-extension` | 选项 | — |  |
| ☐ | `clang` | `-fapprox-func` | 选项 | — |  |
| ☐ | `clang` | `-fassume-nothrow-exception-dtor` | 选项 | — |  |
| ☐ | `clang` | `-fasync-exceptions` | 选项 | — |  |
| ☐ | `clang` | `-fatomic-fine-grained-memory` | 选项 | — |  |
| ☐ | `clang` | `-fatomic-ignore-denormal-mode` | 选项 | — |  |
| ☐ | `clang` | `-fatomic-remote-memory` | 选项 | — |  |
| ☐ | `clang` | `-fauto-import` | 选项 | — |  |
| ☐ | `clang` | `-fbasic-block-address-map` | 选项 | — |  |
| ☐ | `clang` | `-fbasic-block-sections` | 选项 | — |  |
| ☐ | `clang` | `-fbinutils-version` | 选项 | — |  |
| ☐ | `clang` | `-fblocks` | 选项 | — |  |
| ☐ | `clang` | `-fborland-extensions` | 选项 | — |  |
| ☐ | `clang` | `-fbuild-session-file` | 选项 | — |  |
| ☐ | `clang` | `-fbuild-session-timestamp` | 选项 | — |  |
| ☐ | `clang` | `-fbuiltin-module-map` | 选项 | — |  |
| — | `clang` | `-fc++-abi` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-fc++-static-destructors` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fcall-saved-x10` | 选项 | — |  |
| ☐ | `clang` | `-fcall-saved-x11` | 选项 | — |  |
| ☐ | `clang` | `-fcall-saved-x12` | 选项 | — |  |
| ☐ | `clang` | `-fcall-saved-x13` | 选项 | — |  |
| ☐ | `clang` | `-fcall-saved-x14` | 选项 | — |  |
| ☐ | `clang` | `-fcall-saved-x15` | 选项 | — |  |
| ☐ | `clang` | `-fcall-saved-x18` | 选项 | — |  |
| ☐ | `clang` | `-fcall-saved-x8` | 选项 | — |  |
| ☐ | `clang` | `-fcall-saved-x9` | 选项 | — |  |
| ☐ | `clang` | `-fcaret-diagnostics-max-lines` | 选项 | — |  |
| ✅ | `clang` | `-fcf-protection` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| — | `clang` | `-fchar8_t` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-fcheck-new` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fclang-abi-compat` | 选项 | — |  |
| ☐ | `clang` | `-fclangir` | 选项 | — |  |
| ☐ | `clang` | `-fcodegen-data-generate` | 选项 | — |  |
| ☐ | `clang` | `-fcodegen-data-use` | 选项 | — |  |
| ☐ | `clang` | `-fcolor-diagnostics` | 选项 | — |  |
| ☐ | `clang` | `-fcomment-block-commands` | 选项 | — |  |
| ✅ | `clang` | `-fcommon` | 选项 | `x build -fcommon / x run -fcommon` | Adjusted: forwards -fcommon to the external C compiler before the generated C input (place uninitialized C globals in a common block). |
| ☐ | `clang` | `-fcomplete-member-pointers` | 选项 | — |  |
| ☐ | `clang` | `-fcomplex-arithmetic` | 选项 | — |  |
| ☐ | `clang` | `-fconstexpr-backtrace-limit` | 选项 | — |  |
| ☐ | `clang` | `-fconstexpr-depth` | 选项 | — |  |
| ☐ | `clang` | `-fconstexpr-steps` | 选项 | — |  |
| ☐ | `clang` | `-fconvergent-functions` | 选项 | — |  |
| — | `clang` | `-fcoro-aligned-allocation` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-fcoroutines` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fcoverage-compilation-dir` | 选项 | — |  |
| ☐ | `clang` | `-fcoverage-mapping` | 选项 | — |  |
| ☐ | `clang` | `-fcoverage-mcdc` | 选项 | — |  |
| ☐ | `clang` | `-fcoverage-prefix-map` | 选项 | — |  |
| ☐ | `clang` | `-fcrash-diagnostics` | 选项 | — |  |
| ☐ | `clang` | `-fcrash-diagnostics-dir` | 选项 | — |  |
| ☐ | `clang` | `-fcs-profile-generate` | 选项 | — |  |
| ☐ | `clang` | `-fcuda-short-ptr` | 选项 | — |  |
| ☐ | `clang` | `-fcx-fortran-rules` | 选项 | — |  |
| ☐ | `clang` | `-fcx-limited-range` | 选项 | — |  |
| — | `clang` | `-fcxx-exceptions` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-fcxx-modules` | 选项 | — | C++-only clang option; X does not implement C++. |
| ✅ | `clang` | `-fdata-sections` | 选项 | `x build -fdata-sections / x run -fdata-sections` | Adjusted: forwards -fdata-sections to the external C compiler before the generated C input (place each data item in its own section). |
| ☐ | `clang` | `-fdebug-compilation-dir` | 选项 | — |  |
| ☐ | `clang` | `-fdebug-default-version` | 选项 | — |  |
| ☐ | `clang` | `-fdebug-info-for-profiling` | 选项 | — |  |
| ☐ | `clang` | `-fdebug-macro` | 选项 | — |  |
| ☐ | `clang` | `-fdebug-prefix-map` | 选项 | — |  |
| ☐ | `clang` | `-fdebug-ranges-base-address` | 选项 | — |  |
| ☐ | `clang` | `-fdebug-types-section` | 选项 | — |  |
| ☐ | `clang` | `-fdeclspec` | 选项 | — |  |
| ☐ | `clang` | `-fdefer-ts` | 选项 | — |  |
| ☐ | `clang` | `-fdefine-target-os-macros` | 选项 | — |  |
| ☐ | `clang` | `-fdelayed-template-parsing` | 选项 | — |  |
| ✅ | `clang` | `-fdelete-null-pointer-checks` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fdevirtualize-speculatively` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-absolute-paths` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-color` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-hotness-threshold` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-misexpect-tolerance` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-parseable-fixits` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-print-source-range-info` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-show-hotness` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-show-note-include-stack` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-show-option` | 选项 | — |  |
| ☐ | `clang` | `-fdiagnostics-show-template-tree` | 选项 | — |  |
| ☐ | `clang` | `-fdigraphs` | 选项 | — |  |
| ☐ | `clang` | `-fdirect-access-external-data` | 选项 | — |  |
| ☐ | `clang` | `-fdisable-block-signature-string` | 选项 | — |  |
| ☐ | `clang` | `-fdiscard-value-names` | 选项 | — |  |
| ☐ | `clang` | `-fdollars-in-identifiers` | 选项 | — |  |
| ☐ | `clang` | `-fdriver-only` | 选项 | — |  |
| ☐ | `clang` | `-fdwarf-exceptions` | 选项 | — |  |
| — | `clang` | `-fdx-rootsignature-define` | 选项 | — | HLSL/DXC/SPIR-V shader option; outside X language scope. |
| — | `clang` | `-fdx-rootsignature-version` | 选项 | — | HLSL/DXC/SPIR-V shader option; outside X language scope. |
| ☐ | `clang` | `-feliminate-unused-debug-types` | 选项 | — |  |
| ☐ | `clang` | `-fembed-bitcode` | 选项 | — |  |
| ☐ | `clang` | `-fembed-bitcode-marker` | 选项 | — |  |
| ☐ | `clang` | `-fembed-offload-object` | 选项 | — |  |
| ☐ | `clang` | `-femit-all-decls` | 选项 | — |  |
| ☐ | `clang` | `-femit-compact-unwind-non-canonical` | 选项 | — |  |
| ☐ | `clang` | `-femit-dwarf-unwind` | 选项 | — |  |
| ☐ | `clang` | `-femulated-tls` | 选项 | — |  |
| ☐ | `clang` | `-fenable-matrix` | 选项 | — |  |
| ✅ | `clang` | `-fexceptions` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fexcess-precision` | 选项 | — |  |
| ☐ | `clang` | `-fexperimental-call-graph-section` | 选项 | — |  |
| ☐ | `clang` | `-fexperimental-late-parse-attributes` | 选项 | — |  |
| ☐ | `clang` | `-fexperimental-library` | 选项 | — |  |
| ☐ | `clang` | `-fexperimental-loop-fusion` | 选项 | — |  |
| ☐ | `clang` | `-fexperimental-new-constant-interpreter` | 选项 | — |  |
| — | `clang` | `-fexperimental-openacc-macro-override` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fexperimental-relative-c++-abi-vtables` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fexperimental-sanitize-metadata` | 选项 | — |  |
| ☐ | `clang` | `-fexperimental-sanitize-metadata-ignorelist` | 选项 | — |  |
| ☐ | `clang` | `-fexperimental-strict-floating-point` | 选项 | — |  |
| ☐ | `clang` | `-fextend-arguments` | 选项 | — |  |
| ☐ | `clang` | `-fextend-variable-liveness` | 选项 | — |  |
| ✅ | `clang` | `-ffast-math` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-ffat-lto-objects` | 选项 | — |  |
| ☐ | `clang` | `-ffile-compilation-dir` | 选项 | — |  |
| ☐ | `clang` | `-ffile-prefix-map` | 选项 | — |  |
| ☐ | `clang` | `-ffile-reproducible` | 选项 | — |  |
| ☐ | `clang` | `-ffine-grained-bitfield-accesses` | 选项 | — |  |
| ☐ | `clang` | `-ffinite-loops` | 选项 | — |  |
| ☐ | `clang` | `-ffinite-math-only` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-a0` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-a1` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-a2` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-a3` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-a4` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-a5` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-a6` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-d0` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-d1` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-d2` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-d3` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-d4` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-d5` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-d6` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-d7` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-g1` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-g2` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-g3` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-g4` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-g5` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-g6` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-g7` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-i0` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-i1` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-i2` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-i3` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-i4` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-i5` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-l0` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-l1` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-l2` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-l3` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-l4` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-l5` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-l6` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-l7` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-o0` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-o1` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-o2` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-o3` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-o4` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-o5` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-point` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-r19` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-r9` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x1` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x10` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x11` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x12` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x13` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x14` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x15` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x16` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x17` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x18` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x19` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x2` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x20` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x21` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x22` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x23` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x24` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x25` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x26` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x27` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x28` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x29` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x3` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x30` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x31` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x4` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x5` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x6` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x7` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x8` | 选项 | — |  |
| ☐ | `clang` | `-ffixed-x9` | 选项 | — |  |
| — | `clang` | `-fforce-check-cxx20-modules-input-files` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fforce-dwarf-frame` | 选项 | — |  |
| ☐ | `clang` | `-fforce-emit-vtables` | 选项 | — |  |
| ☐ | `clang` | `-fforce-enable-int128` | 选项 | — |  |
| ☐ | `clang` | `-ffp-contract` | 选项 | — |  |
| ☐ | `clang` | `-ffp-eval-method` | 选项 | — |  |
| ☐ | `clang` | `-ffp-exception-behavior` | 选项 | — |  |
| ☐ | `clang` | `-ffp-model` | 选项 | — |  |
| ✅ | `clang` | `-ffreestanding` | 选项 | `x build -ffreestanding / x run -ffreestanding` | Adjusted: forwards -ffreestanding to the external C compiler before the generated C input (freestanding-environment flag for the generated C compilation). |
| ☐ | `clang` | `-ffuchsia-api-level` | 选项 | — |  |
| ✅ | `clang` | `-ffunction-sections` | 选项 | `x build -ffunction-sections / x run -ffunction-sections` | Adjusted: forwards -ffunction-sections to the external C compiler before the generated C input (place each function in its own section). |
| ☐ | `clang` | `-fglobal-isel` | 选项 | — |  |
| ☐ | `clang` | `-fgnu-keywords` | 选项 | — |  |
| — | `clang` | `-fgnu-runtime` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| ☐ | `clang` | `-fgnu89-inline` | 选项 | — |  |
| ☐ | `clang` | `-fgnuc-version` | 选项 | — |  |
| — | `clang` | `-fgpu-allow-device-init` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fgpu-approx-transcendentals` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fgpu-default-stream` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fgpu-defer-diag` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fgpu-flush-denormals-to-zero` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fgpu-rdc` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fgpu-sanitize` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `-fheinous-gnu-extensions` | 选项 | — |  |
| — | `clang` | `-fhip-emit-relocatable` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fhip-fp32-correctly-rounded-divide-sqrt` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fhip-kernel-arg-name` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fhip-new-launch-api` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fhlsl-strict-availability` | 选项 | — | HLSL/DXC/SPIR-V shader option; outside X language scope. |
| ☐ | `clang` | `-fhonor-infinities` | 选项 | — |  |
| ☐ | `clang` | `-fhonor-nans` | 选项 | — |  |
| ☐ | `clang` | `-fignore-exceptions` | 选项 | — |  |
| ☐ | `clang` | `-fimplicit-module-maps` | 选项 | — |  |
| ☐ | `clang` | `-fincremental-extensions` | 选项 | — |  |
| ☐ | `clang` | `-finit-global-zero` | 选项 | — |  |
| ✅ | `clang` | `-finline-functions` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-finline-hint-functions` | 选项 | — |  |
| ☐ | `clang` | `-finline-max-stacksize` | 选项 | — |  |
| ☐ | `clang` | `-finput-charset` | 选项 | — |  |
| ☐ | `clang` | `-finstrument-function-entry-bare` | 选项 | — |  |
| ☐ | `clang` | `-finstrument-functions` | 选项 | — |  |
| ☐ | `clang` | `-finstrument-functions-after-inlining` | 选项 | — |  |
| ☐ | `clang` | `-fintegrated-as` | 选项 | — |  |
| ☐ | `clang` | `-fintegrated-cc1` | 选项 | — |  |
| ☐ | `clang` | `-fintegrated-objemitter` | 选项 | — |  |
| ☐ | `clang` | `-fjmc` | 选项 | — |  |
| ✅ | `clang` | `-fjump-tables` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fkeep-persistent-storage-variables` | 选项 | — |  |
| ✅ | `clang` | `-fkeep-static-consts` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fkeep-system-includes` | 选项 | — |  |
| ☐ | `clang` | `-flax-vector-conversions` | 选项 | — |  |
| ☐ | `clang` | `-floop-interchange` | 选项 | — |  |
| ☐ | `clang` | `-flto` | 选项 | — |  |
| ☐ | `clang` | `-flto-jobs` | 选项 | — |  |
| ☐ | `clang` | `-flto-partitions` | 选项 | — |  |
| ☐ | `clang` | `-fmacro-backtrace-limit` | 选项 | — |  |
| ☐ | `clang` | `-fmacro-prefix-map` | 选项 | — |  |
| ✅ | `clang` | `-fmath-errno` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fmatrix-memory-layout` | 选项 | — |  |
| ☐ | `clang` | `-fmax-tokens` | 选项 | — |  |
| ☐ | `clang` | `-fmax-type-align` | 选项 | — |  |
| ☐ | `clang` | `-fmemory-profile` | 选项 | — |  |
| ☐ | `clang` | `-fmemory-profile-use` | 选项 | — |  |
| ✅ | `clang` | `-fmerge-all-constants` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fmessage-length` | 选项 | — |  |
| ☐ | `clang` | `-fminimize-whitespace` | 选项 | — |  |
| ☐ | `clang` | `-fmodule-file` | 选项 | — |  |
| — | `clang` | `-fmodule-header` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fmodule-map-file` | 选项 | — |  |
| ☐ | `clang` | `-fmodule-name` | 选项 | — |  |
| — | `clang` | `-fmodule-output` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fmodulemap-allow-subdirectory-search` | 选项 | — |  |
| ☐ | `clang` | `-fmodules` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-cache-path` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-decluse` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-disable-diagnostic-validation` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-embed-all-files<value>` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-force-validate-user-headers` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-ignore-macro` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-prune-after` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-prune-interval` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-reduced-bmi` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-search-all` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-strict-decluse` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-user-build-path` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-validate-input-files-content` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-validate-once-per-build-session` | 选项 | — |  |
| ☐ | `clang` | `-fmodules-validate-system-headers` | 选项 | — |  |
| ☐ | `clang` | `-fms-compatibility` | 选项 | — |  |
| ☐ | `clang` | `-fms-compatibility-version` | 选项 | — |  |
| ☐ | `clang` | `-fms-define-stdc` | 选项 | — |  |
| ☐ | `clang` | `-fms-extensions` | 选项 | — |  |
| ☐ | `clang` | `-fms-hotpatch` | 选项 | — |  |
| ☐ | `clang` | `-fms-runtime-lib` | 选项 | — |  |
| ☐ | `clang` | `-fms-secure-hotpatch-functions-file` | 选项 | — |  |
| ☐ | `clang` | `-fms-secure-hotpatch-functions-list` | 选项 | — |  |
| ☐ | `clang` | `-fms-volatile` | 选项 | — |  |
| ☐ | `clang` | `-fmsc-version` | 选项 | — |  |
| ☐ | `clang` | `-fnamed-loops` | 选项 | — |  |
| ☐ | `clang` | `-fnew-alignment` | 选项 | — |  |
| — | `clang` | `-fnew-infallible` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fno-aapcs-bitfield-width` | 选项 | — |  |
| — | `clang` | `-fno-access-control` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fno-addrsig` | 选项 | — |  |
| ☐ | `clang` | `-fno-apinotes` | 选项 | — |  |
| ☐ | `clang` | `-fno-apinotes-modules` | 选项 | — |  |
| — | `clang` | `-fno-assume-sane-operator-new` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fno-assume-unique-vtables` | 选项 | — |  |
| — | `clang` | `-fno-assumptions` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fno-atomic-fine-grained-memory` | 选项 | — |  |
| ☐ | `clang` | `-fno-atomic-ignore-denormal-mode` | 选项 | — |  |
| ☐ | `clang` | `-fno-atomic-remote-memory` | 选项 | — |  |
| ☐ | `clang` | `-fno-auto-import` | 选项 | — |  |
| ☐ | `clang` | `-fno-autolink` | 选项 | — |  |
| ✅ | `clang` | `-fno-builtin` | 选项 | `x build -fno-builtin / x run -fno-builtin` | Adjusted: forwards -fno-builtin to the external C compiler before the generated C input (disable implicit C builtin handling). |
| ☐ | `clang` | `-fno-builtin-<value>` | 选项 | — |  |
| — | `clang` | `-fno-c++-static-destructors` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-fno-char8_t` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fno-clangir` | 选项 | — |  |
| ☐ | `clang` | `-fno-color-diagnostics` | 选项 | — |  |
| ✅ | `clang` | `-fno-common` | 选项 | `x build -fno-common / x run -fno-common` | Adjusted: forwards -fno-common to the external C compiler before the generated C input (compile C globals as normal definitions). |
| ☐ | `clang` | `-fno-complete-member-pointers` | 选项 | — |  |
| ☐ | `clang` | `-fno-constant-cfstrings` | 选项 | — |  |
| ☐ | `clang` | `-fno-coverage-mapping` | 选项 | — |  |
| ☐ | `clang` | `-fno-coverage-mcdc` | 选项 | — |  |
| ☐ | `clang` | `-fno-crash-diagnostics` | 选项 | — |  |
| ☐ | `clang` | `-fno-cx-fortran-rules` | 选项 | — |  |
| ☐ | `clang` | `-fno-cx-limited-range` | 选项 | — |  |
| — | `clang` | `-fno-cxx-modules` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fno-debug-macro` | 选项 | — |  |
| ☐ | `clang` | `-fno-declspec` | 选项 | — |  |
| ☐ | `clang` | `-fno-define-target-os-macros` | 选项 | — |  |
| ☐ | `clang` | `-fno-delayed-template-parsing` | 选项 | — |  |
| ✅ | `clang` | `-fno-delete-null-pointer-checks` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-diagnostics-fixit-info` | 选项 | — |  |
| ☐ | `clang` | `-fno-diagnostics-show-line-numbers` | 选项 | — |  |
| ☐ | `clang` | `-fno-digraphs` | 选项 | — |  |
| ☐ | `clang` | `-fno-direct-access-external-data` | 选项 | — |  |
| ☐ | `clang` | `-fno-disable-block-signature-string` | 选项 | — |  |
| ☐ | `clang` | `-fno-discard-value-names` | 选项 | — |  |
| ☐ | `clang` | `-fno-dollars-in-identifiers` | 选项 | — |  |
| — | `clang` | `-fno-elide-constructors` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fno-elide-type` | 选项 | — |  |
| ☐ | `clang` | `-fno-eliminate-unused-debug-types` | 选项 | — |  |
| ✅ | `clang` | `-fno-exceptions` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-experimental-late-parse-attributes` | 选项 | — |  |
| ☐ | `clang` | `-fno-experimental-loop-fusion` | 选项 | — |  |
| — | `clang` | `-fno-experimental-relative-c++-abi-vtables` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fno-experimental-sanitize-metadata` | 选项 | — |  |
| ☐ | `clang` | `-fno-fat-lto-objects` | 选项 | — |  |
| ☐ | `clang` | `-fno-file-reproducible` | 选项 | — |  |
| ☐ | `clang` | `-fno-fine-grained-bitfield-accesses` | 选项 | — |  |
| ✅ | `clang` | `-fno-finite-loops` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-fixed-point` | 选项 | — |  |
| ☐ | `clang` | `-fno-force-enable-int128` | 选项 | — |  |
| ☐ | `clang` | `-fno-global-isel` | 选项 | — |  |
| ☐ | `clang` | `-fno-gnu-inline-asm` | 选项 | — |  |
| — | `clang` | `-fno-gpu-allow-device-init` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fno-gpu-approx-transcendentals` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fno-gpu-defer-diag` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fno-hip-emit-relocatable` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fno-hip-fp32-correctly-rounded-divide-sqrt` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fno-hip-kernel-arg-name` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fno-hip-new-launch-api` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `-fno-init-global-zero` | 选项 | — |  |
| ☐ | `clang` | `-fno-integrated-as` | 选项 | — |  |
| ☐ | `clang` | `-fno-integrated-cc1` | 选项 | — |  |
| ☐ | `clang` | `-fno-integrated-objemitter` | 选项 | — |  |
| ✅ | `clang` | `-fno-jump-tables` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-keep-persistent-storage-variables` | 选项 | — |  |
| ✅ | `clang` | `-fno-keep-static-consts` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-knr-functions` | 选项 | — |  |
| ☐ | `clang` | `-fno-loop-interchange` | 选项 | — |  |
| ☐ | `clang` | `-fno-lto` | 选项 | — |  |
| ☐ | `clang` | `-fno-memory-profile` | 选项 | — |  |
| ✅ | `clang` | `-fno-merge-all-constants` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-modules-check-relocated<value>` | 选项 | — |  |
| ☐ | `clang` | `-fno-modules-force-validate-user-headers` | 选项 | — |  |
| ☐ | `clang` | `-fno-modules-validate-textual-header-includes` | 选项 | — |  |
| ☐ | `clang` | `-fno-ms-tls-guards` | 选项 | — |  |
| — | `clang` | `-fno-new-infallible` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-fno-objc-avoid-heapify-local-blocks` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fno-objc-infer-related-result-type` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fno-offload-lto` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fno-offload-uniform-block` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fno-offload-via-llvm` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fno-openmp-extensions` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fno-openmp-simd` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fno-operator-names` | 选项 | — | C++-only clang option; X does not implement C++. |
| ✅ | `clang` | `-fno-optimize-sibling-calls` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-partition-static-data-sections` | 选项 | — |  |
| ☐ | `clang` | `-fno-pch-codegen` | 选项 | — |  |
| ☐ | `clang` | `-fno-pch-debuginfo` | 选项 | — |  |
| ✅ | `clang` | `-fno-plt` | 选项 | `x build -fno-plt / x run -fno-plt` | Adjusted: forwards -fno-plt to the external C compiler before the generated C input (GOT indirection instead of PLT for external calls). |
| ☐ | `clang` | `-fno-preserve-as-comments` | 选项 | — |  |
| ☐ | `clang` | `-fno-profile-generate` | 选项 | — |  |
| ☐ | `clang` | `-fno-profile-instr-generate` | 选项 | — |  |
| ☐ | `clang` | `-fno-profile-instr-use` | 选项 | — |  |
| ☐ | `clang` | `-fno-pseudo-probe-for-profiling` | 选项 | — |  |
| ☐ | `clang` | `-fno-raw-string-literals` | 选项 | — |  |
| ☐ | `clang` | `-fno-register-global-dtors-with-atexit` | 选项 | — |  |
| ☐ | `clang` | `-fno-rtlib-add-rpath` | 选项 | — |  |
| ☐ | `clang` | `-fno-rtlib-defaultlib` | 选项 | — |  |
| ☐ | `clang` | `-fno-rtti` | 选项 | — |  |
| ☐ | `clang` | `-fno-rtti-data` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-address-globals-dead-stripping` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-address-outline-instrumentation` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-address-poison-custom-array-cookie` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-address-use-after-scope` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-address-use-odr-indicator` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-alloc-token-extended` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-alloc-token-fast-abi` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-annotate-debug-info` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-cfi-canonical-jump-tables` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-cfi-cross-dso` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-coverage` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-debug-trap-reasons` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-handler-preserve-all-regs` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-hwaddress-experimental-aliasing` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-ignorelist` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-memory-param-retval` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-memory-track-origins` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-memory-use-after-dtor` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-merge` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-recover` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-stable-abi` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-stats` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-thread-atomics` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-thread-func-entry-exit` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-thread-memory-access` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-trap` | 选项 | — |  |
| ☐ | `clang` | `-fno-sanitize-type-outline-instrumentation` | 选项 | — |  |
| ✅ | `clang` | `-fno-short-wchar` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-show-column` | 选项 | — |  |
| ☐ | `clang` | `-fno-show-source-location` | 选项 | — |  |
| ✅ | `clang` | `-fno-signed-char` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fno-signed-zeros` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-skip-odr-check-in-gmf` | 选项 | — |  |
| ☐ | `clang` | `-fno-spell-checking` | 选项 | — |  |
| ☐ | `clang` | `-fno-split-machine-functions` | 选项 | — |  |
| ☐ | `clang` | `-fno-split-stack` | 选项 | — |  |
| ✅ | `clang` | `-fno-stack-clash-protection` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fno-stack-protector` | 选项 | `x build -fno-stack-protector / x run -fno-stack-protector` | Adjusted: forwards -fno-stack-protector to the external C compiler before the generated C input (disable stack protectors). |
| ☐ | `clang` | `-fno-standalone-debug` | 选项 | — |  |
| ✅ | `clang` | `-fno-strict-aliasing` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fno-strict-float-cast-overflow` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fno-strict-return` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| — | `clang` | `-fno-swift-version-independent-apinotes` | 选项 | — | Swift-specific clang option; outside X language scope. |
| — | `clang` | `-fno-sycl` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `-fno-temp-file` | 选项 | — |  |
| ☐ | `clang` | `-fno-threadsafe-statics` | 选项 | — |  |
| ☐ | `clang` | `-fno-trigraphs` | 选项 | — |  |
| ☐ | `clang` | `-fno-unified-lto` | 选项 | — |  |
| ☐ | `clang` | `-fno-unique-section-names` | 选项 | — |  |
| ✅ | `clang` | `-fno-unroll-loops` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-use-cxa-atexit` | 选项 | — |  |
| ☐ | `clang` | `-fno-use-init-array` | 选项 | — |  |
| ☐ | `clang` | `-fno-verify-intermediate-code` | 选项 | — |  |
| ☐ | `clang` | `-fno-visibility-inlines-hidden-static-local-var` | 选项 | — |  |
| ☐ | `clang` | `-fno-xray-function-index` | 选项 | — |  |
| ✅ | `clang` | `-fno-zero-initialized-in-bss` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fno-zos-extensions` | 选项 | — |  |
| — | `clang` | `-fobjc-arc` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fobjc-arc-exceptions` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fobjc-avoid-heapify-local-blocks` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fobjc-direct-precondition-thunk` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fobjc-disable-direct-methods-for-testing` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fobjc-encode-cxx-class-template-spec` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fobjc-exceptions` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fobjc-runtime` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fobjc-weak` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-foffload-implicit-host-device-templates` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-foffload-lto` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-foffload-uniform-block` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-foffload-via-llvm` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ✅ | `clang` | `-fomit-frame-pointer` | 选项 | `x build -fomit-frame-pointer / x run -fomit-frame-pointer` | Adjusted: forwards -fomit-frame-pointer to the external C compiler before the generated C input. |
| — | `clang` | `-fopenacc` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fopenmp` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fopenmp-extensions` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fopenmp-force-usm` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fopenmp-offload-mandatory` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fopenmp-simd` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fopenmp-target-debug` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fopenmp-target-jit` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fopenmp-targets` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| — | `clang` | `-fopenmp-version` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| ☐ | `clang` | `-foperator-arrow-depth` | 选项 | — |  |
| ☐ | `clang` | `-foptimization-record-file` | 选项 | — |  |
| ☐ | `clang` | `-foptimization-record-passes` | 选项 | — |  |
| ☐ | `clang` | `-fpack-struct` | 选项 | — |  |
| ☐ | `clang` | `-fpartition-static-data-sections` | 选项 | — |  |
| ☐ | `clang` | `-fpascal-strings` | 选项 | — |  |
| ☐ | `clang` | `-fpass-plugin` | 选项 | — |  |
| ☐ | `clang` | `-fpatchable-function-entry` | 选项 | — |  |
| ☐ | `clang` | `-fpcc-struct-return` | 选项 | — |  |
| ☐ | `clang` | `-fpch-codegen` | 选项 | — |  |
| ☐ | `clang` | `-fpch-debuginfo` | 选项 | — |  |
| ☐ | `clang` | `-fpch-instantiate-templates` | 选项 | — |  |
| ☐ | `clang` | `-fpch-validate-input-files-content` | 选项 | — |  |
| ☐ | `clang` | `-fplugin` | 选项 | — |  |
| ☐ | `clang` | `-fplugin-arg-<name>-<arg>` | 选项 | — |  |
| ☐ | `clang` | `-fprebuilt-implicit-modules` | 选项 | — |  |
| ☐ | `clang` | `-fprebuilt-module-path` | 选项 | — |  |
| ☐ | `clang` | `-fproc-stat-report` | 选项 | — |  |
| ☐ | `clang` | `-fproc-stat-report<value>` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-arcs` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-continuous` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-exclude-files` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-filter-files` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-function-groups` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-generate` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-generate-cold-function-coverage` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-instr-generate` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-instr-use` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-list` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-remapping-file` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-sample-accurate` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-sample-use` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-selected-function-group` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-update` | 选项 | — |  |
| ☐ | `clang` | `-fprofile-use` | 选项 | — |  |
| ☐ | `clang` | `-fprotect-parens` | 选项 | — |  |
| ☐ | `clang` | `-fpseudo-probe-for-profiling` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-auth-traps` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-block-descriptor-pointers` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-calls` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-elf-got` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-function-pointer-type-discrimination` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-indirect-gotos` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-init-fini` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-init-fini-address-discrimination` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-intrinsics` | 选项 | — |  |
| — | `clang` | `-fptrauth-objc-class-ro` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fptrauth-objc-interface-sel` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-fptrauth-objc-isa` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| ☐ | `clang` | `-fptrauth-returns` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-type-info-vtable-pointer-discrimination` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-vtable-pointer-address-discrimination` | 选项 | — |  |
| ☐ | `clang` | `-fptrauth-vtable-pointer-type-discrimination` | 选项 | — |  |
| ☐ | `clang` | `-frandomize-layout-seed` | 选项 | — |  |
| ☐ | `clang` | `-frandomize-layout-seed-file` | 选项 | — |  |
| ☐ | `clang` | `-fraw-string-literals` | 选项 | — |  |
| ☐ | `clang` | `-freciprocal-math` | 选项 | — |  |
| ☐ | `clang` | `-freg-struct-return` | 选项 | — |  |
| ☐ | `clang` | `-fregister-global-dtors-with-atexit` | 选项 | — |  |
| ☐ | `clang` | `-fropi` | 选项 | — |  |
| ☐ | `clang` | `-frtlib-add-rpath` | 选项 | — |  |
| ☐ | `clang` | `-frtlib-defaultlib` | 选项 | — |  |
| ☐ | `clang` | `-frwpi` | 选项 | — |  |
| ☐ | `clang` | `-fsafe-buffer-usage-suggestions` | 选项 | — |  |
| ☐ | `clang` | `-fsample-profile-use-profi` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-address-destructor` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-address-field-padding` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-address-globals-dead-stripping` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-address-outline-instrumentation` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-address-poison-custom-array-cookie` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-address-use-after-return` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-address-use-after-scope` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-address-use-odr-indicator` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-alloc-token-extended` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-alloc-token-fast-abi` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-annotate-debug-info` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-cfi-canonical-jump-tables` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-cfi-cross-dso` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-cfi-icall-experimental-normalize-integers` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-cfi-icall-generalize-pointers` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-coverage` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-coverage-allowlist` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-coverage-ignorelist` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-coverage-stack-depth-callback-min` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-debug-trap-reasons` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-handler-preserve-all-regs` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-hwaddress-abi` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-hwaddress-experimental-aliasing` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-ignorelist` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-kcfi-arity` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-kcfi-hash` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-memory-param-retval` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-memory-track-origins` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-memory-use-after-dtor` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-memtag-mode` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-merge` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-recover` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-skip-hot-cutoff` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-stable-abi` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-stats` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-system-ignorelist` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-thread-atomics` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-thread-func-entry-exit` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-thread-memory-access` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-trap` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-type-outline-instrumentation` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-undefined-ignore-overflow-pattern` | 选项 | — |  |
| ☐ | `clang` | `-fsanitize-undefined-strip-path-components` | 选项 | — |  |
| ☐ | `clang` | `-fsave-optimization-record` | 选项 | — |  |
| ☐ | `clang` | `-fseh-exceptions` | 选项 | — |  |
| ☐ | `clang` | `-fseparate-named-sections` | 选项 | — |  |
| ✅ | `clang` | `-fshort-enums` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fshort-wchar` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fshow-overloads` | 选项 | — |  |
| ☐ | `clang` | `-fshow-skipped-includes` | 选项 | — |  |
| ✅ | `clang` | `-fsigned-char` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| — | `clang` | `-fsized-deallocation` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fsjlj-exceptions` | 选项 | — |  |
| ☐ | `clang` | `-fskip-odr-check-in-gmf` | 选项 | — |  |
| ☐ | `clang` | `-fslp-vectorize` | 选项 | — |  |
| ☐ | `clang` | `-fspell-checking-limit` | 选项 | — |  |
| ☐ | `clang` | `-fsplit-dwarf-inlining` | 选项 | — |  |
| ☐ | `clang` | `-fsplit-lto-unit` | 选项 | — |  |
| ☐ | `clang` | `-fsplit-machine-functions` | 选项 | — |  |
| ☐ | `clang` | `-fsplit-stack` | 选项 | — |  |
| — | `clang` | `-fspv-extension` | 选项 | — | HLSL/DXC/SPIR-V shader option; outside X language scope. |
| — | `clang` | `-fspv-target-env` | 选项 | — | HLSL/DXC/SPIR-V shader option; outside X language scope. |
| ✅ | `clang` | `-fstack-clash-protection` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fstack-protector` | 选项 | `x build -fstack-protector / x run -fstack-protector` | Adjusted: forwards -fstack-protector to the external C compiler before the generated C input (stack protector for the generated C). |
| ✅ | `clang` | `-fstack-protector-all` | 选项 | `x build -fstack-protector-all / x run -fstack-protector-all` | Adjusted: forwards -fstack-protector-all to the external C compiler before the generated C input (stack protector for the generated C). |
| ✅ | `clang` | `-fstack-protector-strong` | 选项 | `x build -fstack-protector-strong / x run -fstack-protector-strong` | Adjusted: forwards -fstack-protector-strong to the external C compiler before the generated C input (stack protector for the generated C). |
| ☐ | `clang` | `-fstack-size-section` | 选项 | — |  |
| ☐ | `clang` | `-fstack-usage` | 选项 | — |  |
| ☐ | `clang` | `-fstandalone-debug` | 选项 | — |  |
| ✅ | `clang` | `-fstrict-aliasing` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fstrict-enums` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fstrict-flex-arrays` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fstrict-float-cast-overflow` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fstrict-vtable-pointers` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| — | `clang` | `-fswift-async-fp` | 选项 | — | Swift-specific clang option; outside X language scope. |
| — | `clang` | `-fswift-version-independent-apinotes` | 选项 | — | Swift-specific clang option; outside X language scope. |
| — | `clang` | `-fsycl` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fsycl-device-only` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| — | `clang` | `-fsycl-host-only` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ✅ | `clang` | `-fsyntax-only` | 选项 | `x check` | Frontend-only check: x check runs parse, imports, interface check and lowering without emitting C or invoking the C compiler (adjusted: x checks X source, not C). |
| ☐ | `clang` | `-fsystem-module` | 选项 | — |  |
| ☐ | `clang` | `-ftemplate-backtrace-limit` | 选项 | — |  |
| ☐ | `clang` | `-ftemplate-depth` | 选项 | — |  |
| ☐ | `clang` | `-ftemporal-profile` | 选项 | — |  |
| ☐ | `clang` | `-ftest-coverage` | 选项 | — |  |
| ☐ | `clang` | `-fthin-link-bitcode` | 选项 | — |  |
| ☐ | `clang` | `-fthinlto-distributor` | 选项 | — |  |
| ☐ | `clang` | `-fthinlto-index` | 选项 | — |  |
| ☐ | `clang` | `-ftime-report` | 选项 | — |  |
| ☐ | `clang` | `-ftime-trace` | 选项 | — |  |
| ☐ | `clang` | `-ftime-trace-granularity` | 选项 | — |  |
| ☐ | `clang` | `-ftime-trace-verbose<value>` | 选项 | — |  |
| ☐ | `clang` | `-ftrap-function` | 选项 | — |  |
| ✅ | `clang` | `-ftrapv` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-ftrapv-handler` | 选项 | — |  |
| ☐ | `clang` | `-ftrigraphs` | 选项 | — |  |
| ☐ | `clang` | `-ftrivial-auto-var-init` | 选项 | — |  |
| ☐ | `clang` | `-ftrivial-auto-var-init-max-size` | 选项 | — |  |
| ☐ | `clang` | `-ftrivial-auto-var-init-stop-after` | 选项 | — |  |
| ☐ | `clang` | `-funified-lto` | 选项 | — |  |
| ☐ | `clang` | `-funique-basic-block-section-names` | 选项 | — |  |
| ☐ | `clang` | `-funique-internal-linkage-names` | 选项 | — |  |
| ☐ | `clang` | `-funique-source-file-identifier` | 选项 | — |  |
| ☐ | `clang` | `-funique-source-file-names` | 选项 | — |  |
| ☐ | `clang` | `-funroll-loops` | 选项 | — |  |
| ☐ | `clang` | `-funsafe-math-optimizations` | 选项 | — |  |
| — | `clang` | `-fuse-cuid` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `-fuse-line-directives` | 选项 | — |  |
| ☐ | `clang` | `-fvalidate-ast-input-files-content` | 选项 | — |  |
| ☐ | `clang` | `-fveclib` | 选项 | — |  |
| ☐ | `clang` | `-fvectorize` | 选项 | — |  |
| ☐ | `clang` | `-fverbose-asm` | 选项 | — |  |
| ☐ | `clang` | `-fverify-intermediate-code` | 选项 | — |  |
| ☐ | `clang` | `-fvirtual-function-elimination` | 选项 | — |  |
| ✅ | `clang` | `-fvisibility` | 选项 | `x build -fvisibility=<value> / x run -fvisibility=<value>` | Adjusted: x build/run -fvisibility=<value> validates a non-empty value and forwards the token verbatim to the external C compiler before the generated C input (default symbol visibility for the generated C). |
| ☐ | `clang` | `-fvisibility-dllexport` | 选项 | — |  |
| ☐ | `clang` | `-fvisibility-externs-dllimport` | 选项 | — |  |
| ☐ | `clang` | `-fvisibility-externs-nodllstorageclass` | 选项 | — |  |
| ☐ | `clang` | `-fvisibility-from-dllstorageclass` | 选项 | — |  |
| — | `clang` | `-fvisibility-global-new-delete` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-fvisibility-global-new-delete-hidden` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-fvisibility-inlines-hidden` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-fvisibility-inlines-hidden-static-local-var` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fvisibility-ms-compat` | 选项 | — |  |
| ☐ | `clang` | `-fvisibility-nodllstorageclass` | 选项 | — |  |
| ☐ | `clang` | `-fwasm-exceptions` | 选项 | — |  |
| ☐ | `clang` | `-fwhole-program-vtables` | 选项 | — |  |
| ☐ | `clang` | `-fwinx64-eh-unwindv2` | 选项 | — |  |
| ✅ | `clang` | `-fwrapv` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ✅ | `clang` | `-fwrapv-pointer` | 选项 | `x cc -f<flag>` | Adjusted: x cc forwards any -f* codegen switch verbatim to the host C compiler. |
| ☐ | `clang` | `-fwritable-strings` | 选项 | — |  |
| ☐ | `clang` | `-fxl-pragma-pack` | 选项 | — |  |
| ☐ | `clang` | `-fxray-always-emit-customevents` | 选项 | — |  |
| ☐ | `clang` | `-fxray-always-emit-typedevents` | 选项 | — |  |
| ☐ | `clang` | `-fxray-always-instrument` | 选项 | — |  |
| ☐ | `clang` | `-fxray-attr-list` | 选项 | — |  |
| ☐ | `clang` | `-fxray-function-groups` | 选项 | — |  |
| ☐ | `clang` | `-fxray-ignore-loops` | 选项 | — |  |
| ☐ | `clang` | `-fxray-instruction-threshold` | 选项 | — |  |
| ☐ | `clang` | `-fxray-instrument` | 选项 | — |  |
| ☐ | `clang` | `-fxray-instrumentation-bundle` | 选项 | — |  |
| ☐ | `clang` | `-fxray-link-deps` | 选项 | — |  |
| ☐ | `clang` | `-fxray-modes` | 选项 | — |  |
| ☐ | `clang` | `-fxray-never-instrument` | 选项 | — |  |
| ☐ | `clang` | `-fxray-selected-function-group` | 选项 | — |  |
| ☐ | `clang` | `-fxray-shared` | 选项 | — |  |
| ☐ | `clang` | `-fzero-call-used-regs` | 选项 | — |  |
| ☐ | `clang` | `-fzos-extensions` | 选项 | — |  |
| ☐ | `clang` | `-fzvector` | 选项 | — |  |
| ☐ | `clang` | `-G` | 选项 | — |  |
| ✅ | `clang` | `-g` | 选项 | `x cc -g` | Adjusted: x cc -g (and -g0..-g3/-ggdb/-gdwarf) forwards the debug flag to the host C compiler; x build -g is the X compiler's own debug flag. |
| ☐ | `clang` | `-gcall-site-info` | 选项 | — |  |
| ☐ | `clang` | `-gcodeview` | 选项 | — |  |
| ☐ | `clang` | `-gcodeview-command-line` | 选项 | — |  |
| ☐ | `clang` | `-gcodeview-ghash` | 选项 | — |  |
| ✅ | `clang` | `-gdwarf` | 选项 | `x cc -g` | Adjusted: clang -gdwarf selects DWARF debug info; x cc -gdwarf forwards it to the host C compiler (x cc -g is the general debug flag). |
| ☐ | `clang` | `-gdwarf-2` | 选项 | — |  |
| ☐ | `clang` | `-gdwarf-3` | 选项 | — |  |
| ☐ | `clang` | `-gdwarf-4` | 选项 | — |  |
| ☐ | `clang` | `-gdwarf-5` | 选项 | — |  |
| ☐ | `clang` | `-gdwarf-6` | 选项 | — |  |
| ☐ | `clang` | `-gdwarf32` | 选项 | — |  |
| ☐ | `clang` | `-gdwarf64` | 选项 | — |  |
| ☐ | `clang` | `-gembed-source` | 选项 | — |  |
| ☐ | `clang` | `-gen-reproducer` | 选项 | — |  |
| ☐ | `clang` | `-gkey-instructions` | 选项 | — |  |
| ☐ | `clang` | `-gline-directives-only` | 选项 | — |  |
| ☐ | `clang` | `-gline-tables-only` | 选项 | — |  |
| ☐ | `clang` | `-gmodules` | 选项 | — |  |
| ☐ | `clang` | `-gno-call-site-info` | 选项 | — |  |
| ☐ | `clang` | `-gno-codeview-command-line` | 选项 | — |  |
| ☐ | `clang` | `-gno-embed-source` | 选项 | — |  |
| ☐ | `clang` | `-gno-inline-line-tables` | 选项 | — |  |
| ☐ | `clang` | `-gpulibc` | 选项 | — |  |
| ☐ | `clang` | `-gsplit-dwarf` | 选项 | — |  |
| ☐ | `clang` | `-gstrict-dwarf` | 选项 | — |  |
| — | `clang` | `-gstructor-decl-linkage-names` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-gz` | 选项 | — |  |
| ☐ | `clang` | `-H` | 选项 | — |  |
| ✅ | `clang` | `-help` | 选项 | `x help` | Help output; X exposes x help and x --help/-h. |
| — | `clang` | `-hlsl-entry` | 选项 | — | HLSL/DXC/SPIR-V shader option; outside X language scope. |
| ✅ | `clang` | `-I` | 选项 | `x build -I / x check -I / x run -I / x test -I` | Adjusted: clang -I adds a C header include search directory; X -I adds an X module import search directory (searched before the stdlib roots). C include paths use --cflags or the separate -isystem pass-through; -I is not overloaded for C. |
| ☐ | `clang` | `-I-` | 选项 | — |  |
| ☐ | `clang` | `-iapinotes-modules` | 选项 | — |  |
| ☐ | `clang` | `-ibuiltininc` | 选项 | — |  |
| ✅ | `clang` | `-idirafter` | 选项 | `x build -idirafter / x run -idirafter` | Adjusted: x build/run -idirafter <dir> validates an existing directory and forwards -idirafter <dir> to the external C compiler before the generated C input (after include search directory). |
| ☐ | `clang` | `-iframework` | 选项 | — |  |
| ☐ | `clang` | `-iframeworkwithsysroot` | 选项 | — |  |
| ☐ | `clang` | `-ignore-pch` | 选项 | — |  |
| ✅ | `clang` | `-imacros` | 选项 | `x build -imacros / x run -imacros` | Adjusted: x build/run -imacros <file> validates an existing file and forwards -imacros <file> to the external C compiler before the generated C input (macro-only include before parsing). |
| ✅ | `clang` | `-include` | 选项 | `x build -include / x run -include` | Adjusted: x build/run -include <file> validates an existing file and forwards -include <file> to the external C compiler before the generated C input (include file before parsing; X has no preprocessor of its own). |
| ☐ | `clang` | `-include-pch` | 选项 | — |  |
| ☐ | `clang` | `-iprefix` | 选项 | — |  |
| ✅ | `clang` | `-iquote` | 选项 | `x build -iquote / x run -iquote` | Adjusted: x build/run -iquote <dir> validates an existing directory and forwards -iquote <dir> to the external C compiler before the generated C input (quote include search directory). |
| ✅ | `clang` | `-isysroot` | 选项 | `x build -isysroot / x run -isysroot` | Adjusted: x build/run -isysroot <dir> validates an existing directory and forwards -isysroot <dir> to the external C compiler before the generated C input (system root directory). |
| ✅ | `clang` | `-isystem` | 选项 | `x build -isystem / x run -isystem` | Adjusted: x build/run -isystem <dir> validates an existing directory and forwards -isystem <dir> to the external C compiler before the generated C input (system header search path; X's -I remains the X module search path). |
| ✅ | `clang` | `-isystem-after` | 选项 | `x build -isystem-after / x run -isystem-after` | Adjusted: x build/run -isystem-after <dir> validates an existing directory and forwards -isystem-after <dir> to the external C compiler before the generated C input (end of SYSTEM include search path). |
| ☐ | `clang` | `-ivfsoverlay` | 选项 | — |  |
| ☐ | `clang` | `-iwithprefix` | 选项 | — |  |
| ☐ | `clang` | `-iwithprefixbefore` | 选项 | — |  |
| ☐ | `clang` | `-iwithsysroot` | 选项 | — |  |
| ✅ | `clang` | `-L` | 选项 | `x build -L / x run -L` | Adjusted: x build/run -L <dir> (also -L<dir>) validates an existing directory and forwards -L <dir> to the external C compiler after `-o out_file` and before the default link libraries (forwarded in all modes, including -c/-S). |
| ☐ | `clang` | `-M` | 选项 | — |  |
| ☐ | `clang` | `-mabi` | 选项 | — |  |
| ☐ | `clang` | `-mabicalls` | 选项 | — |  |
| ☐ | `clang` | `-maix-shared-lib-tls-model-opt` | 选项 | — |  |
| ☐ | `clang` | `-maix-small-local-dynamic-tls` | 选项 | — |  |
| ☐ | `clang` | `-maix-small-local-exec-tls` | 选项 | — |  |
| ☐ | `clang` | `-maix-struct-return` | 选项 | — |  |
| ☐ | `clang` | `-malign-branch` | 选项 | — |  |
| ☐ | `clang` | `-malign-branch-boundary` | 选项 | — |  |
| ☐ | `clang` | `-malign-double` | 选项 | — |  |
| ☐ | `clang` | `-maltivec` | 选项 | — |  |
| ☐ | `clang` | `-mamdgpu-expand-waitcnt-profiling` | 选项 | — |  |
| ☐ | `clang` | `-mamdgpu-ieee` | 选项 | — |  |
| ☐ | `clang` | `-mamdgpu-precise-memory-op` | 选项 | — |  |
| ☐ | `clang` | `-mannotate-tablejump` | 选项 | — |  |
| ☐ | `clang` | `-mapx-features` | 选项 | — |  |
| ☐ | `clang` | `-mapx-inline-asm-use-gpr32` | 选项 | — |  |
| ✅ | `clang` | `-march` | 选项 | `x build -march=<value> / x run -march=<value>` | Adjusted: x build/run -march=<value> validates a non-empty value and forwards the token verbatim to the external C compiler before the generated C input (target architecture selection for the generated C). |
| ☐ | `clang` | `-marm64x<value>` | 选项 | — |  |
| ☐ | `clang` | `-mbackchain` | 选项 | — |  |
| ☐ | `clang` | `-mbranch-protection` | 选项 | — |  |
| ☐ | `clang` | `-mbranches-within-32B-boundaries` | 选项 | — |  |
| ☐ | `clang` | `-mcabac` | 选项 | — |  |
| ☐ | `clang` | `-mcf-branch-label-scheme` | 选项 | — |  |
| ☐ | `clang` | `-mcmse` | 选项 | — |  |
| ☐ | `clang` | `-mcode-object-version` | 选项 | — |  |
| ☐ | `clang` | `-mconstructor-aliases` | 选项 | — |  |
| ✅ | `clang` | `-mcpu` | 选项 | `x build -mcpu=<value> / x run -mcpu=<value>` | Adjusted: x build/run -mcpu=<value> validates a non-empty value and forwards the token verbatim to the external C compiler before the generated C input (target CPU selection for the generated C). |
| ☐ | `clang` | `-mcrbits` | 选项 | — |  |
| ☐ | `clang` | `-mcrc` | 选项 | — |  |
| ☐ | `clang` | `-mcumode` | 选项 | — |  |
| ☐ | `clang` | `-MD` | 选项 | — |  |
| ☐ | `clang` | `-mdaz-ftz` | 选项 | — |  |
| ☐ | `clang` | `-mdefault-visibility-export-mapping` | 选项 | — |  |
| ☐ | `clang` | `-mdiv32` | 选项 | — |  |
| ☐ | `clang` | `-mdouble` | 选项 | — |  |
| ☐ | `clang` | `-meabi` | 选项 | — |  |
| ☐ | `clang` | `-membedded-data` | 选项 | — |  |
| ☐ | `clang` | `-menable-experimental-extensions` | 选项 | — |  |
| ☐ | `clang` | `-mexec-model` | 选项 | — |  |
| ☐ | `clang` | `-mexecute-only` | 选项 | — |  |
| ☐ | `clang` | `-mextern-sdata` | 选项 | — |  |
| ☐ | `clang` | `-MF` | 选项 | — |  |
| ☐ | `clang` | `-mfentry` | 选项 | — |  |
| ☐ | `clang` | `-mfix-cmse-cve-2021-35465` | 选项 | — |  |
| ☐ | `clang` | `-mfix-cortex-a53-835769` | 选项 | — |  |
| ☐ | `clang` | `-mfix-cortex-a53-843419` | 选项 | — |  |
| ☐ | `clang` | `-mfix-cortex-a57-aes-1742098` | 选项 | — |  |
| ☐ | `clang` | `-mfix-cortex-a72-aes-1655431` | 选项 | — |  |
| ☐ | `clang` | `-mfix-gr712rc` | 选项 | — |  |
| ☐ | `clang` | `-mfix-ut700` | 选项 | — |  |
| ☐ | `clang` | `-mfp32` | 选项 | — |  |
| ☐ | `clang` | `-mfp64` | 选项 | — |  |
| ☐ | `clang` | `-mframe-chain` | 选项 | — |  |
| ☐ | `clang` | `-mfrecipe` | 选项 | — |  |
| ☐ | `clang` | `-mfunction-return` | 选项 | — |  |
| ☐ | `clang` | `-MG` | 选项 | — |  |
| ☐ | `clang` | `-mgeneral-regs-only` | 选项 | — |  |
| ☐ | `clang` | `-mglobal-merge` | 选项 | — |  |
| ☐ | `clang` | `-mgpopt` | 选项 | — |  |
| ☐ | `clang` | `-mguard` | 选项 | — |  |
| ☐ | `clang` | `-mharden-sls` | 选项 | — |  |
| ☐ | `clang` | `-mhvx` | 选项 | — |  |
| ☐ | `clang` | `-mhvx-ieee-fp` | 选项 | — |  |
| ☐ | `clang` | `-mhvx-length` | 选项 | — |  |
| ☐ | `clang` | `-mhvx-qfloat` | 选项 | — |  |
| ☐ | `clang` | `-miamcu` | 选项 | — |  |
| ☐ | `clang` | `-mignore-xcoff-visibility` | 选项 | — |  |
| ☐ | `clang` | `-mimplicit-float` | 选项 | — |  |
| ☐ | `clang` | `-mincremental-linker-compatible` | 选项 | — |  |
| ☐ | `clang` | `-mindirect-branch-cs-prefix` | 选项 | — |  |
| ☐ | `clang` | `-mindirect-jump` | 选项 | — |  |
| ☐ | `clang` | `-mios-version-min` | 选项 | — |  |
| ☐ | `clang` | `-MJ` | 选项 | — |  |
| ☐ | `clang` | `-mlam-bh` | 选项 | — |  |
| ☐ | `clang` | `-mlamcas` | 选项 | — |  |
| ☐ | `clang` | `-mlasx` | 选项 | — |  |
| ☐ | `clang` | `-mld-seq-sa` | 选项 | — |  |
| ☐ | `clang` | `-mlink-builtin-bitcode-postopt` | 选项 | — |  |
| ☐ | `clang` | `-mllvm` | 选项 | — |  |
| ☐ | `clang` | `-mlocal-sdata` | 选项 | — |  |
| ☐ | `clang` | `-mlong-calls` | 选项 | — |  |
| ☐ | `clang` | `-mlong-double-128` | 选项 | — |  |
| ☐ | `clang` | `-mlong-double-64` | 选项 | — |  |
| ☐ | `clang` | `-mlong-double-80` | 选项 | — |  |
| ☐ | `clang` | `-mlr-for-calls-only` | 选项 | — |  |
| ☐ | `clang` | `-mlsx` | 选项 | — |  |
| ☐ | `clang` | `-mlvi-cfi` | 选项 | — |  |
| ☐ | `clang` | `-mlvi-hardening` | 选项 | — |  |
| ☐ | `clang` | `-MM` | 选项 | — |  |
| ☐ | `clang` | `-mmacos-version-min` | 选项 | — |  |
| ☐ | `clang` | `-mmadd4` | 选项 | — |  |
| ☐ | `clang` | `-mmark-bti-property` | 选项 | — |  |
| ☐ | `clang` | `-MMD` | 选项 | — |  |
| ☐ | `clang` | `-mmemops` | 选项 | — |  |
| ☐ | `clang` | `-mmlir` | 选项 | — |  |
| ☐ | `clang` | `-mms-bitfields` | 选项 | — |  |
| ☐ | `clang` | `-mmsa` | 选项 | — |  |
| ☐ | `clang` | `-mmt` | 选项 | — |  |
| ☐ | `clang` | `-mno-abicalls` | 选项 | — |  |
| ☐ | `clang` | `-mno-amdgpu-precise-memory-op` | 选项 | — |  |
| ☐ | `clang` | `-mno-annotate-tablejump` | 选项 | — |  |
| ☐ | `clang` | `-mno-apx-features` | 选项 | — |  |
| ☐ | `clang` | `-mno-bti-at-return-twice` | 选项 | — |  |
| ☐ | `clang` | `-mno-constructor-aliases` | 选项 | — |  |
| ☐ | `clang` | `-mno-crc` | 选项 | — |  |
| ☐ | `clang` | `-mno-cumode` | 选项 | — |  |
| ☐ | `clang` | `-mno-daz-ftz` | 选项 | — |  |
| ☐ | `clang` | `-mno-div32` | 选项 | — |  |
| ☐ | `clang` | `-mno-embedded-data` | 选项 | — |  |
| ☐ | `clang` | `-mno-execute-only` | 选项 | — |  |
| ☐ | `clang` | `-mno-extern-sdata` | 选项 | — |  |
| ☐ | `clang` | `-mno-fix-cmse-cve-2021-35465` | 选项 | — |  |
| ☐ | `clang` | `-mno-fix-cortex-a53-835769` | 选项 | — |  |
| ☐ | `clang` | `-mno-fix-cortex-a53-843419` | 选项 | — |  |
| ☐ | `clang` | `-mno-fix-cortex-a57-aes-1742098` | 选项 | — |  |
| ☐ | `clang` | `-mno-fix-cortex-a72-aes-1655431` | 选项 | — |  |
| ☐ | `clang` | `-mno-fmv` | 选项 | — |  |
| ☐ | `clang` | `-mno-frecipe` | 选项 | — |  |
| ☐ | `clang` | `-mno-gather` | 选项 | — |  |
| ☐ | `clang` | `-mno-global-merge` | 选项 | — |  |
| ☐ | `clang` | `-mno-gpopt` | 选项 | — |  |
| ☐ | `clang` | `-mno-hvx` | 选项 | — |  |
| ☐ | `clang` | `-mno-hvx-ieee-fp` | 选项 | — |  |
| ☐ | `clang` | `-mno-hvx-qfloat` | 选项 | — |  |
| ☐ | `clang` | `-mno-implicit-float` | 选项 | — |  |
| ☐ | `clang` | `-mno-incremental-linker-compatible` | 选项 | — |  |
| ☐ | `clang` | `-mno-lam-bh` | 选项 | — |  |
| ☐ | `clang` | `-mno-lamcas` | 选项 | — |  |
| ☐ | `clang` | `-mno-lasx` | 选项 | — |  |
| ☐ | `clang` | `-mno-ld-seq-sa` | 选项 | — |  |
| ☐ | `clang` | `-mno-local-sdata` | 选项 | — |  |
| ☐ | `clang` | `-mno-long-calls` | 选项 | — |  |
| ☐ | `clang` | `-mno-lsx` | 选项 | — |  |
| ☐ | `clang` | `-mno-lvi-cfi` | 选项 | — |  |
| ☐ | `clang` | `-mno-lvi-hardening` | 选项 | — |  |
| ☐ | `clang` | `-mno-madd4` | 选项 | — |  |
| ☐ | `clang` | `-mno-memops` | 选项 | — |  |
| ☐ | `clang` | `-mno-movt` | 选项 | — |  |
| ☐ | `clang` | `-mno-ms-bitfields` | 选项 | — |  |
| ☐ | `clang` | `-mno-msa` | 选项 | — |  |
| ☐ | `clang` | `-mno-mt` | 选项 | — |  |
| ☐ | `clang` | `-mno-neg-immediates` | 选项 | — |  |
| ☐ | `clang` | `-mno-nvj` | 选项 | — |  |
| ☐ | `clang` | `-mno-nvs` | 选项 | — |  |
| ☐ | `clang` | `-mno-outline` | 选项 | — |  |
| ☐ | `clang` | `-mno-outline-atomics` | 选项 | — |  |
| ☐ | `clang` | `-mno-packets` | 选项 | — |  |
| ☐ | `clang` | `-mno-pic-data-is-text-relative` | 选项 | — |  |
| ☐ | `clang` | `-mno-regnames` | 选项 | — |  |
| ☐ | `clang` | `-mno-relax` | 选项 | — |  |
| ☐ | `clang` | `-mno-restrict-it` | 选项 | — |  |
| ☐ | `clang` | `-mno-save-restore` | 选项 | — |  |
| ☐ | `clang` | `-mno-scalar-strict-align` | 选项 | — |  |
| ☐ | `clang` | `-mno-scatter` | 选项 | — |  |
| ☐ | `clang` | `-mno-scq` | 选项 | — |  |
| ☐ | `clang` | `-mno-seses` | 选项 | — |  |
| ☐ | `clang` | `-mno-stack-arg-probe` | 选项 | — |  |
| ☐ | `clang` | `-mno-strict-align` | 选项 | — |  |
| ☐ | `clang` | `-mno-tgsplit` | 选项 | — |  |
| ☐ | `clang` | `-mno-tls-direct-seg-refs` | 选项 | — |  |
| ☐ | `clang` | `-mno-tocdata` | 选项 | — |  |
| ☐ | `clang` | `-mno-unaligned-access` | 选项 | — |  |
| ☐ | `clang` | `-mno-unaligned-symbols` | 选项 | — |  |
| ☐ | `clang` | `-mno-v8plus` | 选项 | — |  |
| ☐ | `clang` | `-mno-vector-strict-align` | 选项 | — |  |
| ☐ | `clang` | `-mno-wavefrontsize64` | 选项 | — |  |
| ☐ | `clang` | `-mnocrc` | 选项 | — |  |
| ☐ | `clang` | `-mnop-mcount` | 选项 | — |  |
| ☐ | `clang` | `-mnvj` | 选项 | — |  |
| ☐ | `clang` | `-mnvs` | 选项 | — |  |
| ☐ | `clang` | `-module-dependency-dir` | 选项 | — |  |
| ☐ | `clang` | `-module-file-info` | 选项 | — |  |
| ☐ | `clang` | `-momit-leaf-frame-pointer` | 选项 | — |  |
| ☐ | `clang` | `-moutline` | 选项 | — |  |
| ☐ | `clang` | `-moutline-atomics` | 选项 | — |  |
| ☐ | `clang` | `-MP` | 选项 | — |  |
| ☐ | `clang` | `-mpacked-stack` | 选项 | — |  |
| ☐ | `clang` | `-mpackets` | 选项 | — |  |
| ☐ | `clang` | `-mpad-max-prefix-size` | 选项 | — |  |
| ☐ | `clang` | `-mpic-data-is-text-relative` | 选项 | — |  |
| ☐ | `clang` | `-mprefer-vector-width` | 选项 | — |  |
| ☐ | `clang` | `-mprintf-kind` | 选项 | — |  |
| ☐ | `clang` | `-MQ` | 选项 | — |  |
| ☐ | `clang` | `-mqdsp6-compat` | 选项 | — |  |
| ☐ | `clang` | `-mrecip` | 选项 | — |  |
| ☐ | `clang` | `-mrecord-mcount` | 选项 | — |  |
| ☐ | `clang` | `-mregnames` | 选项 | — |  |
| ☐ | `clang` | `-mrelax` | 选项 | — |  |
| ☐ | `clang` | `-mrelax-all` | 选项 | — |  |
| ☐ | `clang` | `-mreserve-frame-pointer-reg` | 选项 | — |  |
| ☐ | `clang` | `-mrestrict-it` | 选项 | — |  |
| ☐ | `clang` | `-mrtd` | 选项 | — |  |
| ☐ | `clang` | `-mrvv-vector-bits` | 选项 | — |  |
| ☐ | `clang` | `-msave-reg-params` | 选项 | — |  |
| ☐ | `clang` | `-msave-restore` | 选项 | — |  |
| ☐ | `clang` | `-mscalar-strict-align` | 选项 | — |  |
| ☐ | `clang` | `-mscq` | 选项 | — |  |
| ☐ | `clang` | `-mseses` | 选项 | — |  |
| ☐ | `clang` | `-msign-return-address` | 选项 | — |  |
| ☐ | `clang` | `-msimd` | 选项 | — |  |
| ☐ | `clang` | `-mskip-rax-setup` | 选项 | — |  |
| ☐ | `clang` | `-msmall-data-limit` | 选项 | — |  |
| ☐ | `clang` | `-msoft-float` | 选项 | — |  |
| ☐ | `clang` | `-msse2avx` | 选项 | — |  |
| ☐ | `clang` | `-mstack-alignment` | 选项 | — |  |
| ☐ | `clang` | `-mstack-arg-probe` | 选项 | — |  |
| ☐ | `clang` | `-mstack-probe-size` | 选项 | — |  |
| ☐ | `clang` | `-mstack-protector-guard` | 选项 | — |  |
| ☐ | `clang` | `-mstack-protector-guard-offset` | 选项 | — |  |
| ☐ | `clang` | `-mstack-protector-guard-reg` | 选项 | — |  |
| ☐ | `clang` | `-mstack-protector-guard-symbol` | 选项 | — |  |
| ☐ | `clang` | `-mstackrealign` | 选项 | — |  |
| ☐ | `clang` | `-mstrict-align` | 选项 | — |  |
| ☐ | `clang` | `-msve-streaming-vector-bits` | 选项 | — |  |
| ☐ | `clang` | `-msve-vector-bits` | 选项 | — |  |
| ☐ | `clang` | `-msvr4-struct-return` | 选项 | — |  |
| ☐ | `clang` | `-MT` | 选项 | — |  |
| ☐ | `clang` | `-mtargetos` | 选项 | — |  |
| ☐ | `clang` | `-mtgsplit` | 选项 | — |  |
| ☐ | `clang` | `-mthread-model` | 选项 | — |  |
| ☐ | `clang` | `-mtls-dialect` | 选项 | — |  |
| ☐ | `clang` | `-mtls-direct-seg-refs` | 选项 | — |  |
| ☐ | `clang` | `-mtls-size` | 选项 | — |  |
| ☐ | `clang` | `-mtocdata` | 选项 | — |  |
| ☐ | `clang` | `-mtp` | 选项 | — |  |
| ✅ | `clang` | `-mtune` | 选项 | `x build -mtune=<value> / x run -mtune=<value>` | Adjusted: x build/run -mtune=<value> validates a non-empty value and forwards the token verbatim to the external C compiler before the generated C input (target tuning for the generated C). |
| ☐ | `clang` | `-multi-lib-config` | 选项 | — |  |
| ☐ | `clang` | `-munaligned-access` | 选项 | — |  |
| ☐ | `clang` | `-munaligned-symbols` | 选项 | — |  |
| ☐ | `clang` | `-MV` | 选项 | — |  |
| ☐ | `clang` | `-mv8plus` | 选项 | — |  |
| ☐ | `clang` | `-mvector-strict-align` | 选项 | — |  |
| ☐ | `clang` | `-mvevpu` | 选项 | — |  |
| ☐ | `clang` | `-mwavefrontsize64` | 选项 | — |  |
| ☐ | `clang` | `-mxcoff-build-id` | 选项 | — |  |
| ☐ | `clang` | `-mxcoff-roptr` | 选项 | — |  |
| ☐ | `clang` | `-mzos-hlq-clang` | 选项 | — |  |
| ☐ | `clang` | `-mzos-hlq-csslib` | 选项 | — |  |
| ☐ | `clang` | `-mzos-hlq-le` | 选项 | — |  |
| ☐ | `clang` | `-mzos-sys-include` | 选项 | — |  |
| ☐ | `clang` | `-mzos-target` | 选项 | — |  |
| — | `clang` | `-no-hip-rt` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ✅ | `clang` | `-nobuiltininc` | 选项 | `x build -nobuiltininc / x run -nobuiltininc` | Adjusted: forwards -nobuiltininc to the external C compiler before the generated C input (disable builtin include directories only). |
| — | `clang` | `-nohipwrapperinc` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ✅ | `clang` | `-nostdinc` | 选项 | `x build -nostdinc / x run -nostdinc` | Adjusted: forwards -nostdinc to the external C compiler before the generated C input (disables C standard system/builtin include directories; affects the generated C compilation only). |
| — | `clang` | `-nostdinc++` | 选项 | — | C++-only clang option; X does not implement C++. |
| ✅ | `clang` | `-nostdlibinc` | 选项 | `x build -nostdlibinc / x run -nostdlibinc` | Adjusted: forwards -nostdlibinc to the external C compiler before the generated C input (disable standard system include directories only; builtin include directories remain). |
| ✅ | `clang` | `-o` | 选项 | `x build -o` | Only the linked executable/output path (x build -o output); not arbitrary compile-only output. |
| — | `clang` | `-ObjC` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-ObjC++` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| ☐ | `clang` | `-object-file-name` | 选项 | — |  |
| ✅ | `clang` | `-Ofast<value>` | 选项 | `x cc -O` | Adjusted: clang -Ofast<value> is deprecated (use -O3 -ffast-math); x cc -O accepts 0/1/2/3/s/z and forwards -O<level> to the host C compiler. |
| ☐ | `clang` | `-P` | 选项 | — |  |
| ☐ | `clang` | `-p` | 选项 | — |  |
| ✅ | `clang` | `-pedantic` | 选项 | `x build -pedantic / x run -pedantic` | Adjusted: forwards -pedantic to the external C compiler before the generated C input (warn on C language extensions in generated C). |
| ☐ | `clang` | `-pg` | 选项 | — |  |
| ✅ | `clang` | `-pipe` | 选项 | `x build -pipe / x run -pipe` | Adjusted: forwards -pipe to the external C compiler before the generated C input. |
| ☐ | `clang` | `-print-diagnostic-options` | 选项 | — |  |
| ☐ | `clang` | `-print-effective-triple` | 选项 | — |  |
| ☐ | `clang` | `-print-enabled-extensions` | 选项 | — |  |
| ☐ | `clang` | `-print-file-name` | 选项 | — |  |
| — | `clang` | `-print-ivar-layout` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| ☐ | `clang` | `-print-libgcc-file-name` | 选项 | — |  |
| — | `clang` | `-print-library-module-manifest-path` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-print-multi-flags-experimental` | 选项 | — |  |
| ☐ | `clang` | `-print-prog-name` | 选项 | — |  |
| ☐ | `clang` | `-print-resource-dir` | 选项 | — |  |
| ☐ | `clang` | `-print-rocm-search-dirs` | 选项 | — |  |
| ☐ | `clang` | `-print-runtime-dir` | 选项 | — |  |
| ☐ | `clang` | `-print-search-dirs` | 选项 | — |  |
| ☐ | `clang` | `-print-supported-cpus` | 选项 | — |  |
| ☐ | `clang` | `-print-supported-extensions` | 选项 | — |  |
| ☐ | `clang` | `-print-target-triple` | 选项 | — |  |
| ☐ | `clang` | `-print-targets` | 选项 | — |  |
| ✅ | `clang` | `-pthread` | 选项 | `x build -pthread / x run -pthread` | Adjusted: forwards -pthread to the external C compiler before the generated C input (X's runtime still selects its own platform libraries; the flag is passed through as requested). |
| ☐ | `clang` | `-Qn` | 选项 | — |  |
| ✅ | `clang` | `-Qunused-arguments` | 选项 | `x build -Qunused-arguments / x run -Qunused-arguments` | Adjusted: forwards -Qunused-arguments to the external C compiler before the generated C input (do not warn about unused driver arguments). |
| ☐ | `clang` | `-Qy` | 选项 | — |  |
| ☐ | `clang` | `-R<remark>` | 选项 | — |  |
| ☐ | `clang` | `-regcall4` | 选项 | — |  |
| ☐ | `clang` | `-relocatable-pch` | 选项 | — |  |
| ☐ | `clang` | `-resource-dir` | 选项 | — |  |
| — | `clang` | `-rewrite-legacy-objc` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| — | `clang` | `-rewrite-objc` | 选项 | — | Objective-C/Objective-C++ option; outside X language scope. |
| ☐ | `clang` | `-Rpass` | 选项 | — |  |
| ☐ | `clang` | `-Rpass-analysis` | 选项 | — |  |
| ☐ | `clang` | `-Rpass-missed` | 选项 | — |  |
| ☐ | `clang` | `-rtlib` | 选项 | — |  |
| ✅ | `clang` | `-S` | 选项 | `x build -S` | Adjusted: clang -S stops after preprocessing and compilation; x build -S has the external C compiler compile the generated C23 to assembly .s (no link), default <base>.s (also --emit-asm). |
| ☐ | `clang` | `-save-stats` | 选项 | — |  |
| ☐ | `clang` | `-save-temps` | 选项 | — |  |
| ☐ | `clang` | `-serialize-diagnostics` | 选项 | — |  |
| ☐ | `clang` | `-shared-libsan` | 选项 | — |  |
| ☐ | `clang` | `-static-libclosure` | 选项 | — |  |
| ☐ | `clang` | `-static-libsan` | 选项 | — |  |
| — | `clang` | `-static-openmp` | 选项 | — | OpenMP/OpenACC directive option; X has no OpenMP/OpenACC support. |
| ✅ | `clang` | `-std` | 选项 | `x cc -std=` | Adjusted: clang -std=<value> selects the C standard; x cc -std=<value> (or -std <value>) forwards it to the host C compiler. |
| — | `clang` | `-stdlib` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-stdlib++-isystem` | 选项 | — | C++-only clang option; X does not implement C++. |
| — | `clang` | `-sycl-std` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `-T` | 选项 | — |  |
| ☐ | `clang` | `-time` | 选项 | — |  |
| ☐ | `clang` | `-traditional-cpp` | 选项 | — |  |
| ☐ | `clang` | `-trigraphs` | 选项 | — |  |
| ✅ | `clang` | `-U` | 选项 | `x build -U / x run -U` | Adjusted: clang -U undefines a C preprocessing macro; x build/run -U <macro> (also -U<macro>) validates a non-empty macro and forwards -U <macro> to the external C compiler before the generated C input. |
| ☐ | `clang` | `-undef` | 选项 | — |  |
| ☐ | `clang` | `-unwindlib` | 选项 | — |  |
| ✅ | `clang` | `-v` | 选项 | `x build -v` | Adjusted: clang -v shows commands to run with verbose output; x build -v/--verbose prints `compile <file>: <C compiler command line>` as each build runs. |
| ☐ | `clang` | `-verify-pch` | 选项 | — |  |
| ☐ | `clang` | `-vfsoverlay` | 选项 | — |  |
| ✅ | `clang` | `-w` | 选项 | `x build -w / x run -w` | Adjusted: forwards -w to the external C compiler before the generated C input to suppress C compiler warnings (the generated C is not hand-written C source). |
| ✅ | `clang` | `-W<warning>` | 选项 | `x cc -W<warning>` | Adjusted: clang -W<warning> enables a warning; x cc accepts any -W* switch (including -Wall/-Wextra/-Werror/-Wpedantic/-Wno-unused*) and forwards it to the host C compiler. |
| ✅ | `clang` | `-Wa,<arg>` | 选项 | `x build -Wa,<arg> / x run -Wa,<arg>` | Adjusted: x build/run -Wa,<arg> validates a non-empty payload and forwards the token verbatim to the external C compiler before the generated C input (assembler pass-through). |
| ✅ | `clang` | `-Wl,<arg>` | 选项 | `x build -Wl,<arg> / x run -Wl,<arg>` | Adjusted: x build/run -Wl,<arg> validates a non-empty payload and forwards the token verbatim to the external C compiler after `-o out_file` and before the default link libraries. |
| ☐ | `clang` | `-working-directory` | 选项 | — |  |
| ✅ | `clang` | `-Wp,<arg>` | 选项 | `x build -Wp,<arg> / x run -Wp,<arg>` | Adjusted: x build/run -Wp,<arg> validates a non-empty payload and forwards the token verbatim to the external C compiler before the generated C input (preprocessor pass-through). |
| ✅ | `clang` | `-x` | 选项 | `x cc -x` | Adjusted: clang -x <language> treats inputs as <language>; x cc -x <language> forwards it to the host C compiler. |
| ☐ | `clang` | `-Xanalyzer` | 选项 | — |  |
| ☐ | `clang` | `-Xarch_<arch>` | 选项 | — |  |
| ☐ | `clang` | `-Xarch_device` | 选项 | — |  |
| ☐ | `clang` | `-Xarch_host` | 选项 | — |  |
| ☐ | `clang` | `-Xassembler` | 选项 | — |  |
| ☐ | `clang` | `-Xclang` | 选项 | — |  |
| ☐ | `clang` | `-Xclangas` | 选项 | — |  |
| ☐ | `clang` | `-Xcuda-fatbinary` | 选项 | — |  |
| ☐ | `clang` | `-Xcuda-ptxas` | 选项 | — |  |
| ✅ | `clang` | `-Xlinker` | 选项 | `x build -Xlinker / x run -Xlinker` | Adjusted: x build/run -Xlinker <arg> validates a non-empty argument and forwards -Xlinker <arg> to the external C linker arguments after `-o out_file` and before the default link libraries. |
| ☐ | `clang` | `-Xoffload-linker<triple>` | 选项 | — |  |
| ☐ | `clang` | `-Xopenmp-target` | 选项 | — |  |
| ☐ | `clang` | `-Xpreprocessor` | 选项 | — |  |
| ☐ | `clang` | `-Xthinlto-distributor` | 选项 | — |  |
| ☐ | `clang` | `-z` | 选项 | — |  |
| — | `clang` | `/hlsl-all-resources-bound` | 选项 | — | HLSL/DXC/SPIR-V shader option; outside X language scope. |
| ✅ | `clang` | `clang` | 命令 | `x build` | Compiler-driver role: x build compiles X source files (C compilation is delegated via --cc); not a drop-in clang/C driver. |
| — | `nm` | `--ifunc-chars` | 选项 | — | GNU nm 的 --ifunc-chars 自定义 ifunc 符号字符，X nm 使用固定类型字符，非目标 |
| ✅ | `nm` | `--no-demangle` | 选项 | `x nm --no-demangle` | Adjusted: GNU nm --no-demangle keeps symbol names low-level; x nm does not demangle unless -C/--demangle is given (--no-demangle is the default). |
| — | `nm` | `--no-recurse-limit` | 选项 | — | GNU nm 的 demangle 递归上限开关，X nm 的 Itanium 反修饰为固定子集，非目标 |
| — | `nm` | `--plugin` | 选项 | — | GNU nm 插件（BFD plugin）机制，X 原生 nm 不加载外部插件，非目标 |
| ✅ | `nm` | `--quiet` | 选项 | `x nm --quiet` | Adjusted: GNU nm --quiet suppresses the no-symbols diagnostic; x nm --quiet suppresses the file header line. |
| — | `nm` | `--recurse-limit` | 选项 | — | GNU nm 的 demangle 递归上限开关，X nm 的 Itanium 反修饰为固定子集，非目标 |
| ✅ | `nm` | `--size-sort` | 选项 | `x nm --size-sort` | Adjusted: GNU nm --size-sort sorts by size; x nm --size-sort does the same. |
| — | `nm` | `--special-syms` | 选项 | — | GNU nm 的 --special-syms 显示目标架构特殊符号，X nm 只列符号表条目，非目标 |
| — | `nm` | `--synthetic` | 选项 | — | GNU nm 的 --synthetic 显示合成符号，X nm 只列符号表条目，非目标 |
| — | `nm` | `--target` | 选项 | — | GNU nm 的 --target=BFDNAME 选择 BFD 目标格式；X nm 自动识别 COFF/ELF64，非目标 |
| — | `nm` | `--unicode` | 选项 | — | GNU nm 的 --unicode 字符转义策略，X nm 原样输出符号名，非目标 |
| — | `nm` | `--without-symbol-versions` | 选项 | — | GNU nm 的符号版本后缀控制，X nm 不解析 ELF 符号版本，非目标 |
| ✅ | `nm` | `-A` | 选项 | `x nm -A` | Adjusted: GNU nm -A prints the file name before every symbol; x nm -A/-o/--print-file-name does the same. |
| ✅ | `nm` | `-a` | 选项 | `x nm -a` | Adjusted: GNU nm -a shows debugger-only symbols; x nm -a/--debug-syms includes debug symbols. |
| — | `nm` | `-B` | 选项 | — | GNU nm 的 -B（BSD 输出格式），X nm 使用固定 16 进制地址格式，非目标 |
| ✅ | `nm` | `-C` | 选项 | `x nm -C` | Adjusted: GNU nm -C demangles C++ names; x nm -C/--demangle demangles the common Itanium subset. |
| ✅ | `nm` | `-D` | 选项 | `x nm -D` | Adjusted: GNU nm -D shows dynamic symbols; x nm -D/--dynamic reads ELF .dynsym. |
| — | `nm` | `-e` | 选项 | — | GNU nm 的 -e（忽略，兼容选项），非目标 |
| — | `nm` | `-f` | 选项 | — | GNU nm 的 -f/--format 输出格式选择（bsd/sysv/posix/just-symbols），X nm 提供固定格式与 -j，非目标 |
| ✅ | `nm` | `-g` | 选项 | `x nm -g` | Adjusted: GNU nm -g shows external symbols only; x nm -g/--extern-only does the same. |
| ✅ | `nm` | `-h` | 选项 | `x nm -h` | Adjusted: GNU nm -h prints help; x nm -h/--help prints help. |
| ✅ | `nm` | `-j` | 选项 | `x nm -j` | Adjusted: GNU nm -j prints just symbol names; x nm -j/--just-symbols does the same. |
| — | `nm` | `-l` | 选项 | — | GNU nm 的 -l 行号信息（需 DWARF 解析），X nm 不解析 DWARF，非目标 |
| ✅ | `nm` | `-n` | 选项 | `x nm -n` | Adjusted: GNU nm -n sorts numerically by address; x nm -n/--numeric-sort does the same. |
| ✅ | `nm` | `-o` | 选项 | `x nm -o` | Adjusted: GNU nm -o is the same as -A; x nm -o prepends the file name. |
| — | `nm` | `-P` | 选项 | — | GNU nm 的 -P（POSIX 输出格式），X nm 使用固定格式，非目标 |
| ✅ | `nm` | `-p` | 选项 | `x nm -p` | Adjusted: GNU nm -p does not sort; x nm -p/--no-sort preserves symbol table order. |
| — | `nm` | `-r` | 选项 | — | GNU nm 的 -r 逆序排序，X nm 提供 -n/-p/--size-sort，非目标 |
| ✅ | `nm` | `-S` | 选项 | `x nm -S` | Adjusted: GNU nm -S prints symbol sizes; x nm -S/--print-size prints ELF symbol sizes. |
| — | `nm` | `-s` | 选项 | — | GNU nm 的 -s 打印归档索引（armap），X nm 直接遍历归档成员，非目标 |
| — | `nm` | `-t` | 选项 | — | GNU nm 的 -t 基数选择（d/o/x），X nm 固定 16 进制，非目标 |
| ✅ | `nm` | `-U` | 选项 | `x nm -U` | Adjusted: GNU nm -U shows defined symbols only; x nm -U/--defined-only does the same. |
| ✅ | `nm` | `-u` | 选项 | `x nm -u` | Adjusted: GNU nm -u shows undefined symbols only; x nm -u/--undefined-only does the same. |
| ✅ | `nm` | `-V` | 选项 | `x nm -V` | Adjusted: GNU nm -V prints the version; x nm -V/--version prints the version. |
| — | `nm` | `-W` | 选项 | — | GNU nm 的 -W 忽略弱符号，X nm 不区分弱符号，非目标 |
| — | `nm` | `-X` | 选项 | — | GNU nm 的 -X（忽略，兼容选项），非目标 |
| — | `nm` | `@FILE` | 选项 | — | GNU nm 的 @FILE 响应文件语法，X 原生 nm 不支持响应文件，非目标 |
| ✅ | `nm` | `nm` | 命令 | `x nm` | Native pure-X nm: list COFF/ELF64 object, archive and executable symbols (no external nm). |
| — | `objdump` | `--[no-]show-raw-insn` | 选项 | — | GNU objdump 的原始指令字节开关，X objdump -d 固定同时显示字节与助记符，非目标 |
| — | `objdump` | `--adjust-vma` | 选项 | — | GNU objdump 的 --adjust-vma 地址偏移显示，X objdump 显示文件内 VMA，非目标 |
| — | `objdump` | `--ctf` | 选项 | — | GNU objdump 的 CTF 调试格式显示，X objdump 不解析 CTF，非目标 |
| — | `objdump` | `--ctf-parent` | 选项 | — | GNU objdump 的 CTF 调试格式显示，X objdump 不解析 CTF，非目标 |
| — | `objdump` | `--debug-dir` | 选项 | — | GNU objdump 的独立调试文件搜索目录，X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `--disassemble` | 选项 | — | GNU objdump 的 --disassemble=<sym> 按符号反汇编，X objdump 提供 -d/-D/-j，非目标 |
| — | `objdump` | `--disassembler-color` | 选项 | — | GNU objdump 的反汇编着色，X objdump 输出纯文本，非目标 |
| — | `objdump` | `--dwarf-check` | 选项 | — | GNU objdump 的 DWARF 一致性检查，X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `--dwarf-depth` | 选项 | — | GNU objdump 的 DWARF 深度限制，X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `--dwarf-start` | 选项 | — | GNU objdump 的 DWARF 起始偏移，X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `--file-start-context` | 选项 | — | GNU objdump 的 -S 源码上下文选项，X objdump 不混排源码，非目标 |
| — | `objdump` | `--inlines` | 选项 | — | GNU objdump 的内联信息（需 DWARF），X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `--insn-width` | 选项 | — | GNU objdump 的每行指令字节宽度，X objdump 固定单行格式，非目标 |
| — | `objdump` | `--map-global-vars` | 选项 | — | GNU objdump 的全局变量内存映射显示，非目标 |
| — | `objdump` | `--no-addresses` | 选项 | — | GNU objdump 的地址隐藏开关，X objdump 固定显示地址，非目标 |
| — | `objdump` | `--no-recurse-limit` | 选项 | — | GNU objdump 的 demangle 递归上限开关，非目标 |
| — | `objdump` | `--prefix` | 选项 | — | GNU objdump 的 -S 源码路径前缀，X objdump 不混排源码，非目标 |
| — | `objdump` | `--prefix-addresses` | 选项 | — | GNU objdump 的完整地址前缀格式，X objdump 使用固定格式，非目标 |
| — | `objdump` | `--prefix-strip` | 选项 | — | GNU objdump 的 -S 源码路径裁剪，X objdump 不混排源码，非目标 |
| — | `objdump` | `--recurse-limit` | 选项 | — | GNU objdump 的 demangle 递归上限开关，非目标 |
| — | `objdump` | `--sframe` | 选项 | — | GNU objdump 的 SFrame 节显示，X objdump 不解析 SFrame，非目标 |
| — | `objdump` | `--show-all-symbols` | 选项 | — | GNU objdump 的反汇编同地址多符号显示，X objdump 不标注符号，非目标 |
| — | `objdump` | `--source-comment` | 选项 | — | GNU objdump 的 -S 源码行前缀，X objdump 不混排源码，非目标 |
| — | `objdump` | `--special-syms` | 选项 | — | GNU objdump 的特殊符号显示，X objdump 只列符号表条目，非目标 |
| — | `objdump` | `--start-address` | 选项 | — | GNU objdump 的反汇编地址范围过滤，X objdump 提供 -j 节过滤，非目标 |
| — | `objdump` | `--stop-address` | 选项 | — | GNU objdump 的反汇编地址范围过滤，X objdump 提供 -j 节过滤，非目标 |
| — | `objdump` | `--unicode` | 选项 | — | GNU objdump 的 --unicode 字符转义策略，非目标 |
| — | `objdump` | `--visualize-jumps` | 选项 | — | GNU objdump 的跳转 ASCII 可视化，X objdump 输出线性反汇编，非目标 |
| — | `objdump` | `-a` | 选项 | — | GNU objdump 的归档头显示，X objdump 直接按成员输出，非目标 |
| — | `objdump` | `-b` | 选项 | — | GNU objdump 的 -b/--target=BFDNAME 目标格式选择；X objdump 自动识别 COFF/ELF64，非目标 |
| — | `objdump` | `-C` | 选项 | — | GNU objdump 的 -C 反修饰，X objdump 原样输出符号名，非目标 |
| ✅ | `objdump` | `-D` | 选项 | `x objdump -D` | Adjusted: GNU objdump -D disassembles all sections; x objdump -D/--disassemble-all does the same. |
| ✅ | `objdump` | `-d` | 选项 | `x objdump -d` | Adjusted: GNU objdump -d disassembles executable sections; x objdump -d/--disassemble uses the built-in x86-64 disassembler. |
| — | `objdump` | `-e` | 选项 | — | GNU objdump 的 ctags 风格调试信息，X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `-EB` | 选项 | — | GNU objdump 的字节序假设，X objdump 只处理小端 x86-64，非目标 |
| — | `objdump` | `-EL` | 选项 | — | GNU objdump 的字节序假设，X objdump 只处理小端 x86-64，非目标 |
| — | `objdump` | `-F` | 选项 | — | GNU objdump 的 -F 文件偏移显示，X objdump -h 固定显示 File off 列，非目标 |
| ✅ | `objdump` | `-f` | 选项 | `x objdump -f` | Adjusted: GNU objdump -f shows file headers; x objdump -f/--file-headers prints the header summary. |
| — | `objdump` | `-G` | 选项 | — | GNU objdump 的 STABS 显示，X objdump 不解析 STABS，非目标 |
| — | `objdump` | `-g` | 选项 | — | GNU objdump 的调试信息显示，X objdump 不解析 DWARF，非目标 |
| ✅ | `objdump` | `-H` | 选项 | `x objdump --help` | Adjusted: GNU objdump -H/--help prints help; x objdump --help prints help. |
| ✅ | `objdump` | `-h` | 选项 | `x objdump -h` | Adjusted: GNU objdump -h shows section headers; x objdump -h/--section-headers/--headers does the same. |
| — | `objdump` | `-I` | 选项 | — | GNU objdump 的 -S 源码搜索目录，X objdump 不混排源码，非目标 |
| — | `objdump` | `-i` | 选项 | — | GNU objdump 的 --info 列出支持的 BFD 目标格式，X objdump 固定 COFF/ELF64，非目标 |
| ✅ | `objdump` | `-j` | 选项 | `x objdump -j` | Adjusted: GNU objdump -j restricts output to a section; x objdump -j <name>/--section=<name> does the same. |
| — | `objdump` | `-L` | 选项 | — | GNU objdump 的独立调试文件链接处理，X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `-l` | 选项 | — | GNU objdump 的 -l 行号信息（需 DWARF），X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `-M` | 选项 | — | GNU objdump 的 -M 反汇编器选项透传，X objdump 使用内置 x86-64 反汇编器，非目标 |
| — | `objdump` | `-m` | 选项 | — | GNU objdump 的 -m/--architecture 选择，X objdump 固定 x86-64，非目标 |
| — | `objdump` | `-P` | 选项 | — | GNU objdump 的 -P 私有头显示，非目标 |
| — | `objdump` | `-p` | 选项 | — | GNU objdump 的 -p 私有头显示，非目标 |
| — | `objdump` | `-R` | 选项 | — | GNU objdump 的动态重定位显示，X objdump 不解析动态重定位，非目标 |
| — | `objdump` | `-r` | 选项 | — | GNU objdump 的重定位表显示，X objdump 不显示重定位条目，非目标 |
| — | `objdump` | `-S` | 选项 | — | GNU objdump 的 -S 源码混排，X objdump 不混排源码，非目标 |
| — | `objdump` | `-s` | 选项 | — | GNU objdump 的 -s 全节内容十六进制转储，X objdump 提供 -h/-t/-d/-D，非目标 |
| — | `objdump` | `-T` | 选项 | — | GNU objdump 的动态符号表显示，X objdump 的 -t 显示静态符号表，非目标 |
| ✅ | `objdump` | `-t` | 选项 | `x objdump -t` | Adjusted: GNU objdump -t shows the symbol table; x objdump -t/--syms/--symbols does the same. |
| — | `objdump` | `-U[d\|l\|i\|x\|e\|h]` | 选项 | — | GNU objdump 的 UTF-8 字符显示控制，非目标 |
| — | `objdump` | `-v` | 选项 | — | GNU objdump 的 -v/--version 别名，X objdump 使用 -V/--version，非目标 |
| — | `objdump` | `-W` | 选项 | — | GNU objdump 的 DWARF 节显示，X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `-w` | 选项 | — | GNU objdump 的宽行格式开关，X objdump 使用固定宽行格式，非目标 |
| — | `objdump` | `-WK` | 选项 | — | GNU objdump 的 DWARF 链接跟随，X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `-Wk` | 选项 | — | GNU objdump 的 DWARF 链接显示，X objdump 不解析 DWARF，非目标 |
| — | `objdump` | `-WN` | 选项 | — | GNU objdump 的 DWARF 链接跟随开关，X objdump 不解析 DWARF，非目标 |
| ✅ | `objdump` | `-x` | 选项 | `x objdump -x` | Adjusted: GNU objdump -x shows all headers; x objdump -x/--all-headers prints file, section and symbol headers. |
| — | `objdump` | `-Z` | 选项 | — | GNU objdump 的节解压显示，X objdump 不处理压缩节，非目标 |
| — | `objdump` | `-z` | 选项 | — | GNU objdump 的零块反汇编开关，X objdump 反汇编全部节字节，非目标 |
| — | `objdump` | `@<file>` | 选项 | — | GNU objdump 的 @file 响应文件语法，X 原生 objdump 不支持响应文件，非目标 |
| ✅ | `objdump` | `objdump` | 命令 | `x objdump` | Native pure-X objdump: COFF/ELF64 section headers, symbol table and x86-64 disassembly summary (no external objdump). |
| — | `ranlib` | `--plugin` | 选项 | — | GNU ranlib 插件（BFD plugin）机制，X 用 `x ar s` 重建索引，非目标 |
| — | `ranlib` | `-D` | 选项 | — | GNU ranlib 的 -D 确定性时间戳（默认），X ar 归档默认确定性（--deterministic），非目标 |
| ✅ | `ranlib` | `-h` | 选项 | `x ar --help` | Adjusted: GNU ranlib -h prints help; x ar --help prints the ar help (including the s operation). |
| — | `ranlib` | `-t` | 选项 | — | GNU ranlib 的 -t 更新索引时间戳，X ar 归档默认零时间戳，非目标 |
| — | `ranlib` | `-U` | 选项 | — | GNU ranlib 的 -U 实际时间戳，X ar 归档默认零时间戳，非目标 |
| — | `ranlib` | `-v` | 选项 | — | GNU ranlib 的 -v 版本输出，X 用 `x ar --version`，非目标 |
| — | `ranlib` | `@<file>` | 选项 | — | GNU ranlib 的 @file 响应文件语法，非目标 |
| ✅ | `ranlib` | `ranlib` | 命令 | `x ar s` | Adjusted: GNU ranlib builds the archive symbol index; x ar s rebuilds the symbol index of an archive. |
| — | `strip` | `--info` | 选项 | — | GNU strip 的 --info 列出支持的 BFD 目标格式，X strip 固定 COFF/ELF64，非目标 |
| — | `strip` | `--keep-file-symbols` | 选项 | — | GNU strip 的 --keep-file-symbols 保留文件符号，X strip 固定移除 .file 符号，非目标 |
| ✅ | `strip` | `--keep-section` | 选项 | `x strip --keep-section=` | Adjusted: GNU strip --keep-section=<name> keeps a section; x strip --keep-section=<name> keeps it even if it looks like debug info. |
| — | `strip` | `--keep-section-symbols` | 选项 | — | GNU strip 的节符号保留开关，X strip 固定移除被删节的节符号，非目标 |
| — | `strip` | `--no-merge-notes` | 选项 | — | GNU strip 的 note 合并控制，X strip 不处理 note 节，非目标 |
| — | `strip` | `--only-keep-debug` | 选项 | — | GNU strip 的 --only-keep-debug 分离调试信息，X strip 只做裁剪，非目标 |
| — | `strip` | `--plugin` | 选项 | — | GNU strip 插件（BFD plugin）机制，X 原生 strip 不加载外部插件，非目标 |
| — | `strip` | `--remove-relocations` | 选项 | — | GNU strip 的按节移除重定位，X strip 保留重定位并重映射符号索引，非目标 |
| — | `strip` | `--strip-dwo` | 选项 | — | GNU strip 的 DWO 节移除，X strip 不处理 DWO 节，非目标 |
| — | `strip` | `--strip-section-headers` | 选项 | — | GNU strip 的节头移除（破坏性），X strip 保留节头，非目标 |
| — | `strip` | `--strip-unneeded` | 选项 | — | GNU strip 的 --strip-unneeded 仅保留重定位所需符号，X strip 提供 -g（调试节）与 -s（全部符号），非目标 |
| — | `strip` | `-D` | 选项 | — | GNU strip 的确定性归档开关（仅归档），X strip 只处理对象文件，非目标 |
| — | `strip` | `-F` | 选项 | — | GNU strip 的 -F/--target 输入输出格式选择，X strip 自动识别 COFF/ELF64，非目标 |
| ✅ | `strip` | `-g` | 选项 | `x strip -g` | Adjusted: GNU strip -g/-S/--strip-debug removes debug sections; x strip -g/-S/--strip-debug does the same (default). |
| ✅ | `strip` | `-h` | 选项 | `x strip -h` | Adjusted: GNU strip -h/--help prints help; x strip -h/--help prints help. |
| — | `strip` | `-I` | 选项 | — | GNU strip 的 -I/--input-target 格式选择，X strip 自动识别 COFF/ELF64，非目标 |
| — | `strip` | `-K` | 选项 | — | GNU strip 的 -K/--keep-symbol 保留指定符号，X strip 不提供按符号保留，非目标 |
| — | `strip` | `-M` | 选项 | — | GNU strip 的 -M/--merge-notes 开关，X strip 不处理 note 节，非目标 |
| — | `strip` | `-N` | 选项 | — | GNU strip 的 -N/--strip-symbol 移除指定符号，X strip 不提供按符号移除，非目标 |
| — | `strip` | `-O` | 选项 | — | GNU strip 的 -O/--output-target 格式选择，X strip 自动识别 COFF/ELF64，非目标 |
| ✅ | `strip` | `-o` | 选项 | `x strip -o` | Adjusted: GNU strip -o <file> writes the output to <file>; x strip -o <file> does the same (single input). |
| — | `strip` | `-p` | 选项 | — | GNU strip 的 -p/--preserve-dates 保留时间戳，X strip 不保留时间戳，非目标 |
| — | `strip` | `-R` | 选项 | — | GNU strip 的 -R/--remove-section 移除指定节，X strip 提供 --keep-section 反向控制，非目标 |
| ✅ | `strip` | `-s` | 选项 | `x strip -s` | Adjusted: GNU strip -s/--strip-all removes all symbols and debug sections; x strip -s/--strip-all does the same. |
| — | `strip` | `-U` | 选项 | — | GNU strip 的 -U/--disable-deterministic-archives（仅归档），非目标 |
| ✅ | `strip` | `-V` | 选项 | `x strip -V` | Adjusted: GNU strip -V/--version prints the version; x strip -V/--version prints the version. |
| — | `strip` | `-v` | 选项 | — | GNU strip 的 -v/--verbose 逐文件输出，X strip 默认输出每文件摘要行，非目标 |
| — | `strip` | `-w` | 选项 | — | GNU strip 的 -w/--wildcard 通配符符号匹配，X strip 不提供按符号过滤，非目标 |
| — | `strip` | `-X` | 选项 | — | GNU strip 的 -X/--discard-locals 移除编译器局部符号，X strip 提供 -g/-s，非目标 |
| — | `strip` | `-x` | 选项 | — | GNU strip 的 -x/--discard-all 移除非全局符号，X strip 提供 -g/-s，非目标 |
| ✅ | `strip` | `strip` | 命令 | `x strip` | Native pure-X strip: remove debug sections from COFF/ELF64 objects (no external strip). |
