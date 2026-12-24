import bytes
import crypto
import errors
import hex
import testing

function main() {
    let abc = bytes.from_string("abc")
    let empty = bytes.new()
    testing.equal(hex.encode(crypto.sha1(abc)), "a9993e364706816aba3e25717850c26c9cd0d89d")
    testing.equal(hex.encode(crypto.sha1(empty)), "da39a3ee5e6b4b0d3255bfef95601890afd80709")
    testing.equal(hex.encode(crypto.md5(abc)), "900150983cd24fb0d6963f7d28e17f72")
    testing.equal(hex.encode(crypto.md5(empty)), "d41d8cd98f00b204e9800998ecf8427e")
    testing.equal(hex.encode(crypto.md5(bytes.from_string("The quick brown fox jumps over the lazy dog"))), "9e107d9d372bb6826bd81d3542a419d6")
    testing.equal(hex.encode(crypto.sha224(abc)), "23097d223405d8228642a477bda255b32aadbce4bda0b3f7e36c9da7")
    testing.equal(hex.encode(crypto.sha224(empty)), "d14a028c2a3a2bc9476102bb288234c415a2b01f828ea62ac5b3e42f")
    testing.equal(hex.encode(crypto.sha384(abc)), "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7")
    testing.equal(hex.encode(crypto.sha384(empty)), "38b060a751ac96384cd9327eb1b1e36a21fdb71114be07434c0cc7bf63f6e1da274edebfe76f65fbd51ad2f14898b95b")
    let key = bytes.from_string("Jefe")
    let message = bytes.from_string("what do ya want for nothing?")
    testing.equal(hex.encode(crypto.hmac_sha1(key, message)), "effcdf6ae5eb2fa2d27416d5f184df9c259a7c79")
    testing.equal(hex.encode(crypto.hmac_sha384(key, message)), "af45d2e376484031617f78d2b58a6b1b9c7ef464f5a01b47e42ec3736322445e8e2240ca5e69e2c78b3239ecfab21649")
    testing.equal(hex.encode(crypto.hmac_sha512(key, message)), "164b7a7bfcf819e2e395fbe73b56e0a387bd64222e831fd610270cd7ea2505549758bf75c05a994a6d034f65f8f0e6fdcaeab1a34d4a6b4b636e070a38bce737")
    testing.equal(hex.encode(crypto.hmac_md5(key, message)), "750c783e6ab0b503eaa86e310a5db738")
    let ikm = bytes.new()
    let mutable index = 0
    while index < 22 {
        bytes.append(ikm, 11)
        index += 1
    }
    let salt = bytes.new()
    index = 0
    while index < 13 {
        bytes.append(salt, index)
        index += 1
    }
    let info = bytes.new()
    index = 0
    while index < 10 {
        bytes.append(info, 240 + index)
        index += 1
    }
    let prk = crypto.hkdf_extract(salt, ikm)
    testing.equal(hex.encode(prk), "077709362c2e32df0ddc3f0dc47bba6390b6c73bb50f9c3122ec844ad7c2b3e5")
    let okm = crypto.hkdf_expand(prk, info, 42)
    when okm is {
        Result.ok(value: v) => {
            testing.equal(hex.encode(v), "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let pbkdf2_short = crypto.pbkdf2_hmac_sha256(bytes.from_string("password"), bytes.from_string("salt"), 2, 32)
    when pbkdf2_short is {
        Result.ok(value: v) => {
            testing.equal(hex.encode(v), "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let pbkdf2_long = crypto.pbkdf2_hmac_sha256(bytes.from_string("password"), bytes.from_string("salt"), 4096, 32)
    when pbkdf2_long is {
        Result.ok(value: v) => {
            testing.equal(hex.encode(v), "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad = crypto.hkdf_expand(prk, info, -1)
    testing.is_true(errors.is_kind(bad, ErrorKind.invalid_input))
    let long_data = bytes.new()
    index = 0
    while index < 200 {
        bytes.append(long_data, 97)
        index += 1
    }
    testing.equal(hex.encode(crypto.sha3_224(abc)), "e642824c3f8cf24ad09234ee7d3c766fc9a3a5168d0c94ad73b46fdf")
    testing.equal(hex.encode(crypto.sha3_224(empty)), "6b4e03423667dbb73b6e15454f0eb1abd4597f9a1b078e3f5b5a6bc7")
    testing.equal(hex.encode(crypto.sha3_224(long_data)), "455e0ccfc6010738ed93a793dffd79aff36debbd1a7eb6621bd6c722")
    testing.equal(hex.encode(crypto.sha3_256(abc)), "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532")
    testing.equal(hex.encode(crypto.sha3_256(empty)), "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a")
    testing.equal(hex.encode(crypto.sha3_256(long_data)), "cce34485baf2bf2aca99b94833892a4f52896d3d153f7b840cc4f9fe695f1387")
    testing.equal(hex.encode(crypto.sha3_384(abc)), "ec01498288516fc926459f58e2c6ad8df9b473cb0fc08c2596da7cf0e49be4b298d88cea927ac7f539f1edf228376d25")
    testing.equal(hex.encode(crypto.sha3_384(empty)), "0c63a75b845e4f7d01107d852e4c2485c51a50aaaa94fc61995e71bbee983a2ac3713831264adb47fb6bd1e058d5f004")
    testing.equal(hex.encode(crypto.sha3_384(long_data)), "f97756776c1874724c94a8008f7f155553b4bf00fbf8fbeac246624ad59c258a3c0977d9f2543d7cbd75b9ac8fdc0d40")
    testing.equal(hex.encode(crypto.sha3_512(abc)), "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0")
    testing.equal(hex.encode(crypto.sha3_512(empty)), "a69f73cca23a9ac5c8b567dc185a756e97c982164fe25859e0d1dcc1475c80a615b2123af1f5f94c11e3e9402c3ac558f500199d95b6d3e301758586281dcd26")
    testing.equal(hex.encode(crypto.sha3_512(long_data)), "eae6c85c6904f11075de9f9d5e1064371d000510fa3d2d79d40cf9be34892fb01859d0a0234e138bcb0ad5c84f6c0dca226a414b0c9a2897cb695f5185fe36ec")
    testing.equal(crypto.constant_time_byte_equal(5, 5), 1)
    testing.equal(crypto.constant_time_byte_equal(5, 6), 0)
    testing.equal(crypto.constant_time_integer_equal(42, 42), 1)
    testing.equal(crypto.constant_time_integer_equal(42, 43), 0)
    testing.equal(crypto.constant_time_integer_equal(-1, -1), 1)
    testing.equal(crypto.constant_time_less_or_equal(3, 5), 1)
    testing.equal(crypto.constant_time_less_or_equal(5, 5), 1)
    testing.equal(crypto.constant_time_less_or_equal(6, 5), 0)
    testing.equal(crypto.constant_time_select(1, 10, 20), 10)
    testing.equal(crypto.constant_time_select(0, 10, 20), 20)
    let destination = bytes.new()
    bytes.append(destination, 1)
    bytes.append(destination, 2)
    bytes.append(destination, 3)
    let source = bytes.new()
    bytes.append(source, 9)
    bytes.append(source, 8)
    bytes.append(source, 7)
    let copy_result = crypto.constant_time_copy(1, destination, source)
    when copy_result is {
        Result.ok(value: v) => { testing.equal(hex.encode(v), "090807") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let unchanged = bytes.new()
    bytes.append(unchanged, 4)
    bytes.append(unchanged, 5)
    bytes.append(unchanged, 6)
    let keep_result = crypto.constant_time_copy(0, unchanged, source)
    when keep_result is {
        Result.ok(value: v) => { testing.equal(hex.encode(v), "040506") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let first_bytes = bytes.new()
    bytes.append(first_bytes, 1)
    bytes.append(first_bytes, 2)
    bytes.append(first_bytes, 3)
    let second_bytes = bytes.new()
    bytes.append(second_bytes, 4)
    bytes.append(second_bytes, 5)
    bytes.append(second_bytes, 6)
    let xor_result = crypto.xor_bytes(first_bytes, second_bytes)
    when xor_result is {
        Result.ok(value: v) => { testing.equal(hex.encode(v), "050705") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let xor_bad = crypto.xor_bytes(first_bytes, bytes.from_string("x"))
    testing.is_true(errors.is_kind(xor_bad, ErrorKind.invalid_input))
    print("crypto hashes ok")
}
