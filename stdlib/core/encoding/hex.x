// X standard library: hexadecimal encoding and strict decoding (module hex)

module hex

import bytes
import errors

function hex_digit_code(value: integer, uppercase: boolean) -> integer {
    if value < 10 then {
        return 48 + value
    }
    if uppercase then {
        return 65 + value - 10
    }
    return 97 + value - 10
}

function hex_digit_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then {
        return code - 48
    }
    if code >= 65 and code <= 70 then {
        return code - 65 + 10
    }
    if code >= 97 and code <= 102 then {
        return code - 97 + 10
    }
    return -1
}

function hex_encode(data: Bytes, uppercase: boolean = false) -> string {
    let count = _runtime_bytes_length(data)
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < count {
        let value = _runtime_bytes_get(data, index)
        out.append_char(hex_digit_code(value >> 4, uppercase) as character)
        out.append_char(hex_digit_code(value & 15, uppercase) as character)
        index += 1
    }
    return out.to_string()
}

function hex_decode(text: string) -> Result<Bytes, Error> {
    let count = text.length()
    if count % 2 != 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "hex.decode: text must contain an even number of hex digits"))
    }
    let out = bytes.new(count / 2)
    let mutable index = 0
    while index < count {
        let high = hex_digit_value(text[index])
        if high < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "hex.decode: invalid hex digit at index {string(index)}"))
        }
        let low = hex_digit_value(text[index + 1])
        if low < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "hex.decode: invalid hex digit at index {string(index + 1)}"))
        }
        bytes.append(out, high * 16 + low)
        index += 2
    }
    return Result.ok(value: out)
}

// Returns the number of hexadecimal characters used to encode count bytes.
function hex_encoded_length(count: integer) -> integer {
    if count < 0 then {
        _runtime_fail("hex.encoded_length: count must not be negative")
    }
    return count * 2
}

// Returns the number of bytes represented by count hexadecimal digits.
function hex_decoded_length(count: integer) -> integer {
    if count < 0 then {
        _runtime_fail("hex.decoded_length: count must not be negative")
    }
    return count / 2
}

// Appends the lowercase hexadecimal encoding of data to out and returns out.
function hex_append_encode(out: Bytes, data: Bytes) -> Bytes {
    let mutable index = 0
    while index < bytes.length(data) {
        let value = _runtime_bytes_get(data, index)
        bytes.append(out, hex_digit_code(value >> 4, false))
        bytes.append(out, hex_digit_code(value & 15, false))
        index += 1
    }
    return out
}

// Decodes text and appends the bytes to out, returning the extended buffer.
function hex_append_decode(out: Bytes, text: string) -> Result<Bytes, Error> {
    let decoded = hex_decode(text)
    when decoded is {
        Result.ok(value: data) => {
            bytes.append_bytes(out, data)
            return Result.ok(value: out)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}
