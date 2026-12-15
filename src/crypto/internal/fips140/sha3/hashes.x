// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/internal/fips140/sha3/hashes.x
module sha3

import unsafe as _

//x:linkname new224 crypto/internal/fips140/sha3.New224
// new224 returns a new Digest computing the SHA3-224 hash.
export function new224() -> &Digest {
    return &Digest { rate: RATE_K448, output_len: 28, dsbyte: DSBYTE_SHA3 }
}

//x:linkname new256 crypto/internal/fips140/sha3.New256
// new256 returns a new Digest computing the SHA3-256 hash.
export function new256() -> &Digest {
    return &Digest { rate: RATE_K512, output_len: 32, dsbyte: DSBYTE_SHA3 }
}

//x:linkname new384 crypto/internal/fips140/sha3.New384
// new384 returns a new Digest computing the SHA3-384 hash.
export function new384() -> &Digest {
    return &Digest { rate: RATE_K768, output_len: 48, dsbyte: DSBYTE_SHA3 }
}

//x:linkname new512 crypto/internal/fips140/sha3.New512
// new512 returns a new Digest computing the SHA3-512 hash.
export function new512() -> &Digest {
    return &Digest { rate: RATE_K1024, output_len: 64, dsbyte: DSBYTE_SHA3 }
}

const DSBYTE_SHA3 = 0b00000110

const DSBYTE_KECCAK = 0b00000001

const DSBYTE_SHAKE = 0b00011111

const DSBYTE_C_SHAKE = 0b00000100

// rateK[c] is the rate in bytes for Keccak[c] where c is the capacity in
// bits. Given the sponge size is 1600 bits, the rate is 1600 - c bits.
const RATE_K256 = (1600 - 256) / 8

const RATE_K448 = (1600 - 448) / 8

const RATE_K512 = (1600 - 512) / 8

const RATE_K768 = (1600 - 768) / 8

const RATE_K1024 = (1600 - 1024) / 8

//x:linkname new_legacy_keccak256 crypto/internal/fips140/sha3.NewLegacyKeccak256
// new_legacy_keccak256 returns a new Digest computing the legacy, non-standard
// Keccak-256 hash.
export function new_legacy_keccak256() -> &Digest {
    return &Digest { rate: RATE_K512, output_len: 32, dsbyte: DSBYTE_KECCAK }
}

//x:linkname new_legacy_keccak512 crypto/internal/fips140/sha3.NewLegacyKeccak512
// new_legacy_keccak512 returns a new Digest computing the legacy, non-standard
// Keccak-512 hash.
export function new_legacy_keccak512() -> &Digest {
    return &Digest { rate: RATE_K1024, output_len: 64, dsbyte: DSBYTE_KECCAK }
}
