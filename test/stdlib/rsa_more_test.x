import bigint
import bytes
import crypto
import hex
import rsa
import testing

function main() {
    when rsa.generate_key(512) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: key) => {
            testing.equal(bigint.bit_length(key.public_key.n), 512, "key bit length")
            when rsa.private_key_validate(key) is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail("validate: " + e.message) }
            }
            let pre = rsa.precomputed_values(key)
            testing.equal(bigint.compare(pre.dp, bigint.from_integer(0)) > 0, true, "dp positive")
            let mutable mutable_key = key
            rsa.private_key_precompute(mutable_key)
            testing.equal(bigint.compare(mutable_key.precomputed.dq, bigint.from_integer(0)) > 0, true, "precomputed dq")
            let message = bytes.from_string("rsa more test message")
            let digest = crypto.sha256(message)
            when rsa.sign_pss(key, "SHA-256", digest, 0) is {
                Result.error(problem: e) => { testing.fail("pss sign: " + e.message) }
                Result.ok(value: sig) => {
                    testing.equal(bytes.length(sig), 64, "pss signature length")
                    when rsa.verify_pss(key.public_key, "SHA-256", digest, sig, 0) is {
                        Result.ok(value: u) => { }
                        Result.error(problem: e) => { testing.fail("pss verify auto: " + e.message) }
                    }
                    when rsa.verify_pss(key.public_key, "SHA-256", digest, sig, -1) is {
                        Result.ok(value: u) => { testing.fail("pss verify equals-hash accepted auto salt") }
                        Result.error(problem: e) => { }
                    }
                    let digest1 = crypto.sha1(message)
                    when rsa.sign_pss(key, "SHA-1", digest1, -1) is {
                        Result.error(problem: e) => { testing.fail("pss sign equals hash: " + e.message) }
                        Result.ok(value: sig2) => {
                            when rsa.verify_pss(key.public_key, "SHA-1", digest1, sig2, -1) is {
                                Result.ok(value: u) => { }
                                Result.error(problem: e) => { testing.fail("pss verify equals hash: " + e.message) }
                            }
                        }
                    }
                    when rsa.verify_pss(key.public_key, "SHA-256", crypto.sha256(bytes.from_string("other")), sig, 0) is {
                        Result.ok(value: u) => { testing.fail("bad pss digest accepted") }
                        Result.error(problem: e) => { }
                    }
                }
            }
            let label = bytes.from_string("label")
            when rsa.encrypt_oaep(key.public_key, "SHA-1", message, label) is {
                Result.error(problem: e) => { testing.fail("oaep encrypt: " + e.message) }
                Result.ok(value: ct) => {
                    testing.equal(bytes.length(ct), 64, "oaep ciphertext length")
                    when rsa.decrypt_oaep(key, "SHA-1", ct, label) is {
                        Result.ok(value: pt) => { testing.equal(hex.encode(pt), hex.encode(message), "oaep decrypt") }
                        Result.error(problem: e) => { testing.fail("oaep decrypt: " + e.message) }
                    }
                    when rsa.decrypt_oaep(key, "SHA-1", ct, bytes.from_string("bad")) is {
                        Result.ok(value: pt) => { testing.fail("bad oaep label accepted") }
                        Result.error(problem: e) => { }
                    }
                    let options = OAEPOptions(hash_kind: "SHA-1", label: label, mgf_hash_kind: "SHA-1")
                    when rsa.decrypt_oaep_with_options(key, ct, options) is {
                        Result.ok(value: pt) => { testing.equal(hex.encode(pt), hex.encode(message), "oaep options decrypt") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
            }
            when rsa.encrypt_pkcs1v15(key.public_key, bytes.from_string("short")) is {
                Result.ok(value: ct) => {
                    let fallback = bytes.from_string("ABCDEFGH")
                    when rsa.decrypt_pkcs1v15_session_key(key, ct, 8, fallback) is {
                        Result.ok(value: session) => {
                            testing.equal(hex.encode(session), hex.encode(fallback), "session key falls back for short plaintext")
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let bad_key = RsaPrivateKey(public_key: key.public_key, d: key.d, p: bigint.from_integer(5), q: key.q, primes: key.primes, precomputed: key.precomputed)
            when rsa.private_key_validate(bad_key) is {
                Result.ok(value: u) => { testing.fail("invalid key validated") }
                Result.error(problem: e) => { }
            }
        }
    }
    testing.equal(rsa.err_decryption().message, "crypto/rsa: decryption error", "err decryption")
    testing.equal(rsa.err_message_too_long().message, "crypto/rsa: message too long for RSA key size", "err message too long")
    testing.equal(rsa.err_verification().message, "crypto/rsa: verification error", "err verification")
    print("rsa more ok")
}
