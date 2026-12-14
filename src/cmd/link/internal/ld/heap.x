// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/heap.go
module ld

import cmd.link.internal.loader

type Heap = [loader::Sym]

function (mutable h: &Heap).push(s: loader::Sym) {
    *h = (*h).appending(s)
    let mutable n = (*h).length() - 1
    while n > 0 {
        let p = (n - 1) / 2
        if (*h)[p] <= (*h)[n] {
            break
        }
        ((*h)[n], (*h)[p]) = ((*h)[p], (*h)[n])
        n = p
    }
}

function (mutable h: &Heap).pop() -> loader::Sym {
    let r = (*h)[0]
    let n = (*h).length() - 1
    (*h)[0] = (*h)[n]
    *h = (*h)[..<n]
    let mutable i = 0
    loop {
        let mutable c = 2 * i + 1
        if c >= n {
            break
        }
        {
            let c1 = c + 1
            if c1 < n and (*h)[c1] < (*h)[c] {
                c = c1
            }
        }
        if (*h)[i] <= (*h)[c] {
            break
        }
        ((*h)[i], (*h)[c]) = ((*h)[c], (*h)[i])
        i = c
    }
    return r
}

function (h: &Heap).empty() -> boolean {
    return (*h).length() == 0
}

// Same as heap, but sorts alphabetically instead of by index.
// (Note that performance is not so critical here, as it is
// in the case above. Some simplification might be in order.)
type LexHeap = [loader::Sym]

function (mutable h: &LexHeap).push(mutable ldr: &loader::Loader, s: loader::Sym) {
    *h = (*h).appending(s)
    let mutable n = (*h).length() - 1
    while n > 0 {
        let p = (n - 1) / 2
        if ldr.sym_name((*h)[p]) <= ldr.sym_name((*h)[n]) {
            break
        }
        ((*h)[n], (*h)[p]) = ((*h)[p], (*h)[n])
        n = p
    }
}

function (mutable h: &LexHeap).pop(mutable ldr: &loader::Loader) -> loader::Sym {
    let r = (*h)[0]
    let n = (*h).length() - 1
    (*h)[0] = (*h)[n]
    *h = (*h)[..<n]
    let mutable i = 0
    loop {
        let mutable c = 2 * i + 1
        if c >= n {
            break
        }
        {
            let c1 = c + 1
            if c1 < n and ldr.sym_name((*h)[c1]) < ldr.sym_name((*h)[c]) {
                c = c1
            }
        }
        if ldr.sym_name((*h)[i]) <= ldr.sym_name((*h)[c]) {
            break
        }
        ((*h)[i], (*h)[c]) = ((*h)[c], (*h)[i])
        i = c
    }
    return r
}

function (h: &LexHeap).empty() -> boolean {
    return (*h).length() == 0
}
