// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue75063.x
module reorder

export struct Element {
    export a: string,
    export b: string,
    export c: string,
    export d: string,
    export e: string,
    export text: [string],
    export list: [string],
    export child: Elements,
    export f: string,
    export g: boolean,
    export h: boolean,
    export i: string,
}

export type Elements = [Element]

export function does_not_compile(ve: Elements) -> Elements {
    let mutable aa: Elements = []
    let mutable bb: Elements = []
    let mutable cc: Elements = []
    let mutable dd: Elements = []
    let mutable ee: Elements = []
    let mutable ff: Elements = []
    let mutable gg: Elements = []
    let mutable hh: Elements = []
    let mutable ii: Elements = []
    if ve.length() != 1 {
        return ve
    }
    for e in ve[0].child {
        if e.text.length() == 1 and e.text[0] == "xx" {
            ee = ee.appending(e)
        } else if e.text.length() == 1 and e.text[0] == "yy" {
            for c in e.child {
                if c.text.length() == 1 and c.text[0] == "zz" {
                    ii = ii.appending(c)
                } else {
                    hh = hh.appending(c)
                }
            }
            ii = ii.extend(hh)
            e.child = ii
            gg = gg.appending(e)
        } else if e.text.length() == 1 and e.text[0] == "tt" {
            for entry in e.child {
                for c in entry.child {
                    if c.text.length() == 1 and c.text[0] == "ee" {
                        cc = cc.appending(c)
                    } else {
                        dd = dd.appending(c)
                    }
                }
                cc = cc.extend(dd)
                entry.child = cc
                bb = bb.appending(entry)
                (cc, dd) = ([], [])
            }
            e.child = bb
            aa = aa.appending(e)
        } else {
            ff = ff.appending(e)
        }
    }
    return ve
}
