// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24159.x
module p

alias IntAlias = integer

function f() {
    when nil as any is {
        0 as uint8 => {
        }
        0 as byte => {
        }
        0 as int32 => {
        }
        0 as character => {
        }
        0 as integer => {
        }
        0 as IntAlias => {
        }
    }
}
