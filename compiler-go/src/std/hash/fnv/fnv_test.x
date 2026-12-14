module std.hash.fnv_test

import std.hash.fnv
import testing

export function test_fnv_hashes(t: &testing::T) {
    let h32 = fnv::new32a()
    (_, _) = h32.write("foobar" as [byte])
    if h32.sum32() != 0xbf9cf968 {
        t.Errorf("fnv32a(foobar) = 0x%x, want 0xbf9cf968", h32.sum32())
    }

    let h64 = fnv::new64a()
    (_, _) = h64.write("foobar" as [byte])
    if h64.sum64() != 0x85944171f73967e8 {
        t.Errorf("fnv64a(foobar) = 0x%x, want 0x85944171f73967e8", h64.sum64())
    }

    let h128 = fnv::new128a()
    (_, _) = h128.write("abc" as [byte])
    let s = h128.sum(nil)
    if s.length() != 16 {
        t.Errorf("fnv128a sum len = %d, want 16", s.length())
    }
}
