// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/builder.go
module strings

import internal.abi
import internal.bytealg
import unicode.utf8
import unsafe

// A Builder is used to efficiently build a string using `Builder.write` methods.
// It minimizes memory copying. The zero value is ready to use.
// Do not copy a non-zero Builder.
export struct Builder {
    addr: &Builder,
    buf: [byte],
}

// Builder.copy_check implements a dynamic check to prevent modification after
// copying a non-zero Builder, which would be unsafe (see #25907, #47276).
// We cannot add a noCopy field to Builder, to cause vet's copylocks
// check to report copying, because copylocks cannot reliably
// discriminate the zero and nonzero cases.
function (mutable b: &Builder).copy_check() {
    if b.addr == nil {
        b.addr = abi::no_escape(b as unsafe::Pointer) as &Builder
    } else if b.addr != b {
        panic("strings: illegal use of non-zero Builder copied by value")
    }
}

// Builder.string returns the accumulated string.
export function (b: &Builder).string() -> string {
    return unsafe::string(unsafe::slice_data(b.buf), b.buf.length())
}

// Builder.len returns the number of accumulated bytes; b.Len() == len(b.String()).
export function (b: &Builder).len() -> integer {
    return b.buf.length()
}

// Builder.cap returns the capacity of the builder's underlying byte slice. It is the
// total space allocated for the string being built and includes any bytes
// already written.
export function (b: &Builder).cap() -> integer {
    return b.buf.capacity()
}

// Builder.reset resets the `Builder` to be empty.
export function (mutable b: &Builder).reset() {
    b.addr = nil
    b.buf = nil
}

// Builder.grow_inner copies the buffer to a new, larger buffer so that there are at least n
// bytes of capacity beyond b.buf.length().
function (mutable b: &Builder).grow_inner(n: integer) {
    let buf = bytealg::make_no_zero(2 * b.buf.capacity() + n)[..<b.buf.length()]
    buf.copy_from(b.buf)
    b.buf = buf
}

// Builder.grow grows b's capacity, if necessary, to guarantee space for
// another n bytes. After Grow(n), at least n bytes can be written to b
// without another allocation. If n is negative, Grow panics.
export function (mutable b: &Builder).grow(n: integer) {
    b.copy_check()
    if n < 0 {
        panic("strings.Builder.Grow: negative count")
    }
    if b.buf.capacity() - b.buf.length() < n {
        b.grow_inner(n)
    }
}

// Builder.write appends the contents of p to b's buffer.
// Write always returns p.length(), nil.
export function (mutable b: &Builder).write(p: [byte]) -> (integer, Error) {
    b.copy_check()
    b.buf = b.buf.extend(p)
    return (p.length(), nil)
}

// Builder.write_byte appends the byte c to b's buffer.
// The returned error is always nil.
export function (mutable b: &Builder).write_byte(c: byte) -> Error {
    b.copy_check()
    b.buf = b.buf.appending(c)
    return nil
}

// Builder.write_rune appends the UTF-8 encoding of Unicode code point r to b's buffer.
// It returns the number of bytes written and a nil error.
export function (mutable b: &Builder).write_rune(r: character) -> (integer, Error) {
    b.copy_check()
    let n = b.buf.length()
    b.buf = utf8::append_rune(b.buf, r)
    return (b.buf.length() - n, nil)
}

// Builder.write_string appends the contents of s to b's buffer.
// It returns the length of s and a nil error.
export function (mutable b: &Builder).write_string(s: string) -> (integer, Error) {
    b.copy_check()
    b.buf = b.buf.extend(s)
    return (s.length(), nil)
}
