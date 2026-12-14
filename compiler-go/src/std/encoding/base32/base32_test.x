module std.encoding.base32_test

import std.encoding.base32
import testing

export function test_base32(t: &testing::T) {
    let raw = "foobar"
    let enc = base32::std_encoding.encode_to_string(raw as [byte])
    if enc != "MZXW6YTBOI======" {
        t.Errorf("base32 encode = %q", enc)
    }
    let (dec, err) = base32::std_encoding.decode_string(enc)
    if err != nil or (dec as string) != raw {
        t.Errorf("base32 decode failed: %q err=%v", dec as string, err)
    }

    let henc = base32::hex_encoding.encode_to_string(raw as [byte])
    let (hdec, herr) = base32::hex_encoding.decode_string(henc)
    if herr != nil or (hdec as string) != raw {
        t.Errorf("base32 hex roundtrip failed")
    }
}
