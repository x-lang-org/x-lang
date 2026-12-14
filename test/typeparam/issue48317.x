// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48317.x
module main

import encoding.json

export struct A<T> {
    export f1: string,
    export f2: T,
    export b: B,
}

export struct B {
    export f4: integer,
}

function a<T>() {
    let data = "{\"t1\":\"1\",\"t2\":2,\"t3\":{\"t4\":4}}"
    let mutable a1 = A<T> {}
    {
        let err = json::unmarshal(data as [byte], &a1)
        if err != nil {
            panic(err)
        }
    }
    {
        let (bytes, err) = json::marshal(&a1)
        if err != nil {
            panic(err)
        } else if bytes as string != data {
            panic(bytes as string)
        }
    }
}

function main() {
    a<integer>()
}
