// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/encodedword_test.go
module mime

import errors
import io
import strings
import testing

export function test_encode_word(mutable t: &testing::T) {
    let utf8 = "utf-8"
    let iso88591 = "iso-8859-1"
    let tests: [struct { enc: WordEncoder, charset: string, src: string, exp: string }] = [struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: utf8,
        src: "François-Jérôme",
        exp: "=?utf-8?q?Fran=C3=A7ois-J=C3=A9r=C3=B4me?=",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: B_ENCODING,
        charset: utf8,
        src: "Café",
        exp: "=?utf-8?b?Q2Fmw6k=?=",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: iso88591,
        src: "La Seleção",
        exp: "=?iso-8859-1?q?La_Sele=C3=A7=C3=A3o?=",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: utf8,
        src: "",
        exp: "",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: utf8,
        src: "A",
        exp: "A",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: iso88591,
        src: "a",
        exp: "a",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: utf8,
        src: "123 456",
        exp: "123 456",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: utf8,
        src: "\t !\"#$%&'()*+,-./ :;<>?@[\\]^_`{|}~",
        exp: "\t !\"#$%&'()*+,-./ :;<>?@[\\]^_`{|}~",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: utf8,
        src: strings::repeat("é", 10),
        exp: "=?utf-8?q?" + strings::repeat("=C3=A9", 10) + "?=",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: utf8,
        src: strings::repeat("é", 11),
        exp: "=?utf-8?q?" + strings::repeat("=C3=A9", 10) + "?= =?utf-8?q?=C3=A9?=",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: iso88591,
        src: strings::repeat("\xe9", 22),
        exp: "=?iso-8859-1?q?" + strings::repeat("=E9", 22) + "?=",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: Q_ENCODING,
        charset: utf8,
        src: strings::repeat("\x80", 22),
        exp: "=?utf-8?q?" + strings::repeat("=80", 21) + "?= =?utf-8?q?=80?=",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: B_ENCODING,
        charset: iso88591,
        src: strings::repeat("\xe9", 45),
        exp: "=?iso-8859-1?b?" + strings::repeat("6enp", 15) + "?=",
    }, struct { enc: WordEncoder, charset: string, src: string, exp: string } {
        enc: B_ENCODING,
        charset: utf8,
        src: strings::repeat("\x80", 48),
        exp: "=?utf-8?b?" + strings::repeat("gICA", 15) + "?= =?utf-8?b?gICA?=",
    }]
    for test in tests {
        {
            let s = test.enc.encode(test.charset, test.src)
            if s != test.exp {
                t.common.errorf("Encode(%q) = %q, want %q", test.src, s, test.exp)
            }
        }
    }
}

export function test_encoded_word_length(mutable t: &testing::T) {
    let tests: [struct { enc: WordEncoder, src: string }] = [
        struct { enc: WordEncoder, src: string } { enc: Q_ENCODING, src: strings::repeat("à", 30) },
        struct { enc: WordEncoder, src: string } { enc: Q_ENCODING, src: strings::repeat("é", 60) },
        struct { enc: WordEncoder, src: string } { enc: B_ENCODING, src: strings::repeat("ï", 25) },
        struct { enc: WordEncoder, src: string } { enc: B_ENCODING, src: strings::repeat("ô", 37) },
        struct { enc: WordEncoder, src: string } { enc: B_ENCODING, src: strings::repeat("\x80", 50) },
        struct { enc: WordEncoder, src: string } { enc: Q_ENCODING, src: "{$firstname} Bienvendio a Apostolica, aquà inicia el camino de tu" }
    ]
    for test in tests {
        let s = test.enc.encode("utf-8", test.src)
        let mutable word_len = 0
        {
            let mutable i = 0
            while i < s.length() {
                if s[i] == ' ' {
                    word_len = 0
                    i += 1
                    continue
                }
                word_len += 1
                if word_len > MAX_ENCODED_WORD_LEN {
                    t.common.errorf("Encode(%q) has more than %d characters: %q", test.src, MAX_ENCODED_WORD_LEN, s)
                }
                i += 1
            }
        }
    }
}

export function test_decode_word(mutable t: &testing::T) {
    let tests: [struct { src: string, exp: string, has_err: boolean }] = [
        struct { src: string, exp: string, has_err: boolean } { src: "=?UTF-8?Q?=C2=A1Hola,_se=C3=B1or!?=", exp: "¡Hola, señor!", has_err: false },
        struct { src: string, exp: string, has_err: boolean } { src: "=?UTF-8?Q?Fran=C3=A7ois-J=C3=A9r=C3=B4me?=", exp: "François-Jérôme", has_err: false },
        struct { src: string, exp: string, has_err: boolean } { src: "=?UTF-8?q?ascii?=", exp: "ascii", has_err: false },
        struct { src: string, exp: string, has_err: boolean } { src: "=?utf-8?B?QW5kcsOp?=", exp: "André", has_err: false },
        struct { src: string, exp: string, has_err: boolean } { src: "=?ISO-8859-1?Q?Rapha=EBl_Dupont?=", exp: "Raphaël Dupont", has_err: false },
        struct { src: string, exp: string, has_err: boolean } { src: "=?utf-8?b?IkFudG9uaW8gSm9zw6kiIDxqb3NlQGV4YW1wbGUub3JnPg==?=", exp: "\"Antonio José\" <jose@example.org>", has_err: false },
        struct { src: string, exp: string, has_err: boolean } { src: "=?UTF-8?A?Test?=", exp: "", has_err: true },
        struct { src: string, exp: string, has_err: boolean } { src: "=?UTF-8?Q?A=B?=", exp: "", has_err: true },
        struct { src: string, exp: string, has_err: boolean } { src: "=?UTF-8?Q?=A?=", exp: "", has_err: true },
        struct { src: string, exp: string, has_err: boolean } { src: "=?UTF-8?A?A?=", exp: "", has_err: true },
        struct { src: string, exp: string, has_err: boolean } { src: "=????=", exp: "", has_err: true },
        struct { src: string, exp: string, has_err: boolean } { src: "=?UTF-8???=", exp: "", has_err: true },
        struct { src: string, exp: string, has_err: boolean } { src: "=?UTF-8?Q??=", exp: "", has_err: false }
    ]
    for test in tests {
        let mutable dec = &WordDecoder {}
        let (s, err) = dec.decode(test.src)
        if test.has_err and err == nil {
            t.common.errorf("Decode(%q) should return an error", test.src)
            continue
        }
        if not test.has_err and err != nil {
            t.common.errorf("Decode(%q): %v", test.src, err)
            continue
        }
        if s != test.exp {
            t.common.errorf("Decode(%q) = %q, want %q", test.src, s, test.exp)
        }
    }
}

export function test_decode_header(mutable t: &testing::T) {
    let tests: [struct { src: string, exp: string }] = [
        struct { src: string, exp: string } { src: "=?UTF-8?Q?=C2=A1Hola,_se=C3=B1or!?=", exp: "¡Hola, señor!" },
        struct { src: string, exp: string } { src: "=?UTF-8?Q?Fran=C3=A7ois-J=C3=A9r=C3=B4me?=", exp: "François-Jérôme" },
        struct { src: string, exp: string } { src: "=?UTF-8?q?ascii?=", exp: "ascii" },
        struct { src: string, exp: string } { src: "=?utf-8?B?QW5kcsOp?=", exp: "André" },
        struct { src: string, exp: string } { src: "=?ISO-8859-1?Q?Rapha=EBl_Dupont?=", exp: "Raphaël Dupont" },
        struct { src: string, exp: string } { src: "Jean", exp: "Jean" },
        struct { src: string, exp: string } { src: "=?utf-8?b?IkFudG9uaW8gSm9zw6kiIDxqb3NlQGV4YW1wbGUub3JnPg==?=", exp: "\"Antonio José\" <jose@example.org>" },
        struct { src: string, exp: string } { src: "=?UTF-8?A?Test?=", exp: "=?UTF-8?A?Test?=" },
        struct { src: string, exp: string } { src: "=?UTF-8?Q?A=B?=", exp: "=?UTF-8?Q?A=B?=" },
        struct { src: string, exp: string } { src: "=?UTF-8?Q?=A?=", exp: "=?UTF-8?Q?=A?=" },
        struct { src: string, exp: string } { src: "=?UTF-8?A?A?=", exp: "=?UTF-8?A?A?=" },
        struct { src: string, exp: string } { src: "=?", exp: "=?" },
        struct { src: string, exp: string } { src: "=?UTF-8?", exp: "=?UTF-8?" },
        struct { src: string, exp: string } { src: "=?UTF-8?=", exp: "=?UTF-8?=" },
        struct { src: string, exp: string } { src: "=?UTF-8?Q", exp: "=?UTF-8?Q" },
        struct { src: string, exp: string } { src: "=?UTF-8?Q?", exp: "=?UTF-8?Q?" },
        struct { src: string, exp: string } { src: "=?UTF-8?Q?=", exp: "=?UTF-8?Q?=" },
        struct { src: string, exp: string } { src: "=?UTF-8?Q?A", exp: "=?UTF-8?Q?A" },
        struct { src: string, exp: string } { src: "=?UTF-8?Q?A?", exp: "=?UTF-8?Q?A?" },
        struct { src: string, exp: string } { src: "=?ISO-8859-1?Q?a?=", exp: "a" },
        struct { src: string, exp: string } { src: "=?ISO-8859-1?Q?a?= b", exp: "a b" },
        struct { src: string, exp: string } { src: "=?ISO-8859-1?Q?a?= =?ISO-8859-1?Q?b?=", exp: "ab" },
        struct { src: string, exp: string } { src: "=?ISO-8859-1?Q?a?=  =?ISO-8859-1?Q?b?=", exp: "ab" },
        struct { src: string, exp: string } { src: "=?ISO-8859-1?Q?a?= \r\n\t =?ISO-8859-1?Q?b?=", exp: "ab" },
        struct { src: string, exp: string } { src: "=?ISO-8859-1?Q?a_b?=", exp: "a b" },
        struct { src: string, exp: string } { src: "=?UTF-8?b?garbage?= =?UTF-8?b?QW5kcsOp?= =?UTF-8?b?garbage?=", exp: "=?UTF-8?b?garbage?= André =?UTF-8?b?garbage?=" },
        struct { src: string, exp: string } { src: "=?UTF-8?b?QW5kcsOp", exp: "=?UTF-8?b?QW5kcsOp" },
        struct { src: string, exp: string } { src: "=?UTF-8?x?y?=?UTF-8?x?y=?", exp: "=?UTF-8?x?y?=?UTF-8?x?y=?" }
    ]
    for test in tests {
        let mutable dec = &WordDecoder {}
        let (s, err) = dec.decode_header(test.src)
        if err != nil {
            t.common.errorf("DecodeHeader(%q): %v", test.src, err)
        }
        if s != test.exp {
            t.common.errorf("DecodeHeader(%q) = %q, want %q", test.src, s, test.exp)
        }
    }
}

export function test_charset_decoder(mutable t: &testing::T) {
    let tests: [struct { src: string, want: string, charsets: [string], content: [string] }] = [struct { src: string, want: string, charsets: [string], content: [string] } {
        src: "=?utf-8?b?Q2Fmw6k=?=",
        want: "Café",
        charsets: nil,
        content: nil,
    }, struct { src: string, want: string, charsets: [string], content: [string] } {
        src: "=?ISO-8859-1?Q?caf=E9?=",
        want: "café",
        charsets: nil,
        content: nil,
    }, struct { src: string, want: string, charsets: [string], content: [string] } {
        src: "=?US-ASCII?Q?foo_bar?=",
        want: "foo bar",
        charsets: nil,
        content: nil,
    }, struct { src: string, want: string, charsets: [string], content: [string] } {
        src: "=?utf-8?Q?=?=",
        want: "=?utf-8?Q?=?=",
        charsets: nil,
        content: nil,
    }, struct { src: string, want: string, charsets: [string], content: [string] } {
        src: "=?utf-8?Q?=A?=",
        want: "=?utf-8?Q?=A?=",
        charsets: nil,
        content: nil,
    }, struct { src: string, want: string, charsets: [string], content: [string] } {
        src: "=?ISO-8859-15?Q?f=F5=F6?=  =?windows-1252?Q?b=E0r?=",
        want: "f\xf5\xf6b\xe0r",
        charsets: ["iso-8859-15", "windows-1252"],
        content: ["f\xf5\xf6", "b\xe0r"],
    }]
    for test in tests {
        let mutable i = 0
        let mutable dec = &WordDecoder { charset_reader: function(charset: string, input: io::Reader) -> (io::Reader, Error) {
            if charset != test.charsets[i] {
                t.common.errorf("DecodeHeader(%q), got charset %q, want %q", test.src, charset, test.charsets[i])
            }
            let (content, err) = io::read_all(input)
            if err != nil {
                t.common.errorf("DecodeHeader(%q), error in reader: %v", test.src, err)
            }
            let got = content as string
            if got != test.content[i] {
                t.common.errorf("DecodeHeader(%q), got content %q, want %q", test.src, got, test.content[i])
            }
            i += 1
            return (strings::new_reader(got), nil)
        } }
        let (got, err) = dec.decode_header(test.src)
        if err != nil {
            t.common.errorf("DecodeHeader(%q): %v", test.src, err)
        }
        if got != test.want {
            t.common.errorf("DecodeHeader(%q) = %q, want %q", test.src, got, test.want)
        }
    }
}

export function test_charset_decoder_error(mutable t: &testing::T) {
    let mutable dec = &WordDecoder { charset_reader: function(charset: string, input: io::Reader) -> (io::Reader, Error) {
        return (nil, errors::new("Test error"))
    } }
    {
        let (_, err) = dec.decode_header("=?charset?Q?foo?=")
        if err == nil {
            t.common.error("DecodeHeader should return an error")
        }
    }
}

export function benchmark_q_encode_word(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            Q_ENCODING.encode("UTF-8", "¡Hola, señor!")
            i += 1
        }
    }
}

export function benchmark_q_decode_word(b: &testing::B) {
    let mutable dec = &WordDecoder {}
    {
        let mutable i = 0
        while i < b.n {
            dec.decode("=?utf-8?q?=C2=A1Hola,_se=C3=B1or!?=")
            i += 1
        }
    }
}

export function benchmark_q_decode_header(b: &testing::B) {
    let mutable dec = &WordDecoder {}
    {
        let mutable i = 0
        while i < b.n {
            dec.decode_header("=?utf-8?q?=C2=A1Hola,_se=C3=B1or!?=")
            i += 1
        }
    }
}
