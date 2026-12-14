// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/plist.go
module obj

import cmd.internal.objabi
import cmd.internal.src
import fmt
import internal.abi
import strings

export struct Plist {
    export firstpc: &Prog,
    export curfn: Func,
}

// ProgAlloc is a function that allocates Progs.
// It is used to provide access to cached/bulk-allocated Progs to the assemblers.
export type ProgAlloc = () -> &Prog

export function flushplist(mutable ctxt: &Link, plist: &Plist, mutable newprog: ProgAlloc) {
    if ctxt.pkgpath == "" {
        panic("Flushplist called without Pkgpath")
    }
    let mutable curtext: &LSym = nil
    let mutable etext: &Prog = nil
    let mutable text: [&LSym] = nil
    let mutable plink: &Prog = nil
    {
        let mutable p = plist.firstpc
        while p != nil {
            if ctxt.debugasm > 0 and ctxt.debugvlog {
                fmt::printf("obj: %v\n", p)
            }
            plink = p.link
            p.link = nil
            when p.as is {
                AEND => {
                    p = plink
                    continue
                }
                ATEXT => {
                    let s = p.from.sym
                    if s == nil {
                        curtext = nil
                        p = plink
                        continue
                    }
                    text = text.appending(s)
                    etext = p
                    curtext = s
                    p = plink
                    continue
                }
                AFUNCDATA => {
                    if curtext == nil {
                        p = plink
                        continue
                    }
                    when p.to.sym.name is {
                        "go_args_stackmap" => {
                            if p.from.type != TYPE_CONST or p.from.offset != abi::FUNCDATA_ARGS_POINTER_MAPS {
                                ctxt.diag("%v: FUNCDATA use of go_args_stackmap(SB) without FUNCDATA_ArgsPointerMaps", p)
                            }
                            p.to.sym = ctxt.lookup_derived(curtext, curtext.name + ".args_stackmap")
                        }
                        "no_pointers_stackmap" => {
                            if p.from.type != TYPE_CONST or p.from.offset != abi::FUNCDATA_LOCALS_POINTER_MAPS {
                                ctxt.diag("%v: FUNCDATA use of no_pointers_stackmap(SB) without FUNCDATA_LocalsPointerMaps", p)
                            }
                            let b = ([byte])::with_length(8)
                            ctxt.arch.arch.byte_order.put_uint32(b, 2)
                            let mutable s = ctxt.gc_locals_sym(b)
                            if not s.attribute.on_list() {
                                ctxt.globl(s, s.p.length() as int64, (RODATA | DUPOK) as integer)
                            }
                            p.to.sym = s
                        }
                    }
                }
            }
            if curtext == nil {
                etext = nil
                p = plink
                continue
            }
            etext.link = p
            etext = p
            p = plink
        }
    }
    if newprog == nil {
        newprog = ctxt.new_prog
    }
    if ctxt.is_asm {
        let pkg_prefix = objabi::path_to_prefix(ctxt.pkgpath) + "."
        for s in text {
            if not strings::has_prefix(s.name, pkg_prefix) {
                continue
            }
            if s.attribute.abi() != ABI0 {
                continue
            }
            if s.name == "runtime.addmoduledata" {
                continue
            }
            let mutable found_arg_map = false
            let mutable found_arg_info = false
            {
                let mutable p = s.func().text
                while p != nil {
                    if p.as == AFUNCDATA and p.from.type == TYPE_CONST {
                        if p.from.offset == abi::FUNCDATA_ARGS_POINTER_MAPS {
                            found_arg_map = true
                        }
                        if p.from.offset == abi::FUNCDATA_ARG_INFO {
                            found_arg_info = true
                        }
                        if found_arg_map and found_arg_info {
                            break
                        }
                    }
                    p = p.link
                }
            }
            if not found_arg_map {
                let mutable p = appendp(s.func().text, newprog)
                p.as = AFUNCDATA
                p.from.type = TYPE_CONST
                p.from.offset = abi::FUNCDATA_ARGS_POINTER_MAPS
                p.to.type = TYPE_MEM
                p.to.name = NAME_EXTERN
                p.to.sym = ctxt.lookup_derived(s, s.name + ".args_stackmap")
            }
            if not found_arg_info {
                let mutable p = appendp(s.func().text, newprog)
                p.as = AFUNCDATA
                p.from.type = TYPE_CONST
                p.from.offset = abi::FUNCDATA_ARG_INFO
                p.to.type = TYPE_MEM
                p.to.name = NAME_EXTERN
                p.to.sym = ctxt.lookup_derived(s, fmt::sprintf("%s.arginfo%d", s.name, s.attribute.abi()))
            }
        }
    }
    for s in text {
        mkfwd(s)
        if ctxt.arch.error_check != nil {
            ctxt.arch.error_check(ctxt, s)
        }
        linkpatch(ctxt, s, newprog)
        ctxt.arch.preprocess(ctxt, s, newprog)
        ctxt.arch.assemble(ctxt, s, newprog)
        if ctxt.errors > 0 {
            continue
        }
        linkpcln(ctxt, s)
        ctxt.populate_dwarf(plist.curfn, s)
        if ctxt.headtype == objabi::HWINDOWS and ctxt.arch.seh != nil {
            s.func().seh_unwind_info_sym = ctxt.arch.seh(ctxt, s)
        }
    }
}

export function (mutable ctxt: &Link).init_text_sym(mutable s: &LSym, flag: integer, start: src::XPos) {
    if s == nil {
        return
    }
    if s.func() != nil {
        let mutable other_pos = src::no_pos
        if s.func().text != nil {
            other_pos = ctxt.pos_table.pos(s.func().text.pos)
        }
        ctxt.diag("%s: symbol %s redeclared\n\t%s: other declaration of symbol %s", ctxt.pos_table.pos(start), s.name, other_pos, s.name)
        return
    }
    s.new_func_info()
    if s.attribute.on_list() {
        ctxt.diag("%s: symbol %s redeclared", ctxt.pos_table.pos(start), s.name)
        return
    }
    if strings::has_prefix(s.name, "\"\".") {
        ctxt.diag("%s: unqualified symbol name: %s", ctxt.pos_table.pos(start), s.name)
    }
    let (_, start_line) = ctxt.get_file_index_and_line(start)
    s.func().func_id = objabi::get_func_id(s.name, flag & WRAPPER != 0 or flag & ABIWRAPPER != 0)
    s.func().func_flag = ctxt.to_func_flag(flag)
    s.func().start_line = start_line
    s.attribute.set(ATTR_ON_LIST, true)
    s.attribute.set(ATTR_DUPLICATE_OK, flag & DUPOK != 0)
    s.attribute.set(ATTR_NO_SPLIT, flag & NOSPLIT != 0)
    s.attribute.set(ATTR_REFLECT_METHOD, flag & REFLECTMETHOD != 0)
    s.attribute.set(ATTR_WRAPPER, flag & WRAPPER != 0)
    s.attribute.set(ATTR_ABI_WRAPPER, flag & ABIWRAPPER != 0)
    s.attribute.set(ATTR_NEED_CTXT, flag & NEEDCTXT != 0)
    s.attribute.set(ATTR_NO_FRAME, flag & NOFRAME != 0)
    s.attribute.set(ATTR_PKG_INIT, flag & PKGINIT != 0)
    s.type = objabi::STEXT
    s.set_fips_type(ctxt)
    ctxt.text = ctxt.text.appending(s)
    ctxt.dwarf_sym(s)
}

function (ctxt: &Link).to_func_flag(flag: integer) -> abi::FuncFlag {
    let mutable out: abi::FuncFlag = 0
    if flag & TOPFRAME != 0 {
        out |= abi::FUNC_FLAG_TOP_FRAME
    }
    if ctxt.is_asm {
        out |= abi::FUNC_FLAG_ASM
    }
    return out
}

export function (mutable ctxt: &Link).globl(s: &LSym, size: int64, flag: integer) {
    ctxt.globl_pos(s, size, flag, src::no_x_pos)
}

export function (mutable ctxt: &Link).globl_pos(mutable s: &LSym, size: int64, flag: integer, pos: src::XPos) {
    if s.attribute.on_list() {
        ctxt.diag("%s: symbol %s redeclared", ctxt.pos_table.pos(pos), s.name)
    }
    s.attribute.set(ATTR_ON_LIST, true)
    ctxt.data = ctxt.data.appending(s)
    s.size = size
    if s.type == 0 {
        s.type = objabi::SBSS
    }
    if flag & DUPOK != 0 {
        s.attribute.set(ATTR_DUPLICATE_OK, true)
    }
    if flag & RODATA != 0 {
        s.type = objabi::SRODATA
    } else if flag & NOPTR != 0 {
        if s.type.is_data() {
            s.type = objabi::SNOPTRDATA
        } else {
            s.type = objabi::SNOPTRBSS
        }
    } else if flag & TLSBSS != 0 {
        s.type = objabi::STLSBSS
    }
    s.set_fips_type(ctxt)
}

// Link.emit_entry_liveness generates PCDATA Progs after p to switch to the
// liveness map active at the entry of function s. It returns the last
// Prog generated.
export function (mutable ctxt: &Link).emit_entry_liveness(s: &LSym, p: &Prog, newprog: ProgAlloc) -> &Prog {
    let mutable pcdata = ctxt.emit_entry_stack_map(s, p, newprog)
    pcdata = ctxt.emit_entry_unsafe_point(s, pcdata, newprog)
    return pcdata
}

// Similar to EmitEntryLiveness, but just emit stack map.
export function (ctxt: &Link).emit_entry_stack_map(mutable s: &LSym, p: &Prog, newprog: ProgAlloc) -> &Prog {
    let mutable pcdata = appendp(p, newprog)
    pcdata.pos = s.func().text.pos
    pcdata.as = APCDATA
    pcdata.from.type = TYPE_CONST
    pcdata.from.offset = abi::PCDATA_STACK_MAP_INDEX
    pcdata.to.type = TYPE_CONST
    pcdata.to.offset = -1
    return pcdata
}

// Similar to EmitEntryLiveness, but just emit unsafe point map.
export function (ctxt: &Link).emit_entry_unsafe_point(mutable s: &LSym, p: &Prog, newprog: ProgAlloc) -> &Prog {
    let mutable pcdata = appendp(p, newprog)
    pcdata.pos = s.func().text.pos
    pcdata.as = APCDATA
    pcdata.from.type = TYPE_CONST
    pcdata.from.offset = abi::PCDATA_UNSAFE_POINT
    pcdata.to.type = TYPE_CONST
    pcdata.to.offset = -1
    return pcdata
}

// Link.start_unsafe_point generates PCDATA Progs after p to mark the
// beginning of an unsafe point. The unsafe point starts immediately
// after p.
// It returns the last Prog generated.
export function (ctxt: &Link).start_unsafe_point(p: &Prog, newprog: ProgAlloc) -> &Prog {
    let mutable pcdata = appendp(p, newprog)
    pcdata.as = APCDATA
    pcdata.from.type = TYPE_CONST
    pcdata.from.offset = abi::PCDATA_UNSAFE_POINT
    pcdata.to.type = TYPE_CONST
    pcdata.to.offset = abi::UNSAFE_POINT_UNSAFE
    return pcdata
}

// Link.end_unsafe_point generates PCDATA Progs after p to mark the end of an
// unsafe point, restoring the register map index to oldval.
// The unsafe point ends right after p.
// It returns the last Prog generated.
export function (ctxt: &Link).end_unsafe_point(p: &Prog, newprog: ProgAlloc, oldval: int64) -> &Prog {
    let mutable pcdata = appendp(p, newprog)
    pcdata.as = APCDATA
    pcdata.from.type = TYPE_CONST
    pcdata.from.offset = abi::PCDATA_UNSAFE_POINT
    pcdata.to.type = TYPE_CONST
    pcdata.to.offset = oldval
    return pcdata
}

// mark_unsafe_points inserts PCDATAs to mark nonpreemptible and restartable
// instruction sequences, based on isUnsafePoint and isRestartable predicate.
// p0 is the start of the instruction stream.
// isUnsafePoint(p) returns true if p is not safe for async preemption.
// isRestartable(p) returns true if we can restart at the start of p (this Prog)
// upon async preemption. (Currently multi-Prog restartable sequence is not
// supported.)
// isRestartable can be nil. In this case it is treated as always returning false.
// If isUnsafePoint(p) and isRestartable(p) are both true, it is treated as
// an unsafe point.
export function mark_unsafe_points(mutable ctxt: &Link, p0: &Prog, newprog: ProgAlloc, is_unsafe_point: (&Prog) -> boolean, mutable is_restartable: (&Prog) -> boolean) {
    if is_restartable == nil {
        is_restartable = function(_: &Prog) -> boolean {
            return false
        }
    }
    let mutable prev = p0
    let mutable prev_pcdata = (-1) as int64
    let mutable prev_restart = 0 as int64
    {
        let mutable p = prev.link
        while p != nil {
            if p.as == APCDATA and p.from.offset == abi::PCDATA_UNSAFE_POINT {
                prev_pcdata = p.to.offset
                (p, prev) = (p.link, p)
                continue
            }
            if prev_pcdata == abi::UNSAFE_POINT_UNSAFE {
                (p, prev) = (p.link, p)
                continue
            }
            if is_unsafe_point(p) {
                let mutable q = ctxt.start_unsafe_point(prev, newprog)
                q.pc = p.pc
                q.link = p
                while p.link != nil and is_unsafe_point(p.link) {
                    p = p.link
                }
                if p.link == nil {
                    break
                }
                p = ctxt.end_unsafe_point(p, newprog, prev_pcdata)
                p.pc = p.link.pc
                (p, prev) = (p.link, p)
                continue
            }
            if is_restartable(p) {
                let mutable val = abi::UNSAFE_POINT_RESTART1 as int64
                if val == prev_restart {
                    val = abi::UNSAFE_POINT_RESTART2
                }
                prev_restart = val
                let mutable q = appendp(prev, newprog)
                q.as = APCDATA
                q.from.type = TYPE_CONST
                q.from.offset = abi::PCDATA_UNSAFE_POINT
                q.to.type = TYPE_CONST
                q.to.offset = val
                q.pc = p.pc
                q.link = p
                if p.link == nil {
                    break
                }
                if is_restartable(p.link) {
                    (p, prev) = (p.link, p)
                    continue
                }
                p = appendp(p, newprog)
                p.as = APCDATA
                p.from.type = TYPE_CONST
                p.from.offset = abi::PCDATA_UNSAFE_POINT
                p.to.type = TYPE_CONST
                p.to.offset = prev_pcdata
                p.pc = p.link.pc
            }
            (p, prev) = (p.link, p)
        }
    }
}
