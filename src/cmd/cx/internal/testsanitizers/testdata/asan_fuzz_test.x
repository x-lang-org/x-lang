module main

import slices
import testing

export function reverse(mutable s: string) -> string {
    let mutable runes = (s as [character])
    slices::reverse(runes)
    return (runes as string)
}

export function fuzz_reverse(mutable f_1: &testing::F) {
    f_1.add("Go")
    f_1.add("Gopher")
    f_1.add("Hello, 世界")
    f_1.fuzz(function(mutable t: &testing::T, mutable s: string) {
        let mutable r1 = reverse(s)
        let mutable r2 = reverse(r1)
        if s != r2 {
            t.errorf("FUZZ FAILED: got %q want %q", r2, s)
        }
    })
}
