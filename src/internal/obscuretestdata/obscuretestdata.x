// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package obscuretestdata contains functionality used by tests to more easily
// work with testdata that must be obscured primarily due to
// golang.org/issue/34986.

// Translated from go1.27.5 src/internal/obscuretestdata/obscuretestdata.go
module obscuretestdata

import encoding.base64
import io
import os

// rot13 returns the rot13 encoding or decoding of its input.
export function rot13(data: [byte]) -> [byte] {
    let mutable out = ([byte])::with_length(data.length())
    out.copy_from(data)
    for (i, c) in out {
        when {
            ('A' <= c and c <= 'M') or ('a' <= c and c <= 'm') => {
                out[i] = c + 13
            }
            ('N' <= c and c <= 'Z') or ('n' <= c and c <= 'z') => {
                out[i] = c - 13
            }
        }
    }
    return out
}

// decode_to_temp_file decodes the named file to a temporary location.
// If successful, it returns the path of the decoded file.
// The caller is responsible for ensuring that the temporary file is removed.
export function decode_to_temp_file(name: string) -> (string, Error) {
    let mutable err: Error = nil
    let mutable f: &os::File = nil
    (f, err) = os::open(name)
    if err != nil {
        return ("", err)
    }
    defer f.close()
    let mutable tmp: &os::File = nil
    (tmp, err) = os::create_temp("", "obscuretestdata-decoded-")
    if err != nil {
        return ("", err)
    }
    {
        let (_, err) = io::copy(tmp, base64::new_decoder(base64::std_encoding, f))
        if err != nil {
            tmp.close()
            os::remove(tmp.name())
            return ("", err)
        }
    }
    {
        let err = tmp.close()
        if err != nil {
            os::remove(tmp.name())
            return ("", err)
        }
    }
    return (tmp.name(), nil)
}

// read_file reads the named file and returns its decoded contents.
export function read_file(name: string) -> ([byte], Error) {
    let (mutable f, err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return io::read_all(base64::new_decoder(base64::std_encoding, f))
}
