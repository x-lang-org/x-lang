// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The gen command generates Go code (in the parent directory) for all
// the architecture-specific opcodes, blocks, and rewrites.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/main.go
module main

import bytes
import flag
import fmt
import go.format
import log
import math.bits
import os
import path
import regexp
import runtime
import runtime.pprof
import runtime.trace
import slices
import sort
import strings
import sync

struct Arch {
    name_field: string,
    pkg: string,
    genfile: string,
    gen_sim_dfile: string,
    ops: [OpData],
    blocks: [BlockData],
    regnames: [string],
    export param_int_reg_names: string,
    export param_float_reg_names: string,
    gpregmask: RegMask,
    fpregmask: RegMask,
    fp32regmask: RegMask,
    fp64regmask: RegMask,
    simdregmask: RegMask,
    specialregmask: RegMask,
    framepointerreg: int8,
    linkreg: int8,
    generic: boolean,
    imports: [string],
}

struct OpData {
    name: string,
    reg: RegInfo,
    asm: string,
    typ: string,
    aux: string,
    rematerializeable: boolean,
    arg_length: int32,
    commutative: boolean,
    result_in_arg0: boolean,
    result_not_in_args: boolean,
    clobber_flags: boolean,
    need_int_temp: boolean,
    call: boolean,
    tail_call: boolean,
    nil_check: boolean,
    fault_on_nil_arg0: boolean,
    fault_on_nil_arg1: boolean,
    has_side_effects: boolean,
    zero_width: boolean,
    unsafe_point: boolean,
    fixed_reg: boolean,
    early_ok: boolean,
    addr_sink_arg0: boolean,
    addr_sink_arg1: boolean,
    sym_effect: string,
    scale: uint8,
}

struct BlockData {
    name: string,
    controls: integer,
    aux: string,
}

struct RegInfo {
    inputs: [RegMask],
    clobbers: RegMask,
    clobbers_arg0: boolean,
    clobbers_arg1: boolean,
    outputs: [RegMask],
}

struct RegMask {
    v1: uint64,
    v2: uint64,
}

function reg_mask_at(i: uint) -> RegMask {
    if i < 64 {
        return RegMask { v1: 1 << i }
    }
    return RegMask { v2: 1 << (i - 64) }
}

function (r: RegMask).empty() -> boolean {
    return r.v1 == 0 and r.v2 == 0
}

function (r: RegMask).has_reg(i: uint) -> boolean {
    if i < 64 {
        return (r.v1 >> i) & 1 != 0
    }
    return (r.v2 >> (i - 64)) & 1 != 0
}

function (r: RegMask).add_reg(i: uint) -> RegMask {
    if i < 64 {
        return RegMask { v1: r.v1 | (1 << i), v2: r.v2 }
    }
    return RegMask { v1: r.v1, v2: r.v2 | (1 << (i - 64)) }
}

function (r: RegMask).union(s: RegMask) -> RegMask {
    return RegMask { v1: r.v1 | s.v1, v2: r.v2 | s.v2 }
}

function (r: RegMask).minus(s: RegMask) -> RegMask {
    return RegMask { v1: r.v1 & ~s.v1, v2: r.v2 & ~s.v2 }
}

function (a: Arch).reg_mask_comment(r: RegMask) -> string {
    let mutable buf = strings::Builder {}
    {
        let mutable i = 0 as uint
        while i < a.regnames.length() as uint {
            if r.has_reg(i) {
                if buf.len() == 0 {
                    buf.write_string(" //")
                }
                buf.write_string(" ")
                buf.write_string(a.regnames[i])
            }
            i += 1
        }
    }
    return buf.string()
}

let mutable archs: [Arch]

let cpuprofile = flag::string_val("cpuprofile", "", "write cpu profile to `file`")

let memprofile = flag::string_val("memprofile", "", "write memory profile to `file`")

let tracefile = flag::string_val("trace", "", "write trace to `file`")

let out_dir = flag::string_val("outdir", "..", "directory in which to write generated files")

function main() {
    flag::parse()
    if *cpuprofile != "" {
        let (mutable f, err) = os::create(*cpuprofile)
        if err != nil {
            log::fatal("could not create CPU profile: ", err)
        }
        defer f.close()
        {
            let err = pprof::start_cpu_profile(f)
            if err != nil {
                log::fatal("could not start CPU profile: ", err)
            }
        }
        defer pprof::stop_cpu_profile()
    }
    if *tracefile != "" {
        let (mutable f, err) = os::create(*tracefile)
        if err != nil {
            log::fatalf("failed to create trace output file: %v", err)
        }
        defer function() {
            {
                let err = f.close()
                if err != nil {
                    log::fatalf("failed to close trace file: %v", err)
                }
            }
        }()
        {
            let err = trace::start(f)
            if err != nil {
                log::fatalf("failed to start trace: %v", err)
            }
        }
        defer trace::stop()
    }
    if *out_dir != ".." {
        let err = os::mkdir_all(*out_dir, 0o755)
        if err != nil {
            log::fatalf("failed to create output directory: %v", err)
        }
    }
    slices::sort_func(archs, function(a: Arch, b: Arch) -> integer {
        return strings::compare(a.name_field, b.name_field)
    })
    let mutable tasks: [() -> unit] = [gen_op, gen_allocators]
    for a in archs {
        let a = a
        tasks = tasks.appending(function() {
            gen_rules(a)
            gen_split_load_rules(a)
            gen_late_lower_rules(a)
        })
    }
    let mutable wg = sync::WaitGroup {}
    for task in tasks {
        wg.add(1)
        concurrently { function() {
            task()
            wg.done()
        }() }
    }
    wg.wait()
    if *memprofile != "" {
        let (mutable f, err) = os::create(*memprofile)
        if err != nil {
            log::fatal("could not create memory profile: ", err)
        }
        defer f.close()
        runtime::gc()
        {
            let err = pprof::write_heap_profile(f)
            if err != nil {
                log::fatal("could not write memory profile: ", err)
            }
        }
    }
}

function out_file(file: string) -> string {
    return *out_dir + "/" + file
}

function gen_op() {
    let mutable w = &bytes::Buffer {}
    fmt::fprintf(w, "// Code generated from _gen/*Ops.go using 'go generate'; DO NOT EDIT.\n")
    fmt::fprintln(w)
    fmt::fprintln(w, "package ssa")
    fmt::fprintln(w, "import (")
    fmt::fprintln(w, "\"cmd/internal/obj\"")
    for a in archs {
        if a.pkg != "" {
            fmt::fprintf(w, "%q\n", a.pkg)
        }
    }
    fmt::fprintln(w, ")")
    fmt::fprintln(w, "const (")
    fmt::fprintln(w, "BlockInvalid BlockKind = iota")
    for a in archs {
        fmt::fprintln(w)
        for d in a.blocks {
            fmt::fprintf(w, "Block%s%s\n", a.name(), d.name)
        }
    }
    fmt::fprintln(w, ")")
    fmt::fprintln(w, "var blockString = [...]string{")
    fmt::fprintln(w, "BlockInvalid:\"BlockInvalid\",")
    for a in archs {
        fmt::fprintln(w)
        for b in a.blocks {
            fmt::fprintf(w, "Block%s%s:\"%s\",\n", a.name(), b.name, b.name)
        }
    }
    fmt::fprintln(w, "}")
    fmt::fprintln(w, "func (k BlockKind) String() string {return blockString[k]}")
    fmt::fprintln(w, "func (k BlockKind) AuxIntType() string {")
    fmt::fprintln(w, "switch k {")
    for a in archs {
        for b in a.blocks {
            if b.aux_int_type() == "invalid" {
                continue
            }
            fmt::fprintf(w, "case Block%s%s: return \"%s\"\n", a.name(), b.name, b.aux_int_type())
        }
    }
    fmt::fprintln(w, "}")
    fmt::fprintln(w, "return \"\"")
    fmt::fprintln(w, "}")
    fmt::fprintln(w, "const (")
    fmt::fprintln(w, "OpInvalid Op = iota")
    for a in archs {
        fmt::fprintln(w)
        for v in a.ops {
            if v.name == "Invalid" {
                continue
            }
            fmt::fprintf(w, "Op%s%s\n", a.name(), v.name)
        }
    }
    fmt::fprintln(w, ")")
    fmt::fprintln(w, "var opcodeTable = [...]opInfo{")
    fmt::fprintln(w, " { name: \"OpInvalid\" },")
    for a in archs {
        fmt::fprintln(w)
        let pkg = path::base(a.pkg)
        for v in a.ops {
            if v.name == "Invalid" {
                continue
            }
            fmt::fprintln(w, "{")
            fmt::fprintf(w, "name:\"%s\",\n", v.name)
            if v.aux != "" {
                fmt::fprintf(w, "auxType: aux%s,\n", v.aux)
            }
            fmt::fprintf(w, "argLen: %d,\n", v.arg_length)
            if v.rematerializeable {
                if not v.reg.clobbers.empty() or v.reg.clobbers_arg0 or v.reg.clobbers_arg1 {
                    log::fatalf("%s is rematerializeable and clobbers registers", v.name)
                }
                if v.clobber_flags {
                    log::fatalf("%s is rematerializeable and clobbers flags", v.name)
                }
                fmt::fprintln(w, "rematerializeable: true,")
            }
            if v.commutative {
                fmt::fprintln(w, "commutative: true,")
            }
            if v.result_in_arg0 {
                fmt::fprintln(w, "resultInArg0: true,")
                if v.name != "Convert" and v.reg.inputs[0] != v.reg.outputs[0] {
                    log::fatalf("%s: input[0] and output[0] must use the same registers for %s", a.name_field, v.name)
                }
                if v.name != "Convert" and v.commutative and v.reg.inputs[1] != v.reg.outputs[0] {
                    log::fatalf("%s: input[1] and output[0] must use the same registers for %s", a.name_field, v.name)
                }
            }
            if v.result_not_in_args {
                fmt::fprintln(w, "resultNotInArgs: true,")
            }
            if v.clobber_flags {
                fmt::fprintln(w, "clobberFlags: true,")
            }
            if v.need_int_temp {
                fmt::fprintln(w, "needIntTemp: true,")
            }
            if v.call {
                fmt::fprintln(w, "call: true,")
            }
            if v.tail_call {
                fmt::fprintln(w, "tailCall: true,")
            }
            if v.nil_check {
                fmt::fprintln(w, "nilCheck: true,")
            }
            if v.fault_on_nil_arg0 {
                fmt::fprintln(w, "faultOnNilArg0: true,")
                if v.aux != "Sym" and v.aux != "SymOff" and v.aux != "SymValAndOff" and v.aux != "Int64" and v.aux != "Int32" and v.aux != "SizeAndAlign" and v.aux != "" {
                    log::fatalf("faultOnNilArg0 with aux %s not allowed", v.aux)
                }
            }
            if v.fault_on_nil_arg1 {
                fmt::fprintln(w, "faultOnNilArg1: true,")
                if v.aux != "Sym" and v.aux != "SymOff" and v.aux != "SymValAndOff" and v.aux != "Int64" and v.aux != "Int32" and v.aux != "SizeAndAlign" and v.aux != "" {
                    log::fatalf("faultOnNilArg1 with aux %s not allowed", v.aux)
                }
            }
            if v.has_side_effects {
                fmt::fprintln(w, "hasSideEffects: true,")
            }
            if v.zero_width {
                fmt::fprintln(w, "zeroWidth: true,")
            }
            if v.fixed_reg {
                fmt::fprintln(w, "fixedReg: true,")
            }
            if v.early_ok {
                fmt::fprintln(w, "earlyOk: true,")
            }
            if v.addr_sink_arg0 {
                fmt::fprintln(w, "addrSinkArg0: true,")
            }
            if v.addr_sink_arg1 {
                fmt::fprintln(w, "addrSinkArg1: true,")
            }
            if v.unsafe_point {
                fmt::fprintln(w, "unsafePoint: true,")
            }
            let need_effect = strings::has_prefix(v.aux, "Sym")
            if v.sym_effect != "" {
                if not need_effect {
                    log::fatalf("symEffect with aux %s not allowed", v.aux)
                }
                fmt::fprintf(w, "symEffect: Sym%s,\n", strings::replace_all(v.sym_effect, ",", "|Sym"))
            } else if need_effect {
                log::fatalf("symEffect needed for aux %s", v.aux)
            }
            if a.name_field == "generic" {
                fmt::fprintln(w, "generic:true,")
                fmt::fprintln(w, "},")
                continue
            }
            if v.asm != "" {
                fmt::fprintf(w, "asm: %s.A%s,\n", pkg, v.asm)
            }
            if v.scale != 0 {
                fmt::fprintf(w, "scale: %d,\n", v.scale)
            }
            fmt::fprintln(w, "reg:regInfo{")
            let mutable s: [IntPair] = nil
            for (i, r) in v.reg.inputs {
                if not r.empty() {
                    s = s.appending(IntPair { key: count_regs(r), val: i })
                }
            }
            if s.length() > 0 {
                sort::sort(s as ByKey)
                fmt::fprintln(w, "inputs: []inputInfo{")
                for p in s {
                    let r = v.reg.inputs[p.val]
                    fmt::fprintf(w, "{%d,regMask{v1: %d, v2: %d}},%s\n", p.val, r.v1, r.v2, a.reg_mask_comment(r))
                }
                fmt::fprintln(w, "},")
            }
            if not v.reg.clobbers.empty() {
                fmt::fprintf(w, "clobbers: regMask{v1: %d, v2: %d},%s\n", v.reg.clobbers.v1, v.reg.clobbers.v2, a.reg_mask_comment(v.reg.clobbers))
            }
            if v.reg.clobbers_arg0 {
                fmt::fprintf(w, "clobbersArg0: true,\n")
            }
            if v.reg.clobbers_arg1 {
                fmt::fprintf(w, "clobbersArg1: true,\n")
            }
            s = s[..<0]
            for (i, r) in v.reg.outputs {
                s = s.appending(IntPair { key: count_regs(r), val: i })
            }
            if s.length() > 0 {
                sort::sort(s as ByKey)
                fmt::fprintln(w, "outputs: []outputInfo{")
                for p in s {
                    let r = v.reg.outputs[p.val]
                    fmt::fprintf(w, "{%d,regMask{v1: %d, v2: %d}},%s\n", p.val, r.v1, r.v2, a.reg_mask_comment(r))
                }
                fmt::fprintln(w, "},")
            }
            fmt::fprintln(w, "},")
            fmt::fprintln(w, "},")
        }
    }
    fmt::fprintln(w, "}")
    fmt::fprintln(w, "func (o Op) Asm() obj.As {return opcodeTable[o].asm}")
    fmt::fprintln(w, "func (o Op) Scale() int16 {return int16(opcodeTable[o].scale)}")
    fmt::fprintln(w, "func (o Op) String() string {return opcodeTable[o].name }")
    fmt::fprintln(w, "func (o Op) SymEffect() SymEffect { return opcodeTable[o].symEffect }")
    fmt::fprintln(w, "func (o Op) IsCall() bool { return opcodeTable[o].call }")
    fmt::fprintln(w, "func (o Op) IsTailCall() bool { return opcodeTable[o].tailCall }")
    fmt::fprintln(w, "func (o Op) HasSideEffects() bool { return opcodeTable[o].hasSideEffects }")
    fmt::fprintln(w, "func (o Op) UnsafePoint() bool { return opcodeTable[o].unsafePoint }")
    fmt::fprintln(w, "func (o Op) ResultInArg0() bool { return opcodeTable[o].resultInArg0 }")
    for a in archs {
        if a.generic {
            continue
        }
        fmt::fprintf(w, "var registers%s = [...]Register {\n", a.name_field)
        let mutable num = ({string: int8})::new()
        for (i, r) in a.regnames {
            num[r] = i as int8
            let pkg = a.pkg["cmd/internal/obj/".length()..]
            let mutable objname: string = ""
            when r is {
                "SB" => {
                    objname = "0"
                }
                "SP" => {
                    objname = pkg + ".REGSP"
                }
                "g" => {
                    objname = pkg + ".REGG"
                }
                "ZERO" => {
                    objname = pkg + ".REGZERO"
                }
                _ => {
                    objname = pkg + ".REG_" + r
                }
            }
            fmt::fprintf(w, "  {%d, %s, \"%s\"},\n", i, objname, r)
        }
        let parameter_register_list = function(mutable param_names_string: string) -> [int8] {
            param_names_string = strings::trim_space(param_names_string)
            if param_names_string == "" {
                return nil
            }
            let param_names = strings::split(param_names_string, " ")
            let mutable param_regs: [int8] = nil
            for reg_name in param_names {
                if reg_name == "" {
                    continue
                }
                {
                    let (reg_num, ok) = num[reg_name]
                    if ok {
                        param_regs = param_regs.appending(reg_num)
                        num.remove(reg_name)
                    } else {
                        log::fatalf("parameter register %s for architecture %s not a register name (or repeated in parameter list)", reg_name, a.name_field)
                    }
                }
            }
            return param_regs
        }
        let param_int_regs = parameter_register_list(a.param_int_reg_names)
        let param_float_regs = parameter_register_list(a.param_float_reg_names)
        fmt::fprintln(w, "}")
        fmt::fprintf(w, "var paramIntReg%s = %#v\n", a.name_field, param_int_regs)
        fmt::fprintf(w, "var paramFloatReg%s = %#v\n", a.name_field, param_float_regs)
        fmt::fprintf(w, "var gpRegMask%s = regMask{v1: %d, v2: %d}\n", a.name_field, a.gpregmask.v1, a.gpregmask.v2)
        fmt::fprintf(w, "var fpRegMask%s = regMask{v1: %d, v2: %d}\n", a.name_field, a.fpregmask.v1, a.fpregmask.v2)
        if not a.fp32regmask.empty() {
            fmt::fprintf(w, "var fp32RegMask%s = regMask{v1: %d, v2: %d}\n", a.name_field, a.fp32regmask.v1, a.fp32regmask.v2)
        }
        if not a.fp64regmask.empty() {
            fmt::fprintf(w, "var fp64RegMask%s = regMask{v1: %d, v2: %d}\n", a.name_field, a.fp64regmask.v1, a.fp64regmask.v2)
        }
        if not a.simdregmask.empty() {
            fmt::fprintf(w, "var simdRegMask%s = regMask{v1: %d, v2: %d}\n", a.name_field, a.simdregmask.v1, a.simdregmask.v2)
        }
        fmt::fprintf(w, "var specialRegMask%s = regMask{v1: %d, v2: %d}\n", a.name_field, a.specialregmask.v1, a.specialregmask.v2)
        fmt::fprintf(w, "var framepointerReg%s = int8(%d)\n", a.name_field, a.framepointerreg)
        fmt::fprintf(w, "var linkReg%s = int8(%d)\n", a.name_field, a.linkreg)
    }
    let mutable b = w.bytes()
    let mutable err: Error = nil
    (b, err) = format::source(b)
    if err != nil {
        fmt::printf("%s\n", w.bytes())
        panic(err)
    }
    {
        let err = os::write_file(out_file("opGen.go"), b, 0o666)
        if err != nil {
            log::fatalf("can't write output: %v\n", err)
        }
    }
    for a in archs {
        if a.genfile == "" {
            continue
        }
        let pattern = fmt::sprintf("\\Wssa\\.Op%s([a-zA-Z0-9_]+)\\W", a.name_field)
        let (mutable rx_op, mutable err) = regexp::compile(pattern)
        if err != nil {
            log::fatalf("bad opcode regexp %s: %v", pattern, err)
        }
        let mutable src: [byte] = nil
        (src, err) = os::read_file(a.genfile)
        if err != nil {
            log::fatalf("can't read %s: %v", a.genfile, err)
        }
        if a.gen_sim_dfile != "" {
            let (simd_src, err) = os::read_file(a.gen_sim_dfile)
            if err != nil {
                log::fatalf("can't read %s: %v", a.gen_sim_dfile, err)
            }
            src = src.extend(simd_src)
        }
        let mutable seen = ({string: boolean})::with_capacity(a.ops.length())
        for m in rx_op.find_all_submatch(src, -1) {
            seen[m[1] as string] = true
        }
        for op in a.ops {
            if not seen[op.name] {
                log::fatalf("Op%s%s has no code generation in %s", a.name_field, op.name, a.genfile)
            }
        }
    }
}

// Arch.name returns the name of the architecture for use in Op* and Block* enumerations.
export function (a: Arch).name() -> string {
    let mutable s = a.name_field
    if s == "generic" {
        s = ""
    }
    return s
}

// count_regs returns the number of set bits in the register mask.
function count_regs(r: RegMask) -> integer {
    return bits::ones_count64(r.v1) + bits::ones_count64(r.v2)
}

// for sorting a pair of integers by key
struct IntPair {
    key: integer,
    val: integer,
}

type ByKey = [IntPair]

export function (a: ByKey).len() -> integer {
    return a.length()
}

export function (mutable a: ByKey).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: ByKey).less(i: integer, j: integer) -> boolean {
    return a[i].key < a[j].key
}
