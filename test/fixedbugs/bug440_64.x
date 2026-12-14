// run
// Test for 6g register move bug.  The optimizer gets confused
// about 32- vs 64-bit moves during splitContractIndex.
// Issue 3918.

// X 0.0.1 — test/fixedbugs/bug440_64.x
module main

function main() {
    const C = 0x123400005678
    let (index, offset) = split_contract_index(C)
    if index != (C & 0xffffffff) >> 5 or offset != C + 1 {
        println("BUG", index, offset)
    }
}

function split_contract_index(ce: uint64) -> (uint32, uint64) {
    let h = ce as uint32
    return (h >> 5, ce + 1)
}
