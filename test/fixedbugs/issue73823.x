// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73823.x
module p

export interface Backend {
    function hash(ignores: ([byte], [byte]) -> boolean) -> (uint32, Error)
}

struct Backend_inner {}

function first() -> ([byte], [byte]) {
    let key: [byte] = nil
    let value: [byte] = nil
    return (key, value)
}

export function (b: &Backend_inner).view(fn: () -> Error) -> Error {
    return nil
}

export function (mutable b: &Backend_inner).hash(ignores: ([byte], [byte]) -> boolean) -> (uint32, Error) {
    let err = b.view(function() -> Error {
        {
            let (mutable next, _) = first()
            while next != nil {
                _ = next
                (next, _) = first()
            }
        }
        return nil
    })
    return (0, err)
}

function defragdb() -> Error {
    {
        let (mutable next, _) = first()
        while next != nil {
            _ = f(next)
            for_each(function(k: [byte], v: [byte]) -> Error {
                _ = next
                return nil
            })
            (next, _) = first()
        }
    }
    return nil
}

export function for_each(fn: ([byte], [byte]) -> Error) -> Error {
    {
        let (mutable k, mutable v) = first()
        while k != nil {
            {
                let err = fn(k, v)
                if err != nil {
                    return err
                }
            }
            (k, v) = first()
        }
    }
    return nil
}

//x:noinline
function f(_: any) -> string {
    return ""
}
