// X standard library: encoding/hex extras (module hexdump)
//
// Streaming hex encoder/decoder over byte buffers, canonical xxd-style hex
// dump formatting and the InvalidByteError/ErrLength error helpers.

module hexdump

import bytes
import errors
import errorx
import hex

record InvalidByteError {
    value: integer,
}

function hexdump_invalid_byte_error(problem: InvalidByteError) -> string {
    return "encoding/hex: invalid byte: " + string(problem.value)
}

function hexdump_decode_byte_pair(hi: character, lo: character) -> Result<integer, Error> {
    let high = hex.digit_value(hi)
    let low = hex.digit_value(lo)
    if high < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "encoding/hex: invalid byte: " + string(hi)))
    }
    if low < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "encoding/hex: invalid byte: " + string(lo)))
    }
    return Result.ok(value: (high << 4) | low)
}

record HexDecoderState {
    input: string,
    pos: integer,
}

record HexEncoderState {
    out: Bytes,
}

function hexdump_new_decoder(text: string) -> HexDecoderState {
    return HexDecoderState(input: text, pos: 0)
}

function hexdump_decoder_read(mutable state: HexDecoderState, max_bytes: integer) -> Result<Bytes, Error> {
    let text = state.input
    let total = text.length()
    if state.pos >= total then { return Result.ok(value: bytes.new()) }
    let remaining = total - state.pos
    if remaining % 2 != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "encoding/hex: odd length hex string"))
    }
    let mutable count = remaining / 2
    if max_bytes > 0 and count > max_bytes then { count = max_bytes }
    let out = bytes.new()
    let mutable i = 0
    while i < count {
        let pair = hexdump_decode_byte_pair(text[state.pos], text[state.pos + 1])
        when pair is {
            Result.ok(value: byte) => { bytes.append(out, byte) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        state.pos += 2
        i += 1
    }
    return Result.ok(value: out)
}

function hexdump_new_encoder() -> HexEncoderState {
    return HexEncoderState(out: bytes.new())
}

function hexdump_encoder_write(mutable state: HexEncoderState, data: Bytes) {
    let text = hex.encode(data)
    bytes.append_string(state.out, text)
}

function hexdump_encoder_write_string(mutable state: HexEncoderState, text: string) {
    let data = bytes.from_string(text)
    hexdump_encoder_write(state, data)
}

function hexdump_encoder_bytes(state: HexEncoderState) -> Bytes {
    return state.out
}

function hexdump_dump(data: Bytes) -> string {
    let mutable out = new_string_builder()
    let total = bytes.length(data)
    let mutable offset = 0
    while offset < total {
        let line_off = offset
        let mutable count = total - offset
        if count > 16 then { count = 16 }
        // offset: 8 hex digits + ": "
        let mutable shift = 28
        while shift >= 0 {
            let digit = (line_off >> shift) & 15
            out.append_char(hex_digit_char(digit))
            shift -= 4
        }
        out.append_string(": ")
        let mutable i = 0
        while i < 16 {
            if i < count then {
                let b = _runtime_bytes_get(data, offset + i) & 255
                out.append_char(hex_digit_char(b >> 4))
                out.append_char(hex_digit_char(b & 15))
            } else {
                out.append_string("  ")
            }
            if i % 2 == 1 then { out.append_string(" ") }
            i += 1
        }
        out.append_string(" ")
        i = 0
        while i < count {
            let b = _runtime_bytes_get(data, offset + i) & 255
            if b >= 32 and b < 127 then {
                out.append_char(b as character)
            } else {
                out.append_char('.')
            }
            i += 1
        }
        out.append_string("\n")
        offset += 16
    }
    return out.to_string()
}

function hex_digit_char(value: integer) -> character {
    if value < 10 then { return ('0' as integer + value) as character }
    return ('a' as integer + value - 10) as character
}

record HexDumper {
    data: Bytes,
    pos: integer,
}

function hexdump_new(data: Bytes) -> HexDumper {
    return HexDumper(data: data, pos: 0)
}

function hexdump_dumper_dump(dumper: HexDumper) -> string {
    let total = bytes.length(dumper.data)
    if dumper.pos >= total then { return "" }
    return hexdump_dump(bytes.slice(dumper.data, dumper.pos, total))
}

function hexdump_err_length() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "encoding/hex: odd length hex string")
}
