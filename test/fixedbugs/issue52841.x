// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 52841: gofrontend crashed writing export data

// X 0.0.1 — test/fixedbugs/issue52841.x
module p

export function f() {
    let x = ([[interface { function method9(); function method10() }; 1]; 17]) { function() -> [interface { function method9(); function method10() }; 1] {
        let v47: [interface { function method9(); function method10() }; 1] = ([interface { function method10(); function method9() }; 1])::zero()
        return v47
    }(), function(v48: string) -> [interface { function method9(); function method10() }; 1] {
        let v49: [interface { function method9(); function method10() }; 1] = ([interface { function method10(); function method9() }; 1])::zero()
        return v49
    }("440") }
    _ = x
}
