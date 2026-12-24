// MIME media type helpers (mime): parsing and formatting Content-Type values,
// extension registries and RFC 2047 word decoding.

module mime

import base64
import bytes
import errors
import strings
import utf8

constant MIME_B_ENCODING = 2
constant MIME_Q_ENCODING = 3

record MimeMediaType {
    type_text: string,
    subtype: string,
    params: [[string]],
}

record MimeWordDecoder {
    charset_reader: boolean,
}

function mime_is_token_char(ch: character) -> boolean {
    let code = ch as integer
    if code <= 32 or code >= 127 then { return false }
    if ch == '(' or ch == ')' or ch == '<' or ch == '>' or ch == '@' or ch == ',' or ch == ';' or ch == ':' or ch == '\\' or ch == '"' or ch == '/' or ch == '[' or ch == ']' or ch == '?' or ch == '=' then { return false }
    return true
}

function mime_trim_space(text: string) -> string {
    return strings.trim(text)
}

function mime_lower(text: string) -> string {
    return strings.to_lower(text)
}

function mime_split_quoted(text: string) -> [string] {
    let mutable out: [string] = []
    let mutable b = new_string_builder()
    let mutable in_quote = false
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if in_quote then {
            if ch == '\\' and i + 1 < text.length() then {
                b.append_char(ch)
                i += 1
                b.append_char(text[i])
            } else if ch == '"' then {
                in_quote = false
                b.append_char(ch)
            } else {
                b.append_char(ch)
            }
        } else if ch == '"' then {
            in_quote = true
            b.append_char(ch)
        } else if ch == ';' then {
            out.push(b.to_string())
            b = new_string_builder()
        } else {
            b.append_char(ch)
        }
        i += 1
    }
    out.push(b.to_string())
    return out
}

function mime_err_invalid_media_parameter() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "mime: invalid media parameter")
}

function mime_parse_media_type(value: string) -> Result<MimeMediaType, Error> {
    // Check for an unterminated quoted string first.
    let mutable qi = 0
    let mutable q_in = false
    let mutable q_esc = false
    while qi < value.length() {
        let ch = value[qi]
        if q_esc then { q_esc = false }
        else if q_in then {
            if ch == '\\' then { q_esc = true }
            else if ch == '"' then { q_in = false }
        } else if ch == '"' then { q_in = true }
        qi += 1
    }
    if q_in then { return Result.error(problem: mime_err_invalid_media_parameter()) }
    let parts = mime_split_quoted(value)
    let first = mime_trim_space(parts[0])
    let mutable slash = -1
    let mutable i = 0
    while i < first.length() and slash < 0 {
        if first[i] == '/' then { slash = i }
        i += 1
    }
    if slash <= 0 or slash >= first.length() - 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: no media type"))
    }
    let type_raw = first[from 0 until slash]
    let subtype_raw = first[from slash + 1 until first.length()]
    let mutable ti = 0
    while ti < type_raw.length() {
        if not mime_is_token_char(type_raw[ti]) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: invalid media type"))
        }
        ti += 1
    }
    let mutable si = 0
    while si < subtype_raw.length() {
        if not mime_is_token_char(subtype_raw[si]) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: invalid media type"))
        }
        si += 1
    }
    let type_text = mime_lower(type_raw)
    let subtype = mime_lower(subtype_raw)
    let mutable params: [[string]] = []
    let mutable seen_keys: [string] = []
    let mutable p = 1
    while p < parts.length() {
        let part = mime_trim_space(parts[p])
        if part.length() == 0 then {
            if p != parts.length() - 1 then {
                return Result.error(problem: mime_err_invalid_media_parameter())
            }
        } else {
            let mutable eq = -1
            let mutable k = 0
            while k < part.length() and eq < 0 {
                if part[k] == '=' then { eq = k }
                k += 1
            }
            if eq <= 0 then {
                return Result.error(problem: mime_err_invalid_media_parameter())
            }
            let mutable key_b = new_string_builder()
            let mutable ki = 0
            while ki < eq {
                let c = part[ki]
                if c != ' ' and c != '\t' then { key_b.append_char(c) }
                ki += 1
            }
            let key = mime_lower(key_b.to_string())
            if key.length() == 0 then {
                return Result.error(problem: mime_err_invalid_media_parameter())
            }
            let mutable kj = 0
            while kj < key.length() {
                if not mime_is_token_char(key[kj]) then {
                    return Result.error(problem: mime_err_invalid_media_parameter())
                }
                kj += 1
            }
            let mutable duplicate = false
            let mutable sk = 0
            while sk < seen_keys.length() {
                if seen_keys[sk] == key then { duplicate = true }
                sk += 1
            }
            if duplicate then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: duplicate parameter name"))
            }
            let mutable val_b = new_string_builder()
            let mutable vi = eq + 1
            while vi < part.length() and (part[vi] == ' ' or part[vi] == '\t') { vi += 1 }
            if vi < part.length() and part[vi] == '"' then {
                vi += 1
                let mutable closed = false
                while vi < part.length() and not closed {
                    if part[vi] == '\\' and vi + 1 < part.length() then {
                        vi += 1
                        val_b.append_char(part[vi])
                        vi += 1
                    } else if part[vi] == '"' then {
                        closed = true
                        vi += 1
                    } else {
                        val_b.append_char(part[vi])
                        vi += 1
                    }
                }
                if not closed then {
                    return Result.error(problem: mime_err_invalid_media_parameter())
                }
                while vi < part.length() {
                    if part[vi] != ' ' and part[vi] != '\t' then {
                        return Result.error(problem: mime_err_invalid_media_parameter())
                    }
                    vi += 1
                }
            } else {
                let val_start = vi
                while vi < part.length() and part[vi] != ' ' and part[vi] != '\t' {
                    if not mime_is_token_char(part[vi]) then {
                        return Result.error(problem: mime_err_invalid_media_parameter())
                    }
                    vi += 1
                }
                if vi == val_start then {
                    return Result.error(problem: mime_err_invalid_media_parameter())
                }
                val_b.append(part[from val_start until vi])
                while vi < part.length() {
                    if part[vi] != ' ' and part[vi] != '\t' then {
                        return Result.error(problem: mime_err_invalid_media_parameter())
                    }
                    vi += 1
                }
            }
            seen_keys.push(key)
            params.push([key, val_b.to_string()])
        }
        p += 1
    }
    return Result.ok(value: MimeMediaType(type_text: type_text, subtype: subtype, params: params))
}

function mime_format_media_type(media_type: string, params: [[string]]) -> Result<string, Error> {
    let mutable slash = -1
    let mutable i = 0
    while i < media_type.length() and slash < 0 {
        if media_type[i] == '/' then { slash = i }
        i += 1
    }
    if slash <= 0 or slash >= media_type.length() - 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: no media type"))
    }
    let mutable out = new_string_builder()
    let mutable j = 0
    while j < media_type.length() {
        out.append_char(media_type[j])
        j += 1
    }
    let mutable p = 0
    while p < params.length() {
        if params[p].length() >= 2 then {
            out.append_char(';')
            out.append_char(' ')
            let key = params[p][0]
            let mutable k = 0
            while k < key.length() { out.append_char(key[k]); k += 1 }
            out.append_char('=')
            let value = params[p][1]
            let mutable needs_quote = false
            let mutable q = 0
            while q < value.length() {
                if not mime_is_token_char(value[q]) then { needs_quote = true }
                q += 1
            }
            if needs_quote then {
                out.append_char('"')
                let mutable qi = 0
                while qi < value.length() {
                    if value[qi] == '"' or value[qi] == '\\' then { out.append_char('\\') }
                    out.append_char(value[qi])
                    qi += 1
                }
                out.append_char('"')
            } else {
                let mutable qi = 0
                while qi < value.length() { out.append_char(value[qi]); qi += 1 }
            }
        }
        p += 1
    }
    return Result.ok(value: out.to_string())
}

record MimeRegistry {
    ext_types: {string: string},
    type_exts: {string: [string]},
    initialized: [boolean],
}

constant MIME_BUILTIN_TYPES: [(string, string)] = [
    (".ai", "application/postscript"),
    (".apk", "application/vnd.android.package-archive"),
    (".apng", "image/apng"),
    (".avif", "image/avif"),
    (".bin", "application/octet-stream"),
    (".bmp", "image/bmp"),
    (".com", "application/octet-stream"),
    (".css", "text/css; charset=utf-8"),
    (".csv", "text/csv; charset=utf-8"),
    (".doc", "application/msword"),
    (".docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"),
    (".ehtml", "text/html; charset=utf-8"),
    (".eml", "message/rfc822"),
    (".eps", "application/postscript"),
    (".exe", "application/octet-stream"),
    (".flac", "audio/flac"),
    (".gif", "image/gif"),
    (".gz", "application/gzip"),
    (".htm", "text/html; charset=utf-8"),
    (".html", "text/html; charset=utf-8"),
    (".ico", "image/vnd.microsoft.icon"),
    (".ics", "text/calendar; charset=utf-8"),
    (".jfif", "image/jpeg"),
    (".jpeg", "image/jpeg"),
    (".jpg", "image/jpeg"),
    (".js", "text/javascript; charset=utf-8"),
    (".json", "application/json"),
    (".m4a", "audio/mp4"),
    (".mjs", "text/javascript; charset=utf-8"),
    (".mp3", "audio/mpeg"),
    (".mp4", "video/mp4"),
    (".oga", "audio/ogg"),
    (".ogg", "audio/ogg"),
    (".ogv", "video/ogg"),
    (".opus", "audio/ogg"),
    (".pdf", "application/pdf"),
    (".pjp", "image/jpeg"),
    (".pjpeg", "image/jpeg"),
    (".png", "image/png"),
    (".ppt", "application/vnd.ms-powerpoint"),
    (".pptx", "application/vnd.openxmlformats-officedocument.presentationml.presentation"),
    (".ps", "application/postscript"),
    (".rdf", "application/rdf+xml"),
    (".rtf", "application/rtf"),
    (".shtml", "text/html; charset=utf-8"),
    (".svg", "image/svg+xml"),
    (".text", "text/plain; charset=utf-8"),
    (".tif", "image/tiff"),
    (".tiff", "image/tiff"),
    (".txt", "text/plain; charset=utf-8"),
    (".vtt", "text/vtt; charset=utf-8"),
    (".wasm", "application/wasm"),
    (".wav", "audio/wav"),
    (".weba", "audio/webm"),
    (".webm", "video/webm"),
    (".webp", "image/webp"),
    (".xbl", "text/xml; charset=utf-8"),
    (".xbm", "image/x-xbitmap"),
    (".xht", "application/xhtml+xml"),
    (".xhtml", "application/xhtml+xml"),
    (".xls", "application/vnd.ms-excel"),
    (".xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"),
    (".xml", "text/xml; charset=utf-8"),
    (".xsl", "text/xml; charset=utf-8"),
    (".zip", "application/zip")]

constant MIME_REGISTRY = MimeRegistry(ext_types: {}, type_exts: {}, initialized: [false])

function mime_registry_ensure() {
    let mutable reg = MIME_REGISTRY
    if reg.initialized[0] then { return }
    let mutable i = 0
    while i < MIME_BUILTIN_TYPES.length() {
        let (ext, typ) = MIME_BUILTIN_TYPES[i]
        reg.ext_types[ext] = typ
        let mutable base = typ
        let semi = strings.find(typ, ";")
        when semi is {
            Option.some(value: pos) => { base = typ[from 0 until pos] }
            Option.none => { }
        }
        base = mime_lower(strings.trim(base))
        let mutable list: [string] = []
        if base in reg.type_exts then {
            let existing = reg.type_exts[base]
            let mutable j = 0
            while j < existing.length() {
                list.push(existing[j])
                j += 1
            }
        }
        let mutable present = false
        let mutable k = 0
        while k < list.length() {
            if list[k] == ext then { present = true }
            k += 1
        }
        if not present then { list.push(ext) }
        reg.type_exts[base] = list
        i += 1
    }
    reg.initialized[0] = true
}

function mime_type_by_extension(ext: string) -> string {
    mime_registry_ensure()
    let mutable reg = MIME_REGISTRY
    if ext in reg.ext_types then {
        return reg.ext_types[ext]
    }
    let lower = mime_lower(ext)
    if lower in reg.ext_types then {
        return reg.ext_types[lower]
    }
    return "application/octet-stream"
}

function mime_extension_type_guess(ext: string) -> string {
    return mime_type_by_extension(ext)
}

function mime_extensions_by_type(type_text: string) -> Result<[string], Error> {
    let parsed = mime_parse_media_type(type_text)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: mt) => {
            mime_registry_ensure()
            let mutable reg = MIME_REGISTRY
            let key = mt.type_text + "/" + mt.subtype
            if key in reg.type_exts then {
                let found = reg.type_exts[key]
                let mutable out: [string] = []
                let mutable i = 0
                while i < found.length() {
                    out.push(found[i])
                    i += 1
                }
                return Result.ok(value: out)
            }
            return Result.ok(value: [])
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: no media type"))
}

function mime_format_media_type_with_charset(type_text: string) -> Result<string, Error> {
    let parsed = mime_parse_media_type(type_text)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: mt) => {
            if mt.type_text != "text" then {
                return Result.ok(value: type_text)
            }
            let mutable i = 0
            while i < mt.params.length() {
                if mt.params[i][0] == "charset" then {
                    return Result.ok(value: type_text)
                }
                i += 1
            }
            let mutable params: [[string]] = []
            i = 0
            while i < mt.params.length() {
                params.push(mt.params[i])
                i += 1
            }
            let mutable suffix = "; charset=utf-8"
            let semi = strings.find(type_text, ";")
            when semi is {
                Option.some(value: pos) => { suffix = "; charset=utf-8" + type_text[from pos until type_text.length()] }
                Option.none => { }
            }
            let mutable head = strings.trim(type_text)
            when semi is {
                Option.some(value: pos) => { head = strings.trim(type_text[from 0 until pos]) }
                Option.none => { }
            }
            return Result.ok(value: head + suffix)
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: no media type"))
}

function mime_add_extension_type(ext: string, type_text: string) -> Result<unit, Error> {
    if not strings.starts_with(ext, ".") then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: extension " + ext + " missing leading dot"))
    }
    let parsed = mime_parse_media_type(type_text)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: mt) => {
            let mutable canonical = type_text
            let formatted = mime_format_media_type_with_charset(type_text)
            when formatted is {
                Result.ok(value: text) => { canonical = text }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            mime_registry_ensure()
            let mutable reg = MIME_REGISTRY
            let ext_lower = mime_lower(ext)
            reg.ext_types[ext] = canonical
            reg.ext_types[ext_lower] = canonical
            let key = mt.type_text + "/" + mt.subtype
            let mutable list: [string] = []
            if key in reg.type_exts then {
                let existing = reg.type_exts[key]
                let mutable i = 0
                while i < existing.length() {
                    list.push(existing[i])
                    i += 1
                }
            }
            let mutable present = false
            let mutable j = 0
            while j < list.length() {
                if list[j] == ext_lower then { present = true }
                j += 1
            }
            if not present then { list.push(ext_lower) }
            reg.type_exts[key] = list
            return Result.ok(value: ())
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: invalid media type"))
}

function mime_linear_ws_only(text: string) -> boolean {
    let mutable i = 0
    while i < text.length() {
        let c = text[i]
        if c != ' ' and c != '\t' and c != '\n' and c != '\r' then { return false }
        i += 1
    }
    return true
}

function mime_q_decode_bytes(text: string) -> Result<Bytes, Error> {
    let raw = bytes.new()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if ch == '_' then {
            bytes.append(raw, 32)
            i += 1
        } else if ch == '=' then {
            if i + 2 >= text.length() then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: invalid encoded word"))
            }
            let hi = mime_hex_digit_value(text[i + 1])
            let lo = mime_hex_digit_value(text[i + 2])
            if hi < 0 or lo < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: invalid encoded word"))
            }
            bytes.append(raw, hi * 16 + lo)
            i += 3
        } else if (code >= 32 and code <= 126) or code == 9 or code == 10 or code == 13 then {
            bytes.append(raw, code)
            i += 1
        } else {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: invalid encoded word"))
        }
    }
    return Result.ok(value: raw)
}

function mime_decode_charset(charset: string, raw: Bytes, charset_reader: boolean) -> Result<string, Error> {
    let lower = mime_lower(charset)
    if lower == "utf-8" or lower == "utf8" then {
        return Result.ok(value: utf8.to_valid_string(raw))
    }
    if lower == "iso-8859-1" or lower == "latin1" or lower == "iso8859-1" then {
        let mutable out = new_string_builder()
        let mutable i = 0
        while i < bytes.length(raw) {
            out.append_char(((_runtime_bytes_get(raw, i) & 255) as character))
            i += 1
        }
        return Result.ok(value: out.to_string())
    }
    if lower == "us-ascii" or lower == "ascii" then {
        let mutable out = new_string_builder()
        let mutable i = 0
        while i < bytes.length(raw) {
            let b = _runtime_bytes_get(raw, i) & 255
            if b >= 128 then { out.append_char('�') }
            else { out.append_char(b as character) }
            i += 1
        }
        return Result.ok(value: out.to_string())
    }
    if charset_reader then {
        return Result.ok(value: utf8.to_valid_string(raw))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "mime: unhandled charset " + charset))
}

function mime_decode_word_with_charset(text: string, charset_reader: boolean) -> Result<string, Error> {
    let mutable out = new_string_builder()
    let mutable remaining = text
    let mutable between_words = false
    let mutable keep_going = true
    while keep_going {
        let mutable start = -1
        when strings.find(remaining, "=?") is {
            Option.some(value: pos) => { start = pos }
            Option.none => { }
        }
        if start < 0 then {
            out.append(remaining)
            keep_going = false
        } else {
            let mutable cur = start + 2
            let mutable q1 = -1
            let mutable j = cur
            while j < remaining.length() and q1 < 0 {
                if remaining[j] == '?' then { q1 = j }
                j += 1
            }
            if q1 < 0 or q1 + 3 > remaining.length() then {
                out.append(remaining)
                keep_going = false
            } else {
                let charset = remaining[from cur until q1]
                let encoding = remaining[q1 + 1]
                if q1 + 2 >= remaining.length() or remaining[q1 + 2] != '?' then {
                    out.append(remaining)
                    keep_going = false
                } else {
                    let payload_start = q1 + 3
                    let mutable payload_q = -1
                    let mutable k = payload_start
                    while k + 1 < remaining.length() and payload_q < 0 {
                        if remaining[k] == '?' and remaining[k + 1] == '=' then { payload_q = k }
                        k += 1
                    }
                    if payload_q < 0 then {
                        out.append(remaining)
                        keep_going = false
                    } else {
                        let end_pos = payload_q + 2
                        let payload = remaining[from payload_start until payload_q]
                        let mutable decoded_raw: Result<Bytes, Error> = Result.error(problem: mime_err_invalid_media_parameter())
                        let mutable valid_encoding = true
                        if encoding == 'B' or encoding == 'b' then {
                            when base64.decode(payload, Base64Alphabet.standard, true) is {
                                Result.ok(value: raw) => { decoded_raw = Result.ok(value: raw) }
                                Result.error(problem: e) => { valid_encoding = false }
                            }
                        } else if encoding == 'Q' or encoding == 'q' then {
                            decoded_raw = mime_q_decode_bytes(payload)
                            when decoded_raw is {
                                Result.error(problem: e) => { valid_encoding = false }
                                Result.ok(value: raw) => { }
                            }
                        } else {
                            valid_encoding = false
                        }
                        if not valid_encoding then {
                            // Leave malformed encoded-words verbatim.
                            let prefix = remaining[from 0 until end_pos]
                            if start > 0 then {
                                let before = remaining[from 0 until start]
                                if not (between_words and mime_linear_ws_only(before)) then {
                                    out.append(before)
                                }
                            }
                            out.append(prefix)
                            remaining = remaining[from end_pos until remaining.length()]
                            between_words = false
                        } else {
                            let mutable raw = bytes.new()
                            when decoded_raw is {
                                Result.ok(value: r) => { raw = r }
                                Result.error(problem: e) => { }
                            }
                            let converted = mime_decode_charset(charset, raw, charset_reader)
                            when converted is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: ctext) => {
                                    if start > 0 then {
                                        let before = remaining[from 0 until start]
                                        if not (between_words and mime_linear_ws_only(before)) then {
                                            out.append(before)
                                        }
                                    }
                                    out.append(ctext)
                                }
                            }
                            remaining = remaining[from end_pos until remaining.length()]
                            between_words = true
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: out.to_string())
}

function mime_decode_word(text: string) -> Result<string, Error> {
    return mime_decode_word_with_charset(text, false)
}

function mime_hex_digit_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 65 + 10 }
    if code >= 97 and code <= 102 then { return code - 97 + 10 }
    return -1
}

function mime_word_decoder_decode_header(decoder: MimeWordDecoder, text: string) -> Result<string, Error> {
    return mime_decode_word_with_charset(text, decoder.charset_reader)
}

function mime_word_encoder_encode(encoding: integer, text: string) -> string {
    if encoding == MIME_Q_ENCODING or encoding == 81 or encoding == 113 then {
        let raw = bytes.from_string(text)
        let mutable out = new_string_builder()
        out.append("=?utf-8?Q?")
        let mutable i = 0
        while i < bytes.length(raw) {
            let b = _runtime_bytes_get(raw, i) & 255
            if b == 32 then {
                out.append_char('_')
            } else if b >= 33 and b <= 126 and b != 61 and b != 63 and b != 95 then {
                out.append_char(b as character)
            } else {
                out.append_char('=')
                let hi = b >> 4
                let lo = b & 15
                let mutable hc = 48 + hi
                if hi >= 10 then { hc = 55 + hi }
                let mutable lc = 48 + lo
                if lo >= 10 then { lc = 55 + lo }
                out.append_char(hc as character)
                out.append_char(lc as character)
            }
            i += 1
        }
        out.append("?=")
        return out.to_string()
    }
    return "=?utf-8?B?" + base64.encode(bytes.from_string(text), Base64Alphabet.standard, true) + "?="
}
