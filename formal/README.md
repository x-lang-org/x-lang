# XDesign — X 语言核心片段的形式化验证（Lean 4）

本目录是 X 语言从零设计（见 [../doc/x-language-from-scratch-design.md](../doc/x-language-from-scratch-design.md) 与 [../doc/x-language-from-scratch.ebnf](../doc/x-language-from-scratch.ebnf)）的 Lean 4 形式化模型。它不依赖 Mathlib，只使用 Lean 标准库，目标是用机器检查证明：

1. **可行性**：核心片段的类型检查器可判定、可靠且完备；求值尊重类型；大步骤语义保持类型；大步骤语义确定。
2. **图灵完备性**：任意图灵机的每条停机运行，都能被编译为一个类型正确的 X 核心程序并逐步精确模拟。
3. **表层语言语义（2026-12-20 扩展）**：值/记录/choice/函数递归/模式匹配/异常（`throw`/`try`/`catch`/`finally`）的 Lean 模型与关键定理，见 [LangProofs.md](LangProofs.md)。
4. **标准库纯算法与契约（2026-12-20/21 多轮扩充）**：错误/UTF-8/Base64/Hex/排序/位运算/大整数/二进制/校验和/字符串与字节/Unicode 文本转义/解析与格式化/序列化编码/数值扩展/集合与算法/校验与密码/路径时间网络解析，以及后续扩充的压缩归档、正则与文本引擎、XML/JSON/CSV、图像与调试/可执行格式、缓冲 I/O 与兼容层、网络/HTTP/邮件/WebSocket/URL/DNS 解析、TLS/X.509/ECH 记录、C/Go/Zig/Rust 兼容层纯函数与常量表、有界 FIFO 通道、可变字节缓冲区不变量、测试断言、进程环境/平台契约、Stage1 XIR 核心指令/槽位/标签良构与确定性渲染、C/Go/Zig/Rust 兼容小模块、binary16/binary128 浮点辅助、128 位整数辅助、文档链接/内存对齐/时间纪元/JSON-RPC/格式化、运行时错误状态/panic 契约、系统/调试/HTTP/平台小模块与 compat-zig/go/rust/core/crypto/arch/tls/sql/unicode/platform/debug 等深化模块的契约式模型与定理，见 [StdlibProofs.md](StdlibProofs.md) 及 137 个 `ProofLedger*.md`。这些证明覆盖的是模型中建模的纯算法、编码、常量表、状态机与契约；**不代表全部 455 个标准库模块的所有函数/平台调用均已形式化**（操作系统/FFI/网络 I/O/加密安全假设/硬件/并发调度/运行时交互等大量行为未建模或仅作抽象假设，缺口逐项列在各证明账本中）。

## 构建

```sh
cd formal
lake build
```

`lean-toolchain` 固定为 `leanprover/lean4:v4.37.1`。已在本机用 Lean 4.37.1 / Lake 5.0.0 完整构建通过（`lake build`，315 jobs），无 `sorry`、无 `admit`、无自定义公理；`XDesign.lean` 汇总导入全部 143 个 `Lang*`/`Stdlib*` 模块（5 个 `Lang*` + 138 个 `Stdlib*`，外加 `Stage1XIR`、`FTLCPipelineSoundness`、`GCFourAlgorithms`、`XIRInterpAndLowering`、`FTLCOptSoundnessFull`、`CodegenRuntimeSoundness`、`ToolchainDiagSoundness`、`DeCifiedBootstrapSoundness` 与原有 `Core`/`Turing`/`Feasibility`，`TM` 由 `Turing` 导入），共 **27,651 个 `theorem` 声明**（Round 3 证明模块合计 278 定理：FTLCPipelineSoundness 91 + GCFourAlgorithms 163 + XIRInterpAndLowering 24；Round 4 模块合计 613 定理：FTLCOptSoundnessFull 168 + CodegenRuntimeSoundness 76 + ToolchainDiagSoundness 70 + DeCifiedBootstrapSoundness 299）。构建输出中仅有 Lean 核心库的弃用/未使用 simp 参数/未使用变量/linter 风格警告，不影响证明检查。

检查公理依赖（可选）：

```sh
cat > /tmp/axioms.lean <<'EOF'
import XDesign
#print axioms XDesign.turing_complete
#print axioms XDesign.checkStmt_sound
#print axioms XDesign.checkStmt_complete
#print axioms XDesign.exec_preserves_types
#print axioms XDesign.exec_deterministic
EOF
lake env lean /tmp/axioms.lean
```

本机结果：`turing_complete`、`checkStmt_sound` 仅依赖 `[propext, Classical.choice, Quot.sound]`；`checkStmt_complete` 依赖 `[propext, Classical.choice]`；`exec_preserves_types` 依赖 `[propext]`；`exec_deterministic` 不依赖任何公理。

## 文件结构

| 文件 | 内容 |
| --- | --- |
| `XDesign.lean` | 汇总导入 |
| `XDesign/Core.lean` | 核心片段 AST、类型系统、类型检查器、大步骤操作语义 |
| `XDesign/Feasibility.lean` | 类型可靠性/完备性、类型保持、确定性等可行性定理 |
| `XDesign/TM.lean` | 图灵机模型（二段式自然数磁带编码、确定转移表、停机大步骤关系） |
| `XDesign/Turing.lean` | 从图灵机到核心程序的编译、模拟证明与 `turing_complete` |
| `XDesign/LangValues.lean` | 表层语言值类型、名义记录/choice 环境、运行期类型检查及可靠/完备性 `valHasType?_iff` |
| `XDesign/LangSyntax.lean` | 表层语言 AST（表达式、模式、语句、`when`、异常、函数声明、程序） |
| `XDesign/LangFunctions.lean` | 模式匹配、燃料索引 call-by-value 求值器（函数/递归）、确定性、`fact`/`sum2` 示例 |
| `XDesign/LangRecords.lean` | `type T named n` 契约、记录/choice 匹配约束、`when` 首匹配与守卫语义 |
| `XDesign/LangExceptions.lean` | `try`/`catch`/`finally`/`throw` 展开律、清理覆盖规则与异常示例 |
| `XDesign/StdlibErrors.lean` | `errors`/`Option`/`Result` 组合子与错误种类编解码定律 45 定理 |
| `XDesign/StdlibUtf8.lean` | UTF-8 校验/编解码精确刻画、往返、唯一性与非法序列拒绝 55 定理 |
| `XDesign/StdlibBase64.lean` | Base64 字母表/填充与解码编码组性质 70 定理 |
| `XDesign/StdlibHex.lean` | Hex 编解码往返、长度与非法输入拒绝 13 定理 |
| `XDesign/StdlibSort.lean` | 插入排序的排列/长度/有序性证明与整数实例化 13 定理 |
| `XDesign/StdlibBits.lean` | 64 位旋转/移位、掩码、2 的幂与倍数/差值引理 60 定理 |
| `XDesign/StdlibBigint.lean` | 大整数规范化、`fromLimbs` 与幅度加法正确性 51 定理 |
| `XDesign/StdlibBinary.lean` | 大小端定宽整数编解码长度/字节范围/往返与二补码范围 48 定理 |
| `XDesign/StdlibChecksum.lean` | CRC32/Adler32 核心循环、范围界、空输入与增量定律 76 定理 |
| `XDesign/StdlibStrings.lean` | 字符串/字节/UTF-16/HTML 转义/ASCII 字符表等 388 定理 |
| `XDesign/StdlibFormats.lean` | 解析/格式化/十进制舍入/随机/数学/复数 217 定理 |
| `XDesign/StdlibSerialization.lean` | Base32/Ascii85/CSV/JSON/PEM 197 定理 |
| `XDesign/StdlibNumerics.lean` | 大整数/位/有理数/浮点/128 位与 F16/F128 187 定理 |
| `XDesign/StdlibCollections.lean` | 集合/列表/映射/排序/堆/后缀数组/迭代器/范围模型与定理 281 定理 |
| `XDesign/StdlibCrypto.lean` | CRC/FNV/Adler/SHA-256/SHA-512/RC4/ChaCha20/ASN.1 DER 等 219 定理 |
| `XDesign/StdlibNetPath.lean` | 路径/历法/IP/URL/MIME/命令行解析等 215 定理 |
| `XDesign/StdlibCompression.lean` | flate/zlib/gzip/lzw/tar/zip 等压缩归档纯算法与格式校验 1187 定理 |
| `XDesign/StdlibText2.lean` | regex/regsyntax/regexprog/rsyn/tabwriter/unicode/unicodex 等文本引擎辅助 615 定理 |
| `XDesign/StdlibData2.lean` | xml/xmltok/jsoncore/jsonx/jsontext/jsoncompat/jsonv2/csvio/maphash 等数据解析 463 定理 |
| `XDesign/StdlibImage.lean` | image/palette/draw/gif/gifcodec/jpeg 颜色、几何、调色板与编解码校验 989 定理 |
| `XDesign/StdlibDebugFormats.lean` | hexdump/elf/pe/dwarf/macho/pdb/llvm 等调试与可执行格式解析校验 973 定理 |
| `XDesign/StdlibIO2.lean` | bufio/io/ioext/iofs/iopt/iotest/iobuf 与 zigio2/3 缓冲/适配器契约 897 定理 |
| `XDesign/StdlibCompatPure.lean` | compat-go 切片/字符串/排序/转换/常量（含 UTF-8 读取边界模型）与 compat-rust str/slice/cstr/int/ops/range 1041 定理 |
| `XDesign/StdlibMath2.lean` | math/complex/random/crand/bigintx/bigrat/bigfloat/bigx/ring 等数值与代数 454 定理 |
| `XDesign/StdlibNet2.lean` | multipart/qprint/html/guuid 解析、编解码与往返 287 定理 |
| `XDesign/StdlibNet2b.lean` | cookiejar/textproto/websocket/mail/neturl/netdns/gurlx/mime 解析、帧与状态机 579 定理 |
| `XDesign/StdlibZigAlg.lean` | 26 个 compat-zig 算法模块（哈希/格式/文件系统/压缩头/随机等）纯契约 927 定理 |
| `XDesign/StdlibZigDecl1.lean` | compat-zig 声明/常量/类型/位码/压缩/密码表面校验 637 定理 |
| `XDesign/StdlibZigDecl2.lean` | compat-zig 第二轮声明/平台/数学/Linux/目标等纯辅助与常量表 623 定理 |
| `XDesign/StdlibCompatLang.lean` | compat-c、core/lang、hashif/jsonio 等 C 兼容与核心语言辅助契约 1350 定理 |
| `XDesign/StdlibPlatformFS.lean` | filesystem/fstest/osstr/filelock/time/timex/process/pty/signal/slog/syscall 等平台纯契约 726 定理 |
| `XDesign/StdlibPlatformNetSync.lean` | platform/net、sync、database、ext/system 等网络/同步/系统纯辅助与状态机 1009 定理 |
| `XDesign/StdlibTLS.lean` | pkix/x509/tls/tls_ech/tls_session DER/TLS 记录/握手/ECH/名称约束/IDNA-Punycode/DN 规范化/ServerHello 扩展硬化契约 409 定理 |
| `XDesign/StdlibCompatGo2.lean` | goast/goregexp/goversion/gotypes/goreflect/goquick/gotmpl/goscanner 等 Go 兼容纯辅助 1034 定理 |
| `XDesign/StdlibCompatRust2.lean` | f16x/f128x/int128/coll2x/os3x/mem3x/rc2x 等 Rust 兼容数值/集合/状态机契约 1442 定理 |
| `XDesign/StdlibExtMop.lean` | arch/riscv、debug/zigdebug2/rpprof、http/rpc/smtp、system/buildinfo 等扩展纯辅助 691 定理 |
| `XDesign/StdlibCrypto2.lean` | crypto/aes/des/sha3/ed25519/x25519/ecdsa/rsa/dsa/hpke/cipherx/mlkem/mldsa 等算法核心与校验门 1269 定理 |
| `XDesign/StdlibCrypto3.lean` | ecdh/encx/gocryptox 曲线参数/标量校验/哈希与编解码表/回调契约 468 定理 |
| `XDesign/StdlibCrypto4.lean` | mlkem/mlkemtest 常量、NTT 结构、编解码、采样/校验门 286 定理 |
| `XDesign/StdlibZigDecl3.lean` | zalgdecl 90 项声明表、字段架构、名称校验与拒绝示例 155 定理 |
| `XDesign/StdlibQUIC.lean` | QUIC 变长整数、帧编解码、传输参数解析与校验 162 定理 |
| `XDesign/StdlibHTTP2.lean` | HTTP/2 HPACK 整数/字符串/Huffman/动态表与流控窗口模型及 HTTP/1.1 持久连接/管线化模型 471 定理 |
| `XDesign/StdlibCrypto5.lean` | mldsa/ecdsa/x25519/dsa/cipherx 纯算法核心与校验门 672 定理 |
| `XDesign/StdlibFloattext.lean` | 纯 X 浮点文本 `floattext` 十进制进位/半偶舍入/严格浮点语法 45 定理 |
| `XDesign/StdlibUnicodeData16.lean` | 纯 X Unicode 16.0.0 数据模块 `unicode_data16`：CSV 整数字段/映射行解析、区间二分查找、类别区间表与 ASCII 一致性、空白码点表与大小写映射/多标量展开 100 定理 |
| `XDesign/StdlibMathFloat.lean` | 纯 X 浮点内核 `math`：`math_internal_round_shift_right` 半偶右移、binary32/binary64 位模式字段编码解码、`floor/ceil/trunc/round/roundeven` 模型、Dekker split、`ldexp/frexp` 分块缩放与半 π 象限约简 87 定理 |
| `XDesign/StdlibCString.lean` | C `<string.h>` 兼容层 `cstring`：`memccpy` 复制/停止计数、`strspn`/`strcspn` 扫描与追加律、`strncpy`/`strndup`/`strnlen`/`strncat`/`strncmp`、`strerror` errno/ErrorKind 表与未知回退、`strerror_s`/`strerrorlen_s`、Annex K `strcpy_s`/`strncpy_s`/`strncat_s` 结果契约、`bytes_to_text_prefix` 零字节前缀 182 定理 |
| `XDesign/StdlibChannel.lean` | 有界 FIFO 通道 `channel`：记录/不变量、`buffered`、`compact`/`close`/`clear`、`try_send`/`try_receive`、轮询阻塞 `send`/`receive` 循环的就绪/关闭终止与空转律、批量发送/接收 FIFO 顺序 90 定理 |
| `XDesign/StdlibBytes.lean` | 可变字节缓冲区 `bytes`（stage0 闭包模块）：`Buf` 容量/字节不变量 `Inv`、`bytes_new`/`from_string`/`length`/`is_empty`/`get`/`set`/`append`/`append_bytes`/`append_string`/`slice`/`copy`/`clear`/`truncate`/`fill`/`equal`/`starts_with`/`repeat`/`find`（`matchPrefix`/`matchAt`/`findSub` 健全性）/`utf-8 append_char`/`map` 的长度、字节范围、不变量保持与读写定律 78 定理 |
| `XDesign/StdlibTesting.lean` | 测试断言 `testing`（stage0 闭包模块）：`Outcome` 通过/失败、`is_true`/`is_false`/`equal`/`not_equal`/`is_none`/`is_some` 的通过充要条件与失败消息分支、`natAbsDiff` 与 `closeEnoughNat` 容差定律（对称/反身/零容差/单调）、`runAll` 断言序列短路与全通过定律 37 定理 |
| `XDesign/StdlibOS.lean` | 进程环境与平台描述 `os`（stage0 闭包模块）：`Env` 查找顺序、`os_environment_present`/`_or`/`_equals` 契约、`set` 遮蔽与重复设置、`remove` 同名全部删除、`Platform` 字段与 `is_windows`/`is_linux`/`is_macos`/`is_unix` 判别及互斥定律 29 定理 |
| `XDesign/Stage1XIR.lean` | Stage1 XIR 模型（`compiler/stage1/src/stage1_xir.x`）：`ScalarKind` 编码/未知回退、16 类代表指令、`Func`/`Program`、确定性文本渲染 `instrText`/`renderInstrs`/`renderFunction`/`renderProgram`、槽位范围/标签解析/局部类型种类检查 `WellFormedFunc`/`WellFormedProgram`、检查器可靠完备、渲染追加/长度律与加宽保持 49 定理 |
| `XDesign/FTLCPipelineSoundness.lean` | FTLC 风格多级 IR（HIR→MIR→SSA→LIR→XIR）与 6 个核心优化 pass（`nop_elim`/`unreachable_elim`/`fallthrough_jump`/`local_const_fold`/`simplify_branches`/`dead_pure`）：`Program` 块 CFG + 无界 `Int` 环境语义、每个 pass 语义保持与组合 `optPipeline_sound`、层级 lowering 语义保持 `hirToMir_sound`/`mirToSsa_sound`/`ssaToLir_sound`/`lirToXir_sound`/`hirToXir_sound`、SSA 定义点编号与去噪 91 定理 |
| `XDesign/GCFourAlgorithms.lean` | 四种 GC 状态机（ZGC 染色指针/读屏障、Go Green Tea 页级标记、.NET DATAS 动态预算、LXR 引用计数+区域收集）：通用 `Reachable`/`MarkClosed`/`markFixpoint`/`sweepHeap` 可达性/无悬垂/标记终止、各算法安全与终止定理（`zgc_collect_safe`/`greenTea_collect_safe`/`datas_collect_safe`/`lxrRegion_collect_safe` 等）、默认 GC 策略恒为 LXR 的 `GcPolicy` 不变量 163 定理 |
| `XDesign/XIRInterpAndLowering.lean` | XIR 归纳操作语义 `XirExec`/`XirProgramExec` 与 `xirExec_iff_runFuel` 解释器对齐、Debug/Release 观测等价 `debug_release_equiv`、抽象 LLVM/x86-64 AOT 语义一致 `llvm_aot_semantic_consistency`/`x86_aot_semantic_consistency` 与 JIT 一致、Stage0→Stage1→Stage2 抽象自举固定点 `bootstrap_fixed_point` 24 定理 |
| `XDesign/FTLCOptSoundnessFull.lean` | Round 4 FTLC 9-pass alignment (`nop_elim`/`unreachable_elim`/`fallthrough_jump`/`local_const_fold`/`simplify_branches`/`dead_pure`/`copy_prop`/`cse`/`licm` with loop-invariant and no-heap-write preconditions), 7 call-site `where` generic constraint solver + type-binding substitution soundness 168 定理 |
| `XDesign/CodegenRuntimeSoundness.lean` | Round 4 codegen/runtime alignment: compact `int_mode` `XMap` ↔ generic `XVal` map migration lookup/insert/keys/values equivalence, 1-slot probe-cache consistency/invalidation, T1–T6 (list/string/builder caches, immutable scalar globals, dead boxed-slot clearing, typed-field cache), `may_throw` observation equivalence, zero-field Choice singleton immutability, structural-mutation call-graph analysis, Stage0/Stage1 emit-c determinism + fixed-point propagation 76 定理 |
| `XDesign/ToolchainDiagSoundness.lean` | Round 4 toolchain alignment: 189-rule Xdiag metadata/fallback completeness/Stage0-Stage1 first-match & 8-key JSON parity, COFF/ELF strip relocation symbol-index remap reference preservation, C/Go/Zig/Rust routing completeness, 67 XIR opcodes complete decode/tag dispatch, `stage1_xrt_gc` default `gck_lxr` invariant, four GC (LXR/ZGC/GreenTea/DATAS) edge-mirror reachability invariants 70 定理 |
| `XDesign/DeCifiedBootstrapSoundness.lean` | Round 4 final de-Cified bootstrap: direct XIR→native x86-64/LLVM debug/release lowering with zero C23 stage; machine-code JIT image with executable page + callback trampoline patched-word/byte encoding and AOT x86/LLVM equivalence; pure-X runtime stack-map roots, four-GC (default LXR/ZGC/GreenTea/DATAS) memory safety, barriers and policy-switch output invariance; 79-command C/Go/Zig/Rust/X zero-external-forwarding pure toolchain routing with empty-PATH independence and stage1/OCaml engine parity (8,685/2,322 lines); `stage1_xrt_aot_runtime.x` 19-function flat ABI, default LXR + `X_GC` four-GC switch; Stage 0 76/76 primitive closure (12 bytes + 63 platform + 1 thread); FTLC 13 XIR/11 MIR pass tables (`strength_reduce`/`licm`/`inline`), SSA dominator/phi contracts, parallel policy/worker bounds, cache dependency invalidation, `x-stage0-facts-v1` keys, Phase 2B native/LLVM defaults, JIT Win64 callback trampoline and double zero-C XIR+LLVM fixed point 299 定理 |
| `XDesign/StdlibBytesMore.lean` | `bytes` 深化：`findSub` 完备/最小/无匹配充要、`bcompare` 序定律、join/包含/ASCII 大小写折叠、trim/endsWith/cutPrefix、`countSub` 计数 50 定理 |
| `XDesign/StdlibFormatParseMore.lean` | `format`/`parse` 深化：`format_integer`/`format_padded_integer`/`format_fixed`/`format_scientific` 基与位宽守卫、输出字母表/补零/符号律（含 `"00-42"` 源码怪癖）、`parse_integer` 错误种类/message/code 细化、`parse_boolean`/`parse_character`/`parse_float` 模型与 `floatSyntax` 兼容等价 50 定理 |
| `XDesign/StdlibBigintMore.lean` | `bigint` 深化：有符号包装/序完整性、`gcd`/`lcm` 除子/正性/最大公因数律、奇偶、`bigint_mag_mul_add_small`、2–36 进制数字编码/解析验证/往返 49 定理 |
| `XDesign/StdlibIOFSMore.lean` | `io`/`filesystem` 深化：状态/文本 Result 契约、行读 CR/LF 修剪、缓冲读写器构造校验、`read_exact` 下界与配合前提、`read_limited` 分块守恒、open/metadata/目录项/排序/`remove_all` 单步/`copy`/`file_size` 控制流契约（含 `dir_entry_info` mode 怪癖）42 定理 |
| `XDesign/StdlibListMapMore.lean` | `lists`/`maps` 深化：判空/反转/重复/zip/flatten/unique/相等/带检 get/相邻压缩/前后缀剥离，map contains/get/entries/put 键集保持/filter/retain/delete-if/映射/fold `from_entries` 49 定理 |
| `XDesign/StdlibProcessTimeMore.lean` | `process`/`time` 深化：checked 加/减/乘分支与越界、`datetime_to_unix_nanoseconds`/比较/加法/纳秒拆分界、完整 `time_parse_duration` 单位/分数/上限/溢出/畸形模型、`daysFromCivil` 与 400 年 146097 日周期、`daysInMonth`/weekday、ASCII 大小写/空白扫描、进程退出/信号/`Command` 参数与 stdin/workdir 转发/PATHEXT 构造 50 定理 |
| `XDesign/StdlibStringsUnicodeMore.lean` | `strings`/`unicode` 深化：ASCII trim 与 Unicode 空白一致、大小写不敏感比较/前后缀/查找、`replace_last`、谓词索引/映射/ASCII 判定与字段一致性、`split_ascii_whitespace`、unicode 类别枚举映射回退与字母数字/大小写/标题谓词 49 定理 |
| `XDesign/StdlibPathMore.lean` | `path` 深化：Windows 分隔符/根/UNC/驱动器相对路径、join/clean/split/extension/绝对相对谓词及其长度、幂等/往返/具体示例 45 定理 |
| `XDesign/StdlibLangDataMore.lean` | `doclink` 行内文档链接跨度解析/良好性/纯文本/链接渲染、`jsonx` 数字格式谓词、`memx` 对齐/2 的幂/有效对齐/复制/差异查找/去重/哨兵拼接 49 定理 |
| `XDesign/StdlibCompatCMore.lean` | `fenvx` 舍入模式与常量、`cfloat` NaN 哨兵/访问器（含 `is_snan` 恒假怪癖）、`cstddef` 布局/`offsetof`/`alignas`（负尺寸怪癖）、`ciso646` 别名/德摩根、`stdint` 恒等转换 49 定理 |
| `XDesign/StdlibCompatGoMore.lean` | `gofmtsrc` 流水线结果、`gostructs` 布局标记、`goweak` 弱指针句柄、`gounique` 十进制/整数键编码/单射/注册表/驻留、`goextra` 缓冲/构建器容量/进程守卫、`goiter` 拉取迭代器状态机与排空律 49 定理 |
| `XDesign/StdlibCompatZigMoreA.lean` | `zheapalg` 所有权/分配器格式、`ztimealg` 闰年与时间律、`zrandomalg` 步进/填充/范围（`NextFn` 抽象）、`zlogalg`、`zfsalg`、`zfmtalg` 格式解析状态/说明符/参数 50 定理 |
| `XDesign/StdlibTimeNetTextMore.lean` | `timeepoch` 闰年 400 周期/月长/纪元日与时分秒分解界、`fmt2x` `Sign`/`NumBuffer`/`FromFn`/写入律、`jsonrpc` 请求响应往返/默认值/错误/编解码头状态、`thread` 转发 46 定理 |
| `XDesign/StdlibF16More.lean` | `f16x` binary16 位域编解码/往返、分类一致性、缩放整数值界、最近偶数舍入、算术 NaN/无穷传播、全序比较与 min/max/clamp 定律（含 epsilon/min_exact 源码怪癖）47 定理 |
| `XDesign/StdlibF128More.lean` | `f128x` binary128 `(hi,lo)` 位域编解码/四 32 位 limb 往返、零/次正规/正规/无穷/NaN 分类、符号取反/绝对值、精确二进有理舍入（最近偶数/截断/floor/ceil）、全序键比较/NaN 最大最小、`powi` 平方乘 50 定理 |
| `XDesign/StdlibInt128More.lean` | `int128` 四 16 位 limb 拆分/拼接、宽化/窄化、checked 转换/移位/位运算/比较/位测试、前导尾随零/位宽、2 的幂/下一 2 的幂、旋转、字节交换、乘/幂模 `2^128` 契约与部分 checked 包装 49 定理 |
| `XDesign/StdlibRuntimeContract.lean` | 运行时错误/状态边界契约：状态码 0–12 与 `errors.from_runtime` 种类/消息映射往返、`x_rt_status_from_errno` 表、`(found,value)`/`(status,payload)` 解包包装、`io_read_line` 三元组、process payload 解码、`_runtime_fail` 抽象 `RuntimeOutcome` 中止短路 44 定理 |
| `XDesign/StdlibSysDebugMore.lean` | `ext/system`/`ext/debug` 小模块：`synctest`/`goplugin`/`rcover`/`testx`/`profile`/`progressx`/`rmetrics`/`rdebug` 纯契约、`binmax` 类型宽度/LE-BE 编解码往返、`buildinfo` 魔数扫描/ULEB128/模块信息替换状态机 49 定理 |
| `XDesign/StdlibHTTPSmallMore.lean` | `httptest` 记录器、`httppprof` 剖析描述、`cgi` 头解析/请求映射、`httptrace` 组合结合律、`nethttptest` 句柄律 45 定理 |
| `XDesign/StdlibPlatformSmallMore.lean` | `signal` 信号表、`pty` 窗口尺寸、`atomic_ext` 顺序/标志、`context` 取消/继承（含 deadline 优先源码细节）、`user`/`flagx`、`netfile`/`netif` 接口选择完全性 50 定理 |
| `XDesign/StdlibCompatZigMoreB.lean` | compat-zig 小 API：`ziglogapi`/`zigtzapi`/`zigatomicapi`/`zigcapi`/`zigzoir`/`zcryptoalg`/`zighashapi`/`zigfmtapi`/`zhttpalg`/`zigjsonapi`/`ziglit` 纯契约 50 定理 |
| `XDesign/StdlibCompatZigMoreC.lean` | compat-zig 小 API：`zigprogress`/`zigzonapi`/`zflatealg`/`zigplan9api`/`zmiscalg`/`zbitset`/`zenumsalg`/`ziguniapi`/`ziglang`/`zigcompressapi`/`ziguefiapi` 纯契约 50 定理 |
| `XDesign/StdlibCryptoCoreMore.lean` | crypto/core 深化：`ascii85`/`list`/`rsub`/`hashx`/`des`/`ed25519`/`x25519`/`cipherx` 未覆盖纯契约 49 定理 |
| `XDesign/StdlibCompatGoMoreB.lean` | compat-go 小模块：`goembed`/`goquick`/`goscan`/`goimporter`/`goiotest`/`gobx`/`goregexp`/`goconstraint` 纯契约 49 定理 |
| `XDesign/StdlibCoreMore.lean` | `core` 深化：`jsontext`/`testing_ext`/`fmtx`/`cdecimal`/`panicx`/`errorx`/`intr3x` 未覆盖纯契约 49 定理 |
| `XDesign/StdlibCompatRustMore.lean` | compat-rust 深化：`rc2x`/`cellx`/`opsx`/`netaddr`/`bstr`/`rc`/`taskx`/`vecx` 补充纯契约 49 定理 |
| `XDesign/StdlibCryptoMore.lean` | crypto 深化：`hpke` 套件/标签/密钥调度框架与分帧、`mldsa` NTT/系数界/打包/采样/展开/错误门序 49 定理 |
| `XDesign/StdlibHTTPPlatformMore.lean` | `http`/`httputil`/`neturl`/`netfinal`/`exec_ext`/`timex` 补充纯契约 49 定理 |
| `XDesign/StdlibCompatGoMoreC.lean` | compat-go/system 深化：`gorand2`/`gotmpl`/`goexpvar`/`gotoken`/`gosym`/`gofmtx`/`goconstant`/`gowinffi`/`gosyswin`/`gosyswin2` 纯契约 49 定理 |
| `XDesign/StdlibCompatGoMoreD.lean` | compat-go 深化：`gosort`/`golog`/`gobytesx`/`gostrconv`/`gorand` 补充纯契约 50 定理 |
| `XDesign/StdlibCompatZigMoreD.lean` | compat-zig 深化：`zigast2`/`zigmisc`/`zigct`/`zigiomore`/`zigcollapi`/`zigzir` 补充纯契约 50 定理 |
| `XDesign/StdlibCompatZigMoreE.lean` | compat-zig 深化：`zigmathapi`/`zigvalgrind`/`zlzmaalg`/`zigwinapi`/`zigzig3`/`zigposixapi`/`zstdalg`/`zigmemapi`/`zprocess2`/`zigsrc`/`zigcryptoapi` 纯契约 50 定理 |
| `XDesign/StdlibCoreMathMore.lean` | `core` 深化：`math`/`bits`/`collections`/`ptrx`/`miscx` 未覆盖纯契约 48 定理 |
| `XDesign/StdlibNetOsDebugMore.lean` | `net`/`netip`/`netconn`/`osx`/`slog`/`dwarf` 补充纯契约（含 `OSX_MODE_TYPE`/`dwarf_class_string` 源码怪癖）49 定理 |
| `XDesign/StdlibArchMore.lean` | `aarch64`/`armv`/`powerpc`/`powerpc64`/`s390x` 指令编码/谓词/128 位字节算术等纯契约 49 定理 |
| `XDesign/StdlibArchMoreB.lean` | `riscv32`/`riscv64`/`hexagonv`/`loongarch32`/`archmisc`/`mips`/`mips64` 纯契约（含 pkbt16/sunpkd 截断怪癖）47 定理 |
| `XDesign/StdlibCompatRustMoreB.lean` | compat-rust 深化：`simd`/`intops`/`plat3x`/`os3x` 补充纯契约 49 定理 |
| `XDesign/StdlibTLSSQLUnicodeMore.lean` | `tls`/`sql`/`sqldriver`/`unicode_tables` 补充纯契约 49 定理 |
| `XDesign/StdlibCompatZigMoreF.lean` | compat-zig 大批量：`zigtarget`/`zigbuild`/`zigllvm`/`ziglinuxapi` 类型/OS 表/构建步骤/LLVM wraps/系统调用号表纯契约 49 定理 |
| `XDesign/StdlibCompatZigMoreG.lean` | compat-zig 深化：`zigparse`/`zigiostub`/`zigplatapi`/`zigdebug`/`zigdebug2` 纯契约（含源码不可达分支/怪癖）43 定理 |
| `XDesign/StdlibCompatCIntrMore.lean` | compat-c/intrinsics 补充：`cstdio`/`cwchar`/`cstdlib`/`cthreads`/`fenv`/`cstdver`/`cerrno`/`stdint`/`cinttypes` + `intrinsics`/`simdx` 纯契约 49 定理 |
| `XDesign/StdlibPlatformSyncMore.lean` | platform 补充：`netdns`/`logging`/`context`/`atomic_ext`/`sync_ext`/`sync3x`/`threadx`/`sync`/`flagmore`/`command_line`/`syscall`/`winffi` 纯契约 50 定理 |
| `XDesign/StdlibCompatGoMoreE.lean` | compat-go/system 补充：`goruntime`/`gowinnet`/`goconstant`/`gotoken`/`gosym`/`gofmtx`/`golog`/`gobytesx`/`gorand`/`gowinffi`/`gosyswin`/`gosyswin2` 纯契约（含 `gotoken` 行删除 off-by-one、`golog_padded` 先补零等源码发现）47 定理 |
| `XDesign/StdlibCompatRustMoreC.lean` | compat-rust 补充：`iterators`/`numbers`/`vecx`/`str2x`/`slicex`/`net3x`/`taskx`/`mirx`/`memaux`/`typeinfox`/`rangex`/`collx`/`cmpx` 纯契约 49 定理 |
| `XDesign/StdlibCompatGoReflectMore.lean` | compat-go 深水区：`goslices`/`gotypes`/`goreflect`/`goast`/`goscanner`/`goparser`/`goprinter`/`gofstest`/`gotparse`/`godoc` 纯契约 44 定理（另 1 私有辅助定理） |
| `XDesign/StdlibCryptoMoreB.lean` | crypto 补充：`rsa`/`ecdsa`/`sha3`/`elliptic`/`hashif`/`hash2x` 纯契约 48 定理 |
| `XDesign/StdlibNetHTTPMoreB.lean` | net/http 补充：`textproto`/`rpc`/`mail`/`multipart`/`smtp`/`websocket`/`fcgi`/`netunix`/`netext`/`network`/`netsock`/`netraw` 纯契约 50 定理 |
| `XDesign/StdlibCompatZigMoreH.lean` | compat-zig 补充：`zalgwrap`/`zigheapapi`/`zigerr`/`zjson2`/`zighttpapi`/`zunicode2`/`zhashalg`/`ztestalg`/`zigrender`/`zigspirv`/`zzonalg`/`zlzma2alg`/`zmetaalg`/`zigprocessapi`/`zigmachoapi` 纯契约 50 定理 |
| `XDesign/StdlibNetHTTPMoreC.lean` | `nethttp` 纯契约子集（30 顶层函数：方法/状态/路由匹配/特化度/cookie/查询/路径值/HTML 转义/NO_PROXY；账本明示 489 中 459 未建模）49 定理 |
| `XDesign/StdlibArchMoreC.lean` | `arch`/`loongv` 代表子集（`w_modshift`/谓词/比较码/位掩码/pdep/pext/bextr/bzhi、loongv 标量与立即数编码/vldi 不变量）49 定理 |
| `XDesign/StdlibArchMoreD.lean` | `x86half`/`hexagonv` 代表子集（16+13 源函数，约 29/1783 覆盖）40 定理 |
| `XDesign/StdlibCompatZigMoreI.lean` | `zigast` 扫描/注释/字符串/平衡/错误偏移子集 38 + `zigio3` ANSI/文件/原子/超时/路径适配器 12 定理 |
| `XDesign/StdlibPlatformNetPathMore.lean` | `pathx`/`neturl`/`netip`/`netconn`/`time_ext`/`user` 补充纯契约 50 定理 |
| `XDesign/StdlibHTTPMoreC.lean` | `http`/`httputil`/`textproto`/`rpc`/`mail`/`multipart`/`websocket` 补充纯契约 49 定理 |
| `XDesign/StdlibCoreDataMore.lean` | `jsoncore`/`jsonv2`/`jsoncompat`/`doccomment`/`base64x`/`regexcap` 补充纯契约 45 定理 |
| `XDesign/StdlibSystemMoreB.lean` | `runtime_ext`/`goprinter`/`gofstest`/`goruntime`/`exec_ext`/`gowinffi`/`gosyswin`/`gosyswin2` 补充纯契约 49 定理 |
| `XDesign/StdlibDebugPlatformMore.lean` | `rpprof`/`rtrace`/`context`/`threadx`/`sync3x`/`sync`/`command_line`/`flagmore`/`logging`/`winffi` 补充纯契约 45 定理 |
| `XDesign/StdlibCoreMathMoreB.lean` | `math`/`bits`/`collections`/`ptrx`/`miscx` 深化：checked/saturating/wrapping 算术、位宽与 2 的幂、BitSet 集合律、对齐最小性、xorshift/随机填充不变量 49 定理 |
| `XDesign/StdlibNetHTTPMoreD.lean` | `nethttp` 深化：cookie 校验/解析/Set-Cookie/jar、multipart 边界、MIME/嗅探、内联 Range/If-Modified-Since、监听地址与日期/状态谓词（28 顶层函数 + 内联块；账本列 460 未建模）49 定理 |
| `XDesign/StdlibArchMoreE.lean` | `arch`/`loongv`/`aarch64`/`armv`/`powerpc*`/`s390x`/`riscv*`/`hexagonv`/`x86half` 深化（含 `riscv32_swap8` 非对合、`armv_dsp_sel` 语义等源码发现）45 定理 |
| `XDesign/StdlibCompatRustMoreD.lean` | compat-rust 深化：int128 进制格式化/解析、simd 归约与掩码、intops checked/提取/漏斗移位、OS/平台/网络地址/bstr/RC/Cell/Ops 补充契约 50 定理 |
| `XDesign/StdlibTLSSQLDebugMoreB.lean` | `tls`/`sql`/`sqldriver`/`dwarf`/`rpprof`/`rtrace`/`slog`/`osx`/`net`/`netip`/`netconn`/`sync3x`/`time_ext` 深化 50 定理 |
| `XDesign/StdlibCompatZigMoreK.lean` | compat-zig 小模块深化：`zigmathapi`/`zigzig3`/`zigmemapi`/`zigzir`/`zigsrc` 纯契约 50 定理 |
| `XDesign/StdlibCompatGoReflectMoreB.lean` | compat-go 深化：`goslices`/`gotypes`/`goreflect`/`goast`/`goscanner`/`goparser`/`goprinter`/`gofstest`/`gotparse`/`godoc` 补充纯契约 45 定理 |
| `XDesign/StdlibCompatZigMoreJ.lean` | compat-zig 大模块深化：`zigllvm`/`zigbuild`/`zigtarget`/`zigast`/`zigdebug`/`zigdebug2`/`zigplatapi`/`zigiostub`/`ziglinuxapi`/`zigparse`/`zigio3` 补充纯契约 46 定理（含 `zigplatapi_coff_align_from_bytes(0)=1` 与 zigparse 123/124 包装计数更正） |
| `XDesign/StdlibCompatRustMoreE.lean` | `bstr`/`cellx`/`collx`/`numbers`/`f16x`/`f128x`/`cwchar` 深化：插入删除/RefCell/OnceCell 交换、BTree 边界与追加、INT64_MIN 取反、元数据/精确整数常量、mbstate/宽字符转换门 50 定理 |
| `XDesign/StdlibNetHTTPMoreE.lean` | `nethttp` 深化：SSE 格式化、头结束/CRLF 扫描、无体响应、目录项插入排序（置换/有序/幂等）、CORS 规则、Basic Auth/请求目标、`clean_fs_name`、协议配置/TLS dialer 检测 49 定理 |
| `XDesign/StdlibCryptoCoreMoreB.lean` | `lists` 剩余纯族 30 + `maps` 批量辅助 7 + RSA/ECDSA/DES/Ed25519/elliptic 门限与错误文本 13 定理 |
| `XDesign/StdlibPlatformMoreB.lean` | `sql_tokenize` 完整词法（字符串转义/负号前瞻/符号/错误）27 + `netip` 前缀掩码/包含/重叠/递增递减进位 13 + `net` IPv4 掩码/分类/包含 9 定理 |
| `XDesign/StdlibArchMoreF.lean` | `arch`/`loongv`/`x86half`/`aarch64`/`armv`/`powerpc*`/`s390x`/`riscv*`/`hexagonv`/`amdgpu` 新增代表族（含多处源码怪癖）47 定理（`nvptx` 纯整数面已由 ExtMop 覆盖，账本说明） |
| `XDesign/StdlibCoreTextMoreB.lean` | `ascii85`/`base32` 新版校验/长度/填充/流状态、`lists` 剩余 helper、`sort` NaN 比较/有序检查/NaN 后缀/二分查找健全性 35 公开定理（另 13 私有辅助定理） |
| `XDesign/StdlibCompatZigMoreL.lean` | compat-zig 深化：`zigmathapi` 幂/对数/limb、`zigmemapi` 列表操作、`zigbuild`/`zigllvm` 分发表与 intern、`zigdebug2` 栈机、`zigtarget` semver、`zigiomore` mmap、`zigio3` IPv6 41 定理 |
| `XDesign/StdlibCompatGoMoreF.lean` | compat-go 深化：`gotypes`/`goreflect`/`goast`/`goscanner`/`goparser`/`goprinter`/`gofstest`/`gotparse`/`godoc`/`goslices` 等补充纯契约 31 定理 |
| `XDesign/StdlibNetHTTPMoreF.lean` | `nethttp` 深化：请求序列化/Host 回退/Content-Length/Connection 协商、HTTP/1.0 状态行重写、writer 头（Date/无体/chunked/Content-Length/Connection）、`parse_time` RFC1123/RFC850/ANSIC 分支、form/query 与 cookie 辅助 49 定理 |
| `XDesign/StdlibCompatRustMoreF.lean` | compat-rust 深化：`iter` 枚举/反转/逐步/take-skip/reduce/flatten/cycle/filter-map/position、str2 SearchStep/reserve/IntoChars、intops cast/checked_signed_diff/endian/strict/div/from_str_radix、`cstdio` printf 子集 45 定理 |
| `XDesign/StdlibArchMoreG.lean` | `arch`/`loongv`/`x86half`/`aarch64`/`armv`/`powerpc*`/`s390x`/`riscv*`/`hexagonv`/`amdgpu` 深化（元素/向量位运算、min/max/saturating/compare/test/select、插入提取与 concat/half/vext、loongv testnz/divmod/shuf/crc/repl/mask、x86half bf16/merge/string/DBSAD 等）49 定理 |
| `XDesign/StdlibCompatGoMoreG.lean` | compat-go 深化（部分）：`goslices` compact/compare/concat/contains/index/equal/is_sorted/repeat/reverse 8 + `golog` quote/format_message/sprint/sprintln 3 + `gotoken` 名称表/类别谓词/优先级/关键字查找/位置有效性/偏移夹取/行表校验与行首计算 42 + `gostrconv` bool 格式化/解析、范围检查、十六进制数字编解码、反引号资格与简单转义 22 + `goversion` 版本解析/比较/剥离/有效性/语言归约 16 + `gostrings` reader 长度/UTF-8 边界扫描/替换器/特殊大小写分派 24 定理；errors 等未建模，账本列出缺口 |
| `XDesign/StdlibPlatformMoreC.lean` | `iofs` 路径校验/glob 元字符/反斜杠规范化/glob 根提取/文件模式位与模式串 25 + `zigdebug` 表达式构造器小端字节/ULEB/SLEB 编解码与 opcode 包装 22 定理 |
| `XDesign/StdlibCoreTextMoreC.lean` | `simdx` 构造/选择、join/interlace/deinterlace、mask 与值扫描、反转、前缀扫描、旋转/移位/merge_shift、向量长度建议、min/zeros 72 定理 |
| `XDesign/StdlibCompatGoMoreH.lean` | compat-go 深化：`goconstraint` 节点 AST/求值、push_not 求值保持、AND/OR 分离求值等价/非空/形状、字面量判定、运算符优先级与合并、tag 字符/合法性、`//go:build` 与 `// +build` 识别、`expr_string` 渲染、`go_version`/`min_version` 39 定理 |
| `XDesign/StdlibCoreAlgMoreD.lean` | `sortx` arg_min/arg_max/equal_range/asc/desc 16 + `suffixarray` compare_suffix/compare_pattern 13 定理 |
| `XDesign/StdlibCompatGoMoreI.lean` | compat-go 深化：`gobuild` 目录/本地导入判定、路径列表分割、arch 常量、斜杠规范化、字符串成员/去重合并、GOOS/GOARCH 名称表、带引号提取 26 定理 |
| `XDesign/StdlibCompatGoMoreJ.lean` | compat-go 小模块深化：`goweak`/`goiter`/`gounique`/`goextra`/`gostructs` 状态机与契约 22 定理 |
| `XDesign/StdlibCompatGoMoreK.lean` | compat-go 小模块深化：`goquick` 值相等/最大计数/支持类型表 10 + `goembed` 基名/父名/隐含目录/查找/切片读取 14 定理 |
| `XDesign/StdlibCompatGoMoreL.lean` | compat-go 深化：`goregexp` 子表达式计数/名称/索引、包装器恒等与文本、元字符集合、字面量前缀完整性与前缀性 13 定理 |
| `XDesign/StdlibCryptoMoreC.lean` | `asn1` 纯 DER 字节辅助：`u8`、长度字节、TLV/布尔/八位串/NULL 编组、base-128/长度解析、位串位访问 22 定理 |
| `XDesign/StdlibCompatZigMoreM.lean` | compat-zig 深化：`zigcollapi` 字节位集大小/容量/访问/单比特操作 + 整数位集设置/清除/翻转/popcount/首末置位/补码/集合代数 14 定理 |
| `LangProofs.md` | 表层语言证明账本：对应关系、契约、信任基与缺口 |
| `StdlibProofs.md` | 第一轮标准库证明账本：逐模块定理、假设、公理依赖与缺口 |
| `ProofLedgerStrings.md` 等 7 个 `ProofLedger*.md` | 第二轮各证明组的逐定理清单、覆盖模块/函数对应与诚实缺口（Strings/Formats/Serialization/Numerics/Collections/Crypto/NetPath） |
| `ProofLedgerCrypto2.md`、`ProofLedgerText2.md` 等 32 个 `ProofLedger*.md` | 第三、四轮及补充扩展证明组的逐定理清单（另含后续 Floattext、MathFloat、UnicodeData16、CString 与 Channel 纯 X 数据/浮点/兼容字符串/通道证明）、覆盖模块/函数对应与诚实缺口（Compression/Text2/Data2/Image/DebugFormats/IO2/CompatPure/Math2/Net2/Net2b/ZigAlg/ZigDecl1/ZigDecl2/ZigDecl3/CompatLang/PlatformFS/PlatformNetSync/TLS/CompatGo2/CompatRust2/ExtMop/Crypto2/Crypto3/Crypto4/Crypto5/QUIC/HTTP2） |

新增证明的详细定理清单与未覆盖范围记录在各证明账本中，包括第一轮 [StdlibProofs.md](StdlibProofs.md)（9 个基础模块）、第二轮 7 个账本（[Strings](ProofLedgerStrings.md)、[Formats](ProofLedgerFormats.md)、[Serialization](ProofLedgerSerialization.md)、[Numerics](ProofLedgerNumerics.md)、[Collections](ProofLedgerCollections.md)、[Crypto](ProofLedgerCrypto.md)、[NetPath](ProofLedgerNetPath.md)）以及第三/四轮及补充证明组的账本（[Compression](ProofLedgerCompression.md)、[Text2](ProofLedgerText2.md)、[Data2](ProofLedgerData2.md)、[Image](ProofLedgerImage.md)、[DebugFormats](ProofLedgerDebugFormats.md)、[IO2](ProofLedgerIO2.md)、[CompatPure](ProofLedgerCompatPure.md)、[Math2](ProofLedgerMath2.md)、[Net2](ProofLedgerNet2.md)、[Net2b](ProofLedgerNet2b.md)、[ZigAlg](ProofLedgerZigAlg.md)、[ZigDecl1](ProofLedgerZigDecl1.md)、[ZigDecl2](ProofLedgerZigDecl2.md)、[ZigDecl3](ProofLedgerZigDecl3.md)、[CompatLang](ProofLedgerCompatLang.md)、[PlatformFS](ProofLedgerPlatformFS.md)、[PlatformNetSync](ProofLedgerPlatformNetSync.md)、[TLS](ProofLedgerTLS.md)、[CompatGo2](ProofLedgerCompatGo2.md)、[CompatRust2](ProofLedgerCompatRust2.md)、[ExtMop](ProofLedgerExtMop.md)、[Crypto2](ProofLedgerCrypto2.md)、[Crypto3](ProofLedgerCrypto3.md)、[Crypto4](ProofLedgerCrypto4.md)、[Crypto5](ProofLedgerCrypto5.md)、[QUIC](ProofLedgerQUIC.md)、[HTTP2](ProofLedgerHTTP2.md)、[Floattext](ProofLedgerFloattext.md)、[MathFloat](ProofLedgerMathFloat.md)、[UnicodeData16](ProofLedgerUnicodeData16.md)、[CString](ProofLedgerCString.md)、[Channel](ProofLedgerChannel.md)、[Bytes](ProofLedgerBytes.md)、[Testing](ProofLedgerTesting.md)、[OS](ProofLedgerOS.md)、[Stage1XIR](ProofLedgerStage1XIR.md)、[BytesMore](ProofLedgerBytesMore.md)、[FormatParseMore](ProofLedgerFormatParseMore.md)、[BigintMore](ProofLedgerBigintMore.md)、[IOFSMore](ProofLedgerIOFSMore.md)、[ListMapMore](ProofLedgerListMapMore.md)、[ProcessTimeMore](ProofLedgerProcessTimeMore.md)、[StringsUnicodeMore](ProofLedgerStringsUnicodeMore.md)、[PathMore](ProofLedgerPathMore.md)、[LangDataMore](ProofLedgerLangDataMore.md)、[CompatCMore](ProofLedgerCompatCMore.md)、[CompatGoMore](ProofLedgerCompatGoMore.md)、[CompatZigMoreA](ProofLedgerCompatZigMoreA.md)、[TimeNetTextMore](ProofLedgerTimeNetTextMore.md)、[F16More](ProofLedgerF16More.md)、[F128More](ProofLedgerF128More.md)、[Int128More](ProofLedgerInt128More.md)、[RuntimeContract](ProofLedgerRuntimeContract.md)、[SysDebugMore](ProofLedgerSysDebugMore.md)、[HTTPSmallMore](ProofLedgerHTTPSmallMore.md)、[PlatformSmallMore](ProofLedgerPlatformSmallMore.md)、[CompatZigMoreB](ProofLedgerCompatZigMoreB.md)、[CompatZigMoreC](ProofLedgerCompatZigMoreC.md)、[CryptoCoreMore](ProofLedgerCryptoCoreMore.md)、[CompatGoMoreB](ProofLedgerCompatGoMoreB.md)、[CoreMore](ProofLedgerCoreMore.md)、[CompatRustMore](ProofLedgerCompatRustMore.md)、[CryptoMore](ProofLedgerCryptoMore.md)、[HTTPPlatformMore](ProofLedgerHTTPPlatformMore.md)、[CompatGoMoreC](ProofLedgerCompatGoMoreC.md)、[CompatGoMoreD](ProofLedgerCompatGoMoreD.md)、[CompatZigMoreD](ProofLedgerCompatZigMoreD.md)、[CompatZigMoreE](ProofLedgerCompatZigMoreE.md)、[CoreMathMore](ProofLedgerCoreMathMore.md)、[NetOsDebugMore](ProofLedgerNetOsDebugMore.md)、[ArchMore](ProofLedgerArchMore.md)、[ArchMoreB](ProofLedgerArchMoreB.md)、[CompatRustMoreB](ProofLedgerCompatRustMoreB.md)、[TLSSQLUnicodeMore](ProofLedgerTLSSQLUnicodeMore.md)、[CompatZigMoreF](ProofLedgerCompatZigMoreF.md)、[CompatZigMoreG](ProofLedgerCompatZigMoreG.md)、[CompatCIntrMore](ProofLedgerCompatCIntrMore.md)、[PlatformSyncMore](ProofLedgerPlatformSyncMore.md)、[CompatGoMoreE](ProofLedgerCompatGoMoreE.md)、[CompatRustMoreC](ProofLedgerCompatRustMoreC.md)、[CompatGoReflectMore](ProofLedgerCompatGoReflectMore.md)、[CryptoMoreB](ProofLedgerCryptoMoreB.md)、[NetHTTPMoreB](ProofLedgerNetHTTPMoreB.md)、[CompatZigMoreH](ProofLedgerCompatZigMoreH.md)、[NetHTTPMoreC](ProofLedgerNetHTTPMoreC.md)、[ArchMoreC](ProofLedgerArchMoreC.md)、[ArchMoreD](ProofLedgerArchMoreD.md)、[CompatZigMoreI](ProofLedgerCompatZigMoreI.md)、[PlatformNetPathMore](ProofLedgerPlatformNetPathMore.md)、[HTTPMoreC](ProofLedgerHTTPMoreC.md)、[CoreDataMore](ProofLedgerCoreDataMore.md)、[SystemMoreB](ProofLedgerSystemMoreB.md)、[DebugPlatformMore](ProofLedgerDebugPlatformMore.md)、[CoreMathMoreB](ProofLedgerCoreMathMoreB.md)、[NetHTTPMoreD](ProofLedgerNetHTTPMoreD.md)、[ArchMoreE](ProofLedgerArchMoreE.md)、[CompatRustMoreD](ProofLedgerCompatRustMoreD.md)、[TLSSQLDebugMoreB](ProofLedgerTLSSQLDebugMoreB.md)、[CompatZigMoreK](ProofLedgerCompatZigMoreK.md)、[CompatGoReflectMoreB](ProofLedgerCompatGoReflectMoreB.md)、[CompatZigMoreJ](ProofLedgerCompatZigMoreJ.md)、[CompatRustMoreE](ProofLedgerCompatRustMoreE.md)、[NetHTTPMoreE](ProofLedgerNetHTTPMoreE.md)、[CryptoCoreMoreB](ProofLedgerCryptoCoreMoreB.md)、[PlatformMoreB](ProofLedgerPlatformMoreB.md)、[ArchMoreF](ProofLedgerArchMoreF.md)、[CoreTextMoreB](ProofLedgerCoreTextMoreB.md)、[CompatZigMoreL](ProofLedgerCompatZigMoreL.md)、[CompatGoMoreF](ProofLedgerCompatGoMoreF.md)、[NetHTTPMoreF](ProofLedgerNetHTTPMoreF.md)、[CompatRustMoreF](ProofLedgerCompatRustMoreF.md)、[ArchMoreG](ProofLedgerArchMoreG.md)、[CompatGoMoreG](ProofLedgerCompatGoMoreG.md)、[PlatformMoreC](ProofLedgerPlatformMoreC.md)、[CoreTextMoreC](ProofLedgerCoreTextMoreC.md)、[CompatGoMoreH](ProofLedgerCompatGoMoreH.md)、[CoreAlgMoreD](ProofLedgerCoreAlgMoreD.md)、[CompatGoMoreI](ProofLedgerCompatGoMoreI.md)、[CompatGoMoreJ](ProofLedgerCompatGoMoreJ.md)、[CompatGoMoreK](ProofLedgerCompatGoMoreK.md)、[CompatGoMoreL](ProofLedgerCompatGoMoreL.md)、[CryptoMoreC](ProofLedgerCryptoMoreC.md)、[CompatZigMoreM](ProofLedgerCompatZigMoreM.md)）。需要特别说明：标准库共 455 个模块、约 2.9 万个函数，当前 138 个 `Stdlib*.lean` 文件给出了其中一大批核心/纯算法/协议解析/兼容层模块关键函数的模型与定理，但仍**远未覆盖全部 455 个模块的每个函数**；操作系统/网络 I/O、FFI、加密安全归约、硬件与并发调度、运行时与编译器实现的一致性等均未在 Lean 中完整证明，各账本逐项列出未覆盖函数、抽象假设与剩余源级发现。

## 核心片段与表层语法的对应

`Core.lean` 建模的是设计文档表层语法的一个严格子集：

- 变量带整数/布尔类型（模型里用 `List Ty` 与自然数下标变量表示）；
- 表达式：字面量、布尔值、变量、`+ - * / %`、`== != < <=`、`and or not`、`if ... then ... else ...`；
- 语句：`skip`、赋值、顺序执行 `seq`、`if`、`while`、`return`；
- 源代码中的块 `{ s1; s2; ... }` 在核心模型中脱糖为右结合的 `seq` 并以 `skip` 收尾（`block : List Stmt → Stmt`）；
- 整数字面量为自然数；除法/取模采用 Lean `Nat` 约定（除以零结果取 0），布尔值用 `0`/`1` 表示，`and/or/not` 以非零为真；
- 初始存储满足 `StoreOk ctx st`，即布尔变量只取 `0` 或 `1`。

字符串、记录/选择类型、命名参数、通道与并发、异常等表层特性不在此核心形式化范围内（它们位于设计文档的完整语法中）。

## 主要定理

| 定理 | 含义 |
| --- | --- |
| `eval_has_type` | 若表达式 `e : t` 且存储良类型，则 `eval st e` 是类型 `t` 的值（布尔值仍为 0/1） |
| `typeCheck_sound` / `typeCheck_complete` | 表达式类型检查器对声明式类型关系可靠且完备 |
| `checkStmt_sound` / `checkStmt_complete` | 语句类型检查器可判定、可靠且完备 |
| `exec_preserves_types` | 大步骤执行保持类型：良类型语句从良类型存储出发，结果存储/返回值仍良类型 |
| `exec_deterministic` | 同一语句从同一存储出发的任意两个大步骤结果相等 |
| `exec_loop_halts` | 若图灵机 `c` 停机到 `cf`，编译出的循环从对应的变量存储执行后得到 `cf` 的编码 |
| `compileTM_wellTyped` | 编译出的核心程序通过声明式良类型关系（由检查器可靠性得到） |
| `compileTM_exec` | 编译出的程序体从 `initStore c` 执行到停机配置的存储 |
| `turing_complete` | 主定理：对任意图灵机 `tm` 和 `TMHalts tm c cf`，编译程序类型检查返回 `true`、良类型，并精确模拟停机结果（`state/left/right` 与 `cf` 一致） |

## 图灵机编码与编译策略

- 磁带用两个自然数编码：`left` 为头左侧格子的 base-`k` 数字（最低位紧邻头左侧），`right` 为头及其右侧格子（最低位是当前头格）；当前符号为 `right % k`。
- `TM.step` 按转移表顺序选择第一条 `(state, symbol)` 匹配的转移；无匹配即停机。
- 编译出的程序使用 8 个整数变量：`state, left, right, sym, running, nstate, write, move`（下标 0–7）。
- 循环体每次执行：`sym := right % k`；将 `running := 0`；用嵌套 `if` 链匹配有限转移表并设置 `nstate/write/move/running=1`；若 `running != 0` 则按左右移动更新 `left/right` 并设置 `state := nstate`，否则跳过。外层 `while running != 0` 在没有匹配转移后的下一轮终止。

## 说明与边界

- 该形式化证明了“核心语言片段 + 该编译策略”的可行性与图灵完备性，不替代对完整表层语言（词法分析、布局规则、字符串插值、模块系统等）的实现与测试。
- 证明覆盖所有图灵机停机运行；不停机运行对应编译程序的发散循环，这是图灵完备语言的预期行为。
- 机器整数采用任意精度自然数模型，未对固定宽度溢出建模。
