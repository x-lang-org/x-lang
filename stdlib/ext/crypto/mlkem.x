// X standard library: ML-KEM (FIPS 203) module mlkem
//
// Implements ML-KEM-768 (k=3, du=10, dv=4) and ML-KEM-1024 (k=4, du=11,
// dv=5): NTT, sampling, K-PKE key generation/encryption/decryption, and the
// full ML-KEM KeyGen/Encaps/Decaps algorithms with implicit rejection, matching
// Go crypto/mlkem.  Keys are expanded from the 64-byte d||z seed; Bytes()
// returns that seed.

module mlkem

import bytes
import crypto
import errors
import sha3

constant MLKEM_Q = 3329
constant MLKEM_N = 256
constant MLKEM_SHARED_KEY_SIZE = 32
constant MLKEM_SEED_SIZE = 64

constant MLKEM_ZETAS = [1, 1729, 2580, 3289, 2642, 630, 1897, 848, 1062, 1919, 193, 797, 2786, 3260, 569, 1746, 296, 2447, 1339, 1476, 3046, 56, 2240, 1333, 1426, 2094, 535, 2882, 2393, 2879, 1974, 821, 289, 331, 3253, 1756, 1197, 2304, 2277, 2055, 650, 1977, 2513, 632, 2865, 33, 1320, 1915, 2319, 1435, 807, 452, 1438, 2868, 1534, 2402, 2647, 2617, 1481, 648, 2474, 3110, 1227, 910, 17, 2761, 583, 2649, 1637, 723, 2288, 1100, 1409, 2662, 3281, 233, 756, 2156, 3015, 3050, 1703, 1651, 2789, 1789, 1847, 952, 1461, 2687, 939, 2308, 2437, 2388, 733, 2337, 268, 641, 1584, 2298, 2037, 3220, 375, 2549, 2090, 1645, 1063, 319, 2773, 757, 2099, 561, 2466, 2594, 2804, 1092, 403, 1026, 1143, 2150, 2775, 886, 1722, 1212, 1874, 1029, 2110, 2935, 885, 2154]

constant MLKEM_GAMMAS = [17, 3312, 2761, 568, 583, 2746, 2649, 680, 1637, 1692, 723, 2606, 2288, 1041, 1100, 2229, 1409, 1920, 2662, 667, 3281, 48, 233, 3096, 756, 2573, 2156, 1173, 3015, 314, 3050, 279, 1703, 1626, 1651, 1678, 2789, 540, 1789, 1540, 1847, 1482, 952, 2377, 1461, 1868, 2687, 642, 939, 2390, 2308, 1021, 2437, 892, 2388, 941, 733, 2596, 2337, 992, 268, 3061, 641, 2688, 1584, 1745, 2298, 1031, 2037, 1292, 3220, 109, 375, 2954, 2549, 780, 2090, 1239, 1645, 1684, 1063, 2266, 319, 3010, 2773, 556, 757, 2572, 2099, 1230, 561, 2768, 2466, 863, 2594, 735, 2804, 525, 1092, 2237, 403, 2926, 1026, 2303, 1143, 2186, 2150, 1179, 2775, 554, 886, 2443, 1722, 1607, 1212, 2117, 1874, 1455, 1029, 2300, 2110, 1219, 2935, 394, 885, 2444, 2154, 1175]

record MlkemPubState {
    ek: Bytes,
    t_hat: [[integer]],
    a: [[integer]],
    rho: Bytes,
    h: Bytes,
}

record MlkemPrivState {
    seed: Bytes,
    z: Bytes,
    s_hat: [[integer]],
    pub: MlkemPubState,
}

record MlkemEncapsulationKey768 {
    state: MlkemPubState,
}

record MlkemDecapsulationKey768 {
    state: MlkemPrivState,
}

record MlkemEncapsulationKey1024 {
    state: MlkemPubState,
}

record MlkemDecapsulationKey1024 {
    state: MlkemPrivState,
}

function mlkem_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function mlkem_one_byte(value: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, value & 255)
    return out
}

function mlkem_cat(a: Bytes, b: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, a)
    bytes.append_bytes(out, b)
    return out
}

function mlkem_mod_add(a: integer, b: integer) -> integer {
    let s = a + b
    if s >= MLKEM_Q then { return s - MLKEM_Q }
    return s
}

function mlkem_mod_sub(a: integer, b: integer) -> integer {
    let s = a - b
    if s < 0 then { return s + MLKEM_Q }
    return s
}

function mlkem_mod_mul(a: integer, b: integer) -> integer {
    return (a * b) % MLKEM_Q
}

function mlkem_zero_poly() -> [integer] {
    let mutable p: [integer] = []
    let mutable i = 0
    while i < MLKEM_N {
        p.push(0)
        i += 1
    }
    return p
}

function mlkem_copy_poly(p: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < MLKEM_N {
        out.push(p[i])
        i += 1
    }
    return out
}

function mlkem_poly_add(a: [integer], b: [integer]) -> [integer] {
    let mutable out = mlkem_zero_poly()
    let mutable i = 0
    while i < MLKEM_N {
        out[i] = mlkem_mod_add(a[i], b[i])
        i += 1
    }
    return out
}

function mlkem_poly_sub(a: [integer], b: [integer]) -> [integer] {
    let mutable out = mlkem_zero_poly()
    let mutable i = 0
    while i < MLKEM_N {
        out[i] = mlkem_mod_sub(a[i], b[i])
        i += 1
    }
    return out
}

function mlkem_ntt(mutable f: [integer]) {
    let mutable k = 1
    let mutable length = 128
    while length >= 2 {
        let mutable start = 0
        while start < MLKEM_N {
            let zeta = MLKEM_ZETAS[k]
            k += 1
            let mutable j = 0
            while j < length {
                let t = mlkem_mod_mul(zeta, f[start + j + length])
                f[start + j + length] = mlkem_mod_sub(f[start + j], t)
                f[start + j] = mlkem_mod_add(f[start + j], t)
                j += 1
            }
            start += 2 * length
        }
        length = length / 2
    }
}

function mlkem_inverse_ntt(mutable f: [integer]) {
    let mutable k = 127
    let mutable length = 2
    while length <= 128 {
        let mutable start = 0
        while start < MLKEM_N {
            let zeta = MLKEM_ZETAS[k]
            k -= 1
            let mutable j = 0
            while j < length {
                let t = f[start + j]
                f[start + j] = mlkem_mod_add(t, f[start + j + length])
                f[start + j + length] = mlkem_mod_mul(zeta, mlkem_mod_sub(f[start + j + length], t))
                j += 1
            }
            start += 2 * length
        }
        length = length * 2
    }
    let mutable i = 0
    while i < MLKEM_N {
        f[i] = mlkem_mod_mul(f[i], 3303)
        i += 1
    }
}

function mlkem_ntt_mul(f: [integer], g: [integer]) -> [integer] {
    let mutable h = mlkem_zero_poly()
    let mutable i = 0
    while i < MLKEM_N {
        let a0 = f[i]
        let a1 = f[i + 1]
        let b0 = g[i]
        let b1 = g[i + 1]
        let gamma = MLKEM_GAMMAS[i / 2]
        h[i] = (a0 * b0 + a1 * b1 * gamma) % MLKEM_Q
        h[i + 1] = (a0 * b1 + a1 * b0) % MLKEM_Q
        i += 2
    }
    return h
}

function mlkem_compress(x: integer, d: integer) -> integer {
    let quotient = ((x << d) + 1664) / MLKEM_Q
    return quotient & ((1 << d) - 1)
}

function mlkem_decompress(y: integer, d: integer) -> integer {
    let dividend = y * MLKEM_Q
    let mutable quotient = dividend >> d
    quotient += (dividend >> (d - 1)) & 1
    return quotient
}

function mlkem_comp_encode(f: [integer], d: integer) -> Bytes {
    let out = bytes.new()
    let mutable accumulator = 0
    let mutable bits_filled = 0
    let mutable i = 0
    while i < MLKEM_N {
        let c = mlkem_compress(f[i], d)
        let mutable c_index = 0
        while c_index < d {
            accumulator = accumulator | ((c >> c_index) << bits_filled)
            let mutable remaining_bits = 8 - bits_filled
            let mutable remaining_c = d - c_index
            let mutable bits = remaining_bits
            if remaining_c < bits then { bits = remaining_c }
            bits_filled += bits
            c_index += bits
            if bits_filled == 8 then {
                bytes.append(out, accumulator & 255)
                accumulator = 0
                bits_filled = 0
            }
        }
        i += 1
    }
    return out
}

function mlkem_comp_decode(data: Bytes, offset: integer, d: integer) -> Result<[integer], Error> {
    let mutable out = mlkem_zero_poly()
    let mutable b_index = offset
    let mutable b_idx = 0
    let total = bytes.length(data)
    let mutable i = 0
    while i < MLKEM_N {
        let mutable c = 0
        let mutable c_idx = 0
        while c_idx < d {
            if b_index >= total then {
                return Result.error(problem: mlkem_error("mlkem: truncated encoding"))
            }
            let byte_val = _runtime_bytes_get(data, b_index) & 255
            c = c | ((byte_val >> b_idx) << c_idx)
            c = c & ((1 << d) - 1)
            let mutable bits = 8 - b_idx
            let mutable remaining = d - c_idx
            if remaining < bits then { bits = remaining }
            b_idx += bits
            c_idx += bits
            if b_idx == 8 then {
                b_index += 1
                b_idx = 0
            }
        }
        out[i] = mlkem_decompress(c, d)
        i += 1
    }
    return Result.ok(value: out)
}

function mlkem_poly_encode12(f: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < MLKEM_N {
        let x = f[i] | (f[i + 1] << 12)
        bytes.append(out, x & 255)
        bytes.append(out, (x >> 8) & 255)
        bytes.append(out, (x >> 16) & 255)
        i += 2
    }
    return out
}

function mlkem_poly_decode12(data: Bytes, offset: integer) -> Result<[integer], Error> {
    if offset + 384 > bytes.length(data) then {
        return Result.error(problem: mlkem_error("mlkem: invalid polynomial encoding length"))
    }
    let mutable out = mlkem_zero_poly()
    let mutable pos = offset
    let mutable i = 0
    while i < MLKEM_N {
        let d = (_runtime_bytes_get(data, pos) & 255) | ((_runtime_bytes_get(data, pos + 1) & 255) << 8) | ((_runtime_bytes_get(data, pos + 2) & 255) << 16)
        let c0 = d & 4095
        let c1 = d >> 12
        if c0 >= MLKEM_Q or c1 >= MLKEM_Q then {
            return Result.error(problem: mlkem_error("mlkem: invalid polynomial encoding"))
        }
        out[i] = c0
        out[i + 1] = c1
        pos += 3
        i += 2
    }
    return Result.ok(value: out)
}

function mlkem_sample_ntt(rho: Bytes, ii: integer, jj: integer) -> Result<[integer], Error> {
    let seed = bytes.new()
    bytes.append_bytes(seed, rho)
    bytes.append(seed, ii & 255)
    bytes.append(seed, jj & 255)
    let stream_result = sha3.shake128(seed, 1024)
    let mutable stream = bytes.new()
    when stream_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { stream = value }
    }
    let mutable out = mlkem_zero_poly()
    let mutable j = 0
    let mutable off = 0
    let total = bytes.length(stream)
    while j < MLKEM_N {
        if off + 2 >= total then {
            return Result.error(problem: mlkem_error("mlkem: XOF stream exhausted"))
        }
        let b0 = _runtime_bytes_get(stream, off) & 255
        let b1 = _runtime_bytes_get(stream, off + 1) & 255
        let b2 = _runtime_bytes_get(stream, off + 2) & 255
        off += 3
        let d1 = b0 | ((b1 & 15) << 8)
        let d2 = (b1 >> 4) | (b2 << 4)
        if d1 < MLKEM_Q then {
            out[j] = d1
            j += 1
        }
        if j < MLKEM_N and d2 < MLKEM_Q then {
            out[j] = d2
            j += 1
        }
    }
    return Result.ok(value: out)
}

function mlkem_sample_cbd(sigma: Bytes, nonce: integer) -> Result<[integer], Error> {
    let input = bytes.new()
    bytes.append_bytes(input, sigma)
    bytes.append(input, nonce & 255)
    let stream_result = sha3.shake256(input, 128)
    let mutable stream = bytes.new()
    when stream_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { stream = value }
    }
    let mutable out = mlkem_zero_poly()
    let mutable i = 0
    while i < MLKEM_N {
        let b = _runtime_bytes_get(stream, i / 2) & 255
        let b0 = b & 1
        let b1 = (b >> 1) & 1
        let b2 = (b >> 2) & 1
        let b3 = (b >> 3) & 1
        let b4 = (b >> 4) & 1
        let b5 = (b >> 5) & 1
        let b6 = (b >> 6) & 1
        let b7 = (b >> 7) & 1
        out[i] = mlkem_mod_sub(b0 + b1, b2 + b3)
        out[i + 1] = mlkem_mod_sub(b4 + b5, b6 + b7)
        i += 2
    }
    return Result.ok(value: out)
}

function mlkem_expand_matrix(rho: Bytes, k: integer) -> Result<[[integer]], Error> {
    let mutable a: [[integer]] = []
    let mutable i = 0
    while i < k {
        let mutable j = 0
        while j < k {
            let sampled = mlkem_sample_ntt(rho, j, i)
            when sampled is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: poly) => { a.push(poly) }
            }
            j += 1
        }
        i += 1
    }
    return Result.ok(value: a)
}

function mlkem_parse_public(k: integer, ek: Bytes) -> Result<MlkemPubState, Error> {
    let ek_size = k * 384 + 32
    if bytes.length(ek) != ek_size then {
        return Result.error(problem: mlkem_error("mlkem: invalid encapsulation key length"))
    }
    let mutable t_hat: [[integer]] = []
    let mutable i = 0
    while i < k {
        let decoded = mlkem_poly_decode12(ek, i * 384)
        when decoded is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: poly) => { t_hat.push(poly) }
        }
        i += 1
    }
    let rho = bytes.slice(ek, k * 384, ek_size)
    let h = crypto.sha3_256(ek)
    let a_result = mlkem_expand_matrix(rho, k)
    let mutable a: [[integer]] = []
    when a_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { a = value }
    }
    return Result.ok(value: MlkemPubState(ek: bytes.copy(ek), t_hat: t_hat, a: a, rho: rho, h: h))
}

function mlkem_expand_private(k: integer, seed: Bytes) -> Result<MlkemPrivState, Error> {
    if bytes.length(seed) != 64 then {
        return Result.error(problem: mlkem_error("mlkem: invalid seed length"))
    }
    let d = bytes.slice(seed, 0, 32)
    let z = bytes.slice(seed, 32, 64)
    let g_input = bytes.new()
    bytes.append_bytes(g_input, d)
    bytes.append(g_input, k & 255)
    let g = crypto.sha3_512(g_input)
    let rho = bytes.slice(g, 0, 32)
    let sigma = bytes.slice(g, 32, 64)
    let a_result = mlkem_expand_matrix(rho, k)
    let mutable a: [[integer]] = []
    when a_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { a = value }
    }
    let mutable s_hat: [[integer]] = []
    let mutable e_hat: [[integer]] = []
    let mutable nonce = 0
    let mutable i = 0
    while i < k {
        let sampled = mlkem_sample_cbd(sigma, nonce)
        nonce += 1
        when sampled is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: poly_value) => {
                let mutable poly = poly_value
                mlkem_ntt(poly)
                s_hat.push(poly)
            }
        }
        i += 1
    }
    i = 0
    while i < k {
        let sampled = mlkem_sample_cbd(sigma, nonce)
        nonce += 1
        when sampled is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: poly_value) => {
                let mutable poly = poly_value
                mlkem_ntt(poly)
                e_hat.push(poly)
            }
        }
        i += 1
    }
    let mutable t_hat: [[integer]] = []
    i = 0
    while i < k {
        let mutable t = mlkem_copy_poly(e_hat[i])
        let mutable j = 0
        while j < k {
            let product = mlkem_ntt_mul(a[i * k + j], s_hat[j])
            t = mlkem_poly_add(t, product)
            j += 1
        }
        t_hat.push(t)
        i += 1
    }
    let ek = bytes.new()
    i = 0
    while i < k {
        bytes.append_bytes(ek, mlkem_poly_encode12(t_hat[i]))
        i += 1
    }
    bytes.append_bytes(ek, rho)
    let h = crypto.sha3_256(ek)
    let pub = MlkemPubState(ek: ek, t_hat: t_hat, a: a, rho: rho, h: h)
    return Result.ok(value: MlkemPrivState(seed: bytes.copy(seed), z: z, s_hat: s_hat, pub: pub))
}

function mlkem_message_to_poly(m: Bytes) -> [integer] {
    let mutable out = mlkem_zero_poly()
    let half_q = 1665
    let mutable i = 0
    while i < MLKEM_N {
        let byte_val = _runtime_bytes_get(m, i / 8) & 255
        let bit = (byte_val >> (i % 8)) & 1
        if bit != 0 then { out[i] = half_q }
        i += 1
    }
    return out
}

function mlkem_poly_to_message(p: [integer]) -> Bytes {
    return mlkem_comp_encode(p, 1)
}

function mlkem_kpke_encrypt(pub: MlkemPubState, k: integer, m: Bytes, rnd: Bytes) -> Result<Bytes, Error> {
    let mutable r_hat: [[integer]] = []
    let mutable e1: [[integer]] = []
    let mutable nonce = 0
    let mutable i = 0
    while i < k {
        let sampled = mlkem_sample_cbd(rnd, nonce)
        nonce += 1
        when sampled is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: poly_value) => {
                let mutable poly = poly_value
                mlkem_ntt(poly)
                r_hat.push(poly)
            }
        }
        i += 1
    }
    i = 0
    while i < k {
        let sampled = mlkem_sample_cbd(rnd, nonce)
        nonce += 1
        when sampled is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: poly) => { e1.push(poly) }
        }
        i += 1
    }
    let e2_result = mlkem_sample_cbd(rnd, nonce)
    let mutable e2 = mlkem_zero_poly()
    when e2_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: poly) => { e2 = poly }
    }
    let mutable u: [[integer]] = []
    i = 0
    while i < k {
        let mut_uh = mlkem_zero_poly()
        let mutable u_hat = mut_uh
        let mutable j = 0
        while j < k {
            let product = mlkem_ntt_mul(pub.a[j * k + i], r_hat[j])
            u_hat = mlkem_poly_add(u_hat, product)
            j += 1
        }
        mlkem_inverse_ntt(u_hat)
        u.push(mlkem_poly_add(e1[i], u_hat))
        i += 1
    }
    let mu = mlkem_message_to_poly(m)
    let mut_vntt = mlkem_zero_poly()
    let mutable v_ntt = mut_vntt
    i = 0
    while i < k {
        let product = mlkem_ntt_mul(pub.t_hat[i], r_hat[i])
        v_ntt = mlkem_poly_add(v_ntt, product)
        i += 1
    }
    mlkem_inverse_ntt(v_ntt)
    let v = mlkem_poly_add(mlkem_poly_add(v_ntt, e2), mu)
    let du = 10
    let dv = 4
    if k == 4 then {
        let du_value = 11
        let dv_value = 5
        let c = bytes.new()
        i = 0
        while i < k {
            bytes.append_bytes(c, mlkem_comp_encode(u[i], du_value))
            i += 1
        }
        bytes.append_bytes(c, mlkem_comp_encode(v, dv_value))
        return Result.ok(value: c)
    }
    let c = bytes.new()
    i = 0
    while i < k {
        bytes.append_bytes(c, mlkem_comp_encode(u[i], du))
        i += 1
    }
    bytes.append_bytes(c, mlkem_comp_encode(v, dv))
    return Result.ok(value: c)
}

function mlkem_kpke_decrypt(priv: MlkemPrivState, k: integer, c: Bytes) -> Result<Bytes, Error> {
    let mutable du = 10
    let mutable dv = 4
    if k == 4 then {
        du = 11
        dv = 5
    }
    let poly_size = 32 * du
    let mut_csize = k * poly_size + 32 * dv
    if bytes.length(c) != mut_csize then {
        return Result.error(problem: mlkem_error("mlkem: invalid ciphertext length"))
    }
    let mutable u: [[integer]] = []
    let mutable i = 0
    while i < k {
        let decoded = mlkem_comp_decode(c, i * poly_size, du)
        when decoded is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: poly) => { u.push(poly) }
        }
        i += 1
    }
    let v_result = mlkem_comp_decode(c, k * poly_size, dv)
    let mutable v = mlkem_zero_poly()
    when v_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: poly) => { v = poly }
    }
    let mut_mask = mlkem_zero_poly()
    let mutable mask = mut_mask
    i = 0
    while i < k {
        let mutable u_ntt = mlkem_copy_poly(u[i])
        mlkem_ntt(u_ntt)
        let product = mlkem_ntt_mul(priv.s_hat[i], u_ntt)
        mask = mlkem_poly_add(mask, product)
        i += 1
    }
    mlkem_inverse_ntt(mask)
    let w = mlkem_poly_sub(v, mask)
    return Result.ok(value: mlkem_comp_encode(w, 1))
}

function mlkem_encaps_state(pub: MlkemPubState, k: integer, m: Bytes) -> Result<(Bytes, Bytes), Error> {
    let g_input = bytes.new()
    bytes.append_bytes(g_input, m)
    bytes.append_bytes(g_input, pub.h)
    let g = crypto.sha3_512(g_input)
    let shared = bytes.slice(g, 0, 32)
    let rnd = bytes.slice(g, 32, 64)
    let ct_result = mlkem_kpke_encrypt(pub, k, m, rnd)
    when ct_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ct) => { return Result.ok(value: (shared, ct)) }
    }
    return Result.error(problem: mlkem_error("mlkem: encapsulation failed"))
}

function mlkem_decaps_state(priv: MlkemPrivState, k: integer, ciphertext: Bytes) -> Result<Bytes, Error> {
    let ct_size = k * 32 * 10 + 128
    let mutable mut_size = ct_size
    if k == 4 then { mut_size = 4 * 32 * 11 + 160 }
    if bytes.length(ciphertext) != mut_size then {
        return Result.error(problem: mlkem_error("mlkem: invalid ciphertext length"))
    }
    let m_result = mlkem_kpke_decrypt(priv, k, ciphertext)
    let mutable m = bytes.new()
    when m_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { m = value }
    }
    let g_input = bytes.new()
    bytes.append_bytes(g_input, m)
    bytes.append_bytes(g_input, priv.pub.h)
    let g = crypto.sha3_512(g_input)
    let k_prime = bytes.slice(g, 0, 32)
    let rnd = bytes.slice(g, 32, 64)
    let reject_input = bytes.new()
    bytes.append_bytes(reject_input, priv.z)
    bytes.append_bytes(reject_input, ciphertext)
    let reject_result = sha3.shake256(reject_input, 32)
    let mutable k_bar = bytes.new()
    when reject_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { k_bar = value }
    }
    let reenc_result = mlkem_kpke_encrypt(priv.pub, k, m, rnd)
    let mutable c_prime = bytes.new()
    when reenc_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { c_prime = value }
    }
    if bytes.equal(ciphertext, c_prime) then { return Result.ok(value: k_prime) }
    return Result.ok(value: k_bar)
}

// ------------------------------------------------------------- public 768 API

function mlkem_ciphertext_size768() -> integer { return 1088 }
function mlkem_encapsulation_key_size768() -> integer { return 1184 }
function mlkem_ciphertext_size1024() -> integer { return 1568 }
function mlkem_encapsulation_key_size1024() -> integer { return 1568 }
function mlkem_seed_size() -> integer { return MLKEM_SEED_SIZE }
function mlkem_shared_key_size() -> integer { return MLKEM_SHARED_KEY_SIZE }

function mlkem_generate_key768() -> Result<MlkemDecapsulationKey768, Error> {
    let random = crypto.random_bytes(64)
    when random is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: seed) => { return mlkem_new_decapsulation_key768(seed) }
    }
    return Result.error(problem: mlkem_error("mlkem: key generation failed"))
}

function mlkem_new_decapsulation_key768(seed: Bytes) -> Result<MlkemDecapsulationKey768, Error> {
    let expanded = mlkem_expand_private(3, seed)
    when expanded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: state) => {
            return Result.ok(value: MlkemDecapsulationKey768(state: state))
        }
    }
    return Result.error(problem: mlkem_error("mlkem: invalid seed"))
}

function mlkem_decapsulation_key768_bytes(key: MlkemDecapsulationKey768) -> Bytes {
    return bytes.copy(key.state.seed)
}

function mlkem_decapsulation_key768_encapsulation_key(key: MlkemDecapsulationKey768) -> MlkemEncapsulationKey768 {
    return MlkemEncapsulationKey768(state: key.state.pub)
}

function mlkem_decapsulation_key768_encapsulator(key: MlkemDecapsulationKey768) -> MlkemEncapsulationKey768 {
    return MlkemEncapsulationKey768(state: key.state.pub)
}

function mlkem_decapsulation_key768_decapsulate(key: MlkemDecapsulationKey768, ciphertext: Bytes) -> Result<Bytes, Error> {
    return mlkem_decaps_state(key.state, 3, ciphertext)
}

function mlkem_new_encapsulation_key768(ek: Bytes) -> Result<MlkemEncapsulationKey768, Error> {
    let parsed = mlkem_parse_public(3, ek)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: state) => { return Result.ok(value: MlkemEncapsulationKey768(state: state)) }
    }
    return Result.error(problem: mlkem_error("mlkem: invalid encapsulation key"))
}

function mlkem_encapsulation_key768_bytes(key: MlkemEncapsulationKey768) -> Bytes {
    return bytes.copy(key.state.ek)
}

function mlkem_encapsulation_key768_encapsulate(key: MlkemEncapsulationKey768) -> Result<(Bytes, Bytes), Error> {
    let random = crypto.random_bytes(32)
    let mutable m = bytes.new()
    when random is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { m = value }
    }
    return mlkem_encaps_state(key.state, 3, m)
}

// ------------------------------------------------------------ public 1024 API

function mlkem_generate_key1024() -> Result<MlkemDecapsulationKey1024, Error> {
    let random = crypto.random_bytes(64)
    when random is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: seed) => { return mlkem_new_decapsulation_key1024(seed) }
    }
    return Result.error(problem: mlkem_error("mlkem: key generation failed"))
}

function mlkem_new_decapsulation_key1024(seed: Bytes) -> Result<MlkemDecapsulationKey1024, Error> {
    let expanded = mlkem_expand_private(4, seed)
    when expanded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: state) => {
            return Result.ok(value: MlkemDecapsulationKey1024(state: state))
        }
    }
    return Result.error(problem: mlkem_error("mlkem: invalid seed"))
}

function mlkem_decapsulation_key1024_bytes(key: MlkemDecapsulationKey1024) -> Bytes {
    return bytes.copy(key.state.seed)
}

function mlkem_decapsulation_key1024_encapsulation_key(key: MlkemDecapsulationKey1024) -> MlkemEncapsulationKey1024 {
    return MlkemEncapsulationKey1024(state: key.state.pub)
}

function mlkem_decapsulation_key1024_encapsulator(key: MlkemDecapsulationKey1024) -> MlkemEncapsulationKey1024 {
    return MlkemEncapsulationKey1024(state: key.state.pub)
}

function mlkem_decapsulation_key1024_decapsulate(key: MlkemDecapsulationKey1024, ciphertext: Bytes) -> Result<Bytes, Error> {
    return mlkem_decaps_state(key.state, 4, ciphertext)
}

function mlkem_new_encapsulation_key1024(ek: Bytes) -> Result<MlkemEncapsulationKey1024, Error> {
    let parsed = mlkem_parse_public(4, ek)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: state) => { return Result.ok(value: MlkemEncapsulationKey1024(state: state)) }
    }
    return Result.error(problem: mlkem_error("mlkem: invalid encapsulation key"))
}

function mlkem_encapsulation_key1024_bytes(key: MlkemEncapsulationKey1024) -> Bytes {
    return bytes.copy(key.state.ek)
}

function mlkem_encapsulation_key1024_encapsulate(key: MlkemEncapsulationKey1024) -> Result<(Bytes, Bytes), Error> {
    let random = crypto.random_bytes(32)
    let mutable m = bytes.new()
    when random is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { m = value }
    }
    return mlkem_encaps_state(key.state, 4, m)
}
