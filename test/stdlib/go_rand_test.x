import gorand
import gorand2
import bytes
import errors
import hex
import goslices
import testing

function main() {
    // math/rand deterministic vectors (Go-compatible source)
    let s = gorand.new_source(1)
    testing.equal(gorand.source_int63(s), 1161226080486913)
    testing.equal(gorand.source_int63(s), 2147276686718507343)
    let g = gorand.new(gorand.new_source(42))
    testing.equal(gorand.rand_int63(g), 48771211907970220)
    testing.equal(gorand.rand_intn(g, 10), 9)
    testing.close_enough(gorand.rand_float64(g), 0.750878783099172, 1e-12)
    testing.is_true(goslices.equal(gorand.rand_perm(g, 5), [4, 3, 1, 2, 0]))
    testing.equal(gorand.int31(), 270369)
    testing.equal(gorand.intn(100), 13)
    testing.equal(gorand.uint32(), 502411170)
    testing.equal(gorand.uint64(), 5432579428050723403)
    when gorand.new_zipf(g, 1.2, 1.0, 10) is {
        Option.some(value: z) => {
            testing.equal(gorand.zipf_uint64(z), 2)
            testing.equal(gorand.zipf_uint64(z), 2)
        }
        Option.none => { testing.fail("gorand.new_zipf returned none") }
    }
    testing.close_enough(gorand.norm_float64(), -0.626083049527058, 1e-12)
    testing.close_enough(gorand.exp_float64(), 0.0415841862671538, 1e-12)

    // math/rand/v2: PCG
    let p = gorand2.new_pcg(1, 2)
    testing.equal(gorand2.pcg_uint64(p), -4254312276578863856)
    testing.equal(gorand2.pcg_uint64(p), -7075502816630018964)
    testing.equal(gorand2.pcg_uint64(p), -3976601482854170488)
    when gorand2.pcg_marshal_binary(p) is {
        Result.ok(value: mdata) => {
            testing.equal(hex.encode(mdata), "7063673a7866c7ac1184711917738ad64ee76a4b")
            let mutable p2 = gorand2.new_pcg(0, 0)
            let u = gorand2.pcg_unmarshal_binary(p2, mdata)
            when u is {
                Result.ok(value: ok) => {}
                Result.error(problem: e) => { testing.fail("pcg unmarshal: {e.message}") }
            }
            testing.equal(gorand2.pcg_uint64(p2), gorand2.pcg_uint64(p))
        }
        Result.error(problem: e) => { testing.fail("pcg marshal: {e.message}") }
    }

    // math/rand/v2: ChaCha8
    let seed = bytes.from_string("0123456789abcdef0123456789abcdef")
    let mutable c = gorand2.new_chacha8(seed)
    testing.equal(gorand2.chacha8_uint64(c), 8527105616437621194)
    testing.equal(gorand2.chacha8_uint64(c), -5810737615591042705)
    testing.equal(gorand2.chacha8_uint64(c), 7724943127070295219)
    when gorand2.chacha8_marshal_binary(c) is {
        Result.ok(value: cdata) => {
            testing.equal(hex.encode(cdata), "636861636861383a00000000000000033031323334353637383961626364656630313233343536373839616263646566")
            let mutable c2 = gorand2.new_chacha8(seed)
            let u = gorand2.chacha8_unmarshal_binary(c2, cdata)
            when u is {
                Result.ok(value: ok) => {}
                Result.error(problem: e) => { testing.fail("chacha unmarshal: {e.message}") }
            }
            testing.equal(gorand2.chacha8_uint64(c2), gorand2.chacha8_uint64(c))
        }
        Result.error(problem: e) => { testing.fail("chacha marshal: {e.message}") }
    }
    let mutable c3 = gorand2.new_chacha8(seed)
    let scratch = bytes.from_string("12345678")
    testing.equal(gorand2.chacha8_read(c3, scratch), 8)
    let mutable c4 = gorand2.new_chacha8(seed)
    let partial = bytes.new(0)
    bytes.append(partial, 0)
    bytes.append(partial, 0)
    bytes.append(partial, 0)
    testing.equal(gorand2.chacha8_read(c4, partial), 3)
    let full = bytes.from_string("12345678")
    testing.equal(gorand2.chacha8_read(c4, full), 8)
    when gorand2.chacha8_marshal_binary(c4) is {
        Result.ok(value: rbdata) => { testing.is_true(hex.encode(rbdata).length() > 0) }
        Result.error(problem: e) => { testing.fail("chacha readbuf marshal: {e.message}") }
    }

    // math/rand/v2: Rand methods
    let r = gorand2.new_pcg_rand(gorand2.new_pcg(42, 99))
    testing.equal(gorand2.rand_uint32(r), 1687256459)
    testing.equal(gorand2.rand_uint64n(r, 100), 23)
    testing.equal(gorand2.rand_intn(r, 1000), 945)
    testing.close_enough(gorand2.rand_float64(r), 0.455128242734294, 1e-12)
    testing.is_true(goslices.equal(gorand2.rand_perm(r, 5), [0, 3, 4, 1, 2]))

    print("go_rand_test ok\n")
}
