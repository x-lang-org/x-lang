// Inferno utils/6l/obj.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/obj.c
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/link/internal/ld/main.go
module ld

import bufio
import cmd.internal.goobj
import cmd.internal.objabi
import cmd.internal.quoted
import cmd.internal.sys
import cmd.internal.telemetry.counter
import cmd.link.internal.benchmark
import flag
import internal.buildcfg
import log
import os
import runtime
import runtime.pprof
import strconv
import strings

let mutable pkglistfornote: [byte]

let mutable windowsgui: boolean

let mutable own_tmp_dir: boolean

function init() {
    flag::var(&flag_extld, "extld", "use `linker` when linking in external mode")
    flag::var(&flag_extldflags, "extldflags", "pass `flags` to external linker")
    flag::var(&mac_os, "macos", "mac OS version to write in build info (only used in internal linking)")
    flag::var(&mac_sdk, "macsdk", "mac SDK version to write in build info (only used in internal linking)")
    flag::var(&rpath, "r", "set the ELF dynamic linker search `path` to dir1:dir2:...")
    flag::var(&flag_w_inner, "w", "disable DWARF generation")
}

let flag_buildid = flag::string_val("buildid", "", "record `id` as Go toolchain build id")

let flag_bind_now = flag::bool_val("bindnow", false, "mark a dynamically linked ELF object for immediate function binding")

let mutable flag_outfile = flag::string_val("o", "", "write output to `file`")

let flag_plugin_path = flag::string_val("pluginpath", "", "full path name for plugin")

let flag_fipso = flag::string_val("fipso", "", "write fips module to `file`")

let flag_install_suffix = flag::string_val("installsuffix", "", "set package directory `suffix`")

let flag_dump_dep = flag::bool_val("dumpdep", false, "dump symbol dependency graph")

let flag_race = flag::bool_val("race", false, "enable race detector")

let flag_msan = flag::bool_val("msan", false, "enable MSan interface")

let flag_asan = flag::bool_val("asan", false, "enable ASan interface")

let mutable flag_aslr = flag::bool_val("aslr", true, "enable ASLR for buildmode=c-shared on windows")

let flag_field_track = flag::string_val("k", "", "set field tracking `symbol`")

let mutable flag_lib_gcc = flag::string_val("libgcc", "", "compiler support lib for internal linking; use \"none\" to disable")

let mutable flag_tmpdir = flag::string_val("tmpdir", "", "use `directory` for temporary files")

let mutable flag_extld: quoted::Flag

let mutable flag_extldflags: quoted::Flag

let mutable flag_extar = flag::string_val("extar", "", "archive program for buildmode=c-archive")

let flag_capture_host_objs = flag::string_val("capturehostobjs", "", "capture host object files loaded during internal linking to specified dir")

let flag_a = flag::bool_val("a", false, "no-op (deprecated)")

export let flag_c = flag::bool_val("c", false, "dump call graph")

export let mutable flag_d = flag::bool_val("d", false, "disable dynamic executable")

let flag_f = flag::bool_val("f", false, "ignore version mismatch")

let flag_g = flag::bool_val("g", false, "disable go package data checks")

let flag_h = flag::bool_val("h", false, "halt on error")

let flag_n = flag::bool_val("n", false, "no-op (deprecated)")

export let mutable flag_s = flag::bool_val("s", false, "disable symbol table")

let mutable flag8: boolean

let mutable flag_host_buildid = flag::string_val("B", "", "set ELF NT_GNU_BUILD_ID `note` or Mach-O UUID; use \"gobuildid\" to generate it from the Go build ID; \"none\" to disable")

let flag_interpreter = flag::string_val("I", "", "use `linker` as ELF dynamic linker")

let flag_check_linkname = flag::bool_val("checklinkname", true, "check linkname symbol references")

export let flag_debug_tramp = flag::int_val("debugtramp", 0, "debug trampolines")

export let flag_debug_text_size = flag::int_val("debugtextsize", 0, "debug text section max size")

let flag_debug_nosplit = flag::bool_val("debugnosplit", false, "dump nosplit call graph")

export let flag_strict_dups = flag::int_val("strictdups", 0, "sanity check duplicate symbol contents during object file reading (1=warn 2=err).")

export let mutable flag_round = flag::int64_val("R", -1, "set address rounding `quantum`")

export let mutable flag_text_addr = flag::int64_val("T", -1, "set the start address of text symbols")

export let flag_data_addr = flag::int64_val("D", -1, "set the start address of data symbols")

export let flag_func_align = flag::int_val("funcalign", 0, "set function align to `N` bytes")

let mutable flag_entry_symbol = flag::string_val("E", "", "set `entry` symbol name")

let flag_prune_weak_map = flag::bool_val("pruneweakmap", true, "prune weak mapinit refs")

let flag_rand_layout = flag::int64_val("randlayout", 0, "randomize function layout")

let flag_all_errors = flag::bool_val("e", false, "no limit on number of errors reported")

let cpuprofile = flag::string_val("cpuprofile", "", "write cpu profile to `file`")

let memprofile = flag::string_val("memprofile", "", "write memory profile to `file`")

let memprofilerate = flag::int64_val("memprofilerate", 0, "set runtime.MemProfileRate to `rate`")

let benchmark_flag = flag::string_val("benchmark", "", "set to 'mem' or 'cpu' to enable phase benchmarking")

let benchmark_file_flag = flag::string_val("benchmarkprofile", "", "emit phase profiles to `base`_phase.{cpu,mem}prof")

let mutable flag_w_inner: TernaryFlag

export let mutable flag_w = &boolean::zero()

// TernaryFlag is like a boolean flag, but has a default value that is
// neither true nor false, allowing it to be set from context (e.g. from another
// flag).
// *ternaryFlag implements flag.Value.
type TernaryFlag = integer

const TERNARY_FLAG_UNSET: TernaryFlag = 0

const TERNARY_FLAG_FALSE: TernaryFlag = 1

const TERNARY_FLAG_TRUE: TernaryFlag = 2

export function (mutable t: &TernaryFlag).set(s: string) -> Error {
    let (v, err) = strconv::parse_bool(s)
    if err != nil {
        return err
    }
    if v {
        *t = TERNARY_FLAG_TRUE
    } else {
        *t = TERNARY_FLAG_FALSE
    }
    return nil
}

export function (t: &TernaryFlag).string() -> string {
    when *t is {
        TERNARY_FLAG_FALSE => {
            return "false"
        }
        TERNARY_FLAG_TRUE => {
            return "true"
        }
    }
    return "unset"
}

export function (t: &TernaryFlag).is_bool_flag() -> boolean {
    return true
}

// main is the main entry point for the linker code.
export function main(arch: &sys::Arch, the_arch: Arch) {
    log::set_prefix("link: ")
    log::set_flags(0)
    counter::open()
    counter::inc("link/invocations")
    thearch = the_arch
    let mutable ctxt = linknew(arch)
    ctxt.bso = bufio::new_writer(os::stdout)
    for arg in os::args {
        if arg == "-crash_for_testing" {
            os::exit(2)
        }
    }
    if buildcfg::goroot == "" {
    } else {
        addstrdata1(ctxt, "runtime.defaultGOROOT=" + buildcfg::goroot)
    }
    let mutable build_version = buildcfg::version
    {
        let goexperiment = buildcfg::experiment.string()
        if goexperiment != "" {
            let mutable sep = " "
            if not strings::contains(build_version, "-") {
                sep = "-"
            }
            build_version += sep + "X:" + goexperiment
        }
    }
    addstrdata1(ctxt, "runtime.buildVersion=" + build_version)
    if ctxt.target.arch.family == sys::AMD64 and buildcfg::goos == "plan9" {
        flag::bool_var(&flag8, "8", false, "use 64-bit addresses in symbol table")
    }
    let flag_head_type = flag::string_val("H", "", "set header `type`")
    flag::bool_var(&ctxt.target.link_shared, "linkshared", false, "link against installed Go shared libraries")
    flag::var(&ctxt.target.link_mode, "linkmode", "set link `mode`")
    flag::var(&ctxt.target.build_mode, "buildmode", "set build `mode`")
    flag::bool_var(&ctxt.compress_dwarf, "compressdwarf", true, "compress DWARF if possible")
    objabi::flagfn1("L", "add specified `directory` to library path", function(a: string) {
        lflag(ctxt, a)
    })
    objabi::add_version_flag()
    objabi::flagfn1("X", "add string value `definition` of the form importpath.name=value", function(s: string) {
        addstrdata1(ctxt, s)
    })
    objabi::flagcount("v", "print link trace", &ctxt.debugvlog)
    objabi::flagfn1("importcfg", "read import configuration from `file`", ctxt.read_import_cfg)
    objabi::flagparse(usage)
    counter::count_flags("link/flag:", *flag::command_line)
    if ctxt.debugvlog > 0 {
        defer function() {
            ctxt.loader.dump()
        }()
    }
    if ctxt.debugvlog > 1 {
        at_exit(function() {
            if nerrors > 0 {
                ctxt.loader.dump()
            }
        })
    }
    when *flag_head_type is {
        "" => {
        }
        "windowsgui" => {
            ctxt.target.head_type = objabi::HWINDOWS
            windowsgui = true
        }
        _ => {
            {
                let err = ctxt.target.head_type.set(*flag_head_type)
                if err != nil {
                    errorf("%v", err)
                    usage()
                }
            }
        }
    }
    if ctxt.target.head_type == objabi::HUNKNOWN {
        ctxt.target.head_type.set(buildcfg::goos)
    }
    if not (*flag_aslr) and ctxt.target.build_mode != BUILD_MODE_C_SHARED {
        errorf("-aslr=false is only allowed for -buildmode=c-shared")
        usage()
    }
    if *flag_d and ctxt.target.uses_libc() {
        exitf("dynamic linking required on %s; -d flag cannot be used", buildcfg::goos)
    }
    let is_power_of_two = function(n: int64) -> boolean {
        return n > 0 and n & (n - 1) == 0
    }
    if *flag_round != -1 and (*flag_round < 4096 or not is_power_of_two(*flag_round)) {
        exitf("invalid -R value 0x%x", *flag_round)
    }
    if *flag_func_align != 0 and not is_power_of_two((*flag_func_align) as int64) {
        exitf("invalid -funcalign value %d", *flag_func_align)
    }
    check_strict_dups = *flag_strict_dups
    when flag_w_inner is {
        TERNARY_FLAG_FALSE => {
            *flag_w = false
        }
        TERNARY_FLAG_TRUE => {
            *flag_w = true
        }
        TERNARY_FLAG_UNSET => {
            *flag_w = *flag_s
            if ctxt.target.is_darwin() and ctxt.target.build_mode == BUILD_MODE_C_SHARED {
                *flag_w = true
            }
        }
    }
    if not buildcfg::experiment.flags.regabi_wrappers {
        abi_internal_ver = 0
    }
    start_profile()
    if ctxt.target.build_mode == BUILD_MODE_UNSET {
        ctxt.target.build_mode.set("exe")
    }
    if ctxt.target.build_mode != BUILD_MODE_SHARED and flag::n_arg() != 1 {
        usage()
    }
    if *flag_outfile == "" {
        *flag_outfile = "a.out"
        if ctxt.target.head_type == objabi::HWINDOWS {
            *flag_outfile += ".exe"
        }
    }
    interpreter = *flag_interpreter
    if *flag_host_buildid == "" and *flag_buildid != "" {
        *flag_host_buildid = "gobuildid"
    }
    addbuildinfo(ctxt)
    let mutable bench: &benchmark::Metrics = nil
    if (*benchmark_flag).length() != 0 {
        if *benchmark_flag == "mem" {
            bench = benchmark::new(benchmark::GC, *benchmark_file_flag)
        } else if *benchmark_flag == "cpu" {
            bench = benchmark::new(benchmark::NO_GC, *benchmark_file_flag)
        } else {
            errorf("unknown benchmark flag: %q", *benchmark_flag)
            usage()
        }
    }
    bench.start("libinit")
    libinit(ctxt)
    bench.start("computeTLSOffset")
    ctxt.compute_tls_offset()
    bench.start("Archinit")
    thearch.archinit(ctxt)
    if *flag_data_addr != -1 and *flag_data_addr % *flag_round != 0 {
        exitf("invalid -D value 0x%x: not aligned to rounding quantum 0x%x", *flag_data_addr, *flag_round)
    }
    if ctxt.target.link_shared and not ctxt.target.is_elf {
        exitf("-linkshared can only be used on elf systems")
    }
    if ctxt.debugvlog != 0 {
        let on_off = function(b: boolean) -> string {
            if b {
                return "on"
            }
            return "off"
        }
        ctxt.logf("build mode: %s, symbol table: %s, DWARF: %s\n", ctxt.target.build_mode, on_off(not (*flag_s)), on_off(dwarf_enabled(ctxt)))
        ctxt.logf("HEADER = -H%d -T0x%x -R0x%x\n", ctxt.target.head_type, (*flag_text_addr) as uint64, (*flag_round) as uint32)
    }
    let zerofp = goobj::FingerprintType::zero()
    when ctxt.target.build_mode is {
        BUILD_MODE_SHARED => {
            {
                let mutable i = 0
                while i < flag::n_arg() {
                    let arg = flag::arg(i)
                    let parts = strings::split_n(arg, "=", 2)
                    let mutable pkgpath: string = ""
                    let mutable file: string = ""
                    if parts.length() == 1 {
                        (pkgpath, file) = ("main", arg)
                    } else {
                        (pkgpath, file) = (parts[0], parts[1])
                    }
                    pkglistfornote = pkglistfornote.extend(pkgpath)
                    pkglistfornote = pkglistfornote.appending('\n')
                    addlibpath(ctxt, "command line", "command line", file, pkgpath, "", zerofp)
                    i += 1
                }
            }
        }
        BUILD_MODE_PLUGIN => {
            addlibpath(ctxt, "command line", "command line", flag::arg(0), *flag_plugin_path, "", zerofp)
        }
        _ => {
            addlibpath(ctxt, "command line", "command line", flag::arg(0), "main", "", zerofp)
        }
    }
    bench.start("loadlib")
    ctxt.loadlib()
    bench.start("inittasks")
    ctxt.inittasks()
    bench.start("deadcode")
    deadcode(ctxt)
    bench.start("linksetup")
    ctxt.linksetup()
    bench.start("dostrdata")
    ctxt.dostrdata()
    if buildcfg::experiment.flags.field_track {
        bench.start("fieldtrack")
        fieldtrack(ctxt.target.arch, ctxt.loader)
    }
    bench.start("dwarfGenerateDebugInfo")
    dwarf_generate_debug_info(ctxt)
    bench.start("callgraph")
    ctxt.callgraph()
    bench.start("doStackCheck")
    ctxt.do_stack_check()
    bench.start("mangleTypeSym")
    ctxt.mangle_type_sym()
    if ctxt.target.is_elf {
        bench.start("doelf")
        ctxt.doelf()
    }
    if ctxt.target.is_darwin() {
        bench.start("domacho")
        ctxt.domacho()
    }
    if ctxt.target.is_windows() {
        bench.start("dope")
        ctxt.dope()
        bench.start("windynrelocsyms")
        ctxt.windynrelocsyms()
    }
    if ctxt.target.is_aix() {
        bench.start("doxcoff")
        ctxt.doxcoff()
    }
    bench.start("textbuildid")
    ctxt.textbuildid()
    bench.start("addexport")
    ctxt.set_arch_syms()
    ctxt.addexport()
    bench.start("Gentext")
    thearch.gentext(ctxt, ctxt.loader)
    bench.start("textaddress")
    ctxt.textaddress()
    bench.start("buildinfo")
    ctxt.buildinfo()
    bench.start("pclntab")
    let containers = ctxt.find_container_syms()
    let pcln_state = ctxt.pclntab(containers)
    bench.start("findfunctab")
    ctxt.findfunctab(pcln_state, containers)
    bench.start("dwarfGenerateDebugSyms")
    dwarf_generate_debug_syms(ctxt)
    bench.start("symtab")
    let sym_group_type = ctxt.symtab(pcln_state)
    bench.start("dodata")
    ctxt.dodata(sym_group_type)
    bench.start("address")
    let order = ctxt.address()
    bench.start("dwarfcompress")
    dwarfcompress(ctxt)
    bench.start("layout")
    let filesize = ctxt.layout(order)
    if ctxt.target.arch.family != sys::WASM {
        {
            let err = ctxt.out.mmap(filesize)
            if err != nil {
                exitf("mapping output file failed: %v", err)
            }
        }
    }
    bench.start("Asmb")
    asmb(ctxt)
    exit_if_errors()
    bench.start("GenSymsLate")
    if thearch.gen_syms_late != nil {
        thearch.gen_syms_late(ctxt, ctxt.loader)
    }
    asmbfips(ctxt, *flag_fipso)
    bench.start("Asmb2")
    asmb2(ctxt)
    bench.start("Munmap")
    ctxt.out.close()
    bench.start("hostlink")
    ctxt.hostlink()
    if ctxt.debugvlog != 0 {
        ctxt.logf("%s", ctxt.loader.stat())
        ctxt.logf("%d liveness data\n", liveness)
    }
    bench.start("Flush")
    ctxt.bso.flush()
    bench.start("archive")
    ctxt.archive()
    bench.report(os::stdout)
    errorexit()
}

export struct Rpath {
    set_field: boolean,
    val: string,
}

export function (mutable r: &Rpath).set(val: string) -> Error {
    r.set_field = true
    r.val = val
    return nil
}

export function (r: &Rpath).string() -> string {
    return r.val
}

function start_profile() {
    if *cpuprofile != "" {
        let (mutable f, mutable err) = os::create(*cpuprofile)
        if err != nil {
            log::fatalf("%v", err)
        }
        {
            let err = pprof::start_cpu_profile(f)
            if err != nil {
                log::fatalf("%v", err)
            }
        }
        at_exit(function() {
            pprof::stop_cpu_profile()
            {
                err = f.close()
                if err != nil {
                    log::fatalf("error closing cpu profile: %v", err)
                }
            }
        })
    }
    if *memprofile != "" {
        if *memprofilerate != 0 {
            runtime::mem_profile_rate = (*memprofilerate) as integer
        }
        let (mutable f, err) = os::create(*memprofile)
        if err != nil {
            log::fatalf("%v", err)
        }
        at_exit(function() {
            runtime::gc()
            // compilebench parses the memory profile to extract memstats,
            // which are only written in the legacy pprof format.
            // See golang.org/issue/18641 and runtime/pprof/pprof.go:writeHeap.
            const WRITE_LEGACY_FORMAT = 1
            {
                let err = pprof::lookup("heap").write_to(f, WRITE_LEGACY_FORMAT)
                if err != nil {
                    log::fatalf("%v", err)
                }
            }
            {
                let err = f.close()
                if err != nil {
                    log::fatalf("could not close %v: %v", *memprofile, err)
                }
            }
        })
    }
}
