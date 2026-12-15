// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/mail/message_test.x
module mail

import bytes
import fmt
import io
import mime
import reflect
import slices
import strings
import testing
import time

let parse_tests: [struct { in: string, header: Header, body: string }] = [struct { in: string, header: Header, body: string } { in: "From: John Doe <jdoe@machine.example>\nTo: Mary Smith <mary@example.net>\nSubject: Saying Hello\nDate: Fri, 21 Nov 1997 09:55:06 -0600\nMessage-ID: <1234@local.machine.example>\n\nThis is a message just to say hello.\nSo, \"Hello\".\n", header: {
    "From": ["John Doe <jdoe@machine.example>"],
    "To": ["Mary Smith <mary@example.net>"],
    "Subject": ["Saying Hello"],
    "Date": ["Fri, 21 Nov 1997 09:55:06 -0600"],
    "Message-Id": ["<1234@local.machine.example>"],
}, body: "This is a message just to say hello.\nSo, \"Hello\".\n" }, struct { in: string, header: Header, body: string } { in: "Feedback-Type: abuse\nUser-Agent: SomeGenerator/1.0\nVersion: 1\n", header: { "Feedback-Type": ["abuse"], "User-Agent": ["SomeGenerator/1.0"], "Version": ["1"] }, body: "" }, struct { in: string, header: Header, body: string } { in: "From: iant@golang.org\nCustom/Header: v\n\nBody\n", header: { "From": ["iant@golang.org"], "Custom/Header": ["v"] }, body: "Body\n" }, struct { in: string, header: Header, body: string } { in: "From iant@golang.org Mon Jun 19 00:00:00 2023\nFrom: iant@golang.org\n\nHello, gophers!\n", header: { "From": ["iant@golang.org"], "From iant@golang.org Mon Jun 19 00": ["00:00 2023"] }, body: "Hello, gophers!\n" }]

export function test_parsing(mutable t: &testing::T) {
    for (i, test) in parse_tests {
        let (msg, mutable err) = read_message(bytes::new_buffer(test.in as [byte]))
        if err != nil {
            t.errorf("test #%d: Failed parsing message: %v", i, err)
            continue
        }
        if not header_eq(msg.header, test.header) {
            t.errorf("test #%d: Incorrectly parsed message header.\nGot:\n%+v\nWant:\n%+v", i, msg.header, test.header)
        }
        let (body, _re_0_1) = io::read_all(msg.body)
        err = _re_0_1
        if err != nil {
            t.errorf("test #%d: Failed reading body: %v", i, err)
            continue
        }
        let body_str = body as string
        if body_str != test.body {
            t.errorf("test #%d: Incorrectly parsed message body.\nGot:\n%+v\nWant:\n%+v", i, body_str, test.body)
        }
    }
}

function header_eq(a: Header, b: Header) -> boolean {
    if a.length() != b.length() {
        return false
    }
    for (k, as) in a {
        let (bs, ok) = b[k]
        if not ok {
            return false
        }
        if not slices::equal(as, bs) {
            return false
        }
    }
    return true
}

export function test_date_parsing(mutable t: &testing::T) {
    let tests: [struct { date_str: string, exp: time::Time }] = [
        struct { date_str: string, exp: time::Time } { date_str: "Fri, 21 Nov 1997 09:55:06 -0600", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)) },
        struct { date_str: string, exp: time::Time } { date_str: "21 Nov 97 09:55:06 GMT", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("GMT", 0)) },
        struct { date_str: string, exp: time::Time } { date_str: "Fri, 21 Nov 1997 09:55:06 -0600 (MDT)", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)) },
        struct { date_str: string, exp: time::Time } { date_str: "Thu, 20 Nov 1997 09:55:06 -0600 (MDT)", exp: time::date(1997, 11, 20, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)) },
        struct { date_str: string, exp: time::Time } { date_str: "Thu, 20 Nov 1997 09:55:06 GMT (GMT)", exp: time::date(1997, 11, 20, 9, 55, 6, 0, time::utc) },
        struct { date_str: string, exp: time::Time } { date_str: "Fri, 21 Nov 1997 09:55:06 +1300 (TOT)", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", +13 * 60 * 60)) }
    ]
    for test in tests {
        let hdr: Header = { "Date": [test.date_str] }
        let (mutable date, mutable err) = hdr.date()
        if err != nil {
            t.errorf("Header(Date: %s).Date(): %v", test.date_str, err)
        } else if not date.equal(test.exp) {
            t.errorf("Header(Date: %s).Date() = %+v, want %+v", test.date_str, date, test.exp)
        }
        (date, err) = parse_date(test.date_str)
        if err != nil {
            t.errorf("ParseDate(%s): %v", test.date_str, err)
        } else if not date.equal(test.exp) {
            t.errorf("ParseDate(%s) = %+v, want %+v", test.date_str, date, test.exp)
        }
    }
}

export function test_date_parsing_cfws(mutable t: &testing::T) {
    let tests: [struct { date_str: string, exp: time::Time, valid: boolean }] = [
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "   ", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "   Fri, 21 Nov 1997 09:55:06 -0600", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "21 Nov 1997 09:55:06 -0600", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri 21 Nov 1997 09:55:06 -0600", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri,        21 Nov 1997 09:55:06 -0600", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov       1997     09:55:06 -0600", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov 1997 09:55:06           CST", exp: time::Time {}, valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov 1997 09:55:06           CST (no leading FWS and a trailing CRLF) \r\n", exp: time::Time {}, valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21    Nov 1997    09:55:06 -0600 (MDT and non-US-ASCII signs éèç )", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov 1997 09:55:06 -0600    \r\n (thisisa(valid)cfws)   \t ", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov 1997 \r 09:55:06 -0600    \r\n (thisisa(valid)cfws)   \t ", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov 199\r\n7  09:55:06 -0600    \r\n (thisisa(valid)cfws)   \t ", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov 1997 ù 09:55:06 -0600    \r\n (thisisa(valid)cfws)   \t ", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov () 1997 09:55:06 -0600    \r\n (thisisa(valid)cfws)   \t ", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov 1997 09:55:06 -060    \r\n (Thisisa(valid)cfws)   \t ", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21  1997 09:55:06 -0600", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 OCT 1997 09:55:06 CST", exp: time::Time {}, valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov 1997 09:55:06 -060", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21  1997 09:55:06 GT", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::fixed_zone("", -6 * 60 * 60)), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Tue, 26 May 2020 14:04:40 GMT", exp: time::date(2020, 0o5, 26, 14, 0o4, 40, 0, time::utc), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Tue, 26 May 2020 14:04:40 UT", exp: time::date(2020, 0o5, 26, 14, 0o4, 40, 0, time::utc), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Thu, 21 May 2020 14:04:40 UT", exp: time::date(2020, 0o5, 21, 14, 0o4, 40, 0, time::utc), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Tue, 26 May 2020 14:04:40 XT", exp: time::date(2020, 0o5, 26, 14, 0o4, 40, 0, time::utc), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Thu, 21 May 2020 14:04:40 XT", exp: time::date(2020, 0o5, 21, 14, 0o4, 40, 0, time::utc), valid: false },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Thu, 21 May 2020 14:04:40 UTC", exp: time::date(2020, 0o5, 21, 14, 0o4, 40, 0, time::utc), valid: true },
        struct { date_str: string, exp: time::Time, valid: boolean } { date_str: "Fri, 21 Nov 1997 09:55:06 GMT (GMT)", exp: time::date(1997, 11, 21, 9, 55, 6, 0, time::utc), valid: true }
    ]
    for test in tests {
        let hdr: Header = { "Date": [test.date_str] }
        let (mutable date, mutable err) = hdr.date()
        if err != nil and test.valid {
            t.errorf("Header(Date: %s).Date(): %v", test.date_str, err)
        } else if err == nil and test.exp.is_zero() {
        } else if err == nil and not date.equal(test.exp) and test.valid {
            t.errorf("Header(Date: %s).Date() = %+v, want %+v", test.date_str, date, test.exp)
        } else if err == nil and not test.valid {
            t.errorf("Header(Date: %s).Date() did not return an error but %v", test.date_str, date)
        }
        (date, err) = parse_date(test.date_str)
        if err != nil and test.valid {
            t.errorf("ParseDate(%s): %v", test.date_str, err)
        } else if err == nil and test.exp.is_zero() {
        } else if err == nil and not test.valid {
            t.errorf("ParseDate(%s) did not return an error but %v", test.date_str, date)
        } else if err == nil and test.valid and not date.equal(test.exp) {
            t.errorf("ParseDate(%s) = %+v, want %+v", test.date_str, date, test.exp)
        }
    }
}

export function test_address_parsing_error(mutable t: &testing::T) {
    let must_err_test_cases = ([struct { text: string, want_err_text: string }; 26]) { struct { text: string, want_err_text: string } { text: "=?iso-8859-2?Q?Bogl=E1rka_Tak=E1cs?= <unknown@gmail.com>", want_err_text: "charset not supported" }, struct { text: string, want_err_text: string } { text: "a@gmail.com b@gmail.com", want_err_text: "expected single address" }, struct { text: string, want_err_text: string } { text: (([byte]) { 0xed, 0xa0, 0x80 } as string) + " <micro@example.net>", want_err_text: "invalid utf-8 in address" }, struct { text: string, want_err_text: string } { text: "\"" + (([byte]) { 0xed, 0xa0, 0x80 } as string) + "\" <half-surrogate@example.com>", want_err_text: "invalid utf-8 in quoted-string" }, struct { text: string, want_err_text: string } { text: "\"\\" + (([byte]) { 0x80 } as string) + "\" <escaped-invalid-unicode@example.net>", want_err_text: "invalid utf-8 in quoted-string" }, struct { text: string, want_err_text: string } { text: "\"\x00\" <null@example.net>", want_err_text: "bad character in quoted-string" }, struct { text: string, want_err_text: string } { text: "\"\\\x00\" <escaped-null@example.net>", want_err_text: "bad character in quoted-string" }, struct { text: string, want_err_text: string } { text: "John Doe", want_err_text: "no angle-addr" }, struct { text: string, want_err_text: string } { text: "<jdoe#machine.example>", want_err_text: "missing @ in addr-spec" }, struct { text: string, want_err_text: string } { text: "John <middle> Doe <jdoe@machine.example>", want_err_text: "missing @ in addr-spec" }, struct { text: string, want_err_text: string } { text: "cfws@example.com (", want_err_text: "misformatted parenthetical comment" }, struct { text: string, want_err_text: string } { text: "empty group: ;", want_err_text: "empty group" }, struct { text: string, want_err_text: string } { text: "root group: embed group: null@example.com;", want_err_text: "no angle-addr" }, struct { text: string, want_err_text: string } { text: "group not closed: null@example.com", want_err_text: "expected comma" }, struct { text: string, want_err_text: string } { text: "group: first@example.com, second@example.com;", want_err_text: "group with multiple addresses" }, struct { text: string, want_err_text: string } { text: "john.doe", want_err_text: "missing '@' or angle-addr" }, struct { text: string, want_err_text: string } { text: "john.doe@", want_err_text: "missing '@' or angle-addr" }, struct { text: string, want_err_text: string } { text: "John Doe@foo.bar", want_err_text: "no angle-addr" }, struct { text: string, want_err_text: string } { text: " group: null@example.com; (asd", want_err_text: "misformatted parenthetical comment" }, struct { text: string, want_err_text: string } { text: " group: ; (asd", want_err_text: "misformatted parenthetical comment" }, struct { text: string, want_err_text: string } { text: "(John) Doe <jdoe@machine.example>", want_err_text: "missing word in phrase:" }, struct { text: string, want_err_text: string } { text: "<jdoe@[" + (([byte]) { 0xed, 0xa0, 0x80 } as string) + "192.168.0.1]>", want_err_text: "invalid utf-8 in domain-literal" }, struct { text: string, want_err_text: string } { text: "<jdoe@[[192.168.0.1]>", want_err_text: "bad character in domain-literal" }, struct { text: string, want_err_text: string } { text: "<jdoe@[192.168.0.1>", want_err_text: "unclosed domain-literal" }, struct { text: string, want_err_text: string } { text: "<jdoe@[256.0.0.1]>", want_err_text: "invalid IP address in domain-literal" }, struct { text: string, want_err_text: string } { text: "<jdoe@[fd42::de:ad:be:ef]>", want_err_text: "invalid IP address in domain-literal" } }
    for (i, tc) in must_err_test_cases {
        let (_, err) = parse_address(tc.text)
        if err == nil or not strings::contains(err.error(), tc.want_err_text) {
            t.errorf("mail.ParseAddress(%q) #%d want %q, got %v", tc.text, i, tc.want_err_text, err)
        }
    }
    t.run("CustomWordDecoder", function(mutable t: &testing::T) {
        let mutable p = &AddressParser { word_decoder: &mime::WordDecoder {} }
        for (i, tc) in must_err_test_cases {
            let (_, err) = p.parse(tc.text)
            if err == nil or not strings::contains(err.error(), tc.want_err_text) {
                t.errorf("p.Parse(%q) #%d want %q, got %v", tc.text, i, tc.want_err_text, err)
            }
        }
    })
}

export function test_address_parsing(mutable t: &testing::T) {
    let tests: [struct { addrs_str: string, exp: [&Address] }] = [
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "jdoe@machine.example", exp: [&Address { address: "jdoe@machine.example" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "John Doe <jdoe@machine.example>", exp: [&Address { name: "John Doe", address: "jdoe@machine.example" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "\"Joe Q. Public\" <john.q.public@example.com>", exp: [&Address { name: "Joe Q. Public", address: "john.q.public@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "John (middle) Doe <jdoe@machine.example>", exp: [&Address { name: "John Doe", address: "jdoe@machine.example" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "\"John (middle) Doe\" <jdoe@machine.example>", exp: [&Address { name: "John (middle) Doe", address: "jdoe@machine.example" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "\"John <middle> Doe\" <jdoe@machine.example>", exp: [&Address { name: "John <middle> Doe", address: "jdoe@machine.example" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "Mary Smith <mary@x.test>, jdoe@example.org, Who? <one@y.test>", exp: [&Address { name: "Mary Smith", address: "mary@x.test" }, &Address { address: "jdoe@example.org" }, &Address { name: "Who?", address: "one@y.test" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "<boss@nil.test>, \"Giant; \\\"Big\\\" Box\" <sysservices@example.net>", exp: [&Address { address: "boss@nil.test" }, &Address { name: "Giant; \"Big\" Box", address: "sysservices@example.net" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "Joe Q. Public <john.q.public@example.com>", exp: [&Address { name: "Joe Q. Public", address: "john.q.public@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "group1: groupaddr1@example.com;", exp: [&Address { name: "", address: "groupaddr1@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "empty group: ;", exp: nil as [&Address] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "A Group:Ed Jones <c@a.test>,joe@where.test,John <jdoe@one.test>;", exp: [&Address { name: "Ed Jones", address: "c@a.test" }, &Address { name: "", address: "joe@where.test" }, &Address { name: "John", address: "jdoe@one.test" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: " , joe@where.test,,John <jdoe@one.test>,", exp: [&Address { name: "", address: "joe@where.test" }, &Address { name: "John", address: "jdoe@one.test" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: " , joe@where.test,,John <jdoe@one.test>,,", exp: [&Address { name: "", address: "joe@where.test" }, &Address { name: "John", address: "jdoe@one.test" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "Group1: <addr1@example.com>;, Group 2: addr2@example.com;, John <addr3@example.com>", exp: [&Address { name: "", address: "addr1@example.com" }, &Address { name: "", address: "addr2@example.com" }, &Address { name: "John", address: "addr3@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?iso-8859-1?q?J=F6rg_Doe?= <joerg@example.com>", exp: [&Address { name: "Jörg Doe", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?us-ascii?q?J=6Frg_Doe?= <joerg@example.com>", exp: [&Address { name: "Jorg Doe", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?utf-8?q?J=C3=B6rg_Doe?= <joerg@example.com>", exp: [&Address { name: "Jörg Doe", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?utf-8?q?J=C3=B6rg?=  =?utf-8?q?Doe?= <joerg@example.com>", exp: [&Address { name: "JörgDoe", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?ISO-8859-1?Q?Andr=E9?= Pirard <PIRARD@vm1.ulg.ac.be>", exp: [&Address { name: "André Pirard", address: "PIRARD@vm1.ulg.ac.be" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?ISO-8859-1?B?SvZyZw==?= <joerg@example.com>", exp: [&Address { name: "Jörg", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?UTF-8?B?SsO2cmc=?= <joerg@example.com>", exp: [&Address { name: "Jörg", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "Asem H. <noreply@example.com>", exp: [&Address { name: "Asem H.", address: "noreply@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "\"Gø Pher\" <gopher@example.com>", exp: [&Address { name: "Gø Pher", address: "gopher@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "µ <micro@example.com>", exp: [&Address { name: "µ", address: "micro@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "Micro <µ@example.com>", exp: [&Address { name: "Micro", address: "µ@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "Micro <micro@µ.example.com>", exp: [&Address { name: "Micro", address: "micro@µ.example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "\"\" <emptystring@example.com>", exp: [&Address { name: "", address: "emptystring@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "<cfws@example.com> (CFWS (cfws))  (another comment)", exp: [&Address { name: "", address: "cfws@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "<cfws@example.com> ()  (another comment), <cfws2@example.com> (another)", exp: [&Address { name: "", address: "cfws@example.com" }, &Address { name: "", address: "cfws2@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "john@example.com (John Doe)", exp: [&Address { name: "John Doe", address: "john@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "John Doe <john@example.com> (Joey)", exp: [&Address { name: "John Doe", address: "john@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "john@example.com(John Doe)", exp: [&Address { name: "John Doe", address: "john@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "asjo@example.com (Adam =?utf-8?Q?Sj=C3=B8gren?=)", exp: [&Address { name: "Adam Sjøgren", address: "asjo@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "asjo@example.com (Adam\t=?utf-8?Q?Sj=C3=B8gren?=)", exp: [&Address { name: "Adam Sjøgren", address: "asjo@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "asjo@example.com (Adam =?utf-8?Q?Sj=C3=B8gren?= (Debian))", exp: [&Address { name: "Adam Sjøgren (Debian)", address: "asjo@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "group (comment:): a@example.com, b@example.com;", exp: [&Address { address: "a@example.com" }, &Address { address: "b@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "x(:\"):\"@a.example;(\"@b.example;", exp: [&Address { address: "@a.example;(@b.example" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "jdoe@[192.168.0.1]", exp: [&Address { address: "jdoe@[192.168.0.1]" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "John Doe <jdoe@[192.168.0.1]>", exp: [&Address { name: "John Doe", address: "jdoe@[192.168.0.1]" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "jdoe@[IPv6:fd42::dead:beef:1234]", exp: [&Address { address: "jdoe@[IPv6:fd42::dead:beef:1234]" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "John Doe <jdoe@[IPv6:fd42::dead:beef:1234]>", exp: [&Address { name: "John Doe", address: "jdoe@[IPv6:fd42::dead:beef:1234]" }] }
    ]
    for test in tests {
        if test.exp.length() == 1 {
            let (addr, err) = parse_address(test.addrs_str)
            if err != nil {
                t.errorf("Failed parsing (single) %q: %v", test.addrs_str, err)
                continue
            }
            if not reflect::deep_equal(([&Address]) { addr }, test.exp) {
                t.errorf("Parse (single) of %q: got %+v, want %+v", test.addrs_str, addr, test.exp)
            }
        }
        let (addrs, err) = parse_address_list(test.addrs_str)
        if err != nil {
            t.errorf("Failed parsing (list) %q: %v", test.addrs_str, err)
            continue
        }
        if not reflect::deep_equal(addrs, test.exp) {
            t.errorf("Parse (list) of %q: got %+v, want %+v", test.addrs_str, addrs, test.exp)
        }
    }
}

export function test_address_parser(mutable t: &testing::T) {
    let tests: [struct { addrs_str: string, exp: [&Address] }] = [
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "jdoe@machine.example", exp: [&Address { address: "jdoe@machine.example" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "John Doe <jdoe@machine.example>", exp: [&Address { name: "John Doe", address: "jdoe@machine.example" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "\"Joe Q. Public\" <john.q.public@example.com>", exp: [&Address { name: "Joe Q. Public", address: "john.q.public@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "Mary Smith <mary@x.test>, jdoe@example.org, Who? <one@y.test>", exp: [&Address { name: "Mary Smith", address: "mary@x.test" }, &Address { address: "jdoe@example.org" }, &Address { name: "Who?", address: "one@y.test" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "<boss@nil.test>, \"Giant; \\\"Big\\\" Box\" <sysservices@example.net>", exp: [&Address { address: "boss@nil.test" }, &Address { name: "Giant; \"Big\" Box", address: "sysservices@example.net" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?iso-8859-1?q?J=F6rg_Doe?= <joerg@example.com>", exp: [&Address { name: "Jörg Doe", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?us-ascii?q?J=6Frg_Doe?= <joerg@example.com>", exp: [&Address { name: "Jorg Doe", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?ISO-8859-15?Q?J=F6rg_Doe?= <joerg@example.com>", exp: [&Address { name: "Jörg Doe", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?windows-1252?q?Andr=E9?= Pirard <PIRARD@vm1.ulg.ac.be>", exp: [&Address { name: "André Pirard", address: "PIRARD@vm1.ulg.ac.be" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?ISO-8859-15?B?SvZyZw==?= <joerg@example.com>", exp: [&Address { name: "Jörg", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "=?UTF-8?B?SsO2cmc=?= <joerg@example.com>", exp: [&Address { name: "Jörg", address: "joerg@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "Asem H. <noreply@example.com>", exp: [&Address { name: "Asem H.", address: "noreply@example.com" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "jdoe@[192.168.0.1]", exp: [&Address { address: "jdoe@[192.168.0.1]" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "John Doe <jdoe@[192.168.0.1]>", exp: [&Address { name: "John Doe", address: "jdoe@[192.168.0.1]" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "jdoe@[IPv6:fd42::dead:beef:1234]", exp: [&Address { address: "jdoe@[IPv6:fd42::dead:beef:1234]" }] },
        struct { addrs_str: string, exp: [&Address] } { addrs_str: "John Doe <jdoe@[IPv6:fd42::dead:beef:1234]>", exp: [&Address { name: "John Doe", address: "jdoe@[IPv6:fd42::dead:beef:1234]" }] }
    ]
    let mutable ap = AddressParser { word_decoder: &mime::WordDecoder { charset_reader: function(charset: string, input: io::Reader) -> (io::Reader, Error) {
        let (mutable in, err) = io::read_all(input)
        if err != nil {
            return (nil, err)
        }
        when charset is {
            "iso-8859-15" => {
                in = bytes::replace_all(in, "\xf6" as [byte], "ö" as [byte])
            }
            "windows-1252" => {
                in = bytes::replace_all(in, "\xe9" as [byte], "é" as [byte])
            }
        }
        return (bytes::new_reader(in), nil)
    } } }
    for test in tests {
        if test.exp.length() == 1 {
            let (addr, err) = ap.parse(test.addrs_str)
            if err != nil {
                t.errorf("Failed parsing (single) %q: %v", test.addrs_str, err)
                continue
            }
            if not reflect::deep_equal(([&Address]) { addr }, test.exp) {
                t.errorf("Parse (single) of %q: got %+v, want %+v", test.addrs_str, addr, test.exp)
            }
        }
        let (addrs, err) = ap.parse_list(test.addrs_str)
        if err != nil {
            t.errorf("Failed parsing (list) %q: %v", test.addrs_str, err)
            continue
        }
        if not reflect::deep_equal(addrs, test.exp) {
            t.errorf("Parse (list) of %q: got %+v, want %+v", test.addrs_str, addrs, test.exp)
        }
    }
}

export function test_address_string(mutable t: &testing::T) {
    let tests: [struct { addr: &Address, exp: string }] = [
        struct { addr: &Address, exp: string } { addr: &Address { address: "bob@example.com" }, exp: "<bob@example.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { address: "my@idiot@address@example.com" }, exp: "<\"my@idiot@address\"@example.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { address: " @example.com" }, exp: "<\" \"@example.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "Bob", address: "bob@example.com" }, exp: "\"Bob\" <bob@example.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "Böb", address: "bob@example.com" }, exp: "=?utf-8?q?B=C3=B6b?= <bob@example.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "Bob Jane", address: "bob@example.com" }, exp: "\"Bob Jane\" <bob@example.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "Böb Jacöb", address: "bob@example.com" }, exp: "=?utf-8?q?B=C3=B6b_Jac=C3=B6b?= <bob@example.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "Rob", address: "" }, exp: "\"Rob\" <@>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "Rob", address: "@" }, exp: "\"Rob\" <@>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "Böb, Jacöb", address: "bob@example.com" }, exp: "=?utf-8?b?QsO2YiwgSmFjw7Zi?= <bob@example.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "=??Q?x?=", address: "hello@world.com" }, exp: "\"=??Q?x?=\" <hello@world.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "=?hello", address: "hello@world.com" }, exp: "\"=?hello\" <hello@world.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "world?=", address: "hello@world.com" }, exp: "\"world?=\" <hello@world.com>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: ([byte]) { 0xed, 0xa0, 0x80 } as string, address: "invalid-utf8@example.net" }, exp: "=?utf-8?q?=ED=A0=80?= <invalid-utf8@example.net>" },
        struct { addr: &Address, exp: string } { addr: &Address { address: "bob@[192.168.0.1]" }, exp: "<bob@[192.168.0.1]>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "Bob", address: "bob@[192.168.0.1]" }, exp: "\"Bob\" <bob@[192.168.0.1]>" },
        struct { addr: &Address, exp: string } { addr: &Address { address: "bob@[IPv6:fd42::dead:beef:1234]" }, exp: "<bob@[IPv6:fd42::dead:beef:1234]>" },
        struct { addr: &Address, exp: string } { addr: &Address { name: "Bob", address: "bob@[IPv6:fd42::dead:beef:1234]" }, exp: "\"Bob\" <bob@[IPv6:fd42::dead:beef:1234]>" }
    ]
    for test in tests {
        let s = test.addr.string()
        if s != test.exp {
            t.errorf("Address%+v.String() = %v, want %v", *test.addr, s, test.exp)
            continue
        }
        if test.addr.address != "" and test.addr.address != "@" {
            let (a, err) = parse_address(test.exp)
            if err != nil {
                t.errorf("ParseAddress(%#q): %v", test.exp, err)
                continue
            }
            if a.name != test.addr.name or a.address != test.addr.address {
                t.errorf("ParseAddress(%#q) = %#v, want %#v", test.exp, a, test.addr)
            }
        }
    }
}

// Check if all valid addresses can be parsed, formatted and parsed again
export function test_address_parsing_and_formatting(mutable t: &testing::T) {
    let tests = [
        "<Bob@example.com>", "<bob.bob@example.com>", "<\".bob\"@example.com>",
        "<\" \"@example.com>", "<some.mail-with-dash@example.com>",
        "<\"dot.and space\"@example.com>", "<\"very.unusual.@.unusual.com\"@example.com>",
        "<admin@mailserver1>", "<postmaster@localhost>", "<#!$%&'*+-/=?^_`{}|~@example.org>",
        "<\"very.(),:;<>[]\\\".VERY.\\\"very@\\\\ \\\"very\\\".unusual\"@strange.example.com>",
        "<\"()<>[]:,;@\\\\\\\"!#$%&'*+-/=?^_{}| ~.a\"@example.org>",
        "<\"Abc\\\\@def\"@example.com>", "<\"Joe\\\\Blow\"@example.com>",
        "<test1/test2=test3@example.com>", "<def!xyz%abc@example.com>", "<_somename@example.com>",
        "<joe@uk>", "<~@example.com>", "<\"...\"@test.com>", "<\"john..doe\"@example.com>",
        "<\"john.doe.\"@example.com>", "<\".john.doe\"@example.com>", "<\".\"@example.com>",
        "<\"..\"@example.com>", "<\"0:\"@0>", "<Bob@[192.168.0.1]>"
    ]
    for test in tests {
        let (mutable addr, mutable err) = parse_address(test)
        if err != nil {
            t.errorf("Couldn't parse address %s: %s", test, err.error())
            continue
        }
        let str = addr.string()
        (addr, err) = parse_address(str)
        if err != nil {
            t.errorf("ParseAddr(%q) error: %v", test, err)
            continue
        }
        if addr.string() != test {
            t.errorf("String() round-trip = %q; want %q", addr, test)
            continue
        }
    }
    let bad_tests = [
        "<Abc.example.com>", "<A@b@c@example.com>", "<a\"b(c)d,e:f;g<h>i[j\\k]l@example.com>",
        "<just\"not\"right@example.com>", "<this is\"not\\allowed@example.com>",
        "<this\\ still\\\"not\\\\allowed@example.com>", "<john..doe@example.com>",
        "<john.doe@example..com>", "<john.doe@example..com>", "<john.doe.@example.com>",
        "<john.doe.@.example.com>", "<.john.doe@example.com>", "<@example.com>", "<.@example.com>",
        "<test@.>", "< @example.com>", "<\"\"test\"\"blah\"\"@example.com>", "<\"\"@0>"
    ]
    for test in bad_tests {
        let (_, err) = parse_address(test)
        if err == nil {
            t.errorf("Should have failed to parse address: %s", test)
            continue
        }
    }
}

export function test_address_formatting_and_parsing(mutable t: &testing::T) {
    let tests: [&Address] = [
        &Address { name: "@lïce", address: "alice@example.com" },
        &Address { name: "Böb O'Connor", address: "bob@example.com" },
        &Address { name: "???", address: "bob@example.com" },
        &Address { name: "Böb ???", address: "bob@example.com" },
        &Address { name: "Böb (Jacöb)", address: "bob@example.com" },
        &Address { name: "à#$%&'(),.:;<>@[]^`{|}~'", address: "bob@example.com" },
        &Address { name: "\"\\\x1f,\"", address: "0@0" },
        &Address { name: "naé, mée", address: "test.mail@gmail.com" }
    ]
    for (i, test) in tests {
        let (parsed, err) = parse_address(test.string())
        if err != nil {
            t.errorf("test #%d: ParseAddr(%q) error: %v", i, test.string(), err)
            continue
        }
        if parsed.name != test.name {
            t.errorf("test #%d: Parsed name = %q; want %q", i, parsed.name, test.name)
        }
        if parsed.address != test.address {
            t.errorf("test #%d: Parsed address = %q; want %q", i, parsed.address, test.address)
        }
    }
}

export function test_empty_address(mutable t: &testing::T) {
    let (parsed, mutable err) = parse_address("")
    if parsed != nil or err == nil {
        t.errorf("ParseAddress(\"\") = %v, %v, want nil, error", parsed, err)
    }
    let (mutable list, _re_1_1) = parse_address_list("")
    err = _re_1_1
    if list.length() > 0 or err == nil {
        t.errorf("ParseAddressList(\"\") = %v, %v, want nil, error", list, err)
    }
    (list, err) = parse_address_list(",")
    if list.length() > 0 or err == nil {
        t.errorf("ParseAddressList(\"\") = %v, %v, want nil, error", list, err)
    }
    (list, err) = parse_address_list("a@b c@d")
    if list.length() > 0 or err == nil {
        t.errorf("ParseAddressList(\"\") = %v, %v, want nil, error", list, err)
    }
}

export function benchmark_consume_phrase(mutable b: &testing::B) {
    for n in (([integer]) { 10, 100, 1000, 10000 }) {
        b.run(fmt::sprintf("words-%d", n), function(mutable b: &testing::B) {
            let input = strings::repeat("=?utf-8?q?hello?= ", n) + "<user@example.com>"
            while b.loop() {
                (&AddrParser { s: input }).consume_phrase()
            }
        })
    }
}

export function benchmark_consume_comment(mutable b: &testing::B) {
    for n in (([integer]) { 10, 100, 1000, 10000 }) {
        b.run(fmt::sprintf("depth-%d", n), function(mutable b: &testing::B) {
            let open = strings::repeat("(", n)
            let close = strings::repeat(")", n)
            let input = open[..<n - 1] + "a" + close
            while b.loop() {
                let mutable p = AddrParser { s: input }
                p.consume_comment()
            }
        })
    }
}
