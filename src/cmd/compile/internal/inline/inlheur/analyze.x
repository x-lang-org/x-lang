// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/analyze.go
module inlheur

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmp
import encoding.json
import fmt
import internal.buildcfg
import io
import os
import path.filepath
import slices
import strings

const DEBUG_TRACE_FUNCS = 1

const DEBUG_TRACE_FUNC_FLAGS = 2

const DEBUG_TRACE_RESULTS = 4

const DEBUG_TRACE_PARAMS = 8

const DEBUG_TRACE_EXPR_CLASSIFY = 16

const DEBUG_TRACE_CALLS = 32

const DEBUG_TRACE_SCORING = 64

// PropAnalyzer interface is used for defining one or more analyzer
// helper objects, each tasked with computing some specific subset of
// the properties we're interested in. The assumption is that
// properties are independent, so each new analyzer that implements
// this interface can operate entirely on its own. For a given analyzer
// there will be a sequence of calls to nodeVisitPre and nodeVisitPost
// as the nodes within a function are visited, then a followup call to
// setResults so that the analyzer can transfer its results into the
// final properties object.
interface PropAnalyzer {
    private function node_visit_pre(n: ir::Node)
    private function node_visit_post(n: ir::Node)
    private function set_results(func_props: &FuncProps)
}

// FnInlHeur contains inline heuristics state information about a
// specific Go function being analyzed/considered by the inliner. Note
// that in addition to constructing a fnInlHeur object by analyzing a
// specific *ir.Func, there is also code in the test harness
// (funcprops_test.go) that builds up fnInlHeur's by reading in and
// parsing a dump. This is the reason why we have file/fname/line
// fields below instead of just an *ir.Func field.
struct FnInlHeur {
    props: &FuncProps,
    cstab: CallSiteTab,
    fname: string,
    file: string,
    line: uint,
}

let mutable fpmap = ({&ir::Func: FnInlHeur})::new()

// analyze_func computes function properties for fn and its contained
// closures, updating the global 'fpmap' table. It is assumed that
// "CanInline" has been run on fn and on the closures that feed
// directly into calls; other closures not directly called will also
// be checked inlinability for inlinability here in case they are
// returned as a result.
export function analyze_func(fn: &ir::Func, can_inline: (&ir::Func) -> unit, budget_for_func: (&ir::Func) -> int32, inline_max_budget: integer) {
    if fpmap == nil {
        return
    }
    if fn.o_closure != nil {
        return
    }
    enable_debug_trace_if_env()
    if DEBUG_TRACE & DEBUG_TRACE_FUNCS != 0 {
        fmt::fprintf(os::stderr, "=-= AnalyzeFunc(%v)\n", fn)
    }
    let mutable funcs: [&ir::Func] = [fn]
    ir::visit_func_and_closures(fn, function(n: ir::Node) {
        {
            let (clo, ok) = try_as<&ir::ClosureExpr>(n)
            if ok {
                funcs = funcs.appending(clo.func)
            }
        }
    })
    let name_finder = new_name_finder(fn)
    {
        let mutable i = funcs.length() - 1
        while i >= 0 {
            let mutable f = funcs[i]
            if f.o_closure != nil and not f.inlinability_checked() {
                can_inline(f)
            }
            let mutable func_props = analyze_func_inner(f, inline_max_budget, name_finder)
            revisit_inlinability(f, func_props, budget_for_func)
            if f.inl != nil {
                f.inl.properties = func_props.serialize_to_string()
            }
            i -= 1
        }
    }
    disable_debug_trace()
}

// tear_down is invoked at the end of the main inlining pass; doing
// function analysis and call site scoring is unlikely to help a lot
// after this point, so nil out fpmap and other globals to reclaim
// storage.
export function tear_down() {
    fpmap = nil
    score_calls_cache.tab = nil
    score_calls_cache.csl = nil
}

function analyze_func_inner(mutable fn: &ir::Func, inline_max_budget: integer, nf: &NameFinder) -> &FuncProps {
    {
        let (func_inl_heur, ok) = fpmap[fn]
        if ok {
            return func_inl_heur.props
        }
    }
    let (func_props, fcstab) = compute_func_props(fn, inline_max_budget, nf)
    let (file, line) = fn_file_line(fn)
    let mutable entry = FnInlHeur { fname: fn.sym().name, file: file, line: line, props: func_props, cstab: fcstab }
    fn.set_never_returns(entry.props.flags & FUNC_PROP_NEVER_RETURNS != 0)
    fpmap[fn] = entry
    if fn.inl != nil and fn.inl.properties == "" {
        fn.inl.properties = entry.props.serialize_to_string()
    }
    return func_props
}

// revisit_inlinability revisits the question of whether to continue to
// treat function 'fn' as an inline candidate based on the set of
// properties we've computed for it. If (for example) it has an
// initial size score of 150 and no interesting properties to speak
// of, then there isn't really any point to moving ahead with it as an
// inline candidate.
function revisit_inlinability(mutable fn: &ir::Func, func_props: &FuncProps, budget_for_func: (&ir::Func) -> int32) {
    if fn.inl == nil {
        return
    }
    let max_adj = largest_negative_score_adjustment(fn, func_props) as int32
    let budget = budget_for_func(fn)
    if fn.inl.cost + max_adj > budget {
        fn.inl = nil
    }
}

// compute_func_props examines the Go function 'fn' and computes for it
// a function "properties" object, to be used to drive inlining
// heuristics. See comments on the FuncProps type for more info.
function compute_func_props(fn: &ir::Func, inline_max_budget: integer, nf: &NameFinder) -> (&FuncProps, CallSiteTab) {
    if DEBUG_TRACE & DEBUG_TRACE_FUNCS != 0 {
        fmt::fprintf(os::stderr, "=-= starting analysis of func %v:\n%+v\n", fn, fn)
    }
    let func_props = &FuncProps {}
    let mutable ffa = make_func_flags_analyzer(fn)
    let mutable analyzers: [PropAnalyzer] = [ffa]
    analyzers = add_results_analyzer(fn, analyzers, func_props, inline_max_budget, nf)
    analyzers = add_params_analyzer(fn, analyzers, func_props, nf)
    run_analyzers_on_function(fn, analyzers)
    for a in analyzers {
        a.set_results(func_props)
    }
    let cstab = compute_call_site_table(fn, fn.body, nil, ffa.panic_path_table(), 0, nf)
    return (func_props, cstab)
}

function run_analyzers_on_function(fn: &ir::Func, analyzers: [PropAnalyzer]) {
    let mutable do_node: (ir::Node) -> boolean = nil
    do_node = function(n: ir::Node) -> boolean {
        for a in analyzers {
            a.node_visit_pre(n)
        }
        ir::do_children(n, do_node)
        for a in analyzers {
            a.node_visit_post(n)
        }
        return false
    }
    do_node(fn)
}

function props_for_func(fn: &ir::Func) -> &FuncProps {
    {
        let (func_inl_heur, ok) = fpmap[fn]
        if ok {
            return func_inl_heur.props
        } else if fn.inl != nil and fn.inl.properties != "" {
            return deserialize_from_string(fn.inl.properties)
        }
    }
    return nil
}

function fn_file_line(mutable fn: &ir::Func) -> (string, uint) {
    let p = base::ctxt.innermost_pos(fn.pos())
    return (filepath::base(p.filename()), p.line())
}

export function enabled() -> boolean {
    return buildcfg::experiment.flags.new_inliner or unit_testing()
}

export function unit_testing() -> boolean {
    return base::debug.dump_inl_func_props != "" or base::debug.dump_inl_call_site_scores != 0
}

// dump_func_props computes and caches function properties for the func
// 'fn', writing out a description of the previously computed set of
// properties to the file given in 'dumpfile'. Used for the
// "-d=dumpinlfuncprops=..." command line flag, intended for use
// primarily in unit testing.
export function dump_func_props(fn: &ir::Func, dumpfile: string) {
    if fn != nil {
        if fn.o_closure != nil {
            return
        }
        capture_func_dump_entry(fn)
        ir::visit_func_and_closures(fn, function(n: ir::Node) {
            {
                let (clo, ok) = try_as<&ir::ClosureExpr>(n)
                if ok {
                    capture_func_dump_entry(clo.func)
                }
            }
        })
    } else {
        emit_dump_to_file(dumpfile)
    }
}

// emit_dump_to_file writes out the buffer function property dump entries
// to a file, for unit testing. Dump entries need to be sorted by
// definition line, and due to generics we need to account for the
// possibility that several ir.Func's will have the same def line.
function emit_dump_to_file(mutable dumpfile: string) {
    let mutable mode = os::O_WRONLY | os::O_CREATE | os::O_TRUNC
    if dumpfile[0] == '+' {
        dumpfile = dumpfile[1..]
        mode = os::O_WRONLY | os::O_APPEND | os::O_CREATE
    }
    if dumpfile[0] == '%' {
        dumpfile = dumpfile[1..]
        let d = filepath::dir(dumpfile)
        let b = filepath::base(dumpfile)
        let ptag = strings::replace_all(types::local_pkg.path, "/", ":")
        dumpfile = d + "/" + ptag + "." + b
    }
    let (mutable outf, err) = os::open_file(dumpfile, mode, 0o644)
    if err != nil {
        base::fatalf("opening function props dump file %q: %v\n", dumpfile, err)
    }
    defer outf.close()
    dump_file_preamble(outf)
    let mutable atline = ({uint: uint})::new()
    let mutable sl = ([FnInlHeur])::with_capacity(dump_buffer.length())
    for e in dump_buffer.values() {
        sl = sl.appending(e)
        atline[e.line] = atline[e.line] + 1
    }
    sl = sort_fn_inl_heur_slice(sl)
    let mutable prevline = 0 as uint
    for entry in sl {
        let mutable idx = 0 as uint
        if prevline == entry.line {
            idx += 1
        }
        prevline = entry.line
        let atl = atline[entry.line]
        {
            let err = dump_fn_preamble(outf, &entry, nil, idx, atl)
            if err != nil {
                base::fatalf("function props dump: %v\n", err)
            }
        }
    }
    dump_buffer = nil
}

// capture_func_dump_entry grabs the function properties object for 'fn'
// and enqueues it for later dumping. Used for the
// "-d=dumpinlfuncprops=..." command line flag, intended for use
// primarily in unit testing.
function capture_func_dump_entry(mutable fn: &ir::Func) {
    if strings::has_prefix(fn.sym().name, ".eq.") {
        return
    }
    let (mutable func_inl_heur, ok) = fpmap[fn]
    if not ok {
        func_inl_heur = FnInlHeur { cstab: call_site_tab }
    }
    if dump_buffer == nil {
        dump_buffer = ({&ir::Func: FnInlHeur})::new()
    }
    {
        let (_, ok) = dump_buffer[fn]
        if ok {
            return
        }
    }
    if DEBUG_TRACE & DEBUG_TRACE_FUNCS != 0 {
        fmt::fprintf(os::stderr, "=-= capturing dump for %v:\n", fn)
    }
    dump_buffer[fn] = func_inl_heur
}

// dump_file_preamble writes out a file-level preamble for a given
// Go function as part of a function properties dump.
function dump_file_preamble(w: io::Writer) {
    fmt::fprintf(w, "// DO NOT EDIT (use 'go test -v -update-expected' instead.)\n")
    fmt::fprintf(w, "// See cmd/compile/internal/inline/inlheur/testdata/props/README.txt\n")
    fmt::fprintf(w, "// for more information on the format of this file.\n")
    fmt::fprintf(w, "// %s\n", PREAMBLE_DELIMITER)
}

// dump_fn_preamble writes out a function-level preamble for a given
// Go function as part of a function properties dump. See the
// README.txt file in testdata/props for more on the format of
// this preamble.
function dump_fn_preamble(w: io::Writer, mutable func_inl_heur: &FnInlHeur, ecst: EncodedCallSiteTab, idx: uint, atl: uint) -> Error {
    fmt::fprintf(w, "// %s %s %d %d %d\n", func_inl_heur.file, func_inl_heur.fname, func_inl_heur.line, idx, atl)
    fmt::fprintf(w, "%s// %s\n", func_inl_heur.props.to_string("// "), COM_DELIMITER)
    let (data, err) = json::marshal(func_inl_heur.props)
    if err != nil {
        return fmt::errorf("marshal error %v\n", err)
    }
    fmt::fprintf(w, "// %s\n", data as string)
    dump_call_site_comments(w, func_inl_heur.cstab, ecst)
    fmt::fprintf(w, "// %s\n", FN_DELIMITER)
    return nil
}

// sort_fn_inl_heur_slice sorts a slice of fnInlHeur based on
// the starting line of the function definition, then by name.
function sort_fn_inl_heur_slice(sl: [FnInlHeur]) -> [FnInlHeur] {
    slices::sort_stable_func(sl, function(a: FnInlHeur, b: FnInlHeur) -> integer {
        if a.line != b.line {
            return cmp::compare(a.line, b.line)
        }
        return strings::compare(a.fname, b.fname)
    })
    return sl
}

// delimiters written to various preambles to make parsing of
// dumps easier.
const PREAMBLE_DELIMITER = "<endfilepreamble>"

const FN_DELIMITER = "<endfuncpreamble>"

const COM_DELIMITER = "<endpropsdump>"

const CS_DELIMITER = "<endcallsites>"

// dump_buffer stores up function properties dumps when
// "-d=dumpinlfuncprops=..." is in effect.
let mutable dump_buffer: {&ir::Func: FnInlHeur}
