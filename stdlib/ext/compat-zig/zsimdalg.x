// X standard library: SIMD index/count integer-width helpers corresponding to
// std.simd.VectorIndex and std.simd.VectorCount (module zsimdalg).

module zsimdalg

record ZigSimdIntType {
    name: string,
    bits: integer,
    signed: boolean,
}

function zsimdalg_fitting_unsigned_bits(max_value: integer) -> integer {
    if max_value <= 1 then { return 1 }
    let mutable bits = 1
    let mutable capacity = 2
    while capacity - 1 < max_value {
        capacity = capacity * 2
        bits = bits + 1
    }
    return bits
}
function zsimdalg_vector_index_type(count: integer) -> ZigSimdIntType {
    let bits = zsimdalg_fitting_unsigned_bits(count - 1)
    return ZigSimdIntType(name: "u" + string(bits), bits: bits, signed: false)
}
function zsimdalg_vector_count_type(count: integer) -> ZigSimdIntType {
    let bits = zsimdalg_fitting_unsigned_bits(count)
    return ZigSimdIntType(name: "u" + string(bits), bits: bits, signed: false)
}
