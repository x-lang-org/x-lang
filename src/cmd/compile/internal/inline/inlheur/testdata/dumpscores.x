// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module dumpscores

export let mutable g: integer

function inlinable(mutable x: integer, mutable f: (integer) -> integer) -> integer {
    if x != 0 {
        return 1
    }
    g += noninl(x)
    return f(x)
}

function inlinable2(mutable x: integer) -> integer {
    return noninl(-x)
}

//x:noinline
function noninl(mutable x: integer) -> integer {
    return x + 1
}

function too_large_to_inline(mutable x: integer) -> integer {
    if x > 101 {
        return big(big(big(big(big(g + x)))))
    }
    if x < 100 {
        g += inlinable(101, inlinable2)
        if g == 101 {
            return 0
        }
        panic(inlinable2(3))
    }
    return g
}

function big(mutable q: integer) -> integer {
    return noninl(q) + noninl(-q)
}
