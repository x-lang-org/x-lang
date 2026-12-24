import bigint
import bytes
import ecdsa
import elliptic
import pkix
import rsa
import testing
import x509

function main() {
    let aes128_pem = "-----BEGIN TEST DATA-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: AES-128-CBC,0102030405060708090a0b0c0d0e0f10\n\nqIWV2PHBujLJph7BLteQCDWKp4bUnPDd2c/W4yfO6Tw=\n-----END TEST DATA-----\n"
    let aes256_pem = "-----BEGIN TEST DATA-----\nProc-Type: 4,ENCRYPTED\nDEK-Info: AES-256-CBC,0102030405060708090a0b0c0d0e0f10\n\n6IU7t4IAEKdceJMYCTypDQOTWwWDZAmP6F4xzCWnN+E=\n-----END TEST DATA-----\n"
    let password = bytes.from_string("secret-pass")
    when x509.pem_decode(aes128_pem) is {
        Result.error(problem: e) => { testing.fail("decode encrypted pem: " + e.message) }
        Result.ok(value: block) => {
            testing.equal(block.type_name, "TEST DATA", "encrypted pem type")
            testing.equal(block.headers.length(), 2, "encrypted pem headers")
            testing.is_true(x509.is_encrypted_pem_block(block), "is encrypted pem")
            when x509.decrypt_pem_block(block, password) is {
                Result.error(problem: e) => { testing.fail("decrypt aes128: " + e.message) }
                Result.ok(value: plain) => {
                    when bytes.to_string(plain) is {
                        Result.ok(value: text) => { testing.equal(text, "hello encrypted pem payload", "aes128 pem plaintext") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
            }
            when x509.decrypt_pem_block(block, bytes.from_string("wrong")) is {
                Result.ok(value: _) => { testing.fail("wrong password accepted") }
                Result.error(problem: _) => { }
            }
        }
    }
    when x509.pem_decode(aes256_pem) is {
        Result.error(problem: e) => { testing.fail("decode aes256 pem: " + e.message) }
        Result.ok(value: block) => {
            when x509.decrypt_pem_block(block, password) is {
                Result.error(problem: e) => { testing.fail("decrypt aes256: " + e.message) }
                Result.ok(value: plain) => {
                    when bytes.to_string(plain) is {
                        Result.ok(value: text) => { testing.equal(text, "hello encrypted pem payload", "aes256 pem plaintext") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
            }
        }
    }
    let plain = bytes.from_string("round trip message")
    let ciphers = [x509.PEMCIPHER_DES, x509.PEMCIPHER_3DES, x509.PEMCIPHER_AES128, x509.PEMCIPHER_AES192, x509.PEMCIPHER_AES256]
    let mutable ci = 0
    while ci < ciphers.length() {
        let kind = ciphers[ci]
        when x509.encrypt_pem_block("TEST DATA", plain, password, kind) is {
            Result.error(problem: e) => { testing.fail("encrypt pem: " + e.message) }
            Result.ok(value: block) => {
                let pem_text = x509.pem_encode_headers(block.type_name, block.bytes, block.headers)
                when x509.pem_decode(pem_text) is {
                    Result.error(problem: e) => { testing.fail("decode roundtrip pem: " + e.message) }
                    Result.ok(value: parsed) => {
                        testing.is_true(x509.is_encrypted_pem_block(parsed), "roundtrip encrypted flag")
                        when x509.decrypt_pem_block(parsed, password) is {
                            Result.error(problem: e) => { testing.fail("decrypt roundtrip: " + e.message) }
                            Result.ok(value: recovered) => {
                                testing.is_true(bytes.equal(recovered, plain), "pem roundtrip plaintext")
                            }
                        }
                    }
                }
            }
        }
        ci += 1
    }
    let plain_block = X509PemBlock(type_name: "TEST DATA", bytes: bytes.from_string("abc"), headers: [])
    testing.is_true(not x509.is_encrypted_pem_block(plain_block), "plain pem block not encrypted")

    // RSA PKCS#1 and PKCS#8 marshaling roundtrip.
    when rsa.generate_key(512) is {
        Result.error(problem: e) => { testing.fail("rsa generate: " + e.message) }
        Result.ok(value: rsa_key) => {
            let pkcs1 = x509.marshal_pkcs1_private_key(rsa_key)
            when x509.parse_pkcs1_private_key(pkcs1) is {
                Result.error(problem: e) => { testing.fail("parse marshaled pkcs1: " + e.message) }
                Result.ok(value: parsed) => {
                    testing.equal(bigint.compare(parsed.public_key.n, rsa_key.public_key.n), 0, "pkcs1 n roundtrip")
                    testing.equal(bigint.compare(parsed.d, rsa_key.d), 0, "pkcs1 d roundtrip")
                    testing.equal(bigint.compare(parsed.p, rsa_key.p), 0, "pkcs1 p roundtrip")
                    testing.equal(bigint.compare(parsed.q, rsa_key.q), 0, "pkcs1 q roundtrip")
                }
            }
            let wrapper = X509PrivateKey(kind: "RSA", rsa_key: rsa_key, ec_key: x509.dummy_ec_private(), ed25519_seed: bytes.new())
            when x509.marshal_pkcs8_private_key(wrapper) is {
                Result.error(problem: e) => { testing.fail("marshal pkcs8 rsa: " + e.message) }
                Result.ok(value: der) => {
                    when x509.parse_pkcs8_private_key(der) is {
                        Result.error(problem: e) => { testing.fail("parse pkcs8 rsa: " + e.message) }
                        Result.ok(value: k) => {
                            testing.equal(k.kind, "RSA", "pkcs8 rsa kind")
                            testing.equal(bigint.compare(k.rsa_key.d, rsa_key.d), 0, "pkcs8 rsa d roundtrip")
                        }
                    }
                }
            }
        }
    }

    // EC private key marshaling roundtrip (P-256).
    when ecdsa.generate_key(elliptic.p256()) is {
        Result.error(problem: e) => { testing.fail("ec generate: " + e.message) }
        Result.ok(value: ec_key) => {
            when x509.marshal_ec_private_key(ec_key) is {
                Result.error(problem: e) => { testing.fail("marshal ec: " + e.message) }
                Result.ok(value: der) => {
                    when x509.parse_ec_private_key(der) is {
                        Result.error(problem: e) => { testing.fail("parse ec: " + e.message) }
                        Result.ok(value: parsed) => {
                            testing.equal(bigint.compare(parsed.d, ec_key.d), 0, "ec d roundtrip")
                        }
                    }
                }
            }
            let wrapper = X509PrivateKey(kind: "ECDSA", rsa_key: x509.dummy_rsa_private(), ec_key: ec_key, ed25519_seed: bytes.new())
            when x509.marshal_pkcs8_private_key(wrapper) is {
                Result.error(problem: e) => { testing.fail("marshal pkcs8 ec: " + e.message) }
                Result.ok(value: der) => {
                    when x509.parse_pkcs8_private_key(der) is {
                        Result.error(problem: e) => { testing.fail("parse pkcs8 ec: " + e.message) }
                        Result.ok(value: k) => {
                            testing.equal(k.kind, "ECDSA", "pkcs8 ec kind")
                            testing.equal(bigint.compare(k.ec_key.d, ec_key.d), 0, "pkcs8 ec d roundtrip")
                        }
                    }
                }
            }
        }
    }

    // Ed25519 PKCS#8 roundtrip.
    let mutable seed = bytes.from_string("0123456789abcdef0123456789abcdef")
    let ed_wrapper = X509PrivateKey(kind: "Ed25519", rsa_key: x509.dummy_rsa_private(), ec_key: x509.dummy_ec_private(), ed25519_seed: seed)
    when x509.marshal_pkcs8_private_key(ed_wrapper) is {
        Result.error(problem: e) => { testing.fail("marshal pkcs8 ed25519: " + e.message) }
        Result.ok(value: der) => {
            when x509.parse_pkcs8_private_key(der) is {
                Result.error(problem: e) => { testing.fail("parse pkcs8 ed25519: " + e.message) }
                Result.ok(value: k) => {
                    testing.equal(k.kind, "Ed25519", "pkcs8 ed25519 kind")
                    testing.is_true(bytes.equal(k.ed25519_seed, seed), "pkcs8 ed25519 seed roundtrip")
                }
            }
        }
    }

    // CheckCRLSignature with mismatched issuer fails.
    let dummy_cert = x509.dummy_certificate()
    let mutable empty_entries: [X509RevocationListEntry] = []
    let mutable empty_exts: [PkixExtension] = []
    let crl = X509RevocationList(raw: bytes.new(), raw_tbs: bytes.new(), issuer: pkix.name_new(), raw_issuer: bytes.from_string("issuer"), signature_algorithm: "Ed25519", raw_signature_algorithm: bytes.new(), signature: bytes.new(), this_update: "", next_update: "", revoked: empty_entries, extensions: empty_exts, extra_extensions: empty_exts, authority_key_id: bytes.new(), number: bigint.from_integer(0))
    let crl_result = x509.certificate_check_crl_signature(dummy_cert, crl)
    let mutable crl_failed = false
    when crl_result is {
        Result.error(problem: _) => { crl_failed = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(crl_failed, "check crl signature rejects mismatched issuer")
    print("x509 pem marshal ok")
}
