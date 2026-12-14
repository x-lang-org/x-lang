module std.iter_test

import std.iter
import testing

export function test_iter_pull_and_pull2(t: &testing::T) {
    let seq: iter::Seq<integer> = function(yield: (integer) -> boolean) {
        let mutable i = 1
        while i <= 5 {
            if not yield(i * 10) {
                return
            }
            i += 1
        }
    }

    let (next, stop) = iter::pull(seq)
    defer stop()

    let (v1, ok1) = next()
    let (v2, ok2) = next()
    if not ok1 or v1 != 10 or not ok2 or v2 != 20 {
        t.Errorf("pull first two failed: (%d,%v) (%d,%v)", v1, ok1, v2, ok2)
    }
    stop()
    let (_, ok3) = next()
    if ok3 {
        t.Errorf("expected ok=false after stop()")
    }

    let seq2: iter::Seq2<integer, string> = function(yield: (integer, string) -> boolean) {
        if not yield(1, "one") {
            return
        }
        _ = yield(2, "two")
    }
    let (next2, stop2) = iter::pull2(seq2)
    defer stop2()
    let (k1, s1, ok_a) = next2()
    let (k2, s2, ok_b) = next2()
    let (_, _, ok_c) = next2()
    if not ok_a or k1 != 1 or s1 != "one" or not ok_b or k2 != 2 or s2 != "two" or ok_c {
        t.Errorf("pull2 failed")
    }
}
