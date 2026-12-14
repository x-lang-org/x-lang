module std.unicode.utf16_test

import std.unicode.utf16
import testing

export function test_utf16_ops(t: &testing::T) {
    let runes = ['A', '😀', 'Z']
    let encoded = utf16::encode(runes)
    let decoded = utf16::decode(encoded)
    if decoded.length() != 3 or decoded[0] != 'A' or decoded[1] != '😀' or decoded[2] != 'Z' {
        t.Errorf("utf16 roundtrip failed: %v", decoded)
    }
    let (r1, r2) = utf16::encode_rune('😀')
    if not utf16::is_surrogate(r1) or not utf16::is_surrogate(r2) or utf16::decode_rune(r1, r2) != '😀' {
        t.Errorf("surrogate encode/decode failed")
    }
}
