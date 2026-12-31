// X standard library: Privacy-Enhanced Mail encoding (module pem)
//
// Implements Go's encoding/pem surface: Decode parses the first PEM block
// from text, Encode writes a block with 64-column base64 lines, and
// EncodeToMemory returns the encoded string.

module pem

import base64
import bytes
import errors

record PemBlock {
    block_type: string,
    headers: [[string]],
    data: Bytes,
}

function pem_encode_block_text(block: PemBlock) -> string {
    let mutable out = new_string_builder()
    out.append("-----BEGIN ")
    out.append(block.block_type)
    out.append("-----\n")
    let mutable h = 0
    while h < block.headers.length() {
        let pair = block.headers[h]
        if pair.length() >= 2 then {
            out.append(pair[0])
            out.append(": ")
            out.append(pair[1])
            out.append("\n")
        }
        h += 1
    }
    if block.headers.length() > 0 then {
        out.append("\n")
    }
    let encoded = base64.encode(block.data)
    let mutable index = 0
    while index < encoded.length() {
        let mutable end = index + 64
        if end > encoded.length() then {
            end = encoded.length()
        }
        out.append(encoded[from index until end])
        out.append("\n")
        index = end
    }
    out.append("-----END ")
    out.append(block.block_type)
    out.append("-----\n")
    return out.to_string()
}

function pem_encode(block: PemBlock) -> string {
    return pem_encode_block_text(block)
}

function pem_encode_to_memory(block: PemBlock) -> string {
    return pem_encode_block_text(block)
}

function pem_decode(text: string) -> Option<PemBlock> {
    let length = text.length()
    let begin_marker = "-----BEGIN "
    let mutable pos = 0
    let mutable found_begin = -1
    while pos + begin_marker.length() <= length {
        let mutable match = true
        let mutable k = 0
        while k < begin_marker.length() {
            if text[pos + k] != begin_marker[k] then {
                match = false
                break
            }
            k += 1
        }
        if match then {
            found_begin = pos
            break
        }
        pos += 1
    }
    if found_begin < 0 then {
        return Option.none
    }
    let header_start = found_begin + begin_marker.length()
    let mutable line_end = header_start
    while line_end < length and text[line_end] != '\n' {
        line_end += 1
    }
    if line_end == length then {
        return Option.none
    }
    let mutable type_end = line_end
    if type_end > header_start and text[type_end - 1] == '\r' then {
        type_end -= 1
    }
    if type_end - header_start < 5 then {
        return Option.none
    }
    let dash_count = 5
    let mutable dash_ok = true
    let mutable d = 0
    while d < dash_count {
        if text[type_end - dash_count + d] != '-' then {
            dash_ok = false
        }
        d += 1
    }
    if not dash_ok then {
        return Option.none
    }
    type_end -= dash_count
    let block_type = text[from header_start until type_end]
    let end_marker = "-----END " + block_type + "-----"
    let mutable cursor = line_end + 1
    let mutable headers: [[string]] = []
    let mutable body_start = cursor
    // parse headers until blank line or non-header line
    while cursor < length {
        let mutable line_stop = cursor
        while line_stop < length and text[line_stop] != '\n' {
            line_stop += 1
        }
        let mutable trimmed_end = line_stop
        if trimmed_end > cursor and text[trimmed_end - 1] == '\r' then {
            trimmed_end -= 1
        }
        let line = text[from cursor until trimmed_end]
        if line.length() == 0 then {
            cursor = line_stop + 1
            body_start = cursor
            break
        }
        let mutable colon = 0
        while colon < line.length() and line[colon] != ':' {
            colon += 1
        }
        if colon >= line.length() then {
            body_start = cursor
            break
        }
        let key = line[from 0 until colon]
        let mutable value_start = colon + 1
        while value_start < line.length() and line[value_start] == ' ' {
            value_start += 1
        }
        headers.push([key, line[from value_start until line.length()]])
        cursor = line_stop + 1
    }
    // collect base64 body until END marker
    let mutable encoded = new_string_builder()
    let mutable done = false
    let mutable invalid = false
    cursor = body_start
    while cursor < length and not done {
        let mutable line_stop = cursor
        while line_stop < length and text[line_stop] != '\n' {
            line_stop += 1
        }
        let mutable trimmed_end = line_stop
        if trimmed_end > cursor and text[trimmed_end - 1] == '\r' then {
            trimmed_end -= 1
        }
        let line = text[from cursor until trimmed_end]
        if line.length() >= end_marker.length() and line[from 0 until end_marker.length()] == end_marker then {
            // Only trailing spaces/tabs are allowed after the end marker.
            let mutable rest_index = end_marker.length()
            while rest_index < line.length() and not invalid {
                let ch = line[rest_index]
                if ch != ' ' and ch != '\t' then { invalid = true }
                rest_index += 1
            }
            done = true
        } else {
            let mutable k = 0
            while k < line.length() and not invalid {
                let ch = line[k]
                if ch == ' ' or ch == '\t' then {
                    // Go's pem.Decode removes spaces and tabs from base64 data.
                } else if (ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '+' or ch == '/' or ch == '=' then {
                    encoded.append_char(ch)
                } else {
                    invalid = true
                }
                k += 1
            }
        }
        cursor = line_stop + 1
    }
    if invalid or not done then {
        return Option.none
    }
    when base64.decode(encoded.to_string()) is {
        Result.ok(value: data) => {
            return Option.some(value: PemBlock(block_type: block_type, headers: headers, data: data))
        }
        Result.error(problem: e) => {
            return Option.none
        }
    }
}
