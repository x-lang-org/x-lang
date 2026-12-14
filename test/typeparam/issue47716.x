// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47716.x
module main

import fmt
import unsafe

// size returns the size of type T
function size<T>(x: T) -> uintptr {
    return unsafe::sizeof(x)
}

// size returns the alignment of type T
function align<T>(x: T) -> uintptr {
    return unsafe::alignof(x)
}

export struct Tstruct<T> {
    f1: T,
    f2: integer,
}

// Tstruct.offset returns the offset of field f2 in the generic type Tstruct
function (r: &Tstruct<T>).offset() -> uintptr {
    return unsafe::offsetof(r.f2)
}

function main() {
    let v1 = 5 as integer
    {
        let got = size(v1)
        let want = unsafe::sizeof(v1)
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    {
        let got = align(v1)
        let want = unsafe::alignof(v1)
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let v2 = "abc"
    {
        let got = size(v2)
        let want = unsafe::sizeof(v2)
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    {
        let got = align(v2)
        let want = unsafe::alignof(v2)
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let mutable v3 = Tstruct<integer> {}
    {
        let got = unsafe::offsetof(v3.f2)
        let want = unsafe::sizeof(v1)
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let mutable v4 = Tstruct<any> {}
    let v5: any = nil
    {
        let got = unsafe::offsetof(v4.f2)
        let want = unsafe::sizeof(v5)
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    {
        let got = v3.offset()
        let want = unsafe::offsetof(v3.f2)
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    {
        let got = v4.offset()
        let want = unsafe::offsetof(v4.f2)
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
