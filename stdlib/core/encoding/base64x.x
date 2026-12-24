// Go encoding/base64 semantics: arbitrary 64-byte alphabets, padding and
// strict validation, "z"-free decoding with CR/LF skipping, CorruptInputError
// offsets, partial output, and stateful encoder/decoder records.
//
// API mapping to Go:
//   * base64x_new_encoding(enc)  ~ base64.NewEncoding(enc)  (64 bytes,
//     unique, no CR/LF; default padding '='), panics on malformed input.
//   * base64x_with_padding(enc, pad) ~ Encoding.WithPadding (pad = -1 or
//     byte 0..255 not CR/LF and not present in the alphabet).
//   * base64x_strict(enc) ~ Encoding.Strict (reject non-zero trailing bits).
//   * base64x_decode ~ DecodeString; the error code is the Go
//     CorruptInputError byte offset and the message is the Go text.
//   * base64x_decode_partial ~ Decode's (n, err) partial data contract.
// Newline characters CR and LF are ignored during decoding, as in Go.

module base64x

import base64
import bytes
import errors

constant BASE64X_NO_PADDING = -1
constant BASE64X_STD_PADDING = 61
constant BASE64X_STD_ALPHABET_TEXT = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
constant BASE64X_URL_ALPHABET_TEXT = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

record B64Encoding {
    alphabet: [integer],
    pad: integer,
    strict: boolean,
}

record B64Encoder {
    encoding: B64Encoding,
    buffer: Bytes,
}

record B64Decoder {
    encoding: B64Encoding,
    buffer: Bytes,
}

record B64CorruptInputError {
    message: string,
}

function base64x_digits_from_text(text: string) -> [integer] {
    let raw = bytes.from_string(text)
    let n = bytes.length(raw)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        out.push(_runtime_bytes_get(raw, i) & 255)
        i += 1
    }
    return out
}

function base64x_std_encoding() -> B64Encoding {
    return B64Encoding(alphabet: base64x_digits_from_text(BASE64X_STD_ALPHABET_TEXT), pad: 61, strict: false)
}

function base64x_url_encoding() -> B64Encoding {
    return B64Encoding(alphabet: base64x_digits_from_text(BASE64X_URL_ALPHABET_TEXT), pad: 61, strict: false)
}

function base64x_raw_std_encoding() -> B64Encoding {
    return B64Encoding(alphabet: base64x_digits_from_text(BASE64X_STD_ALPHABET_TEXT), pad: -1, strict: false)
}

function base64x_raw_url_encoding() -> B64Encoding {
    return B64Encoding(alphabet: base64x_digits_from_text(BASE64X_URL_ALPHABET_TEXT), pad: -1, strict: false)
}

// Parses a Go encoding/base64 alphabet: exactly 64 bytes with unique values
// and no CR/LF.  The alphabet is treated as byte values, matching Go's
// "without any special treatment for multi-byte UTF-8" rule.
function base64x_new_encoding(enc: string) -> B64Encoding {
    let raw = bytes.from_string(enc)
    if bytes.length(raw) != 64 then {
        _runtime_fail("encoding alphabet is not 64-bytes long")
    }
    let mutable seen: [boolean] = []
    let mutable i = 0
    while i < 256 {
        seen.push(false)
        i += 1
    }
    let mutable alphabet: [integer] = []
    i = 0
    while i < 64 {
        let b = _runtime_bytes_get(raw, i) & 255
        if b == 10 or b == 13 then {
            _runtime_fail("encoding alphabet contains newline character")
        }
        if seen[b] then {
            _runtime_fail("encoding alphabet includes duplicate symbols")
        }
        seen[b] = true
        alphabet.push(b)
        i += 1
    }
    return B64Encoding(alphabet: alphabet, pad: BASE64X_STD_PADDING, strict: false)
}

function base64x_with_padding(enc: B64Encoding, pad: integer) -> B64Encoding {
    if pad < -1 or pad > 255 or pad == 10 or pad == 13 then {
        _runtime_fail("invalid padding")
    }
    if pad != -1 then {
        let mutable i = 0
        while i < 64 {
            if enc.alphabet[i] == pad then {
                _runtime_fail("padding contained in alphabet")
            }
            i += 1
        }
    }
    return B64Encoding(alphabet: enc.alphabet, pad: pad, strict: enc.strict)
}

function base64x_strict(enc: B64Encoding) -> B64Encoding {
    return B64Encoding(alphabet: enc.alphabet, pad: enc.pad, strict: true)
}

// Compatibility helper: reports the closest built-in alphabet choice for
// callers that only use the standard or URL-safe alphabets.
function base64x_alphabet_of(enc: B64Encoding) -> Base64Alphabet {
    let url = base64x_digits_from_text(BASE64X_URL_ALPHABET_TEXT)
    let mutable matches_url = true
    let mutable i = 0
    while i < 64 {
        if enc.alphabet[i] != url[i] then { matches_url = false }
        i += 1
    }
    if matches_url then { return Base64Alphabet.url_safe }
    return Base64Alphabet.standard
}

function base64x_encoded_len(enc: B64Encoding, length: integer) -> integer {
    if length < 0 then {
        _runtime_fail("base64x.encoded_len: length must not be negative")
    }
    if enc.pad == BASE64X_NO_PADDING then {
        return (length / 3) * 4 + ((length % 3) * 8 + 5) / 6
    }
    return ((length + 2) / 3) * 4
}

function base64x_decoded_len(enc: B64Encoding, length: integer) -> integer {
    if length < 0 then {
        _runtime_fail("base64x.decoded_len: length must not be negative")
    }
    if enc.pad == BASE64X_NO_PADDING then {
        return (length / 4) * 3 + ((length % 4) * 6) / 8
    }
    return (length / 4) * 3
}

function base64x_encode_bytes(enc: B64Encoding, data: Bytes) -> Bytes {
    let out = bytes.new()
    let n = bytes.length(data)
    let mutable i = 0
    while i + 3 <= n {
        let b0 = _runtime_bytes_get(data, i) & 255
        let b1 = _runtime_bytes_get(data, i + 1) & 255
        let b2 = _runtime_bytes_get(data, i + 2) & 255
        let value = (b0 << 16) | (b1 << 8) | b2
        bytes.append(out, enc.alphabet[(value >> 18) & 63])
        bytes.append(out, enc.alphabet[(value >> 12) & 63])
        bytes.append(out, enc.alphabet[(value >> 6) & 63])
        bytes.append(out, enc.alphabet[value & 63])
        i += 3
    }
    let remainder = n - i
    if remainder == 1 then {
        let b0 = _runtime_bytes_get(data, i) & 255
        let value = b0 << 16
        bytes.append(out, enc.alphabet[(value >> 18) & 63])
        bytes.append(out, enc.alphabet[(value >> 12) & 63])
        if enc.pad != BASE64X_NO_PADDING then {
            bytes.append(out, enc.pad & 255)
            bytes.append(out, enc.pad & 255)
        }
    } else if remainder == 2 then {
        let b0 = _runtime_bytes_get(data, i) & 255
        let b1 = _runtime_bytes_get(data, i + 1) & 255
        let value = (b0 << 16) | (b1 << 8)
        bytes.append(out, enc.alphabet[(value >> 18) & 63])
        bytes.append(out, enc.alphabet[(value >> 12) & 63])
        bytes.append(out, enc.alphabet[(value >> 6) & 63])
        if enc.pad != BASE64X_NO_PADDING then {
            bytes.append(out, enc.pad & 255)
        }
    }
    return out
}

function base64x_encode(enc: B64Encoding, data: Bytes) -> string {
    let raw = base64x_encode_bytes(enc, data)
    let converted = bytes.to_string(raw)
    when converted is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { _runtime_fail("base64x.encode: encoded bytes are not valid UTF-8") }
    }
    return ""
}

function base64x_encode_to_string(enc: B64Encoding, data: Bytes) -> string {
    return base64x_encode(enc, data)
}

function base64x_append_encode(enc: B64Encoding, out: Bytes, data: Bytes) -> Bytes {
    let raw = base64x_encode_bytes(enc, data)
    bytes.append_bytes(out, raw)
    return out
}

function base64x_build_decode_map(enc: B64Encoding) -> [integer] {
    let mutable decode_map: [integer] = []
    let mutable i = 0
    while i < 256 {
        decode_map.push(-1)
        i += 1
    }
    i = 0
    while i < 64 {
        decode_map[enc.alphabet[i]] = i
        i += 1
    }
    return decode_map
}

// Decodes one quantum (up to four base64 digits, with CR/LF ignored).
// Returns (bytes produced, next source offset, error offset, mode) where:
//   mode 0: clean end of input at a quantum boundary, no bytes
//   mode 1: fatal corruption, no bytes (error offset in result)
//   mode 2: successful quantum (no error)
//   mode 3: quantum produced bytes but trailing garbage follows (error offset)
function base64x_decode_quantum(enc: B64Encoding, src: Bytes, start: integer, decode_map: [integer]) -> (Bytes, integer, integer, integer) {
    let n = bytes.length(src)
    let mutable si = start
    let mutable dbuf: [integer] = [0, 0, 0, 0]
    let mutable dlen = 4
    let mutable j = 0
    let mutable finished = false
    let mutable mode = 0
    let mutable err_offset = -1
    let pad_byte = enc.pad & 255
    let has_pad = enc.pad != BASE64X_NO_PADDING
    while not finished and j < 4 {
        if si == n then {
            if j == 0 then {
                mode = 0
                finished = true
            } else if j == 1 or has_pad then {
                mode = 1
                err_offset = si - j
                finished = true
            } else {
                dlen = j
                mode = 2
                finished = true
            }
        } else {
            let input = _runtime_bytes_get(src, si) & 255
            si += 1
            let mapped = decode_map[input]
            if mapped >= 0 then {
                dbuf[j] = mapped
                j += 1
            } else if input == 10 or input == 13 then {
                // Newline characters are ignored inside the stream.
            } else if not has_pad or input != pad_byte then {
                mode = 1
                err_offset = si - 1
                finished = true
            } else {
                // Padding character encountered.
                if j == 0 or j == 1 then {
                    mode = 1
                    err_offset = si - 1
                    finished = true
                } else if j == 2 then {
                    while si < n and ((_runtime_bytes_get(src, si) & 255) == 10 or (_runtime_bytes_get(src, si) & 255) == 13) {
                        si += 1
                    }
                    if si == n then {
                        mode = 1
                        err_offset = n
                        finished = true
                    } else if (_runtime_bytes_get(src, si) & 255) != pad_byte then {
                        mode = 1
                        err_offset = si - 1
                        finished = true
                    } else {
                        si += 1
                        while si < n and ((_runtime_bytes_get(src, si) & 255) == 10 or (_runtime_bytes_get(src, si) & 255) == 13) {
                            si += 1
                        }
                        if si < n then {
                            mode = 3
                            err_offset = si
                        } else {
                            mode = 2
                        }
                        dlen = j
                        finished = true
                    }
                } else {
                    // j == 3: a single padding byte completes the quantum.
                    while si < n and ((_runtime_bytes_get(src, si) & 255) == 10 or (_runtime_bytes_get(src, si) & 255) == 13) {
                        si += 1
                    }
                    if si < n then {
                        mode = 3
                        err_offset = si
                    } else {
                        mode = 2
                    }
                    dlen = j
                    finished = true
                }
            }
        }
    }
    if not finished and j == 4 then {
        dlen = 4
        mode = 2
    }
    if mode == 0 or mode == 1 then {
        return (bytes.new(), si, err_offset, mode)
    }
    let value = (dbuf[0] << 18) | (dbuf[1] << 12) | (dbuf[2] << 6) | dbuf[3]
    let b0 = (value >> 16) & 255
    let b1 = (value >> 8) & 255
    let b2 = value & 255
    let out = bytes.new()
    if dlen == 4 then {
        bytes.append(out, b0)
        bytes.append(out, b1)
        bytes.append(out, b2)
        return (out, si, -1, 2)
    }
    if dlen == 3 then {
        if enc.strict and b2 != 0 then {
            return (bytes.new(), si, si - 1, 1)
        }
        bytes.append(out, b0)
        bytes.append(out, b1)
    } else if dlen == 2 then {
        if enc.strict and (b1 != 0 or b2 != 0) then {
            return (bytes.new(), si, si - 2, 1)
        }
        bytes.append(out, b0)
    }
    if mode == 3 then {
        return (out, si, err_offset, 3)
    }
    return (out, si, -1, 2)
}

// Core decoder over raw bytes.  Returns the bytes decoded before corruption
// (including the partial final quantum), and the corrupt input byte offset,
// or -1 when the input is valid.
function base64x_decode_bytes(enc: B64Encoding, src: Bytes) -> (Bytes, integer) {
    let decode_map = base64x_build_decode_map(enc)
    let n = bytes.length(src)
    let out = bytes.new()
    let mutable si = 0
    let mutable err_offset = -1
    let mutable done = false
    while not done and si < n {
        let (chunk, next_si, chunk_err, mode) = base64x_decode_quantum(enc, src, si, decode_map)
        if mode == 1 then {
            err_offset = chunk_err
            done = true
        } else if mode == 0 then {
            si = next_si
            done = true
        } else {
            bytes.append_bytes(out, chunk)
            si = next_si
            if mode == 3 then {
                err_offset = chunk_err
                done = true
            }
        }
    }
    return (out, err_offset)
}

function base64x_corrupt_error(offset: integer) -> Error {
    return errors.new(
        kind: ErrorKind.invalid_data,
        message: "illegal base64 data at input byte " + string(offset),
        code: offset)
}

function base64x_decode_partial(enc: B64Encoding, text: string) -> (Bytes, integer) {
    let raw = bytes.from_string(text)
    let (out, err_offset) = base64x_decode_bytes(enc, raw)
    return (out, err_offset)
}

function base64x_decode(enc: B64Encoding, text: string) -> Result<Bytes, Error> {
    let (out, err_offset) = base64x_decode_partial(enc, text)
    if err_offset >= 0 then {
        return Result.error(problem: base64x_corrupt_error(err_offset))
    }
    return Result.ok(value: out)
}

function base64x_decode_string(enc: B64Encoding, text: string) -> Result<Bytes, Error> {
    return base64x_decode(enc, text)
}

function base64x_append_decode(enc: B64Encoding, out: Bytes, text: string) -> Result<Bytes, Error> {
    let raw = bytes.from_string(text)
    let (decoded, err_offset) = base64x_decode_bytes(enc, raw)
    bytes.append_bytes(out, decoded)
    if err_offset >= 0 then {
        return Result.error(problem: base64x_corrupt_error(err_offset))
    }
    return Result.ok(value: out)
}

function base64x_new_encoder(enc: B64Encoding) -> B64Encoder {
    return B64Encoder(encoding: enc, buffer: bytes.new())
}

function base64x_new_decoder(enc: B64Encoding) -> B64Decoder {
    return B64Decoder(encoding: enc, buffer: bytes.new())
}

function base64x_encoder_write(mutable e: B64Encoder, data: Bytes) -> Result<integer, Error> {
    bytes.append_bytes(e.buffer, data)
    return Result.ok(value: bytes.length(data))
}

function base64x_encoder_close(e: B64Encoder) -> Result<string, Error> {
    return Result.ok(value: base64x_encode(e.encoding, e.buffer))
}

function base64x_decoder_write(mutable d: B64Decoder, data: Bytes) -> Result<integer, Error> {
    bytes.append_bytes(d.buffer, data)
    return Result.ok(value: bytes.length(data))
}

function base64x_decoder_decode(d: B64Decoder) -> Result<Bytes, Error> {
    let (out, err_offset) = base64x_decode_bytes(d.encoding, d.buffer)
    if err_offset >= 0 then {
        return Result.error(problem: base64x_corrupt_error(err_offset))
    }
    return Result.ok(value: out)
}

function base64x_corrupt_input_error_message(e: B64CorruptInputError) -> string {
    return e.message
}
