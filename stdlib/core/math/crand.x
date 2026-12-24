// X standard library: cryptographically secure random utilities (module crand)
//
// Implements crypto/rand.Int, Prime, Reader and Text on top of the runtime
// CSPRNG (_runtime_crypto_random_bytes), using rejection sampling for Int
// and Miller-Rabin for Prime.

module crand

import bigint
import bytes
import errors

record CrandReader {
    marker: integer,
}

function crand_reader() -> CrandReader {
    return CrandReader(marker: 1)
}

function crand_reader_read(reader: CrandReader, count: integer) -> Result<Bytes, Error> {
    return crand_bytes(count)
}

function crand_bytes(count: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_crypto_random_bytes(count)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function crand_int(max: BigInt) -> Result<BigInt, Error> {
    if bigint_sign(max) <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "crypto/rand: argument to Int is <= 0"))
    }
    let upper = bigint_sub(max, bigint_from_integer(1))
    let bits = bigint_bit_length(upper)
    if bits == 0 then {
        return Result.ok(value: bigint_from_integer(0))
    }
    let byte_count = (bits + 7) / 8
    let excess = byte_count * 8 - bits
    let mutable keep_going = true
    let mutable result = bigint_from_integer(0)
    while keep_going {
        let random = crand_bytes(byte_count)
        when random is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: raw) => {
                let mutable adjusted = raw
                if excess > 0 then {
                    let mask = (1 << (8 - excess)) - 1
                    adjusted = bytes.copy(raw)
                    _runtime_bytes_set(adjusted, 0, (_runtime_bytes_get(raw, 0) & 255) & mask)
                }
                let value = bigint_set_bytes(adjusted)
                if bigint_compare(value, max) < 0 then {
                    result = value
                    keep_going = false
                }
            }
        }
    }
    return Result.ok(value: result)
}

function crand_small_big(value: integer) -> BigInt {
    return bigint_from_integer(value)
}

function crand_is_probable_prime(value: BigInt, rounds: integer) -> boolean {
    let one = bigint_from_integer(1)
    let two = bigint_from_integer(2)
    if bigint_compare(value, two) < 0 then { return false }
    if bigint_compare(value, two) == 0 then { return true }
    if bigint_is_even(value) then { return false }
    let small_primes: [integer] = [3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43]
    let mutable i = 0
    while i < small_primes.length() {
        let sp = small_primes[i]
        let sb = bigint_from_integer(sp)
        if bigint_compare(value, sb) == 0 then { return true }
        if bigint_is_zero(bigint_mod(value, sb)) then { return false }
        i += 1
    }
    let n_minus_1 = bigint_sub(value, one)
    let mutable d = bigint_copy(n_minus_1)
    let mutable s = 0
    while bigint_is_even(d) {
        d = bigint_shift_right(d, 1)
        s += 1
    }
    i = 0
    while i < rounds {
        let base = crand_small_big(2 + i * 3)
        let base_mod = bigint_mod(base, bigint_sub(value, bigint_from_integer(3)))
        let x = bigint_pow_mod(bigint_add(base_mod, two), d, value)
        let mutable skip = false
        if bigint_compare(x, one) != 0 and bigint_compare(x, n_minus_1) != 0 then {
            let mutable j = 1
            let mutable composite = true
            let mutable xx = x
            while j < s {
                xx = bigint_pow_mod(xx, two, value)
                if bigint_compare(xx, n_minus_1) == 0 then {
                    composite = false
                    j = s
                }
                j += 1
            }
            if composite then { return false }
        }
        i += 1
    }
    return true
}

function crand_prime(bits: integer) -> Result<BigInt, Error> {
    if bits < 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "crypto/rand: prime size must be at least 2-bit"))
    }
    if bits == 2 then {
        return Result.ok(value: bigint_from_integer(2))
    }
    let byte_count = (bits + 7) / 8
    let excess = byte_count * 8 - bits
    let mutable keep_going = true
    let mutable found = bigint_from_integer(0)
    while keep_going {
        let random = crand_bytes(byte_count)
        when random is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: raw) => {
                let candidate_bytes = bytes.copy(raw)
                let mutable first = _runtime_bytes_get(candidate_bytes, 0) & 255
                if excess > 0 then {
                    first = first & ((1 << (8 - excess)) - 1)
                }
                // Set the top two bits so the product of two primes has exactly 2*bits bits.
                let valid_first_bits = 8 - excess
                if valid_first_bits >= 2 then {
                    first = first | (1 << (valid_first_bits - 1)) | (1 << (valid_first_bits - 2))
                } else {
                    // Only the top bit fits in the first byte; the second top bit is
                    // the high bit of the next byte (bits like 9, 17, ...).
                    first = first | 1
                    if byte_count >= 2 then {
                        let mutable second = _runtime_bytes_get(candidate_bytes, 1) & 255
                        second = second | (1 << 7)
                        _runtime_bytes_set(candidate_bytes, 1, second)
                    }
                }
                // The integer is big-endian: make the least significant byte odd.
                let last_index = byte_count - 1
                let mutable last = _runtime_bytes_get(candidate_bytes, last_index) & 255
                last = last | 1
                _runtime_bytes_set(candidate_bytes, last_index, last)
                if byte_count == 1 then {
                    first = first | 1
                }
                _runtime_bytes_set(candidate_bytes, 0, first)
                let candidate = bigint_set_bytes(candidate_bytes)
                if crand_is_probable_prime(candidate, 20) then {
                    found = candidate
                    keep_going = false
                }
            }
        }
    }
    return Result.ok(value: found)
}

function crand_text() -> string {
    let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
    let mutable out = new_string_builder()
    when crand_bytes(26) is {
        Result.ok(value: raw) => {
            let mutable i = 0
            while i < 26 {
                let idx = (_runtime_bytes_get(raw, i) & 255) % 32
                out.append_char(alphabet[idx])
                i += 1
            }
        }
        Result.error(problem: e) => { _runtime_fail("crypto/rand: Text failed") }
    }
    return out.to_string()
}
