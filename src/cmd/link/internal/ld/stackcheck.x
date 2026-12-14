// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/stackcheck.go
module ld

import cmd.internal.obj
import cmd.internal.objabi
import cmd.link.internal.loader
import fmt
import internal.buildcfg
import sort
import strings

struct StackCheck {
    ctxt: &Link,
    ldr: &loader::Loader,
    morestack: loader::Sym,
    call_size: integer,
    height: {loader::Sym: int16},
    graph: {loader::Sym: [StackCheckEdge]},
}

struct StackCheckEdge {
    growth: integer,
    target: loader::Sym,
}

// STACK_CHECK_CYCLE is a sentinel stored in the height map to detect if
// we've found a cycle. This is effectively an "infinite" stack
// height, so we use the closest value to infinity that we can.
const STACK_CHECK_CYCLE: int16 = (1 << 15) - 1

// STACK_CHECK_INDIRECT is a sentinel Sym value used to represent the
// target of an indirect/closure call.
const STACK_CHECK_INDIRECT: loader::Sym = ~(0 as loader::Sym)

// Link.do_stack_check walks the call tree to check that there is always
// enough stack space for call frames, especially for a chain of
// nosplit functions.
// It walks all functions to accumulate the number of bytes they can
// grow the stack by without a split check and checks this against the
// limit.
function (mutable ctxt: &Link).do_stack_check() {
    let mutable sc = new_stack_check(ctxt, false)
    let mutable limit = objabi::stack_nosplit(*flag_race) - sc.call_size
    if buildcfg::goarch == "arm64" {
        limit -= 8
    }
    let mutable failed: [loader::Sym] = nil
    for s in ctxt.textp {
        if sc.check(s) > limit {
            failed = failed.appending(s)
        }
    }
    if failed.length() > 0 {
        sc = new_stack_check(ctxt, true)
        for s in failed {
            sc.check(s)
        }
        let roots = sc.find_roots()
        for root in roots {
            ctxt.errorf(root, "nosplit stack over %d byte limit", limit)
            let mutable chain: [StackCheckChain] = [StackCheckChain { stack_check_edge: StackCheckEdge { growth: 0, target: root }, printed: false }]
            sc.report(root, limit, &chain)
        }
    }
}

function new_stack_check(mutable ctxt: &Link, graph: boolean) -> &StackCheck {
    let mutable sc = &StackCheck {
        ctxt: ctxt,
        ldr: ctxt.loader,
        morestack: ctxt.loader.lookup("runtime.morestack", 0),
        height: ({loader::Sym: int16})::with_capacity(ctxt.textp.length()),
    }
    if not ctxt.target.arch.has_lr {
        sc.call_size = ctxt.target.arch.reg_size
    }
    if graph {
        sc.graph = ({loader::Sym: [StackCheckEdge]})::new()
    }
    return sc
}

function (mutable sc: &StackCheck).sym_name(sym: loader::Sym) -> string {
    when sym is {
        STACK_CHECK_INDIRECT => {
            return "indirect"
        }
        0 => {
            return "leaf"
        }
    }
    return fmt::sprintf("%s<%d>", sc.ldr.sym_name(sym), sc.ldr.sym_version(sym))
}

// StackCheck.check returns the stack height of sym. It populates sc.height and
// sc.graph for sym and every function in its call tree.
function (mutable sc: &StackCheck).check(sym: loader::Sym) -> integer {
    {
        let (h, ok) = sc.height[sym]
        if ok {
            return h as integer
        }
    }
    sc.height[sym] = STACK_CHECK_CYCLE
    let (mutable h, edges) = sc.compute_height(sym, *flag_debug_nosplit or sc.graph != nil)
    if h > STACK_CHECK_CYCLE as integer {
        h = STACK_CHECK_CYCLE as integer
    }
    sc.height[sym] = h as int16
    if sc.graph != nil {
        sc.graph[sym] = edges
    }
    if *flag_debug_nosplit {
        for edge in edges {
            fmt::printf("nosplit: %s +%d", sc.sym_name(sym), edge.growth)
            if edge.target == 0 {
                fmt::printf("\n")
            } else {
                fmt::printf(" -> %s\n", sc.sym_name(edge.target))
            }
        }
    }
    return h
}

// StackCheck.compute_height returns the stack height of sym. If graph is true, it
// also returns the out-edges of sym.
// Caching is applied to this in check. Call check instead of calling
// this directly.
function (mutable sc: &StackCheck).compute_height(sym: loader::Sym, graph: boolean) -> (integer, [StackCheckEdge]) {
    let mutable ldr = sc.ldr
    if sym == sc.morestack {
        return (0, nil)
    }
    if sym == STACK_CHECK_INDIRECT {
        return (sc.call_size, [StackCheckEdge { growth: sc.call_size, target: sc.morestack }])
    }
    if ldr.attr_external(sym) {
        return (0, nil)
    }
    {
        let mutable info = ldr.func_info(sym)
        if not info.valid() {
            return (0, nil)
        }
    }
    let mutable edges: [StackCheckEdge] = nil
    let mutable max_height = 0
    let ctxt = sc.ctxt
    let add_edge = function(growth: integer, target: loader::Sym) {
        if graph {
            edges = edges.appending(StackCheckEdge { growth: growth, target: target })
        }
        let mutable height = growth
        if target != 0 {
            height += sc.check(target)
        }
        if height > max_height {
            max_height = height
        }
    }
    if not ldr.is_no_split(sym) {
        add_edge(sc.call_size, sc.morestack)
        return (max_height, edges)
    }
    let mutable max_local_height = 0
    let mutable relocs = ldr.relocs(sym)
    let mutable ri = 0
    let mutable pcsp = obj::new_pc_iter(ctxt.target.arch.min_lc as uint32)
    {
        pcsp.init(ldr.data(ldr.pcsp(sym)))
        while not pcsp.done {
            let height = pcsp.value as integer
            if height > max_local_height {
                max_local_height = height
            }
            while ri < relocs.count() {
                let mutable r = relocs.at(ri)
                if r.reloc.off() as uint32 >= pcsp.next_pc {
                    break
                }
                let t = r.type()
                if t.is_direct_call() or t == objabi::R_CALLIND {
                    let growth = height + sc.call_size
                    let mutable target: loader::Sym = 0
                    if t == objabi::R_CALLIND {
                        target = STACK_CHECK_INDIRECT
                    } else {
                        target = r.sym()
                    }
                    add_edge(growth, target)
                }
                ri += 1
            }
            pcsp.next()
        }
    }
    if max_local_height > max_height {
        add_edge(max_local_height, 0)
    }
    return (max_height, edges)
}

function (sc: &StackCheck).find_roots() -> [loader::Sym] {
    let mutable nodes = ({loader::Sym: struct {}})::new()
    for k in sc.graph.keys() {
        nodes[k] = struct {}
    }
    let mutable walk: (loader::Sym, loader::Sym) -> (boolean, loader::Sym) = nil
    walk = function(origin: loader::Sym, sym: loader::Sym) -> (boolean, loader::Sym) {
        let mutable cycle: boolean = false
        let mutable lowest: loader::Sym = 0
        {
            let (_, ok) = nodes[sym]
            if not ok {
                return (false, 0)
            }
        }
        nodes.remove(sym)
        if origin == sym {
            return (true, sym)
        }
        for out in sc.graph[sym] {
            {
                let (c, l) = walk(origin, out.target)
                if c {
                    cycle = true
                    if lowest == 0 {
                        lowest = sym
                    }
                    if l < lowest {
                        lowest = l
                    }
                }
            }
        }
        return (cycle, lowest)
    }
    for k in nodes.keys() {
        for out in sc.graph[k] {
            {
                let (cycle, lowest) = walk(k, out.target)
                if cycle {
                    nodes[lowest] = struct {}
                }
            }
        }
    }
    let mutable roots: [loader::Sym] = nil
    for k in nodes.keys() {
        roots = roots.appending(k)
    }
    sort::slice(roots, function(i: integer, j: integer) -> boolean {
        let h1 = sc.height[roots[i]]
        let h2 = sc.height[roots[j]]
        if h1 != h2 {
            return h1 > h2
        }
        return roots[i] < roots[j]
    })
    return roots
}

struct StackCheckChain {
    stack_check_edge: StackCheckEdge,
    printed: boolean,
}

function (mutable sc: &StackCheck).report(sym: loader::Sym, depth: integer, mutable chain: &[StackCheckChain]) {
    let (edges, ok) = sc.graph[sym]
    let is_cycle = not (ok or sym == 0)
    sc.graph.remove(sym)
    for out in edges {
        *chain = (*chain).appending(StackCheckChain { stack_check_edge: out, printed: false })
        sc.report(out.target, depth - out.growth, chain)
        *chain = (*chain)[..<(*chain).length() - 1]
    }
    sc.graph[sym] = edges
    if edges.length() == 0 and (depth < 0 or is_cycle) {
        let mutable indent: string = ""
        for i in 0..<(*chain).length() {
            let mutable ent = &(*chain)[i]
            if ent.printed {
                continue
            }
            ent.printed = true
            if i == 0 {
                fmt::printf("%s\n", sc.sym_name(ent.stack_check_edge.target))
                continue
            }
            indent = strings::repeat("    ", i)
            fmt::print(indent)
            fmt::printf("grows %d bytes", ent.stack_check_edge.growth)
            if ent.stack_check_edge.target == 0 {
            } else {
                fmt::printf(", calls %s", sc.sym_name(ent.stack_check_edge.target))
            }
            fmt::printf("\n")
        }
        if is_cycle {
            fmt::printf("%sinfinite cycle\n", indent)
        } else {
            fmt::printf("%s%d bytes over limit\n", indent, -depth)
        }
    }
}
