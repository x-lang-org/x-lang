// X standard library: SHAKE128/256 and cSHAKE128/256 extendable-output
// functions (FIPS 202, NIST SP 800-185) (module sha3)
//
// Builds on the Keccak-f[1600] permutation from the crypto module and uses the
// SHAKE domain separation byte 0x1F (0x04 for cSHAKE with customization).

module sha3

import bytes
import crypto
import errors

constant SHA3_SHAKE128_RATE = 168
constant SHA3_SHAKE256_RATE = 136

function sha3_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function sha3_absorb(data: Bytes, rate: integer, domain: integer) -> [integer] {
    let mutable state: [integer] = []
    let mutable i = 0
    while i < 25 {
        state.push(0)
        i += 1
    }
    let count = bytes.length(data)
    let lanes = rate / 8
    let mutable offset = 0
    while offset + rate <= count {
        let mutable lane = 0
        while lane < lanes {
            state[lane] = state[lane] ^ crypto.read_u64_le(data, offset + lane * 8)
            lane += 1
        }
        crypto.keccak_permute(state)
        offset += rate
    }
    let block = bytes.new(rate)
    let remaining = count - offset
    let mutable position = 0
    while position < remaining {
        bytes.append(block, _runtime_bytes_get(data, offset + position) & 255)
        position += 1
    }
    while position < rate {
        bytes.append(block, 0)
        position += 1
    }
    bytes.set(block, remaining, domain)
    bytes.set(block, rate - 1, (_runtime_bytes_get(block, rate - 1) & 255) ^ 128)
    let mutable lane = 0
    while lane < lanes {
        state[lane] = state[lane] ^ crypto.read_u64_le(block, lane * 8)
        lane += 1
    }
    crypto.keccak_permute(state)
    return state
}

function sha3_squeeze(mutable state: [integer], rate: integer, output_length: integer) -> Bytes {
    let out = bytes.new(output_length)
    let lanes = rate / 8
    let mutable produced = 0
    while produced < output_length {
        let mutable i = 0
        while i < lanes {
            let word = state[i]
            let mutable b = 0
            while b < 8 and produced + i * 8 + b < output_length {
                let shift = b * 8
                let byte_value = crypto.shift_right_logical64(word, shift) & 255
                bytes.append(out, byte_value)
                b += 1
            }
            i += 1
        }
        produced = produced + rate
        if produced < output_length then {
            crypto.keccak_permute(state)
        }
    }
    return out
}

function sha3_left_encode(value: integer) -> Bytes {
    let out = bytes.new()
    if value == 0 then {
        bytes.append(out, 1)
        bytes.append(out, 0)
        return out
    }
    let mutable reversed: [integer] = []
    let mutable v = value
    while v > 0 {
        reversed.push(v & 255)
        v = v >> 8
    }
    bytes.append(out, reversed.length())
    let mutable i = reversed.length() - 1
    while i >= 0 {
        bytes.append(out, reversed[i])
        i -= 1
    }
    return out
}

function sha3_right_encode(value: integer) -> Bytes {
    let out = bytes.new()
    if value == 0 then {
        bytes.append(out, 0)
        bytes.append(out, 1)
        return out
    }
    let mutable reversed: [integer] = []
    let mutable v = value
    while v > 0 {
        reversed.push(v & 255)
        v = v >> 8
    }
    let mutable i = reversed.length() - 1
    while i >= 0 {
        bytes.append(out, reversed[i])
        i -= 1
    }
    bytes.append(out, reversed.length())
    return out
}

function sha3_encode_string(data: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, sha3_left_encode(bytes.length(data) * 8))
    bytes.append_bytes(out, data)
    return out
}

function sha3_bytepad(input: Bytes, width: integer) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, sha3_left_encode(width))
    bytes.append_bytes(out, input)
    while bytes.length(out) % width != 0 {
        bytes.append(out, 0)
    }
    return out
}

function sha3_shake128(data: Bytes, output_length: integer) -> Result<Bytes, Error> {
    if output_length < 0 then {
        return Result.error(problem: sha3_error("sha3: output length must not be negative"))
    }
    let mutable state = sha3_absorb(data, 168, 31)
    return Result.ok(value: sha3_squeeze(state, 168, output_length))
}

function sha3_shake256(data: Bytes, output_length: integer) -> Result<Bytes, Error> {
    if output_length < 0 then {
        return Result.error(problem: sha3_error("sha3: output length must not be negative"))
    }
    let mutable state = sha3_absorb(data, 136, 31)
    return Result.ok(value: sha3_squeeze(state, 136, output_length))
}

function sha3_cshake_with_rate(data: Bytes, output_length: integer, n: Bytes, s: Bytes, rate: integer) -> Result<Bytes, Error> {
    if output_length < 0 then {
        return Result.error(problem: sha3_error("sha3: output length must not be negative"))
    }
    if bytes.length(n) == 0 and bytes.length(s) == 0 then {
        let mutable state = sha3_absorb(data, rate, 31)
        return Result.ok(value: sha3_squeeze(state, rate, output_length))
    }
    let encoded = bytes.new()
    bytes.append_bytes(encoded, sha3_encode_string(n))
    bytes.append_bytes(encoded, sha3_encode_string(s))
    let prefixed = bytes.new()
    bytes.append_bytes(prefixed, sha3_bytepad(encoded, rate))
    bytes.append_bytes(prefixed, data)
    let mutable state = sha3_absorb(prefixed, rate, 4)
    return Result.ok(value: sha3_squeeze(state, rate, output_length))
}

function sha3_cshake128(data: Bytes, output_length: integer, n: Bytes, s: Bytes) -> Result<Bytes, Error> {
    return sha3_cshake_with_rate(data, output_length, n, s, 168)
}

function sha3_cshake256(data: Bytes, output_length: integer, n: Bytes, s: Bytes) -> Result<Bytes, Error> {
    return sha3_cshake_with_rate(data, output_length, n, s, 136)
}


// ------------------------------------------------------------- streaming hash types

record Sha3Hash {
    kind: integer,
    rate: integer,
    output_size: integer,
    data: Bytes,
}

record ShakeHash {
    kind: integer,
    rate: integer,
    data: Bytes,
    read_offset: integer,
}

function sha3_hash_init_if_needed(mutable h: Sha3Hash) {
    if h.output_size == 0 then {
        h.kind = 256
        h.rate = 136
        h.output_size = 32
        h.data = bytes.new()
    }
}

function sha3_hash_write(mutable h: Sha3Hash, data: Bytes) -> Result<integer, Error> {
    sha3_hash_init_if_needed(h)
    bytes.append_bytes(h.data, data)
    return Result.ok(value: bytes.length(data))
}

function sha3_hash_kind_rate(kind: integer) -> integer {
    if kind == 224 then { return 144 }
    if kind == 256 then { return 136 }
    if kind == 384 then { return 104 }
    if kind == 512 then { return 72 }
    return 0
}

function sha3_hash_kind_size(kind: integer) -> integer {
    if kind == 224 then { return 28 }
    if kind == 256 then { return 32 }
    if kind == 384 then { return 48 }
    if kind == 512 then { return 64 }
    return 0
}

function sha3_hash_sum(mutable h: Sha3Hash, prefix: Bytes) -> Bytes {
    sha3_hash_init_if_needed(h)
    let mutable state = sha3_absorb(h.data, h.rate, 6)
    let digest = sha3_squeeze(state, h.rate, h.output_size)
    let out = bytes.new()
    bytes.append_bytes(out, prefix)
    bytes.append_bytes(out, digest)
    return out
}

function sha3_hash_reset(mutable h: Sha3Hash) {
    sha3_hash_init_if_needed(h)
    h.data = bytes.new()
}

function sha3_hash_size(mutable h: Sha3Hash) -> integer {
    sha3_hash_init_if_needed(h)
    return h.output_size
}

function sha3_hash_block_size(mutable h: Sha3Hash) -> integer {
    sha3_hash_init_if_needed(h)
    return h.rate
}

function sha3_hash_clone(h: Sha3Hash) -> Sha3Hash {
    let mutable copy_h = h
    sha3_hash_init_if_needed(copy_h)
    return Sha3Hash(kind: copy_h.kind, rate: copy_h.rate, output_size: copy_h.output_size, data: bytes.copy(copy_h.data))
}

function sha3_marshal_state(kind: integer, data: Bytes, read_offset: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, (kind >> 8) & 255)
    bytes.append(out, kind & 255)
    let n = bytes.length(data)
    bytes.append(out, (n >> 24) & 255)
    bytes.append(out, (n >> 16) & 255)
    bytes.append(out, (n >> 8) & 255)
    bytes.append(out, n & 255)
    bytes.append(out, read_offset & 255)
    bytes.append_bytes(out, data)
    return out
}

function sha3_hash_marshal_binary(mutable h: Sha3Hash) -> Result<Bytes, Error> {
    sha3_hash_init_if_needed(h)
    return Result.ok(value: sha3_marshal_state(h.kind, h.data, 0))
}

function sha3_hash_append_binary(mutable h: Sha3Hash, prefix: Bytes) -> Result<Bytes, Error> {
    let encoded = sha3_hash_marshal_binary(h)
    when encoded is {
        Result.ok(value: raw) => {
            let out = bytes.new()
            bytes.append_bytes(out, prefix)
            bytes.append_bytes(out, raw)
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: sha3_error("sha3: marshal failed"))
}

function sha3_hash_unmarshal_binary(mutable h: Sha3Hash, data: Bytes) -> Result<unit, Error> {
    if bytes.length(data) < 7 then {
        return Result.error(problem: sha3_error("sha3: invalid marshaled state"))
    }
    if (_runtime_bytes_get(data, 6) & 255) != 0 then {
        return Result.error(problem: sha3_error("sha3: invalid marshaled state"))
    }
    let kind = ((_runtime_bytes_get(data, 0) & 255) << 8) | (_runtime_bytes_get(data, 1) & 255)
    let rate = sha3_hash_kind_rate(kind)
    let size = sha3_hash_kind_size(kind)
    if rate == 0 then {
        return Result.error(problem: sha3_error("sha3: invalid marshaled state"))
    }
    let n = ((_runtime_bytes_get(data, 2) & 255) << 24) | ((_runtime_bytes_get(data, 3) & 255) << 16) | ((_runtime_bytes_get(data, 4) & 255) << 8) | (_runtime_bytes_get(data, 5) & 255)
    if n + 7 != bytes.length(data) then {
        return Result.error(problem: sha3_error("sha3: invalid marshaled state"))
    }
    h.kind = kind
    h.rate = rate
    h.output_size = size
    h.data = bytes.slice(data, 7, bytes.length(data))
    return Result.ok(value: ())
}

function sha3_shake_init_if_needed(mutable h: ShakeHash) {
    if h.rate == 0 then {
        h.kind = 256
        h.rate = 136
        h.data = bytes.new()
        h.read_offset = 0
    }
}

function sha3_shake_write(mutable h: ShakeHash, data: Bytes) -> Result<integer, Error> {
    sha3_shake_init_if_needed(h)
    if h.read_offset > 0 then {
        return Result.error(problem: sha3_error("sha3: write after read"))
    }
    bytes.append_bytes(h.data, data)
    return Result.ok(value: bytes.length(data))
}

function sha3_shake_read(mutable h: ShakeHash, count: integer) -> Result<Bytes, Error> {
    sha3_shake_init_if_needed(h)
    if count < 0 then {
        return Result.error(problem: sha3_error("sha3: negative read length"))
    }
    let total = h.read_offset + count
    let mutable state = sha3_absorb(h.data, h.rate, 31)
    let all_output = sha3_squeeze(state, h.rate, total)
    let chunk = bytes.slice(all_output, h.read_offset, total)
    h.read_offset = total
    return Result.ok(value: chunk)
}

function sha3_shake_reset(mutable h: ShakeHash) {
    sha3_shake_init_if_needed(h)
    h.data = bytes.new()
    h.read_offset = 0
}

function sha3_shake_block_size(mutable h: ShakeHash) -> integer {
    sha3_shake_init_if_needed(h)
    return h.rate
}

function sha3_shake_marshal_binary(mutable h: ShakeHash) -> Result<Bytes, Error> {
    sha3_shake_init_if_needed(h)
    if h.read_offset > 255 then {
        return Result.error(problem: sha3_error("sha3: read offset out of range"))
    }
    return Result.ok(value: sha3_marshal_state(h.kind, h.data, h.read_offset))
}

function sha3_shake_append_binary(mutable h: ShakeHash, prefix: Bytes) -> Result<Bytes, Error> {
    let encoded = sha3_shake_marshal_binary(h)
    when encoded is {
        Result.ok(value: raw) => {
            let out = bytes.new()
            bytes.append_bytes(out, prefix)
            bytes.append_bytes(out, raw)
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: sha3_error("sha3: marshal failed"))
}

function sha3_shake_unmarshal_binary(mutable h: ShakeHash, data: Bytes) -> Result<unit, Error> {
    if bytes.length(data) < 7 then {
        return Result.error(problem: sha3_error("sha3: invalid marshaled state"))
    }
    let kind = ((_runtime_bytes_get(data, 0) & 255) << 8) | (_runtime_bytes_get(data, 1) & 255)
    let mutable rate = 0
    if kind == 128 then { rate = 168 }
    if kind == 256 then { rate = 136 }
    if rate == 0 then {
        return Result.error(problem: sha3_error("sha3: invalid marshaled state"))
    }
    let n = ((_runtime_bytes_get(data, 2) & 255) << 24) | ((_runtime_bytes_get(data, 3) & 255) << 16) | ((_runtime_bytes_get(data, 4) & 255) << 8) | (_runtime_bytes_get(data, 5) & 255)
    if n + 7 != bytes.length(data) then {
        return Result.error(problem: sha3_error("sha3: invalid marshaled state"))
    }
    h.kind = kind
    h.rate = rate
    h.read_offset = _runtime_bytes_get(data, 6) & 255
    h.data = bytes.slice(data, 7, bytes.length(data))
    return Result.ok(value: ())
}

function sha3_new_hash_kind(kind: integer) -> Sha3Hash {
    return Sha3Hash(kind: kind, rate: sha3_hash_kind_rate(kind), output_size: sha3_hash_kind_size(kind), data: bytes.new())
}

function sha3_new_shake_kind(kind: integer) -> ShakeHash {
    let mutable rate = 136
    if kind == 128 then { rate = 168 }
    return ShakeHash(kind: kind, rate: rate, data: bytes.new(), read_offset: 0)
}
