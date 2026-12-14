// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mem_plan9.go
module runtime

import unsafe

function sbrk(mutable n: uintptr) -> unsafe::Pointer {
    let bl = bloc
    n = mem_round(n)
    if bl + n > bloc_max {
        if brk_((bl + n) as unsafe::Pointer) < 0 {
            return nil
        }
        bloc_max = bl + n
    }
    bloc += n
    return bl as unsafe::Pointer
}
