module std.hash.adler32_test

import std.hash.adler32
import testing

export function test_adler32(t: &testing::T) {
    let want: uint32 = 0x11e60398
    let got = adler32::checksum("Wikipedia" as [byte])
    if got != want {
        t.Errorf("adler32 checksum = 0x%x, want 0x%x", got, want)
    }

    let h = adler32::new()
    (_, _) = h.write("Wiki" as [byte])
    (_, _) = h.write("pedia" as [byte])
    if h.sum32() != want {
        t.Errorf("streaming adler32 = 0x%x, want 0x%x", h.sum32(), want)
    }
    h.reset()
    if h.sum32() != 1 {
        t.Errorf("after reset = %d, want 1", h.sum32())
    }
}
