// compile -l
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49249.x
module p

function f() -> integer {
    let mutable a = struct { s: struct { s: struct { byte: byte, float32: float32 } } } {}
    let b = struct { s: struct { s: struct { byte: byte, float32: float32 } } } {}
    _ = a
    return function() -> integer {
        return function() -> integer {
            a = struct { s: struct { s: struct { byte: byte, float32: float32 } } } { s: b.s }
            return 0
        }()
    }()
}

function g() -> integer {
    let mutable a = struct { s: [[struct { byte: byte, float32: float32 }; 1]; 1] } {}
    let b = struct { s: [[struct { byte: byte, float32: float32 }; 1]; 1] } {}
    _ = a
    return function() -> integer {
        return function() -> integer {
            a = struct { s: [[struct { byte: byte, float32: float32 }; 1]; 1] } { s: b.s }
            return 0
        }()
    }()
}
