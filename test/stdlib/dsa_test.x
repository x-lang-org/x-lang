import bigint
import bytes
import crypto
import dsa
import testing

function from_hex(text: string) -> BigInt {
    when bigint.parse_base(text, 16) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { testing.fail("hex: " + e.message) }
    }
    return bigint.from_integer(0)
}

function main() {
    let params = DsaParameters(
        p: from_hex("f0f7f7630dadf759c74db9c8b2230c7e85113a8d3aecb3c6669009af8477e74871a157a76924a0ca1ef933d4f5eed14427cc7724a84a31d05e6ab7dbd56b4d6d96b8e1245f253ef3025c3e7533507e0503688173d5165827f936c7faf1794abfa244b4a964b7185c3cd303293ba48b15f31c915278f91aec884d72c913052ae3"),
        q: from_hex("bf899efc7754728f3ba7b1f982cfd0dd81194e73"),
        g: from_hex("2f2db591cd12c1dec5881a6be83acf932140eb8ad1c76928a83767d59c78b3d9587408c00cfa44358adbec52baa4a8a0dee857b11e065f33fc6a41df5d0edee922898ccca5d47a9c82293db79566e74b85d8fabcdcfe7e9cbe573e0dae4fe018000a9a5f1ec88fe44d2c3d5e167d464505bc39747d25051f79ca52b33c3a8d29"))
    testing.equal(bigint.bit_length(params.p), 1024, "p bits")
    testing.equal(bigint.bit_length(params.q), 160, "q bits")
    when dsa.generate_key(params) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: key) => {
            testing.equal(bigint.compare(key.public_key.y, bigint.from_integer(1)) > 0, true, "public y > 1")
            let message = bytes.from_string("dsa test message")
            let digest = crypto.sha1(message)
            when dsa.sign(key, digest) is {
                Result.error(problem: e) => { testing.fail("sign: " + e.message) }
                Result.ok(value: sig) => {
                    let (r, s) = sig
                    testing.is_true(dsa.verify(key.public_key, digest, r, s), "dsa verify valid")
                    let bad_digest = crypto.sha1(bytes.from_string("other message"))
                    testing.is_false(dsa.verify(key.public_key, bad_digest, r, s), "dsa verify bad digest")
                    let bad_r = bigint.add(r, bigint.from_integer(1))
                    testing.is_false(dsa.verify(key.public_key, digest, bad_r, s), "dsa verify bad r")
                    testing.is_false(dsa.verify(key.public_key, digest, bigint.from_integer(0), s), "dsa verify zero r")
                }
            }
        }
    }
    let bad_params = DsaParameters(p: bigint.from_integer(0), q: bigint.from_integer(0), g: bigint.from_integer(0))
    when dsa.generate_key(bad_params) is {
        Result.ok(value: k) => { testing.fail("invalid params accepted") }
        Result.error(problem: e) => { }
    }
    when dsa.generate_parameters(99) is {
        Result.ok(value: p) => { testing.fail("invalid sizes accepted") }
        Result.error(problem: e) => { }
    }
    testing.equal(dsa.L2048N224, 1, "parameter size constant")
    testing.equal(dsa.err_invalid_public_key().message, "crypto/dsa: invalid public key", "error value")
    print("dsa ok")
}
