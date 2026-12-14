module std.maps_test

import std.maps
import testing

export function test_maps_ops(t: &testing::T) {
    let m1 = {"a": 1, "b": 2, "c": 3}
    let m2 = maps::clone(m1)
    if not maps::equal(m1, m2) {
        t.Errorf("cloned maps not equal")
    }
    m2["d"] = 4
    if maps::equal(m1, m2) {
        t.Errorf("modified clone should not equal original")
    }

    let mutable dst = {"x": 10}
    maps::copy(dst, m1)
    if dst["a"] != 1 or dst["x"] != 10 {
        t.Errorf("maps::copy failed")
    }

    maps::delete_func(dst, function(k: string, v: integer) -> boolean {
        return v % 2 == 1
    })
    if dst.length() != 2 or dst["b"] != 2 or dst["x"] != 10 {
        t.Errorf("delete_func failed: %v", dst)
    }

    let mutable sum = 0
    for v in maps::values(m1) {
        sum += v
    }
    let mutable key_count = 0
    for _ in maps::keys(m1) {
        key_count += 1
    }
    if sum != 6 or key_count != 3 {
        t.Errorf("values sum=%d, key_count=%d", sum, key_count)
    }
}
