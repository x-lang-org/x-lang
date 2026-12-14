// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore

// Translated from go1.27.5 src/net/url/gen_encoding_table.go
module main

import bytes
import embed as _
import fmt
import go.format
import io
import log
import maps
import os
import slices
import strconv
import strings

// We embed this source file in the resulting code-generation program in order
// to extract the definitions of the encoding type and constants from it and
// include them in the generated file.
//go:embed gen_encoding_table.go
let mutable gen_source: string = ""

const FILENAME = "encoding_table.go"

function main() {
    let mutable out = bytes::Buffer {}
    fmt::fprintln(&out, "// Code generated from gen_encoding_table.go using 'go generate'; DO NOT EDIT.")
    fmt::fprintln(&out)
    fmt::fprintln(&out, "// Copyright 2025 The Go Authors. All rights reserved.")
    fmt::fprintln(&out, "// Use of this source code is governed by a BSD-style")
    fmt::fprintln(&out, "// license that can be found in the LICENSE file.")
    fmt::fprintln(&out)
    fmt::fprintln(&out, "package url")
    fmt::fprintln(&out)
    generate_enc(&out, gen_source)
    generate_table(&out)
    let (formatted, mutable err) = format::source(out.bytes())
    if err != nil {
        log::fatal("format:", err)
    }
    err = os::write_file(FILENAME, formatted, 0o644)
    if err != nil {
        log::fatal("WriteFile:", err)
    }
}

function generate_enc(w: io::Writer, src: string) {
    let mutable write_line: boolean = false
    for line in strings::lines(src) {
        if strings::has_prefix(line, "// START encoding") {
            write_line = true
            continue
        }
        if strings::has_prefix(line, "// END encoding") {
            return
        }
        if write_line {
            fmt::fprint(w, line)
        }
    }
}

function generate_table(w: io::Writer) {
    fmt::fprintln(w, "var table = [256]encoding{")
    let sorted_encs = slices::sorted(maps::keys(enc_names))
    slices::reverse(sorted_encs)
    for i in 0..<256 {
        let c = i as byte
        let mutable line_buf = bytes::Buffer {}
        line_buf.write_string(strconv::quote_rune(c as character))
        line_buf.write_byte(':')
        let mutable blank_val = true
        if ishex(c) {
            line_buf.write_string("hexChar")
            blank_val = false
        }
        for enc in sorted_encs {
            if not should_escape(c, enc) {
                if not blank_val {
                    line_buf.write_byte('|')
                }
                let name = enc_names[enc]
                line_buf.write_string(name)
                blank_val = false
            }
        }
        if not blank_val {
            line_buf.write_string(",\n")
            w.write(line_buf.bytes())
        }
    }
    fmt::fprintln(w, "}")
}

// START encoding (keep this marker comment in sync with genEnc)
type Encoding = uint8

const ENCODE_PATH: Encoding = 1

const ENCODE_PATH_SEGMENT: Encoding = 2

const ENCODE_HOST: Encoding = 4

const ENCODE_ZONE: Encoding = 8

const ENCODE_USER_PASSWORD: Encoding = 16

const ENCODE_QUERY_COMPONENT: Encoding = 32

const ENCODE_FRAGMENT: Encoding = 64

// HEX_CHAR is actually NOT an encoding mode, but there are only seven
// encoding modes. We might as well abuse the otherwise unused most
// significant bit in uint8 to indicate whether a character is
// hexadecimal.
const HEX_CHAR: Encoding = 128

// Keep this in sync with the definitions of encoding mode constants.
let enc_names = {
    ENCODE_PATH: "encodePath",
    ENCODE_PATH_SEGMENT: "encodePathSegment",
    ENCODE_HOST: "encodeHost",
    ENCODE_ZONE: "encodeZone",
    ENCODE_USER_PASSWORD: "encodeUserPassword",
    ENCODE_QUERY_COMPONENT: "encodeQueryComponent",
    ENCODE_FRAGMENT: "encodeFragment",
}

// Return true if the specified character should be escaped when
// appearing in a URL string, according to RFC 3986.
// Please be informed that for now shouldEscape does not check all
// reserved characters correctly. See golang.org/issue/5684.
function should_escape(c: byte, mode: Encoding) -> boolean {
    if ('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z') or ('0' <= c and c <= '9') {
        return false
    }
    if mode == ENCODE_HOST or mode == ENCODE_ZONE {
        when c is {
            '!' | '$' | '&' | '\'' | '(' | ')' | '*' | '+' | ',' | ';' | '=' | ':' | '[' | ']' | '<' | '>' | '"' => {
                return false
            }
        }
    }
    when c is {
        '-' | '_' | '.' | '~' => {
            return false
        }
        '$' | '&' | '+' | ',' | '/' | ':' | ';' | '=' | '?' | '@' => {
            when mode is {
                ENCODE_PATH => {
                    return c == '?'
                }
                ENCODE_PATH_SEGMENT => {
                    return c == '/' or c == ';' or c == ',' or c == '?'
                }
                ENCODE_USER_PASSWORD => {
                    return c == '@' or c == '/' or c == '?' or c == ':'
                }
                ENCODE_QUERY_COMPONENT => {
                    return true
                }
                ENCODE_FRAGMENT => {
                    return false
                }
            }
        }
    }
    if mode == ENCODE_FRAGMENT {
        when c is {
            '!' | '(' | ')' | '*' => {
                return false
            }
        }
    }
    return true
}

function ishex(c: byte) -> boolean {
    return ('0' <= c and c <= '9') or ('a' <= c and c <= 'f') or ('A' <= c and c <= 'F')
}
