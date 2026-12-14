// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/math.go
module quic

function abs<T: integer | int64>(a: T) -> T {
    if a < 0 {
        return -a
    }
    return a
}
