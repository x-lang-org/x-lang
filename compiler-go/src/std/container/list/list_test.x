module std.container.list_test

import std.container.list
import testing

export function test_list_ops(t: &testing::T) {
    let mutable l = list::new()
    let e1 = l.push_back(1)
    let e2 = l.push_back(3)
    let e0 = l.push_front(0)
    _ = l.insert_before(2, e2)
    l.move_to_front(e1)
    _ = l.remove(e0)

    let mutable got = ([integer])::with_length(0)
    let mutable cur = l.front()
    while cur != nil {
        got = got.appending(assert_as<integer>(cur.value))
        cur = cur.next()
    }
    if l.len() != 3 or got[0] != 1 or got[1] != 2 or got[2] != 3 {
        t.Errorf("list unexpected contents: %v", got)
    }
}
