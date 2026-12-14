// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79274.x
module main

import math.big

export function f() {
    let mutable pg0_0: &integer = nil
    _ = pg0_0
    let u16_0: uint16 = 0
    let fnc = function(a: [[[integer; 3]]; 0], b: [[uint16; 9]; 14], c: [big::Int]) -> uint16 {
        pg0_0 = function() -> &integer {
            return nil
        }()
        return 0
    }
    fnc(([[[integer; 3]]; 0])::zero(), ([[uint16; 9]; 14]) { ([uint16; 9]) { fnc(([[[integer; 3]]; 0])::zero(), ([[uint16; 9]; 14]) { ([uint16; 9]) { min(fnc(([[[integer; 3]]; 0])::zero(), ([[uint16; 9]; 14]) { ([uint16; 9]) { 16 as uint16, 93 as uint16, 31 as uint16 }, ([uint16; 9]) { 5 as uint16, 69 as uint16 }, ([uint16; 9])::zero() }, []), u16_0), fnc(([[[integer; 3]]; 0])::zero(), ([[uint16; 9]; 14])::zero(), nil) }, ([uint16; 9]) { fnc(([[[integer; 3]]; 0])::zero(), ([[uint16; 9]; 14])::zero(), nil) }, ([uint16; 9])::zero() }, nil), 0 } }, nil)
}

function main() {
    f()
}
