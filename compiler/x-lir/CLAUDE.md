# CLAUDE.md — x-lir

**LIR / XIR（低层 IR）**：类 C 结构，**绝大多数代码生成后端的统一输入**。全局规则见 [../../CLAUDE.md](../../CLAUDE.md)、[../../DESIGN_GOALS.md](../../DESIGN_GOALS.md)。

## 根类型（`src/lib.rs`）

- **`Program { declarations: Vec<Declaration> }`**
- **`Declaration`**：`Function`、`GlobalVar`、`Struct`、`Class`、`Enum`、`Import`、`ExternFunction` 等。
- **`Function`**：`name`、`parameters`、`return_type`、`body: Block`。
- **`Statement` / `Expression` / `Type`**：后端发射时最常匹配的结构。

## 降阶与优化

- **`lower_mir_to_lir`**（`src/lower.rs`）：MIR → LIR。
- **`peephole_optimize_program`** / `peephole_optimize_function`（`src/peephole.rs`）：窥孔优化。
- **`optimize_string_builders`**（`src/string_builder.rs`）：把循环内 `s = s + rhs` 提升为 `x_sb_new/x_sb_append/x_sb_finish`；由 `PipelineOptions::string_builder` 对 Native/Zig 开启，不匹配的模式原样保留。
- **`use_arena_alloc`**（`src/arena.rs`）：把编译器生成的 `malloc` 改走运行时 bump arena；由 `PipelineOptions::arena_alloc` 开启。
- **`forward_single_use_temporaries`**：总是启用的单次使用临时变量前递。
- 注意：`compile --emit lir` 使用默认关闭的选项、不经过这些 pass；需要观察真实编译路径时用 `X_DUMP_LIR=1`。

## 调试

```bash
cd tools/x-cli && cargo run -- compile path/to/file.x --emit lir
```

## 测试

```bash
cd compiler && cargo test -p x-lir
```
