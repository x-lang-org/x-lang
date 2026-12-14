// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/varint.go
module http3

// size_varint returns the size of the variable-length integer encoding of f.
// Copied from internal/quic/quicwire to break dependency that makes bundling
// into std more complicated.
function size_varint(v: uint64) -> integer {
    when {
        v <= 63 => {
            return 1
        }
        v <= 16383 => {
            return 2
        }
        v <= 1073741823 => {
            return 4
        }
        v <= 4611686018427387903 => {
            return 8
        }
        _ => {
            panic("varint too large")
        }
    }
}
