import bytes
import crypto
import errors
import hex
import testing

function main() {
    let empty = bytes.new()
    let abc = bytes.from_string("abc")
    testing.equal(hex.encode(crypto.sha256(empty)), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    testing.equal(hex.encode(crypto.sha256(abc)), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    let long_sha256 = bytes.from_string("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
    testing.equal(hex.encode(crypto.sha256(long_sha256)), "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    testing.equal(hex.encode(crypto.sha512(empty)), "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e")
    testing.equal(hex.encode(crypto.sha512(abc)), "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f")
    let long_sha512 = bytes.from_string("abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu")
    testing.equal(hex.encode(crypto.sha512(long_sha512)), "8e959b75dae313da8cf4f72814fc143f8f7779c6eb9f7fa17299aeadb6889018501d289e4900f7e4331b99dec4b5433ac7d329eeb6dd26545e96e55b874be909")
    let key = bytes.from_string("Jefe")
    let message = bytes.from_string("what do ya want for nothing?")
    testing.equal(hex.encode(crypto.hmac_sha256(key, message)), "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")
    let long_key = bytes.new()
    let mutable index = 0
    while index < 131 {
        bytes.append(long_key, 170)
        index += 1
    }
    let long_hmac = crypto.hmac_sha256(long_key, bytes.from_string("Test Using Larger Than Block-Size Key - Hash Key First"))
    testing.equal(hex.encode(long_hmac), "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54")
    testing.is_true(crypto.constant_time_equal(abc, bytes.from_string("abc")))
    testing.is_false(crypto.constant_time_equal(abc, bytes.from_string("abd")))
    testing.is_false(crypto.constant_time_equal(abc, bytes.from_string("ab")))
    let random_result = crypto.random_bytes(32)
    when random_result is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), 32)
            let second_result = crypto.random_bytes(32)
            when second_result is {
                Result.ok(value: data2) => {
                    testing.equal(bytes.length(data2), 32)
                    testing.is_false(crypto.constant_time_equal(data, data2))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let zero_result = crypto.random_bytes(0)
    when zero_result is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let negative_result = crypto.random_bytes(-1)
    testing.is_true(errors.is_kind(negative_result, ErrorKind.invalid_input))
    print("crypto ok")
}
