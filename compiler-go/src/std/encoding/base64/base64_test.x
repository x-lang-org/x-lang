module std.encoding.base64_test

import std.encoding.base64
import testing

export function test_base64(t: &testing::T) {
    let raw = "Hello, X language!"
    let enc = base64::std_encoding.encode_to_string(raw as [byte])
    if enc != "SGVsbG8sIFggbGFuZ3VhZ2Uh" {
        t.Errorf("base64 encode = %q", enc)
    }
    let (dec, err) = base64::std_encoding.decode_string(enc)
    if err != nil or (dec as string) != raw {
        t.Errorf("base64 decode = %q err=%v", dec as string, err)
    }

    let uenc = base64::raw_url_encoding.encode_to_string("a+b/c=" as [byte])
    let (udec, uerr) = base64::raw_url_encoding.decode_string(uenc)
    if uerr != nil or (udec as string) != "a+b/c=" {
        t.Errorf("raw_url_encoding roundtrip failed")
    }
}
