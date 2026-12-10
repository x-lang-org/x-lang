# CLAUDE.md — x-abi

**ABI 与布局的唯一来源（M5 起步）**：`TargetSpec`（架构/OS/指针宽度/字节序）、`AbiType` + `layout_of`（C 兼容 size/align/字段偏移）、`runtime_layout`（16 字节运行时 `XValue`、列表头与 32 字节 `XrtHeader`，派生 `XRT_*` 常量、`XTag`/`XKind` 枚举值）、`WideValueLayout`（native/XIR 发射器 40 字节宽值布局：tag/int/float/bool/string 偏移与 9 个 tag 常量，`for_pointer_width(64)` 得 size 40/align 8）、`CollectionLayout`（native 发射器动态集合布局：列表头 32B/映射头 24B/条目 80B 的尺寸与字段偏移、条目 key@0/val 偏移 40、新列表初始容量 16、新映射初始容量 8），以及 `emit_c_header` / `emit_zig_constants` / `emit_zig_layout_helpers`。

## 约定

- 纯 Rust、零依赖；不依赖 `x-mir` / `x-lir`，避免循环。
- `layout_of` 规则：字段按声明顺序、各自对齐；结构体大小向上取整到最大对齐；数组 stride = 元素大小按元素对齐取整。
- `runtime_layout` 的常量必须与 `library/runtime/xrt.h` 的 `#define XRT_*` 一致；单测直接 `include_str!` 该头文件逐项比对。`RuntimeConstants::value_tags()`（`X_INT`…`X_UNIT`，16 字节运行时 `XValue` 的 tag）与 `kinds()`（`XK_*`）各有具名关联常量（`XVALUE_TAG_*` / `ELEM_KIND_*`）供代码生成直接引用；`value_tags()` 由单测解析 `xrt.h` 的 `XTag` 枚举逐项比对。
- `rc_header` 覆盖 `XrtHeader`（rc/flags/kind/len/drop/reserved）；`XRT_RC_HEADER_ALIGN`（16）是分配对齐契约，不是结构体自然对齐（8）。`RuntimeConstants::rc_flags()` / `rc_kinds()` 与 `xrt.h` 的 `XRT_RC_FLAG_*` / `XRT_KIND_*` 同步。`reserved` 在运行时语义上是 payload 容量（`xrt_alloc` 写入），`xrt_reuse` 据此决定原地复用还是重新分配；ABI 只约束它是 8 字节字段。
- 目前 Zig 后端的 typed-list 前导（`__XValueLayout`/`__XListLayout`、`comptime` 检查，以及 `__x_tag_list`/`__x_kind_int|float|str|ptr` 常量）已改为调用 `emit_zig_layout_helpers`，快速路径不再重复 `XTag`/`XKind` 数字字面量，同一模块也用于 native（宿主机）与 wasm32；native XIR 发射器的宽值布局常量已改为派生自 `WideValueLayout::for_pointer_width(64)`（`x-codegen-native/src/xir.rs` 的 `XVALUE_LAYOUT` 与 `tags()` 下标派生），杜绝本地字面量漂移；集合头尺寸、头字段位移、条目 key/val 偏移、条目步长（`imul` 立即数 `map_entry_size`）与列表/映射初始容量均派生自 `CollectionLayout::native()`；列表元素 lea 链（5×8=40）由 native 单测 `collection_strides_match_abi_layout` 钉死与宽值尺寸一致。native 的 **LIR 类型化列表快速路径**（`machine/x86_64.rs::try_emit_list_primitive_into`）与**循环提升入口装载**（`begin_loop_hoist` 的 payload/len/data 偏移）都已改为派生自 `runtime_layout(...)` 与 `XVALUE_TAG_LIST`/`ELEM_KIND_*`；`MachineCodeGen::runtime` 是这些偏移的唯一来源，不再持有本地字面量。`list_view.rs` 是纯形状分析、不含布局常量。发现新的本地布局字面量时应改为引用 `x-abi`（M5 的持续要求）。修改布局时先改这里与 `xrt.h`，再改后端。

## 测试

```bash
cd compiler && cargo test -p x-abi
```
