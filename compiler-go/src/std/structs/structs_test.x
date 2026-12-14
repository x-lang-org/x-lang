module std.structs_test

import std.structs
import std.unsafe
import testing

struct AlignedPair {
    _layout: structs::HostLayout,
    export a: uint32,
    export b: uint64,
}

export function test_structs_host_layout(t: &testing::T) {
    let p = AlignedPair { a: 10, b: 20 }
    if p.a != 10 or p.b != 20 or unsafe::sizeof(p) < 12 {
        t.Errorf("AlignedPair unexpected layout/values")
    }
}
