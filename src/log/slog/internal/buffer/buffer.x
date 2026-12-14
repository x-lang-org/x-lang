// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package buffer provides a pool-allocated byte buffer.

// Translated from go1.27.5 src/log/slog/internal/buffer/buffer.go
module buffer

import sync

// Buffer is a byte buffer.
// This implementation is adapted from the unexported type buffer
// in go/src/fmt/print.go.
export type Buffer = [byte]

// Having an initial size gives a dramatic speedup.
let mutable buf_pool = sync::Pool { new: function() -> any {
    let mutable b = ([byte])::with_capacity(1024)
    return (&b) as &Buffer
} }

export function new() -> &Buffer {
    return assert_as<&Buffer>(buf_pool.get())
}

export function (mutable b: &Buffer).free() {
    // To reduce peak allocation, return only smaller buffers to the pool.
    const MAX_BUFFER_SIZE = 16 << 10
    if (*b).capacity() <= MAX_BUFFER_SIZE {
        *b = (*b)[..<0]
        buf_pool.put(b)
    }
}

export function (mutable b: &Buffer).reset() {
    b.set_len(0)
}

export function (mutable b: &Buffer).write(p: [byte]) -> (integer, Error) {
    *b = (*b).extend(p)
    return (p.length(), nil)
}

export function (mutable b: &Buffer).write_string(s: string) -> (integer, Error) {
    *b = (*b).extend(s)
    return (s.length(), nil)
}

export function (mutable b: &Buffer).write_byte(c: byte) -> Error {
    *b = (*b).appending(c)
    return nil
}

export function (b: &Buffer).string() -> string {
    return (*b) as string
}

export function (b: &Buffer).len() -> integer {
    return (*b).length()
}

export function (mutable b: &Buffer).set_len(n: integer) {
    *b = (*b)[..<n]
}
