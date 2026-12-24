import asn1
import bytes
import testing

function main() {
    let encoded = asn1.marshal_integer(42)
    let text_len = bytes.length(encoded)
    testing.equal(text_len, 3)
    let decoded = asn1.parse_tlv(encoded, 0)
    when decoded is {
        Result.ok(value: d) => {
            testing.equal(d.value.class_value, 0)
            testing.equal(d.value.tag, 2)
            testing.equal(bytes.length(d.value.bytes), 1)
            let parsed = asn1.parse_integer(d.value)
            when parsed is {
                Result.ok(value: n) => { testing.equal(n, 42) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let neg = asn1.marshal_integer(-300)
    let neg_decoded = asn1.parse_tlv(neg, 0)
    when neg_decoded is {
        Result.ok(value: d) => {
            let parsed = asn1.parse_integer(d.value)
            when parsed is {
                Result.ok(value: n) => { testing.equal(n, -300) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let big = asn1.marshal_integer(200)
    let big_decoded = asn1.parse_tlv(big, 0)
    when big_decoded is {
        Result.ok(value: d) => {
            testing.equal(bytes.length(d.value.bytes), 2)
            let parsed = asn1.parse_integer(d.value)
            when parsed is {
                Result.ok(value: n) => { testing.equal(n, 200) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let oid = asn1.marshal_oid([1, 2, 840, 113549])
    when oid is {
        Result.ok(value: raw) => {
            let parsed = asn1.parse_tlv(raw, 0)
            when parsed is {
                Result.ok(value: d) => {
                    testing.equal(d.value.tag, 6)
                    let oid_value = asn1.parse_oid(d.value)
                    when oid_value is {
                        Result.ok(value: o) => {
                            testing.equal(asn1.oid_string(o), "1.2.840.113549")
                            testing.is_true(asn1.oid_equal(o, Asn1ObjectIdentifier(ids: [1, 2, 840, 113549])))
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bool_enc = asn1.marshal_boolean(true)
    testing.equal(_runtime_bytes_get(bool_enc, 0), 1)
    testing.equal(_runtime_bytes_get(bool_enc, 2), 255)
    let seq = asn1.marshal_sequence(asn1.marshal_integer(7))
    testing.equal(_runtime_bytes_get(seq, 0), 48)
    let bs = Asn1BitString(bytes: bytes.from_string("\xaa"), bit_length: 8)
    testing.equal(asn1.bit_string_at(bs, 0), 1)
    testing.equal(asn1.bit_string_at(bs, 1), 0)
    testing.equal(asn1.bit_string_at(bs, 7), 0)
    let aligned = asn1.bit_string_right_align(Asn1BitString(bytes: bytes.from_string("\x80"), bit_length: 1))
    testing.equal(_runtime_bytes_get(aligned.bytes, 0), 1)
    let bad = asn1.parse_tlv(bytes.from_string("\x02"), 0)
    when bad is {
        Result.ok(value: d) => { testing.fail("expected error") }
        Result.error(problem: e) => { testing.equal(e.message, "asn1: truncated tag or length") }
    }
    testing.equal(asn1.TAG_SEQUENCE, 16)
    testing.equal(asn1.CLASS_CONTEXT_SPECIFIC, 2)
    write_string("asn1_test ok\n")
}
