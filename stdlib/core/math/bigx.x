// X standard library: additional math/big compatibility helpers (module bigx)
//
// Implements Go math/big.Int GobEncode/GobDecode, Rand and Scan on top of
// the core bigint arithmetic.

module bigx

import bigint
import bytes
import errors
import random
import strings
import crypto

function bigx_gob_encode(x: BigInt) -> Bytes {
    let out = bytes.new()
    let mutable first = 2
    if bigint.sign(x) < 0 then { first = 3 }
    bytes.append(out, first)
    bytes.append_bytes(out, bigint.bytes(x))
    return out
}

function bigx_gob_decode(data: Bytes) -> Result<BigInt, Error> {
    let total = bytes.length(data)
    if total == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigx.gob_decode: empty input"))
    }
    let header = bytes.at(data, 0) & 255
    if (header >> 1) != 1 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "bigx.gob_decode: unsupported encoding version " + string(header >> 1)))
    }
    let magnitude = bytes.slice(data, 1, total)
    let mutable value = bigint.set_bytes(magnitude)
    if (header & 1) == 1 and not bigint.is_zero(value) then {
        value = bigint.negate(value)
    }
    return Result.ok(value: value)
}

function bigx_rand(n: BigInt, seed: integer = -1) -> BigInt {
    if bigint.sign(n) <= 0 then {
        errors.panic("bigx.rand: bound must be positive")
    }
    let mutable effective_seed = seed
    if effective_seed < 0 then {
        let mutable payload = bytes.new()
        when crypto.random_bytes(8) is {
            Result.ok(value: data) => { payload = data }
            Result.error(problem: e) => { errors.panic("bigx.rand: operating system random source failed") }
        }
        effective_seed = 0
        let mutable index = 0
        while index < 8 {
            effective_seed = (effective_seed << 8) | (bytes.at(payload, index) & 255)
            index += 1
        }
    }
    let mutable state = random.from_seed(effective_seed)
    let bit_count = bigint.bit_length(n)
    let byte_count = (bit_count + 7) / 8
    let top_bits = bit_count % 8
    while true {
        let buf = bytes.new()
        let mutable index = 0
        if top_bits != 0 then {
            bytes.append(buf, random.next_below(state, 1 << top_bits))
            index = 1
        }
        while index < byte_count {
            bytes.append(buf, random.next_below(state, 256))
            index += 1
        }
        let candidate = bigint.set_bytes(buf)
        if bigint.compare(candidate, n) < 0 then {
            return candidate
        }
    }
    return bigint.from_integer(0)
}

function bigx_scan(text: string, base: integer = 0) -> Result<BigInt, Error> {
    let trimmed = strings.trim(text)
    if trimmed.length() == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigx.scan: empty input"))
    }
    let mutable negative = false
    let mutable start = 0
    if trimmed[0] == '-' then {
        negative = true
        start = 1
    } else if trimmed[0] == '+' then {
        start = 1
    }
    if start >= trimmed.length() then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigx.scan: no digits"))
    }
    let rest = trimmed[from start until trimmed.length()]
    let mutable effective_base = base
    let mutable digits = rest
    if base == 0 then {
        if rest.length() >= 2 and rest[0] == '0' then {
            let prefix = rest[1]
            if prefix == 'x' or prefix == 'X' then {
                effective_base = 16
                digits = rest[from 2 until rest.length()]
            } else if prefix == 'b' or prefix == 'B' then {
                effective_base = 2
                digits = rest[from 2 until rest.length()]
            } else if prefix == 'o' or prefix == 'O' then {
                effective_base = 8
                digits = rest[from 2 until rest.length()]
            } else {
                effective_base = 8
                digits = rest[from 1 until rest.length()]
            }
        } else {
            effective_base = 10
        }
    }
    if effective_base < 2 or effective_base > 36 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigx.scan: invalid base " + string(effective_base)))
    }
    if digits.length() == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigx.scan: no digits"))
    }
    // Go digit separators: underscores may appear only between digits, for
    // every base (not just base 0), and are removed before parsing.
    let mutable cleaned = new_string_builder()
    let mutable i = 0
    while i < digits.length() {
        let ch = digits[i]
        if ch == '_' then {
            if i == 0 or i == digits.length() - 1 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "bigx.scan: invalid underscore"))
            }
            if digits[i - 1] == '_' or digits[i + 1] == '_' then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "bigx.scan: invalid underscore"))
            }
        } else {
            cleaned.append_char(ch)
        }
        i += 1
    }
    digits = cleaned.to_string()
    if digits.length() == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bigx.scan: no digits"))
    }
    when bigint.parse_base(digits, effective_base) is {
        Result.ok(value: magnitude) => {
            if negative then { return Result.ok(value: bigint.negate(magnitude)) }
            return Result.ok(value: magnitude)
        }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "bigx.scan: invalid integer: " + e.message))
        }
    }
}
