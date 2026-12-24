import bytes
import gifcodec
import lzw
import testing

function expect_roundtrip(raw: Bytes, min_code: integer) {
    let encoded = gifcodec.lzw_encode(raw, min_code)
    testing.is_true(bytes.length(encoded) > 0)
    let again = gifcodec.lzw_encode(raw, min_code)
    testing.is_true(bytes.equal(encoded, again))
    when lzw.decode_all(encoded, lzw.LSB, min_code) is {
        Result.ok(value: decoded) => { testing.is_true(bytes.equal(decoded, raw)) }
        Result.error(problem: e) => { testing.fail("gifcodec roundtrip failed: " + e.message) }
    }
}

function main() {
    expect_roundtrip(bytes.new(), 8)
    expect_roundtrip(bytes.from_string("a"), 8)
    expect_roundtrip(bytes.from_string("abcabc"), 8)
    expect_roundtrip(bytes.from_string("123456789"), 8)
    expect_roundtrip(bytes.from_string("gif lzw data"), 8)
    let low2 = bytes.new()
    bytes.append(low2, 0)
    bytes.append(low2, 1)
    bytes.append(low2, 2)
    bytes.append(low2, 3)
    bytes.append(low2, 2)
    bytes.append(low2, 1)
    bytes.append(low2, 0)
    expect_roundtrip(low2, 2)
    let low4 = bytes.new()
    bytes.append(low4, 0)
    bytes.append(low4, 7)
    bytes.append(low4, 15)
    bytes.append(low4, 8)
    bytes.append(low4, 4)
    bytes.append(low4, 2)
    bytes.append(low4, 1)
    expect_roundtrip(low4, 4)
    let empty_encoded = gifcodec.lzw_encode(bytes.new(), 8)
    testing.is_true(bytes.length(empty_encoded) > 0)
    print("verify_gifcodec ok")
}
