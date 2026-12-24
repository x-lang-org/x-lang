# X 工具链逐项对应表：C（clang 22 驱动 + binutils 伴随工具）

> 审计日期：2026-12-24 · 基线：clang 22.1.8 (zig cc) + GNU binutils ar/ranlib/nm/objdump/strip (msys64 ucrt64) · 由 `compiler/tools/toolchain_coverage/gen_tables.py` 从 `data/c_inventory.json` 与 `map_c.py` 生成；请勿手工编辑。

- 来源项总数：**1403**
- 有 X 对应（✅）：**50**
- 未覆盖缺口（☐）：**1001**
- 非目标/不适用（—）：**352**
- 覆盖率（✅/(✅+☐)，不含非目标）：**4.76%**（50/1051）

状态口径：**✅** 表示 X 工具链已有经 `x_cli_catalog.py` 登记并由 `compiler/tests/toolchain_cli/run.py` 或 stage1 parity 验证的对应；**☐** 为尚未实现/未核对的缺口；**—** 为非目标或不适用（说明列逐条给出理由，不计入覆盖率分母）。

## 统计

| 类别 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 总计 | 1403 | 50 | 1001 | 352 |

### 按类型

| 类型 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| 命令 (`command`) | 6 | 1 | 0 | 5 |
| 选项 (`option`) | 1397 | 49 | 1001 | 347 |

### 分组分布

| 分组 | 总数 | ✅ | ☐ | — |
| --- | ---: | ---: | ---: | ---: |
| `ar` | 32 | 0 | 0 | 32 |
| `clang` | 1225 | 50 | 1001 | 174 |
| `nm` | 38 | 0 | 0 | 38 |
| `objdump` | 69 | 0 | 0 | 69 |
| `ranlib` | 8 | 0 | 0 | 8 |
| `strip` | 31 | 0 | 0 | 31 |

## 完整项表（1403 行）

| 状态 | 分组 | 来源项 | 类型 | X 对应 | 说明 |
| --- | --- | --- | --- | --- | --- |
| — | `ar` | `--output` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `--plugin` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `--record-libdeps` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `--target` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `--thin` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `@<file>` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[a]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[b]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[c]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[D]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[f]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[l <text> ]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[N]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[O]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[o]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[P]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[S]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[s]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[T]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[U]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[u]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[V]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `[v]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `ar` | 命令 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `d` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `m[ab]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `p` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `q[f]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `r[ab][f][u]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `s` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `t[O][v]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
| — | `ar` | `x[o]` | 选项 | — | GNU binutils archiver ar; X does not implement binutils companion tools (provided by the system/external C toolchain), non-goal |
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
| ☐ | `clang` | `-E` | 选项 | — |  |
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
| ☐ | `clang` | `-fcf-protection` | 选项 | — |  |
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
| ☐ | `clang` | `-fdelete-null-pointer-checks` | 选项 | — |  |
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
| ☐ | `clang` | `-fexceptions` | 选项 | — |  |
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
| ☐ | `clang` | `-ffast-math` | 选项 | — |  |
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
| ☐ | `clang` | `-finline-functions` | 选项 | — |  |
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
| ☐ | `clang` | `-fjump-tables` | 选项 | — |  |
| ☐ | `clang` | `-fkeep-persistent-storage-variables` | 选项 | — |  |
| ☐ | `clang` | `-fkeep-static-consts` | 选项 | — |  |
| ☐ | `clang` | `-fkeep-system-includes` | 选项 | — |  |
| ☐ | `clang` | `-flax-vector-conversions` | 选项 | — |  |
| ☐ | `clang` | `-floop-interchange` | 选项 | — |  |
| ☐ | `clang` | `-flto` | 选项 | — |  |
| ☐ | `clang` | `-flto-jobs` | 选项 | — |  |
| ☐ | `clang` | `-flto-partitions` | 选项 | — |  |
| ☐ | `clang` | `-fmacro-backtrace-limit` | 选项 | — |  |
| ☐ | `clang` | `-fmacro-prefix-map` | 选项 | — |  |
| ☐ | `clang` | `-fmath-errno` | 选项 | — |  |
| ☐ | `clang` | `-fmatrix-memory-layout` | 选项 | — |  |
| ☐ | `clang` | `-fmax-tokens` | 选项 | — |  |
| ☐ | `clang` | `-fmax-type-align` | 选项 | — |  |
| ☐ | `clang` | `-fmemory-profile` | 选项 | — |  |
| ☐ | `clang` | `-fmemory-profile-use` | 选项 | — |  |
| ☐ | `clang` | `-fmerge-all-constants` | 选项 | — |  |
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
| ☐ | `clang` | `-fno-delete-null-pointer-checks` | 选项 | — |  |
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
| ☐ | `clang` | `-fno-exceptions` | 选项 | — |  |
| ☐ | `clang` | `-fno-experimental-late-parse-attributes` | 选项 | — |  |
| ☐ | `clang` | `-fno-experimental-loop-fusion` | 选项 | — |  |
| — | `clang` | `-fno-experimental-relative-c++-abi-vtables` | 选项 | — | C++-only clang option; X does not implement C++. |
| ☐ | `clang` | `-fno-experimental-sanitize-metadata` | 选项 | — |  |
| ☐ | `clang` | `-fno-fat-lto-objects` | 选项 | — |  |
| ☐ | `clang` | `-fno-file-reproducible` | 选项 | — |  |
| ☐ | `clang` | `-fno-fine-grained-bitfield-accesses` | 选项 | — |  |
| ☐ | `clang` | `-fno-finite-loops` | 选项 | — |  |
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
| ☐ | `clang` | `-fno-jump-tables` | 选项 | — |  |
| ☐ | `clang` | `-fno-keep-persistent-storage-variables` | 选项 | — |  |
| ☐ | `clang` | `-fno-keep-static-consts` | 选项 | — |  |
| ☐ | `clang` | `-fno-knr-functions` | 选项 | — |  |
| ☐ | `clang` | `-fno-loop-interchange` | 选项 | — |  |
| ☐ | `clang` | `-fno-lto` | 选项 | — |  |
| ☐ | `clang` | `-fno-memory-profile` | 选项 | — |  |
| ☐ | `clang` | `-fno-merge-all-constants` | 选项 | — |  |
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
| ☐ | `clang` | `-fno-optimize-sibling-calls` | 选项 | — |  |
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
| ☐ | `clang` | `-fno-short-wchar` | 选项 | — |  |
| ☐ | `clang` | `-fno-show-column` | 选项 | — |  |
| ☐ | `clang` | `-fno-show-source-location` | 选项 | — |  |
| ☐ | `clang` | `-fno-signed-char` | 选项 | — |  |
| ☐ | `clang` | `-fno-signed-zeros` | 选项 | — |  |
| ☐ | `clang` | `-fno-skip-odr-check-in-gmf` | 选项 | — |  |
| ☐ | `clang` | `-fno-spell-checking` | 选项 | — |  |
| ☐ | `clang` | `-fno-split-machine-functions` | 选项 | — |  |
| ☐ | `clang` | `-fno-split-stack` | 选项 | — |  |
| ☐ | `clang` | `-fno-stack-clash-protection` | 选项 | — |  |
| ✅ | `clang` | `-fno-stack-protector` | 选项 | `x build -fno-stack-protector / x run -fno-stack-protector` | Adjusted: forwards -fno-stack-protector to the external C compiler before the generated C input (disable stack protectors). |
| ☐ | `clang` | `-fno-standalone-debug` | 选项 | — |  |
| ☐ | `clang` | `-fno-strict-aliasing` | 选项 | — |  |
| ☐ | `clang` | `-fno-strict-float-cast-overflow` | 选项 | — |  |
| ☐ | `clang` | `-fno-strict-return` | 选项 | — |  |
| — | `clang` | `-fno-swift-version-independent-apinotes` | 选项 | — | Swift-specific clang option; outside X language scope. |
| — | `clang` | `-fno-sycl` | 选项 | — | CUDA/HIP/SYCL GPU offload option; X has no GPU offload dialect. |
| ☐ | `clang` | `-fno-temp-file` | 选项 | — |  |
| ☐ | `clang` | `-fno-threadsafe-statics` | 选项 | — |  |
| ☐ | `clang` | `-fno-trigraphs` | 选项 | — |  |
| ☐ | `clang` | `-fno-unified-lto` | 选项 | — |  |
| ☐ | `clang` | `-fno-unique-section-names` | 选项 | — |  |
| ☐ | `clang` | `-fno-unroll-loops` | 选项 | — |  |
| ☐ | `clang` | `-fno-use-cxa-atexit` | 选项 | — |  |
| ☐ | `clang` | `-fno-use-init-array` | 选项 | — |  |
| ☐ | `clang` | `-fno-verify-intermediate-code` | 选项 | — |  |
| ☐ | `clang` | `-fno-visibility-inlines-hidden-static-local-var` | 选项 | — |  |
| ☐ | `clang` | `-fno-xray-function-index` | 选项 | — |  |
| ☐ | `clang` | `-fno-zero-initialized-in-bss` | 选项 | — |  |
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
| ☐ | `clang` | `-fshort-enums` | 选项 | — |  |
| ☐ | `clang` | `-fshort-wchar` | 选项 | — |  |
| ☐ | `clang` | `-fshow-overloads` | 选项 | — |  |
| ☐ | `clang` | `-fshow-skipped-includes` | 选项 | — |  |
| ☐ | `clang` | `-fsigned-char` | 选项 | — |  |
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
| ☐ | `clang` | `-fstack-clash-protection` | 选项 | — |  |
| ✅ | `clang` | `-fstack-protector` | 选项 | `x build -fstack-protector / x run -fstack-protector` | Adjusted: forwards -fstack-protector to the external C compiler before the generated C input (stack protector for the generated C). |
| ✅ | `clang` | `-fstack-protector-all` | 选项 | `x build -fstack-protector-all / x run -fstack-protector-all` | Adjusted: forwards -fstack-protector-all to the external C compiler before the generated C input (stack protector for the generated C). |
| ✅ | `clang` | `-fstack-protector-strong` | 选项 | `x build -fstack-protector-strong / x run -fstack-protector-strong` | Adjusted: forwards -fstack-protector-strong to the external C compiler before the generated C input (stack protector for the generated C). |
| ☐ | `clang` | `-fstack-size-section` | 选项 | — |  |
| ☐ | `clang` | `-fstack-usage` | 选项 | — |  |
| ☐ | `clang` | `-fstandalone-debug` | 选项 | — |  |
| ☐ | `clang` | `-fstrict-aliasing` | 选项 | — |  |
| ☐ | `clang` | `-fstrict-enums` | 选项 | — |  |
| ☐ | `clang` | `-fstrict-flex-arrays` | 选项 | — |  |
| ☐ | `clang` | `-fstrict-float-cast-overflow` | 选项 | — |  |
| — | `clang` | `-fstrict-vtable-pointers` | 选项 | — | C++-only clang option; X does not implement C++. |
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
| ☐ | `clang` | `-ftrapv` | 选项 | — |  |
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
| ☐ | `clang` | `-fwrapv` | 选项 | — |  |
| ☐ | `clang` | `-fwrapv-pointer` | 选项 | — |  |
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
| ✅ | `clang` | `-g` | 选项 | `x build -g` | Debug info: x build -g/--debug forwards -g to the C compiler (adjusted: no per-level debuginfo knobs). |
| ☐ | `clang` | `-gcall-site-info` | 选项 | — |  |
| ☐ | `clang` | `-gcodeview` | 选项 | — |  |
| ☐ | `clang` | `-gcodeview-command-line` | 选项 | — |  |
| ☐ | `clang` | `-gcodeview-ghash` | 选项 | — |  |
| ☐ | `clang` | `-gdwarf` | 选项 | — |  |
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
| ☐ | `clang` | `-Ofast<value>` | 选项 | — |  |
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
| ☐ | `clang` | `-std` | 选项 | — |  |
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
| ☐ | `clang` | `-W<warning>` | 选项 | — |  |
| ✅ | `clang` | `-Wa,<arg>` | 选项 | `x build -Wa,<arg> / x run -Wa,<arg>` | Adjusted: x build/run -Wa,<arg> validates a non-empty payload and forwards the token verbatim to the external C compiler before the generated C input (assembler pass-through). |
| ✅ | `clang` | `-Wl,<arg>` | 选项 | `x build -Wl,<arg> / x run -Wl,<arg>` | Adjusted: x build/run -Wl,<arg> validates a non-empty payload and forwards the token verbatim to the external C compiler after `-o out_file` and before the default link libraries. |
| ☐ | `clang` | `-working-directory` | 选项 | — |  |
| ✅ | `clang` | `-Wp,<arg>` | 选项 | `x build -Wp,<arg> / x run -Wp,<arg>` | Adjusted: x build/run -Wp,<arg> validates a non-empty payload and forwards the token verbatim to the external C compiler before the generated C input (preprocessor pass-through). |
| ☐ | `clang` | `-x` | 选项 | — |  |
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
| — | `nm` | `--ifunc-chars` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--no-demangle` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--no-recurse-limit` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--plugin` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--quiet` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--recurse-limit` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--size-sort` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--special-syms` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--synthetic` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--target` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--unicode` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `--without-symbol-versions` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-A` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-a` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-B` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-C` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-D` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-e` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-f` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-g` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-h` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-j` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-l` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-n` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-o` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-P` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-p` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-r` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-S` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-s` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-t` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-U` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-u` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-V` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-W` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `-X` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `@FILE` | 选项 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `nm` | `nm` | 命令 | — | GNU binutils symbol lister nm; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--[no-]show-raw-insn` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--adjust-vma` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--ctf` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--ctf-parent` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--debug-dir` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--disassemble` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--disassembler-color` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--dwarf-check` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--dwarf-depth` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--dwarf-start` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--file-start-context` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--inlines` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--insn-width` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--map-global-vars` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--no-addresses` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--no-recurse-limit` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--prefix` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--prefix-addresses` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--prefix-strip` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--recurse-limit` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--sframe` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--show-all-symbols` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--source-comment` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--special-syms` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--start-address` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--stop-address` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--unicode` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `--visualize-jumps` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-a` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-b` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-C` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-D` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-d` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-e` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-EB` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-EL` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-F` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-f` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-G` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-g` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-H` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-h` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-I` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-i` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-j` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-L` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-l` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-M` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-m` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-P` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-p` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-R` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-r` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-S` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-s` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-T` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-t` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-U[d\|l\|i\|x\|e\|h]` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-v` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-W` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-w` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-WK` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-Wk` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-WN` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-x` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-Z` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `-z` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `@<file>` | 选项 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `objdump` | `objdump` | 命令 | — | GNU binutils object file disassembler/inspector objdump; X does not implement binutils companion tools, non-goal |
| — | `ranlib` | `--plugin` | 选项 | — | GNU binutils archive indexer ranlib; X does not implement binutils companion tools, non-goal |
| — | `ranlib` | `-D` | 选项 | — | GNU binutils archive indexer ranlib; X does not implement binutils companion tools, non-goal |
| — | `ranlib` | `-h` | 选项 | — | GNU binutils archive indexer ranlib; X does not implement binutils companion tools, non-goal |
| — | `ranlib` | `-t` | 选项 | — | GNU binutils archive indexer ranlib; X does not implement binutils companion tools, non-goal |
| — | `ranlib` | `-U` | 选项 | — | GNU binutils archive indexer ranlib; X does not implement binutils companion tools, non-goal |
| — | `ranlib` | `-v` | 选项 | — | GNU binutils archive indexer ranlib; X does not implement binutils companion tools, non-goal |
| — | `ranlib` | `@<file>` | 选项 | — | GNU binutils archive indexer ranlib; X does not implement binutils companion tools, non-goal |
| — | `ranlib` | `ranlib` | 命令 | — | GNU binutils archive indexer ranlib; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--info` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--keep-file-symbols` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--keep-section` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--keep-section-symbols` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--no-merge-notes` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--only-keep-debug` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--plugin` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--remove-relocations` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--strip-dwo` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--strip-section-headers` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `--strip-unneeded` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-D` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-F` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-g` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-h` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-I` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-K` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-M` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-N` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-O` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-o` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-p` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-R` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-s` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-U` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-V` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-v` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-w` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-X` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `-x` | 选项 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
| — | `strip` | `strip` | 命令 | — | GNU binutils symbol stripper strip; X does not implement binutils companion tools, non-goal |
