// X standard library: Base64 encoding and strict decoding (module base64)

module base64

import bytes
import errors

choice Base64Alphabet {
    standard,
    url_safe,
}

function base64_is_url_safe(alphabet: Base64Alphabet) -> boolean {
    when alphabet is {
        Base64Alphabet.standard => { return false }
        Base64Alphabet.url_safe => { return true }
    }
}

function base64_encode_value(index: integer, url_safe: boolean) -> character {
    let mutable code = 0
    if index < 26 then {
        code = 65 + index
    } else if index < 52 then {
        code = 97 + index - 26
    } else if index < 62 then {
        code = 48 + index - 52
    } else if index == 62 then {
        if url_safe then {
            code = 45
        } else {
            code = 43
        }
    } else {
        if url_safe then {
            code = 95
        } else {
            code = 47
        }
    }
    return code as character
}

function base64_decode_value(ch: character, url_safe: boolean) -> integer {
    let code = ch as integer
    if code >= 65 and code <= 90 then {
        return code - 65
    }
    if code >= 97 and code <= 122 then {
        return code - 97 + 26
    }
    if code >= 48 and code <= 57 then {
        return code - 48 + 52
    }
    if url_safe then {
        if code == 45 then {
            return 62
        }
        if code == 95 then {
            return 63
        }
    } else {
        if code == 43 then {
            return 62
        }
        if code == 47 then {
            return 63
        }
    }
    return -1
}

function base64_encode(data: Bytes, alphabet: Base64Alphabet = Base64Alphabet.standard, padding: boolean = true) -> string {
    let count = _runtime_bytes_length(data)
    let url_safe = base64_is_url_safe(alphabet)
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < count {
        let first = _runtime_bytes_get(data, index)
        let has_second = index + 1 < count
        let has_third = index + 2 < count
        let mutable second = 0
        let mutable third = 0
        if has_second then {
            second = _runtime_bytes_get(data, index + 1)
        }
        if has_third then {
            third = _runtime_bytes_get(data, index + 2)
        }
        let value = (first << 16) | (second << 8) | third
        out.append_char(base64_encode_value((value >> 18) & 63, url_safe))
        out.append_char(base64_encode_value((value >> 12) & 63, url_safe))
        if has_second then {
            out.append_char(base64_encode_value((value >> 6) & 63, url_safe))
        } else if padding then {
            out.append_char('=')
        }
        if has_third then {
            out.append_char(base64_encode_value(value & 63, url_safe))
        } else if padding then {
            out.append_char('=')
        }
        index += 3
    }
    return out.to_string()
}

function base64_decode(text: string, alphabet: Base64Alphabet = Base64Alphabet.standard, padding: boolean = true) -> Result<Bytes, Error> {
    let count = text.length()
    let url_safe = base64_is_url_safe(alphabet)
    let mutable pad_count = 0
    if padding then {
        if count % 4 != 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: padded input length must be a multiple of 4"))
        }
        if count >= 1 and text[count - 1] == '=' then {
            pad_count = 1
            if count >= 2 and text[count - 2] == '=' then {
                pad_count = 2
            }
        }
    } else {
        if count % 4 == 1 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: input length has an impossible remainder"))
        }
    }
    let data_length = count - pad_count
    let out = bytes.new(((count + 3) / 4) * 3)
    let mutable index = 0
    while index + 4 <= data_length {
        let v0 = base64_decode_value(text[index], url_safe)
        if v0 < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: invalid character at index {string(index)}"))
        }
        let v1 = base64_decode_value(text[index + 1], url_safe)
        if v1 < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: invalid character at index {string(index + 1)}"))
        }
        let v2 = base64_decode_value(text[index + 2], url_safe)
        if v2 < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: invalid character at index {string(index + 2)}"))
        }
        let v3 = base64_decode_value(text[index + 3], url_safe)
        if v3 < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: invalid character at index {string(index + 3)}"))
        }
        let value = (v0 << 18) | (v1 << 12) | (v2 << 6) | v3
        bytes.append(out, (value >> 16) & 255)
        bytes.append(out, (value >> 8) & 255)
        bytes.append(out, value & 255)
        index += 4
    }
    let remainder = data_length - index
    if remainder == 1 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "base64.decode: truncated final group"))
    }
    if remainder == 2 then {
        let v0 = base64_decode_value(text[index], url_safe)
        if v0 < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: invalid character at index {string(index)}"))
        }
        let v1 = base64_decode_value(text[index + 1], url_safe)
        if v1 < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: invalid character at index {string(index + 1)}"))
        }
        if (v1 & 15) != 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: non-zero trailing bits in final group"))
        }
        bytes.append(out, ((v0 << 2) | (v1 >> 4)) & 255)
    } else if remainder == 3 then {
        let v0 = base64_decode_value(text[index], url_safe)
        if v0 < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: invalid character at index {string(index)}"))
        }
        let v1 = base64_decode_value(text[index + 1], url_safe)
        if v1 < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: invalid character at index {string(index + 1)}"))
        }
        let v2 = base64_decode_value(text[index + 2], url_safe)
        if v2 < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: invalid character at index {string(index + 2)}"))
        }
        if (v2 & 3) != 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "base64.decode: non-zero trailing bits in final group"))
        }
        let value = (v0 << 18) | (v1 << 12) | (v2 << 6)
        bytes.append(out, (value >> 16) & 255)
        bytes.append(out, (value >> 8) & 255)
    }
    return Result.ok(value: out)
}

// Returns the encoded length in characters for length input bytes.
function base64_encoded_length(length: integer, padding: boolean = true) -> integer {
    if length < 0 then {
        _runtime_fail("base64.encoded_length: length must not be negative")
    }
    let full = length / 3
    let remainder = length % 3
    let mutable total = full * 4
    if remainder == 1 then {
        if padding then { total += 4 } else { total += 2 }
    } else if remainder == 2 then {
        if padding then { total += 4 } else { total += 3 }
    }
    return total
}

// Returns the decoded length in bytes for length encoded characters.
function base64_decoded_length(length: integer, padding: boolean = true) -> integer {
    if length < 0 then {
        _runtime_fail("base64.decoded_length: length must not be negative")
    }
    if padding then {
        return (length / 4) * 3
    }
    return (length * 6) / 8
}

// Encodes data and appends the base64 characters to out.
function base64_append_encode(out: Bytes, data: Bytes, alphabet: Base64Alphabet = Base64Alphabet.standard, padding: boolean = true) -> Bytes {
    bytes.append_string(out, base64_encode(data, alphabet, padding))
    return out
}

// Decodes text and appends the decoded bytes to out.
function base64_append_decode(out: Bytes, text: string, alphabet: Base64Alphabet = Base64Alphabet.standard, padding: boolean = true) -> Result<Bytes, Error> {
    let decoded = base64_decode(text, alphabet, padding)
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
