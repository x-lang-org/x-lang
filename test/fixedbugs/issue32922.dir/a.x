// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue32922.dir/a.x
module a

export function a() -> integer {
    return p("count")
}

function p(which: string, args: [string]...) -> integer {
    when which is {
        "count" | "something" => {
            return 1
        }
        _ => {
            return 2
        }
    }
}
