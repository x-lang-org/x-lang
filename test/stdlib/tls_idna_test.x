import bytes
import errors
import testing
import x509

function main() {
    // RFC 3492 Punycode decoding vectors.
    when x509.punycode_decode("bcher-kva") is {
        Result.ok(value: text) => { testing.equal(text, "bücher") }
        Result.error(problem: e) => { testing.fail("decode bücher: " + e.message) }
    }
    when x509.punycode_decode("mnchen-3ya") is {
        Result.ok(value: text) => { testing.equal(text, "münchen") }
        Result.error(problem: e) => { testing.fail("decode münchen: " + e.message) }
    }
    when x509.punycode_decode("fiq228c") is {
        Result.ok(value: text) => { testing.equal(text, "中文") }
        Result.error(problem: e) => { testing.fail("decode 中文: " + e.message) }
    }
    when x509.punycode_decode("wgv71a119e") is {
        Result.ok(value: text) => { testing.equal(text, "日本語") }
        Result.error(problem: e) => { testing.fail("decode 日本語: " + e.message) }
    }
    when x509.punycode_decode("80aafi6cg") is {
        Result.ok(value: text) => { testing.equal(text, "правда") }
        Result.error(problem: e) => { testing.fail("decode правда: " + e.message) }
    }
    when x509.punycode_decode("fsqu00a") is {
        Result.ok(value: text) => { testing.equal(text, "例子") }
        Result.error(problem: e) => { testing.fail("decode 例子: " + e.message) }
    }
    testing.is_true(errors.is_error(x509.punycode_decode("")), "empty punycode rejected")
    testing.is_true(errors.is_error(x509.punycode_decode("-")), "bare delimiter rejected")
    testing.is_true(errors.is_error(x509.punycode_decode("9999999")), "incomplete digit run rejected")
    testing.is_true(errors.is_error(x509.punycode_decode("zzzzzzzzzzzzzzzzzzzz")), "overflowing digit run rejected")
    testing.is_true(errors.is_error(x509.punycode_decode("bcher-kv!")), "invalid digit rejected")
    testing.is_true(errors.is_error(x509.punycode_decode("a_b")), "underscore digit rejected")

    // Punycode encoding roundtrips.
    when x509.punycode_encode("bücher") is {
        Result.ok(value: text) => { testing.equal(text, "bcher-kva") }
        Result.error(problem: e) => { testing.fail("encode bücher: " + e.message) }
    }
    when x509.punycode_encode("中文") is {
        Result.ok(value: text) => { testing.equal(text, "fiq228c") }
        Result.error(problem: e) => { testing.fail("encode 中文: " + e.message) }
    }
    when x509.punycode_encode("例子") is {
        Result.ok(value: text) => { testing.equal(text, "fsqu00a") }
        Result.error(problem: e) => { testing.fail("encode 例子: " + e.message) }
    }
    testing.is_true(errors.is_error(x509.punycode_encode("")), "empty encode rejected")

    // IDNA name conversion.
    when x509.idna_to_ascii("bücher.example") is {
        Result.ok(value: text) => { testing.equal(text, "xn--bcher-kva.example") }
        Result.error(problem: e) => { testing.fail("to_ascii bücher: " + e.message) }
    }
    when x509.idna_to_ascii("BÜCHER.Example") is {
        Result.ok(value: text) => { testing.equal(text, "xn--bcher-kva.example") }
        Result.error(problem: e) => { testing.fail("to_ascii uppercase: " + e.message) }
    }
    when x509.idna_to_ascii("中文.example.") is {
        Result.ok(value: text) => { testing.equal(text, "xn--fiq228c.example.") }
        Result.error(problem: e) => { testing.fail("to_ascii trailing dot: " + e.message) }
    }
    when x509.idna_to_ascii("XN--BCHER-KVA.Example") is {
        Result.ok(value: text) => { testing.equal(text, "xn--bcher-kva.example") }
        Result.error(problem: e) => { testing.fail("to_ascii A-label canonicalization: " + e.message) }
    }
    testing.is_true(errors.is_error(x509.idna_to_ascii("xn--abc-.example")), "A-label without non-ASCII rejected")
    testing.is_true(errors.is_error(x509.idna_to_ascii("xn--zzzzzzzzzzzzzzzzzzzz.example")), "overflowing A-label rejected")
    testing.is_true(errors.is_ok(x509.idna_to_ascii("xn--zzzzz.example")), "valid non-ASCII A-label accepted")
    testing.is_true(errors.is_error(x509.idna_to_ascii("bücher..example")), "empty label rejected")
    testing.is_true(errors.is_error(x509.idna_to_ascii("")), "empty name rejected")
    testing.is_true(errors.is_error(x509.idna_to_ascii("-bad.example")), "leading hyphen U-label rejected")
    testing.is_true(errors.is_ok(x509.idna_to_ascii("example.test")), "plain ASCII name accepted")

    when x509.idna_to_unicode("xn--bcher-kva.example") is {
        Result.ok(value: text) => { testing.equal(text, "bücher.example") }
        Result.error(problem: e) => { testing.fail("to_unicode bücher: " + e.message) }
    }
    when x509.idna_to_unicode("xn--fiq228c.example.") is {
        Result.ok(value: text) => { testing.equal(text, "中文.example.") }
        Result.error(problem: e) => { testing.fail("to_unicode 中文: " + e.message) }
    }
    when x509.idna_to_unicode("Example.COM") is {
        Result.ok(value: text) => { testing.equal(text, "example.com") }
        Result.error(problem: e) => { testing.fail("to_unicode ASCII: " + e.message) }
    }

    // Internationalized hostname verification against canonical A-label SANs.
    let mutable cert = x509.dummy_certificate()
    let mutable names: [string] = []
    names.push("xn--bcher-kva.example")
    names.push("*.xn--mnchen-3ya.example")
    cert.dns_names = names
    when x509.certificate_verify_hostname(cert, "bücher.example") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("U-label hostname should match: " + e.message) }
    }
    when x509.certificate_verify_hostname(cert, "BÜCHER.EXAMPLE") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("case-insensitive U-label hostname: " + e.message) }
    }
    when x509.certificate_verify_hostname(cert, "xn--bcher-kva.example") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("A-label hostname: " + e.message) }
    }
    when x509.certificate_verify_hostname(cert, "sub.münchen.example") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("wildcard U-label hostname: " + e.message) }
    }
    testing.is_true(errors.is_error(x509.certificate_verify_hostname(cert, "deep.sub.münchen.example")), "wildcard depth")
    testing.is_true(errors.is_error(x509.certificate_verify_hostname(cert, "münchen.example")), "wildcard apex")
    testing.is_true(errors.is_error(x509.certificate_verify_hostname(cert, "xn--mnchen-3ya.example")), "apex rejected by wildcard")
    testing.is_true(errors.is_error(x509.certificate_verify_hostname(cert, "xn--bad-.example")), "invalid A-label hostname rejected")

    // CN fallback also normalizes internationalized names.
    let mutable cn_cert = x509.dummy_certificate()
    cn_cert.subject.common_name = "bücher.example"
    when x509.certificate_verify_hostname(cn_cert, "xn--bcher-kva.example") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("CN A-label fallback: " + e.message) }
    }
    when x509.certificate_verify_hostname(cn_cert, "bücher.example") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("CN U-label fallback: " + e.message) }
    }

    print("tls idna ok")
}
