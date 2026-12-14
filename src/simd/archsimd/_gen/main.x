// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Run all SIMD-related code generators.

// Translated from go1.27.5 src/simd/archsimd/_gen/main.go
module main

import flag
import fmt
import os
import os.exec
import path.filepath
import strings

const DEFAULT_LOCAL_ISA = "ISA_A64_xml_A_profile-2026-03_96/ISA_A64_xml_A_profile_2026-03_96-2026-03_rel"

const DEFAULT_XED_PATH = "$XEDPATH" + (filepath::LIST_SEPARATOR as string) + "./simdgen/xeddata" + (filepath::LIST_SEPARATOR as string) + "$HOME/xed/obj/dgen"

const DEFAULT_ARM64_PATH = "$ARM64_ISA_PATH" + (filepath::LIST_SEPARATOR as string) + "./simdgen/armdata" + (filepath::LIST_SEPARATOR as string) + "$HOME/Downloads/" + DEFAULT_LOCAL_ISA

let flag_tmplgen = flag::bool_val("tmplgen", true, "run tmplgen generator")

let flag_simdgen = flag::bool_val("simdgen", true, "run simdgen generator")

let flag_wasmgen = flag::bool_val("wasmgen", true, "run wasmgen generator")

let flag_midway = flag::bool_val("midway", true, "run midway generator")

let flag_n = flag::bool_val("n", false, "dry run")

let mutable flag_xed_path = flag::string_val("xedPath", DEFAULT_XED_PATH, "load XED datafile from `path`, which must be the XED obj/dgen directory")

let mutable flag_arm64_path = flag::string_val("arm64Path", DEFAULT_ARM64_PATH, "load ARM64 ISA XML definitions from `path`")

let flag_go_root = flag::string_val("goroot", "", "destination go dev tree for generated files")

let mutable go_root: string

function main() {
    flag::parse()
    if flag::n_arg() > 0 {
        flag::usage()
        os::exit(1)
    }
    if *flag_xed_path == DEFAULT_XED_PATH {
        *flag_xed_path = os::expand_env(DEFAULT_XED_PATH)
    }
    if *flag_arm64_path == DEFAULT_ARM64_PATH {
        *flag_arm64_path = os::expand_env(DEFAULT_ARM64_PATH)
    }
    let mutable err: Error = nil
    (go_root, err) = resolve_goroot()
    if err != nil {
        fmt::fprintln(os::stderr, err)
        os::exit(1)
    }
    if *flag_simdgen {
        fmt::fprintln(os::stderr, "# This may take a few minutes...")
    }
    if *flag_tmplgen {
        do_tmplgen()
    }
    if *flag_wasmgen or *flag_simdgen {
        let ssa_gen_path = pretty_path(".", filepath::join(go_root, "src", "cmd", "compile", "internal", "ssa", "_gen"))
        remove_simd_generic_ops(ssa_gen_path)
        if *flag_wasmgen {
            do_wasmgen()
        }
        if *flag_simdgen {
            do_simdgen()
        }
        ssa_gen(ssa_gen_path)
    }
    if *flag_midway {
        do_midway()
    }
}

function remove_simd_generic_ops(ssa_gen_path: string) {
    let ssa_simd_generic_ops = filepath::join(ssa_gen_path, "simdgenericOps.go")
    {
        let (_, mutable err) = os::stat(ssa_simd_generic_ops)
        if err == nil {
            {
                err = os::remove(ssa_simd_generic_ops)
                if err != nil {
                    fmt::fprintf(os::stderr, "Failed to delete %s before regenerating it, %v\n", ssa_simd_generic_ops, err)
                    os::exit(1)
                }
            }
        }
    }
}

function ssa_gen(ssa_gen_path: string) {
    go_run("-C", ssa_gen_path, ".")
    fmt::fprintln(os::stderr, "# Compiler changed. Consider running \"go install cmd/compile\"")
}

function do_tmplgen() {
    go_run("-C", "tmplgen", ".")
}

function do_wasmgen() {
    go_run("-C", "wasmgen", ".")
}

function do_midway() {
    go_run("-C", "midway", ".")
}

function do_simdgen() {
    let (xed_path, mutable err) = resolve_xed_path(*flag_xed_path)
    if err != nil {
        fmt::fprintln(os::stderr, err)
        os::exit(1)
    }
    let mutable arm_path: string = ""
    (arm_path, err) = resolve_arm_path(*flag_arm64_path)
    if err != nil {
        fmt::fprintln(os::stderr, err)
        os::exit(1)
    }
    go_run("-C", "simdgen", ".", "-o", "godefs", "-goroot", go_root, "-arch", "arm64", "-arm64Path", pretty_path("./simdgen", arm_path), "go_arm64.yaml", "types.yaml", "categories.yaml")
    go_run("-C", "simdgen", ".", "-o", "godefs", "-goroot", go_root, "-arch", "amd64", "-xedPath", pretty_path("./simdgen", xed_path), "go_amd64.yaml", "types.yaml", "categories.yaml")
}

function resolve_xed_path(path_list: string) -> (string, Error) {
    for path in filepath::split_list(path_list) {
        if path == "" {
            continue
        }
        {
            let (_, err) = os::stat(filepath::join(path, "all-dec-instructions.txt"))
            if err == nil {
                return filepath::abs(path)
            }
        }
    }
    return ("", fmt::errorf("set $XEDPATH or -xedPath to the XED obj/dgen directory"))
}

function resolve_arm_path(path_list: string) -> (string, Error) {
    for path in filepath::split_list(path_list) {
        if path == "" {
            continue
        }
        {
            let (_, err) = os::stat(filepath::join(path, "abs_advsimd.xml"))
            if err == nil {
                return filepath::abs(path)
            }
        }
    }
    return ("", fmt::errorf("set $ARM64_ISA_PATH or -armPath to the ARM64 ISA specification directory"))
}

function resolve_goroot() -> (string, Error) {
    let mutable go_root: string = ""
    let mutable err: Error = nil
    go_root = *flag_go_root
    if go_root != "" {
        return (go_root, err)
    }
    let mutable cwd: string = ""
    (cwd, err) = os::getwd()
    if err != nil {
        return ("", fmt::errorf("Getwd error: %s", err))
    }
    (go_root, err) = filepath::abs(filepath::join(cwd, "..", "..", "..", ".."))
    if err != nil {
        return ("", fmt::errorf("Abs path error: %s", err))
    }
    (_, err) = os::stat(filepath::join(go_root, "src", "simd", "archsimd", "_gen"))
    if err != nil {
        return ("", fmt::errorf("-goroot not specified and not run in src/simd/archsimd/_gen"))
    }
    return (go_root, err)
}

function go_run(args: [string]...) {
    let exe = "go"
    let cmd = exec::command(exe, ["run"].extend(args)...)
    run(cmd)
}

function run(mutable cmd: &exec::Cmd) {
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    fmt::fprintf(os::stderr, "%s\n", cmd_string(cmd))
    if *flag_n {
        return
    }
    {
        let err = cmd.run()
        if err != nil {
            fmt::fprintf(os::stderr, "%s failed: %s\n", cmd, err)
            os::exit(1)
        }
    }
}

function pretty_path(mutable base: string, path: string) -> string {
    let mutable err: Error = nil
    (base, err) = filepath::abs(base)
    if err != nil {
        return path
    }
    let mutable p: string = ""
    (p, err) = filepath::rel(base, path)
    if err != nil {
        return path
    }
    return p
}

function cmd_string(cmd: &exec::Cmd) -> string {
    let mutable buf = strings::Builder {}
    let (mutable cmd_path, err) = exec::look_path(filepath::base(cmd.path))
    if err == nil and cmd_path == cmd.path {
        cmd_path = filepath::base(cmd_path)
    } else {
        cmd_path = pretty_path(".", cmd.path)
    }
    buf.write_string(cmd_path)
    for arg in cmd.args[1..] {
        buf.write_byte(' ')
        buf.write_string(arg)
    }
    return buf.string()
}
