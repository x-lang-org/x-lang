// X standard library: NUL-terminated C strings (module cstr)
//
// Rust's CStr / CString are borrowed/owned NUL-terminated byte sequences.
// X represents them as Bytes whose final byte is NUL (0x00); CStr is a view
// alias for the same representation.  Validation helpers report interior NUL
// bytes and missing terminators with the CStrError choice, and conversion
// helpers strip or retain the terminator for interoperability with the bytes,
// utf8 and errors modules.

module cstr

import bytes
import errors
import utf8

alias CStr = Bytes
alias CString = Bytes
alias FromBytesWithNulError = CStrError
alias FromBytesUntilNulError = CStrError
alias FromVecWithNulError = CStrError
alias IntoStringError = Error
alias NulError = Error

choice CStrError {
    interior_nul,
    not_nul_terminated,
}

function cstr_error_text(problem: CStrError) -> string {
    when problem is {
        CStrError.interior_nul => { return "interior NUL byte" }
        CStrError.not_nul_terminated => { return "missing trailing NUL byte" }
    }
}

function cstr_has_interior_nul(data: Bytes) -> boolean {
    let size = bytes.length(data)
    let mutable index = 0
    while index < size {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => {
                if value == 0 then { return true }
            }
            Option.none => {}
        }
        index += 1
    }
    return false
}

function cstr_new(data: Bytes) -> Result<Bytes, CStrError> {
    if cstr_has_interior_nul(data) then {
        return Result.error(problem: CStrError.interior_nul)
    }
    let out = bytes.copy(data)
    bytes.append(out, 0)
    return Result.ok(value: out)
}

function cstr_new_text(text: string) -> Result<Bytes, CStrError> {
    return cstr_new(bytes.from_string(text))
}

function cstr_from_bytes_with_nul(data: Bytes) -> Result<Bytes, CStrError> {
    let size = bytes.length(data)
    if size == 0 then {
        return Result.error(problem: CStrError.not_nul_terminated)
    }
    let last = bytes.get(data, size - 1)
    when last is {
        Option.some(value: value) => {
            if value != 0 then { return Result.error(problem: CStrError.not_nul_terminated) }
        }
        Option.none => { return Result.error(problem: CStrError.not_nul_terminated) }
    }
    let mutable index = 0
    while index < size - 1 {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => {
                if value == 0 then { return Result.error(problem: CStrError.interior_nul) }
            }
            Option.none => {}
        }
        index += 1
    }
    return Result.ok(value: bytes.copy(data))
}

function cstr_from_vec_with_nul(data: Bytes) -> Result<Bytes, CStrError> {
    return cstr_from_bytes_with_nul(data)
}

function cstr_from_vec_with_nul_unchecked(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function cstr_from_bytes_with_nul_unchecked(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function cstr_from_bytes_until_nul(data: Bytes) -> Result<Bytes, CStrError> {
    let found = bytes.index_byte(data, 0)
    when found is {
        Option.some(value: index) => {
            return Result.ok(value: bytes.slice(data, 0, index + 1))
        }
        Option.none => {
            return Result.error(problem: CStrError.not_nul_terminated)
        }
    }
}

function cstr_content_end(data: Bytes) -> integer {
    let size = bytes.length(data)
    let mutable index = 0
    while index < size {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => {
                if value == 0 then { return index }
            }
            Option.none => {}
        }
        index += 1
    }
    return size
}

function cstr_to_bytes(data: Bytes) -> Bytes {
    let end = cstr_content_end(data)
    return bytes.slice(data, 0, end)
}

function cstr_to_bytes_with_nul(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function cstr_as_bytes(data: Bytes) -> Bytes {
    return cstr_to_bytes(data)
}

function cstr_as_bytes_with_nul(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function cstr_as_c_str(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function cstr_into_bytes(data: Bytes) -> Bytes {
    return cstr_to_bytes(data)
}

function cstr_into_bytes_with_nul(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function cstr_into_boxed_c_str(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function cstr_into_c_string(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function cstr_count_bytes(data: Bytes) -> integer {
    return cstr_content_end(data)
}

function cstr_is_empty(data: Bytes) -> boolean {
    return cstr_content_end(data) == 0
}

function cstr_bytes(data: Bytes) -> [integer] {
    let end = cstr_content_end(data)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < end {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => { out.push(value) }
            Option.none => {}
        }
        index += 1
    }
    return out
}

function cstr_to_string(data: Bytes) -> Result<string, Error> {
    return bytes.to_string(cstr_to_bytes(data))
}

function cstr_to_str(data: Bytes) -> Result<string, Error> {
    return bytes.to_string(cstr_to_bytes(data))
}

function cstr_to_string_lossy(data: Bytes) -> string {
    let end = cstr_content_end(data)
    let content = bytes.slice(data, 0, end)
    return utf8.to_valid_string(content)
}

function cstr_display(data: Bytes) -> string {
    return cstr_to_string_lossy(data)
}

function cstr_nul_position(data: Bytes) -> Option<integer> {
    return bytes.index_byte(data, 0)
}

function cstr_into_string(data: Bytes) -> Result<string, Error> {
    return cstr_to_string(data)
}
