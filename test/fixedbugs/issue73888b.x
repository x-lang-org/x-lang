// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73888b.x
module main

export struct SourceRange {
    x: integer,
    y: integer,
}

export function (r: &SourceRange).string() -> string {
    return "hello"
}

export interface SourceNode {
    function source_range()
}

type TestNode = SourceRange

export function (tn: TestNode).source_range() {
}

function main() {
    let n = SourceRange { x: 1, y: 1 } as TestNode
    errorf(n)
}

//x:noinline
export function errorf(n: SourceNode) {
    n.source_range()
}
