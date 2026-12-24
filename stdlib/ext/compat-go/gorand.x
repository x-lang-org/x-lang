// X standard library compatibility layer: Go math/rand (module gorand)
//
// Genuine PRNG implementation: Source/Source64 wrap the deterministic
// xorshift-based generator from core `random`; Rand adds Go-compatible
// integer, float, permutation, shuffle, read, normal and exponential draws,
// and Zipf implements Hormann-Derflinger rejection-inversion on top of Rand.
// Package-level functions operate on an explicit global default Rand seeded
// with 1 (X has no hidden auto-seeding; call gorand.seed for a new stream).

module gorand

import bytes
import errors
import limits
import math
import random

record GoRandSource {
    state: Random,
}

record GoRandSource64 {
    state: Random,
}

record GoRand {
    source: GoRandSource,
    norm_has: boolean,
    norm_value: float,
}

record GoRandZipf {
    r: GoRand,
    imax: float,
    v: float,
    q: float,
    s: float,
    oneminusq: float,
    oneminusqinv: float,
    hxm: float,
    hx0minus_hxm: float,
}

constant GORAND_DEFAULT = GoRand(
    source: GoRandSource(state: Random(state: 1)),
    norm_has: false,
    norm_value: 0.0)

// ---- Source / Source64 ----

function gorand_new_source(seed: integer) -> GoRandSource {
    return GoRandSource(state: random.from_seed(seed))
}

function gorand_new_source64(seed: integer) -> GoRandSource64 {
    return GoRandSource64(state: random.from_seed(seed))
}

function gorand_source_seed(mutable source: GoRandSource, seed: integer) {
    random.reseed(source.state, seed)
}

function gorand_source_int63(mutable source: GoRandSource) -> integer {
    return random.next_u63(source.state)
}

function gorand_source64_seed(mutable source: GoRandSource64, seed: integer) {
    random.reseed(source.state, seed)
}

function gorand_source64_int63(mutable source: GoRandSource64) -> integer {
    return random.next_u63(source.state)
}

function gorand_source64_uint64(mutable source: GoRandSource64) -> integer {
    return random.next_u64(source.state)
}

// ---- Rand construction and seeding ----

function gorand_new(source: GoRandSource) -> GoRand {
    return GoRand(source: source, norm_has: false, norm_value: 0.0)
}

function gorand_rand_seed(mutable r: GoRand, seed: integer) {
    gorand_source_seed(r.source, seed)
    r.norm_has = false
    r.norm_value = 0.0
}

// ---- Rand integer draws ----

function gorand_rand_int63(mutable r: GoRand) -> integer {
    return gorand_source_int63(r.source)
}

function gorand_rand_uint32(mutable r: GoRand) -> integer {
    let v = gorand_source_int63(r.source)
    return (v >> 31) & 4294967295
}

function gorand_rand_uint64(mutable r: GoRand) -> integer {
    let hi = gorand_rand_uint32(r)
    let lo = gorand_rand_uint32(r)
    return (hi << 32) | lo
}

function gorand_rand_int31(mutable r: GoRand) -> integer {
    return gorand_rand_int63(r) >> 32
}

function gorand_rand_int(mutable r: GoRand) -> integer {
    return gorand_rand_int63(r)
}

function gorand_rand_int63n(mutable r: GoRand, n: integer) -> integer {
    if n <= 0 then {
        _runtime_fail("gorand: Int63n requires n > 0")
    }
    return random.next_below_wide(r.source.state, n)
}

function gorand_rand_int31n(mutable r: GoRand, n: integer) -> integer {
    if n <= 0 then {
        _runtime_fail("gorand: Int31n requires n > 0")
    }
    if n <= 1 then {
        return 0
    }
    if (n & (n - 1)) == 0 then {
        return gorand_rand_int31(r) & (n - 1)
    }
    let remainder = (2147483647 % n + 1) % n
    let bound = 2147483647 - remainder
    let mutable value = gorand_rand_int31(r)
    while value > bound {
        value = gorand_rand_int31(r)
    }
    return value % n
}

function gorand_rand_intn(mutable r: GoRand, n: integer) -> integer {
    if n <= 0 then {
        _runtime_fail("gorand: Intn requires n > 0")
    }
    if n <= 2147483648 then {
        return gorand_rand_int31n(r, n)
    }
    return gorand_rand_int63n(r, n)
}

// ---- Rand floating-point draws ----

function gorand_rand_float64(mutable r: GoRand) -> float {
    let v = gorand_rand_int63(r)
    return (v as float) / 9223372036854775808.0
}

function gorand_rand_float32(mutable r: GoRand) -> float {
    return gorand_rand_float64(r) as float
}

// Box-Muller transform with a cached second value (standard normal).
function gorand_rand_norm_float64(mutable r: GoRand) -> float {
    if r.norm_has then {
        r.norm_has = false
        return r.norm_value
    }
    let u1 = 1.0 - gorand_rand_float64(r)
    let u2 = gorand_rand_float64(r)
    let radius = math.sqrt(-2.0 * math.log(u1))
    let angle = 2.0 * math.PI * u2
    let first = radius * math.cos(angle)
    r.norm_value = radius * math.sin(angle)
    r.norm_has = true
    return first
}

// Inverse-CDF exponential with rate 1.
function gorand_rand_exp_float64(mutable r: GoRand) -> float {
    let u = gorand_rand_float64(r)
    if u == 0.0 then {
        return 0.0
    }
    return -math.log(1.0 - u)
}

// ---- Rand slices and byte reads ----

function gorand_rand_read(mutable r: GoRand, data: Bytes) -> Result<integer, Error> {
    let total = bytes.length(data)
    let mutable index = 0
    let mutable word = 0
    while index < total {
        if (index % 8) == 0 then {
            word = gorand_rand_uint64(r)
        }
        let shift = (index % 8) * 8
        bytes.set(data, index, (word >> shift) & 255)
        index += 1
    }
    return Result.ok(value: total)
}

function gorand_rand_perm(mutable r: GoRand, n: integer) -> [integer] {
    if n < 0 then {
        _runtime_fail("gorand: Perm requires n >= 0")
    }
    return random.perm(r.source.state, n)
}

function gorand_rand_shuffle<T>(mutable r: GoRand, mutable items: [T]) {
    random.shuffle(r.source.state, items)
}

// ---- Zipf ----

function gorand_zipf_h(z: GoRandZipf, x: float) -> float {
    return math.exp(z.oneminusq * math.log(z.v + x)) * z.oneminusqinv
}

function gorand_zipf_hinv(z: GoRandZipf, x: float) -> float {
    return math.exp(z.oneminusqinv * math.log(z.oneminusq * x)) - z.v
}

function gorand_new_zipf(r: GoRand, s: float, v: float, imax: integer) -> Option<GoRandZipf> {
    if s <= 1.0 or v < 1.0 or imax < 0 then {
        return Option.none
    }
    let q = s
    let oneminusq = 1.0 - q
    let oneminusqinv = 1.0 / oneminusq
    let hxm = math.exp(oneminusq * math.log(v + (imax as float) + 0.5)) * oneminusqinv
    let h05 = math.exp(oneminusq * math.log(v + 0.5)) * oneminusqinv
    let hx0minus_hxm = h05 - math.exp(math.log(v) * (-q)) - hxm
    let h15 = math.exp(oneminusq * math.log(v + 1.5)) * oneminusqinv
    let hinv_value = math.exp(oneminusqinv * math.log(oneminusq * (h15 - math.exp(-q * math.log(v + 1.0))))) - v
    return Option.some(value: GoRandZipf(
        r: r,
        imax: imax as float,
        v: v,
        q: q,
        s: 1.0 - hinv_value,
        oneminusq: oneminusq,
        oneminusqinv: oneminusqinv,
        hxm: hxm,
        hx0minus_hxm: hx0minus_hxm))
}

function gorand_zipf_uint64(mutable z: GoRandZipf) -> integer {
    let mutable k = 0.0
    let mutable accepted = false
    while not accepted {
        let rnd = gorand_rand_float64(z.r)
        let ur = z.hxm + rnd * z.hx0minus_hxm
        let x = gorand_zipf_hinv(z, ur)
        k = math.floor(x + 0.5)
        if k - x <= z.s then {
            accepted = true
        } else {
            let threshold = gorand_zipf_h(z, k + 0.5) - math.exp(-math.log(k + z.v) * z.q)
            if ur >= threshold then {
                accepted = true
            }
        }
    }
    return k as integer
}

// ---- Package-level functions on the default Rand ----

function gorand_seed(seed: integer) {
    gorand_rand_seed(GORAND_DEFAULT, seed)
}

function gorand_int63() -> integer {
    return gorand_rand_int63(GORAND_DEFAULT)
}

function gorand_uint32() -> integer {
    return gorand_rand_uint32(GORAND_DEFAULT)
}

function gorand_uint64() -> integer {
    return gorand_rand_uint64(GORAND_DEFAULT)
}

function gorand_int31() -> integer {
    return gorand_rand_int31(GORAND_DEFAULT)
}

function gorand_int() -> integer {
    return gorand_rand_int(GORAND_DEFAULT)
}

function gorand_int63n(n: integer) -> integer {
    return gorand_rand_int63n(GORAND_DEFAULT, n)
}

function gorand_int31n(n: integer) -> integer {
    return gorand_rand_int31n(GORAND_DEFAULT, n)
}

function gorand_intn(n: integer) -> integer {
    return gorand_rand_intn(GORAND_DEFAULT, n)
}

function gorand_float64() -> float {
    return gorand_rand_float64(GORAND_DEFAULT)
}

function gorand_float32() -> float {
    return gorand_rand_float32(GORAND_DEFAULT)
}

function gorand_norm_float64() -> float {
    return gorand_rand_norm_float64(GORAND_DEFAULT)
}

function gorand_exp_float64() -> float {
    return gorand_rand_exp_float64(GORAND_DEFAULT)
}

function gorand_read(data: Bytes) -> Result<integer, Error> {
    return gorand_rand_read(GORAND_DEFAULT, data)
}

function gorand_perm(n: integer) -> [integer] {
    return gorand_rand_perm(GORAND_DEFAULT, n)
}

function gorand_shuffle<T>(mutable items: [T]) {
    gorand_rand_shuffle(GORAND_DEFAULT, items)
}
