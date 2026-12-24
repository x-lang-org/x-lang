// X standard library: ML-DSA post-quantum signatures (FIPS 204) (module mldsa)
//
// Implements ML-DSA-44, ML-DSA-65 and ML-DSA-87 with genuine FIPS 204
// algorithms: NTT over q = 8380417, matrix/secret/mask sampling, rounding,
// hints, KeyGen_internal, Sign_internal (deterministic and hedged with a
// 32-byte rnd), and Verify_internal.  Context strings follow FIPS 204
// Algorithm 2 (M' = 0 || len(ctx) || ctx || M).  Hedged signing obtains its
// random bytes from the runtime CSPRNG through crypto/rand (module crand).
//
// The public API mirrors Go crypto/mldsa: Parameters, Options, PrivateKey and
// PublicKey records, the three parameter sets, size constants, key
// generation/decoding, deterministic and hedged signing, and verification.

module mldsa

import bytes
import crypto
import crand
import errors
import sha3

constant MLDSA_Q = 8380417
constant MLDSA_N = 256
constant MLDSA_D = 13
constant MLDSA_INV256 = 8347681

constant MLDSA_PRIVATE_KEY_SIZE = 32
constant MLDSA_MLDSA44_PUBLIC_KEY_SIZE = 1312
constant MLDSA_MLDSA44_SIGNATURE_SIZE = 2420
constant MLDSA_MLDSA65_PUBLIC_KEY_SIZE = 1952
constant MLDSA_MLDSA65_SIGNATURE_SIZE = 3309
constant MLDSA_MLDSA87_PUBLIC_KEY_SIZE = 2592
constant MLDSA_MLDSA87_SIGNATURE_SIZE = 4627

constant MLDSA_HASH_NONE = 0
constant MLDSA_HASH_SHA512 = 7

constant MLDSA_ZETAS = [1, 4808194, 3765607, 3761513, 5178923, 5496691, 5234739, 5178987, 7778734, 3542485, 2682288, 2129892, 3764867, 7375178, 557458, 7159240, 5010068, 4317364, 2663378, 6705802, 4855975, 7946292, 676590, 7044481, 5152541, 1714295, 2453983, 1460718, 7737789, 4795319, 2815639, 2283733, 3602218, 3182878, 2740543, 4793971, 5269599, 2101410, 3704823, 1159875, 394148, 928749, 1095468, 4874037, 2071829, 4361428, 3241972, 2156050, 3415069, 1759347, 7562881, 4805951, 3756790, 6444618, 6663429, 4430364, 5483103, 3192354, 556856, 3870317, 2917338, 1853806, 3345963, 1858416, 3073009, 1277625, 5744944, 3852015, 4183372, 5157610, 5258977, 8106357, 2508980, 2028118, 1937570, 4564692, 2811291, 5396636, 7270901, 4158088, 1528066, 482649, 1148858, 5418153, 7814814, 169688, 2462444, 5046034, 4213992, 4892034, 1987814, 5183169, 1736313, 235407, 5130263, 3258457, 5801164, 1787943, 5989328, 6125690, 3482206, 4197502, 7080401, 6018354, 7062739, 2461387, 3035980, 621164, 3901472, 7153756, 2925816, 3374250, 1356448, 5604662, 2683270, 5601629, 4912752, 2312838, 7727142, 7921254, 348812, 8052569, 1011223, 6026202, 4561790, 6458164, 6143691, 1744507, 1753, 6444997, 5720892, 6924527, 2660408, 6600190, 8321269, 2772600, 1182243, 87208, 636927, 4415111, 4423672, 6084020, 5095502, 4663471, 8352605, 822541, 1009365, 5926272, 6400920, 1596822, 4423473, 4620952, 6695264, 4969849, 2678278, 4611469, 4829411, 635956, 8129971, 5925040, 4234153, 6607829, 2192938, 6653329, 2387513, 4768667, 8111961, 5199961, 3747250, 2296099, 1239911, 4541938, 3195676, 2642980, 1254190, 8368000, 2998219, 141835, 8291116, 2513018, 7025525, 613238, 7070156, 6161950, 7921677, 6458423, 4040196, 4908348, 2039144, 6500539, 7561656, 6201452, 6757063, 2105286, 6006015, 6346610, 586241, 7200804, 527981, 5637006, 6903432, 1994046, 2491325, 6987258, 507927, 7192532, 7655613, 6545891, 5346675, 8041997, 2647994, 3009748, 5767564, 4148469, 749577, 4357667, 3980599, 2569011, 6764887, 1723229, 1665318, 2028038, 1163598, 5011144, 3994671, 8368538, 7009900, 3020393, 3363542, 214880, 545376, 7609976, 3105558, 7277073, 508145, 7826699, 860144, 3430436, 140244, 6866265, 6195333, 3123762, 2358373, 6187330, 5365997, 6663603, 2926054, 7987710, 8077412, 3531229, 4405932, 4606686, 1900052, 7598542, 1054478, 7648983]

record MldsaParameters {
    name: string,
    pk_size: integer,
    sig_size: integer,
    k: integer,
    l: integer,
    eta: integer,
    gamma1_bits: integer,
    gamma2_div: integer,
    tau: integer,
    omega: integer,
    lambda: integer,
    function public_key_size(self) -> integer { return self.pk_size }
    function signature_size(self) -> integer { return self.sig_size }
    function string(self) -> string { return self.name }
}

record MldsaOptions {
    context: string,
    function hash_func(self) -> integer { return mldsa_options_hash_func(self) }
}

record MldsaPublicKey {
    raw: Bytes,
    params: MldsaParameters,
    tr: Bytes,
    function bytes(self) -> Bytes { return mldsa_public_key_bytes(self) }
    function equal(self, other: MldsaPublicKey) -> boolean { return mldsa_public_key_equal(self, other) }
    function parameters(self) -> MldsaParameters { return self.params }
}

record MldsaPrivateKey {
    seed: Bytes,
    params: MldsaParameters,
    pub: MldsaPublicKey,
    a: [[integer]],
    s1_hat: [[integer]],
    s2_hat: [[integer]],
    t0_hat: [[integer]],
    k_seed: Bytes,
    function bytes(self) -> Bytes { return mldsa_private_key_bytes(self) }
    function equal(self, other: MldsaPrivateKey) -> boolean { return mldsa_private_key_equal(self, other) }
    function public(self) -> MldsaPublicKey { return mldsa_private_key_public(self) }
    function public_key(self) -> MldsaPublicKey { return mldsa_private_key_public_key(self) }
    function sign(self, message: Bytes, options: MldsaOptions = MldsaOptions(context: "")) -> Result<Bytes, Error> {
        return mldsa_private_key_sign(self, message, options)
    }
    function sign_deterministic(self, message: Bytes, options: MldsaOptions = MldsaOptions(context: "")) -> Result<Bytes, Error> {
        return mldsa_private_key_sign_deterministic(self, message, options)
    }
}

record MldsaSigParts {
    ch: Bytes,
    z: [[integer]],
    h: [[integer]],
}

function mldsa_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function mldsa_shake128_bytes(data: Bytes, count: integer) -> Bytes {
    let result = sha3.shake128(data, count)
    when result is {
        Result.ok(value: out) => { return out }
        Result.error(problem: e) => { _runtime_fail("mldsa: shake128 failed") }
    }
    return bytes.new()
}

function mldsa_shake256_bytes(data: Bytes, count: integer) -> Bytes {
    let result = sha3.shake256(data, count)
    when result is {
        Result.ok(value: out) => { return out }
        Result.error(problem: e) => { _runtime_fail("mldsa: shake256 failed") }
    }
    return bytes.new()
}

function mldsa_mod_add(a: integer, b: integer) -> integer {
    let s = a + b
    if s >= MLDSA_Q then { return s - MLDSA_Q }
    return s
}

function mldsa_mod_sub(a: integer, b: integer) -> integer {
    let s = a - b
    if s < 0 then { return s + MLDSA_Q }
    return s
}

function mldsa_mod_mul(a: integer, b: integer) -> integer {
    return (a * b) % MLDSA_Q
}

function mldsa_center(x: integer) -> integer {
    let half = 4190208
    if x > half then { return x - MLDSA_Q }
    return x
}

function mldsa_abs_centered(x: integer) -> integer {
    let c = mldsa_center(x)
    if c < 0 then { return -c }
    return c
}

function mldsa_zero_poly() -> [integer] {
    let mutable p: [integer] = []
    let mutable i = 0
    while i < MLDSA_N {
        p.push(0)
        i += 1
    }
    return p
}

function mldsa_copy_poly(p: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < MLDSA_N {
        out.push(p[i])
        i += 1
    }
    return out
}

function mldsa_poly_add(a: [integer], b: [integer]) -> [integer] {
    let mutable out = mldsa_zero_poly()
    let mutable i = 0
    while i < MLDSA_N {
        out[i] = mldsa_mod_add(a[i], b[i])
        i += 1
    }
    return out
}

function mldsa_poly_sub(a: [integer], b: [integer]) -> [integer] {
    let mutable out = mldsa_zero_poly()
    let mutable i = 0
    while i < MLDSA_N {
        out[i] = mldsa_mod_sub(a[i], b[i])
        i += 1
    }
    return out
}

function mldsa_ntt(mutable f: [integer]) {
    let mutable length = 128
    let mutable m = 1
    while length >= 1 {
        let mutable start = 0
        while start < MLDSA_N {
            let zeta = MLDSA_ZETAS[m]
            m += 1
            let mutable j = 0
            while j < length {
                let t = mldsa_mod_mul(zeta, f[start + j + length])
                f[start + j + length] = mldsa_mod_sub(f[start + j], t)
                f[start + j] = mldsa_mod_add(f[start + j], t)
                j += 1
            }
            start += 2 * length
        }
        length = length / 2
    }
}

function mldsa_inv_ntt(mutable f: [integer]) {
    let mutable length = 1
    let mutable m = 255
    while length < MLDSA_N {
        let mutable start = 0
        while start < MLDSA_N {
            let zeta = MLDSA_ZETAS[m]
            m -= 1
            let mutable j = 0
            while j < length {
                let t = f[start + j]
                let b = f[start + j + length]
                f[start + j] = mldsa_mod_add(t, b)
                f[start + j + length] = mldsa_mod_mul(zeta, mldsa_mod_sub(b, t))
                j += 1
            }
            start += 2 * length
        }
        length = length * 2
    }
    let mutable i = 0
    while i < MLDSA_N {
        f[i] = mldsa_mod_mul(f[i], MLDSA_INV256)
        i += 1
    }
}

function mldsa_ntt_mul(a: [integer], b: [integer]) -> [integer] {
    let mutable out = mldsa_zero_poly()
    let mutable i = 0
    while i < MLDSA_N {
        out[i] = mldsa_mod_mul(a[i], b[i])
        i += 1
    }
    return out
}

function mldsa_ntt_mul_addto(mutable acc: [integer], a: [integer], b: [integer]) {
    let mutable i = 0
    while i < MLDSA_N {
        acc[i] = (acc[i] + a[i] * b[i]) % MLDSA_Q
        i += 1
    }
}

function mldsa_ntt_mul_subfrom(mutable acc: [integer], a: [integer], b: [integer]) {
    let mutable i = 0
    while i < MLDSA_N {
        let term = (a[i] * b[i]) % MLDSA_Q
        let d = acc[i] - term
        if d < 0 then { acc[i] = d + MLDSA_Q } else { acc[i] = d }
        i += 1
    }
}

function mldsa_poly_exceeds_bound(p: [integer], bound: integer) -> boolean {
    let mutable i = 0
    while i < MLDSA_N {
        if mldsa_abs_centered(p[i]) >= bound then { return true }
        i += 1
    }
    return false
}

function mldsa_decompose(r: integer, gamma2_div: integer) -> (integer, integer) {
    let gamma2 = (MLDSA_Q - 1) / gamma2_div
    let two_gamma2 = 2 * gamma2
    let mutable r0 = r % two_gamma2
    if r0 > gamma2 then { r0 -= two_gamma2 }
    if r - r0 == MLDSA_Q - 1 then {
        return (0, r0 - 1)
    }
    let r1 = (r - r0) / two_gamma2
    return (r1, r0)
}

function mldsa_high_bits(r: integer, gamma2_div: integer) -> integer {
    let (r1, r0) = mldsa_decompose(r, gamma2_div)
    return r1
}

function mldsa_low_bits_exceed(p: [integer], bound: integer, gamma2_div: integer) -> boolean {
    let mutable i = 0
    while i < MLDSA_N {
        let (r1_unused, r0_value) = mldsa_decompose(p[i], gamma2_div)
        let mutable r0 = r0_value
        if r0 < 0 then { r0 = -r0 }
        if r0 >= bound then { return true }
        i += 1
    }
    return false
}

function mldsa_use_hint(r: integer, hint: integer, gamma2_div: integer) -> integer {
    let (r1, r0) = mldsa_decompose(r, gamma2_div)
    if hint == 0 then { return r1 }
    let m = gamma2_div / 2
    if r0 > 0 then {
        return (r1 + 1) % m
    }
    return (r1 + m - 1) % m
}

function mldsa_power2_round(r: integer) -> (integer, integer) {
    let rem = r % 8192
    let mutable r0 = rem
    if rem > 4096 then { r0 = rem - 8192 }
    let r1 = (r - r0) / 8192
    return (r1, r0)
}

function mldsa_bit_pack_values_append(mutable out: Bytes, values: [integer], bits: integer) {
    let mask = (1 << bits) - 1
    let mutable acc = 0
    let mutable acc_bits = 0
    let mutable i = 0
    while i < values.length() {
        acc = acc | ((values[i] & mask) << acc_bits)
        acc_bits += bits
        while acc_bits >= 8 {
            bytes.append(out, acc & 255)
            acc = acc >> 8
            acc_bits -= 8
        }
        i += 1
    }
    if acc_bits > 0 then {
        bytes.append(out, acc & 255)
    }
}

function mldsa_bit_unpack_values(data: Bytes, offset: integer, bits: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable bitpos = 0
    let mutable i = 0
    while i < MLDSA_N {
        let mutable w = 0
        let mutable filled = 0
        while filled < bits {
            let byte_index = offset + (bitpos >> 3)
            let shift = bitpos & 7
            let avail = 8 - shift
            let remaining = bits - filled
            let mutable take = avail
            if remaining < take then { take = remaining }
            let byte_val = _runtime_bytes_get(data, byte_index) & 255
            let part = (byte_val >> shift) & ((1 << take) - 1)
            w = w | (part << filled)
            bitpos += take
            filled += take
        }
        out.push(w)
        i += 1
    }
    return out
}

function mldsa_pack_centered_poly(mutable out: Bytes, poly: [integer], gamma1_bits: integer) {
    let bits = gamma1_bits + 1
    let b = 1 << gamma1_bits
    let mask = (1 << bits) - 1
    let mutable acc = 0
    let mutable acc_bits = 0
    let mutable i = 0
    while i < MLDSA_N {
        let centered = mldsa_center(poly[i])
        let w = b - centered
        acc = acc | ((w & mask) << acc_bits)
        acc_bits += bits
        while acc_bits >= 8 {
            bytes.append(out, acc & 255)
            acc = acc >> 8
            acc_bits -= 8
        }
        i += 1
    }
    if acc_bits > 0 then {
        bytes.append(out, acc & 255)
    }
}

function mldsa_unpack_centered_poly(data: Bytes, offset: integer, gamma1_bits: integer) -> [integer] {
    let bits = gamma1_bits + 1
    let b = 1 << gamma1_bits
    let raw_values = mldsa_bit_unpack_values(data, offset, bits)
    let mutable out = mldsa_zero_poly()
    let mutable i = 0
    while i < MLDSA_N {
        let c = b - raw_values[i]
        if c < 0 then { out[i] = c + MLDSA_Q } else { out[i] = c }
        i += 1
    }
    return out
}

function mldsa_append_w1(mutable out: Bytes, values: [integer], gamma2_div: integer) {
    if gamma2_div == 88 then {
        let mask6 = 63
        let mutable acc = 0
        let mutable acc_bits = 0
        let mutable i = 0
        while i < MLDSA_N {
            acc = acc | ((values[i] & mask6) << acc_bits)
            acc_bits += 6
            while acc_bits >= 8 {
                bytes.append(out, acc & 255)
                acc = acc >> 8
                acc_bits -= 8
            }
            i += 1
        }
        if acc_bits > 0 then { bytes.append(out, acc & 255) }
        return
    }
    let mask4 = 15
    let mutable acc4 = 0
    let mutable acc_bits4 = 0
    let mutable j = 0
    while j < MLDSA_N {
        acc4 = acc4 | ((values[j] & mask4) << acc_bits4)
        acc_bits4 += 4
        while acc_bits4 >= 8 {
            bytes.append(out, acc4 & 255)
            acc4 = acc4 >> 8
            acc_bits4 -= 8
        }
        j += 1
    }
    if acc_bits4 > 0 then { bytes.append(out, acc4 & 255) }
}

function mldsa_sample_ntt(rho: Bytes, s: integer, r: integer) -> [integer] {
    let seed = bytes.new()
    bytes.append_bytes(seed, rho)
    bytes.append(seed, s & 255)
    bytes.append(seed, r & 255)
    let mutable stream_size = 1024
    while true {
        let stream = mldsa_shake128_bytes(seed, stream_size)
        let mutable out = mldsa_zero_poly()
        let mutable j = 0
        let mutable off = 0
        let total = bytes.length(stream)
        while j < MLDSA_N and off + 2 < total {
            let b0 = _runtime_bytes_get(stream, off) & 255
            let b1 = _runtime_bytes_get(stream, off + 1) & 255
            let b2 = _runtime_bytes_get(stream, off + 2) & 255
            off += 3
            let z = b0 | (b1 << 8) | ((b2 & 127) << 16)
            if z < MLDSA_Q then {
                out[j] = z
                j += 1
            }
        }
        if j == MLDSA_N then { return out }
        stream_size = stream_size * 2
    }
    return mldsa_zero_poly()
}

function mldsa_coeff_from_half_byte(b: integer, eta: integer) -> integer {
    if eta == 2 then {
        if b > 14 then { return -1000000 }
        return 2 - (b % 5)
    }
    if b > 8 then { return -1000000 }
    return 4 - b
}

function mldsa_sample_bounded_poly(rho: Bytes, nonce: integer, eta: integer) -> [integer] {
    let seed = bytes.new()
    bytes.append_bytes(seed, rho)
    bytes.append(seed, nonce & 255)
    bytes.append(seed, (nonce >> 8) & 255)
    let mutable stream_size = 512
    while true {
        let stream = mldsa_shake256_bytes(seed, stream_size)
        let mutable out = mldsa_zero_poly()
        let mutable j = 0
        let mutable off = 0
        let total = bytes.length(stream)
        while j < MLDSA_N and off < total {
            let byte_val = _runtime_bytes_get(stream, off) & 255
            off += 1
            let z0 = byte_val & 15
            let c0 = mldsa_coeff_from_half_byte(z0, eta)
            if c0 > -1000000 then {
                let mutable coeff = c0
                if coeff < 0 then { coeff += MLDSA_Q }
                out[j] = coeff
                j += 1
            }
            if j < MLDSA_N then {
                let z1 = (byte_val >> 4) & 15
                let c1 = mldsa_coeff_from_half_byte(z1, eta)
                if c1 > -1000000 then {
                    let mutable coeff = c1
                    if coeff < 0 then { coeff += MLDSA_Q }
                    out[j] = coeff
                    j += 1
                }
            }
        }
        if j == MLDSA_N then { return out }
        stream_size = stream_size * 2
    }
    return mldsa_zero_poly()
}

function mldsa_expand_a(rho: Bytes, k: integer, l: integer) -> [[integer]] {
    let mutable a: [[integer]] = []
    let mutable r = 0
    while r < k {
        let mutable s = 0
        while s < l {
            a.push(mldsa_sample_ntt(rho, s, r))
            s += 1
        }
        r += 1
    }
    return a
}

function mldsa_expand_s(rho_prime: Bytes, nonce: integer, eta: integer) -> [integer] {
    return mldsa_sample_bounded_poly(rho_prime, nonce, eta)
}

function mldsa_rej_ntt_poly(rho: Bytes, s: integer, r: integer) -> [integer] {
    return mldsa_sample_ntt(rho, s, r)
}

function mldsa_rej_bounded_poly(rho: Bytes, nonce: integer, eta: integer) -> [integer] {
    return mldsa_sample_bounded_poly(rho, nonce, eta)
}

function mldsa_expand_mask(rho_pp: Bytes, kappa: integer, gamma1_bits: integer) -> [integer] {
    let seed = bytes.new()
    bytes.append_bytes(seed, rho_pp)
    bytes.append(seed, kappa & 255)
    bytes.append(seed, (kappa >> 8) & 255)
    let byte_len = (gamma1_bits + 1) * 32
    let stream = mldsa_shake256_bytes(seed, byte_len)
    return mldsa_unpack_centered_poly(stream, 0, gamma1_bits)
}

function mldsa_sample_in_ball(ch: Bytes, tau: integer) -> [integer] {
    let stream = mldsa_shake256_bytes(ch, 1024)
    let mutable out = mldsa_zero_poly()
    let mutable pos = 8
    let mutable i = MLDSA_N - tau
    while i < MLDSA_N {
        let mut_j = _runtime_bytes_get(stream, pos) & 255
        let mutable j = mut_j
        pos += 1
        while j > i {
            j = _runtime_bytes_get(stream, pos) & 255
            pos += 1
        }
        out[i] = out[j]
        let bit_idx = i + tau - MLDSA_N
        let bit_byte = _runtime_bytes_get(stream, bit_idx / 8) & 255
        let bit = (bit_byte >> (bit_idx % 8)) & 1
        if bit == 0 then {
            out[j] = 1
        } else {
            out[j] = MLDSA_Q - 1
        }
        i += 1
    }
    return out
}

function mldsa_hint_decode(data: Bytes, offset: integer, k: integer, omega: integer) -> Result<[[integer]], Error> {
    if offset + omega + k != bytes.length(data) then {
        return Result.error(problem: mldsa_error("mldsa: invalid signature length"))
    }
    let mutable h: [[integer]] = []
    let mutable row = 0
    while row < k {
        h.push(mldsa_zero_poly())
        row += 1
    }
    let mutable idx = 0
    row = 0
    while row < k {
        let limit = _runtime_bytes_get(data, offset + omega + row) & 255
        if limit < idx or limit > omega then {
            return Result.error(problem: mldsa_error("mldsa: invalid signature encoding"))
        }
        let first = idx
        while idx < limit {
            if idx > first then {
                let prev = _runtime_bytes_get(data, offset + idx - 1) & 255
                let curr = _runtime_bytes_get(data, offset + idx) & 255
                if prev >= curr then {
                    return Result.error(problem: mldsa_error("mldsa: invalid signature encoding"))
                }
            }
            let hint_pos = _runtime_bytes_get(data, offset + idx) & 255
            h[row][hint_pos] = 1
            idx += 1
        }
        row += 1
    }
    let mutable i = idx
    while i < omega {
        if (_runtime_bytes_get(data, offset + i) & 255) != 0 then {
            return Result.error(problem: mldsa_error("mldsa: invalid signature encoding"))
        }
        i += 1
    }
    return Result.ok(value: h)
}

function mldsa_hint_encode_to(mutable out: Bytes, h: [[integer]], k: integer, omega: integer) {
    let start = bytes.length(out)
    let mutable i = 0
    while i < omega + k {
        bytes.append(out, 0)
        i += 1
    }
    let mutable idx = 0
    let mutable row = 0
    while row < k {
        let mutable col = 0
        while col < MLDSA_N {
            if h[row][col] != 0 then {
                _runtime_bytes_set(out, start + idx, col)
                idx += 1
            }
            col += 1
        }
        _runtime_bytes_set(out, start + omega + row, idx)
        row += 1
    }
}

function mldsa_pk_encode(params: MldsaParameters, rho: Bytes, t1: [[integer]]) -> Bytes {
    let out = bytes.new(params.pk_size)
    bytes.append_bytes(out, rho)
    let mutable i = 0
    while i < params.k {
        mldsa_bit_pack_values_append(out, t1[i], 10)
        i += 1
    }
    return out
}

function mldsa_pk_decode(params: MldsaParameters, raw: Bytes) -> (Bytes, [[integer]]) {
    let rho = bytes.slice(raw, 0, 32)
    let mutable t1: [[integer]] = []
    let mutable i = 0
    while i < params.k {
        t1.push(mldsa_bit_unpack_values(raw, 32 + i * 320, 10))
        i += 1
    }
    return (rho, t1)
}

function mldsa_sig_decode(params: MldsaParameters, sig: Bytes) -> Result<MldsaSigParts, Error> {
    if bytes.length(sig) != params.sig_size then {
        return Result.error(problem: mldsa_error("mldsa: invalid signature length"))
    }
    let ch_len = params.lambda / 4
    let ch = bytes.slice(sig, 0, ch_len)
    let z_len = (params.gamma1_bits + 1) * 32
    let mutable offset = ch_len
    let mutable z: [[integer]] = []
    let mutable i = 0
    while i < params.l {
        z.push(mldsa_unpack_centered_poly(sig, offset, params.gamma1_bits))
        offset += z_len
        i += 1
    }
    let hints_result = mldsa_hint_decode(sig, offset, params.k, params.omega)
    when hints_result is {
        Result.ok(value: hints) => {
            return Result.ok(value: MldsaSigParts(ch: ch, z: z, h: hints))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: mldsa_error("mldsa: invalid signature"))
}

function mldsa_params_kind(params: MldsaParameters) -> integer {
    if params.name == "ML-DSA-44" and params.pk_size == 1312 and params.sig_size == 2420 and params.k == 4 and params.l == 4 and params.eta == 2 and params.gamma1_bits == 17 and params.gamma2_div == 88 and params.tau == 39 and params.omega == 80 and params.lambda == 128 then {
        return 44
    }
    if params.name == "ML-DSA-65" and params.pk_size == 1952 and params.sig_size == 3309 and params.k == 6 and params.l == 5 and params.eta == 4 and params.gamma1_bits == 19 and params.gamma2_div == 32 and params.tau == 49 and params.omega == 55 and params.lambda == 192 then {
        return 65
    }
    if params.name == "ML-DSA-87" and params.pk_size == 2592 and params.sig_size == 4627 and params.k == 8 and params.l == 7 and params.eta == 2 and params.gamma1_bits == 19 and params.gamma2_div == 32 and params.tau == 60 and params.omega == 75 and params.lambda == 256 then {
        return 87
    }
    return 0
}

function mldsa_params_equal(first: MldsaParameters, second: MldsaParameters) -> boolean {
    if first.name != second.name then { return false }
    if first.pk_size != second.pk_size then { return false }
    if first.sig_size != second.sig_size then { return false }
    if first.k != second.k then { return false }
    if first.l != second.l then { return false }
    if first.eta != second.eta then { return false }
    if first.gamma1_bits != second.gamma1_bits then { return false }
    if first.gamma2_div != second.gamma2_div then { return false }
    if first.tau != second.tau then { return false }
    if first.omega != second.omega then { return false }
    if first.lambda != second.lambda then { return false }
    return true
}

// ------------------------------------------------------------- parameter sets

function mldsa_mldsa44() -> MldsaParameters {
    return MldsaParameters(name: "ML-DSA-44", pk_size: 1312, sig_size: 2420, k: 4, l: 4, eta: 2, gamma1_bits: 17, gamma2_div: 88, tau: 39, omega: 80, lambda: 128)
}

function mldsa_mldsa65() -> MldsaParameters {
    return MldsaParameters(name: "ML-DSA-65", pk_size: 1952, sig_size: 3309, k: 6, l: 5, eta: 4, gamma1_bits: 19, gamma2_div: 32, tau: 49, omega: 55, lambda: 192)
}

function mldsa_mldsa87() -> MldsaParameters {
    return MldsaParameters(name: "ML-DSA-87", pk_size: 2592, sig_size: 4627, k: 8, l: 7, eta: 2, gamma1_bits: 19, gamma2_div: 32, tau: 60, omega: 75, lambda: 256)
}

function mldsa_parameters_public_key_size(params: MldsaParameters) -> integer {
    return params.pk_size
}

function mldsa_parameters_signature_size(params: MldsaParameters) -> integer {
    return params.sig_size
}

function mldsa_parameters_string(params: MldsaParameters) -> string {
    return params.name
}

// HashFunc returns zero, implementing Go's crypto.SignerOpts interface
// semantics: a zero hash identifier means the message is signed directly.
function mldsa_options_hash_func(options: MldsaOptions) -> integer {
    let _ = options
    return 0
}

// ------------------------------------------------------------- key generation

function mldsa_compute_message_hash(tr: Bytes, message: Bytes, context: string) -> Result<Bytes, Error> {
    let context_bytes = bytes.from_string(context)
    let context_len = bytes.length(context_bytes)
    if context_len > 255 then {
        return Result.error(problem: mldsa_error("mldsa: context too long"))
    }
    if bytes.length(tr) != 64 then {
        return Result.error(problem: mldsa_error("mldsa: invalid public key hash"))
    }
    let input = bytes.new()
    bytes.append_bytes(input, tr)
    bytes.append(input, 0)
    bytes.append(input, context_len)
    bytes.append_bytes(input, context_bytes)
    bytes.append_bytes(input, message)
    return Result.ok(value: mldsa_shake256_bytes(input, 64))
}

function mldsa_keygen_internal(params: MldsaParameters, seed: Bytes) -> Result<MldsaPrivateKey, Error> {
    if mldsa_params_kind(params) == 0 then {
        return Result.error(problem: mldsa_error("mldsa: invalid parameters"))
    }
    if bytes.length(seed) != MLDSA_PRIVATE_KEY_SIZE then {
        return Result.error(problem: mldsa_error("mldsa: invalid seed length"))
    }
    let k = params.k
    let l = params.l
    let xi = bytes.new()
    bytes.append_bytes(xi, seed)
    bytes.append(xi, k & 255)
    bytes.append(xi, l & 255)
    let expanded = mldsa_shake256_bytes(xi, 128)
    let rho = bytes.slice(expanded, 0, 32)
    let rho_prime = bytes.slice(expanded, 32, 96)
    let k_seed = bytes.slice(expanded, 96, 128)
    let a = mldsa_expand_a(rho, k, l)
    let mutable s1_hat: [[integer]] = []
    let mutable i = 0
    while i < l {
        let mutable poly = mldsa_expand_s(rho_prime, i, params.eta)
        mldsa_ntt(poly)
        s1_hat.push(poly)
        i += 1
    }
    let mutable s2_hat: [[integer]] = []
    i = 0
    while i < k {
        let mutable poly = mldsa_expand_s(rho_prime, l + i, params.eta)
        mldsa_ntt(poly)
        s2_hat.push(poly)
        i += 1
    }
    let mutable t1: [[integer]] = []
    let mutable t0_hat: [[integer]] = []
    i = 0
    while i < k {
        let mutable t_hat = mldsa_copy_poly(s2_hat[i])
        let mutable j = 0
        while j < l {
            mldsa_ntt_mul_addto(t_hat, a[i * l + j], s1_hat[j])
            j += 1
        }
        mldsa_inv_ntt(t_hat)
        let mutable t1_poly = mldsa_zero_poly()
        let mutable t0_poly = mldsa_zero_poly()
        let mutable c = 0
        while c < MLDSA_N {
            let (r1, r0) = mldsa_power2_round(t_hat[c])
            t1_poly[c] = r1
            if r0 < 0 then {
                t0_poly[c] = r0 + MLDSA_Q
            } else {
                t0_poly[c] = r0
            }
            c += 1
        }
        t1.push(t1_poly)
        let mutable t0_hat_poly = t0_poly
        mldsa_ntt(t0_hat_poly)
        t0_hat.push(t0_hat_poly)
        i += 1
    }
    let pk_bytes = mldsa_pk_encode(params, rho, t1)
    let tr = mldsa_shake256_bytes(pk_bytes, 64)
    let pub = MldsaPublicKey(raw: pk_bytes, params: params, tr: tr)
    return Result.ok(value: MldsaPrivateKey(seed: bytes.copy(seed), params: params, pub: pub, a: a, s1_hat: s1_hat, s2_hat: s2_hat, t0_hat: t0_hat, k_seed: k_seed))
}

function mldsa_new_private_key(params: MldsaParameters, seed: Bytes) -> Result<MldsaPrivateKey, Error> {
    return mldsa_keygen_internal(params, seed)
}

function mldsa_generate_key(params: MldsaParameters) -> Result<MldsaPrivateKey, Error> {
    if mldsa_params_kind(params) == 0 then {
        return Result.error(problem: mldsa_error("mldsa: invalid parameters"))
    }
    let random_result = crand.bytes(MLDSA_PRIVATE_KEY_SIZE)
    when random_result is {
        Result.ok(value: seed) => {
            return mldsa_keygen_internal(params, seed)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: mldsa_error("mldsa: key generation failed"))
}

function mldsa_new_public_key(params: MldsaParameters, encoding: Bytes) -> Result<MldsaPublicKey, Error> {
    if mldsa_params_kind(params) == 0 then {
        return Result.error(problem: mldsa_error("mldsa: invalid parameters"))
    }
    if bytes.length(encoding) != params.pk_size then {
        return Result.error(problem: mldsa_error("mldsa: invalid public key length"))
    }
    let raw = bytes.copy(encoding)
    let tr = mldsa_shake256_bytes(raw, 64)
    return Result.ok(value: MldsaPublicKey(raw: raw, params: params, tr: tr))
}

function mldsa_private_key_bytes(key: MldsaPrivateKey) -> Bytes {
    return bytes.copy(key.seed)
}

function mldsa_private_key_equal(first: MldsaPrivateKey, second: MldsaPrivateKey) -> boolean {
    if not mldsa_params_equal(first.params, second.params) then { return false }
    if bytes.length(first.seed) != bytes.length(second.seed) then { return false }
    if not crypto.constant_time_equal(first.seed, second.seed) then { return false }
    if not mldsa_public_key_equal(first.pub, second.pub) then { return false }
    return true
}

function mldsa_private_key_public_key(key: MldsaPrivateKey) -> MldsaPublicKey {
    return MldsaPublicKey(raw: bytes.copy(key.pub.raw), params: key.params, tr: bytes.copy(key.pub.tr))
}

function mldsa_private_key_public(key: MldsaPrivateKey) -> MldsaPublicKey {
    return mldsa_private_key_public_key(key)
}

function mldsa_public_key_bytes(key: MldsaPublicKey) -> Bytes {
    return bytes.copy(key.raw)
}

function mldsa_public_key_equal(first: MldsaPublicKey, second: MldsaPublicKey) -> boolean {
    if not mldsa_params_equal(first.params, second.params) then { return false }
    if bytes.length(first.raw) != bytes.length(second.raw) then { return false }
    return crypto.constant_time_equal(first.raw, second.raw)
}

function mldsa_public_key_parameters(key: MldsaPublicKey) -> MldsaParameters {
    return key.params
}

// ------------------------------------------------------------- signing

function mldsa_sign_internal(key: MldsaPrivateKey, mu: Bytes, rnd: Bytes) -> Result<Bytes, Error> {
    if mldsa_params_kind(key.params) == 0 then {
        return Result.error(problem: mldsa_error("mldsa: invalid parameters"))
    }
    if bytes.length(mu) != 64 then {
        return Result.error(problem: mldsa_error("mldsa: invalid message hash length"))
    }
    if bytes.length(rnd) != 32 then {
        return Result.error(problem: mldsa_error("mldsa: invalid random length"))
    }
    let params = key.params
    let k = params.k
    let l = params.l
    let gamma1 = 1 << params.gamma1_bits
    let beta = params.tau * params.eta
    let gamma1_beta = gamma1 - beta
    let gamma2 = (MLDSA_Q - 1) / params.gamma2_div
    let gamma2_beta = gamma2 - beta
    let ch_len = params.lambda / 4
    let nonce_input = bytes.new()
    bytes.append_bytes(nonce_input, key.k_seed)
    bytes.append_bytes(nonce_input, rnd)
    bytes.append_bytes(nonce_input, mu)
    let rho_pp = mldsa_shake256_bytes(nonce_input, 64)
    let mutable kappa = 0
    while true {
        let mutable y: [[integer]] = []
        let mutable i = 0
        while i < l {
            y.push(mldsa_expand_mask(rho_pp, kappa, params.gamma1_bits))
            kappa += 1
            i += 1
        }
        let mutable y_hat: [[integer]] = []
        i = 0
        while i < l {
            let mutable poly = mldsa_copy_poly(y[i])
            mldsa_ntt(poly)
            y_hat.push(poly)
            i += 1
        }
        let mutable w: [[integer]] = []
        i = 0
        while i < k {
            let mutable w_hat = mldsa_zero_poly()
            let mutable j = 0
            while j < l {
                mldsa_ntt_mul_addto(w_hat, key.a[i * l + j], y_hat[j])
                j += 1
            }
            mldsa_inv_ntt(w_hat)
            w.push(w_hat)
            i += 1
        }
        let ch_input = bytes.new()
        bytes.append_bytes(ch_input, mu)
        i = 0
        while i < k {
            let mutable w1_poly = mldsa_zero_poly()
            let mutable c_idx = 0
            while c_idx < MLDSA_N {
                let (r1, r0_unused) = mldsa_decompose(w[i][c_idx], params.gamma2_div)
                w1_poly[c_idx] = r1
                c_idx += 1
            }
            mldsa_append_w1(ch_input, w1_poly, params.gamma2_div)
            i += 1
        }
        let ch = mldsa_shake256_bytes(ch_input, ch_len)
        let c = mldsa_sample_in_ball(ch, params.tau)
        let mutable c_hat = mldsa_copy_poly(c)
        mldsa_ntt(c_hat)
        let mutable cs1: [[integer]] = []
        i = 0
        while i < l {
            let mutable p = mldsa_ntt_mul(c_hat, key.s1_hat[i])
            mldsa_inv_ntt(p)
            cs1.push(p)
            i += 1
        }
        let mutable cs2: [[integer]] = []
        i = 0
        while i < k {
            let mutable p = mldsa_ntt_mul(c_hat, key.s2_hat[i])
            mldsa_inv_ntt(p)
            cs2.push(p)
            i += 1
        }
        let mutable z: [[integer]] = []
        let mutable rejected = false
        i = 0
        while i < l and not rejected {
            let z_poly = mldsa_poly_add(y[i], cs1[i])
            z.push(z_poly)
            if mldsa_poly_exceeds_bound(z_poly, gamma1_beta) then {
                rejected = true
            }
            i += 1
        }
        if rejected then { continue }
        i = 0
        while i < k and not rejected {
            let r0_poly = mldsa_poly_sub(w[i], cs2[i])
            if mldsa_low_bits_exceed(r0_poly, gamma2_beta, params.gamma2_div) then {
                rejected = true
            }
            i += 1
        }
        if rejected then { continue }
        let mutable ct0: [[integer]] = []
        i = 0
        while i < k {
            let mutable p = mldsa_ntt_mul(c_hat, key.t0_hat[i])
            mldsa_inv_ntt(p)
            ct0.push(p)
            i += 1
        }
        i = 0
        while i < k and not rejected {
            if mldsa_poly_exceeds_bound(ct0[i], gamma2) then {
                rejected = true
            }
            i += 1
        }
        if rejected then { continue }
        let mutable h: [[integer]] = []
        let mutable count1s = 0
        i = 0
        while i < k {
            let mutable hint_row = mldsa_zero_poly()
            let mutable c_idx = 0
            while c_idx < MLDSA_N {
                let r_plus_z = mldsa_mod_sub(w[i][c_idx], cs2[i][c_idx])
                let v1 = mldsa_high_bits(r_plus_z, params.gamma2_div)
                let r1 = mldsa_high_bits(mldsa_mod_add(r_plus_z, ct0[i][c_idx]), params.gamma2_div)
                if v1 != r1 then {
                    hint_row[c_idx] = 1
                    count1s += 1
                }
                c_idx += 1
            }
            h.push(hint_row)
            i += 1
        }
        if count1s > params.omega then { continue }
        let sig = bytes.new(params.sig_size)
        bytes.append_bytes(sig, ch)
        i = 0
        while i < l {
            mldsa_pack_centered_poly(sig, z[i], params.gamma1_bits)
            i += 1
        }
        mldsa_hint_encode_to(sig, h, k, params.omega)
        return Result.ok(value: sig)
    }
    return Result.error(problem: mldsa_error("mldsa: signing failed"))
}

function mldsa_sign_internal_deterministic(key: MldsaPrivateKey, mu: Bytes) -> Result<Bytes, Error> {
    let rnd = bytes.new()
    let mutable i = 0
    while i < 32 {
        bytes.append(rnd, 0)
        i += 1
    }
    return mldsa_sign_internal(key, mu, rnd)
}

function mldsa_private_key_sign_deterministic(key: MldsaPrivateKey, message: Bytes, options: MldsaOptions = MldsaOptions(context: "")) -> Result<Bytes, Error> {
    if mldsa_params_kind(key.params) == 0 then {
        return Result.error(problem: mldsa_error("mldsa: invalid parameters"))
    }
    let mu_result = mldsa_compute_message_hash(key.pub.tr, message, options.context)
    when mu_result is {
        Result.ok(value: mu) => {
            return mldsa_sign_internal_deterministic(key, mu)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: mldsa_error("mldsa: signing failed"))
}

function mldsa_private_key_sign(key: MldsaPrivateKey, message: Bytes, options: MldsaOptions = MldsaOptions(context: "")) -> Result<Bytes, Error> {
    if mldsa_params_kind(key.params) == 0 then {
        return Result.error(problem: mldsa_error("mldsa: invalid parameters"))
    }
    let mu_result = mldsa_compute_message_hash(key.pub.tr, message, options.context)
    let mutable mu = bytes.new()
    when mu_result is {
        Result.ok(value: value) => { mu = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let random_result = crand.bytes(32)
    when random_result is {
        Result.ok(value: rnd) => {
            return mldsa_sign_internal(key, mu, rnd)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: mldsa_error("mldsa: signing failed"))
}

// ------------------------------------------------------------- verification

function mldsa_verify_internal(public_key: MldsaPublicKey, mu: Bytes, signature: Bytes) -> Result<unit, Error> {
    if mldsa_params_kind(public_key.params) == 0 then {
        return Result.error(problem: mldsa_error("mldsa: invalid parameters"))
    }
    if bytes.length(mu) != 64 then {
        return Result.error(problem: mldsa_error("mldsa: invalid message hash length"))
    }
    let params = public_key.params
    if bytes.length(public_key.raw) != params.pk_size then {
        return Result.error(problem: mldsa_error("mldsa: invalid public key length"))
    }
    if bytes.length(signature) != params.sig_size then {
        return Result.error(problem: mldsa_error("mldsa: invalid signature length"))
    }
    let (rho, t1) = mldsa_pk_decode(params, public_key.raw)
    let a = mldsa_expand_a(rho, params.k, params.l)
    let mutable t1_hat: [[integer]] = []
    let mutable i = 0
    while i < params.k {
        let mutable poly = mldsa_zero_poly()
        let mutable c_idx = 0
        while c_idx < MLDSA_N {
            poly[c_idx] = (t1[i][c_idx] * 8192) % MLDSA_Q
            c_idx += 1
        }
        mldsa_ntt(poly)
        t1_hat.push(poly)
        i += 1
    }
    let sig_result = mldsa_sig_decode(params, signature)
    let mutable parts = MldsaSigParts(ch: bytes.new(), z: [], h: [])
    when sig_result is {
        Result.ok(value: value) => { parts = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let c = mldsa_sample_in_ball(parts.ch, params.tau)
    let mutable c_hat = mldsa_copy_poly(c)
    mldsa_ntt(c_hat)
    let mutable z_hat: [[integer]] = []
    i = 0
    while i < params.l {
        let mutable poly = mldsa_copy_poly(parts.z[i])
        mldsa_ntt(poly)
        z_hat.push(poly)
        i += 1
    }
    let gamma1 = 1 << params.gamma1_bits
    let beta = params.tau * params.eta
    let gamma1_beta = gamma1 - beta
    let mutable w1_polys: [[integer]] = []
    i = 0
    while i < params.k {
        let mutable w_hat = mldsa_zero_poly()
        let mutable j = 0
        while j < params.l {
            mldsa_ntt_mul_addto(w_hat, a[i * params.l + j], z_hat[j])
            j += 1
        }
        mldsa_ntt_mul_subfrom(w_hat, c_hat, t1_hat[i])
        mldsa_inv_ntt(w_hat)
        let mutable w1_poly = mldsa_zero_poly()
        let mutable c_idx = 0
        while c_idx < MLDSA_N {
            w1_poly[c_idx] = mldsa_use_hint(w_hat[c_idx], parts.h[i][c_idx], params.gamma2_div)
            c_idx += 1
        }
        w1_polys.push(w1_poly)
        i += 1
    }
    let ch_input = bytes.new()
    bytes.append_bytes(ch_input, mu)
    i = 0
    while i < params.k {
        mldsa_append_w1(ch_input, w1_polys[i], params.gamma2_div)
        i += 1
    }
    let ch_len = params.lambda / 4
    let ch_computed = mldsa_shake256_bytes(ch_input, ch_len)
    i = 0
    while i < params.l {
        if mldsa_poly_exceeds_bound(parts.z[i], gamma1_beta) then {
            return Result.error(problem: mldsa_error("mldsa: invalid signature"))
        }
        i += 1
    }
    if not crypto.constant_time_equal(parts.ch, ch_computed) then {
        return Result.error(problem: mldsa_error("mldsa: invalid signature"))
    }
    return Result.ok(value: ())
}

function mldsa_verify(public_key: MldsaPublicKey, message: Bytes, signature: Bytes, options: MldsaOptions = MldsaOptions(context: "")) -> Result<unit, Error> {
    if mldsa_params_kind(public_key.params) == 0 then {
        return Result.error(problem: mldsa_error("mldsa: invalid parameters"))
    }
    let mu_result = mldsa_compute_message_hash(public_key.tr, message, options.context)
    when mu_result is {
        Result.ok(value: mu) => {
            return mldsa_verify_internal(public_key, mu, signature)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: mldsa_error("mldsa: verification failed"))
}
