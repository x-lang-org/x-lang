// X standard library compatibility layer: Zig Unicode helpers (module ziguniapi)
//
// UTF-16 code-unit sequencing and UTF-8 leading-byte helpers built on X's
// utf8 module.

module ziguniapi

import utf8

function ziguniapi_utf16_is_high_surrogate(unit: integer) -> boolean {
    return unit >= 55296 and unit <= 56319
}

function ziguniapi_utf16_is_low_surrogate(unit: integer) -> boolean {
    return unit >= 56320 and unit <= 57343
}

function ziguniapi_utf16_is_surrogate(unit: integer) -> boolean {
    return unit >= 55296 and unit <= 57343
}

function ziguniapi_utf16_codepoint_sequence_length(unit: integer) -> integer {
    if ziguniapi_utf16_is_high_surrogate(unit) then { return 2 }
    return 1
}

function ziguniapi_utf16_decode_surrogate_pair(high: integer, low: integer) -> Result<character, Error> {
    return utf8_utf16_decode_pair(high, low)
}

function ziguniapi_utf8_byte_sequence_length(byte: integer) -> integer {
    let b = byte & 255
    if b < 128 then { return 1 }
    if (b & 224) == 192 then { return 2 }
    if (b & 240) == 224 then { return 3 }
    if (b & 248) == 240 then { return 4 }
    return 1
}

function ziguniapi_utf8_codepoint_sequence_length(ch: character) -> integer {
    return utf8_encoded_length(ch)
}

function ziguniapi_utf8_valid_codepoint(code: integer) -> boolean {
    return utf8_is_valid_scalar(code)
}

function ziguniapi_calc_utf16_le_len(text: string) -> integer {
    return utf8_utf16_length(text)
}

function ziguniapi_utf8_decode(data: Bytes, offset: integer = 0) -> Result<Utf8Scalar, Error> {
    return utf8_decode_scalar(data, offset)
}

function ziguniapi_utf8_count_codepoints(data: Bytes) -> Result<integer, Error> {
    return utf8_scalar_count(data)
}

function ziguniapi_utf8_validate_slice(data: Bytes) -> boolean {
    return utf8_is_valid(data)
}

function ziguniapi_utf8_encode(ch: character) -> string {
    return utf8_encode_scalar(ch)
}

function ziguniapi_utf16_le_to_utf8(data: Bytes) -> Result<string, Error> {
    return utf8_utf16_le_decode(data)
}

function ziguniapi_utf8_to_utf16_le(text: string) -> Bytes {
    return utf8_utf16_le_encode(text)
}
