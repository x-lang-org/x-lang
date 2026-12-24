import bigint
import bytes
import elliptic
import testing

function check_curve(params: EllipticCurveParams, label: string) {
    testing.equal(params.bits > 0, true, label + " bits")
    let g = elliptic.point(params.gx, params.gy)
    testing.is_true(elliptic.is_on_curve(params, g), label + " generator on curve")
    when elliptic.generate_key(params) is {
        Result.error(problem: e) => { testing.fail(label + " generate: " + e.message) }
        Result.ok(value: pair) => {
            let (scalar, point) = pair
            testing.is_true(elliptic.is_on_curve(params, point), label + " generated point on curve")
            let one = bigint.from_integer(1)
            let expected = elliptic.scalar_base_mult(params, scalar)
            testing.equal(bigint.compare(point.x, expected.x), 0, label + " scalar base x")
            testing.equal(bigint.compare(point.y, expected.y), 0, label + " scalar base y")
            let encoded = elliptic.marshal(params, point)
            when elliptic.unmarshal(params, encoded) is {
                Result.error(problem: e) => { testing.fail(label + " unmarshal: " + e.message) }
                Result.ok(value: decoded) => {
                    testing.equal(bigint.compare(decoded.x, point.x), 0, label + " roundtrip x")
                    testing.equal(bigint.compare(decoded.y, point.y), 0, label + " roundtrip y")
                }
            }
            let compressed = elliptic.marshal_compressed(params, point)
            when elliptic.unmarshal_compressed(params, compressed) is {
                Result.error(problem: e) => { testing.fail(label + " unmarshal compressed: " + e.message) }
                Result.ok(value: decompressed) => {
                    testing.equal(bigint.compare(decompressed.x, point.x), 0, label + " compressed x")
                    testing.equal(bigint.compare(decompressed.y, point.y), 0, label + " compressed y")
                }
            }
        }
    }
}

function main() {
    let p224 = elliptic.p224()
    let p384 = elliptic.p384()
    let p521 = elliptic.p521()
    testing.equal(p224.name, "P-224", "p224 name")
    testing.equal(p384.name, "P-384", "p384 name")
    testing.equal(p521.name, "P-521", "p521 name")
    check_curve(p224, "P-224")
    check_curve(p384, "P-384")
    check_curve(p521, "P-521")
    let g256 = elliptic.point(elliptic.p256().gx, elliptic.p256().gy)
    let compressed256 = elliptic.marshal_compressed(elliptic.p256(), g256)
    when elliptic.unmarshal_compressed(elliptic.p256(), compressed256) is {
        Result.error(problem: e) => { testing.fail("P-256 compressed: " + e.message) }
        Result.ok(value: decoded) => {
            testing.equal(bigint.compare(decoded.x, g256.x), 0, "P-256 compressed x")
            testing.equal(bigint.compare(decoded.y, g256.y), 0, "P-256 compressed y")
        }
    }
    let bad_prefix = bytes.new()
    bytes.append(bad_prefix, 4)
    bytes.append_bytes(bad_prefix, bytes.slice(compressed256, 1, bytes.length(compressed256)))
    let bad_result = elliptic.unmarshal_compressed(elliptic.p256(), bad_prefix)
    let mutable bad_error = false
    when bad_result is {
        Result.error(problem: _) => { bad_error = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(bad_error, "compressed rejects bad prefix")
    let short = bytes.new()
    bytes.append(short, 2)
    let short_result = elliptic.unmarshal_compressed(elliptic.p256(), short)
    let mutable short_error = false
    when short_result is {
        Result.error(problem: _) => { short_error = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(short_error, "compressed rejects short input")
    print("elliptic more ok")
}
