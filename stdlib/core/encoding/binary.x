// X standard library: binary encoding of integers, IEEE floats and varints
// (module binary)
//
// All encoders and decoders are explicit about byte order and width.  Unsigned
// 64-bit values are represented as signed integer bit patterns (the same
// convention as hash), because X integers are 64-bit signed values.  Decoding
// short input or out-of-width values reports an error instead of truncating.

module binary

import bytes
import errors
import limits
import math

choice ByteOrder {
    little,
    big,
}

record VarintResult {
    value: integer,
    next_offset: integer,
}

constant BINARY_MAX_VARINT_LEN_16 = 3
constant BINARY_MAX_VARINT_LEN_32 = 5
constant BINARY_MAX_VARINT_LEN_64 = 10

function binary_is_big(order: ByteOrder) -> boolean {
    when order is {
        ByteOrder.little => { return false }
        ByteOrder.big => { return true }
    }
}

function binary_put_bytes(out: Bytes, value: integer, width: integer, big_endian: boolean) {
    if big_endian then {
        let mutable index = width - 1
        while index >= 0 {
            bytes.append(out, (value >> (index * 8)) & 255)
            index -= 1
        }
    } else {
        let mutable index = 0
        while index < width {
            bytes.append(out, (value >> (index * 8)) & 255)
            index += 1
        }
    }
}

function binary_read_unsigned(data: Bytes, offset: integer, width: integer, big_endian: boolean) -> integer {
    let mutable value = 0
    if big_endian then {
        let mutable index = 0
        while index < width {
            value = (value << 8) | (_runtime_bytes_get(data, offset + index) & 255)
            index += 1
        }
    } else {
        let mutable index = width - 1
        while index >= 0 {
            value = (value << 8) | (_runtime_bytes_get(data, offset + index) & 255)
            index -= 1
        }
    }
    return value
}

function binary_range_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.out_of_range, message: message)
}

function binary_encode_u16(value: integer, order: ByteOrder = ByteOrder.little) -> Result<Bytes, Error> {
    if value < 0 or value > 65535 then {
        return Result.error(problem: binary_range_error("binary.encode_u16: value does not fit in 16 bits"))
    }
    let out = bytes.new(2)
    binary_put_bytes(out, value, 2, binary_is_big(order))
    return Result.ok(value: out)
}

function binary_encode_u32(value: integer, order: ByteOrder = ByteOrder.little) -> Result<Bytes, Error> {
    if value < 0 or value > 4294967295 then {
        return Result.error(problem: binary_range_error("binary.encode_u32: value does not fit in 32 bits"))
    }
    let out = bytes.new(4)
    binary_put_bytes(out, value, 4, binary_is_big(order))
    return Result.ok(value: out)
}

function binary_encode_u64(value: integer, order: ByteOrder = ByteOrder.little) -> Bytes {
    let out = bytes.new(8)
    binary_put_bytes(out, value, 8, binary_is_big(order))
    return out
}

function binary_encode_i8(value: integer, order: ByteOrder = ByteOrder.little) -> Result<Bytes, Error> {
    if value < -128 or value > 127 then {
        return Result.error(problem: binary_range_error("binary.encode_i8: value does not fit in 8 bits"))
    }
    let out = bytes.new(1)
    binary_put_bytes(out, value, 1, binary_is_big(order))
    return Result.ok(value: out)
}

function binary_encode_i16(value: integer, order: ByteOrder = ByteOrder.little) -> Result<Bytes, Error> {
    if value < -32768 or value > 32767 then {
        return Result.error(problem: binary_range_error("binary.encode_i16: value does not fit in 16 bits"))
    }
    let out = bytes.new(2)
    binary_put_bytes(out, value, 2, binary_is_big(order))
    return Result.ok(value: out)
}

function binary_encode_i32(value: integer, order: ByteOrder = ByteOrder.little) -> Result<Bytes, Error> {
    if value < -2147483648 or value > 2147483647 then {
        return Result.error(problem: binary_range_error("binary.encode_i32: value does not fit in 32 bits"))
    }
    let out = bytes.new(4)
    binary_put_bytes(out, value, 4, binary_is_big(order))
    return Result.ok(value: out)
}

function binary_encode_i64(value: integer, order: ByteOrder = ByteOrder.little) -> Bytes {
    let out = bytes.new(8)
    binary_put_bytes(out, value, 8, binary_is_big(order))
    return out
}

function binary_encode_f32(value: float, order: ByteOrder = ByteOrder.little) -> Bytes {
    let bits = math_f32_bits_from_float(value) as integer
    let out = bytes.new(4)
    binary_put_bytes(out, bits, 4, binary_is_big(order))
    return out
}

function binary_encode_f64(value: float, order: ByteOrder = ByteOrder.little) -> Bytes {
    let bits = math_to_bits(value)
    let out = bytes.new(8)
    binary_put_bytes(out, bits, 8, binary_is_big(order))
    return out
}

function binary_bounds_ok(data: Bytes, offset: integer, width: integer) -> boolean {
    if offset < 0 then {
        return false
    }
    return offset + width <= bytes.length(data)
}

function binary_decode_u16(data: Bytes, offset: integer, order: ByteOrder = ByteOrder.little) -> Result<integer, Error> {
    if not binary_bounds_ok(data, offset, 2) then {
        return Result.error(problem: binary_range_error("binary.decode_u16: need 2 bytes at offset"))
    }
    return Result.ok(value: binary_read_unsigned(data, offset, 2, binary_is_big(order)))
}

function binary_decode_u32(data: Bytes, offset: integer, order: ByteOrder = ByteOrder.little) -> Result<integer, Error> {
    if not binary_bounds_ok(data, offset, 4) then {
        return Result.error(problem: binary_range_error("binary.decode_u32: need 4 bytes at offset"))
    }
    return Result.ok(value: binary_read_unsigned(data, offset, 4, binary_is_big(order)))
}

function binary_decode_u64(data: Bytes, offset: integer, order: ByteOrder = ByteOrder.little) -> Result<integer, Error> {
    if not binary_bounds_ok(data, offset, 8) then {
        return Result.error(problem: binary_range_error("binary.decode_u64: need 8 bytes at offset"))
    }
    return Result.ok(value: binary_read_unsigned(data, offset, 8, binary_is_big(order)))
}

function binary_decode_i8(data: Bytes, offset: integer, order: ByteOrder = ByteOrder.little) -> Result<integer, Error> {
    if not binary_bounds_ok(data, offset, 1) then {
        return Result.error(problem: binary_range_error("binary.decode_i8: need 1 byte at offset"))
    }
    let raw = binary_read_unsigned(data, offset, 1, binary_is_big(order))
    if raw >= 128 then {
        return Result.ok(value: raw - 256)
    }
    return Result.ok(value: raw)
}

function binary_decode_i16(data: Bytes, offset: integer, order: ByteOrder = ByteOrder.little) -> Result<integer, Error> {
    if not binary_bounds_ok(data, offset, 2) then {
        return Result.error(problem: binary_range_error("binary.decode_i16: need 2 bytes at offset"))
    }
    let raw = binary_read_unsigned(data, offset, 2, binary_is_big(order))
    if raw >= 32768 then {
        return Result.ok(value: raw - 65536)
    }
    return Result.ok(value: raw)
}

function binary_decode_i32(data: Bytes, offset: integer, order: ByteOrder = ByteOrder.little) -> Result<integer, Error> {
    if not binary_bounds_ok(data, offset, 4) then {
        return Result.error(problem: binary_range_error("binary.decode_i32: need 4 bytes at offset"))
    }
    let raw = binary_read_unsigned(data, offset, 4, binary_is_big(order))
    if raw >= 2147483648 then {
        return Result.ok(value: raw - 4294967296)
    }
    return Result.ok(value: raw)
}

function binary_decode_i64(data: Bytes, offset: integer, order: ByteOrder = ByteOrder.little) -> Result<integer, Error> {
    if not binary_bounds_ok(data, offset, 8) then {
        return Result.error(problem: binary_range_error("binary.decode_i64: need 8 bytes at offset"))
    }
    return Result.ok(value: binary_read_unsigned(data, offset, 8, binary_is_big(order)))
}

function binary_decode_f32(data: Bytes, offset: integer, order: ByteOrder = ByteOrder.little) -> Result<float, Error> {
    if not binary_bounds_ok(data, offset, 4) then {
        return Result.error(problem: binary_range_error("binary.decode_f32: need 4 bytes at offset"))
    }
    let bits = binary_read_unsigned(data, offset, 4, binary_is_big(order)) & 4294967295
    let value = math_f32_from_bits(bits) as float
    return Result.ok(value: value)
}

function binary_decode_f64(data: Bytes, offset: integer, order: ByteOrder = ByteOrder.little) -> Result<float, Error> {
    if not binary_bounds_ok(data, offset, 8) then {
        return Result.error(problem: binary_range_error("binary.decode_f64: need 8 bytes at offset"))
    }
    let bits = binary_read_unsigned(data, offset, 8, binary_is_big(order))
    let value = math_from_bits(bits) as float
    return Result.ok(value: value)
}

function binary_shift_right_logical(value: integer, bits: integer) -> integer {
    if bits <= 0 then {
        return value
    }
    return (value >> bits) & (limits.INTEGER_MAX >> (bits - 1))
}

// Unsigned LEB128 of the 64-bit two's-complement bit pattern of value.
function binary_encode_varint(value: integer) -> Bytes {
    let out = bytes.new(10)
    let mutable current = value
    let mutable more = true
    while more {
        let low = current & 127
        let next = binary_shift_right_logical(current, 7)
        if next != 0 then {
            bytes.append(out, low | 128)
            current = next
        } else {
            bytes.append(out, low)
            more = false
        }
    }
    return out
}

function binary_decode_varint(data: Bytes, offset: integer = 0) -> Result<VarintResult, Error> {
    let count = bytes.length(data)
    if offset < 0 then {
        return Result.error(problem: binary_range_error("binary.decode_varint: offset must not be negative"))
    }
    let mutable position = offset
    let mutable shift = 0
    let mutable value = 0
    let mutable done = false
    while not done {
        if position >= count then {
            return Result.error(problem: binary_range_error("binary.decode_varint: unexpected end of input"))
        }
        let byte = _runtime_bytes_get(data, position)
        position += 1
        if shift == 63 then {
            if (byte & 254) != 0 then {
                return Result.error(problem: binary_range_error("binary.decode_varint: value exceeds 64 bits"))
            }
            value = value | (byte << 63)
            done = true
        } else {
            value = value | ((byte & 127) << shift)
            if (byte & 128) == 0 then {
                done = true
            } else {
                shift += 7
            }
        }
    }
    return Result.ok(value: VarintResult(value: value, next_offset: position))
}
