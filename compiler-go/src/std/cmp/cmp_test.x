module std.cmp_test

import std.cmp
import testing

export function test_cmp_ops(t: &testing::T) {
    if not cmp::less(1, 2) or cmp::less(2, 1) {
        t.Errorf("cmp::less failed")
    }
    if cmp::compare("a", "b") != -1 or cmp::compare("b", "b") != 0 or cmp::compare("c", "b") != 1 {
        t.Errorf("cmp::compare failed")
    }
    if cmp::or_else(0, 0, 7, 9) != 7 {
        t.Errorf("cmp::or_else int failed")
    }
    if cmp::or_else("", "first", "second") != "first" {
        t.Errorf("cmp::or_else string failed")
    }
}
