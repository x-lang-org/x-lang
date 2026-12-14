// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/quote.go
module jsontext

import encoding.json.internal.jsonflags
import encoding.json.internal.jsonwire

// append_quote appends a double-quoted JSON string literal representing src
// to dst and returns the extended buffer.
// It uses the minimal string representation per RFC 8785, section 3.2.2.2.
// Invalid UTF-8 bytes are replaced with the Unicode replacement character
// and an error is returned at the end indicating the presence of invalid UTF-8.
// The dst must not overlap with the src.
export function append_quote<Bytes: [byte] | string>(mutable dst: [byte], src: Bytes) -> ([byte], Error) {
    let mutable err: Error = nil
    (dst, err) = jsonwire::append_quote(dst, src as [byte], &jsonflags::Flags {})
    if err != nil {
        err = &SyntacticError { err: err }
    }
    return (dst, err)
}

// append_unquote appends the decoded interpretation of src as a
// double-quoted JSON string literal to dst and returns the extended buffer.
// The input src must be a JSON string without any surrounding whitespace.
// Invalid UTF-8 bytes are replaced with the Unicode replacement character
// and an error is returned at the end indicating the presence of invalid UTF-8.
// Any trailing bytes after the JSON string literal results in an error.
// The dst must not overlap with the src.
export function append_unquote<Bytes: [byte] | string>(mutable dst: [byte], src: Bytes) -> ([byte], Error) {
    let mutable err: Error = nil
    (dst, err) = jsonwire::append_unquote(dst, src as [byte])
    if err != nil {
        err = &SyntacticError { err: err }
    }
    return (dst, err)
}
