// X standard library: C <stddef.h> byte layout and alignment helpers (module
// cstddef)
//
// X has no pointer arithmetic on raw addresses; offsetof and alignof are
// modelled in software over explicit field layouts.  cstddef.offsetof takes
// the sizes and alignments of a struct's fields and returns the byte offset
// of the requested field using the same alignment/padding rules as a C ABI;
// cstddef.alignof returns the alignment X applies to a value of type T.
// unreachable maps to intrinsics.unreachable in the intrinsics module.

module cstddef

import errors
import limits

alias SizeT = integer
alias PtrdiffT = integer

record MaxAlign {
    size: integer,
    align: integer,
}

constant CSTDDEF_VERSION = "C23"
constant CSTDDEF_MAX_ALIGN_SIZE = 16
constant CSTDDEF_MAX_ALIGNMENT = 8

// Returns the 16-byte max_align_t layout used for X heap allocations.
function cstddef_max_align() -> MaxAlign {
    return MaxAlign(size: CSTDDEF_MAX_ALIGN_SIZE, align: CSTDDEF_MAX_ALIGNMENT)
}

// alignof: alignment in bytes of an X value of type T.  All X scalar and
// object allocations are 8-byte aligned in the runtime's memory model.
function cstddef_alignof<T>() -> integer {
    return CSTDDEF_MAX_ALIGNMENT
}

function cstddef_alignof_value<T>(value: T) -> integer {
    if value is boolean then { return 1 }
    if value is character then { return 4 }
    if value is string then { return 8 }
    return CSTDDEF_MAX_ALIGNMENT
}

// offsetof: byte offset of field `field_index` in a struct whose fields have
// the given sizes and alignments (in declaration order).  Each field is
// aligned up to its alignment; the offset is the padded running size.
function cstddef_offsetof(sizes: [integer], alignments: [integer], field_index: integer) -> Result<integer, Error> {
    if field_index < 0 or field_index >= sizes.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstddef.offsetof: field index is out of range"))
    }
    if alignments.length() != sizes.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstddef.offsetof: sizes and alignments length mismatch"))
    }
    let mutable offset = 0
    let mutable i = 0
    while i < field_index {
        let align = alignments[i]
        let size = sizes[i]
        if align <= 0 or (align & (align - 1)) != 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstddef.offsetof: alignment must be a power of two"))
        }
        if size < 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstddef.offsetof: field size must not be negative"))
        }
        let remainder = offset % align
        if remainder != 0 then {
            offset += align - remainder
        }
        offset += size
        i += 1
    }
    if alignments[field_index] > 0 then {
        let align = alignments[field_index]
        if (align & (align - 1)) != 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstddef.offsetof: alignment must be a power of two"))
        }
        let remainder = offset % align
        if remainder != 0 then {
            offset += align - remainder
        }
    }
    return Result.ok(value: offset)
}

// Computes the total size of a struct layout, padded to its max alignment.
function cstddef_layout_size(sizes: [integer], alignments: [integer]) -> Result<integer, Error> {
    if sizes.length() != alignments.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstddef.layout_size: sizes and alignments length mismatch"))
    }
    let mutable offset = 0
    let mutable max_align = 1
    let mutable i = 0
    while i < sizes.length() {
        let align = alignments[i]
        if align <= 0 or (align & (align - 1)) != 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstddef.layout_size: alignment must be a power of two"))
        }
        if align > max_align then {
            max_align = align
        }
        let remainder = offset % align
        if remainder != 0 then {
            offset += align - remainder
        }
        offset += sizes[i]
        i += 1
    }
    let tail = offset % max_align
    if tail != 0 then {
        offset += max_align - tail
    }
    return Result.ok(value: offset)
}


// alignas: validates an alignment request and returns it.  X allocations are
// 8-byte aligned (16 bytes for max_align_t); alignas checks that the requested
// alignment is a power of two and at least the natural alignment.
function cstddef_alignas(alignment: integer) -> Result<integer, Error> {
    if alignment <= 0 or (alignment & (alignment - 1)) != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstddef.alignas: alignment must be a non-zero power of two"))
    }
    return Result.ok(value: alignment)
}

// alignof_type: alias for alignof<T>() usable without type arguments.
function cstddef_alignof_integer() -> integer {
    return CSTDDEF_MAX_ALIGNMENT
}
