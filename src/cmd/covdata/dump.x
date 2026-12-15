// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/covdata/dump.x
module main

import flag
import fmt
import internal.coverage
import internal.coverage.calloc
import internal.coverage.cformat
import internal.coverage.cmerge
import internal.coverage.decodecounter
import internal.coverage.decodemeta
import internal.coverage.pods
import os
import sort
import strings

let mutable textfmtoutflag: &string

let mutable liveflag: &boolean

function make_dump_op(cmd: string) -> CovOperation {
    if cmd == TEXTFMT_MODE or cmd == PERCENT_MODE {
        textfmtoutflag = flag::string_val("o", "", "Output text format to file")
    }
    if cmd == DEBUG_DUMP_MODE {
        liveflag = flag::bool_val("live", false, "Select only live (executed) functions for dump output.")
    }
    let mutable d = &Dstate { cmd: cmd, cm: &cmerge::Merger {} }
    if d.cmd == PERCENT_MODE or d.cmd == FUNC_MODE or d.cmd == PKGLIST_MODE {
        d.cm.set_mode_merge_policy(cmerge::MODE_MERGE_RELAXED)
    }
    if d.cmd == PKGLIST_MODE {
        d.pkgpaths = ({string: struct {}})::new()
    }
    return d
}

// Dstate encapsulates state and provides methods for implementing
// various dump operations. Specifically, dstate implements the
// CovDataVisitor interface, and is designed to be used in
// concert with the CovDataReader utility, which abstracts away most
// of the grubby details of reading coverage data files.
struct Dstate {
    export batch_counter_alloc: calloc::BatchCounterAlloc,
    cm: &cmerge::Merger,
    format: &cformat::Formatter,
    mm: {Pkfunc: decodecounter::FuncPayload},
    pkm: {uint32: uint32},
    pkgpaths: {string: struct {}},
    pkg_name: string,
    pkg_import_path: string,
    module_path: string,
    cmd: string,
    textfmtoutf: &os::File,
    total_stmts: integer,
    covered_stmts: integer,
    preamble_emitted: boolean,
}

export function (self_recv: &Dstate).allocate_counters(n: integer) -> [uint32] {
    return self_recv.batch_counter_alloc.allocate_counters(n)
}

export function (d: &Dstate).usage(msg: string) {
    if msg.length() > 0 {
        fmt::fprintf(os::stderr, "error: %s\n", msg)
    }
    fmt::fprintf(os::stderr, "usage: go tool covdata %s -i=<directories>\n\n", d.cmd)
    flag::print_defaults()
    fmt::fprintf(os::stderr, "\nExamples:\n\n")
    when d.cmd is {
        PKGLIST_MODE => {
            fmt::fprintf(os::stderr, "  go tool covdata pkglist -i=dir1,dir2\n\n")
            fmt::fprintf(os::stderr, "  \treads coverage data files from dir1+dirs2\n")
            fmt::fprintf(os::stderr, "  \tand writes out a list of the import paths\n")
            fmt::fprintf(os::stderr, "  \tof all compiled packages.\n")
        }
        TEXTFMT_MODE => {
            fmt::fprintf(os::stderr, "  go tool covdata textfmt -i=dir1,dir2 -o=out.txt\n\n")
            fmt::fprintf(os::stderr, "  \tmerges data from input directories dir1+dir2\n")
            fmt::fprintf(os::stderr, "  \tand emits text format into file 'out.txt'\n")
        }
        PERCENT_MODE => {
            fmt::fprintf(os::stderr, "  go tool covdata percent -i=dir1,dir2\n\n")
            fmt::fprintf(os::stderr, "  \tmerges data from input directories dir1+dir2\n")
            fmt::fprintf(os::stderr, "  \tand emits percentage of statements covered\n\n")
        }
        FUNC_MODE => {
            fmt::fprintf(os::stderr, "  go tool covdata func -i=dir1,dir2\n\n")
            fmt::fprintf(os::stderr, "  \treads coverage data files from dir1+dirs2\n")
            fmt::fprintf(os::stderr, "  \tand writes out coverage profile data for\n")
            fmt::fprintf(os::stderr, "  \teach function.\n")
        }
        DEBUG_DUMP_MODE => {
            fmt::fprintf(os::stderr, "  go tool covdata debugdump [flags] -i=dir1,dir2\n\n")
            fmt::fprintf(os::stderr, "  \treads coverage data from dir1+dir2 and dumps\n")
            fmt::fprintf(os::stderr, "  \tcontents in human-readable form to stdout, for\n")
            fmt::fprintf(os::stderr, "  \tdebugging purposes.\n")
        }
        _ => {
            panic("unexpected")
        }
    }
    exit(2)
}

// Dstate.setup is called once at program startup time to vet flag values
// and do any necessary setup operations.
export function (mutable d: &Dstate).setup() {
    if *indirsflag == "" {
        d.usage("select input directories with '-i' option")
    }
    if d.cmd == TEXTFMT_MODE or (d.cmd == PERCENT_MODE and *textfmtoutflag != "") {
        if *textfmtoutflag == "" {
            d.usage("select output file name with '-o' option")
        }
        let mutable err: Error = nil
        (d.textfmtoutf, err) = os::create(*textfmtoutflag)
        if err != nil {
            d.usage(fmt::sprintf("unable to open textfmt output file %q: %v", *textfmtoutflag, err))
        }
    }
    if d.cmd == DEBUG_DUMP_MODE {
        fmt::printf("/* WARNING: the format of this dump is not stable and is\n")
        fmt::printf(" * expected to change from one Go release to the next.\n")
        fmt::printf(" *\n")
        fmt::printf(" * produced by:\n")
        let mutable args = ([string]) { os::args[0] }.appending(DEBUG_DUMP_MODE)
        args = args.extend(os::args[1..])
        fmt::printf(" *\t%s\n", strings::join(args, " "))
        fmt::printf(" */\n")
    }
}

export function (mutable d: &Dstate).begin_pod(p: pods::Pod) {
    d.mm = ({Pkfunc: decodecounter::FuncPayload})::new()
}

export function (mutable d: &Dstate).end_pod(p: pods::Pod) {
    if d.cmd == DEBUG_DUMP_MODE {
        d.cm.reset_mode_and_granularity()
    }
}

export function (d: &Dstate).begin_counter_data_file(cdf: string, mutable cdr: &decodecounter::CounterDataReader, dir_idx: integer) {
    dbgtrace(2, "visit counter data file %s dirIdx %d", cdf, dir_idx)
    if d.cmd == DEBUG_DUMP_MODE {
        fmt::printf("data file %s", cdf)
        if cdr.goos() != "" {
            fmt::printf(" GOOS=%s", cdr.goos())
        }
        if cdr.goarch() != "" {
            fmt::printf(" GOARCH=%s", cdr.goarch())
        }
        if cdr.os_args().length() != 0 {
            fmt::printf("  program args: %+v\n", cdr.os_args())
        }
        fmt::printf("\n")
    }
}

export function (d: &Dstate).end_counter_data_file(cdf: string, cdr: &decodecounter::CounterDataReader, dir_idx: integer) {
}

export function (mutable d: &Dstate).visit_func_counter_data(data: decodecounter::FuncPayload) {
    {
        let (nf, ok) = d.pkm[data.pkg_idx]
        if not ok or data.func_idx > nf {
            warn("func payload inconsistency: id [p=%d,f=%d] nf=%d len(ctrs)=%d in VisitFuncCounterData, ignored", data.pkg_idx, data.func_idx, nf, data.counters.length())
            return
        }
    }
    let key = Pkfunc { pk: data.pkg_idx, fcn: data.func_idx }
    let (mutable val, found) = d.mm[key]
    dbgtrace(5, "ctr visit pk=%d fid=%d found=%v len(val.ctrs)=%d len(data.ctrs)=%d", data.pkg_idx, data.func_idx, found, val.counters.length(), data.counters.length())
    if val.counters.length() < data.counters.length() {
        let t = val.counters
        val.counters = d.batch_counter_alloc.allocate_counters(data.counters.length())
        val.counters.copy_from(t)
    }
    let (err, overflow) = d.cm.merge_counters(val.counters, data.counters)
    if err != nil {
        fatal("%v", err)
    }
    if overflow {
        warn("uint32 overflow during counter merge")
    }
    d.mm[key] = val
}

export function (d: &Dstate).end_counters() {
}

export function (mutable d: &Dstate).visit_meta_data_file(mdf: string, mutable mfr: &decodemeta::CoverageMetaFileReader) {
    let newgran = mfr.counter_granularity()
    let newmode = mfr.counter_mode()
    {
        let err = d.cm.set_mode_and_granularity(mdf, newmode, newgran)
        if err != nil {
            fatal("%v", err)
        }
    }
    if d.cmd == DEBUG_DUMP_MODE {
        fmt::printf("Cover mode: %s\n", newmode.string())
        fmt::printf("Cover granularity: %s\n", newgran.string())
    }
    if d.format == nil {
        d.format = cformat::new_formatter(mfr.counter_mode())
    }
    d.pkm = ({uint32: uint32})::new()
    let np = mfr.num_packages() as uint32
    let mutable payload = ([byte])::with_length(0)
    {
        let mutable pk_idx = 0 as uint32
        while pk_idx < np {
            let mutable pd: &decodemeta::CoverageMetaDataDecoder = nil
            let mutable err: Error = nil
            (pd, payload, err) = mfr.get_package_decoder(pk_idx, payload)
            if err != nil {
                fatal("reading pkg %d from meta-file %s: %s", pk_idx, mdf, err)
            }
            d.pkm[pk_idx] = pd.num_funcs()
            pk_idx += 1
        }
    }
}

export function (mutable d: &Dstate).begin_package(mutable pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32) {
    d.preamble_emitted = false
    d.pkg_import_path = pd.package_path()
    d.pkg_name = pd.package_name()
    d.module_path = pd.module_path()
    if d.cmd == PKGLIST_MODE {
        d.pkgpaths[d.pkg_import_path] = struct {}
    }
    d.format.set_package(pd.package_path())
}

export function (d: &Dstate).end_package(pd: &decodemeta::CoverageMetaDataDecoder, pkg_idx: uint32) {
}

export function (mutable d: &Dstate).visit_func(pkg_idx: uint32, fn_idx: uint32, fd: &coverage::FuncDesc) {
    let mutable counters: [uint32] = nil
    let key = Pkfunc { pk: pkg_idx, fcn: fn_idx }
    let (v, have_counters) = d.mm[key]
    dbgtrace(5, "meta visit pk=%d fid=%d fname=%s file=%s found=%v len(val.ctrs)=%d", pkg_idx, fn_idx, fd.funcname, fd.srcfile, have_counters, v.counters.length())
    let mutable suppress_output = false
    if have_counters {
        counters = v.counters
    } else if d.cmd == DEBUG_DUMP_MODE and *liveflag {
        suppress_output = true
    }
    if d.cmd == DEBUG_DUMP_MODE and not suppress_output {
        if not d.preamble_emitted {
            fmt::printf("\nPackage path: %s\n", d.pkg_import_path)
            fmt::printf("Package name: %s\n", d.pkg_name)
            fmt::printf("Module path: %s\n", d.module_path)
            d.preamble_emitted = true
        }
        fmt::printf("\nFunc: %s\n", fd.funcname)
        fmt::printf("Srcfile: %s\n", fd.srcfile)
        fmt::printf("Literal: %v\n", fd.lit)
    }
    {
        let mutable i = 0
        while i < fd.units.length() {
            let u = fd.units[i]
            let mutable count: uint32 = 0
            if counters != nil {
                count = counters[i]
            }
            d.format.add_unit(fd.srcfile, fd.funcname, fd.lit, u, count)
            if d.cmd == DEBUG_DUMP_MODE and not suppress_output {
                fmt::printf("%d: L%d:C%d -- L%d:C%d ", i, u.st_line, u.st_col, u.en_line, u.en_col)
                if u.parent != 0 {
                    fmt::printf("Parent:%d = %d\n", u.parent, count)
                } else {
                    fmt::printf("NS=%d = %d\n", u.nx_stmts, count)
                }
            }
            d.total_stmts += u.nx_stmts as integer
            if count != 0 {
                d.covered_stmts += u.nx_stmts as integer
            }
            i += 1
        }
    }
}

export function (mutable d: &Dstate).finish() {
    if d.format != nil {
        if d.cmd == PERCENT_MODE {
            d.format.emit_percent(os::stdout, nil, "", false, false)
        }
        if d.cmd == FUNC_MODE {
            d.format.emit_funcs(os::stdout)
        }
        if d.textfmtoutf != nil {
            {
                let err = d.format.emit_textual(nil, d.textfmtoutf)
                if err != nil {
                    fatal("writing to %s: %v", *textfmtoutflag, err)
                }
            }
        }
    }
    if d.textfmtoutf != nil {
        {
            let err = d.textfmtoutf.close()
            if err != nil {
                fatal("closing textfmt output file %s: %v", *textfmtoutflag, err)
            }
        }
    }
    if d.cmd == DEBUG_DUMP_MODE {
        fmt::printf("totalStmts: %d coveredStmts: %d\n", d.total_stmts, d.covered_stmts)
    }
    if d.cmd == PKGLIST_MODE {
        let mutable pkgs = ([string])::with_capacity(d.pkgpaths.length())
        for p in d.pkgpaths.keys() {
            pkgs = pkgs.appending(p)
        }
        sort::strings(pkgs)
        for p in pkgs {
            fmt::printf("%s\n", p)
        }
    }
}
