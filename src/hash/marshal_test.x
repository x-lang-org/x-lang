// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that the hashes in the standard library implement
// BinaryMarshaler, BinaryUnmarshaler,
// and lock in the current representations.

// Translated from go1.27.5 src/hash/marshal_test.go
module hash_test

import bytes
import crypto.md5
import crypto.sha1
import crypto.sha256
import crypto.sha512
import encoding
import encoding.hex
import hash
import hash.adler32
import hash.crc32
import hash.crc64
import hash.fnv
import testing

function from_hex(s: string) -> [byte] {
    let (b, err) = hex::decode_string(s)
    if err != nil {
        panic(err)
    }
    return b
}

let marshal_tests: [struct { name: string, new: () -> hash::Hash, golden: [byte] }] = [struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "adler32", new: function() -> hash::Hash {
    return adler32::new()
}, golden: from_hex("61646c01460a789d") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "crc32", new: function() -> hash::Hash {
    return crc32::new_ieee()
}, golden: from_hex("63726301ca87914dc956d3e8") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "crc64", new: function() -> hash::Hash {
    return crc64::new(crc64::make_table(crc64::ISO))
}, golden: from_hex("6372630273ba8484bbcd5def5d51c83c581695be") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "fnv32", new: function() -> hash::Hash {
    return fnv::new32()
}, golden: from_hex("666e760171ba3d77") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "fnv32a", new: function() -> hash::Hash {
    return fnv::new32a()
}, golden: from_hex("666e76027439f86f") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "fnv64", new: function() -> hash::Hash {
    return fnv::new64()
}, golden: from_hex("666e7603cc64e0e97692c637") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "fnv64a", new: function() -> hash::Hash {
    return fnv::new64a()
}, golden: from_hex("666e7604c522af9b0dede66f") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "fnv128", new: function() -> hash::Hash {
    return fnv::new128()
}, golden: from_hex("666e760561587a70a0f66d7981dc980e2cabbaf7") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "fnv128a", new: function() -> hash::Hash {
    return fnv::new128a()
}, golden: from_hex("666e7606a955802b0136cb67622b461d9f91e6ff") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "md5", new: md5::new, golden: from_hex("6d643501a91b0023007aa14740a3979210b5f024c0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f80000000000000000000000000000f9") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "sha1", new: sha1::new, golden: from_hex("736861016dad5acb4dc003952f7a0b352ee5537ec381a228c0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f80000000000000000000000000000f9") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "sha224", new: sha256::new224, golden: from_hex("73686102f8b92fc047c9b4d82f01a6370841277b7a0d92108440178c83db855a8e66c2d9c0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f80000000000000000000000000000f9") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "sha256", new: sha256::new, golden: from_hex("736861032bed68b99987cae48183b2b049d393d0050868e4e8ba3730e9112b08765929b7c0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f80000000000000000000000000000f9") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "sha384", new: sha512::new384, golden: from_hex("736861046f1664d213dd802f7c47bc50637cf93592570a2b8695839148bf38341c6eacd05326452ef1cbe64d90f1ef73bb5ac7d2803565467d0ddb10c5ee3fc050f9f0c1808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9fa0a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebfc0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f80000000000000000000000000000f9") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "sha512_224", new: sha512::new512_224, golden: from_hex("736861056f1a450ec15af20572d0d1ee6518104d7cbbbe79a038557af5450ed7dbd420b53b7335209e951b4d9aff401f90549b9604fa3d823fbb8581c73582a88aa84022808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9fa0a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebfc0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f80000000000000000000000000000f9") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "sha512_256", new: sha512::new512_256, golden: from_hex("736861067c541f1d1a72536b1f5dad64026bcc7c508f8a2126b51f46f8b9bff63a26fee70980718031e96832e95547f4fe76160ff84076db53b4549b86354af8e17b5116808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9fa0a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebfc0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f80000000000000000000000000000f9") }, struct { name: string, new: () -> hash::Hash, golden: [byte] } { name: "sha512", new: sha512::new, golden: from_hex("736861078e03953cd57cd6879321270afa70c5827bb5b69be59a8f0130147e94f2aedf7bdc01c56c92343ca8bd837bb7f0208f5a23e155694516b6f147099d491a30b151808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9fa0a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebfc0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f80000000000000000000000000000f9") }]

export function test_marshal_hash(mutable t: &testing::T) {
    for tt in marshal_tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable buf = ([byte])::with_length(256)
            for i in 0..<buf.length() {
                buf[i] = i as byte
            }
            let h = tt.new()
            h.write(buf[..<256])
            let sum = h.sum(nil)
            let h2 = tt.new()
            let h3 = tt.new()
            const SPLIT = 249
            {
                let mutable i = 0
                while i < SPLIT {
                    h2.write(buf[i..<i + 1])
                    i += 1
                }
            }
            let (h2m, mutable ok) = try_as<encoding::BinaryMarshaler>(h2)
            if not ok {
                t.common.fatalf("Hash does not implement MarshalBinary")
            }
            let (enc, err) = h2m.marshal_binary()
            if err != nil {
                t.common.fatalf("MarshalBinary: %v", err)
            }
            if not bytes::equal(enc, tt.golden) {
                t.common.errorf("MarshalBinary = %x, want %x", enc, tt.golden)
            }
            let mutable h3u: encoding::BinaryUnmarshaler = nil
            (h3u, ok) = try_as<encoding::BinaryUnmarshaler>(h3)
            if not ok {
                t.common.fatalf("Hash does not implement UnmarshalBinary")
            }
            {
                let err = h3u.unmarshal_binary(enc)
                if err != nil {
                    t.common.fatalf("UnmarshalBinary: %v", err)
                }
            }
            h2.write(buf[SPLIT..])
            h3.write(buf[SPLIT..])
            let sum2 = h2.sum(nil)
            let sum3 = h3.sum(nil)
            if not bytes::equal(sum2, sum) {
                t.common.fatalf("Sum after MarshalBinary = %x, want %x", sum2, sum)
            }
            if not bytes::equal(sum3, sum) {
                t.common.fatalf("Sum after UnmarshalBinary = %x, want %x", sum3, sum)
            }
        })
    }
}
