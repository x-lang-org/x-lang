# X 模块与工作区清单（`x.mod` / `x.work`）

> 审计日期：2026-12-24 · 配套文档：[工具链能力覆盖矩阵](x-toolchain-coverage.md) · [工具链逐项表](toolchain-coverage/README.md) · [编译器说明](../compiler/README.md) · [自举计划](x-bootstrap-plan.md)。

## 1. 设计目标与边界

`x.mod` 是 X 工程的最小模块清单，参照 Go `go.mod` 的行式风格与 Cargo/Zig 清单的“单文件、可读优先”原则，同时遵守 X 的**零第三方依赖、无网络**约束：

- **自包含**：没有包注册表、模块代理、版本下载或校验和数据库。`require` 只能指向**本地工作区模块**（`x.work` 中 `use` 的目录）或能唯一解析的标准库模块名（`X_STDLIB` 下的 `.x` 文件基名）。
- **不引入依赖图**：没有 `replace`/`exclude`/`retract`/`toolchain` 等版本选择指令；X 编译器版本由 `x <version>` 声明兼容版本。
- **可读优先**：一行一条指令、`//` 注释、空白无关；错误信息带 `x.mod:<行号>: error: ...`。
- **与 `X_STDLIB` 兼容**：清单不改变现有标准库加载规则（`X_STDLIB` 环境变量与仓库 `stdlib/` 目录仍由加载器解析），`x.mod` 只负责模块身份、工程发现与包模式展开。
- **实现落点**：stage0 OCaml（`compiler/lib/xcli_mod.ml`、`xcli_work.ml`、`xcli_pkg.ml`）；stage1 已实现 `x list -m` 的最近 `x.mod` 查找/解析/JSON 输出，并已镜像 `x mod init|tidy`、`x work init|use` 与 `./...` 包模式展开（见 §6 与 `compiler/stage1/README.md`）。

## 2. `x.mod` 语法

```text
xmod      = { line } ;
line      = blank | comment | module-decl | version-decl | require-decl ;
comment   = "//" { any-char } newline ;
module-decl  = "module" path newline ;
version-decl = "x" version newline ;
require-decl = "require" path newline ;
path      = token ;          (* 字母/数字/_/-/./，不得为空、首尾或连续 "/"、不得含 "." 或 ".." 段 *)
version   = token ;          (* 例如 0.1.0 *)
```

规则：

| 指令 | 次数 | 说明 |
| --- | --- | --- |
| `module <path>` | 必需，恰好一次 | 模块路径（例如 `example.com/hello` 或 `hello`） |
| `x <version>` | 可选，至多一次 | X 编译器/语言兼容版本；`x mod init` 写入当前 `0.1.0` |
| `require <module-path>` | 0 次或多次 | 依赖的本地工作区模块路径，或标准库模块名 |

示例（`x init` / `x new` 生成的 `x.mod`）：

```text
module hello

x 0.1.0
```

解析错误示例：

- `x.mod:3: error: unknown directive \`depend\``
- `x.mod:2: error: duplicate \`module\` directive`
- `x.mod:2: error: invalid module path \`a//b\`: module path must not contain \`//\``
- `x.mod:1: error: missing \`module\` directive`（行号为文件行数；读文件失败时为 `x.mod: error: cannot read \`...\`: ...`，退出码 2）

## 3. `x.work` 工作区语法

```text
xwork     = { line } ;
line      = blank | comment | use-decl ;
use-decl  = "use" dir newline ;   (* dir 为单个 token，不含空白；相对 x.work 所在目录，/ 分隔 *)
```

示例：

```text
// x.work — workspace module list

use ./hello
use ./shared
```

- 同一目录同时存在 `x.mod` 与 `x.work` 时，`./...` 以 `x.work` 作为工作区根（优先级见 §5）。
- `x work use` 写入规范化后的 `x.work`（保留 `use` 行顺序、去重；非头部注释不保留）。

## 4. 命令

| 命令 | 行为 | 退出码 |
| --- | --- | --- |
| `x mod init [path]` | 在当前目录写入 `x.mod`（`path` 省略时取目录基名）；已存在则拒绝 | 0 / 2 |
| `x mod tidy` | 校验当前目录 `x.mod`：`require` 必须解析到工作区模块路径或唯一标准库模块名；对当前目录下全部非测试 `.x` 文件运行前端检查（parse→loader→interface→lower，不调用 C 编译器）；**不联网、不改写清单** | 0 成功；1 存在未解析 require 或前端错误；2 无/坏清单或用法错误 |
| `x work init [dirs...]` | 在当前目录创建 `x.work`；每个 `dir` 必须含 `x.mod`；无参数时若当前目录有 `x.mod` 则写入 `use .`，否则只写头部 | 0 / 2 |
| `x work use [dirs...]` | 向 `x.work` 添加模块目录（缺失时先创建空 `x.work`；先校验全部目录再写）；无参数时打印现有 `use <dir>` 行 | 0 / 2 |
| `x list -m [--json]` | 打印最近祖先 `x.mod` 的模块路径；`--json` 输出单行 `{"path":"...","dir":"...","version":"..."}` | 0 / 2 |
| `x build <pattern>` / `x check <pattern>` / `x vet <pattern>` | 接受包模式（见 §5） | 同单文件语义 |
| `x test <pattern>` | 含 `...` 的参数按包模式展开为 `*_test.x` | 同 `x test` |

`x mod` / `x work` / `x list -m` 均支持全局 `-v/-q/--color` 与 `-h/--help`。

## 5. 包模式（`./...`）

- `./...` 或 `...`：从模块根（或工作区根）递归发现**包目录**（含至少一个 `.x` 文件的目录），跳过 `_build`、`.xcache`、`.git` 以及以 `.` 或 `_` 开头的目录。
- `./dir/...` 或 `dir/...`：在 `dir` 下递归发现包目录。
- `.`、`./dir`、`dir`（已存在目录）：该目录直接包含的 `.x` 文件（不递归）。
- 普通 `.x` 文件路径：单文件（保持既有行为）。
- 根目录判定：从当前目录向上找最近的 `x.mod`；若更近（或同层）存在 `x.work`，则当前目录是工作区根，`./...` 覆盖 `x.work` 中全部 `use` 目录。找不到清单时以当前目录为根。
- 工作目录切换：`x build -C <dir> ...` / `x run -C <dir> ...` 必须是首个命令选项（全局 `-v`/`-q`/`--color` 之后），校验目录存在且为目录后立即切换 cwd，再做包模式展开与最近 `x.mod`/`x.work` 判定；输入文件、`-o`、`-I` 等相对路径同样按切换后的目录解析（stage0 与 stage1 均实现）。
- `x build` 的模式展开跳过 `*_test.x`；`x check`/`x vet` 包含全部 `.x`；`x test` 只对含 `...` 的参数做包模式展开（普通目录参数沿用原有的递归发现）。
- `x build` 多文件模式：每个文件按单文件语义编译（默认输出到当前目录 `<stem>`，或 `-o <目录>`）；`-o` 非目录、`--emit-c`/`--emit-xir` 多文件时退出码 2；按排序遇错即停。两个不同目录的同名源文件会写到同一个默认输出名（与单文件默认命名一致，已知限制）。
- `x mod tidy` 与 `x build ./...` 在无 `x.mod` 的目录下以当前目录为根工作（`x mod tidy` 本身要求当前目录有 `x.mod`）。

## 6. 与 `go.mod` / `go.work` 的对照

| Go | X | 关系 |
| --- | --- | --- |
| `module <path>` | `module <path>` | 直接对应（✅） |
| `go <version>` | `x <version>` | 调整：声明 X 兼容版本 |
| `require` | `require` | 调整：仅解析工作区模块或 stdlib 模块名，无网络 |
| `use <dir>`（go.work） | `use <dir>`（x.work） | 直接对应（✅） |
| `exclude`、`replace`、`retract`、`toolchain`、`godebug`、`tool` | 无 | 非目标：X 没有外部依赖图、包注册表或工具链选择，逐条理由见 [toolchain-coverage/go.md](toolchain-coverage/go.md) |
| `ignore` | 无 | 缺口（☐）：X 包发现自动跳过 `_`/`.` 目录，暂不提供清单级忽略指令 |

## 7. 当前限制（如实记录）

- `mod`/`work` 子命令与 `./...` 包模式由 stage0 实现，stage1 已镜像 `x mod init|tidy`、`x work init|use`、`./...` 包模式与 `x list -m`（最近 `x.mod` 查找与 `path`/`dir`/`version` 解析/JSON 输出，见 `compiler/stage1/README.md`）。
- `x build`/`x run` 的 `-C <dir>`（工作目录切换）与 C 编译器透传选项（`-D`/`-U`/`-isystem`/`-L`/`-Xlinker`/`-Wl,`/`-Wa,`/`-Wp,`/`-nostdinc`/`-pthread`/`-pipe`/`-w`，以及第二批 C 透传选项）在 stage0 与 stage1 均已镜像；`-I` 始终是 X 模块搜索路径而非 C 头路径。
- 不支持带空格的 `x.work` 路径与引号语法；`x.mod` 路径字符集受限。
- `x mod tidy` 仅检查当前目录的 `x.mod`（不向上查找祖先），并逐文件运行前端检查（每个文件需独立通过现有 `main` 要求）。
- 无包注册表、下载、锁文件、校验和或版本求解器；`require` 不做传递闭包检查。
- 未定义 `x.sum` / 锁文件格式；离线确定性由“零第三方依赖”保证。
- 与标准库加载的关系：`import` 仍按 `X_STDLIB`/`stdlib/` 解析（模块名全局唯一），不从 `x.mod` 的 `require` 生成 import 路径；`x build`/`x check`/`x run`/`x test` 的 `-I <dir>` 可在标准库根之前追加模块搜索目录（stage0 与 stage1 均支持，不读取 `x.mod` 的 `require`）。
