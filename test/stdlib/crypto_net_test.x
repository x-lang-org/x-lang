import aes
import bytes
import chacha
import crypto
import ed25519
import errors
import rc4
import hex
import http
import testing
import x25519

function decode_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail("hex decode failed: " + e.message) }
    }
    return bytes.new()
}

function expect_ok_hex(result: Result<Bytes, Error>, expected: string, label: string) {
    when result is {
        Result.ok(value: data) => { testing.equal(hex.encode(data), expected, label) }
        Result.error(problem: e) => { testing.fail(label + ": unexpected error " + e.message) }
    }
}

function main() {
    // FIPS 197 AES block cipher vectors.
    let key128 = decode_hex("000102030405060708090a0b0c0d0e0f")
    let key192 = decode_hex("000102030405060708090a0b0c0d0e0f1011121314151617")
    let key256 = decode_hex("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
    when aes.new_cipher(key128) is {
        Result.ok(value: cipher) => {
            when aes.encrypt_block(cipher, decode_hex("00112233445566778899aabbccddeeff")) is {
                Result.ok(value: out) => { testing.equal(hex.encode(out), "69c4e0d86a7b0430d8cdb78070b4c55a", "aes128 encrypt") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when aes.new_cipher(key128) is {
        Result.ok(value: cipher) => {
            when aes.decrypt_block(cipher, decode_hex("69c4e0d86a7b0430d8cdb78070b4c55a")) is {
                Result.ok(value: out) => { testing.equal(hex.encode(out), "00112233445566778899aabbccddeeff", "aes128 decrypt") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when aes.new_cipher(key192) is {
        Result.ok(value: cipher) => {
            when aes.encrypt_block(cipher, decode_hex("00112233445566778899aabbccddeeff")) is {
                Result.ok(value: out) => { testing.equal(hex.encode(out), "dda97ca4864cdfe06eaf70a0ec0d7191", "aes192 encrypt") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when aes.new_cipher(key256) is {
        Result.ok(value: cipher) => {
            when aes.encrypt_block(cipher, decode_hex("00112233445566778899aabbccddeeff")) is {
                Result.ok(value: out) => { testing.equal(hex.encode(out), "8ea2b7ca516745bfeafc49904b496089", "aes256 encrypt") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(aes.new_cipher(bytes.from_string("short")), ErrorKind.invalid_input))

    // NIST SP 800-38A CBC and CTR vectors (AES-128).
    let nist_key = decode_hex("2b7e151628aed2a6abf7158809cf4f3c")
    when aes.new_cipher(nist_key) is {
        Result.ok(value: cipher) => {
            let cbc_pt = decode_hex("6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e51")
            let cbc_iv = decode_hex("000102030405060708090a0b0c0d0e0f")
            let cbc_expected = "7649abac8119b246cee98e9b12e9197d5086cb9b507219ee95db113a917678b2"
            expect_ok_hex(aes.cbc_encrypt(cipher, cbc_iv, cbc_pt), cbc_expected, "aes cbc encrypt")
            expect_ok_hex(aes.cbc_decrypt(cipher, cbc_iv, decode_hex(cbc_expected)), "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e51", "aes cbc decrypt")
            let ctr_iv = decode_hex("f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff")
            let ctr_pt = decode_hex("6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e51")
            let ctr_expected = "874d6191b620e3261bef6864990db6ce9806f66b7970fdff8617187bb9fffdff"
            expect_ok_hex(aes.ctr_xor(cipher, ctr_iv, ctr_pt), ctr_expected, "aes ctr")
            expect_ok_hex(aes.ctr_xor(cipher, ctr_iv, decode_hex(ctr_expected)), "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e51", "aes ctr decrypt")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // NIST GCM test vectors (McGrew & Viega).
    let zero_key = decode_hex("00000000000000000000000000000000")
    let zero_iv = decode_hex("000000000000000000000000")
    when aes.new_cipher(zero_key) is {
        Result.ok(value: cipher) => {
            let empty = bytes.new()
            expect_ok_hex(aes.gcm_seal(cipher, zero_iv, empty, empty), "58e2fccefa7e3061367f1d57a4e7455a", "gcm empty")
            let block = decode_hex("00000000000000000000000000000000")
            expect_ok_hex(aes.gcm_seal(cipher, zero_iv, block, empty), "0388dace60b6a392f328c2b971b2fe78ab6e47d42cec13bdf53a67b21257bddf", "gcm zero block")
            let opened = aes.gcm_open(cipher, zero_iv, decode_hex("0388dace60b6a392f328c2b971b2fe78ab6e47d42cec13bdf53a67b21257bddf"), empty)
            expect_ok_hex(opened, "00000000000000000000000000000000", "gcm zero block open")
            let tampered = aes.gcm_open(cipher, zero_iv, decode_hex("0388dace60b6a392f328c2b971b2fe78ab6e47d42cec13bdf53a67b21257bdde"), empty)
            testing.is_true(errors.is_kind(tampered, ErrorKind.invalid_data), "gcm tamper rejected")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let gcm_key = decode_hex("feffe9928665731c6d6a8f9467308308")
    let gcm_iv = decode_hex("cafebabefacedbaddecaf888")
    let gcm_pt = decode_hex("d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b391aafd255")
    let gcm_expected = "42831ec2217774244b7221b784d0d49ce3aa212f2c02a4e035c17e2329aca12e21d514b25466931c7d8f6a5aac84aa051ba30b396a0aac973d58e091473f59854d5c2af327cd64a62cf35abd2ba6fab4"
    when aes.new_cipher(gcm_key) is {
        Result.ok(value: cipher) => {
            expect_ok_hex(aes.gcm_seal(cipher, gcm_iv, gcm_pt, bytes.new()), gcm_expected, "gcm 64-byte message")
            expect_ok_hex(aes.gcm_open(cipher, gcm_iv, decode_hex(gcm_expected), bytes.new()), "d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b391aafd255", "gcm 64-byte open")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // RFC 8439 ChaCha20 block, stream, Poly1305 and AEAD vectors.
    let cc_key = decode_hex("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
    let cc_nonce = decode_hex("000000000000004a00000000")
    let cc_block_nonce = decode_hex("000000090000004a00000000")
    expect_ok_hex(chacha.block(cc_key, 1, cc_block_nonce), "10f1e7e4d13b5915500fdd1fa32071c4c7d1f4c733c068030422aa9ac3d46c4ed2826446079faa0914c2d705d98b02a2b5129cd1de164eb9cbd083e8a2503c4e", "chacha20 block")
    let cc_plain = bytes.from_string("Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it.")
    let cc_expected = "6e2e359a2568f98041ba0728dd0d6981e97e7aec1d4360c20a27afccfd9fae0bf91b65c5524733ab8f593dabcd62b3571639d624e65152ab8f530c359f0861d807ca0dbf500d6a6156a38e088a22b65e52bc514d16ccf806818ce91ab77937365af90bbf74a35be6b40b8eedf2785e42874d"
    expect_ok_hex(chacha.xor(cc_key, 1, cc_nonce, cc_plain), cc_expected, "chacha20 xor")
    let poly_key = decode_hex("85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b")
    expect_ok_hex(chacha.poly1305(poly_key, bytes.from_string("Cryptographic Forum Research Group")), "a8061dc1305136c6c22b8baf0c0127a9", "poly1305")
    let aead_key = decode_hex("808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f")
    let aead_nonce = decode_hex("070000004041424344454647")
    let aead_aad = decode_hex("50515253c0c1c2c3c4c5c6c7")
    let aead_expected = "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b61161ae10b594f09e26a7e902ecbd0600691"
    expect_ok_hex(chacha.aead_seal(aead_key, aead_nonce, cc_plain, aead_aad), aead_expected, "chacha20poly1305 seal")
    expect_ok_hex(chacha.aead_open(aead_key, aead_nonce, decode_hex(aead_expected), aead_aad), hex.encode(cc_plain), "chacha20poly1305 open")
    // RFC 7748 X25519 test vector.
    let alice_private = decode_hex("77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a")
    let bob_private = decode_hex("5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb")
    expect_ok_hex(x25519.public_key(alice_private), "8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a", "x25519 alice public")
    expect_ok_hex(x25519.public_key(bob_private), "de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f", "x25519 bob public")
    expect_ok_hex(x25519.shared_secret(alice_private, decode_hex("de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f")), "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742", "x25519 shared alice")
    expect_ok_hex(x25519.shared_secret(bob_private, decode_hex("8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a")), "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742", "x25519 shared bob")
    // RFC 8032 Ed25519 test vectors 1 and 2.
    let seed1 = decode_hex("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")
    expect_ok_hex(ed25519.public_key(seed1), "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a", "ed25519 public key 1")
    let sig1 = ed25519.sign(seed1, bytes.new())
    expect_ok_hex(sig1, "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b", "ed25519 sign 1")
    when sig1 is {
        Result.ok(value: sig_bytes) => {
            testing.is_true(ed25519.verify(decode_hex("d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"), bytes.new(), sig_bytes), "ed25519 verify 1")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let seed2 = decode_hex("4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb")
    let msg2 = decode_hex("72")
    expect_ok_hex(ed25519.public_key(seed2), "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c", "ed25519 public key 2")
    let sig2 = ed25519.sign(seed2, msg2)
    expect_ok_hex(sig2, "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00", "ed25519 sign 2")
    when sig2 is {
        Result.ok(value: sig_bytes) => {
            testing.is_true(ed25519.verify(decode_hex("3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"), msg2, sig_bytes), "ed25519 verify 2")
            let bad = bytes.copy(sig_bytes)
            bytes.set(bad, 0, (_runtime_bytes_get(bad, 0) ^ 1) & 255)
            testing.is_false(ed25519.verify(decode_hex("3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"), msg2, bad), "ed25519 reject tampered")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // RC4 published test vectors (key "Key" / "Wiki").
    when rc4.new_cipher(bytes.from_string("Key")) is {
        Result.ok(value: cipher_value) => {
            let mutable cipher = cipher_value
            testing.equal(hex.encode(rc4.xor_key_stream(cipher, bytes.from_string("Plaintext"))), "bbf316e8d940af0ad3", "rc4 Key vector")
            rc4.reset(cipher)
            testing.equal(hex.encode(rc4.xor_key_stream(cipher, bytes.from_string("Plaintext"))), "bbf316e8d940af0ad3", "rc4 reset")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when rc4.new_cipher(bytes.from_string("Wiki")) is {
        Result.ok(value: cipher_value) => {
            let mutable cipher = cipher_value
            testing.equal(hex.encode(rc4.xor_key_stream(cipher, bytes.from_string("pedia"))), "1021bf0420", "rc4 Wiki vector")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(rc4.new_cipher(bytes.new()), ErrorKind.invalid_input), "rc4 rejects empty key")
    // HTTP canonical header key (net/http, net/textproto).
    testing.equal(http.canonical_header_key("content-type"), "Content-Type", "canonical header key")
    testing.equal(http.canonical_header_key("HOST"), "Host", "canonical header upper")
    testing.equal(http.canonical_header_key("x-custom-id"), "X-Custom-Id", "canonical header dashes")
    testing.equal(http.canonical_header_key("bad key"), "bad key", "canonical header invalid passthrough")
    print("aes ok")
}
