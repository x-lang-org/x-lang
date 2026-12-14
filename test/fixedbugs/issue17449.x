// errorcheck -0 -race
//x:build (linux && amd64) || (linux && ppc64le) || (darwin && amd64) || (freebsd && amd64) || (netbsd && amd64) || (windows && amd64)
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 17449: race instrumentation copies over previous instrumented nodes from parents block into child's Ninit block.
// This code surfaces the duplication at compile time because of generated inline labels.

// X 0.0.1 — test/fixedbugs/issue17449.x
module master

export struct PriorityList {
    elems: [any],
}

export function (x: &PriorityList).len() -> integer {
    return x.elems.length()
}

function (mutable l: &PriorityList).remove(i: integer) -> any {
    let elem = l.elems[i]
    l.elems = l.elems[..<i].extend(l.elems[i + 1..])
    return elem
}

export function (mutable l: &PriorityList).next() -> any {
    return l.remove(l.len() - 1)
}

let mutable l: &PriorityList

export function foo() {
    {
        let mutable elem = l.next()
        while elem != nil {
            elem = l.next()
        }
    }
}
