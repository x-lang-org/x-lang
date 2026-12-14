// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/x86/seh.go
module x86

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import encoding.base64
import fmt
import math

struct Sehbuf {
    ctxt: &obj::Link,
    data: [byte],
    off: integer,
}

function newsehbuf(ctxt: &obj::Link, nodes: uint8) -> Sehbuf {
    let mutable size = 8 + nodes * 2
    if nodes % 2 != 0 {
        size += 2
    }
    return Sehbuf { ctxt: ctxt, data: ([byte])::with_length(size), off: 0 }
}

function (mutable b: &Sehbuf).write8(v: uint8) {
    b.data[b.off] = v
    b.off += 1
}

function (mutable b: &Sehbuf).write32(v: uint32) {
    b.ctxt.arch.arch.byte_order.put_uint32(b.data[b.off..], v)
    b.off += 4
}

function (mutable b: &Sehbuf).writecode(op: uint8, value: uint8) {
    b.write8((value << 4) | op)
}

// populate_seh generates the SEH unwind information for s.
function populate_seh(mutable ctxt: &obj::Link, mutable s: &obj::LSym) -> &obj::LSym {
    let sehsym: &obj::LSym = nil
    if s.attribute.no_frame() {
        return sehsym
    }
    let mutable pushbp: &obj::Prog = nil
    {
        let mutable p = s.func().text
        while p != nil {
            if p.as == APUSHQ and p.from.type == obj::TYPE_REG and p.from.reg == REG_BP {
                pushbp = p
                break
            }
            if p.pos.lico.xlogue() == src::POS_PROLOGUE_END {
                break
            }
            p = p.link
        }
    }
    if pushbp == nil {
        ctxt.diag("missing frame pointer instruction: PUSHQ BP")
        return sehsym
    }
    let movbp = pushbp.link
    if movbp == nil {
        ctxt.diag("missing frame pointer instruction: MOVQ SP, BP")
        return sehsym
    }
    if not (movbp.as == AMOVQ and movbp.from.type == obj::TYPE_REG and movbp.from.reg == REG_SP and movbp.to.type == obj::TYPE_REG and movbp.to.reg == REG_BP and movbp.from.offset == 0) {
        ctxt.diag("unexpected frame pointer instruction\n%v", movbp)
        return sehsym
    }
    if movbp.link.pc > math::MAX_UINT8 {
        return sehsym
    }
    const UWOP_PUSH_NONVOL = 0
    const UWOP_SET_FPREG = 3
    const SEH_REG_BP = 5
    const UNW_FLAG_EHANDLER = 1 << 3
    let mutable exception_handler: &obj::LSym = nil
    let mutable flags: uint8 = 0
    if s.name == "runtime.asmcgocall_landingpad" {
        exception_handler = ctxt.lookup("runtime.sehtramp")
        if exception_handler == nil {
            ctxt.diag("missing runtime.sehtramp\n")
            return sehsym
        }
        flags = UNW_FLAG_EHANDLER
    }
    let nodes = 2 as uint8
    let mutable buf = newsehbuf(ctxt, nodes)
    buf.write8(flags | 1)
    buf.write8(movbp.link.pc as uint8)
    buf.write8(nodes)
    buf.write8(SEH_REG_BP)
    buf.write8(movbp.link.pc as uint8)
    buf.writecode(UWOP_SET_FPREG, 0)
    buf.write8(pushbp.link.pc as uint8)
    buf.writecode(UWOP_PUSH_NONVOL, SEH_REG_BP)
    buf.write32(0)
    let hash = base64::std_encoding.encode_to_string(buf.data)
    let symname = fmt::sprintf("%d.%s", buf.data.length(), hash)
    return ctxt.lookup_init("go:sehuw." + symname, function(mutable s: &obj::LSym) {
        s.write_bytes(ctxt, 0, buf.data)
        s.align = 4
        s.type = objabi::SSEHUNWINDINFO
        s.attribute.set(obj::ATTR_DUPLICATE_OK, true)
        s.attribute.set(obj::ATTR_LOCAL, true)
        s.attribute.set(obj::ATTR_CONTENT_ADDRESSABLE, true)
        if exception_handler != nil {
            s.add_rel(ctxt, obj::Reloc { type: objabi::R_PEIMAGEOFF, off: (buf.data.length() - 4) as int32, siz: 4, sym: exception_handler })
        }
        ctxt.seh_syms = ctxt.seh_syms.appending(s)
    })
}
