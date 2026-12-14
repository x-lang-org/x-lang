// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Non-constant duplicate keys/cases should not be reported
// as errors by the compiler.

// X 0.0.1 — test/fixedbugs/issue28078.x
module p

import unsafe

function f() {
    _ = { 0: 0, nil as unsafe::Pointer as uintptr: 0 }
    when 0 as uintptr is {
        0 => {
        }
        nil as unsafe::Pointer as uintptr => {
        }
    }
    when nil as any is {
        nil => {
        }
        nil => {
        }
    }
    _ = { nil: 0, nil: 0 }
}
