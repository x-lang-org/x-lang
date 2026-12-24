import bytes
import ecdh
import hex
import hpke
import testing

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}

function to_hex(data: Bytes) -> string {
    return hex.encode(data)
}

function main() {
    let kem_result = hpke.new_kem(0x0020)
    let mutable kem = HpkeKEM(id: 0, curve: ecdh.x25519(), hash_kind: 1, kdf_id: 1, nsecret: 32, nsk: 32, nenc: 32)
    when kem_result is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: k) => { kem = k }
    }
    testing.equal(hpke.kem_id(kem), 0x0020, "x25519 kem id")
    let key_result = hpke.kem_generate_key(kem)
    let mutable priv = HpkePrivateKey(kem: kem, raw: bytes.new(), public: HpkePublicKey(kem: kem, raw: bytes.new()), pq_seed: bytes.new(), curve_raw: bytes.new())
    when key_result is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: k) => { priv = k }
    }
    let pub = hpke.private_key_public_key(priv)
    testing.equal(bytes.length(hpke.public_key_bytes(pub)), 32, "x25519 pub len")
    testing.equal(bytes.length(hpke.private_key_bytes(priv)), 32, "x25519 priv len")
    let kdf = hpke.hkdfsha256()
    let aead = hpke.aes128gcm()
    let info = bytes.from_string("hpke test info")
    let sender_result = hpke.new_sender(pub, kdf, aead, info)
    let mutable enc = bytes.new()
    let mutable sender = HpkeSender(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when sender_result is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: pair) => {
            let (enc_v, sender_v) = pair
            enc = enc_v
            sender = sender_v
        }
    }
    testing.equal(bytes.length(enc), 32, "enc len")
    let recipient_result = hpke.new_recipient(enc, priv, kdf, aead, info)
    let mutable recipient = HpkeRecipient(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when recipient_result is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: r) => { recipient = r }
    }
    let aad = bytes.from_string("aad")
    let pt = bytes.from_string("hello hpke")
    let ct_result = hpke.sender_seal(sender, aad, pt)
    let mutable ct = bytes.new()
    when ct_result is {
        Result.error(problem: e) => { testing.fail("seal: " + e.message) }
        Result.ok(value: c) => { ct = c }
    }
    testing.equal(bytes.length(ct), bytes.length(pt) + 16, "ciphertext len")
    when hpke.recipient_open(recipient, aad, ct) is {
        Result.error(problem: e) => { testing.fail("open: " + e.message) }
        Result.ok(value: opened) => {
            when bytes.to_string(opened) is {
                Result.ok(value: text) => { testing.equal(text, "hello hpke", "opened text") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
    }
    when hpke.sender_export(sender, "ctx", 32) is {
        Result.ok(value: e1) => {
            when hpke.recipient_export(recipient, "ctx", 32) is {
                Result.ok(value: e2) => { testing.is_true(bytes.equal(e1, e2), "export matches") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // One-shot Seal/Open with ChaCha20-Poly1305.
    let caead = hpke.chacha20poly1305()
    when hpke.seal(pub, kdf, caead, info, pt) is {
        Result.error(problem: e) => { testing.fail("seal one: " + e.message) }
        Result.ok(value: sealed) => {
            when hpke.open(priv, kdf, caead, info, sealed) is {
                Result.error(problem: e) => { testing.fail("open one: " + e.message) }
                Result.ok(value: opened) => {
                    when bytes.to_string(opened) is {
                        Result.ok(value: text) => { testing.equal(text, "hello hpke", "one-shot text") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
            }
        }
    }
    // RFC 9180 vector: X25519, HKDF-SHA256, AES-128-GCM base mode, first vector.
    let ikmR = from_hex("6db9df30aa07dd42ee5e8181afdb977e538f5e1fec8a06223f33f7013e525037")
    let ikmE = from_hex("7268600d403fce431561aef583ee1613527cff655c1343f29812e66706df3234")
    when hpke.kem_derive_key_pair(kem, ikmR) is {
        Result.error(problem: e) => { testing.fail("derive R: " + e.message) }
        Result.ok(value: rkey) => {
            testing.equal(to_hex(hpke.private_key_bytes(rkey)), "4012c550263fc8ad58375df3f557aac531d26850903e55a9f23f21d8534e8a48", "rfc clamped skRm")
            testing.equal(to_hex(hpke.public_key_bytes(hpke.private_key_public_key(rkey))), "3948cfe0ad1ddb695d780e59077195da6c56506b027329794ab02bca80815c4d", "rfc pkRm")
        }
    }
    when hpke.kem_derive_key_pair(kem, ikmE) is {
        Result.error(problem: e) => { testing.fail("derive E: " + e.message) }
        Result.ok(value: ekey) => {
            testing.equal(to_hex(hpke.public_key_bytes(hpke.private_key_public_key(ekey))), "37fda3567bdbd628e88668c3c8d7e97d1d1253b6d4ea6d44c150f741f1bf4431", "rfc enc")
        }
    }

    // P-256 RFC 9180 vector (DHKEM(P-256, HKDF-SHA256), AES-128-GCM).
    when hpke.new_kem(0x0010) is {
        Result.ok(value: p256kem) => {
            testing.equal(hpke.kem_id(p256kem), 0x0010, "p256 kem id")
            let p256ikmR = from_hex("668b37171f1072f3cf12ea8a236a45df23fc13b82af3609ad1e354f6ef817550")
            let p256ikmE = from_hex("04a92719c6195d5085104f469a8b9814d5838ff72b60501e2c4466e5e67b325ac98536d7b61a1af4b78e5b7f951c0900be863c403ce65c9bfcb9382657222d18c4")
            // Compute ephemeral public from ikmE using a deterministic DeriveKeyPair:
            // RFC uses DeriveKeyPair for both; extract the exact ikmE used below.
            let p256info = from_hex("4f6465206f6e2061204772656369616e2055726e")
            when hpke.kem_derive_key_pair(p256kem, p256ikmR) is {
                Result.error(problem: e) => { testing.fail("p256 derive: " + e.message) }
                Result.ok(value: rkey) => {
                    testing.equal(to_hex(hpke.public_key_bytes(hpke.private_key_public_key(rkey))), "04fe8c19ce0905191ebc298a9245792531f26f0cece2460639e8bc39cb7f706a826a779b4cf969b8a0e539c7f62fb3d30ad6aa8f80e30f1d128aafd68a2ce72ea0", "p256 pkRm")
                    let rpub = hpke.private_key_public_key(rkey)
                    when hpke.new_sender(rpub, hpke.hkdfsha256(), hpke.aes128gcm(), p256info) is {
                        Result.ok(value: spair) => {
                            let (penc, psender_v) = spair
                            let mutable psender = psender_v
                            when hpke.new_recipient(penc, rkey, hpke.hkdfsha256(), hpke.aes128gcm(), p256info) is {
                                Result.ok(value: prec_v) => {
                                    let mutable prec = prec_v
                                    let paad = bytes.from_string("aad")
                                    let ppt = bytes.from_string("plaintext")
                                    when hpke.sender_seal(psender, paad, ppt) is {
                                        Result.ok(value: pct) => {
                                            when hpke.recipient_open(prec, paad, pct) is {
                                                Result.ok(value: popened) => {
                                                    testing.is_true(bytes.equal(popened, ppt), "p256 roundtrip")
                                                }
                                                Result.error(problem: e) => { testing.fail("p256 open: " + e.message) }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail("p256 seal: " + e.message) }
                                    }
                                    when hpke.sender_export(psender, "exp", 16) is {
                                        Result.ok(value: pe1) => {
                                            when hpke.recipient_export(prec, "exp", 16) is {
                                                Result.ok(value: pe2) => { testing.is_true(bytes.equal(pe1, pe2), "p256 export") }
                                                Result.error(problem: e) => { testing.fail(e.message) }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail("p256 recipient: " + e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail("p256 sender: " + e.message) }
                    }
                }
            }
        }
        Result.error(problem: e) => { testing.fail("p256 new kem: " + e.message) }
    }
    // P-384 and P-521 roundtrips with AES-256-GCM.
    when hpke.new_kem(0x0011) is {
        Result.ok(value: p384kem) => {
            when hpke.kem_generate_key(p384kem) is {
                Result.ok(value: p384priv) => {
                    let p384pub = hpke.private_key_public_key(p384priv)
                    testing.equal(bytes.length(hpke.public_key_bytes(p384pub)), 97, "p384 pub len")
                    when hpke.seal(p384pub, hpke.hkdfsha384(), hpke.aes256gcm(), bytes.from_string("i"), bytes.from_string("p384")) is {
                        Result.ok(value: sealed) => {
                            when hpke.open(p384priv, hpke.hkdfsha384(), hpke.aes256gcm(), bytes.from_string("i"), sealed) is {
                                Result.ok(value: opened) => {
                                    when bytes.to_string(opened) is {
                                        Result.ok(value: text) => { testing.equal(text, "p384", "p384 roundtrip") }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail("p384 open: " + e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail("p384 seal: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("p384 key: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("p384 new kem: " + e.message) }
    }
    when hpke.new_kem(0x0012) is {
        Result.ok(value: p521kem) => {
            testing.equal(hpke.kem_id(p521kem), 0x0012, "p521 kem id")
            when hpke.kem_generate_key(p521kem) is {
                Result.ok(value: p521priv) => {
                    let p521pub = hpke.private_key_public_key(p521priv)
                    testing.equal(bytes.length(hpke.public_key_bytes(p521pub)), 133, "p521 pub len")
                    when hpke.seal(p521pub, hpke.hkdfsha512(), hpke.aes256gcm(), bytes.from_string("i"), bytes.from_string("p521")) is {
                        Result.ok(value: sealed) => {
                            when hpke.open(p521priv, hpke.hkdfsha512(), hpke.aes256gcm(), bytes.from_string("i"), sealed) is {
                                Result.ok(value: opened) => {
                                    when bytes.to_string(opened) is {
                                        Result.ok(value: text) => { testing.equal(text, "p521", "p521 roundtrip") }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail("p521 open: " + e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail("p521 seal: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("p521 key: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("p521 new kem: " + e.message) }
    }
    // SHAKE KDF one-stage context and export-only AEAD.
    let shake = hpke.shake128()
    let export_aead = hpke.export_only()
    when hpke.new_sender(pub, shake, export_aead, info) is {
        Result.ok(value: spair) => {
            let (senc, ssender_v) = spair
            let mutable ssender = ssender_v
            when hpke.new_recipient(senc, priv, shake, export_aead, info) is {
                Result.ok(value: srec_v) => {
                    let mutable srec = srec_v
                    when hpke.sender_export(ssender, "ctx", 32) is {
                        Result.ok(value: se1) => {
                            when hpke.recipient_export(srec, "ctx", 32) is {
                                Result.ok(value: se2) => { testing.is_true(bytes.equal(se1, se2), "shake export matches") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when hpke.sender_seal(ssender, bytes.new(), bytes.from_string("x")) is {
                        Result.ok(value: _) => { testing.fail("export-only seal should fail") }
                        Result.error(problem: _) => { }
                    }
                }
                Result.error(problem: e) => { testing.fail("shake recipient: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("shake sender: " + e.message) }
    }
    // ECDH key wrappers.
    when ecdh.generate_key(ecdh.p256()) is {
        Result.ok(value: ecpriv) => {
            when hpke.new_dhkem_private_key(ecpriv) is {
                Result.ok(value: hkpriv) => {
                    testing.equal(hpke.kem_id(hpke.private_key_kem(hkpriv)), 0x0010, "wrapper priv kem")
                    when hpke.new_dhkem_public_key(ecdh.private_key_public(ecpriv)) is {
                        Result.ok(value: hkpub) => { testing.equal(hpke.public_key_kem(hkpub).id, 0x0010, "wrapper pub kem") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("wrapper priv: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("hpke ok")
}
