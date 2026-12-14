// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/main.go
module main

import bufio
import flag
import fmt
import internal.buildcfg
import log
import os
import cmd.asm.internal.arch
import cmd.asm.internal.asm
import cmd.asm.internal.flags
import cmd.asm.internal.lex
import cmd.internal.bio
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.telemetry.counter

function main() {
    log::set_flags(0)
    log::set_prefix("asm: ")
    counter::open()
    buildcfg::check()
    let goarch = buildcfg::goarch
    flags::parse()
    counter::inc("asm/invocations")
    counter::count_flags("asm/flag:", *flag::command_line)
    let architecture = arch::set(goarch, *flags::shared or *flags::dynlink)
    if architecture == nil {
        log::fatalf("unrecognized architecture %s", goarch)
    }
    let mutable ctxt = obj::linknew(architecture.link_arch)
    ctxt.compress_instructions = flags::debug_flags.compress_instructions != 0
    ctxt.debugasm = flags::print_out
    ctxt.debugvlog = flags::debug_v
    ctxt.flag_dynlink = *flags::dynlink
    ctxt.flag_linkshared = *flags::linkshared
    ctxt.flag_shared = *flags::shared or *flags::dynlink
    ctxt.flag_maymorestack = flags::debug_flags.may_more_stack
    ctxt.debugpcln = flags::debug_flags.pc_tab
    ctxt.is_asm = true
    ctxt.pkgpath = *flags::importpath
    ctxt.std = *flags::std
    ctxt.dw_text_count = objabi::dummy_dwarf_function_count_for_assembler()
    when *flags::spectre is {
        "" => {
        }
        "index" => {
        }
        "all" | "ret" => {
            ctxt.retpoline = true
        }
        _ => {
            log::printf("unknown setting -spectre=%s", *flags::spectre)
            os::exit(2)
        }
    }
    ctxt.bso = bufio::new_writer(os::stdout)
    defer ctxt.bso.flush()
    architecture.link_arch.init(ctxt)
    let (mutable buf, err) = bio::create(*flags::output_file)
    if err != nil {
        log::fatal(err)
    }
    defer buf.close()
    if not (*flags::sym_ab_is) {
        buf.writer.write_string(objabi::header_string())
        fmt::fprintf(buf, "!\n")
    }
    if objabi::lookup_pkg_special(ctxt.pkgpath).allow_asm_abi {
        for exp in buildcfg::experiment.enabled() {
            flags::d = flags::d.appending("GOEXPERIMENT_" + exp)
        }
    }
    let mutable ok: boolean = false
    let mutable diag: boolean = false
    let mutable failed_file: string = ""
    for f in flag::args() {
        let lexer = lex::new_lexer(f)
        let mutable parser = asm::new_parser(ctxt, architecture, lexer)
        ctxt.diag_func = function(format: string, args: [any]...) {
            diag = true
            log::printf(format, args...)
        }
        if *flags::sym_ab_is {
            ok = parser.parse_sym_ab_is(buf)
        } else {
            let mutable p_list = &obj::Plist {}
            (p_list.firstpc, ok) = parser.parse()
            if ok {
                obj::flushplist(ctxt, p_list, nil)
            }
        }
        if not ok {
            failed_file = f
            break
        }
    }
    if ok and not (*flags::sym_ab_is) {
        ctxt.number_syms()
        obj::write_obj_file(ctxt, buf)
    }
    if not ok or diag {
        if failed_file != "" {
            log::printf("assembly of %s failed", failed_file)
        } else {
            log::print("assembly failed")
        }
        buf.close()
        os::remove(*flags::output_file)
        os::exit(1)
    }
}
