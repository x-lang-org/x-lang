// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/internal/gen/gen.go
module gen

import container.heap
import encoding.binary
import fmt
import hash.maphash
import io
import log
import os
import reflect
import strings
import unsafe as _

const LOG_COMPILE = true

function fatalf(f: string, args: [any]...) {
    panic(fmt::sprintf(f, args...))
}

export struct File {
    w: io::Writer,
    funcs: [&Func],
    consts: [FileConst],
}

//go:linkname new_file internal/runtime/gc/internal/gen.NewFile
export function new_file(w: io::Writer) -> &File {
    return &File { w: w }
}

export function (mutable f: &File).add_func(fn: &Func) {
    f.funcs = f.funcs.appending(fn)
}

struct FileConst {
    name: string,
    data: any,
}

export function (mutable f: &File).add_const(name: string, data: any) {
    f.consts = f.consts.appending(FileConst { name: name, data: data })
}

export struct Func {
    name: string,
    n_args: integer,
    id_gen: integer,
    ops: [&Op],
}

//go:linkname new_func internal/runtime/gc/internal/gen.NewFunc
export function new_func(name: string) -> &Func {
    let fn = &Func { name: name }
    return fn
}

// Func.attach adds x to fn's op list. If x has any unattached arguments, this adds
// those first (recursively).
function (mutable fn: &Func).attach(mutable x: &Op) {
    for arg in x.args {
        let arg_fn = arg.fn
        if arg_fn == nil {
            fn.attach(arg)
        } else if arg_fn != fn {
            panic("ops from different functions")
        }
    }
    x.fn = fn
    x.id = fn.id_gen
    fn.id_gen += 1
    fn.ops = fn.ops.appending(x)
}

export function arg<W: Wrap<T>, T: Word>(mutable fn: &Func) -> T {
    let loc = LocReg { cls: REG_CLASS_GP, reg_field: fn.n_args }
    fn.n_args += 1
    let x: W = W::zero()
    let o = &Op { op: "arg", kind: x.kind(), c: loc }
    fn.attach(o)
    return x.wrap(o)
}

//go:linkname ret_val internal/runtime/gc/internal/gen.Return
export function ret_val(results: [Value]...) {
    let mutable args = ([&Op])::with_length(results.length())
    for (i, res) in results {
        args[i] = res.get_op()
    }
    let mutable x = Void {}
    x.val_any.init_op(&Op { op: "return", kind: void_kind, args: args })
}

struct Op {
    op: string,
    kind: &Kind,
    args: [&Op],
    id: integer,
    fn: &Func,
    c: any,
    name: string,
}

export function (o: &Op).string() -> string {
    return fmt::sprintf("v%02d", o.id)
}

function imm(val: any) -> &Op {
    return &Op { op: "imm", c: val }
}

function (o: &Op).equal_no_name(o2: &Op) -> boolean {
    if o.op != o2.op or o.c != o2.c or o.args.length() != o2.args.length() {
        return false
    }
    for (i, arg) in o.args {
        if o2.args[i] != arg {
            return false
        }
    }
    return true
}

function (o: &Op).write(w: io::Writer) {
    fmt::fprintf(w, "v%02d = %s", o.id, o.op)
    for arg in o.args {
        fmt::fprintf(w, " v%02d", arg.id)
    }
    if o.c != nil {
        fmt::fprintf(w, " %v", o.c)
    }
    if o.name != "" {
        fmt::fprintf(w, " %q", o.name)
    }
    if o.kind != nil {
        fmt::fprintf(w, " [%s]", o.kind.typ)
    }
    fmt::fprintf(w, "\n")
}

function (fn: &Func).write(w: io::Writer) {
    fmt::fprintf(w, "FUNC %s\n", fn.name)
    for op in fn.ops {
        op.write(w)
    }
}

export function (mutable f: &File).compile() {
    fmt::fprintf(f.w, "#include \"go_asm.h\"\n#include \"textflag.h\"\n\n")
    for c in f.consts {
        f.emit_const(c.name, c.data)
    }
    let trace = function(mutable fn: &Func, step: string) {
        if not LOG_COMPILE {
            return
        }
        log::printf("## Compiling %s: %s", fn.name, step)
        fn.write(os::stderr)
    }
    for fn in f.funcs {
        trace(fn, "initial")
        loop {
            if fn.cse() {
                trace(fn, "post cse")
                continue
            }
            if fn.deadcode() {
                trace(fn, "post deadcode")
                continue
            }
            break
        }
        fn.add_loads()
        trace(fn, "post addLoads")
        fn.schedule()
        trace(fn, "post schedule")
        let locs = fn.assign_locs()
        fn.emit(f, locs)
    }
}

// Func.cse performs common subexpression elimination.
function (fn: &Func).cse() -> boolean {
    let mutable hashes = ({&Op: uint64})::new()
    let mutable h = maphash::Hash {}
    let bbuf: [byte; 8] = ([byte; 8])::zero()
    for op in fn.ops {
        h.reset()
        h.write_string(op.op)
        for arg in op.args {
            {
                let (_, ok) = hashes[arg]
                if not ok {
                    panic("ops not in dependency order")
                }
            }
            binary::native_endian.put_uint64(bbuf[..], hashes[arg])
            h.write(bbuf[..])
        }
        hashes[op] = h.sum64()
    }
    let mutable canon = ({uint64: [&Op]})::new()
    let lookup = function(mutable o: &Op) -> &Op {
        let hash = hashes[o]
        for o2 in canon[hash] {
            if o.equal_no_name(o2) {
                return o2
            }
        }
        canon[hash] = canon[hash].appending(o)
        return o
    }
    let mutable dirty = false
    for op in fn.ops {
        for (i, arg) in op.args {
            let new_arg = lookup(arg)
            if arg != new_arg {
                dirty = true
                op.args[i] = new_arg
            }
        }
    }
    return dirty
}

// Func.deadcode eliminates unused ops.
function (mutable fn: &Func).deadcode() -> boolean {
    let mutable marks = ({&Op: boolean})::new()
    let mutable mark: (&Op) -> unit = nil
    mark = function(o: &Op) {
        if marks[o] {
            return
        }
        marks[o] = true
        for arg in o.args {
            mark(arg)
        }
    }
    for op in fn.ops {
        when op.op is {
            "return" => {
                mark(op)
            }
        }
    }
    if marks.length() == fn.ops.length() {
        return false
    }
    let mutable new_ops = ([&Op])::with_capacity(marks.length())
    for op in fn.ops {
        if marks[op] {
            new_ops = new_ops.appending(op)
        }
    }
    fn.ops = new_ops
    return true
}

//go:linkname can_mem internal/runtime/gc/internal/gen.canMem
// can_mem is a map from operation to a bitmap of which arguments can use a
// direct memory reference.
let can_mem = {
    "VPERMB": 1 << 0,
    "VPERMI2B": 1 << 0,
    "VPERMT2B": 1 << 0,
    "VGF2P8AFFINEQB": 1 << 0,
    "VPORQ": 1 << 0,
    "VPSUBQ": 1 << 0,
    "VPSHUFBITQMB": 1 << 0,
}

// Func.add_loads inserts load ops for ops that can't take memory inputs directly.
function (mutable fn: &Func).add_loads() {
    let n_refs = fn.op_refs()
    let mutable loads = ({&Op: &Op})::new()
    for o in fn.ops {
        let can_mask = can_mem[o.op]
        for (i, arg) in o.args {
            if arg.op == "deref" or arg.op == "const" {
                if can_mask & (1 << i) == 0 or n_refs[arg] > 1 {
                    let (mutable load, ok) = loads[arg]
                    if not ok {
                        load = make_load(arg)
                        fn.attach(load)
                        loads[arg] = load
                    }
                    o.args[i] = load
                }
            }
        }
    }
}

function (fn: &Func).op_refs() -> {&Op: integer} {
    let mutable refs = ({&Op: integer})::new()
    for o1 in fn.ops {
        for arg in o1.args {
            refs[arg] += 1
        }
    }
    return refs
}

//go:linkname make_load internal/runtime/gc/internal/gen.makeLoad
function make_load(deref: &Op) -> &Op {
    let mutable inst: string = ""
    when deref.kind.reg is {
        REG_CLASS_GP => {
            inst = "MOVQ"
        }
        REG_CLASS_Z => {
            inst = "VMOVDQU64"
        }
        _ => {
            fatalf("don't know how to load %v", deref.kind.reg)
        }
    }
    return &Op { op: inst, kind: deref.kind, args: [deref] }
}

type OpHeap = [&Op]

export function (h: OpHeap).len() -> integer {
    return h.length()
}

export function (mutable h: OpHeap).swap(i: integer, j: integer) {
    (h[i], h[j]) = (h[j], h[i])
}

export function (h: OpHeap).less(i: integer, j: integer) -> boolean {
    let priority = function(o: &Op) -> integer {
        if o.op == "deref" or o.op == "const" {
            return 1
        }
        if o.args.length() > 0 and (o.args[0].op == "deref" or o.args[0].op == "const") {
            return 2
        }
        return 100
    }
    {
        let p1 = priority(h[i])
        let p2 = priority(h[j])
        if p1 != p2 {
            return p1 < p2
        }
    }
    return h[i].id < h[j].id
}

export function (mutable h: &OpHeap).push(x: any) {
    *h = (*h).appending(assert_as<&Op>(x))
}

export function (mutable h: &OpHeap).pop() -> any {
    let old = *h
    let n = old.length()
    let x = old[n - 1]
    *h = old[0..<n - 1]
    return x
}

// Func.schedule ensures fn's ops are in dependency order.
function (mutable fn: &Func).schedule() {
    let mutable missing = ({&Op: integer})::new()
    let mutable uses = ({&Op: [&Op]})::new()
    let mutable h: OpHeap = nil
    for op in fn.ops {
        if op.args.length() == 0 {
            h = h.appending(op)
        } else {
            missing[op] = op.args.length()
        }
        for arg in op.args {
            uses[arg] = uses[arg].appending(op)
        }
    }
    heap::init(&h)
    let mutable new_ops = ([&Op])::with_capacity(fn.ops.length())
    while h.length() > 0 {
        if false {
            log::printf("schedule: %s", h)
        }
        let top = h[0]
        new_ops = new_ops.appending(top)
        heap::pop(&h)
        for o in uses[top] {
            missing[o] -= 1
            if missing[o] == 0 {
                heap::push(&h, o)
            }
        }
    }
    if new_ops.length() != fn.ops.length() {
        log::print("schedule didn't schedule all ops")
        log::print("before:")
        fn.write(os::stderr)
        fn.ops = new_ops
        log::print("after:")
        fn.write(os::stderr)
        log::fatal("bad schedule")
    }
    fn.ops = new_ops
}

function (fn: &Func).emit(mutable f: &File, locs: {&Op: Loc}) {
    let w = f.w
    for o in fn.ops {
        if o.op == "const" {
            let name = (assert_as<LocMem>(locs[o])).name
            f.emit_const(name, o.c)
        }
    }
    fmt::fprintf(w, "TEXT %s(SB), NOSPLIT, $0-0\n", fn.name)
    for o in fn.ops {
        when o.op is {
            "const" | "arg" | "return" | "deref" | "imm" => {
                continue
            }
        }
        when o.op is {
            "addConst" => {
                fatalf("addConst not lowered")
            }
        }
        let mutable op_name = o.op
        op_name = strings::trim_suffix(op_name, ".mask")
        fmt::fprintf(w, "\t%s", op_name)
        if o.op == "VGF2P8AFFINEQB" {
            fmt::fprintf(w, " $0,")
        }
        for (i, arg) in o.args {
            if i == 0 {
                fmt::fprintf(w, " ")
            } else {
                fmt::fprintf(w, ", ")
            }
            if arg.op == "imm" {
                fmt::fprintf(w, "$0x%x", arg.c)
            } else {
                fmt::fprint(w, locs[arg].loc_string())
            }
        }
        {
            let (_, ok) = op_rmw[o.op]
            if ok {
            } else {
                fmt::fprintf(w, ", %s", locs[o].loc_string())
            }
        }
        fmt::fprintf(w, "\n")
    }
    fmt::fprintf(w, "\tRET\n")
    fmt::fprintf(w, "\n")
}

function (f: &File).emit_const(name: string, data: any) {
    when data is {
        [&Func] as data => {
            fmt::fprintf(f.w, "GLOBL %s(SB), RODATA, $%#x\n", name, data.length() * 8)
            for (i, fn) in data {
                fmt::fprintf(f.w, "DATA  %s+%#02x(SB)/8, ", name, 8 * i)
                if fn == nil {
                    fmt::fprintf(f.w, "$0\n")
                } else {
                    fmt::fprintf(f.w, "$%s(SB)\n", fn.name)
                }
            }
            fmt::fprintf(f.w, "\n")
            return
        }
    }
    let rv = reflect::value_of(data)
    let sz = rv.type().elem().size() as integer
    fmt::fprintf(f.w, "GLOBL %s(SB), RODATA, $%#x\n", name, rv.len() * sz)
    {
        let mutable wi = 0
        while wi < sz * rv.len() / 8 {
            let mutable word: uint64 = 0
            {
                let mutable j = 0
                while j < 8 / sz {
                    let d = rv.index(wi * 8 / sz + j).uint()
                    word |= d << (j * sz * 8)
                    j += 1
                }
            }
            fmt::fprintf(f.w, "DATA  %s+%#02x(SB)/8, $%#016x\n", name, 8 * wi, word)
            wi += 1
        }
    }
    fmt::fprintf(f.w, "\n")
}
