import bytes
import ecdh
import hex
import testing

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: b) => { return b }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}

function main() {
    let alice_priv = from_hex("77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a")
    let bob_priv = from_hex("5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb")
    let curve = ecdh.x25519()
    when ecdh.new_private_key(curve, alice_priv) is {
        Result.ok(value: alice) => {
            testing.equal(hex.encode(ecdh.public_key_bytes(ecdh.private_key_public(alice))), "8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a", "x25519 alice public")
            when ecdh.new_private_key(curve, bob_priv) is {
                Result.ok(value: bob) => {
                    testing.equal(hex.encode(ecdh.public_key_bytes(ecdh.private_key_public(bob))), "de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f", "x25519 bob public")
                    when ecdh.ecdh(alice, ecdh.private_key_public(bob)) is {
                        Result.ok(value: shared1) => {
                            testing.equal(hex.encode(shared1), "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742", "x25519 shared alice")
                            when ecdh.ecdh(bob, ecdh.private_key_public(alice)) is {
                                Result.ok(value: shared2) => { testing.is_true(bytes.equal(shared1, shared2), "x25519 shared equal") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let p256 = ecdh.p256()
    let one = from_hex("0000000000000000000000000000000000000000000000000000000000000001")
    let two = from_hex("0000000000000000000000000000000000000000000000000000000000000002")
    when ecdh.new_private_key(p256, one) is {
        Result.ok(value: k1) => {
            when ecdh.new_private_key(p256, two) is {
                Result.ok(value: k2) => {
                    testing.equal(hex.encode(ecdh.public_key_bytes(ecdh.private_key_public(k1))), "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c2964fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5", "p256 G")
                    when ecdh.ecdh(k1, ecdh.private_key_public(k2)) is {
                        Result.ok(value: pshared) => {
                            testing.equal(hex.encode(pshared), "7cf27b188d034f7e8a52380304b51ac3c08969e277f21b35a60b48fc47669978", "p256 shared")
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when ecdh.ecdh(k2, ecdh.private_key_public(k1)) is {
                        Result.ok(value: pshared2) => {
                            testing.equal(hex.encode(pshared2), "7cf27b188d034f7e8a52380304b51ac3c08969e277f21b35a60b48fc47669978", "p256 shared symmetric")
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ecdh.generate_key(p256) is {
        Result.ok(value: ga) => {
            when ecdh.generate_key(p256) is {
                Result.ok(value: gb) => {
                    when ecdh.ecdh(ga, ecdh.private_key_public(gb)) is {
                        Result.ok(value: s1) => {
                            when ecdh.ecdh(gb, ecdh.private_key_public(ga)) is {
                                Result.ok(value: s2) => { testing.is_true(bytes.equal(s1, s2), "p256 generated shared") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ecdh.generate_key(ecdh.x25519()) is {
        Result.ok(value: gx) => {
            testing.equal(bytes.length(ecdh.private_key_bytes(gx)), 32, "x25519 generated private length")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ecdh.new_public_key(curve, from_hex("0000000000000000000000000000000000000000000000000000000000000000")) is {
        Result.ok(value: zero_public) => {
            when ecdh.new_private_key(curve, alice_priv) is {
                Result.ok(value: alice2) => {
                    when ecdh.ecdh(alice2, zero_public) is {
                        Result.ok(value: bad_shared) => { testing.fail("low order X25519 public key must fail") }
                        Result.error(problem: e) => { }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("ecdh ok")
}
