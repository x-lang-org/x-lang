// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/export_test.go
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

//go:noinline
export function dynamic_string() -> string {
    return "dyn"
}

//go:noinline
export function literals() -> ([TestType], [TestType2]) {
    let mutable a: [TestType] = nil
    let mutable b: [TestType2] = nil
    a = a.appending(TestType { a: "a", b: "", c: "" })
    a = a.appending(TestType { a: "a", b: dynamic_string(), c: "" })
    b = b.appending(TestType2 { a: "a", b: "", c: "", d: "", e: "" })
    b = b.appending(TestType2 { a: "a", b: dynamic_string(), c: "", d: "d", e: dynamic_string() })
    return (a, b)
}
