// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

/*
A trivial example of wrapping a C library in Go.
For a more complex example and explanation,
see misc/cx/gmp/gmp.go.
*/

module stdio

import "C" as c
import unsafe

export type File = C::FILE

export function (mutable f: &File).write_string(mutable s: string) {
    let mutable p = C::c_string(s)
    C::fputs(p, (f as (&C::FILE)))
    C::free((p as unsafe::Pointer))
    f.flush()
}

export function (mutable f: &File).flush() {
    C::fflush((f as (&C::FILE)))
}

export let greeting = C::go_string(C::greeting)

export let gbytes = C::go_bytes((C::greeting as unsafe::Pointer), C::int(greeting.length()))
