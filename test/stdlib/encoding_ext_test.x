import base64x
import bytes
import errors
import testing

function main() {
    let std_enc = base64x.std_encoding()
    let encoded = base64x.encode(std_enc, bytes.from_string("hello"))
    testing.equal(encoded, "aGVsbG8=")
    let decoded = base64x.decode(std_enc, encoded)
    when decoded is {
        Result.ok(value: raw) => {
            let text = bytes.to_string(raw)
            when text is {
                Result.ok(value: s) => { testing.equal(s, "hello") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let raw_enc = base64x.raw_std_encoding()
    testing.equal(base64x.encode(raw_enc, bytes.from_string("hello")), "aGVsbG8")
    let url_enc = base64x.url_encoding()
    testing.equal(base64x.encode(url_enc, bytes.from_string("\u00fb\u00ff")), "w7vDvw==")
    let padded = base64x.with_padding(std_enc, 61)
    testing.equal(base64x.encoded_len(padded, 5), 8)
    testing.equal(base64x.decoded_len(padded, 8), 6)
    let bad = base64x.decode(std_enc, "!!!!")
    testing.is_true(errors.is_kind(bad, ErrorKind.invalid_data))
    write_string("encoding_ext_test ok\n")
}
