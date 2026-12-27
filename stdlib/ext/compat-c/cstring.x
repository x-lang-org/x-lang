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
    // Codes 0..11 are the X ErrorKind codes returned by errors.kind_code and
    // keep their X ErrorKind descriptions (the historical contract).  Codes
    // above 11 use the portable POSIX/Linux errno numbering exported by
    // cerrno (messages are implementation-defined in ISO C; the English POSIX
    // table is used consistently across platforms).
    if code <= 11 then {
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
    if code == 12 then { return "Cannot allocate memory" }
    if code == 13 then { return "Permission denied" }
    if code == 14 then { return "Bad address" }
    if code == 15 then { return "Block device required" }
    if code == 16 then { return "Device or resource busy" }
    if code == 17 then { return "File exists" }
    if code == 18 then { return "Invalid cross-device link" }
    if code == 19 then { return "No such device" }
    if code == 20 then { return "Not a directory" }
    if code == 21 then { return "Is a directory" }
    if code == 22 then { return "Invalid argument" }
    if code == 23 then { return "Too many open files in system" }
    if code == 24 then { return "Too many open files" }
    if code == 25 then { return "Inappropriate ioctl for device" }
    if code == 26 then { return "Text file busy" }
    if code == 27 then { return "File too large" }
    if code == 28 then { return "No space left on device" }
    if code == 29 then { return "Illegal seek" }
    if code == 30 then { return "Read-only file system" }
    if code == 31 then { return "Too many links" }
    if code == 32 then { return "Broken pipe" }
    if code == 33 then { return "Numerical argument out of domain" }
    if code == 34 then { return "Numerical result out of range" }
    if code == 35 then { return "Resource deadlock avoided" }
    if code == 36 then { return "File name too long" }
    if code == 37 then { return "No locks available" }
    if code == 38 then { return "Function not implemented" }
    if code == 39 then { return "Directory not empty" }
    if code == 40 then { return "Too many levels of symbolic links" }
    if code == 42 then { return "No message of desired type" }
    if code == 43 then { return "Identifier removed" }
    if code == 44 then { return "Channel number out of range" }
    if code == 45 then { return "Level 2 not synchronized" }
    if code == 46 then { return "Level 3 halted" }
    if code == 47 then { return "Level 3 reset" }
    if code == 48 then { return "Link number out of range" }
    if code == 49 then { return "Protocol driver not attached" }
    if code == 50 then { return "No CSI structure available" }
    if code == 51 then { return "Level 2 halted" }
    if code == 52 then { return "Invalid exchange" }
    if code == 53 then { return "Invalid request descriptor" }
    if code == 54 then { return "Exchange full" }
    if code == 55 then { return "No anode" }
    if code == 56 then { return "Invalid request code" }
    if code == 57 then { return "Invalid slot" }
    if code == 59 then { return "Bad font file format" }
    if code == 60 then { return "Device not a stream" }
    if code == 61 then { return "No data available" }
    if code == 62 then { return "Timer expired" }
    if code == 63 then { return "Out of streams resources" }
    if code == 64 then { return "Machine is not on the network" }
    if code == 65 then { return "Package not installed" }
    if code == 66 then { return "Object is remote" }
    if code == 67 then { return "Link has been severed" }
    if code == 68 then { return "Advertise error" }
    if code == 69 then { return "Srmount error" }
    if code == 70 then { return "Communication error on send" }
    if code == 71 then { return "Protocol error" }
    if code == 72 then { return "Multihop attempted" }
    if code == 73 then { return "RFS specific error" }
    if code == 74 then { return "Bad message" }
    if code == 75 then { return "Value too large for defined data type" }
    if code == 76 then { return "Name not unique on network" }
    if code == 77 then { return "File descriptor in bad state" }
    if code == 78 then { return "Remote address changed" }
    if code == 79 then { return "Can not access a needed shared library" }
    if code == 80 then { return "Accessing a corrupted shared library" }
    if code == 81 then { return ".lib section in a.out corrupted" }
    if code == 82 then { return "Attempting to link in too many shared libraries" }
    if code == 83 then { return "Cannot exec a shared library directly" }
    if code == 84 then { return "Invalid or incomplete multibyte or wide character" }
    if code == 85 then { return "Interrupted system call should be restarted" }
    if code == 86 then { return "Streams pipe error" }
    if code == 87 then { return "Too many users" }
    if code == 88 then { return "Socket operation on non-socket" }
    if code == 89 then { return "Destination address required" }
    if code == 90 then { return "Message too long" }
    if code == 91 then { return "Protocol wrong type for socket" }
    if code == 92 then { return "Protocol not available" }
    if code == 93 then { return "Protocol not supported" }
    if code == 94 then { return "Socket type not supported" }
    if code == 95 then { return "Operation not supported" }
    if code == 96 then { return "Protocol family not supported" }
    if code == 97 then { return "Address family not supported by protocol" }
    if code == 98 then { return "Address already in use" }
    if code == 99 then { return "Cannot assign requested address" }
    if code == 100 then { return "Network is down" }
    if code == 101 then { return "Network is unreachable" }
    if code == 102 then { return "Network dropped connection on reset" }
    if code == 103 then { return "Software caused connection abort" }
    if code == 104 then { return "Connection reset by peer" }
    if code == 105 then { return "No buffer space available" }
    if code == 106 then { return "Transport endpoint is already connected" }
    if code == 107 then { return "Transport endpoint is not connected" }
    if code == 108 then { return "Cannot send after transport endpoint shutdown" }
    if code == 109 then { return "Too many references: cannot splice" }
    if code == 110 then { return "Connection timed out" }
    if code == 111 then { return "Connection refused" }
    if code == 112 then { return "Host is down" }
    if code == 113 then { return "No route to host" }
    if code == 114 then { return "Operation already in progress" }
    if code == 115 then { return "Operation now in progress" }
    if code == 116 then { return "Stale file handle" }
    if code == 117 then { return "Structure needs cleaning" }
    if code == 118 then { return "Not a XENIX named type file" }
    if code == 119 then { return "No XENIX semaphores available" }
    if code == 120 then { return "Is a named type file" }
    if code == 121 then { return "Remote I/O error" }
    if code == 122 then { return "Disk quota exceeded" }
    if code == 123 then { return "No medium found" }
    if code == 124 then { return "Wrong medium type" }
    if code == 125 then { return "Operation canceled" }
    if code == 126 then { return "Required key not available" }
    if code == 127 then { return "Key has expired" }
    if code == 128 then { return "Key has been revoked" }
    if code == 129 then { return "Key was rejected by service" }
    if code == 130 then { return "Owner died" }
    if code == 131 then { return "State not recoverable" }
    if code == 132 then { return "Operation not possible due to RF-kill" }
    if code == 133 then { return "Memory page has hardware error" }
    if code < 0 or code > 133 then {
        return "Unknown error " + string(code)
    }
    return "Unknown error " + string(code)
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
