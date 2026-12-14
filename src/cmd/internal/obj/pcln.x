// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/pcln.go
module obj

import cmd.internal.goobj
import cmd.internal.objabi
import encoding.binary
import fmt
import log

// funcpctab writes to dst a pc-value table mapping the code in func to the values
// returned by valfunc parameterized by arg. The invocation of valfunc to update the
// current value is, for each p,
// sym = valfunc(func, p, 0, arg);
// record sym.P as value at p->pc;
// sym = valfunc(func, p, 1, arg);
// where func is the function, val is the current value, p is the instruction being
// considered, and arg can be used to further parameterize valfunc.
function funcpctab(mutable ctxt: &Link, mutable func_: &LSym, desc: string, valfunc: (&Link, &LSym, int32, &Prog, int32, any) -> int32, arg: any) -> &LSym {
    let dbg = desc == ctxt.debugpcln
    let mutable dst: [byte] = []
    let mutable sym = &LSym { type: objabi::SRODATA, attribute: ATTR_CONTENT_ADDRESSABLE | ATTR_PCDATA, align: 1 }
    if dbg {
        ctxt.logf("funcpctab %s [valfunc=%s]\n", func_.name, desc)
    }
    let mutable val = (-1) as int32
    let mutable oldval = val
    let fn = func_.func()
    if fn.text == nil {
        return sym
    }
    let mutable pc = fn.text.pc
    if dbg {
        ctxt.logf("%6x %6d %v\n", pc as uint64, val, fn.text)
    }
    let buf = ([byte])::with_length(binary::MAX_VARINT_LEN32)
    let mutable started = false
    {
        let mutable p = fn.text
        while p != nil {
            val = valfunc(ctxt, func_, val, p, 0, arg)
            if val == oldval and started {
                val = valfunc(ctxt, func_, val, p, 1, arg)
                if dbg {
                    ctxt.logf("%6x %6s %v\n", p.pc as uint64, "", p)
                }
                p = p.link
                continue
            }
            if p.link != nil and p.link.pc == p.pc {
                val = valfunc(ctxt, func_, val, p, 1, arg)
                if dbg {
                    ctxt.logf("%6x %6s %v\n", p.pc as uint64, "", p)
                }
                p = p.link
                continue
            }
            if dbg {
                ctxt.logf("%6x %6d %v\n", p.pc as uint64, val, p)
            }
            if started {
                let pcdelta = (p.pc - pc) / (ctxt.arch.arch.min_lc as int64)
                let n = binary::put_uvarint(buf, pcdelta as uint64)
                dst = dst.extend(buf[..<n])
                pc = p.pc
            }
            let delta = val - oldval
            let n = binary::put_varint(buf, delta as int64)
            dst = dst.extend(buf[..<n])
            oldval = val
            started = true
            val = valfunc(ctxt, func_, val, p, 1, arg)
            p = p.link
        }
    }
    if started {
        if dbg {
            ctxt.logf("%6x done\n", (fn.text.pc + func_.size) as uint64)
        }
        let v = (func_.size - pc) / (ctxt.arch.arch.min_lc as int64)
        if v < 0 {
            ctxt.diag("negative pc offset: %v", v)
        }
        let n = binary::put_uvarint(buf, v as uint64)
        dst = dst.extend(buf[..<n])
        dst = dst.appending(0)
    }
    if dbg {
        ctxt.logf("wrote %d bytes to %p\n", dst.length(), dst)
        for p in dst {
            ctxt.logf(" %02x", p)
        }
        ctxt.logf("\n")
    }
    sym.size = dst.length() as int64
    sym.p = dst
    return sym
}

// pctofileline computes either the file number (arg == 0)
// or the line number (arg == 1) to use at p.
// Because p.Pos applies to p, phase == 0 (before p)
// takes care of the update.
function pctofileline(mutable ctxt: &Link, sym: &LSym, oldval: int32, p: &Prog, phase: int32, arg: any) -> int32 {
    if p.as == ATEXT or p.as == ANOP or p.pos.line() == 0 or phase == 1 {
        return oldval
    }
    let (f, l) = ctxt.get_file_index_and_line(p.pos)
    if arg == nil {
        return l
    }
    let mutable pcln = assert_as<&Pcln>(arg)
    pcln.used_files[f as goobj::CUFileIndex] = struct {}
    return f as int32
}

// PcinlineState holds the state used to create a function's inlining
// tree and the PC-value table that maps PCs to nodes in that tree.
struct PcinlineState {
    global_to_local: {integer: integer},
    local_tree: InlTree,
}

// PcinlineState.add_branch adds a branch from the global inlining tree in ctxt to
// the function's local inlining tree, returning the index in the local tree.
function (mutable s: &PcinlineState).add_branch(ctxt: &Link, global_index: integer) -> integer {
    if global_index < 0 {
        return -1
    }
    let (mutable local_index, ok) = s.global_to_local[global_index]
    if ok {
        return local_index
    }
    let mutable call = ctxt.inl_tree.nodes[global_index]
    call.parent = s.add_branch(ctxt, call.parent)
    local_index = s.local_tree.nodes.length()
    s.local_tree.nodes = s.local_tree.nodes.appending(call)
    s.global_to_local[global_index] = local_index
    return local_index
}

function (mutable s: &PcinlineState).set_parent_pc(ctxt: &Link, global_index: integer, pc: int32) {
    let (local_index, ok) = s.global_to_local[global_index]
    if not ok {
        return
    }
    s.local_tree.set_parent_pc(local_index, pc)
}

// PcinlineState.pctoinline computes the index into the local inlining tree to use at p.
// If p is not the result of inlining, pctoinline returns -1. Because p.Pos
// applies to p, phase == 0 (before p) takes care of the update.
function (mutable s: &PcinlineState).pctoinline(mutable ctxt: &Link, sym: &LSym, oldval: int32, p: &Prog, phase: int32, arg: any) -> int32 {
    if phase == 1 {
        return oldval
    }
    let mutable pos_base = ctxt.pos_table.pos(p.pos).base()
    if pos_base == nil {
        return -1
    }
    let global_index = pos_base.inlining_index()
    if global_index < 0 {
        return -1
    }
    if s.global_to_local == nil {
        s.global_to_local = ({integer: integer})::new()
    }
    return s.add_branch(ctxt, global_index) as int32
}

// pctospadj computes the sp adjustment in effect.
// It is oldval plus any adjustment made by p itself.
// The adjustment by p takes effect only after p, so we
// apply the change during phase == 1.
function pctospadj(mutable ctxt: &Link, sym: &LSym, mutable oldval: int32, p: &Prog, phase: int32, arg: any) -> int32 {
    if oldval == -1 {
        oldval = 0
    }
    if phase == 0 {
        return oldval
    }
    if oldval + p.spadj < -10000 or oldval + p.spadj > 1100000000 {
        ctxt.diag("overflow in spadj: %d + %d = %d", oldval, p.spadj, oldval + p.spadj)
        ctxt.diag_flush()
        log::fatalf("bad code")
    }
    return oldval + p.spadj
}

// pctopcdata computes the pcdata value in effect at p.
// A PCDATA instruction sets the value in effect at future
// non-PCDATA instructions.
// Since PCDATA instructions have no width in the final code,
// it does not matter which phase we use for the update.
function pctopcdata(mutable ctxt: &Link, sym: &LSym, oldval: int32, p: &Prog, phase: int32, arg: any) -> int32 {
    if phase == 0 or p.as != APCDATA or p.from.offset != assert_as<uint32>(arg) as int64 {
        return oldval
    }
    if p.to.offset as int32 as int64 != p.to.offset {
        ctxt.diag("overflow in PCDATA instruction: %v", p)
        ctxt.diag_flush()
        log::fatalf("bad code")
    }
    return p.to.offset as int32
}

function linkpcln(mutable ctxt: &Link, mutable cursym: &LSym) {
    let mutable pcln = &cursym.func().pcln
    pcln.used_files = ({goobj::CUFileIndex: struct {}})::new()
    let mutable npcdata = 0
    let mutable nfuncdata = 0
    {
        let mutable p = cursym.func().text
        while p != nil {
            if p.as == APCDATA and p.from.offset >= npcdata as int64 and p.to.offset != -1 {
                npcdata = (p.from.offset + 1) as integer
            }
            if p.as == AFUNCDATA and p.from.offset >= nfuncdata as int64 {
                nfuncdata = (p.from.offset + 1) as integer
            }
            p = p.link
        }
    }
    pcln.pcdata = ([&LSym])::with_length(npcdata)
    pcln.funcdata = ([&LSym])::with_length(nfuncdata)
    pcln.pcsp = funcpctab(ctxt, cursym, "pctospadj", pctospadj, nil)
    pcln.pcfile = funcpctab(ctxt, cursym, "pctofile", pctofileline, pcln)
    pcln.pcline = funcpctab(ctxt, cursym, "pctoline", pctofileline, nil)
    let fn = cursym.func()
    let mutable inl_mark_progs = ({&Prog: struct {}})::with_capacity(fn.inl_marks.length())
    for inl_mark in fn.inl_marks {
        inl_mark_progs[inl_mark.p] = struct {}
    }
    {
        let mutable p = fn.text
        while p != nil {
            inl_mark_progs.remove(p)
            p = p.link
        }
    }
    if inl_mark_progs.length() > 0 {
        ctxt.diag("one or more instructions used as inline markers are no longer reachable")
    }
    let mutable pcinline_state = &PcinlineState {}
    pcln.pcinline = funcpctab(ctxt, cursym, "pctoinline", pcinline_state.pctoinline, nil)
    for inl_mark in fn.inl_marks {
        pcinline_state.set_parent_pc(ctxt, inl_mark.id as integer, inl_mark.p.pc as int32)
    }
    pcln.inl_tree = pcinline_state.local_tree
    if ctxt.debugpcln == "pctoinline" and pcln.inl_tree.nodes.length() > 0 {
        ctxt.logf("-- inlining tree for %s:\n", cursym)
        dump_inl_tree(ctxt, pcln.inl_tree)
        ctxt.logf("--\n")
    }
    let mutable havepc = ([uint32])::with_length((npcdata + 31) / 32)
    let mutable havefunc = ([uint32])::with_length((nfuncdata + 31) / 32)
    {
        let mutable p = fn.text
        while p != nil {
            if p.as == AFUNCDATA {
                if (havefunc[p.from.offset / 32] >> ((p.from.offset % 32) as uint64)) & 1 != 0 {
                    ctxt.diag("multiple definitions for FUNCDATA $%d", p.from.offset)
                }
                havefunc[p.from.offset / 32] |= 1 << ((p.from.offset % 32) as uint64)
            }
            if p.as == APCDATA and p.to.offset != -1 {
                havepc[p.from.offset / 32] |= 1 << ((p.from.offset % 32) as uint64)
            }
            p = p.link
        }
    }
    {
        let mutable i = 0
        while i < npcdata {
            if (havepc[i / 32] >> ((i % 32) as uint)) & 1 == 0 {
                pcln.pcdata[i] = &LSym { type: objabi::SRODATA, attribute: ATTR_CONTENT_ADDRESSABLE | ATTR_PCDATA, align: 1 }
            } else {
                pcln.pcdata[i] = funcpctab(ctxt, cursym, "pctopcdata", pctopcdata, i as uint32 as any)
            }
            i += 1
        }
    }
    if nfuncdata > 0 {
        {
            let mutable p = fn.text
            while p != nil {
                if p.as != AFUNCDATA {
                    p = p.link
                    continue
                }
                let i = p.from.offset as integer
                if p.to.type != TYPE_MEM or p.to.offset != 0 {
                    panic(fmt::sprintf("bad funcdata: %v", p))
                }
                pcln.funcdata[i] = p.to.sym
                p = p.link
            }
        }
    }
}

// PCIter iterates over encoded pcdata tables.
export struct PCIter {
    p: [byte],
    export pc: uint32,
    export next_pc: uint32,
    export pc_scale: uint32,
    export value: int32,
    start: boolean,
    export done: boolean,
}

// new_pc_iter creates a PCIter with a scale factor for the PC step size.
export function new_pc_iter(pc_scale: uint32) -> &PCIter {
    let mutable it = &PCIter {}
    it.pc_scale = pc_scale
    return it
}

// PCIter.next advances it to the Next pc.
export function (mutable it: &PCIter).next() {
    it.pc = it.next_pc
    if it.done {
        return
    }
    if it.p.length() == 0 {
        it.done = true
        return
    }
    let (val, mutable n) = binary::varint(it.p)
    if n <= 0 {
        log::fatalf("bad Value varint in pciterNext: read %v", n)
    }
    it.p = it.p[n..]
    if val == 0 and not it.start {
        it.done = true
        return
    }
    it.start = false
    it.value += val as int32
    let mutable pc: uint64 = 0
    (pc, n) = binary::uvarint(it.p)
    if n <= 0 {
        log::fatalf("bad pc varint in pciterNext: read %v", n)
    }
    it.p = it.p[n..]
    it.next_pc = it.pc + (pc as uint32) * it.pc_scale
}

// init prepares it to iterate over p,
// and advances it to the first pc.
export function (mutable it: &PCIter).init(p: [byte]) {
    it.p = p
    it.pc = 0
    it.next_pc = 0
    it.value = -1
    it.start = true
    it.done = false
    it.next()
}
