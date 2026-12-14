// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/gc/main.go
module gc

import bufio
import bytes
import cmd.compile.internal.base
import cmd.compile.internal.bloop
import cmd.compile.internal.coverage
import cmd.compile.internal.deadlocals
import cmd.compile.internal.dwarfgen
import cmd.compile.internal.escape
import cmd.compile.internal.inline
import cmd.compile.internal.inline.interleaved
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.loopvar
import cmd.compile.internal.noder
import cmd.compile.internal.pgoir
import cmd.compile.internal.pkginit
import cmd.compile.internal.reflectdata
import cmd.compile.internal.rttype
import cmd.compile.internal.slice
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.staticinit
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.dwarf
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import cmd.internal.telemetry.counter
import flag
import fmt
import internal.buildcfg
import log
import os
import runtime

// handle_panic ensures that we print out an "internal compiler error" for any panic
// or runtime exception during front-end compiler processing (unless there have
// already been some compiler errors). It may also be invoked from the explicit panic in
// hcrash(), in which case, we pass the panic on through.
function handle_panic() {
    ir::close_html_writers()
    noder::close_html_writers()
    {
        let err = recover()
        if err != nil {
            if err == "-h" {
                panic(err)
            }
            base::fatalf("panic: %v", err)
        }
    }
}

// main parses flags and Go source files specified in the command-line
// arguments, type-checks the parsed Go package, compiles functions to machine
// code, and finally writes the compiled package definition to disk.
export function main(arch_init: (&ssagen::ArchInfo) -> unit) {
    base::timer.start("fe", "init")
    counter::open()
    counter::inc("compile/invocations")
    defer handle_panic()
    arch_init(&ssagen::arch)
    base::ctxt = obj::linknew(ssagen::arch.link_arch)
    base::ctxt.diag_func = base::errorf
    base::ctxt.diag_flush = base::flush_errors
    base::ctxt.bso = bufio::new_writer(os::stdout)
    base::ctxt.use_bas_entries = base::ctxt.headtype != objabi::HDARWIN
    base::debug_ssa = ssa::phase_option
    base::parse_flags()
    {
        let flag_gc_start = base::debug.gc_start
        if flag_gc_start > 0 or (os::getenv("GOGC") == "" and os::getenv("GOMEMLIMIT") == "" and base::flag.lower_c != 1) {
            let mutable start_heap_mb = 128 as int64
            if flag_gc_start > 0 {
                start_heap_mb = flag_gc_start as int64
            }
            base::adjust_starting_heap((start_heap_mb as uint64) << 20, 0, 0, 0, base::debug.gc_adjust == 1)
        }
    }
    types::local_pkg = types::new_pkg(base::ctxt.pkgpath, "")
    types::builtin_pkg = types::new_pkg("go.builtin", "")
    types::builtin_pkg.prefix = "go:builtin"
    types::unsafe_pkg = types::new_pkg("unsafe", "unsafe")
    ir::pkgs.runtime = types::new_pkg("go.runtime", "runtime")
    ir::pkgs.runtime.prefix = "runtime"
    ir::pkgs.internal_maps = types::new_pkg("go.internal/runtime/maps", "internal/runtime/maps")
    ir::pkgs.internal_maps.prefix = "internal/runtime/maps"
    ir::pkgs.itab = types::new_pkg("go.itab", "go.itab")
    ir::pkgs.itab.prefix = "go:itab"
    ir::pkgs.go = types::new_pkg("go", "")
    ir::pkgs.coverage = types::new_pkg("go.coverage", "runtime/coverage")
    ir::pkgs.coverage.prefix = "runtime/coverage"
    dwarfgen::record_flags("B", "N", "l", "msan", "race", "asan", "shared", "dynlink", "dwarf", "dwarflocationlists", "dwarfbasentries", "smallframes", "spectre")
    if not base::ENABLE_TRACE and base::flag.lower_t {
        log::fatalf("compiler not built with support for -t")
    }
    if base::flag.lower_l <= 1 {
        base::flag.lower_l = 1 - base::flag.lower_l
    }
    if base::flag.small_frames {
        ir::max_stack_var_size = 64 * 1024
        ir::max_implicit_stack_var_size = 16 * 1024
    }
    if base::flag.dwarf {
        base::ctxt.debug_info = dwarfgen::info
        base::ctxt.gen_abstract_func = dwarfgen::abstract_func
        base::ctxt.dw_fixups = obj::new_dwarf_fixup_table(base::ctxt)
    } else {
        base::flag.gen_dwarf_inl = 0
        base::ctxt.flag_locationlists = false
    }
    if base::ctxt.flag_locationlists and base::ctxt.arch.dwarf_registers.length() == 0 {
        log::fatalf("location lists requested but register mapping not available on %v", base::ctxt.arch.arch.name)
    }
    types::parse_lang_flag()
    let mutable sym_ab_is = ssagen::new_sym_ab_is()
    if base::flag.sym_ab_is != "" {
        sym_ab_is.read_sym_ab_is(base::flag.sym_ab_is)
    }
    if objabi::lookup_pkg_special(base::ctxt.pkgpath).no_instrument {
        base::flag.race = false
        base::flag.m_san = false
        base::flag.a_san = false
    }
    ssagen::arch.link_arch.init(base::ctxt)
    start_profile()
    if base::flag.race or base::flag.m_san or base::flag.a_san {
        base::flag.cfg.instrumenting = true
    }
    if base::flag.dwarf {
        dwarf::enable_logging(base::debug.dwarf_inl != 0)
    }
    if base::debug.soft_float != 0 {
        ssagen::arch.soft_float = true
    }
    if base::flag.json != "" {
        logopt::log_json_option(base::flag.json)
    }
    ir::esc_fmt = escape::fmt
    ir::is_intrinsic_call = ssagen::is_intrinsic_call
    ir::is_intrinsic_sym = ssagen::is_intrinsic_sym
    inline::ssa_dump_inline = ssagen::dump_inline
    ssagen::init_env()
    types::ptr_size = ssagen::arch.link_arch.arch.ptr_size
    types::reg_size = ssagen::arch.link_arch.arch.reg_size
    types::max_width = ssagen::arch.maxwidth
    typecheck::target = &ir::Package {}
    base::autogenerated_pos = make_pos(src::new_file_base("<autogenerated>", "<autogenerated>"), 1, 0)
    typecheck::init_universe()
    typecheck::init_runtime()
    rttype::init()
    ssagen::init_tables()
    noder::load_package(flag::args())
    if base::ctxt.pkgpath == obj::UNLINKABLE_PKG and types::local_pkg.name == "main" {
        base::ctxt.pkgpath = "main"
        types::local_pkg.path = "main"
        types::local_pkg.prefix = "main"
    }
    dwarfgen::record_package_name()
    ssagen::init_config()
    coverage::fixup()
    base::timer.start("fe", "pgo-load-profile")
    let mutable profile: &pgoir::Profile = nil
    if base::flag.pgo_profile != "" {
        let mutable err: Error = nil
        (profile, err) = pgoir::new(base::flag.pgo_profile)
        if err != nil {
            log::fatalf("%s: PGO error: %v", base::flag.pgo_profile, err)
        }
    }
    for fn in typecheck::target.funcs {
        if ir::match_ast_dump(fn, "start") {
            ir::ast_dump(fn, "start, " + ir::func_name(fn))
        }
    }
    bloop::walk(typecheck::target)
    base::timer.start("fe", "devirtualize-and-inline")
    interleaved::devirtualize_and_inline_package(typecheck::target, profile)
    for fn in typecheck::target.funcs {
        if ir::match_ast_dump(fn, "devirtualize-and-inline") {
            ir::ast_dump(fn, "devirtualize-and-inline, " + ir::func_name(fn))
        }
    }
    noder::make_wrappers(typecheck::target)
    let mutable transformed: [loopvar::VarAndLoop] = nil
    for fn in typecheck::target.funcs {
        transformed = transformed.extend(loopvar::for_capture(fn))
    }
    ir::cur_func = nil
    pkginit::make_task()
    sym_ab_is.gen_abi_wrappers()
    deadlocals::funcs(typecheck::target.funcs)
    base::timer.start("fe", "escapes")
    escape::funcs(typecheck::target.funcs)
    slice::funcs(typecheck::target.funcs)
    loopvar::log_transformations(transformed)
    if base::flag.compiling_runtime {
        ssagen::enable_no_write_barrier_rec_check()
    }
    ir::cur_func = nil
    reflectdata::write_basic_types()
    base::timer.start("be", "compilefuncs")
    {
        let mutable next_func = 0
        let mutable next_extern = 0
        loop {
            reflectdata::write_runtime_types()
            if next_extern < typecheck::target.externs.length() {
                {
                    let mutable n = typecheck::target.externs[next_extern]
                    when n.mini_expr.mini_node.op() is {
                        ir::ONAME => {
                            dump_global(n)
                        }
                        ir::OLITERAL => {
                            dump_global_const(n)
                        }
                        ir::OTYPE => {
                            reflectdata::need_runtime_type(n.mini_expr.type())
                        }
                    }
                }
                next_extern += 1
                continue
            }
            if next_func < typecheck::target.funcs.length() {
                enqueue_func(typecheck::target.funcs[next_func], sym_ab_is)
                next_func += 1
                continue
            }
            if compilequeue.length() != 0 {
                compile_functions(profile)
                continue
            }
            if base::ctxt.dw_fixups != nil {
                base::ctxt.dw_fixups.finalize(base::ctxt.pkgpath, base::debug.dwarf_inl != 0)
                base::ctxt.dw_fixups = nil
                base::flag.gen_dwarf_inl = 0
                continue
            }
            break
        }
    }
    base::timer.add_event(typecheck::target.funcs.length() as int64, "funcs")
    if base::flag.compiling_runtime {
        ssagen::no_write_barrier_rec_check()
    }
    if base::debug.wrap_global_map_ctl != 1 {
        staticinit::add_keep_relocations()
    }
    base::timer.start("be", "dumpobj")
    dumpdata()
    base::ctxt.number_syms()
    dumpobj()
    if base::flag.asm_hdr != "" {
        dumpasmhdr()
    }
    ssagen::check_large_stacks()
    typecheck::check_func_stack()
    if compilequeue.length() != 0 {
        base::fatalf("%d uncompiled functions", compilequeue.length())
    }
    logopt::flush_logged_opts(base::ctxt, base::ctxt.pkgpath)
    base::exit_if_errors()
    base::flush_errors()
    base::timer.stop()
    if base::flag.bench != "" {
        {
            let err = writebench(base::flag.bench)
            if err != nil {
                log::fatalf("cannot write benchmark data: %v", err)
            }
        }
    }
}

function writebench(filename: string) -> Error {
    let (mutable f, mutable err) = os::open_file(filename, os::O_WRONLY | os::O_CREATE | os::O_APPEND, 0o666)
    if err != nil {
        return err
    }
    let mutable buf = bytes::Buffer {}
    fmt::fprintln(&buf, "commit:", buildcfg::version)
    fmt::fprintln(&buf, "goos:", runtime::GOOS)
    fmt::fprintln(&buf, "goarch:", runtime::GOARCH)
    base::timer.write(&buf, "BenchmarkCompile:" + base::ctxt.pkgpath + ":")
    let mutable n: integer = 0
    (n, err) = f.write(buf.bytes())
    if err != nil {
        return err
    }
    if n != buf.len() {
        panic("bad writer")
    }
    return f.close()
}

function make_pos(b: &src::PosBase, line: uint, col: uint) -> src::XPos {
    return base::ctxt.pos_table.x_pos(src::make_pos(b, line, col))
}
