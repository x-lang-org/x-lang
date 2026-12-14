// Derived from Inferno utils/6c/txt.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6c/txt.c
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/compile/internal/objw/prog.go
module objw

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.internal.obj
import cmd.internal.src
import internal.abi

let shared_prog_array = &([obj::Prog; 10000])::zero()

// new_progs returns a new Progs for fn.
// worker indicates which of the backend workers will use the Progs.
export function new_progs(mutable fn: &ir::Func, worker: integer) -> &Progs {
    let mutable pp = &Progs {}
    if base::ctxt.can_reuse_progs() {
        let sz = shared_prog_array.length() / base::flag.lower_c
        pp.cache = shared_prog_array[sz * worker..<sz * (worker + 1)]
    }
    pp.cur_func = fn
    pp.next = pp.new_prog()
    pp.clear(pp.next)
    pp.pos = fn.mini_node.pos()
    pp.set_text(fn)
    pp.prev_live = -1
    pp.next_live = pp.prev_live
    pp.next_unsafe = pp.prev_unsafe
    return pp
}

// Progs accumulates Progs for a function and converts them into machine code.
export struct Progs {
    export text: &obj::Prog,
    export next: &obj::Prog,
    export pc: int64,
    export pos: src::XPos,
    export cur_func: &ir::Func,
    export cache: [obj::Prog],
    export cache_index: integer,
    export next_live: StackMapIndex,
    export prev_live: StackMapIndex,
    export next_unsafe: boolean,
    export prev_unsafe: boolean,
}

export type StackMapIndex = integer

// STACK_MAP_DONT_CARE indicates that the stack map index at a Value
// doesn't matter.
// This is a sentinel value that should never be emitted to the PCDATA
// stream. We use -1000 because that's obviously never a valid stack
// index (but -1 is).
export const STACK_MAP_DONT_CARE: StackMapIndex = -1000

export function (s: StackMapIndex).stack_map_valid() -> boolean {
    return s != STACK_MAP_DONT_CARE
}

export function (mutable pp: &Progs).new_prog() -> &obj::Prog {
    let mutable p: &obj::Prog = nil
    if pp.cache_index < pp.cache.length() {
        p = &pp.cache[pp.cache_index]
        pp.cache_index += 1
    } else {
        p = &obj::Prog {}
    }
    p.ctxt = base::ctxt
    return p
}

// Progs.flush converts from pp to machine code.
export function (pp: &Progs).flush() {
    let plist = &obj::Plist { firstpc: pp.text, curfn: pp.cur_func }
    obj::flushplist(base::ctxt, plist, pp.new_prog)
}

// Progs.free clears pp and any associated resources.
export function (mutable pp: &Progs).free() {
    if base::ctxt.can_reuse_progs() {
        pp.cache[..<pp.cache_index].clear()
    }
    *pp = Progs {}
}

// Progs.prog adds a Prog with instruction As to pp.
export function (mutable pp: &Progs).prog(as: obj::As) -> &obj::Prog {
    if pp.next_live != STACK_MAP_DONT_CARE and pp.next_live != pp.prev_live {
        let idx = pp.next_live
        pp.prev_live = idx
        let mutable p = pp.prog(obj::APCDATA)
        p.from.set_const(abi::PCDATA_STACK_MAP_INDEX)
        p.to.set_const(idx as int64)
    }
    if pp.next_unsafe != pp.prev_unsafe {
        pp.prev_unsafe = pp.next_unsafe
        let mutable p = pp.prog(obj::APCDATA)
        p.from.set_const(abi::PCDATA_UNSAFE_POINT)
        if pp.next_unsafe {
            p.to.set_const(abi::UNSAFE_POINT_UNSAFE)
        } else {
            p.to.set_const(abi::UNSAFE_POINT_SAFE)
        }
    }
    let mutable p = pp.next
    pp.next = pp.new_prog()
    pp.clear(pp.next)
    p.link = pp.next
    if not pp.pos.is_known() and base::flag.k != 0 {
        base::warn("prog: unknown position (line 0)")
    }
    p.as = as
    p.pos = pp.pos
    if pp.pos.lico.is_stmt() == src::POS_IS_STMT {
        if loses_stmt_mark(as) {
            return p
        }
        pp.pos = pp.pos.with_not_stmt()
    }
    return p
}

export function (mutable pp: &Progs).clear(mutable p: &obj::Prog) {
    obj::nopout(p)
    p.as = obj::AEND
    p.pc = pp.pc
    pp.pc += 1
}

export function (mutable pp: &Progs).append(mutable p: &obj::Prog, as: obj::As, ftype: obj::AddrType, freg: int16, foffset: int64, ttype: obj::AddrType, treg: int16, toffset: int64) -> &obj::Prog {
    let mutable q = pp.new_prog()
    pp.clear(q)
    q.as = as
    q.pos = p.pos
    q.from.type = ftype
    q.from.reg = freg
    q.from.offset = foffset
    q.to.type = ttype
    q.to.reg = treg
    q.to.offset = toffset
    q.link = p.link
    p.link = q
    return q
}

export function (mutable pp: &Progs).set_text(mutable fn: &ir::Func) {
    if pp.text != nil {
        base::fatalf("Progs.SetText called twice")
    }
    let mutable ptxt = pp.prog(obj::ATEXT)
    pp.text = ptxt
    fn.l_sym.func().text = ptxt
    ptxt.from.type = obj::TYPE_MEM
    ptxt.from.name = obj::NAME_EXTERN
    ptxt.from.sym = fn.l_sym
}

// loses_stmt_mark reports whether a prog with op as loses its statement mark on the way to DWARF.
// The attributes from some opcodes are lost in translation.
// TODO: this is an artifact of how funcpctab combines information for instructions at a single PC.
// Should try to fix it there.
export function loses_stmt_mark(as: obj::As) -> boolean {
    return as == obj::APCDATA or as == obj::AFUNCDATA
}
