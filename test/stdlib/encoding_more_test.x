import base64
import binary
import bytes
import hex
import testing
function expect_text(value: Result<string, Error>) -> string {
    when value is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "error" }
    }
}
function main() {
    let data = bytes.from_string("abc")
    testing.equal(hex.encoded_length(3), 6)
    testing.equal(hex.decoded_length(6), 3)
    let out = hex.append_encode(bytes.new(), data)
    testing.equal(hex.encode(data), "616263")
    testing.equal(bytes.length(out), 6)
    let dec = hex.append_decode(bytes.new(), "616263")
    when dec is {
        Result.ok(value: v) => { testing.equal(expect_text(bytes.to_string(v)), "abc") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(base64.encoded_length(1, true), 4)
    testing.equal(base64.encoded_length(1, false), 2)
    testing.equal(base64.encoded_length(2, false), 3)
    testing.equal(base64.encoded_length(3, true), 4)
    testing.equal(base64.decoded_length(8, true), 6)
    testing.equal(base64.decoded_length(4, false), 3)
    let b = base64.append_encode(bytes.new(), data)
    testing.equal(expect_text(bytes.to_string(b)), "YWJj")
    testing.equal(binary.MAX_VARINT_LEN_64, 10)
    print("encoding helpers ok")
}
