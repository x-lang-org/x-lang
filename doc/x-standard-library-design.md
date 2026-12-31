# X 语言标准库设计（草案 0.1）

> 日期：2026-12-19（2026-12-20 更新实现状态与分层目录；2026-12-31 确立四语言并集与 C>Go>Zig>Rust 优先级仲裁、完成运行时原语收敛） · 状态：设计基线 45/45 模块已实现；当前标准库实际实现 **457 个模块**（按目录树 core 92 / platform 54 / ext 311，目录组织参考 C/Go/Zig/Rust；四语言标准库并集全量保留，不删除任何模块），逐项 API 对应见 [api-coverage/README.md](api-coverage/README.md)（C23、Go 1.27、Zig 0.17、Rust 1.99 均为 100%） · 相关文档：[语言设计规范](x-language-from-scratch-design.md) · [EBNF](x-language-from-scratch.ebnf) · [能力覆盖矩阵](x-standard-library-coverage.md) · [当前标准库实现说明](../stdlib/README.md) · [编译器说明](../compiler/README.md)

## 1. 目标、范围与“覆盖”的含义

X 标准库是随 X 语言发布、由语言本身与极小运行时共同支撑的一组模块。它的目标不是逐字复制某一门语言的标准库，而是让使用 X 的程序在一个统一、可读、可移植的接口下获得 C、Go、Zig、Rust 四门语言标准库所覆盖的通用能力。

**总纲（2026-12-31 确立）**：X 标准库采用**四语言并集**口径——完整保留 C23、Go 1.27、Zig 0.17、Rust 1.99 四门语言标准库能力对应的全部 **457 个模块**（`core/` 92 个、`platform/` 54 个、`ext/` 311 个），一模块一文件全部保留，绝不删除任何标准库模块，CLBG 等基准所需模块（如 `bigint`、`regex`）一并在并集中保留并持续优化。并集内出现同能力重名、别名或语义冲突时，规范与语义优先级严格为 **C 优先于 Go 优先于 Zig 优先于 Rust**（C23 > Go 1.27 > Zig 0.17 > Rust 1.99）；规范名、兼容别名、错误/边界语义及 API 对齐均按此顺序裁决，完整仲裁对照表见 §3.6。运行时原语遵循**最小必要集**原则：`_runtime_*` 只保留编译器和平台无法回避的最小边界，标准库内部能由纯 X 实现的能力（包括高位 OS 包装、字符串/UTF-16 辅助、位操作、浮点文本、Unicode 表、同步原子复合操作、io_uring 句柄表等）一律下沉到纯 X，并复用极简 `_runtime_ffi_*` 与 `_runtime_mem_*` 原语（见 §4.2 与 §8.5）。

“覆盖”在本设计中指**能力覆盖**：

- 对 C23、Go 1.27、Zig 0.17、Rust 1.99 标准库中的能力取**并集**：完整保留全部 457 个标准库模块（含兼容族与 CLBG 所需模块），不删减任何模块；在 X 中为同一能力给出规范写法，同时保留来源别名与兼容入口；来源清单与逐项决定见[能力覆盖矩阵](x-standard-library-coverage.md)。
- 相同的通用能力有一个规范 API；四门语言在同一能力上命名或语义冲突时，按 **C23 > Go 1.27 > Zig 0.17 > Rust 1.99** 的优先级裁决（C 优先于 Go 优先于 Zig 优先于 Rust），其余语言名称保留为兼容别名或 `compat-*` 模块入口。四门语言的差异在语义、错误模型、内存模型或平台边界处作出明确取舍，并在矩阵中标记为“调整”“合并”“延后/扩展”或“非目标”。
- Go 标准库中面向特定生态的领域包（数据库、模板、图像、HTTP 服务器细节、加密协议族等）不因“Go 标准库包含它”而自动进入 X 核心；并集口径下它们位于扩展层或兼容族，核心层只保留通用基础能力。
- 标准库不引入第三方依赖；算法和策略尽量用 X 语言源码实现，运行时只保留 X 语言无法直接表达的极小通用原语。标准库内可纯 X 实现的高层包装必须下沉到纯 X，优先复用极简 `_runtime_ffi_*` 与 `_runtime_mem_*` 原语，不得新增基准/输入专用函数或分支。

本设计覆盖当前仓库的原型约束：编译器已支持记录、choice、`when`、循环、列表、映射、字符串、字符串插值、模块导入与索引切片，并已实现闭包/函数值、`try`/`catch`/`finally`/`throw` 与语言级并发（`Channel<T>`、`concurrently`、`wait for any`）；完整静态泛型、接口一致性检查与 `export` 可见性强制尚未实现。设计文档中的目标 API 与当前原型可实现的子集分开标注：基础与平台模块不依赖闭包、异常或线程；扩展模块在现有语言能力上通过通用运行时原语提供可用子集，标准库回调式 API 的迁移与受限之处在模块状态行与 `stdlib/README.md` 中明确写出。

截至 2026-12-31，第 7 节列出的 45 个设计基线模块均已在分层标准库目录中实现并由 `test/stdlib/` 覆盖；为逐项覆盖 C23、Go 1.27、Zig 0.17、Rust 1.99 公开 API，按四语言并集保留全部 **457 个模块**（按目录树 core 92 个、platform 54 个、ext 311 个），并按 C/Go/Zig/Rust 的领域层级组织在 `stdlib/core/{lang,math,text,data,encoding,algorithms}/`、`stdlib/platform/{io,fs,os,process,time,sync,net}/` 与 `stdlib/ext/{crypto,tls,http,compression,debug,image,arch,database,system,compat-c,compat-go,compat-zig,compat-rust}/`，完整模块清单与说明见 [stdlib/README.md](../stdlib/README.md)，逐项对应见 [api-coverage/README.md](api-coverage/README.md)。语言现提供闭包/函数值、异常处理、`any` 类型、并发语法（`concurrently`/`Channel<T>`/`wait for any`）与 `threads` 的 spawn/join/detach、`sync` 条件变量/栅栏/原子操作、内联与裸汇编（`asm(...)`、模块级全局 `asm(...)`、`naked function`/`naked_asm(...)`）；运行时提供真实 OS 线程、可重入全局锁、跨线程 GC 根扫描、C ABI FFI/内存/回调原语、套接字与 Unix 域套接字/地址/DNS/接口枚举、系统调用与 Windows 注册表/控制台、栈回溯与符号化/CPU 剖析、CPU 特性检测及 x86 硬件指令原语。完整静态泛型、接口一致性检查与 `export` 可见性强制仍属后续演进；跨平台或硬件相关 API 在不受支持的宿主上采用软件模型、条件降级或显式错误返回，具体限制见各模块源码注释与 `stdlib/README.md`。

## 2. 设计原则

1. **自然语言第一，数学语言第二**：模块名、类型名与函数名优先使用完整英文词（`filesystem`、`command_line`、`logging`），只保留广泛通用的专名与缩写（`io`、`os`、`json`、`csv`、`xml`、`http`、`utf8`、`regex` 等）；布尔查询用 `is_`/`has_`，修改操作用动词，转换用 `to_`/`from_`，不依赖大小写或首字母大小写表达语义。
2. **调用点可读**：值上的常见操作采用方法形式（`items.length()`、`text.contains("x")`）；选项和容易混淆的数值参数使用命名参数；不用位置布尔参数。模块函数用于构造、系统操作和无法自然归属于某个值的能力。
3. **显式优先**：错误可恢复时返回 `Result`；会产生副作用的操作使用动词，纯查询使用名词或形容词；复制与共享、字符与字节、单调时间与墙上时间、文本路径与字节路径都在名称和文档中区分。
4. **一种能力一种规范写法，并集冲突按 C > Go > Zig > Rust 裁决**：标准库保留四语言并集的全部模块与来源兼容别名，但不为同一能力维护两套独立实现；规范 API、别名与语义冲突严格按 C23 > Go 1.27 > Zig 0.17 > Rust 1.99 的优先级对齐（见 §3.6）。已有内建函数在迁移期保留为兼容包装，文档只维护一个规范 API。
5. **最小运行时、优先 X 源码**：格式化、解析、集合、排序、编码、序列化、正则、大整数、位操作、Unicode 数据表、浮点文本等策略用 X 源码实现并可审计；标准库内的 FFI/内存字符串转换、io_uring 句柄表、同步原子复合操作、高位 OS 包装等也以纯 X 复用极简 `_runtime_ffi_*`/`_runtime_mem_*` 原语；运行时只提供内存/GC、底层容器、标准流、操作系统调用等无法回避的最小原语边界。
6. **可移植**：基础可移植层不依赖具体操作系统；平台基础层通过运行时平台抽象同时支持 Windows 与 POSIX 目标；不把 C 的区域设置、错误码或未定义行为泄漏到 X API。
7. **零第三方依赖**：不链接外部库、不引入包管理器依赖；需要算法或编码表时在标准库内部实现或从公开标准生成自包含数据表，并记录数据版本。
8. **可测试、可演进**：每个模块有规范性契约、错误条件和一致性测试；API 变更遵循版本与弃用策略；未实现模块不得描述为已提供。

## 3. 四语言标准库的对照与取舍

四门语言的标准库建立在不同的内存模型与语言能力上，直接照搬会产生互相冲突的接口。下表总结 X 的取舍；完整条目见[覆盖矩阵](x-standard-library-coverage.md)。

| 主题 | C23 | Go 1.27 | Zig 0.17 | Rust 1.99 | X 的决定 |
| --- | --- | --- | --- | --- | --- |
| 内存与分配器 | 手动 `malloc`/`free` 与 `errno` | GC，容器无显式分配器 | 显式 `Allocator` 参数贯穿容器与 I/O | 所有权/借用，分配通过全局分配器 | 内存由精确 GC 管理；容器 API 不带分配器参数；操作系统句柄显式关闭 |
| 可恢复错误 | 返回值 + `errno` | `error` 返回值 | error union | `Result<T, E>` | 统一 `Result<T, errors.Error>`；编程错误 panic/`throw`；不使用全局错误状态 |
| 文本 | `char` 字节、宽字符与区域设置 | `string` 字节、`rune`/UTF-8 包 | 字节切片 + `unicode`/`utf8` 辅助 | `String`/`str` 保证 UTF-8，`OsStr` 区分 OS 文本 | `string` 是不可变 UTF-8 Unicode 标量序列，索引/长度按标量；字节操作在 `bytes` 显式进行 |
| 泛型与回调 | `void *` + 函数指针 | 泛型、接口、切片函数 | 编译期 `comptime` 与任意类型容器 | trait、泛型、迭代器适配器 | 容器先以核心动态容器承载；目标 API 用泛型/闭包，基础模块不依赖闭包 |
| I/O 与平台 | `stdio`，其余依赖 OS 扩展 | `io` 接口 + `os`/`net` 包 | `std.Io` 抽象 + `fs`/`process` | `Read`/`Write` trait + `fs`/`net` | 字节流 `Reader`/`Writer`；文本编解码显式；平台调用集中在运行时平台层 |
| 并发 | C11/C23 `threads`、`stdatomic` 可选 | goroutine、channel、`sync` | `Thread`、原子与同步原语 | 线程、`Mutex`、`mpsc`、`Arc` | 语言已实现 `concurrently`/`Channel<T>`/`wait for any`，运行时以 OS 线程、可重入全局锁和跨线程 GC 根扫描实现；标准库并发模块属于扩展层，当前提供真实 OS 同步/调度原语与缓冲通道，无 CPU 级并行与任务取消 |
| 范围 | 语言运行所需的最小通用库 | 包含网络、加密、数据库、模板等大量领域包 | 同时服务语言与 Zig 构建/自举等 | 精简的通用库，不含网络高层协议、加密、JSON | 核心保持精简：基础可移植层 + 平台基础层；网络/HTTP/加密/压缩为扩展层；领域包非目标 |

### 3.1 内存与资源

- C 与 Zig 的手动资源管理能力不能直接移植到 GC 语言；逐容器传递分配器的 Zig 风格会显著增加调用噪声，也违背“可读性第一”，因此 X 容器不暴露分配器参数。需要批量或低开销内存时，由运行时或后续可选的缓冲/临时区域 API 解决。
- 内存（字符串、列表、映射、记录、闭环对象）由精确标记-清除 GC 回收；GC 不负责及时释放文件、目录、进程、套接字等外部资源。此类对象提供显式 `close()`/`wait()`，便捷函数在内部自动关闭，运行时终结器只作为遗漏关闭时的安全网。
- 句柄关闭后的读写返回 `invalid_state` 错误，不产生未定义行为；目标语义中重复 `close()` 是幂等的（不报错），当前原型实现对已关闭句柄再次 `close()` 返回 `invalid_state` 错误，调用方应只关闭一次（见 6.6 节）。

### 3.2 错误

- C 的 `errno` 是隐式全局状态，容易被后续调用覆盖；Go 的错误返回值、Zig 的 error union 与 Rust 的 `Result` 都把失败放在类型中。X 采用后者：可恢复失败返回 `Result<T, E>`，其中标准错误类型为 `errors.Error`。
- 参数不变量、越界、除零、整数溢出、无效状态和断言失败属于编程错误，触发运行时错误（panic/`throw`）；标准库不为这些情况返回 `Result`。来自外部数据或环境的失败（解析、文件、网络、权限、超时等）不得 panic。
- 标准库不依赖 `try`/`catch`；语言现已实现异常，但 `Result` 仍是标准库常规失败的主渠道，异常用于用户代码或不可恢复错误，二者的边界在第 6.1 节规定。

### 3.3 文本、字节与 Unicode

- C 的 `char`/`wchar_t` 与区域设置耦合；Go 区分字节和 `rune`；Zig 以字节切片为基础；Rust 区分 UTF-8 文本与 `OsStr`/`OsString`。X 已有 UTF-8 字符串运行时，长度与索引按 Unicode 标量计数，继续沿用这一语义。
- `string` 保证是 Unicode 标量序列（不含孤立代理项，UTF-8 内部编码）；`bytes` 是可变的字节序列，用于二进制 I/O、编码和哈希。二者之间只能通过显式的 UTF-8 校验/编码函数转换，不隐式互转。
- 路径采用文本形式时使用 `string`（UTF-8）；当前原型不承诺表示非 UTF-8 的 Unix 路径。这个限制在 `path`/`filesystem` 契约中明确记录，将来如需要任意字节路径再引入独立的 OS 字符串类型。

### 3.4 泛型、接口与迭代器

- Go 的泛型切片函数、Zig 的 `comptime` 容器、Rust 的 trait 与迭代器适配器都依赖编译期多态；当前 X 原型的列表、映射、元组已由运行时动态承载，闭包与函数值已实现，但完整静态泛型与接口方法分派/约束检查尚未实现。
- 基础模块的接口以具体类型和核心容器为主，保证在当前原型上可实现；`iterators` 已提供显式迭代器记录与基于函数值的回调适配器（`map`/`filter`/`fold`/`reduce`/`any`/`all`/`find`/`position`/`take_while`/`skip_while`/`filter_map`/`for_each`），`sort.by`/`stable_by`/`binary_search_by` 与 `maps.filter`/`map_values`/`lists.retain` 也已迁移；`collections` 的自定义比较器构造尚未迁移。目标设计采用显式函数参数与 `Comparator<T>` 接口，不引入宏或编译期代码生成。
- 依赖回调的 API 提供等价的非回调形式（例如 `sort.integers`/`sort.strings`）作为当前可用子集，避免因语言特性未就绪而阻塞常用能力。

### 3.5 I/O、平台与并发

- I/O 以字节流为一等公民：`Reader`/`Writer` 处理字节，文本读取在明确校验 UTF-8 后返回 `string`。不把文本换行转换或编码猜测放入核心流。
- 平台基础层（文件系统、路径、环境、进程、时间）通过运行时的平台抽象实现，Windows 与 POSIX 分支隔离在运行时与 `path` 的平台规则中；X 源码模块不散落 `#ifdef`。
- 并发沿用语言设计的 `concurrently`、`Channel<T>`、`wait for any` 模型（已实现）；`sync`、`thread`、`channel` 属于扩展层。`sync` 使用真实 OS 互斥/读写锁/原子原语；语言运行时以 OS 线程、可重入全局锁（GIL）与跨线程 GC 根扫描实现并发任务，阻塞原语在等待期间释放锁；`thread` 提供当前线程信息、让出、并行度与休眠，`threadx` 提供基于运行时线程原语的 spawn/join/detach 与 park/unpark 句柄；`channel` 提供带容量/关闭状态的泛型缓冲通道。不提供伪并发 API。

### 3.6 四语言并集、冲突与语义优先级（C > Go > Zig > Rust）

**总纲**：X 标准库以 **C23、Go 1.27、Zig 0.17、Rust 1.99 四门语言标准库的并集**为覆盖口径，完整保留全部 457 个模块（`core/` 92、`platform/` 54、`ext/` 311），任何模块——包括各兼容族与 CLBG 所需模块——都不删除。并在并集内严格执行优先级：

> **冲突与语义优先级：C（C23）优先于 Go（Go 1.27）优先于 Zig（Zig 0.17）优先于 Rust（Rust 1.99）。**

该优先级适用于：同一能力的规范 API 命名、兼容别名取舍、边界/特殊值语义（NaN、符号零、溢出、错误码、整数位宽、字符串/字节模型）、参数顺序与错误返回契约。低优先级来源的名称保留为兼容别名或各自 `compat-*` 模块入口，不覆盖高优先级语义。仲裁对照表：

| 仲裁项 / 冲突点 | C23（最高优先级） | Go 1.27 | Zig 0.17 | Rust 1.99 | X 并集裁决（C > Go > Zig > Rust） |
| --- | --- | --- | --- | --- | --- |
| 覆盖与模块保留 | 31 个头文件 | `go list std` 179 包 | `lib/std` 领域 | `std`/`core`/`alloc` | **并集全量保留 457 个模块**（core 92 / platform 54 / ext 311），不删除任何模块；兼容族与扩展模块同在并集内 |
| 命名与别名 | C 名称/签名语义优先（如 `fmax`/`fmin`/`fabs`、`qsort`/`bsearch`、`fopen`/`printf`、`strtol`/`strtod`、`mtx_*`/`thrd_*`/`atomic_*`） | Go 包名/函数名 | Zig `std.*` 命名 | Rust `std::*`/方法名 | 同能力以 C 名或 C 对应语义为规范/别名首选（新增并对齐 `math.fmax`/`math.fmin`/`math.fabs`）；Go/Zig/Rust 名保留为别名或 `compat-go`/`compat-zig`/`compat-rust` 入口 |
| 可恢复错误 | 返回值 + `errno` 全局状态 | `error` 返回值 + panic | error union | `Result<T, E>` | 统一 `Result<T, errors.Error>`；C 错误码/errno 语义保留在 `compat-c/cerrno` 与错误码映射中，不把全局状态泄漏到核心 API |
| 数值与特殊值 | IEEE 754 + `fmax` 忽略单个 NaN、符号零规则；`fmaximum` 传播 NaN；整数溢出 UB 需显式检查 | `math.Max/Min` 等 | `std.math`/内建溢出 | 原始类型方法与 `total_cmp` | **C23 语义优先**：`math.max`/`math.min` 已对齐 C `fmax`/`fmin` 的单 NaN 忽略规则；`math.fmax`/`math.fmin`/`math.fabs` 提供精确 C23 语义（含 ±0）；`math.maximum`/`math.minimum` 保留 C23 `fmaximum`/`fminimum` 的 NaN 传播语义 |
| 浮点环境 | `<fenv.h>` | 无直接对应 | 无顶层对应 | 无标准库对应 | 以 `fenv` 受限子集提供，平台 libm 原语 `_runtime_fenv_*` 保留；C 舍入模式/异常标志语义优先 |
| 字符串/字节/Unicode | `char`/`wchar_t` 字节与区域相关 `ctype` | `string` 字节 / `rune` | 字节切片 + `unicode`/`utf8` | `str`/`String` 强制 UTF-8 | X `string` 为 UTF-8 标量序列（语言级不变量）；C 字节长度/内存布局语义显式由 `bytes`/`utf8`（`utf8.byte_length`、`bytes.length(bytes.from_string(s))`）与 `compat-c/cstring` 提供；`strings.length` 保持 X 标量计数并被现有测试锁定，`strings.compare` 的 UTF-8 码点序与 C `strcmp` 字节序一致 |
| 格式化与解析 | `printf`/`strfrom*`/`strtol`/`strtod`（`errno`、空白/前缀规则） | `fmt`/`strconv` | `std.fmt` | `fmt`/`FromStr` | 核心 `format`/`parse` 保持区域无关的 `Result` 严格解析；C `base=0` 前缀规则已支持，显式 `allow_whitespace` 参数对齐 C `strtol` 空白行为，`compat-c/cstdio` 保留 `printf` 族入口；C `strto*` 的 permissive/errno 差异在兼容层显式记录 |
| 文件/IO/OS/进程 | `<stdio.h>`/`<stdlib.h>`/`<time.h>` + POSIX/Win32 | `io`/`os`/`os/exec`/`time` | `std.Io`/`std.fs`/`std.process` | `std::io`/`std::fs`/`std::process` | `filesystem`/`io`/`os`/`process`/`time` 为统一平台层；C 名映射（`fopen`→`filesystem.open`、`printf`→`cstdio.printf`、`qsort`/`bsearch`→`sort.*`、`getenv`/`exit`→`os.*`）作为规范化入口；`os.home_directory`/`os.temporary_directory`/`filesystem.exists` 已下沉为纯 X 组合 |
| 容器/内存/排序 | `qsort`/`bsearch`/`malloc`/`free` | `slices`/`maps`/`sort` | `ArrayList`/`Allocator`/`sort` | `Vec`/`HashMap`/`sort` | `lists`/`maps`/`collections`/`sort`/`bytes`；C `qsort`/`bsearch` 映射到稳定排序/二分查找（C 比较器语义由 `sort.by`/`compat-c/cstdlib` 提供）；内存由 GC 管理，C 手动分配在 `compat-c/cstdlib` 以 `Bytes` 模型显式表达 |
| 并发/同步/原子 | `<threads.h>`/`<stdatomic.h>` | `sync`/`sync/atomic`/goroutine | `std.Thread`/`std.atomic` | `std::thread`/`std::sync` | `thread`/`threadx`/`sync`/`channel`；C 原子取旧值、比较交换、位运算与 `atomic_flag` 语义为规范；Go `WaitGroup`/`Once`、Rust `Condvar`/`Mutex` 等作为别名/扩展入口；位运算/交换/存储等复合操作已改为纯 X CAS 循环（复用极简原子原语） |
| 时间与日历 | `<time.h>` 民用日历 | `time`/`time/tzdata` | `std.time`/`std.tz` | `Duration`/`Instant`/`SystemTime` | `time` 提供 C 民用日历/UTC 与本机时区；`time.utc_parts` 已纯 X 实现 proleptic Gregorian 转换，`time.local_parts` 保留系统时区 ABI |
| 网络/HTTP/扩展领域 | 无标准套接字 | `net`/`net/http`/`crypto/*` | `std.Io.net`/`std.http`/`std.crypto` | `std::net`（无 HTTP/加密） | 并集保留 `network`/`netext`/`netconn`/`http`/`tls`/`x509`/`crypto`/`compression` 等全部模块；C ABI 优先体现在 `winffi`/`compat-c` 与平台原语边界，Go/Zig/Rust 专属包作为 `compat-*` 或扩展模块全量保留 |
| 运行时原语边界 | 标准库不含运行时内建 | 运行时内部 | 编译期/运行时分界 | 语言内建与 `std::` 分界 | **最小必要集**：仅保留不可回避的平台/GC/字节/同步/抢占边界；可纯 X 的包装全部下沉（见 §8.5），复用极简 `_runtime_ffi_*`（15 种）与 `_runtime_mem_*`（4 种）及 6 种扩展 FFI 元数原语 |

### 3.7 核心标准库优先级审计与对齐（2026-12-31）

- **审计范围**：`stdlib/core/` 92 个模块及 `platform/` 中核心平台模块的规范名、别名与特殊值语义；同时用脚本核对 `doc/api-coverage/{c23,go,zig,rust}.md` 中指向核心模块的 **9,183** 个 X API 映射项（函数、记录/choice、常量按编译器大写归一规则）全部可解析，无缺失/悬空别名。
- **已发现并修复的语义冲突**：
  - `math.max`/`math.min` 原先使用裸 `>=`/`<=`，对 NaN 的行为随参数顺序不对称（`max(NaN, 1)` 与 `max(1, NaN)` 结果不一致）；已按 C23 `fmax`/`fmin` 对齐为“单个 NaN 被忽略、双 NaN 传播”，并新增精确 C23 语义的 `math.fmax`/`math.fmin`/`math.fabs`（含 `±0` 规则，C 名称优先）；`math.maximum`/`math.minimum` 保留 C23 `fmaximum`/`fminimum` 的 NaN 传播语义，二者职责不再混淆。现有 `core_test`/`math_*` 测试全部通过。
  - 同步原子复合操作按 C11/C23 取旧值语义统一为纯 X CAS 循环（`atomic_integer_{store,swap,and,or,xor}`、`atomic_boolean_{store,swap}`、`threadx_atomic_sub`），继续复用 `_runtime_sync_atomic_int_load`/`_runtime_sync_atomic_int_compare_exchange`；未改变现有原子测试期望。
- **保留并明确记录的模型适配（不破坏测试）**：X 的 `string` 按 Unicode 标量计数（`strings.length` 不宣称等同 C `strlen` 字节数），字节语义由 `bytes`/`utf8` 显式提供，`compat-c/cstring` 提供有界 C 字符串函数；`parse` 采用严格 `Result` 模型，C `strtol`/`strtod` 的空白与 `errno` 细节通过显式参数与兼容模块表达；`fenv` 维持受限 C23 子集。上述为 X 语言不变量与 C API 边界的明确映射，不构成低优先级来源覆盖高优先级语义的冲突。


## 4. 分层架构与运行时边界

### 4.1 分层

```text
语言核心（基本类型、记录/choice、容器、字符串、模块、将来并发语法）
        |
运行时核心（GC、字符串/容器存储、Unicode 编解码、panic/诊断）
        |
平台抽象层（标准流、文件/目录、环境、进程、时钟、随机源、套接字、线程）
        |
基础可移植层（`stdlib/core/`，设计基线 28 个模块，当前实现 92 个模块，分布于 `lang/`、`math/`、`text/`、`data/`、`encoding/`、`algorithms/`：设计基线模块 errors/limits/stdint/math/complex/fenv/strings/bytes/...，另含逐项 API 覆盖新增的 Go/Rust/Zig/C 核心兼容模块）
        |
平台基础层（`stdlib/platform/`，设计基线 8 个模块，当前实现 54 个模块，分布于 `io/`、`fs/`、`os/`、`process/`、`time/`、`sync/`、`net/`：设计基线模块 io/filesystem/path/os/process/time/command_line/logging，另含系统调用/平台扩展模块）
        |
扩展层（`stdlib/ext/`，设计基线 9 个模块，当前实现 311 个模块，分布于 `crypto/`、`tls/`、`http/`、`compression/`、`debug/`、`image/`、`arch/`、`database/`、`system/` 与 `compat-c/`、`compat-go/`、`compat-zig/`、`compat-rust/`：设计基线模块 sync/thread/channel/signal/network/http/crypto/compression/xml，另含网络/TLS/调试/架构/压缩/加密等扩展模块）
```

- **语言核心**提供值语义、控制流、核心容器与运算符；`print`、`write_string`、`length` 等极常用入口保留为预置便利函数（见第 8.1 节），其语义由对应模块定义。
- **基础可移植层**位于 `stdlib/core/`，参考 C 头文件与 Go/Rust/Zig 核心包按 `lang`（语言核心、错误、内存、测试、文档）、`math`（整数/浮点、大数、位、随机）、`text`（字符串、Unicode、格式化、正则）、`data`（字节、JSON/XML/CSV、散列、集合）、`encoding`（Base64/32/85/Hex/二进制/PEM）、`algorithms`（排序、堆、后缀数组、SIMD）划分子目录，只依赖语言核心与运行时基础原语，不直接访问操作系统。算法和格式规则尽量用 X 源码实现；`bits`、`fenv` 等模块通过通用运行时原语（位操作、平台 libm 的浮点环境）实现，`complex` 仅以实数浮点对组合 `math` 函数，不依赖平台 C 复数类型。
- **平台基础层**位于 `stdlib/platform/`，按 `io`、`fs`、`os`、`process`、`time`、`sync`、`net` 划分，是运行时平台抽象之上的薄封装，负责把系统错误映射为 `errors.Error`、关闭句柄、转换路径与编码；不得在模块中直接生成平台 C 代码。
- **扩展层**位于 `stdlib/ext/`，按 `crypto`、`tls`、`http`、`compression`、`debug`、`image`、`arch`、`database`、`system` 及四个兼容族 `compat-c`/`compat-go`/`compat-zig`/`compat-rust` 划分，处理并发、网络、加密、压缩等可选能力；兼容族集中放置各语言标准库兼容模块，便于对照与维护。扩展模块不进入基础模块的依赖图，未实现时不影响基础层编译与使用。

### 4.2 运行时原语边界

运行时只提供以下类别的通用原语，且每个原语都必须在文档中说明其与 GC、错误和平台的关系：

1. 内存分配与 GC 对象/缓冲区管理，供 `bytes`、字符串构建器、容器和 I/O 缓冲使用；
2. 字符串、列表、映射、元组等核心容器的底层表示与基本操作；
3. Unicode 标量解码/编码与字符串按标量索引的辅助；
4. 标准输入/输出/错误与缓冲写入、刷新；
5. 文件/目录打开、读写、定位、元数据、重命名、删除、临时目录；
6. 环境变量、命令行参数、当前目录、程序路径、退出码；
7. 进程启动、管道、等待与终止；
8. 单调时钟、墙上时钟、睡眠与时区转换所需系统调用；
9. 操作系统随机源（由 `crypto` 通过极简 FFI/内存原语调用 BCryptGenRandom / libc `/dev/urandom` 读取，不再保留专用 `_runtime_crypto_random_bytes` 原语）；
10. 套接字/地址解析（扩展层）与线程/同步原语（扩展层，要求线程安全 GC）。

下列内容不应成为新的运行时内建函数：具体格式/解析算法、排序、集合算法、JSON/CSV/编码、正则、大整数、复数运算、路径字符串规则等；这些属于 X 源码模块。现有 `format_fixed`、`parse_integer`、`sqrt` 等内建函数只保留为兼容入口或迁移为模块包装。浮点环境（`fenv`，C23 `<fenv.h>` 的受限子集，经平台 libm/fenv）仍作为通用运行时原语 `_runtime_fenv_*` 暴露；64 位通用位操作（`bits`）已改为纯 X 整数算术实现（不再调用 `_runtime_bits_*`，原语仅保留为兼容/对照参考），`math.wrapping_*` 亦改为基于纯 X 的 16 位 limb 算术，不包含任何基准专用逻辑。

**2026-12-31 原语收敛现状（457 个模块全量保留）**：整个标准库代码级 `_runtime_*` 使用从基线 a7f919e 的 **378 种 / 691 个调用点**降至 **323 种 / 438 个调用点**（原始文本计数 385/723 → 335/471；去注释字符串后的真实原语 token 计 317 种/423 处）；Stage 0 自举闭包（19 模块）从 76 种/82 调用点降至 **72 种/78 调用点**。`_runtime_math_*`、`_runtime_binary_*`、`_runtime_bits_*`、`_runtime_unicode_*`、`_runtime_format_*`、`_runtime_parse_float` 六个禁用族全部为 0。FFI/内存原语收敛为极简集并集中封装在 `stdlib/platform/os/winffi.x`：`_runtime_mem_{alloc,free,read,write}` 4 种、`_runtime_ffi_{load,lookup,lookup_ordinal,close,call0..8,callback,callback_release}` 15 种、扩展元数 `_runtime_native_ffi_{call9,call10,call12,call15,call18,last_r2}` 6 种（旧 `native_ffi/native_mem` 便捷分配/字符串/读写辅助原语全部移除）。字符串与 UTF-16 转换、类型化小端内存访问、C/宽字符串读写、动态库 `dlopen/dlsym/dlclose` 包装、Win32 控制台/文件/注册表/卷标/系统目录/PEB 外查询、io_uring 句柄表、UTC 日历转换、IP 地址解析与规范化、系统根证书枚举、安全随机源以及同步原子复合操作等均已下沉为纯 X 实现；网络/进程兼容适配器统一委托到共享纯 X 包装（见 §8.5）。

## 5. 模块、命名与 API 约定

### 5.1 模块、目录组织与加载约定

当前编译器（`compiler/lib/stdlib_loader.ml`）在遇到 `import <模块名>` 时按候选标准库目录（`X_STDLIB`、可执行文件祖先目录、当前工作目录祖先目录）依次查找模块文件：每个候选目录内先查旧的平铺位置 `stdlib/<模块名>.x` 与各层平铺位置 `stdlib/{core,platform,ext}/<模块名>.x`，再在 `core/`、`platform/`、`ext/` 下递归（最多 16 层）按唯一基础文件名 `<模块名>.x` 查找；同时支持限定路径导入（层前缀路径如 `core.math`、`platform.io`、`ext.net.http` 或带引号路径 `"ext/net/http"` 精确定位，非层前缀的层级路径在各层内递归匹配且必须唯一）。找到后把声明合并到主程序，并把带模块限定的调用 `module.function(...)` 降低为带前缀的函数调用。标准库设计遵循这一约束：

- 模块文件参考 C、Go、Zig、Rust 的目录层级组织：`stdlib/core/{lang,math,text,data,encoding,algorithms}/`（基础可移植层，设计基线 28 个，当前 92 个）、`stdlib/platform/{io,fs,os,process,time,sync,net}/`（平台基础层，设计基线 8 个，当前 54 个）、`stdlib/ext/{crypto,tls,http,compression,debug,image,arch,database,system,compat-c,compat-go,compat-zig,compat-rust}/`（扩展层，设计基线 9 个，当前 311 个），当前合计 **457 个**且各模块基础文件名全局唯一（重复基础文件名会在简单导入时报歧义错误）；旧的平铺路径 `stdlib/<模块名>.x` 与各层平铺位置仅作为加载器兼容位置保留。文件内可写 `module <模块名>`；模块之间只允许单向依赖，禁止循环导入。
- 模块内部可 `import` 其他标准库模块（例如 `complex` 依赖 `math`/`limits`，`math` 依赖 `bits`，`filesystem` 依赖 `bytes`/`errors`/`io`/`os`/`path`/`time`）；加载器按模块自身的导入表解析模块限定调用。
- 每个顶层函数（包括内部辅助函数）使用 `<模块名>_` 前缀，例如 `strings_trim`、`filesystem_read_text`；公开 API 为 `strings.trim(...)`、`filesystem.read_text(...)`。内部辅助函数也不使用无前缀名称，避免所有模块合并后冲突。
- 类型名采用全局唯一、语义完整的 `PascalCase` 名称，例如 `BigInt`、`RegexFind`、`JsonValue`、`StringBuilder`、`Bytes`、`File`、`Deque`、`Complex`、`Fenv`；不使用 `Node`、`Builder`、`Error` 这类容易冲突的裸名（标准错误类型由预置名 `Error` 提供并受到保护）。
- 常量采用带模块前缀的 `UPPER_SNAKE_CASE`，例如 `LIMITS_INTEGER_MAX`、`MATH_PI`；文档中写作 `limits.INTEGER_MAX`、`math.PI` 表示模块限定访问。
- 文档中的签名使用 `module.function(...)` 与模块限定类型/常量的可读写法；在当前扁平实现中，函数对应 `<module>_<function>`，类型使用全局唯一名称。模块常量按 `<MODULE>_<CONSTANT>` 访问，模块限定访问的可见名称是去掉模块前缀后的 `module.<CONSTANT去掉模块前缀>` 写法（例如 `fenv.ALL_EXCEPT`、`fenv.TONEAREST` 对应 `FENV_ALL_EXCEPT`、`FENV_TONEAREST`；`stdint.VERSION` 对应 `STDINT_VERSION`；`limits.INTEGER_MAX` 对应 `LIMITS_INTEGER_MAX`；`math.PI` 对应 `MATH_PI`）。模块内对常量的引用使用带模块前缀的常量名（如 `MATH_PI`）。

未来编译器应补齐的模块能力（属于后续语言演进，不影响当前 457 个模块的显式函数式实现）：强制 `export` 可见性、模块私有辅助函数与类型限定名（如 `filesystem.File`）。在这些能力具备前，命名规则是扁平合并导出符号下避免冲突的唯一保证。

### 5.2 命名与参数规则

- 纯查询用名词短语：`length()`、`is_empty()`、`contains(x)`、`find(x)`、`keys()`、`values()`；布尔查询以 `is_`/`has_` 开头。
- 修改接收者或外部状态用动词：`push`、`pop`、`clear`、`append`、`close`、`remove`、`rename`。函数默认不修改参数；确实需要原地修改或输出参数的，名称必须明确（`in_place` 或 `into`，沿用现有 `bigint_add_in_place`、`add_into` 风格）。
- 转换函数成对出现：`to_string`/`from_string`、`to_bytes`/`from_bytes`、`encode`/`decode`；可能失败的一方返回 `Result`。
- 参数顺序：接收者优先（若为方法），其次是主语/主要输入，然后是次要输入，最后是具名选项。布尔开关、精度/进制/对齐等非显然数值参数必须用命名参数表达，不能靠位置。
- 函数名不缩写（`parse_boolean`，不是 `parse_bool`）；类型名、字段名同样使用完整词。
- 所有公开 API 在文档中列出参数约束、错误条件、时间/空间复杂度要点与可变性；没有列出的行为不属于契约。

### 5.3 值、可变性与复制

- `let` 绑定不可变；需要修改时使用 `let mutable` 并在方法接收者上声明可变性，与语言规则一致。
- 字符串与列表的切片返回**副本**，与当前 `x_slice_get` 的实现一致；切片修改不会影响源。映射/集合切片不在核心语法内，容器复制使用显式 `copy()` 或构造器。
- `Bytes`、`StringBuilder`、`Deque` 等可变对象按引用传递；把它们存入容器或传给函数不会复制底层缓冲区。文档必须标明每个类型是值语义还是引用语义。
- 映射和集合的遍历顺序默认不保证；需要确定顺序时使用 `SortedMap` 或先排序。遍历期间修改容器内容不属于支持行为（可能触发运行时错误或产生不一致视图），应在遍历前复制或使用专门的安全迭代接口。

## 6. API 语义约定

### 6.1 错误、Option 与 panic

语言预置两个通用 choice 类型：

```x
choice Option<T> {
    some(value: T),
    none,
}

choice Result<T, E> {
    ok(value: T),
    error(problem: E),
}
```

> 示例使用语言设计中的目标语法；当前编译器对泛型的实现仍在完善，具体声明位置与语法以编译器支持为准，但语义契约不变。

- **可恢复失败**：来自外部输入、外部环境或正常操作失败的函数返回 `Result<T, E>`。标准库统一使用 `errors.Error` 作为错误值：
  - `kind: errors.ErrorKind`，标准类别包括 `not_found`、`permission_denied`、`already_exists`、`invalid_input`、`invalid_data`、`out_of_range`、`unsupported`、`interrupted`、`would_block`、`io_failure`、`invalid_state`、`other`；
  - `message: string`，面向人的可读说明，不保证跨版本稳定，不用于程序分支；
  - `code: integer`，操作系统原始错误码；没有对应值时定义为 `0`。
- **正常缺席**：不是错误的“没有值”用 `Option<T>`，例如查找不到子串、空队列弹出、环境变量不存在。空结果与失败不混用。
- **编程错误**：越界、除零、整数溢出、无效的调用前提（如负宽度、空分隔符）、空集合上的强制弹出、断言失败触发运行时错误。不得用 `Result` 表示这些不变量破坏。
- **错误传播**：调用者用 `when` 模式匹配 `Result`；标准库不依赖 `try`/`catch` 或 `?` 运算符。语言已实现 `throw`/`catch`，用于程序错误和用户异常，`Result` 继续表示常规可恢复失败；标准库不会把 IO/解析失败自动抛成异常。
- **错误消息**：面向用户的消息使用平实的完整句子，包含失败的操作和关键对象（如路径），但不包含敏感数据；操作系统错误码保留在 `code` 中供诊断。

### 6.2 字符串、字节与 Unicode

- `string` 是 UTF-8 编码的不可变 Unicode 标量序列。`length()`、索引、切片、`find` 返回的位置和 `regex.find` 的 `start`/`end` 都以 Unicode 标量（码点）为单位；代理码点不是合法标量，字符串中不会出现。
- 当前运行时对 ASCII 字符串提供字节长度快路径，但语义仍是标量计数；非 ASCII 索引操作的时间复杂度可高于 ASCII，文档不得承诺所有索引都是 O(1)。
- 标量索引不等于字素簇索引：组合字符、emoji ZWJ 序列可能由多个标量组成；核心 `strings` 只定义标量语义，字素簇分段属于需要完整 Unicode 数据的可选扩展（`unicode.graphemes` 类接口在数据表与范围确定后再纳入）。
- 字节级操作使用 `bytes.Bytes`：它是可变的 `0..255` 字节序列，有独立的 `length()`（字节数），与字符串标量长度明确区分。`bytes.to_string(bytes)` 校验 UTF-8，失败返回 `invalid_data`；不提供静默替换非法字节的转换，确需替换时由调用者显式使用 `utf8`/`bytes` 组合。
- 当前原型为二进制输出保留了 `StringBuilder.append_byte` 与 `write_string` 的字节旁路（例如 `mandelbrot` 输出 PBM）。该用法不满足字符串的 Unicode 标量不变量：目标设计中任意字节输出只能通过 `Bytes` 与 `io.write_all`；`StringBuilder.append_byte` 在兼容期仅作为历史字节输出入口保留，不得对由它产生的内容执行字符索引/切片或文本操作，迁移计划见第 9 节。
- `utf8` 提供标量编码/解码与 UTF-8 校验；`unicode` 提供字符分类与大小写映射。Unicode 数据表版本固定在模块文档中，不依赖操作系统区域设置。
- 字符串格式化与解析固定使用 `.` 作为小数分隔符，不受进程区域设置影响（C 后端不得调用受 `LC_NUMERIC` 影响的格式函数，或必须强制与区域无关的实现）。

### 6.3 数值语义

- `integer` 是至少 64 位的有符号整数；当前原型在标量快路径使用 `int64_t`，加减乘、取负等溢出触发运行时错误，不静默回绕。除法/取模要求除数非零，溢出（如最小值除以 -1）报运行时错误。标准库的 `math` 提供显式 `checked_*`（返回 `Option<integer>`）、`wrapping_*` 与 `saturating_*` 操作，供需要回绕或饱和语义的算法使用。
- `float` 是 IEEE 754 binary64；`NaN`、正负无穷、带符号零遵循 IEEE 比较与运算规则；标准库不把 `NaN` 当作可排序的普通数值而不加说明，`sort.floats` 采用文档规定的全序；`math` 提供 `is_nan`/`is_finite`/`is_infinite` 等分类函数、`total_order`/`total_order_magnitude` 与 `to_bits`/`from_bits` 位模式转换（负位模式按有符号 64 位整数表示）。
- `character` 是 Unicode 标量（`0..0x10FFFF` 且排除代理区）；超出范围的转换是运行时错误。
- 定宽整数/无符号整数与字节序编码在 `binary` 模块显式进行（8/16/32/64 位，小端/大端）；`integer` 范围之外的写入返回 `out_of_range` 或按函数契约报错，不做隐式截断。`stdint` 仅提供定宽整数名称别名（`Int8`/`Int16`/`Int32`/`Int64`、`Uint*`、`IntLeast*`/`UintLeast*`、`IntFast*`/`UintFast*`、`IntMax`/`UintMax`、`IntPtr`/`UintPtr`，均别名为 `integer`）与恒等转换函数，不强制范围截断；X 只有一种 64 位有符号整数类型，需要的低位二进制补码解释由调用者在 `binary`/`bits` 语义下显式处理。
- 通用 64 位位操作（前导/尾随零、位计数、位宽、旋转、反转、位宽掩码与带进位/借位/高低位/商余的位宽算术）由 `bits` 模块提供；`math` 的整数安全算术（`checked_*`/`wrapping_*`/`saturating_*`/`overflowing_*`、`gcd`/`lcm`、模算术、素性测试等）只依赖 `integer` 与 `limits`，不依赖不同宽度。
- 复数由独立的 `complex` 模块以 `Complex { real: float, imaginary: float }` 记录实现：底层的加、乘、模/辐角与初等函数在 X 源码中组合 `math` 的实数函数，不依赖平台 C 复数类型；它不是核心 `integer`/`float` 标量类型的一部分。
- 浮点环境（舍入模式、异常标志、环境保存/恢复）由 `fenv` 模块以受限子集提供，底层调用平台 libm 的 `<fenv.h>` 接口（编译后的程序为 C23；是否真正改变硬件舍入行为取决于目标平台的 libm/编译选项）；X 不把 C 的全局 `errno` 或未指定求值顺序行为暴露到该 API。
- `bigint` 提供任意精度整数，运算精确；`div`/`mod`/`divmod` 的除数必须非零（编程错误，运行时错误或未来统一为 panic；详见模块契约）。其余任意精度类型（有理数、任意精度浮点）不属于核心整数模块。

### 6.4 格式化与解析

- 基础拼接与简单值输出由字符串插值承担；`format` 只提供明确的数值格式化函数（进制、定点/科学计数、最小宽度/补零等），不引入 printf 式格式字符串微语言。字符串对齐/填充由 `strings.pad_left`、`strings.pad_right`、`strings.center` 承担。
- `format` 的输出必须与区域设置无关；整数进制转换在 2..36 范围内使用小写字母；浮点定点格式遵循十进制舍入到指定小数位、`-0.0` 与 `NaN`/无穷的表示在模块契约中明确列出。
- `parse` 只接受文档规定的语法：默认拒绝前后空白、空串、下划线分隔和非法进制数字；是否允许空白、自动进制前缀等通过具名参数显式开启。溢出返回 `out_of_range`，语法错误返回 `invalid_input`，不 panic。
- 浮点解析目标是正确舍入的 binary64；格式化后重新解析应尽可能往返一致；测试覆盖极端指数、次正规数与舍入边界。

### 6.5 格式与解析的边界

- 解析器从不猜测编码：`parse` 接收 `string`，`bytes` 先经 `utf8`/`bytes` 显式转换；I/O 文本读取在 UTF-8 校验失败时返回 `invalid_data`，不静默替换。
- 输出缓冲通过 `io.Writer` 或 `StringBuilder` 完成；`format` 函数只返回 `string`，不直接写标准输出，便于测试和组合。

### 6.6 资源生命周期

- 文件、目录迭代器、进程、套接字、锁守卫等拥有外部资源的对象有 `close()`（进程另有 `wait()`）；对象记录关闭状态，关闭后的读写返回 `invalid_state` 错误（当前实现中重复 `close()` 返回 `invalid_state` 错误而非静默成功；调用方应只关闭一次）。`sync` 对象另有 `destroy()`，销毁后再使用返回 `invalid_state` 错误。
- 便捷函数（`filesystem.read_text`、`process.run` 等）负责打开并关闭内部句柄，包括出错路径；只有需要流式处理或长期持有时才显式打开对象。
- 用户代码必须在不再使用时显式关闭长期句柄；运行时终结器只作为最终安全网，不保证及时释放系统资源。
- GC 不移动对象，因此传给操作系统调用的缓冲区不能因 GC 而失效；运行时原语负责固定/复制或直接分配非 GC 缓冲区，模块不得暴露悬空指针。

### 6.7 并发契约（扩展层目标）

- 运行时以可重入全局运行时锁（GIL）序列化 X 代码执行，GC 在所有已注册线程的根帧与待处理异常上扫描，因此共享对象在多任务下保持一致；阻塞的通道等待、任务汇合、休眠/让出与 `sync` 阻塞原语会释放该锁。`sync` 的锁与原子操作由真实 OS 原语实现（Windows 临界区/SRWLOCK/条件变量/Interlocked，POSIX pthread/原子内建）；`thread` 提供调度/查询原语但不暴露 `spawn`/`join`；`channel` 提供带容量/关闭状态的缓冲通道扩展，语言级无缓冲通道为内建 `Channel<T>`。该基线不提供 CPU 级并行、任务取消或抢占式调度，基础模块仍不假设可重入并发调用。
- `sync` 的 `MemoryOrder` 包含 `relaxed`、`consume`、`acquire`、`release`、`acquire_release`、`sequential`，API 校验取值；当前运行时对所有序统一按顺序一致（sequential consistency）实现（`consume` 按 `acquire` 处理），这是合法但更强的语义。`sync` 对象的同步句柄在销毁前有效；不使用后必须调用对应 `destroy`。
- 共享可变状态必须通过 `sync` 原语保护或通过通道传递；数据竞争属于编程错误，写入 `sync` 与语言并发章节的契约。
- 通道与 `concurrently` 的阻塞语义遵循语言设计规范；标准库通道 API 不改变语言级 `send`/`receive` 的基础语义，只提供显式缓冲容量、关闭与超时等扩展选项。

## 7. 模块目录

以下按层级列出设计基线标准库模块。每个模块说明职责、关键类型、代表性 API、契约与错误、依赖/来源能力与状态。截至 2026-12-19，以下 **45 个设计基线模块全部已实现**：基础可移植层 `stdlib/core/` 28 个、平台基础层 `stdlib/platform/` 8 个、扩展层 `stdlib/ext/` 9 个；截至 2026-12-31，按四语言标准库并集口径全量保留 457 个模块（按目录树 core 92、platform 54、ext 311；参考 C/Go/Zig/Rust 组织为 `core/{lang,math,text,data,encoding,algorithms}`、`platform/{io,fs,os,process,time,sync,net}`、`ext/{crypto,tls,http,compression,debug,image,arch,database,system,compat-c,compat-go,compat-zig,compat-rust}`），新增模块列于 7.5 节与 [stdlib/README.md](../stdlib/README.md)；各模块只实现其状态行/源码注释注明的范围，当前行为与限制以 `stdlib/README.md` 与模块源码为准，测试位于 `test/stdlib/`。

### 7.1 基础可移植层（`stdlib/core/`，设计基线 28 个模块；当前 92 个）

#### `errors`

- **职责**：定义标准错误值、错误类别与 `Result`/`Option` 辅助函数；为所有模块提供统一错误模型。
- **关键类型**：`Error`（字段 `kind`、`message`、`code`）、`ErrorKind` choice、预置 `Result<T, E>`/`Option<T>`。
- **代表 API**：`errors.new(kind, message, code = 0)`、`errors.from_runtime(status, message)`（运行时内部使用，非零状态按 `errors_kind_code(kind) + 1` 解码）、`errors.is_kind(result, kind)`、`errors.is_ok(result)`、`errors.is_error(result)`、`errors.value_or(result, fallback)`、`errors.is_some(value)`、`errors.option_or(value, fallback)`；组合子 `errors.option_map`/`option_and_then`/`option_else`/`option_is_none` 与 `errors.result_map`/`result_map_error`/`result_and_then`/`result_map_or`/`result_ok`/`result_err`；模式匹配仍是一等用法。
- **契约与错误**：`kind` 是程序唯一应依赖的分类；`message` 仅用于展示；`code` 为原始系统码或 0。`from_runtime` 按运行时状态码还原 `ErrorKind`（未知状态归入 `other`）。
- **依赖/来源/状态**：仅依赖语言核心；对应 C `<errno.h>`、Go `errors`、Zig error union、Rust `Option`/`Result`/`std::error`。**已实现**（`stdlib/core/lang/errors.x`）。

#### `limits`

- **职责**：提供与平台无关的数值与字符边界常量（C23 `<limits.h>`/`<float.h>`/`<stdint.h>` 常量子集）。
- **关键类型**：无。
- **代表 API/常量**：`limits.INTEGER_MAX`/`INTEGER_MIN`（64 位有符号）、`limits.INTEGER_WIDTH`（64）、`INTEGER_RADIX`（2）、`limits.CHARACTER_MIN`/`CHARACTER_MAX`（`0`/`0x10FFFF`）、`limits.FLOAT_RADIX`、`FLOAT_DIG`、`FLOAT_MIN`/`FLOAT_MAX`、`FLOAT_EPSILON`、`FLOAT_TRUE_MIN`、`FLOAT_DECIMAL_DIG`、`FLOAT_MANT_DIG`、`FLOAT_MAX_EXP`/`MIN_EXP` 等；`FLOAT32_*` 与 `LONG_FLOAT_*`（当前均按 binary64 值给出）；定宽整数边界 `INT8_MIN/MAX`…`UINT64_MAX`（无符号值以有符号位模式给出，如 `UINT64_MAX = -1`）、`INT64_MIN/MAX`、`SIZE_MAX`/`SIZE_WIDTH`/`PTRDIFF_MAX`/`PTRDIFF_WIDTH` 以及 `INT_MAX`/`CHAR_BIT`/`WCHAR_MAX` 等 C 名称常量。
- **契约与错误**：常量在目标平台上固定且与运行时一致；浮点常量遵循 IEEE binary64；定宽边界按二进制补码位模式约定（无符号 64 位的最大值以 `-1` 表示）；`pointer_bits` 等运行时平台信息由 `os.platform()` 查询，不属于 `limits` 常量。
- **依赖/来源/状态**：仅依赖语言核心；对应 C `<limits.h>`/`<float.h>`/`<stdint.h>`、Go `math` 常量、Zig `std.math` 常量、Rust 基本类型关联常量。**已实现**（`stdlib/core/lang/limits.x`）。

#### `stdint`

- **职责**：提供 C23 `<stdint.h>` 风格的定宽整数名称与恒等转换；X 只有一种 64 位有符号 `integer`，这些名称都是 `integer` 的别名，不强制范围截断。
- **关键类型/别名**：`Int8`/`Int16`/`Int32`/`Int64`、`Uint8`/`Uint16`/`Uint32`/`Uint64`、`IntLeast8/16/32/64`、`UintLeast8/16/32/64`、`IntFast8/16/32/64`、`UintFast8/16/32/64`、`IntMax`/`UintMax`、`IntPtr`/`UintPtr`，均为 `integer` 的 `alias`。
- **代表 API/常量**：`stdint.VERSION`（`"C23"`）；恒等函数 `stdint.int8/int16/int32/int64/uint8/uint16/uint32/uint64/intmax/uintmax(value) -> integer`。
- **契约与错误**：别名不改变值域或溢出行为；需要低位截断/无符号解释时由调用者在 `binary`/`bits` 的显式位模式语义下处理（例如 `bits.mask`、`binary.encode_u*` 的范围校验），`stdint.uint8(300)` 仍是 `300` 而不是 `44`。数值边界见 `limits`。
- **依赖/来源/状态**：仅依赖语言核心（使用 `alias` 声明）；对应 C `<stdint.h>`（调整为单类型别名）、Go 定宽整数类型、Zig 定宽整数类型、Rust `i8..u64` 类型名（调整：不作为独立类型）。**已实现**（`stdlib/ext/compat-c/stdint.x`）。

#### `math`

- **职责**：实数数学函数、浮点分类与位模式辅助、取整、比较与数论操作，以及 `integer` 的检查/饱和/回绕/溢出算术。
- **关键类型**：无（复数由独立模块 `complex` 提供；浮点环境由 `fenv` 提供）。
- **代表 API**：
  - 基础实数与常量：`math.sqrt(x)`、`math.abs(x)`（整数/浮点泛型）、`math.floor(x)`、`math.ceil(x)`、`math.round(x)`、`math.trunc(x)`、`math.min(a, b)`、`math.max(a, b)`、`math.clamp(value, low, high)`、`math.pow(x, y)`、`math.exp(x)`、`math.log(x)`、`math.log10(x)`、`math.sin(x)`/`cos`/`tan`/`asin`/`acos`/`atan`/`atan2(y, x)`、`math.hypot(x, y)`、`math.is_nan(x)`、`math.is_finite(x)`、`math.is_infinite(x)`、`math.sign(x)`；常量 `math.PI`、`math.E`、`math.LN2`/`LN10`/`LOG2E`/`LOG10E`/`TAU`/`PHI`/`EULER_GAMMA`/`GOLDEN_RATIO`/`SQRT2`/`SQRT3`/`SQRT5`/`SQRT1_2`/`SQRT_PI`/`SQRT_2PI`/`SQRT_E`/`SQRT_PHI`/`FRAC_*`、`math.INFINITY`、`math.NEG_INFINITY`、`math.NAN`。
  - 扩展实数函数（经平台 libm 的 `_runtime_math_*` 原语或 X 源码实现）：双曲/指数/对数 `sinh`/`cosh`/`tanh`/`asinh`/`acosh`/`atanh`/`cbrt`/`exp2`/`expm1`/`log1p`/`log2`/`logb`/`rsqrt`/`exp10`/`exp10m1`/`exp2m1`/`log10p1`/`log2p1`/`logp1`/`log_base`/`pow10`；圆周与角度 `sinpi`/`cospi`/`tanpi`/`asinpi`/`acospi`/`atanpi`/`atan2pi`/`sincos`/`to_degrees`/`to_radians`/`recip`；误差/伽马/贝塞尔 `erf`/`erfc`/`erfinv`/`erfcinv`/`tgamma`/`lgamma`/`bessel_j0`/`bessel_j1`/`bessel_jn`/`bessel_y0`/`bessel_y1`/`bessel_yn`；IEEE 754 辅助 `nan()`、`inf(sign)`、`copysign`、`fmod`、`remainder`、`remquo`、`fdim`、`powr`、`fma`/`mul_add`、`nextafter`/`nexttoward`/`next_up`/`next_down`、`frexp`、`modf`、`maximum`/`minimum`/`maximum_magnitude`/`minimum_magnitude`/`maximum_magnitude_num`/`minimum_magnitude_num`、`total_order`/`total_order_magnitude`/`total_cmp`、`ldexp`/`scalbn`/`scalbln`、`rootn`/`pown`/`compoundn`、`nearbyint`/`rint`/`roundeven`/`round_ties_even`/`round_mode`、`quantize`/`quantum`/`same_quantum`/`quantum_exponent`、`canonicalize`、`lrint`/`llrint`/`lround`/`llround`、`ilogb`/`llogb`、`fpclassify`、`signbit`、`is_normal`/`is_subnormal`/`is_signaling`/`is_sign_positive`/`is_sign_negative`、`add`/`sub`/`mul`/`div`、`midpoint`、`fract`、`lerp`/`smoothstep`、`to_bits`/`from_bits`（IEEE binary64 位模式，负位模式按有符号 64 位整数表示）。
  - 整数安全算术：`math.checked_add`/`sub`/`mul`/`negate`/`abs`/`div`/`rem`/`pow`/`shl`/`shr`/`lcm`/`factorial` 返回 `Option<integer>`；`wrapping_add`/`sub`/`mul`/`negate`/`abs`/`div`/`rem`/`pow`/`shl`/`shr`（移位量取低 6 位，`wrapping_shl(1, 64) == 1`）与 `pow_integer` 按 64 位二进制补码回绕；`saturating_add`/`sub`/`mul`/`negate`/`abs`/`div`/`pow` 截断到 `integer` 边界；`overflowing_add`/`sub`/`mul`/`negate`/`abs`/`div`/`rem`/`pow` 返回 `(结果, 是否溢出)`。
  - 整数查询与数论：`signum`（整数）、`is_positive`/`is_negative`/`is_even`/`is_odd`、`isqrt`、`ilog2`、`ilog10`、`abs_diff`、`gcd`、`lcm`、`euclid_div`/`euclid_rem`（欧几里得除法，余数非负）、`div_floor`/`div_ceil`/`div_trunc`、`mod_floor`（向下取整除法对应余数）、`approx_equal_abs(a, b, tolerance)`/`approx_equal_rel(a, b, tolerance)`、`ilog(value, base)`、`checked_ilog`/`checked_ilog2`/`checked_ilog10`、`checked_euclid_div`/`checked_euclid_rem`、`factorial`、`add_mod`/`mul_mod`/`pow_mod`（模数必须为正）、`is_prime`（确定性 Miller-Rabin，基 2..37 对全部 64 位有符号整数成立）、`next_prime`。
- **契约与错误**：浮点函数遵循 IEEE 754 与平台 libm 的文档化边界；`sqrt` 负数返回 `NaN`，`log` 非正数返回 `-inf`/`NaN`；`round` 定义为四舍五入到最接近整数且中点远离零（与当前运行时/常见 C `round` 一致）；`total_order`/`total_order_magnitude`/`total_cmp` 按 IEEE totalOrder 位模式比较，`maximum`/`minimum` 在任一参数为 `NaN` 时返回 `NaN`，`max`/`min` 是通用值比较。`clamp` 要求 `low <= high`，否则运行时错误。`checked_*` 溢出或除数/移位不合法时返回 `none`；`wrapping_*`、`saturating_*`、`overflowing_*` 中除数为零、负指数或负移位量属于编程错误（触发运行时错误，不返回 `none`）；`gcd`/`lcm`/`factorial`/`isqrt`/`ilog2`/`ilog10`/`euclid_*`/模运算对非法参数（零除数、负值溢出等）按模块契约触发运行时错误。`total_order` 返回 `-1`/`0`/`1`。复数运算不在本模块，由 `complex` 提供；浮点舍入/异常环境由 `fenv` 提供。
- **依赖/来源/状态**：依赖语言核心、运行时数学原语与 `limits`/`errors`，并在 `ilog2` 中调用 `bits.bit_width`（模块导入 `math` → `bits`）；`sqrt`/`abs` 现有内建函数保留为兼容包装；对应 C `<math.h>`/`<tgmath.h>`/`<stdckdint.h>`/`<stdbit.h>`（位操作见 `bits`、复数见 `complex`）、Go `math`/`math/bits`（`bits` 见 `complex`）、Zig `std.math`、Rust `f32`/`f64` 方法与整数方法。**已实现**（`stdlib/core/math/math.x`，实数与扩展函数、IEEE/位模式辅助、检查/回绕/饱和/溢出算术、数论与素性测试）。

#### `complex`

- **职责**：在独立的 X 源码模块中实现复数运算；不依赖平台 C 复数类型。它是核心层的数值扩展，但不进入核心 `math` 的标量类型。
- **关键类型**：`Complex { real: float, imaginary: float }` —— 以一对 X `float`（IEEE binary64）表示实部与虚部，记录按值传递字段；模块不提供独立的复数 `integer`/`float` 标量。
- **代表 API**：
  - 构造与访问：`complex.new(real, imaginary)`、`complex.zero()`、`complex.one()`、`complex.i()`、`complex.from_real(real)`、`complex.from_imaginary(imaginary)`、`complex.from_polar(magnitude, angle)`/`polar`/`rect`、`complex.real(z)`/`re(z)`、`complex.imaginary(z)`/`imag(z)`、`complex.equals(a, b)`、`complex.equals_close(a, b, tolerance)`、`complex.is_zero`/`is_finite`/`is_real`/`is_nan`/`is_infinite`、`complex.inf()`/`nan()`、`complex.norm_sqr`/`abs_squared`。
  - 算术：`add`、`sub`、`mul`、`mul_add(a, b, c)`、`scale`/`mul_real`、`add_real`、`sub_real`、`div`、`div_real`、`negate`、`reciprocal`、`conjugate`/`conj`、`abs`（欧几里得模，组合 `math.hypot`）、`arg`/`phase`（辐角，组合 `math.atan2`）、`proj`、`pow_real`/`powf`、`log_base`、`nth_root`。
  - 初等函数：`exp`、`log`、`log10`、`sqrt`、`pow`、`sin`、`cos`、`tan`、`cot`、`sinh`、`cosh`、`tanh`、`asin`、`acos`、`atan`、`asinh`、`acosh`、`atanh`。
- **契约与错误**：所有函数以实部/虚部浮点对直接在 X 源码中组合 `math` 的实数函数（`hypot`、`atan2`、`exp`、`log`、`sin`、`cos`、`sinh`、`cosh`、`sqrt`、`rootn` 等），因此精度与特殊值行为继承平台 `math`/libm（未实现 C99/C23 `<complex.h>` 的无穷大/NaN 分支切割保证，特别值结果不承诺逐位与 C/Go 相同）。除法按 `(a+bi)/(c+di)` 共轭展开公式计算；分母为零时返回实部与虚部均为 `NaN` 的复数（不 panic、不抛异常）。`pow` 对零底数做了 `0^0 = 1`、`0^b = 0`（`b != 0`）的特殊处理，其余经 `exp(b * log(a))`；`sqrt` 按主值分支，负实部/负虚部按公式选择符号。`nth_root` 要求 `n > 0`（否则运行时错误），返回模与 `arg/n` 的主根，不枚举全部 n 个根。`equals_close` 要求 `tolerance >= 0`（负值运行时错误），`NaN` 容差返回 `false`；`equals` 使用 IEEE `==` 比较字段（含 `-0.0 == 0.0`，任何 `NaN` 字段返回 `false`）。`proj` 对无穷大分量返回 `(limits.FLOAT_MAX, 0.0)`。所有运算返回新的 `Complex` 值。
- **依赖/来源/状态**：依赖核心、`math`、`limits`（均为 X 源码导入）；对应 C `<complex.h>`、Go `math/cmplx`、Zig `std.math.complex`、Rust 无标准库复数（外部 crate）。**已实现**（`stdlib/core/math/complex.x`，实数/虚数对表示与四则、共轭、模/辐角、指数/对数/三角/双曲/反函数；未实现涉及分支切割特殊值保证的完整 C99 附录 G 语义）。

#### `fenv`

- **职责**：以受限子集暴露 C23 `<fenv.h>` 风格的浮点环境接口（异常标志、舍入模式、环境保存/恢复）；底层经运行时原语调用平台 libm/fenv。
- **关键类型**：`Fenv { handle: integer }`（保存的浮点环境句柄）、`FexceptFlag { handle: integer }`（保存的异常标志句柄）；常量 `fenv.ALL_EXCEPT`、`fenv.INVALID`、`fenv.DIVBYZERO`、`fenv.OVERFLOW`、`fenv.UNDERFLOW`、`fenv.INEXACT`（对应 `FENV_*`，掩码位值 1/4/8/16/32，合并 63）；舍入模式常量 `fenv.TONEAREST`（`0`）、`fenv.DOWNWARD`（`768`）、`fenv.UPWARD`（`1024`）、`fenv.TOWARDZERO`（`3072`）；十进制序号 `fenv.DEC_TONEAREST`（0）、`DEC_DOWNWARD`（1）、`DEC_TOWARDZERO`（2）、`DEC_UPWARD`（3），以及 `fenv.TONEARESTFROMZERO`、`fenv.SNANS_ALWAYS_SIGNAL`。模块限定常量访问写作 `fenv.ALL_EXCEPT`/`fenv.TONEAREST` 等（见 5.1 节）。
- **代表 API**：`fenv.test_except(mask = ALL_EXCEPT) -> integer`、`fenv.clear_except(mask = ALL_EXCEPT) -> Result<unit, Error>`、`fenv.raise_except(mask) -> Result<unit, Error>`、`fenv.set_except(mask) -> Result<unit, Error>`、`fenv.get_round() -> integer`（返回平台 libm 的舍入模式值）、`fenv.set_round(mode) -> Result<unit, Error>`、`fenv.get_round_decimal() -> integer`、`fenv.set_round_decimal(mode) -> Result<unit, Error>`、`fenv.hold() -> Result<unit, Error>`（`feholdexcept`，清除异常标志并进入非停止模式）、`fenv.get_environment()`/`set_environment(env)`/`update_environment(env) -> Result<..., Error>`、`fenv.get_except_flag(mask)`/`set_except_flag(flag, mask)`/`test_except_flag(flag, mask) -> Result<..., Error>`、`fenv.get_mode()`/`set_mode(env)`（当前为环境保存/恢复的别名）、`fenv.default_environment() -> Fenv`。
- **契约与错误**：该模块是经平台 libm/fenv 的受限封装，精度与可观察行为依赖目标 C 运行时：在部分平台（例如本机 Windows 测试环境的 libm）并非所有舍入模式或异常标志都实际生效，例如 `set_round(UPWARD)`/`set_round(TOWARDZERO)` 可能返回错误，`get_round()` 返回值也可能与传入模式不一致；调用方不得假设所有平台都实际改变硬件舍入或捕获所有异常标志（测试应只断言可成功调用或按平台分支）。句柄表容量固定（当前每个表 64 项），耗尽时经 `errors.from_runtime` 映射为 `io_failure` 类别错误；无效句柄返回 `invalid_input` 类别错误。`Fenv`/`FexceptFlag` 句柄没有释放 API，属于进程生命周期内的有限资源；`default_environment()` 返回句柄 `0` 的 `Fenv`，当前 `set_environment(Fenv(handle: 0))` 返回 `invalid_input` 错误而不是恢复默认环境（调用方可使用 `get_environment()` 保存并在之后 `set_environment` 恢复）。`get_round()`/`get_round_decimal()`/`test_except()` 直接返回整数，其余包装 `Result<..., Error>`；`update_environment`、`hold` 等按平台返回值映射错误。X 不承诺显式 `#pragma STDC FENV_ACCESS` 语义；编译器优化（`-O3`）下不应依赖浮点环境改变 X 表达式的求值结果。
- **依赖/来源/状态**：依赖核心、`errors`、运行时 `_runtime_fenv_*` 原语（平台 libm `<fenv.h>` 的 `fetestexcept`/`feclearexcept`/`feraiseexcept`/`fegetround`/`fesetround`/`feholdexcept`/`fegetenv`/`fesetenv`/`feupdateenv`/`fegetexceptflag`/`fesetexceptflag` 等）；对应 C `<fenv.h>`（受限子集）、Go/Zig/Rust 标准库无直接对应。**已实现**（`stdlib/ext/compat-c/fenv.x`，接口可调用；实际效果取决于平台 libm，且受限于 C 编译器的浮点优化）。

#### `random`

- **职责**：提供显式状态、可复现的伪随机数生成器；不使用隐藏全局种子。
- **关键类型**：`Random`（封装 xorshift32 生成器状态；按引用语义传入带 `mutable` 的生成函数）。
- **代表 API**：`random.from_seed(seed: integer) -> Random`、`random.reseed(mutable state, seed)`、`random.next_u32`/`next_integer`/`next_u64`/`next_u63`、`random.next_below(state, bound)`（无偏拒绝采样，`bound > 0`）/`next_below_wide`、`random.next_float`/`next_float64`（`[0, 1)`）/`next_float32`、`random.boolean`、`random.range(state, low, high)`（半开区间 `[low, high)`）、`random.choose(state, items) -> Option<T>`、`random.shuffle(state, mutable items)`（Fisher-Yates）、`random.perm(state, count)`、`random.sample(state, items, count)`、`random.weighted_choose(state, items, weights)`；分布辅助 `next_gaussian`/`next_gaussian_pair`/`next_normal(mean, standard_deviation)`、`next_exponential(rate)`、`next_geometric(probability)`、`next_bernoulli(probability)`。
- **契约与错误**：生成算法固定并在模块文档中命名：xorshift32 显式状态；`from_seed` 将种子截断到低 32 位，0 映射为 `0x9E3779B9`；同一版本内同种子结果可复现，跨版本若改变算法必须提升序列版本。`bound <= 0`、越界概率（如 `probability < 0` 或 `> 1`）等非法参数按模块契约触发运行时错误或返回 `none`/`false`，不产生未定义行为；`choose` 遇空列表返回 `none`。安全随机数不在此模块，由 `crypto.random_bytes` 提供。
- **依赖/来源/状态**：依赖核心、`errors`、`math`；对应 C `<stdlib.h>` `rand`/`srand`（调整为显式状态）、Go `math/rand/v2`、Zig `std.Random`、Rust 无标准库随机数（外部 crate，X 以最小显式模块提供）。**已实现**（`stdlib/core/math/random.x`，xorshift32 显式状态 PRNG 与常用分布/采样辅助）。

#### `format`

- **职责**：与区域设置无关的数值转文本。
- **关键类型**：无。
- **代表 API**：`format.integer(value, base = 10)`（base 2..36，小写字母）、`format.fixed(value: float, digits: integer) -> string`、`format.scientific(value: float, digits: integer) -> string`、`format.percent(value: float, digits: integer) -> string`（可选）、`format.sign(value, ...)`、`format.padded_integer(value, width, pad = "0", base = 10)`、`format.boolean(value) -> string`（`"true"`/`"false"`）。
- **契约与错误**：`digits` 必须为非负整数且不超过 1000，`base` 必须在 2..36 内；越界是编程错误 panic。浮点格式使用 `.` 小数点、指定小数位四舍五入、`NaN`/`inf`/`-inf`/`-0.0` 有固定拼写。现有 `format_fixed(value, digits)` 迁移为 `format.fixed` 的兼容包装，输出与当前实现保持到可测试精度。不实现 printf 格式字符串。
- **依赖/来源/状态**：依赖核心、`math` 与运行时数值转换；对应 C `<stdio.h>`（`printf` 数值子集，调整为函数与区域无关）、Go `fmt`/`strconv`、Zig `std.fmt`、Rust `std::fmt` 数值格式化。**已实现**（`stdlib/core/text/format.x`，`integer`/`fixed`/`scientific`/`padded_integer`；`percent` 等延后）。

#### `parse`

- **职责**：严格、返回 `Result` 的文本到值转换。
- **关键类型**：无。
- **代表 API**：`parse.integer(text, base = 10, allow_whitespace = false) -> Result<integer, Error>`、`parse.float(text, allow_whitespace = false) -> Result<float, Error>`、`parse.boolean(text) -> Result<boolean, Error>`（只接受 `true`/`false`）、`parse.character(text) -> Result<character, Error>`（恰好一个 Unicode 标量）。
- **契约与错误**：默认不接受前后空白、空串、正负号以外的符号、下划线分隔和溢出；`base = 0` 时可显式启用 `0x`/`0o`/`0b` 前缀（默认 base 10 严格十进制）。语法错误为 `invalid_input`，范围溢出为 `out_of_range`；只接受十进制数字/小数点（或指定进制数字）和 `e`/`E` 指数的浮点写法，拒绝 `inf`、`nan` 等非有限拼写，溢出到无穷大返回 `out_of_range`。浮点解析正确舍入。
- **依赖/来源/状态**：依赖核心、`errors`；对应 C `<stdlib.h>` `strtol`/`strtod`（调整为无 errno、严格输入）、Go `strconv`、Zig `std.fmt.parseInt`/`parseFloat`、Rust `str::parse`/`FromStr`。**已实现**（`stdlib/core/lang/parse.x`，`integer`/`float`/`boolean`/`character`）。

#### `strings`

- **职责**：Unicode 标量字符串的查询、修改（返回新串）、分割/连接、大小写与构建器辅助。
- **关键类型**：`StringBuilder`（可变 UTF-8 构建器，现有运行时类型保持名称；构造使用 `new_string_builder()`，模块未单独提供 `strings.builder()` 包装）。
- **代表 API**：
  - 查询与比较：`strings.length(text)`、`strings.is_empty(text)`、`strings.contains(text, needle)`、`strings.contains_char(text, ch)`、`strings.contains_any(text, chars)`、`strings.starts_with(text, prefix)`、`strings.ends_with(text, suffix)`、`strings.find(text, needle) -> Option<integer>`、`strings.find_from(text, needle, start_index)`、`strings.find_ignore_ascii_case_from(text, needle, start_index)`、`strings.clone(text) -> string`（返回独立副本）、`strings.last_index(text, needle)`、`strings.index_char(text, ch)`/`last_index_char`、`strings.index_any(text, chars)`/`last_index_any`、`strings.count(text, needle)`、`strings.compare(a, b) -> integer`。
  - 变换与分割：`strings.split(text, separator) -> [string]`、`strings.split_n(text, separator, count)`、`strings.split_after(text, separator)`/`split_after_n`、`strings.split_terminator(text, separator)`、`strings.split_inclusive(text, separator)`、`strings.rsplit(text, separator)`/`rsplit_n`/`rsplit_terminator`、`strings.fields(text)`/`fields_n`、`strings.lines(text) -> [string]`、`strings.join(items, separator)`、`strings.cut(text, separator) -> Option<(string, string)>`/`cut_last`、`strings.cut_prefix`/`cut_suffix`、`strings.trim(text)`、`strings.trim_start(text)`/`trim_end(text)`、`strings.trim_prefix`/`trim_suffix`、`strings.trim_ascii`/`trim_ascii_start`/`trim_ascii_end`、按字符集合修剪 `strings.trim_set`/`trim_start_set`/`trim_end_set`/`trim_left_set`/`trim_right_set`、`strings.replace(text, old, replacement)`、`strings.replace_n(text, old, replacement, count)`、`strings.repeat(text, count)`、`strings.reverse(text)`、`strings.truncate(text, length)`、`strings.pad_left(text, width, pad = " ")`、`strings.pad_right(...)`、`strings.center(...)`。
  - 大小写与谓词：`strings.to_upper(text)`/`strings.to_lower(text)`（经 `unicode` 的 Unicode 16.0.0 完整字符串映射，含多标量展开）、`strings.to_title(text)`（逐标量 titlecase）、`strings.equal_fold(a, b)`、`strings.equal_ignore_ascii_case`/`compare_ignore_ascii_case`/`starts_with_ignore_ascii_case`/`ends_with_ignore_ascii_case`/`find_ignore_ascii_case`、`strings.to_ascii_lower`/`to_ascii_upper`、`strings.is_ascii(text)`；基于函数值的 `strings.index_func`/`last_index_func`/`contains_func`/`trim_func`/`trim_start_func`/`trim_end_func`/`fields_func`/`map(text, transform)`、`split_ascii_whitespace`、`replace_first`/`replace_last`、`split_at`/`split_at_checked`；`strings.fixed(value, digits)` 为 `format.fixed` 的兼容包装；`format.fixed`/`format.scientific` 由 `floattext` 纯 X 精确实现。
  - `StringBuilder` 文本方法（运行时提供）：`append`、`append_string`、`append_char`、`append_integer`、`length`、`clear`、`to_string`；`append_byte` 仅为兼容期字节输出旁路（见 6.2），新代码使用 `bytes.append`。
- **契约与错误**：位置以 Unicode 标量为单位；`find`/`cut` 无结果返回 `none`。`split` 要求非空分隔符；`repeat`/宽度/截断长度参数负数属于编程错误；`pad_left` 按标量宽度计算，空 `pad` 为编程错误；`StringBuilder.append` 对非字符串值按 `string(value)` 规则转换，和现有运行时一致。`strings.to_upper`/`to_lower` 使用固定 Unicode 版本中的大小写映射，长度可能变化（如 `ß` → `SS`）；`to_title` 是逐标量映射，不做分词。函数值谓词抛出/panic 向外传播。字符串不可变：除构建器外所有操作返回新字符串。`strings.pad_left`/`join`/`length` 保留内建语义并补文档；`fixed` 转发到区域无关的 `format.fixed`。
- **依赖/来源/状态**：依赖核心、`errors`、`unicode`（导入）与运行时字符串/构建器原语；对应 C `<string.h>`/`<ctype.h>`/`<wchar.h>`（调整）、Go `strings`/`unicode`、Zig `std.mem`/`std.unicode`、Rust `str`/`String`。**已实现**（`stdlib/core/text/strings.x`，标量查询/分割/切分/填充、ASCII 与 Unicode 大小写映射、函数值谓词；构建器仍由运行时提供）。

#### `bytes`

- **职责**：可变的字节序列，供二进制数据、编码与 I/O 使用。
- **关键类型**：`Bytes`（可变、引用语义，元素范围 `0..255`，长度单位是字节；运行时对象种类 `K_BYTES`，GC 管理）。
- **代表 API**：
  - 构造/转换：`bytes.new(capacity = 0) -> Bytes`、`bytes.from_string(text) -> Bytes`、`bytes.to_string(data) -> Result<string, Error>`（严格 UTF-8 校验）、`bytes.copy(data) -> Bytes`、`bytes.slice(data, start, end) -> Bytes`（副本）。
  - 查询/比较：`bytes.length(data)`、`bytes.is_empty(data)`、`bytes.get(data, index) -> Option<integer>`（越界 `none`）、`bytes.equal(a, b)`、`bytes.compare(a, b)`（无符号字节字典序 `-1`/`0`/`1`）、`bytes.find(data, needle) -> Option<integer>`（空 needle 返回 `0`）、`bytes.starts_with(data, prefix)`、`bytes.ends_with(data, suffix)`、`bytes.contains(data, needle)`、`bytes.clone(data) -> Bytes`、`bytes.index_byte`/`last_index_byte`、`bytes.last_index`/`bytes.index_func`/`last_index_func`/`contains_func`、`bytes.index_any`/`last_index_any`/`contains_any`、`bytes.count`、`bytes.equal_fold`。
  - 修改：`bytes.set(mutable data, index, value)`、`bytes.append(mutable data, byte)`、`bytes.append_bytes(mutable data, other)`（支持自追加）、`bytes.append_string(mutable data, text)`、`bytes.append_ints(mutable data, values)`、`bytes.append_byte_times(mutable data, value, count)`、`bytes.fill(mutable data, value)`、`bytes.truncate(mutable data, length)`（仅缩短，不扩展）、`bytes.clear(mutable data)`；扩展操作：`bytes.cut`/`cut_last`（`Option<(Bytes, Bytes)>`）与 `bytes.cut_prefix`/`cut_suffix`（`Option<Bytes>`）、`bytes.trim_prefix`/`trim_suffix`/`trim_left_set`/`trim_right_set`/`trim_set`/`trim_space`/`trim_left_func`/`trim_right_func`/`trim_func`、`bytes.repeat`/`join`、`bytes.replace`/`replace_n`、`bytes.split`/`split_n`/`split_after`/`split_after_n`/`fields`/`fields_func`/`lines`、ASCII 大小写与折叠 `bytes.to_lower`/`to_upper`/`to_title`/`equal_fold`、标量接口 `bytes.append_char`/`index_rune`/`contains_rune`、逐字节变换 `bytes.map`。
- **契约与错误**：字节值越界为编程错误；`set` 下标越界与 `slice` 边界越界触发运行时错误；`to_string` 对非法 UTF-8 返回 `invalid_data`。`Bytes` 与 `string` 不隐式转换；修改 `Bytes` 不影响已生成的字符串或 `slice`/`copy` 副本；`bytes.slice` 返回副本，与 `string`/列表切片一致。`append_bytes` 自追加时复制原内容，结果等价于追加一份快照。
- **依赖/来源/状态**：依赖核心、`errors` 与运行时字节缓冲区原语；对应 C `string.h`/`stdlib.h` 缓冲区（调整）、Go `bytes`、Zig `[]u8`/`ArrayList(u8)`、Rust `Vec<u8>`。**已实现**（`stdlib/core/data/bytes.x`，构造/查询/修改/填充/截断/前后缀、字节级搜索/计数/切分/修剪/替换/分割/连接、ASCII 大小写与折叠）。

#### `unicode`

- **职责**：Unicode 标量属性、类别、大小写映射与 ASCII 快速分类。
- **关键类型**：`UnicodeCategory` choice（30 个一般类别：`uppercase_letter`、`lowercase_letter`、`titlecase_letter`、`modifier_letter`、`other_letter`、`nonspacing_mark`、`spacing_mark`、`enclosing_mark`、`decimal_number`、`letter_number`、`other_number`、`connector_punctuation`、`dash_punctuation`、`open_punctuation`、`close_punctuation`、`initial_punctuation`、`final_punctuation`、`other_punctuation`、`math_symbol`、`currency_symbol`、`modifier_symbol`、`other_symbol`、`space_separator`、`line_separator`、`paragraph_separator`、`control`、`format`、`surrogate`、`private_use`、`unassigned`）。常量 `unicode.VERSION`（`"16.0.0"`）、`unicode.REPLACEMENT_CHARACTER`（`U+FFFD`）、`unicode.MAX_ASCII`（127）、`unicode.MAX_LATIN1`（255）。
- **代表 API**：
  - 类别：`unicode.category(ch) -> UnicodeCategory`、`category_code(ch) -> integer`、`category_name(ch) -> string`（如 `"Lu"`、`"Nd"`）；谓词 `is_letter`、`is_mark`、`is_number`、`is_decimal_digit`、`is_punctuation`、`is_symbol`、`is_separator`、`is_control`、`is_whitespace`、`is_upper`、`is_lower`、`is_titlecase`、`is_printable`（排除控制/格式/代理/私用/未分配）、`is_graphic`（在可打印基础上排除空白）；Go 风格别名 `is_space`、`is_punct`、`is_digit`、`is_alphanumeric`。
  - ASCII 与标量工具：`is_ascii`、`is_ascii_letter`、`is_ascii_upper`、`is_ascii_lower`、`is_ascii_digit`、`is_ascii_hex_digit`、`is_ascii_octal_digit`、`is_ascii_alphanumeric`、`is_ascii_whitespace`、`is_ascii_control`、`is_ascii_graphic`、`is_ascii_printable`、`is_ascii_punctuation`、`ascii_to_lower`/`ascii_to_upper`、`is_blank(ch)`（制表符、空格或类别 `Zs`）；`is_valid_scalar(code)`、`to_code(ch)`、`from_code(code) -> Option<character>`。
  - 映射：`to_upper(ch) -> character`/`to_lower(ch)`/`to_title(ch)`（简单单标量映射）、`to_upper_text(text)`/`to_lower_text(text)`（完整字符串映射，含多标量展开，如 `ß` → `SS`）、`to_title_text(text)`（逐标量 titlecase）、`case_fold(text)`（完整大小写折叠）、`simple_fold(ch) -> character`（单标量折叠）、`equal_fold(a, b)`（按简单折叠逐标量比较，不把 `ß` 与 `SS` 视为相等）。
- **契约与错误**：属性表固定到模块声明的 Unicode 版本（16.0.0，编译器内嵌数据表，来源 Python 3.14 `unicodedata`）；不依赖 OS 区域设置；非法标量不存在于 `character` 类型中，`from_code` 对代理区或越界返回 `none`。区分单标量映射（`to_upper(ch)`）与完整字符串映射（`to_upper_text`），避免 `ß` 等展开规则被遗漏；`equal_fold` 与 `case_fold` 的语义不同（前者不展开多标量规则，且要求等长）。`to_title` 只处理 Latin titlecase 二合字母与希腊/格鲁吉亚等特例，不做分词；字素簇分割不在核心内。
- **依赖/来源/状态**：依赖核心与编译器内嵌 Unicode 16.0.0 数据表；对应 C `<ctype.h>`/`<wctype.h>`/`<uchar.h>`（从 locale 改为固定 Unicode）、Go `unicode`、Zig `std.unicode`、Rust `char` 方法与 Unicode 数据表。**已实现**（`stdlib/core/text/unicode.x` 与 `compiler/lib/unicode_data.ml`；一般类别、分类、简单/完整大小写映射、折叠与 ASCII 辅助；不含字素簇分割）。

#### `utf8`

- **职责**：UTF-8 的校验、标量编解码、UTF-16 转换与字节/标量辅助。
- **关键类型**：`Utf8Scalar { character: character, next_offset: integer }`；常量 `utf8.MAX_BYTES`（4）、`utf8.REPLACEMENT_CHARACTER`（`U+FFFD`）。
- **代表 API**：`utf8.encode_scalar(ch) -> string`、`utf8.decode_scalar(data, offset) -> Result<Utf8Scalar, Error>`、`utf8.decode_all(data) -> Result<[character], Error>`、`utf8.validate(data) -> Result<unit, Error>`、`utf8.is_valid(data) -> boolean`、`utf8.scalar_count(data) -> Result<integer, Error>`、`utf8.validate_text(text)`（字符串内部已保证时直接成功）、`utf8.to_valid_string(data, replacement = "\uFFFD") -> string`（显式替换非法序列）、`utf8.encoded_length(ch)`、`utf8.byte_length(text)`、`utf8.encode_scalar_to_bytes(ch) -> Bytes`、`utf8.append_scalar(mutable data, ch)`、`utf8.is_valid_scalar(code)`、`utf8.is_surrogate(unit)`、`utf8.is_continuation(byte)`、`utf8.utf16_length(text)`、`utf8.to_utf16(text) -> [integer]`、`utf8.from_utf16(units) -> Result<string, Error>`；`utf8.to_valid_bytes(data, replacement)`（替换非法序列并返回 `Bytes`）、`utf8.is_utf16_surrogate(unit)`、UTF-16 原语 `utf16_is_high_surrogate`/`utf16_is_low_surrogate`、`utf16_decode_pair(high, low) -> Result<character, Error>`、`utf16_encode_scalar(ch) -> [integer]`、`utf16_append(mutable units, ch)`、`utf16_le_encode(text) -> Bytes`/`utf16_le_decode(data) -> Result<string, Error>`（LE 字节序，拒绝奇数长度与孤立代理）；内部辅助 `utf8.validation_error_offset(data)` 返回首个非法字节偏移（合法时 `-1`）。
- **契约与错误**：严格 UTF-8（拒绝过长编码、代理区、超过 `0x10FFFF`、截断序列与无效续字节）；错误返回 `invalid_data` 并在消息中给出首个错误字节偏移。`decode_scalar` 偏移越界返回 `out_of_range`；`to_valid_string` 是唯一会替换非法字节的入口，替换行为显式且由调用者选择；`from_utf16` 拒绝孤立代理项并返回 `invalid_data`。字节长度 `byte_length(text)` 是 UTF-8 字节数，不等于标量 `length()`。`string` 的标量索引由语言/运行时保证；`utf8` 主要用于 `Bytes` 与外部数据。
- **依赖/来源/状态**：依赖核心、`bytes`、`errors`；对应 C `<uchar.h>`/`<wchar.h>`（调整）、Go `unicode/utf8`、Zig `std.unicode`/`std.utf`、Rust `str`/`char` UTF-8 方法。**已实现**（`stdlib/core/text/utf8.x`，严格校验/解码、字节与 UTF-16 转换、显式替换入口）。

#### `binary`

- **职责**：定宽整数与 IEEE 浮点数的字节序编解码，以及无符号 LEB128 varint 辅助。
- **关键类型**：`ByteOrder` choice（`little`、`big`）；`VarintResult { value: integer, next_offset: integer }`；`Utf8Scalar` 等邻接类型不在此模块。
- **代表 API**：`binary.encode_u16/u32(value, order = little) -> Result<Bytes, Error>`、`binary.encode_u64(value, order = little) -> Bytes`、`binary.encode_i8/i16/i32(value, order = little) -> Result<Bytes, Error>`、`binary.encode_i64(value, order = little) -> Bytes`；`binary.decode_u16/u32/u64(data, offset, order = little) -> Result<integer, Error>`、`decode_i8/i16/i32/i64`、`binary.encode_f32`/`encode_f64` 与 `decode_f32`/`decode_f64`（IEEE 位模式）；`binary.encode_varint(value) -> Bytes`、`binary.decode_varint(data, offset = 0) -> Result<VarintResult, Error>`。
- **契约与错误**：所有编码显式指定宽度与字节序（默认小端）；解码时字节不足或偏移非法返回 `out_of_range`，范围不适合宽度的整数写入返回 `out_of_range`（`u16`/`u32`/`i8`/`i16`/`i32`），不静默截断。`u64`/`i64` 及 `u64` 解码以有符号 64 位二进制补码位模式表示（`-1` 即 `0xFFFFFFFFFFFFFFFF`）；`f32`/`f64` 编解码按 IEEE 754 位模式，不经过十进制字符串。varint 按 64 位补码位模式做无符号 LEB128，超过 10 字节或 64 位范围返回 `out_of_range`。
- **依赖/来源/状态**：依赖核心、`bytes`、`errors`、`limits`；对应 C `<stdint.h>` 手工移位/字节序（无标准二进制编解码器）、Go `encoding/binary`、Zig `std.mem.readInt`/`writeInt`、`std.leb128`、Rust 原生 `to_le_bytes`/`from_be_bytes`。**已实现**（`stdlib/core/encoding/binary.x`，大小端定宽整数/浮点与 LEB128 varint）。

#### `bits`

- **职责**：可移植的 64 位与定宽位操作：位计数、位宽、前导/尾随零/一、位掩码、旋转、字节/位反转与带进位/借位/高低位/商余的位宽算术。X 的 `integer` 为有符号 64 位二进制补码，按位宽解释时对低位取掩码。
- **关键类型**：无（全部以 `integer` 位模式输入输出；位宽算术返回二元组 `(integer, integer)`）。
- **代表 API**：
  - 64 位计数与宽度：`bits.leading_zeros`/`trailing_zeros`（0 输入返回 64）、`count_ones`/`popcount`、`count_zeros`、`bit_width`/`len`、`len8`/`len16`/`len32`/`len64`、`has_single_bit`、`is_power_of_two`、`next_power_of_two`（`value <= 1` 返回 1）、`bit_floor`（0 返回 0）、`bit_ceil`（`value <= 1` 返回 1）、`first_leading_zero`/`first_leading_one`/`first_trailing_zero`/`first_trailing_one`（1 起始位置，无该位时为 0 或宽度）、`leading_ones`/`trailing_ones`；`mask(width)`（`<= 0` 返回 0，`>= 64` 返回 `-1`，`63` 返回 `INTEGER_MAX`，其余 `(1 << width) - 1`）。
  - 旋转与反转：`rotate_left`/`rotate_right`（计数按 64 取模，支持负计数）、`reverse_bits`、`reverse_bytes`/`swap_bytes`（字节序反转）、`swap_bytes_u8/u16/u32/u64`、`reverse_u8/u16/u32/u64`、`reverse_bytes_u8/u16/u32/u64`。
  - 定宽版本（显式 `width` 或 `u8`/`u16`/`u32`/`u64` 后缀，掩码到低位）：`leading_zeros`/`trailing_zeros`/`count_ones`/`count_zeros`/`bit_width`（`*_width`、`*_u8/u16/u32/u64`、`len_base`）、`popcount`（`*_u8/u16/u32/u64`）、`rotate_left`/`rotate_right`（`u8/u16/u32/u64`，X 源码实现，计数对宽度取模并支持负计数）、`has_single_bit`/`is_power_of_two`（`*_width` 与后缀版本）、`leading_ones`/`trailing_ones`（`*_width` 与后缀版本）、`*_first_leading_one/u8...` 等宽度感知的首位位置辅助。
  - 位宽算术：`add`/`sub`/`mul`/`div`（64 位）返回 `(结果, 进位)`、`(结果, 借位)`、`(低位, 高位)`、`(商, 余数)`，`rem` 返回余数；`add32`/`sub32`/`mul32`/`div32`/`rem32`；`add8`/`sub8`/`mul8`/`add16`/`sub16`/`mul16`（`mul8`/`mul16` 返回 `(低半, 高半)`）。
  - 其他辅助：`div_ceil(a, b)`、`next_multiple_of(value, factor)`、`midpoint(a, b)`、`abs_diff(a, b)`、`is_multiple_of(value, factor)`。
- **契约与错误**：函数均按 64 位补码位模式计算，不产生语言级整数溢出错误；`div_ceil`/`next_multiple_of` 的零除数为编程错误（触发运行时错误）；`is_multiple_of(value, 0)` 定义为 `value == 0`；`bits.div`/`bits.div32`（及 8/16 位）在除数为零时当前返回 `(0, 0)` 而不触发运行时错误（目标契约应统一为编程错误，调用方不得依赖该结果）；`width <= 0` 的宽度版本返回 0 或空结果，`width > 64` 截到 64；`mul8`/`mul16` 乘法只保留低 16 位中间结果，不构成真正的扩宽 128 位乘积。旋转/反转/位宽计数已由纯 X 整数算术实现（不使用 `_runtime_bits_*`，便于自举）；`bits_diff_test.x` 用运行时旧原语作为参考差分验证。
- **依赖/来源/状态**：仅依赖语言核心（纯 X 整数算术，零 `_runtime_*` 原语，仅用 `_runtime_fail` 报错）；对应 C `<stdbit.h>`（C23 位操作/位计数）、`<stdint.h>`、Go `math/bits`、Zig 内建位运算/`std.math`、Rust 整数 `count_ones`/`leading_zeros`/`rotate_left` 等。**已实现**（`stdlib/core/math/bits.x`，64 位与 8/16/32/64 位计数/宽度/旋转/反转、掩码与位宽算术）。

#### `hex`

- **职责**：十六进制文本与字节的双向转换。
- **关键类型**：无。
- **代表 API**：`hex.encode(bytes) -> string`（默认小写，命名参数 `uppercase: boolean = false`）、`hex.decode(text) -> Result<Bytes, Error>`（接受大小写，拒绝空白和奇数长度）。
- **契约与错误**：只处理 ASCII 十六进制数字；非法字符或奇数长度返回 `invalid_input`；输出字符串长度是输入字节数的两倍（以字节/ASCII 计）。
- **依赖/来源/状态**：依赖 `bytes`、`errors`；对应 C 无标准编码器、Go `encoding/hex`、Zig `std.fmt.bytesToHex`/`hex` 模块、Rust 无标准库十六进制（可通过格式化/手写）。**已实现**（`stdlib/core/encoding/hex.x`）。

#### `base64`

- **职责**：Base64 编码与解码。
- **关键类型**：`Base64Alphabet` choice（`standard`、`url_safe`）。
- **代表 API**：`base64.encode(bytes, alphabet = Base64Alphabet.standard, padding = true) -> string`、`base64.decode(text, alphabet = ..., padding = true) -> Result<Bytes, Error>`。
- **契约与错误**：按 RFC 4648 实现标准/URL 安全字母表，严格校验非法字符、非法长度与填充；解码失败返回 `invalid_input`；不静默忽略空白。是否支持无填充输入由 `padding` 参数显式控制。
- **依赖/来源/状态**：依赖 `bytes`、`errors`；对应 C 无标准实现、Go `encoding/base64`、Zig `std.base64`、Rust 无标准实现。**已实现**（`stdlib/core/encoding/base64.x`，标准/URL 安全字母表、严格填充与尾随位校验）。

#### `hash`

- **职责**：非密码学校验和与通用散列函数，用于数据校验和内部数据结构。
- **关键类型**：无。
- **代表 API**：`hash.crc32(bytes) -> integer`（结果在 `0..2^32-1`）、`hash.adler32(bytes) -> integer`、`hash.crc64(bytes) -> integer`（按 64 位无符号位模式解释，文档约定范围）、`hash.fnv1a_32(bytes) -> integer`、`hash.fnv1a_64(bytes) -> integer`（位模式约定）、`hash.bytes(bytes) -> integer`（通用不可逆散列，不用于安全目的）、`hash.crc32c(bytes)`（Castagnoli 多项式）、`hash.crc32_koopman(bytes)`（Koopman 多项式）、`hash.crc32_update(crc, bytes)`/`hash.crc32c_update(crc, bytes)`（增量延续已有 CRC）。
- **契约与错误**：纯函数，不修改输入；返回值语义和位模式在文档中固定；不得被宣传为密码学安全散列；密码学散列在 `crypto`。CRC/FNV 参数（多项式、初值）固定并测试标准向量。
- **依赖/来源/状态**：依赖 `bytes`；对应 C 无标准校验和、Go `hash/crc32`/`crc64`/`adler32`/`fnv`/`maphash`、Zig `std.hash`、Rust `std::hash`（非加密）。**已实现**（`stdlib/core/data/hash.x`：CRC-32/ISO-HDLC、CRC-32C、CRC-32/Koopman 及增量更新、Adler-32、CRC-64/XZ、FNV-1a 32/64、FNV-1a 64 + MurmurHash3 终混）。

#### `regex`

- **职责**：通用贪婪正则表达式匹配、查找、计数、替换、分割与引用。
- **关键类型**：`RegexFind { found: boolean, start: integer, end: integer }`（`start`/`end` 为 Unicode 标量索引）；编译后的 `RegexProgram` 与匹配状态 `RegexScratch` 供模块内部复用（每次 API 调用仍即时编译模式，尚无跨调用的公开编译对象）。
- **代表 API**：`regex.find(pattern, text, start_index) -> RegexFind`、`regex.contains(pattern, text) -> boolean`、`regex.count(pattern, text) -> integer`、`regex.replace(pattern, text, replacement) -> string`、`regex.find_all(pattern, text) -> [RegexFind]`、`regex.full_match(pattern, text) -> boolean`、`regex.split(pattern, text) -> [string]`、`regex.quote(text) -> string`（转义元字符）。
- **契约与错误**：支持字面量/转义（`\n`、`\r`、`\t`、`\xHH` 及元字符转义）、`.`（匹配除 `\n` 外的任意标量）、字符类 `[abc]`/`[^abc]`/范围 `a-z`、ASCII 定义的 `\d`/`\D`/`\w`/`\W`/`\s`/`\S`、锚点 `^`/`$`（针对整个文本）、括号分组、分支 `|`、贪婪量词 `*`/`+`/`?`/`{m}`/`{m,}`/`{m,n}`；采用最左优先、贪婪回溯的字节码虚拟机。`find` 从 `start_index` 起查找；`count`/`replace`/`find_all`/`split` 全局、从左到右、非重叠，零宽匹配前进一个标量以避免死循环；`replace` 的替换文本按字面量处理。不支持懒惰量词、反向引用、前后瞻、多行模式、Unicode 属性类与捕获组结果提取（括号仅用于分组与量词作用域）。当前实现对畸形模式（未闭合括号/字符类、非法转义等）不会返回可定位的错误而是按尽力解析处理（例如未闭合的 `(` 被当作普通分组继续匹配），目标契约要求未来版本返回带模式位置的 `invalid_input` 错误；调用者当前不得依赖对畸形模式的任何特定行为。回溯对可空重复有终止保护（循环位置记录），不产生无限循环。
- **依赖/来源/状态**：仅依赖语言核心与 X 源码实现；对应 C `<regex.h>`（调整）、Go `regexp`（大幅缩小范围）、Zig 标准库无内置正则、Rust 无标准库正则（外部 crate）。**已实现**（`stdlib/core/text/regex.x`，基础 API、`find_all`/`full_match`/`split`/`quote`；字节码 VM 的转移表已展平为单层布尔表并带字面量前缀预过滤（按编译期模式结构通用生成，无输入特化），`find`/`count`/`replace` 内部以打包整数返回匹配位置避免逐匹配记录分配；编译缓存/捕获/错误定位为后续演进）。

#### `bigint`

- **职责**：任意精度有符号整数与精确算术。
- **关键类型**：`BigInt`、`BigIntDivMod`（`quotient`/`remainder`）、`BigIntLimbDivision`；常量 `bigint.BASE`（`1000000000`，每肢基数 10^9）。
- **代表 API**：
  - 构造/转换：`bigint.from_integer`、`bigint.from_limbs`、`bigint.parse(text) -> BigInt`、`bigint.parse_base(text, base) -> Result<BigInt, Error>`（2..36 进制，严格校验空串/非法字符）、`bigint.to_string`、`bigint.to_string_base(value, base, uppercase = false) -> Result<string, Error>`、`bigint.to_integer`、`bigint.copy`、`bigint.set_zero`/`set_integer`/`copy_into`/`assign_into`、`bigint.bytes(value) -> Bytes`（大端无符号幅度）与 `bigint.set_bytes(data) -> BigInt`、`bigint.float64(value) -> float`（超出范围得到 ±inf）、`bigint.is_int64`/`is_uint64`。
  - 查询：`bigint.is_zero`、`is_negative`、`is_even`、`is_odd`、`sign`、`compare`、`compare_magnitude`。
  - 算术：`add`/`sub`/`negate`/`abs`/`mul`/`div`/`mod`/`divmod` 及 `*_into`/`*_in_place` 输出参数族；`bigint.pow(base, exponent)`（非负指数）、`bigint.pow_mod(base, exponent, modulus)`、`bigint.nonnegative_remainder(value, modulus)`、`bigint.gcd`、`bigint.lcm`、`bigint.shift_left`/`shift_right`（非负移位量）、`bigint.sqrt`（非负值的整数平方根）、`bigint.bit_length`、`bigint.trailing_zero_bits`、`bigint.bit(index)`、`bigint.binomial(n, k)`、`bigint.mul_range(m, n)`（空区间为 1）、`bigint.mod_inverse(value, modulus) -> Result<BigInt, Error>`（模数须为正，逆元不存在返回错误）。
- **契约与错误**：精确整数运算，乘法为一般长度 Schoolbook 乘法，除法为 Knuth D 长除法；`div`/`mod`/`divmod` 向零截断，余数符号随被除数。`parse` 只接受可选 `+`/`-` 与十进制数字；对空串、单独符号或含非法字符的输入，当前实现返回 0（不会报错）而不是拒绝，`to_integer` 在值超出 `integer` 范围时回绕/截断而不报错——这两点是已知的兼容遗留，调用方处理外部输入前应先校验文本或范围（`parse_checked`/`to_integer_checked` 尚未实现，不能声称已提供）。除数为零时当前实现返回商 0、余数 0 而不触发运行时错误（`pow_mod` 的零模数会触发运行时错误）；目标契约要求将零除数统一为编程错误/运行时错误，`bigint.sqrt` 负值与 `pow`/`shift_*` 的负指数/移位量已触发运行时错误。
- **依赖/来源/状态**：仅依赖核心与 X 源码实现；对应 C 无标准大整数、Go `math/big`（范围缩小，`Rat`/`Float` 非目标）、Zig `std.math.big.int`、Rust 无标准库大整数（外部 crate）。**已实现**（`stdlib/core/math/bigint.x`，有符号任意精度整数与基本算术、幂/模幂/gcd/lcm/移位/平方根、进制解析/输出、位/字节/浮点转换、二项式/区间乘积/模逆；Knuth D 除法复用不清空的临时肢缓冲区并用索引写入替代逐肢 push，乘法/加减/除法热循环均为纯 X 通用算法；Checked 整数转换与零除数契约待补）。

#### `collections`

- **职责**：核心列表/映射之外的通用容器（在 X 源码中基于核心列表/映射实现）。
- **关键类型**：`Set<T>`（无序集合，字段 `members: {T: boolean}`）、`Deque<T>`（双端队列，字段 `items: [T]`）、`PriorityQueue<T>`（二叉堆优先队列，字段 `items: [T]`）、`SortedMap<K, V>`（按键有序映射，字段 `entries: [SortedMapEntry<K, V>]`）与 `SortedMapEntry<K, V>`（`key`/`value`）、`BitSet`（非负整数位集合，字段 `flags: [boolean]`）。
- **代表 API**：`collections.set() -> Set<T>`/`set_from_list` 及 `set.add`/`remove`（返回 `boolean` 表示是否变化）/`contains`/`length`/`is_empty`/`clear`/`to_list`；`collections.deque()`/`deque_from_list` 及 `deque.push_front`/`push_back`/`pop_front() -> Option<T>`/`pop_back() -> Option<T>`/`peek_front`/`peek_back`/`length`/`is_empty`/`clear`；`collections.priority_queue()` 及 `priority_queue.push`/`pop() -> Option<T>`/`peek() -> Option<T>`/`length`/`is_empty`/`clear`；`collections.sorted_map()` 及 `sorted_map.set`/`get`/`contains_key`/`index_of`/`remove`/`keys`/`values`/`entries`/`length`/`is_empty`/`clear`；`collections.bit_set()` 及 `bit_set.set(index)`/`clear(index)`/`test(index) -> boolean`/`count()`/`length()`/`is_empty()`/`clear_all()`；集合运算扩展 `set_clone`/`set_extend`/`set_union`/`set_intersection`/`set_difference`/`set_symmetric_difference`/`set_is_subset`/`set_is_superset`/`set_is_disjoint`/`set_retain(predicate)`；`Deque` 扩展 `clone`/`to_list`/`get`/`get_or`/`set`/`contains`/`insert`/`remove`/`swap`/`truncate`/`rotate_left`/`rotate_right`/`extend`/`retain`/`split_off`；`SortedMap` 扩展 `clone`/`get_key_value`/`first_entry`/`last_entry`/`first_key`/`first_value`/`last_key`/`last_value`/`pop_first`/`pop_last`/`retain`；`BitSet` 扩展 `clone`/`to_list`/`find_first`/`find_last`/`toggle`/`equal`/`subset_of`/`superset_of`/`union`/`intersection`/`difference`/`symmetric_difference` 及 `union_with`/`intersection_with`/`xor_with`/`difference_with`；新增有序唯一集合 `SortedSet<T>`（`add`/`remove`/`contains`/`first`/`last`/`pop_first`/`pop_last`/`get`/`take`/`replace`/`range`/`split_off`/`union`/`intersection`/`difference`/`symmetric_difference`/`is_subset`/`is_superset`/`is_disjoint`/`retain`/`extend`/`clone`/`to_list`）。
- **契约与错误**：`Set` 键使用映射键契约（支持的基本类型与记录按运行时规则）；`SortedMap`/`PriorityQueue` 按核心 `<` 全序比较（适用于整数、浮点、字符串），集合无自定义比较器/哈希回调式构造（尚未迁移）；`Deque`/`PriorityQueue` 空弹出返回 `none`；`BitSet` 索引必须为非负整数（负数触发运行时错误），`test` 越界返回 `false`，`set` 越界扩展，`length` 为最高置位索引 + 1，`count` 为置位个数；遍历期间修改集合不支持。集合元素为值语义存储（插入复制到内部列表/映射，不共享外部可变引用）。
- **依赖/来源/状态**：依赖核心、`errors`、`maps`（`collections` 导入 `maps`、`errors`）；对应 C 无标准容器、Go `container/heap`/`list`/`ring`（调整）、Zig `std.ArrayList`/`HashMap`/`deque`/`priority_queue`/`treap`/`bit_set`、Rust `std::collections`（`VecDeque`/`BinaryHeap`/`BTreeMap`/`BTreeSet`/`HashSet`）。**已实现**（`stdlib/core/data/collections.x`，`Set`/`Deque`/`PriorityQueue`/`SortedMap`/`BitSet`；按核心 `<` 比较，回调式比较器尚未迁移）。

#### `lists`

- **职责**：核心列表 `[T]` 的通用查询、切片辅助与原地重排。
- **关键类型**：无（核心列表；`MapEntry` 在 `maps` 中定义）。
- **代表 API**：
  - 查询/复制：`lists.is_empty`、`contains`、`index_of`/`last_index_of`、`first`/`last`（`Option<T>`）、`get`/`get_or`、`copy`、`reversed`（副本，注意不是 `reverse`）、`concat`、`repeat`、`repeat_items`、`zip`、`flatten`、`unique`（保留首次出现）、`equal`、`starts_with`/`ends_with`、`compact`、`chunk(items, size)`、`chunks_exact(items, size)`（丢弃末尾不足块）、`windows(items, size)`、`split_at(items, index) -> ([T], [T])`（越界运行时错误）、`split_first`/`split_last`（`Option<(T, [T])>`）、`split_at_checked`、`contains_func`/`index_func`/`equal_func`/`compare_func`/`compare_integers`/`compare_strings`、`compact_func`、`strip_prefix`/`strip_suffix`、`partition_point`、`max_with`/`min_with`、函数式删除 `delete_func`、`replace`、`pop_if`/`pop_first`/`pop_last`、`sum_integers`/`sum_floats`、`min_integers`/`max_integers`/`min_strings`/`max_strings`/`min_floats`/`max_floats`。
  - 原地修改（`mutable` 参数）：`reverse_in_place`、`fill`、`swap`、`push`、`pop() -> Option<T>`、`insert(items, index, value)`、`remove(items, index) -> Option<T>`、`delete_range(items, start, end)`、`clear`、`extend`、`truncate`、`resize`、`swap_remove`、`retain(items, predicate)`、`dedup`、`drain(items, start, end) -> [T]`、`split_off(items, index) -> [T]`、`rotate_left(items, count)`/`rotate_right(items, count)`；函数值谓词的重排属于已迁移的标准库 API。
- **契约与错误**：除非名称含 `in_place`、接收者/参数声明 `mutable`，函数不修改输入并返回新列表；`get`/`first`/`last` 越界/空列表返回 `none`；`remove`/`swap_remove` 越界返回 `none`；`pop` 空列表返回 `none`；`insert` 越界、`split_off` 越界、`truncate`/`resize`/`repeat_items` 负长度/计数触发运行时错误；`delete_range`/`drain` 将负起点截到 0、终点截到长度，起点不小于终点时为空操作；`chunk`/`windows` 要求 `size > 0`（否则运行时错误），`windows` 只产生完整窗口；`compact` 与 `dedup` 都只去除**相邻**重复（`compact` 返回新列表，`dedup` 原地修改），`unique` 去除所有重复并保留首次出现，采用核心 `==` 相等规则与 O(n²) 比较（不依赖哈希）。`rotate_left`/`rotate_right` 对计数取模后原地旋转。`equal`/`starts_with`/`ends_with`/`contains`/`index_of` 使用核心 `==` 规则（记录/choice 按引用同一性，独立构造的记录不相等）。函数值谓词 `retain` 抛出/panic 向外传播。
- **依赖/来源/状态**：依赖核心、`errors`；对应 C 数组/`qsort`/`bsearch`（调整）、Go `slices`/`maps`、Zig `std.mem`/`std.multi_array_list`、Rust 切片/Vec 方法。**已实现**（`stdlib/core/data/lists.x`，查询、原地修改、谓词过滤与统计辅助）。

#### `maps`

- **职责**：核心映射 `{K: V}` 的查询、复制、合并、过滤与原地修改辅助。
- **关键类型**：`MapEntry<K, V> { key: K, value: V }`。
- **代表 API**：`maps.length`、`is_empty`、`contains_key`、`get -> Option<V>`、`get_or`、`set(mutable map, key, value)`、`remove(mutable map, key) -> Option<V>`、`clear(mutable map)`、`keys -> [K]`、`values -> [V]`、`entries -> [MapEntry<K, V>]`、`copy`、`merge(a, b)`（后者覆盖前者）、`invert`、`from_entries(entries)`、`equal(a, b)`、`copy_into(mutable target, source)`、`insert(mutable map, entries)`、`or_insert(mutable map, key, value) -> V`、`retain(mutable map, predicate)`/`delete_if`（就地删除不满足谓词的项）、`filter(map, predicate) -> {K: V}`、`map_values(map, transform) -> {K: W}`、`equal_func(a, b, equal)`（函数值回调，已实现）。
- **契约与错误**：映射无序，遍历顺序不保证；键必须满足核心哈希/相等契约；缺失键 `get` 返回 `none`，`remove` 返回被删除值的 `Option<V>`；`keys`/`values`/`entries` 返回快照列表，修改映射不会影响已返回的列表。`retain`/`delete_if` 遍历键快照逐个删除，不依赖遍历中修改映射；回调抛出/panic 向外传播。`equal` 用 `!=` 比较值（记录/choice 按引用同一性，注意不要用它与独立构造的记录比较）。
- **依赖/来源/状态**：依赖核心、`errors`；对应 C 无标准映射、Go `maps`、Zig `std.HashMap` 等、Rust `std::collections::HashMap`/`BTreeMap`。**已实现**（`stdlib/core/data/maps.x`，含 `remove`、`from_entries`/`equal`/`insert`/`or_insert`/`retain`/`filter`/`map_values`）。

#### `sort`

- **职责**：稳定排序、按谓词排序、二分查找与有序性检查。
- **关键类型**：`Comparator<T>` 接口/函数类型（返回负/零/正，目标需要泛型与函数类型）；当前回调版用 `function(T, T) -> boolean` 的严格小于谓词 `less` 表达。
- **代表 API**：`sort.integers(mutable items)`、`sort.strings(mutable items)`、`sort.floats(mutable items)`（原地稳定插入排序）；`sort.by(mutable items, less)`/`sort.stable_by(mutable items, less)`（接受严格小于谓词，已实现；稳定插入排序）；`sort.binary_search_integers(items, value) -> Option<integer>`、`sort.binary_search_strings(items, value) -> Option<integer>`、`sort.binary_search_floats(items, value)`、`sort.binary_search_by(items, compare)`（`compare(element) -> integer` 返回负/零/正）；`sort.is_sorted_integers`/`is_sorted_strings`/`is_sorted_floats`/`is_sorted_by(items, less) -> boolean`。
- **契约与错误**：所有排序均为稳定插入排序；`sort.floats` 把 `NaN` 排在所有非 `NaN` 之后并保持相对顺序（`sort_float_less` 不把 `NaN` 视为小于任何值），不依赖 `<` 对 `NaN` 的假值行为；`less` 谓词必须给出严格弱序，违反属于编程错误；二分查找要求输入已按同一顺序排序，返回找到的下标或 `none`。通用目标 API 中的 `SearchResult<T>`（`found`/`insertion_point`）与 `min`/`max` 尚未实现（可用 `lists.min_*`/`max_*` 替代）。
- **依赖/来源/状态**：依赖核心、`errors`；对应 C `qsort`/`bsearch`（调整为类型安全、显式稳定性）、Go `slices`/`sort`、Zig `std.sort`、Rust 切片 `sort`/`sort_unstable`/`binary_search`。**已实现**（`stdlib/core/algorithms/sort.x`，整数/字符串/浮点稳定排序、`sort.by`/`stable_by` 谓词排序、整型/字符串/浮点/谓词二分查找与有序性检查；`SearchResult<T>` 未迁移）。

#### `iterators`

- **职责**：基于显式迭代器记录的序列适配器与聚合操作，同时提供基于函数值的回调适配器。
- **关键类型**：`Iterator<T> { items, index, end }`（列表上的游标）、`EnumerateIterator<T>`、`ZipIterator<A, B>`、`RangeIterator`；`Iterable<T>` 接口属于目标设计，尚未作为接口类型提供。
- **代表 API**：`iterators.from_list(items)`、`empty()`、`from_range(start, stop, step = 1)`、`rev_from_list(items)`、`next(it) -> Option<T>`、`take(it, count)`/`skip(it, count)`、`take_range(range, count)`、`chain(a, b)`、`enumerate(it)`、`zip(a, b)`、`collect_list`/`collect_range`/`collect_enumerated`/`collect_zipped`/`collect_zip(left, right)`、`count`、`sum_integers`/`sum_floats`/`product_integers`/`sum_option_integers`/`min_integers`/`max_integers`/`min_floats`/`max_floats`、`last`/`nth(it, position)`、`step_by(it, step)`、`flatten(items_of_iterators)`、`fuse`、`cycle(it, times)`；函数值适配器与消费函数 `map(transform)`、`filter(predicate)`、`filter_map(transform)`、`fold(initial, combine)`、`reduce(combine)`、`any`/`all`/`find`/`position`/`take_while`/`skip_while`/`for_each(action)`。
- **契约与错误**：`take`/`skip`/`chain`/`enumerate`/`zip` 返回不推进源游标的视图/包装（共享底层列表，后续读取其余部分仍从原游标开始）。其余适配器与消费函数在当前实现中会先消费源迭代器：`map`/`filter`/`filter_map`/`step_by`/`skip_while`/`flatten`/`cycle`/`for_each`/`reduce`/`fold`/`last` 完整消费源（源耗尽为空），`take_while` 消费到谓词首次为假（含该失败元素），`any`/`all`/`find`/`position`/`nth` 在得出结果处停止（`nth` 对越界/负位置返回 `none` 且已消费全部或忽略负值）。它们不是惰性流：结果先物化为列表再包装为 `Iterator`。`step_by`/`from_range` 的步长必须非零（`step_by` 要求 `> 0`），`take`/`skip`/`take_range` 的负计数触发运行时错误；`cycle(it, times)` 总是先输出一遍源序列，`times <= 1` 时只输出这一遍（`times` 不大于 1 时不做额外重复，不会报错）；`from_range` 支持正/负步长，止点为排他上限。`fuse` 是恒等返回（游标迭代器耗尽后再次 `next` 自然返回 `none`）；`min_integers`/`max_integers`/`sum_option_integers` 对空迭代器返回 `none`，`min_floats`/`max_floats` 忽略 `NaN` 元素。回调抛出/panic 向外传播。
- **依赖/来源/状态**：依赖核心与函数值/泛型支持（语言已实现闭包/函数值）；对应 C 手写循环、Go `iter`/`slices`/`maps`（调整）、Zig `for`/`std.mem`（调整）、Rust `std::iter` trait（惰性模型未照搬）。**已实现**（`stdlib/ext/compat-rust/iterators.x`，显式迭代器、范围、枚举/zip、回调适配器 `map`/`filter`/`fold`/`reduce`/`any`/`all`/`find`/`position`/`take_while`/`skip_while`/`filter_map`/`for_each`；除 `take`/`skip`/`chain` 视图外为急切物化）。

#### `json`

- **职责**：RFC 8259 JSON 解析与生成，精确保留数字文本与对象字段顺序。
- **关键类型**：`JsonValue` choice（`json_null`、`json_boolean(value)`、`json_number(value: JsonNumber)`、`json_string(value)`、`json_array(items: [JsonValue])`、`json_object(fields: [JsonField])`）、`JsonNumber { text: string }`（保留原始十进制词法）、`JsonField { name, value }`、`JsonParseState`。
- **代表 API**：`json.parse(text) -> Result<JsonValue, Error>`、`json.stringify(value, pretty = false) -> string`、`json.number_text(number) -> string`、`json.number_to_integer(number) -> Result<integer, Error>`、`json.number_to_float(number) -> Result<float, Error>`；访问辅助 `json.is_null`、`json.as_boolean/as_number/as_string/as_array/as_object -> Option<...>`、`json.object_get(value, name) -> Option<JsonValue>`、`json.array_get(value, index) -> Option<JsonValue>`。
- **契约与错误**：解析严格拒绝注释、尾随逗号、前导零、`NaN`/`Infinity`、孤立代理、重复对象键、非法转义；解析失败返回 `invalid_data` 并在消息中报告位置；`stringify` 默认紧凑、`pretty = true` 时两空格缩进，保持字段顺序并转义字符串；数字按原始文本输出，不经过 `float` 再格式化。转换 `JsonNumber` 到 `integer`/`float` 超出范围或格式不符时返回错误。不支持反射式泛型序列化。
- **依赖/来源/状态**：依赖核心、`errors`、`parse`（并调用 `strings` 基础原语）；对应 C 无标准 JSON、Go `encoding/json`（含 v2，合并）、Zig `std.json`、Rust 无标准库 JSON。**已实现**（`stdlib/core/data/json.x`，严格解析、保留数字词法与对象字段顺序、格式化输出；不含反射式泛型序列化）。

#### `csv`

- **职责**：CSV 文本的解析与生成（RFC 4180 风格，可配置分隔符）。
- **关键类型**：无（`CsvRecord` 为 `[string]`；分隔符为 `character`，行尾为 `string` 参数）。
- **代表 API**：`csv.parse(text, delimiter = ',') -> Result<[[string]], Error>`、`csv.format(rows, delimiter = ',', line_ending = "\n") -> string`；流式读写可使用 `io` 组合（独立的 `CsvReader`/`CsvWriter` 尚未提供）。
- **契约与错误**：支持 LF/CRLF 记录分隔、引号字段内的分隔符/双写引号/换行；拒绝引号/CR/LF 作为分隔符、不合法行尾、非法引号与各行字段数不一致，失败返回 `invalid_data`；`parse` 不进行类型转换。
- **依赖/来源/状态**：依赖核心、`errors`；对应 C 无标准 CSV、Go `encoding/csv`、Zig 标准库无顶层 CSV、Rust 无标准库 CSV；作为常用交换格式纳入便携数据层。**已实现**（`stdlib/core/data/csv.x`，解析与格式化）。

#### `testing`

- **职责**：轻量断言与测试辅助，不依赖第三方框架。
- **关键类型**：无（断言失败触发运行时错误并输出可读信息）。
- **代表 API**：`testing.equal(actual, expected, message = "")`、`testing.not_equal`、`testing.is_true(condition, message = "")`、`testing.is_false`、`testing.is_none(value, message = "")`、`testing.is_some(value, message = "")`、`testing.close_enough(actual, expected, tolerance, message = "")`、`testing.fail(message)`；测试文件命名约定为 `test/stdlib/*_test.x`，由 `test/stdlib/run.py` 逐个编译运行。
- **契约与错误**：断言失败通过运行时错误（非零退出）报告并输出实际/期望值；`close_enough` 对 `NaN` 或负容差失败；断言只用于测试与不变量检查，不用于可恢复错误。独立测试发现/运行器（`x test`）尚未实现，当前测试文件通过 `main` 调用断言函数。
- **依赖/来源/状态**：依赖核心、`errors`；对应 C `<assert.h>`、Go `testing`、Zig `std.testing`、Rust 内置测试框架与 `assert!` 系列（调整）。**已实现**（`stdlib/core/lang/testing.x` 与 `test/stdlib/run.py`；独立测试发现/运行器待工具链）。

### 7.2 平台基础层（`stdlib/platform/`，设计基线 8 个模块；当前 54 个）

#### `io`

- **职责**：字节流操作、缓冲读取/写入、标准句柄与文本便捷函数。
- **关键类型**：句柄是 `integer`（`io.stdin()`/`io.stdout()`/`io.stderr()` 或 `filesystem.open` 返回的句柄）；`BufferedReader { handle, capacity, buffer, position }`、`BufferedWriter { handle, capacity, buffer }`。`Reader`/`Writer` 接口为目标设计，当前实现以具体句柄函数表达（`interface` 声明仍不参与静态检查）。
- **代表 API**：`io.stdin()`/`stdout()`/`stderr()`、`io.read(handle, max_bytes)`、`io.write(handle, data)`、`io.write_all`、`io.write_text`、`io.flush`、`io.close`、`io.is_closed`、`io.read_all`、`io.read_all_text`（严格 UTF-8 校验）、`io.read_line(handle) -> Result<Option<string>, Error>`、`io.copy(reader, writer) -> Result<integer, Error>`；新增 `io.read_exact(handle, count)`、`io.read_byte(handle) -> Result<Option<integer>, Error>`、`io.write_byte(handle, value)`、`io.write_line(handle, text)`、`io.read_lines(handle) -> Result<[string], Error>`、`io.read_limited(handle, limit)`、`io.copy_limited(reader, writer, limit)`；缓冲 `io.buffered_reader(handle, capacity = 65536)`/`io.buffered_writer(handle, capacity = 65536)`、`buffered_read`、`buffered_read_line`、`buffered_read_all`、`buffered_read_exact`、`buffered_write`、`buffered_write_text`、`buffered_write_line`、`buffered_flush`。
- **契约与错误**：字节流不自动转换换行或编码；`read(max_bytes)` 要求 `max_bytes > 0`，返回空 `Bytes` 表示 EOF（不是错误）；短读/短写允许发生，`write_all` 循环直到完成；`read_line` 无剩余数据返回 `none`，去掉结尾 `\n` 或 `\r\n`，其余 `\r` 保留，解码失败返回 `invalid_data`；`read_exact` 遇到提前 EOF 返回 `invalid_data`，`count` 为负返回 `invalid_input`；`read_limited`/`copy_limited` 负上限返回 `invalid_input`，达到上限即停止；`write_byte` 要求 `0..255`（否则 `invalid_input`）；错误映射为 `errors.Error`；缓冲写入必须显式 `buffered_flush`（或关闭时刷新）；标准流在 Windows 上由运行时设为二进制模式。关闭后的读写返回 `invalid_state`；重复 `close()` 当前也返回 `invalid_state`（调用方只关闭一次；见 6.6 节）。现有 `read_stdin_all`、`print`、`write_string` 保留为兼容入口。
- **依赖/来源/状态**：依赖核心、`bytes`、`errors` 与运行时流原语；对应 C `<stdio.h>`（调整）、Go `io`/`bufio`、Zig `std.Io`/`std.fs.File` 流接口（适配 0.17 的 `Io` 设计）、Rust `std::io`（`Read`/`Write`/`BufReader`/`BufWriter`）。**已实现**（`stdlib/platform/io/io.x`，显式句柄读写、精确/限量/逐字节读写、`BufferedReader`/`BufferedWriter`、标准流、行读取与复制；无接口式 `Reader`/`Writer` 抽象）。

#### `filesystem`

- **职责**：文件与目录的打开、读写、定位、元数据、遍历与管理。
- **关键类型**：`File { handle: integer }`、`FileInfo { size, is_file, is_directory, modified: Instant }`、`DirEntry { name, is_file, is_directory }`；打开参数为 `filesystem.open(path, read = true, write = false, append = false, create = false, truncate = false)` 的具名布尔组合；`Directory` 流式遍历句柄尚未提供。
- **代表 API**：
  - 文件句柄：`filesystem.open`、`file_read(file, max_bytes)`、`file_write(file, data) -> Result<integer, Error>`、`file_write_all`、`file_write_text`、`file_read_all`、`file_read_all_text`、`file_read_line(file) -> Result<Option<string>, Error>`、`file_size(file)`、`file_read_bytes(file, count)`、`file_seek_start(file, offset)`/`file_seek_end(file, offset)`/`file_seek(file, offset, whence = 0)`、`file_tell`、`file_rewind`、`file_eof`、`file_error`、`file_clear_error`、`file_ungetc(file, byte)`、`file_flush`、`file_close`、`file_is_closed`。
  - 便捷函数：`read_bytes`、`read_text`（严格 UTF-8）、`write_bytes`、`write_text`、`append_text`、`append_bytes`、`create_empty_file(path)`。
  - 目录/管理：`exists(path) -> boolean`、`metadata(path) -> Result<FileInfo, Error>`、`list_directory(path) -> Result<[DirEntry], Error>`、`create_directory`、`create_directories`、`remove_file`、`remove_directory`（只允许空目录）、`remove_all(target)`（递归删除，缺失目标视为成功）、`rename(old_path, new_path)`、`copy(source, destination)`（经读入内存再写出，非流式）、`walk(root) -> Result<[string], Error>`（递归列出所有后代路径并排序，不含 root 自身）、`is_empty_directory(path) -> Result<boolean, Error>`、`is_file(path) -> boolean`/`is_directory(path) -> boolean`（基于 `metadata` 的便捷谓词，错误返回 `false`）、`absolute_path(path) -> Result<string, Error>`（相对路径基于当前目录词法拼接并 `path.clean`）、`temporary_file()`/`temporary_directory()`（在系统临时目录用进程号+单调纳秒创建唯一文件/目录并返回路径，调用者负责清理）。
- **契约与错误**：路径为 UTF-8 文本（见 3.3 限制），运行时在 Windows 上转换为宽字符、在 POSIX 上交给系统；`open` 要求至少一种访问方式，`create` 需要 `write`/`append`/`truncate` 之一，非法组合返回 `invalid_input`；`exists` 是布尔便捷函数，权限等错误返回 `false`（不区分不存在与不可访问），需要错误分类时用 `metadata`。所有失败映射为 `errors.Error`（`not_found`、`permission_denied`、`already_exists` 等）；写入不是原子性的（无 `write_atomic`），`read_text`/`write_text` 不添加 BOM、不转换换行。句柄需显式 `file_close`（出错路径也需关闭）；关闭后再读写返回 `invalid_state`。`remove_all` 与 `walk` 对符号链接按平台目录遍历语义处理，不解析链接目标；`copy` 只对文件内容按字节复制。`temporary_file`/`temporary_directory` 使用时间戳命名，不保证并发进程间绝对唯一。
- **依赖/来源/状态**：依赖 `bytes`、`errors`、`io`、`os`、`path`、`time` 与运行时平台原语；对应 C `<stdio.h>`/`<stdlib.h>`（部分）、Go `os`/`io/fs`、Zig `std.fs`、Rust `std::fs`。**已实现**（`stdlib/platform/fs/filesystem.x`，文件/目录/元数据/改名/复制/递归删除与遍历/绝对路径/临时文件；句柄显式关闭）。

#### `path`

- **职责**：与文件系统无关的词法路径操作与平台路径规则。
- **关键类型**：无（路径为 `string`；当前平台由 `os.platform()` 决定）。
- **代表 API**：`path.separator() -> string`、`path.list_separator() -> string`、`path.is_windows_platform() -> boolean`；带 `_style` 后缀的函数接受显式 `windows: boolean` 以便跨平台测试：`separator_char`/`separator_string`/`is_separator(ch, windows)`、`join_style(parts, windows)`/`join(parts)`、`base_name`、`extension`、`file_stem`、`directory_name`、`clean`、`is_absolute`、`is_relative`、`has_root`（词法判断是否存在根/前缀）、`root_length`、`components`、`is_clean`、`split_list`/`join_list`、`relative_style(base, target, windows) -> Result<string, Error>`（基准为 `path.relative(base, target) -> Result<string, Error>`）、通配符匹配 `match(pattern, name)`/`match_style`（`*` 不跨分隔符、`**` 可跨目录、`?` 单个非分隔符标量）；`volume_name`/`volume_name_style`、`to_slash`/`from_slash`（含 `_style`）、`is_local`/`is_local_style`、`split(value)`/`split_style(value, windows) -> (string, string)`（Go `filepath.Split` 语义：目录前缀与文件名）。
- **契约与错误**：Windows 与 POSIX 规则都实现并可通过 `_style` 测试（分隔符、盘符、UNC、尾随分隔符、`.`/`..`、大小写比较规则）；纯词法 `clean`/`relative`/`match` 不访问磁盘，不解析符号链接；`relative` 对根不同的路径返回 `invalid_input` 错误；`path` 不做隐式 Unicode 规范化，也不提供需要访问当前目录的 `absolute`（由 `filesystem.absolute_path` 提供）。
- **依赖/来源/状态**：依赖核心、`errors`、`os`；对应 C 无标准路径库、Go `path`/`path/filepath`（合并）、Zig `std.fs.path`、Rust `std::path`（调整：当前不引入独立 OS 字符串类型）。**已实现**（`stdlib/platform/fs/path.x`，平台规则、显式 Windows/POSIX 风格函数、`relative` 与通配符匹配；不解析符号链接）。

#### `os`

- **职责**：进程级环境信息：参数、环境变量、工作目录、平台信息、退出。
- **关键类型**：`Platform { name, architecture, pointer_bits, endian, family }` 记录（由 `_runtime_os_platform_info` 提供）。
- **代表 API**：`os.program_name() -> string`、`os.arguments() -> [string]`（不含程序名，按传入顺序）、`os.environment(name) -> Option<string>`、`os.environment_present(name) -> boolean`、`os.environment_or(name, fallback) -> string`、`os.environment_equals(name, expected) -> boolean`、`os.set_environment(name, value) -> Result<unit, Error>`、`os.remove_environment(name) -> Result<unit, Error>`、`os.current_directory() -> Result<string, Error>`、`os.change_directory(path) -> Result<unit, Error>`、`os.home_directory() -> Option<string>`、`os.temporary_directory() -> Result<string, Error>`、`os.executable_path() -> Result<string, Error>`、`os.process_id() -> integer`、`os.platform() -> Platform`、`os.is_windows()`/`is_linux()`/`is_macos()`/`is_unix() -> boolean`、`os.available_parallelism() -> integer`、`os.exit(code: integer)`。
- **契约与错误**：环境变量不存在返回 `none`（区分空串与不存在），`environment_present` 判断存在性，`environment_or` 提供默认值；`set_environment`/`remove_environment`/`change_directory`/`executable_path` 失败返回 `errors.Error`；环境修改影响子进程；`exit` 立即终止且不刷新用户缓冲（先 flush/close）；参数与路径沿用字符串 UTF-8 限制。现有 `argument_integer`/`argument_string` 保持 1 起始的兼容行为并读取 `os.arguments()`；`exit_program` 映射到 `os.exit`。
- **依赖/来源/状态**：依赖核心、`errors`、运行时平台原语；对应 C `argv`/`getenv`/`exit`（`<stdlib.h>`，调整）、Go `os`、Zig `std.process`/`std.os`、Rust `std::env`/`std::process`（部分）。**已实现**（`stdlib/platform/os/os.x`，参数、环境查询/修改、目录、平台信息、系统谓词与退出）。

#### `process`

- **职责**：启动和管理子进程，不默认经过 shell。
- **关键类型**：`ProcessStatus` choice（`exited(code)`、`signaled(signal)`）、`ProcessOutput { status, stdout: Bytes, stderr: Bytes }`、`Command { program, arguments, working_directory, stdin }`；独立的 `Process` 句柄（`start`/`wait`/`kill`）尚未提供。
- **代表 API**：`process.run(program, arguments, stdin = bytes.new(), working_directory = "") -> Result<ProcessOutput, Error>`（同步运行并按参数数组传参，经管道收集 stdout/stderr 并等待）、`process.run_with_input(program, arguments, input, working_directory = "")`、`process.execute(command) -> Result<ProcessOutput, Error>`、`process.command(...)` 及 `command_arguments`/`command_stdin`/`command_stdin_text`/`command_working_directory` 生成器、`process.exit_code(output) -> Option<integer>`、`process.signal(output) -> Option<integer>`、`process.succeeded(output)`、`process.status_name(status)`、`process.stdout_text`/`stderr_text(output) -> Result<string, Error>`、`process.which(program) -> Option<string>`/`which_in(program, search_path)`、`process.shell(command) -> Result<integer, Error>`（显式经系统 shell，有注入风险）。
- **契约与错误**：`arguments` 按数组传递，不拼接 shell 命令；需要 shell 时显式 `process.shell`；启动失败（找不到程序、权限）返回错误；非零退出码以 `ProcessStatus` 返回而不是库错误；Unix 信号终止规范化为 `signaled`/非零状态；`run` 支持 PATH 查找与自定义 `working_directory`（空串表示继承）；stdout/stderr 收集到内存、无流式上限参数（大输出会占用内存）；同步 API 无句柄泄漏，无 `spawn`/`kill`/超时参数（未来扩展）。
- **依赖/来源/状态**：依赖 `bytes`、`errors` 与运行时进程原语（Windows `CreateProcessW`，POSIX `fork`/`execvp`）；对应 C `system`（调整：默认无 shell）、Go `os/exec`、Zig `std.process`、Rust `std::process`。**已实现**（`stdlib/platform/process/process.x`，`process.run`/`execute`/`shell`/`which` 与状态/文本辅助；伴随模块 `stdlib/platform/process/pty.x` 提供 POSIX `openpty` 与 Windows ConPTY 伪终端会话、`PtyProcess` 的 spawn/wait/kill/destroy 以及 `pty.read`/`pty.write`/`pty.resize`/`pty.close` 辅助；通用异步进程句柄与流式管道为后续演进）。

#### `time`

- **职责**：时长、单调时间、UTC/本地民用时间与 ISO 8601 格式化解析。
- **关键类型**：`Duration { nanoseconds: integer }`、`Instant { nanoseconds: integer }`、`DateTime { year, month, day, hour, minute, second, nanosecond, offset_seconds }`；不含 IANA tzdata/夏令时历史规则。
- **代表 API**：`time.nanoseconds/milliseconds/seconds/minutes/hours(count) -> Duration`、`duration_nanoseconds`、`duration_string(duration) -> string`（Go 风格时长文本）、`duration_seconds -> float`、`duration_total_seconds -> integer`、`duration_total_milliseconds`、`duration_microseconds`、`duration_total_minutes`/`duration_total_hours`、`duration_round(duration, unit)`/`duration_truncate(duration, unit)`；单位常量 `TIME_NS_PER_US/MS/S/MIN/HOUR/DAY/WEEK`、`TIME_US_PER_MS/S/MIN/HOUR/DAY/WEEK`、`TIME_MS_PER_S/MIN/HOUR/DAY/WEEK`、`TIME_S_PER_MIN/HOUR/DAY/WEEK`、`TIME_SECONDS_PER_DAY`、`TIME_EPOCH_YEAR`；`duration_add`/`sub`/`negate`/`abs`/`compare`/`is_zero`/`is_negative`；`time.monotonic() -> Instant`、`instant_from_unix_nanoseconds`、`since(start) -> Duration`、`instant_add`/`instant_sub`/`instant_difference`/`instant_compare`、`monotonic_seconds() -> float`（兼容 `clock_seconds`）、`sleep(duration)`；日历 `is_leap_year`、`days_in_month`、`valid_date`、`valid_time`、`date_valid(dt)`、`days_from_civil`、`from_unix_seconds(seconds, nanosecond = 0, offset_seconds = 0) -> Result<DateTime, Error>`、`time.date(year, month, day, hour = 0, minute = 0, second = 0, nanosecond = 0, offset_seconds = 0) -> Result<DateTime, Error>`、`time.unix_milliseconds()`/`unix_microseconds()`、`time.until(target) -> Duration`；月份常量 `TIME_MONTH_JANUARY..DECEMBER`（1..12）与星期常量 `TIME_WEEKDAY_SUNDAY..SATURDAY`（0..6，与 `weekday` 一致）、`parse_duration(text) -> Result<Duration, Error>`（Go 风格 `ns`/`us`/`ms`/`s`/`m`/`h` 组合、小数与溢出检查、不接受 `µs`）、`now_utc() -> DateTime`、`now_local() -> Result<DateTime, Error>`（读取系统本地 UTC 偏移，不加载 tzdata，不处理夏令时规则）、`to_unix_seconds(dt) -> Result<integer, Error>`、`datetime_to_unix_nanoseconds`、`datetime_to_unix_milliseconds`/`datetime_to_unix_microseconds`（均返回 `Result<integer, Error>`）、`datetime_subtract(a, b) -> Result<Duration, Error>`、`datetime_equal`/`datetime_before`/`datetime_after`、`datetime_compare`、`datetime_add_duration(dt, duration)`、`datetime_add_days(dt, days)`、`datetime_to_offset(dt, offset_seconds)`、`weekday`/`weekday_name`/`day_of_year`、`format_date`/`format_clock`；ISO 8601 `to_iso8601(dt) -> string`（`YYYY-MM-DDTHH:MM:SS`，纳秒非零时附 `.` + 9 位小数，偏移为 `Z` 或 `±HH:MM`，偏移有非零秒时附 `±HH:MM:SS`；无效日期/时间触发运行时错误）、`parse_iso8601(text) -> Result<DateTime, Error>`（要求完整的 `YYYY-MM-DDTHH:MM:SS`，可选最多 9 位小数秒，且必须带时区 `Z`/`z` 或 `±HH:MM`，拒绝缺少时区或尾随字符；无效日历日期/时钟/偏移返回 `out_of_range`，格式错误返回 `invalid_input`）。
- **契约与错误**：`Instant` 不受系统时间调整影响；`Duration` 运算溢出触发运行时错误（无 checked 辅助）；`DateTime` 默认 UTC，本地时间依赖系统时区并通过 Result 返回失败；`from_unix_seconds`/`to_unix_seconds`/`datetime_*` 在无效日期或溢出时返回错误（`invalid_input`/`out_of_range`）；ISO 8601 解析严格按上述子集且不依赖区域设置；闰秒不表示在时间尺度中（按 POSIX 秒计，无闰秒表）。`sleep(duration)` 要求非负时长（负值触发运行时错误）。IANA 时区数据库不在核心（`now_local` 仅用系统当前偏移）。
- **依赖/来源/状态**：依赖核心、`errors`、`format` 与运行时时钟原语；现有 `clock_seconds` 映射到 `time.monotonic_seconds()`；对应 C `<time.h>`（调整）、Go `time`/`time/tzdata`（tzdata 延后）、Zig `std.time`/`std.tz`（本地时区扩展）、Rust `std::time`（Rust 核心无民用日历/时区，X 补足文档化子集）。**已实现**（`stdlib/platform/time/time.x`，`Duration`/`Instant`/`DateTime`、单调与墙上时钟、本地偏移、日历运算与 ISO 8601；不含 IANA tzdata 与夏令时历史规则）。

#### `command_line`

- **职责**：轻量、声明式的命令行选项解析；不依赖闭包。
- **关键类型**：`OptionSpec { name, short_name, takes_value, repeatable, help, default_value }`、`ParsedOption { name, value, provided }`、`ParsedCommandLine { options, positionals }`、`ParseCursor`。
- **代表 API**：`command_line.spec(...) -> OptionSpec`、`command_line.parse(arguments, specs) -> Result<ParsedCommandLine, Error>`、`command_line.usage(program_name, specs) -> string`；支持 `--name`、`--name value`、`--name=value`、`-n`、`-n value`、`-n=value`、组合短选项与 `--` 结束选项；查询 `has`、`count`、`value -> Option<string>`、`value_or`、`values -> [string]`、`option`、`positional_count`/`positional(index) -> Option<string>`/`positional_or`、`require_value(parsed, name) -> Result<string, Error>`、`integer(parsed, name, fallback)`、`integer_result`、`spec_names`、`all_provided`、`option_pairs`。
- **契约与错误**：不进行 shell 展开或环境变量替换；未知选项、缺少值、重复非可重复选项、非法选项名返回 `invalid_input`；未提供但声明默认值的选项 `provided = false` 并返回默认值；选项名须满足非空、合法起始/续字符规则；帮助生成不写 stdout（由调用者输出）；复杂子命令/配置文件不进入核心。
- **依赖/来源/状态**：依赖核心、`errors`（并调用 `parse`/其他核心模块原语）；对应 C `argv` 与无标准 getopt、Go `flag`、Zig `std.process` 参数辅助、Rust `std::env::args`（无标准解析器）。**已实现**（`stdlib/platform/os/command_line.x`，声明式选项、长短名与组合、值/重复标志、`--`、查询/整数转换与用法生成）。

#### `logging`

- **职责**：轻量日志记录，输出到显式 Writer 句柄，不隐藏全局状态。
- **关键类型**：`LogLevel` choice（`debug`、`info`、`warning`、`error`）、`Logger { writer: integer, level: LogLevel, prefix: string, timestamps: boolean }`、`LogField { name, value }`。
- **代表 API**：`logging.new_logger(writer, level = LogLevel.info, prefix = "", timestamps = false)`、`logging.stderr_logger(...)`、`logging.enabled(logger, level) -> boolean`、`logging.format_message(logger, level, message, fields = []) -> Result<string, Error>`、`logging.log/debug/info/warning/error(logger, message, fields = []) -> Result<unit, Error>`；派生与字段辅助 `with_level`/`with_prefix`/`with_timestamps`/`with_writer`、`field(name, value)`/`field_integer`/`field_boolean`、`level_parse(text) -> Result<LogLevel, Error>`、`is_debug_enabled`/`is_info_enabled`/`is_warning_enabled`/`is_error_enabled`、`level_name`/`level_code`。
- **契约与错误**：日志写入失败通过 `Result` 返回给调用者，不静默吞错；格式为 `[level]` + 可选前缀 + 消息 + `name=value` 字段（必要时按 logfmt 规则加引号转义），可选 UTC ISO 8601 时间戳；非法字段名返回 `invalid_input`；格式化不依赖区域设置；不自动包含敏感数据；logger 是值记录（构造时复制字段），Writer 句柄由调用方管理；无全局默认 logger/可变级别（避免隐藏全局状态）；不模仿 Go `log/slog` 的全套 handler/context 生态，不含 syslog/异步 handler。
- **依赖/来源/状态**：依赖核心、`errors`、`io`、`time`（时间戳）；对应 C 无标准日志、Go `log`/`log/slog`、Zig `std.log`、Rust 无标准库日志（外部 crate）。**已实现**（`stdlib/platform/os/logging.x`，显式 Writer 的 logfmt 风格输出、级别过滤与可选 UTC 时间戳；不含 syslog）。

### 7.3 扩展层（`stdlib/ext/`，设计基线 9 个模块；当前 311 个）

扩展层模块位于 `stdlib/ext/`，不进入基础/平台模块的依赖图；以下给出范围契约。截至 2026-12-20，9 个设计基线扩展模块（`sync`、`thread`、`channel`、`signal`、`network`、`http`、`crypto`、`compression`、`xml`）均已在当前语言能力与运行时原语上实现可用子集，约束见各模块状态行；语言已具备闭包/异常/并发任务（OS 线程、可重入全局锁、跨线程 GC 根扫描、无缓冲 `Channel<T>` 与 `wait for any`）以及 `threadx` 的 spawn/join/detach；CPU 级并行、任务取消与抢占式调度仍不在当前范围内；ECH 握手、TLS 1.3 客户端证书认证、HTTP/2、HTTP/1.1 客户端 keep-alive 连接复用与 Windows ConPTY 已在第二轮实现受限子集，具体限制见各模块契约。

#### `sync`

- **职责**：线程同步与原子操作原语，由真实 OS 同步对象封装。
- **关键类型**：`MemoryOrder` choice（`relaxed`、`consume`、`acquire`、`release`、`acquire_release`、`sequential`）、`SyncMutex { handle }`、`SyncRwLock { handle }`、`SyncAtomicInteger { handle }`、`SyncAtomicBoolean { handle }`、`SyncWaitGroup { handle }`、`SyncOnce { handle }`、`SyncCompareExchange { swapped, actual }`、`SyncBoolCompareExchange { swapped, actual }`。目标设计中的 `Mutex<T>`/`MutexGuard<T>`/`RwLock<T>` 泛型守卫对象未采用，当前 API 使用显式 handle 与 `Result`。
- **代表 API**：`sync.mutex()`、`sync.mutex_lock/try_lock/unlock(mutex) -> Result<..., Error>`、`sync.rwlock()`、`sync.rwlock_read_lock/write_lock/try_read_lock/try_write_lock/read_unlock/write_unlock`、`sync.atomic_integer(initial = 0)` 与 `_load/_store/_add/_swap/_compare_exchange`（另有 `_or/_and/_xor`、`_add_i32`、`_compare_exchange_weak` 转发到强版本）、`sync.atomic_boolean(initial = false)` 与 `_load/_store/_swap/_compare_exchange`、`sync.wait_group()` 与 `wait_group_add/done/wait`、`sync.once()` 与 `once_begin/once_finish`、各对象 `sync.mutex_destroy`/`rwlock_destroy`/`atomic_integer_destroy`/`atomic_boolean_destroy`/`wait_group_destroy`/`once_destroy`、`sync.order_code(order) -> integer`；操作失败返回 `Result<..., Error>`（无效/已销毁句柄映射为 `invalid_state` 类别，`wait_group_add` 非正增量与非法内存序映射为 `invalid_input` 类别，计数溢出为 `unsupported` 类别，系统调用失败映射 errno）。
- **契约与错误**：运行时以可重入全局锁（GIL）与跨线程 GC 根扫描保障对象发布；阻塞的 `mutex_lock`/`rwlock_*_lock`/`wait_group_wait`/`once_begin` 在需要等待时先释放 GIL 再阻塞并在获得后重新获取，因此 `concurrently` 任务可推进；`try_lock`/`try_*_lock` 不阻塞并返回是否获得锁。原子操作由 Win32 `Interlocked*`/POSIX `__atomic_*` 实现，`add`/`or`/`and`/`xor` 返回操作**之后**的新值，`swap` 返回旧值；`compare_exchange` 成功时 `swapped = true` 且 `actual` 为写入后的值（`desired`），失败时 `swapped = false` 且 `actual` 为当前实际值；`compare_exchange_weak` 当前等价于强版本；`add_i32` 等价于 `add`（非 32 位截断）；`atomic_integer_or`/`and`/`xor` 由 X 源码以 `load` + `swap` 组合实现，不是单条原子 RMW（多线程并发位运算不保证线性化，仅单写者或外部互斥下可靠）。`MemoryOrder` 被校验但所有操作统一按顺序一致（sequential consistency）实现（`consume` 按 `acquire` 编码），这是合法但更强的语义。`wait_group_add` 要求正增量（否则 `invalid_input`），`wait_group_done` 在计数已为 0 时返回 `invalid_state`；`WaitGroup` 内部使用条件变量。`Once` 使用显式 `once_begin() -> Result<boolean, Error>`（返回 true 表示本次调用者拥有首次执行权；其他调用者自旋等待）与 `once_finish()` 协议，无闭包包装。所有同步对象使用后必须调用对应 `destroy`；销毁后再使用返回 `invalid_state`，`destroy` 二次调用返回 `invalid_state` 错误（不是幂等成功）。对象句柄表固定容量（512 项），耗尽时创建触发运行时错误（`too many synchronization objects`）。无独立条件变量对象；不承诺与 Go/Rust/Zig 全部同步类型一一对应，不提供死锁/竞态检测。
- **依赖/来源/状态**：依赖核心、`errors`、运行时同步原语（Windows 临界区/SRWLOCK/条件变量/Interlocked，POSIX pthread/条件变量/原子内建）；对应 C `<threads.h>`/`<stdatomic.h>`、Go `sync`/`sync/atomic`、Zig `std.Thread`/`std.atomic`、Rust `std::sync`/`sync::atomic`。**已实现**（`stdlib/platform/sync/sync.x`，互斥、读写锁、原子整数/布尔、WaitGroup、Once 与 destroy；真实 OS 原语，内存序统一顺序一致，无独立条件变量与泛型守卫）。

#### `thread`

- **职责**：执行线程的调度与查询原语；语言级并发由 `concurrently`/`Channel<T>` 提供。
- **关键类型**：无（线程句柄 `Thread`/`JoinHandle` 不在当前范围）。
- **代表 API**：`thread.current_id() -> integer`、`thread.yield()`（协作让出，短暂释放运行时锁再重新获取）、`thread.available_parallelism() -> integer`、`thread.sleep(duration: Duration)`（委托 `time.sleep`）。
- **契约与错误**：语言级并发任务由 OS 线程支撑、在函数返回时汇合；`thread` 模块本身不创建线程、不暴露 `spawn`/`join` 句柄或线程内未捕获异常传播 API；`sleep` 要求非负时长（与 `time.sleep` 相同，负值运行时错误）；不承诺 Go 式轻量 goroutine 或抢占式调度；基础/平台模块不假设并行。
- **依赖/来源/状态**：依赖 `time` 与运行时线程原语；对应 C `<threads.h>`、Go `go`/goroutine（调整）、Zig `std.Thread`、Rust `std::thread`。**已实现**（`stdlib/platform/sync/thread.x` 提供当前线程 ID、让出、可用并行度与休眠；`stdlib/platform/sync/threadx.x` 提供线程句柄 spawn/join/detach、park/unpark 等运行时线程封装）。

#### `channel`

- **职责**：类型化缓冲消息通道扩展，与语言 `Channel<T>` 的 `send`/`receive` 对齐。
- **关键类型**：`Channel<T>`（语言内建无缓冲通道与 `stdlib/platform/sync/channel.x` 提供的广义 `Channel<T>` 记录共存，语言级 `.send`/`.receive`/`wait for any` 仍为内建）、`ChannelReceive<T>` choice（`channel_message(value)`、`channel_empty`、`channel_closed`）。
- **代表 API**：`channel.buffered(capacity) -> Result<Channel<T>, Error>`（容量必须为正）、`length`、`capacity`、`is_closed`、`is_empty`、`close(mutable channel)`、`clear(mutable channel)`、`compact`；收发 `try_send(channel, value) -> Result<unit, Error>`（满返回 `would_block`，关闭返回 `invalid_state`）、`send(channel, value) -> Result<unit, Error>`（满时循环让出运行时锁等待空间，关闭时返回 `invalid_state`）、`try_receive(channel) -> ChannelReceive<T>`、`receive(channel) -> ChannelReceive<T>`（空时轮询让出等待；关闭且空返回 `channel_closed`）。无 `select`/超时（`wait for any` 仅适用于语言级 `Channel<T>`）。
- **契约与错误**：语言级无缓冲通道的同步交接与阻塞契约遵循语言规范；库模块提供带容量/关闭状态的缓冲通道，阻塞通过让出运行时锁的轮询循环协作推进（由 `concurrently` 任务共同推进，不是 OS 条件变量阻塞），因此可能出现忙轮询开销；关闭后再发送返回 `invalid_state`，关闭且缓冲区已排空时 `receive` 返回 `channel_closed`（关闭前已缓冲的消息仍可被接收）；`close`/`clear`/`compact` 不返回错误；`capacity <= 0` 返回 `invalid_input`。
- **依赖/来源/状态**：依赖核心、`errors` 与语言 `Channel<T>`/运行时让出原语；对应 C 无标准通道、Go channel、Zig 无标准库通道（用同步原语）、Rust `std::sync::mpsc`。**已实现**（语言内建无缓冲 `Channel<T>`/`.send`/`.receive`/`wait for any` 已存在；`stdlib/platform/sync/channel.x` 提供泛型缓冲通道、关闭/清空/长度/容量与阻塞/非阻塞收发，阻塞等待为让出锁的轮询循环）。

#### `network`

- **职责**：TCP/UDP 套接字、地址表示与 DNS 解析基础。
- **关键类型**：`IpFamily` choice（`ipv4`、`ipv6`）、`IpAddress { text, family }`、`SocketAddress { ip, port }`、`TcpStream { handle }`、`TcpListener { handle, address }`、`UdpSocket { handle, address }`、`AcceptedConnection { stream, peer }`、`ReceivedDatagram { data, sender }`。
- **代表 API**：地址 `parse_ip(text) -> Result<IpAddress, Error>`、`ip_text`、`ip_family`、`ip(text, family)`、`socket_address(ip, port) -> Result<SocketAddress, Error>`、`address_text`、`ip_equal`/`socket_equal`、`ip_is_loopback`/`ip_is_unspecified`、`join_host_port(host, port)`、`resolve(host, port) -> Result<[SocketAddress], Error>`；TCP `tcp_connect(address)`、`tcp_listen(address, backlog = 128)`、`listener_address`、`tcp_accept(listener) -> Result<AcceptedConnection, Error>`、`stream_read(stream, max_bytes = 65536)`（EOF 返回空 `Bytes`）、`stream_write`、`stream_write_all`、`stream_write_text`、`stream_set_timeout(stream, milliseconds)`、`stream_shutdown_write`、`stream_close`、`listener_set_timeout`、`listener_close`；UDP `udp_bind(address)`、`udp_local_address`、`udp_send_to(socket, address, data)`、`udp_receive_from(socket, max_bytes = 65535)`、`udp_set_timeout`、`udp_close`。
- **契约与错误**：套接字默认阻塞，可用超时限定收发（超时映射为 `would_block` 类错误）；关闭后再关闭/操作返回 `invalid_state`；Windows 使用 Winsock，POSIX 使用 BSD 套接字；地址解析拒绝非法 IPv4/IPv6 文本并返回 `invalid_input`；`resolve` 按系统顺序返回全部地址；不包含 TLS 与异步/非阻塞多路复用；`TcpStream` 以显式 handle 函数表达（未实现 `io` 的 `Reader`/`Writer` 接口）。
- **依赖/来源/状态**：依赖核心、`bytes`、`errors` 与运行时套接字平台原语；对应 C 无标准套接字、Go `net`/`net/netip`、Zig `std.net`/`std.Uri`（URI 解析在 `http`）、Rust `std::net`。**已实现**（`stdlib/platform/net/network.x`，IPv4/IPv6 解析与文本化、DNS 解析、TCP 连接/监听/接受/读写/超时/半关闭、UDP 绑定/收发；不包含 TLS）。

#### `http`

- **职责**：HTTP/1.1 客户端与服务端的最小通用抽象，构建在 `network` 之上。
- **关键类型**：`Url { scheme, host, port, path, query, fragment }`、`HttpHeader { name, value }`、`HttpHeaders { items }`、`HttpRequest { method, url, headers, body }`、`HttpResponse { status_code, reason, headers, body }`、`HostPort { host, port }`、`HttpFraming { kind, length }`、`QueryValues`（多值查询映射类型）。
- **代表 API**：`http.parse_url(text) -> Result<Url, Error>`、`default_port`、`url_port`、`url_to_string`、`url_host_header`、`url_request_target`、`format_host`；头操作 `headers()`、`headers_clone`、`headers_remove`、`headers_add/set/has/get/get_all/count`（名称大小写不敏感，保留原值，拒绝 CRLF 注入，序列化拒绝 `Transfer-Encoding` 只发 `Content-Length`）；方法常量 `METHOD_GET/HEAD/POST/PUT/PATCH/DELETE/CONNECT/OPTIONS/TRACE` 与 62 个状态码常量 `STATUS_*`（如 `STATUS_OK = 200`）；消息 `parse_request(data)`/`parse_response(data)`（完整消息并解码 chunked，拒绝同时带 `Transfer-Encoding` 与 `Content-Length` 或未知传输编码）、`serialize_request`/`serialize_response`、`read_until_header_end`、`read_request_from_stream`/`read_response_from_stream`、`read_request`/`read_response`、`write_request`/`write_response`、`send_on_stream`；高层客户端 `http.request(request, timeout_ms = 30000)`、`http.get(url_text, timeout_ms = 30000)`、`http.post(url_text, body, timeout_ms = 30000)`（逐个尝试解析地址并显式关闭）；URL 编码辅助 `percent_encode`/`percent_decode`、`path_escape`/`query_escape`/`query_unescape`、`join_path`、`query_parse`/`query_get`/`query_get_all`/`query_has`/`query_add`/`query_set`/`query_remove`/`query_encode`；`reason_phrase(code)`。
- **契约与错误**：HTTP/1.1 子集（方法、头、`Content-Length`/chunked 解码、流式读写）；`http.x` 提供 URL 解析与编码、请求/响应解析与序列化、头校验以及显式 `tcp_accept` → `http.read_request` → `http.write_response` 服务端循环；`nethttp` 在高一层的 Request/Response/Handler/Client/Transport/Server 模型上提供并发服务端（每连接独立线程）、TLS 服务端、流式响应读取（定长/chunked/EOF）与 SSE 读取器、Hijack、idle 连接关闭注册、Cookie/重定向与 multipart；`tls` 实现 TLS 1.3 客户端/服务端、系统根证书池（Windows 证书存储/POSIX bundle）、RSA-PSS 与 ECDSA P-256/P-384/P-521 验签和签名。HTTP/2 实现了受限子集：h2c prior knowledge 与 TLS ALPN `h2` 客户端/最小服务端、完整 HPACK 静态表/动态表解码与 Huffman 解码、HEADERS/CONTINUATION/DATA/SETTINGS/PING/WINDOW_UPDATE/RST_STREAM/GOAWAY 帧、顺序流多请求与 gzip 解压；限制为 h2 连接不池化/不复用多路（每请求后关闭）、请求体受初始 65535 字节连接流控窗口限制、无服务端 push/优先级调度、HPACK 发送端不使用 Huffman/动态表、显式启用 h2c 的服务端关闭非 preface 明文连接。HTTP/1.1 客户端实现按 key 的 idle 连接池（max idle/单主机上限/idle 超时、stale 重试、chunked/trailers/HEAD/1xx/204/304 分帧、`Connection` token、`httptrace` 复用统计），HTTP/1 服务端仍一次请求后关闭连接，完整 HTTP/1.1 管线化不支持。`tls` 实现 TLS 1.3 ECH 握手（RFC 9849 ECHConfigList 解析、HPKE 封装/试解密、accept_confirmation 与 retry_configs）及客户端证书认证（request/require/verify 模式）；0-RTT 恢复等细节仍不支持。错误映射为 `errors.Error`（协议错误 `invalid_data`/`invalid_input`，连接/超时按 errno/平台映射）；流式接口有头部/主体大小上限参数。
- **依赖/来源/状态**：依赖核心、`bytes`、`errors`、`network`、`strings` 与 URL/查询辅助；对应 C 无标准 HTTP、Go `net/http`（大幅缩小范围）、Zig `std.http`（缩小范围）、Rust 无标准库 HTTP。**已实现**（`stdlib/ext/http/http.x` 提供 URL 解析与编码、请求/响应解析与序列化、头校验、chunked 解码、流式/高层客户端与显式服务端循环；`stdlib/ext/http/nethttp.x`、`httputil.x`、`httptest.x`、`nethttptest.x`、`tls.x`、`websocket.x` 等进一步提供并发/TLS 服务端、流式/SSE、反向代理/改写、测试服务器、HTTP/2 受限子集、HTTP/1.1 客户端 keep-alive 连接池、TLS 1.3/ECH/客户端证书认证与 WebSocket RFC 6455；仍未实现完整路由/模板、HTTP/1 服务端 keep-alive、HTTP/2 多路复用与 HTTP/2 push）。

#### `crypto`

- **职责**：有限的通用密码学基础原语：安全随机、密码学散列、HMAC、密钥派生与常量时间比较。
- **关键类型**：无流式散列状态类型（全部为一次性函数，输入 `Bytes` 输出 `Bytes`）。
- **代表 API**：`crypto.random_bytes(count) -> Result<Bytes, Error>`（OS 随机源：Windows `BCryptGenRandom`，POSIX `/dev/urandom`，`count < 0` 返回 `invalid_input`）、`crypto.sha256(data) -> Bytes`、`sha512`、`sha224`、`sha384`、`sha512_224`、`sha512_256`（FIPS 180-4）、`crypto.sha3_224`/`sha3_256`/`sha3_384`/`sha3_512`（FIPS 202，自包含 Keccak-f[1600] 实现）、`crypto.sha1(data)` 与 `crypto.md5(data)`（仅为兼容遗留协议提供，不用于安全用途）、`crypto.hmac_sha256(key, message) -> Bytes`（RFC 2104，另提供 `hmac_sha1`/`hmac_sha384`/`hmac_sha512`/`hmac_md5`）、`crypto.hkdf_extract(salt, input_key)`/`hkdf_expand(prk, info, length)`/`hkdf(salt, input_key, info, length) -> Result<Bytes, Error>`（RFC 5869）、`crypto.pbkdf2_hmac_sha256(password, salt, iterations, length) -> Result<Bytes, Error>`（RFC 2898）、`crypto.constant_time_equal(a, b) -> boolean`、`crypto.constant_time_byte_equal`/`constant_time_integer_equal`/`constant_time_less_or_equal`/`constant_time_select`/`constant_time_copy`、`crypto.xor_bytes(a, b) -> Result<Bytes, Error>`；辅助 `crypto.concat(a, b)`、`truncate_bytes(data, length)`。
- **契约与错误**：标准参数（填充、截断、编码）用标准测试向量验证；随机源失败返回错误，不退化为固定种子；`hmac_*` 支持任意长度密钥（超过块大小先哈希）；`constant_time_equal` 长度不同直接 `false`，等长逐字节累积差异；`hkdf_expand`/`pbkdf2` 的非法迭代次数/长度/超限输出返回 `invalid_input`/`out_of_range`；自包含 FIPS/RFC 实现，不引入第三方库；不以标准库名义提供未经评审的自创算法；`crypto.x` 本模块不含 AEAD、签名、TLS、X.509 证书与密钥管理（这些能力由同目录专用模块提供，SHA-3 尺寸/块大小常量见 `crypto.SHA3_*`）。
- **依赖/来源/状态**：依赖核心、`bytes`、`errors`、`math` 与运行时系统随机源；对应 C 无标准密码学、Go `crypto/*`（范围大幅缩小）、Zig `std.crypto`（范围缩小）、Rust 无标准库密码学。**已实现**（`stdlib/ext/crypto/crypto.x` 提供安全随机、SHA-3、SHA-1/SHA-2 族、MD5、HMAC、HKDF、PBKDF2-HMAC-SHA256、常量时间比较/选择与 XOR；同目录 `aes.x`/`des.x`/`chacha.x`/`rc4.x`/`rsa.x`/`ecdsa.x`/`ed25519.x`/`x25519.x`/`mlkem.x`/`mldsa.x`/`hpke.x` 及 `stdlib/ext/tls/` 的 X.509/PKIX/TLS 1.3/ECH/QUIC 模块进一步提供受限算法与协议实现，其中 `ecdsa` 到 `ecdh` 的密钥转换覆盖 P-256/P-384/P-521 全部曲线，零第三方依赖）。

#### `compression`

- **职责**：通用无损压缩格式的编码与解码（DEFLATE/zlib/gzip）。
- **关键类型**：无对外公开类型（以 `Bytes` 输入输出；内部 `BitReader`/`BitWriter`/`HuffmanTable` 为模块实现细节）。
- **代表 API**：`compression.deflate(data, level = 6) -> Result<Bytes, Error>`、`compression.inflate(data, max_output = 67108864) -> Result<Bytes, Error>`；`compression.zlib_compress(data, level = 6)`/`zlib_decompress(data, max_output = 67108864)`；`compression.gzip_compress(data, level = 6)`/`gzip_decompress(data, max_output = 67108864)`。
- **契约与错误**：DEFLATE（RFC 1951）解压支持 stored、fixed Huffman、dynamic Huffman；压缩 level 0 输出 stored 块，level 1..9 使用 LZ77 匹配 + 固定 Huffman 编码（贪心匹配，不生成 dynamic Huffman 流）；`level` 不在 0..9 或非法参数返回 `invalid_input`；zlib（RFC 1950）校验头与 Adler-32，gzip（RFC 1952）解析并跳过 FEXTRA/FNAME/FCOMMENT/FHCRC 可选头并校验 CRC-32 与 ISIZE；损坏/截断输入返回 `invalid_data`，超过 `max_output` 返回 `out_of_range`；实现完全自包含 X 源码（不依赖第三方压缩库），不作为加密或完整性认证；不含 bzip2/lzw 与流式压缩 API。
- **依赖/来源/状态**：依赖核心、`bytes`、`errors`、`hash`（Adler-32/CRC-32 与校验和）；对应 C 无标准压缩、Go `compress/flate`/`gzip`/`zlib`/`bzip2`/`lzw`（核心先覆盖 gzip/zlib/deflate，其余延后）、Zig `std.compress`、Rust 无标准库压缩。**已实现**（`stdlib/ext/compression/compression.x`，自包含 DEFLATE/zlib/gzip 解压（stored/fixed/dynamic Huffman）与压缩（stored 与 LZ77/固定 Huffman 编码）、输出上限与校验；不含 bzip2/lzw）。

#### `xml`

- **职责**：可选、受限的 XML 1.0 读取与写入；不作为核心序列化格式。
- **关键类型**：`XmlNode` choice（`xml_element(element)`、`xml_text(text)`、`xml_cdata(text)`、`xml_comment(text)`）、`XmlAttribute { name, value }`、`XmlElement { name, attributes, children }`、`XmlDocument { root }`、`XmlParseState`。
- **代表 API**：`xml.parse(text) -> Result<XmlDocument, Error>`、`xml.stringify(document) -> string`、`xml_escape_text`/`xml_escape_attribute`；查询辅助 `xml.attribute(element, name) -> Option<string>`、`child_elements`、`child(element, name)`、`text_content`。
- **契约与错误**：受限 XML 1.0：支持元素、属性、文本、CDATA、注释、处理指令、预定义实体与数字字符引用；拒绝 DTD/实体声明与外部实体（`<!DOCTYPE`/`<!ENTITY` 等，防 XXE）、重复属性、非法字符与嵌套超过 256 层；输入换行归一化为 LF；畸形或越界返回 `invalid_data` 并带位置信息；命名空间前缀按普通名称保留，不做命名空间解析/校验；不支持 XSLT、Schema 验证。
- **依赖/来源/状态**：依赖核心、`errors`、`strings`、`unicode`；对应 C 无标准 XML、Go `encoding/xml`（范围缩小）、Zig 无顶层标准 XML、Rust 无标准库 XML。**已实现**（`stdlib/core/data/xml.x`，受限 XML 1.0 解析与序列化、CDATA/注释/字符引用、禁用 DTD 与外部实体、深度受限；不含命名空间解析）。

#### `signal`

- **职责**：可选的操作系统信号处理接口（轮询/标志模型）。
- **关键类型**：`Signal` choice（`interrupt`、`terminate`、`abort_process`、`floating_point_error`、`illegal_instruction`、`segmentation_violation`）。
- **代表 API**：`signal.watch(sig) -> Result<unit, Error>`（安装捕获处理并记录待处理原子标志）、`signal.raise(sig) -> Result<unit, Error>`、`signal.pending(sig) -> Result<boolean, Error>`（读取待处理标志）、`signal.take(sig) -> Result<boolean, Error>`（读取并清除）、`signal.ignore(sig)`、`signal.default(sig)`、`signal.code(sig) -> integer`。
- **契约与错误**：信号处理函数只设置原子标志，异步安全，不在异步信号上下文直接调用 X 函数值；默认不改变信号行为，需显式 `watch`/`ignore`/`default`；`concurrently` 任务或主线程通过 `pending`/`take` 轮询同一标志；无回调处理器（`signal.on(sig, handler)` 为目标设计，当前不支持）与通道通知；`raise`/`watch`/`pending` 等的平台失败映射为错误；核心不提供信号处理，作为扩展可选。
- **依赖/来源/状态**：依赖核心、`errors` 与运行时信号标志原语；对应 C `<signal.h>`、Go `os/signal`、Zig `std.posix` 信号 API、Rust 无标准库信号（外部 crate）。**已实现**（`stdlib/platform/process/signal.x`，信号安装/忽略/恢复默认与轮询待处理标志；无回调/通道通知）。

### 7.4 非目标

以下能力明确不在 X 核心标准库的目标内，避免范围无限扩张；需要时作为独立项目或扩展包设计，且不得伪装成核心模块：

- **反射、运行时类型信息、编译期元编程、宏系统**：对应 Go `reflect`/`go/*`、Zig `comptime`/`meta`、Rust 无反射但外部宏；X 语言设计以显式类型为主，核心不提供任意反射或编译期代码执行。
- **领域协议与数据格式大全**：Go 的 `database/sql`、`html`/`html/template`、`text/template`、`image/*`、`mime/*`、`net/mail`/`net/smtp`/`net/rpc`、`archive/*`、`debug/*`、`expvar`、`embed`、`plugin`、`index/suffixarray`、`unique`/`weak` 等；Zig 的 `std.Build`、PDB/DWARF/ELF/COFF/Mach-O 解析、`std.valgrind`；Rust 的无标准库领域能力不适用。X 只覆盖通用基础能力与明确列出的便携扩展。
- **加密协议栈与 PKI**：TLS、X.509 证书、ASN.1、密钥交换、签名方案等不作为核心；`crypto` 只从基础原语开始按规范扩展。
- **C 的 `setjmp`/`longjmp` 与区域设置相关的 `locale` 行为**：与 X 的显式错误模型和区域无关格式化冲突，不提供对应核心 API（`fenv` 以受限子集存在，见 7.1 节，不承诺完整 C `fenv`/`FENV_ACCESS` 语义）；`signal` 仅可选扩展。
- **C ABI/FFI 与自定义分配器**：核心不承诺任意 C 头文件互操作或逐容器分配器参数；Zig 的 `Allocator`/`ArenaAllocator`、Rust 的所有权/借用/`Box`/`Rc`/`Arc` 类型不直接照搬。需要 FFI 时另行设计独立的、明确标注不安全边界的外部接口模块。
- **异步运行时与 Future 抽象**：Rust `async`/`Future`、Go 调度器、响应式流等不属于当前 X 语言模型；并发遵循 `concurrently`/通道设计，网络层先提供阻塞/显式超时接口。
- **包管理与构建工具**：不复制 Zig `std.Build`、Go 工具链或 Cargo 生态；标准库只提供语言运行时所需的库与测试辅助。

### 7.5 实际实现的扩展模块（457 个模块清单 · 四语言并集全量保留）

为逐项覆盖 C23、Go 1.27、Zig 0.17、Rust 1.99 的公开 API，标准库在 7.1–7.3 节设计基线之外新增了大量模块，按四语言并集口径全量保留为 457 个模块（`core/` 92、`platform/` 54、`ext/` 311）；2026-12-20 起按 C/Go/Zig/Rust 的领域层级重组为 `stdlib/core/{lang,math,text,data,encoding,algorithms}/`、`stdlib/platform/{io,fs,os,process,time,sync,net}/`、`stdlib/ext/{crypto,tls,http,compression,debug,image,arch,database,system,compat-c,compat-go,compat-zig,compat-rust}/`，模块基础文件名全局唯一，测试位于 `test/stdlib/*_test.x`（434 个测试文件）。并集内冲突按 C > Go > Zig > Rust 优先级裁决（§3.6），不删除任何模块：

- **基础层新增**（当前目录树 92 个总计，基线 28 个）：覆盖 Go 标准库核心数据与文本/编码/压缩/哈希/解析/模板/反射/构建/类型系统、Rust `core`/`alloc` 兼容层、C23 头文件对应的字符串/数值/内存/线程/原子/浮点环境能力及 Zig 标准库容器/算法/编码接口等；代表性模块包括 `gostrings`、`gobytesx`、`bigfloat`/`bigrat`/`bigintx`、`goregexp`、`gotypes`、`gobuild`、`goreflect`、`goparser`、`gotparse`、`vecx`、`coll2x`、`str2x`、`intrinsics`、`miscx`、`panicx`、`csetjmp`、`cstdlib`、`memx` 等。
- **平台层新增**（当前目录树 54 个总计，基线 8 个）：覆盖 Go `os`/`syscall`/`io`/`net` 相关的平台接口、Rust `std::os`/`std::fs`/`std::process`/`std::thread`/`std::time` 适配、C23 文件/目录/进程/时间扩展、Windows 注册表/控制台/系统调用与 POSIX/Linux 原语等；代表性模块包括 `syscall`、`osx`、`iofs`、`exec_ext`、`time_ext`、`ctime`、`plat3x`、`filesystem`、`filelock`、`process`、`pty`、`bufio`、`context` 等。
- **扩展层新增**（当前目录树 311 个总计，基线 9 个）：覆盖 Go 网络/HTTP/TLS/调试/二进制格式/加密/数据库/运行时剖析、Rust `std`/`alloc` 扩展与各架构 `core::arch`（x86/x86_64、aarch64、arm、riscv、powerpc、s390x、loongarch、hexagon 等）、Zig 编译器/LLVM/平台/C API/压缩/密码/标准库声明与算法接口、C23 线程/原子/数学扩展及 WebSocket RFC 6455 等；代表性模块包括 `nethttp`、`netconn`、`netfinal`、`netsock`、`websocket`、`tls`、`tls_session`、`tls_ech`、`tls_quic`、`netunix`、`netraw`、`netdns`、`dwarf`/`elf`/`macho`/`pe`/`rdebug`、`goruntime`、`gosyswin`/`gosyswin2`/`gowinffi`/`gowinnet`、`x86half`/`aarch64`/`armv`/`riscv32`/`riscv64`/`powerpc`/`s390x`/`loongarch32`/`loongv`/`hexagonv`、`zigllvm`、`zigtarget`、`zigelfdecl`、`zstdalg`、`zlzma2alg`/`zlzmaalg`、`bzip2`、`mldsa`、`mlkem`、`goimporter`、`sql` 等。
- **测试与清单**：`stdlib/README.md` 的模块清单表由标准库目录与实时目录（函数/记录/choice/常量计数）生成，按目标子目录分组列出全部 457 个模块及一句话说明；每个新增模块须配有 `test/stdlib/*_test.x`，由 `test/stdlib/run.py` 统一运行。语言能力与编译器/运行时原语清单同样记录在 `stdlib/README.md`。

## 8. 与当前原型的衔接

### 8.1 内建函数与方法的迁移表

当前 `compiler/lib/lower.ml:62-71` 中的内建名称、`strings` 模块特例以及运行时方法在目标设计中的归属如下。迁移原则是：目标模块 API 是唯一规范语义；现有内建先保留为薄包装，保证现有程序与 CLBG 基准行为不变；不保留两套独立实现。

| 当前名称 | 位置 | 目标归属 | 兼容与迁移说明 |
| --- | --- | --- | --- |
| `print` | 全局内建 | `io` 便捷包装 / 预置输出 | 保持现有输出格式（以空格分隔参数并换行，沿用运行时行为）；内部调用 `io.write_text`/`format` |
| `write_string` | 全局内建 | `io.write_text(io.stdout(), text)` 的预置包装 | 保持逐字节/UTF-8 输出行为 |
| `clock_seconds` | 全局内建 | `time.monotonic_seconds()`（基于 `time.monotonic()`） | 保持返回单调秒数的兼容语义 |
| `format_fixed` | 全局内建 | `format.fixed(value, digits)` | 精确输出与现有 CLBG 依赖一致；强制区域无关 |
| `sqrt` | 全局内建 | `math.sqrt(x)` | 兼容包装 |
| `abs` | 全局内建 | `math.abs(x)`（整数/浮点） | 兼容包装 |
| `string` | 全局内建 | 预置 `to_string` 转换 / `strings` 描述 | 保留语言级值转字符串语义；标准库格式化使用 `format` |
| `parse_integer` | 全局内建 | `parse.integer(text)` | 旧函数保留为“成功/panic”兼容包装还是返回 `Result` 在实现前固定；新 API 一律 `Result` |
| `length` | 全局内建 | 核心集合/字符串方法（`length()`），`strings.length` / `maps.length` / `lists` 提供模块别名 | 保持对列表、映射、字符串、字符串构建器返回标量/字节/条目数的现有语义 |
| `new_string_builder` / `StringBuilder` | 全局内建/类型 | `StringBuilder`（核心类型；构造保留 `new_string_builder()`，模块未提供 `strings.builder()`） | 现有构造名保留；`append*`/`clear`/`to_string` 方法由核心类型与 `strings` 文档规范 |
| `read_stdin_all` | 全局内建 | `io.read_all(io.stdin())`（字节）/ `io.read_all_text(io.stdin())`（UTF-8 文本） | 旧函数保留一次性读取全部标准输入的兼容行为（返回字符串，不校验 UTF-8）；新代码使用返回 `Result` 的 `io` API |
| `argument_integer` / `argument_string` | 全局内建 | `os.arguments()` + `parse.integer` / 直接取字符串 | 保留现有 1 起始参数索引与默认值行为作为兼容包装；新 API 使用 `os.arguments()`（不含程序名） |
| `exit_program` | 全局内建 | `os.exit(code)` | 兼容包装 |
| `strings.fixed` | `strings` 模块内建 | `format.fixed(value, digits)` | 保留别名；新代码不应使用 |
| `strings.pad_left` | `strings` 模块内建 | `strings.pad_left(text, width, pad = " ")` | 语义保留并补文档 |
| `strings.join` | `strings` 模块内建 | `strings.join(items, separator)` | 语义保留并补文档 |
| `strings.length` | `strings` 模块内建 | `strings.length(text)` / 字符串方法 `length()` | 与核心方法一致 |
| `push` | 列表/可变方法 | 核心列表方法（`lists` 文档规范） | 保持列表原地修改语义 |
| `pop` | 列表方法 | 核心列表方法（空列表行为按现有运行时 panic）；`lists.pop` 与 `Deque`/`PriorityQueue` 用 `Option` 返回空弹出 | 保持核心方法兼容；库函数安全返回 `none` |
| `clear` | 列表/映射/构建器方法 | 核心容器/`StringBuilder` 方法 | 保持原地清空 |
| `contains` | 列表/映射/字符串方法 | 核心方法，`strings.contains`/`lists.contains`/`maps.contains_key` 文档规范 | 保持当前相等/包含规则 |
| `append` | 字符串构建器方法 | `StringBuilder.append`（`strings`/`io`） | 保留值转字符串追加语义 |
| `append_string` / `append_integer` / `append_char` | 字符串构建器方法 | `StringBuilder` 方法与 `bytes.append_string` 等显式字节 API | 保留现有文本构建方法语义；字节与字符明确区分 |
| `append_byte` | 字符串构建器方法 | `bytes.append`（目标 API）；`StringBuilder.append_byte` 仅兼容期保留 | 旧方法用于二进制输出旁路（如 Mandelbrot PBM），不满足文本不变量；迁移基准后弃用 |
| `keys` / `values` | 映射方法 | 核心映射方法 + `maps.keys`/`maps.values` | 无序，返回列表快照语义按文档 |
| `to_string` | 方法 | 核心值转换/`StringBuilder.to_string` | 保持值转换规则 |
| `send` / `receive` | `mutating_methods`/语言通道 | 语言 `Channel<T>` 与 `channel` 扩展模块 | 语言级 `Channel<T>.send/.receive`、`concurrently` 与 `wait for any` 已实现；`channel` 模块继续提供带容量/关闭状态的显式函数式扩展 API |
| `set` | 可变方法（映射/记录字段等） | 核心映射/记录写入与 `maps.set` | 保持赋值语义；模块函数提供显式写入 API |

> 注：上表覆盖 `lower.ml` 的 `builtin_names`、`strings_module_builtins`、`mutating_methods` 与运行时方法表中出现的名称；`StringBuilder` 是类型名而非函数，`string` 保留为语言值转文本语义。迁移实现必须逐项回归现有内建行为与全部 CLBG 基准。

### 8.2 模块加载器与编译器前置项

当前加载器（`compiler/lib/stdlib_loader.ml`）在每个候选标准库目录内先查旧的平铺位置 `stdlib/<name>.x` 与各层平铺位置 `stdlib/{core,platform,ext}/<name>.x`，再在 `core/`、`platform/`、`ext/` 下递归（最多 16 层）按唯一基础文件名查找并支持层前缀限定路径；把所有声明合并进主程序，不检查 `export`，类型不提供限定名，也不支持模块内私有符号（常量与函数限定访问及模块自身导入表已支持）。设计在两条线上处理：

- **近期（当前原型可执行）**：保持 `<module>_` 函数前缀、全局唯一类型名、模块无环依赖；标准库模块只能使用当前编译器已支持的语言子集，或有明确运行时原语支持的构造。模块依赖图保持单向：`core` 内部按层级（`complex` → `math` → `bits` 等）单向引用，基础层不依赖平台层，平台层可依赖基础层，扩展层可依赖前两层；扩展层不被基础/平台模块反向依赖。
- **中期编译器增强**：强制 `export` 可见性、支持模块限定类型访问、模块私有辅助符号及清晰的重复导出诊断；`stdlib` 模块候选目录顺序沿用 `X_STDLIB`、可执行文件祖先目录、当前工作目录祖先目录（见 `stdlib/README.md`），每个候选目录内保持旧的平铺位置优先、再在 `core/`、`platform/`、`ext/` 下递归搜索。这些增强不改变已有模块的源码约定。

### 8.3 运行时原语

| 领域 | 需要新增/完善的通用原语 | 平台注意点 |
| --- | --- | --- |
| 内存与 GC | 终结器/外部资源句柄、固定或非 GC 缓冲区、线程安全根集合（扩展层）；标准库 FFI 内存辅助仅保留 `_runtime_mem_{alloc,free,read,write}` 4 种，UTF-8/UTF-16/C 字符串转换与类型化内存访问在 `winffi.x` 纯 X 实现 | GC 不移动对象；句柄关闭与 GC 交互不能重复释放；运行时已通过全局锁与跨线程根扫描提供基础线程安全 |
| 文本/字节 | 可变 `Bytes` 缓冲区、构建器共享的字节底层、UTF-8 校验辅助；浮点文本/Unicode 数据表/格式化/解析均为纯 X | 保持现有字符串 ASCII 快路径与标量长度语义；`_runtime_bits_*`/`_runtime_unicode_*`/`_runtime_format_*`/`_runtime_parse_float` 均为 0 |
| 数值/位操作 | `fenv` 的浮点环境（`_runtime_fenv_*`，经平台 libm）保留；`bits`/`math`/`binary` 已纯 X 化（零 `_runtime_bits_*`/`_runtime_binary_*`/`_runtime_math_*`） | 浮点按 IEEE 754；`fenv` 行为受平台 libm 限制，不承诺改变 X 表达式求值 |
| 标准流与 I/O | 可读/可写字节流、缓冲读写、刷新、错误码捕获、二进制 stdin/stdout/stderr | Windows 保持二进制模式，避免 CRLF 转换 |
| 文件系统/路径 | 打开模式、读写/定位（`seek`/`tell`/`eof`/`error`/`ungetc`）、元数据/权限、目录遍历、重命名/删除；`filesystem.exists` 纯 X 复用 `metadata`，`os.temporary_directory`/`os.home_directory` 纯 X 复用环境查询 | `_WIN32` 与 POSIX 分支隔离在运行时平台层；路径 UTF-8 限制写入文档 |
| 环境/进程 | argv（含程序名）、环境变量读写、当前目录、可执行路径、退出码；子进程启动、管道、等待、终止（`exec_ext` 统一委托 `process_raw_*` 纯 X 包装） | 不默认调用 shell；等待/关闭责任与错误码映射 |
| 时间 | 单调时钟、墙上时钟、睡眠、本地时区偏移/民用时间转换；`time.utc_parts` 为纯 X proleptic Gregorian 转换 | 不依赖 `LC_*` 区域设置；时区数据能力按 P2 范围 |
| 随机 | `crypto.random_bytes` 通过 `winffi` 极简 FFI/内存原语调用系统随机源（BCryptGenRandom / POSIX `/dev/urandom`），不再保留专用随机原语 | 系统调用/FFI 失败必须返回错误，不退化为固定种子 |
| 网络/并发 | 套接字、地址解析（`network.parse_ip` 纯 X 解析/规范化并与原语差分验证）、互斥/读写锁/原子取旧值与 CAS 复合操作纯 X 化、线程查询与让出；io_uring 句柄表纯 X | 已实现 Winsock/POSIX 通用原语并用于 `network`/`sync`/`thread`/`channel`；语言级 `concurrently`/`Channel<T>`/`wait for any` 已通过 OS 线程、可重入全局锁与跨线程 GC 根扫描实现；仍无 CPU 级并行、任务取消与 `thread.spawn` 句柄 API |
| 错误 | 捕获 errno/Win32 错误码并映射到 `errors.ErrorKind`、保留原始码；`zigcapi.version_check` 以 `winffi` 查询 `gnu_get_libc_version` 纯 X 实现 | 不把错误码暴露为必须检查的全局状态 |

### 8.4 语言能力前置项

- **基础与平台层（P0-P2）**：只需当前已有语言构造（记录、choice、`when`、循环、列表/映射、方法、模块）加运行时原语；`Result`/`Option` 的泛型语法按编译器实际支持情况落地，必要时先以单态/动态类型实现核心错误类型并在文档固定语义。
- **需要函数值与泛型/接口**：`sort.by`/`stable_by`、`iterators` 回调适配器、`maps.filter`/`map_values`、`lists.retain` 与 `strings` 函数值谓词已基于语言闭包/函数值迁移到标准库；完整静态泛型与接口检查仍待演化，`comparison`/`Comparator` 接口、`collections` 自定义比较器/哈希构造、`process` 异步句柄与 `http` 回调式服务端仍待后续演进。
- **需要接口实现**：`io.Reader`/`Writer`、`Comparator` 等接口；在接口方法分派完善前，用固定具体句柄类型 + 模块函数提供等价能力，契约先行。
- **并发语义**：`sync` 的锁/原子与 `network` 的阻塞套接字已由真实 OS 原语提供；语言级 `concurrently`、`Channel<T>`、`wait for any` 已实现，运行时使用 OS 线程、可重入全局锁与跨线程 GC 根扫描；`thread.spawn`/`join` 句柄 API、取消与 CPU 级并行尚待后续演进，当前不提供虚假的异步/线程 API。
- **异常**：`try`/`catch` 不是核心模块的前提；错误模型以 `Result` 为准，将来异常用于未捕获的程序错误/用户错误，不与 `Result` 语义混用。

### 8.5 自举边界与运行时原语收敛

编译器（X 源码编写的自举前端/后端）所需的标准库模块闭包目前为 19 个模块：核心 16 个 `bytes`、`errors`、`filesystem`、`format`、`io`、`limits`、`lists`、`maps`、`os`、`parse`、`path`、`process`、`strings`、`testing`、`time`、`unicode`，加上其纯 X 依赖 `bigint`、`floattext`、`unicode_data16`（这些依赖不引入额外原语类别）。截至 2026-12-31，该闭包只使用 **72 种 / 78 个调用点** `_runtime_*` 原语（基线 a7f919e 为 76 种/82 处），分布：

- 平台 ABI 59 种/64 处：文件系统 `fs_*` 10 种/12 处、标准流与 I/O `io_*` 17 种/20 处、OS `os_*` 11 种/11 处、进程 `process_*` 17 种/17 处、时间 `time_*` 4 种/4 处；自举版本的平台层可用 X 的 `asm`/系统调用/薄 FFI 实现同名原语。
- 字节缓冲区 12 种/13 处（`bytes_*`）：对应 X 运行时值表示的基础操作，自举编译器需在运行时核心中保留。
- 线程 1 种/1 处：`_runtime_thread_available_parallelism`（`os.available_parallelism`）。

整个 **457 模块**标准库（全量保留，无删除）的代码级 `_runtime_*` 统计：基线 a7f919e 为 **378 种 / 691 个调用点**（原始文本计数 385/723）；2026-12-31 收敛为 **323 种 / 438 个调用点**（原始文本计数 335/471；去注释/字符串后真实原语 token 为 317 种/423 处），即 **减少 55 种原语、253 个调用点**。`_runtime_math_*`、`_runtime_binary_*`、`_runtime_bits_*`、`_runtime_unicode_*`、`_runtime_format_*`、`_runtime_parse_float` 六个禁用族全部为 0。

2026-12-23 的收敛改动（保留记录）：
- 数值边界：`time.x` 以本地纯 X 检查算术替代 5 处 `math.checked_*` 调用，切断自举闭包对 `math`/`bits` 的依赖；`bits.x` 所有 64 位与定宽位操作改为纯 X 整数算术（16 位 limb 实现，零 `_runtime_bits_*`）；`math.wrapping_add/sub/mul/negate` 改为纯 X 实现；`math.x` 全部数值函数改为纯 X IEEE binary64 实现（零 `_runtime_math_*`/`_runtime_binary_*`；`bits_diff_test.x`、`math_float_round_diff_test.x`、`math_float_helper_diff_test.x`、`math_elementary_diff_test.x`、`math_f32_bits_diff_test.x` 差分验证）；`binary.x`、`arch.x`、`x86half.x`、`goreflect.x` 位转换改用纯 X `math`。
- Unicode 数据：新增纯 X 表模块 `stdlib/core/text/unicode_data16.x`（Unicode 16.0.0 类别区间、空白、大小写与 case folding 表），`unicode.x` 与 `strings.to_upper`/`to_lower` 改用该模块，标准库 `_runtime_unicode_*` 归零（`unicode_diff_test.x` 差分验证）。
- 浮点文本转换：新增纯 X 模块 `stdlib/core/text/floattext.x`，以 `bigint` 精确算术实现 printf `%.*f`/`%.*e` 语义格式化与严格十进制浮点解析；`format.fixed`/`format.scientific`/`strings.fixed`/`parse.float` 改调 `floattext`，标准库 `_runtime_format_fixed`/`_runtime_format_scientific`/`_runtime_parse_float` 归零（`floattext_diff_test.x` 差分验证）。

2026-12-31 的收敛改动（本轮，全部 457 模块保留）：
- **FFI/内存原语极简化**：原 `_runtime_native_ffi_*` 28 种/60 处 + `_runtime_native_mem_*` 10 种/18 处（共 38 种/78 处）收敛为 25 种/25 处，并全部集中封装在 `stdlib/platform/os/winffi.x`：`_runtime_mem_{alloc,free,read,write}` 4 种、`_runtime_ffi_{load,lookup,lookup_ordinal,close,call0..8,callback,callback_release}` 15 种、扩展元数 `_runtime_native_ffi_{call9,call10,call12,call15,call18,last_r2}` 6 种。旧便捷原语（`ffi_alloc/free/read/write/alloc_utf8/alloc_wide/read_utf8/read_wide`、`mem_alloc_cstr/wstr`、`mem_read/write/alloc_cstr/wstr` 等）全部下沉为 `winffi.x` 纯 X 实现；`netsock`/`gowinffi`/`goruntime`/`syscall`/`goplugin`/`zigcapi` 统一复用 `winffi` 包装。
- **动态库与版本探测**：`_runtime_os_dlopen/dlsym/dlclose`（3 种/6 处）与 `_runtime_c_version_check`（1 种/1 处）改为 `winffi` 纯 X 包装（`c_version_check` 在 Linux 通过 `gnu_get_libc_version` 探测，Windows 返回 false，与原实现一致）。
- **io_uring**：`ziglinuxapi.x` 的 `_runtime_linux_iouring_{setup,enter,register,close}` 4 种/99 个静态调用点全部移除，改为纯 X 环形句柄表（1..16 槽） + `zigposixapi.raw_syscall`（Linux syscall 425/426/427/3）；非 Linux 返回 `unsupported` 与原行为一致。
- **Builder 能力**：`_runtime_builder_{capacity,reserve}` 2 种/4 处移除；`strings.x` 提供纯 X 容量下界模型（按内容记录 Grow 下界，不低于当前长度），`gostrings`/`goextra` 的 Go `Builder.Cap`/`Grow` 行为保持并通过现有测试。
- **纯 X 高层 OS 包装**：`_runtime_net_parse_ip`（完整纯 X IPv4/IPv6 解析与 RFC/glibc 兼容规范化，64 组边界语料与原语差分 0 差异）；`_runtime_os_home_directory`、`_runtime_fs_temp_directory`、`_runtime_fs_exists`、`_runtime_time_utc_parts`（4 种/4 处，直接使 Stage0 闭包从 76/82 降至 72/78）；`_runtime_crypto_random_bytes`（`winffi` 调 BCryptGenRandom / POSIX libc `/dev/urandom`）；`_runtime_x509_system_roots`（纯 X Crypt32 `CertOpenStore`/`CertEnumCertificatesInStore`/`CertCloseStore` 枚举，实测 144 张根证书与旧原语数量/首证书长度一致）；`zigwinapi.x` 17 个 Win32 包装原语（进程堆、CloseHandle、处理器特性、控制台 I/O/模式/代码页/填充/读写、卷标、命名管道等待、文件重命名/信息、注册表查询、系统目录）改为纯 X `winffi` 调用，仅保留 5 个不可由纯 X 表达的 ABI/寄存器原语（`win_get_last_error`/`win_set_last_error`/`win_get_regs`/`win_peb`/`win_teb`）。
- **同步原子复合操作**：移除 `_runtime_sync_atomic_int_{store,swap,and,or,xor,sub}` 与 `_runtime_sync_atomic_bool_{store,swap}` 8 种原语（调用点 57→40），以纯 X CAS/load 循环复用 `_runtime_sync_atomic_int_{load,compare_exchange}` 与 `_runtime_sync_atomic_bool_{load,compare_exchange}`；`sync.x` destroy 7 处调用点收敛为 1 个 `sync_destroy_handle`。
- **冗余适配器整合（不删除模块/API）**：`netext.x` 的 socket/选项/地址/dup 包装委托 `netconn`/`netsock`/`netunix`（`netext` 仅保留 3 个原语调用点），`netconn`/`netraw` 的 `recvfrom` 与 `netfile` 的 dup 统一委托 `netsock`，`_runtime_socket_address` 1 种/1 处归零（纯 X 选择 getsockname/getpeername）；`exec_ext.x` 的 15 类进程原语调用全部委托 `process.process_raw_*` 纯 X 包装；`goruntime`/`gowinffi`/`netsock` 的 FFI 泄漏调用归并到 `winffi`。
- **Core 优先级对齐**：`math.max`/`math.min` 按 C23 `fmax`/`fmin` 对齐单 NaN 忽略规则，新增精确 C23 `math.fmax`/`math.fmin`/`math.fabs`（含 ±0 语义）；`math.maximum`/`math.minimum` 保持 C23 `fmaximum`/`fminimum` 的 NaN 传播语义；别名映射审计 9,183 个核心 API 项全部可解析。

剩余原语仅为平台/运行时不可回避的最小边界（完整清单见 §8.6）：Stage0 闭包平台 ABI + bytes + 并行度查询；其余集中在 `ext/arch` 硬件指令（x86half 51 处等）、`sync` 互斥/条件变量/线程/原子底层、`compat-zig` POSIX/Win32/Linux 原始 ABI 包装、`fenv` 平台浮点环境、`gc/profile/backtrace/cpu` 运行时内省、网络/进程/文件/IO 平台调用与 25 种极简 FFI/内存原语。这些原语在标准库内没有可纯 X 替代的通用实现（依赖 CPU 指令、内核/OS ABI 或运行时内部状态），由编译器/运行时按 §4.2 边界保留。CLBG 热路径 `bigint`/`regex`/`math.sqrt` 零性能退化（本轮未改动其算法与热路径原语调用）。

### 8.6 最终剩余不可约简 `_runtime_*` 清单（供编译器组同步清理）

截至 2026-12-31，457 个模块的 `stdlib/**` 中不再被任何标准库代码调用的原语已从标准库清零；`stage0_check.py` 的官方正则计数为 **323 种/438 处**（原始文本 335/471），其中 `_runtime_error`(3)、`_runtime_safety`(3)、`_runtime_system_root_ders`(2)、`_runtime_system_roots`(2)、`_runtime_triple`(2)、`_runtime_type_name`(3) 这 6 个是函数名中恰好包含 `_runtime_` 子串的误报（共 15 处），真实原语 token 为 **317 种 / 423 处**。Stage 0 自举闭包（19 模块）使用其中 72 种/78 处。以下为全部真实剩余原语（按前缀分组；每组格式“种类数 / 调用点：名单”），这些原语分别依赖 CPU 指令、操作系统/内核 ABI、运行时 GC/线程/剖析/回溯内部状态或极简 FFI/内存边界，在标准库内无可纯 X 替代的通用实现：

- **极简 FFI / 内存（25 种/25 处，全部集中在 `stdlib/platform/os/winffi.x`）**：`_runtime_ffi_` 15/15：`load, lookup, lookup_ordinal, close, call0, call1, call2, call3, call4, call5, call6, call7, call8, callback, callback_release`；`_runtime_native_ffi_` 6/6：`call9, call10, call12, call15, call18, last_r2`；`_runtime_mem_` 4/4：`alloc, free, read, write`。
- **硬件/架构（36 种/65 处）**：`_runtime_x86_` 35/51（`clflush, clflushopt, clwb, cmpxchg16b, cpuid, fxrstor, fxsave, get_mxcsr, rdrand, rdseed, rdtsc, rdtscp, set_mxcsr, tile_dpbf16ps, tile_dpbssd, tile_dpbsud, tile_dpbusd, tile_dpbuud, tile_dpfp16ps, tile_loadconfig, tile_loadd, tile_release, tile_storeconfig, tile_stored, tile_zero, xabort, xbegin, xend, xgetbv, xrstor, xsave, xsavec, xsaveopt, xsetbv, xtest`）；`_runtime_cpu_feature_detected` 1/14。
- **同步/线程（40 种/49 处）**：`_runtime_sync_` 32/40（`atomic_bool_compare_exchange, atomic_bool_load, atomic_int_add, atomic_int_compare_exchange, atomic_int_load, condvar_notify_all, condvar_notify_one, condvar_wait, condvar_wait_timeout, destroy, fence, mutex_lock, mutex_try_lock, mutex_unlock, new_atomic_boolean, new_atomic_integer, new_condvar, new_mutex, new_once, new_rwlock, new_wait_group, once_begin, once_finish, rwlock_read_lock, rwlock_read_unlock, rwlock_try_read_lock, rwlock_try_write_lock, rwlock_write_lock, rwlock_write_unlock, wg_add, wg_done, wg_wait`）；`_runtime_thread_` 8/9（`available_parallelism, current_id, detach, is_finished, join, spawn, spawn_with_stack, yield`）。
- **POSIX/Linux 平台 ABI（44 种/49 处）**：`_runtime_posix_` 43/48（`close, dl_iterate_phdr, errno, fdatasync, fsync, getpeername, getrlimit, getrusage, getsockopt, kill, madvise, mem_read, mem_write, memfd_create, mincore, mmap, mprotect, mremap, msync, munmap, openat, perf_event_open, poll, prctl, pread, ptrace, pwrite, read, sched_getaffinity, setrlimit, setsockopt, sigaction, sigaltstack, signalfd, sigprocmask, sync, syncfs, tcgetattr, tcgetpgrp, tcsetattr, tcsetpgrp, uname, write`）；`_runtime_raw_syscall` 1/1。
- **Windows 平台 ABI（5 种/9 处）**：`_runtime_win_get_last_error, _runtime_win_set_last_error, _runtime_win_get_regs, _runtime_win_peb, _runtime_win_teb`。
- **网络/套接字（41 种/48 处）**：`_runtime_net_` 23/30（`close, dns_lookup, interfaces, resolve, set_timeout, shutdown, shutdown_write, tcp_accept, tcp_connect, tcp_listen, tcp_read, tcp_write, udp_bind, udp_receive_from, udp_send_to, unix_accept, unix_bind, unix_connect, unix_listen, unix_recvfrom, unix_sendto, unix_socket, unix_socketpair`）；`_runtime_socket_` 18/18（`accept, bind, close, connect, dup, get_option, get_option_int, getpeername, getsockname, listen, open, pair, recv, recvfrom, send, sendto, set_option, set_option_int`）。
- **OS / 文件系统 / I/O / 进程（72 种/87 处）**：`_runtime_os_` 20/21（`arguments, change_directory, current_directory, effective_group_id, effective_user_id, environ, environment, executable_path, exit, group_id, groups, hostname, page_size, parent_process_id, platform_info, process_id, program_name, remove_environment, set_environment, user_id`）；`_runtime_fs_` 18/23（`absolute, canonicalize, chmod, create_directories, create_directory, hard_link, list_directory, lstat, metadata, open, read_all, readlink, remove_directory, remove_file, rename, symlink, utime, write_all`）；`_runtime_io_` 17/22（`clear_error, close, eof, error, fd, flush, from_fd, is_closed, read, read_line, seek, stderr, stdin, stdout, tell, ungetc, write`）；`_runtime_process_` 17/21（`close_stdin, destroy, group_leader, id, kill, kill_tree, read_stderr, read_stdout, run, setpgid, shell, signal_group, spawn, spawn_ex, try_wait, wait, write_stdin`）。
- **运行时核心 / 内省 / 平台杂项（54 种/91 处）**：`_runtime_bytes_` 12/13（`append_byte, append_bytes, append_string, clear, copy, from_string, get, length, new, set, slice, to_string`）；`_runtime_fenv_` 10/11（`clear, fesetexcept, getenv, getround, hold, raise, setenv, setround, test, updateenv`）；`_runtime_gc_` 6/24（`collect, pause_durations, pause_ends, set_memory_limit, set_percent, stats`）；`_runtime_profile_` 6/15（`cpu_ns, record, reset, take, take_raw, thread_ns`）；`_runtime_signal_` 6/8（`default, ignore, pending, raise, take, watch`）；`_runtime_pty_` 4/4（`isatty, open, resize, spawn`）；`_runtime_time_` 4/4（`local_parts, monotonic_ns, sleep_ns, wall_ns`）；`_runtime_backtrace_` 3/9（`addresses, capture, symbolize`）；`_runtime_filelock_` 3/3（`is_open, open, unlock`）。

**已从标准库消除、可同步供编译器组从 `compiler/` 清理的原语/别名**（标准库 0 调用；共 56 种规范原语及旧 native 前缀别名）：`_runtime_builder_capacity`、`_runtime_builder_reserve`、`_runtime_c_version_check`（`test/stdlib/zigsysapi_test.x` 直接调用 1 处）、`_runtime_crypto_random_bytes`、`_runtime_fs_exists`、`_runtime_fs_temp_directory`（`test/language/runtime_primitives_test.x`、`test/stdlib/own_c23_ext_test.x`、`test/stdlib/own_sysnet_test.x` 直接调用）、`_runtime_linux_iouring_{setup,enter,register,close}`、`_runtime_ffi_{alloc,free,read,write,alloc_utf8,alloc_wide,read_utf8,read_wide}`、`_runtime_mem_{alloc_cstr,alloc_wstr,read_cstr,read_wstr,write_cstr,write_wstr}`（`test/stdlib/extprims_test.x` 直接调用这 6 个规范名/别名）、`_runtime_net_parse_ip`、`_runtime_os_{dlopen,dlsym,dlclose,home_directory}`、`_runtime_socket_address`、`_runtime_sync_atomic_int_{store,swap,and,or,xor,sub}`（`test/language/runtime_primitives_test.x` 直接调用 `and/or/xor/sub`）、`_runtime_sync_atomic_bool_{store,swap}`、`_runtime_time_utc_parts`、`_runtime_x509_system_roots`、`_runtime_win_{close_handle,console_cp,file_info,fill_console,is_processor_feature_present,pipe_wait,process_heap,read_console,reg_query,rename,set_console_cp,set_console_mode,set_cursor_position,set_text_attribute,system_directory,volume_label,write_console}`，以及原 `_runtime_native_ffi_{alloc,alloc_wide,free,read,read_utf8,read_wide,write,call0..call8,callback,callback_release,close,load,lookup,lookup_ordinal}` 与 `_runtime_native_mem_{alloc,alloc_cstr,alloc_wstr,free,read,read_cstr,read_wstr,write,write_cstr,write_wstr}` 这些旧 native 前缀别名（标准库已统一使用 `_runtime_ffi_*`/`_runtime_mem_*` 规范名）。**注意**：本轮任务禁止修改 `test/**` 与 `compiler/**`，上述被测试直接引用的 12 个原语需由编译器组同步修改测试后再从 `compiler/` 删除；`_runtime_builder_*`、`_runtime_c_version_check`、部分 FFI/同步原语仍被 `compiler/stage1/src/stage1_interp_builtins.x` 等自举解释器/表引用，删除前需检查编译器侧调用。

## 9. 实施路线

以下路线记录实现顺序与完成标准；每完成一批模块都必须更新 `stdlib/README.md` 的“已实现模块”说明，且不得把规划项标为已实现。截至 2026-12-19，P0、P1、P2 与 P3 的 45 个设计基线模块（`core/` 28 个、`platform/` 8 个、`ext/` 9 个）均已落地；截至 2026-12-31，标准库按四语言并集全量保留 457 个模块（按目录树 core 92、platform 54、ext 311，目录按 C/Go/Zig/Rust 领域层级组织；冲突按 C > Go > Zig > Rust 仲裁），C23、Go 1.27、Zig 0.17、Rust 1.99 的逐项 API 对应表全部达到 100%（见 [api-coverage/README.md](api-coverage/README.md)）。语言已实现闭包/函数值、异常、`any` 类型、基础并发模型（OS 线程、可重入全局锁、跨线程 GC 根扫描、无缓冲 `Channel<T>`、`concurrently`、`wait for any`、`threads` spawn/join/detach、`sync` 条件变量/栅栏/原子）、内联/全局/裸汇编（`asm`、`naked function`、`naked_asm`）与 C ABI FFI/内存/回调、套接字/Unix 域/DNS/接口枚举、系统调用、栈回溯/剖析、CPU 特性检测与 x86 硬件指令原语。尚未完成的是 `collections` 自定义比较器、`sort` 的 `SearchResult<T>`、`bigint` 的 checked 解析/零除数契约、`regex` 编译缓存与错误定位、`process` 异步句柄、接口/导出静态检查、任务取消与各扩展模块明确列出的范围外能力。

### P0：基础与现有内建整理

- 编译器/运行时：建立标准错误值与诊断接口；补充 `Bytes` 缓冲区、数值转换（区域无关）、标准流/错误捕获、位操作与浮点环境等基础原语；模块加载器保持兼容并补齐必要的常量/类型访问诊断。
- 模块：`errors`、`limits`、`stdint`、`math`、`complex`、`fenv`、`format`、`parse`、`strings`、`bytes`、`unicode`/`utf8` 基础子集；把 `format_fixed`、`sqrt`、`abs`、`parse_integer`、`new_string_builder`、`argument_*`、`exit_program`、`clock_seconds` 等迁移为兼容包装。
- 验证：当前编译器测试与全部 CLBG 基准（`--sizes reduced` 冒烟与标准验证按环境可用性）不回归；新增字符串标量索引、切片复制、UTF-8 校验、整数溢出/除零、格式化区域无关、位操作与复数运算测试（`test/stdlib/new_math_bits_test.x`、`api_extensions_test.x` 等）。

### P1：便携数据、集合与算法

- 模块：`binary`、`hex`、`base64`、`hash`、`collections`、`lists`、`maps`、`sort`（整型/字符串/浮点及稳定性、`sort.by`/`stable_by`/`binary_search_by`/`is_sorted_*`）、`random`、`iterators`、`json`、`testing`；扩展 `regex`（`find_all`/`full_match`/`split`/`quote`；编译缓存与错误定位待补）与 `bigint`（`pow`/`pow_mod`/`gcd`/`lcm`/`sqrt`/移位；`parse_checked`/`to_integer_checked` 与零除数契约待补）。
- 语言前置：闭包/函数类型已实现，`sort.by`、`iterators` 回调适配器、`maps.filter`/`map_values`、`lists.retain` 已迁移；完整静态泛型与接口检查仍待补齐，`collections` 自定义比较器构造等后续迁移。
- 验证：每个模块的单元测试与边界测试（Unicode、非法输入、空值、溢出/除零、JSON 数字精度、排序 NaN/稳定性、迭代器消费语义）；纯 X 模块与 C/Go/Zig/Rust 对应能力进行行为对照（不引入第三方库）。

### P2：平台基础层

- 运行时：完成平台抽象（文件/目录、环境、进程、时间、标准流、错误码映射、系统随机源）；Windows 与 POSIX 分支隔离。
- 模块：`io`、`filesystem`、`path`、`os`、`process`、`time`、`command_line`、`logging`；把 `read_stdin_all`/`argument_*`/`clock_seconds` 等完整迁移到新 API 的兼容层；`filesystem` 增加定位（`seek`/`tell`/`eof`/`error`/`ungetc`）、递归删除/遍历（`remove_all`/`walk`）、`is_empty_directory`/`absolute_path` 与目录/文件读取辅助；将 X 基准中的二进制输出（`mandelbrot` 的 PBM）从 `StringBuilder.append_byte`/`write_string` 迁移到 `Bytes`/`io.write_all`，随后弃用文本构建器的 `append_byte`。
- 验证：Windows 与 POSIX 路径/换行/UTF-8/二进制流测试；错误类别与资源关闭测试（包括出错路径）；无第三方依赖检查。

### P3：扩展层

- 已完成：在真实 OS 同步/套接字/随机源原语上实现 `sync`（互斥/读写锁/原子/WaitGroup/Once 与 destroy；`MemoryOrder` 含 `consume`）、`thread`（线程查询、让出、休眠）、`channel`（泛型缓冲通道）、`network`（TCP/UDP/地址/DNS）、`http`（受限 HTTP/1.1 与查询/URL 辅助）、`crypto`（安全随机、SHA-1/SHA-2 族、MD5、HMAC、HKDF、PBKDF2-HMAC-SHA256、常量时间比较/选择/XOR）、`compression`（deflate/zlib/gzip）、`xml`（受限解析/序列化）与 `signal`（轮询待处理标志）。
- 后续前置：语言级 `concurrently`、`Channel<T>`、`wait for any`、跨线程 GC 根扫描、`threads` spawn/join/detach 与 `sync` 条件变量/栅栏/原子、`http` 回调式处理器、`net/http` 客户端/服务端/httputil/httptrace/httptest/cgi/fcgi/pprof 栈与 TLS/会话/QUIC/ECH 模块均已实现；ECH 握手加密、TLS 1.3 客户端证书认证、HTTP/2 受限子集、HTTP/1.1 客户端 keep-alive 连接池与 Windows ConPTY 已实现；任务取消、无 GIL 的 CPU 级并行、`signal` 异步回调处理器、0-RTT 恢复、HTTP/2 多路复用/push 与 HTTP/1 服务端 keep-alive 等细节仍待演进；各模块当前限制以源码注释与 `stdlib/README.md` 为准。
- 验证：并发压力/竞态检查（工具可用时）、线程安全 GC 压力测试、协议与算法标准测试向量、资源上限与错误路径测试；明确各模块的“受限范围”文档。

## 10. 验证、文档与维护

- **规范与测试对应**：每个模块的文档条目必须可映射到一致性测试；测试位于 `test/stdlib/`（`*_test.x`），运行方式 `python -I test/stdlib/run.py` 记录在 `stdlib/README.md`，覆盖正常路径、边界、错误条件、Unicode/字节、平台差异与资源关闭。
- **零依赖检查**：标准库与运行时不得引入第三方库或包管理器依赖；算法数据表（Unicode 等）必须自包含并记录生成来源与版本。
- **文档同步**：`stdlib/README.md` 只列出已实现模块；新模块或行为变更必须同时更新设计文档、覆盖矩阵与测试；覆盖矩阵在 C/Go/Zig/Rust 工具链基线升级时复核。
- **现有语义核对**：语言设计 §5.10 要求明确字符串长度/索引单位与切片复制语义；本设计规定 `string`/列表按 Unicode 标量/元素计数，字符串与列表切片复制，错误采用 `Result`/panic 边界。`doc/x-language-from-scratch-design.md` 的对应条目已交叉引用本文档。
- **兼容性**：现有 `regex`/`bigint` 模块与所有当前内建函数的可观察行为在迁移中保持；兼容包装的弃用需在文档和诊断中给出替代 API，经过一个版本周期后再考虑移除。
