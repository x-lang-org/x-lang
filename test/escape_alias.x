// errorcheck -0 -d=escapealias=1
//x:build goexperiment.runtimefreegc
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test recognizing certain patterns of usage,
// currently focused on whether a slice is aliased.

// X 0.0.1 — test/escape_alias.x
module escapealias

import runtime

let mutable alias: [integer]

function basic1() {
    let mutable s: [integer] = nil
    s = s.appending(0)
    _ = s
}

function basic2() -> [integer] {
    let mutable s: [integer] = nil
    s = s.appending(0)
    return s
}

function basic3() {
    let mutable s: [integer] = nil
    alias = s
    s = s.appending(0)
    _ = s
}

function basic4() {
    let mutable s: [integer] = nil
    _ = s == nil
    s = s.appending(0)
    _ = s
}

function basic5() {
    let s: [integer] = nil
    let mutable s2 = s
    s2 = s2.appending(0)
    _ = s2
}

function basic6() {
    let mutable s: [integer] = nil
    s = s.appending(0)
    s = s.appending(0)
    _ = s
}

function basic7() {
    let mutable s: [integer] = nil
    s = s.appending(0)
    alias = s
    s = s.appending(0)
    _ = s
}

function basic8() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        s = s.appending(0)
        alias = s
    }
    _ = s
}

function basic9() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        s = s.appending(0)
    }
    alias = s
    _ = s
}

function basic10() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        for _ in 0..<10 {
            s = s.appending(0)
        }
    }
    alias = s
}

function basic11() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        for _ in 0..<10 {
            s = s.appending(0)
        }
        alias = s
    }
}

function single_append1() -> [integer] {
    let mutable s: [integer] = nil
    s = s.appending(0)
    return s
}

function single_append2() {
    let mutable s: [integer] = nil
    alias = s
    s = s.appending(0)
}

function single_append3() {
    let mutable s: [integer] = nil
    s = s.appending(0)
    alias = s
}

function single_append4() {
    let mutable s: [integer] = nil
    let p = &s
    _ = p
    s = s.appending(0)
}

function single_append5(mutable s: [integer]) {
    s = s.appending(0)
}

function single_append6() {
    let mutable s: [integer] = nil
    (alias, _) = (s, 0)
    s = s.appending(0)
}

function slice_declaration1() {
    let mutable s: [integer] = []
    s = s.appending(0)
}

function slice_declaration2() {
    let mutable s = [1, 2, 3]
    s = s.appending(0)
}

function slice_declaration3() {
    let mutable s = ([integer])::with_length(3)
    s = s.appending(0)
}

function slice_declaration4() {
    let mutable s: [integer] = []
    alias = s
    s = s.appending(0)
}

function slice_declaration5() {
    let mutable s = [1, 2, 3]
    alias = s
    s = s.appending(0)
}

function slice_declaration6() {
    let mutable s = ([integer])::with_length(3)
    alias = s
    s = s.appending(0)
}

function slice_declaration7() {
    let mutable s: [integer] = []
    let x = 0
    s = s.appending(x)
}

function loops1a() {
    let mutable s: [integer] = nil
    for i in 0..<10 {
        s = s.appending(i)
    }
}

function loops1b() {
    let mutable s: [integer] = nil
    for i in 0..<10 {
        alias = s
        s = s.appending(i)
    }
}

function loops1c() {
    let mutable s: [integer] = nil
    for i in 0..<10 {
        s = s.appending(i)
        alias = s
    }
}

function loops1d() {
    let mutable s: [integer] = nil
    for i in 0..<10 {
        s = s.appending(i)
    }
    alias = s
}

function loops1e() {
    let mutable s: [integer] = nil
    for i in 0..<use(s) {
        s = s.appending(i)
    }
}

function loops1f() {
    let mutable s: [integer] = nil
    for i in 0..<use(s) {
        s = s.appending(i)
    }
    s = s.appending(0)
}

function loops2a() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        for i in 0..<10 {
            s = s.appending(i)
        }
    }
}

function loops2b() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        alias = s
        for i in 0..<10 {
            s = s.appending(i)
        }
    }
}

function loops2c() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        for i in 0..<10 {
            s = s.appending(i)
        }
        alias = s
    }
}

function loops2d() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        for i in 0..<10 {
            s = s.appending(i)
        }
    }
    alias = s
}

function loops2e() {
    let mutable s: [integer] = nil
    for _ in 0..<use(s) {
        for i in 0..<10 {
            s = s.appending(i)
        }
        s = s.appending(0)
    }
    s = s.appending(0)
}

function loops2f() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        for i in 0..<use(s) {
            s = s.appending(i)
        }
        s = s.appending(0)
    }
    s = s.appending(0)
}

function loops3a() {
    for _ in 0..<10 {
        let mutable s: [integer] = nil
        for i in 0..<10 {
            s = s.appending(i)
        }
    }
}

function loops3b() {
    for _ in 0..<10 {
        let mutable s: [integer] = nil
        for i in 0..<10 {
            alias = s
            s = s.appending(i)
        }
    }
}

function loops3c() {
    for _ in 0..<10 {
        let mutable s: [integer] = nil
        for i in 0..<10 {
            s = s.appending(i)
            alias = s
        }
    }
}

function loops3d() {
    for _ in 0..<10 {
        let mutable s: [integer] = nil
        for i in 0..<10 {
            s = s.appending(i)
        }
        alias = s
    }
}

function loops3e() {
    for _ in 0..<10 {
        let mutable s: [integer] = nil
        for i in 0..<use(s) {
            s = s.appending(i)
        }
        s = s.appending(0)
    }
}

function loops4a() {
    let mutable s: [integer] = nil
    {
        let mutable i = 0
        while i < 10 {
            s = s.appending(i)
            i += 1
        }
    }
}

function loops4b() {
    let mutable s: [integer] = nil
    {
        let mutable i = 0
        while i < 10 {
            alias = s
            s = s.appending(i)
            i += 1
        }
    }
}

function loops4c() {
    let mutable s: [integer] = nil
    {
        let mutable i = 0
        while i < 10 {
            s = s.appending(i)
            alias = s
            i += 1
        }
    }
}

function loops4d() {
    let mutable s: [integer] = nil
    {
        let mutable i = 0
        while i < 10 {
            s = s.appending(i)
            i += 1
        }
    }
    alias = s
}

function loops_init1() {
    let mutable i: integer = 0
    {
        let mutable s: [integer] = []
        while i < 10 {
            s = s.appending(i)
            i += 1
        }
    }
}

function loops_init2() {
    let mutable i: integer = 0
    {
        let mutable s: [integer] = []
        while i < 10 {
            s = s.appending(i)
            alias = s
            i += 1
        }
    }
}

function loops_init3() {
    let mutable i: integer = 0
    {
        let mutable s: [integer] = []
        while i < 10 {
            for _ in 0..<10 {
                s = s.appending(i)
            }
            i += 1
        }
    }
}

function loops_init5() {
    let mutable i: integer = 0
    {
        let mutable s: [integer] = []
        while i < 10 {
            for _ in 0..<10 {
                s = s.appending(i)
                alias = s
            }
            i += 1
        }
    }
}

function loops_init5b() {
    let mutable i: integer = 0
    {
        let mutable s: [integer] = []
        while i < 10 {
            for _ in 0..<10 {
                s = s.appending(i)
            }
            alias = s
            i += 1
        }
    }
}

function loops_init6() {
    for _ in 0..<10 {
        let mutable i: integer = 0
        {
            let mutable s: [integer] = []
            while i < 10 {
                s = s.appending(i)
                i += 1
            }
        }
    }
}

function loops_init7() {
    for _ in 0..<10 {
        let mutable i: integer = 0
        {
            let mutable s: [integer] = []
            while i < 10 {
                s = s.appending(i)
                alias = s
                i += 1
            }
        }
    }
}

function loops_init8() {
    let mutable s: [integer] = nil
    while use(s) == 0 {
        s = s.appending(0)
    }
}

function loops_init9() {
    {
        let mutable s: [integer] = []
        while use(s) == 0 {
            s = s.appending(0)
        }
    }
}

function loops_init10() {
    {
        let mutable s: [integer] = []
        loop {
            s = s.appending(0)
            use(s)
        }
    }
}

function loops_init11() {
    let mutable s: [[integer]] = nil
    for s2 in s {
        s = s.appending(s2)
    }
}

function inline_return(param: [integer]) -> [integer] {
    return param
}

function inline1a() {
    let mutable s: [integer] = nil
    s = inline_return(s)
    s = s.appending(0)
}

function inline1b() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        s = inline_return(s)
        s = s.appending(0)
    }
}

function inline1c() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        s = inline_return(s)
        alias = s
        s = s.appending(0)
    }
}

function inline1d() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        s = inline_return(s)
        s = s.appending(0)
        alias = s
    }
}

function inline_append(mutable param: [integer]) -> [integer] {
    param = param.appending(0)
    return param
}

function inline2a() {
    let mutable s: [integer] = nil
    s = inline_append(s)
    s = s.appending(0)
}

function inline2b() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        s = inline_append(s)
        s = s.appending(0)
    }
}

function inline2c() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        s = inline_append(s)
        alias = s
        s = s.appending(0)
    }
}

function inline2d() {
    let mutable s: [integer] = nil
    for _ in 0..<10 {
        s = inline_append(s)
        s = s.appending(0)
        alias = s
    }
}

let mutable sink: any

//x:noinline
function use(s: [integer]) -> integer {
    return 0
}

//x:noinline
function escape(s: [integer]) -> integer {
    sink = s
    return 0
}

function call1() {
    let mutable s: [integer] = nil
    s = s.appending(0)
    use(s)
}

// TODO(thepudds): OK to disallow this for now, but would be nice to allow this given use(s) is non-escaping.
function call2() {
    let mutable s: [integer] = nil
    use(s)
    s = s.appending(0)
}

function call3() {
    let mutable s: [integer] = nil
    s = s.appending(use(s))
}

function call4() {
    let mutable s: [integer] = nil
    for i in 0..<10 {
        s = s.appending(i)
        use(s)
    }
}

function call_escape1() {
    let mutable s: [integer] = nil
    s = s.appending(0)
    escape(s)
}

function call_escape2() {
    let mutable s: [integer] = nil
    escape(s)
    s = s.appending(0)
}

function call_escape3() {
    let mutable s: [integer] = nil
    s = s.appending(escape(s))
}

function call_escape4() {
    let mutable s: [integer] = nil
    for i in 0..<10 {
        s = s.appending(i)
        escape(s)
    }
}

function expr1() {
    let mutable s: [integer] = nil
    _ = s.length()
    _ = s.capacity()
    s = s.appending(0)
}

function not_understood1() {
    let mutable s: [integer] = nil
    s = s[..].appending(0)
}

function not_understood2() {
    let mutable s: [integer] = nil
    s = s.appending(0)
    s = s[1..]
    s = s.appending(0)
}

function not_understood3() {
    let mutable s: [integer] = nil
    let n = 1000
    s = s[..<s.capacity()].extend(([integer])::with_length(n))[..<s.length()]
    s = s.appending(0)
}

function not_understood4() -> [integer] {
    let mutable s: [integer] = nil
    for i in 0..<10 {
        s = s.appending(0)
        if i > 5 {
            return s
        }
    }
    return s
}

function not_understood5() {
    let mutable s: [integer] = nil
    runtime::add_cleanup(&s, function(_: integer) {
    }, 0)
    s = s.appending(0)
}

function closure1() {
    let mutable s: [integer] = nil
    let f = function() {
        for i in 0..<10 {
            s = s.appending(i)
        }
    }
    _ = f
}

// TODO(thepudds): it's probably ok that we currently allow this. Could conservatively
// disallow if needed.
function closure2() {
    let f = function() {
        let mutable s: [integer] = nil
        for i in 0..<10 {
            s = s.appending(i)
        }
    }
    _ = f
}

function goto1() {
    let mutable s: [integer] = nil
    label 'label:
    s = s.appending(0)
    alias = s
    jump 'label
}

function goto2() {
    let mutable s: [integer] = nil
    s = s.appending(0)
    alias = s
    label 'label:
    jump 'label
}

function goto3() {
    let mutable s: [integer] = nil
    label 'label:
    for i in 0..<10 {
        s = s.appending(i)
    }
    jump 'label
}

function break1() {
    let mutable s: [integer] = nil
    label 'label:
    for i in 0..<10 {
        s = s.appending(i)
        break 'label
    }
}

function collect<E>(seq: Seq<E>) -> [E] {
    let mutable result: [E] = nil
    for v in seq {
        result = result.appending(v)
    }
    return result
}

function count(yield: (integer) -> boolean) {
    for i in 0..<10 {
        if not yield(i) {
            return
        }
    }
}

function iterator_use1() {
    let mutable s: [integer] = nil
    s = collect(count)
    _ = s
}

function iterator_use2() {
    let mutable s: [integer] = nil
    s = collect(count)
    s = s.appending(0)
}

export type Seq<E> = ((E) -> boolean) -> unit
