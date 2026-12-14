module std.unicode.utf8_test

import std.unicode.utf8
import testing

export function test_utf8_ops(t: &testing::T) {
    let s = "Hello, 世界"
    if not utf8::valid_string(s) or utf8::rune_count_in_string(s) != 9 {
        t.Errorf("valid/rune_count failed: %d", utf8::rune_count_in_string(s))
    }
    let buf = ([byte])::with_length(4)
    let n = utf8::encode_rune(buf, '世')
    let (r, size) = utf8::decode_rune(buf[..<n])
    if n != 3 or r != '世' or size != 3 {
        t.Errorf("encode/decode rune failed: n=%d r=%c size=%d", n, r, size)
    }
    if not utf8::full_rune(buf[..<n]) or utf8::full_rune(buf[..<2]) {
        t.Errorf("full_rune failed")
    }
}
