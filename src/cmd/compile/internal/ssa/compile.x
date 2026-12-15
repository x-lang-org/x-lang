// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/ssa/compile.x
module ssa

import cmd.internal.src
import fmt
import hash.crc32
import internal.buildcfg
import io
import log
import math.rand
import os
import path.filepath
import regexp
import runtime
import sort
import strings
import time
import unsafe as _

//x:linkname compile cmd/compile/internal/ssa.Compile
// compile is the main entry point for this package.
// Compile modifies f so that on return:
// - all Values in f map to 0 or 1 assembly instructions of the target architecture
// - the order of f.Blocks is the order to emit the Blocks
// - the order of b.Values is the order to emit the Values in each Block
// - f has a non-nil regAlloc field
export function compile(mutable f: &Func) {
    if f.log() {
        f.logf("compiling %s\n", f.name)
    }
    let mutable rnd: &rand::Rand = nil
    if check_enabled {
        let seed = (crc32::checksum_ieee(f.name as [byte]) as int64) ^ (check_rand_seed as int64)
        rnd = rand::new(rand::new_source(seed))
    }
    let mutable phase_name = "init"
    defer function() {
        if phase_name != "" {
            let err = recover()
            let mutable stack = ([byte])::with_length(16384)
            let n = runtime::stack(stack, false)
            stack = stack[..<n]
            if f.html_writer != nil {
                f.html_writer.flush_phases()
            }
            f.fatalf("panic during %s while compiling %s:\n\n%v\n\n%s\n", phase_name, f.name, err, stack)
        }
    }()
    if f.log() {
        print_func(f)
    }
    f.html_writer.write_phase("start", "start")
    if build_dump[f.name] {
        f.dump_file("build")
    }
    if check_enabled {
        check_func_inner(f)
    }
    const LOG_MEM_STATS = false
    for p in passes {
        if (not f.config.optimize and not p.required) or p.disabled {
            continue
        }
        f.pass = &p
        phase_name = p.name
        if f.log() {
            f.logf("  pass %s begin\n", p.name)
        }
        let mutable m_start = runtime::MemStats {}
        if LOG_MEM_STATS or p.mem {
            runtime::read_mem_stats(&m_start)
        }
        if check_enabled and not f.scheduled {
            for b in f.blocks {
                {
                    let mutable i = 0
                    while i < b.values.length() - 1 {
                        let j = i + rnd.intn(b.values.length() - i)
                        (b.values[i], b.values[j]) = (b.values[j], b.values[i])
                        i += 1
                    }
                }
            }
        }
        let t_start = time::now()
        p.fn(f)
        let t_end = time::now()
        if f.log() or f.html_writer != nil {
            let time = t_end.sub(t_start).nanoseconds()
            let mutable stats: string = ""
            if LOG_MEM_STATS {
                let mutable m_end = runtime::MemStats {}
                runtime::read_mem_stats(&m_end)
                let n_bytes = m_end.total_alloc - m_start.total_alloc
                let n_allocs = m_end.mallocs - m_start.mallocs
                stats = fmt::sprintf("[%d ns %d allocs %d bytes]", time, n_allocs, n_bytes)
            } else {
                stats = fmt::sprintf("[%d ns]", time)
            }
            if f.log() {
                f.logf("  pass %s end %s\n", p.name, stats)
                print_func(f)
            }
            f.html_writer.write_phase(phase_name, fmt::sprintf("%s <span class=\"stats\">%s</span>", phase_name, stats))
        }
        if p.time or p.mem {
            let time = t_end.sub(t_start).nanoseconds()
            if p.time {
                f.log_stat("TIME(ns)", time)
            }
            if p.mem {
                let mutable m_end = runtime::MemStats {}
                runtime::read_mem_stats(&m_end)
                let n_bytes = m_end.total_alloc - m_start.total_alloc
                let n_allocs = m_end.mallocs - m_start.mallocs
                f.log_stat("TIME(ns):BYTES:ALLOCS", time, n_bytes, n_allocs)
            }
        }
        if p.dump != nil and p.dump[f.name] {
            f.dump_file(phase_name)
        }
        if check_enabled {
            check_func_inner(f)
        }
    }
    if f.html_writer != nil {
        f.html_writer.flush_phases()
    }
    if f.rule_matches != nil {
        let mutable keys: [string] = nil
        for key in f.rule_matches.keys() {
            keys = keys.appending(key)
        }
        sort::strings(keys)
        let mutable buf = &strings::Builder {}
        fmt::fprintf(buf, "%s: ", f.name)
        for key in keys {
            fmt::fprintf(buf, "%s=%d ", key, f.rule_matches[key])
        }
        fmt::fprint(buf, "\n")
        fmt::print(buf.string())
    }
    phase_name = ""
}

// Func.dump_file_for_phase creates a file from the function name and phase name,
// warning and returning nil if this is not possible.
export function (mutable f: &Func).dump_file_for_phase(phase_name: string) -> io::WriteCloser {
    f.dump_file_seq += 1
    let mutable fname = fmt::sprintf("%s_%02d__%s.dump", f.name, f.dump_file_seq as integer, phase_name)
    fname = strings::replace_all(fname, " ", "_")
    fname = strings::replace_all(fname, "/", "_")
    fname = strings::replace_all(fname, ":", "_")
    {
        let ssa_dir = os::getenv("GOSSADIR")
        if ssa_dir != "" {
            fname = filepath::join(ssa_dir, fname)
        }
    }
    let (fi, err) = os::create(fname)
    if err != nil {
        f.warnl(src::no_x_pos, "Unable to create after-phase dump file %s", fname)
        return nil
    }
    return fi
}

// Func.dump_file creates a file from the phase name and function name
// Dumping is done to files to avoid buffering huge strings before
// output.
function (mutable f: &Func).dump_file(phase_name: string) {
    let fi = f.dump_file_for_phase(phase_name)
    if fi != nil {
        let p = StringFuncPrinter { w: fi }
        fprint_func(p, f)
        fi.close()
    }
}

struct Pass {
    name: string,
    fn: (&Func) -> unit,
    required: boolean,
    disabled: boolean,
    time: boolean,
    mem: boolean,
    stats: integer,
    debug: integer,
    test: integer,
    dump: {string: boolean},
}

function (mutable p: &Pass).add_dump(s: string) {
    if p.dump == nil {
        p.dump = ({string: boolean})::new()
    }
    p.dump[s] = true
}

export function (p: &Pass).string() -> string {
    if p == nil {
        return "nil pass"
    }
    return p.name
}

//x:linkname check_enabled cmd/compile/internal/ssa.checkEnabled
let mutable check_enabled = false

//x:linkname check_rand_seed cmd/compile/internal/ssa.checkRandSeed
let mutable check_rand_seed = 0

//x:linkname intrinsics_debug cmd/compile/internal/ssa.IntrinsicsDebug
// Debug output
export let mutable intrinsics_debug: integer

//x:linkname intrinsics_disable cmd/compile/internal/ssa.IntrinsicsDisable
export let mutable intrinsics_disable: boolean

//x:linkname build_debug cmd/compile/internal/ssa.BuildDebug
export let mutable build_debug: integer

//x:linkname build_test cmd/compile/internal/ssa.BuildTest
export let mutable build_test: integer

//x:linkname build_stats cmd/compile/internal/ssa.BuildStats
export let mutable build_stats: integer

//x:linkname build_dump cmd/compile/internal/ssa.BuildDump
export let mutable build_dump: {string: boolean} = ({string: boolean})::new()

//x:linkname genssa_dump cmd/compile/internal/ssa.GenssaDump
export let mutable genssa_dump: {string: boolean} = ({string: boolean})::new()

//x:linkname phase_option cmd/compile/internal/ssa.PhaseOption
// phase_option sets the specified flag in the specified ssa phase,
// returning empty string if this was successful or a string explaining
// the error if it was not.
// A version of the phase name with "_" replaced by " " is also checked for a match.
// If the phase name begins a '~' then the rest of the underscores-replaced-with-blanks
// version is used as a regular expression to match the phase name(s).
// Special cases that have turned out to be useful:
// - ssa/check/on enables checking after each phase
// - ssa/all/time enables time reporting for all phases
// See gc/lex.go for dissection of the option string.
// Example uses:
// GO_GCFLAGS=-d=ssa/generic_cse/time,ssa/generic_cse/stats,ssa/generic_cse/debug=3 ./make.bash
// BOOT_GO_GCFLAGS=-d='ssa/~^.*scc$/off' GO_GCFLAGS='-d=ssa/~^.*scc$/off' ./make.bash
export function phase_option(phase: string, flag: string, val: integer, val_string: string) -> string {
    when phase is {
        "" | "help" => {
            let mutable lastcr = 0
            let mutable phasenames = "    check, all, build, intrinsics, genssa"
            for p in passes {
                let pn = strings::replace_all(p.name, " ", "_")
                if pn.length() + phasenames.length() - lastcr > 70 {
                    phasenames += "\n    "
                    lastcr = phasenames.length()
                    phasenames += pn
                } else {
                    phasenames += ", " + pn
                }
            }
            return "PhaseOptions usage:\n\n    go tool compile -d=ssa/<phase>/<flag>[=<value>|<function_name>]\n\nwhere:\n\n- <phase> is one of:\n" + phasenames + "\n\n- <flag> is one of:\n    on, off, debug, mem, time, test, stats, dump, seed\n\n- <value> defaults to 1\n\n- <function_name> is required for the \"dump\" flag, and specifies the\n  name of function to dump after <phase>\n\nPhase \"all\" supports flags \"time\", \"mem\", and \"dump\".\nPhase \"intrinsics\" supports flags \"on\", \"off\", and \"debug\".\nPhase \"genssa\" (assembly generation) supports the flag \"dump\".\n\nIf the \"dump\" flag is specified, the output is written on a file named\n<phase>__<function_name>_<seq>.dump; otherwise it is directed to stdout.\n\nExamples:\n\n    -d=ssa/check/on\nenables checking after each phase\n\n\t-d=ssa/check/seed=1234\nenables checking after each phase, using 1234 to seed the PRNG\nused for value order randomization\n\n    -d=ssa/all/time\nenables time reporting for all phases\n\n    -d=ssa/prove/debug=2\nsets debugging level to 2 in the prove pass\n\nBe aware that when \"/debug=X\" is applied to a pass, some passes\nwill emit debug output for all functions, and other passes will\nonly emit debug output for functions that match the current\nGOSSAFUNC value.\n\nMultiple flags can be passed at once, by separating them with\ncommas. For example:\n\n    -d=ssa/check/on,ssa/all/time\n"
        }
    }
    if phase == "check" {
        when flag is {
            "on" => {
                check_enabled = val != 0
                debug_poset = check_enabled
                return ""
            }
            "off" => {
                check_enabled = val == 0
                debug_poset = check_enabled
                return ""
            }
            "seed" => {
                check_enabled = true
                check_rand_seed = val
                debug_poset = check_enabled
                return ""
            }
        }
    }
    let mutable alltime = false
    let mutable allmem = false
    let mutable alldump = false
    if phase == "all" {
        when flag is {
            "time" => {
                alltime = val != 0
            }
            "mem" => {
                allmem = val != 0
            }
            "dump" => {
                alldump = val != 0
                if alldump {
                    build_dump[val_string] = true
                    genssa_dump[val_string] = true
                }
            }
            _ => {
                return fmt::sprintf("Did not find a flag matching %s in -d=ssa/%s debug option (expected ssa/all/{time,mem,dump=function_name})", flag, phase)
            }
        }
    }
    if phase == "intrinsics" {
        when flag is {
            "on" => {
                intrinsics_disable = val == 0
            }
            "off" => {
                intrinsics_disable = val != 0
            }
            "debug" => {
                intrinsics_debug = val
            }
            _ => {
                return fmt::sprintf("Did not find a flag matching %s in -d=ssa/%s debug option (expected ssa/intrinsics/{on,off,debug})", flag, phase)
            }
        }
        return ""
    }
    if phase == "build" {
        when flag is {
            "debug" => {
                build_debug = val
            }
            "test" => {
                build_test = val
            }
            "stats" => {
                build_stats = val
            }
            "dump" => {
                build_dump[val_string] = true
            }
            _ => {
                return fmt::sprintf("Did not find a flag matching %s in -d=ssa/%s debug option (expected ssa/build/{debug,test,stats,dump=function_name})", flag, phase)
            }
        }
        return ""
    }
    if phase == "genssa" {
        when flag is {
            "dump" => {
                genssa_dump[val_string] = true
            }
            _ => {
                return fmt::sprintf("Did not find a flag matching %s in -d=ssa/%s debug option (expected ssa/genssa/dump=function_name)", flag, phase)
            }
        }
        return ""
    }
    let underphase = strings::replace_all(phase, "_", " ")
    let mutable re: &regexp::Regexp = nil
    if phase[0] == '~' {
        let (r, ok) = regexp::compile(underphase[1..])
        if ok != nil {
            return fmt::sprintf("Error %s in regexp for phase %s, flag %s", ok.error(), phase, flag)
        }
        re = r
    }
    let mutable matched_one = false
    for (i, p) in passes {
        if phase == "all" {
            p.time = alltime
            p.mem = allmem
            if alldump {
                p.add_dump(val_string)
            }
            passes[i] = p
            matched_one = true
        } else if p.name == phase or p.name == underphase or (re != nil and re.match_string(p.name)) {
            when flag is {
                "on" => {
                    p.disabled = val == 0
                }
                "off" => {
                    p.disabled = val != 0
                }
                "time" => {
                    p.time = val != 0
                }
                "mem" => {
                    p.mem = val != 0
                }
                "debug" => {
                    p.debug = val
                }
                "stats" => {
                    p.stats = val
                }
                "test" => {
                    p.test = val
                }
                "dump" => {
                    p.add_dump(val_string)
                }
                _ => {
                    return fmt::sprintf("Did not find a flag matching %s in -d=ssa/%s debug option", flag, phase)
                }
            }
            if p.disabled and p.required {
                return fmt::sprintf("Cannot disable required SSA phase %s using -d=ssa/%s debug option", phase, phase)
            }
            passes[i] = p
            matched_one = true
        }
    }
    if matched_one {
        return ""
    }
    return fmt::sprintf("Did not find a phase matching %s in -d=ssa/... debug option", phase)
}

// list of passes for the compiler
let mutable passes = ([Pass; 59]) { Pass { name: "number lines", fn: number_lines, required: true }, Pass { name: "early phielim and copyelim", fn: copyelim_inner }, Pass { name: "early deadcode", fn: deadcode_inner }, Pass { name: "short circuit", fn: shortcircuit }, Pass { name: "decompose user", fn: decompose_user, required: true }, Pass { name: "pre-opt deadcode", fn: deadcode_inner }, Pass { name: "opt", fn: opt_inner, required: true }, Pass { name: "zero arg cse", fn: zcse, required: true }, Pass { name: "opt deadcode", fn: deadcode_inner, required: true }, Pass { name: "generic cse", fn: cse }, Pass { name: "phiopt", fn: phiopt }, Pass { name: "gcse deadcode", fn: deadcode_inner, required: true }, Pass { name: "nilcheckelim", fn: nilcheckelim }, Pass { name: "prove", fn: prove }, Pass { name: "divisible", fn: divisible, required: true }, Pass { name: "divmod", fn: divmod, required: true }, Pass { name: "middle opt", fn: opt_inner, required: true }, Pass { name: "known bits", fn: known_bits }, Pass { name: "early fuse", fn: fuse_early }, Pass { name: "expand calls", fn: expand_calls, required: true }, Pass { name: "decompose builtin", fn: post_expand_calls_decompose, required: true }, Pass { name: "softfloat", fn: softfloat, required: true }, Pass { name: "branchelim", fn: branchelim }, Pass { name: "late opt", fn: opt_inner, required: true }, Pass { name: "dead auto elim", fn: elim_dead_autos_generic }, Pass { name: "sccp", fn: sccp }, Pass { name: "generic deadcode", fn: deadcode_inner, required: true }, Pass { name: "late fuse", fn: fuse_late }, Pass { name: "check bce", fn: checkbce }, Pass { name: "dse", fn: dse }, Pass { name: "memcombine", fn: memcombine }, Pass { name: "writebarrier", fn: writebarrier, required: true }, Pass { name: "insert resched checks", fn: insert_loop_resched_checks, disabled: not buildcfg::experiment.flags.preemptible_loops }, Pass {
    name: "cpufeatures",
    fn: cpufeatures,
    required: buildcfg::experiment.flags.simd,
    disabled: not buildcfg::experiment.flags.simd,
}, Pass { name: "rewrite tern", fn: rewrite_tern, required: false, disabled: not buildcfg::experiment.flags.simd }, Pass { name: "lower", fn: lower, required: true }, Pass { name: "addressing modes", fn: addressing_modes, required: false }, Pass { name: "late lower", fn: late_lower, required: true }, Pass { name: "pair", fn: pair }, Pass { name: "lowered deadcode for cse", fn: deadcode_inner }, Pass { name: "lowered cse", fn: cse }, Pass { name: "elim unread autos", fn: elim_unread_autos }, Pass { name: "tighten tuple selectors", fn: tighten_tuple_selectors, required: true }, Pass { name: "lowered deadcode", fn: deadcode_inner, required: true }, Pass { name: "checkLower", fn: check_lower, required: true }, Pass { name: "loop invariant", fn: licm }, Pass { name: "late phielim and copyelim", fn: copyelim_inner }, Pass { name: "tighten", fn: tighten, required: true }, Pass { name: "late deadcode", fn: deadcode_inner }, Pass { name: "critical", fn: critical, required: true }, Pass { name: "phi tighten", fn: phi_tighten }, Pass { name: "likelyadjust", fn: likelyadjust }, Pass { name: "layout", fn: layout, required: true }, Pass { name: "schedule", fn: schedule, required: true }, Pass { name: "late nilcheck", fn: nilcheckelim2 }, Pass { name: "flagalloc", fn: flagalloc, required: true }, Pass { name: "regalloc", fn: regalloc, required: true }, Pass { name: "loop rotate", fn: loop_rotate }, Pass { name: "trim", fn: trim } }

// Double-check phase ordering constraints.
// This code is intended to document the ordering requirements
// between different phases. It does not override the passes
// list above.
struct Constraint {
    a: string,
    b: string,
}

//x:linkname pass_order cmd/compile/internal/ssa.passOrder
let pass_order = ([Constraint; 42]) { Constraint { a: "dse", b: "insert resched checks" }, Constraint { a: "insert resched checks", b: "lower" }, Constraint { a: "insert resched checks", b: "tighten" }, Constraint { a: "generic cse", b: "prove" }, Constraint { a: "prove", b: "generic deadcode" }, Constraint { a: "prove", b: "divisible" }, Constraint { a: "divisible", b: "divmod" }, Constraint { a: "divmod", b: "decompose builtin" }, Constraint { a: "generic cse", b: "dse" }, Constraint { a: "generic cse", b: "nilcheckelim" }, Constraint { a: "nilcheckelim", b: "generic deadcode" }, Constraint { a: "nilcheckelim", b: "late fuse" }, Constraint { a: "opt", b: "nilcheckelim" }, Constraint { a: "generic deadcode", b: "tighten" }, Constraint { a: "generic cse", b: "tighten" }, Constraint { a: "generic deadcode", b: "check bce" }, Constraint { a: "expand calls", b: "decompose builtin" }, Constraint { a: "decompose builtin", b: "late opt" }, Constraint { a: "decompose builtin", b: "softfloat" }, Constraint { a: "tighten tuple selectors", b: "schedule" }, Constraint { a: "critical", b: "phi tighten" }, Constraint { a: "critical", b: "layout" }, Constraint { a: "critical", b: "regalloc" }, Constraint { a: "schedule", b: "regalloc" }, Constraint { a: "lower", b: "late lower" }, Constraint { a: "late lower", b: "lowered cse" }, Constraint { a: "lower", b: "checkLower" }, Constraint { a: "lowered deadcode", b: "checkLower" }, Constraint { a: "late lower", b: "checkLower" }, Constraint { a: "schedule", b: "late nilcheck" }, Constraint { a: "schedule", b: "flagalloc" }, Constraint { a: "flagalloc", b: "regalloc" }, Constraint { a: "regalloc", b: "loop rotate" }, Constraint { a: "regalloc", b: "trim" }, Constraint { a: "late fuse", b: "memcombine" }, Constraint { a: "memcombine", b: "lower" }, Constraint { a: "branchelim", b: "late opt" }, Constraint { a: "branchelim", b: "lower" }, Constraint { a: "cpufeatures", b: "lower" }, Constraint { a: "known bits", b: "lower" }, Constraint { a: "known bits", b: "late opt" }, Constraint { a: "prove", b: "known bits" } }

function init() {
    for c in pass_order {
        let a = c.a
        let b = c.b
        let mutable i = -1
        let mutable j = -1
        for (k, p) in passes {
            if p.name == a {
                i = k
            }
            if p.name == b {
                j = k
            }
        }
        if i < 0 {
            log::panicf("pass %s not found", a)
        }
        if j < 0 {
            log::panicf("pass %s not found", b)
        }
        if i >= j {
            log::panicf("passes %s and %s out of order", a, b)
        }
    }
}
