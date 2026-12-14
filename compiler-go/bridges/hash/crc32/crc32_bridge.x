module std.hash.crc32

@target(architecture is amd64)
function castagnoli_sse42(crc: uint32, p: [byte]) -> uint32 {
    return simple_update(crc, castagnoli_table, p)
}

@target(architecture is amd64)
function castagnoli_sse42_triple(crc_a: uint32, crc_b: uint32, crc_c: uint32, a: [byte], b: [byte], c: [byte], rounds: uint32) -> (uint32, uint32, uint32) {
    return (crc_a, crc_b, crc_c)
}

@target(architecture is amd64)
function ieee_clmul(crc: uint32, p: [byte]) -> uint32 {
    return simple_update(crc, ieee_table, p)
}

@target(architecture is arm64)
function castagnoli_update(crc: uint32, p: [byte]) -> uint32 {
    return simple_update(crc, castagnoli_table, p)
}

@target(architecture is arm64)
function ieee_update(crc: uint32, p: [byte]) -> uint32 {
    return simple_update(crc, ieee_table, p)
}
