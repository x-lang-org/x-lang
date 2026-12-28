// X stage1 self-hosting compiler: help topic dispatch for the pure-X
// toolchain drivers (module stage1_toolchain_help)
//
// Maps the toolchain command names (cc, ar, nm, objdump, strip, go, zig,
// cargo, rustc, rustfmt, clippy, rustdoc) to their help texts so
// stage1_main.x can answer `x help <command>` and `x <command> --help`
// without duplicating the texts.

module stage1_toolchain_help

import stage1_toolchain_c
import stage1_toolchain_go
import stage1_toolchain_rust
import stage1_toolchain_zig

function stage1_toolchain_help_for(command: string) -> Option<string> {
    if command == "cc" then {
        return Option.some(value: stage1_toolchain_c_cc_help())
    }
    if command == "ar" then {
        return Option.some(value: stage1_toolchain_c_ar_help())
    }
    if command == "nm" then {
        return Option.some(value: stage1_toolchain_c_nm_help())
    }
    if command == "objdump" then {
        return Option.some(value: stage1_toolchain_c_objdump_help())
    }
    if command == "strip" then {
        return Option.some(value: stage1_toolchain_c_strip_help())
    }
    if command == "go" then {
        return Option.some(value: stage1_toolchain_go_help())
    }
    if command == "zig" then {
        return Option.some(value: stage1_toolchain_zig_help())
    }
    if command == "cargo" then {
        return Option.some(value: stage1_toolchain_rust_cargo_help())
    }
    if command == "rustc" then {
        return Option.some(value: stage1_toolchain_rust_rustc_help())
    }
    if command == "rustfmt" then {
        return Option.some(value: stage1_toolchain_rust_rustfmt_help())
    }
    if command == "clippy" then {
        return Option.some(value: stage1_toolchain_rust_clippy_help())
    }
    if command == "rustdoc" then {
        return Option.some(value: stage1_toolchain_rust_rustdoc_help())
    }
    return Option.none
}
