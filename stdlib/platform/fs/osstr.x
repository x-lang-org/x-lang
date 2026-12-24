// X standard library: platform-native OS strings (module osstr)
//
// Rust's OsStr / OsString carry platform-native encoded strings (arbitrary
// bytes on Unix, WTF-16 on Windows).  X's native string type is UTF-8, so this
// module models the encoded-byte view as Bytes: OsStr and OsString are
// capability aliases for Bytes and the helpers validate UTF-8 on demand,
// produce lossy text, and expose ASCII case folding and slicing.

module osstr

import bytes
import errors
import utf8

alias OsStr = Bytes
alias OsString = Bytes

function osstr_new(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function osstr_as_encoded_bytes(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function osstr_from_encoded_bytes_unchecked(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function osstr_into_encoded_bytes(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function osstr_as_os_str(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function osstr_to_os_string(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function osstr_into_os_string(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function osstr_into_boxed_os_str(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function osstr_split_at(data: Bytes, index: integer) -> (Bytes, Bytes) {
    let size = bytes.length(data)
    if index < 0 or index > size then {
        _runtime_fail("osstr.split_at: index out of range")
    }
    return (bytes.slice(data, 0, index), bytes.slice(data, index, size))
}

function osstr_split_at_checked(data: Bytes, index: integer) -> Option<(Bytes, Bytes)> {
    let size = bytes.length(data)
    if index < 0 or index > size then {
        return Option.none
    }
    return Option.some(value: (bytes.slice(data, 0, index), bytes.slice(data, index, size)))
}

function osstr_slice_encoded_bytes(data: Bytes, start: integer, end: integer) -> Bytes {
    return bytes.slice(data, start, end)
}

function osstr_to_str(data: Bytes) -> Result<string, Error> {
    return bytes.to_string(data)
}

function osstr_to_string_lossy(data: Bytes) -> string {
    return utf8.to_valid_string(data)
}

function osstr_display(data: Bytes) -> string {
    return osstr_to_string_lossy(data)
}

function osstr_into_string(data: Bytes) -> Result<string, Error> {
    return bytes.to_string(data)
}

function osstr_is_ascii(data: Bytes) -> boolean {
    let size = bytes.length(data)
    let mutable index = 0
    while index < size {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => {
                if value > 127 then { return false }
            }
            Option.none => {}
        }
        index += 1
    }
    return true
}

function osstr_eq_ignore_ascii_case(left: Bytes, right: Bytes) -> boolean {
    return bytes.equal_fold(left, right)
}
