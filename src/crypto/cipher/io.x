// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/cipher/io.go
module cipher

import io

// StreamReader wraps a `Stream` into an `io::Reader`. It calls XORKeyStream
// to process each slice of data which passes through.
export struct StreamReader {
    export s: Stream,
    export r: io::Reader,
}

export function (r: StreamReader).read(dst: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = r.r.read(dst)
    r.s.xor_key_stream(dst[..<n], dst[..<n])
    return (n, err)
}

// StreamWriter wraps a `Stream` into an io.Writer. It calls XORKeyStream
// to process each slice of data which passes through. If any `StreamWriter.write`
// call returns short then the StreamWriter is out of sync and must be discarded.
// A StreamWriter has no internal buffering; `StreamWriter.close` does not need
// to be called to flush write data.
export struct StreamWriter {
    export s: Stream,
    export w: io::Writer,
    export err: Error,
}

export function (w: StreamWriter).write(src: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let c = ([byte])::with_length(src.length())
    w.s.xor_key_stream(c, src)
    (n, err) = w.w.write(c)
    if n != src.length() and err == nil {
        err = io::err_short_write
    }
    return (n, err)
}

// StreamWriter.close closes the underlying Writer and returns its Close return value, if the Writer
// is also an io.Closer. Otherwise it returns nil.
export function (w: StreamWriter).close() -> Error {
    {
        let (c, ok) = try_as<io::Closer>(w.w)
        if ok {
            return c.close()
        }
    }
    return nil
}
