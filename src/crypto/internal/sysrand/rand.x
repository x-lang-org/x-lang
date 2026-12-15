// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package rand provides cryptographically secure random bytes from the
// operating system.

// X 0.0.3 — src/crypto/internal/sysrand/rand.x
module sysrand

import os
import sync
import sync.atomic
import time
import unsafe as _

//x:linkname first_use crypto/internal/sysrand.firstUse
let mutable first_use: atomic::Bool

//x:linkname warn_blocked crypto/internal/sysrand.warnBlocked
function warn_blocked() {
    println("crypto/rand: blocked for 60 seconds waiting to read random data from the kernel")
}

// fatal is `runtime::fatal`, pushed via linkname.
//x:linkname fatal crypto/internal/sysrand.fatal
extern function fatal(_: string)

//x:linkname testing_only_fail_read crypto/internal/sysrand.testingOnlyFailRead
let mutable testing_only_fail_read: boolean

//x:linkname read crypto/internal/sysrand.Read
// read fills b with cryptographically secure random bytes from the operating
// system. It always fills b entirely and crashes the program irrecoverably if
// an error is encountered. The operating system APIs are documented to never
// return an error on all but legacy Linux systems.
// Note that Read is not affected by [testing/cryptotest.SetGlobalRand], and it
// should not be used directly by algorithm implementations.
export function read(b: [byte]) {
    if first_use.compare_and_swap(false, true) {
        let mutable t = time::after_func(time::MINUTE, warn_blocked)
        defer t.stop()
    }
    {
        let err = read_inner(b)
        if err != nil or testing_only_fail_read {
            let mutable err_str: string = ""
            if not testing_only_fail_read {
                err_str = err.error()
            } else {
                err_str = "testing simulated failure"
            }
            fatal("crypto/rand: failed to read random data (see https://go.dev/issue/66821): " + err_str)
            panic("unreachable")
        }
    }
}

//x:linkname urandom_once crypto/internal/sysrand.urandomOnce
let mutable urandom_once: sync::Once

//x:linkname urandom_file crypto/internal/sysrand.urandomFile
let mutable urandom_file: &os::File

//x:linkname urandom_err crypto/internal/sysrand.urandomErr
let mutable urandom_err: Error

//x:linkname urandom_read crypto/internal/sysrand.urandomRead
function urandom_read(mutable b: [byte]) -> Error {
    urandom_once.do(function() {
        (urandom_file, urandom_err) = os::open("/dev/urandom")
    })
    if urandom_err != nil {
        return urandom_err
    }
    while b.length() > 0 {
        let (n, err) = urandom_file.read(b)
        if err != nil {
            return err
        }
        b = b[n..]
    }
    return nil
}
