import bytes
import ecdh
import testing

function check_curve(curve: EcdhCurve, name: string, field_bytes: integer) {
    testing.equal(ecdh.curve_name(curve), name, name + " curve name")
    testing.is_true(ecdh.curve_valid(curve), name + " curve valid")
    when ecdh.generate_key(curve) is {
        Result.error(problem: e) => { testing.fail(name + " generate A: " + e.message) }
        Result.ok(value: alice) => {
            testing.equal(bytes.length(ecdh.private_key_bytes(alice)), field_bytes, name + " private bytes")
            let alice_public = ecdh.private_key_public(alice)
            testing.equal(bytes.length(ecdh.public_key_bytes(alice_public)), 1 + 2 * field_bytes, name + " public bytes")
            when ecdh.generate_key(curve) is {
                Result.error(problem: e) => { testing.fail(name + " generate B: " + e.message) }
                Result.ok(value: bob) => {
                    let bob_public = ecdh.private_key_public(bob)
                    when ecdh.ecdh(alice, bob_public) is {
                        Result.error(problem: e) => { testing.fail(name + " ecdh A: " + e.message) }
                        Result.ok(value: secret_a) => {
                            when ecdh.ecdh(bob, alice_public) is {
                                Result.error(problem: e) => { testing.fail(name + " ecdh B: " + e.message) }
                                Result.ok(value: secret_b) => {
                                    testing.is_true(bytes.equal(secret_a, secret_b), name + " shared secret equal")
                                    testing.equal(bytes.length(secret_a), field_bytes, name + " secret length")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

function main() {
    check_curve(ecdh.p384(), "P-384", 48)
    check_curve(ecdh.p521(), "P-521", 66)
    let bad = ecdh.new_private_key(ecdh.p384(), bytes.new(32))
    let mutable bad_error = false
    when bad is {
        Result.error(problem: _) => { bad_error = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(bad_error, "P-384 rejects short private key")
    print("ecdh more ok")
}
