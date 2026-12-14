// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue63490.x
module main

export struct ResourceFunc {
    junk: [integer; 8],
    base: AssignmentBaseResource,
}

export struct SubscriptionAssignmentResource {
    base: AssignmentBaseResource,
}

struct AssignmentBaseResource {}

//x:noinline
function (a: AssignmentBaseResource).f(s: string) -> ResourceFunc {
    println(s)
    return ResourceFunc {}
}

//x:noinline
export function (r: SubscriptionAssignmentResource).hi() -> ResourceFunc {
    let mutable rf = r.base.f("Hello world")
    rf.base = r.base
    return rf
}

function main() {
    let r = SubscriptionAssignmentResource {}
    r.hi()
}
