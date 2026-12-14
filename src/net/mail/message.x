// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package mail implements parsing of mail messages.
// 
// For the most part, this package follows the syntax as specified by RFC 5322 and
// extended by RFC 6532.
// Notable divergences:
// - Obsolete address formats are not parsed, including addresses with
// embedded route information.
// - The full range of spacing (the CFWS syntax element) is not supported,
// such as breaking addresses across lines.
// - No unicode normalization is performed.
// - A leading From line is permitted, as in mbox format (RFC 4155).
// 

// Translated from go1.27.5 src/net/mail/message.go
module mail

import bufio
import errors
import fmt
import io
import log
import mime
import net
import net.textproto
import strings
import sync
import time
import unicode.utf8

let debug = false as DebugT

type DebugT = boolean

export function (d: DebugT).printf(format: string, args: [any]...) {
    if d {
        log::printf(format, args...)
    }
}

// A Message represents a parsed mail message.
export struct Message {
    export header: Header,
    export body: io::Reader,
}

// read_message reads a message from r.
// The headers are parsed, and the body of the message will be available
// for reading from msg.Body.
export function read_message(r: io::Reader) -> (&Message, Error) {
    let mutable err: Error = nil
    let tp = textproto::new_reader(bufio::new_reader(r))
    let mutable hdr: {string: [string]} = nil
    (hdr, err) = read_header(tp)
    if err != nil and (err != io::eof or hdr.length() == 0) {
        return (nil, err)
    }
    return (&Message { header: hdr as Header, body: tp.r }, nil)
}

// read_header reads the message headers from r.
// This is like textproto.ReadMIMEHeader, but doesn't validate.
// The fix for issue #53188 tightened up net/textproto to enforce
// restrictions of RFC 7230.
// This package implements RFC 5322, which does not have those restrictions.
// This function copies the relevant code from net/textproto,
// simplified for RFC 5322.
function read_header(mutable r: &textproto::Reader) -> ({string: [string]}, Error) {
    let mutable m = ({string: [string]})::new()
    {
        let (buf, err) = r.r.peek(1)
        if err == nil and (buf[0] == ' ' or buf[0] == '\t') {
            let (line, err) = r.read_line()
            if err != nil {
                return (m, err)
            }
            return (m, fmt::errorf("malformed initial line: %q", line))
        }
    }
    loop {
        let (kv, err) = r.read_continued_line()
        if kv == "" {
            return (m, err)
        }
        let (k, v, ok) = strings::cut(kv, ":")
        if not ok {
            return (m, fmt::errorf("malformed header line: %q", kv))
        }
        let key = textproto::canonical_mime_header_key(k)
        if key == "" {
            continue
        }
        let value = strings::trim_left(v, " \t")
        m[key] = m[key].appending(value)
        if err != nil {
            return (m, err)
        }
    }
}

// Layouts suitable for passing to time.Parse.
// These are tried in order.
let date_layouts = sync::once_value(function() -> [string] {
    let dows = ([string; 2]) { "", "Mon, " }
    let days = ([string; 2]) { "2", "02" }
    let years = ([string; 2]) { "2006", "06" }
    let seconds = ([string; 2]) { ":05", "" }
    let zones = ([string; 3]) { "-0700", "MST", "UT" }
    let total = dows.length() * days.length() * years.length() * seconds.length() * zones.length()
    let mutable layouts = ([string])::with_capacity(total)
    for dow in dows {
        for day in days {
            for year in years {
                for second in seconds {
                    for zone in zones {
                        let s = dow + day + " Jan " + year + " 15:04" + second + " " + zone
                        layouts = layouts.appending(s)
                    }
                }
            }
        }
    }
    return layouts
})

// parse_date parses an RFC 5322 date string.
export function parse_date(mutable date: string) -> (time::Time, Error) {
    date = strings::replace_all(date, "\r\n", "")
    if strings::contains(date, "\r") {
        return (time::Time {}, errors::new("mail: header has a CR without LF"))
    }
    let mutable p = AddrParser { s: date, dec: nil }
    p.skip_space()
    {
        let ind = strings::index_any(p.s, "+-")
        if ind != -1 and p.s.length() >= ind + 5 {
            date = p.s[..<ind + 5]
            p.s = p.s[ind + 5..]
        } else {
            let mutable ind = strings::index(p.s, "T")
            if ind == 0 {
                ind = strings::index(p.s[1..], "T")
                if ind != -1 {
                    ind += 1
                }
            }
            if ind != -1 and p.s.length() >= ind + 5 {
                date = p.s[..<ind + 1]
                p.s = p.s[ind + 1..]
            }
        }
    }
    if not p.skip_cfws() {
        return (time::Time {}, errors::new("mail: misformatted parenthetical comment"))
    }
    for layout in date_layouts() {
        let (t, err) = time::parse(layout, date)
        if err == nil {
            return (t, nil)
        }
    }
    return (time::Time {}, errors::new("mail: header could not be parsed"))
}

// A Header represents the key-value pairs in a mail message header.
export type Header = {string: [string]}

// Header.get gets the first value associated with the given key.
// It is case insensitive; CanonicalMIMEHeaderKey is used
// to canonicalize the provided key.
// If there are no values associated with the key, Get returns "".
// To access multiple values of a key, or to use non-canonical keys,
// access the map directly.
export function (h: Header).get(key: string) -> string {
    return (h as textproto::MIMEHeader).get(key)
}

export let err_header_not_present = errors::new("mail: header not in message")

// Header.date parses the Date header field.
export function (h: Header).date() -> (time::Time, Error) {
    let hdr = h.get("Date")
    if hdr == "" {
        return (time::Time {}, err_header_not_present)
    }
    return parse_date(hdr)
}

// Header.address_list parses the named header field as a list of addresses.
export function (h: Header).address_list(key: string) -> ([&Address], Error) {
    let hdr = h.get(key)
    if hdr == "" {
        return (nil, err_header_not_present)
    }
    return parse_address_list(hdr)
}

// Address represents a single mail address.
// An address such as "Barry Gibbs <bg@example.com>" is represented
// as Address{Name: "Barry Gibbs", Address: "bg@example.com"}.
export struct Address {
    export name: string,
    export address: string,
}

// parse_address parses a single RFC 5322 address, e.g. "Barry Gibbs <bg@example.com>"
export function parse_address(address: string) -> (&Address, Error) {
    return (&AddrParser { s: address }).parse_single_address()
}

// parse_address_list parses the given string as a list of addresses.
export function parse_address_list(list: string) -> ([&Address], Error) {
    return (&AddrParser { s: list }).parse_address_list()
}

// An AddressParser is an RFC 5322 address parser.
export struct AddressParser {
    export word_decoder: &mime::WordDecoder,
}

// AddressParser.parse parses a single RFC 5322 address of the
// form "Gogh Fir <gf@example.com>" or "foo@example.com".
export function (p: &AddressParser).parse(address: string) -> (&Address, Error) {
    return (&AddrParser { s: address, dec: p.word_decoder }).parse_single_address()
}

// AddressParser.parse_list parses the given string as a list of comma-separated addresses
// of the form "Gogh Fir <gf@example.com>" or "foo@example.com".
export function (p: &AddressParser).parse_list(list: string) -> ([&Address], Error) {
    return (&AddrParser { s: list, dec: p.word_decoder }).parse_address_list()
}

// Address.string formats the address as a valid RFC 5322 address.
// If the address's name contains non-ASCII characters
// the name will be rendered according to RFC 2047.
export function (a: &Address).string() -> string {
    let at = strings::last_index(a.address, "@")
    let mutable local: string = ""
    let mutable domain: string = ""
    if at < 0 {
        local = a.address
    } else {
        (local, domain) = (a.address[..<at], a.address[at + 1..])
    }
    let mutable quote_local = false
    for (i, r) in local {
        if is_atext(r, false) {
            continue
        }
        if r == '.' {
            if i > 0 and local[i - 1] != '.' and i < local.length() - 1 {
                continue
            }
        }
        quote_local = true
        break
    }
    if quote_local {
        local = quote_string(local)
    }
    let s = "<" + local + "@" + domain + ">"
    if a.name == "" {
        return s
    }
    let mutable all_printable = true
    for r in a.name {
        if (not is_vchar(r) and not is_wsp(r)) or is_multibyte(r) {
            all_printable = false
            break
        }
    }
    if all_printable {
        return quote_string(a.name) + " " + s
    }
    if strings::contains_any(a.name, "\"#$%&'(),.:;<>@[]^`{|}~") {
        return mime::B_ENCODING.encode("utf-8", a.name) + " " + s
    }
    return mime::Q_ENCODING.encode("utf-8", a.name) + " " + s
}

struct AddrParser {
    s: string,
    dec: &mime::WordDecoder,
}

function (mutable p: &AddrParser).parse_address_list() -> ([&Address], Error) {
    let mutable list: [&Address] = nil
    loop {
        p.skip_space()
        if p.consume(',') {
            continue
        }
        let (addrs, err) = p.parse_address(true)
        if err != nil {
            return (nil, err)
        }
        list = list.extend(addrs)
        if not p.skip_cfws() {
            return (nil, errors::new("mail: misformatted parenthetical comment"))
        }
        if p.empty() {
            break
        }
        if p.peek() != ',' {
            return (nil, errors::new("mail: expected comma"))
        }
        while p.consume(',') {
            p.skip_space()
        }
        if p.empty() {
            break
        }
    }
    return (list, nil)
}

function (mutable p: &AddrParser).parse_single_address() -> (&Address, Error) {
    let (addrs, err) = p.parse_address(true)
    if err != nil {
        return (nil, err)
    }
    if not p.skip_cfws() {
        return (nil, errors::new("mail: misformatted parenthetical comment"))
    }
    if not p.empty() {
        return (nil, fmt::errorf("mail: expected single address, got %q", p.s))
    }
    if addrs.length() == 0 {
        return (nil, errors::new("mail: empty group"))
    }
    if addrs.length() > 1 {
        return (nil, errors::new("mail: group with multiple addresses"))
    }
    return (addrs[0], nil)
}

// AddrParser.parse_address parses a single RFC 5322 address at the start of p.
function (mutable p: &AddrParser).parse_address(handle_group: boolean) -> ([&Address], Error) {
    debug.printf("parseAddress: %q", p.s)
    p.skip_space()
    if p.empty() {
        return (nil, errors::new("mail: no address"))
    }
    let (mutable spec, mutable err) = p.consume_addr_spec()
    if err == nil {
        let mutable display_name: string = ""
        p.skip_space()
        if not p.empty() and p.peek() == '(' {
            (display_name, err) = p.consume_display_name_comment()
            if err != nil {
                return (nil, err)
            }
        }
        return ([&Address { name: display_name, address: spec }], err)
    }
    debug.printf("parseAddress: not an addr-spec: %v", err)
    debug.printf("parseAddress: state is now %q", p.s)
    let mutable display_name: string = ""
    if p.peek() != '<' {
        (display_name, err) = p.consume_phrase()
        if err != nil {
            return (nil, err)
        }
    }
    debug.printf("parseAddress: displayName=%q", display_name)
    p.skip_space()
    if handle_group {
        if p.consume(':') {
            return p.consume_group_list()
        }
    }
    if not p.consume('<') {
        let mutable atext = true
        for r in display_name {
            if not is_atext(r, true) {
                atext = false
                break
            }
        }
        if atext {
            return (nil, errors::new("mail: missing '@' or angle-addr"))
        }
        return (nil, errors::new("mail: no angle-addr"))
    }
    (spec, err) = p.consume_addr_spec()
    if err != nil {
        return (nil, err)
    }
    if not p.consume('>') {
        return (nil, errors::new("mail: unclosed angle-addr"))
    }
    debug.printf("parseAddress: spec=%q", spec)
    return ([&Address { name: display_name, address: spec }], nil)
}

function (mutable p: &AddrParser).consume_group_list() -> ([&Address], Error) {
    let mutable group: [&Address] = nil
    p.skip_space()
    if p.consume(';') {
        if not p.skip_cfws() {
            return (nil, errors::new("mail: misformatted parenthetical comment"))
        }
        return (group, nil)
    }
    loop {
        p.skip_space()
        let (addrs, err) = p.parse_address(false)
        if err != nil {
            return (nil, err)
        }
        group = group.extend(addrs)
        if not p.skip_cfws() {
            return (nil, errors::new("mail: misformatted parenthetical comment"))
        }
        if p.consume(';') {
            if not p.skip_cfws() {
                return (nil, errors::new("mail: misformatted parenthetical comment"))
            }
            break
        }
        if not p.consume(',') {
            return (nil, errors::new("mail: expected comma"))
        }
    }
    return (group, nil)
}

// AddrParser.consume_addr_spec parses a single RFC 5322 addr-spec at the start of p.
function (mutable p: &AddrParser).consume_addr_spec() -> (string, Error) {
    let mutable err: Error = nil
    debug.printf("consumeAddrSpec: %q", p.s)
    let orig = *p
    defer function() {
        if err != nil {
            *p = orig
        }
    }()
    let mutable local_part: string = ""
    p.skip_space()
    if p.empty() {
        return ("", errors::new("mail: no addr-spec"))
    }
    if p.peek() == '"' {
        debug.printf("consumeAddrSpec: parsing quoted-string")
        (local_part, err) = p.consume_quoted_string()
        if local_part == "" {
            err = errors::new("mail: empty quoted string in addr-spec")
        }
    } else {
        debug.printf("consumeAddrSpec: parsing dot-atom")
        (local_part, err) = p.consume_atom(true, false)
    }
    if err != nil {
        debug.printf("consumeAddrSpec: failed: %v", err)
        return ("", err)
    }
    if not p.consume('@') {
        return ("", errors::new("mail: missing @ in addr-spec"))
    }
    let mutable domain: string = ""
    p.skip_space()
    if p.empty() {
        return ("", errors::new("mail: no domain in addr-spec"))
    }
    if p.peek() == '[' {
        (domain, err) = p.consume_domain_literal()
        if err != nil {
            return ("", err)
        }
    } else {
        (domain, err) = p.consume_atom(true, false)
        if err != nil {
            return ("", err)
        }
    }
    return (local_part + "@" + domain, nil)
}

// AddrParser.consume_phrase parses the RFC 5322 phrase at the start of p.
function (mutable p: &AddrParser).consume_phrase() -> (string, Error) {
    let mutable phrase: string = ""
    let mutable err: Error = nil
    debug.printf("consumePhrase: [%s]", p.s)
    let mutable words: [string] = nil
    let mutable sb = strings::Builder {}
    loop {
        if words.length() > 0 {
            if not p.skip_cfws() {
                return ("", errors::new("mail: misformatted parenthetical comment"))
            }
        }
        let mutable word: string = ""
        p.skip_space()
        if p.empty() {
            break
        }
        let mutable is_encoded = false
        if p.peek() == '"' {
            (word, err) = p.consume_quoted_string()
        } else {
            (word, err) = p.consume_atom(true, true)
            if err == nil {
                (word, is_encoded, err) = p.decode_rfc2047_word(word)
            }
        }
        if err != nil {
            break
        }
        debug.printf("consumePhrase: consumed %q", word)
        when {
            is_encoded => {
                sb.write_string(word)
            }
            not is_encoded and sb.len() > 0 => {
                words = words.appending(sb.string())
                sb.reset()
                words = words.appending(word)
            }
            _ => {
                words = words.appending(word)
            }
        }
    }
    if sb.len() > 0 {
        words = words.appending(sb.string())
    }
    if err != nil and words.length() == 0 {
        debug.printf("consumePhrase: hit err: %v", err)
        return ("", fmt::errorf("mail: missing word in phrase: %v", err))
    }
    phrase = strings::join(words, " ")
    return (phrase, nil)
}

// AddrParser.consume_quoted_string parses the quoted string at the start of p.
function (mutable p: &AddrParser).consume_quoted_string() -> (string, Error) {
    let mutable i = 1
    let mutable qsb = ([character])::with_capacity(10)
    let mutable escaped = false
    label 'loop:
    loop {
        let (r, size) = utf8::decode_rune_in_string(p.s[i..])
        when {
            size == 0 => {
                return ("", errors::new("mail: unclosed quoted-string"))
            }
            size == 1 and r == utf8::RUNE_ERROR => {
                return ("", fmt::errorf("mail: invalid utf-8 in quoted-string: %q", p.s))
            }
            escaped => {
                if not is_vchar(r) and not is_wsp(r) {
                    return ("", fmt::errorf("mail: bad character in quoted-string: %q", r))
                }
                qsb = qsb.appending(r)
                escaped = false
            }
            is_qtext(r) or is_wsp(r) => {
                qsb = qsb.appending(r)
            }
            r == '"' => {
                break 'loop
            }
            r == '\\' => {
                escaped = true
            }
            _ => {
                return ("", fmt::errorf("mail: bad character in quoted-string: %q", r))
            }
        }
        i += size
    }
    p.s = p.s[i + 1..]
    return (qsb as string, nil)
}

// AddrParser.consume_atom parses an RFC 5322 atom at the start of p.
// If dot is true, consumeAtom parses an RFC 5322 dot-atom instead.
// If permissive is true, consumeAtom will not fail on:
// - leading/trailing/double dots in the atom (see golang.org/issue/4938)
function (mutable p: &AddrParser).consume_atom(dot: boolean, permissive: boolean) -> (string, Error) {
    let mutable atom: string = ""
    let mutable i = 0
    label 'loop:
    loop {
        let (r, size) = utf8::decode_rune_in_string(p.s[i..])
        when {
            size == 1 and r == utf8::RUNE_ERROR => {
                return ("", fmt::errorf("mail: invalid utf-8 in address: %q", p.s))
            }
            size == 0 or not is_atext(r, dot) => {
                break 'loop
            }
            _ => {
                i += size
            }
        }
    }
    if i == 0 {
        return ("", errors::new("mail: invalid string"))
    }
    (atom, p.s) = (p.s[..<i], p.s[i..])
    if not permissive {
        if strings::has_prefix(atom, ".") {
            return ("", errors::new("mail: leading dot in atom"))
        }
        if strings::contains(atom, "..") {
            return ("", errors::new("mail: double dot in atom"))
        }
        if strings::has_suffix(atom, ".") {
            return ("", errors::new("mail: trailing dot in atom"))
        }
    }
    return (atom, nil)
}

// AddrParser.consume_domain_literal parses an RFC 5322 domain-literal at the start of p.
function (mutable p: &AddrParser).consume_domain_literal() -> (string, Error) {
    if not p.consume('[') {
        return ("", errors::new("mail: missing \"[\" in domain-literal"))
    }
    let mutable dtext = p.s
    let mutable dtext_len = 0
    loop {
        if p.empty() {
            return ("", errors::new("mail: unclosed domain-literal"))
        }
        if p.peek() == ']' {
            break
        }
        let (r, size) = utf8::decode_rune_in_string(p.s)
        if size == 1 and r == utf8::RUNE_ERROR {
            return ("", fmt::errorf("mail: invalid utf-8 in domain-literal: %q", p.s))
        }
        if not is_dtext(r) {
            return ("", fmt::errorf("mail: bad character in domain-literal: %q", r))
        }
        dtext_len += size
        p.s = p.s[size..]
    }
    dtext = dtext[..<dtext_len]
    if not p.consume(']') {
        return ("", errors::new("mail: unclosed domain-literal"))
    }
    {
        let (addr, ok) = strings::cut_prefix(dtext, "IPv6:")
        if ok {
            if net::parse_ip(addr).length() != net::I_PV6LEN {
                return ("", fmt::errorf("mail: invalid IPv6 address in domain-literal: %q", dtext))
            }
        } else if net::parse_ip(dtext).to4() == nil {
            return ("", fmt::errorf("mail: invalid IP address in domain-literal: %q", dtext))
        }
    }
    return ("[" + dtext + "]", nil)
}

function (mutable p: &AddrParser).consume_display_name_comment() -> (string, Error) {
    if not p.consume('(') {
        return ("", errors::new("mail: comment does not start with ("))
    }
    let (comment, ok) = p.consume_comment()
    if not ok {
        return ("", errors::new("mail: misformatted parenthetical comment"))
    }
    let mutable words = strings::fields_func(comment, function(r: character) -> boolean {
        return r == ' ' or r == '\t'
    })
    for (idx, word) in words {
        let (decoded, is_encoded, err) = p.decode_rfc2047_word(word)
        if err != nil {
            return ("", err)
        }
        if is_encoded {
            words[idx] = decoded
        }
    }
    return (strings::join(words, " "), nil)
}

function (mutable p: &AddrParser).consume(c: byte) -> boolean {
    if p.empty() or p.peek() != c {
        return false
    }
    p.s = p.s[1..]
    return true
}

// AddrParser.skip_space skips the leading space and tab characters.
function (mutable p: &AddrParser).skip_space() {
    p.s = strings::trim_left(p.s, " \t")
}

function (p: &AddrParser).peek() -> byte {
    return p.s[0]
}

function (mutable p: &AddrParser).empty() -> boolean {
    return p.len() == 0
}

function (p: &AddrParser).len() -> integer {
    return p.s.length()
}

// AddrParser.skip_cfws skips CFWS as defined in RFC5322.
function (mutable p: &AddrParser).skip_cfws() -> boolean {
    p.skip_space()
    loop {
        if not p.consume('(') {
            break
        }
        {
            let (_, ok) = p.consume_comment()
            if not ok {
                return false
            }
        }
        p.skip_space()
    }
    return true
}

function (mutable p: &AddrParser).consume_comment() -> (string, boolean) {
    let mutable depth = 1
    let mutable comment = strings::Builder {}
    loop {
        if p.empty() or depth == 0 {
            break
        }
        if p.peek() == '\\' and p.len() > 1 {
            p.s = p.s[1..]
        } else if p.peek() == '(' {
            depth += 1
        } else if p.peek() == ')' {
            depth -= 1
        }
        if depth > 0 {
            comment.write_byte(p.s[0])
        }
        p.s = p.s[1..]
    }
    return (comment.string(), depth == 0)
}

function (p: &AddrParser).decode_rfc2047_word(s: string) -> (string, boolean, Error) {
    let mutable word: string = ""
    let mutable err: Error = nil
    let mutable dec = p.dec
    if dec == nil {
        dec = &rfc2047_decoder
    }
    let mutable adec = *dec
    let mutable charset_reader_error = false
    adec.charset_reader = function(charset: string, input: io::Reader) -> (io::Reader, Error) {
        if dec.charset_reader == nil {
            charset_reader_error = true
            return (nil, charset as CharsetError)
        }
        let (r, err) = dec.charset_reader(charset, input)
        if err != nil {
            charset_reader_error = true
        }
        return (r, err)
    }
    (word, err) = adec.decode(s)
    if err == nil {
        return (word, true, nil)
    }
    if charset_reader_error {
        return (s, true, err)
    }
    return (s, false, nil)
}

let mutable rfc2047_decoder = mime::WordDecoder { charset_reader: function(charset: string, input: io::Reader) -> (io::Reader, Error) {
    return (nil, charset as CharsetError)
} }

type CharsetError = string

export function (e: CharsetError).error() -> string {
    return fmt::sprintf("charset not supported: %q", e as string)
}

// is_atext reports whether r is an RFC 5322 atext character.
// If dot is true, period is included.
function is_atext(r: character, dot: boolean) -> boolean {
    when r is {
        '.' => {
            return dot
        }
        '(' | ')' | '<' | '>' | '[' | ']' | ':' | ';' | '@' | '\\' | ',' | '"' => {
            return false
        }
    }
    return is_vchar(r)
}

// is_qtext reports whether r is an RFC 5322 qtext character.
function is_qtext(r: character) -> boolean {
    if r == '\\' or r == '"' {
        return false
    }
    return is_vchar(r)
}

// quote_string renders a string as an RFC 5322 quoted-string.
function quote_string(s: string) -> string {
    let mutable b = strings::Builder {}
    b.write_byte('"')
    for r in s {
        if is_qtext(r) or is_wsp(r) {
            b.write_rune(r)
        } else if is_vchar(r) {
            b.write_byte('\\')
            b.write_rune(r)
        }
    }
    b.write_byte('"')
    return b.string()
}

// is_vchar reports whether r is an RFC 5322 VCHAR character.
function is_vchar(r: character) -> boolean {
    return ('!' <= r and r <= '~') or is_multibyte(r)
}

// is_multibyte reports whether r is a multi-byte UTF-8 character
// as supported by RFC 6532.
function is_multibyte(r: character) -> boolean {
    return r >= utf8::RUNE_SELF
}

// is_wsp reports whether r is a WSP (white space).
// WSP is a space or horizontal tab (RFC 5234 Appendix B).
function is_wsp(r: character) -> boolean {
    return r == ' ' or r == '\t'
}

// is_dtext reports whether r is an RFC 5322 dtext character.
function is_dtext(r: character) -> boolean {
    if r == '[' or r == ']' or r == '\\' {
        return false
    }
    return is_vchar(r)
}
