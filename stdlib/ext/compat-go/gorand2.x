// X standard library compatibility layer: Go math/rand/v2 (module gorand2)
//
// Genuine implementations of the Go math/rand/v2 generators:
//   * PCG  - 128-bit PCG (PCG-XSL-RR style DXSM output), Go-compatible state,
//            Seed, Uint64 and MarshalBinary/AppendBinary/UnmarshalBinary
//            ("pcg:" + big-endian hi + lo, 20 bytes).
//   * ChaCha8 - 8-round ChaCha stream cipher used as a CSPRNG, matching Go's
//            internal/chacha8rand block layout (4 interleaved blocks, counter
//            advance by 4, reseed every 16, forward-secrecy trim) and its
//            "chacha8:" binary state encoding (with optional "readbuf:").
//   * Rand - Uint64/Uint32/UintN/Int*/Float*/NormFloat64/ExpFloat64/Perm/
//            Shuffle on top of a Source (Uint64 callback).
//   * Zipf - Hormann-Derflinger rejection-inversion generator.
//
// X does not have unsigned 64-bit integers; 64-bit values are carried as
// signed bit patterns and all unsigned arithmetic uses bits.mul / bits.add /
// math.wrapping_* / logical shifts.
//
// NormFloat64 and ExpFloat64 use Go's exact ziggurat tables and sampling
// (one Uint64 per attempt, binary32 comparison steps), matching Go's
// table-driven sequence.  PCG and ChaCha8 match Go's output exactly.

module gorand2

import bits
import bytes
import errors
import gorand
import math

record GoRand2PCG {
    hi: integer,
    lo: integer,
}

record GoRand2ChaCha8 {
    seed: [integer],
    buf: [integer],
    buf_len: integer,
    index: integer,
    counter: integer,
    read_buf: Bytes,
    read_len: integer,
}

record GoRand2Source {
    next: function() -> integer,
}

record GoRand2Rand {
    source: GoRand2Source,
    norm_has: boolean,
    norm_value: float,
}

record GoRand2Zipf {
    r: GoRand2Rand,
    imax: float,
    v: float,
    q: float,
    s: float,
    oneminusq: float,
    oneminusqinv: float,
    hxm: float,
    hx0minus_hxm: float,
}

record GoRand2Global {
    pcg: GoRand2PCG,
    norm_has: boolean,
    norm_value: float,
}

constant PCG_MUL_HI = 2549297995355413924
constant PCG_MUL_LO = 4865540595714422341
constant PCG_INC_HI = 6364136223846793005
constant PCG_INC_LO = 1442695040888963407
constant PCG_CHEAP_MUL = 0xda942042e4dd58b5

constant GORAND2_GLOBAL = GoRand2Global(pcg: GoRand2PCG(hi: 1, lo: 2), norm_has: false, norm_value: 0.0)

// ---- unsigned helpers ----

function gorand2_ushr(value: integer, count: integer) -> integer {
    if count <= 0 then {
        return value
    }
    if count >= 64 then {
        return 0
    }
    let mask = math.wrapping_sub(1 << (64 - count), 1)
    return (value >> count) & mask
}

function gorand2_u64_lt(a: integer, b: integer) -> boolean {
    if a < 0 and b >= 0 then {
        return false
    }
    if a >= 0 and b < 0 then {
        return true
    }
    return a < b
}

function gorand2_append_u64_be(out: Bytes, value: integer) {
    let mutable shift = 56
    while shift >= 0 {
        bytes.append(out, (gorand2_ushr(value, shift)) & 255)
        shift -= 8
    }
}

function gorand2_append_u64_le(out: Bytes, value: integer) {
    let mutable shift = 0
    while shift < 64 {
        bytes.append(out, (gorand2_ushr(value, shift)) & 255)
        shift += 8
    }
}

function gorand2_read_u64_be(data: Bytes, offset: integer) -> integer {
    let mutable value = 0
    let mutable i = 0
    while i < 8 {
        value = (value << 8) | (bytes.at(data, offset + i) & 255)
        i += 1
    }
    return value
}

function gorand2_read_u64_le(data: Bytes, offset: integer) -> integer {
    let mutable value = 0
    let mutable i = 7
    while i >= 0 {
        value = (value << 8) | (bytes.at(data, offset + i) & 255)
        i -= 1
    }
    return value
}

function gorand2_bytes_match(data: Bytes, offset: integer, text: string) -> boolean {
    let mutable i = 0
    let count = length(text)
    if bytes.length(data) < offset + count then {
        return false
    }
    while i < count {
        let expected = text[i] as integer
        if (bytes.at(data, offset + i) & 255) != expected then {
            return false
        }
        i += 1
    }
    return true
}

// ---- PCG ----

function gorand2_new_pcg(seed1: integer, seed2: integer) -> GoRand2PCG {
    return GoRand2PCG(hi: seed1, lo: seed2)
}

function gorand2_pcg_seed(mutable p: GoRand2PCG, seed1: integer, seed2: integer) {
    p.hi = seed1
    p.lo = seed2
}

function gorand2_pcg_next(mutable p: GoRand2PCG) {
    let (mul_lo, mul_hi) = bits.mul(p.lo, PCG_MUL_LO)
    let hi = math.wrapping_add(
        math.wrapping_add(mul_hi, math.wrapping_mul(p.hi, PCG_MUL_LO)),
        math.wrapping_mul(p.lo, PCG_MUL_HI))
    let (lo2, carry_lo) = bits.add(mul_lo, PCG_INC_LO)
    let (hi2, _carry_hi) = bits.add(hi, PCG_INC_HI)
    p.lo = lo2
    p.hi = math.wrapping_add(hi2, carry_lo)
}

function gorand2_pcg_uint64(mutable p: GoRand2PCG) -> integer {
    gorand2_pcg_next(p)
    let mutable hi = p.hi
    let lo = p.lo
    hi = hi ^ gorand2_ushr(hi, 32)
    hi = math.wrapping_mul(hi, PCG_CHEAP_MUL)
    hi = hi ^ gorand2_ushr(hi, 48)
    hi = math.wrapping_mul(hi, lo | 1)
    return hi
}

function gorand2_pcg_append_binary(p: GoRand2PCG, out: Bytes) -> Result<Bytes, Error> {
    let reserved = bytes.from_string("pcg:")
    bytes.append_bytes(out, reserved)
    gorand2_append_u64_be(out, p.hi)
    gorand2_append_u64_be(out, p.lo)
    return Result.ok(value: out)
}

function gorand2_pcg_marshal_binary(p: GoRand2PCG) -> Result<Bytes, Error> {
    let out = bytes.new(20)
    return gorand2_pcg_append_binary(p, out)
}

function gorand2_pcg_unmarshal_binary(mutable p: GoRand2PCG, data: Bytes) -> Result<unit, Error> {
    if bytes.length(data) != 20 or not gorand2_bytes_match(data, 0, "pcg:") then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "gorand2: invalid PCG encoding"))
    }
    p.hi = gorand2_read_u64_be(data, 4)
    p.lo = gorand2_read_u64_be(data, 12)
    return Result.ok(value: ())
}

// ---- ChaCha8 ----

function gorand2_chacha8_qr(mutable s: [integer], a: integer, b: integer, c: integer, d: integer) {
    s[a] = (s[a] + s[b]) & 4294967295
    s[d] = bits.rotate_left_u32(s[d] ^ s[a], 16)
    s[c] = (s[c] + s[d]) & 4294967295
    s[b] = bits.rotate_left_u32(s[b] ^ s[c], 12)
    s[a] = (s[a] + s[b]) & 4294967295
    s[d] = bits.rotate_left_u32(s[d] ^ s[a], 8)
    s[c] = (s[c] + s[d]) & 4294967295
    s[b] = bits.rotate_left_u32(s[b] ^ s[c], 7)
}

// One ChaCha8 block (16 32-bit words) for the given key words and lane counter.
// The output words 4..11 have the original key material added back, matching
// chacha8rand's block_generic.
function gorand2_chacha8_lane(seed: [integer], counter: integer) -> [integer] {
    let mutable initial: [integer] = [
        0x61707865, 0x3320646e, 0x79622d32, 0x6b206574
    ]
    let mutable i = 0
    while i < 4 {
        let word = seed[i]
        initial.push(word & 4294967295)
        initial.push(gorand2_ushr(word, 32) & 4294967295)
        i += 1
    }
    initial.push(counter & 4294967295)
    initial.push(0)
    initial.push(0)
    initial.push(0)
    let mutable state: [integer] = []
    i = 0
    while i < 16 {
        state.push(initial[i])
        i += 1
    }
    let mutable round = 0
    while round < 4 {
        gorand2_chacha8_qr(state, 0, 4, 8, 12)
        gorand2_chacha8_qr(state, 1, 5, 9, 13)
        gorand2_chacha8_qr(state, 2, 6, 10, 14)
        gorand2_chacha8_qr(state, 3, 7, 11, 15)
        gorand2_chacha8_qr(state, 0, 5, 10, 15)
        gorand2_chacha8_qr(state, 1, 6, 11, 12)
        gorand2_chacha8_qr(state, 2, 7, 8, 13)
        gorand2_chacha8_qr(state, 3, 4, 9, 14)
        round += 1
    }
    i = 4
    while i < 12 {
        state[i] = (state[i] + initial[i]) & 4294967295
        i += 1
    }
    return state
}

// Compute chacha8rand's 32 uint64 output words for the given seed/counter.
function gorand2_chacha8_block(seed: [integer], counter: integer) -> [integer] {
    let l0 = gorand2_chacha8_lane(seed, counter)
    let l1 = gorand2_chacha8_lane(seed, counter + 1)
    let l2 = gorand2_chacha8_lane(seed, counter + 2)
    let l3 = gorand2_chacha8_lane(seed, counter + 3)
    let mutable out: [integer] = []
    let mutable row = 0
    while row < 16 {
        let low0 = l0[row]
        let high0 = l1[row]
        let low1 = l2[row]
        let high1 = l3[row]
        out.push((high0 << 32) | (low0 & 4294967295))
        out.push((high1 << 32) | (low1 & 4294967295))
        row += 1
    }
    return out
}

function gorand2_zero_bytes(count: integer) -> Bytes {
    let out = bytes.new(count)
    bytes.append_byte_times(out, 0, count)
    return out
}

function gorand2_chacha8_seed_words(seed: Bytes) -> [integer] {
    if bytes.length(seed) != 32 then {
        errors.panic("gorand2: ChaCha8 seed must be 32 bytes")
    }
    let mutable words: [integer] = []
    let mutable i = 0
    while i < 4 {
        words.push(gorand2_read_u64_le(seed, i * 8))
        i += 1
    }
    return words
}

function gorand2_chacha8_init(mutable c: GoRand2ChaCha8, seed: Bytes) {
    c.seed = gorand2_chacha8_seed_words(seed)
    c.counter = 0
    c.buf = gorand2_chacha8_block(c.seed, 0)
    c.index = 0
    c.buf_len = 32
    c.read_buf = gorand2_zero_bytes(8)
    c.read_len = 0
}

function gorand2_new_chacha8(seed: Bytes) -> GoRand2ChaCha8 {
    let words = gorand2_chacha8_seed_words(seed)
    return GoRand2ChaCha8(
        seed: words,
        buf: gorand2_chacha8_block(words, 0),
        buf_len: 32,
        index: 0,
        counter: 0,
        read_buf: gorand2_zero_bytes(8),
        read_len: 0)
}

function gorand2_chacha8_seed(mutable c: GoRand2ChaCha8, seed: Bytes) {
    gorand2_chacha8_init(c, seed)
}

function gorand2_chacha8_refill(mutable c: GoRand2ChaCha8) {
    c.counter += 4
    if c.counter == 16 then {
        c.seed = [c.buf[28], c.buf[29], c.buf[30], c.buf[31]]
        c.counter = 0
    }
    let words = gorand2_chacha8_block(c.seed, c.counter)
    let mutable i = 0
    while i < 32 {
        c.buf[i] = words[i]
        i += 1
    }
    c.index = 0
    c.buf_len = 32
    if c.counter == 12 then {
        c.buf_len = 28
    }
}

function gorand2_chacha8_uint64(mutable c: GoRand2ChaCha8) -> integer {
    if c.index >= c.buf_len then {
        gorand2_chacha8_refill(c)
    }
    let value = c.buf[c.index]
    c.index += 1
    return value
}

// Read fills data with bytes from the stream, matching ChaCha8.Read's
// buffering of a trailing partial 8-byte word.
function gorand2_chacha8_read(mutable c: GoRand2ChaCha8, data: Bytes) -> integer {
    let total = bytes.length(data)
    let mutable pos = 0
    if c.read_len > 0 then {
        let mutable avail = c.read_len
        let start = 8 - avail
        while avail > 0 and pos < total {
            bytes.set(data, pos, bytes.at(c.read_buf, start + (c.read_len - avail)))
            avail -= 1
            pos += 1
        }
        c.read_len = avail
    }
    while total - pos >= 8 {
        let word = gorand2_chacha8_uint64(c)
        let mutable i = 0
        while i < 8 {
            bytes.set(data, pos + i, (gorand2_ushr(word, i * 8)) & 255)
            i += 1
        }
        pos += 8
    }
    if pos < total then {
        let word = gorand2_chacha8_uint64(c)
        let mutable i = 0
        while i < 8 {
            bytes.set(c.read_buf, i, (gorand2_ushr(word, i * 8)) & 255)
            i += 1
        }
        let remaining = total - pos
        i = 0
        while i < remaining {
            bytes.set(data, pos + i, bytes.at(c.read_buf, i))
            i += 1
        }
        c.read_len = 8 - remaining
        pos += remaining
    }
    return pos
}

function gorand2_chacha8_append_binary(c: GoRand2ChaCha8, out: Bytes) -> Result<Bytes, Error> {
    if c.read_len > 0 then {
        let prefix = bytes.from_string("readbuf:")
        bytes.append_bytes(out, prefix)
        bytes.append(out, c.read_len)
        let mutable i = 8 - c.read_len
        while i < 8 {
            bytes.append(out, bytes.at(c.read_buf, i))
            i += 1
        }
    }
    let magic = bytes.from_string("chacha8:")
    bytes.append_bytes(out, magic)
    let used = (c.counter / 4) * 32 + c.index
    gorand2_append_u64_be(out, used)
    let mutable j = 0
    while j < 4 {
        gorand2_append_u64_le(out, c.seed[j])
        j += 1
    }
    return Result.ok(value: out)
}

function gorand2_chacha8_marshal_binary(c: GoRand2ChaCha8) -> Result<Bytes, Error> {
    let out = bytes.new(64)
    return gorand2_chacha8_append_binary(c, out)
}

function gorand2_chacha8_unmarshal_binary(mutable c: GoRand2ChaCha8, data: Bytes) -> Result<unit, Error> {
    let mutable offset = 0
    let mutable read_len = 0
    let mutable read_buf = gorand2_zero_bytes(8)
    if gorand2_bytes_match(data, 0, "readbuf:") then {
        if bytes.length(data) < 10 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "gorand2: invalid ChaCha8 Read buffer encoding"))
        }
        let count = bytes.at(data, 8) & 255
        if bytes.length(data) < 9 + count then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "gorand2: invalid ChaCha8 Read buffer encoding"))
        }
        let mutable i = 0
        while i < count {
            bytes.set(read_buf, 8 - count + i, bytes.at(data, 9 + i))
            i += 1
        }
        read_len = count
        offset = 9 + count
    }
    if bytes.length(data) - offset != 48 or not gorand2_bytes_match(data, offset, "chacha8:") then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "gorand2: invalid ChaCha8 encoding"))
    }
    let used = gorand2_read_u64_be(data, offset + 8)
    let mutable max_used = (16 / 4) * 32 - 4
    if gorand2_u64_lt(max_used, used) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "gorand2: invalid ChaCha8 encoding"))
    }
    let mutable seed: [integer] = []
    let mutable i = 0
    while i < 4 {
        seed.push(gorand2_read_u64_le(data, offset + 16 + i * 8))
        i += 1
    }
    let used_i = used
    let counter = 4 * (used_i / 32)
    c.seed = seed
    c.counter = counter
    c.buf = gorand2_chacha8_block(seed, counter)
    c.index = used_i % 32
    c.buf_len = 32
    if counter == 12 then {
        c.buf_len = 28
    }
    c.read_buf = read_buf
    c.read_len = read_len
    return Result.ok(value: ())
}

// ---- Source / Rand ----

function gorand2_source_pcg(p: GoRand2PCG) -> GoRand2Source {
    let next = function () -> integer { return gorand2_pcg_uint64(p) }
    return GoRand2Source(next: next)
}

function gorand2_source_chacha8(c: GoRand2ChaCha8) -> GoRand2Source {
    let next = function () -> integer { return gorand2_chacha8_uint64(c) }
    return GoRand2Source(next: next)
}

function gorand2_source_uint64(source: GoRand2Source) -> integer {
    let next = source.next
    return next()
}

function gorand2_new(source: GoRand2Source) -> GoRand2Rand {
    return GoRand2Rand(source: source, norm_has: false, norm_value: 0.0)
}

function gorand2_new_pcg_rand(p: GoRand2PCG) -> GoRand2Rand {
    return gorand2_new(gorand2_source_pcg(p))
}

function gorand2_new_chacha8_rand(c: GoRand2ChaCha8) -> GoRand2Rand {
    return gorand2_new(gorand2_source_chacha8(c))
}

function gorand2_rand_uint64(r: GoRand2Rand) -> integer {
    return gorand2_source_uint64(r.source)
}

function gorand2_rand_uint32(r: GoRand2Rand) -> integer {
    return (gorand2_ushr(gorand2_rand_uint64(r), 32)) & 4294967295
}

// q = floor(x * n / 2^64) with rejection to remove modulo bias.
function gorand2_mul_hi_u64(x: integer, n: integer) -> (integer, integer) {
    let (lo, hi) = bits.mul(x, n)
    return (lo, hi)
}

function gorand2_rand_uint64n(r: GoRand2Rand, n: integer) -> integer {
    if n == 0 then {
        errors.panic("gorand2: invalid argument to Uint64N")
    }
    if (n & (n - 1)) == 0 then {
        return gorand2_rand_uint64(r) & (n - 1)
    }
    let x = gorand2_rand_uint64(r)
    let (lo, hi) = gorand2_mul_hi_u64(x, n)
    let mutable out_lo = lo
    let mutable out_hi = hi
    if gorand2_u64_lt(out_lo, n) then {
        let threshold = math.wrapping_negate(n)
        let (_, thresh) = bits.div(threshold, n)
        while gorand2_u64_lt(out_lo, thresh) {
            let x2 = gorand2_rand_uint64(r)
            let (lo2, hi2) = gorand2_mul_hi_u64(x2, n)
            out_lo = lo2
            out_hi = hi2
        }
    }
    return out_hi
}

function gorand2_rand_uint32n(r: GoRand2Rand, n: integer) -> integer {
    let bound = n & 4294967295
    if bound == 0 then {
        errors.panic("gorand2: invalid argument to Uint32N")
    }
    if (bound & (bound - 1)) == 0 then {
        return gorand2_rand_uint64(r) & (bound - 1)
    }
    return gorand2_rand_uint64n(r, bound) & 4294967295
}

function gorand2_rand_uintn(r: GoRand2Rand, n: integer) -> integer {
    if n == 0 then {
        errors.panic("gorand2: invalid argument to UintN")
    }
    return gorand2_rand_uint64n(r, n)
}

function gorand2_rand_int64(r: GoRand2Rand) -> integer {
    return gorand2_rand_uint64(r) & 9223372036854775807
}

function gorand2_rand_int64n(r: GoRand2Rand, n: integer) -> integer {
    if n <= 0 then {
        errors.panic("gorand2: invalid argument to Int64N")
    }
    return gorand2_rand_uint64n(r, n)
}

function gorand2_rand_int32(r: GoRand2Rand) -> integer {
    return gorand2_ushr(gorand2_rand_uint64(r), 33)
}

function gorand2_rand_int32n(r: GoRand2Rand, n: integer) -> integer {
    if n <= 0 then {
        errors.panic("gorand2: invalid argument to Int32N")
    }
    return gorand2_rand_uint64n(r, n) & 4294967295
}

function gorand2_rand_intn(r: GoRand2Rand, n: integer) -> integer {
    if n <= 0 then {
        errors.panic("gorand2: invalid argument to IntN")
    }
    return gorand2_rand_uint64n(r, n)
}

function gorand2_rand_int(r: GoRand2Rand) -> integer {
    return gorand2_rand_uint64(r) & 9223372036854775807
}

function gorand2_rand_uint(r: GoRand2Rand) -> integer {
    return gorand2_rand_uint64(r)
}

function gorand2_rand_float64(r: GoRand2Rand) -> float {
    let bits53 = gorand2_rand_uint64(r) & 9007199254740991
    return (bits53 as float) / 9007199254740992.0
}

function gorand2_rand_float32(r: GoRand2Rand) -> float {
    let bits24 = gorand2_rand_uint32(r) & 16777215
    return (bits24 as float) / 16777216.0
}

function gorand2_f32(value: float) -> float {
    return math.f32_from_bits(math.f32_bits_from_float(value))
}

function gorand2_to_int32(value: integer) -> integer {
    if value >= 2147483648 then { return value - 4294967296 }
    return value
}

function gorand2_abs_int32(value: integer) -> integer {
    if value < 0 then { return -value }
    return value
}

// Go math/rand/v2 ziggurat normal distribution (same kn/wn/fn tables as v1,
// but consuming one Uint64 per attempt: low 32 bits are j, high bits select i).
function gorand2_rand_norm_float64(mutable r: GoRand2Rand) -> float {
    while true {
        let u = gorand2_rand_uint64(r)
        let j = gorand2_to_int32(u & 4294967295)
        let i = gorand2_ushr(u, 32) & 127
        let x = (j as float) * gorand.NORM_WN[i]
        if gorand2_abs_int32(j) < gorand.NORM_KN[i] then {
            return x
        }
        if i == 0 then {
            let mutable base_x = 0.0
            let mutable ok = false
            while not ok {
                base_x = -math.log(gorand2_rand_float64(r)) * (1.0 / gorand.RN)
                let y = -math.log(gorand2_rand_float64(r))
                if y + y >= base_x * base_x then { ok = true }
            }
            if j > 0 then { return gorand.RN + base_x }
            return -gorand.RN - base_x
        }
        let uf = gorand2_f32(gorand2_rand_float64(r))
        let delta = gorand2_f32(gorand.NORM_FN[i - 1] - gorand.NORM_FN[i])
        let lhs = gorand2_f32(gorand.NORM_FN[i] + gorand2_f32(uf * delta))
        let rhs = gorand2_f32(math.exp(-0.5 * x * x))
        if lhs < rhs then {
            return x
        }
    }
}

// Go math/rand/v2 ziggurat exponential distribution.
function gorand2_rand_exp_float64(r: GoRand2Rand) -> float {
    while true {
        let u = gorand2_rand_uint64(r)
        let j = u & 4294967295
        let i = gorand2_ushr(u, 32) & 255
        let x = (j as float) * gorand.EXP_WE[i]
        if j < gorand.EXP_KE[i] then {
            return x
        }
        if i == 0 then {
            return gorand.RE - math.log(gorand2_rand_float64(r))
        }
        let uf = gorand2_f32(gorand2_rand_float64(r))
        let delta = gorand2_f32(gorand.EXP_FE[i - 1] - gorand.EXP_FE[i])
        let lhs = gorand2_f32(gorand.EXP_FE[i] + gorand2_f32(uf * delta))
        let rhs = gorand2_f32(math.exp(-x))
        if lhs < rhs then {
            return x
        }
    }
}

function gorand2_rand_perm(r: GoRand2Rand, n: integer) -> [integer] {
    if n < 0 then {
        errors.panic("gorand2: invalid argument to Perm")
    }
    let mutable p: [integer] = []
    let mutable i = 0
    while i < n {
        p.push(i)
        i += 1
    }
    i = n - 1
    while i > 0 {
        let j = gorand2_rand_uint64n(r, i + 1)
        let saved = p[i]
        p[i] = p[j]
        p[j] = saved
        i -= 1
    }
    return p
}

function gorand2_rand_shuffle(r: GoRand2Rand, n: integer, swap: function(integer, integer) -> unit) {
    if n < 0 then {
        errors.panic("gorand2: invalid argument to Shuffle")
    }
    let mutable i = n - 1
    while i > 0 {
        let j = gorand2_rand_uint64n(r, i + 1)
        swap(i, j)
        i -= 1
    }
}

// ---- Zipf ----

function gorand2_zipf_h(z: GoRand2Zipf, x: float) -> float {
    return math.exp(z.oneminusq * math.log(z.v + x)) * z.oneminusqinv
}

function gorand2_zipf_hinv(z: GoRand2Zipf, x: float) -> float {
    return math.exp(z.oneminusqinv * math.log(z.oneminusq * x)) - z.v
}

function gorand2_new_zipf(r: GoRand2Rand, s: float, v: float, imax: integer) -> Option<GoRand2Zipf> {
    if s <= 1.0 or v < 1.0 or imax < 0 then {
        return Option.none
    }
    let imax_f = imax as float
    let oneminusq = 1.0 - s
    let oneminusqinv = 1.0 / oneminusq
    let mutable partial = GoRand2Zipf(
        r: r,
        imax: imax_f,
        v: v,
        q: s,
        s: 0.0,
        oneminusq: oneminusq,
        oneminusqinv: oneminusqinv,
        hxm: 0.0,
        hx0minus_hxm: 0.0)
    partial.hxm = gorand2_zipf_h(partial, imax_f + 0.5)
    partial.hx0minus_hxm = gorand2_zipf_h(partial, 0.5)
        - math.exp(math.log(v) * -s) - partial.hxm
    partial.s = 1.0 - gorand2_zipf_hinv(
        partial,
        gorand2_zipf_h(partial, 1.5) - math.exp(-s * math.log(v + 1.0)))
    return Option.some(value: partial)
}

function gorand2_zipf_uint64(z: GoRand2Zipf) -> integer {
    let mutable k = 0.0
    let mutable done = false
    while not done {
        let r = gorand2_rand_float64(z.r)
        let ur = z.hxm + r * z.hx0minus_hxm
        let x = gorand2_zipf_hinv(z, ur)
        k = math.floor(x + 0.5)
        if k - x <= z.s then {
            done = true
        } else if ur >= gorand2_zipf_h(z, k + 0.5) - math.exp(-math.log(k + z.v) * z.q) then {
            done = true
        }
    }
    return k as integer
}

// ---- Package-level functions on the deterministic default PCG source ----

function gorand2_default_rand() -> GoRand2Rand {
    return gorand2_new_pcg_rand(GORAND2_GLOBAL.pcg)
}

function gorand2_uint64() -> integer {
    return gorand2_pcg_uint64(GORAND2_GLOBAL.pcg)
}

function gorand2_uint32() -> integer {
    return (gorand2_ushr(gorand2_uint64(), 32)) & 4294967295
}

function gorand2_uint64n(n: integer) -> integer {
    return gorand2_rand_uint64n(gorand2_default_rand(), n)
}

function gorand2_uint32n(n: integer) -> integer {
    return gorand2_rand_uint32n(gorand2_default_rand(), n)
}

function gorand2_uintn(n: integer) -> integer {
    return gorand2_rand_uintn(gorand2_default_rand(), n)
}

function gorand2_uint() -> integer {
    return gorand2_uint64()
}

function gorand2_int64() -> integer {
    return gorand2_uint64() & 9223372036854775807
}

function gorand2_int64n(n: integer) -> integer {
    return gorand2_rand_int64n(gorand2_default_rand(), n)
}

function gorand2_int32() -> integer {
    return gorand2_ushr(gorand2_uint64(), 33)
}

function gorand2_int32n(n: integer) -> integer {
    return gorand2_rand_int32n(gorand2_default_rand(), n)
}

function gorand2_intn(n: integer) -> integer {
    return gorand2_rand_intn(gorand2_default_rand(), n)
}

function gorand2_n(n: integer) -> integer {
    return gorand2_rand_intn(gorand2_default_rand(), n)
}

function gorand2_int() -> integer {
    return gorand2_int64()
}

function gorand2_float64() -> float {
    let bits53 = gorand2_uint64() & 9007199254740991
    return (bits53 as float) / 9007199254740992.0
}

function gorand2_float32() -> float {
    let bits24 = gorand2_uint32() & 16777215
    return (bits24 as float) / 16777216.0
}

function gorand2_norm_float64() -> float {
    return gorand2_rand_norm_float64(gorand2_default_rand())
}

function gorand2_exp_float64() -> float {
    return gorand2_rand_exp_float64(gorand2_default_rand())
}

function gorand2_perm(n: integer) -> [integer] {
    return gorand2_rand_perm(gorand2_default_rand(), n)
}

function gorand2_shuffle(n: integer, swap: function(integer, integer) -> unit) {
    gorand2_rand_shuffle(gorand2_default_rand(), n, swap)
}
