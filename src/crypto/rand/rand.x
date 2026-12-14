// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package rand implements a cryptographically secure
// random number generator.

// Translated from go1.27.5 src/crypto/rand/rand.go
module rand

import crypto.internal.boring
import crypto.internal.fips140.drbg
import crypto.internal.rand
import io
import unsafe as _
import crypto.internal.rand as _

//go:linkname reader crypto/rand.Reader
// reader is a global, shared instance of a cryptographically
// secure random number generator. It is safe for concurrent use.
// - On Linux, FreeBSD, Dragonfly, and Solaris, Reader uses getrandom(2).
// - On legacy Linux (< 3.17), Reader opens /dev/urandom on first use.
// - On macOS, iOS, and OpenBSD Reader, uses arc4random_buf(3).
// - On NetBSD, Reader uses the kern.arandom sysctl.
// - On Windows, Reader uses the ProcessPrng API.
// - On js/wasm, Reader uses the Web Crypto API.
// - On wasip1/wasm, Reader uses random_get.
// In FIPS 140-3 mode, the output passes through an SP 800-90A Rev. 1
// Deterministric Random Bit Generator (DRBG).
export let reader: io::Reader = rand::reader

// fatal is [runtime.fatal], pushed via linkname.
//go:linkname fatal crypto/rand.fatal
extern function fatal(_: string)

//go:linkname read crypto/rand.Read
// read fills b with cryptographically secure random bytes. It never returns an
// error, and always fills b entirely.
// Read calls `io::read_full` on `reader` and crashes the program irrecoverably if
// an error is returned. The default Reader uses operating system APIs that are
// documented to never return an error on all but legacy Linux systems.
export function read(b: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    if rand::is_default_reader(reader) {
        if boring::ENABLED {
            (_, err) = io::read_full(boring::RAND_READER, b)
        } else {
            drbg::read(b)
        }
    } else {
        let bb = ([byte])::with_length(b.length())
        (_, err) = io::read_full(reader, bb)
        b.copy_from(bb)
    }
    if err != nil {
        fatal("crypto/rand: failed to read random data (see https://go.dev/issue/66821): " + err.error())
        panic("unreachable")
    }
    return (b.length(), nil)
}
