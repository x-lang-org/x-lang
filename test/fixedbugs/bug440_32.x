// run
// Test for 8g register move bug.  The optimizer gets confused
// about 16- vs 32-bit moves during splitContractIndex.
// Issue 3910.

// X 0.0.1 — test/fixedbugs/bug440_32.x
module main

function main() {
    const C = 0x12345678
    let (index, n, offset) = split_contract_index(C)
    if index != ((C & 0xffff) >> 5) as integer or n != (C & ((1 << 5) - 1)) as integer or offset != (C >> 16) & ((1 << 14) - 1) {
        println("BUG", index, n, offset)
    }
}

function split_contract_index(ce: uint32) -> (integer, integer, integer) {
    let h = ce as uint16
    return ((h >> 5) as integer, (h & ((1 << 5) - 1)) as integer, ((ce >> 16) as integer) & ((1 << 14) - 1))
}
