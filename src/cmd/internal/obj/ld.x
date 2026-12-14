// Derived from Inferno utils/6l/obj.c and utils/6l/span.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/obj.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/span.c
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

// Translated from go1.27.5 src/cmd/internal/obj/ld.go
module obj

export const LOG = 5

function mkfwd(mutable sym: &LSym) {
    let mutable dwn: [int32; LOG] = ([int32; 5])::zero()
    let mutable cnt: [int32; LOG] = ([int32; 5])::zero()
    let mutable lst: [&Prog; LOG] = ([&Prog; 5])::zero()
    {
        let mutable i = 0
        while i < LOG {
            if i == 0 {
                cnt[i] = 1
            } else {
                cnt[i] = LOG * cnt[i - 1]
            }
            dwn[i] = 1
            lst[i] = nil
            i += 1
        }
    }
    let mutable i = 0
    {
        let mutable p = sym.func().text
        while p != nil and p.link != nil {
            i -= 1
            if i < 0 {
                i = LOG - 1
            }
            p.forwd = nil
            dwn[i] -= 1
            if dwn[i] <= 0 {
                dwn[i] = cnt[i]
                if lst[i] != nil {
                    lst[i].forwd = p
                }
                lst[i] = p
            }
            p = p.link
        }
    }
}

export function appendp(mutable q: &Prog, newprog: ProgAlloc) -> &Prog {
    let mutable p = newprog()
    p.link = q.link
    q.link = p
    p.pos = q.pos
    return p
}
