import memory

class LibxVectorFloat {
    public let mutable value: float
}

class LibxFloatBits {
    public let value: integer
}

export function x_float_bits(value: float) -> integer {
    let storage: [integer; 1]
    let pointer = address_of(storage)
    let slot = pointer as LibxVectorFloat
    slot.value = value
    return (pointer as LibxFloatBits).value
}

function libx_vector_slot(data: *(), index: integer) -> LibxVectorFloat {
    return libx_offset(data, index * 8) as LibxVectorFloat
}

export function x_vec_add_d(out: *(), a: *(), b: *(), count: integer) -> unit {
    let mut i = 0
    // Read both lanes before storing either, matching the native two-lane path.
    while i + 1 < count {
        let first = libx_vector_slot(a, i).value + libx_vector_slot(b, i).value
        let second = libx_vector_slot(a, i + 1).value + libx_vector_slot(b, i + 1).value
        let left = libx_vector_slot(out, i)
        let right = libx_vector_slot(out, i + 1)
        left.value = first
        right.value = second
        i = i + 2
    }
    if i < count {
        let last = libx_vector_slot(out, i)
        last.value = libx_vector_slot(a, i).value + libx_vector_slot(b, i).value
    }
}

export function x_vec_sub_d(out: *(), a: *(), b: *(), count: integer) -> unit {
    let mut i = 0
    // Read both lanes before storing either, matching the native two-lane path.
    while i + 1 < count {
        let first = libx_vector_slot(a, i).value - libx_vector_slot(b, i).value
        let second = libx_vector_slot(a, i + 1).value - libx_vector_slot(b, i + 1).value
        let left = libx_vector_slot(out, i)
        let right = libx_vector_slot(out, i + 1)
        left.value = first
        right.value = second
        i = i + 2
    }
    if i < count {
        let last = libx_vector_slot(out, i)
        last.value = libx_vector_slot(a, i).value - libx_vector_slot(b, i).value
    }
}

export function x_vec_mul_d(out: *(), a: *(), b: *(), count: integer) -> unit {
    let mut i = 0
    // Read both lanes before storing either, matching the native two-lane path.
    while i + 1 < count {
        let first = libx_vector_slot(a, i).value * libx_vector_slot(b, i).value
        let second = libx_vector_slot(a, i + 1).value * libx_vector_slot(b, i + 1).value
        let left = libx_vector_slot(out, i)
        let right = libx_vector_slot(out, i + 1)
        left.value = first
        right.value = second
        i = i + 2
    }
    if i < count {
        let last = libx_vector_slot(out, i)
        last.value = libx_vector_slot(a, i).value * libx_vector_slot(b, i).value
    }
}
