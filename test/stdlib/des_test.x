import bytes
import des
import hex
import testing

function decode(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail("hex decode: " + e.message) }
    }
    return bytes.new()
}

function main() {
    testing.equal(des.block_size(), 8, "block size")
    let key = decode("133457799bbcdff1")
    let plaintext = decode("0123456789abcdef")
    when des.new_cipher(key) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: cipher) => {
            when des.encrypt_block(cipher, plaintext) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: encrypted) => {
                    testing.equal(hex.encode(encrypted), "85e813540f0ab405", "des fips vector")
                    when des.decrypt_block(cipher, encrypted) is {
                        Result.error(problem: e) => { testing.fail(e.message) }
                        Result.ok(value: decrypted) => {
                            testing.equal(hex.encode(decrypted), "0123456789abcdef", "des decrypt")
                        }
                    }
                }
            }
        }
    }
    when des.new_cipher(decode("0011")) is {
        Result.ok(value: c) => { testing.fail("short key accepted") }
        Result.error(problem: e) => {
            testing.is_true(e.message.contains("invalid key size 2"), "short key error message")
        }
    }
    let triple_key = decode("0123456789abcdeffedcba987654321089abcdef01234567")
    when des.new_triple_des_cipher(triple_key) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: td) => {
            when des.triple_encrypt_block(td, plaintext) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: ct) => {
                    testing.equal(hex.encode(ct), "691747fd88b6d228", "triple des vector")
                    when des.triple_decrypt_block(td, ct) is {
                        Result.error(problem: e) => { testing.fail(e.message) }
                        Result.ok(value: back) => { testing.equal(hex.encode(back), "0123456789abcdef", "triple des decrypt") }
                    }
                }
            }
        }
    }
    when des.new_triple_des_cipher(key) is {
        Result.ok(value: c) => { testing.fail("short 3des key accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.contains("invalid key size 8"), "3des key error") }
    }
    let err_type = DesKeySizeError(length: 5)
    testing.equal(des.key_size_error_error(err_type), "crypto/des: invalid key size 5", "KeySizeError.Error")
    print("des ok")
}
