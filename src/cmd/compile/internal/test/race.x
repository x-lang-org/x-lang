// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !compiler_bootstrap

// Translated from go1.27.5 src/cmd/compile/internal/test/race.go
module test

// Issue 55357: data race when building multiple instantiations of
// generic closures with _ parameters.
export function issue55357() {
    struct U {
        export a: integer,
        export b: string,
        export c: string,
    }
    let mutable q = T55357<U> {}
    q.count()
    q.list()
    struct M {
        export a: int64,
        export b: uint32,
        export c: uint32,
    }
    let mutable q2 = T55357<M> {}
    q2.count()
    q2.list()
}

export struct T55357<T> {}

//go:noinline
function (q: &T55357<T>).do(w: boolean, v: boolean, fn: ([byte], T) -> Error) -> Error {
    return nil
}

export function (mutable q: &T55357<T>).count() -> (integer, Error) {
    let mutable n: integer = 0
    let err = q.do(false, false, function(kb: [byte], _: T) -> Error {
        n += 1
        return nil
    })
    return (n, err)
}

export function (mutable q: &T55357<T>).list() -> ([T], Error) {
    let mutable l: [T] = nil
    let err = q.do(false, true, function(_: [byte], v: T) -> Error {
        l = l.appending(v)
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    return (l, nil)
}
