module std.encoding.pem_test

import std.encoding.pem
import testing

export function test_pem_roundtrip(t: &testing::T) {
    let blk = &pem::Block {
        type: "TEST KEY",
        headers: {"Proc-Type": "4,ENCRYPTED"},
        bytes: "secret-payload" as [byte],
    }
    let encoded = pem::encode_to_memory(blk)
    let (decoded, rest) = pem::decode(encoded)
    if decoded == nil or rest.length() != 0 {
        t.Errorf("pem::decode failed: decoded=%v rest_len=%d", decoded, rest.length())
    }
    if decoded.type != "TEST KEY" or decoded.headers["Proc-Type"] != "4,ENCRYPTED" or (decoded.bytes as string) != "secret-payload" {
        t.Errorf("pem decoded mismatch: type=%q bytes=%q", decoded.type, decoded.bytes as string)
    }
}
