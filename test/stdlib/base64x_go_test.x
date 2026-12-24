import base64x
import bytes
import errors
import testing

function expect_decode_ok(enc: B64Encoding, text: string, expected: string) {
    let result = base64x.decode(enc, text)
    when result is {
        Result.ok(value: raw) => {
            let converted = bytes.to_string(raw)
            when converted is {
                Result.ok(value: s) => { testing.equal(s, expected, "decode " + text) }
                Result.error(problem: e) => { testing.fail("decode conversion: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("decode failed: " + e.message) }
    }
}

function expect_decode_corrupt(enc: B64Encoding, text: string, want_offset: integer, want_partial: string) {
    let result = base64x.decode(enc, text)
    when result is {
        Result.ok(value: raw) => { testing.fail("expected corrupt input for " + text) }
        Result.error(problem: e) => {
            testing.equal(e.code, want_offset, "offset for " + text)
            testing.equal(e.message, "illegal base64 data at input byte " + string(want_offset), "message for " + text)
            testing.is_true(errors.is_kind(result, ErrorKind.invalid_data), "kind for " + text)
        }
    }
    let (partial, offset) = base64x.decode_partial(enc, text)
    testing.equal(offset, want_offset, "partial offset for " + text)
    let converted = bytes.to_string(partial)
    when converted is {
        Result.ok(value: s) => { testing.equal(s, want_partial, "partial bytes for " + text) }
        Result.error(problem: e) => { testing.fail("partial conversion: " + e.message) }
    }
}

function main() {
    let std_enc = base64x.std_encoding()
    let url_enc = base64x.url_encoding()
    let raw_std = base64x.raw_std_encoding()
    let raw_url = base64x.raw_url_encoding()
    // RFC 3548 / 4648 / Wikipedia vectors.
    expect_decode_ok(std_enc, "", "")
    expect_decode_ok(std_enc, "Zg==", "f")
    expect_decode_ok(std_enc, "Zm8=", "fo")
    expect_decode_ok(std_enc, "Zm9v", "foo")
    expect_decode_ok(std_enc, "Zm9vYg==", "foob")
    expect_decode_ok(std_enc, "Zm9vYmE=", "fooba")
    expect_decode_ok(std_enc, "Zm9vYmFy", "foobar")
    testing.equal(base64x.encode(std_enc, bytes.from_string("f")), "Zg==")
    testing.equal(base64x.encode(std_enc, bytes.from_string("fo")), "Zm8=")
    testing.equal(base64x.encode(std_enc, bytes.from_string("foo")), "Zm9v")
    testing.equal(base64x.encode(std_enc, bytes.from_string("foob")), "Zm9vYg==")
    testing.equal(base64x.encode(std_enc, bytes.from_string("fooba")), "Zm9vYmE=")
    testing.equal(base64x.encode(std_enc, bytes.from_string("foobar")), "Zm9vYmFy")
    testing.equal(base64x.encode(raw_std, bytes.from_string("foobar")), "Zm9vYmFy")
    testing.equal(base64x.encode(raw_std, bytes.from_string("f")), "Zg")
    testing.equal(base64x.encode(raw_std, bytes.from_string("fo")), "Zm8")
    expect_decode_ok(raw_std, "Zg", "f")
    expect_decode_ok(raw_std, "Zm8", "fo")
    expect_decode_ok(raw_std, "Zm9v", "foo")
    expect_decode_ok(url_enc, "w7vDvw==", "\u00fb\u00ff")
    testing.equal(base64x.encode(url_enc, bytes.from_string("\u00fb\u00ff")), "w7vDvw==")
    testing.equal(base64x.encode(raw_url, bytes.from_string("\u00fb\u00ff")), "w7vDvw")
    expect_decode_ok(raw_url, "w7vDvw", "\u00fb\u00ff")
    // Length formulas.
    testing.equal(base64x.encoded_len(raw_std, 0), 0)
    testing.equal(base64x.encoded_len(raw_std, 1), 2)
    testing.equal(base64x.encoded_len(raw_std, 2), 3)
    testing.equal(base64x.encoded_len(raw_std, 3), 4)
    testing.equal(base64x.encoded_len(raw_std, 7), 10)
    testing.equal(base64x.encoded_len(std_enc, 0), 0)
    testing.equal(base64x.encoded_len(std_enc, 1), 4)
    testing.equal(base64x.encoded_len(std_enc, 4), 8)
    testing.equal(base64x.encoded_len(std_enc, 7), 12)
    testing.equal(base64x.decoded_len(raw_std, 0), 0)
    testing.equal(base64x.decoded_len(raw_std, 2), 1)
    testing.equal(base64x.decoded_len(raw_std, 3), 2)
    testing.equal(base64x.decoded_len(raw_std, 4), 3)
    testing.equal(base64x.decoded_len(raw_std, 10), 7)
    testing.equal(base64x.decoded_len(std_enc, 0), 0)
    testing.equal(base64x.decoded_len(std_enc, 4), 3)
    testing.equal(base64x.decoded_len(std_enc, 8), 6)

    // Go TestDecodeCorrupt table (offset and partial bytes).
    expect_decode_ok(std_enc, "", "")
    expect_decode_ok(std_enc, "\n", "")
    expect_decode_ok(std_enc, "AAA=\n", "\u0000\u0000")
    expect_decode_ok(std_enc, "AAAA\n", "\u0000\u0000\u0000")
    expect_decode_corrupt(std_enc, "!!!!", 0, "")
    expect_decode_corrupt(std_enc, "====", 0, "")
    expect_decode_corrupt(std_enc, "x===", 1, "")
    expect_decode_corrupt(std_enc, "=AAA", 0, "")
    expect_decode_corrupt(std_enc, "A=AA", 1, "")
    expect_decode_corrupt(std_enc, "AA=A", 2, "")
    expect_decode_corrupt(std_enc, "AA==A", 4, "\u0000")
    expect_decode_corrupt(std_enc, "AAA=AAAA", 4, "\u0000\u0000")
    expect_decode_corrupt(std_enc, "AAAAA", 4, "\u0000\u0000\u0000")
    expect_decode_corrupt(std_enc, "AAAAAA", 4, "\u0000\u0000\u0000")
    expect_decode_corrupt(std_enc, "A=", 1, "")
    expect_decode_corrupt(std_enc, "A==", 1, "")
    expect_decode_corrupt(std_enc, "AA=", 3, "")
    expect_decode_ok(std_enc, "AA==", "\u0000")
    expect_decode_ok(std_enc, "AAA=", "\u0000\u0000")
    expect_decode_ok(std_enc, "AAAA", "\u0000\u0000\u0000")
    expect_decode_corrupt(std_enc, "AAAAAA=", 7, "\u0000\u0000\u0000")
    expect_decode_corrupt(std_enc, "YWJjZA=====", 8, "abcd")
    expect_decode_corrupt(std_enc, "A!\n", 1, "")
    expect_decode_corrupt(std_enc, "A=\n", 1, "")

    // Go TestNewLineCharacters.
    expect_decode_ok(std_enc, "c3VyZQ==", "sure")
    expect_decode_ok(std_enc, "c3VyZQ==\r", "sure")
    expect_decode_ok(std_enc, "c3VyZQ==\n", "sure")
    expect_decode_ok(std_enc, "c3VyZQ==\r\n", "sure")
    expect_decode_ok(std_enc, "c3VyZ\r\nQ==", "sure")
    expect_decode_ok(std_enc, "c3V\ryZ\nQ==", "sure")
    expect_decode_ok(std_enc, "c3V\nyZ\rQ==", "sure")
    expect_decode_ok(std_enc, "c3VyZ\nQ==", "sure")
    expect_decode_ok(std_enc, "c3VyZQ\n==", "sure")
    expect_decode_ok(std_enc, "c3VyZQ=\n=", "sure")
    expect_decode_ok(std_enc, "c3VyZQ=\r\n\r\n=", "sure")

    // Strict decoding: non-zero trailing bits are rejected with Go offsets.
    let strict_std = base64x.strict(std_enc)
    testing.is_true(errors.is_error(base64x.decode(strict_std, "WvLTlMrX9NpYDQlEIFlnDB==")))
    when base64x.decode(strict_std, "WvLTlMrX9NpYDQlEIFlnDB==") is {
        Result.ok(value: _) => { testing.fail("strict accepted non-zero trailing bits") }
        Result.error(problem: e) => {
            testing.equal(e.code, 22, "strict issue 15656 offset")
            testing.equal(e.message, "illegal base64 data at input byte 22", "strict message")
        }
    }
    testing.is_true(errors.is_ok(base64x.decode(strict_std, "WvLTlMrX9NpYDQlEIFlnDA==")))
    testing.is_true(errors.is_ok(base64x.decode(std_enc, "WvLTlMrX9NpYDQlEIFlnDB==")))

    // Custom alphabet and padding (Go funnyEncoding = StdEncoding.WithPadding('@')).
    let custom = base64x.with_padding(base64x.new_encoding("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"), 64)
    testing.equal(custom.pad, 64)
    testing.equal(base64x.encode(custom, bytes.from_string("sure")), "c3VyZQ@@")
    expect_decode_ok(custom, "c3VyZQ@@", "sure")
    testing.equal(base64x.encode(custom, bytes.from_string("sure.")), "c3VyZS4@")
    let custom_enc2 = base64x.new_encoding("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/")
    testing.equal(base64x.encode(custom_enc2, bytes.from_string("hello")), "Q6LiR6y=")
    expect_decode_ok(custom_enc2, "Q6LiR6y=", "hello")
    let custom_raw = base64x.with_padding(custom_enc2, -1)
    testing.equal(base64x.encode(custom_raw, bytes.from_string("hello")), "Q6LiR6y")
    expect_decode_ok(custom_raw, "Q6LiR6y", "hello")
    testing.equal(base64x.encode(base64x.strict(custom_raw), bytes.from_string("foobar")), "PczlOc5o")
    let strict_custom = base64x.strict(custom)
    testing.equal(strict_custom.strict, true)
    expect_decode_ok(strict_custom, "c3VyZQ@@", "sure")

    // URL encoding uses URL alphabet distinct from standard.
    testing.is_true(errors.is_error(base64x.decode(std_enc, "-_-_")))
    testing.is_true(errors.is_error(base64x.decode(url_enc, "+/+/")))

    // Append decode preserves partial bytes and appends on success.
    let out = bytes.from_string("lead")
    let ok_result = base64x.append_decode(std_enc, out, "Zm9v")
    when ok_result is {
        Result.ok(value: buffer) => {
            let converted = bytes.to_string(buffer)
            when converted is {
                Result.ok(value: text) => { testing.equal(text, "leadfoo") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let partial_out = bytes.new()
    let bad_result = base64x.append_decode(std_enc, partial_out, "YWJjZA=====")
    testing.is_true(errors.is_error(bad_result))
    testing.equal(errors.value_or(bytes.to_string(partial_out), ""), "abcd")

    // Streaming encoder/decoder records.
    let encoder = base64x.new_encoder(std_enc)
    let w1 = base64x.encoder_write(encoder, bytes.from_string("foo"))
    testing.is_true(errors.is_ok(w1))
    let w2 = base64x.encoder_write(encoder, bytes.from_string("bar"))
    testing.is_true(errors.is_ok(w2))
    when base64x.encoder_close(encoder) is {
        Result.ok(value: text) => { testing.equal(text, "Zm9vYmFy") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let decoder = base64x.new_decoder(std_enc)
    let dw = base64x.decoder_write(decoder, bytes.from_string("Zm9vYmFy"))
    testing.is_true(errors.is_ok(dw))
    when base64x.decoder_decode(decoder) is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: text) => { testing.equal(text, "foobar") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Large input round-trip (3001 bytes, like Go TestBig).
    let big = bytes.new()
    let mutable i = 0
    while i < 3001 {
        bytes.append(big, (i * 37 + 11) & 255)
        i += 1
    }
    let encoded_big = base64x.encode(std_enc, big)
    testing.equal(encoded_big.length(), base64x.encoded_len(std_enc, 3001))
    when base64x.decode(std_enc, encoded_big) is {
        Result.ok(value: decoded_big) => { testing.is_true(bytes.equal(decoded_big, big)) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    write_string("base64x go test ok\n")
}
