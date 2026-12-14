// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// simdgen is an experiment in generating Go <-> asm SIMD mappings.
//
// Usage: simdgen [-xedPath=path | -arm64Path=path] [-q=query] input.yaml...
//
// Only one of -xedPath or -arm64Path may be specified.
//
// If -xedPath is provided, one of the inputs is a sum of op-code definitions
// generated from the Intel XED data at path.
//
// If -arm64Path is provided, one of the inputs is a set of instruction
// definitions parsed from ARM64 ISA XML files at path (obtained from
// https://developer.arm.com/-/cdn-downloads/permalink/Exploration-Tools-A64-ISA/ISA_A64/ISA_A64_xml_A_profile-2025-12.tar.gz).
//
// If input YAML files are provided, each file is read as an input value. See
// [unify.Closure.UnmarshalYAML] or "go doc unify.Closure.UnmarshalYAML" for the
// format of these files.
//
// TODO: Example definitions and values.
//
// The command unifies across all of the inputs and prints all possible results
// of this unification.
//
// If the -q flag is provided, its string value is parsed as a value and treated
// as another input to unification. This is intended as a way to "query" the
// result, typically by narrowing it down to a small subset of results.
//
// Typical usage:
//
//	go run . -xedPath $XEDPATH *.yaml
//
// To see just the definitions generated from XED, run:
//
//	go run . -xedPath $XEDPATH
//
// (This works because if there's only one input, there's nothing to unify it
// with, so the result is simply itself.)
//
// To see just the definitions for VPADDQ:
//
//	go run . -xedPath $XEDPATH -q '{asm: VPADDQ}'
//
// For VADD.S4 on ARM64:
//
//	go run . -arm64Path $ARM64_ISA_PATH -o yaml -q '{asm: VADD, arrangement: "4S"}'
//
// simdgen can also generate Go definitions of SIMD mappings:
// To generate go files to the go root, run:
//
//	go run . -xedPath $XEDPATH -o godefs -goroot $PATH/TO/go go_amd64.yaml categories.yaml types.yaml
//
// For ARM64:
//
//	go run . -arm64Path $ARM64_ISA_PATH -o godefs -goroot $PATH/TO/go go_arm64.yaml categories.yaml types.yaml
//
// types.yaml is already written, it specifies the shapes of vectors.
// categories.yaml and go_<arch>.yaml contain definitions that unify with types.yaml and
// XED/ARM64 ISA data, you can find an example in ops/AddSub/.
//
// When generating Go definitions, simdgen do 3 "magic"s:
// - It splits masked operations(with op's [Masked] field set) to const and non const:
//   - One is a normal masked operation, the original
//   - The other has its mask operand's [Const] fields set to "K0".
//   - This way the user does not need to provide a separate "K0"-masked operation def.
//
// - It deduplicates intrinsic names that have duplicates:
//   - If there are two operations that shares the same signature, one is AVX512 the other
//     is before AVX512, the other will be selected.
//   - This happens often when some operations are defined both before AVX512 and after.
//     This way the user does not need to provide a separate "K0" operation for the
//     AVX512 counterpart.
//
// - It copies the op's [ConstImm] field to its immediate operand's [Const] field.
//   - This way the user does not need to provide verbose op definition while only
//     the const immediate field is different. This is useful to reduce verbosity of
//     compares with imm control predicates.
//
// These 3 magics could be disabled by enabling -nosplitmask, -nodedup or
// -noconstimmporting flags.
//
// simdgen supports amd64 and arm64 architectures.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/main.go
module main

import cmp
import flag
import fmt
import log
import maps
import os
import path.filepath
import runtime.pprof
import slices
import strings
import simd.archsimd._gen.simdgen.arm64
import simd.archsimd._gen.unify

let xed_path = flag::string_val("xedPath", "", "load XED datafiles from `path`")

let arm64_path = flag::string_val("arm64Path", "", "load ARM64 instruction xml definitions from `path`")

let flag_q = flag::string_val("q", "", "query: read `def` as another input (skips final validation)")

let flag_o = flag::string_val("o", "yaml", "output type: yaml, godefs (generate definitions into a Go source tree")

let flag_go_def_root = flag::string_val("goroot", ".", "the path to the Go dev directory that will receive the generated files")

export let flag_no_dedup = flag::bool_val("nodedup", false, "disable deduplicating godefs of 2 qualifying operations from different extensions")

export let flag_no_const_imm_porting = flag::bool_val("noconstimmporting", false, "disable const immediate porting from op to imm operand")

// flag_arch must be pre-initialized to a bogus value because there have been initializations that depended on it
export let flag_arch = flag::string_val("arch", "must be specified, amd64 or arm64", "the target architecture")

export let verbose = flag::bool_val("v", false, "verbose")

let flag_debug_xed = flag::bool_val("debug-xed", false, "show XED instructions")

let flag_debug_unify = flag::bool_val("debug-unify", false, "print unification trace")

let flag_debug_html = flag::string_val("debug-html", "", "write unification trace to `file.html`")

export let flag_report_dup = flag::bool_val("reportdup", false, "report the duplicate godefs")

let flag_cpu_profile = flag::string_val("cpuprofile", "", "write CPU profile to `file`")

let flag_mem_profile = flag::string_val("memprofile", "", "write memory profile to `file`")

const SIMD_PACKAGE = "simd/archsimd"

function main() {
    flag::parse()
    if *flag_cpu_profile != "" {
        let (mutable f, err) = os::create(*flag_cpu_profile)
        if err != nil {
            log::fatalf("-cpuprofile: %s", err)
        }
        defer f.close()
        pprof::start_cpu_profile(f)
        defer pprof::stop_cpu_profile()
    }
    if *flag_mem_profile != "" {
        let (mutable f, err) = os::create(*flag_mem_profile)
        if err != nil {
            log::fatalf("-memprofile: %s", err)
        }
        defer function() {
            pprof::write_heap_profile(f)
            f.close()
        }()
    }
    if *arm64_path != "" and *flag_arch != "arm64" {
        if *xed_path != "" {
            log::fatalf("both -xedPath and -arm64Path specified")
        }
    }
    let mutable defs: [&unify::Value] = nil
    when *flag_arch is {
        "amd64" => {
            if *xed_path != "" {
                defs = load_xed(*xed_path)
            }
        }
        "arm64" => {
            if *arm64_path != "" {
                let mutable err: Error = nil
                (defs, err) = arm64::load(*arm64_path)
                if err != nil {
                    log::fatalf("loading ARM64 instructions: %s", err)
                }
            }
        }
        _ => {
            log::fatalf("simdgen only supports amd64 and arm64")
        }
    }
    let mutable inputs: [unify::Closure] = nil
    inputs = inputs.appending(unify::new_sum(defs...))
    if *flag_q != "" {
        let r = strings::new_reader(*flag_q)
        let (def, err) = unify::read(r, "<query>", unify::ReadOpts {})
        if err != nil {
            log::fatalf("parsing -q: %s", err)
        }
        inputs = inputs.appending(def)
    }
    let mutable must = ({&unify::Value: struct {}})::new()
    for path in flag::args() {
        let (defs, err) = unify::read_file(path, unify::ReadOpts {})
        if err != nil {
            log::fatal(err)
        }
        inputs = inputs.appending(defs)
        let base = filepath::base(path)
        if base == "go_amd64.yaml" or base == "go_arm64.yaml" {
            for def in defs.summands() {
                must[def] = struct {}
            }
        }
    }
    if *flag_debug_unify {
        unify::debug.unify_log = os::stderr
    }
    if *flag_debug_html != "" {
        let (mutable f, err) = os::create(*flag_debug_html)
        if err != nil {
            log::fatal(err)
        }
        unify::debug.html = f
        defer f.close()
    }
    let (unified, err) = unify::unify(inputs...)
    if err != nil {
        log::fatal(err)
    }
    let mutable ok = true
    if *flag_q == "" and must.length() > 0 {
        ok = validate(unified, must)
    }
    when *flag_o is {
        "yaml" => {
            fmt::println("!sum")
            let mutable val1: [&unify::Value; 1] = ([&unify::Value; 1])::zero()
            for val in unified.all() {
                val1[0] = val
                let enc = yaml.new_encoder(os::stdout)
                {
                    let err = enc.encode(val1)
                    if err != nil {
                        log::fatal(err)
                    }
                }
                enc.close()
            }
        }
        "godefs" => {
            {
                let err = write_go_defs(*flag_go_def_root, unified)
                if err != nil {
                    log::fatalf("Failed writing godefs: %+v", err)
                }
            }
        }
    }
    if not (*verbose) and *xed_path != "" {
        if operand_remarks == 0 {
            fmt::fprintf(os::stderr, "XED decoding generated no errors, which is unusual.\n")
        } else {
            fmt::fprintf(os::stderr, "XED decoding generated %d \"errors\" which is not cause for alarm, use -v for details.\n", operand_remarks)
        }
    }
    if not ok {
        os::exit(1)
    }
}

function validate(cl: unify::Closure, required: {&unify::Value: struct {}}) -> boolean {
    let mutable ok = true
    for def in cl.all() {
        {
            let (_, ok) = try_as<unify::Def>(def.domain)
            if not ok {
                fmt::fprintf(os::stderr, "%s: expected Def, got %T\n", def.pos_string(), def.domain)
                continue
            }
        }
        if not def.exact() {
            fmt::fprintf(os::stderr, "%s: def not reduced to an exact value, why is %s:\n", def.pos_string(), def.why_not_exact())
            fmt::fprintf(os::stderr, "\t%s\n", strings::replace_all(def.string(), "\n", "\n\t"))
        }
        for root in def.provenance() {
            required.remove(root)
        }
    }
    let unused = slices::sorted_func(maps::keys(required), function(mutable a: &unify::Value, mutable b: &unify::Value) -> integer {
        return cmp::or_else(cmp::compare(a.pos().path, b.pos().path), cmp::compare(a.pos().line, b.pos().line))
    })
    for def in unused {
        fmt::fprintf(os::stderr, "%s: def required, but did not unify (%v)\n", def.pos_string(), def)
        ok = false
    }
    return ok
}
