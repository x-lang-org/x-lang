// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/mapping_test.go
module http

import cmp
import fmt
import slices
import strconv
import testing

export function test_mapping(mutable t: &testing::T) {
    let mutable m = Mapping<integer, string> {}
    {
        let mutable i = 0
        while i < max_slice {
            m.add(i, strconv::itoa(i))
            i += 1
        }
    }
    if m.m != nil {
        t.common.fatal("m.m != nil")
    }
    {
        let mutable i = 0
        while i < max_slice {
            let (g, _) = m.find(i)
            let w = strconv::itoa(i)
            if g != w {
                t.common.fatalf("%d: got %s, want %s", i, g, w)
            }
            i += 1
        }
    }
    m.add(4, "4")
    if m.s != nil {
        t.common.fatal("m.s != nil")
    }
    if m.m == nil {
        t.common.fatal("m.m == nil")
    }
    let (g, _) = m.find(4)
    {
        let w = "4"
        if g != w {
            t.common.fatalf("got %s, want %s", g, w)
        }
    }
}

export function test_mapping_each_pair(mutable t: &testing::T) {
    let mutable m = Mapping<integer, string> {}
    let mutable want: [Entry<integer, string>] = nil
    {
        let mutable i = 0
        while i < max_slice * 2 {
            let v = strconv::itoa(i)
            m.add(i, v)
            want = want.appending(Entry<integer, string> { key: i, value: v })
            i += 1
        }
    }
    let mutable got: [Entry<integer, string>] = nil
    m.each_pair(function(k: integer, v: string) -> boolean {
        got = got.appending(Entry<integer, string> { key: k, value: v })
        return true
    })
    slices::sort_func(got, function(e1: Entry<integer, string>, e2: Entry<integer, string>) -> integer {
        return cmp::compare(e1.key, e2.key)
    })
    if not slices::equal(got, want) {
        t.common.errorf("got %v, want %v", got, want)
    }
}

export function benchmark_find_child(mutable b: &testing::B) {
    let key = "articles"
    let children = [
        "*", "cmd.html", "code.html", "contrib.html", "contribute.html", "debugging_with_gdb.html",
        "docs.html", "effective_go.html", "files.log", "gccgo_contribute.html",
        "gccgo_install.html", "go-logo-black.png", "go-logo-blue.png", "go-logo-white.png",
        "go1.1.html", "go1.2.html", "go1.html", "go1compat.html", "go_faq.html", "go_mem.html",
        "go_spec.html", "help.html", "ie.css", "install-source.html", "install.html",
        "logo-153x55.png", "Makefile", "root.html", "share.png", "sieve.gif", "tos.html", "articles"
    ]
    if children.length() != 32 {
        panic("bad len")
    }
    for n in [2, 4, 8, 16, 32] {
        let list = children[..<n]
        b.run(fmt::sprintf("n=%d", n), function(mutable b: &testing::B) {
            b.run("rep=linear", function(mutable b: &testing::B) {
                let mutable entries: [Entry<string, any>] = nil
                for c in list {
                    entries = entries.appending(Entry<string, any> { key: c, value: nil })
                }
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        find_child_linear(key, entries)
                        i += 1
                    }
                }
            })
            b.run("rep=map", function(mutable b: &testing::B) {
                let mutable m = ({string: any})::new()
                for c in list {
                    m[c] = nil
                }
                let mutable x: any = nil
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        x = m[key]
                        i += 1
                    }
                }
                _ = x
            })
            b.run(fmt::sprintf("rep=hybrid%d", max_slice), function(mutable b: &testing::B) {
                let mutable h = Mapping<string, any> {}
                for c in list {
                    h.add(c, nil)
                }
                let mutable x: any = nil
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        (x, _) = h.find(key)
                        i += 1
                    }
                }
                _ = x
            })
        })
    }
}

function find_child_linear(key: string, entries: [Entry<string, any>]) -> any {
    for e in entries {
        if key == e.key {
            return e.value
        }
    }
    return nil
}
