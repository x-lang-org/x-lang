// X standard library: strict UTF-8 validation and scalar encoding (module utf8)
//
// X strings already hold valid UTF-8 Unicode scalar sequences.  This module is
// for byte data: it validates, counts and decodes UTF-8 scalars and encodes a
// single character value into a string.

module utf8

import bytes
import errors

// Maximum number of bytes in one UTF-8 encoded Unicode scalar.
constant UTF8_MAX_BYTES = 4
// Unicode replacement character U+FFFD, used for malformed input when a
// caller does not supply another replacement string.
constant UTF8_REPLACEMENT_CHARACTER = '\uFFFD'

record Utf8Scalar {
    character: character,
    next_offset: integer,
}

function utf8_is_continuation(byte: integer) -> boolean {
    return byte >= 128 and byte <= 191
}

// Returns the byte offset of the first malformed sequence, or -1 if valid.
function utf8_validation_error_offset(data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable index = 0
    while index < count {
        let first = _runtime_bytes_get(data, index)
        if first < 128 then {
            index += 1
        } else if first >= 194 and first <= 223 then {
            if index + 1 >= count then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 1)) then {
                return index
            }
            index += 2
        } else if first == 224 then {
            if index + 2 >= count then {
                return index
            }
            let second = _runtime_bytes_get(data, index + 1)
            if second < 160 or second > 191 then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 2)) then {
                return index
            }
            index += 3
        } else if (first >= 225 and first <= 236) or (first >= 238 and first <= 239) then {
            if index + 2 >= count then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 1)) then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 2)) then {
                return index
            }
            index += 3
        } else if first == 237 then {
            if index + 2 >= count then {
                return index
            }
            let second = _runtime_bytes_get(data, index + 1)
            if second < 128 or second > 159 then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 2)) then {
                return index
            }
            index += 3
        } else if first == 240 then {
            if index + 3 >= count then {
                return index
            }
            let second = _runtime_bytes_get(data, index + 1)
            if second < 144 or second > 191 then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 2)) then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 3)) then {
                return index
            }
            index += 4
        } else if first >= 241 and first <= 243 then {
            if index + 3 >= count then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 1)) then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 2)) then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 3)) then {
                return index
            }
            index += 4
        } else if first == 244 then {
            if index + 3 >= count then {
                return index
            }
            let second = _runtime_bytes_get(data, index + 1)
            if second < 128 or second > 143 then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 2)) then {
                return index
            }
            if not utf8_is_continuation(_runtime_bytes_get(data, index + 3)) then {
                return index
            }
            index += 4
        } else {
            return index
        }
    }
    return -1
}

function utf8_is_valid(data: Bytes) -> boolean {
    return utf8_validation_error_offset(data) < 0
}

function utf8_validate(data: Bytes) -> Result<unit, Error> {
    let offset = utf8_validation_error_offset(data)
    if offset < 0 then {
        return Result.ok(value: ())
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.invalid_data,
        message: "utf8.validate: invalid UTF-8 at byte {string(offset)}"))
}

function utf8_validate_text(text: string) -> Result<unit, Error> {
    return Result.ok(value: ())
}

function utf8_scalar_count(data: Bytes) -> Result<integer, Error> {
    let offset = utf8_validation_error_offset(data)
    if offset >= 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "utf8.scalar_count: invalid UTF-8 at byte {string(offset)}"))
    }
    let count = _runtime_bytes_length(data)
    let mutable index = 0
    let mutable scalars = 0
    while index < count {
        let first = _runtime_bytes_get(data, index)
        if first < 128 then {
            index += 1
        } else if first < 224 then {
            index += 2
        } else if first < 240 then {
            index += 3
        } else {
            index += 4
        }
        scalars += 1
    }
    return Result.ok(value: scalars)
}

function utf8_decode_scalar(data: Bytes, offset: integer) -> Result<Utf8Scalar, Error> {
    let count = _runtime_bytes_length(data)
    if offset < 0 or offset >= count then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "utf8.decode_scalar: offset {string(offset)} is out of range"))
    }
    let first = _runtime_bytes_get(data, offset)
    let mutable code = 0
    let mutable width = 0
    if first < 128 then {
        code = first
        width = 1
    } else if first >= 194 and first <= 223 then {
        if offset + 1 >= count then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.decode_scalar: truncated sequence at byte {string(offset)}"))
        }
        let second = _runtime_bytes_get(data, offset + 1)
        if not utf8_is_continuation(second) then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.decode_scalar: invalid continuation byte at byte {string(offset + 1)}"))
        }
        code = (first - 192) * 64 + (second - 128)
        width = 2
    } else if first >= 224 and first <= 239 then {
        if offset + 2 >= count then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.decode_scalar: truncated sequence at byte {string(offset)}"))
        }
        let second = _runtime_bytes_get(data, offset + 1)
        let third = _runtime_bytes_get(data, offset + 2)
        let mutable second_ok = utf8_is_continuation(second)
        if first == 224 then {
            second_ok = second >= 160 and second <= 191
        } else if first == 237 then {
            second_ok = second >= 128 and second <= 159
        }
        if not second_ok then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.decode_scalar: invalid second byte at byte {string(offset + 1)}"))
        }
        if not utf8_is_continuation(third) then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.decode_scalar: invalid continuation byte at byte {string(offset + 2)}"))
        }
        code = (first - 224) * 4096 + (second - 128) * 64 + (third - 128)
        width = 3
    } else if first >= 240 and first <= 244 then {
        if offset + 3 >= count then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.decode_scalar: truncated sequence at byte {string(offset)}"))
        }
        let second = _runtime_bytes_get(data, offset + 1)
        let third = _runtime_bytes_get(data, offset + 2)
        let fourth = _runtime_bytes_get(data, offset + 3)
        let mutable second_ok = utf8_is_continuation(second)
        if first == 240 then {
            second_ok = second >= 144 and second <= 191
        } else if first == 244 then {
            second_ok = second >= 128 and second <= 143
        }
        if not second_ok then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.decode_scalar: invalid second byte at byte {string(offset + 1)}"))
        }
        if not utf8_is_continuation(third) then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.decode_scalar: invalid continuation byte at byte {string(offset + 2)}"))
        }
        if not utf8_is_continuation(fourth) then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.decode_scalar: invalid continuation byte at byte {string(offset + 3)}"))
        }
        code = (first - 240) * 262144 + (second - 128) * 4096 + (third - 128) * 64 + (fourth - 128)
        width = 4
    } else {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "utf8.decode_scalar: invalid leading byte at byte {string(offset)}"))
    }
    return Result.ok(value: Utf8Scalar(
        character: code as character,
        next_offset: offset + width))
}

function utf8_encode_scalar(ch: character) -> string {
    let mutable out = new_string_builder()
    out.append_char(ch)
    return out.to_string()
}

// Returns the Unicode replacement character U+FFFD.
function utf8_replacement_character() -> character {
    return UTF8_REPLACEMENT_CHARACTER
}

// Returns the number of UTF-8 bytes needed to encode ch: 1 for U+0000..U+007F,
// 2 for U+0080..U+07FF, 3 for U+0800..U+FFFF and 4 above U+FFFF.
function utf8_encoded_length(ch: character) -> integer {
    let code = ch as integer
    if code < 128 then { return 1 }
    if code < 2048 then { return 2 }
    if code < 65536 then { return 3 }
    return 4
}

// Reports whether unit is in the UTF-16 surrogate range U+D800..U+DFFF.
function utf8_is_surrogate(unit: integer) -> boolean {
    return unit >= 55296 and unit <= 57343
}

// Reports whether code is a valid Unicode scalar value: an integer in
// 0..0x10FFFF that is not a UTF-16 surrogate code point.
function utf8_is_valid_scalar(code: integer) -> boolean {
    if code < 0 or code > 1114111 then {
        return false
    }
    return not utf8_is_surrogate(code)
}

// Returns the UTF-8 byte length of the scalar string text.
function utf8_byte_length(text: string) -> integer {
    let text_length = text.length()
    let mutable total = 0
    let mutable i = 0
    while i < text_length {
        total += utf8_encoded_length(text[i])
        i += 1
    }
    return total
}

// Encodes ch as UTF-8 into a newly allocated Bytes value of length 1..4.
function utf8_encode_scalar_to_bytes(ch: character) -> Bytes {
    return bytes.from_string(utf8_encode_scalar(ch))
}

// Appends the UTF-8 encoding of ch to the mutable Bytes buffer data.
function utf8_append_scalar(data: Bytes, ch: character) -> unit {
    bytes.append_string(data, utf8_encode_scalar(ch))
    return
}

// Decodes all of data as strict UTF-8 and returns the sequence of Unicode
// scalars.  Invalid or truncated input returns ErrorKind.invalid_data.
function utf8_decode_all(data: Bytes) -> Result<[character], Error> {
    let count = _runtime_bytes_length(data)
    let mutable out: [character] = []
    let mutable index = 0
    while index < count {
        let decoded = utf8_decode_scalar(data, index)
        when decoded is {
            Result.ok(value: scalar) => {
                out.push(scalar.character)
                index = scalar.next_offset
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: out)
}

// Decodes data as UTF-8, replacing each maximal run of invalid bytes with
// replacement and keeping valid sequences unchanged.  The result is always
// a valid X string.  An empty replacement removes invalid runs.
function utf8_to_valid_string(data: Bytes, replacement: string = "\uFFFD") -> string {
    let count = _runtime_bytes_length(data)
    let mutable out = new_string_builder()
    let mutable offset = 0
    let mutable in_invalid = false
    while offset < count {
        let first = _runtime_bytes_get(data, offset)
        if first < 128 then {
            out.append_char(first as character)
            in_invalid = false
            offset += 1
        } else {
            let decoded = utf8_decode_scalar(data, offset)
            when decoded is {
                Result.ok(value: scalar) => {
                    out.append_char(scalar.character)
                    in_invalid = false
                    offset = scalar.next_offset
                }
                Result.error(problem: _) => {
                    if not in_invalid then {
                        out.append(replacement)
                        in_invalid = true
                    }
                    offset += 1
                }
            }
        }
    }
    return out.to_string()
}

// Returns the number of UTF-16 code units needed to encode text.  Scalars
// above U+FFFF need a surrogate pair (two units); all others need one.
function utf8_utf16_length(text: string) -> integer {
    let text_length = text.length()
    let mutable total = 0
    let mutable i = 0
    while i < text_length {
        if (text[i] as integer) >= 65536 then {
            total += 2
        } else {
            total += 1
        }
        i += 1
    }
    return total
}

// Encodes text as UTF-16 code units in 0..65535, returning a list of
// integers.  Scalars above U+FFFF are written as a high surrogate followed
// by a low surrogate.
function utf8_to_utf16(text: string) -> [integer] {
    let text_length = text.length()
    let mutable units: [integer] = []
    let mutable i = 0
    while i < text_length {
        let code = text[i] as integer
        if code <= 65535 then {
            units.push(code)
        } else {
            let adjusted = code - 65536
            units.push(55296 + (adjusted >> 10))
            units.push(56320 + (adjusted & 1023))
        }
        i += 1
    }
    return units
}

// Decodes UTF-16 code units (integers in 0..65535) into a scalar string.
// Returns ErrorKind.invalid_data for values outside 0..65535, unpaired high
// surrogates, and low surrogates without a preceding high surrogate.
function utf8_from_utf16(units: [integer]) -> Result<string, Error> {
    let count = units.length()
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < count {
        let unit = units[i]
        if unit < 0 or unit > 65535 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "utf8.from_utf16: code unit is outside 0..65535 at index {string(i)}"))
        }
        if unit >= 55296 and unit <= 57343 then {
            if unit >= 56320 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_data,
                    message: "utf8.from_utf16: unexpected low surrogate at index {string(i)}"))
            }
            if i + 1 >= count then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_data,
                    message: "utf8.from_utf16: unpaired high surrogate at index {string(i)}"))
            }
            let next = units[i + 1]
            if next < 56320 or next > 57343 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_data,
                    message: "utf8.from_utf16: invalid low surrogate at index {string(i + 1)}"))
            }
            let code = 65536 + ((unit - 55296) << 10) + (next - 56320)
            out.append_char(code as character)
            i += 2
        } else {
            out.append_char(unit as character)
            i += 1
        }
    }
    return Result.ok(value: out.to_string())
}

// Returns the number of UTF-16 code units needed to encode ch (1 or 2).
function utf8_scalar_utf16_length(ch: character) -> integer {
    if (ch as integer) >= 65536 then {
        return 2
    }
    return 1
}

// Reports whether unit is a UTF-16 high surrogate (0xD800..0xDBFF).
function utf8_utf16_is_high_surrogate(unit: integer) -> boolean {
    return unit >= 55296 and unit <= 56319
}

// Reports whether unit is a UTF-16 low surrogate (0xDC00..0xDFFF).
function utf8_utf16_is_low_surrogate(unit: integer) -> boolean {
    return unit >= 56320 and unit <= 57343
}

// Decodes one UTF-16 surrogate pair into a Unicode scalar value.
function utf8_utf16_decode_pair(high: integer, low: integer) -> Result<character, Error> {
    if not utf8_utf16_is_high_surrogate(high) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "utf8.utf16_decode_pair: first unit is not a high surrogate"))
    }
    if not utf8_utf16_is_low_surrogate(low) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "utf8.utf16_decode_pair: second unit is not a low surrogate"))
    }
    let code = 65536 + ((high - 55296) << 10) + (low - 56320)
    return Result.ok(value: code as character)
}

// Encodes a Unicode scalar as one or two UTF-16 code units.
function utf8_utf16_encode_scalar(ch: character) -> [integer] {
    let code = ch as integer
    let mutable units: [integer] = []
    if code <= 65535 then {
        units.push(code)
    } else {
        let adjusted = code - 65536
        units.push(55296 + (adjusted >> 10))
        units.push(56320 + (adjusted & 1023))
    }
    return units
}

// Appends the UTF-16 encoding of ch to units.
function utf8_utf16_append(mutable units: [integer], ch: character) -> unit {
    let encoded = utf8_utf16_encode_scalar(ch)
    let mutable i = 0
    while i < encoded.length() {
        units.push(encoded[i])
        i += 1
    }
    return
}

// Encodes a scalar string as little-endian UTF-16 bytes.
function utf8_utf16_le_encode(text: string) -> Bytes {
    let units = utf8_to_utf16(text)
    let out = bytes.new()
    let mutable i = 0
    while i < units.length() {
        let unit = units[i]
        bytes.append(out, unit & 255)
        bytes.append(out, (unit >> 8) & 255)
        i += 1
    }
    return out
}

// Decodes little-endian UTF-16 bytes into a scalar string, rejecting odd
// lengths and unpaired surrogates.
function utf8_utf16_le_decode(data: Bytes) -> Result<string, Error> {
    let count = bytes.length(data)
    if count % 2 != 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "utf8.utf16_le_decode: odd byte length"))
    }
    let mutable units: [integer] = []
    let mutable i = 0
    while i < count {
        let low = _runtime_bytes_get(data, i)
        let high = _runtime_bytes_get(data, i + 1)
        units.push(low | (high << 8))
        i += 2
    }
    return utf8_from_utf16(units)
}

// Replaces invalid UTF-8 sequences and returns validated bytes.
function utf8_to_valid_bytes(data: Bytes, replacement: string = "\uFFFD") -> Bytes {
    let text = utf8_to_valid_string(data, replacement)
    return bytes.from_string(text)
}

// Reports whether a 16-bit code unit is a UTF-16 surrogate (U+D800..U+DFFF).
function utf8_is_utf16_surrogate(unit: integer) -> boolean {
    if unit >= 0xD800 and unit <= 0xDFFF then {
        return true
    }
    return false
}
