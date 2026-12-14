// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Code copied from x/net/http/httpguts/httplex.go

// Translated from go1.27.5 src/cmd/go/internal/auth/httputils.go
module auth

let is_token_table: [boolean; 256] = [
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, true, false, true, true, true, true, true,
    false, false, true, true, false, true, true, false, true, true, true, true, true, true,
    true, true, true, true, false, false, false, false, false, false, false, true, true, true,
    true, true, true, true, true, true, true, true, true, true, true, true, true, true, true,
    true, true, true, true, true, true, true, true, false, false, false, true, true, true,
    true, true, true, true, true, true, true, true, true, true, true, true, true, true, true,
    true, true, true, true, true, true, true, true, true, true, true, false, true, false, true,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false
]

// is_lws reports whether b is linear white space, according
// to http://www.w3.org/Protocols/rfc2616/rfc2616-sec2.html#sec2.2
// LWS            = [CRLF] 1*( SP | HT )
function is_lws(b: byte) -> boolean {
    return b == ' ' or b == '\t'
}

// is_ctl reports whether b is a control byte, according
// to http://www.w3.org/Protocols/rfc2616/rfc2616-sec2.html#sec2.2
// CTL            = <any US-ASCII control character
// (octets 0 - 31) and DEL (127)>
function is_ctl(b: byte) -> boolean {
    const DEL = 0x7f
    return b < ' ' or b == DEL
}

// valid_header_field_name reports whether v is a valid HTTP/1.x header name.
// HTTP/2 imposes the additional restriction that uppercase ASCII
// letters are not allowed.
// RFC 7230 says:
// header-field   = field-name ":" OWS field-value OWS
// field-name     = token
// token          = 1*tchar
// tchar = "!" / "#" / "$" / "%" / "&" / "'" / "*" / "+" / "-" / "." /
// "^" / "_" / "`" / "|" / "~" / DIGIT / ALPHA
function valid_header_field_name(v: string) -> boolean {
    if v.length() == 0 {
        return false
    }
    {
        let mutable i = 0
        while i < v.length() {
            if not is_token_table[v[i]] {
                return false
            }
            i += 1
        }
    }
    return true
}

// valid_header_field_value reports whether v is a valid "field-value" according to
// http://www.w3.org/Protocols/rfc2616/rfc2616-sec4.html#sec4.2 :
// message-header = field-name ":" [ field-value ]
// field-value    = *( field-content | LWS )
// field-content  = <the OCTETs making up the field-value
// and consisting of either *TEXT or combinations
// of token, separators, and quoted-string>
// http://www.w3.org/Protocols/rfc2616/rfc2616-sec2.html#sec2.2 :
// TEXT           = <any OCTET except CTLs,
// but including LWS>
// LWS            = [CRLF] 1*( SP | HT )
// CTL            = <any US-ASCII control character
// (octets 0 - 31) and DEL (127)>
// RFC 7230 says:
// field-value    = *( field-content / obs-fold )
// obj-fold       =  N/A to http2, and deprecated
// field-content  = field-vchar [ 1*( SP / HTAB ) field-vchar ]
// field-vchar    = VCHAR / obs-text
// obs-text       = %x80-FF
// VCHAR          = "any visible [USASCII] character"
// http2 further says: "Similarly, HTTP/2 allows header field values
// that are not valid. While most of the values that can be encoded
// will not alter header field parsing, carriage return (CR, ASCII
// 0xd), line feed (LF, ASCII 0xa), and the zero character (NUL, ASCII
// 0x0) might be exploited by an attacker if they are translated
// verbatim. Any request or response that contains a character not
// permitted in a header field value MUST be treated as malformed
// (Section 8.1.2.6). Valid characters are defined by the
// field-content ABNF rule in Section 3.2 of [RFC7230]."
// This function does not (yet?) properly handle the rejection of
// strings that begin or end with SP or HTAB.
function valid_header_field_value(v: string) -> boolean {
    {
        let mutable i = 0
        while i < v.length() {
            let b = v[i]
            if is_ctl(b) and not is_lws(b) {
                return false
            }
            i += 1
        }
    }
    return true
}
