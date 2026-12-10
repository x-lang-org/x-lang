# CLAUDE.md — x-codegen-python

**Python 后端**：同时消费 **`x_parser::ast`** 与 **`x_lir::Program`**（见各 `generate_*` 实现）。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 主要类型（`src/lib.rs`）

- **`PythonBackend`**、**`PythonBackendConfig`**。
- **`impl x_codegen::CodeGenerator for PythonBackend`**（含 `generate_from_lir`）。
- **`PythonResult<T>`** = `Result<T, x_codegen::CodeGenError>`。

## XIR 发射器（`src/xir.rs`，M5 Tier2）

- **`emit_module(context, module)`**：XIR → 可执行 Python 3 源码（dispatch 状态机形态，对所有 CFG 正确；relooper 树快路径待后续）。值模型与执行器一致：原生 `int/float/bool/str/list/dict`、`None` 为 unit、聚合为 `{"__xtype", "__xvariants"?, 字段...}` dict；打印经前导 `_xstr` 助手镜像 `ExecValue` Display（浮点整数值 `3.0`、bool `true/false`、聚合 `T.V(...)`/`T{f: v}`）；整数除经 `_xdiv2` 向零截断（Python `//` 向负无穷不同）、浮点除 IEEE、除零抛错退出；引用全局以 `global` 声明读写（否则 Python 作用域规则误判局部）；用户函数名统一 `_xfn_` 前缀（避开 Python 关键字如 `assert`）；前导以 `sys.stdout.reconfigure` 置 UTF-8（Windows 控制台/管道默认编码会损坏非 ASCII 输出）；闭包经 `_xcall` 按 `__xtype` 分发到同名提升函数。集外操作/未知 callee 硬报错。`x_from_ptr_owned`/`x_as_ptr` 与 `x_from_ptr` 同臂恒等（本值模型下装箱/反箱均为身份）。
- conformance 的 `PythonXirOracle` 消费它：emit → 临时 `.py` → `python`（回退 `python3`）执行，**105/105 例通过**（含空程序——无 `main` 无 epilogue、退出 0）。CLI：`x compile --emit py-xir` 打印文本；同时实现 `x_codegen::Backend`（`PythonXirBackend`，Tier2）供 registry 选择；`legalize` 串行共享合法化 + 数学内建选择 + 窄化 cast 选择（`x.target.*.trunc8|16|32`）+ 比较选择（`x.target.*.cmp`），发射器对 `trunc*` 与 `x.core.cast` 同走前导 `_xtrunc` 截断臂；target cmp 经短名命中既有 cmp 臂。

## 测试

```bash
cd compiler && cargo test -p x-codegen-python
```
