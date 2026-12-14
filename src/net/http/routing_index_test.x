// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/routing_index_test.go
module http

import fmt
import slices
import strings
import testing

export function test_index(mutable t: &testing::T) {
    let patterns = generate_patterns()
    let mutable idx = RoutingIndex {}
    for (i, pat) in patterns {
        let got = index_conflicts(pat, &idx)
        let want = true_conflicts(pat, patterns[..<i])
        if not slices::equal(got, want) {
            t.common.fatalf("%q:\ngot  %q\nwant %q", pat, got, want)
        }
        idx.add_pattern(pat)
    }
}

function true_conflicts(mutable pat: &Pattern, pats: [&Pattern]) -> [string] {
    let mutable s: [string] = nil
    for p in pats {
        if pat.conflicts_with(p) {
            s = s.appending(p.string())
        }
    }
    slices::sort(s)
    return s
}

function index_conflicts(mutable pat: &Pattern, mutable idx: &RoutingIndex) -> [string] {
    let mutable s: [string] = nil
    idx.possibly_conflicting_patterns(pat, function(mutable p: &Pattern) -> Error {
        if pat.conflicts_with(p) {
            s = s.appending(p.string())
        }
        return nil
    })
    slices::sort(s)
    return slices::compact(s)
}

// generate_patterns generates all possible patterns using a representative
// sample of parts.
function generate_patterns() -> [&Pattern] {
    let mutable pats: [&Pattern] = nil
    let collect = function(mutable s: string) {
        let mutable b = strings::Builder {}
        let mutable wc = 0
        loop {
            let i = strings::index(s, "{x}")
            if i < 0 {
                b.write_string(s)
                break
            }
            b.write_string(s[..<i])
            fmt::fprintf(&b, "{x%d}", wc)
            wc += 1
            s = s[i + 3..]
        }
        let (pat, err) = parse_pattern(b.string())
        if err != nil {
            panic(err)
        }
        pats = pats.appending(pat)
    }
    let methods = ["", "GET ", "HEAD ", "POST "]
    let hosts = ["", "h1", "h2"]
    let segs = ["/a", "/b", "/{x}"]
    let final_segs = ["/a", "/b", "/{f}", "/{m...}", "/{$}"]
    let g = gen_concat(gen_choice(methods), gen_choice(hosts), gen_star(3, gen_choice(segs)), gen_choice(final_segs))
    g(collect)
    return pats
}

// A generator is a function that calls its argument with the strings that it
// generates.
type Generator = ((string) -> unit) -> unit

// gen_const generates a single constant string.
function gen_const(s: string) -> Generator {
    return function(collect: (string) -> unit) {
        collect(s)
    }
}

// gen_choice generates all the strings in its argument.
function gen_choice(choices: [string]) -> Generator {
    return function(collect: (string) -> unit) {
        for c in choices {
            collect(c)
        }
    }
}

// gen_concat2 generates the cross product of the strings of g1 concatenated
// with those of g2.
function gen_concat2(g1: Generator, g2: Generator) -> Generator {
    return function(collect: (string) -> unit) {
        g1(function(s1: string) {
            g2(function(s2: string) {
                collect(s1 + s2)
            })
        })
    }
}

// gen_concat generalizes genConcat2 to any number of generators.
function gen_concat(gs: [Generator]...) -> Generator {
    if gs.length() == 0 {
        return gen_const("")
    }
    return gen_concat2(gs[0], gen_concat(gs[1..]...))
}

// gen_repeat generates strings of exactly n copies of g's strings.
function gen_repeat(n: integer, g: Generator) -> Generator {
    if n == 0 {
        return gen_const("")
    }
    return gen_concat(g, gen_repeat(n - 1, g))
}

// gen_star (named after the Kleene star) generates 0, 1, 2, ..., max
// copies of the strings of g.
function gen_star(max: integer, g: Generator) -> Generator {
    return function(collect: (string) -> unit) {
        {
            let mutable i = 0
            while i <= max {
                gen_repeat(i, g)(collect)
                i += 1
            }
        }
    }
}

export function benchmark_multi_conflicts(mutable b: &testing::B) {
    // How fast is indexing if the corpus is all multis?
    const N_MULTIS = 1000
    let mutable pats: [&Pattern] = nil
    {
        let mutable i = 0
        while i < N_MULTIS {
            pats = pats.appending(must_parse_pattern(b, fmt::sprintf("/a/b/{x}/d%d/", i)))
            i += 1
        }
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable idx = RoutingIndex {}
            for p in pats {
                let got = index_conflicts(p, &idx)
                if got.length() != 0 {
                    b.common.fatalf("got %d conflicts, want 0", got.length())
                }
                idx.add_pattern(p)
            }
            if i == 0 {
                {
                    let g = idx.multis.length()
                    let w = N_MULTIS
                    if g != w {
                        b.common.fatalf("got %d multis, want %d", g, w)
                    }
                }
            }
            i += 1
        }
    }
}
