// X standard library: C <string.h> helpers not covered by core strings/bytes
// (module cstring)
//
// X strings count Unicode scalars and are immutable; byte-oriented operations
// stay in bytes.  These functions model the C bounded-string and search
// routines over X strings/Bytes with explicit length arguments.

module cstring

import bytes
import errors
import strings

// memccpy: copies bytes from source into destination up to and including the
// stop byte.  Returns Some(count) if the stop byte was copied, otherwise
// copies everything (up to the shorter length) and returns none.
function cstring_memccpy(destination: Bytes, source: Bytes, stop: integer) -> Option<integer> {
    let src_length = bytes.length(source)
    let dst_length = bytes.length(destination)
    let mutable limit = src_length
    if dst_length < limit then {
        limit = dst_length
    }
    let mutable i = 0
    while i < limit {
        let value = bytes.get(source, i)
        when value is {
            Option.some(value: byte) => {
                bytes.set(destination, i, byte)
                if byte == stop then {
                    return Option.some(value: i + 1)
                }
            }
            Option.none => { break }
        }
        i += 1
    }
    return Option.none
}

// strspn: length of the initial prefix consisting only of characters in accept.
function cstring_strspn(text: string, accept: string) -> integer {
    let mutable i = 0
    let n = text.length()
    while i < n and strings.contains_char(accept, text[i]) {
        i += 1
    }
    return i
}

// strcspn: length of the initial prefix containing no character from reject.
function cstring_strcspn(text: string, reject: string) -> integer {
    let found = strings.index_any(text, reject)
    when found is {
        Option.some(value: at) => { return at }
        Option.none => { return text.length() }
    }
}

// strncpy: takes the first count scalars of text, padding with NUL scalar
// '\0' when shorter (C strncpy zero-fill semantics).
function cstring_strncpy(text: string, count: integer) -> string {
    if count <= 0 then {
        return ""
    }
    let n = text.length()
    if n >= count then {
        return text[from 0 until count]
    }
    let mutable out = new_string_builder()
    out.append(text)
    let mutable i = n
    while i < count {
        out.append_char('\0')
        i += 1
    }
    return out.to_string()
}

// strndup: returns a fresh string of at most count leading scalars.
function cstring_strndup(text: string, count: integer) -> string {
    if count <= 0 then {
        return ""
    }
    let n = text.length()
    if n <= count then {
        return strings.clone(text)
    }
    return text[from 0 until count]
}

// strnlen: length of text bounded by maxsize.
function cstring_strnlen(text: string, maxsize: integer) -> integer {
    if maxsize <= 0 then {
        return 0
    }
    let n = text.length()
    if n < maxsize then {
        return n
    }
    return maxsize
}

// strncmp: compares at most count scalars; returns -1, 0 or 1.
function cstring_strncmp(a: string, b: string, count: integer) -> integer {
    if count <= 0 then {
        return 0
    }
    let left = cstring_strndup(a, count)
    let right = cstring_strndup(b, count)
    return strings.compare(left, right)
}

// strncat: appends at most count scalars of suffix to text.
function cstring_strncat(text: string, suffix: string, count: integer) -> string {
    if count <= 0 then {
        return strings.clone(text)
    }
    return text + cstring_strndup(suffix, count)
}

// strcpy_s: copies source into destination of at most dst_size bytes,
// including the trailing NUL.  Returns the number of characters copied.
function cstring_strcpy_s(destination: Bytes, dst_size: integer, source: string) -> Result<integer, Error> {
    if dst_size <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstring.strcpy_s: destination size is zero"))
    }
    let encoded = bytes.from_string(source)
    let source_length = bytes.length(encoded)
    if source_length + 1 > dst_size then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstring.strcpy_s: source does not fit destination"))
    }
    let existing = bytes.length(destination)
    if existing < dst_size then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstring.strcpy_s: destination capacity is smaller than dst_size"))
    }
    let mutable i = 0
    while i < source_length {
        let byte = bytes.get(encoded, i)
        when byte is {
            Option.some(value: b) => { bytes.set(destination, i, b) }
            Option.none => { }
        }
        i += 1
    }
    bytes.set(destination, source_length, 0)
    return Result.ok(value: source_length)
}

// strncpy_s: when count == -1 the entire source is copied (Annex K);
// otherwise at most count characters are copied.  Truncation (count < source
// length) is an out-of-range error per Annex K.
function cstring_strncpy_s(destination: Bytes, dst_size: integer, source: string, count: integer) -> Result<integer, Error> {
    if count < -1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstring.strncpy_s: invalid count"))
    }
    if count >= 0 and count < source.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstring.strncpy_s: source is longer than count"))
    }
    let mutable bounded = source
    if count != -1 then {
        bounded = cstring_strndup(source, count)
    }
    return cstring_strcpy_s(destination, dst_size, bounded)
}

function cstring_strnlen_s(text: string, maxsize: integer) -> integer {
    return cstring_strnlen(text, maxsize)
}

// strerror: returns a human-readable description of a C errno value or an X
// ErrorKind code.  Common C errno values use the portable POSIX numbering
// exported by cerrno; other small values fall back to the X ErrorKind table.
function cstring_strerror(code: integer) -> string {
    if code == 12 then { return "Cannot allocate memory" }
    if code == 13 then { return "Permission denied" }
    if code == 17 then { return "File exists" }
    if code == 18 then { return "Invalid cross-device link" }
    if code == 22 then { return "Invalid argument" }
    if code == 28 then { return "No space left on device" }
    if code == 32 then { return "Broken pipe" }
    if code == 33 then { return "Numerical argument out of domain" }
    if code == 34 then { return "Numerical result out of range" }
    if code == 75 then { return "Value too large for defined data type" }
    if code == 84 then { return "Invalid or incomplete multibyte or wide character" }
    if code > 11 then { return "Unknown error " + string(code) }
    let kind = errors.kind_from_code(code)
    when kind is {
        ErrorKind.not_found => { return "not found" }
        ErrorKind.permission_denied => { return "permission denied" }
        ErrorKind.already_exists => { return "already exists" }
        ErrorKind.invalid_input => { return "invalid input" }
        ErrorKind.invalid_data => { return "invalid data" }
        ErrorKind.out_of_range => { return "out of range" }
        ErrorKind.unsupported => { return "unsupported operation" }
        ErrorKind.interrupted => { return "interrupted" }
        ErrorKind.would_block => { return "operation would block" }
        ErrorKind.io_failure => { return "I/O failure" }
        ErrorKind.invalid_state => { return "invalid state" }
        ErrorKind.other => { return "error" }
    }
}

function cstring_strerror_s(code: integer, buffer_size: integer) -> string {
    let message = cstring_strerror(code)
    if buffer_size <= 0 then {
        return ""
    }
    if message.length() < buffer_size then {
        return message
    }
    return message[from 0 until buffer_size - 1]
}

function cstring_strerrorlen_s(code: integer) -> integer {
    return cstring_strerror(code).length()
}

// strncat_s: appends at most count scalars of suffix to the NUL-terminated
// content already in destination, checking dst_size (in bytes including NUL).
function cstring_strncat_s(destination: Bytes, dst_size: integer, suffix: string, count: integer) -> Result<integer, Error> {
    if dst_size <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstring.strncat_s: destination size is zero"))
    }
    // Annex K: count >= rsize_t(dst_size) is a runtime-constraint violation;
    // count == -1 means "use the full suffix".
    if count >= dst_size then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstring.strncat_s: count exceeds destination size"))
    }
    let base = bytes_to_text_prefix(destination)
    let mutable tail = suffix
    if count >= 0 and tail.length() > count then {
        tail = tail[from 0 until count]
    }
    let combined = base + tail
    return cstring_strcpy_s(destination, dst_size, combined)
}

function bytes_to_text_prefix(data: Bytes) -> string {
    let n = bytes.length(data)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < n {
        when bytes.get(data, i) is {
            Option.some(value: b) => {
                if b == 0 then {
                    break
                }
                out.append_byte(b)
            }
            Option.none => { break }
        }
        i += 1
    }
    return out.to_string()
}
