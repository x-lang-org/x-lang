import ascii85
import bytes
import errors
import testing

function expect_decode_ok(text: string, expected: string) {
    let result = ascii85.decode(text)
    when result is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: s) => { testing.equal(s, expected, "decode " + text) }
                Result.error(problem: e) => { testing.fail("conversion: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("expected ok for " + text + ": " + e.message) }
    }
}

function expect_corrupt(text: string, want_offset: integer) {
    let result = ascii85.decode(text)
    when result is {
        Result.ok(value: _) => { testing.fail("expected corrupt for " + text) }
        Result.error(problem: e) => {
            testing.equal(e.code, want_offset, "offset for " + text)
            testing.equal(e.message, "illegal ascii85 data at input byte " + string(want_offset), "message for " + text)
            testing.is_true(errors.is_kind(result, ErrorKind.invalid_data), "kind")
        }
    }
}

function main() {
    // Go encoding/ascii85 encode vectors.
    testing.equal(ascii85.encode(bytes.from_string("")), "")
    testing.equal(ascii85.encode(bytes.from_string("Man ")), "9jqo^")
    testing.equal(ascii85.encode(bytes.from_string("hello world")), "BOu!rD]j7BEbo7")
    testing.equal(ascii85.encode(bytes.from_string("\x00\x00\x00\x00")), "z")
    testing.equal(ascii85.max_encoded_len(0), 0)
    testing.equal(ascii85.max_encoded_len(1), 5)
    testing.equal(ascii85.max_encoded_len(4), 5)
    testing.equal(ascii85.max_encoded_len(5), 10)
    // Decode vectors including whitespace, 'z', partial final groups, and Go corruption offsets.
    expect_decode_ok("", "")
    expect_decode_ok("9jqo^", "Man ")
    expect_decode_ok("z", "\x00\x00\x00\x00")
    expect_decode_ok("zz", "\x00\x00\x00\x00\x00\x00\x00\x00")
    expect_decode_ok(" ", "")
    expect_decode_ok("@:E^", "abc")
    expect_decode_ok("F*2M7", "sure")
    expect_decode_ok("F*2M7/c", "sure.")
    expect_corrupt("v", 0)
    expect_corrupt("!z!!!!!!!!!", 1)
    expect_corrupt("~", 0)
    expect_corrupt("!!!!v", 4)
    expect_corrupt("!", 1)
    // Partial helper mirrors Go's returned length (0 on error, decoded content otherwise).
    let (bad_bytes, bad_offset) = ascii85.decode_partial("v")
    testing.equal(bad_offset, 0)
    testing.equal(bytes.length(bad_bytes), 0)
    testing.is_true(errors.is_error(ascii85.decode("!")))
    // Round-trip large text.
    let src = bytes.from_string("Man is distinguished, not only by his reason, but by this singular passion from other animals, which is a lust of the mind, that by a perseverance of delight in the continued and indefatigable generation of knowledge, exceeds the short vehemence of any carnal pleasure.")
    let enc = ascii85.encode(src)
    when ascii85.decode(enc) is {
        Result.ok(value: out) => { testing.is_true(bytes.equal(out, src)) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Streaming encoder buffering and close.
    let encoder = ascii85.new_encoder()
    when ascii85.encoder_write(encoder, bytes.from_string("hello")) is {
        Result.ok(value: n) => { testing.equal(n, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ascii85.encoder_write(encoder, bytes.from_string(" world")) is {
        Result.ok(value: n) => { testing.equal(n, 6) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ascii85.encoder_close(encoder) is {
        Result.ok(value: text) => { testing.equal(text, "BOu!rD]j7BEbo7") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Streaming decoder with incremental writes.
    let decoder = ascii85.new_decoder()
    let _ = ascii85.decoder_write(decoder, bytes.from_string("BOu!r"))
    when ascii85.decoder_read(decoder) is {
        Result.ok(value: part) => { testing.equal(errors.value_or(bytes.to_string(part), ""), "hell") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let _ = ascii85.decoder_write(decoder, bytes.from_string("D]j7BEbo7"))
    when ascii85.decoder_close(decoder) is {
        Result.ok(value: rest) => { testing.equal(errors.value_or(bytes.to_string(rest), ""), "o world") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    write_string("ascii85 go test ok\n")
}
