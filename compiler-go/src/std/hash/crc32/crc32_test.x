module std.hash.crc32_test

import std.hash.crc32
import testing

export function test_crc32(t: &testing::T) {
    // IEEE standard check value for "123456789" is 0xcbf43926
    let ieee = crc32::checksum_ieee("123456789" as [byte])
    if ieee != 0xcbf43926 {
        t.Errorf("crc32 IEEE = 0x%x, want 0xcbf43926", ieee)
    }

    let h = crc32::new_ieee()
    (_, _) = h.write("1234" as [byte])
    (_, _) = h.write("56789" as [byte])
    if h.sum32() != 0xcbf43926 {
        t.Errorf("streaming IEEE = 0x%x", h.sum32())
    }

    // Castagnoli check value for "123456789" is 0xe3069283
    let tab_c = crc32::make_table(crc32::CASTAGNOLI)
    let cast = crc32::checksum("123456789" as [byte], tab_c)
    if cast != 0xe3069283 {
        t.Errorf("crc32 Castagnoli = 0x%x, want 0xe3069283", cast)
    }
}
