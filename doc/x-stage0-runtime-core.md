# X stage0 自举运行时核心规格与原型

本文档定义 X 语言自举（stage0）编译器/运行时核心的最小原语边界、ABI、错误码、内存与所有权约定、平台差异、测试策略与分阶段实现顺序，并记录 `compiler/stage0_runtime/` 中当前可运行原型的范围与限制。原型**没有**修改 `stdlib/`、`compiler/lib/`、`test/`、`formal/` 或 `compiler/stage1/`。

- 基线文档：`doc/x-standard-library-design.md` §8.5（自举边界与运行时原语收敛）。
- 当前运行时实现来源：`compiler/lib/runtime_source.ml`（C23 内嵌运行时，`_runtime_<name>` 经 `compiler/lib/codegen.ml` 映射为 `x_builtin_<name>`）与 `compiler/lib/lower.ml` 中的 builtin 元数表。
- 标准库调用点来源：19 个自举闭包模块全部位于 `stdlib/`。
- 原型目录：`compiler/stage0_runtime/`。

## 1. 结论先行（实测统计与原型状态）

### 1.1 76 个原语实测统计（2026-12-27 WIP 基线实测最小集）

使用 `python -I compiler/tools/stage0_check.py` 对 19 个闭包模块扫描（先去注释/字符串；脚本在仓库 `compiler/tools/stage0_check.py`，阈值 `BUDGET_KINDS=76` / `BUDGET_CALLS=82`）。2026-12-27 的 `legion/wip-baseline` 把 panic 迁移到纯 X `errors.panic`（`_runtime_fail` 由 62 处降为 0）、把 `bytes_get` 收敛为单一 `bytes_at` 边界（bytes 调用 64 → 13），并新增 `io_from_fd`/`io_fd`、`time_utc_parts` 与 15 个 `process_raw_*` 原始句柄边界（原始正则 77/90，差异仅在 `errors.x`、`time.x` 注释）：

| 类别 | 原语数 | 调用点数 | 说明 |
| --- | ---: | ---: | --- |
| 平台（`fs_*` / `io_*` / `os_*` / `process_*` / `time_*`） | 63 | 68 | `fs_*` 12 个/14 处，`io_*` 17 个/20 处，`os_*` 12 个/12 处，`process_*` 17 个/17 处，`time_*` 5 个/5 处 |
| 字节缓冲区（`bytes_*`） | 12 | 13 | `bytes_from_string` 2 处（`bytes.x`、`errors.x` 各 1），其余 11 个各 1 处（均在 `bytes.x`） |
| 其他 | 1 | 1 | `_runtime_thread_available_parallelism` 1 处；`_runtime_fail` 0 处（改用纯 X `errors.panic`，闭包内 63 处调用） |
| **合计** | **76** | **82** | 与 `stage0_check.py` 阈值 `BUDGET_KINDS=76` / `BUDGET_CALLS=82` 一致（上一版 2026-12-23 为 59/176） |

19 个闭包模块的实际路径：

| 模块 | 路径 | 模块 | 路径 |
| --- | --- | --- | --- |
| `bytes` | `stdlib/core/data/bytes.x` | `errors` | `stdlib/core/lang/errors.x` |
| `filesystem` | `stdlib/platform/fs/filesystem.x` | `format` | `stdlib/core/text/format.x` |
| `io` | `stdlib/platform/io/io.x` | `limits` | `stdlib/core/lang/limits.x` |
| `lists` | `stdlib/core/data/lists.x` | `maps` | `stdlib/core/data/maps.x` |
| `os` | `stdlib/platform/os/os.x` | `parse` | `stdlib/core/lang/parse.x` |
| `path` | `stdlib/platform/fs/path.x` | `process` | `stdlib/platform/process/process.x` |
| `strings` | `stdlib/core/text/strings.x` | `testing` | `stdlib/core/lang/testing.x` |
| `time` | `stdlib/platform/time/time.x` | `unicode` | `stdlib/core/text/unicode.x` |
| `bigint` | `stdlib/core/math/bigint.x` | `floattext` | `stdlib/core/text/floattext.x` |
| `unicode_data16` | `stdlib/core/text/unicode_data16.x` | | |

其中 `format`、`limits`、`lists`、`maps`、`parse`、`strings`、`testing`、`bigint`、`floattext`、`unicode`、`unicode_data16`、`path` 为零原语（panic 通过纯 X `errors.panic`）；`errors` 现在是 `errors.panic` 的 panic sink（`io_flush`×2、`io_write`、`bytes_from_string`），真正触碰平台/字节边界的是 `bytes`、`errors`、`filesystem`、`io`、`os`、`process`、`time`。

### 1.2 原型的真实范围与限制（诚实声明）

原型文件（均在 `compiler/stage0_runtime/`）：

| 文件 | 性质 | 状态 |
| --- | --- | --- |
| `stage0_bytes.x` | 纯 X 字节缓冲区模块（不调用任何 `_runtime_bytes_*`，也不使用编译器内建 `Bytes` 类型） | 12 个字节原语的纯 X 原型均实现；用 X `[integer]` 列表作后备存储，非最终零原语/零分配表示 |
| `stage0_platform.x` | 平台层薄 FFI 桥接实现 | 45 个平台原语全部实现（Windows x64 + zig cc 经 FFI 实测，见下）；另实现 1 个 45 项清单外的辅助函数 `stage0_platform_os_available_parallelism`（对应 `_runtime_thread_available_parallelism`）。POSIX 分支按 Linux x86-64 结构布局编写但未在本机运行，且 POSIX `process.run` 明确返回 status 7（unsupported），未伪造实现 |
| `stage0_runtime_selftest.x` | 自测程序 | 自带 `stage0_bytes.x` + `stage0_platform.x` 的等价拼接副本（因 `compiler/stage0_runtime/` 不在默认 `X_STDLIB` 搜索路径内，精确命令 `./compiler/_build/default/bin/x.exe run compiler/stage0_runtime/stage0_runtime_selftest.x` 必须零配置可运行）；123 项检查通过，退出码 0 |

**Bootstrap bridge 声明**：`stage0_platform.x` 使用了下列桥接原语：

- `_runtime_ffi_load` / `_runtime_ffi_lookup` / `_runtime_ffi_call0..7`（原型实际使用 `call0/1/2/3/4/5/6/7`；未使用 `call8` 与 callback）；
- `_runtime_mem_alloc` / `_runtime_mem_alloc_wstr` / `_runtime_mem_alloc_cstr` / `_runtime_mem_free` / `_runtime_mem_read` / `_runtime_mem_read_cstr` / `_runtime_mem_read_wstr` / `_runtime_mem_write_cstr`（`write_cstr` 仅用于把定长小端整数/二进制字符串写入 OS 结构或管道缓冲）；
- `_runtime_bytes_get`（仅在 `stage0_platform_raw_u64`/`raw_u32`/`append_raw`/端序探测中从 OS 结构内存解码字节）；
- Windows x64 `naked function` + `naked_asm` 存根 `stage0_platform_win_raw_call10`（仅用于 10 参数的 `CreateProcessW`，按 MS x64 ABI 重排参数，不含 `_r2` 保存）以及一个内联 `asm` 原生 32 位存储 `stage0_platform_native_store_u32`（仅用于字节序探测）。

这些 `_runtime_ffi_*` / `_runtime_mem_*` **不属于** §8.5 的 76 个原语闭包，它们是当前 stage0 编译器的 bootstrap 桥接器；`stage0_platform.x` **没有**调用 45 个目标平台原语（`_runtime_fs_*`、`_runtime_io_*`、`_runtime_os_*`、`_runtime_process_*`、`_runtime_time_*`）中的任何一个。它们必须在后续阶段被 stage0 自己的 syscall/OS shim 替换；本文档不把它们伪装成最终零原语实现。

**原型已实现并实测的平台函数（45/45，Windows x64 + zig cc + `ucrtbase.dll`/`kernel32.dll`/`shell32.dll` 经 FFI）**：

- time（4/4）：`time_monotonic_ns`、`time_wall_ns`、`time_sleep_ns`、`time_local_parts`；
- fs（12/12）：`fs_exists`、`fs_open`、`fs_read_all`、`fs_write_all`、`fs_metadata`、`fs_list_directory`、`fs_create_directory`、`fs_create_directories`、`fs_remove_file`、`fs_remove_directory`、`fs_rename`、`fs_temp_directory`；
- io（15/15）：`io_stdin`、`io_stdout`、`io_stderr`、`io_read`、`io_write`、`io_flush`、`io_close`、`io_is_closed`、`io_read_line`、`io_seek`、`io_tell`、`io_eof`、`io_error`、`io_clear_error`、`io_ungetc`（512 槽句柄表：槽 1/2/3 为标准流，文件从 4 起；每槽底层保存 libc `FILE*`，尚无 socket/raw fd/ConPTY 多态）；
- os（12/12）：`os_program_name`、`os_arguments`、`os_environment`、`os_set_environment`、`os_remove_environment`、`os_current_directory`、`os_change_directory`、`os_home_directory`、`os_executable_path`、`os_process_id`、`os_platform_info`、`os_exit`；
- process（2/2）：`process_run`、`process_shell`。

说明：上一版本曾按 18/45 统计，其中把 `os_available_parallelism`（对应 §3.7 的 `_runtime_thread_available_parallelism`，不在 45 项平台清单内）计入 os 2/12；严格按 45 项清单旧实现为 17 项。当前 45 项已全部补齐，`stage0_platform_os_available_parallelism` 仍作为 45 项外的辅助原语实现保留。**WIP 基线新增的 18 个平台原语（`io_from_fd`、`io_fd`、15 个 `_runtime_process_*` 原始句柄原语、`time_utc_parts`）尚未在原型中实现：当前原型覆盖 58/76 原语（45 旧平台 + 12 bytes + 1 并行度），新增 18 个待实现（见 §3.2/§3.3/§3.5/§3.6 的“未实现”行）。**

**原型未完成/与最终运行时不同的部分**：

1. `stage0_bytes.x` 用 `[integer]` 列表存储字节，没有 `cap` 字段、没有 O(1) 连续原始内存、没有容量翻倍策略、没有与 stage0 GC/分配器集成；`to_string` 返回 `(ok: boolean, text: string)` 而非 C 运行时的 `string | none`；越界/非法参数用语言级 `throw`（可被 `catch`）模拟 C 运行时的不可捕获 panic（`_runtime_fail`）；`new(capacity)` 仅校验上限，不预分配。
2. `stage0_platform.x` 的 Windows 路径经 `ucrtbase.dll` + `kernel32.dll` + `shell32.dll` 动态符号调用；没有 GIL/运行时锁释放，也没有 socket/raw fd/ConPTY 多态句柄（io 槽表底层仍是 libc `FILE*`）。`io_read` 通过 `ferror`/`errno` 区分读错误与 EOF；`io` 拒绝已关闭/越界句柄并返回 status 11；标准流关闭只 `fflush` 并标记 `closed`（不 `fclose`）。`process_run` 是单线程降级实现：Windows 用 `CreatePipe` 三条管道 + x64 `naked_asm` 10 参数存根调用 `CreateProcessW`，单线程用 `PeekNamedPipe`/`ReadFile` 轮询收集 stdout/stderr（替代 C 运行时的两个读线程）；stdin 在开始读取输出前全量写入（与 C 运行时顺序一致），因此极大 stdin 与子进程输出交错时可能阻塞；无取消/超时/信号 kind（Windows kind 恒 0）；POSIX `process_run` 明确返回 status 7 `unsupported`。`process_shell` Windows 直接 `_wsystem`，POSIX `system` 的 wait 状态解码未测。`fs_metadata` 的 `mtime_ns` 仍为秒级精度（`st_mtime * 1e9`）；`fs_list_directory` 顺序不保证；`fs_open` 仍不校验/规范化 mode 字符串；`fs_temp_directory` Windows 仍用 `GetTempPathW`（与 C 运行时的 `TMPDIR/TEMP/TMP` 优先级略有差异且含结尾分隔符）；`time_monotonic_ns` Windows 仍用 `GetTickCount64`（毫秒粒度）；`time_local_parts` Windows 用 `_localtime64_s` + `GetTimeZoneInformation` 复刻 C 运行时 Bias/StandardBias/DaylightBias 逻辑，非法时间用 `throw` 模拟 panic；`os_platform_info` 在 Windows 运行时探测（`GetSystemInfo` 架构 + 堆指针位宽 + 内联 asm 端序存储），最终仍应由目标三元组常量替换；`os_exit` 调用 `fflush(NULL)` 后调用 ucrt `exit`（不返回，自测不直接调用以免终止测试进程）。多数函数按 `errno`/Win32 错误码映射到统一 status（消息 Windows 用 `FormatMessageA`），但 `fs_read_all`/`fs_write_all` 等旧路径仍有固定 status 10 的粗粒度分支。POSIX 分支按 Linux x86-64 结构偏移（`stat`/`dirent`/`struct tm`）编写，未在本机执行；`os_platform_info` POSIX 用 `uname`，`os_arguments` POSIX 读 `/proc/self/cmdline`，均未验证。
3. 没有 stage0 GC/内存分配器、没有 `_runtime_fail` 原语实现、没有多线程/并发运行时；阶段 0 采用单线程假设；`os_exit` 已实现但 `_runtime_fail` 仍以语言级 `throw` 模拟。
4. `stage0_runtime_selftest.x` 为满足精确调用命令而内置模块副本；修改模块后需重新生成该副本（见 §8.2 的校验命令）。另已用 `X_STDLIB=compiler/stage0_runtime` 临时驱动验证了 `import stage0_bytes` / `import stage0_platform` 的真实模块路径（覆盖全部新平台函数、进程、目录、环境与本地时间）。

## 2. 当前 C 运行时边界与 stage0 ABI 约定

### 2.1 当前 C23 运行时的值、对象与锁

- 值表示：64 位 NaN-boxed `XVal`。小整数（48 位有符号）内联在 `0xFFF9` 标签；超出 48 位范围但仍在 `int64_t` 内的整数装箱为 `K_INT64` 堆对象；字符串 `XStr`、列表/映射/记录/choice/元组/闭包/通道/任务组/构建器/`Bytes` 均为堆对象。
- `Bytes` 在 C 运行时中是 `K_BYTES` 的 `XBuilder` 对象：`XObj` 头 + `char *data` + `size_t len` + `size_t cap`。`data` 始终以 NUL 结尾，由 `malloc/realloc/free` 管理；容量最小 16，`_runtime_bytes_new` 接受 `0..1073741824` 字节容量；GC 负责释放 `XBuilder` 对象及 `data` 缓冲区，并计入 `x_payload_add/sub` 存活字节统计。
- GC：精确标记-清除（非移动），根来自所有已注册线程的 `XFrame` 槽位、待处理异常值与全局变量；运行时使用可重入全局锁（GIL）序列化 X 代码并协调多线程 GC。阻塞 IO/睡眠通过 `x_gil_release` / `x_gil_acquire` 释放锁。
- 构建返回对象时常用 `x_gc_suppress = true` 临时抑制 GC，防止在元组/列表字段尚未被根引用前触发回收；stage0 运行时必须保留等价的不变量（分配点安全、返回值先根化）。
- 标准库错误约定：`_runtime_*` 原语返回 `(status, payload)` 二元组（由 C 的 `x_rt_result2` 构造）或直接标量；`status == 0` 表示成功，非 0 为 `errors.ErrorKind` 代码 + 1；错误时 `payload` 为错误消息字符串（部分原语返回 `string | none` 或布尔值，见 §2.3）。

### 2.2 错误码与状态映射

`errors.ErrorKind` 的代码与运行时 `status`（代码 + 1）：

| ErrorKind | 代码 | status | 典型来源 |
| --- | ---: | ---: | --- |
| `not_found` | 0 | 1 | `ENOENT`、Win32 `ERROR_FILE_NOT_FOUND/PATH_NOT_FOUND/INVALID_DRIVE` |
| `permission_denied` | 1 | 2 | `EACCES/EPERM`、Win32 `ERROR_ACCESS_DENIED/PRIVILEGE_NOT_HELD` |
| `already_exists` | 2 | 3 | `EEXIST`、Win32 `ERROR_FILE_EXISTS/ALREADY_EXISTS` |
| `invalid_input` | 3 | 4 | `EINVAL`、Win32 `ERROR_INVALID_NAME/INVALID_PARAMETER`，以及参数校验失败（return `x_rt_errmsg(4, ...)`） |
| `invalid_data` | 4 | 5 | 字节流非合法 UTF-8 等（`bytes.to_string` 由 X 包装层直接构造错误） |
| `out_of_range` | 5 | 6 | `ERANGE`、Win32 `ERROR_INSUFFICIENT_BUFFER/MORE_DATA` |
| `unsupported` | 6 | 7 | `ENOSYS`、Win32 `ERROR_NOT_SUPPORTED/CALL_NOT_IMPLEMENTED`，以及不支持的句柄操作 |
| `interrupted` | 7 | 8 | `EINTR` |
| `would_block` | 8 | 9 | `EAGAIN/EWOULDBLOCK`（网络/非阻塞） |
| `io_failure` | 9 | 10 | 其他 errno/Win32 错误、写失败、读失败、句柄格式异常 |
| `invalid_state` | 10 | 11 | 句柄已关闭/无效、`fenv` 环境无效、`filelock` 无效等 |
| `other` | 11 | 12 | 保留 |

X 运行时通用 errno 映射（`x_rt_status_from_errno`）：`ENOENT→1`、`EACCES/EPERM→2`、`EEXIST→3`、`EINVAL→4`、`ERANGE→6`、`ENOSYS→7`、`EINTR→8`、`EAGAIN/EWOULDBLOCK→9`，其余 `→10`。Win32 映射（`x_rt_status_from_winerror`）按上表；错误消息 Windows 用 `FormatMessageA` 并去掉末尾 CR/LF，POSIX 用 `strerror(err)`。`errors.from_runtime(status, message)` 用 `status - 1` 还原 `ErrorKind`，因此原语绝不能把 `errno` 原值或 `-1` 直接放进 `status`。

stage0 要求：

1. 每次系统调用/FFI 返回后**立即**保存 errno 或 `GetLastError()`（后续调用可能覆盖）；
2. 校验类错误直接使用 `4`/`7`/`11` 等状态；
3. 统一走同一个 `error_from_status(status, message)` 路径，最终 `Error` 保留 kind、message（可扩展保留原始码）；
4. 不得使用全局 last-error 变量作为 API 契约（与设计文档 §8.3 一致）。

### 2.3 ABI 签名与结果形状约定

- 类型记号：`Bytes` 表示 stage0 字节缓冲区句柄/引用（原型中是 `Stage0ByteBuf`）；`handle` 是整数句柄（`0` 无效，标准流 `1/2/3`，文件从 `4` 起）；`status` 见 §2.2；`msg` 是错误消息字符串；`unit` 表示无载荷。
- 大多数平台原语返回 `(status, payload)`：成功 `(0, payload)`，失败 `(非0, msg)`。
- 例外（不是通用 `(status, payload)`）：
  - `_runtime_bytes_to_string`：成功返回 `string`，非法 UTF-8 返回 `none`；`bytes` 其余原语直接返回 `Bytes`/`integer`/`unit` 或 panic。
  - `_runtime_fs_exists`、`_runtime_io_eof`、`_runtime_io_error`、`_runtime_io_is_closed`：返回 `boolean`，无错误状态。
  - `_runtime_fs_temp_directory`：返回 `string`，无错误状态。
  - `_runtime_os_program_name`、`_runtime_os_arguments`、`_runtime_fs_temp_directory`：直接返回值。
  - `_runtime_os_environment`、`_runtime_os_home_directory`：返回 `(found: boolean, value: string)`。
  - `_runtime_os_platform_info`：返回 5 元组 `(name, arch, pointer_bits, endian, family)`。
  - `_runtime_time_local_parts`：返回 7 元组 `(year, month, day, hour, minute, second, offset_seconds)`；`time_monotonic_ns`/`time_wall_ns` 返回 `int64` 纳秒；`time_sleep_ns` 返回 `unit`（负值 panic）。
  - `_runtime_process_run`：成功 `(0, (kind, code, stdout_bytes, stderr_bytes))`；`kind=0` 正常退出、`kind=1` 被信号终止（POSIX）；失败 `(非0, msg)`。
  - `_runtime_io_read_line`：**3 元组** `(status, has_line: boolean, Bytes | msg)`，失败时第二项 `false`、第三项为错误消息；无换行 EOF 时 `status=0, has_line=false` 且第三项为空字节。
  - `_runtime_fs_metadata`：成功 `(0, (size, is_file, is_directory, mtime_ns))`；失败 `(非0, msg)`。
  - `_runtime_fs_list_directory`：成功 `(0, [(name, is_file, is_directory), ...])`；失败 `(非0, msg)`。
  - `_runtime_fail`、`_runtime_os_exit`：不返回（panic/exit）。

> **原型适配形状说明**：`stage0_platform_*` 尚未使用最终 `Bytes` 与 `(status, payload)` 包装，而是以 `[integer]` 表示字节列表，并把错误消息作为末尾返回值：`fs_metadata -> (status, size, is_file, is_directory, mtime_ns, msg)`、`fs_list_directory -> (status, [(name, is_file, is_directory)], msg)`、`io_read_line -> (status, has_line, [integer], msg)`、`io_seek`/`io_tell -> (status, pos, msg)`、`os_current_directory`/`os_executable_path -> (status, text, msg)`、`process_run -> (status, kind, code, stdout_[integer], stderr_[integer], msg)`、`process_shell -> (status, code, msg)`；`os_environment`/`os_home_directory -> (boolean, string)`，`os_arguments -> [string]`，`os_platform_info` 5 元组与 `time_local_parts` 7 元组与上表一致；布尔原语直接返回 `boolean`；`os_exit` 不返回。另提供仅用于自测/诊断的辅助函数 `stage0_platform_parse_command_line` / `stage0_platform_raw_command_line`（Windows）与 `stage0_platform_utf8_from_bytes`，不属于 45 项原语清单。

### 2.4 内存/GC 所有权与原始内存边界

- **X 值归 GC/运行时所有**：`Bytes`、字符串、列表、记录/元组、闭包等由 stage0 GC（或运行时显式管理）持有；stage0 必须明确根集合与安全点。当前 C 运行时使用非移动标记-清除；若 stage0 采用移动式 GC，则任何跨越分配点的 `Bytes.data`/字符串原始指针都失效，必须在进入可能分配/GC 的代码前复制或重新获取。
- **Bytes 的 raw buffer 边界**：`Bytes.data` 是 `malloc` 分配的连续内存，生命周期与 `Bytes` 对象绑定（GC 回收对象时 `free`）。`copy`/`slice` 返回独立的新缓冲区（切片是复制，不是视图）；`append_bytes` 必须支持自追加（先取源长度或复制，再扩容/拷贝）；`io_write` 在 C 运行时先把 `Bytes` 内容复制到临时 `malloc` 缓冲再释放 GIL，避免阻塞期间其他线程修改/GC 影响；stage0 若并发也需采用同等快照或不变量。
- **OS/FFI 原始内存不归 GC**：`_runtime_mem_*`、路径 UTF-8/UTF-16 转换缓冲、`fopen` 的 `FILE*`、管道、进程句柄、线程句柄均需显式释放。当前 C 运行时对路径字符串通常先 `malloc` 成 C 字符串再调用系统 API，返回时 `free`；`x_rt_bytes_from_data` 在 `x_gc_suppress` 下构造返回 `Bytes`。
- **句柄是显式资源，不是 GC 资源**：当前实现使用 512 槽表（`X_FILE_SLOT`），标准流 `1/2/3` 为 `owned=false`，文件/套接字/raw fd/ConPTY 为 `owned=true`；`io.close` 对已关闭/无效句柄返回 status 11；关闭标准流只 `fflush` 并标记关闭，不 `fclose`；没有 finalizer，忘记 close 会泄漏 OS 资源。stage0 应保留“显式 close + 幂等错误”约定；若未来加 finalizer，也应仅作兜底。
- **多线程/锁**：当前运行时用可重入全局锁保护 X 值；阻塞 I/O、睡眠、进程等待释放锁；文件槽有 `lock` 计数以协调取消。stage0 初期单线程可省略 GIL，但 ABI 不得假设“系统调用期间 GC 无法运行”之外的行为；一旦支持线程，必须恢复等价的阻塞释放与根扫描。
- **返回值所有权**：所有返回给 X 的字符串/字节/列表由调用者作为普通 GC 值持有；OS 原始缓冲在构造返回值后立即释放；错误消息也构造为 X 字符串，不得返回悬垂 C 指针。

## 3. 76 个原语逐项表

说明：表中的“阶段”是建议实现阶段（§5）。“FFI 原型”指当前 `compiler/stage0_runtime/stage0_platform.x` 已实际实现并经 Windows x64 自测验证的 bootstrap 桥接版本；“未实现”指仅有本规格与目标策略，原代码中不含伪造 stub。

### 3.1 字节缓冲区（12 个，`bytes.x`；`errors.x` 另调用 `bytes_from_string` 1 处）

| 原语 | 所属模块 / 调用点 | 当前 C 运行时实现要点（含 Win/POSIX 差异） | ABI 签名 | X stage0 实现策略与阶段 |
| --- | --- | --- | --- | --- |
| `_runtime_bytes_new` | `bytes.bytes_new`（`bytes.new`） | 校验 cap `0..1073741824`，否则 panic；`x_bytes_alloc(0, cap)` 分配最小 16 字节且 `cap>=len+1`，NUL 结尾，GC `K_BYTES` 对象并 `x_payload_add(cap)` | `cap:int -> Bytes` | 纯 X 缓冲区/stage0 分配器接口；阶段 1。原型 `stage0_bytes_new` 用 `[integer]` 列表，仅校验容量上限，不预分配 |
| `_runtime_bytes_from_string` | `bytes.bytes_from_string`（`bytes.from_string`） | 要求 `string`；按 `XStr` 原始 UTF-8 字节分配 `len+1` 并 memcpy，NUL 结尾 | `text:string -> Bytes` | 纯 X：按 Unicode 标量遍历 X 字符串并编码 UTF-8（或最终直接共享/复制字符串字节）；阶段 1。原型已实现 |
| `_runtime_bytes_to_string` | `bytes.bytes_to_string`（`bytes.to_string`） | 严格 UTF-8 校验（拒绝过长编码、代理区、`>U+10FFFF`），合法则 `x_make_string`，非法返回 `none` | `Bytes -> string \| none` | 纯 X 校验+解码（`StringBuilder`）；阶段 1。原型 `stage0_bytes_to_string` 返回 `(ok, text)`，非法返回 `(false,"")` |
| `_runtime_bytes_length` | `bytes.bytes_length`（11 处：`bytes_length/is_empty/get/find/equal/compare/internal_find_from`） | 取 `XBuilder.len`，O(1) | `Bytes -> int` | 纯 X 字段访问；阶段 1。原型已实现 |
| `_runtime_bytes_copy` | `bytes.bytes_copy`（`bytes.copy`） | 新建同长缓冲区并 memcpy，独立所有权 | `Bytes -> Bytes` | 纯 X 分配+逐字节/块拷贝；阶段 1。原型已实现 |
| `_runtime_bytes_get` | `bytes.x` 40 处（`bytes_get/find/equal/compare/starts_with/ends_with/internal_find_from/internal_in_set/trim_*/replace_n/fields/lines/equal_fold/to_lower/to_upper/to_title/map` 等），`io.x` 3 处（`io_buffered_read_line`） | 要求 `Bytes`；下标 `<0` 或 `>=len` panic；返回无符号字节 | `(Bytes, index:int) -> int` | 纯 X 数组访问 + 边界检查；阶段 1。原型越界 `throw`（最终应为不可捕获 panic） |
| `_runtime_bytes_set` | `bytes.bytes_set`（`bytes.set`） | 检查下标与值 `0..255`，否则 panic；原地写 | `(Bytes, index:int, value:int) -> unit` | 纯 X 原地写；阶段 1。原型已实现 |
| `_runtime_bytes_append_byte` | `bytes.bytes_append`（`bytes.append`） | 检查 `0..255`；`x_builder_append_bytes` 预留并倍增容量，写 NUL | `(Bytes, value:int) -> unit` | 纯 X push + 长度更新（最终带容量翻倍）；阶段 1。原型已实现 |
| `_runtime_bytes_append_bytes` | `bytes.bytes_append_bytes` | 要求两个 `Bytes`；若 `b == other` 先取 `n=len`、reserve 后 memcpy 自身；否则 append 源数据 | `(Bytes, other:Bytes) -> unit` | 纯 X 先捕获源长度、保证自追加；阶段 1。原型已实现并自测 |
| `_runtime_bytes_append_string` | `bytes.bytes_append_string` | 要求 `string`；追加其 UTF-8 字节 | `(Bytes, text:string) -> unit` | 纯 X 按标量编码追加；阶段 1。原型已实现 |
| `_runtime_bytes_slice` | `bytes.bytes_slice`（`bytes.slice`） | 检查 `0<=start<=stop<=len` 否则 panic；分配新缓冲区并复制（非视图） | `(Bytes, start:int, stop:int) -> Bytes` | 纯 X 新缓冲区复制；阶段 1。原型已实现 |
| `_runtime_bytes_clear` | `bytes.bytes_clear`（`bytes.clear`） | `len=0`、`data[0]='\0'`，保留已分配容量 | `Bytes -> unit` | 纯 X 清空；阶段 1。原型清空列表，无容量保留语义 |

### 3.2 文件系统（12 个，`filesystem.x` / `os.x`）

| 原语 | 所属模块 / 调用点 | 当前 C 运行时实现要点（含 Win/POSIX 差异） | ABI 签名 | X stage0 实现策略与阶段 |
| --- | --- | --- | --- | --- |
| `_runtime_fs_open` | `filesystem.filesystem_open`（`filesystem.open`） | 校验 mode 长度 `<14` 且字符集 `rwab+x`，自动补 `b`；Windows `_wfopen`（路径 UTF-8→UTF-16，`CP_UTF8/MB_ERR_INVALID_CHARS`）；POSIX `fopen`；在 512 槽表中从索引 3 找空槽，返回 `slot_index+1`；`errno→status` | `(path:string, mode:string) -> (status, handle:int \| msg)` | 阶段 2：POSIX `openat` syscall（x86-64/AArch64 asm），Windows `CreateFileW`（Win32 FFI shim 或 ntdll syscall 包装）+ stage0 句柄表。原型：FFI `_wfopen`/`fopen` + 512 槽句柄表（槽 1..3 标准流，文件 4..512；底层为 `FILE*`），仍不校验/规范化 mode 字符串 |
| `_runtime_fs_read_all` | `filesystem.filesystem_read_bytes`（`filesystem.read_bytes`） | `fopen("rb")`；8 KiB 块 `fread` 到增长缓冲 `XBuf`；`ferror` 时映射 errno；`fclose`；在 `x_gc_suppress` 下构造 `Bytes` | `path:string -> (status, Bytes \| msg)` | 阶段 2：`openat/fstat/read` 循环（或 FFI）；返回 stage0 Bytes。原型：`_wfopen` + `fgetc` 循环写入 `[integer]`，粗粒度状态 |
| `_runtime_fs_write_all` | `filesystem.filesystem_write_bytes`、`filesystem_append_text`、`filesystem_append_bytes`（3 处） | `fopen("wb"/"ab")`；`fwrite` 全部字节；检查 `fflush`/`fclose`；失败映射 errno status | `(path:string, data:Bytes, append:boolean) -> (status, unit \| msg)` | 阶段 2：`openat/write/fsync?`（当前运行时只 fflush，不强制 fsync）；原型：`_wfopen` + `fputc` 循环 + `fflush`/`fclose` |
| `_runtime_fs_exists` | `filesystem.filesystem_exists`（`filesystem.exists`） | Windows `GetFileAttributesW != INVALID_FILE_ATTRIBUTES`（UTF-16）；POSIX `stat(path)==0`；无错误状态 | `path:string -> boolean` | 阶段 2：`GetFileAttributesW` / POSIX `newfstatat`；原型 `_waccess`/`access`（不可区分权限错误，仅存在性） |
| `_runtime_fs_metadata` | `filesystem.filesystem_metadata`（`filesystem.metadata`） | Windows `_wstat64`；POSIX `stat`；返回 `(size, is_file, is_dir, mtime_ns)`，其中 `mtime_ns = st_mtime * 1e9`（**秒级精度**）；错误 `errno→status` | `path:string -> (status, (int,bool,bool,int) \| msg)` | 阶段 3：Win `GetFileAttributesExW`/`_wstat64` FFI，POSIX `newfstatat/statx` asm；FFI 原型已实现（Windows `_wstat64` 结构解码；`mtime_ns` 秒级精度；POSIX `stat` 按 Linux x86-64 偏移未测） |
| `_runtime_fs_list_directory` | `filesystem.filesystem_list_directory`（`filesystem.list_directory`） | Windows `FindFirstFileW/FindNextFileW` 模式 `dir\*`（UTF-16→UTF-8，跳过 `.`/`..`）；POSIX `opendir/readdir` 后再对每个名字 `stat` 拼完整路径；成功返回 `[(name,is_file,is_dir)]`，失败映射 status | `path:string -> (status, [(string,bool,bool)] \| msg)` | 阶段 3：POSIX `getdents64` + `newfstatat`，Windows `FindFirstFileW/FindNextFileW`（FFI 或 asm）；FFI 原型已实现（Windows `FindFirstFileW/FindNextFileW` 跳过 `.`/`..`；POSIX `opendir/readdir` + `stat` 按 Linux x86-64 偏移未测；顺序不保证） |
| `_runtime_fs_create_directory` | `filesystem.filesystem_create_directory`（`filesystem.create_directory`） | Windows `_wmkdir`；POSIX `mkdir(path, 0777)`；失败 errno→status | `path:string -> (status, unit \| msg)` | 阶段 2：POSIX `mkdirat` asm，Windows `_wmkdir`/`CreateDirectoryW`；原型 FFI 已实现 |
| `_runtime_fs_create_directories` | `filesystem.filesystem_create_directories`（`filesystem.create_directories`） | 逐字符扫描 `/` 与 `\`，对每个非空前缀调用 mkdir；忽略 `EEXIST`；Windows 每次转 UTF-16 调 `_wmkdir` | `path:string -> (status, unit \| msg)` | 阶段 2/3：纯 X 分割路径 + 单目录原语；FFI 原型已实现（逐前缀 `_wmkdir`/`mkdir`，忽略 `EEXIST`） |
| `_runtime_fs_remove_file` | `filesystem.filesystem_remove_file`（`filesystem.remove_file`） | Windows `_wremove`；POSIX `remove`；失败 errno→status | `path:string -> (status, unit \| msg)` | 阶段 2：POSIX `unlinkat`，Windows `_wremove`/`DeleteFileW`；原型 FFI 已实现 |
| `_runtime_fs_remove_directory` | `filesystem.filesystem_remove_directory`（`filesystem.remove_directory`） | Windows `_wrmdir`；POSIX `rmdir`；失败 errno→status | `path:string -> (status, unit \| msg)` | 阶段 2：POSIX `unlinkat(AT_REMOVEDIR)`，Windows `_wrmdir`/`RemoveDirectoryW`；原型 FFI 已实现 |
| `_runtime_fs_rename` | `filesystem.filesystem_rename`（`filesystem.rename`） | Windows `_wrename`；POSIX `rename`；先清 errno，失败 errno→status | `(old:string, new:string) -> (status, unit \| msg)` | 阶段 2：POSIX `renameat2/renameat`，Windows `MoveFileExW`；原型 FFI 已实现（源不存在时返回 1） |
| `_runtime_fs_temp_directory` | `os.os_temporary_directory`（**调用点属 `os.x`，原语前缀 `fs_`**） | 依次取 `TMPDIR`、`TEMP`、`TMP`；Windows 缺失回退 `"."`，POSIX 回退 `"/tmp"`；直接返回字符串，不检查目录是否存在 | `() -> string` | 阶段 2：环境/OS API。原型 Windows `GetTempPathW`（UTF-16→UTF-8 经 bridge）+ POSIX `getenv`；差异：Windows 返回值可能带结尾 `\`，优先级与 `TMPDIR` 不同 |

### 3.3 输入输出与句柄（17 个，`io.x` / `filesystem.x`）

| 原语 | 所属模块 / 调用点 | 当前 C 运行时实现要点（含 Win/POSIX 差异） | ABI 签名 | X stage0 实现策略与阶段 |
| --- | --- | --- | --- | --- |
| `_runtime_io_stdin` | `io.io_stdin` | `x_files_init()` 初始化槽表并把 stdin 放槽 1；Windows 对 stdin/stdout/stderr 调 `_setmode(_O_BINARY)`；返回整数 `1` | `() -> handle` | 阶段 2：Win `GetStdHandle(STD_INPUT_HANDLE)` 包装为句柄 / POSIX fd 0；FFI 原型已实现（Windows `__acrt_iob_func(0)` + `_setmode(_O_BINARY)` 放入槽 1；POSIX dlsym `stdin` 变量未测） |
| `_runtime_io_stdout` | `io.io_stdout` | 同上前提，返回 `2`；Windows 二进制模式 | `() -> handle` | 阶段 2：同上（fd 1 / `STD_OUTPUT_HANDLE`）；FFI 原型已实现（槽 2，Windows 二进制模式；POSIX dlsym `stdout` 未测） |
| `_runtime_io_stderr` | `io.io_stderr` | 同上前提，返回 `3`；Windows 二进制模式 | `() -> handle` | 阶段 2：同上（fd 2 / `STD_ERROR_HANDLE`）；FFI 原型已实现（槽 3，Windows 二进制模式；POSIX dlsym `stderr` 未测） |
| `_runtime_io_read` | `io.io_read` | 校验 `max` 为 `1..1073741824`；查槽（关闭/无效 status 11）；按句柄类型：kind 0 `fread`、kind 1 socket `recv`、kind 2 POSIX raw `read`、kind 3 Windows ConPTY `PeekNamedPipe/ReadFile`（带进程退出 EOF 宽限）；阻塞时释放 GIL；错误映射 `errno`/网络错误；构造 `Bytes` | `(handle:int, max_bytes:int) -> (status, Bytes \| msg)` | 阶段 2/3：POSIX `read`、Windows `ReadFile`/`ReadFileEx`；FFI 原型已实现（512 槽表 + `FILE*`；`fgetc` 循环到 `[integer]`；`ferror`/errno 区分读错误与 EOF；无 GIL/socket/rawfd/ConPTY 多态；POSIX 未测） |
| `_runtime_io_write` | `io.io_write` | 要求 `Bytes`；先把数据复制出 X 堆；kind 0 单次 `fwrite`（可能部分写并返回 written）、kind 1 socket/kind 2 fd 循环写全部、kind 3 ConPTY `WriteFile`；阻塞释放 GIL；返回写入字节数 | `(handle:int, data:Bytes) -> (status, written:int \| msg)` | 阶段 2/3：POSIX `write`、Windows `WriteFile`；FFI 原型已实现（512 槽表 + `FILE*`；`fputc` 循环、返回 written，错误经 errno 映射） |
| `_runtime_io_flush` | `io.io_flush` | 查槽；仅 kind 0 调用 `fflush` 并映射错误；socket/rawfd/pty 视为成功 | `handle:int -> (status, unit \| msg)` | 阶段 2：保持与 C 运行时一致的缓冲刷新语义（当前仅对文件类 `fflush`，不强制 `fsync`/`FlushFileBuffers`）；FFI 原型已实现（512 槽表 + `FILE*`；`fflush`，错误映射） |
| `_runtime_io_close` | `io.io_close` | 校验句柄范围/已用/未关闭（错误 status 11）；kind 1 关闭 socket（owned 时 `closesocket/close`）、kind 2 关闭 raw fd、kind 3 Windows ConPTY 释放伪控制台/管道/进程句柄、kind 0 owned 调用 `fclose`、非 owned（标准流）只 `fflush`；置 `closed=true`；失败返回错误 | `handle:int -> (status, unit \| msg)` | 阶段 2/3：stage0 句柄表 + 显式 close；FFI 原型已实现（512 槽表：owned `fclose`；标准流只 `fflush` 并标记 closed；重复关闭/无效句柄 status 11） |
| `_runtime_io_is_closed` | `io.io_is_closed` | 校验范围；越界或未使用或 `closed` 为真返回 true | `handle:int -> boolean` | 阶段 2/3：stage0 句柄表查询；FFI 原型已实现（512 槽查询，越界/未用/closed 返回 true） |
| `_runtime_io_read_line` | `io.io_read_line` | 返回 **3 元组** `(status, has_line, Bytes)`；kind 0 用 `fgetc` 到 `\n`，socket/rawfd 单字节读；若有换行且末尾为 `\r` 则去掉；EOF 且无数据时 `has_line=false`；读失败返回错误 status/msg；构造 `Bytes` | `handle:int -> (status, boolean, Bytes \| msg)` | 阶段 2/3：基于 `io_read` 缓冲实现或逐字节读；FFI 原型已实现（`fgetc` 到 `
`/EOF，CRLF 去 `\r`，EOF 无数据 `has_line=false`） |
| `_runtime_io_seek` | `filesystem.filesystem_file_seek`（`_runtime_io_seek` 调用点位于 `filesystem.x`） | 仅 kind 0（否则 status 7）；`whence 0/1/2 → SEEK_SET/CUR/END`；`fseek` 后返回 `ftell`；失败 errno→status | `(handle:int, offset:int, whence:int) -> (status, int \| msg)` | 阶段 2：POSIX `lseek`、Windows `SetFilePointerEx`（FFI/asm）；FFI 原型已实现（libc `fseek`/`ftell`，whence 0/1/其他→0/1/2，失败 errno 映射） |
| `_runtime_io_tell` | `filesystem.filesystem_file_tell` | 仅 kind 0；`ftell`，负值映射 errno 错误；返回当前位置 | `handle:int -> (status, int \| msg)` | 阶段 2：同上；FFI 原型已实现（libc `ftell`，负值映射 errno） |
| `_runtime_io_eof` | `filesystem.filesystem_file_eof` | 无效/关闭返回 true；非 kind 0 返回 false；kind 0 `feof` | `handle:int -> boolean` | 阶段 2：维护 EOF 标志（系统调用返回 0 时置位）；FFI 原型已实现（无效/关闭/`FILE*` 为空返回 true，否则 `feof`） |
| `_runtime_io_error` | `filesystem.filesystem_file_error` | 无效/关闭返回 true；非 kind 0 返回 false；kind 0 `ferror` | `handle:int -> boolean` | 阶段 2：维护错误标志；FFI 原型已实现（无效/关闭/`FILE*` 为空返回 true，否则 `ferror`） |
| `_runtime_io_clear_error` | `filesystem.filesystem_file_clear_error` | 无效/关闭 status 11；kind 0 `clearerr`；其余成功 no-op | `handle:int -> (status, unit \| msg)` | 阶段 2：清除错误/EOF 标志；FFI 原型已实现（`clearerr`；无效/关闭 status 11） |
| `_runtime_io_ungetc` | `filesystem.filesystem_file_ungetc` | 校验 byte `0..255`（否则 status 4）；仅 kind 0（否则 status 7）；`ungetc` 失败映射 errno | `(handle:int, byte:int) -> (status, unit \| msg)` | 阶段 2：句柄读缓冲回推 1 字节（或 FFI `ungetc`）；FFI 原型已实现（校验 0..255 + libc `ungetc`，errno 映射） |

| `_runtime_io_from_fd` | `io.io_from_fd`（`netext.x`、`netconn.x`、`netraw.x`、`netunix.x` 经 `io.from_fd` 调用） | 校验 fd；Windows `x_ext_dup_socket` 复制 socket 句柄、分配 512 槽（kind 1）；POSIX `getsockopt(SO_TYPE)` 判定 socket 则 dup（kind 1）否则 `dup(fd)`（kind 2）；槽满 status 10；成功 payload `handle:int` | `fd:int -> (status, handle:int \| msg)` | 未实现（原型缺；WIP 新增）；阶段 3 随句柄表与 `io` 层实现 |
| `_runtime_io_fd` | `io.io_fd`（`netfile.x`、`netext.x` 经 `io.fd` 调用） | 校验句柄未关闭（status 11）；kind 1 返回 socket 原值，kind 2 返回 raw fd，kind 0 `_fileno`/`fileno`（负值 status 10） | `handle:int -> (status, fd:int \| msg)` | 未实现（原型缺；WIP 新增）；阶段 3 |

### 3.4 操作系统与环境（12 个，`os.x`）

| 原语 | 所属模块 / 调用点 | 当前 C 运行时实现要点（含 Win/POSIX 差异） | ABI 签名 | X stage0 实现策略与阶段 |
| --- | --- | --- | --- | --- |
| `_runtime_os_program_name` | `os.os_program_name` | 返回 `x_argv[0]`（UTF-8 C 字符串→X 字符串），无则空串 | `() -> string` | 阶段 2：入口捕获 `argv[0]`（POSIX `_start` 栈布局/辅助向量；Win `GetCommandLineW`/`GetModuleFileNameW`）；FFI 原型已实现（Windows `GetCommandLineW` + `shell32!CommandLineToArgvW` + `LocalFree`；POSIX 读 `/proc/self/cmdline` 未测） |
| `_runtime_os_arguments` | `os.os_arguments` | 返回 `x_argv[1..argc-1]` 字符串列表（不含程序名）；构造时 `x_gc_suppress` | `() -> [string]` | 阶段 2：入口捕获 argv；FFI 原型已实现（同上，跳过 argv[0]；Windows 已测含空格/空参数） |
| `_runtime_os_environment` | `os.os_environment` | Windows：UTF-8 名→UTF-16，`GetEnvironmentVariableW` 两次调用取长度；`ERROR_ENVVAR_NOT_FOUND` 视为 missing，其他零长度情形可返回 found+空串；UTF-16→UTF-8。POSIX：`getenv` 复制值。返回 `(found, value)`，缺失时 `(false, "")` | `name:string -> (boolean, string)` | 阶段 3：Win `GetEnvironmentVariableW` / POSIX 遍历 `environ`（`getenv` FFI 或入口 `envp`）；FFI 原型已实现（Windows 两次调用；空值按 C 运行时返回 `(false,"")`；POSIX `getenv` 未测） |
| `_runtime_os_set_environment` | `os.os_set_environment` | 校验 name 非空且不含 `=`（否则 status 4）；Windows `SetEnvironmentVariableW`；POSIX `setenv(name,value,1)`；失败映射 status | `(name:string, value:string) -> (status, unit \| msg)` | 阶段 3：Win API / POSIX `setenv`（或维护 stage0 环境表）；FFI 原型已实现（校验 + `SetEnvironmentVariableW`/`setenv`，错误映射） |
| `_runtime_os_remove_environment` | `os.os_remove_environment` | 同上校验 name；Windows `SetEnvironmentVariableW(name, NULL)`；POSIX `unsetenv`；失败映射 status | `name:string -> (status, unit \| msg)` | 阶段 3；FFI 原型已实现（校验 + `SetEnvironmentVariableW(name,NULL)`/`unsetenv`；重复删除返回成功） |
| `_runtime_os_current_directory` | `os.os_current_directory` | Windows `GetCurrentDirectoryW` 两次调用（先取长度）并转 UTF-8；POSIX `getcwd` 遇 `ERANGE` 倍增缓冲区重试；失败 `errno→status` | `() -> (status, string \| msg)` | 阶段 3：Win `GetCurrentDirectoryW` / POSIX `getcwd` syscall；FFI 原型已实现（Windows 两次调用；POSIX `getcwd` ERANGE 倍增未测） |
| `_runtime_os_change_directory` | `os.os_change_directory` | Windows `SetCurrentDirectoryW`；POSIX `chdir`；失败映射 status | `path:string -> (status, unit \| msg)` | 阶段 3：Win API / POSIX `chdir` syscall；FFI 原型已实现（`SetCurrentDirectoryW`/`chdir`，错误映射） |
| `_runtime_os_home_directory` | `os.os_home_directory` | 依次查 `HOME`、`USERPROFILE`（Windows 经宽字符环境查询），成功且非空返回 `(true, value)`；Windows 再回退 `HOMEDRIVE` + `HOMEPATH` 拼接；都无则 `(false, "")` | `() -> (boolean, string)` | 阶段 3：复用环境查询/OS API；FFI 原型已实现（HOME/USERPROFILE 非空优先；Windows 回退 HOMEDRIVE+HOMEPATH） |
| `_runtime_os_executable_path` | `os.os_executable_path` | Windows `GetModuleFileNameW(NULL, buf, cap)`，cap 从 260 倍增到上限 65536；UTF-16→UTF-8。POSIX `readlink("/proc/self/exe")` 倍增缓冲；错误映射 status | `() -> (status, string \| msg)` | 阶段 3：Win `GetModuleFileNameW` / Linux `readlinkat("/proc/self/exe")`；其他 POSIX 需平台适配；FFI 原型已实现（Windows 260→65536 倍增；POSIX `readlink` 未测） |
| `_runtime_os_process_id` | `os.os_process_id` | Windows `_getpid()`；POSIX `getpid()`；返回整数 | `() -> int` | 阶段 2/3：Win `GetCurrentProcessId` / POSIX `getpid` syscall（x86-64 `39`、AArch64 `172`）；FFI 原型已实现并测试 |
| `_runtime_os_platform_info` | `os.os_platform` | 编译期宏选择 `name`（windows/linux/macos/unix）、`family`（windows/unix）、`arch`（x86_64/arm64/x86/unknown）、指针位宽（`sizeof(void*)*8`）与字节序（运行时探测）→ 5 元组 | `() -> (string,string,int,string,string)` | 阶段 0/1：由 stage0 编译器目标三元组生成常量，不依赖运行时探测（字节序可编译期确定）；FFI 原型已实现（Windows `GetSystemInfo` 架构 + 堆指针位宽探测 + 内联 asm 端序探测，返回 `windows/x86_64/64/little/windows`；POSIX `uname` 按 Linux 偏移未测；最终仍应换为目标三元组常量） |
| `_runtime_os_exit` | `os.os_exit` | `exit((int)code)`（截断为 32 位状态），刷新 stdio 后退出，不返回 | `code:int -> never` | 阶段 2：先刷新标准输出/错误，再 `ExitProcess`（Win）/`exit_group` syscall（Linux x86-64 `231`、AArch64 `94`）；FFI 原型已实现（`fflush(NULL)` 后调用 ucrt `exit`；不返回；自测不直接调用；POSIX 同路径未测） |

### 3.5 时间（5 个，`time.x`）

| 原语 | 所属模块 / 调用点 | 当前 C 运行时实现要点（含 Win/POSIX 差异） | ABI 签名 | X stage0 实现策略与阶段 |
| --- | --- | --- | --- | --- |
| `_runtime_time_monotonic_ns` | `time.time_monotonic`、`time.time_monotonic_seconds`（2 处） | Windows 静态缓存 `QueryPerformanceFrequency`，每次 `QueryPerformanceCounter` 计数，double 换算纳秒后转 int64；POSIX `clock_gettime(CLOCK_MONOTONIC)` | `() -> int64 ns` | 阶段 2：Win `QueryPerformanceCounter`（FFI/asm）；POSIX `clock_gettime(CLOCK_MONOTONIC)` syscall（x86-64 `228`、AArch64 `113`）。原型：Win `GetTickCount64*1000000`（毫秒粒度），POSIX `clock_gettime(1,timespec)` 经 mem bridge；Win 已测 |
| `_runtime_time_wall_ns` | `time.time_now_utc`、`time.time_now_local`（2 处） | Windows `GetSystemTimePreciseAsFileTime` 取 100ns FILETIME，减 `116444736000000000` 后乘 100；POSIX `clock_gettime(CLOCK_REALTIME)` | `() -> int64 ns` | 阶段 2：同上系统时钟接口。原型：Win `GetSystemTimePreciseAsFileTime` + 定长结构解码（mem/bytes bridge），POSIX `clock_gettime(0)`；Win 已测 |
| `_runtime_time_sleep_ns` | `time.time_sleep` | 负数 panic；`>0` 时释放 GIL；Windows 向上取整毫秒，最小 1、上限 `0x7FFFFFFF`，`Sleep`；POSIX `nanosleep` 循环处理 `EINTR`；返回 unit | `ns:int -> unit` | 阶段 2：Win `Sleep`/可等待计时器；POSIX `clock_nanosleep`/`nanosleep` syscall（x86-64 `35`、AArch64 `101`）。原型：Win `Sleep`、POSIX `usleep`（上限 1 秒）；Win 已测 |
| `_runtime_time_local_parts` | `time.time_local_parts`（`time_now_local` 经此边界） | 参数为 Unix 秒；Windows `localtime_s` + `GetTimeZoneInformation`（Bias/StandardBias/DaylightBias 反推秒偏移并处理 DST）；POSIX `localtime_r` + `tm_gmtoff`（Linux/macOS/BSD）或 `mktime` 差值回退；返回 7 元组 `(year,month,day,hour,minute,second,offset_seconds)`；失败 panic | `sec:int -> (int,int,int,int,int,int,int)` | 阶段 3：Win `localtime_s`+TZ API，POSIX `localtime_r`（FFI 或自带 UTC-offset/TZ 数据）；最终若不依赖 libc，需实现 TZif/Windows 时区规则或接受最小本地偏移；FFI 原型已实现（Windows `_localtime64_s` + `GetTimeZoneInformation` 复刻 C 运行时 offset 逻辑；POSIX `localtime_r`+Linux `tm_gmtoff` 未测；非法时间 `throw`，Windows 已测字段/偏移范围与非法值） |

| `_runtime_time_utc_parts` | `time.time_utc_parts`（`golog.x`、`tls.x` 调用 `time.utc_parts`） | `gmtime_s`/`gmtime_r` 生成 UTC 7 元组 `(year,month,day,hour,minute,second,0)`；失败 panic | `sec:int -> (int,int,int,int,int,int,int)` | 未实现（原型缺）；阶段 3 与 `time_local_parts` 同批实现（TZif/Windows 时区规则的零偏移分支） |

### 3.6 进程（17 个，`process.x`）

| 原语 | 所属模块 / 调用点 | 当前 C 运行时实现要点（含 Win/POSIX 差异） | ABI 签名 | X stage0 实现策略与阶段 |
| --- | --- | --- | --- | --- |
| `_runtime_process_run` | `process.process_run`（`process.run`） | 无 shell，显式 argv。Windows：`CreatePipe` 三条（stdin/stdout/stderr）、`SetHandleInformation` 关闭继承、按 MS 规则引用 argv 拼宽字符命令行、`CreateProcessW(NULL, cmdline, ..., cwd)`、写 stdin、`CreateThread` 两个读线程收集 stdout/stderr、`WaitForSingleObject`、`GetExitCodeProcess`、关闭句柄；成功 payload `(0, exit_code, stdout Bytes, stderr Bytes)`。POSIX：四个 `pipe`（含 `O_CLOEXEC` 错误管道）、`fork`、子 `dup2/chdir/execvp`（失败把 errno 写回错误管道后 `_exit(127)`）、父写 stdin、`pthread_create` 两读线程、`waitpid`；`WIFEXITED→kind 0`、`WIFSIGNALED→kind 1`；成功 payload `(kind, code, stdout Bytes, stderr Bytes)` | `(program:string, args:[string], stdin:Bytes, cwd:string) -> (status, (int,int,Bytes,Bytes) \| msg)` | 阶段 4：POSIX `pipe2/fork/execve/dup2/wait4` asm 或 `posix_spawn`；Win `CreateProcessW` + 线程（FFI/ntdll）；参数引用、结果整形为纯 X。FFI 原型已实现 Windows 降级版：x64 naked 10 参数存根调用 `CreateProcessW` + 三条 `CreatePipe`，单线程 `PeekNamedPipe`/`ReadFile` 轮询收集 stdout/stderr，stdin 先全量写入再读输出，无读线程/取消/超时/信号 kind（恒 0）；大输出（>管道缓冲）已测；POSIX 分支返回 status 7 明确未实现 |
| `_runtime_process_shell` | `process.process_shell`（`process.shell`） | Windows `_wsystem(command)`，返回其返回码；POSIX `system(command)`，`WIFEXITED→code`、`WIFSIGNALED→128+sig`；`rc<0` 映射 errno status | `command:string -> (status, int \| msg)` | 阶段 4：显式调用 `cmd.exe /c` 或 `/bin/sh -c`（经 `process_run` 语义），保留命令注入风险文档；FFI 原型已实现（Windows `_wsystem` 直接返回退出码；POSIX `system` 简单 wait 解码未测） |

| `_runtime_process_spawn` | `process.process_raw_spawn`（`process_raw_spawn`） | `x_process_spawn_common(..., flags=7)`：stdin/stdout/stderr 三管道 + 继承父流；Windows `CreateProcessW`（MS 参数引用）+ job；POSIX `fork/execvp/pipe2`；成功 payload `handle:int` | `(program:string, args:[string], cwd:string) -> (status, handle:int \| msg)` | 未实现（原型缺）；阶段 4 与 `process_run` 共用 spawn 核心并保留原始句柄 |
| `_runtime_process_spawn_ex` | `process.process_raw_spawn_ex`（`process_raw_spawn_ex`） | 同上，flags 位 0/1/2 = stdin/stdout/stderr 管道，位 3 = 新进程组/job（`CREATE_NEW_PROCESS_GROUP\|CREATE_SUSPENDED` / `setpgid`）；`CreateProcessW` 后写 stdin、读线程、等待由调用方完成 | `(program:string, args:[string], cwd:string, flags:int) -> (status, handle:int \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_id` | `process.process_raw_pid`（`process_raw_pid`） | `x_process_get(handle)`（512 槽进程句柄表，0 无效）→ pid | `handle:int -> (status, int \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_read_stdout` | `process.process_raw_read_stdout`（`process_raw_read_stdout`） | 读 stdout 管道；Windows `ReadFile`（`ERROR_BROKEN_PIPE`/`HANDLE_EOF` → 空 Bytes 并关闭读端），POSIX `read`（EINTR 重试，0 → EOF）；`max_bytes` 1..1GiB 否则 panic；阻塞释放 GIL | `(handle:int, max_bytes:int) -> (status, Bytes \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_read_stderr` | `process.process_raw_read_stderr`（`process_raw_read_stderr`） | 同上，stderr 管道 | `(handle:int, max_bytes:int) -> (status, Bytes \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_write_stdin` | `process.process_raw_write_stdin`（`process_raw_write_stdin`） | 写 stdin 管道；Windows `WriteFile`（`ERROR_BROKEN_PIPE`/`NO_DATA` → status 10“child stdin is closed”）；POSIX `write` 循环（EPIPE → status 10）；返回写入字节数 | `(handle:int, data:Bytes) -> (status, written:int \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_close_stdin` | `process.process_raw_close_stdin`（`process_raw_close_stdin`） | 关闭 stdin 写端（Windows `CloseHandle`，POSIX `close`），幂等；返回 unit | `handle:int -> (status, unit \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_wait` | `process.process_raw_wait`（`process_raw_wait`） | 阻塞等待：Windows `WaitForSingleObject(INFINITE)` + `GetExitCodeProcess`；POSIX `waitpid` 循环（EINTR 重试），`WIFEXITED` kind 0 / `WIFSIGNALED` kind 1；成功 payload `(kind, code)` | `handle:int -> (status, (int,int) \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_try_wait` | `process.process_raw_try_wait`（`process_raw_try_wait`） | 非阻塞轮询：Windows `WaitForSingleObject(0)`；POSIX `waitpid(WNOHANG)`；payload `(finished:boolean, kind, code)` | `handle:int -> (status, (boolean,int,int) \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_kill` | `process.process_raw_kill`（`process_raw_kill`） | 终止单进程：Windows `TerminateProcess(process, 1)`（已退出为 no-op）；POSIX `kill(pid, SIGKILL)`（ESRCH 视为成功） | `handle:int -> (status, unit \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_kill_tree` | `process.process_raw_kill_tree`（`process_raw_kill_tree`） | Windows 有 job → `TerminateJobObject(job, 1)`，否则 `CreateToolhelp32Snapshot` 遍历子进程 `TerminateProcess` + 终止自身；POSIX 向 `-pgid` 发 SIGKILL（失败回退 leader）；返回 unit | `handle:int -> (status, unit \| msg)` | 未实现（原型缺）；阶段 4（`stage1_main.x` 直接调用本原语，当前 native 后端缺 `__xrt_br_process_kill_tree` 桥，见自举计划 §5.1 WIP 状态） |
| `_runtime_process_group_leader` | `process.process_raw_group_leader`（`process_raw_group_leader`） | Windows 返回 `new_group ? pid : 0`；POSIX 返回 `pgid > 0 ? pgid : 0` | `handle:int -> (status, int \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_signal_group` | `process.process_raw_signal_group`（`process_raw_signal_group`） | POSIX `kill(-pgid, sig)`（无 pgid 则 `kill(pid, sig)`）；Windows 等价 `kill_tree`（忽略 sig）；返回 unit | `(handle:int, sig:int) -> (status, unit \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_setpgid` | `process.process_raw_setpgid`（`process_raw_setpgid`） | POSIX `setpgid(pid, pgid==0 ? pid : pgid)` 并记录 `p->pgid`；Windows 返回 status 7（unsupported） | `(handle:int, pgid:int) -> (status, unit \| msg)` | 未实现（原型缺）；阶段 4 |
| `_runtime_process_destroy` | `process.process_raw_destroy`（`process_raw_destroy`） | 关闭全部管道/句柄并清空槽（Windows `CloseHandle` in/out/err/job/process；POSIX `close` 管道并 `waitpid(WNOHANG)` 非阻塞回收）；返回 unit | `handle:int -> (status, unit \| msg)` | 未实现（原型缺）；阶段 4 |

### 3.7 其他（1 个 `_runtime_thread_available_parallelism`；`_runtime_fail` 已由纯 X `errors.panic` 取代）

| 原语 | 所属模块 / 调用点 | 当前 C 运行时实现要点（含 Win/POSIX 差异） | ABI 签名 | X stage0 实现策略与阶段 |
| --- | --- | --- | --- | --- |
| `_runtime_fail` | **闭包内 0 处**（2026-12-27 WIP 基线；整个 stdlib 源码仅 2 处注释提及）；原 62 处改由 `stdlib/core/lang/errors.x` 的纯 X `errors_panic(message)` 实现：`io_flush(2)` → `bytes_from_string("X runtime error: " + message + "\n")` → `io_write(3, data)` → `io_flush(3)` → `exit_program(1)` | 要求 `string` 消息；`fflush(stdout)`；向 stderr 写 `X runtime error: <msg>\n`；`exit(1)`；**不可捕获**，不返回 | `(message:string) -> never` | 闭包不再使用；C 运行时保留 `x_builtin_fail` 供 `test/stdlib/*` 既有测试使用；纯 X `errors.panic` 探针实测 stderr 输出 `X runtime error: probe message` 且 exit 1 |
| `_runtime_thread_available_parallelism` | `os.os_available_parallelism` | Windows `GetActiveProcessorCount(ALL_PROCESSOR_GROUPS)`，0 回退 1；POSIX `sysconf(_SC_NPROCESSORS_ONLN)`，`<1` 回退 1 | `() -> int >= 1` | 阶段 2：纯查询，Win `GetActiveProcessorCount`（FFI/asm 不可用时 Win32 API），POSIX `sched_getaffinity` 计数或 `sysconf`（Linux `_SC_NPROCESSORS_ONLN=84`）；原型 FFI 已实现（本机返回 12）。stage0 初期单线程仍必须返回真实 CPU 数 |

> 行数校验：12（bytes）+ 12（fs）+ 17（io）+ 12（os）+ 5（time）+ 17（process）+ 1（other，`_runtime_thread_available_parallelism`）= **76**，与 `stage0_check.py` 实测清单一一对应（`_runtime_fail` 已不在闭包内）。

## 4. Windows / POSIX 差异与 stage0 策略

| 维度 | Windows | POSIX（Linux 为主） | stage0 目标 |
| --- | --- | --- | --- |
| 路径/字符串编码 | X 字符串 UTF-8；文件/环境 API 需 UTF-16：`MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS)`，失败报 invalid_input；`_wfopen/GetFileAttributesW/SetEnvironmentVariableW/GetModuleFileNameW/GetTempPathW` | 路径与字符串直接 UTF-8 字节（`fopen/stat/getenv` 等） | stage0 统一内部 UTF-8；`pal_windows` 提供 UTF-8↔UTF-16 转换（可纯 X 实现，减少对 libc 依赖）；无效 UTF-8 路径返回 status 4 |
| 错误模型 | Win32 DWORD 错误码；`FormatMessageA` 生成消息并去 CR/LF；`_wstat64` 等设置 errno | errno（线程局部）；`strerror` | 每个 OS 原语立即捕获错误码并映射到统一 status；保留原始码供诊断（当前 `Error` 暂未携带 code，后续扩展） |
| 句柄与流 | `FILE*` + Win32 `HANDLE`（文件/管道/进程/ConPTY 伪控制台）；stdin/stdout/stderr 需 `_setmode(_O_BINARY)` 避免文本换行转换 | `FILE*` 或 int fd；fd 0/1/2；无 CRLF 转换 | stage0 句柄表统一存 `kind + owned + closed + OS 原始 handle/fd`；标准流固定 1/2/3；Windows 启动时设置二进制模式 |
| 文件时间 | `_wstat64` 的 `st_mtime` 为秒级；`GetSystemTimePreciseAsFileTime` 为 100ns | `struct stat` 的 `st_mtime` 秒级（纳秒字段未使用） | 先保持与 C 运行时一致的秒级 `mtime_ns`（`st_mtime*1e9`）；后续可扩展 ns 字段并同步测试 |
| 目录枚举 | `FindFirstFileW/FindNextFileW`；模式拼接与结尾分隔符处理；UTF-16 名字转 UTF-8 | `opendir/readdir`；需额外 `stat` 每项；`d_type` 不可依赖 | 统一返回 `(name,is_file,is_dir)` 列表；顺序不作保证；测试不依赖顺序 |
| 时钟/睡眠 | `QueryPerformanceCounter`（单调）、`GetSystemTimePreciseAsFileTime`（墙上 100ns）、`Sleep`（毫秒，可被 APC/分辨率影响） | `clock_gettime(CLOCK_MONOTONIC/REALTIME)`、`nanosleep`（EINTR 重试） | 统一返回自 Unix epoch 的墙上 ns 与单调 ns；睡眠保证负值错误、零值快速返回、EINTR 重试；原型 Windows 单调用 `GetTickCount64` 仅作 bootstrap |
| 本地时间 | `localtime_s` + `GetTimeZoneInformation`（Bias/StandardBias/DaylightBias） | `localtime_r` + `tm_gmtoff`（或 mktime 回退） | 返回 `offset_seconds`；不依赖 `LC_*` locale（与设计文档 §8.3 一致）；时区规则来源需单独规划（TZif/Windows 注册表或 OS 调用） |
| 进程 | `CreateProcessW` + 管道 + 读线程 + `WaitForSingleObject`；无 fork/信号，返回 kind 恒为 0 | `fork/execvp/pipe/dup2/waitpid` + `pthread` 读线程；信号终止 kind=1 | stage0 以独立 `pal_windows`/`pal_posix` 模块隔离；进程 API 保留 `kind` 字段；POSIX AArch64/x86-64 的 syscall 号表分离 |
| CPU 数 | `GetActiveProcessorCount(ALL_PROCESSOR_GROUPS)` | `sysconf(_SC_NPROCESSORS_ONLN)`（或 `sched_getaffinity`） | 返回 `>=1`；避免依赖 GOMAXPROCS 之类运行时调度状态 |
| 线程/锁 | `CRITICAL_SECTION/SRWLOCK/CONDITION_VARIABLE/CreateThread` | `pthread_mutex/rwlock/cond/pthread_create` | 阶段 0 单线程；后续 `pal` 层显式实现同步原语与阻塞释放锁；不得把 GIL 当作 CPU 并行 |

### 4.1 内联汇编/系统调用策略（x86-64 与 AArch64）

当前 X 已支持：

- 语句/表达式 `asm("模板", outputs: [["=r", x]], inputs: [["r", y]], clobbers: ["memory","cc"])`；
- 模块级全局 `asm("...")`（可放 `.data`/`.globl` 等）；
- `naked function` + `naked_asm(...)`（输出约束 `=`/`+`，`%0` 占位符、`%%reg` 字面寄存器；例如 `stdlib/ext/system/gowinffi.x` 的原始调用存根、`test/stdlib/asmx_test.x` 的常返函数）。

本机探测（Windows x64 + zig cc）确认内联加法和 `naked_asm` 返回常数均能编译运行。最终 stage0 运行时建议模式：

1. **Linux x86-64**：`naked function` 包装 `syscall` 指令。调用约定：syscall 号在 `RAX`，参数依次 `RDI, RSI, RDX, R10, R8, R9`，返回 `RAX`（负值为 `-errno`），`RCX`/`R11` 被破坏。常用号（Linux x86-64）：`read 0`、`write 1`、`close 3`、`lseek 8`、`getpid 39`、`nanosleep 35`、`getcwd 79`、`chdir 80`、`unlink 87`/`unlinkat 263`、`rename 82`/`renameat 264`、`mkdir 83`/`mkdirat 258`、`rmdir 84`、`readlink 89`/`readlinkat 267`、`getdents64 217`、`clock_gettime 228`、`clock_nanosleep 230`、`exit_group 231`、`openat 257`、`newfstatat 262`、`pipe2 293`、`fork 57`、`execve 59`、`wait4 61`、`dup2 33`、`sched_getaffinity 204`。
2. **Linux AArch64**：`svc #0`；syscall 号在 `X8`，参数 `X0..X5`，返回 `X0`（负值 `-errno`）。常用通用号：`openat 56`、`close 57`、`getdents64 61`、`lseek 62`、`read 63`、`write 64`、`newfstatat 79`、`readlinkat 78`、`mkdirat 34`、`unlinkat 35`、`renameat 38`、`fchmod/fchmodat 52/53`、`chdir 49`、`getcwd`（AArch64 使用 `getcwd`? 通用表无 getcwd，需 `openat`/`getcwd` 兼容号或 `getcwd` 通过 `stat`/`readlinkat` 实现——注意 AArch64 无 `getcwd` 系统调用，需从 `/proc/self/cwd` 或 libc；阶段 3 需专门处理）、`nanosleep 101`、`clock_gettime 113`、`clock_nanosleep 115`、`exit 93`、`exit_group 94`、`pipe2 59`、`clone 220`、`execve 221`、`wait4 260`、`dup3 24`、`getpid 172`、`sched_getaffinity 123`、`sysinfo 179`。
3. **Windows x64/AArch64**：`syscall`/`svc` 的直接系统调用号（SSN）随 Windows 版本变化且无稳定 ABI，不推荐硬编码；建议 stage0 先经薄 Win32/ntdll FFI shim（映射到 `kernel32`/`ntdll` 导出或 `GetProcAddress`），或运行时解析 ntdll 导出 SSN 后生成 `naked_asm` 存根。MS x64 调用约定参数 `RCX/RDX/R8/R9` + 32 字节 shadow space；ARM64 为 `X0..X7` + 32 字节 home space；`stdlib/ext/system/gowinffi.x` 展示了原始调用存根写法。原型验证了 FFI 路径，并实现了一个仅 Windows x64 的 `naked_asm` 10 参数调用存根（`CreateProcessW`）和一个内联 asm 原生存储端序探测；其他平台 asm/syscall 存根仍未实现。
4. 与 `_runtime_ffi_*` 桥接的关系：阶段 0 的 FFI 桥接用于快速打通平台验证；阶段 2–4 逐项用 `naked_asm`/syscall 存根替换，并移除 `_runtime_ffi_*` / `_runtime_mem_*` 依赖，最终 76 原语闭包中不出现 bridge 原语。AArch64 支持要求：不生成 x86 专用内联 asm；所有寄存器约束、结构体偏移（`timespec` 16 字节、`statx` 等）按目标 ABI 定义并分别测试。WIP 基线新增的 18 个平台原语（`io_from_fd`/`io_fd`、15 个 `process_*`、`time_utc_parts`）在原型中尚无 FFI/syscall 实现（见 §3 表格“未实现”）。

## 5. 分阶段实现顺序与验收标准

1. **阶段 0（本次原型，已完成）**：文档化 76 原语（2026-12-23 版为 59 原语；2026-12-27 WIP 基线更新为 76 实测最小集）；`stage0_bytes.x` 纯 X 字节缓冲区原型；`stage0_platform.x` 薄 FFI 桥接原型（45/45 平台函数在 Windows x64 经 FFI 实现并测试；POSIX 分支骨架已写但未执行，POSIX `process.run` 明确返回 unsupported）；`stage0_runtime_selftest.x` 零配置 123 项通过；验证 FFI `_runtime_ffi_*` 与 `asm`/`naked_asm` 在本机可用；清理所有临时文件。
2. **阶段 1：stage0 内存/GC + Bytes + panic（优先）**：
   - 定义 stage0 内存分配接口（bump/arena 或 mark-sweep；明确是否移动；raw buffer 对齐 16；容量上限 1 GiB）；
   - 用真实 stage0 缓冲区表示替换 `[integer]` 原型，实现 12 个 `bytes_*` 原语的语义（含自追加、切片复制、UTF-8 校验、容量/越界 panic）；
   - 实现 `_runtime_fail`（写 stderr + exit 1，不可捕获）与 `_runtime_os_exit`；
   - 验收：12 项字节测试 + panic/exit 测试通过；与 C 运行时行为差分测试；不调用任何 `_runtime_*`（除 OS 桥接尚未替换外）。
3. **阶段 2：最小平台 ABI（时间/基础 fs/标准流/句柄表）**：
   - 先 Linux x86-64（`naked_asm` syscall），再 Windows x64（Win32 FFI shim 过渡，可选 ntdll），随后 Linux AArch64；
   - 实现句柄表（1..512，标准流 1/2/3 非拥有，显式 close、closed 状态）、`io_stdin/out/err`、`io_read/write/flush/close/is_closed`、`fs_open/read_all/write_all/exists/create_directory/remove_file/remove_directory/rename/create_directories/temp_directory`、`time_monotonic_ns/wall_ns/sleep_ns`、`thread_available_parallelism`、`os_process_id`；
   - 验收：selftest 平台部分在 Windows 与 Linux x86-64 通过；`errno/Win32` 精确映射测试（missing/permission/exists/invalid）；手动 close 后操作返回 status 11；标准流二进制输出不被 CRLF 破坏；临时文件清理。
4. **阶段 3：完整 fs/io/os/本地时间**：
   - `fs_metadata`、`fs_list_directory`、`io_read_line`、`io_seek/tell/eof/error/clear_error/ungetc`、`os_program_name/arguments/environment/set/remove/current_directory/change_directory/home_directory/executable_path/platform_info`、`time_local_parts`；
   - 路径 UTF-8/非 ASCII、长路径、目录不存在/权限、空文件/二进制文件、seek 边界、CRLF 行读取、无效 UTF-8 字节不 panic 的测试；
   - 验收：与当前 C 运行时逐项差分；Windows 与 Linux 通过；`os.platform_info` 与编译目标一致；AArch64 编译并运行 smoke。
5. **阶段 4：进程与零桥接收口**：
   - `process_run`（pipe/fork/exec/wait 或 CreateProcessW + reader 线程；stdin 写入、stdout/stderr 全量收集、cwd、argv 引用、信号 kind）、`process_shell`；
   - 移除 stage0 运行时对 `_runtime_ffi_*`、`_runtime_mem_*`、`_runtime_bytes_get` 的依赖；stage0 运行时自身仅依赖 76 原语的最终实现与语言核心；
   - 验证非默认路径/参数含空格与引号、非零退出码、stdin 消费、大输出不死锁（读线程）；最终用 stage0 运行时编译 stage0 编译器源码并运行标准库自举闭包测试。
6. **跨阶段测试策略**：
   - 单元/边界：每个原语的空值、边界值、非法输入、资源关闭；
   - 差分：以当前 C 运行时为参考或 oracle 比较 status/payload 语义（实现差异需文档化，如 mtime 精度、目录顺序、错误消息文本）；
   - 平台矩阵：Windows x64、Linux x86-64、Linux AArch64（CI 可用时），POSIX 分支需真实运行而非仅编译；
   - 故障注入/资源：只读目录、缺失文件、已关闭句柄、超长路径、并发下阻塞 I/O 时 GC/句柄关闭；
   - 自举验收：用 stage0 运行时自身运行 `test/` 与标准库 diff 测试，禁止在运行时中静默回退到旧 primitives。

## 6. 与 Go / Zig / Rust / C 生态的对应关系

| 生态 | 对应组件 | X stage0 对应物与差异 |
| --- | --- | --- |
| Go `runtime` + asm | `runtime/`（GC、调度、内存）、按 GOOS/GOARCH 的 `sys_*` 汇编（如 `runtime/sys_linux_amd64.s`）、`internal/syscall/unix`、`syscall` 包；`runtime.NumCPU`；`runtime.throw`/panic | X 的 45 个平台原语对应 Go 的 syscall 汇编存根与 `internal/syscall/unix`（如 `Openat`、`ClockGettime`、`Getdents`、`ForkExec`）；12 个 `bytes_*` 对应 Go `[]byte`/`append` 与 GC 分配；`_runtime_fail` ≈ Go `runtime.throw`；`available_parallelism` ≈ `runtime.NumCPU`/`sched_getaffinity`。差异：X 当前无 Go 式 M:N 调度器与抢占，原型单线程；X 用 GC 动态值（NaN-boxed），Go 是静态类型+slice 头。 |
| Zig `compiler_rt` + `std.posix` | `compiler_rt`（memcpy/memset/memmove/panic 等编译器内建）；`std.posix`/`std.os.linux`/`std.os.windows`（直接 syscall/`kernel32`）；`std.ArrayList(u8)`；`std.time` | X 的 `stage0_bytes` ≈ `std.ArrayList(u8)`（动态字节缓冲）+ 编译器内存/GC 接口；`stage0_platform` ≈ `std.posix`/`std.os.windows` 薄封装；FFI bridge 原型 ≈ Zig `-lc` 时走 libc 的退路；最终 `naked_asm` syscall ≈ `std.os.linux` 的 raw syscall 包装；`_runtime_fail` ≈ Zig `@panic`/`compiler_rt` panic。差异：Zig 无 GC、显式 allocator；X `Bytes` 是 GC 管理的可变值。 |
| Rust `compiler_builtins` + `std::sys` | `compiler_builtins`（mem/intrinsics）；`std::sys::pal::{unix,windows}` 平台抽象；`alloc::vec::Vec<u8>`/`RawVec`；`panic_abort`；`std::fs/io/env/time/process` 包装；`available_parallelism` | X 的 59 原语 ≈ `std::sys::pal` + `alloc` 的 raw 内存操作 + `panic` 边界；字节原语 ≈ `Vec<u8>` 的核心操作与 UTF-8 校验；`stage0_platform` FFI 原型 ≈ Rust std 默认经 libc 的实现；最终直接 syscall ≈ Rust `std::sys::pal::unix::weak`/raw syscall 方向（Rust 标准库通常仍依赖 libc，这给 X 一个诚实对照：先 libc/FFI 后 raw syscall 是常见演进路径）；`available_parallelism` 与 Rust 同名 API 语义一致；差异：X 动态值/GC vs Rust 所有权/静态类型。 |
| C `libc` + `libgcc`/`compiler-rt` | stdio（`fopen/fread/fwrite/fclose/fflush/fgetc/ungetc`）、`stat/opendir/readdir/mkdir/rmdir/rename/remove/getcwd/chdir/getenv/setenv/unsetenv`、`time/clock_gettime/localtime_r/nanosleep`、`fork/execvp/pipe/waitpid`、`system`、`ExitProcess`/`exit`；`memcpy/memset` 等 | 当前 `compiler/lib/runtime_source.ml` 是典型的 C23 实现（直接薄包 libc + Win32 API），因此 59 原语中的平台部分几乎与 libc 函数一一对应；`stage0_platform.x` 的 FFI 原型正是“在 X 里重新调用 libc/CRT”，类似在 X 中做一个 libc-lite bootstrap。最终阶段 2–4 用 syscall asm 替换 libc，等价于从“依赖 libc 的 C 运行时”过渡到“自带 syscall 层的 musl/bare-metal 风格运行时”。`_runtime_bytes_*` 则对应 C 运行时里自建的可变字节缓冲 + GC 管理，不是 libgcc 的单纯 memcpy。 |

共同点：四类生态都把“编译器内建/panic/内存 intrinsic”与“OS 平台抽象”分层；X stage0 的 76 原语恰好是这两层在自举闭包中的最小并集——63 个平台 ABI + 12 个字节缓冲区运行时操作 + CPU 并行度查询（panic 已由纯 X `errors.panic` 承担）。`_runtime_ffi_*`/`_runtime_mem_*` 只是过渡桥，不属于该最小集合。

## 7. 测试与原型验证记录

### 7.1 精确命令自测

```text
./compiler/_build/default/bin/x.exe run compiler/stage0_runtime/stage0_runtime_selftest.x
```

实测结果：123 项 `PASS`，末行 `stage0 runtime selftest: all checks passed`，退出码 0。覆盖：

- 缓冲区：`new`/长度/`append_byte`/`append_string`（多字节 UTF-8、emoji）/`get`/`set`/`slice`（复制独立性）/`copy`/`clear`/自追加 `append_bytes`/非法 UTF-8 拒绝/越界与负容量 `throw`；
- 平台基础：`init`、`process_id`、`available_parallelism`、系统临时目录；创建/存在/写入/追加/读取/重命名/删除文件与目录；`fs_open` + `io_write`/`io_flush`/`io_close`/`io_read`；无效句柄 status 11；缺失文件错误；墙上时钟与单调时钟推进（20ms 睡眠后均至少推进 1ms）；
- 扩展 fs：`fs_create_directories` 嵌套/已存在/父路径为文件失败；`fs_metadata` 文件/目录/缺失（size、is_file、is_directory、mtime 秒级对齐）；`fs_list_directory` 条目标志、跳过 `.`/`..`、缺失目录；
- 扩展 io：`io_read_line` 多行/CRLF 去 `\r`/无换行最后一行/EOF；`io_seek`/`io_tell`/`io_eof`/`io_error`/`io_clear_error`/`io_ungetc` 成功与错误路径（非法 byte status 4、无效/关闭句柄 status 11、负偏移失败）；`io_is_closed` 前后与非法值；标准句柄 1/2/3 可用且 `io_flush(2)` 成功；
- 扩展 os：环境变量设置/读取/删除/重复删除/非法名（`""`、`A=B`）status 4；`os_home_directory` 按 HOME、USERPROFILE 取值并恢复；`os_current_directory`/`os_change_directory` 成功、缺失目录失败、恢复；`os_executable_path` 存在；`os_program_name` 存在；命令行解析（引号/空格参数）；`os_arguments` 与真实命令行一致；`os_platform_info` 返回 `windows/x86_64/64/little/windows`；
- 本地时间：`time_local_parts` 固定时间戳字段范围与 UTC 偏移（整分钟）、epoch 时间字段、超大时间 `throw`；
- 进程：`process_shell("exit 7")`；`process_run` stdout、stderr、非零退出码、stdin 传递、`working_directory`、缺失程序、缺失 cwd、非法 stdin 字节（status 4）、大输出（9600 字节 > 管道缓冲）无死锁；
- 清理：所有失败路径与正常结束均递归删除临时目录/文件并恢复环境变量与当前目录。

### 7.2 模块导入路径验证

因精确命令不带 `X_STDLIB`，自测内置了模块副本；真实模块的导入与调用另用临时驱动验证：

```text
X_STDLIB=compiler/stage0_runtime ./compiler/_build/default/bin/x.exe run <临时目录>/module_smoke.x
```

结果通过：`import stage0_bytes` + `import stage0_platform` 可解析；`stage0_bytes.from_string/to_string`、平台 `init`/时钟/pid/CPU 数/文件读写，以及全部新增 fs/io/os/process/time 函数均通过真实 `import stage0_platform` 驱动验证（含 `process.run`、环境变量、目录列举、`time.local_parts` 等）。临时驱动位于系统临时目录，测试后删除。

### 7.3 FFI 与汇编探测结论（用于后续阶段）

- `_runtime_ffi_load("kernel32.dll")`/`("ucrtbase.dll")` + `_runtime_ffi_lookup` + `_runtime_ffi_call0..7` 在 Windows x64 + zig cc 下可用；`_runtime_ffi_call*` 返回 `int64_t`，但 C 函数返回 `int`（如 `fgetc` 的 EOF=-1）时调用方可能在 RAX 得到 0x00000000FFFFFFFF 而非符号扩展 -1，必须按低 32 位掩码判断（原型 `stage0_platform_is_minus_one`）。
- `ucrtbase.dll` 导出 `_wfopen`/`fopen`/`fclose`/`fgetc`/`fputc`/`fflush`/`_wremove`/`_wrename`/`_wmkdir`/`_wrmdir`/`_waccess`/`remove`/`rename`/`_time64`，但普通 `time` 符号在本机 `ucrtbase.dll` 不可见（原型改用 `GetSystemTimePreciseAsFileTime`）；`GetTickCount64`/`Sleep`/`GetCurrentProcessId`/`GetActiveProcessorCount`/`GetSystemTimePreciseAsFileTime`/`GetTempPathW` 在 `kernel32.dll` 可用。
- 实测 `_runtime_mem_alloc_wstr`/`_runtime_mem_read_wstr` 可做 UTF-8↔UTF-16 路径转换；`_runtime_mem_read` 返回的旧 `Bytes` 需 `_runtime_bytes_get` 解出字节（原型仅在结构解码处使用，属 bridge）。
- 本机验证内联 `asm` 输出/输入约束与 `naked function`/`naked_asm`（`asmx_test.x` 同款语法）可编译运行；尚未在 AArch64 或 Linux 上验证。注意 X 局部变量在生成 C 中是 boxed `XVal`，内联 asm 的 `r` 输入需要经参数类型为 `integer` 的函数（生成 `int64_t ti[]` 未装箱值）传递，不能直接把局部变量传给 asm。
- `_runtime_ffi_call0..7` 均已实测（含 `CreatePipe`/`WriteFile`/`ReadFile`/`PeekNamedPipe`/`FormatMessageA`）；超过 8 参数的 `CreateProcessW` 通过 Windows x64 `naked_asm` 存根调用已验证。
- `kernel32.dll` 的 `GetSystemTimePreciseAsFileTime`/`GetTickCount64`/`Sleep`/`GetCurrentProcessId`/`GetActiveProcessorCount`/`GetTempPathW`/`GetEnvironmentVariableW`/`SetEnvironmentVariableW`/`GetCurrentDirectoryW`/`SetCurrentDirectoryW`/`GetModuleFileNameW`/`GetCommandLineW`/`LocalFree`/`GetLastError`/`FormatMessageA`/`FindFirstFileW`/`FindNextFileW`/`FindClose`/`GetTimeZoneInformation`/`CreatePipe`/`SetHandleInformation`/`ReadFile`/`WriteFile`/`PeekNamedPipe`/`CreateProcessW`/`WaitForSingleObject`/`GetExitCodeProcess`/`CloseHandle`/`GetSystemInfo` 可用；`shell32.dll` 的 `CommandLineToArgvW` 可用。
- `ucrtbase.dll` 的 `_wstat64`（struct `_stat64` 56 字节：mode@6、size@24、mtime@40）、`_localtime64_s`（struct `tm` 36 字节：sec/min/hour/mday/mon/year/isdst 偏移 0/4/8/12/16/20/32）、`GetTimeZoneInformation`（`TIME_ZONE_INFORMATION` 172 字节：Bias@0、StandardBias@84、DaylightBias@168）、`__acrt_iob_func`/`_fileno`/`_setmode`、`_errno`、`strerror`、`fseek`/`ftell`/`feof`/`ferror`/`clearerr`/`ungetc`、`_wsystem`、`exit` 可用；`STARTUPINFOW`（104 字节：cb@0、dwFlags@60、hStdInput/Output/Error@80/88/96）、`PROCESS_INFORMATION`（24 字节）、`WIN32_FIND_DATAW`（592 字节：attrs@0、cFileName@44）偏移经本机 C 布局探测确认。`STARTF_USESTDHANDLES=0x100`（256），`HANDLE_FLAG_INHERIT=1`，`SECURITY_ATTRIBUTES.bInheritHandle@16`。
- `GetEnvironmentVariableW` 缺失返回 0 且 `GetLastError=203`；空值首次返回 1、第二次返回 0 且 errno 0（与 C 运行时一致按 found=false 处理）；`SetEnvironmentVariableW(name,NULL)` 对不存在变量也成功。
- stage0 的 64 位整数范围：小整数内联 48 位、超出后为堆上 `K_INT64`，语言级算术按 `int64` 溢出检查；原型解码 64 位结构字段时避免构造超过 `int64` 的中间乘积（如 FILETIME 换算顺序）。

### 7.4 尚未覆盖的测试（后续阶段必须补齐）

- POSIX 分支真机测试（Linux x86-64、Linux AArch64、macOS 如支持）：clock_gettime/nanosleep/stat/dirent/环境变量/路径 UTF-8/本地时间/进程；特别注意 POSIX `process.run` 目前明确未实现（status 7）；
- 精确错误码映射的剩余路径（permission_denied、already_exists、out_of_range、interrupted、would_block、unsupported 等）与错误消息内容（Windows `FormatMessageA` 目前可能带末尾 CR/LF；部分旧路径保持粗粒度 10）；
- 元数据边界（符号链接/权限/大文件/负时间戳/mtime 秒级以外精度）、`fs_list_directory` 特殊文件名与长路径；
- 进程运行的降级边界：超大 stdin 与子进程 stdout/stderr 交错（单线程轮询）可能阻塞、取消/超时、POSIX 信号终止（kind=1）、`os_exit` 的直接子进程测试；
- 句柄表耗尽（>512 打开文件）、标准流关闭后的跨操作语义、并发关闭；
- 多线程/阻塞释放锁/GC 根扫描压力；
- 移动式 GC 假设下的指针失效测试（若采用）；
- 自举编译器在 stage0 运行时上的编译-运行闭环。

## 8. 附录

### 8.1 原型文件清单

- `compiler/stage0_runtime/stage0_bytes.x`：纯 X 12 个字节原语原型（`Stage0ByteBuf`，`[integer]` 后备）。
- `compiler/stage0_runtime/stage0_platform.x`：平台薄 FFI 桥接原型（45/45 平台函数在 Windows x64 已实现并测试 + 初始化/路径/结构解码/句柄表/进程/错误辅助函数；POSIX 分支已写未测，POSIX `process.run` 返回 unsupported）。
- `compiler/stage0_runtime/stage0_runtime_selftest.x`：自包含自测（模块副本 + 123 项检查）。
- `doc/x-stage0-runtime-core.md`：本文档。

### 8.2 重新生成 selftest 副本的约束

`stage0_runtime_selftest.x` 由 `stage0_bytes.x` + `stage0_platform.x` 去掉 `module` 行后拼接，再附加自测函数与 `main` 生成。修改任一模块后需同步重新生成（可用仓库外临时 Python 脚本读取两个模块并拼接到 `stage0_runtime_selftest.x`），并重新运行 §7.1 的精确命令与 §7.2 的模块导入验证。注意所有新文件必须为 UTF-8 无 BOM、LF 行尾、末尾换行。

### 8.3 原语清单核对命令（Python -I，输出摘要）

对 §1 列出的 19 个文件执行：

```python
import re, collections
mods = { ... 19 个模块名 -> 路径 ... }
tot = collections.Counter()
for p in mods.values():
    tot.update(re.findall(r'\b_runtime_[A-Za-z0-9_]+', open(p, encoding='utf-8').read()))
assert len(tot) == 76 and sum(tot.values()) == 82
```

实测唯一原语 76 个、调用 82 处，分类计数见 §1.1；`_runtime_fail` 已不在闭包内（0 处），原 62 处 panic 改由 `errors.panic` 承担（闭包内 63 处：`strings` 18、`testing` 12、`lists` 11、`bigint` 8、`time` 4、`format` 3、`io` 3、`bytes` 2、`parse` 1、`floattext` 1；整个 stdlib 代码文本 465 处）。
