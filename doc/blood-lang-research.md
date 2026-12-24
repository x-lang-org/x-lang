# Blood（blood-lang.org / anomalyco/blood）研究报告

> 调查日期：2026-12-23 · 来源：<https://blood-lang.org/>、<https://github.com/anomalyco/blood>（分支 `dev`，首个公开 pre-alpha 版本 `v0.0.19`，2026-12-22 发布）、`docs/guide/*.md`、`skills/blood/SKILL.md`、`compiler/README.md`、`compiler/prove/README.md`、`pkg/verify/README.md`、`bench/wasm/README.md`、`docs/windows-bootstrap.md`、`anomalyco/blood-benchmarks`、Hacker News 讨论（id 51013015）与第三方横评。
>
> **消歧**：本文只研究 Anomaly（OpenCode 团队，作者 Kit Langton）的 Blood（`blood-lang.org` / `anomalyco/blood`）。GitHub 上另有一个同名独立研究项目 `jkindrix/blood`（代数效应 `perform`/`resume`、代数/多重派发、Generational References、内容寻址），与本项目无关，网上部分代码片段（`deep handler ...`、`resume(n)`）属于后者。

## 1. 定位与成熟度

- **一句话**：面向“构建任何东西”的快速系统编程语言，编译到原生代码与 WebAssembly；零 `unsafe`、无 GC、无生命周期标注、类型化效应/能力（`needs`/`fails`）、增量定义仓库编译器、自带原生 UI/SQL/HTTP/压缩/模型检查等第一方库，**自举编译器**（`compiler/` 与 `std/` 本身用安全 Blood 编写，仓库约 360 万行）。
- **许可证**：MIT。
- **版本/阶段**：`v0.0.19`（2026-12-22）是第一个公开 pre-alpha 版本；官方反复警告：1.0 前无向后兼容；所有权检查器仍是 pre-alpha 存在已知漏洞；密码学与 TLS 未经审计、不得用于生产；Windows x86-64 支持为实验性。
- **发布归档**：Linux x86-64（x86-64-v3，glibc 2.27+）、Linux arm64、macOS 15+ arm64；由私有 CI 构建，**非逐字节可复现**（提供 SHA-256）。Windows 需按 `docs/windows-bootstrap.md` 自建。
- **社区关注度**：2026-12-22 登上 Hacker News 首页（540 points、282 comments），讨论集中在“0.2 秒增量检查”、“无生命周期标注”与对性能宣称的质疑。

## 2. 核心设计支柱

### 2.1 无 GC、无生命周期标注的所有权（Origin-inferred ownership）

- **所有权格言**：单一写者或多读者（one writer or many readers），**无需 `'a` 生命周期参数**。检查器追踪每个只读借用（**view**）的 **origin**（来源 place）；返回 view 时可用 `from { a, b }` 给出上界；局部 view 逃逸报 `view_escapes`。
- **调用点显式模式**：
  - `x: T` —— 只读借用（参数默认）；
  - `mut x: T` —— 独占可变借用，调用点必须写 `f(mut x)`（点方法接收者自动推断 `mut`）；
  - `move x: T` —— 转移所有权，调用点写 `f(move x)`；`move s` 后原变量不可再用（`use_after_move`），重新赋值前失效。
- **默认语义**：可变值语义（mutable value semantics），赋值/传值即复制（或对按位复制类型），**无隐藏引用计数、无 CoW**；需要复制堆所有者时显式 `.clone()`，需要拥有 view 时 `.to_owned()`/`.to_vec()`。
- **零 RC 的 24 字节缓冲**：`buf<T>` 是 `{ ptr, len, cap }` 24 字节；`Vec<T>`/`Box<T>`（8B）包装一个缓冲；`str` 24 字节且 **≤23 字节走内联小字符串（零堆分配）**；递归 enum 单元是 headerless、唯一所有、`.clone()` 深拷贝。`Shared<T>`、`Channel<T>`、`Sink<T>`、`std.sys.Waker` 才使用原子引用计数。
- **线性类型（linear）**：`Shared<T>`、`std.os.Fd`、`DirFd`、`Task<T,E>`、`kv.KvDb` 等必须在每条出口恰好消费一次（`linear_not_consumed`），配合 `defer`/`errdefer` 做确定性清理；`Option<linear T>` 需 `move` 取出。`@derive(Copy)` 的类型按位复制，`linear struct`/`linear enum` 消费一次，其余为 affine（移动 `.clone()`）。
- **视图与切片**：`s[a..b]`（含 `str`）是 view；`v[i]`、`for x in v` 都是借用；`Map.get`/`Vec.get` 克隆，`get_view` 借用。视图不延长 lender 的生命，但持有 `view T` 字段会让 lender 随 holder move/clone 保持存活；规则共 14 条（见 `docs/guide/ownership.md`）。
- **无需 GC 的代价**：无隐式分配、无隐藏析构，性能可预测；代价是学习/规则复杂度（但比 Rust 无生命周期语法）以及检查器自身的 pre-alpha 缺口。

### 2.2 类型化效应与能力：`needs` / `fails` / `provide`

- 函数签名：`fn f(x: T) -> U needs { S } fails { E }`（返回类型在前，`needs`/`fails` 在后；可选 `requires cond`、`ensures { r => cond }`）。
- `needs { .. }` 声明函数使用的服务/能力（`std.sys.Fs`、`Net`、`Tasks`、`Clock`、`Env`、`Stdio`、`Arena` 等，以及 `bundle` 组合）；编译器静态检查 `service_wiring`，不能隐式访问文件系统、时钟、网络等。
- `fails { .. }` 声明可失败的错误类型（结构体/enum，需满足 `Discard`）；`fail .Bad { code: 42 }`；`?` 传播、`??` 默认值、`try { ... } catch { E { .. } => v }` 穷尽处理（支持 `|` 联合模式与 `_ => ?`）；未列出错误报 `unhandled_failure`。
- `service S default L` 指定 `main` 的默认实现层；根（`main`/测试）以 `provide { L } { .. }` 在词法作用域内静态装配层：例如测试里 `provide { std.sys.MemFs }` 换内存文件系统、`provide { std.sys.Clock.Fixed }` 换固定时钟、`provide { std.tasks.Tasks.Deterministic }` + `SimClock` 换确定性虚拟时间调度。层按 LIFO 释放状态，支持包装层（`layer S.Wrap: S needs { S }`）；**编译期解析，无运行时 vtable 税**。
- 清理：`defer action` 在 fallthrough、`return`、`?`、`fail`、`break`、`continue` 时逆序运行；`errdefer` 只在失败路径运行且不能失败；trap 跳过 defer。
- 能力边界：`package.blood` 的 `caps` 缩小包可用的能力（`[]` 全禁；`.Fs .Net .Process .Env .Stdio .Tty .Clock .Random .Db .Scheduler`）；外部包默认零权限，依赖/传递依赖需要 `Dep { caps }` 或根 `Grant { via: [...], caps }`；C 代码需 `allow_ffi: true`（**受信原生代码，不是沙箱**）或 `allow_callbacks` 列出回调名。

### 2.3 精化类型、契约、溢出与预算

- 精化类型：`type Percent = u64 where self <= 100`（或 `type Month = u8 where self >= 1 && self <= 12`）；常量越界编译期拒绝，运行时值用 `.check` 校验；`where` 违规 trap。
- 契约：`requires cond`、`ensures { r => cond }` 是**运行时检查**，官方明确“不是证明”（`requires_violation`/`ensures_violation` trap）。
- 整数溢出默认 trap（`integer_overflow`，含移位与除零）；`@overflow(wrap)` 按函数粒度改为回绕（`MIN / -1` 仍 trap）；整数转换从不 trap（绕回），浮点转换截断到类型边界/NaN 给 0。
- `@budget(max_steps:, max_heap_allocs:, max_buffer_copies:)`：编译期默认 5000 万步 / 100 万次分配；运行期超限 trap（`step_budget_exceeded` 等），用于测试热点约束；Arena 分配不计入堆预算。
- 类型系统简明：`u8..u64`、`i8..i64`、`f32`/`f64`、`bool`、`str`、`[T]`、`[T; N]`、`Vec<T>`、`Option<T>`、`Box<T>`、元组、`view T`、`Channel<T>`、`Shared<T>`、`simd<T, N>` 等；无 `as` 转换（用 `x.to_u64()`），无算术运算符重载（`==`/`!=` 走 `std.Eq`，比较走 `std.Ord`），无 `+` 拼接 `str`（`s.push(t)` / `"$name"` 插值）。闭包是二等公民（只在调用点传字面量，不能存局部/字段）；`loop (i: u64 = 0) { ... continue(i + 1) }` 有状态循环需 `break` 返回值。
- 语法细节：无 `import`（文件归属包，`namespace a.b`，点路径 `std.sys.Fs.read_text`，仅 `@prelude` 的 `Vec`/`Option`/`Result`/`Map`/`Eq`/`Ordering`/`NotFound` 裸名）；成员 `pub`/`priv` 必写；`//` 与 `///` 只有（拒绝 `/* */`）；不写分号；结构体字段默认值与 `..old` 更新语法；`is` 模式、`let .Some(v) = x else { ... }`、穷尽 `match`；`if`/`match` 是表达式；初始化构造器 `T.new`/`T.from_*`；`test "name" { ... }` 内建测试块。

### 2.4 结构化并发

- 任务代码 `needs { std.tasks.Tasks }`；`main` 用 `PoolTasks`（OS 线程；wasm32 时 `width()==1` 内联），测试可 `provide { std.tasks.Tasks.Deterministic }` 在 VM 上以纤维执行、`SimClock` 虚拟时间。
- `scope { ... }` 退出时 join 全部任务；`scope(max_concurrency = N)`；`fork { expr }` 返回线性 `Task<T,E>`（`Task.join`/`join_ok`/`cancel`）。
- 组合子：`all { a(), b() }`（失败即取消并 join 兄弟）；`race`（首个结果取消并 join 其余）；`race_ok`（首个成功，否则首个错误）；`with_timeout(d) { ... }`（取消、join、失败 `std.tasks.Timeout`；`d <= 0` 立即）。
- 并行 CPU：`par_map`（保序）、`par_for`、`par_map_dynamic`（工作窃取）、`par_for_chunks_mut`（不相交可变分片）；worker 只可达 `shareable` 服务与状态（`Mutex`、`Atomic`）。
- 同步：`std.sync.Atomic<T>`（`load/store/fetch_add/compare_exchange` + Relaxed/Acquire/Release/AcqRel/SeqCst）；`Mutex<T>`（内联线性零堆锁，`m.with { mut v => ... }`，重入/中毒 trap）；`Shared<T>`（线性原子 RC，`new`/`share`/`with`/`release*`）；`Channel<T>`（线性 MPMC FIFO，`cap 0` 为无界，`try_send`/`try_recv`/`send`/`recv`，关闭语义与 `Sink` 多生产者；取消作用域内立即返回 closed）；`WaitFlag`；`CancelToken`/`CancelSource`。
- 取消可唤醒 `sleep`、`CancelToken.wait`、`Channel.recv/send` 等（`Semaphore.acquire`/`Latch.wait` 需 `_timeout`）。

### 2.5 编译期元编程与派生

- `@derive(Copy, Eq, Hash, Ord, Show, std.Json, bind.Pack, abi.C, verify.Statechart, std.SoA...)` 在编译期生成代码；可写自定义 deriver（`@deriver(f)` + `quote { .. }`）；`blood show --expanded` 可查看展开结果。
- 编译期求值在解释器或缓存的本地编译库中运行（`BLOOD_COMPTIME_NATIVE=1/0`，`BLOOD_COMPTIME_DIFF=1` 双路差分拒绝不一致）；受 `@budget` 限制（默认 50M 步/1M 分配，最高可调 500M/10M）。
- 这是“编译期代码生成替代手写宏/样板”，与 Rust 过程宏/derive 思路相近但以 Blood 函数本身编写并在受控预算下执行。

### 2.6 定义寻址的增量存储编译器

- 每个项目由本地定义仓库 `.blood/store`（或 `.blood/store-main`，可 `--db DIR`/`$BLOOD_DB`）承载；`blood check`/`test`/`build` 自动同步磁盘编辑，按定义细粒度哈希，只重新验证受影响定义与可达测试（reaching graph）。
- 官方数据：在自身约 360 万行的仓库中，一条编译器函数单行修改的 `check` 约 **0.2 秒**（warm store，其机器）；`blood test` 跳过不可能受影响的测试；`--frozen` 拒绝磁盘已改动的检查。
- 命令族：`blood load`、`check`、`test`（`-k`、`--list`、`--seeds`、`--seed S`、`--fuzz`、`--replay bt1_...`、`--engine vm|native`、`--dev`/`--release`、`--trace`、`--slowest`、`--failed`、`--last`、`--update`、`--all-reaching`）、`lint`（`--fix`、`--dead`）、`map`、`show`（`--sig`/`--docs`/`--callers`/`--expanded`）、`build`（`--emit exe|dylib|cdylib|staticlib|ir`、`--target`、`--lto`、`--pgo`、`--asan/--tsan/--ubsan`、`--symbols`）、`run`、`bench`、`profile`（`--alloc`/`--heap-live`/`--static`/`--lines`/`--callers`/`--fn --asm`）、`pkg`（`add/remove/update/lock/fetch/why/info`）、`cache prune`、`toolchain`（`install/list/default/use`）、`update`（`curl`/`gh`，校验 SHA-256，阻止降级）、`daemon`、`lsp`、`guide`。
- 包与版本：`package.blood`/`workspace.blood` 清单；`.Blood`（官方包按发布 tag 获取）、`.Path`、`.Git { url, tag|branch|rev, path? }`；`package.lock` 锁内容，校验失败拒绝 `.blood/pkgs/` 内副本；`toolchain: "X.Y.Z"` 钉编译器版本；无中心注册表（Git tag 发布）；`blood new` 默认把 `.blood/` 排除出 Git，且 `.blood/` 缓存被视为不可信边界（官方要求删除来自不可信仓库的 `.blood/` 再重建）。
- 源码模块化：新文件需加入 `compiler/package.blood` 的 batch（按加载顺序）；新语法需等待下一个 release 才能在 `std/`/`compiler/` 使用（必须能被钉住的旧编译器构建）；编译器自身使用包内 `std/` 而非随附副本。

### 2.7 测试、性质测试与模型检查（`pkg/verify`）

- 内建 `test "name" { ... }`；`(seed: u64)` 测试默认跑 seeds 0..7，`(seed: u64, mut random: std.Tape)` 在 VM 上可再放缩（shrinking）输入；失败打印 `bt1_` token 可用 `--replay` 精确复现；`--fuzz` 定时搜索失败。
- `pkg/verify`（纯 Blood，`caps: []`）：
  - `verify.property`（`std.Tape` 随机输入 + ShortLex 再放缩）、`verify.compare`（fast vs full 差分）、`verify.simulate`；
  - `Model<S, A>`：`init`/`actions`/`step: Option<S>`/`check`，绑定 `verify.spec<M,S,A>(model)`；驱动：广度优先 `explore`/`try_explore`（含对称折叠 Folded 模式）、活性 `liveness`（公平性下时序性质）、一致性 `conform`/`refine`、线性化 `linearizable`（Wing–Gong + Lowe memo，支持 indeterminate call）、随机 campaign/sweep/walk；
  - 裁决 `Proof<A>`：`Proved { stats }`（图遍历 `Graph{states,edges,depth,folded,sccs,fair}` 或 `Linear{calls,configs,keys}`）、`Bounded`（MaxStates/MaxDepth，非证明）、`Sampled`（随机通过，非证明）、`Violated { id, detail, witness }`、`Unknown`；`Witness` 保留 Trace/Lasso/Edge/Tape 与 `bt1_` token；
  - 并发探索 `conc.blood`：无状态 DFS 与 DPOR（sleep sets）遍历确定性调度选择 `Vec<u16>`，显式弱内存模型 `WeakMem`，`RelayDetector` 非进展唤醒检测，`shrink_choices`；
  - 突变门禁 `verify.breaks`（若突变体未被抓到即 `Survived`）；可达性跟踪 `ReachTracker`（防空洞通过）；
  - 工具：`@derive(verify.Statechart)`、Mermaid 渲染、`--trace` 事件回放。
- 这是“轻量级有限模型检查 + 性质测试 + 可复现见证”，不是定理证明；穷尽性受 `max_states`/`max_depth` 限制，超出即 `Bounded` 而非 `Proved`。

### 2.8 编译器管线与 BIR 验证/证明器

- 管线目录（`compiler/README.md`）：前端 `syntax/`、`ingest/`、`resolve/`、`rewrite/`；类型/派生/编译期求值 `check/`、`derive/`、`eval/`、`comptime/`；所有权/CFG/BIR 验证 `cfg/`、`own/`、`prove/`、`bir/`、`ir/`；代码生成/链接/后端 `codegen/`、`emit/`、`llvm/`、`asm/`、`link/`、`dev/`、`dev_arm64/`、`dev_x64/`；存储与查询 `store_v2/`、`query/`、`codec/`；驱动/诊断/lint/LSP `drive/`、`drive_core/`、`diag/`、`print/`、`lint/`、`find/`、`lsp/`、`runner/`。
- 后端为 LLVM（需 Clang 16+；Windows 用 `lld-link.exe`/MSVC 工具链或 `LLVM-C.dll` 18+ 进程内生成），目标包括 macOS/Linux/Windows x64+arm64、WebAssembly（`wasm32-unknown-unknown`/`wasm32-wasip1`，需 `wasm-ld`）、Apple 各平台 staticlib 交叉编译、Android arm64；`--emit ir` 输出 LLVM IR + 仅需 Clang 的构建脚本；`--emit cdylib/staticlib/dylib/ir`、`--emit-header`、`--state-type` 热重载、`--rt-prefix` 改名运行时导出；默认 CPU 目标 x86-64-v3（AVX2）等，`BLOOD_CPU=generic` 可降。
- `compiler/prove` 是 **证书检查型验证器**（不是证明助手）：`verify_bir.blood` 共享 `BirCfg`，做结构/SSA/类型检查、数值抽象解释（`kernel.blood`/`domain.blood`）与所有权检查（`verify_bir_own.blood`），证明可消除的边界/溢出/取负/除法/移位检查（`Proved`/`IndexMax`/`NoWrap`/`NonZero`/`InRange` 等声明）；**fail-closed**：未经证明的 `Proved` 等在 `Mode.Check` 报 `ProofInvalid`；`VerifiedUnit` token 只能由 `verify_direct_unit` 产生；**无 `assume`、无 `--no-prove` 旁路**；`compiler/prove/witness.blood` 提供零搜索、无分配/递归的纯 Blood 见证回放器（路径/负环证书）；CI 中**不引入 SMT**（Z3/Bitwuzla 仅作离线差分 oracle）；`CAP_LIMIT < 2^48` 约束 `buf<T>`/`str` 容量 niche；`@overflow(wrap)` 的包装运算仅在 `Mode.Infer` 能升级为 `NoWrap` 时升级，`ShlWrap`/`ShrWrap` 保持 wrap。
- 自举：`blood build --dev blood.drive.main` 生成开发编译器；`bdev bootstrap --seed ... --out-dir ...` 跑多阶段，最后两阶段需逐字节一致；Windows CI 2026-12-22 报告两阶段逐字节匹配；但公开发布归档由私有 CI 构建，不保证逐字节可复现。

### 2.9 标准库与包生态

- `std`：prelude `Vec`/`Option`/`Result`/`Map`/`Set`/`Eq`/`Ordering`/`NotFound`；`std.text`（`str` 方法、`Chars`、UTF-8 边界、`show`、`join`）、`std.bytes`（`Bytes`、`Reader`/`Writer`、`validate_utf8`、`find`/`next_line`）、`std.num`（解析/`min/max/clamp`）、`std.sys`（`Fs`、`Stdio`、`Env`、`Clock`、`Tasks`、`Random`、`Poll`、`Net`、`Arena`、`Host`、`MemFs` 等可替换服务）、`std.os`（`Libc`、`args`、`Fd`、`SyncMode`）、`std.path`、`std.json`、`std.compress`（gzip/deflate/zstd）、`std.hash`、`std.crypto`（未审计）、`std.sync`（Atomic/Mutex/Shared/Channel/WaitFlag）、`std.task`、`std.simd`、`std.enc`、`std.r#test`（`TempDir` 等）、`std.perf`、`std.tape`、`std.mem`（`take`/`replace`）、`std.Unsafe`（仅 `std`/编译器/本地 `ffi` 包可用）、`std.SecureMap`（SipHash-1-3 随机密钥，防 HashDoS；普通 `Map`/`Set`/`OrderedMap` 无种子哈希）、`std.fmt` 等。
- 第一方 `pkg/`（均在仓库内）：`ui`（原生 GPU 窗口/控件/布局/文本/动画，含 macOS/Linux/Windows/浏览器 host）、`tui`/`terminal`/`vt`/`pty`、`http`（HTTP/1.1 与 HTTP/2 客户端/服务端、路由、SSE、WebSocket）、`tls`/`tls.io`（TLS 1.3 + X.509 验证，未审计）、`quic`（ngtcp2/OpenSSL）、`grpc`、`jsonrpc`、`jwt`、`sql`/`bsqlite`/`pg`、`kv`、`redis`、`parquet`/`arrow`/`gguf`、`csv`/`toml`/`yaml`/`xml`/`md`/`pdf`/`svg`/`mermaid`/`proto`/`config`/`semver`/`cbor`/`msgpack`、`brotli`/`lz4`/`xz`/`zip`/`tar`/`snappy`、`regex`（含 Teddy SIMD 预过滤、PCRE 风格 lookaround/backref）、`diff`/`fuzzy`/`syntax`/`grammar`/`tree_sitter`、`image`/`audio`/`flac`/`ffv1`/`color`/`gpu`/`materials`/`motion`/`noise`/`shader`、`math`/`blas`/`uint`（128/256/512 位）/`decimal`/`rational`/`kmeans`、`verify`、`walk`/`watch`/`pool`/`cache`/`trie`/`sketch`/`bitmap`/`graph`/`metrics`/`otel`/`log`/`binfmt`/`git`/`abi`/`core`/`objc`/`jni` 等。
- 自带 CLI 工具（用 Blood 写，发布为独立二进制，`apps/`）：`bgrep`（ripgrep 兼容）、`bfd`（fd 兼容并行目录搜索）、`bdu`、`bjq`、`bawk`。
- 无 `String`/`Substring` 类型（用 `str` 或 `Bytes`）；无 `Map.iter()`/`Vec.iter()`（用 `for_each`/`map`/`filter`/`fold`）；无隐式共享、无算术运算符重载、无 `as`。

## 3. 性能与基准（含官方与第三方证据）

- **网站宣称**（M5 Max 18 核等）：`bgrep` 在 50 MB 日志正则搜索比 ripgrep 14 快 2.37×，代码词搜索 2.09×，整目录计数 1.49×；`bfd` 在 AMD EPYC 9554P 8 vCPU 上比 `fd` 快 2.40×；二进制更小（bgrep 2.73 MB vs 4.57 MB；bfd 1.66 MiB vs 3.99 MiB）；Wasm 基准模块 gzip 后比 Rust 小 25%–27%（70,195 vs 95,585 B；`--opt z` 56,040 vs 74,777；再 `wasm-opt -Oz` 52,093 vs 71,464）。
- **官方自有基准仓库** `anomalyco/blood-benchmarks`（诚实披露）：41 个套件中仅 6 个有实测数据、1 个 qualified：`image` PNG 解码 3.24× vs libpng（qualified faster）；`zlib` 1.27× vs libdeflate（方向一致）；`json` 1.03×（inconclusive）；`lz4` 0.94×（inconclusive，慢）；`clbg-kernels` 几何均值 0.98× vs clang-23（provisional）；`compile-scale` 1.045M LOC 叶函数编辑 77.84 ms vs cargo check 541.2 ms（provisional，n=1–3）。**10/41 已摄入的 Blood 0.0.17 行 < 1.0×（输）**；235/235 配置门过但 **564/887 行标 NOISY**；测量在共享 8-vCPU 云主机上、标注 exploratory 不可作为裸机发布级结果；v0.0.15 起默认 `-O3`，`--lto=thin` 加 ThinLTO。
- **第三方实测**（Sulat 等）：六个 AI 模型把快速 Rust B-tree 移植到 Blood，两个模型设计超过原版（最高 >2×），但把同样设计转回 Rust 后速度持平或更快——**收益主要来自重设计而非语言本身**；一个设计在数字键上 Blood 快约 15%，文本键上 Rust 快 1.8×；小项目单行编辑 Blood check 0.03 s vs Rust 0.15 s，Blood build 2.0–2.4 s vs Rust 6.1–6.4 s；另一篇 Medium 实测 `blood build` 生成约 100 KB 原生二进制不到半秒，但克隆 360 万行仓库首次冷 `check` 在 8 GB 云机上两次被 OOM 杀掉（约 2.5–3 分钟）；第三方指出默认性质测试仅 8 个 seed，默认参数借用导致 `moved_read_param`，测试名与函数共享命名空间导致 `duplicate_definition`。
- **Hacker News 质疑**：认为“比 Rust 快”与“比 ripgrep 快 2.37×”的对比口径可疑（bgrep 用专用 SIMD Teddy/预过滤与未公开条件的 benchmark 仓库），认为 0.2 s 是 warm-cache 特定机器数据，性能营销有夸大之嫌；也有人认可“无生命周期 + 服务替换 + 模型检查”方向。官方文档自己承认所有权检查器有已知漏洞，加密/TLS 未审计。
- **结论**：Blood 在自身工具/库上成绩亮眼（部分基准 qualified），但整体处于 pre-alpha，多数基准为 exploratory/单机数据，存在明确慢于对照的条目与实际性能/内存代价（冷检查内存高、构建仍慢于最佳对照），应把它看作“快速迭代中的研究性系统语言”。

## 4. 与 X 语言的对照及可借鉴点

| 维度 | Blood | X 当前（本仓库） |
| --- | --- | --- |
| 内存模型 | 无 GC、无生命周期语法、origin 推断 view、线性类型、零 RC 缓冲 | GC 管理内存（mark-sweep、可重入全局锁）；写入 stdlib 设计文档 |
| 效应/错误 | `needs {}`/`fails {}` 静态能力 + 服务层 `provide` 可替换；`?`/`??`/`try/catch` | `Result<T, errors.Error>` 显式错误；模块分层 `core`/`platform`/`ext`；`import` 机制；无效应标注 |
| 泛型/特化 | 编译期泛型、`@derive` + `comptime`、trait 静态分派 | 静态泛型有限（运行时动态类型为主）、interface 保守检查、无 derive/宏 |
| 模块/包 | 无需 import，点路径；`package.blood` 清单、增量定义仓库 | `import` + `x.mod`/`x.sum`/`x.work`；Go 式目录布局；无包注册中心 |
| 工具链 | 自举编译器（Blood 写）、LLVM 后端、LSP/daemon、增量 store | OCaml 前端 → XIR → C23 后端；stage1 正用 X 重写成（已实现 lexer/layout/AST/parser/loader/interface/xir/lower/codegen，driver 进行中），自举固定点验证进行中 |
| 并发 | 结构化 `scope`/`fork`/`race` + 确定性 VM 调度测试 | `concurrently`/`wait for any`/`Channel<T>`；`thread`/`sync`/`channel` 扩展模块 |
| 测试/验证 | `test` 块、性质测试+再放缩+`--replay`、`pkg/verify` 有限模型检查（`Proof<A>`） | `test/language` + `test/stdlib` 434 项、`x test`/`verify_all.py`、差分测试、Lean 4 形式化（26,733 条定理/301 jobs，核心/纯算法契约模型） |
| API 覆盖 | `std`+`pkg` 较广（含原生 UI/SQL/HTTP/TLS 等），多项未审计/受限 | 455 模块，四语言逐项 API 表 100%（89,695 条目）；CLBG 12 次实测已完成 |

可借鉴且**不违背 X 现有设计**的做法：

1. **定义级增量缓存与可达测试选择**：Blood 的 store 思路（定义哈希、受影响测试重跑、JSON 诊断、`--frozen`）对 X 的 stage0/stage1 编译器与 `x test` 工具链有直接参考价值，尤其是减少 stdlib 434 项回归的等待时间（X 现有并行 verify_all 可演进为增量/缓存）。
2. **性质测试与再放缩 + 可复现 token**：X 的 `stdlib/core/lang/testing.x` 目前是断言库；可增加类似 `std.Tape` 的确定性随机 tape、失败最小化与 replay token 机制，用于正则/编码/解析器的性质测试（作为现有差分的补充而非替代）。
3. **有限状态模型检查**：Blood 的 `Model<S, A>` + `Proof<A>` 裁决分层（Proved/Bounded/Sampled/Violated/Unknown，诚实区分穷尽与抽样）值得我们为状态机类 stdlib 模块（channel、regex NFA、TLS 握手状态机）提供可执行检查；X 的 Lean 证明可作为其规范锚点。
4. **服务/能力可替换性（测试层面）**：Blood 的 `provide { MemFs }` 在词法作用域静态装配；X 可用显式传递接口/句柄达到类似效果（如 `io`/`filesystem` 的抽象或测试专用内存实现），同时保持 X 现有 `Result` 错误模型。
5. **`@budget` 式资源上限与溢出模式**：X 已有溢出/整数错误语义；可在测试框架增加步骤/分配上限，防止病态输入导致测试挂死。
6. **诚实边界披露**：Blood 的 `blood-benchmarks` 损失披露、`Proof<A>` 非证明标注、安全策略“已知缺口”写法，与 X 现有 `doc/x-bootstrap-plan.md` 缺口清单、CLBG 宿主负载披露做法一致，应继续保持。

**不建议/不适用**：引入安全带（ownership/linearity/view）会改变 X 的 GC 语言定位与全部 stdlib API；效应标注（`needs`）与 X 的显式模块/Result 错误体系冲突且成本高；无 import 的全限定路径不适合 X 的模块加载器/标准库布局；`@derive`/`comptime` 需要完整的编译期求值器与宏卫生体系，应作为独立语言演进议题评估，不能为了“像 Blood”而破坏 X 的可读性优先原则与已有 EBNF/Lean 规范。

## 5. 关键链接

- 官网：<https://blood-lang.org/>；工具页：`/bgrep`、`/bfd`、`/bdu`、`/bjq`、`/bawk`
- 仓库：<https://github.com/anomalyco/blood>（`dev` 分支；`v0.0.19` tag）
- 指南：`docs/guide/{language,ownership,effects,bytes,packages,concurrency,testing,ui,perf,ffi,style,naming,traps}.md`
- 编译器：`compiler/README.md`、`compiler/prove/README.md`、`docs/compiler-workflow.md`、`docs/blood-defaults.md`、`docs/windows-bootstrap.md`、`docs/targets.md`
- 验证库：`pkg/verify/README.md`；安全策略：`.github/SECURITY.md`
- 基准：<https://github.com/anomalyco/blood-benchmarks>、`bench/wasm/README.md`
- 讨论：<https://news.ycombinator.com/item?id=51013015>；独立评测：essamamdani.com 系列、news.sulat.com（2026-12-23）、Medium 实测文
