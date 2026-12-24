import base32
import bytes
import errors
import testing

function to_bytes(s: string) -> Bytes {
    return bytes.from_string(s)
}

function main() {
    let std = base32.std_encoding()
    testing.equal(base32.encode(std, to_bytes("")), "")
    testing.equal(base32.encode(std, to_bytes("f")), "MY======")
    testing.equal(base32.encode(std, to_bytes("fo")), "MZXQ====")
    testing.equal(base32.encode(std, to_bytes("foo")), "MZXW6===")
    testing.equal(base32.encode(std, to_bytes("foob")), "MZXW6YQ=")
    testing.equal(base32.encode(std, to_bytes("fooba")), "MZXW6YTB")
    testing.equal(base32.encode(std, to_bytes("foobar")), "MZXW6YTBOI======")
    testing.equal(base32.encoded_len(std, 0), 0)
    testing.equal(base32.encoded_len(std, 1), 8)
    testing.equal(base32.encoded_len(std, 5), 8)
    testing.equal(base32.encoded_len(std, 6), 16)
    testing.equal(base32.decoded_len(std, 8), 5)
    when base32.decode(std, "MZXW6YTBOI======") is {
        Result.ok(value: b) => {
            when bytes.to_string(b) is {
                Result.ok(value: s) => { testing.equal(s, "foobar") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(base32.decode(std, "MZXW6YB!"), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(base32.decode(std, "A"), ErrorKind.invalid_data))
    // unpadded
    let nopad = base32.with_padding(std, base32.NO_PADDING)
    testing.equal(base32.encode(nopad, to_bytes("foo")), "MZXW6")
    testing.equal(base32.encoded_len(nopad, 3), 5)
    when base32.decode(nopad, "MZXW6") is {
        Result.ok(value: b) => {
            testing.equal(bytes.length(b), 3)
            testing.equal(_runtime_bytes_get(b, 0), 102)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let hex = base32.hex_encoding()
    testing.equal(base32.encode(hex, to_bytes("foobar")), "CPNMUOJ1E8======")
    when base32.decode(hex, "CPNMUOJ1E8======") is {
        Result.ok(value: b) => {
            testing.equal(_runtime_bytes_get(b, 5), 114)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(base32.new_encoding("short"), ErrorKind.invalid_input))
    when base32.new_encoding("short") is {
        Result.ok(value: enc) => { testing.fail("expected error") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0) }
    }
    testing.equal(base32.encode(std, to_bytes("FOO")), "IZHU6===")
    // Go encoding/base32 is case-sensitive (lowercase is corrupt input).
    testing.is_true(errors.is_kind(base32.decode(std, "mzxw6==="), ErrorKind.invalid_data))
    print("base32 ok")
}
