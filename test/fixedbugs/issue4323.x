// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4323: inlining of functions with local variables
// forgets to typecheck the declarations in the inlined copy.

// X 0.0.1 — test/fixedbugs/issue4323.x
module main

struct Reader {
    export c: Channel<T>,
}

export struct T {
    export c: Channel<[byte]>,
}

let r = new_reader()

function new_reader() -> &Reader {
    return &Reader {}
}

export function (r: &Reader).read(n: integer) -> ([byte], Error) {
    let req = T { c: Channel<[byte]>::new() }
    r.c.send(req)
    return (req.c.receive(), nil)
}

function main() {
    let (s, err) = r.read(1)
    (_, _) = (s, err)
}
