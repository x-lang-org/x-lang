module std.path_test

import std.path
import testing

export function test_path_ops(t: &testing::T) {
    if path::clean("/a/b/../c//d") != "/a/c/d" {
        t.Errorf("clean failed: %q", path::clean("/a/b/../c//d"))
    }
    if path::join("a", "b", "c.txt") != "a/b/c.txt" {
        t.Errorf("join failed")
    }
    if path::base("/a/b/c.txt") != "c.txt" or path::dir("/a/b/c.txt") != "/a/b" or path::ext("/a/b/c.txt") != ".txt" {
        t.Errorf("base/dir/ext failed")
    }
    let (d, f) = path::split("/x/y")
    if d != "/x/" or f != "y" or not path::is_abs("/x") or path::is_abs("x") {
        t.Errorf("split/is_abs failed")
    }
    let (matched, err) = path::match("*.x", "hello.x")
    if err != nil or not matched {
        t.Errorf("match failed: %v %v", matched, err)
    }
}
