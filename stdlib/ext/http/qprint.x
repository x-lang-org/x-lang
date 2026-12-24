// Quoted-printable encoding and decoding (mime/quotedprintable).

module qprint

import bytes
import errors

record QpReader {
    data: Bytes,
    position: integer,
}

record QpWriter {
    binary: boolean,
    buffer: Bytes,
    closed: boolean,
}

function qprint_hex_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 65 + 10 }
    if code >= 97 and code <= 102 then { return code - 97 + 10 }
    return -1
}

function qprint_new_reader(data: Bytes) -> QpReader {
    return QpReader(data: data, position: 0)
}

function qprint_is_discard_ws(b: integer) -> boolean {
    return b == 10 or b == 13 or b == 32 or b == 9
}

function qprint_decode_span(mutable out: Bytes, data: Bytes, start: integer, end: integer) -> Result<unit, Error> {
    let mutable i = start
    while i < end {
        let b = _runtime_bytes_get(data, i) & 255
        if b == 61 then {
            if i + 1 >= end then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "qprint: truncated escape"))
            }
            let next_b = _runtime_bytes_get(data, i + 1) & 255
            if next_b == 13 or next_b == 10 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "qprint: invalid hex escape"))
            }
            if i + 2 >= end then {
                // A trailing '=' followed by a non-newline byte is taken literally.
                bytes.append(out, 61)
                i += 1
                continue
            }
            let hi = qprint_hex_value((next_b as character))
            let lo = qprint_hex_value(((_runtime_bytes_get(data, i + 2) & 255) as character))
            if hi < 0 or lo < 0 then {
                // Deviation from strict RFC 2045: take '=' as a literal if it is
                // not followed by a line break.
                bytes.append(out, 61)
                i += 1
                continue
            }
            bytes.append(out, hi * 16 + lo)
            i += 3
        } else if b == 9 or b == 13 or b == 10 then {
            bytes.append(out, b)
            i += 1
        } else if b >= 128 then {
            bytes.append(out, b)
            i += 1
        } else if b < 32 or b > 126 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "qprint: invalid unescaped byte"))
        } else {
            bytes.append(out, b)
            i += 1
        }
    }
    return Result.ok(value: ())
}

function qprint_decode(data: Bytes) -> Result<Bytes, Error> {
    let out = bytes.new()
    let total = bytes.length(data)
    let mutable pos = 0
    while pos < total {
        let mutable lf = -1
        let mutable j = pos
        while j < total and lf < 0 {
            if (_runtime_bytes_get(data, j) & 255) == 10 then { lf = j }
            j += 1
        }
        let mutable line_end = total
        let has_lf = lf >= 0
        if has_lf then { line_end = lf + 1 }
        let whole_len = line_end - pos
        let mutable trimmed_len = whole_len
        while trimmed_len > 0 and qprint_is_discard_ws(_runtime_bytes_get(data, pos + trimmed_len - 1) & 255) {
            trimmed_len -= 1
        }
        let has_cr = has_lf and whole_len >= 2 and (_runtime_bytes_get(data, pos + whole_len - 2) & 255) == 13
        let line_trimmed_end = pos + trimmed_len
        let mutable is_soft = false
        if trimmed_len > 0 and (_runtime_bytes_get(data, line_trimmed_end - 1) & 255) == 61 then {
            // Determine whether the bytes after the trimmed line are acceptable:
            // a line break (soft break), or EOF with nonempty content before '='.
            let mutable rs = line_trimmed_end
            while rs < line_end and ((_runtime_bytes_get(data, rs) & 255) == 32 or (_runtime_bytes_get(data, rs) & 255) == 9) {
                rs += 1
            }
            let rs_len = line_end - rs
            let starts_lf = rs_len >= 1 and (_runtime_bytes_get(data, rs) & 255) == 10
            let starts_crlf = rs_len >= 2 and (_runtime_bytes_get(data, rs) & 255) == 13 and (_runtime_bytes_get(data, rs + 1) & 255) == 10
            let eof_ok = rs_len == 0 and not has_lf and trimmed_len > 1
            if starts_lf or starts_crlf or eof_ok then {
                is_soft = true
                let content_end = line_trimmed_end - 1
                when qprint_decode_span(out, data, pos, content_end) is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: _) => { }
                }
            } else {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "qprint: invalid bytes after ="))
            }
        } else {
            when qprint_decode_span(out, data, pos, line_trimmed_end) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
            if has_lf then {
                if has_cr then { bytes.append(out, 13) }
                bytes.append(out, 10)
            }
        }
        pos = line_end
    }
    return Result.ok(value: out)
}

function qprint_reader_read(mutable reader: QpReader) -> Result<Bytes, Error> {
    let total = bytes.length(reader.data)
    if reader.position >= total then { return Result.ok(value: bytes.new()) }
    let result = qprint_decode(bytes.slice(reader.data, reader.position, total))
    when result is {
        Result.ok(value: decoded) => {
            reader.position = total
            return Result.ok(value: decoded)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function qprint_new_writer(binary: boolean = false) -> QpWriter {
    return QpWriter(binary: binary, buffer: bytes.new(), closed: false)
}

function qprint_encode(data: Bytes, binary: boolean = false) -> Bytes {
    let out = bytes.new()
    let mutable line_len = 0
    let mutable i = 0
    let total = bytes.length(data)
    while i < total {
        let b = _runtime_bytes_get(data, i) & 255
        let at_line_end = i + 1 == total or (_runtime_bytes_get(data, i + 1) & 255) == 10
        if b == 10 then {
            bytes.append(out, 10)
            line_len = 0
            i += 1
            continue
        }
        let trailing_ws = (b == 32 or b == 9) and at_line_end
        let mutable needs = trailing_ws or b == 61 or b < 32 or b >= 127
        if binary and b == 9 and not trailing_ws then { needs = false }
        if needs then {
            // Max 75 data bytes per line plus a soft-break '=' (76 columns).
            if line_len + 3 > 75 then {
                bytes.append(out, 61)
                bytes.append(out, 10)
                line_len = 0
            }
            bytes.append(out, 61)
            let hi = b >> 4
            let lo = b & 15
            let mutable hi_code = 48 + hi
            if hi >= 10 then { hi_code = 55 + hi }
            let mutable lo_code = 48 + lo
            if lo >= 10 then { lo_code = 55 + lo }
            bytes.append(out, hi_code)
            bytes.append(out, lo_code)
            line_len += 3
        } else {
            if line_len + 1 > 75 then {
                bytes.append(out, 61)
                bytes.append(out, 10)
                line_len = 0
            }
            bytes.append(out, b)
            line_len += 1
        }
        i += 1
    }
    return out
}

function qprint_writer_write(mutable writer: QpWriter, data: Bytes) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "qprint: write after close"))
    }
    bytes.append_bytes(writer.buffer, data)
    return Result.ok(value: bytes.length(data))
}

function qprint_writer_close(mutable writer: QpWriter) -> Result<Bytes, Error> {
    writer.closed = true
    return Result.ok(value: qprint_encode(writer.buffer, writer.binary))
}
