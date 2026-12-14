module std.strings_test

import std.strings
import testing

export function test_strings_ops(t: &testing::T) {
    if not strings::contains("golang", "lang") or strings::index("golang", "lang") != 2 {
        t.Errorf("contains/index failed")
    }
    let parts = strings::split("a:b:c", ":")
    if strings::join(parts, "/") != "a/b/c" {
        t.Errorf("split/join failed")
    }
    if strings::trim_space("\t hi \n") != "hi" {
        t.Errorf("trim_space failed")
    }
    if strings::to_upper("abc") != "ABC" or strings::to_lower("XYZ") != "xyz" {
        t.Errorf("case conversion failed")
    }
    if strings::replace_all("x y x", "x", "z") != "z y z" {
        t.Errorf("replace_all failed")
    }
    let (k, v, ok) = strings::cut("user@host", "@")
    if not ok or k != "user" or v != "host" {
        t.Errorf("cut failed")
    }

    let rep = strings::new_replacer("a", "1", "b", "2")
    if rep.replace("abba") != "1221" {
        t.Errorf("Replacer = %q, want 1221", rep.replace("abba"))
    }

    let mutable b = strings::Builder {}
    (_, _) = b.write_string("hello")
    _ = b.write_byte('!')
    if b.string() != "hello!" {
        t.Errorf("Builder = %q", b.string())
    }

    let mutable r = strings::new_reader("abc")
    if r.len() != 3 {
        t.Errorf("Reader.len() = %d", r.len())
    }
}
