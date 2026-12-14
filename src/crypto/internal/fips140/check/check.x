// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package check implements the FIPS 140 load-time code+data verification.
// Every FIPS package providing cryptographic functionality except hmac and sha256
// must import crypto/internal/fips140/check, so that the verification happens
// before initialization of package global variables.
// The hmac and sha256 packages are used by this package, so they cannot import it.
// Instead, those packages must be careful not to change global variables during init.
// (If necessary, we could have check call a PostCheck function in those packages
// after the check has completed.)

// Translated from go1.27.5 src/crypto/internal/fips140/check/check.go
module check

import crypto.internal.fips140
import crypto.internal.fips140.hmac
import crypto.internal.fips140.sha256
import crypto.internal.fips140deps.byteorder
import crypto.internal.fips140deps.godebug
import io
import unsafe

//go:linkname verified crypto/internal/fips140/check.Verified
// verified is set when verification succeeded. It can be expected to always be
// true when `fips140::enabled` is true, or init would have panicked.
export let mutable verified: boolean

// linkinfo holds the go:fipsinfo symbol prepared by the linker.
// See cmd/link/internal/ld/fips.go for details.
//go:linkname linkinfo go:fipsinfo
export let mutable linkinfo: struct { export magic: [byte; 16], export sum: [byte; 32], export self: uintptr, export sects: [struct { export start: unsafe::Pointer, export end: unsafe::Pointer }; 4] }

// "\xff"+fipsMagic is the expected linkinfo.Magic.
// We avoid writing that explicitly so that the string does not appear
// elsewhere in normal binaries, just as a precaution.
const FIPS_MAGIC = " Go fipsinfo \xff\x00"

//go:linkname zero_sum crypto/internal/fips140/check.zeroSum
let mutable zero_sum: [byte; 32]

function init() {
    if not fips140::enabled {
        return
    }
    {
        let err = fips140::supported()
        if err != nil {
            panic("fips140: " + err.error())
        }
    }
    if linkinfo.magic[0] != 0xff or linkinfo.magic[1..] as string != FIPS_MAGIC or linkinfo.sum == zero_sum {
        panic("fips140: no verification checksum found")
    }
    let mutable h = hmac::new(sha256::new, ([byte])::with_length(32))
    let w = h as io::Writer
    w.write("go fips object v1\n" as [byte])
    let nbuf: [byte; 8] = ([byte; 8])::zero()
    for sect in linkinfo.sects {
        let n = (sect.end as uintptr) - (sect.start as uintptr)
        byteorder::be_put_uint64(nbuf[..], n as uint64)
        w.write(nbuf[..])
        w.write(unsafe::slice(sect.start as &byte, n))
    }
    let sum = h.sum(nil)
    if sum as [byte; 32] != linkinfo.sum {
        panic("fips140: verification mismatch")
    }
    sum.clear()
    nbuf[..].clear()
    h.reset()
    if godebug::value("fips140") == "debug" {
        println("fips140: verified code+data")
    }
    verified = true
}
