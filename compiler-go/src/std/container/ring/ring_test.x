module std.container.ring_test

import std.container.ring
import testing

export function test_ring_ops(t: &testing::T) {
    let mutable r = ring::new(4)
    let mutable i = 1
    while i <= 4 {
        r.value = i
        r = r.next()
        i += 1
    }
    if r.len() != 4 {
        t.Errorf("ring.len() = %d, want 4", r.len())
    }
    let mutable sum = 0
    r.do(function(v: any) {
        sum += assert_as<integer>(v)
    })
    if sum != 10 {
        t.Errorf("ring sum = %d, want 10", sum)
    }
    let unlinked = r.unlink(2)
    if unlinked.len() != 2 or r.len() != 2 {
        t.Errorf("ring unlink lengths: %d %d", unlinked.len(), r.len())
    }
}
