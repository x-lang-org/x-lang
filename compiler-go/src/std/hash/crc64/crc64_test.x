module std.hash.crc64_test

import std.hash.crc64
import testing

export function test_crc64(t: &testing::T) {
    let tab_iso = crc64::make_table(crc64::ISO)
    let s1 = crc64::checksum("123456789" as [byte], tab_iso)
    if s1 == 0 {
        t.Errorf("crc64 ISO returned 0")
    }
    let h = crc64::new(tab_iso)
    (_, _) = h.write("12345" as [byte])
    (_, _) = h.write("6789" as [byte])
    if h.sum64() != s1 {
        t.Errorf("streaming crc64 mismatch: %x vs %x", h.sum64(), s1)
    }

    let tab_ecma = crc64::make_table(crc64::ECMA)
    let s2 = crc64::checksum("123456789" as [byte], tab_ecma)
    if s2 != 0x995dc9bbdf1939fa {
        t.Errorf("crc64 ECMA = 0x%x, want 0x995dc9bbdf1939fa", s2)
    }
}
