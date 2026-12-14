// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/cpu/cpu_s390x.go
module cpu

import unsafe as _

export const CACHE_LINE_PAD_SIZE = 256

//go:linkname hw_cap internal/cpu.HWCap
export let mutable hw_cap: uint

//go:linkname bit_is_set internal/cpu.bitIsSet
// bit_is_set reports whether the bit at index is set. The bit index
// is in big endian order, so bit index 0 is the leftmost bit.
function bit_is_set(bits: [uint64], index: uint) -> boolean {
    return bits[index / 64] & ((1 << 63) >> (index % 64)) != 0
}

// Function is the function code for the named function.
type Function = uint8

// KM{,A,C,CTR} function codes
const AES128: Function = 18

const AES192: Function = 19

const AES256: Function = 20

// K{I,L}MD function codes
const SHA1: Function = 1

const SHA256: Function = 2

const SHA512: Function = 3

const SHA3_224: Function = 32

const SHA3_256: Function = 33

const SHA3_384: Function = 34

const SHA3_512: Function = 35

const SHAKE128: Function = 36

const SHAKE256: Function = 37

// KLMD function codes
const GHASH: Function = 65

// KDSA function codes
const ECDSA_VERIFY_P256: Function = 1

const ECDSA_VERIFY_P384: Function = 2

const ECDSA_VERIFY_P521: Function = 3

const ECDSA_SIGN_P256: Function = 9

const ECDSA_SIGN_P384: Function = 10

const ECDSA_SIGN_P521: Function = 11

const EDDSA_VERIFY_ED25519: Function = 32

const EDDSA_VERIFY_ED448: Function = 36

const EDDSA_SIGN_ED25519: Function = 40

const EDDSA_SIGN_ED448: Function = 44

// QueryResult contains the result of a Query function
// call. Bits are numbered in big endian order so the
// leftmost bit (the MSB) is at index 0.
struct QueryResult {
    bits: [uint64; 2],
}

// QueryResult.has reports whether the given functions are present.
export function (q: &QueryResult).has(fns: [Function]...) -> boolean {
    if fns.length() == 0 {
        panic("no function codes provided")
    }
    for f in fns {
        if not bit_is_set(q.bits[..], f as uint) {
            return false
        }
    }
    return true
}

// Facility is a bit index for the named facility.
type Facility = uint8

// mandatory facilities
const ZARCH: Facility = 1

const STFLEF: Facility = 7

const LDISP: Facility = 18

const EIMM: Facility = 21

// miscellaneous facilities
const DFP: Facility = 42

const ETF3EH: Facility = 30

// cryptography facilities
const MSA: Facility = 17

const MSA3: Facility = 76

const MSA4: Facility = 77

const MSA5: Facility = 57

const MSA8: Facility = 146

const MSA9: Facility = 155

// vector facilities
const VXE: Facility = 135

const HWCAP_VX = 1 << 11

// FacilityList contains the result of an STFLE call.
// Bits are numbered in big endian order so the
// leftmost bit (the MSB) is at index 0.
struct FacilityList {
    bits: [uint64; 4],
}

// FacilityList.has reports whether the given facilities are present.
export function (s: &FacilityList).has(fs: [Facility]...) -> boolean {
    if fs.length() == 0 {
        panic("no facility bits provided")
    }
    for f in fs {
        if not bit_is_set(s.bits[..], f as uint) {
            return false
        }
    }
    return true
}

// The following feature detection functions are defined in cpu_s390x.s.
// They are likely to be expensive to call so the results should be cached.
extern function stfle() -> FacilityList

//go:linkname km_query internal/cpu.kmQuery
extern function km_query() -> QueryResult

//go:linkname kmc_query internal/cpu.kmcQuery
extern function kmc_query() -> QueryResult

//go:linkname kmctr_query internal/cpu.kmctrQuery
extern function kmctr_query() -> QueryResult

//go:linkname kma_query internal/cpu.kmaQuery
extern function kma_query() -> QueryResult

//go:linkname kimd_query internal/cpu.kimdQuery
extern function kimd_query() -> QueryResult

//go:linkname klmd_query internal/cpu.klmdQuery
extern function klmd_query() -> QueryResult

//go:linkname kdsa_query internal/cpu.kdsaQuery
extern function kdsa_query() -> QueryResult

function doinit() {
    options = [
        Option { name: "zarch", feature: &s390_x.has_zarch },
        Option { name: "stfle", feature: &s390_x.has_stfle },
        Option { name: "ldisp", feature: &s390_x.has_ldisp },
        Option { name: "msa", feature: &s390_x.has_msa },
        Option { name: "eimm", feature: &s390_x.has_eimm },
        Option { name: "dfp", feature: &s390_x.has_dfp },
        Option { name: "etf3eh", feature: &s390_x.has_etf3_eh },
        Option { name: "vx", feature: &s390_x.has_vx },
        Option { name: "vxe", feature: &s390_x.has_vxe },
        Option { name: "kdsa", feature: &s390_x.has_kdsa }
    ]
    let aes: [Function] = [AES128, AES192, AES256]
    let mutable facilities = stfle()
    s390_x.has_zarch = facilities.has(ZARCH)
    s390_x.has_stfle = facilities.has(STFLEF)
    s390_x.has_ldisp = facilities.has(LDISP)
    s390_x.has_eimm = facilities.has(EIMM)
    s390_x.has_dfp = facilities.has(DFP)
    s390_x.has_etf3_eh = facilities.has(ETF3EH)
    s390_x.has_msa = facilities.has(MSA)
    if s390_x.has_msa {
        let mutable km = km_query()
        let mutable kmc = kmc_query()
        s390_x.has_aes = km.has(aes...)
        s390_x.has_aescbc = kmc.has(aes...)
        if facilities.has(MSA4) {
            let mutable kmctr = kmctr_query()
            s390_x.has_aesctr = kmctr.has(aes...)
        }
        if facilities.has(MSA8) {
            let mutable kma = kma_query()
            s390_x.has_aesgcm = kma.has(aes...)
        }
        let mutable kimd = kimd_query()
        let mutable klmd = klmd_query()
        s390_x.has_sha1 = kimd.has(SHA1) and klmd.has(SHA1)
        s390_x.has_sha256 = kimd.has(SHA256) and klmd.has(SHA256)
        s390_x.has_sha512 = kimd.has(SHA512) and klmd.has(SHA512)
        s390_x.has_ghash = kimd.has(GHASH)
        let sha3: [Function] = [SHA3_224, SHA3_256, SHA3_384, SHA3_512, SHAKE128, SHAKE256]
        s390_x.has_sha3 = kimd.has(sha3...) and klmd.has(sha3...)
        s390_x.has_kdsa = facilities.has(MSA9)
        if s390_x.has_kdsa {
            let mutable kdsa = kdsa_query()
            s390_x.has_ecdsa = kdsa.has(ECDSA_VERIFY_P256, ECDSA_SIGN_P256, ECDSA_VERIFY_P384, ECDSA_SIGN_P384, ECDSA_VERIFY_P521, ECDSA_SIGN_P521)
            s390_x.has_eddsa = kdsa.has(EDDSA_VERIFY_ED25519, EDDSA_SIGN_ED25519, EDDSA_VERIFY_ED448, EDDSA_SIGN_ED448)
        }
    }
    s390_x.has_vx = is_set(hw_cap, HWCAP_VX)
    if s390_x.has_vx {
        s390_x.has_vxe = facilities.has(VXE)
    }
}

//go:linkname is_set internal/cpu.isSet
function is_set(hwc: uint, value: uint) -> boolean {
    return hwc & value != 0
}
