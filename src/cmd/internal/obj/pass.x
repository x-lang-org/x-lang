// Inferno utils/6l/pass.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/pass.c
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

// Translated from go1.27.5 src/cmd/internal/obj/pass.go
module obj

// brloop returns the ultimate destination of the series of unconditional jumps beginning at p.
// In the case of an infinite loop, brloop returns nil.
function brloop(p: &Prog) -> &Prog {
    let mutable c = 0
    {
        let mutable q = p
        while q != nil {
            if q.as != AJMP or q.to.target() == nil {
                return q
            }
            c += 1
            if c >= 5000 {
                return nil
            }
            q = q.to.target()
        }
    }
    panic("unreachable")
}

// checkaddr checks that a has an expected encoding, especially TYPE_CONST vs TYPE_ADDR.
function checkaddr(mutable ctxt: &Link, p: &Prog, a: &Addr) {
    when a.type is {
        TYPE_NONE | TYPE_REGREG2 | TYPE_REGLIST => {
            return
        }
        TYPE_BRANCH | TYPE_TEXTSIZE => {
            if a.reg != 0 or a.index != 0 or a.scale != 0 or a.name != 0 {
                break
            }
            return
        }
        TYPE_MEM => {
            return
        }
        TYPE_CONST => {
            if a.name != 0 or a.sym != nil or a.reg != 0 {
                ctxt.diag("argument is TYPE_CONST, should be TYPE_ADDR, in %v", p)
                return
            }
            if a.reg != 0 or a.scale != 0 or a.name != 0 or a.sym != nil or a.val != nil {
                break
            }
            return
        }
        TYPE_FCONST | TYPE_SCONST => {
            if a.reg != 0 or a.index != 0 or a.scale != 0 or a.name != 0 or a.offset != 0 or a.sym != nil {
                break
            }
            return
        }
        TYPE_REG => {
            if a.scale != 0 or a.name != 0 or a.sym != nil {
                break
            }
            return
        }
        TYPE_ADDR => {
            if a.val != nil {
                break
            }
            if a.reg == 0 and a.index == 0 and a.scale == 0 and a.name == 0 and a.sym == nil {
                ctxt.diag("argument is TYPE_ADDR, should be TYPE_CONST, in %v", p)
            }
            return
        }
        TYPE_SHIFT | TYPE_REGREG => {
            if a.index != 0 or a.scale != 0 or a.name != 0 or a.sym != nil or a.val != nil {
                break
            }
            return
        }
        TYPE_INDIR => {
            if a.reg != 0 or a.index != 0 or a.scale != 0 or a.name == 0 or a.offset != 0 or a.sym == nil or a.val != nil {
                break
            }
            return
        }
        TYPE_SPECIAL => {
            if a.reg != 0 or a.index != 0 or a.scale != 0 or a.name != 0 or a.class != 0 or a.sym != nil {
                break
            }
            return
        }
    }
    ctxt.diag("invalid encoding for argument %v", p)
}

function linkpatch(mutable ctxt: &Link, mutable sym: &LSym, newprog: ProgAlloc) {
    {
        let mutable p = sym.func().text
        while p != nil {
            checkaddr(ctxt, p, &p.from)
            for v in p.rest_args {
                checkaddr(ctxt, p, &v.addr)
            }
            checkaddr(ctxt, p, &p.to)
            if ctxt.arch.progedit != nil {
                ctxt.arch.progedit(ctxt, p, newprog)
            }
            if p.to.type != TYPE_BRANCH {
                p = p.link
                continue
            }
            if p.to.val != nil {
                p = p.link
                continue
            }
            if p.to.sym != nil {
                p = p.link
                continue
            }
            let mutable q = sym.func().text
            while q != nil and p.to.offset != q.pc {
                if q.forwd != nil and p.to.offset >= q.forwd.pc {
                    q = q.forwd
                } else {
                    q = q.link
                }
            }
            if q == nil {
                let mutable name = "<nil>"
                if p.to.sym != nil {
                    name = p.to.sym.name
                }
                ctxt.diag("branch out of range (%#x)\n%v [%s]", p.to.offset as uint32, p, name)
                p.to.type = TYPE_NONE
            }
            p.to.set_target(q)
            p = p.link
        }
    }
    if not ctxt.flag_optimize {
        return
    }
    {
        let mutable p = sym.func().text
        while p != nil {
            if p.to.target() == nil {
                p = p.link
                continue
            }
            p.to.set_target(brloop(p.to.target()))
            if p.to.target() != nil and p.to.type == TYPE_BRANCH {
                p.to.offset = p.to.target().pc
            }
            p = p.link
        }
    }
}
