// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Compiler rejected initialization of structs to composite literals
// in a non-static setting (e.g. in a function)
// when the struct contained a field named _.

// X 0.0.1 — test/fixedbugs/issue19482.x
module p

export struct T {
    _string: string,
}

function ok() {
    let x = T { _string: "check" }
    _ = x
    _ = T { _string: "et" }
}

let y = T { _string: "stare" }

let w = T { _: "look" }

function bad() {
    let z = T { _: "verse" }
    _ = z
    _ = T { _: "itinerary" }
}
