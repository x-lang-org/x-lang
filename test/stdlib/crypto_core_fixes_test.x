import bigint
import bytes
import crypto
import dsa
import ecdsa
import elliptic
import hex
import testing

function from_hex(text: string) -> BigInt {
    when bigint.parse_base(text, 16) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { testing.fail("hex: " + e.message) }
    }
    return bigint.from_integer(0)
}

function decode_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail("hex decode failed: " + e.message) }
    }
    return bytes.new()
}

function manual_dsa_verify(public: DsaPublicKey, z: BigInt, r: BigInt, s: BigInt) -> boolean {
    let params = public.parameters
    let q = params.q
    let p = params.p
    when bigint.mod_inverse(s, q) is {
        Result.ok(value: w) => {
            let u1 = bigint.nonnegative_remainder(bigint.mul(z, w), q)
            let u2 = bigint.nonnegative_remainder(bigint.mul(r, w), q)
            let v1 = bigint.pow_mod(params.g, u1, p)
            let v2 = bigint.pow_mod(public.y, u2, p)
            let prod = bigint.nonnegative_remainder(bigint.mul(v1, v2), p)
            let v = bigint.nonnegative_remainder(prod, q)
            return bigint.compare(v, r) == 0
        }
        Result.error(problem: e) => { return false }
    }
    return false
}

function main() {
    // DSA: FIPS 186 z uses the leftmost N bits of the digest.  For the
    // 1024/160 parameter set a SHA-256 digest is truncated to its first 20
    // bytes; changing a trailing byte must not affect signing or verification.
    let params = DsaParameters(
        p: from_hex("f0f7f7630dadf759c74db9c8b2230c7e85113a8d3aecb3c6669009af8477e74871a157a76924a0ca1ef933d4f5eed14427cc7724a84a31d05e6ab7dbd56b4d6d96b8e1245f253ef3025c3e7533507e0503688173d5165827f936c7faf1794abfa244b4a964b7185c3cd303293ba48b15f31c915278f91aec884d72c913052ae3"),
        q: from_hex("bf899efc7754728f3ba7b1f982cfd0dd81194e73"),
        g: from_hex("2f2db591cd12c1dec5881a6be83acf932140eb8ad1c76928a83767d59c78b3d9587408c00cfa44358adbec52baa4a8a0dee857b11e065f33fc6a41df5d0edee922898ccca5d47a9c82293db79566e74b85d8fabcdcfe7e9cbe573e0dae4fe018000a9a5f1ec88fe44d2c3d5e167d464505bc39747d25051f79ca52b33c3a8d29"))
    when dsa.generate_key(params) is {
        Result.error(problem: e) => { testing.fail("dsa generate_key: " + e.message) }
        Result.ok(value: key) => {
            let digest = crypto.sha256(bytes.from_string("dsa digest truncation regression"))
            let truncated = bigint.set_bytes(bytes.slice(digest, 0, 20))
            when dsa.sign(key, digest) is {
                Result.error(problem: e) => { testing.fail("dsa sign: " + e.message) }
                Result.ok(value: sig) => {
                    let (r, s) = sig
                    testing.is_true(dsa.verify(key.public_key, digest, r, s), "dsa verify sha256 digest")
                    testing.is_true(manual_dsa_verify(key.public_key, truncated, r, s),
                        "dsa signature matches leftmost-160-bit z")
                    let modified = bytes.copy(digest)
                    bytes.set(modified, 31, (_runtime_bytes_get(modified, 31) ^ 1))
                    testing.is_true(dsa.verify(key.public_key, modified, r, s),
                        "dsa ignores digest bytes past q width")
                }
            }
            // Negative p must be rejected instead of reaching pow_mod.
            let bad_params = DsaParameters(
                p: bigint.sub(bigint.from_integer(0), params.p),
                q: params.q,
                g: params.g)
            let bad_public = DsaPublicKey(parameters: bad_params, y: key.public_key.y)
            testing.is_false(dsa.verify(bad_public, digest, bigint.from_integer(1), bigint.from_integer(1)),
                "dsa verify rejects negative p without crashing")
        }
    }

    // ECDSA: public key equality must include the curve, including infinity.
    let point = EllipticPoint(x: bigint.from_integer(1), y: bigint.from_integer(2), infinity: false)
    let inf = EllipticPoint(x: bigint.from_integer(0), y: bigint.from_integer(0), infinity: true)
    let k256 = EcdsaPublicKey(curve: elliptic.p256(), point: point)
    let k384 = EcdsaPublicKey(curve: elliptic.p384(), point: point)
    testing.is_true(ecdsa.public_key_equal(k256, k256), "ecdsa public key equality same curve")
    testing.is_false(ecdsa.public_key_equal(k256, k384), "ecdsa public key equality different curves finite")
    let i256 = EcdsaPublicKey(curve: elliptic.p256(), point: inf)
    let i384 = EcdsaPublicKey(curve: elliptic.p384(), point: inf)
    testing.is_true(ecdsa.public_key_equal(i256, i256), "ecdsa infinity equality same curve")
    testing.is_false(ecdsa.public_key_equal(i256, i384), "ecdsa infinity equality different curves")

    // ECDSA: strict DER INTEGER and length parsing.
    let bad_negative = decode_hex("30080202800102020103")
    when ecdsa.unmarshal_signature(bad_negative) is {
        Result.ok(value: _) => { testing.fail("ecdsa accepted negative DER INTEGER") }
        Result.error(problem: _) => { }
    }
    let bad_leading_zero = decode_hex("30080202000102020103")
    when ecdsa.unmarshal_signature(bad_leading_zero) is {
        Result.ok(value: _) => { testing.fail("ecdsa accepted non-minimal leading zero DER INTEGER") }
        Result.error(problem: _) => { }
    }
    let bad_long_seq = decode_hex("3081080202010102020102")
    when ecdsa.unmarshal_signature(bad_long_seq) is {
        Result.ok(value: _) => { testing.fail("ecdsa accepted non-minimal long sequence length") }
        Result.error(problem: _) => { }
    }
    let bad_long_int = decode_hex("30090281010102020102")
    when ecdsa.unmarshal_signature(bad_long_int) is {
        Result.ok(value: _) => { testing.fail("ecdsa accepted non-minimal long INTEGER length") }
        Result.error(problem: _) => { }
    }
    let good_pad = decode_hex("300702020080020101")
    when ecdsa.unmarshal_signature(good_pad) is {
        Result.ok(value: sig) => {
            testing.equal(bigint.to_string(sig.r), "128", "ecdsa DER leading zero sign pad r")
            testing.equal(bigint.to_string(sig.s), "1", "ecdsa DER s")
        }
        Result.error(problem: e) => { testing.fail("ecdsa valid DER rejected: " + e.message) }
    }
    let long_body = bytes.new()
    bytes.append(long_body, 2)
    bytes.append(long_body, 120)
    let mutable pad_i = 0
    while pad_i < 120 {
        bytes.append(long_body, 1)
        pad_i += 1
    }
    bytes.append(long_body, 2)
    bytes.append(long_body, 4)
    bytes.append(long_body, 1)
    bytes.append(long_body, 1)
    bytes.append(long_body, 1)
    bytes.append(long_body, 1)
    let long_seq_good = bytes.new()
    bytes.append(long_seq_good, 48)
    bytes.append(long_seq_good, 129)
    bytes.append(long_seq_good, 128)
    bytes.append_bytes(long_seq_good, long_body)
    when ecdsa.unmarshal_signature(long_seq_good) is {
        Result.ok(value: sig) => {
            testing.equal(bigint.to_string(sig.s), "16843009", "ecdsa DER minimal long length s")
        }
        Result.error(problem: e) => { testing.fail("ecdsa valid minimal long DER rejected: " + e.message) }
    }
    when ecdsa.generate_key(elliptic.p256()) is {
        Result.ok(value: key) => {
            let message = bytes.from_string("ecdsa strict DER roundtrip")
            when ecdsa.sign(key, message) is {
                Result.ok(value: sig) => {
                    let der = ecdsa.marshal_signature(sig)
                    when ecdsa.unmarshal_signature(der) is {
                        Result.ok(value: parsed) => {
                            testing.is_true(bigint.compare(parsed.r, sig.r) == 0, "ecdsa DER roundtrip r")
                            testing.is_true(bigint.compare(parsed.s, sig.s) == 0, "ecdsa DER roundtrip s")
                        }
                        Result.error(problem: e) => { testing.fail("ecdsa DER roundtrip: " + e.message) }
                    }
                    testing.is_true(ecdsa.verify_asn1(key.public_key, message, der), "ecdsa verify_asn1 valid")
                }
                Result.error(problem: e) => { testing.fail("ecdsa sign: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("ecdsa generate_key: " + e.message) }
    }
    print("crypto core fixes ok")
}
