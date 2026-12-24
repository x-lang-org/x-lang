# X 工具链覆盖对齐（C / Go / Zig / Rust）

> 审计日期：2026-12-24 · 沿用标准库逐项 API 表的老办法：真实工具帮助输出 → inventory JSON → 映射 → 生成表 → verify 脚本锁定计数。

## 基线

| 来源 | 基线 | 完整表 | 来源项 | ✅ | ☐ | — | 覆盖率（不含 —） |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| C | clang 22.1.8 (zig cc) + GNU binutils ar/ranlib/nm/objdump/strip (msys64 ucrt64) | [c](c.md) | 1403 | 50 | 1001 | 352 | 4.76% |
| Go | go1.27.5 windows/amd64 | [go](go.md) | 269 | 55 | 124 | 90 | 30.73% |
| Zig | Zig 0.17.1 | [zig](zig.md) | 1567 | 57 | 1204 | 306 | 4.52% |
| Rust | Rust 1.99.1 (rustc, cargo, rustfmt 1.10.0, clippy 0.1.99, rustdoc) | [rust](rust.md) | 1048 | 111 | 716 | 221 | 13.42% |

- X 侧目录：[x-cli.md](x-cli.md)（命令、选项、环境变量、清单）。
- 能力矩阵（按领域定性归类）：[../x-toolchain-coverage.md](../x-toolchain-coverage.md)。

## 口径

- **✅**：X 工具链已有经核对的对应（`x_cli_catalog.py` 中登记的 token），且由 `compiler/tests/toolchain_cli/run.py` 或 stage1 parity 测试验证；不能核对的一律不打勾。
- **☐**：尚未实现或尚未核对的缺口，保留在表中不删除。
- **—**：非目标或不适用（如目录/发布服务、其它语言生态专属功能），必须在说明列给出理由，不计入覆盖率分母。
- 一行对应一个逻辑条目（命令 / 选项 / 环境变量 / 清单 / 帮助主题）；别名合并为同一行并在语法列保留全部拼写。清单来自本机基线工具的真实帮助输出，脚本在 `compiler/tools/toolchain_coverage/`，数据在 `data/*_inventory.json`。
- 实现落点：stage0 OCaml `compiler/bin/x.ml` 先行，`compiler/stage1/src/stage1_main.x` / `stage1_driver.x` 镜像；stage1 已镜像全部 stage0 CLI 命令与选项（`help`/`version`/`env`/`check`/`emit-c`/`xir`/`build`/`run`/`test`/`list`/`clean`/`init`/`new`/`mod`/`work`/`bench`/`profile`/`vet`/`doc`/`fmt`，含 `-C`、`x vet -C`、两批 C 编译器透传选项、`x test` 全部选项（含 `-outputdir`）与顶层/内联汇编）；`bootstrap_check.py` 通过 + stage0/stage1 差分抽检（`fmt` 在 xfmt 32/32、差分 57/57 下验证；3 个依赖顶层 `asm` 的 stdlib 测试在 stage1 下复测通过且 emit-c 与 stage0 逐字节一致；完整 stage1 `test/stdlib` 已通过 **434/434**（2026-12-24，最新 stage1 构建 exe 5,156,864 字节，约 60 分钟；此前 431/434 的 3 项顶层 `asm` 限制已修复），其余限制见 stage1 README）。

## 复现与验证

```bash
python -I compiler/tools/toolchain_coverage/run_all.py
python -I compiler/tests/toolchain_cli/run.py
python -I compiler/tests/run_all.py
python -I compiler/tools/stage0_verify.py --quick
python -I compiler/stage1/tools/bootstrap_check.py
```

基线提取边界（如实记录）：

- C 没有 ISO 标准工具链；本文以本机 `zig cc` 内嵌的 clang 22.1.8 驱动 + msys64 ucrt64 的 `ar/ranlib/nm/objdump/strip` 为准，gcc 专属项不在基线内。
- Rust 基线不含 `rustup`（工具链管理器，非目标）。
- 各来源的解析限制见对应 `data/<lang>_inventory.json` 的 `baseline.notes`。
