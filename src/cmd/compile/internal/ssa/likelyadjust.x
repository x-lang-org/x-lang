// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/likelyadjust.go
module ssa

import fmt
import unsafe as _

struct Loop {
    header: &Block,
    outer: &Loop,
    n_blocks: int32,
    depth: int16,
    is_inner: boolean,
    contains_unavoidable_call: boolean,
}

// SparseTree.outerinner records that outer contains inner
function (sdom: SparseTree).outerinner(mutable outer: &Loop, mutable inner: &Loop) {
    let mutable oldouter = inner.outer
    while oldouter != nil and sdom.is_ancestor(outer.header, oldouter.header) {
        inner = oldouter
        oldouter = inner.outer
    }
    if outer == oldouter {
        return
    }
    if oldouter != nil {
        sdom.outerinner(oldouter, outer)
    }
    inner.outer = outer
    outer.is_inner = false
}

struct Loopnest {
    f: &Func,
    b2l: [&Loop],
    po: [&Block],
    sdom: SparseTree,
    loops: [&Loop],
    has_irreducible: boolean,
}

const BL_DEFAULT = 0

const BL_MIN = BL_DEFAULT

const BL_CALL = 1

const BL_RET = 2

const BL_EXIT = 3

let bllikelies = ([string; 4]) { "default", "call", "ret", "exit" }

//go:linkname describe_prediction_agrees cmd/compile/internal/ssa.describePredictionAgrees
function describe_prediction_agrees(b: &Block, prediction: BranchPrediction) -> string {
    let mutable s = ""
    if prediction == b.likely {
        s = " (agrees with previous)"
    } else if b.likely != BRANCH_UNKNOWN {
        s = " (disagrees with previous, ignored)"
    }
    return s
}

//go:linkname describe_branch_prediction cmd/compile/internal/ssa.describeBranchPrediction
function describe_branch_prediction(mutable f: &Func, b: &Block, likely: int8, negate: int8, prediction: BranchPrediction) {
    f.warnl(b.pos, "Branch prediction rule %s < %s%s", bllikelies[likely - BL_MIN], bllikelies[negate - BL_MIN], describe_prediction_agrees(b, prediction))
}

function likelyadjust(mutable f: &Func) {
    let mutable certain = f.cache.alloc_int8_slice(f.num_blocks())
    defer f.cache.free_int8_slice(certain)
    let mutable local = f.cache.alloc_int8_slice(f.num_blocks())
    defer f.cache.free_int8_slice(local)
    let po = f.postorder_inner()
    let nest = f.loopnest()
    let b2l = nest.b2l
    for b in po {
        when b.kind is {
            BLOCK_EXIT => {
                local[b.id] = BL_EXIT
                certain[b.id] = BL_EXIT
            }
            BLOCK_RET | BLOCK_RET_JMP => {
                local[b.id] = BL_RET
                certain[b.id] = BL_RET
            }
            BLOCK_DEFER => {
                local[b.id] = BL_CALL
                certain[b.id] = max(BL_CALL, certain[b.succs[0].b.id])
            }
            _ => {
                if b.succs.length() == 1 {
                    certain[b.id] = certain[b.succs[0].b.id]
                } else if b.succs.length() == 2 {
                    let b0 = b.succs[0].b.id
                    let b1 = b.succs[1].b.id
                    certain[b.id] = min(certain[b0], certain[b1])
                    let l = b2l[b.id]
                    let l0 = b2l[b0]
                    let l1 = b2l[b1]
                    let mutable prediction = b.likely
                    if l != nil and l0 != l1 {
                        let mutable noprediction = false
                        when {
                            l1 == nil => {
                                prediction = BRANCH_LIKELY
                            }
                            l0 == nil => {
                                prediction = BRANCH_UNLIKELY
                            }
                            l == l0 => {
                                prediction = BRANCH_LIKELY
                            }
                            l == l1 => {
                                prediction = BRANCH_UNLIKELY
                            }
                            _ => {
                                noprediction = true
                            }
                        }
                        if f.pass.debug > 0 and not noprediction {
                            f.warnl(b.pos, "Branch prediction rule stay in loop%s", describe_prediction_agrees(b, prediction))
                        }
                    } else {
                        if certain[b1] > certain[b0] {
                            prediction = BRANCH_LIKELY
                            if f.pass.debug > 0 {
                                describe_branch_prediction(f, b, certain[b0], certain[b1], prediction)
                            }
                        } else if certain[b0] > certain[b1] {
                            prediction = BRANCH_UNLIKELY
                            if f.pass.debug > 0 {
                                describe_branch_prediction(f, b, certain[b1], certain[b0], prediction)
                            }
                        } else if local[b1] > local[b0] {
                            prediction = BRANCH_LIKELY
                            if f.pass.debug > 0 {
                                describe_branch_prediction(f, b, local[b0], local[b1], prediction)
                            }
                        } else if local[b0] > local[b1] {
                            prediction = BRANCH_UNLIKELY
                            if f.pass.debug > 0 {
                                describe_branch_prediction(f, b, local[b1], local[b0], prediction)
                            }
                        }
                    }
                    if b.likely != prediction {
                        if b.likely == BRANCH_UNKNOWN {
                            b.likely = prediction
                        }
                    }
                }
                for v in b.values {
                    if opcode_table[v.op].call {
                        local[b.id] = BL_CALL
                        certain[b.id] = max(BL_CALL, certain[b.succs[0].b.id])
                        break
                    }
                }
            }
        }
        if f.pass.debug > 2 {
            f.warnl(b.pos, "BP: Block %s, local=%s, certain=%s", b, bllikelies[local[b.id] - BL_MIN], bllikelies[certain[b.id] - BL_MIN])
        }
    }
}

export function (l: &Loop).string() -> string {
    return fmt::sprintf("hdr:%s", l.header)
}

export function (mutable l: &Loop).long_string() -> string {
    let mutable i = ""
    let mutable o = ""
    if l.is_inner {
        i = ", INNER"
    }
    if l.outer != nil {
        o = ", o=" + l.outer.header.string()
    }
    return fmt::sprintf("hdr:%s%s%s", l.header, i, o)
}

function (mutable l: &Loop).is_within_or_eq(ll: &Loop) -> boolean {
    if ll == nil {
        return true
    }
    while l != nil {
        if l == ll {
            return true
        }
        l = l.outer
    }
    return false
}

// Loop.nearest_outer_loop returns the outer loop of loop most nearly
// containing block b; the header must dominate b.  loop itself
// is assumed to not be that loop. For acceptable performance,
// we're relying on loop nests to not be terribly deep.
function (l: &Loop).nearest_outer_loop(sdom: SparseTree, b: &Block) -> &Loop {
    let mutable o: &Loop = nil
    {
        o = l.outer
        while o != nil and not sdom.is_ancestor_eq(o.header, b) {
            o = o.outer
        }
    }
    return o
}

function loopnestfor(mutable f: &Func) -> &Loopnest {
    let po = f.postorder_inner()
    let sdom = f.sdom()
    let mutable b2l = ([&Loop])::with_length(f.num_blocks())
    let mutable loops = ([&Loop])::with_length(0)
    let mutable visited = f.cache.alloc_bool_slice(f.num_blocks())
    defer f.cache.free_bool_slice(visited)
    let mutable saw_irred = false
    if f.pass.debug > 2 {
        fmt::printf("loop finding in %s\n", f.name)
    }
    for b in po {
        if f.pass != nil and f.pass.debug > 3 {
            fmt::printf("loop finding at %s\n", b)
        }
        let mutable innermost: &Loop = nil
        for e in b.succs {
            let mutable bb = e.b
            let mutable l = b2l[bb.id]
            if sdom.is_ancestor_eq(bb, b) {
                if f.pass != nil and f.pass.debug > 4 {
                    fmt::printf("loop finding    succ %s of %s is header\n", bb.string(), b.string())
                }
                if l == nil {
                    l = &Loop { header: bb, is_inner: true }
                    loops = loops.appending(l)
                    b2l[bb.id] = l
                }
            } else if not visited[bb.id] {
                saw_irred = true
                if f.pass != nil and f.pass.debug > 4 {
                    fmt::printf("loop finding    succ %s of %s is IRRED, in %s\n", bb.string(), b.string(), f.name)
                }
            } else if l != nil {
                if not sdom.is_ancestor_eq(l.header, b) {
                    l = l.nearest_outer_loop(sdom, b)
                }
                if f.pass != nil and f.pass.debug > 4 {
                    if l == nil {
                        fmt::printf("loop finding    succ %s of %s has no loop\n", bb.string(), b.string())
                    } else {
                        fmt::printf("loop finding    succ %s of %s provides loop with header %s\n", bb.string(), b.string(), l.header.string())
                    }
                }
            } else {
                if f.pass != nil and f.pass.debug > 4 {
                    fmt::printf("loop finding    succ %s of %s has no loop\n", bb.string(), b.string())
                }
            }
            if l == nil or innermost == l {
                continue
            }
            if innermost == nil {
                innermost = l
                continue
            }
            if sdom.is_ancestor(innermost.header, l.header) {
                sdom.outerinner(innermost, l)
                innermost = l
            } else if sdom.is_ancestor(l.header, innermost.header) {
                sdom.outerinner(l, innermost)
            }
        }
        if innermost != nil {
            b2l[b.id] = innermost
            innermost.n_blocks += 1
        }
        visited[b.id] = true
    }
    for l in loops {
        if l.depth != 0 {
            continue
        }
        let mutable d = 0 as int16
        {
            let mutable x = l
            while x != nil {
                if x.depth != 0 {
                    d += x.depth
                    break
                }
                d += 1
                x = x.outer
            }
        }
        {
            let mutable x = l
            while x != nil {
                if x.depth != 0 {
                    break
                }
                x.depth = d
                d -= 1
                x = x.outer
            }
        }
    }
    for l in loops {
        let mutable want = 1 as int16
        if l.outer != nil {
            want = l.outer.depth + 1
        }
        if l.depth != want {
            l.header.fatalf("bad depth calculation for loop %s: got %d want %d", l.header, l.depth, want)
        }
    }
    let ln = &Loopnest { f: f, b2l: b2l, po: po, sdom: sdom, loops: loops, has_irreducible: saw_irred }
    if f.pass != nil and f.pass.stats > 0 and loops.length() > 0 {
        for l in loops {
            let mutable inner = 0
            if l.is_inner {
                inner += 1
            }
            f.log_stat("loopstats in " + f.name + ":", l.depth, "depth", inner, "is_inner", l.n_blocks, "n_blocks")
        }
    }
    if f.pass != nil and f.pass.debug > 1 and loops.length() > 0 {
        fmt::printf("Loops in %s:\n", f.name)
        for l in loops {
            fmt::printf("%s, b=", l.long_string())
            for b in f.blocks {
                if b2l[b.id] == l {
                    fmt::printf(" %s", b)
                }
            }
            fmt::print("\n")
        }
        fmt::printf("Nonloop blocks in %s:", f.name)
        for b in f.blocks {
            if b2l[b.id] == nil {
                fmt::printf(" %s", b)
            }
        }
        fmt::print("\n")
    }
    return ln
}

// Loopnest.depth returns the loop nesting level of block b.
function (ln: &Loopnest).depth(b: ID) -> int16 {
    {
        let l = ln.b2l[b]
        if l != nil {
            return l.depth
        }
    }
    return 0
}
