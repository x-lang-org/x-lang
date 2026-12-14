// asmcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/shortcircuit.x
module codegen

function eface_extract(e: any) -> integer {
    {
        let (x, ok) = try_as<integer>(e)
        if ok {
            return x
        }
    }
    return 0
}
