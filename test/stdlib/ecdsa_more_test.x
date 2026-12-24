import bigint
import bytes
import ecdh
import ecdsa
import elliptic
import hex
import testing

function main() {
    let curve = elliptic.p256()
    when ecdsa.generate_key(curve) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: key) => {
            let params = ecdsa.private_key_params(key)
            testing.equal(params.name, "P-256", "private params name")
            testing.equal(ecdsa.public_key_params(key.public_key).bits, 256, "public params bits")
            testing.is_true(ecdsa.public_key_is_on_curve(key.public_key), "public on curve")
            testing.is_true(ecdsa.private_key_is_on_curve(key), "private on curve")
            let (bx, by) = ecdsa.private_key_scalar_base_mult(key, key.d)
            testing.equal(bigint.compare(bx, key.public_key.point.x), 0, "scalar base x")
            testing.equal(bigint.compare(by, key.public_key.point.y), 0, "scalar base y")
            let (px, py) = ecdsa.public_key_scalar_base_mult(key.public_key, key.d)
            testing.equal(bigint.compare(px, key.public_key.point.x), 0, "public scalar base x")
            testing.equal(bigint.compare(py, key.public_key.point.y), 0, "public scalar base y")
            let (dx, dy) = ecdsa.private_key_double(key)
            let (px2, py2) = ecdsa.public_key_scalar_mult(key.public_key, bigint.from_integer(2))
            testing.equal(bigint.compare(dx, px2), 0, "double matches 2P x")
            testing.equal(bigint.compare(dy, py2), 0, "double matches 2P y")
            let (ax, ay) = ecdsa.public_key_add(key.public_key, key.public_key.point.x, key.public_key.point.y)
            testing.equal(bigint.compare(ax, dx), 0, "add self equals double x")
            testing.equal(bigint.compare(ay, dy), 0, "add self equals double y")
            let (mx, my) = ecdsa.private_key_scalar_mult(key, bigint.from_integer(3))
            let (px3, py3) = ecdsa.public_key_add(key.public_key, dx, dy)
            testing.equal(bigint.compare(mx, px3), 0, "scalar mult 3P x")
            testing.equal(bigint.compare(my, py3), 0, "scalar mult 3P y")
            when ecdsa.generate_key(curve) is {
                Result.ok(value: peer) => {
                    when ecdsa.private_key_ecdh(key) is {
                        Result.ok(value: my_ecdh) => {
                            when ecdsa.private_key_ecdh(peer) is {
                                Result.ok(value: peer_ecdh) => {
                                    when ecdsa.public_key_ecdh(peer.public_key) is {
                                        Result.ok(value: peer_pub) => {
                                            when ecdh.ecdh(my_ecdh, peer_pub) is {
                                                Result.ok(value: secret1) => {
                                                    when ecdsa.public_key_ecdh(key.public_key) is {
                                                        Result.ok(value: my_pub) => {
                                                            when ecdh.ecdh(peer_ecdh, my_pub) is {
                                                                Result.ok(value: secret2) => {
                                                                    testing.equal(hex.encode(secret1), hex.encode(secret2), "ecdsa ecdh shared secret")
                                                                }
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
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
    }
    print("ecdsa more ok")
}
