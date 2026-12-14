// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/ctrkdf.go
module gcm

import crypto.internal.fips140
import crypto.internal.fips140.aes
import unsafe as _

// CounterKDF implements a KDF in Counter Mode instantiated with CMAC-AES,
// according to NIST SP 800-108 Revision 1 Update 1, Section 4.1.
// It produces a 256-bit output, and accepts a 8-bit Label and a 96-bit Context.
// It uses a counter of 16 bits placed before the fixed data. The fixed data is
// the sequence Label || 0x00 || Context. The L field is omitted, since the
// output key length is fixed.
// It's optimized for use in XAES-256-GCM (https://c2sp.org/XAES-256-GCM),
// rather than for exposing it to applications as a stand-alone KDF.
export struct CounterKDF {
    mac: CMAC,
}

//go:linkname new_counter_kdf crypto/internal/fips140/aes/gcm.NewCounterKDF
// new_counter_kdf creates a new CounterKDF with the given key.
export function new_counter_kdf(b: &aes::Block) -> &CounterKDF {
    return &CounterKDF { mac: *new_cmac(b) }
}

// CounterKDF.derive_key derives a key from the given label and context.
export function (mutable kdf: &CounterKDF).derive_key(label: byte, context: [byte; 12]) -> [byte; 32] {
    fips140::record_approved()
    let output: [byte; 32] = ([byte; 32])::zero()
    let mutable input: [byte; aes::BLOCK_SIZE] = ([byte; 16])::zero()
    input[2] = label
    input[4..].copy_from(context[..])
    input[1] = 0x01
    let k1 = kdf.mac.mac(input[..])
    input[1] = 0x02
    let k2 = kdf.mac.mac(input[..])
    output[..].copy_from(k1[..])
    output[aes::BLOCK_SIZE..].copy_from(k2[..])
    return output
}
