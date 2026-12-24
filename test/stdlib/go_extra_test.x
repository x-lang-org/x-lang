import bytes
import gocryptox
import gobytesx
import goextra
import random
import testing

function noop_sign(digest: Bytes, opts: GoCryptoSignerOpts) -> Result<Bytes, Error> {
    return Result.ok(value: digest)
}

function main() {
    testing.equal(gocryptox.hash_size(5), 32)
    testing.equal(gocryptox.hash_size(3), 20)
    testing.equal(gocryptox.hash_string(5), "SHA-256")
    testing.equal(gocryptox.hash_string(8), "MD5+SHA1")
    testing.equal(gocryptox.hash_available(5), true)
    testing.equal(gocryptox.hash_available(1), false)
    testing.equal(gocryptox.hash_hash_func(7), 7)

    let state = gocryptox.hash_new(5)
    let written = gocryptox.hash_state_write(state, bytes.from_string("abc"))
    when written is {
        Result.ok(value: count) => { testing.equal(count, 3) }
        Result.error(problem: e) => { testing.fail("hash_state_write failed") }
    }
    let digest = gocryptox.hash_state_sum(state)
    testing.equal(bytes.length(digest), 32)
    when bytes.get(digest, 0) is {
        Option.some(value: byte0) => { testing.equal(byte0, 0xba) }
        Option.none => { testing.fail("missing digest byte") }
    }
    when bytes.get(digest, 1) is {
        Option.some(value: byte1) => { testing.equal(byte1, 0x78) }
        Option.none => { testing.fail("missing digest byte") }
    }
    gocryptox.hash_state_reset(state)
    testing.equal(bytes.length(gocryptox.hash_state_sum(state)), 32)

    let pk = GoCryptoPublicKey(data: bytes.from_string("pk"))
    let signer = GoCryptoSigner(public: pk, sign: noop_sign)
    testing.equal(bytes.length(gocryptox.signer_public(signer).data), 2)
    let opts = GoCryptoSignerOpts(hash: 5)
    testing.equal(gocryptox.signer_opts_hash_func(opts), 5)
    let signed = gocryptox.signer_sign(signer, bytes.from_string("data"), opts)
    when signed is {
        Result.ok(value: sig) => { testing.equal(bytes.length(sig), 4) }
        Result.error(problem: e) => { testing.fail("signer_sign failed") }
    }
    let msg_signed = gocryptox.sign_message(signer, bytes.from_string("msg"), GoCryptoSignerOpts(hash: 0))
    when msg_signed is {
        Result.ok(value: sig) => { testing.equal(bytes.length(sig), 3) }
        Result.error(problem: e) => { testing.fail("sign_message failed") }
    }

    let buf = gobytesx.new_buffer(bytes.from_string("ab"))
    let avail = goextra.buffer_available_buffer(buf)
    testing.equal(bytes.length(avail), 0)
    let mutable sb = new_string_builder()
    sb.append("hello")
    testing.is_true(goextra.builder_cap(sb) >= 5)
    goextra.builder_grow(sb, 10)
    testing.is_true(goextra.builder_cap(sb) >= 15)
    testing.equal(sb.to_string(), "hello")
    let rng_a = goextra.set_global_random(42)
    let rng_b = goextra.set_global_random(42)
    testing.equal(random.next_u32(rng_a), random.next_u32(rng_b))
    print("go_extra_test ok")
}
