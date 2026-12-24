import bytes
import encx
import errors
import hashif
import maphash
import testing

function main() {
    let m = encx.marshaler_new(function () -> Result<Bytes, Error> { return Result.ok(value: bytes.from_string("bin")) })
    let r = encx.binary_marshaler_marshal(m)
    when r is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 3) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let u = encx.unmarshaler_new(function (data: Bytes) -> Result<unit, Error> { return Result.ok(value: ()) })
    testing.is_true(errors.is_ok(encx.binary_unmarshaler_unmarshal(u, bytes.new())))
    let mutable hs = hashif.new_hash()
    testing.is_true(errors.is_ok(hashif.hash_write(hs, bytes.from_string("abc"))))
    let digest = hashif.hash_sum(hs)
    testing.equal(digest.length(), 8)
    testing.is_true(hashif.hash_block_size(hs) > 0)
    hashif.hash_reset(hs)
    let empty_digest = hashif.hash_sum(hs)
    testing.is_true(not bytes.equal(digest, empty_digest))
    let mutable h32 = hashif.new_hash32()
    testing.is_true(errors.is_ok(hashif.hash32_write(h32, bytes.from_string("abc"))))
    testing.is_true(hashif.hash32_sum32(h32) >= 0)
    testing.equal(hashif.hash32_sum(h32).length(), 4)
    let mutable h64 = hashif.new_hash64()
    testing.is_true(errors.is_ok(hashif.hash64_write(h64, bytes.from_string("abc"))))
    testing.is_true(hashif.hash64_sum64(h64) != 0)
    testing.equal(hashif.hash64_sum(h64).length(), 8)
    let mutable xof = hashif.new_xof()
    testing.is_true(errors.is_ok(hashif.xof_write(xof, bytes.from_string("abc"))))
    let out = bytes.new()
    bytes.append(out, 0); bytes.append(out, 0); bytes.append(out, 0); bytes.append(out, 0)
    let read = hashif.xof_read(xof, out)
    when read is {
        Result.ok(value: n) => { testing.is_true(n > 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let cloner = hashif.new_cloner(hs)
    let cloned = hashif.cloner_clone(cloner)
    testing.equal(cloned.size, 8)
    let seed = maphash.make_seed()
    let mutable mh = maphash.new(seed)
    testing.is_true(maphash.write(mh, bytes.from_string("abc")) == 3)
    let sum = maphash.sum64(mh)
    testing.equal(sum, maphash.sum64(mh))
    let cloned_hash = maphash.clone(mh)
    testing.equal(maphash.sum64(cloned_hash), sum)
    let mutable hasher = maphash.hasher_new(seed)
    let h1 = maphash.hasher_hash(hasher, 7)
    testing.equal(h1, seed.seed ^ (7 * 1099511628211))
    let h2 = maphash.hasher_hash(hasher, 8)
    testing.equal(h2, h1 ^ (8 * 1099511628211))
    testing.equal(maphash.hasher_hash(hasher, 7), h2 ^ (7 * 1099511628211))
    // Regression: set_seed resets count like reset.
    let seed2 = maphash.make_seed_with(123)
    maphash.set_seed(mh, seed2)
    testing.equal(maphash.sum64(mh), 123)
    testing.equal(maphash.write(mh, bytes.from_string("x")), 1)
    let comp = maphash.comparable_hasher(seed, 7)
    testing.equal(maphash.comparable_hash(comp), maphash.comparable(seed, 7))
    testing.is_true(maphash.comparable_hasher_equal(comp, comp))
    testing.equal(maphash.bytes_hash(seed, bytes.from_string("abc")), maphash.bytes(seed, bytes.from_string("abc")))
    print("partb_extra ok")
}
