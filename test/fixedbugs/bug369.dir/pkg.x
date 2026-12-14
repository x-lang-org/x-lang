// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug369.dir/pkg.x
module pkg

export function non_ascii(b: [byte], mutable i: integer) -> integer {
    {
        i = 0
        while i < b.length() {
            if b[i] >= 0x80 {
                break
            }
            i += 1
        }
    }
    return i
}
