// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/aead.go
module cryptotest

import bytes
import crypto.cipher
import fmt
import testing

let lengths = [0, 156, 8192, 8193, 8208]

// MakeAEAD returns a cipher.AEAD instance.
// Multiple calls to MakeAEAD must return equivalent instances, so for example
// the key must be fixed.
export type MakeAEAD = () -> (cipher::AEAD, Error)

// test_aead performs a set of tests on cipher.AEAD implementations, checking
// the documented requirements of NonceSize, Overhead, Seal and Open.
export function test_aead(mutable t: &testing::T, m_aead: MakeAEAD) {
    let (aead, err) = m_aead()
    if err != nil {
        t.common.fatal(err)
    }
    t.run("Roundtrip", function(mutable t: &testing::T) {
        for pt_len in lengths {
            for ad_len in lengths {
                t.run(fmt::sprintf("Plaintext-Length=%d,AddData-Length=%d", pt_len, ad_len), function(mutable t: &testing::T) {
                    let rng = new_rand_reader(t)
                    let nonce = ([byte])::with_length(aead.nonce_size())
                    rng.read(nonce)
                    let before = ([byte])::with_length(ad_len)
                    let add_data = ([byte])::with_length(pt_len)
                    rng.read(before)
                    rng.read(add_data)
                    let ciphertext = seal_msg(t, aead, nil, nonce, before, add_data)
                    let after = open_without_error(t, aead, nil, nonce, ciphertext, add_data)
                    if not bytes::equal(after, before) {
                        t.common.errorf("plaintext is different after a seal/open cycle; got %s, want %s", truncate_hex(after), truncate_hex(before))
                    }
                })
            }
        }
    })
    t.run("OutOfBounds", function(mutable t: &testing::T) {
        must_minimum_fips140_module_version(t, "v1.28.0")
        let boundary_lengths = [
            0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 127, 128, 129, 130, 131,
            156, 8193
        ]
        for pt_len in boundary_lengths {
            t.run(fmt::sprintf("Plaintext-Length=%d", pt_len), function(mutable t: &testing::T) {
                let rng = new_rand_reader(t)
                let nonce = ([byte])::with_length(aead.nonce_size())
                rng.read(nonce)
                let plaintext = ([byte])::with_length(pt_len)
                let add_data = ([byte])::with_length(16)
                rng.read(plaintext)
                rng.read(add_data)
                for boundary in ["Start", "End"] {
                    t.run("Boundary=" + boundary, function(mutable t: &testing::T) {
                        let guarded = function(b: [byte]) -> [byte] {
                            let (start, end) = boundary_slices(t, b.length())
                            if boundary == "Start" {
                                start.copy_from(b)
                                return start
                            }
                            end.copy_from(b)
                            return end
                        }
                        let src = guarded(plaintext)
                        let ad = guarded(add_data)
                        let dst = guarded(([byte])::with_length(pt_len + aead.overhead()))
                        let ciphertext = seal_msg(t, aead, dst[..<0], nonce, src, ad)
                        let after = open_without_error(t, aead, guarded(plaintext)[..<0], nonce, ciphertext, ad)
                        if not bytes::equal(after, plaintext) {
                            t.common.errorf("plaintext is different after a seal/open cycle; got %s, want %s", truncate_hex(after), truncate_hex(plaintext))
                        }
                    })
                }
            })
        }
    })
    t.run("InputNotModified", function(mutable t: &testing::T) {
        for pt_len in lengths {
            for ad_len in lengths {
                t.run(fmt::sprintf("Plaintext-Length=%d,AddData-Length=%d", pt_len, ad_len), function(mutable t: &testing::T) {
                    t.run("Seal", function(mutable t: &testing::T) {
                        let rng = new_rand_reader(t)
                        let nonce = ([byte])::with_length(aead.nonce_size())
                        rng.read(nonce)
                        let src = ([byte])::with_length(pt_len)
                        let before = ([byte])::with_length(pt_len)
                        rng.read(src)
                        before.copy_from(src)
                        let add_data = ([byte])::with_length(ad_len)
                        rng.read(add_data)
                        seal_msg(t, aead, nil, nonce, src, add_data)
                        if not bytes::equal(src, before) {
                            t.common.errorf("Seal modified src; got %s, want %s", truncate_hex(src), truncate_hex(before))
                        }
                    })
                    t.run("Open", function(mutable t: &testing::T) {
                        let rng = new_rand_reader(t)
                        let nonce = ([byte])::with_length(aead.nonce_size())
                        rng.read(nonce)
                        let plaintext = ([byte])::with_length(pt_len)
                        let add_data = ([byte])::with_length(ad_len)
                        rng.read(plaintext)
                        rng.read(add_data)
                        let ciphertext = seal_msg(t, aead, nil, nonce, plaintext, add_data)
                        let before = ([byte])::with_length(ciphertext.length())
                        before.copy_from(ciphertext)
                        open_without_error(t, aead, nil, nonce, ciphertext, add_data)
                        if not bytes::equal(ciphertext, before) {
                            t.common.errorf("Open modified src; got %s, want %s", truncate_hex(ciphertext), truncate_hex(before))
                        }
                    })
                })
            }
        }
    })
    t.run("BufferOverlap", function(mutable t: &testing::T) {
        for pt_len in lengths {
            if pt_len <= 1 {
                continue
            }
            for ad_len in lengths {
                t.run(fmt::sprintf("Plaintext-Length=%d,AddData-Length=%d", pt_len, ad_len), function(mutable t: &testing::T) {
                    t.run("Seal", function(t: &testing::T) {
                        let rng = new_rand_reader(t)
                        let nonce = ([byte])::with_length(aead.nonce_size())
                        rng.read(nonce)
                        let ct_len = pt_len + aead.overhead()
                        let buff = ([byte])::with_length(pt_len + ct_len)
                        rng.read(buff)
                        let add_data = ([byte])::with_length(ad_len)
                        rng.read(add_data)
                        let mutable plaintext = buff[..<pt_len]
                        let mutable dst = buff[1..<1]
                        must_panic(t, "invalid buffer overlap", function() {
                            seal_msg(t, aead, dst, nonce, plaintext, add_data)
                        })
                        plaintext = buff[..<pt_len]
                        dst = buff[pt_len - 1..<pt_len - 1]
                        must_panic(t, "invalid buffer overlap", function() {
                            seal_msg(t, aead, dst, nonce, plaintext, add_data)
                        })
                    })
                    t.run("Open", function(t: &testing::T) {
                        let rng = new_rand_reader(t)
                        let nonce = ([byte])::with_length(aead.nonce_size())
                        rng.read(nonce)
                        let plaintext = ([byte])::with_length(pt_len)
                        rng.read(plaintext)
                        let add_data = ([byte])::with_length(ad_len)
                        rng.read(add_data)
                        let valid_ct = seal_msg(t, aead, nil, nonce, plaintext, add_data)
                        let buff = ([byte])::with_length(pt_len + valid_ct.length())
                        let mutable ciphertext = buff[..<valid_ct.length()]
                        ciphertext.copy_from(valid_ct)
                        let mutable dst = buff[1..<1]
                        must_panic(t, "invalid buffer overlap", function() {
                            aead.open(dst, nonce, ciphertext, add_data)
                        })
                        ciphertext = buff[..<valid_ct.length()]
                        ciphertext.copy_from(valid_ct)
                        let before_tag = valid_ct.length() - aead.overhead()
                        dst = buff[before_tag - 1..<before_tag - 1]
                        must_panic(t, "invalid buffer overlap", function() {
                            aead.open(dst, nonce, ciphertext, add_data)
                        })
                    })
                })
            }
        }
    })
    t.run("AppendDst", function(mutable t: &testing::T) {
        for pt_len in lengths {
            for ad_len in lengths {
                t.run(fmt::sprintf("Plaintext-Length=%d,AddData-Length=%d", pt_len, ad_len), function(mutable t: &testing::T) {
                    t.run("Seal", function(mutable t: &testing::T) {
                        let rng = new_rand_reader(t)
                        let nonce = ([byte])::with_length(aead.nonce_size())
                        rng.read(nonce)
                        let short_buff = "a" as [byte]
                        let long_buff = ([byte])::with_length(512)
                        rng.read(long_buff)
                        let prefixes: [[byte]] = [short_buff, long_buff]
                        for prefix in prefixes {
                            let plaintext = ([byte])::with_length(pt_len)
                            let add_data = ([byte])::with_length(ad_len)
                            rng.read(plaintext)
                            rng.read(add_data)
                            let out = seal_msg(t, aead, prefix, nonce, plaintext, add_data)
                            if not bytes::equal(out[..<prefix.length()], prefix) {
                                t.common.errorf("Seal alters dst instead of appending; got %s, want %s", truncate_hex(out[..<prefix.length()]), truncate_hex(prefix))
                            }
                            if is_deterministic(aead) {
                                let ciphertext = out[prefix.length()..]
                                {
                                    let expected_ct = seal_msg(t, aead, nil, nonce, plaintext, add_data)
                                    if not bytes::equal(ciphertext, expected_ct) {
                                        t.common.errorf("Seal behavior affected by pre-existing data in dst; got %s, want %s", truncate_hex(ciphertext), truncate_hex(expected_ct))
                                    }
                                }
                            }
                        }
                    })
                    t.run("Open", function(mutable t: &testing::T) {
                        let rng = new_rand_reader(t)
                        let nonce = ([byte])::with_length(aead.nonce_size())
                        rng.read(nonce)
                        let short_buff = "a" as [byte]
                        let long_buff = ([byte])::with_length(512)
                        rng.read(long_buff)
                        let prefixes: [[byte]] = [short_buff, long_buff]
                        for prefix in prefixes {
                            let before = ([byte])::with_length(ad_len)
                            let add_data = ([byte])::with_length(pt_len)
                            rng.read(before)
                            rng.read(add_data)
                            let ciphertext = seal_msg(t, aead, nil, nonce, before, add_data)
                            let out = open_without_error(t, aead, prefix, nonce, ciphertext, add_data)
                            if not bytes::equal(out[..<prefix.length()], prefix) {
                                t.common.errorf("Open alters dst instead of appending; got %s, want %s", truncate_hex(out[..<prefix.length()]), truncate_hex(prefix))
                            }
                            let after = out[prefix.length()..]
                            if not bytes::equal(after, before) {
                                t.common.errorf("Open behavior affected by pre-existing data in dst; got %s, want %s", truncate_hex(after), truncate_hex(before))
                            }
                        }
                    })
                })
            }
        }
    })
    t.run("WrongNonce", function(mutable t: &testing::T) {
        if aead.nonce_size() == 0 {
            t.common.skip("AEAD does not use a nonce")
        }
        for pt_len in lengths {
            for ad_len in lengths {
                t.run(fmt::sprintf("Plaintext-Length=%d,AddData-Length=%d", pt_len, ad_len), function(mutable t: &testing::T) {
                    let rng = new_rand_reader(t)
                    let nonce = ([byte])::with_length(aead.nonce_size())
                    rng.read(nonce)
                    let plaintext = ([byte])::with_length(pt_len)
                    let add_data = ([byte])::with_length(ad_len)
                    rng.read(plaintext)
                    rng.read(add_data)
                    let ciphertext = seal_msg(t, aead, nil, nonce, plaintext, add_data)
                    let mutable alter_nonce = ([byte])::with_length(aead.nonce_size())
                    alter_nonce.copy_from(nonce)
                    alter_nonce[alter_nonce.length() - 1] += 1
                    let (_, err) = aead.open(nil, alter_nonce, ciphertext, add_data)
                    if err == nil {
                        t.common.errorf("Open did not error when given different nonce than Sealed with")
                    }
                })
            }
        }
    })
    t.run("WrongAddData", function(mutable t: &testing::T) {
        for pt_len in lengths {
            for ad_len in lengths {
                if ad_len == 0 {
                    continue
                }
                t.run(fmt::sprintf("Plaintext-Length=%d,AddData-Length=%d", pt_len, ad_len), function(mutable t: &testing::T) {
                    let rng = new_rand_reader(t)
                    let nonce = ([byte])::with_length(aead.nonce_size())
                    rng.read(nonce)
                    let plaintext = ([byte])::with_length(pt_len)
                    let add_data = ([byte])::with_length(ad_len)
                    rng.read(plaintext)
                    rng.read(add_data)
                    let ciphertext = seal_msg(t, aead, nil, nonce, plaintext, add_data)
                    let mutable alter_ad = ([byte])::with_length(ad_len)
                    alter_ad.copy_from(add_data)
                    alter_ad[alter_ad.length() - 1] += 1
                    let (_, err) = aead.open(nil, nonce, ciphertext, alter_ad)
                    if err == nil {
                        t.common.errorf("Open did not error when given different Additional Data than Sealed with")
                    }
                })
            }
        }
    })
    t.run("WrongCiphertext", function(mutable t: &testing::T) {
        for pt_len in lengths {
            for ad_len in lengths {
                t.run(fmt::sprintf("Plaintext-Length=%d,AddData-Length=%d", pt_len, ad_len), function(mutable t: &testing::T) {
                    let rng = new_rand_reader(t)
                    let nonce = ([byte])::with_length(aead.nonce_size())
                    rng.read(nonce)
                    let plaintext = ([byte])::with_length(pt_len)
                    let add_data = ([byte])::with_length(ad_len)
                    rng.read(plaintext)
                    rng.read(add_data)
                    let ciphertext = seal_msg(t, aead, nil, nonce, plaintext, add_data)
                    let mutable alter_ct = ([byte])::with_length(ciphertext.length())
                    alter_ct.copy_from(ciphertext)
                    alter_ct[alter_ct.length() - 1] += 1
                    let (_, err) = aead.open(nil, nonce, alter_ct, add_data)
                    if err == nil {
                        t.common.errorf("Open did not error when given different ciphertext than was produced by Seal")
                    }
                })
            }
        }
    })
}

// Helper function to Seal a plaintext with additional data. Checks that
// ciphertext isn't bigger than the plaintext length plus Overhead()
function seal_msg(mutable t: &testing::T, aead: cipher::AEAD, mutable ciphertext: [byte], nonce: [byte], plaintext: [byte], add_data: [byte]) -> [byte] {
    t.common.helper()
    let initial_len = ciphertext.length()
    ciphertext = aead.seal(ciphertext, nonce, plaintext, add_data)
    let len_ct = ciphertext.length() - initial_len
    if len_ct > plaintext.length() + aead.overhead() {
        t.common.errorf("length of ciphertext from Seal exceeds length of plaintext by more than Overhead(); got %d, want <=%d", len_ct, plaintext.length() + aead.overhead())
    }
    return ciphertext
}

function is_deterministic(aead: cipher::AEAD) -> boolean {
    let nonce = ([byte])::with_length(aead.nonce_size())
    let add_data = "additional data" as [byte]
    let plaintext = "plaintext" as [byte]
    let ciphertext1 = aead.seal(nil, nonce, plaintext, add_data)
    let ciphertext2 = aead.seal(nil, nonce, plaintext, add_data)
    return bytes::equal(ciphertext1, ciphertext2)
}

// Helper function to Open and authenticate ciphertext. Checks that Open
// doesn't error (assuming ciphertext was well-formed with corresponding nonce
// and additional data).
function open_without_error(mutable t: &testing::T, aead: cipher::AEAD, mutable plaintext: [byte], nonce: [byte], ciphertext: [byte], add_data: [byte]) -> [byte] {
    t.common.helper()
    let mutable err: Error = nil
    (plaintext, err) = aead.open(plaintext, nonce, ciphertext, add_data)
    if err != nil {
        t.common.fatalf("Open returned error on properly formed ciphertext; got \"%s\", want \"nil\"", err)
    }
    return plaintext
}
