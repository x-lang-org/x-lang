// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/syntax/compile.go
module syntax

import unicode

// A patchList is a list of instruction pointers that need to be filled in (patched).
// Because the pointers haven't been filled in yet, we can reuse their storage
// to hold the list. It's kind of sleazy, but works well in practice.
// See https://swtch.com/~rsc/regexp/regexp1.html for inspiration.
// These aren't really pointers: they're integers, so we can reinterpret them
// this way without using package unsafe. A value l.head denotes
// p.inst[l.head>>1].Out (l.head&1==0) or .Arg (l.head&1==1).
// head == 0 denotes the empty list, okay because we start every program
// with a fail instruction, so we'll never want to point at its output link.
struct PatchList {
    head: uint32,
    tail: uint32,
}

function make_patch_list(n: uint32) -> PatchList {
    return PatchList { head: n, tail: n }
}

function (l: PatchList).patch(mutable p: &Prog, val: uint32) {
    let mutable head = l.head
    while head != 0 {
        let mutable i = &p.inst[head >> 1]
        if head & 1 == 0 {
            head = i.out
            i.out = val
        } else {
            head = i.arg
            i.arg = val
        }
    }
}

function (l1: PatchList).append(mutable p: &Prog, l2: PatchList) -> PatchList {
    if l1.head == 0 {
        return l2
    }
    if l2.head == 0 {
        return l1
    }
    let mutable i = &p.inst[l1.tail >> 1]
    if l1.tail & 1 == 0 {
        i.out = l2.head
    } else {
        i.arg = l2.head
    }
    return PatchList { head: l1.head, tail: l2.tail }
}

// A frag represents a compiled program fragment.
struct Frag {
    i: uint32,
    out: PatchList,
    nullable: boolean,
}

struct Compiler {
    p: &Prog,
}

// compile compiles the regexp into a program to be executed.
// The regexp should have been simplified already (returned from re.Simplify).
export function compile(re: &Regexp) -> (&Prog, Error) {
    let mutable c = Compiler {}
    c.init()
    let f = c.compile(re)
    f.out.patch(c.p, c.inst(INST_MATCH).i)
    c.p.start = f.i as integer
    return (c.p, nil)
}

function (mutable c: &Compiler).init() {
    c.p = &Prog {}
    c.p.num_cap = 2
    c.inst(INST_FAIL)
}

let any_rune_not_nl: [character] = [0, '\n' - 1, '\n' + 1, unicode::MAX_RUNE]

let any_rune: [character] = [0, unicode::MAX_RUNE]

function (mutable c: &Compiler).compile(re: &Regexp) -> Frag {
    when re.op is {
        OP_NO_MATCH => {
            return c.fail()
        }
        OP_EMPTY_MATCH => {
            return c.nop()
        }
        OP_LITERAL => {
            if re.rune.length() == 0 {
                return c.nop()
            }
            let mutable f = Frag {}
            for j in 0..<re.rune.length() {
                let f1 = c.rune(re.rune[j..<j + 1], re.flags)
                if j == 0 {
                    f = f1
                } else {
                    f = c.cat(f, f1)
                }
            }
            return f
        }
        OP_CHAR_CLASS => {
            return c.rune(re.rune, re.flags)
        }
        OP_ANY_CHAR_NOT_NL => {
            return c.rune(any_rune_not_nl, 0)
        }
        OP_ANY_CHAR => {
            return c.rune(any_rune, 0)
        }
        OP_BEGIN_LINE => {
            return c.empty(EMPTY_BEGIN_LINE)
        }
        OP_END_LINE => {
            return c.empty(EMPTY_END_LINE)
        }
        OP_BEGIN_TEXT => {
            return c.empty(EMPTY_BEGIN_TEXT)
        }
        OP_END_TEXT => {
            return c.empty(EMPTY_END_TEXT)
        }
        OP_WORD_BOUNDARY => {
            return c.empty(EMPTY_WORD_BOUNDARY)
        }
        OP_NO_WORD_BOUNDARY => {
            return c.empty(EMPTY_NO_WORD_BOUNDARY)
        }
        OP_CAPTURE => {
            let bra = c.cap((re.cap << 1) as uint32)
            let sub = c.compile(re.sub[0])
            let ket = c.cap(((re.cap << 1) | 1) as uint32)
            return c.cat(c.cat(bra, sub), ket)
        }
        OP_STAR => {
            return c.star(c.compile(re.sub[0]), re.flags & NON_GREEDY != 0)
        }
        OP_PLUS => {
            return c.plus(c.compile(re.sub[0]), re.flags & NON_GREEDY != 0)
        }
        OP_QUEST => {
            return c.quest(c.compile(re.sub[0]), re.flags & NON_GREEDY != 0)
        }
        OP_CONCAT => {
            if re.sub.length() == 0 {
                return c.nop()
            }
            let mutable f = Frag {}
            for (i, sub) in re.sub {
                if i == 0 {
                    f = c.compile(sub)
                } else {
                    f = c.cat(f, c.compile(sub))
                }
            }
            return f
        }
        OP_ALTERNATE => {
            let mutable f = Frag {}
            for sub in re.sub {
                f = c.alt(f, c.compile(sub))
            }
            return f
        }
    }
    panic("regexp: unhandled case in compile")
}

function (mutable c: &Compiler).inst(op: InstOp) -> Frag {
    let f = Frag { i: c.p.inst.length() as uint32, nullable: true }
    c.p.inst = c.p.inst.appending(Inst { op: op })
    return f
}

function (mutable c: &Compiler).nop() -> Frag {
    let mutable f = c.inst(INST_NOP)
    f.out = make_patch_list(f.i << 1)
    return f
}

function (c: &Compiler).fail() -> Frag {
    return Frag {}
}

function (mutable c: &Compiler).cap(arg: uint32) -> Frag {
    let mutable f = c.inst(INST_CAPTURE)
    f.out = make_patch_list(f.i << 1)
    c.p.inst[f.i].arg = arg
    if c.p.num_cap < (arg as integer) + 1 {
        c.p.num_cap = (arg as integer) + 1
    }
    return f
}

function (c: &Compiler).cat(f1: Frag, f2: Frag) -> Frag {
    if f1.i == 0 or f2.i == 0 {
        return Frag {}
    }
    f1.out.patch(c.p, f2.i)
    return Frag { i: f1.i, out: f2.out, nullable: f1.nullable and f2.nullable }
}

function (mutable c: &Compiler).alt(f1: Frag, f2: Frag) -> Frag {
    if f1.i == 0 {
        return f2
    }
    if f2.i == 0 {
        return f1
    }
    let mutable f = c.inst(INST_ALT)
    let mutable i = &c.p.inst[f.i]
    i.out = f1.i
    i.arg = f2.i
    f.out = f1.out.append(c.p, f2.out)
    f.nullable = f1.nullable or f2.nullable
    return f
}

function (mutable c: &Compiler).quest(f1: Frag, nongreedy: boolean) -> Frag {
    let mutable f = c.inst(INST_ALT)
    let mutable i = &c.p.inst[f.i]
    if nongreedy {
        i.arg = f1.i
        f.out = make_patch_list(f.i << 1)
    } else {
        i.out = f1.i
        f.out = make_patch_list((f.i << 1) | 1)
    }
    f.out = f.out.append(c.p, f1.out)
    return f
}

// Compiler.loop returns the fragment for the main loop of a plus or star.
// For plus, it can be used after changing the entry to f1.i.
// For star, it can be used directly when f1 can't match an empty string.
// (When f1 can match an empty string, f1* must be implemented as (f1+)?
// to get the priority match order correct.)
function (mutable c: &Compiler).loop(f1: Frag, nongreedy: boolean) -> Frag {
    let mutable f = c.inst(INST_ALT)
    let mutable i = &c.p.inst[f.i]
    if nongreedy {
        i.arg = f1.i
        f.out = make_patch_list(f.i << 1)
    } else {
        i.out = f1.i
        f.out = make_patch_list((f.i << 1) | 1)
    }
    f1.out.patch(c.p, f.i)
    return f
}

function (mutable c: &Compiler).star(f1: Frag, nongreedy: boolean) -> Frag {
    if f1.nullable {
        return c.quest(c.plus(f1, nongreedy), nongreedy)
    }
    return c.loop(f1, nongreedy)
}

function (mutable c: &Compiler).plus(f1: Frag, nongreedy: boolean) -> Frag {
    return Frag { i: f1.i, out: c.loop(f1, nongreedy).out, nullable: f1.nullable }
}

function (mutable c: &Compiler).empty(op: EmptyOp) -> Frag {
    let mutable f = c.inst(INST_EMPTY_WIDTH)
    c.p.inst[f.i].arg = op as uint32
    f.out = make_patch_list(f.i << 1)
    return f
}

function (mutable c: &Compiler).rune(r: [character], mutable flags: Flags) -> Frag {
    let mutable f = c.inst(INST_RUNE)
    f.nullable = false
    let mutable i = &c.p.inst[f.i]
    i.rune = r
    flags &= FOLD_CASE
    if r.length() != 1 or unicode::simple_fold(r[0]) == r[0] {
        flags &= ~(FOLD_CASE as Flags)
    }
    i.arg = flags as uint32
    f.out = make_patch_list(f.i << 1)
    when {
        flags & FOLD_CASE == 0 and (r.length() == 1 or (r.length() == 2 and r[0] == r[1])) => {
            i.op = INST_RUNE1
        }
        r.length() == 2 and r[0] == 0 and r[1] == unicode::MAX_RUNE => {
            i.op = INST_RUNE_ANY
        }
        r.length() == 4 and r[0] == 0 and r[1] == '\n' - 1 and r[2] == '\n' + 1 and r[3] == unicode::MAX_RUNE => {
            i.op = INST_RUNE_ANY_NOT_NL
        }
    }
    return f
}
