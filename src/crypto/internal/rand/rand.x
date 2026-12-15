// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/internal/rand/rand.x
module rand

import crypto.internal.boring
import crypto.internal.fips140.drbg
import crypto.internal.randutil
import internal.godebug
import io
import unsafe as _

// DefaultReader aliases `drbg::DefaultReader`, so that `Reader`
// does not have an exported DefaultReader field.
alias DefaultReader = drbg::DefaultReader

struct Reader {
    default_reader_field: DefaultReader,
}

export function (r: Reader).read(b: [byte]) -> (integer, Error) {
    if boring::ENABLED {
        {
            let (_, err) = boring::RAND_READER.read(b)
            if err != nil {
                panic("crypto/rand: boring RandReader failed: " + err.error())
            }
        }
        return (b.length(), nil)
    }
    drbg::read(b)
    return (b.length(), nil)
}

//x:linkname reader crypto/internal/rand.Reader
// reader is an io.Reader that calls `drbg::read`.
// It should be used internally instead of [crypto/rand.Reader], because the
// latter can be set by applications outside of tests. These applications then
// risk breaking between Go releases, if the way the Reader is used changes.
export let reader: io::Reader = Reader {}

function init() {
    drbg::set_default_reader(reader)
}

// set_testing_reader overrides all calls to `drbg::read`. The Read method of
// r must never return an error or return short.
// SetTestingReader panics when building against Go Cryptographic Module v1.0.0.
// SetTestingReader is pulled by [testing/cryptotest.SetGlobalRandom] via go:linkname.
//x:linkname set_testing_reader crypto/internal/rand.SetTestingReader
export function set_testing_reader(r: io::Reader) {
    testing_reader = r
    fips140_set_testing_reader(r)
}

//x:linkname testing_reader crypto/internal/rand.testingReader
let mutable testing_reader: io::Reader

let mutable cryptocustomrand = godebug::new("cryptocustomrand")

//x:linkname custom_reader crypto/internal/rand.CustomReader
// custom_reader returns `reader` or, only if the GODEBUG setting
// "cryptocustomrand=1" is set, the provided io.Reader.
// If returning a non-default Reader, it calls `randutil::maybe_read_byte` on it,
// unless it's the global testing Reader set with `set_testing_reader`.
export function custom_reader(r: io::Reader) -> io::Reader {
    if cryptocustomrand.value() == "1" {
        if not is_default_reader(r) {
            if r != testing_reader {
                randutil::maybe_read_byte(r)
            }
            cryptocustomrand.inc_non_default()
        }
        return r
    }
    return reader
}
