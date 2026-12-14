// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/print.go
module ssa

import fmt
import io
import strings
import cmd.internal.hash
import cmd.internal.src
import unsafe as _

//go:linkname print_func cmd/compile/internal/ssa.printFunc
function print_func(mutable f: &Func) {
    f.logf("%s", f)
}

//go:linkname hash_func cmd/compile/internal/ssa.hashFunc
function hash_func(f: &Func) -> [byte] {
    let h = hash::new32()
    let p = StringFuncPrinter { w: h, print_dead: true }
    fprint_func(p, f)
    return h.sum(nil)
}

export function (f: &Func).string() -> string {
    let mutable buf = strings::Builder {}
    let p = StringFuncPrinter { w: &buf, print_dead: true }
    fprint_func(p, f)
    return buf.string()
}

// Func.rewrite_hash returns a hash of f suitable for detecting rewrite cycles.
function (f: &Func).rewrite_hash() -> string {
    let h = hash::new32()
    let p = StringFuncPrinter { w: h, print_dead: false }
    fprint_func(p, f)
    return fmt::sprintf("%x", h.sum(nil))
}

interface FuncPrinter {
    private function header(f: &Func)
    private function start_block(b: &Block, reachable: boolean)
    private function end_block(b: &Block, reachable: boolean)
    private function value(v: &Value, live: boolean)
    private function start_dep_cycle()
    private function end_dep_cycle()
    private function named(n: LocalSlot, vals: [&Value])
}

struct StringFuncPrinter {
    w: io::Writer,
    print_dead: boolean,
}

function (p: StringFuncPrinter).header(f: &Func) {
    fmt::fprint(p.w, f.name)
    fmt::fprint(p.w, " ")
    fmt::fprintln(p.w, f.type)
}

function (p: StringFuncPrinter).start_block(b: &Block, reachable: boolean) {
    if not p.print_dead and not reachable {
        return
    }
    fmt::fprintf(p.w, "  b%d:", b.id)
    if b.preds.length() > 0 {
        io::write_string(p.w, " <-")
        for e in b.preds {
            let pred = e.b
            fmt::fprintf(p.w, " b%d", pred.id)
        }
    }
    if not reachable {
        fmt::fprint(p.w, " DEAD")
    }
    io::write_string(p.w, "\n")
}

function (p: StringFuncPrinter).end_block(mutable b: &Block, reachable: boolean) {
    if not p.print_dead and not reachable {
        return
    }
    fmt::fprintln(p.w, "    " + b.long_string())
}

//go:linkname stmt_string cmd/compile/internal/ssa.StmtString
export function stmt_string(p: src::XPos) -> string {
    let mutable linenumber = "(?) "
    if p.is_known() {
        let mutable pfx = ""
        if p.is_stmt() == src::POS_IS_STMT {
            pfx = "+"
        }
        if p.is_stmt() == src::POS_NOT_STMT {
            pfx = "-"
        }
        linenumber = fmt::sprintf("(%s%d) ", pfx, p.line())
    }
    return linenumber
}

function (p: StringFuncPrinter).value(mutable v: &Value, live: boolean) {
    if not p.print_dead and not live {
        return
    }
    fmt::fprintf(p.w, "    %s", stmt_string(v.pos))
    fmt::fprint(p.w, v.long_string())
    if not live {
        fmt::fprint(p.w, " DEAD")
    }
    fmt::fprintln(p.w)
}

function (p: StringFuncPrinter).start_dep_cycle() {
    fmt::fprintln(p.w, "dependency cycle!")
}

function (p: StringFuncPrinter).end_dep_cycle() {
}

function (p: StringFuncPrinter).named(n: LocalSlot, vals: [&Value]) {
    fmt::fprintf(p.w, "name %s: %v\n", n, vals)
}

//go:linkname fprint_func cmd/compile/internal/ssa.fprintFunc
function fprint_func(p: FuncPrinter, mutable f: &Func) {
    let (reachable, live) = findlive(f)
    defer f.cache.free_bool_slice(live)
    p.header(f)
    let mutable printed = ([boolean])::with_length(f.num_values())
    for b in f.blocks {
        p.start_block(b, reachable[b.id])
        if f.scheduled {
            for v in b.values {
                p.value(v, live[v.id])
                printed[v.id] = true
            }
            p.end_block(b, reachable[b.id])
            continue
        }
        let mutable n = 0
        for v in b.values {
            if v.op != OP_PHI {
                continue
            }
            p.value(v, live[v.id])
            printed[v.id] = true
            n += 1
        }
        while n < b.values.length() {
            let m = n
            label 'outer:
            for v in b.values {
                if printed[v.id] {
                    continue
                }
                for w in v.args {
                    if w != nil and w.block == b and not printed[w.id] {
                        continue 'outer
                    }
                }
                p.value(v, live[v.id])
                printed[v.id] = true
                n += 1
            }
            if m == n {
                p.start_dep_cycle()
                for v in b.values {
                    if printed[v.id] {
                        continue
                    }
                    p.value(v, live[v.id])
                    printed[v.id] = true
                    n += 1
                }
                p.end_dep_cycle()
            }
        }
        p.end_block(b, reachable[b.id])
    }
    for name in f.names {
        p.named(*name, f.named_values[*name])
    }
}
