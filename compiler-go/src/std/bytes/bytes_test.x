module std.bytes_test

import std.bytes
import testing

export function test_bytes_ops(t: &testing::T) {
    let a = "  hello world  " as [byte]
    let trimmed = bytes::trim_space(a)
    if (trimmed as string) != "hello world" {
        t.Errorf("trim_space = %q", trimmed as string)
    }
    if not bytes::contains(trimmed, "world" as [byte]) or bytes::index(trimmed, "world" as [byte]) != 6 {
        t.Errorf("contains/index failed")
    }
    let parts = bytes::split("a,b,c" as [byte], "," as [byte])
    let joined = bytes::join(parts, "-" as [byte])
    if (joined as string) != "a-b-c" {
        t.Errorf("split/join = %q", joined as string)
    }
    let cloned = bytes::clone("abc" as [byte])
    cloned[0] = 'z'
    if (cloned as string) != "zbc" {
        t.Errorf("clone failed")
    }
    let (before, after, ok) = bytes::cut("k=v" as [byte], "=" as [byte])
    if not ok or (before as string) != "k" or (after as string) != "v" {
        t.Errorf("cut failed")
    }
    if (bytes::replace_all("foo foo" as [byte], "foo" as [byte], "bar" as [byte]) as string) != "bar bar" {
        t.Errorf("replace_all failed")
    }

    let mutable buf = bytes::new_buffer(nil)
    (_, _) = buf.write_string("hello ")
    (_, _) = buf.write("bytes" as [byte])
    if buf.string() != "hello bytes" or buf.len() != 11 {
        t.Errorf("Buffer failed: %q len=%d", buf.string(), buf.len())
    }
}
