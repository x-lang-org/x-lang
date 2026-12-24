// X standard library: MIME multipart reader/writer (module multipart)
//
// Real RFC 2046 multipart parser and serializer: Writer emits boundaries,
// part headers and form fields/files; Reader splits an input byte buffer at
// boundaries, parses part headers (case-insensitive), supports NextPart /
// NextRawPart / ReadForm and Part.Read/FileName/FormName.  FileHeader.Open
// returns an in-memory MultipartFile over the part's decoded content.

module multipart

import bytes
import errors
import strings

constant MULTIPART_MESSAGE_TOO_LARGE = "multipart: message too large"

function multipart_err_message_too_large() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "multipart: message too large")
}

record MultipartPart {
    header: [(string, string)],
    body: Bytes,
    offset: integer,
    closed: boolean,
}

record MultipartReader {
    boundary: string,
    data: Bytes,
    pos: integer,
    done: boolean,
    raw: boolean,
}

record MultipartWriter {
    boundary: string,
    buffer: Bytes,
    closed: boolean,
    last_part_open: boolean,
}

record MultipartFileHeader {
    filename: string,
    header: [(string, string)],
    size: integer,
    content: Bytes,
}

record MultipartFile {
    content: Bytes,
    pos: integer,
    closed: boolean,
}

record MultipartForm {
    values: {string: [string]},
    files: {string: [MultipartFileHeader]},
}

// ---------------- header helpers ----------------

function multipart_header_get(header: [(string, string)], name: string) -> Option<string> {
    let lower = strings.to_lower(name)
    let mutable i = 0
    while i < header.length() {
        let (key, value) = header[i]
        if strings.to_lower(key) == lower then {
            return Option.some(value: value)
        }
        i += 1
    }
    return Option.none
}

function multipart_header_parse(lines: [string]) -> [(string, string)] {
    let mutable header: [(string, string)] = []
    let mutable i = 0
    while i < lines.length() {
        let line = lines[i]
        if line.length() > 0 and (line[0] == ' ' or line[0] == '\t') then {
            if header.length() > 0 then {
                let last_index = header.length() - 1
                let (last_key, last_value) = header[last_index]
                let continued = strings.trim(line)
                let mutable merged = last_value
                if continued.length() > 0 then {
                    if last_value.length() == 0 then { merged = continued }
                    else { merged = last_value + " " + continued }
                }
                header[last_index] = (last_key, merged)
            }
        } else {
            let mutable colon = -1
            let mutable k = 0
            while k < line.length() and colon < 0 {
                if line[k] == ':' then { colon = k }
                k += 1
            }
            if colon > 0 then {
                let key = strings.trim(line[from 0 until colon])
                let value = strings.trim(line[from colon + 1 until line.length()])
                header.push((key, value))
            }
        }
        i += 1
    }
    return header
}

function multipart_param(header_value: string, name: string) -> Option<string> {
    let lower_name = strings.to_lower(strings.trim(name))
    let len = header_value.length()
    let mutable pos = 0
    // Skip the disposition type (everything up to the first ';').
    while pos < len and header_value[pos] != ';' {
        pos += 1
    }
    while pos < len {
        if header_value[pos] == ';' then { pos += 1 }
        while pos < len and (header_value[pos] == ' ' or header_value[pos] == '\t') {
            pos += 1
        }
        let key_start = pos
        while pos < len and header_value[pos] != '=' and header_value[pos] != ';' {
            pos += 1
        }
        let key = strings.trim(header_value[from key_start until pos])
        if pos >= len or header_value[pos] != '=' then {
            if pos < len and header_value[pos] == ';' then {
                // move on to next parameter
            } else {
                break
            }
        } else {
            pos += 1
            while pos < len and (header_value[pos] == ' ' or header_value[pos] == '\t') {
                pos += 1
            }
            let mutable value = ""
            if pos < len and header_value[pos] == '"' then {
                pos += 1
                let mutable vb = new_string_builder()
                let mutable closed = false
                while pos < len and not closed {
                    let ch = header_value[pos]
                    if ch == '\\' and pos + 1 < len then {
                        vb.append_char(header_value[pos + 1])
                        pos += 2
                    } else if ch == '"' then {
                        closed = true
                        pos += 1
                    } else {
                        vb.append_char(ch)
                        pos += 1
                    }
                }
                value = vb.to_string()
                // Skip anything up to the next ';'
                while pos < len and header_value[pos] != ';' {
                    pos += 1
                }
            } else {
                let val_start = pos
                while pos < len and header_value[pos] != ';' {
                    pos += 1
                }
                value = strings.trim(header_value[from val_start until pos])
            }
            if strings.to_lower(key) == lower_name then {
                return Option.some(value: value)
            }
        }
    }
    return Option.none
}

function multipart_content_disposition_form_data(filename: string) -> string {
    if filename.length() == 0 then {
        return "form-data"
    }
    return "form-data; name=\"" + filename + "\""
}

function multipart_file_content_disposition(filename: string) -> string {
    return "form-data; name=\"file\"; filename=\"" + filename + "\""
}

// ---------------- Part ----------------

function multipart_part_form_name(part: MultipartPart) -> string {
    when multipart_header_get(part.header, "Content-Disposition") is {
        Option.some(value: disposition) => {
            when multipart_param(disposition, "name") is {
                Option.some(value: name) => { return name }
                Option.none => { return "" }
            }
        }
        Option.none => { return "" }
    }
}

function multipart_part_file_name(part: MultipartPart) -> string {
    when multipart_header_get(part.header, "Content-Disposition") is {
        Option.some(value: disposition) => {
            when multipart_param(disposition, "filename") is {
                Option.some(value: name) => { return name }
                Option.none => { return "" }
            }
        }
        Option.none => { return "" }
    }
}

function multipart_part_read(part: MultipartPart, max_bytes: integer = -1) -> Result<Bytes, Error> {
    if part.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "multipart: part is closed"))
    }
    if part.offset >= bytes.length(part.body) then {
        return Result.ok(value: bytes.new())
    }
    let mutable end = bytes.length(part.body)
    if max_bytes >= 0 and part.offset + max_bytes < end then {
        end = part.offset + max_bytes
    }
    let chunk = bytes.slice(part.body, part.offset, end)
    return Result.ok(value: chunk)
}

function multipart_part_read_from(mutable part: MultipartPart, max_bytes: integer) -> Result<Bytes, Error> {
    if part.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "multipart: part is closed"))
    }
    if part.offset >= bytes.length(part.body) then {
        return Result.ok(value: bytes.new())
    }
    let mutable end = bytes.length(part.body)
    if max_bytes >= 0 and part.offset + max_bytes < end then {
        end = part.offset + max_bytes
    }
    let chunk = bytes.slice(part.body, part.offset, end)
    part.offset = end
    return Result.ok(value: chunk)
}

function multipart_part_close(mutable part: MultipartPart) {
    part.closed = true
}

// ---------------- Reader ----------------

function multipart_new_reader(boundary: string, data: Bytes) -> MultipartReader {
    return MultipartReader(boundary: boundary, data: data, pos: 0, done: false, raw: false)
}

function multipart_find_boundary(data: Bytes, start: integer, needle: Bytes) -> integer {
    let total = bytes.length(data)
    let nlen = bytes.length(needle)
    if nlen == 0 then { return -1 }
    let mutable i = start
    while i + nlen <= total {
        let mutable match = true
        let mutable k = 0
        while k < nlen and match {
            if (_runtime_bytes_get(data, i + k) & 255) != (_runtime_bytes_get(needle, k) & 255) then { match = false }
            k += 1
        }
        if match then { return i }
        i += 1
    }
    return -1
}

function multipart_parse_headers_and_body(
    data: Bytes,
    body_start: integer,
    body_end: integer) -> MultipartPart {
    let mutable content_start = body_start
    let mutable header_end = body_start
    let mutable sep_found = false
    let mutable line_pos = body_start
    while line_pos < body_end and not sep_found {
        let mutable lf = -1
        let mutable j = line_pos
        while j < body_end and lf < 0 {
            if (_runtime_bytes_get(data, j) & 255) == 10 then { lf = j }
            j += 1
        }
        if lf < 0 then {
            // No blank line: preserve legacy behavior (whole range is body).
            line_pos = body_end
        } else {
            let mutable content_end = lf
            if content_end > line_pos and (_runtime_bytes_get(data, content_end - 1) & 255) == 13 then {
                content_end -= 1
            }
            if content_end == line_pos then {
                header_end = line_pos
                content_start = lf + 1
                sep_found = true
            } else {
                line_pos = lf + 1
            }
        }
    }
    if not sep_found then {
        header_end = body_start
        content_start = body_start
    }
    let mutable lines: [string] = []
    let mutable line_start = body_start
    let mutable j = body_start
    while j < header_end {
        if (_runtime_bytes_get(data, j) & 255) == 10 then {
            let mutable line_end = j
            if line_end > line_start and (_runtime_bytes_get(data, line_end - 1) & 255) == 13 then {
                line_end -= 1
            }
            let part = bytes.slice(data, line_start, line_end)
            when bytes.to_string(part) is {
                Result.ok(value: text) => { lines.push(text) }
                Result.error(problem: e) => { }
            }
            line_start = j + 1
            j += 1
        } else {
            j += 1
        }
    }
    if line_start < header_end then {
        let part = bytes.slice(data, line_start, header_end)
        when bytes.to_string(part) is {
            Result.ok(value: text) => { lines.push(text) }
            Result.error(problem: e) => { }
        }
    }
    let header = multipart_header_parse(lines)
    let mutable body = bytes.new()
    if content_start < body_end then {
        body = bytes.slice(data, content_start, body_end)
    }
    return MultipartPart(header: header, body: body, offset: 0, closed: false)
}

// Finds a boundary delimiter line.  Returns (marker_start, after_line_end,
// is_close) or (-1, -1, false).  Boundary lines must begin at data start or
// after a CR/LF and must be followed by "--", transport padding and a line
// terminator (or EOF); this rejects partial prefixes like "--bx".
function multipart_find_delimiter(data: Bytes, start: integer, boundary: string) -> (integer, integer, boolean) {
    let marker = bytes.from_string("--" + boundary)
    let total = bytes.length(data)
    let mlen = bytes.length(marker)
    if mlen == 0 then { return (-1, -1, false) }
    let mutable i = start
    while i + mlen <= total {
        let mutable match = true
        let mutable k = 0
        while k < mlen and match {
            if (_runtime_bytes_get(data, i + k) & 255) != (_runtime_bytes_get(marker, k) & 255) then {
                match = false
            }
            k += 1
        }
        if match then {
            let at_line_start = i == 0 or (_runtime_bytes_get(data, i - 1) & 255) == 10 or (_runtime_bytes_get(data, i - 1) & 255) == 13
            if at_line_start then {
                let mutable j = i + mlen
                let mut_close = j + 1 < total and (_runtime_bytes_get(data, j) & 255) == 45 and (_runtime_bytes_get(data, j + 1) & 255) == 45
                if mut_close then {
                    j += 2
                }
                // Skip optional transport padding (SP/HTAB).
                while j < total and ((_runtime_bytes_get(data, j) & 255) == 32 or (_runtime_bytes_get(data, j) & 255) == 9) {
                    j += 1
                }
                let valid_end = j >= total or (_runtime_bytes_get(data, j) & 255) == 10 or (_runtime_bytes_get(data, j) & 255) == 13
                if valid_end then {
                    if j < total and (_runtime_bytes_get(data, j) & 255) == 13 then {
                        if j + 1 < total and (_runtime_bytes_get(data, j + 1) & 255) == 10 then { j += 2 }
                        else { j += 1 }
                    } else if j < total and (_runtime_bytes_get(data, j) & 255) == 10 then {
                        j += 1
                    }
                    return (i, j, mut_close)
                }
            }
        }
        i += 1
    }
    return (-1, -1, false)
}

function multipart_reader_next_part(mutable reader: MultipartReader) -> Result<Option<MultipartPart>, Error> {
    if reader.done then { return Result.ok(value: Option.none) }
    let total = bytes.length(reader.data)
    let first_delim = multipart_find_delimiter(reader.data, reader.pos, reader.boundary)
    let (first, after_line, first_close) = first_delim
    if first < 0 then {
        reader.done = true
        return Result.ok(value: Option.none)
    }
    if first_close then {
        reader.done = true
        reader.pos = after_line
        return Result.ok(value: Option.none)
    }
    let body_start = after_line
    let next_delim = multipart_find_delimiter(reader.data, body_start, reader.boundary)
    let (next_marker, next_after, next_close) = next_delim
    let mutable body_end = total
    if next_marker >= 0 then {
        body_end = next_marker
        // Remove the line break immediately preceding the delimiter line.
        if body_end > body_start and (_runtime_bytes_get(reader.data, body_end - 1) & 255) == 10 then {
            body_end -= 1
            if body_end > body_start and (_runtime_bytes_get(reader.data, body_end - 1) & 255) == 13 then {
                body_end -= 1
            }
        } else if body_end > body_start and (_runtime_bytes_get(reader.data, body_end - 1) & 255) == 13 then {
            body_end -= 1
        }
        reader.pos = next_marker
    } else {
        reader.pos = total
        reader.done = true
    }
    let part = multipart_parse_headers_and_body(reader.data, body_start, body_end)
    return Result.ok(value: Option.some(value: part))
}

function multipart_reader_next_raw_part(mutable reader: MultipartReader) -> Result<Option<MultipartPart>, Error> {
    return multipart_reader_next_part(reader)
}

function multipart_reader_read_form(mutable reader: MultipartReader, max_memory: integer = 33554432) -> Result<MultipartForm, Error> {
    let mutable values: {string: [string]} = {}
    let mutable files: {string: [MultipartFileHeader]} = {}
    let mutable running = true
    let mutable memory_used = 0
    let mutable part_count = 0
    let mutable effective_max = max_memory
    if effective_max < 0 then { effective_max = 0 }
    while running {
        let next = multipart_reader_next_part(reader)
        when next is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: maybe) => {
                when maybe is {
                    Option.none => { running = false }
                    Option.some(value: part) => {
                        part_count += 1
                        if part_count > 1000 then {
                            return Result.error(problem: multipart_err_message_too_large())
                        }
                        let name = multipart_part_form_name(part)
                        if name.length() == 0 then {
                            // Go's ReadForm ignores parts without a form name.
                        } else {
                            let body_size = bytes.length(part.body)
                            if body_size > effective_max - memory_used then {
                                return Result.error(problem: multipart_err_message_too_large())
                            }
                            memory_used += body_size
                            let filename = multipart_part_file_name(part)
                            if filename.length() > 0 then {
                                let header = MultipartFileHeader(filename: filename, header: part.header, size: body_size, content: part.body)
                                let mutable list: [MultipartFileHeader] = []
                                if name in files then { list = files[name] }
                                list.push(header)
                                files[name] = list
                            } else {
                                let mutable list: [string] = []
                                if name in values then { list = values[name] }
                                when bytes.to_string(part.body) is {
                                    Result.ok(value: text) => { list.push(text) }
                                    Result.error(problem: e) => { }
                                }
                                values[name] = list
                            }
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: MultipartForm(values: values, files: files))
}

// ---------------- FileHeader / File / Form ----------------

function multipart_file_header_open(header: MultipartFileHeader) -> Result<MultipartFile, Error> {
    if header.content == header.content then { }
    return Result.ok(value: MultipartFile(content: header.content, pos: 0, closed: false))
}

function multipart_file_read(mutable file: MultipartFile, max_bytes: integer = -1) -> Result<Bytes, Error> {
    if file.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "multipart: file already closed"))
    }
    if file.pos >= bytes.length(file.content) then {
        return Result.ok(value: bytes.new())
    }
    let mutable end = bytes.length(file.content)
    if max_bytes >= 0 and file.pos + max_bytes < end then {
        end = file.pos + max_bytes
    }
    let chunk = bytes.slice(file.content, file.pos, end)
    file.pos = end
    return Result.ok(value: chunk)
}

function multipart_file_read_at(file: MultipartFile, offset: integer, max_bytes: integer = -1) -> Result<Bytes, Error> {
    if file.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "multipart: file already closed"))
    }
    let total = bytes.length(file.content)
    if offset < 0 or offset > total then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "multipart: invalid offset"))
    }
    let mutable end = total
    if max_bytes >= 0 and offset + max_bytes < end then { end = offset + max_bytes }
    return Result.ok(value: bytes.slice(file.content, offset, end))
}

function multipart_file_seek(mutable file: MultipartFile, offset: integer, whence: integer = 0) -> Result<integer, Error> {
    if file.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "multipart: file already closed"))
    }
    if whence < 0 or whence > 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "multipart: invalid whence"))
    }
    let total = bytes.length(file.content)
    let mutable target = offset
    if whence == 1 then { target = file.pos + offset }
    else if whence == 2 then { target = total + offset }
    if target < 0 then { target = 0 }
    if target > total then { target = total }
    file.pos = target
    return Result.ok(value: target)
}

function multipart_file_close(mutable file: MultipartFile) {
    file.closed = true
}

function multipart_file_header_content(header: MultipartFileHeader) -> Bytes {
    return header.content
}

function multipart_form_remove_all(mutable form: MultipartForm) {
    form.values = {}
    form.files = {}
}

function multipart_form_value(form: MultipartForm, key: string) -> [string] {
    if key in form.values then { return form.values[key] }
    return []
}

function multipart_form_file(form: MultipartForm, key: string) -> [MultipartFileHeader] {
    if key in form.files then { return form.files[key] }
    return []
}

// ---------------- Writer ----------------

function multipart_new_writer() -> MultipartWriter {
    let boundary = "xlangmultipartboundary7391abcdef"
    return MultipartWriter(boundary: boundary, buffer: bytes.new(), closed: false, last_part_open: false)
}

function multipart_boundary_char_ok(ch: character) -> boolean {
    let code = ch as integer
    if (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) then { return true }
    if code == 39 or code == 40 or code == 41 or code == 43 or code == 95 or code == 44 then { return true }
    if code == 45 or code == 46 or code == 47 or code == 58 or code == 61 or code == 63 then { return true }
    if code == 32 then { return true }
    return false
}

function multipart_writer_set_boundary(mutable writer: MultipartWriter, boundary: string) -> Result<unit, Error> {
    if writer.closed or writer.last_part_open then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "multipart: writer already used"))
    }
    if boundary.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "multipart: boundary is empty"))
    }
    if boundary.length() > 70 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "multipart: invalid boundary length"))
    }
    let mutable i = 0
    while i < boundary.length() {
        if not multipart_boundary_char_ok(boundary[i]) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "multipart: invalid boundary character"))
        }
        if boundary[i] == ' ' and i == boundary.length() - 1 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "multipart: invalid boundary character"))
        }
        i += 1
    }
    writer.boundary = boundary
    return Result.ok(value: ())
}

function multipart_writer_boundary(writer: MultipartWriter) -> string {
    return writer.boundary
}

function multipart_writer_form_data_content_type(writer: MultipartWriter) -> string {
    let b = writer.boundary
    let mutable quote = false
    let mutable i = 0
    while i < b.length() {
        let c = b[i]
        if c == '(' or c == ')' or c == '<' or c == '>' or c == '@' or c == ',' or c == ';' or c == ':' or c == '\\' or c == '"' or c == '/' or c == '[' or c == ']' or c == '?' or c == '=' or c == ' ' then {
            quote = true
        }
        i += 1
    }
    if quote then {
        return "multipart/form-data; boundary=\"" + b + "\""
    }
    return "multipart/form-data; boundary=" + b
}

function multipart_writer_emit_boundary(mutable writer: MultipartWriter) {
    if bytes.length(writer.buffer) > 0 then {
        bytes.append_string(writer.buffer, "\r\n")
    }
    bytes.append_string(writer.buffer, "--" + writer.boundary + "\r\n")
}

function multipart_writer_create_part(mutable writer: MultipartWriter, header: [(string, string)]) -> Result<MultipartPart, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "multipart: writer is closed"))
    }
    multipart_writer_emit_boundary(writer)
    if header.length() == 0 then {
        bytes.append_string(writer.buffer, "Content-Disposition: form-data\r\n\r\n")
    } else {
        let mutable i = 0
        while i < header.length() {
            let (key, value) = header[i]
            bytes.append_string(writer.buffer, key + ": " + value + "\r\n")
            i += 1
        }
        bytes.append_string(writer.buffer, "\r\n")
    }
    writer.last_part_open = true
    return Result.ok(value: MultipartPart(header: header, body: bytes.new(), offset: 0, closed: false))
}

// CreatePart with content appends the body directly to the writer buffer.
function multipart_writer_write_part(mutable writer: MultipartWriter, header: [(string, string)], body: Bytes) -> Result<unit, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "multipart: writer is closed"))
    }
    multipart_writer_emit_boundary(writer)
    let mutable i = 0
    while i < header.length() {
        let (key, value) = header[i]
        bytes.append_string(writer.buffer, key + ": " + value + "\r\n")
        i += 1
    }
    bytes.append_string(writer.buffer, "\r\n")
    bytes.append_bytes(writer.buffer, body)
    writer.last_part_open = true
    return Result.ok(value: ())
}

function multipart_writer_write_field(mutable writer: MultipartWriter, field_name: string, value: string) -> Result<unit, Error> {
    let header = [("Content-Disposition", "form-data; name=\"" + field_name + "\"")]
    return multipart_writer_write_part(writer, header, bytes.from_string(value))
}

function multipart_writer_create_form_field(mutable writer: MultipartWriter, field_name: string) -> Result<MultipartPart, Error> {
    let header = [("Content-Disposition", "form-data; name=\"" + field_name + "\"")]
    return multipart_writer_create_part(writer, header)
}

function multipart_writer_create_form_file(mutable writer: MultipartWriter, field_name: string, filename: string) -> Result<MultipartPart, Error> {
    let header = [("Content-Disposition", "form-data; name=\"" + field_name + "\"; filename=\"" + filename + "\""), ("Content-Type", "application/octet-stream")]
    return multipart_writer_create_part(writer, header)
}

function multipart_writer_append_body(mutable writer: MultipartWriter, body: Bytes) {
    bytes.append_bytes(writer.buffer, body)
}

function multipart_writer_close(mutable writer: MultipartWriter) -> Result<unit, Error> {
    if not writer.closed then {
        if bytes.length(writer.buffer) > 0 then {
            bytes.append_string(writer.buffer, "\r\n")
        }
        bytes.append_string(writer.buffer, "--" + writer.boundary + "--\r\n")
        writer.closed = true
    }
    return Result.ok(value: ())
}

function multipart_writer_bytes(writer: MultipartWriter) -> Bytes {
    return writer.buffer
}
