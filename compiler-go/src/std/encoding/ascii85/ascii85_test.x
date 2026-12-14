module std.encoding.ascii85_test

import std.encoding.ascii85
import testing

export function test_ascii85(t: &testing::T) {
    let src = "Man " as [byte]
    let dst = ([byte])::with_length(ascii85::max_encoded_len(src.length()))
    let n = ascii85::encode(dst, src)
    let encoded = dst[..<n]
    if (encoded as string) != "9jqo^" {
        t.Errorf("ascii85 encode = %q, want 9jqo^", encoded as string)
    }

    let out = ([byte])::with_length(src.length() + 4)
    let (ndst, nsrc, err) = ascii85::decode(out, encoded, true)
    if err != nil or nsrc != encoded.length() or (out[..<ndst] as string) != "Man " {
        t.Errorf("ascii85 decode = %q err=%v", out[..<ndst] as string, err)
    }
}
