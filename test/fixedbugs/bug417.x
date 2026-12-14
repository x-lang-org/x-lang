// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Some indirect uses of types crashed gccgo, because it assumed that
// the size of the type was known before it had been computed.

// X 0.0.1 — test/fixedbugs/bug417.x
module p

export struct S1 {
    p: &[S3; 1],
    s: [[S3; 1]],
    m: {integer: [S3; 1]},
    c: Channel<[S3; 1]>,
    i: interface { private function f(_: [S3; 1]) -> [S3; 1] },
    f: ([S3; 1]) -> [S3; 1],
}

export struct S2 {
    p: &struct { export f: S3 },
    s: [struct { export f: S3 }],
    m: {integer: struct { export f: S3 }},
    c: Channel<struct { export f: S3 }>,
    i: interface { private function f(_: struct { export f: S3 }) -> struct { export f: S3 } },
    f: (struct { export f: S3 }) -> struct { export f: S3 },
}

export struct S3 {
    export i: integer,
}
