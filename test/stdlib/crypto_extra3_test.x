import bigint
import bytes
import ecdh
import encx
import errors
import gocryptox
import testing

function expect_bigint(text: string) -> BigInt {
    return bigint.parse(text)
}

function main() {
    // Regression: ecdh scalar validation rejects negative BigInt scalars.
    let neg_one = bigint.from_integer(-1)
    let zero = bigint.from_integer(0)
    let one = bigint.from_integer(1)
    let p256 = ecdh.p256()
    testing.is_false(ecdh.curve_scalar_valid(p256, neg_one), "p256 curve scalar rejects negative")
    testing.is_false(ecdh.p256_scalar_valid(neg_one), "p256 scalar rejects negative")
    testing.is_false(ecdh.curve_scalar_valid(ecdh.p384(), neg_one), "p384 curve scalar rejects negative")
    testing.is_false(ecdh.curve_scalar_valid(ecdh.p521(), neg_one), "p521 curve scalar rejects negative")
    testing.is_false(ecdh.curve_scalar_valid(p256, zero), "p256 curve scalar rejects zero")
    testing.is_true(ecdh.curve_scalar_valid(p256, one), "p256 curve scalar accepts one")
    testing.is_true(ecdh.p256_scalar_valid(one), "p256 scalar accepts one")
    let p256_n = expect_bigint("115792089210356248762697446949407573529996955224135760342422259061068512044369")
    let p256_n_minus_one = expect_bigint("115792089210356248762697446949407573529996955224135760342422259061068512044368")
    testing.is_false(ecdh.curve_scalar_valid(p256, p256_n), "p256 curve scalar rejects n")
    testing.is_true(ecdh.curve_scalar_valid(p256, p256_n_minus_one), "p256 curve scalar accepts n-1")
    testing.is_false(ecdh.p256_scalar_valid(p256_n), "p256 scalar rejects n")
    testing.is_true(ecdh.p256_scalar_valid(p256_n_minus_one), "p256 scalar accepts n-1")

    // Regression: encx JSONMarshaler callback returns Result<string, Error> and
    // the dummy marshaler returns plain "null" without a nested error value.
    let dummy_json = encx.json_dummy()
    when encx.json_marshaler_marshal(dummy_json) is {
        Result.ok(value: text) => { testing.equal(text, "null", "encx json dummy text") }
        Result.error(problem: e) => { testing.fail("encx json dummy failed: " + e.message) }
    }
    let failing_json = JSONMarshaler(marshal: function () -> Result<string, Error> {
        return Result.error(problem: errors.new(kind: ErrorKind.other, message: "boom"))
    })
    when encx.json_marshaler_marshal(failing_json) is {
        Result.ok(value: _) => { testing.fail("encx json error must propagate") }
        Result.error(problem: e) => { testing.equal(e.message, "boom", "encx json error propagated") }
    }
    let dummy_bin = encx.marshaler_dummy()
    when encx.binary_marshaler_marshal(dummy_bin) is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 0, "encx binary dummy is empty") }
        Result.error(problem: e) => { testing.fail("encx binary dummy failed: " + e.message) }
    }

    // Regression: Go crypto.Hash.String(MLDSAMu) uses the Greek mu character.
    testing.equal(gocryptox.hash_string(20), "ML-DSA μ message representative", "MLDSAMu hash string")
    testing.equal(gocryptox.hash_size(20), 64, "MLDSAMu hash size")
    testing.equal(gocryptox.hash_available(20), false, "MLDSAMu unavailable")
    print("crypto extra3 ok")
}
