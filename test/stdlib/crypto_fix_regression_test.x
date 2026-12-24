import aes
import bigint
import bytes
import crypto
import ed25519
import errors
import hex
import hpke
import rsa
import sha3
import testing

function decode_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail("hex decode failed: " + e.message) }
    }
    return bytes.new()
}

function expect_hex(result: Result<Bytes, Error>, expected: string, label: string) {
    when result is {
        Result.ok(value: data) => { testing.equal(hex.encode(data), expected, label) }
        Result.error(problem: e) => { testing.fail(label + ": unexpected error " + e.message) }
    }
}

function expect_invalid_input_bytes(result: Result<Bytes, Error>, label: string) {
    testing.is_true(errors.is_kind(result, ErrorKind.invalid_input), label)
}

function expect_invalid_input_unit(result: Result<unit, Error>, label: string) {
    testing.is_true(errors.is_kind(result, ErrorKind.invalid_input), label)
}

function expect_invalid_input_bigint(result: Result<BigInt, Error>, label: string) {
    testing.is_true(errors.is_kind(result, ErrorKind.invalid_input), label)
}

function expect_ok_unit(result: Result<unit, Error>, label: string) {
    let mutable ok = false
    let mutable message = ""
    when result is {
        Result.ok(value: _) => { ok = true }
        Result.error(problem: e) => { message = e.message }
    }
    let mutable detail = label
    if message.length() > 0 then { detail = label + ": " + message }
    testing.is_true(ok, detail)
}

function expect_rejected_unit(result: Result<unit, Error>, label: string) {
    let mutable rejected = false
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { rejected = true }
    }
    testing.is_true(rejected, label)
}

function padded_sum_of_signature(sig: Bytes, modulus: BigInt, k: integer) -> Bytes {
    let s = bigint.set_bytes(sig)
    let sum = bigint.add(s, modulus)
    let raw = bigint.bytes(sum)
    testing.is_true(bytes.length(raw) <= k, "malleable signature fits key size")
    let out = bytes.new()
    let mutable i = 0
    while i < k - bytes.length(raw) {
        bytes.append(out, 0)
        i += 1
    }
    bytes.append_bytes(out, raw)
    return out
}

function main() {
    // AES CFB-128 partial-block vectors (independent Python cryptography KATs).
    let nist_key = decode_hex("2b7e151628aed2a6abf7158809cf4f3c")
    let cfb_iv = decode_hex("000102030405060708090a0b0c0d0e0f")
    let ctr_iv = decode_hex("f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff")
    when aes.new_cipher(nist_key) is {
        Result.ok(value: cipher) => {
            expect_hex(aes.cfb_encrypt(cipher, cfb_iv, decode_hex("03")),
                "53", "cfb encrypt 1 byte")
            expect_hex(aes.cfb_decrypt(cipher, cfb_iv, decode_hex("53")),
                "03", "cfb decrypt 1 byte")
            expect_hex(aes.cfb_encrypt(cipher, cfb_iv, decode_hex("03142536")),
                "53ea42fa", "cfb encrypt 4 bytes")
            expect_hex(aes.cfb_decrypt(cipher, cfb_iv, decode_hex("53ea42fa")),
                "03142536", "cfb decrypt 4 bytes")
            expect_hex(aes.cfb_encrypt(cipher, cfb_iv,
                    decode_hex("031425364758697a8b9cadbecfe0f1")),
                "53ea42fade355bcc51959a57544f1d", "cfb encrypt 15 bytes")
            expect_hex(aes.cfb_decrypt(cipher, cfb_iv,
                    decode_hex("53ea42fade355bcc51959a57544f1d")),
                "031425364758697a8b9cadbecfe0f1", "cfb decrypt 15 bytes")
            expect_hex(aes.cfb_encrypt(cipher, cfb_iv,
                    decode_hex("031425364758697a8b9cadbecfe0f10213")),
                "53ea42fade355bcc51959a57544f1d623b", "cfb encrypt 17 bytes")
            expect_hex(aes.cfb_decrypt(cipher, cfb_iv,
                    decode_hex("53ea42fade355bcc51959a57544f1d623b")),
                "031425364758697a8b9cadbecfe0f10213", "cfb decrypt 17 bytes")
            expect_hex(aes.cfb_encrypt(cipher, cfb_iv,
                    decode_hex("031425364758697a8b9cadbecfe0f102132435465768798a9bacbdcedff001")),
                "53ea42fade355bcc51959a57544f1d623b9d3c243b813e8291533b1fa97fe7",
                "cfb encrypt 31 bytes")
            expect_hex(aes.cfb_decrypt(cipher, cfb_iv,
                    decode_hex("53ea42fade355bcc51959a57544f1d623b9d3c243b813e8291533b1fa97fe7")),
                "031425364758697a8b9cadbecfe0f102132435465768798a9bacbdcedff001",
                "cfb decrypt 31 bytes")

            // AES CTR partial final blocks after removing dead remaining logic.
            expect_hex(aes.ctr_xor(cipher, ctr_iv,
                    decode_hex("031425364758697a8b9cadbecfe0f10213")),
                "ef98fa45df3815ca794ebbcb257e50e625", "ctr encrypt 17 bytes")
            expect_hex(aes.ctr_xor(cipher, ctr_iv,
                    decode_hex("ef98fa45df3815ca794ebbcb257e50e625")),
                "031425364758697a8b9cadbecfe0f10213", "ctr decrypt 17 bytes")
            expect_hex(aes.ctr_xor(cipher, ctr_iv,
                    decode_hex("031425364758697a8b9cadbecfe0f102132435465768798a9bacbdcedff001")),
                "ef98fa45df3815ca794ebbcb257e50e6250f497a301b28e9830cca1923a072",
                "ctr encrypt 31 bytes")
            expect_hex(aes.ctr_xor(cipher, ctr_iv,
                    decode_hex("ef98fa45df3815ca794ebbcb257e50e6250f497a301b28e9830cca1923a072")),
                "031425364758697a8b9cadbecfe0f102132435465768798a9bacbdcedff001",
                "ctr decrypt 31 bytes")

            // GCM open must reject invalid tag sizes before slicing/verification.
            let zero_nonce = decode_hex("000000000000000000000000")
            let sealed = decode_hex(
                "0000000000000000000000000000000000000000000000000000000000000000")
            let empty = bytes.new()
            expect_invalid_input_bytes(
                aes.aead_open(aes.new_gcm(cipher, 12, 11), zero_nonce, sealed, empty),
                "gcm open rejects tag size 11")
            expect_invalid_input_bytes(
                aes.aead_open(aes.new_gcm(cipher, 12, 17), zero_nonce, sealed, empty),
                "gcm open rejects tag size 17")
            expect_invalid_input_bytes(
                aes.aead_open(aes.new_gcm(cipher, 12, 0), zero_nonce, sealed, empty),
                "gcm open rejects tag size 0")
            expect_invalid_input_bytes(
                aes.aead_open(aes.new_gcm(cipher, 12, 20), zero_nonce, sealed, empty),
                "gcm open rejects tag size 20")
        }
        Result.error(problem: e) => { testing.fail("aes new_cipher: " + e.message) }
    }

    // SHA3 SP800-185 right_encode byte order and marshal/unmarshal guards.
    testing.equal(hex.encode(sha3.right_encode(0)), "0001", "sha3 right_encode zero")
    testing.equal(hex.encode(sha3.right_encode(1)), "0101", "sha3 right_encode one")
    testing.equal(hex.encode(sha3.right_encode(256)), "010002", "sha3 right_encode 256")
    testing.equal(hex.encode(sha3.right_encode(258)), "010202", "sha3 right_encode 258")
    let mutable h = sha3.new_hash_kind(256)
    when sha3.hash_write(h, bytes.from_string("abc")) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("sha3 hash_write: " + e.message) }
    }
    when sha3.hash_marshal_binary(h) is {
        Result.ok(value: raw) => {
            let bad_raw = bytes.copy(raw)
            bytes.set(bad_raw, 6, 1)
            let mutable restored = Sha3Hash(kind: 0, rate: 0, output_size: 0, data: bytes.new())
            expect_invalid_input_unit(
                sha3.hash_unmarshal_binary(restored, bad_raw),
                "sha3 hash unmarshal rejects nonzero offset byte")
            let mutable restored_ok = Sha3Hash(kind: 0, rate: 0, output_size: 0, data: bytes.new())
            when sha3.hash_unmarshal_binary(restored_ok, raw) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("sha3 hash unmarshal valid: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("sha3 hash_marshal_binary: " + e.message) }
    }
    let mutable shake_too_far = ShakeHash(kind: 256, rate: 136, data: bytes.new(), read_offset: 256)
    expect_invalid_input_bytes(sha3.shake_marshal_binary(shake_too_far),
        "sha3 shake marshal rejects offset 256")
    let mutable shake_boundary = ShakeHash(kind: 256, rate: 136, data: bytes.new(), read_offset: 255)
    when sha3.shake_marshal_binary(shake_boundary) is {
        Result.ok(value: raw255) => { testing.equal(bytes.length(raw255), 7, "sha3 shake marshal offset 255 length") }
        Result.error(problem: e) => { testing.fail("sha3 shake marshal offset 255: " + e.message) }
    }

    // Ed25519 recover_x rejects non-canonical negative zero (x=0, sign bit 1).
    when ed25519.make_params() is {
        Result.ok(value: params) => {
            let one = bigint.from_integer(1)
            expect_invalid_input_bigint(
                ed25519.recover_x(one, 1, params.p, params.d, params.sqrt_m1),
                "ed25519 reject non-canonical negative zero")
            when ed25519.recover_x(one, 0, params.p, params.d, params.sqrt_m1) is {
                Result.ok(value: x) => {
                    testing.equal(bigint.to_string(x), "0", "ed25519 canonical zero accepted")
                }
                Result.error(problem: e) => { testing.fail("ed25519 canonical zero: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("ed25519 make_params: " + e.message) }
    }

    // HPKE next_nonce: RFC last-8-byte XOR for n>=8, safe fallback for n<8.
    let seq = 0x0102030405060708
    testing.equal(hex.encode(hpke.next_nonce(decode_hex("00000000000000"), seq)),
        "01020304050607", "hpke nonce short 7")
    testing.equal(hex.encode(hpke.next_nonce(decode_hex("00000000"), seq)),
        "01020304", "hpke nonce short 4")
    testing.equal(hex.encode(hpke.next_nonce(decode_hex("ff00"), seq)),
        "fe02", "hpke nonce short 2")
    testing.equal(hex.encode(hpke.next_nonce(bytes.new(), seq)),
        "", "hpke nonce empty")
    testing.equal(hex.encode(hpke.next_nonce(decode_hex("000000000000000000000000"), 1)),
        "000000000000000000000001", "hpke nonce 12 bytes seq 1")

    // RSA PKCS#1 v1.5 and PSS reject s >= n (RSAVP1).
    let n_hex = "55abbcceefa0b9cfa8f82bffcb3bbe29adaec7b05834eaab85bd7e13f5a2d91da8237e73c26519d19a205396c473aa586fe779b2436137bb436b336a58dc8e1b"
    let e_hex = "010001"
    let d_hex = "1ef3c36d888a2b57e996705f24905b2e37c014099474d9ec4a8fa2039815d41745269425feefb509b1ae36c5121eb3818df7f50dfdfa032926173964d9499b01"
    let p_hex = "836170c269cacc7bf5ce60113fba91d2e4b1455b84ad1903d2cf5d1dae103641"
    let q_hex = "a6eecccb6989803e1b989716cbf989a71bebcf08962e6366d5f42ca9a98a055b"
    let n_val = bigint.set_bytes(decode_hex(n_hex))
    let e_val = bigint.set_bytes(decode_hex(e_hex))
    let d_val = bigint.set_bytes(decode_hex(d_hex))
    let p_val = bigint.set_bytes(decode_hex(p_hex))
    let q_val = bigint.set_bytes(decode_hex(q_hex))
    let pub = rsa.public_key(n_val, e_val)
    let priv = rsa.private_key(pub, d_val, p_val, q_val)
    let digest = crypto.sha256(bytes.from_string("rsa fix regression"))
    when rsa.sign_pkcs1v15(priv, "SHA-256", digest) is {
        Result.ok(value: sig) => {
            testing.equal(bytes.length(sig), 64, "rsa pkcs1 sig length")
            expect_ok_unit(rsa.verify_pkcs1v15(pub, "SHA-256", digest, sig),
                "rsa pkcs1 valid signature accepted")
            let malleable = padded_sum_of_signature(sig, n_val, 64)
            expect_rejected_unit(rsa.verify_pkcs1v15(pub, "SHA-256", digest, malleable),
                "rsa pkcs1 rejects s >= n")
        }
        Result.error(problem: e) => { testing.fail("rsa pkcs1 sign: " + e.message) }
    }
    when rsa.sign_pss(priv, "SHA-256", digest, 0) is {
        Result.ok(value: sig) => {
            testing.equal(bytes.length(sig), 64, "rsa pss sig length")
            expect_ok_unit(rsa.verify_pss(pub, "SHA-256", digest, sig, 0),
                "rsa pss valid signature accepted")
            let malleable = padded_sum_of_signature(sig, n_val, 64)
            expect_rejected_unit(rsa.verify_pss(pub, "SHA-256", digest, malleable, 0),
                "rsa pss rejects s >= n")
        }
        Result.error(problem: e) => { testing.fail("rsa pss sign: " + e.message) }
    }
    print("crypto fix regression ok")
}
