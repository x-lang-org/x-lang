module main

import "C" as c
import unsafe

//export LLVMFuzzerTestOneInput
export function llvm_fuzzer_test_one_input(mutable p_1: unsafe::Pointer, mutable sz: C::Int) -> C::Int {
    let mutable b = C::go_bytes(p_1, sz)
    if ((((((b.length() >= 6) and (b[0] == 'F')) and (b[1] == 'u')) and (b[2] == 'z')) and (b[3] == 'z')) and (b[4] == 'M')) and (b[5] == 'e') {
        panic("found it")
    }
    return 0
}

function main() {
}
