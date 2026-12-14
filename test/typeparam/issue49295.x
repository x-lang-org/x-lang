// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49295.x
module main

import io

export struct Reader {
    buf: [byte],
}

export type Token = &[byte; 16]

export function read<T>(mutable r: &Reader) -> (T, Error) {
    let mutable t: T = T::zero()
    let mutable err: Error = nil
    {
        let n = t.length()
        if r.buf.length() >= n {
            t = r.buf[..<n] as T
            r.buf = r.buf[n..]
            return (t, err)
        }
    }
    err = io::eof
    return (t, err)
}

function main() {
    let r = &Reader { buf: "0123456789abcdef" as [byte] }
    let (token, err) = read<Token>(r)
    (_, _) = (token, err)
}
