// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/iotest/writer.go
module iotest

import io

// truncate_writer returns a Writer that writes to w
// but stops silently after n bytes.
export function truncate_writer(w: io::Writer, n: int64) -> io::Writer {
    return &TruncateWriter { w: w, n: n }
}

struct TruncateWriter {
    w: io::Writer,
    n: int64,
}

export function (mutable t: &TruncateWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if t.n <= 0 {
        return (p.length(), nil)
    }
    n = p.length()
    if n as int64 > t.n {
        n = t.n as integer
    }
    (n, err) = t.w.write(p[0..<n])
    t.n -= n as int64
    if err == nil {
        n = p.length()
    }
    return (n, err)
}
