import base64
import bytes
import errors
import hash
import hex
import testing

function expect_bytes(result: Result<Bytes, Error>) -> Bytes {
    when result is {
        Result.ok(value: item) => { return item }
        Result.error(problem: e) => {
            testing.fail("unexpected error: {e.message}")
            return bytes.new()
        }
    }
}

function hex_decode_ok(text: string) -> Bytes {
    let result = hex.decode(text)
    when result is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => {
            testing.fail("hex.decode failed: {e.message}")
            return bytes.new()
        }
    }
}

function base64_decode_ok(text: string) -> Bytes {
    let result = base64.decode(text)
    when result is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => {
            testing.fail("base64.decode failed: {e.message}")
            return bytes.new()
        }
    }
}

function make_bytes(values: [integer]) -> Bytes {
    let out = bytes.new(values.length())
    let mutable index = 0
    while index < values.length() {
        bytes.append(out, values[index])
        index += 1
    }
    return out
}

function main() {
    testing.equal(hex.encode(bytes.new()), "")
    let sample = make_bytes([0, 15, 16, 255])
    testing.equal(hex.encode(sample), "000f10ff")
    testing.equal(hex.encode(sample, uppercase: true), "000F10FF")
    let hello = bytes.from_string("Hello")
    testing.equal(hex.encode(hello), "48656c6c6f")
    let decoded_hex = hex_decode_ok("48656C6c6f")
    testing.is_true(bytes.equal(decoded_hex, hello))
    let empty_hex = hex_decode_ok("")
    testing.is_true(bytes.is_empty(empty_hex))
    testing.is_true(errors.is_kind(hex.decode("abc"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(hex.decode("zz"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(hex.decode("48 69"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(hex.decode("é0"), ErrorKind.invalid_input))

    testing.equal(base64.encode(bytes.new()), "")
    testing.equal(base64.encode(bytes.from_string("f")), "Zg==")
    testing.equal(base64.encode(bytes.from_string("fo")), "Zm8=")
    testing.equal(base64.encode(bytes.from_string("foo")), "Zm9v")
    testing.equal(base64.encode(bytes.from_string("foob")), "Zm9vYg==")
    testing.equal(base64.encode(bytes.from_string("fooba")), "Zm9vYmE=")
    testing.equal(base64.encode(bytes.from_string("foobar")), "Zm9vYmFy")
    testing.equal(base64.encode(bytes.from_string("f"), padding: false), "Zg")
    testing.equal(base64.encode(bytes.from_string("fo"), padding: false), "Zm8")
    testing.equal(base64.encode(bytes.from_string("foo"), padding: false), "Zm9v")

    testing.is_true(bytes.equal(base64_decode_ok("Zg=="), bytes.from_string("f")))
    testing.is_true(bytes.equal(base64_decode_ok("Zm8="), bytes.from_string("fo")))
    testing.is_true(bytes.equal(base64_decode_ok("Zm9vYmFy"), bytes.from_string("foobar")))
    testing.is_true(bytes.equal(expect_bytes(base64.decode("Zg", padding: false)), bytes.from_string("f")))
    testing.is_true(bytes.equal(expect_bytes(base64.decode("Zm8", padding: false)), bytes.from_string("fo")))
    testing.is_true(bytes.equal(expect_bytes(base64.decode("Zm9v", padding: false)), bytes.from_string("foo")))
    testing.is_true(errors.is_kind(base64.decode("A"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(base64.decode("AB=="), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(base64.decode("AA=A"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(base64.decode("===="), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(base64.decode("!!!!"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(base64.decode("Zg==", padding: false), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(base64.decode("A", padding: false), ErrorKind.invalid_input))

    let raw = hex_decode_ok("fbffbf")
    testing.equal(base64.encode(raw), "+/+/")
    testing.equal(base64.encode(raw, alphabet: Base64Alphabet.url_safe), "-_-_")
    let url_decoded = expect_bytes(base64.decode("-_-_", alphabet: Base64Alphabet.url_safe))
    testing.is_true(bytes.equal(url_decoded, raw))
    testing.is_true(errors.is_kind(
        base64.decode("+/+/", alphabet: Base64Alphabet.url_safe),
        ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(base64.decode("-_-_"), ErrorKind.invalid_input))

    let all = bytes.new()
    let mutable byte_value = 0
    while byte_value < 256 {
        bytes.append(all, byte_value)
        byte_value += 1
    }
    let encoded_all = base64.encode(all)
    testing.is_true(bytes.equal(expect_bytes(base64.decode(encoded_all)), all))
    let encoded_hex = hex.encode(all)
    testing.is_true(bytes.equal(hex_decode_ok(encoded_hex), all))

    let digits = bytes.from_string("123456789")
    testing.equal(hash.crc32(digits), 3421780262)
    testing.equal(hash.adler32(digits), 152961502)
    testing.equal(hash.fnv1a_32(digits), 3146166556)
    testing.equal(hash.fnv1a_64(digits), 492395637191921148)
    testing.equal(hash.crc64(digits), -7395533204333446662)
    testing.equal(hash.bytes(digits), -4080764924598934555)

    let greetings = bytes.from_string("hello")
    testing.equal(hash.crc32(greetings), 907060870)
    testing.equal(hash.adler32(greetings), 103547413)
    testing.equal(hash.fnv1a_32(greetings), 1335831723)
    testing.equal(hash.fnv1a_64(greetings), -6615550055289275125)
    testing.equal(hash.crc64(greetings), -7269132067760687183)
    testing.equal(hash.bytes(greetings), -1601765511430786492)

    let empty = bytes.new()
    testing.equal(hash.crc32(empty), 0)
    testing.equal(hash.adler32(empty), 1)
    testing.equal(hash.fnv1a_32(empty), 2166136261)
    testing.equal(hash.fnv1a_64(empty), -3750763034362895579)
    testing.equal(hash.crc64(empty), 0)
    testing.equal(hash.bytes(empty), -1166397803181037274)
    testing.equal(hash.bytes(bytes.from_string("abc")), 3741276987793851837)
    print("encoding/hash ok")
}
