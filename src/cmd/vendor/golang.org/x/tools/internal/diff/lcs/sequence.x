// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/diff/lcs/sequence.go
module lcs

// Sequences abstracts a pair of sequences, A and B.
interface Sequences {
    private function lengths() -> (integer, integer)
    private function common_prefix_len(ai: integer, aj: integer, bi: integer, bj: integer) -> integer
    private function common_suffix_len(ai: integer, aj: integer, bi: integer, bj: integer) -> integer
}

struct BytesSeqs {
    a: [byte],
    b: [byte],
}

function (s: BytesSeqs).lengths() -> (integer, integer) {
    return (s.a.length(), s.b.length())
}

function (s: BytesSeqs).common_prefix_len(ai: integer, aj: integer, bi: integer, bj: integer) -> integer {
    return common_prefix_len(s.a[ai..<aj].clip(), s.b[bi..<bj].clip())
}

function (s: BytesSeqs).common_suffix_len(ai: integer, aj: integer, bi: integer, bj: integer) -> integer {
    return common_suffix_len(s.a[ai..<aj].clip(), s.b[bi..<bj].clip())
}

struct RunesSeqs {
    a: [character],
    b: [character],
}

function (s: RunesSeqs).lengths() -> (integer, integer) {
    return (s.a.length(), s.b.length())
}

function (s: RunesSeqs).common_prefix_len(ai: integer, aj: integer, bi: integer, bj: integer) -> integer {
    return common_prefix_len(s.a[ai..<aj].clip(), s.b[bi..<bj].clip())
}

function (s: RunesSeqs).common_suffix_len(ai: integer, aj: integer, bi: integer, bj: integer) -> integer {
    return common_suffix_len(s.a[ai..<aj].clip(), s.b[bi..<bj].clip())
}

struct LinesSeqs {
    a: [string],
    b: [string],
}

function (s: LinesSeqs).lengths() -> (integer, integer) {
    return (s.a.length(), s.b.length())
}

function (s: LinesSeqs).common_prefix_len(ai: integer, aj: integer, bi: integer, bj: integer) -> integer {
    return common_prefix_len(s.a[ai..<aj], s.b[bi..<bj])
}

function (s: LinesSeqs).common_suffix_len(ai: integer, aj: integer, bi: integer, bj: integer) -> integer {
    return common_suffix_len(s.a[ai..<aj], s.b[bi..<bj])
}

// common_prefix_len returns the length of the common prefix of a[ai:aj] and b[bi:bj].
function common_prefix_len<T: Comparable>(a: [T], b: [T]) -> integer {
    let n = min(a.length(), b.length())
    let mutable i = 0
    while i < n and a[i] == b[i] {
        i += 1
    }
    return i
}

// common_suffix_len returns the length of the common suffix of a[ai:aj] and b[bi:bj].
function common_suffix_len<T: Comparable>(a: [T], b: [T]) -> integer {
    let n = min(a.length(), b.length())
    let mutable i = 0
    while i < n and a[a.length() - 1 - i] == b[b.length() - 1 - i] {
        i += 1
    }
    return i
}
