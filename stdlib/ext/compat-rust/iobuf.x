// X standard library: vectored I/O slice views (module iobuf)
//
// Rust's IoSlice / IoSliceMut are borrowed views over byte buffers used for
// vectored reads and writes.  X represents byte buffers with Bytes, so IoSlice
// and IoSliceMut are capability aliases for Bytes and this module supplies the
// view operations that Bytes does not already provide: constructing a slice
// view, advancing past consumed bytes, advancing a whole slice list, and
// extracting the underlying byte buffer.

module iobuf

import bytes
import errors

alias IoSlice = Bytes
alias IoSliceMut = Bytes

function iobuf_new(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function iobuf_as_slice(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function iobuf_as_mut_slice(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function iobuf_into_slice(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function iobuf_advance(data: Bytes, count: integer) -> Bytes {
    let size = bytes.length(data)
    if count < 0 or count > size then {
        errors.panic("iobuf.advance: count out of range")
    }
    return bytes.slice(data, count, size)
}

function iobuf_advance_slices(slices: [Bytes], count: integer) -> [Bytes] {
    let mutable remaining = count
    let mutable index = 0
    let mutable out: [Bytes] = []
    while index < slices.length() {
        let current = slices[index]
        let size = bytes.length(current)
        if remaining >= size then {
            remaining -= size
        } else if remaining > 0 then {
            out.push(bytes.slice(current, remaining, size))
            remaining = 0
        } else {
            out.push(bytes.copy(current))
        }
        index += 1
    }
    if remaining > 0 then {
        errors.panic("iobuf.advance_slices: count exceeds total length")
    }
    return out
}

function iobuf_slice_length(data: Bytes, start: integer, end: integer) -> Bytes {
    return bytes.slice(data, start, end)
}
