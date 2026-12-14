// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/internal/fips140/export_test.x
module fips140

export struct TestType {
    export a: string,
    export b: string,
    export c: string,
}

export struct TestType2 {
    export a: string,
    export b: string,
    export c: string,
    export d: string,
    export e: string,
}

//x:noinline
export function dynamic_string() -> string {
    return "dyn"
}

//x:noinline
export function literals() -> ([TestType], [TestType2]) {
    let mutable a: [TestType] = nil
    let mutable b: [TestType2] = nil
    a = a.appending(TestType { a: "a", b: "", c: "" })
    a = a.appending(TestType { a: "a", b: dynamic_string(), c: "" })
    b = b.appending(TestType2 { a: "a", b: "", c: "", d: "", e: "" })
    b = b.appending(TestType2 { a: "a", b: dynamic_string(), c: "", d: "d", e: dynamic_string() })
    return (a, b)
}
