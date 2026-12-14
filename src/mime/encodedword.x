// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/encodedword.go
module mime

import bytes
import encoding.base64
import errors
import fmt
import io
import strings
import unicode
import unicode.utf8

// A WordEncoder is an RFC 2047 encoded-word encoder.
export type WordEncoder = byte

// B_ENCODING represents Base64 encoding scheme as defined by RFC 2045.
export const B_ENCODING = 'b' as WordEncoder

// Q_ENCODING represents the Q-encoding scheme as defined by RFC 2047.
export const Q_ENCODING = 'q' as WordEncoder

let err_invalid_word = errors::new("mime: invalid RFC 2047 encoded-word")

// WordEncoder.encode returns the encoded-word form of s. If s is ASCII without special
// characters, it is returned unchanged. The provided charset is the IANA
// charset name of s. It is case insensitive.
export function (e: WordEncoder).encode(charset: string, s: string) -> string {
    if not needs_encoding(s) {
        return s
    }
    return e.encode_word(charset, s)
}

function needs_encoding(s: string) -> boolean {
    for b in s {
        if (b < ' ' or b > '~') and b != '\t' {
            return true
        }
    }
    return false
}

// WordEncoder.encode_word encodes a string into an encoded-word.
function (e: WordEncoder).encode_word(charset: string, s: string) -> string {
    let mutable buf = strings::Builder {}
    buf.grow(48)
    e.open_word(&buf, charset)
    if e == B_ENCODING {
        e.b_encode(&buf, charset, s)
    } else {
        e.q_encode(&buf, charset, s)
    }
    close_word(&buf)
    return buf.string()
}

// The maximum length of an encoded-word is 75 characters.
// See RFC 2047, section 2.
const MAX_ENCODED_WORD_LEN = 75

// MAX_CONTENT_LEN is how much content can be encoded, ignoring the header and
// 2-byte footer.
const MAX_CONTENT_LEN = MAX_ENCODED_WORD_LEN - "=?UTF-8?q?".length() - "?=".length()

let max_base64_len = base64::std_encoding.decoded_len(MAX_CONTENT_LEN)

// WordEncoder.b_encode encodes s using base64 encoding and writes it to buf.
function (e: WordEncoder).b_encode(buf: &strings::Builder, charset: string, s: string) {
    let w = base64::new_encoder(base64::std_encoding, buf)
    if not is_utf8(charset) or base64::std_encoding.encoded_len(s.length()) <= MAX_CONTENT_LEN {
        io::write_string(w, s)
        w.close()
        return
    }
    let mutable current_len: integer = 0
    let mutable last: integer = 0
    let mutable rune_len: integer = 0
    {
        let mutable i = 0
        while i < s.length() {
            (_, rune_len) = utf8::decode_rune_in_string(s[i..])
            if current_len + rune_len <= max_base64_len {
                current_len += rune_len
            } else {
                io::write_string(w, s[last..<i])
                w.close()
                e.split_word(buf, charset)
                last = i
                current_len = rune_len
            }
            i += rune_len
        }
    }
    io::write_string(w, s[last..])
    w.close()
}

// WordEncoder.q_encode encodes s using Q encoding and writes it to buf. It splits the
// encoded-words when necessary.
function (e: WordEncoder).q_encode(buf: &strings::Builder, charset: string, s: string) {
    if not is_utf8(charset) {
        write_q_string(buf, s)
        return
    }
    let mutable current_len: integer = 0
    let mutable rune_len: integer = 0
    {
        let mutable i = 0
        while i < s.length() {
            let b = s[i]
            let mutable enc_len: integer = 0
            if b >= ' ' and b <= '~' and b != '=' and b != '?' and b != '_' {
                (rune_len, enc_len) = (1, 1)
            } else {
                (_, rune_len) = utf8::decode_rune_in_string(s[i..])
                enc_len = 3 * rune_len
            }
            if current_len + enc_len > MAX_CONTENT_LEN {
                e.split_word(buf, charset)
                current_len = 0
            }
            write_q_string(buf, s[i..<i + rune_len])
            current_len += enc_len
            i += rune_len
        }
    }
}

// write_q_string encodes s using Q encoding and writes it to buf.
function write_q_string(mutable buf: &strings::Builder, s: string) {
    {
        let mutable i = 0
        while i < s.length() {
            {
                let b = s[i]
                when {
                    b == ' ' => {
                        buf.write_byte('_')
                    }
                    b >= '!' and b <= '~' and b != '=' and b != '?' and b != '_' => {
                        buf.write_byte(b)
                    }
                    _ => {
                        buf.write_byte('=')
                        buf.write_byte(UPPERHEX[b >> 4])
                        buf.write_byte(UPPERHEX[b & 0x0f])
                    }
                }
            }
            i += 1
        }
    }
}

// WordEncoder.open_word writes the beginning of an encoded-word into buf.
function (e: WordEncoder).open_word(mutable buf: &strings::Builder, charset: string) {
    buf.write_string("=?")
    buf.write_string(charset)
    buf.write_byte('?')
    buf.write_byte(e as byte)
    buf.write_byte('?')
}

// close_word writes the end of an encoded-word into buf.
function close_word(mutable buf: &strings::Builder) {
    buf.write_string("?=")
}

// WordEncoder.split_word closes the current encoded-word and opens a new one.
function (e: WordEncoder).split_word(mutable buf: &strings::Builder, charset: string) {
    close_word(buf)
    buf.write_byte(' ')
    e.open_word(buf, charset)
}

function is_utf8(charset: string) -> boolean {
    return strings::equal_fold(charset, "UTF-8")
}

const UPPERHEX = "0123456789ABCDEF"

// A WordDecoder decodes MIME headers containing RFC 2047 encoded-words.
export struct WordDecoder {
    export charset_reader: (string, io::Reader) -> (io::Reader, Error),
}

// WordDecoder.decode decodes an RFC 2047 encoded-word.
export function (mutable d: &WordDecoder).decode(mutable word: string) -> (string, Error) {
    if word.length() < 8 or not strings::has_prefix(word, "=?") or not strings::has_suffix(word, "?=") or strings::count(word, "?") != 4 {
        return ("", err_invalid_word)
    }
    word = word[2..<word.length() - 2]
    let (charset, mutable text, _) = strings::cut(word, "?")
    if charset == "" {
        return ("", err_invalid_word)
    }
    let mutable encoding: string = ""
    (encoding, text, _) = strings::cut(text, "?")
    if encoding.length() != 1 {
        return ("", err_invalid_word)
    }
    let (content, err) = decode(encoding[0], text)
    if err != nil {
        return ("", err)
    }
    let mutable buf = strings::Builder {}
    {
        let err = d.convert(&buf, charset, content)
        if err != nil {
            return ("", err)
        }
    }
    return (buf.string(), nil)
}

// WordDecoder.decode_header decodes all encoded-words of the given string. It returns an
// error if and only if `WordDecoder.charset_reader` of d returns an error.
export function (mutable d: &WordDecoder).decode_header(mutable header: string) -> (string, Error) {
    let i = strings::index(header, "=?")
    if i == -1 {
        return (header, nil)
    }
    let mutable buf = strings::Builder {}
    buf.write_string(header[..<i])
    header = header[i..]
    let mutable between_words = false
    loop {
        let start = strings::index(header, "=?")
        if start == -1 {
            break
        }
        let mutable cur = start + "=?".length()
        let i = strings::index(header[cur..], "?")
        if i == -1 {
            break
        }
        let charset = header[cur..<cur + i]
        cur += i + "?".length()
        if header.length() < cur + "Q??=".length() {
            break
        }
        let encoding = header[cur]
        cur += 1
        if header[cur] != '?' {
            break
        }
        cur += 1
        let j = strings::index(header[cur..], "?=")
        if j == -1 {
            break
        }
        let text = header[cur..<cur + j]
        let end = cur + j + "?=".length()
        let (content, err) = decode(encoding, text)
        if err != nil {
            between_words = false
            buf.write_string(header[..<end])
            header = header[end..]
            continue
        }
        if start > 0 and (not between_words or has_non_whitespace(header[..<start])) {
            buf.write_string(header[..<start])
        }
        {
            let err = d.convert(&buf, charset, content)
            if err != nil {
                return ("", err)
            }
        }
        header = header[end..]
        between_words = true
    }
    if header.length() > 0 {
        buf.write_string(header)
    }
    return (buf.string(), nil)
}

function decode(encoding: byte, text: string) -> ([byte], Error) {
    when encoding is {
        'B' | 'b' => {
            return base64::std_encoding.decode_string(text)
        }
        'Q' | 'q' => {
            return q_decode(text)
        }
        _ => {
            return (nil, err_invalid_word)
        }
    }
}

function (d: &WordDecoder).convert(mutable buf: &strings::Builder, charset: string, content: [byte]) -> Error {
    when {
        strings::equal_fold("utf-8", charset) => {
            buf.write(content)
        }
        strings::equal_fold("iso-8859-1", charset) => {
            for c in content {
                buf.write_rune(c as character)
            }
        }
        strings::equal_fold("us-ascii", charset) => {
            for c in content {
                if c >= utf8::RUNE_SELF {
                    buf.write_rune(unicode::REPLACEMENT_CHAR)
                } else {
                    buf.write_byte(c)
                }
            }
        }
        _ => {
            if d.charset_reader == nil {
                return fmt::errorf("mime: unhandled charset %q", charset)
            }
            let (r, mutable err) = d.charset_reader(strings::to_lower(charset), bytes::new_reader(content))
            if err != nil {
                return err
            }
            {
                (_, err) = io::copy(buf, r)
                if err != nil {
                    return err
                }
            }
        }
    }
    return nil
}

// has_non_whitespace reports whether s (assumed to be ASCII) contains at least
// one byte of non-whitespace.
function has_non_whitespace(s: string) -> boolean {
    for b in s {
        when b is {
            ' ' | '\t' | '\n' | '\r' => {
            }
            _ => {
                return true
            }
        }
    }
    return false
}

// q_decode decodes a Q encoded string.
function q_decode(s: string) -> ([byte], Error) {
    let mutable dec = ([byte])::with_length(s.length())
    let mutable n = 0
    {
        let mutable i = 0
        while i < s.length() {
            {
                let c = s[i]
                when {
                    c == '_' => {
                        dec[n] = ' '
                    }
                    c == '=' => {
                        if i + 2 >= s.length() {
                            return (nil, err_invalid_word)
                        }
                        let (b, err) = read_hex_byte(s[i + 1], s[i + 2])
                        if err != nil {
                            return (nil, err)
                        }
                        dec[n] = b
                        i += 2
                    }
                    (c <= '~' and c >= ' ') or c == '\n' or c == '\r' or c == '\t' => {
                        dec[n] = c
                    }
                    _ => {
                        return (nil, err_invalid_word)
                    }
                }
            }
            n += 1
            i += 1
        }
    }
    return (dec[..<n], nil)
}

// read_hex_byte returns the byte from its quoted-printable representation.
function read_hex_byte(a: byte, b: byte) -> (byte, Error) {
    let mutable hb: byte = 0
    let mutable lb: byte = 0
    let mutable err: Error = nil
    {
        (hb, err) = from_hex(a)
        if err != nil {
            return (0, err)
        }
    }
    {
        (lb, err) = from_hex(b)
        if err != nil {
            return (0, err)
        }
    }
    return ((hb << 4) | lb, nil)
}

function from_hex(b: byte) -> (byte, Error) {
    when {
        b >= '0' and b <= '9' => {
            return (b - '0', nil)
        }
        b >= 'A' and b <= 'F' => {
            return (b - 'A' + 10, nil)
        }
        b >= 'a' and b <= 'f' => {
            return (b - 'a' + 10, nil)
        }
    }
    return (0, fmt::errorf("mime: invalid hex byte %#02x", b))
}
