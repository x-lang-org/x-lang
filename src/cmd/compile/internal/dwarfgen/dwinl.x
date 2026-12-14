// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/dwarfgen/dwinl.go
module dwarfgen

import fmt
import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.internal.dwarf
import cmd.internal.obj
import cmd.internal.src

// To identify variables by original source position.
struct VarPos {
    export decl_name: string,
    export decl_file: string,
    export decl_line: uint,
    export decl_col: uint,
}

// This is the main entry point for collection of raw material to
// drive generation of DWARF "inlined subroutine" DIEs. See proposal
// 22080 for more details and background info.
function assemble_inlines(mutable fnsym: &obj::LSym, dw_vars: [&dwarf::Var]) -> dwarf::InlCalls {
    let mutable inlcalls = dwarf::InlCalls {}
    if base::debug.dwarf_inl != 0 {
        base::ctxt.logf("assembling DWARF inlined routine info for %v\n", fnsym.name)
    }
    let imap = ({integer: integer})::new()
    let mutable prevpos = src::XPos {}
    {
        let mutable p = fnsym.func().text
        while p != nil {
            if p.pos == prevpos {
                p = p.link
                continue
            }
            let ii = pos_inl_index(p.pos)
            if ii >= 0 {
                insert_inl_call(&inlcalls, ii, imap)
            }
            prevpos = p.pos
            p = p.link
        }
    }
    let mutable vmap = ({int32: [&dwarf::Var]})::new()
    for dwv in dw_vars {
        vmap[dwv.inl_index] = vmap[dwv.inl_index].appending(dwv)
        if dwv.inl_index == 0 {
            continue
        }
        let ii = (dwv.inl_index as integer) - 1
        let (mutable idx, ok) = imap[ii]
        if not ok {
            idx = insert_inl_call(&inlcalls, ii, imap)
        }
        inlcalls.calls[idx].inl_vars = inlcalls.calls[idx].inl_vars.appending(dwv)
    }
    for (ii, sl) in vmap {
        let mutable m: {VarPos: integer} = nil
        if ii == 0 {
            if not fnsym.attribute.was_inlined() {
                for (j, v) in sl {
                    v.child_index = j as int32
                }
                continue
            }
            m = make_preinline_dcl_map(fnsym)
        } else {
            let ifnlsym = base::ctxt.inl_tree.inlined_function((ii - 1) as integer)
            m = make_preinline_dcl_map(ifnlsym)
        }
        let mutable synth_count = m.length()
        for v in sl {
            let vp = VarPos { decl_name: v.name, decl_file: v.decl_file, decl_line: v.decl_line, decl_col: v.decl_col }
            let synthesized = strings::has_prefix(v.name, "~") or v.name == "_"
            {
                let (idx, found) = m[vp]
                if found {
                    v.child_index = idx as int32
                    v.is_in_abstract = not synthesized
                } else {
                    v.child_index = synth_count as int32
                    synth_count += 1
                }
            }
        }
    }
    let mutable start = (-1) as int64
    let mutable curii = -1
    let mutable prevp: &obj::Prog = nil
    {
        let mutable p = fnsym.func().text
        while p != nil {
            if prevp != nil and p.pos == prevp.pos {
                (prevp, p) = (p, p.link)
                continue
            }
            let ii = pos_inl_index(p.pos)
            if ii == curii {
                (prevp, p) = (p, p.link)
                continue
            }
            if start != -1 {
                add_range(inlcalls.calls, start, p.pc, curii, imap)
            }
            start = p.pc
            curii = ii
            (prevp, p) = (p, p.link)
        }
    }
    if start != -1 {
        add_range(inlcalls.calls, start, fnsym.size, curii, imap)
    }
    for (k, c) in inlcalls.calls {
        if c.root {
            unify_call_ranges(inlcalls, k)
        }
    }
    if base::debug.dwarf_inl != 0 {
        dump_inl_calls(inlcalls)
        dump_inl_vars(dw_vars)
    }
    for (k, c) in inlcalls.calls {
        if c.root {
            check_inl_call(fnsym.name, inlcalls, fnsym.size, k, -1)
        }
    }
    return inlcalls
}

// Secondary hook for DWARF inlined subroutine generation. This is called
// late in the compilation when it is determined that we need an
// abstract function DIE for an inlined routine imported from a
// previously compiled package.
export function abstract_func(fn: &obj::LSym) {
    let ifn = base::ctxt.dw_fixups.get_precursor_func(fn)
    if ifn == nil {
        base::ctxt.diag("failed to locate precursor fn for %v", fn)
        return
    }
    _ = assert_as<&ir::Func>(ifn)
    if base::debug.dwarf_inl != 0 {
        base::ctxt.logf("DwarfAbstractFunc(%v)\n", fn.name)
    }
    base::ctxt.dwarf_abstract_func(ifn, fn)
}

// Given a function that was inlined as part of the compilation, dig
// up the pre-inlining DCL list for the function and create a map that
// supports lookup of pre-inline dcl index, based on variable
// position/name. NB: the recipe for computing variable pos/file/line
// needs to be kept in sync with the similar code in gc.createSimpleVars
// and related functions.
function make_preinline_dcl_map(fnsym: &obj::LSym) -> {VarPos: integer} {
    let dcl = pre_inlining_dcls(fnsym)
    let mutable m = ({VarPos: integer})::new()
    for (i, n) in dcl {
        let pos = base::ctxt.innermost_pos(n.mini_expr.mini_node.pos())
        let vp = VarPos { decl_name: n.sym().name, decl_file: pos.rel_filename(), decl_line: pos.rel_line(), decl_col: pos.rel_col() }
        {
            let (_, found) = m[vp]
            if found {
                continue
            }
        }
        m[vp] = i
    }
    return m
}

function insert_inl_call(mutable dwcalls: &dwarf::InlCalls, inl_idx: integer, mutable imap: {integer: integer}) -> integer {
    let (mutable call_idx, found) = imap[inl_idx]
    if found {
        return call_idx
    }
    let mutable par_call_idx = -1
    let par_inl_idx = base::ctxt.inl_tree.parent(inl_idx)
    if par_inl_idx >= 0 {
        par_call_idx = insert_inl_call(dwcalls, par_inl_idx, imap)
    }
    let inlined_fn = base::ctxt.inl_tree.inlined_function(inl_idx)
    let call_x_pos = base::ctxt.inl_tree.call_pos(inl_idx)
    let call_pos = base::ctxt.innermost_pos(call_x_pos)
    let abs_fn_sym = base::ctxt.dw_fixups.abs_func_dwarf_sym(inlined_fn)
    let ic = dwarf::InlCall { inl_index: inl_idx, call_pos: call_pos, abs_fun_sym: abs_fn_sym, root: par_call_idx == -1 }
    dwcalls.calls = dwcalls.calls.appending(ic)
    call_idx = dwcalls.calls.length() - 1
    imap[inl_idx] = call_idx
    if par_call_idx != -1 {
        dwcalls.calls[par_call_idx].children = dwcalls.calls[par_call_idx].children.appending(call_idx)
    }
    return call_idx
}

// Given a src.XPos, return its associated inlining index if it
// corresponds to something created as a result of an inline, or -1 if
// there is no inline info. Note that the index returned will refer to
// the deepest call in the inlined stack, e.g. if you have "A calls B
// calls C calls D" and all three callees are inlined (B, C, and D),
// the index for a node from the inlined body of D will refer to the
// call to D from C. Whew.
function pos_inl_index(xpos: src::XPos) -> integer {
    let pos = base::ctxt.pos_table.pos(xpos)
    {
        let mutable b = pos.base()
        if b != nil {
            let ii = b.inlining_index()
            if ii >= 0 {
                return ii
            }
        }
    }
    return -1
}

function add_range(mutable calls: [dwarf::InlCall], start: int64, end: int64, ii: integer, imap: {integer: integer}) {
    if start == -1 {
        panic("bad range start")
    }
    if end == -1 {
        panic("bad range end")
    }
    if ii == -1 {
        return
    }
    if start == end {
        return
    }
    let (call_idx, found) = imap[ii]
    if not found {
        base::fatalf("can't find inlIndex %d in imap for prog at %d\n", ii, start)
    }
    let mutable call = &calls[call_idx]
    call.ranges = call.ranges.appending(dwarf::Range { start: start, end: end })
}

function dump_inl_call(inlcalls: dwarf::InlCalls, idx: integer, ilevel: integer) {
    {
        let mutable i = 0
        while i < ilevel {
            base::ctxt.logf("  ")
            i += 1
        }
    }
    let ic = inlcalls.calls[idx]
    let callee = base::ctxt.inl_tree.inlined_function(ic.inl_index)
    base::ctxt.logf("  %d: II:%d (%s) V: (", idx, ic.inl_index, callee.name)
    for f in ic.inl_vars {
        base::ctxt.logf(" %v", f.name)
    }
    base::ctxt.logf(" ) C: (")
    for k in ic.children {
        base::ctxt.logf(" %v", k)
    }
    base::ctxt.logf(" ) R:")
    for r in ic.ranges {
        base::ctxt.logf(" [%d,%d)", r.start, r.end)
    }
    base::ctxt.logf("\n")
    for k in ic.children {
        dump_inl_call(inlcalls, k, ilevel + 1)
    }
}

function dump_inl_calls(inlcalls: dwarf::InlCalls) {
    for (k, c) in inlcalls.calls {
        if c.root {
            dump_inl_call(inlcalls, k, 0)
        }
    }
}

function dump_inl_vars(dwvars: [&dwarf::Var]) {
    for (i, dwv) in dwvars {
        let mutable typ = "local"
        if dwv.tag == dwarf::DW_TAG_FORMAL_PARAMETER {
            typ = "param"
        }
        let mutable ia = 0
        if dwv.is_in_abstract {
            ia = 1
        }
        base::ctxt.logf("V%d: %s CI:%d II:%d IA:%d %s\n", i, dwv.name, dwv.child_index, dwv.inl_index - 1, ia, typ)
    }
}

function ranges_contains(par: [dwarf::Range], rng: dwarf::Range) -> (boolean, string) {
    for r in par {
        if rng.start >= r.start and rng.end <= r.end {
            return (true, "")
        }
    }
    let mutable msg = fmt::sprintf("range [%d,%d) not contained in {", rng.start, rng.end)
    for r in par {
        msg += fmt::sprintf(" [%d,%d)", r.start, r.end)
    }
    msg += " }"
    return (false, msg)
}

function ranges_contains_all(parent: [dwarf::Range], child: [dwarf::Range]) -> (boolean, string) {
    for r in child {
        let (c, m) = ranges_contains(parent, r)
        if not c {
            return (false, m)
        }
    }
    return (true, "")
}

// check_inl_call verifies that the PC ranges for inline info 'idx' are
// enclosed/contained within the ranges of its parent inline (or if
// this is a root/toplevel inline, checks that the ranges fall within
// the extent of the top level function). A panic is issued if a
// malformed range is found.
function check_inl_call(func_name: string, inl_calls: dwarf::InlCalls, func_size: int64, idx: integer, parent_idx: integer) {
    let ic = inl_calls.calls[idx]
    let callee = base::ctxt.inl_tree.inlined_function(ic.inl_index).name
    let callee_ranges = ic.ranges
    let mutable caller = func_name
    let mutable parent_ranges: [dwarf::Range] = [dwarf::Range { start: 0 as int64, end: func_size }]
    if parent_idx != -1 {
        let pic = inl_calls.calls[parent_idx]
        caller = base::ctxt.inl_tree.inlined_function(pic.inl_index).name
        parent_ranges = pic.ranges
    }
    let (c, m) = ranges_contains_all(parent_ranges, callee_ranges)
    if not c {
        base::fatalf("** malformed inlined routine range in %s: caller %s callee %s II=%d %s\n", func_name, caller, callee, idx, m)
    }
    for k in ic.children {
        check_inl_call(func_name, inl_calls, func_size, k, idx)
    }
}

// unify_call_ranges ensures that the ranges for a given inline
// transitively include all of the ranges for its child inlines.
function unify_call_ranges(mutable inlcalls: dwarf::InlCalls, idx: integer) {
    let mutable ic = &inlcalls.calls[idx]
    for child_idx in ic.children {
        unify_call_ranges(inlcalls, child_idx)
        let cic = inlcalls.calls[child_idx]
        ic.ranges = dwarf::merge_ranges(ic.ranges, cic.ranges)
    }
}
