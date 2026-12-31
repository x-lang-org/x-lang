# X 语言标准库能力覆盖矩阵

> 日期：2026-12-19（2026-12-20 更新实现状态与分层目录；2026-12-31 确立四语言并集与 C>Go>Zig>Rust 优先级仲裁、运行时原语收敛至 323 种/438 调用点） · 状态：设计基线 45/45 模块已实现，当前标准库 **457 个模块**（`stdlib/core/` 92 个、`stdlib/platform/` 54 个、`stdlib/ext/` 311 个；四语言标准库并集全量保留，不删除任何模块）并通过 `test/stdlib/` 测试 · 配套文档：[标准库设计](x-standard-library-design.md) · [语言设计规范](x-language-from-scratch-design.md) · **逐项 API 对应表**：[索引](api-coverage/README.md)（[C23](api-coverage/c23.md) · [Go 1.27](api-coverage/go.md) · [Zig 0.17](api-coverage/zig.md) · [Rust 1.99](api-coverage/rust.md)）

> 本矩阵按能力域给出定性归类；每个来源标准库 API 是否已有 X 对应，以 [api-coverage/](api-coverage/README.md) 中四张逐项表为准（C23 1,612/1,612、Go 1.27 13,321/13,321、Zig 0.17 18,570/18,570、Rust 1.99 46,192/46,192，均为 100.00%，共 89,695 个来源 API 条目均已建立对应）。
>
> 标准库模块参考 C、Go、Zig、Rust 的领域层级组织：`stdlib/core/{lang,math,text,data,encoding,algorithms}/`（92 个）、`stdlib/platform/{io,fs,os,process,time,sync,net}/`（54 个）、`stdlib/ext/{crypto,tls,http,compression,debug,image,arch,database,system,compat-c,compat-go,compat-zig,compat-rust}/`（311 个），共 457 个模块（设计基线 45 个 + 逐项 API 覆盖新增模块 + 本次新增 `websocket`/`filelock`/`pty`，清单见 [stdlib/README.md](../stdlib/README.md)）；编译器加载器兼容旧平铺布局 `stdlib/<模块名>.x` 与各层平铺位置，并在 `core/`、`platform/`、`ext/` 下递归按唯一基础文件名搜索，支持限定路径导入（如 `core.math`、`ext.net.http`）。核心层包含 `bits`、`complex`、`fenv` 等基础模块。
>
> **总纲（四语言并集 + 冲突优先级）**：X 标准库按 **C23、Go 1.27、Zig 0.17、Rust 1.99 四语言标准库并集**建立覆盖矩阵，完整保留全部 **457 个模块**（`core/` 92、`platform/` 54、`ext/` 311，包括全部兼容族与 CLBG 所需模块），**绝不删除任何标准库模块**。并集内同一能力的命名、别名与语义冲突严格按 **C 优先于 Go 优先于 Zig 优先于 Rust**（C23 > Go 1.27 > Zig 0.17 > Rust 1.99）裁决，完整仲裁对照表见 §1.1 与[标准库设计 §3.6](x-standard-library-design.md#36-四语言并集冲突与语义优先级-c--go--zig--rust)。

## 1. 基线与状态定义

本矩阵以本机工具链版本为基线，按能力域比较四门语言的标准库，并给出 X 的归属模块与处理决定：

| 来源 | 基线版本 | 核对依据 |
| --- | --- | --- |
| C | C23（ISO/IEC 9899 系列当前标准；后端以 C23 模式编译） | C23 标准库头文件清单；参考 <https://en.cppreference.com/w/c/header> |
| Go | Go 1.27.5（windows/amd64） | `go list std` 的公开包与 <https://pkg.go.dev/std>；本矩阵按能力归并，不逐包照搬 |
| Zig | Zig 0.17.1 | 本机安装的 `lib/std` 目录与 <https://ziglang.org/documentation/0.17.1/std/> |
| Rust | Rust 1.99.1 | `std`/`core`/`alloc` 模块清单与 <https://doc.rust-lang.org/std/>；不含外部 crate |

状态列只使用以下六个值：

- **覆盖**：源语言标准库有直接对应能力，X 由列出模块直接提供。
- **合并**：多个来源语言或同一语言的多个包/类型归并为一个 X 模块与统一 API。
- **调整**：能力存在但语义按 X 的错误、GC、Unicode、模块或可读性原则适配。
- **扩展（已实现）**：能力放在扩展层，已在 `stdlib/ext/` 中提供自包含实现；受限子集与范围外能力见说明列及 `stdlib/README.md`。
- **延后/扩展**：目标能力的一部分依赖尚未迁移的标准库回调 API、完整静态泛型/接口检查、任务取消或更高并发能力，待后续演进；已实现的扩展层模块见第 3 节反查表。
- **非目标**：明确不进入核心标准库，理由写在说明列；需要时由独立扩展包/项目提供。

“X 模块”列使用模块名；模块的职责、API 与契约见[标准库设计](x-standard-library-design.md)。标为“无”的行不是遗漏，而是该来源语言没有对应标准能力或该能力被明确规划为非目标。

### 1.1 四语言并集与优先级仲裁对照表

**总纲**：四语言并集全量保留 457 个模块，不因重复、兼容或来源语义差异删除任何模块；冲突与语义优先级严格为 **C 优先于 Go 优先于 Zig 优先于 Rust**（C23 > Go 1.27 > Zig 0.17 > Rust 1.99）。仲裁细则与核心模块审计记录见[标准库设计 §3.6/§3.7](x-standard-library-design.md#36-四语言并集冲突与语义优先级-c--go--zig--rust)。

| 仲裁项 | C23（最高） | Go 1.27 | Zig 0.17 | Rust 1.99 | X 裁决（C > Go > Zig > Rust） |
| --- | --- | --- | --- | --- | --- |
| 模块与来源范围 | 31 头文件 | 179 公开包 | `lib/std` 领域 | `std`/`core`/`alloc` | 并集保留 457 模块（core 92 / platform 54 / ext 311），无删除；兼容族与扩展模块同在并集内 |
| 规范命名/别名冲突 | C 名及 C 语义优先（`fmax`/`fmin`/`fabs`、`qsort`/`bsearch`、`fopen`/`printf`、`strto*`、`mtx_*`/`thrd_*`/`atomic_*`） | Go 包/函数名 | `std.*` | `std::*`/方法名 | C 名或 C 对应语义为规范/首选别名（已补 `math.fmax`/`math.fmin`/`math.fabs`）；其余来源名保留为别名或 `compat-go`/`compat-zig`/`compat-rust` 入口 |
| 错误与错误码 | 返回值 + 全局 `errno` | `error`/panic | error union | `Result<T, E>` | 核心统一 `Result<T, errors.Error>`；C errno/错误码语义由 `compat-c/cerrno` 与错误映射保留，不泄漏全局错误状态 |
| 数学特殊值 | IEEE 754；`fmax`/`fmin` 忽略单 NaN、±0 规则；`fmaximum`/`fminimum` 传播 NaN | `math.Max`/`Min` | `std.math` | 原始类型方法/`total_cmp` | **C 语义优先**：`math.max`/`math.min` 已对齐 C `fmax`/`fmin` 单 NaN 忽略规则；`math.fmax`/`fmin`/`fabs` 提供精确 C23 语义；`math.maximum`/`minimum` 保留 NaN 传播语义 |
| 字符串与字节 | `char`/`wchar_t` 字节、区域相关 `ctype` | 字节 `string`/`rune` | 字节切片 + `unicode`/`utf8` | 强制 UTF-8 `str` | X `string` 保持 UTF-8 标量序列；`strings.length` 按标量（测试锁定），C 字节长度/有界操作由 `bytes`/`utf8`/`compat-c/cstring` 显式提供；`strings.compare` 与 C `strcmp` 的 UTF-8 字节/码点序一致 |
| 格式化与解析 | `printf`/`strfrom*`/`strtol`/`strtod`（`errno`/空白/前缀） | `fmt`/`strconv` | `std.fmt` | `fmt`/`FromStr` | 核心 `format`/`parse` 严格 `Result`、区域无关，支持 C `base=0` 前缀与显式 `allow_whitespace`；C `printf` 族保留在 `compat-c/cstdio`，`strto*` 差异显式记录 |
| 文件/OS/进程/时间 | `<stdio.h>`/`<stdlib.h>`/`<time.h>` + OS API | `io`/`os`/`os/exec`/`time` | `std.Io`/`std.fs`/`std.process` | `std::io`/`std::fs`/`std::process` | `filesystem`/`io`/`os`/`process`/`time` 平台层；C 名规范映射（`fopen`→`filesystem.open`、`qsort`/`bsearch`→`sort.*`、`getenv`/`exit`→`os.*`）；`os.home_directory`/`os.temporary_directory`/`filesystem.exists`/`time.utc_parts` 纯 X 组合 |
| 容器/内存/排序 | `qsort`/`bsearch`/`malloc`/`free` | `slices`/`maps`/`sort` | `ArrayList`/`Allocator` | `Vec`/`HashMap` | `lists`/`maps`/`collections`/`sort`/`bytes`；C 比较器/分配在 `compat-c/cstdlib` 以显式排序与 `Bytes` 模型表达；GC 内存模型优先于手动分配器移植 |
| 并发/同步/原子 | `<threads.h>`/`<stdatomic.h>` | `sync`/goroutine | `std.Thread`/`std.atomic` | `std::thread`/`std::sync` | `thread`/`threadx`/`sync`/`channel`；C 原子取旧值/位运算/`atomic_flag` 语义规范，Go/Rust/Zig 原语保留别名；原子复合操作已纯 X CAS 化 |
| 运行时原语边界 | 无运行时内建 | 运行时内部 | 编译期/运行时分界 | 内建与 `std::` 分界 | 最小必要集：全标准库 `_runtime_*` 从 378 种/691 调用点收敛到 **323 种/438 调用点**（原始 385/723→335/471）；FFI/内存仅保留 `_runtime_mem_*` 4 种 + `_runtime_ffi_*` 15 种 + 扩展元数 6 种；自举闭包 72 种/78 调用点 |

## 2. 能力域覆盖表

### 2.1 基础类型、错误、数值与格式化

| 能力 | C23 | Go 1.27 | Zig 0.17 | Rust 1.99 | X 设计 | 状态 | 说明 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 基本数值类型与边界 | `<limits.h>`、`<float.h>`、`<stdint.h>`、`<inttypes.h>` | 基本类型与 `math` 常量 | 内建整数/浮点类型与 `std.math` 常量 | 原始类型关联常量（如 `i64::MIN`、`f64::MAX`） | `limits` + `stdint` + 核心类型 | 合并 | X 固定 `integer`/`float`/`character` 语义；`stdint` 将定宽类型名统一别名为 64 位 `integer`；不照搬平台相关宏名 |
| 可恢复错误与错误值 | `<errno.h>`（返回值 + 全局 `errno`） | `errors` 包、`error` 接口、`panic`/`recover` | 错误联合（error sets） | `core::result`、`std::error` | `errors` + 预置 `Result`/`Option` | 调整 | 统一 `Result<T, errors.Error>`；操作系统错误码映射后保留原码；不使用隐式全局错误状态 |
| 实数数学函数与常量 | `<math.h>`、`<tgmath.h>` | `math` | `std.math` | `f32`/`f64` 方法与常量 | `math` | 合并 | 浮点遵循 IEEE 754；实数函数纯 X 实现并按 C 优先级统一命名与特殊值语义：`math.fmax`/`fmin`/`fabs` 精确对齐 C23（普通 `math.max`/`min` 亦按 `fmax`/`fmin` 忽略单 NaN），`math.maximum`/`minimum` 保持 C23 `fmaximum`/`fminimum` NaN 传播 |
| 复数运算 | `<complex.h>` | `math/cmplx` | `std.math.complex` | 无（外部 crate） | `complex`（已实现） | 覆盖 | 提供 `Complex` 记录及四则、共轭、模/辐角、指数/对数/三角/双曲等运算；不依赖平台 C 复数类型 |
| 浮点环境与舍入模式 | `<fenv.h>` | 无直接对应 | 无顶层对应 | 无标准库对应 | `fenv`（已实现受限子集） | 扩展（已实现） | 浮点舍入模式与异常标志的受限 API，经平台 libm 支撑 |
| 定宽整数、位运算与位计数 | `<stdint.h>`、`<stdbit.h>`（C23）、`<limits.h>` | `math/bits`、语言位运算 | 内建位运算、`@bitCast`、`std.math` | 整数类型与 `count_ones`/`leading_zeros` 等 | `stdint` + `bits` + 核心位运算 + `binary` + `limits` | 合并 | 核心 `integer` 为 64 位有符号；`stdint` 提供定宽类型名别名，`bits` 提供位计数/旋转/反转等位操作，定宽/无符号编码与位模式在 `binary` 显式进行 |
| 检查、回绕与饱和算术 | `<stdckdint.h>`（C23 `ckd_*`） | `math/bits` 与手写检查 | `@addWithOverflow` 等内建 | `checked_*`/`wrapping_*`/`saturating_*` | `math` | 合并 | 提供 `checked_*`/`wrapping_*`/`saturating_*` 三组显式函数；核心运算溢出报错 |
| 任意精度整数 | 无标准库大整数 | `math/big`（`Int`） | `std.math.big` | 无（外部 crate） | `bigint`（已实现） | 合并 | 现有 X 源码模块提供任意精度整数与精确乘除 |
| 有理数与任意精度浮点 | 无 | `math/big`（`Rat`/`Float`） | `std.math.big` 以整数为主，无完整 `Rat`/`Float` | 无 | 无核心模块 | 非目标 | 核心只保留 `bigint`；需要时另行设计独立扩展模块，不混入整数 API |
| 随机数 | `<stdlib.h>` 的 `rand`/`srand`；安全随机依赖操作系统 | `math/rand/v2`、`crypto/rand` | `std.Random`、`std.crypto.random` | 标准库无通用 PRNG（外部 `rand` crate；`RandomState` 仅供哈希） | `random`（确定性）；`crypto.random_bytes`（安全随机，P3） | 调整 | PRNG 使用显式状态、固定算法与种子语义；安全随机归扩展层 |
| 数值格式化 | `<stdio.h>` 的 `printf` 家族、`<inttypes.h>` | `fmt`、`strconv`、`text/tabwriter` | `std.fmt` | `std::fmt` | `format` | 调整 | 函数式数值格式化、区域无关、不使用 printf 式格式微语言；对齐在 `strings` |
| 解析与类型转换 | `<stdlib.h>` 的 `strtol`/`strtoul`/`strtod` 等 | `strconv`、`fmt.Sscanf` | `std.fmt.parseInt`/`parseFloat` | `str::parse`、`FromStr` | `parse` | 合并 | 严格语法、统一返回 `Result`；拒绝隐式空白与部分解析 |
| 断言与测试辅助 | `<assert.h>` | `testing` | `std.testing` | `assert!` 系列与内建测试框架 | `testing` | 合并 | 提供轻量断言；测试发现/运行器属于后续工具链规划 |

### 2.2 文本、字节、Unicode、正则与编码

| 能力 | C23 | Go 1.27 | Zig 0.17 | Rust 1.99 | X 设计 | 状态 | 说明 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Unicode 字符串操作 | `<string.h>`、`<ctype.h>`、`<wchar.h>`、`<wctype.h>`、`<uchar.h>`（部分依赖区域设置） | `strings`、`unicode` | `std.mem`、`std.unicode`、`std.ascii` | `str`/`String`/`char` | `strings`、`unicode` | 调整 | `string` 不可变、UTF-8、按 Unicode 标量计数；字符分类与大小写使用固定 Unicode 数据表 |
| 可变字节序列与缓冲区 | `<string.h>`/`<stdlib.h>` 下的手动缓冲区 | `bytes`、`bufio`、`strings.Builder` | `[]u8`、`std.ArrayList(u8)`、`std.Io.Writer.Allocating` 等 | `Vec<u8>`、`String` | `bytes`、`StringBuilder` | 合并 | 新增可变 `Bytes`；字符串构建器保持现有核心类型并纳入 `strings` 文档 |
| UTF-8 校验与编解码 | `<uchar.h>`、`<wchar.h>`（需转换且受区域设置影响） | `unicode/utf8` | `std.unicode`、`std.utf` | `str`/`char` 的 UTF-8 保证与 `from_utf8` | `utf8` | 合并 | 严格拒绝过长编码、代理区与截断序列；转换失败返回 `invalid_data` |
| UTF-16/UTF-32 与其他字符编码 | `<uchar.h>`、`<wchar.h>`（宽字符宽度依平台） | `unicode/utf16` | `std.unicode` 的 UTF-16/UTF-8 辅助 | `char::encode_utf16` | `utf8`（UTF-16 转换） | 调整 | `utf8.to_utf16`/`from_utf16` 提供 UTF-16 编解码与严格校验；不假设平台 `wchar_t` 宽度 |
| 正则表达式 | 无标准正则 | `regexp`、`regexp/syntax` | 无顶层正则模块（可用 `std.Io`/自实现） | 无标准库正则 | `regex`（已实现） | 覆盖 | 现有 X 源码模块覆盖贪婪回溯子集；额外语法按版本扩展并保持兼容 |
| 十六进制与 Base64 编码 | 无标准编码器 | `encoding/hex`、`encoding/base64`、`encoding/base32`、`encoding/ascii85` | `std.base64`、`std.fmt` 的十六进制格式化 | 无独立标准编码模块（可手写或格式化） | `hex`、`base64` | 合并 | X 覆盖 hex 与 base64；base32/ascii85 暂不进入核心 |
| 二进制与 varint 编解码 | `<stdint.h>` 下的手写移位/字节序处理 | `encoding/binary` | `std.mem.readInt`/`writeInt`、`std.leb128` | 整数字节序方法（`to_le_bytes` 等） | `binary` | 合并 | 显式大小端和宽度；越界/溢出返回错误，不静默截断 |
| 非密码学散列与校验和 | 无 | `hash`、`hash/crc32`、`hash/crc64`、`hash/adler32`、`hash/fnv`、`hash/maphash` | `std.hash` | `std::hash`（默认哈希器，非通用摘要） | `hash` | 合并 | CRC/FNV/Adler 与通用不可逆散列；不用于安全目的 |
| JSON | 无 | `encoding/json`、`encoding/json/v2`、`encoding/json/jsontext` | `std.json` | 无标准库 JSON | `json` | 合并 | 保留数字词法与对象字段顺序；严格解析；序列化非法浮点返回错误 |
| CSV | 无 | `encoding/csv` | 无顶层标准 CSV | 无标准库 CSV | `csv` | 调整 | 采用 RFC 4180 风格通用子集；按 Go 能力设计 X 统一 API |
| XML | 无 | `encoding/xml` | 无顶层标准 XML | 无标准库 XML | `xml`（扩展） | **扩展（已实现）** | 受限 XML 1.0 解析与序列化；禁用 DTD/外部实体，不含命名空间解析 |
| ASN.1/PEM/Gob 等专用格式 | 无 | `encoding/asn1`、`encoding/pem`、`encoding/gob` | 无对应顶层模块 | 无标准库对应 | 无 | 非目标 | 属于协议/生态专用格式，不进入核心；需要时独立设计扩展包 |
| 归档格式（tar/zip） | 无 | `archive/tar`、`archive/zip` | `std.tar`、`std.zip` | 无标准库归档 | 无 | 非目标 | 属于应用层格式，不进入核心标准库 |

### 2.3 集合、算法与迭代

| 能力 | C23 | Go 1.27 | Zig 0.17 | Rust 1.99 | X 设计 | 状态 | 说明 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 动态列表/数组与切片辅助 | 数组与指针、`<stdlib.h>` 的 `qsort`/`bsearch` | 内建 slice、`slices` | `std.ArrayList`、`std.multi_array_list` | `Vec`、切片方法 | 核心列表 + `lists` | 合并 | 核心 `[T]` 已有运行时支持；模块提供复制、反转、连接等通用操作 |
| 映射/字典 | 无标准容器 | 内建 map、`maps` | `std.HashMap`、`std.AutoHashMap`、`std.array_hash_map`、`std.static_string_map`、`std.buf_map` | `HashMap`、`BTreeMap` | 核心映射 + `maps` | 合并 | 核心 `{K:V}` 已支持；有序映射由 `collections.SortedMap` 提供 |
| 集合 | 无 | 无内建 set（惯用 map） | `std.buf_set`、哈希/静态映射类 | `HashSet`、`BTreeSet` | `collections.Set` | 合并 | 无序集合，遍历顺序不保证；键满足哈希/相等契约 |
| 双端队列/优先队列/链表/树/位集合 | 无 | `container/heap`、`container/list`、`container/ring` | `std.Deque`、`std.PriorityQueue`、`std.PriorityDequeue`、`std.Treap`、`std.DoublyLinkedList`、`std.SinglyLinkedList`、`std.DynamicBitSet`/`StaticBitSet`/`BitStack` | `VecDeque`、`BinaryHeap`、`LinkedList`、`BTreeMap` | `collections` | 合并 | X 统一为 `Set`/`Deque`/`PriorityQueue`/`SortedMap`/`BitSet`；比较器回调版尚未迁移实现 |
| 排序、二分查找与比较 | `<stdlib.h>` 的 `qsort`/`bsearch` | `sort`、`slices`、`cmp` | `std.sort`、`std.mem` 辅助 | 切片 `sort`/`sort_unstable`/`binary_search`、`std::cmp` | `sort`、`lists`、`maps` | 合并 | 明确稳定性、NaN 全序与比较器契约；整型/字符串排序可先于泛型回调实现 |
| 迭代器与聚合（map/filter/fold） | 手写循环与函数指针 | `iter`、`slices`/`maps` 辅助 | `for` 循环与 `std.mem` | `std::iter` trait 与适配器 | `iterators` | **扩展（已实现）** | 已实现显式 `Iterator<T>`、范围、枚举、zip、map/filter/filter_map/fold/reduce/any/all/find/position/take_while/skip_while/step_by/for_each 等回调适配器与聚合函数；实现采用急切消费而非惰性视图 |

### 2.4 I/O、文件系统、路径、OS 与时间

| 能力 | C23 | Go 1.27 | Zig 0.17 | Rust 1.99 | X 设计 | 状态 | 说明 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 抽象字节流与缓冲 I/O | `<stdio.h>` 的 `FILE`/`stdio` | `io`、`bufio`、`io/fs` | `std.Io`（Reader/Writer 抽象）、`std.fs.File` 的流接口 | `std::io`（`Read`/`Write`/`BufReader`/`BufWriter`） | `io` | 调整 | X 以字节流为基础，显式 EOF、缓冲与 flush；接口静态检查完善前提供具体句柄函数 |
| 文本读写与行处理 | `<stdio.h>` 的文本/宽字符函数 | `bufio.Scanner`/`Reader`、`io`、`strings` | `std.Io.Reader`/`Writer` 文本辅助 | `BufRead::read_line`、`fs::read_to_string` | `io`、`filesystem` | 合并 | 显式 UTF-8 校验；不自动转换换行或添加 BOM |
| 文件与目录操作、元数据 | `<stdio.h>` 的 `remove`/`rename`/`tmpfile`，其余靠 OS API | `os`、`io/fs` | `std.fs` | `std::fs` | `filesystem` | 调整 | 打开、读写、元数据、遍历、增删改名、临时文件；错误映射到 `errors.Error` |
| 路径操作 | 无标准路径库 | `path`、`path/filepath` | `std.fs.path` | `std::path` | `path` | 合并 | 按平台规则实现 Windows/POSIX 路径；不把 `..` 按符号链接真实路径解析 |
| 环境变量、参数、工作目录、退出 | `argv`、`<stdlib.h>` 的 `getenv`/`exit`/`system`，其余靠 OS | `os` | `std.process`、`std.os` | `std::env`、`std::process` | `os` | 调整 | `os.arguments()` 不含程序名；环境缺失返回 `Option`；退出与刷新责任显式说明 |
| 子进程与管道 | `<stdlib.h>` 的 `system`，进程创建靠 POSIX/Windows API | `os/exec` | `std.process` | `std::process` | `process` | 调整 | 默认按参数数组启动、不经 shell；退出码不是错误，由状态类型返回 |
| 时间、时长、日历与时区 | `<time.h>` | `time`、`time/tzdata` | `std.time`、`std.tz` | `std::time`（`Duration`/`Instant`/`SystemTime`，无民用日历与时区） | `time` | 合并 | 区分单调 `Instant` 与墙上 `DateTime`；本地时区依赖系统；IANA tzdata 延后 |
| 信号处理 | `<signal.h>` | `os/signal` | `std.posix`/`std.os` 信号接口 | 无标准库信号 API（外部 crate/OS 扩展） | `signal`（扩展） | **扩展（已实现）** | 轮询待处理标志的同步 API；不在异步信号上下文直接回调 X 函数值，可由并发任务或主线程轮询标志 |
| 调试格式解析（ELF/DWARF/PDB 等） | 无标准库 | `debug/*` | `std.dwarf`、`std.elf`、`std.coff`、`std.macho`、`std.pdb` 等 | 无标准库 | `elf`、`pe`、`macho`、`dwarf`、`plan9obj`、`objcx`、`hexdump` 等（扩展） | **扩展（已实现受限子集）** | 自包含解析 ELF/PE/Mach-O/Plan 9/DWARF 头与符号/调试节的核心子集；不替代完整调试器/工具链，PDB 解析仅覆盖基础结构 |

### 2.5 并发、网络、加密与压缩

| 能力 | C23 | Go 1.27 | Zig 0.17 | Rust 1.99 | X 设计 | 状态 | 说明 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 线程 | `<threads.h>`（C11 起） | goroutine 与 `runtime` 调度 | `std.Thread` | `std::thread` | `thread` + `threadx` + 语言 `concurrently` | **扩展（已实现）** | `thread` 提供当前线程 ID、让出、可用并行度与休眠；`threadx` 提供运行时线程 spawn/join/detach、park/unpark 句柄；语言级 `concurrently` 通过 OS 线程、可重入全局锁与跨线程 GC 根扫描实现 |
| 互斥、读写锁、条件变量、一次性初始化与原子 | `<threads.h>`、`<stdatomic.h>` | `sync`、`sync/atomic` | `std.Thread.Mutex`/`Condition` 等、`std.atomic` | `std::sync`、`sync::atomic` | `sync` | **扩展（已实现）** | 真实 OS 互斥/读写锁/原子整数与布尔、WaitGroup、Once（`begin`/`finish`）；内存序参数统一顺序一致，无独立条件变量对象 |
| 通道与消息传递 | 无标准通道 | 语言内建 channel | 无标准库通道（可用同步原语构造） | `std::sync::mpsc` | 语言 `Channel<T>` + `channel` | **扩展（已实现）** | 语言级无缓冲 `Channel<T>`、`.send`/`.receive`、`wait for any` 已实现；库模块另提供泛型缓冲通道与阻塞/非阻塞收发、关闭与清空，阻塞等待通过让出运行时锁的轮询推进 |
| 异步/Future、任务调度与上下文取消 | 无 | `context`、goroutine/`select` | `std.Io` 的异步与取消能力（按 0.17 接口） | `std::future`/`std::task`（无内置执行器），无标准取消协议 | 无核心异步模型 | 非目标 | X 以 `concurrently`/通道为语言并发方向；不引入 Future 抽象或通用异步运行时 |
| TCP/UDP、地址与 DNS | 无标准套接字（POSIX/Winsock 等 OS API） | `net`、`net/netip` | `std.Io.net` | `std::net` | `network` | **扩展（已实现）** | IPv4/IPv6、DNS、TCP 与 UDP 套接字、超时与错误映射；不包含 TLS 与高层协议 |
| URL 解析 | 无 | `net/url` | `std.Uri` | 无标准库 URL 类型 | `http`/`network` 的 URL 支持 | **扩展（已实现）** | `http.Url` 解析、格式化与请求目标生成；不自动跟随重定向 |
| HTTP 客户端/服务端 | 无 | `net/http` 及 `cgi`/`httptest` 等子包 | `std.http` | 无标准库 HTTP | `http`、`nethttp`、`httputil`/`httptest`/`httptrace`/`cgi`/`fcgi`/`websocket`/`multipart` 等 | **扩展（已实现受限子集）** | HTTP/1.1 消息解析/序列化、Content-Length/chunked、流式读写、并发/TLS 服务端与客户端、HTTP/1.1 客户端 idle keep-alive 连接池、HTTP/2 受限子集、WebSocket、Cookie/重定向/反向代理/测试栈；无 HTTP/1 服务端 keep-alive、HTTP/2 多路复用/push、完整路由/模板与完整代理生态 |
| TLS、证书与 PKI | 无 | `crypto/tls`、`crypto/x509` | `std.crypto.tls`（有限范围） | 无标准库 TLS/PKI | `tls`、`x509`、`pkix`、`tls_ech`、`tls_session`、`tls_quic`（扩展） | **扩展（已实现受限子集）** | 自包含 TLS 1.3 客户端/服务端、系统根证书池（Windows Crypt32 Root 存储通过纯 X `winffi` 枚举）、RSA-PSS/ECDSA 验签与签名、X.509/PKIX/ASN.1 DER/PEM、ECH RFC 9849、TLS 1.3 客户端证书认证、TLS-over-QUIC 内存传输握手；0-RTT 恢复与完整 QUIC/HTTPS 生态不在范围 |
| 安全随机数 | 无标准 API（操作系统随机源） | `crypto/rand` | `std.crypto.random` | 无标准库安全随机 API | `crypto.random_bytes` | **扩展（已实现）** | 通过纯 X `winffi` 极简 FFI/内存原语调用操作系统随机源（BCryptGenRandom / POSIX `/dev/urandom`），无专用随机运行时原语；失败返回错误，不退化为固定种子 |
| 密码学散列、HMAC、KDF、对称加密与签名 | 无标准库密码学 | `crypto/*`（sha、hmac、hkdf、pbkdf2、aes、cipher、ed25519、rsa、ecdsa、mlkem 等） | `std.crypto`（hash、aead、sign、key exchange 等） | 无标准库密码学 | `crypto`、`aes`、`des`、`rsa`、`ecdsa`、`ed25519`、`x25519`、`mlkem`、`mldsa`、`hpke`、`tls` 等 | **扩展（已实现）** | 自包含实现 SHA-3/SHAKE/cSHAKE（Keccak）、SHA-2 族、SHA-1、MD5、HMAC、HKDF、PBKDF2、常量时间比较/选择/XOR、AES（含 CBC/GCM AEAD）、DES/3DES、RC4、ChaCha20/Poly1305、RSA PKCS#1 v1.5、ECDSA P-256/P-384/P-521（含到 ECDH 的全曲线转换）、Ed25519、X25519、ML-KEM/ML-DSA、HPKE、TLS 1.3（含 ECH 与客户端证书认证）及 X.509/ASN.1；以公开测试向量验证，零第三方依赖；不声明未经形式化证明的密码学安全保证 |
| 压缩与解压 | 无标准库压缩 | `compress/flate`、`gzip`、`zlib`、`bzip2`、`lzw` | `std.compress` | 无标准库压缩 | `compression`、`flate`、`gzip`、`zlib`、`bzip2`、`lzw`、`tar`、`zip` 等（扩展） | **扩展（已实现受限子集）** | 自包含 DEFLATE/zlib/gzip 压缩/解压、bzip2 解压、LZW、TAR/ZIP 归档读写、校验和与输出上限；ZIP writer 的少量兼容方法为简化实现，分卷/加密归档不在范围 |
| 邮件、SMTP、RPC 与其他网络协议 | 无 | `net/mail`、`net/smtp`、`net/rpc`、`net/textproto`、`mime/*` | 无对应顶层模块 | 无标准库对应 | `mail`、`smtp`、`rpc`、`jsonrpc`、`textproto`、`mime`、`multipart`、`qprint`（扩展） | **扩展（已实现受限子集）** | 纯算法解析/编码/协议核心子集与基础收发；不提供完整邮件投递代理、完整 RPC 服务生态或 MIME 内容转换 |

### 2.6 测试、日志、命令行与工具/运行时边界

| 能力 | C23 | Go 1.27 | Zig 0.17 | Rust 1.99 | X 设计 | 状态 | 说明 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 测试框架与断言 | `<assert.h>`，运行器靠外部 | `testing` 及 `testing/*` 辅助包 | `std.testing` | `#[test]`/`assert!` 与内建测试框架 | `testing` + 未来 `x test` | 合并 | 断言库先落地；发现/运行/过滤属于工具链规划 |
| 日志 | 无标准日志 | `log`、`log/slog`、`log/syslog` | `std.log` | 无标准库日志（外部 `log`/`tracing`） | `logging` | 合并 | 轻量、显式 Writer；不复制生态 handler 体系；`syslog` 属平台扩展 |
| 命令行选项解析 | `argv`；`getopt` 非 ISO C 标准 | `flag` | `std.process` 提供参数，无完整解析器 | `std::env::args`，无标准解析器 | `command_line` | 合并 | 声明式 `OptionSpec`、可读帮助文本；不处理 shell 展开 |
| 运行时诊断、panic 与回溯 | `<assert.h>`、`<signal.h>`，无标准回溯 | `runtime/debug`、panic | `std.debug` 与 panic 诊断 | `std::panic`、`std::backtrace` | 运行时 panic 诊断 | 调整 | 基础错误信息与调用位置属运行时；可捕获/格式化的回溯为后续工具链能力 |
| 性能剖析、指标、跟踪与调试转储 | 无 | `runtime/pprof`、`runtime/metrics`、`runtime/trace`、`expvar` | `std.debug`、`std.valgrind`、`std.Progress` | 无标准库剖析器（工具链/外部） | `profile`、`rpprof`、`rmetrics`、`rtrace`、`rdebug`、`progressx`、`goexpvar` 等（扩展） | **扩展（已实现受限子集）** | 自包含采样/记录/格式化与运行时查询子集；不替代外部性能剖析工具链 |
| 反射、元编程与编译期求值 | 无标准反射 | `reflect`、`go/*` 工具链包 | `std.meta`、`comptime`、`@Type` 等 | 无反射；宏由外部 crate 提供 | 无 | 非目标 | X 以显式类型与代码为主；不提供任意反射/编译期执行 |
| FFI、系统调用与平台专属接口 | C 标准本身；平台行为依编译器/OS | `syscall`、`unsafe`、`plugin`、`os/user` 等 | `std.c`、`std.posix`、`std.os.windows`、`std.dynamic_library` | `std::ffi`、`std::os`、`unsafe` | 无核心 FFI 模块；平台信息在 `os` | 非目标 | 核心不承诺 C ABI 或系统调用直通；将来如设计 FFI 必须单独标注不安全边界 |
| 数据库、模板、HTML、图像、MIME、索引等生态包 | 无 | `database/sql`、`html`、`html/template`、`text/template`、`image/*`、`mime/*`、`embed`、`index/suffixarray`、`plugin`、`unique`/`weak`/`structs` 等 | `std.Build`、`std.zig`/`std.zon`、`std.pie`/`std.spirv`/`std.wasm`、`std.SemanticVersion`、`std.Target`、`std.enums` 等 | 无对应标准库领域包 | `sql`、`html`/`htmltmpl`/`gotmpl`、`image`/`gif`/`jpeg`/`draw`/`palette`、`mime`、`suffixarray`、`goast`/`goparser`/`goprinter`/`gotypes`、`zigbuild`/`zig` 等（扩展） | **扩展（部分实现受限子集）** | 提供与 Go/Zig 标准库领域包名称/行为对应的自包含子集与 API 形状（引擎/解释器、工具链数据模型等不完整）；核心不承诺完整工具链与生态包，需要时独立演进 |
| 包管理与构建系统 | 无 | Go 工具链与模块系统（非 `go list std` 库） | `std.Build` 与构建脚本 | Cargo（Rust 发行工具链，非 `std`） | 无 | 非目标 | X 语言工具链与包系统另行设计，不混入标准库 |
| 内存分配器、所有权与智能指针 | `malloc`/`free`/`realloc`（`<stdlib.h>`） | GC 运行时（`runtime` 内部） | `std.heap`、`Allocator`、`ArenaAllocator` 等 | `Box`/`Rc`/`Arc`/`Cow`、`alloc` 与借用规则 | GC 内存 + 显式关闭操作系统资源 | 调整 | 不照搬手动分配、逐容器分配器参数或所有权类型；资源生命周期见设计文档 3.1 与 6.6 |

## 3. X 模块反查表

本表确保每个设计模块都能追溯到来源能力或明确的“新增能力”理由；状态与第 2 节一致。模块按领域层级存放在 `stdlib/core/{lang,math,text,data,encoding,algorithms}/`、`stdlib/platform/{io,fs,os,process,time,sync,net}/` 与 `stdlib/ext/{crypto,tls,http,compression,debug,image,arch,database,system,compat-c,compat-go,compat-zig,compat-rust}/`（当前共 457 个模块，其中 45 个为设计基线模块，其余为逐项 API 覆盖新增模块，完整清单见 [stdlib/README.md](../stdlib/README.md)）；编译器加载器兼容旧平铺布局 `stdlib/<模块名>.x` 与各层平铺位置，并在 `core/`、`platform/`、`ext/` 下递归按唯一基础文件名搜索，支持限定路径导入。逐项 API 对应与平台/硬件适配说明见 [api-coverage/README.md](api-coverage/README.md)。

| X 模块 | 层级 / 状态 | C23 来源 | Go 1.27 来源 | Zig 0.17 来源 | Rust 1.99 来源 | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| `errors` | 基础 / **已实现** | `<errno.h>`（调整） | `errors`、`panic`/`recover` 边界 | error sets | `core::result`、`std::error`、`Option` | 统一错误值与 `Result`/`Option` 契约 |
| `limits` | 基础 / **已实现** | `<limits.h>`、`<float.h>`、`<stdint.h>` | 基本类型与 `math` 常量 | 类型宽度与 `std.math` 常量 | 原始类型关联常量 | 平台无关常量；不照搬 ABI 宏 |
| `stdint` | 基础 / **已实现** | `<stdint.h>` | 基本整数类型（无独立包） | 内建整数类型 | 原始整数类型 | 定宽整数类型名与常量别名，统一映射到 X 64 位有符号 `integer`（二进制补码位模式语义） |
| `math` | 基础 / **已实现** | `<math.h>`、`<tgmath.h>`、`<stdckdint.h>`、`<stdbit.h>`（部分；位操作见 `bits`、复数见 `complex`） | `math`、`math/bits`（见 `bits`）、`math/cmplx`（见 `complex`） | `std.math`、内建溢出/位运算 | `f32`/`f64` 方法、整数 checked/wrapping/saturating | 实数数学（纯 X IEEE binary64）、浮点分类、整数检查/回绕/饱和算术；按 C 优先级提供 `fmax`/`fmin`/`fabs` 并对齐 `max`/`min` NaN 规则 |
| `complex` | 基础 / **已实现** | `<complex.h>` | `math/cmplx` | `std.math.complex` | 无标准库复数（外部 crate） | `Complex` 记录及四则、共轭、模/辐角、指数/对数/三角/双曲等复数运算 |
| `fenv` | 基础 / **已实现** | `<fenv.h>`（受限子集） | 无直接对应（`math` 无浮点环境） | 无顶层对应 | 无标准库浮点环境 | 浮点舍入模式与异常标志的受限子集，经平台 libm 支撑 |
| `random` | 基础 / **已实现** | `<stdlib.h>` 的 `rand`/`srand`（调整） | `math/rand/v2` | `std.Random` | 无标准 PRNG（新增显式模块理由） | 显式状态确定性 PRNG；安全随机归 `crypto` |
| `format` | 基础 / **已实现** | `<stdio.h>` 数值格式化（调整） | `fmt`、`strconv` | `std.fmt` | `std::fmt` | 区域无关、函数式数值格式化 |
| `parse` | 基础 / **已实现** | `<stdlib.h>` 的 `strto*`（调整） | `strconv`、`fmt.Sscanf` | `std.fmt.parseInt`/`parseFloat` | `str::parse`/`FromStr` | 严格解析并返回 `Result` |
| `strings` | 基础 / **已实现** | `<string.h>`、`<ctype.h>`、`<wchar.h>` | `strings`、`unicode` | `std.mem`、`std.ascii`、`std.unicode` | `str`/`String` | 标量字符串操作、填充、构建器 |
| `bytes` | 基础 / **已实现** | `<string.h>`/缓冲区惯用法（调整） | `bytes`、`bufio` | `[]u8`、`std.ArrayList(u8)` | `Vec<u8>` | 新增可变 `Bytes` 类型与 UTF-8 转换契约 |
| `unicode` | 基础 / **已实现** | `<ctype.h>`、`<wctype.h>`、`<uchar.h>`（从 locale 调整） | `unicode` | `std.unicode` | `char` 方法与 Unicode 表 | Unicode 16.0.0 固定数据表：类别、分类、简单大小写映射与大小写折叠；不含字素簇分割 |
| `utf8` | 基础 / **已实现** | `<uchar.h>`/`<wchar.h>`（调整） | `unicode/utf8` | `std.unicode`、`std.utf` | `str`/`char` UTF-8 方法 | 严格 UTF-8 校验与标量编解码 |
| `binary` | 基础 / **已实现** | `<stdint.h>` 手写字节序（调整） | `encoding/binary` | `std.mem.readInt`/`writeInt`、`std.leb128` | 整数字节序方法 | 大小端定宽整数/浮点与 varint 编解码，越界返回错误 |
| `bits` | 基础 / **已实现** | `<stdbit.h>`（C23 位操作/位计数）、`<stdint.h>` | `math/bits` | 内建位运算、`std.math` | 整数位方法（`count_ones`/`leading_zeros` 等） | 可移植 64 位位运算：前导/尾随零、位宽、位计数、旋转、反转与定宽辅助 |
| `hex` | 基础 / **已实现** | 无标准编码器 | `encoding/hex` | `std.fmt` 十六进制格式化/解析 | 无标准模块（新增常用能力） | 十六进制文本/字节转换 |
| `base64` | 基础 / **已实现** | 无标准实现 | `encoding/base64` | `std.base64` | 无标准实现（新增常用能力） | RFC 4648 标准/URL 安全字母表 |
| `hash` | 基础 / **已实现** | 无标准校验和 | `hash`、`crc32`/`crc64`/`adler32`/`fnv`/`maphash` | `std.hash` | `std::hash`（非摘要） | 非密码学校验和与通用散列 |
| `regex` | 基础 / **已实现** | 无标准正则 | `regexp`、`regexp/syntax` | 无顶层正则 | 无标准库正则 | 现有 X 模块；编译版等为演进计划 |
| `bigint` | 基础 / **已实现** | 无标准大整数 | `math/big`（`Int`） | `std.math.big` | 无标准大整数 | 现有 X 模块；补充幂/最大公约数等为计划 |
| `collections` | 基础 / **已实现** | 无标准容器 | `container/heap`、`container/list`、`container/ring` | `std.Deque`、`PriorityQueue`、`Treap`、`bit_set`、`buf_set` 等 | `VecDeque`、`BinaryHeap`、`LinkedList`、`BTreeMap`/`HashSet` | `Set`/`Deque`/`PriorityQueue`/`SortedMap`/`BitSet`；通用值比较，回调比较器尚未迁移实现 |
| `lists` | 基础 / **已实现** | 数组、`qsort`/`bsearch`（调整） | `slices`、内建 slice | `std.mem`、`ArrayList` | 切片与 `Vec` 方法 | 列表查询、复制、重排辅助 |
| `maps` | 基础 / **已实现** | 无标准映射 | 内建 map、`maps` | `std.HashMap`、`AutoHashMap`、`StringHashMap` 等 | `HashMap`、`BTreeMap` | 映射查询、复制、合并、快照 |
| `sort` | 基础 / **已实现** | `qsort`/`bsearch`（调整） | `sort`、`slices`、`cmp` | `std.sort`、`std.mem` | 切片排序/二分查找、`std::cmp` | 稳定排序与比较器契约；`sort.by` 回调式 API 尚未迁移实现 |
| `iterators` | 基础 / **已实现** | 手写循环 | `iter`、slice/map 辅助 | `for`/`std.mem` | `std::iter` | 显式 `Iterator<T>`、范围、枚举、zip 与回调适配器 map/filter/filter_map/fold/reduce/any/all/find/position/take_while/skip_while/step_by/for_each |
| `json` | 基础 / **已实现** | 无标准 JSON | `encoding/json`、`json/v2`、`jsontext` | `std.json` | 无标准库 JSON | 严格解析，保留数字词法与字段顺序，格式化输出；无反射式泛型序列化 |
| `csv` | 基础 / **已实现** | 无标准 CSV | `encoding/csv` | 无顶层 CSV | 无标准库 CSV | RFC 4180 风格解析与格式化，可配置分隔符与行尾 |
| `testing` | 基础 / **已实现** | `<assert.h>` | `testing` 及子包 | `std.testing` | 内建测试框架、`assert!` | 轻量断言；测试运行器待工具链 |
| `io` | 平台 / **已实现** | `<stdio.h>`（调整） | `io`、`bufio`、`io/fs` | `std.Io`、`std.fs.File` | `std::io` | 显式句柄读写、`BufferedReader`/`BufferedWriter`、标准流、行读取与复制 |
| `filesystem` | 平台 / **已实现** | `<stdio.h>`/`<stdlib.h>` 部分 + OS API | `os`、`io/fs` | `std.fs` | `std::fs` | 文件/目录/元数据/复制/改名/临时文件；`exists` 纯 X 复用元数据；句柄显式关闭 |
| `path` | 平台 / **已实现** | 无标准路径库 | `path`、`path/filepath` | `std.fs.path` | `std::path` | Windows/POSIX 路径规则与显式风格函数；不解析符号链接 |
| `os` | 平台 / **已实现** | `argv`、`<stdlib.h>` 的 `getenv`/`exit`/`system` | `os` | `std.process`、`std.os` | `std::env`、`std::process` 部分 | 参数、环境、目录、平台信息与退出；`home_directory`/`temporary_directory` 为纯 X 环境组合 |
| `process` | 平台 / **已实现** | `<stdlib.h>` 的 `system` + OS API | `os/exec` | `std.process` | `std::process` | `process.run` 按参数数组启动、管道捕获与退出状态；`process.shell` 显式经 shell |
| `time` | 平台 / **已实现** | `<time.h>` | `time`、`time/tzdata` | `std.time`、`std.tz` | `std::time`（无日历/时区） | `Duration`/`Instant`/`DateTime`、单调与墙上时钟、本地时区偏移、ISO 8601；`utc_parts` 纯 X proleptic Gregorian 转换；无 IANA tzdata |
| `command_line` | 平台 / **已实现** | `argv`（无标准解析器） | `flag` | `std.process` 参数（无完整解析器） | `std::env::args`（无标准解析器） | 声明式选项、长短名、可重复值、`--` 与用法生成，不依赖闭包 |
| `logging` | 平台 / **已实现** | 无 | `log`、`log/slog`、`log/syslog` | `std.log` | 无标准库日志（新增基础设施） | 显式 Writer 的 logfmt 风格输出、级别过滤与可选 UTC 时间戳；无 syslog |
| `sync` | 扩展 / **已实现** | `<threads.h>`、`<stdatomic.h>` | `sync`、`sync/atomic` | `std.Thread.Mutex`/`Condition`、`std.atomic` | `std::sync`、`sync::atomic` | 真实 OS 互斥/读写锁/原子整数与布尔、WaitGroup、Once；内存序统一顺序一致，无独立条件变量对象 |
| `thread` | 扩展 / **已实现** | `<threads.h>` | goroutine/`runtime`（调整） | `std.Thread` | `std::thread` | 当前线程 ID、让出、可用并行度与休眠；`threadx` 提供 spawn/join/detach 线程句柄；语言 `concurrently` 已实现（OS 线程 + 可重入全局锁 + 跨线程 GC 根扫描） |
| `channel` | 扩展 / **已实现** | 无标准通道 | 内建 channel | 无标准库通道（同步原语构造） | `std::sync::mpsc` | 泛型缓冲通道、关闭/清空/容量与阻塞/非阻塞收发；语言级 `Channel<T>` 已实现，库通道阻塞等待会释放运行时锁，支持并发任务协作 |
| `network` | 扩展 / **已实现** | 无标准套接字（OS API） | `net`、`net/netip` | `std.Io.net` | `std::net` | IPv4/IPv6（`parse_ip` 纯 X 解析/规范化）、DNS、TCP 与 UDP、超时与半关闭；不含 TLS 与高层协议 |
| `http` | 扩展 / **已实现受限子集** | 无 | `net/http` 及子包（受限子集） | `std.http`（缩小） | 无标准库 HTTP | URL/编码、HTTP/1.1 与受限 HTTP/2、流式读写、TLS/ECH、客户端 keep-alive 池、WebSocket 与 HTTP 配套模块；无 HTTP/1 服务端 keep-alive、HTTP/2 多路复用/push、完整路由/模板 |
| `crypto` | 扩展 / **已实现受限子集** | 无标准密码学 | `crypto/rand`、`crypto/sha*`、`hmac`、`aes` 等（受限子集） | `std.crypto.random`、`std.crypto`（范围缩小） | 无标准库密码学 | 自包含 SHA-1/SHA-2/SHA-3、MD5、HMAC、HKDF、PBKDF2、安全随机（纯 X FFI 系统随机源）与常量时间辅助；同目录配套模块提供 AES/DES/RC4/ChaCha20、RSA/ECDSA/Ed25519/X25519、ML-KEM/ML-DSA、HPKE 与 TLS/X.509/ECH 受限协议实现 |
| `compression` | 扩展 / **已实现受限子集** | 无标准压缩 | `compress/flate`、`gzip`、`zlib`、`bzip2`、`lzw` 等 | `std.compress` | 无标准库压缩 | 自包含 DEFLATE/zlib/gzip 压缩/解压、bzip2 解压、LZW、TAR/ZIP 归档、校验和与输出上限；完整 bzip2 压缩/归档分卷/加密不在范围 |
| `xml` | 扩展 / **已实现** | 无 | `encoding/xml`（范围缩小） | 无顶层标准 XML | 无标准库 XML | 受限 XML 1.0 解析/序列化、CDATA/注释/字符引用；禁用 DTD 与外部实体，无命名空间解析 |
| `signal` | 扩展 / **已实现** | `<signal.h>` | `os/signal` | `std.posix`/`std.os` 信号接口 | 无标准库信号 | 安装/忽略/恢复默认与轮询待处理标志；无回调/通道通知 |

## 4. 四语言标准库条目索引

本节给出逐语言的归类索引，说明每个来源范围如何落到第 2、3 节的决定；它不改变第 2 节的逐域契约。说明：以下各条保留最初的设计分类（核心/非目标），而在逐项 100% API 对应实现阶段，`stdlib/ext/` 的兼容族（`compat-c`、`compat-go`、`compat-zig`、`compat-rust`）及扩展模块已为原先标注“非目标/延后”的许多条目提供了名称与语义对应的受限子集（自包含实现，零第三方依赖）；最新的模块清单、状态与限制以第 3 节反查表、`stdlib/README.md` 与模块源码注释为准。

### 4.1 C23 头文件

| C23 头文件 | 能力 | X 去向 / 决定 |
| --- | --- | --- |
| `<assert.h>` | 诊断断言 | `testing` 与运行时断言，状态“合并” |
| `<complex.h>` | 复数 | `complex`，状态“覆盖”（已实现 `Complex` 记录与常用运算） |
| `<ctype.h>` | 字符分类（受 locale 影响） | `unicode`/`strings`，状态“调整” |
| `<errno.h>` | 错误码与全局错误状态 | `errors` 的 `Result` 与错误码映射，状态“调整” |
| `<fenv.h>` | 浮点环境/舍入模式 | `fenv` 受限子集（浮点舍入模式与异常标志），状态“扩展（已实现）”；不暴露全局浮点环境控制的完整语义 |
| `<float.h>` | 浮点限制 | `limits`，状态“合并” |
| `<inttypes.h>` | 定宽整数格式/转换 | `limits`、`format`、`parse`，状态“合并” |
| `<iso646.h>` | 替代运算符宏 | 非目标；X 直接使用英文 `and`/`or`/`not` 等关键字 |
| `<limits.h>` | 整数/字符限制 | `limits`，状态“合并” |
| `<locale.h>` | 区域设置 | 非目标（核心）；格式化规定为区域无关，文本处理按固定 Unicode |
| `<math.h>` | 实数数学 | `math`，状态“合并” |
| `<setjmp.h>` | 非局部跳转 | 非目标；错误模型为 `Result` 与 panic，不提供 `setjmp`/`longjmp` |
| `<signal.h>` | 信号 | `signal` 扩展，状态“扩展（已实现）” |
| `<stdalign.h>` | 对齐 | 语言/运行时内存布局，不属于用户标准库 API |
| `<stdarg.h>` | 变参 | 编译器内建机制；X 标准库不鼓励变参函数，采用列表/命名参数，非目标为公开 API |
| `<stdatomic.h>` | 原子操作 | `sync` 原子类型，状态“扩展（已实现）” |
| `<stdbit.h>` | 位操作/位计数（C23） | `bits`（已实现）与核心位运算/`math`/`binary` 辅助，状态“覆盖” |
| `<stdbool.h>` | 布尔 | 语言基本类型 `boolean`，无需模块 |
| `<stdckdint.h>` | 检查算术（C23） | `math` 的 `checked_*`，状态“合并” |
| `<stddef.h>` | 尺寸/偏移/nullptr | 语言类型与运行时；无独立模块 |
| `<stdint.h>` | 定宽整数类型 | `stdint`（类型名别名）、`limits` + `binary`/`bits` 显式编码，状态“调整” |
| `<stdio.h>` | 标准输入输出与文件 | `io`、`filesystem`、`format`，状态“调整” |
| `<stdlib.h>` | 内存、转换、随机、进程/退出 | GC 内存（非目标公开分配器）；`parse`、`random`、`os`、`process`，状态“调整” |
| `<stdnoreturn.h>` | 不返回标注 | 语言/编译器标注，无模块 |
| `<string.h>` | 字符串/字节操作 | `strings`、`bytes`、`utf8`，状态“调整” |
| `<tgmath.h>` | 泛型数学宏 | `math`，状态“合并” |
| `<threads.h>` | 线程/互斥/条件 | `thread`、`sync`，状态“扩展（已实现）” |
| `<time.h>` | 时间/日历 | `time`，状态“合并/调整” |
| `<uchar.h>` | UTF-16/UTF-32 字符转换 | `unicode`/`utf8` 的 UTF-8 核心与字符转换；UTF-16/32 延后，状态“调整” |
| `<wchar.h>` | 宽字符字符串与 I/O | `unicode`/`strings`（按固定 Unicode 调整）；不直接暴露平台宽字符宽度，状态“调整” |
| `<wctype.h>` | 宽字符分类 | `unicode`，状态“调整” |

### 4.2 Go 1.27 公开包（按能力归并）

- **基础/错误/数值**：`errors` -> `errors`；`cmp` -> `sort`/`lists` 的比较约定；`math` -> `math`；`math/bits` -> `bits`（已实现位操作/位计数）；`math/big` -> `bigint`（`Rat`/`Float` 非目标）；`math/cmplx` -> `complex`（已实现）；`math/rand`、`math/rand/v2` -> `random`；`structs` -> 非目标；`iter` -> `iterators`（已实现显式迭代器与回调式适配器）。
- **文本/字节/编码**：`bufio` -> `io`；`bytes` -> `bytes`；`strings` -> `strings`；`unicode`、`unicode/utf8` -> `unicode`/`utf8`；`unicode/utf16` -> 延后扩展；`regexp`、`regexp/syntax` -> `regex`；`strconv` -> `parse`/`format`；`encoding/hex` -> `hex`；`encoding/base64` -> `base64`；`encoding/base32`、`encoding/ascii85` -> 非目标（核心外编码）；`encoding/binary` -> `binary`；`encoding/json`、`encoding/json/v2`、`encoding/json/jsontext` -> `json`；`encoding/csv` -> `csv`；`encoding/xml` -> `xml`（已实现受限子集）；`encoding/asn1`、`encoding/pem`、`encoding/gob` -> 非目标；`hash`、`hash/crc32`、`hash/crc64`、`hash/adler32`、`hash/fnv`、`hash/maphash` -> `hash`；`text/scanner`、`text/tabwriter`、`text/template`、`text/template/parse` -> 非目标/工具链。
- **集合与算法**：`slices` -> `lists`/`sort`；`maps` -> `maps`；`sort` -> `sort`；`container/heap`、`container/list`、`container/ring` -> `collections`。
- **I/O/文件/OS/时间**：`io`、`io/fs`、`io/ioutil`（旧包） -> `io`/`filesystem`；`os` -> `os`/`filesystem`；`path`、`path/filepath` -> `path`；`os/exec` -> `process`；`os/signal` -> `signal`（已实现轮询标志子集）；`os/user` -> 非目标；`time` -> `time`；`time/tzdata` -> 延后扩展；`flag` -> `command_line`；`log`、`log/slog` -> `logging`；`log/syslog` -> 非目标/平台扩展。
- **测试/诊断**：`testing` 及 `testing/fstest`、`testing/iotest`、`testing/quick`、`testing/slogtest`、`testing/synctest`、`testing/cryptotest` -> `testing` 基础断言，其余测试辅助已由扩展兼容模块 `gofstest`/`goiotest`/`goquick`/`goslogtest`/`synctest` 等提供受限子集；`log/slog` 已归日志并补充 `slog`；`debug/*`、`runtime/debug`、`runtime/metrics`、`runtime/pprof`、`runtime/trace`、`runtime/coverage`、`expvar` -> 扩展模块 `elf`/`pe`/`macho`/`dwarf`/`plan9obj`/`rdebug`/`rpprof`/`rmetrics`/`rtrace`/`goexpvar` 提供受限子集，完整工具链剖析仍非核心目标。
- **并发/网络/加密/压缩**：`sync`、`sync/atomic` -> `sync`（已实现）；`context` -> `context` 受限子集与 `concurrently`/通道的语言级方向（不引入通用异步运行时）；`net`、`net/netip` -> `network`（已实现）；`net/url` -> `http`/`network` 的 URL 支持（已实现）；`net/http` 及 `cgi`、`cookiejar`、`fcgi`、`httptest`、`httptrace`、`httputil`、`pprof` -> `http`/`nethttp` 及配套模块的受限子集（已实现）；`net/mail`、`net/smtp`、`net/rpc`、`net/rpc/jsonrpc`、`net/textproto`、`mime`、`mime/multipart`、`mime/quotedprintable` -> `mail`/`smtp`/`rpc`/`jsonrpc`/`textproto`/`mime`/`multipart`/`qprint` 受限子集（已实现）；`crypto/*` -> `crypto` 及同目录专用模块（已实现受限子集：散列/HMAC/KDF/AEAD/AES/DES/ChaCha20/RC4/RSA/ECDSA/Ed25519/X25519/ML-KEM/ML-DSA/HPKE），`crypto/tls`、`crypto/x509` -> `tls`/`x509`/`pkix`/`tls_ech`/`tls_session`/`tls_quic` 受限子集（已实现）；`compress/*` -> `compression`/`flate`/`gzip`/`zlib`/`bzip2`/`lzw`（已实现受限子集）；`archive/tar`、`archive/zip` -> `tar`/`zip` 受限子集（已实现，ZIP writer 少量兼容方法简化）。
- **工具/元数据/领域包**：`go/*`、`reflect`、`unsafe`、`syscall`、`plugin`、`embed`、`database/sql`、`database/sql/driver`、`html`、`html/template`、`image/*`、`index/suffixarray`、`mime/*`、`net/http/*` 生态、`unique`、`weak`、`uuid`、`expvar`、`log/syslog` 等 -> 核心设计仍非目标；扩展/兼容层已提供名称与行为对应的自包含受限子集（如 `goast`/`goparser`/`goprinter`/`goreflect`/`gotypes`/`goembed`/`sql`/`html`/`htmltmpl`/`image`/`gif`/`jpeg`/`suffixarray`/`mime`/`guuid`/`goexpvar`/`user` 等，完整引擎/生态仍不承诺）。
- **C 与 Go 边界说明**：Go 的 `Goroutine`/channel 是语言运行时的一部分，X 将其语言级并发设计映射到扩展层的 `thread`/`channel` 与 `concurrently`，不把 Go 调度器细节复制到标准库。

### 4.3 Zig 0.17.1 标准库领域（本机 `lib/std` 目录核对）

- **数学/数值/散列**：`std.math` -> `math`；`std.leb128` -> `binary`；`std.hash` -> `hash`；`std.Random` -> `random`；`std.crypto`（含 `std.crypto.random`、`std.crypto.tls` 等）-> `crypto` 有限原语，TLS 非目标/延后。
- **内存/文本/编码**：`std.mem` -> `strings`/`bytes`/`lists`；`std.ascii`、`std.unicode` -> `unicode`/`utf8`；`std.fmt` -> `format`/`parse`；`std.base64` -> `base64`；`std.json` -> `json`；`std.Io`、`std.Io.Reader`/`Writer` -> `io`；`std.Uri` -> URL（`http`/`network` 已实现）。
- **容器/排序**：`array_list`、`multi_array_list` -> 核心列表/`lists`；`hash_map`、`array_hash_map`、`static_string_map`、`buf_map`、`buf_set` -> 核心映射/`collections`/`maps`；`deque`、`priority_queue`、`priority_dequeue`、`treap`、`DoublyLinkedList`、`SinglyLinkedList`、`BitStack`、`bit_set`、`heap` -> `collections`；`sort` -> `sort`；`enums`/`meta`/`simd`/`lang` -> 语言内建/非目标（标准库元编程与 SIMD 不复制）。
- **文件/OS/进程/时间/日志**：`std.fs` -> `filesystem`/`path`；`std.process`、`std.os`、`std.posix` -> `os`/`process`（平台细节归运行时）；`std.time`、`std.tz` -> `time`；`std.log` -> `logging`；`std.testing` -> `testing`；`std.Thread`、`std.atomic`、`std.Io.Threaded`/`RwLock`/`Semaphore` 等 -> `thread`/`sync`（已实现受限子集）。
- **网络/HTTP/并发**：`std.Io.net` -> `network`（已实现）；`std.http` -> `http` 受限子集（已实现）；`std.Io` 的异步/取消等能力 -> 非目标（不引入通用异步运行时）。
- **压缩/归档/工具链**：`std.compress` -> `compression`（已实现）；`std.tar`、`std.zip` -> 非目标；`std.Build`、`Build.zig`、`std.zig`、`std.zon`、`std.Target`、`std.SemanticVersion`、`std.pie`、`std.spirv`、`std.wasm`、`std.dwarf`/`std.elf`/`std.coff`/`std.macho`/`std.pdb`、`std.debug`、`std.valgrind`、`std.Progress`、`std.dynamic_library`、`std.c`、`std.c.zig` -> 非目标（工具链/平台/FFI）；`std.heap`/分配器模型 -> 不照搬，X 使用 GC。
- **Zig 特色说明**：Zig 的 `comptime`、显式分配器、构建脚本与跨目标编译内建在 X 中不直接对应；设计只吸收其能力（容器、I/O 抽象、Unicode、文件系统、压缩等），不引入编译期代码执行或逐容器分配器参数。

### 4.4 Rust 1.99.1 `std`/`core`/`alloc` 模块

- **`core` 基础**：基本类型、数组/切片、`str`/`char` -> 核心类型 + `limits`/`strings`/`unicode`；`option`、`result`、`error` -> 预置 `Option`/`Result` 与 `errors`；`fmt` -> `format`/`parse`；`iter` -> `iterators`（已实现显式迭代器）；`cmp` -> `sort`/`lists` 比较约定；`num` -> `math`/`limits`；`ops`、`convert`、`clone`、`default`、`marker`、`mem`、`ptr`、`borrow` -> 语言核心/GC 语义；`cell`、`pin`、`future`、`task` -> 非目标（无借用检查/异步模型）；`hash` -> `hash`（作为散列约定，不复制 SipHash 默认实现细节）；`panic`、`backtrace` -> 运行时诊断（调整）。
- **`alloc` 容器与字符串**：`vec` -> 核心列表/`lists`；`string` -> `strings`；`collections`（`BTreeMap`/`BTreeSet`/`BinaryHeap`/`LinkedList`/`VecDeque`/`HashMap`/`HashSet`）-> `collections`/`maps`（`HashSet`/`BTreeSet` 归 `Set`/`SortedMap` 语义）；`boxed`/`rc`/`sync::Arc`/`borrow::Cow` -> GC 引用与显式复制；不照搬所有权/共享计数类型。
- **`std` 平台/IO**：`io` -> `io`；`fs` -> `filesystem`；`path` -> `path`；`env`、`process` -> `os`/`process`；`time` -> `time`（Rust 核心无民用日历与时区，X 补足受限子集）；`thread`、`sync`（含 `mpsc`） -> `thread`/`sync`/`channel`（已实现受限子集）；`net` -> `network`（已实现）；`collections` -> 同 `alloc` 归属；`ffi`、`os`（平台专属扩展）、`any`、`unsafe`、`ptr`/`alloc`（手工内存 API） -> 非目标/由运行时承担；`hash` -> `hash`；`fmt`/`error`/`iter`/`num`/`string`/`str`/`slice` 与 `core`/`alloc` 归属一致。
- **Rust 特色说明**：Rust 的 trait/泛型迭代器、所有权借用、`Result` 错误传播和 trait 对象接口提供强静态保证，但 X 当前原型没有完整泛型/借用系统；X 吸收其“显式结果、类型化集合、迭代器友好接口”的设计方向，落地为 `Result`、`iterators`（显式迭代器子集）、`collections` 与 GC 模型，不宣称静态等价。Rust 标准库不含 JSON、HTTP、压缩、TLS、通用 PRNG、密码学与民用时区，这些在 X 中分别按 `json`、`http`（受限子集）、`compression`（受限子集）、`crypto`（有限原语）、`random`、`time` 处理，或列为非目标。

## 5. 维护与复核

- 基线工具链升级（例如 Go 1.28、Zig 0.18、Rust 1.100）时，先复核相应语言的官方包/模块清单，再更新本矩阵与[标准库设计](x-standard-library-design.md)的模块章节；不得只改版本号而不检查新增/移除能力。
- **并集与优先级复核**：本矩阵及实际 `stdlib/` 始终保持 C23、Go、Zig、Rust 标准库并集全部 457 个模块，不删除任何模块；任何命名/别名/语义冲突按 **C > Go > Zig > Rust** 仲裁（§1.1）。新增或调整 API 时须先核对核心模块是否已有高优先级来源的别名或语义，不得让低优先级来源覆盖 C 语义；平台/运行时原语新增须证明无法以纯 X 复用极简 `_runtime_ffi_*`/`_runtime_mem_*` 实现。
- 新增 X 标准库模块前，必须先在本矩阵中补充来源能力或“新增能力”理由、层级、状态和设计文档章节；未完成此步骤的模块不得进入 `stdlib/` 的已实现列表。
- 矩阵中的“延后/扩展”不等于永久排除；语言现已具备闭包/函数值、异常与基础并发模型，剩余前置条件主要是完整静态泛型/接口检查、标准库回调 API 迁移、任务取消与更高并发能力；条件具备时按设计文档第 9 节路线重新评估，并在本表中更新状态。已实现的扩展层模块仍保留明确的范围边界，范围外能力不因模块存在而视为已覆盖。
- 本矩阵不引入第三方库或许可负担；“参考”链接只用于核对版本与清单，不构成运行时或构建依赖。
- **形式化验证边界**：`formal/` 使用 Lean 4.37.1（仅核心库）对标准库中的纯算法、编码、格式解析、常量表与状态机契约给出模型和机器检查定理（当前 138 个 `Stdlib*.lean` 文件、26,587 个标准库定理，`lake build` 301 jobs 通过；详见 [formal/README.md](../formal/README.md) 与各 `ProofLedger*.md`）。这不是对 457 个模块全部函数/API 的逐项证明：操作系统/网络 I/O、FFI、加密安全归约、硬件指令与并发调度、运行时/编译器实现一致性等尚未形式化或仅作抽象假设，剩余缺口与源级发现在各账本中逐项列出。
