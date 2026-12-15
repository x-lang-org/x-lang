// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package xml implements a simple XML 1.0 parser that
// understands XML name spaces.

// X 0.0.3 — src/encoding/xml/xml.x
module xml

import bufio
import bytes
import errors
import fmt
import io
import strconv
import strings
import unicode
import unicode.utf8

// A SyntaxError represents a syntax error in the XML input stream.
export struct SyntaxError {
    export msg: string,
    export line: integer,
}

export function (e: &SyntaxError).error() -> string {
    return "XML syntax error on line " + strconv::itoa(e.line) + ": " + e.msg
}

// A Name represents an XML name (Local) annotated
// with a name space identifier (Space).
// In tokens returned by `Decoder.token`, the Space identifier
// is given as a canonical URL, not the short prefix used
// in the document being parsed.
export struct Name {
    export space: string,
    export local: string,
}

// An Attr represents an attribute in an XML element (Name=Value).
export struct Attr {
    export name: Name,
    export value: string,
}

// A Token is an interface holding one of the token types:
// `StartElement`, `EndElement`, `CharData`, `Comment`, `ProcInst`, or `Directive`.
export type Token = any

// A StartElement represents an XML start element.
export struct StartElement {
    export name: Name,
    export attr: [Attr],
}

// StartElement.copy creates a new copy of StartElement.
export function (mutable e: StartElement).copy() -> StartElement {
    let attrs = ([Attr])::with_length(e.attr.length())
    attrs.copy_from(e.attr)
    e.attr = attrs
    return e
}

// StartElement.end returns the corresponding XML end element.
export function (e: StartElement).end() -> EndElement {
    return EndElement { name: e.name }
}

// An EndElement represents an XML end element.
export struct EndElement {
    export name: Name,
}

// A CharData represents XML character data (raw text),
// in which XML escape sequences have been replaced by
// the characters they represent.
export type CharData = [byte]

// CharData.copy creates a new copy of CharData.
export function (c: CharData).copy() -> CharData {
    return bytes::clone(c) as CharData
}

// A Comment represents an XML comment of the form <!--comment-->.
// The bytes do not include the <!-- and --> comment markers.
export type Comment = [byte]

// Comment.copy creates a new copy of Comment.
export function (c: Comment).copy() -> Comment {
    return bytes::clone(c) as Comment
}

// A ProcInst represents an XML processing instruction of the form <?target inst?>
export struct ProcInst {
    export target: string,
    export inst: [byte],
}

// ProcInst.copy creates a new copy of ProcInst.
export function (mutable p: ProcInst).copy() -> ProcInst {
    p.inst = bytes::clone(p.inst)
    return p
}

// A Directive represents an XML directive of the form <!text>.
// The bytes do not include the <! and > markers.
export type Directive = [byte]

// Directive.copy creates a new copy of Directive.
export function (d: Directive).copy() -> Directive {
    return bytes::clone(d) as Directive
}

// copy_token returns a copy of a Token.
export function copy_token(t: Token) -> Token {
    when t is {
        CharData as v => {
            return v.copy()
        }
        Comment as v => {
            return v.copy()
        }
        Directive as v => {
            return v.copy()
        }
        ProcInst as v => {
            return v.copy()
        }
        StartElement as v => {
            return v.copy()
        }
    }
    return t
}

// A TokenReader is anything that can decode a stream of XML tokens, including a
// `Decoder`.
// When Token encounters an error or end-of-file condition after successfully
// reading a token, it returns the token. It may return the (non-nil) error from
// the same call or return the error (and a nil token) from a subsequent call.
// An instance of this general case is that a TokenReader returning a non-nil
// token at the end of the token stream may return either io.EOF or a nil error.
// The next Read should return nil, `io::eof`.
// Implementations of Token are discouraged from returning a nil token with a
// nil error. Callers should treat a return of nil, nil as indicating that
// nothing happened; in particular it does not indicate EOF.
export interface TokenReader {
    function token() -> (Token, Error)
}

// A Decoder represents an XML parser reading a particular input stream.
// The parser assumes that its input is encoded in UTF-8.
export struct Decoder {
    export strict: boolean,
    export auto_close: [string],
    export entity: {string: string},
    export charset_reader: (string, io::Reader) -> (io::Reader, Error),
    export default_space: string,
    r: io::ByteReader,
    t: TokenReader,
    buf: bytes::Buffer,
    saved: &bytes::Buffer,
    stk: &Stack,
    stk_depth: integer,
    free: &Stack,
    need_close: boolean,
    to_close: Name,
    next_token: Token,
    next_byte: integer,
    ns: {string: string},
    err: Error,
    line: integer,
    linestart: int64,
    offset: int64,
    in_unmarshal_xml: boolean,
}

// new_decoder creates a new XML parser reading from r.
// If r does not implement `io::ByteReader`, NewDecoder will
// do its own buffering.
export function new_decoder(r: io::Reader) -> &Decoder {
    let mutable d = &Decoder { ns: ({string: string})::new(), next_byte: -1, line: 1, strict: true }
    d.switch_to_reader(r)
    return d
}

// new_token_decoder creates a new XML parser using an underlying token stream.
export function new_token_decoder(t: TokenReader) -> &Decoder {
    {
        let (d, ok) = try_as<&Decoder>(t)
        if ok {
            return d
        }
    }
    let d = &Decoder { ns: ({string: string})::new(), t: t, next_byte: -1, line: 1, strict: true }
    return d
}

// Decoder.token returns the next XML token in the input stream.
// At the end of the input stream, Token returns nil, `io::eof`.
// Slices of bytes in the returned token data refer to the
// parser's internal buffer and remain valid only until the next
// call to Token. To acquire a copy of the bytes, call `copy_token`
// or the token's Copy method.
// Token expands self-closing elements such as <br>
// into separate start and end elements returned by successive calls.
// Token guarantees that the `StartElement` and `EndElement`
// tokens it returns are properly nested and matched:
// if Token encounters an unexpected end element
// or EOF before all expected end elements,
// it will return an error.
// If `Decoder.charset_reader` is called and returns an error,
// the error is wrapped and returned.
// Token implements XML name spaces as described by
// https://www.w3.org/TR/REC-xml-names/. Each of the
// `Name` structures contained in the Token has the Space
// set to the URL identifying its name space when known.
// If Token encounters an unrecognized name space prefix,
// it uses the prefix as the Space rather than report an error.
export function (mutable d: &Decoder).token() -> (Token, Error) {
    let mutable t: Token = nil
    let mutable err: Error = nil
    if d.stk != nil and d.stk.kind == STK_EOF {
        return (nil, io::eof)
    }
    if d.next_token != nil {
        t = d.next_token
        d.next_token = nil
    } else {
        {
            (t, err) = d.raw_token_inner()
            if t == nil and err != nil {
                if err == io::eof and d.stk != nil and d.stk.kind != STK_EOF {
                    err = d.syntax_error("unexpected EOF")
                }
                return (nil, err)
            }
        }
        err = nil
    }
    if not d.strict {
        {
            let (t1, ok) = d.auto_close_inner(t)
            if ok {
                d.next_token = t
                t = t1
            }
        }
    }
    when t is {
        StartElement as t1 => {
            for a in t1.attr {
                if a.name.space == XMLNS_PREFIX {
                    let (v, ok) = d.ns[a.name.local]
                    d.push_ns(a.name.local, v, ok)
                    d.ns[a.name.local] = a.value
                }
                if a.name.space == "" and a.name.local == XMLNS_PREFIX {
                    let (v, ok) = d.ns[""]
                    d.push_ns("", v, ok)
                    d.ns[""] = a.value
                }
            }
            d.push_element(t1.name)
            d.translate(&t1.name, true)
            for i in 0..<t1.attr.length() {
                d.translate(&t1.attr[i].name, false)
            }
            t = t1
        }
        EndElement as t1 => {
            if not d.pop_element(&t1) {
                return (nil, d.err)
            }
            t = t1
        }
    }
    return (t, err)
}

const XML_URL = "http://www.w3.org/XML/1998/namespace"

const XMLNS_PREFIX = "xmlns"

const XML_PREFIX = "xml"

// Apply name space translation to name n.
// The default name space (for Space=="")
// applies only to element names, not to attribute names.
function (d: &Decoder).translate(mutable n: &Name, is_element_name: boolean) {
    when {
        n.space == XMLNS_PREFIX => {
            return
        }
        n.space == "" and not is_element_name => {
            return
        }
        n.space == XML_PREFIX => {
            n.space = XML_URL
        }
        n.space == "" and n.local == XMLNS_PREFIX => {
            return
        }
    }
    {
        let (v, ok) = d.ns[n.space]
        if ok {
            n.space = v
        } else if n.space == "" {
            n.space = d.default_space
        }
    }
}

function (mutable d: &Decoder).switch_to_reader(r: io::Reader) {
    {
        let (rb, ok) = try_as<io::ByteReader>(r)
        if ok {
            d.r = rb
        } else {
            d.r = bufio::new_reader(r)
        }
    }
}

// Parsing state - stack holds old name space translations
// and the current set of open elements. The translations to pop when
// ending a given tag are *below* it on the stack, which is
// more work but forced on us by XML.
struct Stack {
    next: &Stack,
    kind: integer,
    name: Name,
    ok: boolean,
}

const STK_START = 0

const STK_NS = 1

const STK_EOF = 2

function (mutable d: &Decoder).push(kind: integer) -> &Stack {
    let mutable s = d.free
    if s != nil {
        d.free = s.next
    } else {
        s = &Stack {}
    }
    s.next = d.stk
    s.kind = kind
    if kind == STK_START {
        d.stk_depth += 1
    }
    d.stk = s
    return s
}

function (mutable d: &Decoder).pop() -> &Stack {
    let mutable s = d.stk
    if s != nil {
        if s.kind == STK_START {
            d.stk_depth -= 1
        }
        d.stk = s.next
        s.next = d.free
        d.free = s
    }
    return s
}

// Record that after the current element is finished
// (that element is already pushed on the stack)
// Token should return EOF until popEOF is called.
function (mutable d: &Decoder).push_eof() {
    let mutable start = d.stk
    while start.kind != STK_START {
        start = start.next
    }
    while start.next != nil and start.next.kind == STK_NS {
        start = start.next
    }
    let mutable s = d.free
    if s != nil {
        d.free = s.next
    } else {
        s = &Stack {}
    }
    s.kind = STK_EOF
    s.next = start.next
    start.next = s
}

// Undo a pushEOF.
// The element must have been finished, so the EOF should be at the top of the stack.
function (mutable d: &Decoder).pop_eof() -> boolean {
    if d.stk == nil or d.stk.kind != STK_EOF {
        return false
    }
    d.pop()
    return true
}

// Record that we are starting an element with the given name.
function (mutable d: &Decoder).push_element(name: Name) {
    let mutable s = d.push(STK_START)
    s.name = name
}

// Record that we are changing the value of ns[local].
// The old value is url, ok.
function (mutable d: &Decoder).push_ns(local: string, url: string, ok: boolean) {
    let mutable s = d.push(STK_NS)
    s.name.local = local
    s.name.space = url
    s.ok = ok
}

// Creates a SyntaxError with the current line number.
function (d: &Decoder).syntax_error(msg: string) -> Error {
    return &SyntaxError { msg: msg, line: d.line }
}

// Record that we are ending an element with the given name.
// The name must match the record at the top of the stack,
// which must be a pushElement record.
// After popping the element, apply any undo records from
// the stack to restore the name translations that existed
// before we saw this element.
function (mutable d: &Decoder).pop_element(mutable t: &EndElement) -> boolean {
    let s = d.pop()
    let name = t.name
    when {
        s == nil or s.kind != STK_START => {
            d.err = d.syntax_error("unexpected end element </" + name.local + ">")
            return false
        }
        s.name.local != name.local => {
            if not d.strict {
                d.need_close = true
                d.to_close = t.name
                t.name = s.name
                return true
            }
            d.err = d.syntax_error("element <" + s.name.local + "> closed by </" + name.local + ">")
            return false
        }
        s.name.space != name.space => {
            let mutable ns = name.space
            if name.space == "" {
                ns = "\"\""
            }
            d.err = d.syntax_error("element <" + s.name.local + "> in space " + s.name.space + " closed by </" + name.local + "> in space " + ns)
            return false
        }
    }
    d.translate(&t.name, true)
    while d.stk != nil and d.stk.kind != STK_START and d.stk.kind != STK_EOF {
        let s = d.pop()
        if s.ok {
            d.ns[s.name.local] = s.name.space
        } else {
            d.ns.remove(s.name.local)
        }
    }
    return true
}

// If the top element on the stack is autoclosing and
// t is not the end tag, invent the end tag.
function (d: &Decoder).auto_close_inner(t: Token) -> (Token, boolean) {
    if d.stk == nil or d.stk.kind != STK_START {
        return (nil, false)
    }
    for s in d.auto_close {
        if strings::equal_fold(s, d.stk.name.local) {
            let (et, ok) = try_as<EndElement>(t)
            if not ok or not strings::equal_fold(et.name.local, d.stk.name.local) {
                return (EndElement { name: d.stk.name }, true)
            }
            break
        }
    }
    return (nil, false)
}

let err_raw_token = errors::new("xml: cannot use RawToken from UnmarshalXML method")

// Decoder.raw_token is like `Decoder.token` but does not verify that
// start and end elements match and does not translate
// name space prefixes to their corresponding URLs.
export function (mutable d: &Decoder).raw_token() -> (Token, Error) {
    if d.in_unmarshal_xml {
        return (nil, err_raw_token)
    }
    return d.raw_token_inner()
}

function (mutable d: &Decoder).raw_token_inner() -> (Token, Error) {
    if d.t != nil {
        return d.t.token()
    }
    if d.err != nil {
        return (nil, d.err)
    }
    if d.need_close {
        d.need_close = false
        return (EndElement { name: d.to_close }, nil)
    }
    let (mutable b, mutable ok) = d.getc()
    if not ok {
        return (nil, d.err)
    }
    if b != '<' {
        d.ungetc(b)
        let data = d.text(-1, false)
        if data == nil {
            return (nil, d.err)
        }
        return (data as CharData, nil)
    }
    {
        (b, ok) = d.mustgetc()
        if not ok {
            return (nil, d.err)
        }
    }
    when b is {
        '/' => {
            let mutable name = Name {}
            {
                (name, ok) = d.nsname()
                if not ok {
                    if d.err == nil {
                        d.err = d.syntax_error("expected element name after </")
                    }
                    return (nil, d.err)
                }
            }
            d.space()
            {
                (b, ok) = d.mustgetc()
                if not ok {
                    return (nil, d.err)
                }
            }
            if b != '>' {
                d.err = d.syntax_error("invalid characters between </" + name.local + " and >")
                return (nil, d.err)
            }
            return (EndElement { name: name }, nil)
        }
        '?' => {
            let mutable target: string = ""
            {
                (target, ok) = d.name()
                if not ok {
                    if d.err == nil {
                        d.err = d.syntax_error("expected target name after <?")
                    }
                    return (nil, d.err)
                }
            }
            d.space()
            d.buf.reset()
            let mutable b0: byte = 0
            loop {
                {
                    (b, ok) = d.mustgetc()
                    if not ok {
                        return (nil, d.err)
                    }
                }
                d.buf.write_byte(b)
                if b0 == '?' and b == '>' {
                    break
                }
                b0 = b
            }
            let mutable data = d.buf.bytes()
            data = data[0..<data.length() - 2]
            if target == "xml" {
                let content = data as string
                let ver = proc_inst("version", content)
                if ver != "" and ver != "1.0" {
                    d.err = fmt::errorf("xml: unsupported version %q; only version 1.0 is supported", ver)
                    return (nil, d.err)
                }
                let enc = proc_inst("encoding", content)
                if enc != "" and enc != "utf-8" and enc != "UTF-8" and not strings::equal_fold(enc, "utf-8") {
                    if d.charset_reader == nil {
                        d.err = fmt::errorf("xml: encoding %q declared but Decoder.CharsetReader is nil", enc)
                        return (nil, d.err)
                    }
                    let (newr, err) = d.charset_reader(enc, assert_as<io::Reader>(d.r))
                    if err != nil {
                        d.err = fmt::errorf("xml: opening charset %q: %w", enc, err)
                        return (nil, d.err)
                    }
                    if newr == nil {
                        panic("CharsetReader returned a nil Reader for charset " + enc)
                    }
                    d.switch_to_reader(newr)
                }
            }
            return (ProcInst { target: target, inst: data }, nil)
        }
        '!' => {
            {
                (b, ok) = d.mustgetc()
                if not ok {
                    return (nil, d.err)
                }
            }
            when b is {
                '-' => {
                    {
                        (b, ok) = d.mustgetc()
                        if not ok {
                            return (nil, d.err)
                        }
                    }
                    if b != '-' {
                        d.err = d.syntax_error("invalid sequence <!- not part of <!--")
                        return (nil, d.err)
                    }
                    d.buf.reset()
                    let mutable b0: byte = 0
                    let mutable b1: byte = 0
                    loop {
                        {
                            (b, ok) = d.mustgetc()
                            if not ok {
                                return (nil, d.err)
                            }
                        }
                        d.buf.write_byte(b)
                        if b0 == '-' and b1 == '-' {
                            if b != '>' {
                                d.err = d.syntax_error("invalid sequence \"--\" not allowed in comments")
                                return (nil, d.err)
                            }
                            break
                        }
                        (b0, b1) = (b1, b)
                    }
                    let mutable data = d.buf.bytes()
                    data = data[0..<data.length() - 3]
                    return (data as Comment, nil)
                }
                '[' => {
                    {
                        let mutable i = 0
                        while i < 6 {
                            {
                                (b, ok) = d.mustgetc()
                                if not ok {
                                    return (nil, d.err)
                                }
                            }
                            if b != "CDATA["[i] {
                                d.err = d.syntax_error("invalid <![ sequence")
                                return (nil, d.err)
                            }
                            i += 1
                        }
                    }
                    let data = d.text(-1, true)
                    if data == nil {
                        return (nil, d.err)
                    }
                    return (data as CharData, nil)
                }
            }
            d.buf.reset()
            d.buf.write_byte(b)
            let mutable inquote = 0 as uint8
            let mutable depth = 0
            loop {
                {
                    (b, ok) = d.mustgetc()
                    if not ok {
                        return (nil, d.err)
                    }
                }
                if inquote == 0 and b == '>' and depth == 0 {
                    break
                }
                label 'handle_b:
                d.buf.write_byte(b)
                when {
                    b == inquote => {
                        inquote = 0
                    }
                    inquote != 0 => {
                    }
                    b == '\'' or b == '"' => {
                        inquote = b
                    }
                    b == '>' and inquote == 0 => {
                        depth -= 1
                    }
                    b == '<' and inquote == 0 => {
                        let s = "!--"
                        {
                            let mutable i = 0
                            while i < s.length() {
                                {
                                    (b, ok) = d.mustgetc()
                                    if not ok {
                                        return (nil, d.err)
                                    }
                                }
                                if b != s[i] {
                                    {
                                        let mutable j = 0
                                        while j < i {
                                            d.buf.write_byte(s[j])
                                            j += 1
                                        }
                                    }
                                    depth += 1
                                    jump 'handle_b
                                }
                                i += 1
                            }
                        }
                        d.buf.truncate(d.buf.len() - 1)
                        let mutable b0: byte = 0
                        let mutable b1: byte = 0
                        loop {
                            {
                                (b, ok) = d.mustgetc()
                                if not ok {
                                    return (nil, d.err)
                                }
                            }
                            if b0 == '-' and b1 == '-' and b == '>' {
                                break
                            }
                            (b0, b1) = (b1, b)
                        }
                        d.buf.write_byte(' ')
                    }
                }
            }
            return (d.buf.bytes() as Directive, nil)
        }
    }
    d.ungetc(b)
    let mutable name = Name {}
    let mutable empty: boolean = false
    let mutable attr: [Attr] = nil
    {
        (name, ok) = d.nsname()
        if not ok {
            if d.err == nil {
                d.err = d.syntax_error("expected element name after <")
            }
            return (nil, d.err)
        }
    }
    attr = ([Attr])::with_length(0)
    loop {
        d.space()
        {
            (b, ok) = d.mustgetc()
            if not ok {
                return (nil, d.err)
            }
        }
        if b == '/' {
            empty = true
            {
                (b, ok) = d.mustgetc()
                if not ok {
                    return (nil, d.err)
                }
            }
            if b != '>' {
                d.err = d.syntax_error("expected /> in element")
                return (nil, d.err)
            }
            break
        }
        if b == '>' {
            break
        }
        d.ungetc(b)
        let mutable a = Attr {}
        {
            (a.name, ok) = d.nsname()
            if not ok {
                if d.err == nil {
                    d.err = d.syntax_error("expected attribute name in element")
                }
                return (nil, d.err)
            }
        }
        d.space()
        {
            (b, ok) = d.mustgetc()
            if not ok {
                return (nil, d.err)
            }
        }
        if b != '=' {
            if d.strict {
                d.err = d.syntax_error("attribute name without = in element")
                return (nil, d.err)
            }
            d.ungetc(b)
            a.value = a.name.local
        } else {
            d.space()
            let data = d.attrval()
            if data == nil {
                return (nil, d.err)
            }
            a.value = data as string
        }
        attr = attr.appending(a)
    }
    if empty {
        d.need_close = true
        d.to_close = name
    }
    return (StartElement { name: name, attr: attr }, nil)
}

function (mutable d: &Decoder).attrval() -> [byte] {
    let (mutable b, mutable ok) = d.mustgetc()
    if not ok {
        return nil
    }
    if b == '"' or b == '\'' {
        return d.text(b as integer, false)
    }
    if d.strict {
        d.err = d.syntax_error("unquoted or missing attribute value in element")
        return nil
    }
    d.ungetc(b)
    d.buf.reset()
    loop {
        (b, ok) = d.mustgetc()
        if not ok {
            return nil
        }
        if ('a' <= b and b <= 'z') or ('A' <= b and b <= 'Z') or ('0' <= b and b <= '9') or b == '_' or b == ':' or b == '-' {
            d.buf.write_byte(b)
        } else {
            d.ungetc(b)
            break
        }
    }
    return d.buf.bytes()
}

// Skip spaces if any
function (mutable d: &Decoder).space() {
    loop {
        let (b, ok) = d.getc()
        if not ok {
            return
        }
        when b is {
            ' ' | '\r' | '\n' | '\t' => {
            }
            _ => {
                d.ungetc(b)
                return
            }
        }
    }
}

// Read a single byte.
// If there is no byte to read, return ok==false
// and leave the error in d.err.
// Maintain line number.
function (mutable d: &Decoder).getc() -> (byte, boolean) {
    let mutable b: byte = 0
    if d.err != nil {
        return (0, false)
    }
    if d.next_byte >= 0 {
        b = d.next_byte as byte
        d.next_byte = -1
    } else {
        (b, d.err) = d.r.read_byte()
        if d.err != nil {
            return (0, false)
        }
        if d.saved != nil {
            d.saved.write_byte(b)
        }
    }
    if b == '\n' {
        d.line += 1
        d.linestart = d.offset + 1
    }
    d.offset += 1
    return (b, true)
}

// Decoder.input_offset returns the input stream byte offset of the current decoder position.
// The offset gives the location of the end of the most recently returned token
// and the beginning of the next token.
export function (d: &Decoder).input_offset() -> int64 {
    return d.offset
}

// Decoder.input_pos returns the line of the current decoder position and the 1 based
// input position of the line. The position gives the location of the end of the
// most recently returned token.
export function (d: &Decoder).input_pos() -> (integer, integer) {
    return (d.line, ((d.offset - d.linestart) as integer) + 1)
}

// Return saved offset.
// If we did ungetc (nextByte >= 0), have to back up one.
function (mutable d: &Decoder).saved_offset() -> integer {
    let mutable n = d.saved.len()
    if d.next_byte >= 0 {
        n -= 1
    }
    return n
}

// Must read a single byte.
// If there is no byte to read,
// set d.err to SyntaxError("unexpected EOF")
// and return ok==false
function (mutable d: &Decoder).mustgetc() -> (byte, boolean) {
    let mutable b: byte = 0
    let mutable ok: boolean = false
    {
        (b, ok) = d.getc()
        if not ok {
            if d.err == io::eof {
                d.err = d.syntax_error("unexpected EOF")
            }
        }
    }
    return (b, ok)
}

// Unread a single byte.
function (mutable d: &Decoder).ungetc(b: byte) {
    if b == '\n' {
        d.line -= 1
    }
    d.next_byte = b as integer
    d.offset -= 1
}

let entity: {string: character} = { "lt": '<', "gt": '>', "amp": '&', "apos": '\'', "quot": '"' }

// Read plain text section (XML calls it character data).
// If quote >= 0, we are in a quoted string and need to find the matching quote.
// If cdata == true, we are in a <![CDATA[ section and need to find ]]>.
// On failure return nil and leave the error in d.err.
function (mutable d: &Decoder).text(quote: integer, cdata: boolean) -> [byte] {
    let mutable b0: byte = 0
    let mutable b1: byte = 0
    let mutable trunc: integer = 0
    d.buf.reset()
    label 'input:
    loop {
        let (mutable b, ok) = d.getc()
        if not ok {
            if cdata {
                if d.err == io::eof {
                    d.err = d.syntax_error("unexpected EOF in CDATA section")
                }
                return nil
            }
            break 'input
        }
        if quote < 0 and b0 == ']' and b1 == ']' and b == '>' {
            if cdata {
                trunc = 2
                break 'input
            }
            d.err = d.syntax_error("unescaped ]]> not in CDATA section")
            return nil
        }
        if b == '<' and not cdata {
            if quote >= 0 {
                d.err = d.syntax_error("unescaped < inside quoted string")
                return nil
            }
            d.ungetc('<')
            break 'input
        }
        if quote >= 0 and b == quote as byte {
            break 'input
        }
        if b == '&' and not cdata {
            let before = d.buf.len()
            d.buf.write_byte('&')
            let mutable ok: boolean = false
            let mutable text: string = ""
            let mutable have_text: boolean = false
            {
                (b, ok) = d.mustgetc()
                if not ok {
                    return nil
                }
            }
            if b == '#' {
                d.buf.write_byte(b)
                {
                    (b, ok) = d.mustgetc()
                    if not ok {
                        return nil
                    }
                }
                let mutable base = 10
                if b == 'x' {
                    base = 16
                    d.buf.write_byte(b)
                    {
                        (b, ok) = d.mustgetc()
                        if not ok {
                            return nil
                        }
                    }
                }
                let start = d.buf.len()
                while ('0' <= b and b <= '9') or (base == 16 and 'a' <= b and b <= 'f') or (base == 16 and 'A' <= b and b <= 'F') {
                    d.buf.write_byte(b)
                    {
                        (b, ok) = d.mustgetc()
                        if not ok {
                            return nil
                        }
                    }
                }
                if b != ';' {
                    d.ungetc(b)
                } else {
                    let s = d.buf.bytes()[start..] as string
                    d.buf.write_byte(';')
                    let (n, err) = strconv::parse_uint(s, base, 64)
                    if err == nil and n <= unicode::MAX_RUNE {
                        text = n as character as string
                        have_text = true
                    }
                }
            } else {
                d.ungetc(b)
                if not d.read_name() {
                    if d.err != nil {
                        return nil
                    }
                }
                {
                    (b, ok) = d.mustgetc()
                    if not ok {
                        return nil
                    }
                }
                if b != ';' {
                    d.ungetc(b)
                } else {
                    let name = d.buf.bytes()[before + 1..]
                    d.buf.write_byte(';')
                    if is_name(name) {
                        let s = name as string
                        {
                            let (r, ok) = entity[s]
                            if ok {
                                text = r as string
                                have_text = true
                            } else if d.entity != nil {
                                (text, have_text) = d.entity[s]
                            }
                        }
                    }
                }
            }
            if have_text {
                d.buf.truncate(before)
                d.buf.write_string(text)
                (b0, b1) = (0, 0)
                continue 'input
            }
            if not d.strict {
                (b0, b1) = (0, 0)
                continue 'input
            }
            let mutable ent = d.buf.bytes()[before..] as string
            if ent[ent.length() - 1] != ';' {
                ent += " (no semicolon)"
            }
            d.err = d.syntax_error("invalid character entity " + ent)
            return nil
        }
        if b == '\r' {
            d.buf.write_byte('\n')
        } else if b1 == '\r' and b == '\n' {
        } else {
            d.buf.write_byte(b)
        }
        (b0, b1) = (b1, b)
    }
    let mutable data = d.buf.bytes()
    data = data[0..<data.length() - trunc]
    let mutable buf = data
    while buf.length() > 0 {
        let (r, size) = utf8::decode_rune(buf)
        if r == utf8::RUNE_ERROR and size == 1 {
            d.err = d.syntax_error("invalid UTF-8")
            return nil
        }
        buf = buf[size..]
        if not is_in_character_range(r) {
            d.err = d.syntax_error(fmt::sprintf("illegal character code %U", r))
            return nil
        }
    }
    return data
}

// Decide whether the given character is in the XML Character Range, per
// the Char production of https://www.xml.com/axml/testaxml.htm,
// Section 2.2 Characters.
function is_in_character_range(r: character) -> boolean {
    return r == 0x09 or r == 0x0A or r == 0x0D or (r >= 0x20 and r <= 0xD7FF) or (r >= 0xE000 and r <= 0xFFFD) or (r >= 0x10000 and r <= 0x10FFFF)
}

// Get name space name: name with a : stuck in the middle.
// The part before the : is the name space identifier.
function (mutable d: &Decoder).nsname() -> (Name, boolean) {
    let mutable name = Name {}
    let mutable ok: boolean = false
    let (s, _re_0_1) = d.name()
    ok = _re_0_1
    if not ok {
        return (name, ok)
    }
    if strings::count(s, ":") > 1 {
        return (name, false)
    } else {
        {
            let (space, local, ok) = strings::cut(s, ":")
            if not ok or space == "" or local == "" {
                name.local = s
            } else {
                name.space = space
                name.local = local
            }
        }
    }
    return (name, true)
}

// Get name: /first(first|second)*/
// Do not set d.err if the name is missing (unless unexpected EOF is received):
// let the caller provide better context.
function (mutable d: &Decoder).name() -> (string, boolean) {
    d.buf.reset()
    if not d.read_name() {
        return ("", false)
    }
    let b = d.buf.bytes()
    if not is_name(b) {
        d.err = d.syntax_error("invalid XML name: " + (b as string))
        return ("", false)
    }
    return (b as string, true)
}

// Read a name and append its bytes to d.buf.
// The name is delimited by any single-byte character not valid in names.
// All multi-byte characters are accepted; the caller must check their validity.
function (mutable d: &Decoder).read_name() -> boolean {
    let mutable ok: boolean = false
    let mutable b: byte = 0
    {
        (b, ok) = d.mustgetc()
        if not ok {
            return ok
        }
    }
    if b < utf8::RUNE_SELF and not is_name_byte(b) {
        d.ungetc(b)
        return false
    }
    d.buf.write_byte(b)
    loop {
        {
            (b, ok) = d.mustgetc()
            if not ok {
                return ok
            }
        }
        if b < utf8::RUNE_SELF and not is_name_byte(b) {
            d.ungetc(b)
            break
        }
        d.buf.write_byte(b)
    }
    return true
}

function is_name_byte(c: byte) -> boolean {
    return ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z') or ('0' <= c and c <= '9') or c == '_' or c == ':' or c == '.' or c == '-'
}

function is_name(mutable s: [byte]) -> boolean {
    if s.length() == 0 {
        return false
    }
    let (mutable c, mutable n) = utf8::decode_rune(s)
    if c == utf8::RUNE_ERROR and n == 1 {
        return false
    }
    if not unicode::is(first, c) {
        return false
    }
    while n < s.length() {
        s = s[n..]
        (c, n) = utf8::decode_rune(s)
        if c == utf8::RUNE_ERROR and n == 1 {
            return false
        }
        if not unicode::is(first, c) and not unicode::is(second, c) {
            return false
        }
    }
    return true
}

function is_name_string(mutable s: string) -> boolean {
    if s.length() == 0 {
        return false
    }
    let (mutable c, mutable n) = utf8::decode_rune_in_string(s)
    if c == utf8::RUNE_ERROR and n == 1 {
        return false
    }
    if not unicode::is(first, c) {
        return false
    }
    while n < s.length() {
        s = s[n..]
        (c, n) = utf8::decode_rune_in_string(s)
        if c == utf8::RUNE_ERROR and n == 1 {
            return false
        }
        if not unicode::is(first, c) and not unicode::is(second, c) {
            return false
        }
    }
    return true
}

let first = &unicode::RangeTable { r16: [
    unicode::Range16 { lo: 0x003A, hi: 0x003A, stride: 1 },
    unicode::Range16 { lo: 0x0041, hi: 0x005A, stride: 1 },
    unicode::Range16 { lo: 0x005F, hi: 0x005F, stride: 1 },
    unicode::Range16 { lo: 0x0061, hi: 0x007A, stride: 1 },
    unicode::Range16 { lo: 0x00C0, hi: 0x00D6, stride: 1 },
    unicode::Range16 { lo: 0x00D8, hi: 0x00F6, stride: 1 },
    unicode::Range16 { lo: 0x00F8, hi: 0x00FF, stride: 1 },
    unicode::Range16 { lo: 0x0100, hi: 0x0131, stride: 1 },
    unicode::Range16 { lo: 0x0134, hi: 0x013E, stride: 1 },
    unicode::Range16 { lo: 0x0141, hi: 0x0148, stride: 1 },
    unicode::Range16 { lo: 0x014A, hi: 0x017E, stride: 1 },
    unicode::Range16 { lo: 0x0180, hi: 0x01C3, stride: 1 },
    unicode::Range16 { lo: 0x01CD, hi: 0x01F0, stride: 1 },
    unicode::Range16 { lo: 0x01F4, hi: 0x01F5, stride: 1 },
    unicode::Range16 { lo: 0x01FA, hi: 0x0217, stride: 1 },
    unicode::Range16 { lo: 0x0250, hi: 0x02A8, stride: 1 },
    unicode::Range16 { lo: 0x02BB, hi: 0x02C1, stride: 1 },
    unicode::Range16 { lo: 0x0386, hi: 0x0386, stride: 1 },
    unicode::Range16 { lo: 0x0388, hi: 0x038A, stride: 1 },
    unicode::Range16 { lo: 0x038C, hi: 0x038C, stride: 1 },
    unicode::Range16 { lo: 0x038E, hi: 0x03A1, stride: 1 },
    unicode::Range16 { lo: 0x03A3, hi: 0x03CE, stride: 1 },
    unicode::Range16 { lo: 0x03D0, hi: 0x03D6, stride: 1 },
    unicode::Range16 { lo: 0x03DA, hi: 0x03E0, stride: 2 },
    unicode::Range16 { lo: 0x03E2, hi: 0x03F3, stride: 1 },
    unicode::Range16 { lo: 0x0401, hi: 0x040C, stride: 1 },
    unicode::Range16 { lo: 0x040E, hi: 0x044F, stride: 1 },
    unicode::Range16 { lo: 0x0451, hi: 0x045C, stride: 1 },
    unicode::Range16 { lo: 0x045E, hi: 0x0481, stride: 1 },
    unicode::Range16 { lo: 0x0490, hi: 0x04C4, stride: 1 },
    unicode::Range16 { lo: 0x04C7, hi: 0x04C8, stride: 1 },
    unicode::Range16 { lo: 0x04CB, hi: 0x04CC, stride: 1 },
    unicode::Range16 { lo: 0x04D0, hi: 0x04EB, stride: 1 },
    unicode::Range16 { lo: 0x04EE, hi: 0x04F5, stride: 1 },
    unicode::Range16 { lo: 0x04F8, hi: 0x04F9, stride: 1 },
    unicode::Range16 { lo: 0x0531, hi: 0x0556, stride: 1 },
    unicode::Range16 { lo: 0x0559, hi: 0x0559, stride: 1 },
    unicode::Range16 { lo: 0x0561, hi: 0x0586, stride: 1 },
    unicode::Range16 { lo: 0x05D0, hi: 0x05EA, stride: 1 },
    unicode::Range16 { lo: 0x05F0, hi: 0x05F2, stride: 1 },
    unicode::Range16 { lo: 0x0621, hi: 0x063A, stride: 1 },
    unicode::Range16 { lo: 0x0641, hi: 0x064A, stride: 1 },
    unicode::Range16 { lo: 0x0671, hi: 0x06B7, stride: 1 },
    unicode::Range16 { lo: 0x06BA, hi: 0x06BE, stride: 1 },
    unicode::Range16 { lo: 0x06C0, hi: 0x06CE, stride: 1 },
    unicode::Range16 { lo: 0x06D0, hi: 0x06D3, stride: 1 },
    unicode::Range16 { lo: 0x06D5, hi: 0x06D5, stride: 1 },
    unicode::Range16 { lo: 0x06E5, hi: 0x06E6, stride: 1 },
    unicode::Range16 { lo: 0x0905, hi: 0x0939, stride: 1 },
    unicode::Range16 { lo: 0x093D, hi: 0x093D, stride: 1 },
    unicode::Range16 { lo: 0x0958, hi: 0x0961, stride: 1 },
    unicode::Range16 { lo: 0x0985, hi: 0x098C, stride: 1 },
    unicode::Range16 { lo: 0x098F, hi: 0x0990, stride: 1 },
    unicode::Range16 { lo: 0x0993, hi: 0x09A8, stride: 1 },
    unicode::Range16 { lo: 0x09AA, hi: 0x09B0, stride: 1 },
    unicode::Range16 { lo: 0x09B2, hi: 0x09B2, stride: 1 },
    unicode::Range16 { lo: 0x09B6, hi: 0x09B9, stride: 1 },
    unicode::Range16 { lo: 0x09DC, hi: 0x09DD, stride: 1 },
    unicode::Range16 { lo: 0x09DF, hi: 0x09E1, stride: 1 },
    unicode::Range16 { lo: 0x09F0, hi: 0x09F1, stride: 1 },
    unicode::Range16 { lo: 0x0A05, hi: 0x0A0A, stride: 1 },
    unicode::Range16 { lo: 0x0A0F, hi: 0x0A10, stride: 1 },
    unicode::Range16 { lo: 0x0A13, hi: 0x0A28, stride: 1 },
    unicode::Range16 { lo: 0x0A2A, hi: 0x0A30, stride: 1 },
    unicode::Range16 { lo: 0x0A32, hi: 0x0A33, stride: 1 },
    unicode::Range16 { lo: 0x0A35, hi: 0x0A36, stride: 1 },
    unicode::Range16 { lo: 0x0A38, hi: 0x0A39, stride: 1 },
    unicode::Range16 { lo: 0x0A59, hi: 0x0A5C, stride: 1 },
    unicode::Range16 { lo: 0x0A5E, hi: 0x0A5E, stride: 1 },
    unicode::Range16 { lo: 0x0A72, hi: 0x0A74, stride: 1 },
    unicode::Range16 { lo: 0x0A85, hi: 0x0A8B, stride: 1 },
    unicode::Range16 { lo: 0x0A8D, hi: 0x0A8D, stride: 1 },
    unicode::Range16 { lo: 0x0A8F, hi: 0x0A91, stride: 1 },
    unicode::Range16 { lo: 0x0A93, hi: 0x0AA8, stride: 1 },
    unicode::Range16 { lo: 0x0AAA, hi: 0x0AB0, stride: 1 },
    unicode::Range16 { lo: 0x0AB2, hi: 0x0AB3, stride: 1 },
    unicode::Range16 { lo: 0x0AB5, hi: 0x0AB9, stride: 1 },
    unicode::Range16 { lo: 0x0ABD, hi: 0x0AE0, stride: 0x23 },
    unicode::Range16 { lo: 0x0B05, hi: 0x0B0C, stride: 1 },
    unicode::Range16 { lo: 0x0B0F, hi: 0x0B10, stride: 1 },
    unicode::Range16 { lo: 0x0B13, hi: 0x0B28, stride: 1 },
    unicode::Range16 { lo: 0x0B2A, hi: 0x0B30, stride: 1 },
    unicode::Range16 { lo: 0x0B32, hi: 0x0B33, stride: 1 },
    unicode::Range16 { lo: 0x0B36, hi: 0x0B39, stride: 1 },
    unicode::Range16 { lo: 0x0B3D, hi: 0x0B3D, stride: 1 },
    unicode::Range16 { lo: 0x0B5C, hi: 0x0B5D, stride: 1 },
    unicode::Range16 { lo: 0x0B5F, hi: 0x0B61, stride: 1 },
    unicode::Range16 { lo: 0x0B85, hi: 0x0B8A, stride: 1 },
    unicode::Range16 { lo: 0x0B8E, hi: 0x0B90, stride: 1 },
    unicode::Range16 { lo: 0x0B92, hi: 0x0B95, stride: 1 },
    unicode::Range16 { lo: 0x0B99, hi: 0x0B9A, stride: 1 },
    unicode::Range16 { lo: 0x0B9C, hi: 0x0B9C, stride: 1 },
    unicode::Range16 { lo: 0x0B9E, hi: 0x0B9F, stride: 1 },
    unicode::Range16 { lo: 0x0BA3, hi: 0x0BA4, stride: 1 },
    unicode::Range16 { lo: 0x0BA8, hi: 0x0BAA, stride: 1 },
    unicode::Range16 { lo: 0x0BAE, hi: 0x0BB5, stride: 1 },
    unicode::Range16 { lo: 0x0BB7, hi: 0x0BB9, stride: 1 },
    unicode::Range16 { lo: 0x0C05, hi: 0x0C0C, stride: 1 },
    unicode::Range16 { lo: 0x0C0E, hi: 0x0C10, stride: 1 },
    unicode::Range16 { lo: 0x0C12, hi: 0x0C28, stride: 1 },
    unicode::Range16 { lo: 0x0C2A, hi: 0x0C33, stride: 1 },
    unicode::Range16 { lo: 0x0C35, hi: 0x0C39, stride: 1 },
    unicode::Range16 { lo: 0x0C60, hi: 0x0C61, stride: 1 },
    unicode::Range16 { lo: 0x0C85, hi: 0x0C8C, stride: 1 },
    unicode::Range16 { lo: 0x0C8E, hi: 0x0C90, stride: 1 },
    unicode::Range16 { lo: 0x0C92, hi: 0x0CA8, stride: 1 },
    unicode::Range16 { lo: 0x0CAA, hi: 0x0CB3, stride: 1 },
    unicode::Range16 { lo: 0x0CB5, hi: 0x0CB9, stride: 1 },
    unicode::Range16 { lo: 0x0CDE, hi: 0x0CDE, stride: 1 },
    unicode::Range16 { lo: 0x0CE0, hi: 0x0CE1, stride: 1 },
    unicode::Range16 { lo: 0x0D05, hi: 0x0D0C, stride: 1 },
    unicode::Range16 { lo: 0x0D0E, hi: 0x0D10, stride: 1 },
    unicode::Range16 { lo: 0x0D12, hi: 0x0D28, stride: 1 },
    unicode::Range16 { lo: 0x0D2A, hi: 0x0D39, stride: 1 },
    unicode::Range16 { lo: 0x0D60, hi: 0x0D61, stride: 1 },
    unicode::Range16 { lo: 0x0E01, hi: 0x0E2E, stride: 1 },
    unicode::Range16 { lo: 0x0E30, hi: 0x0E30, stride: 1 },
    unicode::Range16 { lo: 0x0E32, hi: 0x0E33, stride: 1 },
    unicode::Range16 { lo: 0x0E40, hi: 0x0E45, stride: 1 },
    unicode::Range16 { lo: 0x0E81, hi: 0x0E82, stride: 1 },
    unicode::Range16 { lo: 0x0E84, hi: 0x0E84, stride: 1 },
    unicode::Range16 { lo: 0x0E87, hi: 0x0E88, stride: 1 },
    unicode::Range16 { lo: 0x0E8A, hi: 0x0E8D, stride: 3 },
    unicode::Range16 { lo: 0x0E94, hi: 0x0E97, stride: 1 },
    unicode::Range16 { lo: 0x0E99, hi: 0x0E9F, stride: 1 },
    unicode::Range16 { lo: 0x0EA1, hi: 0x0EA3, stride: 1 },
    unicode::Range16 { lo: 0x0EA5, hi: 0x0EA7, stride: 2 },
    unicode::Range16 { lo: 0x0EAA, hi: 0x0EAB, stride: 1 },
    unicode::Range16 { lo: 0x0EAD, hi: 0x0EAE, stride: 1 },
    unicode::Range16 { lo: 0x0EB0, hi: 0x0EB0, stride: 1 },
    unicode::Range16 { lo: 0x0EB2, hi: 0x0EB3, stride: 1 },
    unicode::Range16 { lo: 0x0EBD, hi: 0x0EBD, stride: 1 },
    unicode::Range16 { lo: 0x0EC0, hi: 0x0EC4, stride: 1 },
    unicode::Range16 { lo: 0x0F40, hi: 0x0F47, stride: 1 },
    unicode::Range16 { lo: 0x0F49, hi: 0x0F69, stride: 1 },
    unicode::Range16 { lo: 0x10A0, hi: 0x10C5, stride: 1 },
    unicode::Range16 { lo: 0x10D0, hi: 0x10F6, stride: 1 },
    unicode::Range16 { lo: 0x1100, hi: 0x1100, stride: 1 },
    unicode::Range16 { lo: 0x1102, hi: 0x1103, stride: 1 },
    unicode::Range16 { lo: 0x1105, hi: 0x1107, stride: 1 },
    unicode::Range16 { lo: 0x1109, hi: 0x1109, stride: 1 },
    unicode::Range16 { lo: 0x110B, hi: 0x110C, stride: 1 },
    unicode::Range16 { lo: 0x110E, hi: 0x1112, stride: 1 },
    unicode::Range16 { lo: 0x113C, hi: 0x1140, stride: 2 },
    unicode::Range16 { lo: 0x114C, hi: 0x1150, stride: 2 },
    unicode::Range16 { lo: 0x1154, hi: 0x1155, stride: 1 },
    unicode::Range16 { lo: 0x1159, hi: 0x1159, stride: 1 },
    unicode::Range16 { lo: 0x115F, hi: 0x1161, stride: 1 },
    unicode::Range16 { lo: 0x1163, hi: 0x1169, stride: 2 },
    unicode::Range16 { lo: 0x116D, hi: 0x116E, stride: 1 },
    unicode::Range16 { lo: 0x1172, hi: 0x1173, stride: 1 },
    unicode::Range16 { lo: 0x1175, hi: 0x119E, stride: 0x119E - 0x1175 },
    unicode::Range16 { lo: 0x11A8, hi: 0x11AB, stride: 0x11AB - 0x11A8 },
    unicode::Range16 { lo: 0x11AE, hi: 0x11AF, stride: 1 },
    unicode::Range16 { lo: 0x11B7, hi: 0x11B8, stride: 1 },
    unicode::Range16 { lo: 0x11BA, hi: 0x11BA, stride: 1 },
    unicode::Range16 { lo: 0x11BC, hi: 0x11C2, stride: 1 },
    unicode::Range16 { lo: 0x11EB, hi: 0x11F0, stride: 0x11F0 - 0x11EB },
    unicode::Range16 { lo: 0x11F9, hi: 0x11F9, stride: 1 },
    unicode::Range16 { lo: 0x1E00, hi: 0x1E9B, stride: 1 },
    unicode::Range16 { lo: 0x1EA0, hi: 0x1EF9, stride: 1 },
    unicode::Range16 { lo: 0x1F00, hi: 0x1F15, stride: 1 },
    unicode::Range16 { lo: 0x1F18, hi: 0x1F1D, stride: 1 },
    unicode::Range16 { lo: 0x1F20, hi: 0x1F45, stride: 1 },
    unicode::Range16 { lo: 0x1F48, hi: 0x1F4D, stride: 1 },
    unicode::Range16 { lo: 0x1F50, hi: 0x1F57, stride: 1 },
    unicode::Range16 { lo: 0x1F59, hi: 0x1F5B, stride: 0x1F5B - 0x1F59 },
    unicode::Range16 { lo: 0x1F5D, hi: 0x1F5D, stride: 1 },
    unicode::Range16 { lo: 0x1F5F, hi: 0x1F7D, stride: 1 },
    unicode::Range16 { lo: 0x1F80, hi: 0x1FB4, stride: 1 },
    unicode::Range16 { lo: 0x1FB6, hi: 0x1FBC, stride: 1 },
    unicode::Range16 { lo: 0x1FBE, hi: 0x1FBE, stride: 1 },
    unicode::Range16 { lo: 0x1FC2, hi: 0x1FC4, stride: 1 },
    unicode::Range16 { lo: 0x1FC6, hi: 0x1FCC, stride: 1 },
    unicode::Range16 { lo: 0x1FD0, hi: 0x1FD3, stride: 1 },
    unicode::Range16 { lo: 0x1FD6, hi: 0x1FDB, stride: 1 },
    unicode::Range16 { lo: 0x1FE0, hi: 0x1FEC, stride: 1 },
    unicode::Range16 { lo: 0x1FF2, hi: 0x1FF4, stride: 1 },
    unicode::Range16 { lo: 0x1FF6, hi: 0x1FFC, stride: 1 },
    unicode::Range16 { lo: 0x2126, hi: 0x2126, stride: 1 },
    unicode::Range16 { lo: 0x212A, hi: 0x212B, stride: 1 },
    unicode::Range16 { lo: 0x212E, hi: 0x212E, stride: 1 },
    unicode::Range16 { lo: 0x2180, hi: 0x2182, stride: 1 },
    unicode::Range16 { lo: 0x3007, hi: 0x3007, stride: 1 },
    unicode::Range16 { lo: 0x3021, hi: 0x3029, stride: 1 },
    unicode::Range16 { lo: 0x3041, hi: 0x3094, stride: 1 },
    unicode::Range16 { lo: 0x30A1, hi: 0x30FA, stride: 1 },
    unicode::Range16 { lo: 0x3105, hi: 0x312C, stride: 1 },
    unicode::Range16 { lo: 0x4E00, hi: 0x9FA5, stride: 1 },
    unicode::Range16 { lo: 0xAC00, hi: 0xD7A3, stride: 1 }
] }

let second = &unicode::RangeTable { r16: [
    unicode::Range16 { lo: 0x002D, hi: 0x002E, stride: 1 },
    unicode::Range16 { lo: 0x0030, hi: 0x0039, stride: 1 },
    unicode::Range16 { lo: 0x00B7, hi: 0x00B7, stride: 1 },
    unicode::Range16 { lo: 0x02D0, hi: 0x02D1, stride: 1 },
    unicode::Range16 { lo: 0x0300, hi: 0x0345, stride: 1 },
    unicode::Range16 { lo: 0x0360, hi: 0x0361, stride: 1 },
    unicode::Range16 { lo: 0x0387, hi: 0x0387, stride: 1 },
    unicode::Range16 { lo: 0x0483, hi: 0x0486, stride: 1 },
    unicode::Range16 { lo: 0x0591, hi: 0x05A1, stride: 1 },
    unicode::Range16 { lo: 0x05A3, hi: 0x05B9, stride: 1 },
    unicode::Range16 { lo: 0x05BB, hi: 0x05BD, stride: 1 },
    unicode::Range16 { lo: 0x05BF, hi: 0x05BF, stride: 1 },
    unicode::Range16 { lo: 0x05C1, hi: 0x05C2, stride: 1 },
    unicode::Range16 { lo: 0x05C4, hi: 0x0640, stride: 0x0640 - 0x05C4 },
    unicode::Range16 { lo: 0x064B, hi: 0x0652, stride: 1 },
    unicode::Range16 { lo: 0x0660, hi: 0x0669, stride: 1 },
    unicode::Range16 { lo: 0x0670, hi: 0x0670, stride: 1 },
    unicode::Range16 { lo: 0x06D6, hi: 0x06DC, stride: 1 },
    unicode::Range16 { lo: 0x06DD, hi: 0x06DF, stride: 1 },
    unicode::Range16 { lo: 0x06E0, hi: 0x06E4, stride: 1 },
    unicode::Range16 { lo: 0x06E7, hi: 0x06E8, stride: 1 },
    unicode::Range16 { lo: 0x06EA, hi: 0x06ED, stride: 1 },
    unicode::Range16 { lo: 0x06F0, hi: 0x06F9, stride: 1 },
    unicode::Range16 { lo: 0x0901, hi: 0x0903, stride: 1 },
    unicode::Range16 { lo: 0x093C, hi: 0x093C, stride: 1 },
    unicode::Range16 { lo: 0x093E, hi: 0x094C, stride: 1 },
    unicode::Range16 { lo: 0x094D, hi: 0x094D, stride: 1 },
    unicode::Range16 { lo: 0x0951, hi: 0x0954, stride: 1 },
    unicode::Range16 { lo: 0x0962, hi: 0x0963, stride: 1 },
    unicode::Range16 { lo: 0x0966, hi: 0x096F, stride: 1 },
    unicode::Range16 { lo: 0x0981, hi: 0x0983, stride: 1 },
    unicode::Range16 { lo: 0x09BC, hi: 0x09BC, stride: 1 },
    unicode::Range16 { lo: 0x09BE, hi: 0x09BF, stride: 1 },
    unicode::Range16 { lo: 0x09C0, hi: 0x09C4, stride: 1 },
    unicode::Range16 { lo: 0x09C7, hi: 0x09C8, stride: 1 },
    unicode::Range16 { lo: 0x09CB, hi: 0x09CD, stride: 1 },
    unicode::Range16 { lo: 0x09D7, hi: 0x09D7, stride: 1 },
    unicode::Range16 { lo: 0x09E2, hi: 0x09E3, stride: 1 },
    unicode::Range16 { lo: 0x09E6, hi: 0x09EF, stride: 1 },
    unicode::Range16 { lo: 0x0A02, hi: 0x0A3C, stride: 0x3A },
    unicode::Range16 { lo: 0x0A3E, hi: 0x0A3F, stride: 1 },
    unicode::Range16 { lo: 0x0A40, hi: 0x0A42, stride: 1 },
    unicode::Range16 { lo: 0x0A47, hi: 0x0A48, stride: 1 },
    unicode::Range16 { lo: 0x0A4B, hi: 0x0A4D, stride: 1 },
    unicode::Range16 { lo: 0x0A66, hi: 0x0A6F, stride: 1 },
    unicode::Range16 { lo: 0x0A70, hi: 0x0A71, stride: 1 },
    unicode::Range16 { lo: 0x0A81, hi: 0x0A83, stride: 1 },
    unicode::Range16 { lo: 0x0ABC, hi: 0x0ABC, stride: 1 },
    unicode::Range16 { lo: 0x0ABE, hi: 0x0AC5, stride: 1 },
    unicode::Range16 { lo: 0x0AC7, hi: 0x0AC9, stride: 1 },
    unicode::Range16 { lo: 0x0ACB, hi: 0x0ACD, stride: 1 },
    unicode::Range16 { lo: 0x0AE6, hi: 0x0AEF, stride: 1 },
    unicode::Range16 { lo: 0x0B01, hi: 0x0B03, stride: 1 },
    unicode::Range16 { lo: 0x0B3C, hi: 0x0B3C, stride: 1 },
    unicode::Range16 { lo: 0x0B3E, hi: 0x0B43, stride: 1 },
    unicode::Range16 { lo: 0x0B47, hi: 0x0B48, stride: 1 },
    unicode::Range16 { lo: 0x0B4B, hi: 0x0B4D, stride: 1 },
    unicode::Range16 { lo: 0x0B56, hi: 0x0B57, stride: 1 },
    unicode::Range16 { lo: 0x0B66, hi: 0x0B6F, stride: 1 },
    unicode::Range16 { lo: 0x0B82, hi: 0x0B83, stride: 1 },
    unicode::Range16 { lo: 0x0BBE, hi: 0x0BC2, stride: 1 },
    unicode::Range16 { lo: 0x0BC6, hi: 0x0BC8, stride: 1 },
    unicode::Range16 { lo: 0x0BCA, hi: 0x0BCD, stride: 1 },
    unicode::Range16 { lo: 0x0BD7, hi: 0x0BD7, stride: 1 },
    unicode::Range16 { lo: 0x0BE7, hi: 0x0BEF, stride: 1 },
    unicode::Range16 { lo: 0x0C01, hi: 0x0C03, stride: 1 },
    unicode::Range16 { lo: 0x0C3E, hi: 0x0C44, stride: 1 },
    unicode::Range16 { lo: 0x0C46, hi: 0x0C48, stride: 1 },
    unicode::Range16 { lo: 0x0C4A, hi: 0x0C4D, stride: 1 },
    unicode::Range16 { lo: 0x0C55, hi: 0x0C56, stride: 1 },
    unicode::Range16 { lo: 0x0C66, hi: 0x0C6F, stride: 1 },
    unicode::Range16 { lo: 0x0C82, hi: 0x0C83, stride: 1 },
    unicode::Range16 { lo: 0x0CBE, hi: 0x0CC4, stride: 1 },
    unicode::Range16 { lo: 0x0CC6, hi: 0x0CC8, stride: 1 },
    unicode::Range16 { lo: 0x0CCA, hi: 0x0CCD, stride: 1 },
    unicode::Range16 { lo: 0x0CD5, hi: 0x0CD6, stride: 1 },
    unicode::Range16 { lo: 0x0CE6, hi: 0x0CEF, stride: 1 },
    unicode::Range16 { lo: 0x0D02, hi: 0x0D03, stride: 1 },
    unicode::Range16 { lo: 0x0D3E, hi: 0x0D43, stride: 1 },
    unicode::Range16 { lo: 0x0D46, hi: 0x0D48, stride: 1 },
    unicode::Range16 { lo: 0x0D4A, hi: 0x0D4D, stride: 1 },
    unicode::Range16 { lo: 0x0D57, hi: 0x0D57, stride: 1 },
    unicode::Range16 { lo: 0x0D66, hi: 0x0D6F, stride: 1 },
    unicode::Range16 { lo: 0x0E31, hi: 0x0E31, stride: 1 },
    unicode::Range16 { lo: 0x0E34, hi: 0x0E3A, stride: 1 },
    unicode::Range16 { lo: 0x0E46, hi: 0x0E46, stride: 1 },
    unicode::Range16 { lo: 0x0E47, hi: 0x0E4E, stride: 1 },
    unicode::Range16 { lo: 0x0E50, hi: 0x0E59, stride: 1 },
    unicode::Range16 { lo: 0x0EB1, hi: 0x0EB1, stride: 1 },
    unicode::Range16 { lo: 0x0EB4, hi: 0x0EB9, stride: 1 },
    unicode::Range16 { lo: 0x0EBB, hi: 0x0EBC, stride: 1 },
    unicode::Range16 { lo: 0x0EC6, hi: 0x0EC6, stride: 1 },
    unicode::Range16 { lo: 0x0EC8, hi: 0x0ECD, stride: 1 },
    unicode::Range16 { lo: 0x0ED0, hi: 0x0ED9, stride: 1 },
    unicode::Range16 { lo: 0x0F18, hi: 0x0F19, stride: 1 },
    unicode::Range16 { lo: 0x0F20, hi: 0x0F29, stride: 1 },
    unicode::Range16 { lo: 0x0F35, hi: 0x0F39, stride: 2 },
    unicode::Range16 { lo: 0x0F3E, hi: 0x0F3F, stride: 1 },
    unicode::Range16 { lo: 0x0F71, hi: 0x0F84, stride: 1 },
    unicode::Range16 { lo: 0x0F86, hi: 0x0F8B, stride: 1 },
    unicode::Range16 { lo: 0x0F90, hi: 0x0F95, stride: 1 },
    unicode::Range16 { lo: 0x0F97, hi: 0x0F97, stride: 1 },
    unicode::Range16 { lo: 0x0F99, hi: 0x0FAD, stride: 1 },
    unicode::Range16 { lo: 0x0FB1, hi: 0x0FB7, stride: 1 },
    unicode::Range16 { lo: 0x0FB9, hi: 0x0FB9, stride: 1 },
    unicode::Range16 { lo: 0x20D0, hi: 0x20DC, stride: 1 },
    unicode::Range16 { lo: 0x20E1, hi: 0x3005, stride: 0x3005 - 0x20E1 },
    unicode::Range16 { lo: 0x302A, hi: 0x302F, stride: 1 },
    unicode::Range16 { lo: 0x3031, hi: 0x3035, stride: 1 },
    unicode::Range16 { lo: 0x3099, hi: 0x309A, stride: 1 },
    unicode::Range16 { lo: 0x309D, hi: 0x309E, stride: 1 },
    unicode::Range16 { lo: 0x30FC, hi: 0x30FE, stride: 1 }
] }

// html_entity is an entity map containing translations for the
// standard HTML entity characters.
// See the `Decoder.strict` and `Decoder.entity` fields' documentation.
export let html_entity: {string: string} = html_entity_inner

let html_entity_inner: {string: string} = {
    "nbsp": "\u00A0",
    "iexcl": "\u00A1",
    "cent": "\u00A2",
    "pound": "\u00A3",
    "curren": "\u00A4",
    "yen": "\u00A5",
    "brvbar": "\u00A6",
    "sect": "\u00A7",
    "uml": "\u00A8",
    "copy": "\u00A9",
    "ordf": "\u00AA",
    "laquo": "\u00AB",
    "not": "\u00AC",
    "shy": "\u00AD",
    "reg": "\u00AE",
    "macr": "\u00AF",
    "deg": "\u00B0",
    "plusmn": "\u00B1",
    "sup2": "\u00B2",
    "sup3": "\u00B3",
    "acute": "\u00B4",
    "micro": "\u00B5",
    "para": "\u00B6",
    "middot": "\u00B7",
    "cedil": "\u00B8",
    "sup1": "\u00B9",
    "ordm": "\u00BA",
    "raquo": "\u00BB",
    "frac14": "\u00BC",
    "frac12": "\u00BD",
    "frac34": "\u00BE",
    "iquest": "\u00BF",
    "Agrave": "\u00C0",
    "Aacute": "\u00C1",
    "Acirc": "\u00C2",
    "Atilde": "\u00C3",
    "Auml": "\u00C4",
    "Aring": "\u00C5",
    "AElig": "\u00C6",
    "Ccedil": "\u00C7",
    "Egrave": "\u00C8",
    "Eacute": "\u00C9",
    "Ecirc": "\u00CA",
    "Euml": "\u00CB",
    "Igrave": "\u00CC",
    "Iacute": "\u00CD",
    "Icirc": "\u00CE",
    "Iuml": "\u00CF",
    "ETH": "\u00D0",
    "Ntilde": "\u00D1",
    "Ograve": "\u00D2",
    "Oacute": "\u00D3",
    "Ocirc": "\u00D4",
    "Otilde": "\u00D5",
    "Ouml": "\u00D6",
    "times": "\u00D7",
    "Oslash": "\u00D8",
    "Ugrave": "\u00D9",
    "Uacute": "\u00DA",
    "Ucirc": "\u00DB",
    "Uuml": "\u00DC",
    "Yacute": "\u00DD",
    "THORN": "\u00DE",
    "szlig": "\u00DF",
    "agrave": "\u00E0",
    "aacute": "\u00E1",
    "acirc": "\u00E2",
    "atilde": "\u00E3",
    "auml": "\u00E4",
    "aring": "\u00E5",
    "aelig": "\u00E6",
    "ccedil": "\u00E7",
    "egrave": "\u00E8",
    "eacute": "\u00E9",
    "ecirc": "\u00EA",
    "euml": "\u00EB",
    "igrave": "\u00EC",
    "iacute": "\u00ED",
    "icirc": "\u00EE",
    "iuml": "\u00EF",
    "eth": "\u00F0",
    "ntilde": "\u00F1",
    "ograve": "\u00F2",
    "oacute": "\u00F3",
    "ocirc": "\u00F4",
    "otilde": "\u00F5",
    "ouml": "\u00F6",
    "divide": "\u00F7",
    "oslash": "\u00F8",
    "ugrave": "\u00F9",
    "uacute": "\u00FA",
    "ucirc": "\u00FB",
    "uuml": "\u00FC",
    "yacute": "\u00FD",
    "thorn": "\u00FE",
    "yuml": "\u00FF",
    "fnof": "\u0192",
    "Alpha": "\u0391",
    "Beta": "\u0392",
    "Gamma": "\u0393",
    "Delta": "\u0394",
    "Epsilon": "\u0395",
    "Zeta": "\u0396",
    "Eta": "\u0397",
    "Theta": "\u0398",
    "Iota": "\u0399",
    "Kappa": "\u039A",
    "Lambda": "\u039B",
    "Mu": "\u039C",
    "Nu": "\u039D",
    "Xi": "\u039E",
    "Omicron": "\u039F",
    "Pi": "\u03A0",
    "Rho": "\u03A1",
    "Sigma": "\u03A3",
    "Tau": "\u03A4",
    "Upsilon": "\u03A5",
    "Phi": "\u03A6",
    "Chi": "\u03A7",
    "Psi": "\u03A8",
    "Omega": "\u03A9",
    "alpha": "\u03B1",
    "beta": "\u03B2",
    "gamma": "\u03B3",
    "delta": "\u03B4",
    "epsilon": "\u03B5",
    "zeta": "\u03B6",
    "eta": "\u03B7",
    "theta": "\u03B8",
    "iota": "\u03B9",
    "kappa": "\u03BA",
    "lambda": "\u03BB",
    "mu": "\u03BC",
    "nu": "\u03BD",
    "xi": "\u03BE",
    "omicron": "\u03BF",
    "pi": "\u03C0",
    "rho": "\u03C1",
    "sigmaf": "\u03C2",
    "sigma": "\u03C3",
    "tau": "\u03C4",
    "upsilon": "\u03C5",
    "phi": "\u03C6",
    "chi": "\u03C7",
    "psi": "\u03C8",
    "omega": "\u03C9",
    "thetasym": "\u03D1",
    "upsih": "\u03D2",
    "piv": "\u03D6",
    "bull": "\u2022",
    "hellip": "\u2026",
    "prime": "\u2032",
    "Prime": "\u2033",
    "oline": "\u203E",
    "frasl": "\u2044",
    "weierp": "\u2118",
    "image": "\u2111",
    "real": "\u211C",
    "trade": "\u2122",
    "alefsym": "\u2135",
    "larr": "\u2190",
    "uarr": "\u2191",
    "rarr": "\u2192",
    "darr": "\u2193",
    "harr": "\u2194",
    "crarr": "\u21B5",
    "lArr": "\u21D0",
    "uArr": "\u21D1",
    "rArr": "\u21D2",
    "dArr": "\u21D3",
    "hArr": "\u21D4",
    "forall": "\u2200",
    "part": "\u2202",
    "exist": "\u2203",
    "empty": "\u2205",
    "nabla": "\u2207",
    "isin": "\u2208",
    "notin": "\u2209",
    "ni": "\u220B",
    "prod": "\u220F",
    "sum": "\u2211",
    "minus": "\u2212",
    "lowast": "\u2217",
    "radic": "\u221A",
    "prop": "\u221D",
    "infin": "\u221E",
    "ang": "\u2220",
    "and": "\u2227",
    "or": "\u2228",
    "cap": "\u2229",
    "cup": "\u222A",
    "int": "\u222B",
    "there4": "\u2234",
    "sim": "\u223C",
    "cong": "\u2245",
    "asymp": "\u2248",
    "ne": "\u2260",
    "equiv": "\u2261",
    "le": "\u2264",
    "ge": "\u2265",
    "sub": "\u2282",
    "sup": "\u2283",
    "nsub": "\u2284",
    "sube": "\u2286",
    "supe": "\u2287",
    "oplus": "\u2295",
    "otimes": "\u2297",
    "perp": "\u22A5",
    "sdot": "\u22C5",
    "lceil": "\u2308",
    "rceil": "\u2309",
    "lfloor": "\u230A",
    "rfloor": "\u230B",
    "lang": "\u2329",
    "rang": "\u232A",
    "loz": "\u25CA",
    "spades": "\u2660",
    "clubs": "\u2663",
    "hearts": "\u2665",
    "diams": "\u2666",
    "quot": "\u0022",
    "amp": "\u0026",
    "lt": "\u003C",
    "gt": "\u003E",
    "OElig": "\u0152",
    "oelig": "\u0153",
    "Scaron": "\u0160",
    "scaron": "\u0161",
    "Yuml": "\u0178",
    "circ": "\u02C6",
    "tilde": "\u02DC",
    "ensp": "\u2002",
    "emsp": "\u2003",
    "thinsp": "\u2009",
    "zwnj": "\u200C",
    "zwj": "\u200D",
    "lrm": "\u200E",
    "rlm": "\u200F",
    "ndash": "\u2013",
    "mdash": "\u2014",
    "lsquo": "\u2018",
    "rsquo": "\u2019",
    "sbquo": "\u201A",
    "ldquo": "\u201C",
    "rdquo": "\u201D",
    "bdquo": "\u201E",
    "dagger": "\u2020",
    "Dagger": "\u2021",
    "permil": "\u2030",
    "lsaquo": "\u2039",
    "rsaquo": "\u203A",
    "euro": "\u20AC",
}

// html_auto_close is the set of HTML elements that
// should be considered to close automatically.
// See the `Decoder.strict` and `Decoder.entity` fields' documentation.
export let html_auto_close: [string] = html_auto_close_inner

let html_auto_close_inner = [
    "basefont", "br", "area", "link", "img", "param", "hr", "input", "col", "frame", "isindex",
    "base", "meta"
]

let esc_quot = "&#34;" as [byte]

let esc_apos = "&#39;" as [byte]

let esc_amp = "&amp;" as [byte]

let esc_lt = "&lt;" as [byte]

let esc_gt = "&gt;" as [byte]

let esc_tab = "&#x9;" as [byte]

let esc_nl = "&#xA;" as [byte]

let esc_cr = "&#xD;" as [byte]

let esc_fffd = "\uFFFD" as [byte]

// escape_text writes to w the properly escaped XML equivalent
// of the plain text data s.
export function escape_text(w: io::Writer, s: [byte]) -> Error {
    return escape_text_inner(w, s, true)
}

// escape_text_inner writes to w the properly escaped XML equivalent
// of the plain text data s. If escapeNewline is true, newline
// characters will be escaped.
function escape_text_inner(w: io::Writer, s: [byte], escape_newline: boolean) -> Error {
    let mutable esc: [byte] = nil
    let mutable last = 0
    {
        let mutable i = 0
        while i < s.length() {
            let (r, width) = utf8::decode_rune(s[i..])
            i += width
            when r is {
                '"' => {
                    esc = esc_quot
                }
                '\'' => {
                    esc = esc_apos
                }
                '&' => {
                    esc = esc_amp
                }
                '<' => {
                    esc = esc_lt
                }
                '>' => {
                    esc = esc_gt
                }
                '\t' => {
                    esc = esc_tab
                }
                '\n' => {
                    if not escape_newline {
                        continue
                    }
                    esc = esc_nl
                }
                '\r' => {
                    esc = esc_cr
                }
                _ => {
                    if not is_in_character_range(r) or (r == 0xFFFD and width == 1) {
                        esc = esc_fffd
                        break
                    }
                    continue
                }
            }
            {
                let (_, err) = w.write(s[last..<i - width])
                if err != nil {
                    return err
                }
            }
            {
                let (_, err) = w.write(esc)
                if err != nil {
                    return err
                }
            }
            last = i
        }
    }
    let (_, err) = w.write(s[last..])
    return err
}

// Printer.escape_string writes to p the properly escaped XML equivalent
// of the plain text data s.
export function (mutable p: &Printer).escape_string(s: string) {
    let mutable esc: [byte] = nil
    let mutable last = 0
    {
        let mutable i = 0
        while i < s.length() {
            let (r, width) = utf8::decode_rune_in_string(s[i..])
            i += width
            when r is {
                '"' => {
                    esc = esc_quot
                }
                '\'' => {
                    esc = esc_apos
                }
                '&' => {
                    esc = esc_amp
                }
                '<' => {
                    esc = esc_lt
                }
                '>' => {
                    esc = esc_gt
                }
                '\t' => {
                    esc = esc_tab
                }
                '\n' => {
                    esc = esc_nl
                }
                '\r' => {
                    esc = esc_cr
                }
                _ => {
                    if not is_in_character_range(r) or (r == 0xFFFD and width == 1) {
                        esc = esc_fffd
                        break
                    }
                    continue
                }
            }
            p.write_string(s[last..<i - width])
            p.write(esc)
            last = i
        }
    }
    p.write_string(s[last..])
}

// escape is like `escape_text` but omits the error return value.
// It is provided for backwards compatibility with Go 1.0.
// Code targeting Go 1.1 or later should use `escape_text`.
export function escape(w: io::Writer, s: [byte]) {
    escape_text(w, s)
}

let cdata_start = "<![CDATA[" as [byte]

let cdata_end = "]]>" as [byte]

let cdata_escape = "]]]]><![CDATA[>" as [byte]

// emit_cdata writes to w the CDATA-wrapped plain text data s.
// It escapes CDATA directives nested in s.
function emit_cdata(w: io::Writer, mutable s: [byte]) -> Error {
    if s.length() == 0 {
        return nil
    }
    {
        let (_, err) = w.write(cdata_start)
        if err != nil {
            return err
        }
    }
    loop {
        let (before, after, ok) = bytes::cut(s, cdata_end)
        if not ok {
            break
        }
        {
            let (_, err) = w.write(before)
            if err != nil {
                return err
            }
        }
        {
            let (_, err) = w.write(cdata_escape)
            if err != nil {
                return err
            }
        }
        s = after
    }
    {
        let (_, err) = w.write(s)
        if err != nil {
            return err
        }
    }
    let (_, err) = w.write(cdata_end)
    return err
}

// proc_inst parses the `param="..."` or `param='...'`
// value out of the provided string, returning "" if not found.
function proc_inst(mutable param: string, s: string) -> string {
    param = param + "="
    let lenp = param.length()
    let mutable i = 0
    let mutable sep: byte = 0
    while i < s.length() {
        let sub = s[i..]
        let k = strings::index(sub, param)
        if k < 0 or lenp + k >= sub.length() {
            return ""
        }
        i += lenp + k + 1
        {
            let c = sub[lenp + k]
            if c == '\'' or c == '"' {
                sep = c
                break
            }
        }
    }
    if sep == 0 {
        return ""
    }
    let j = strings::index_byte(s[i..], sep)
    if j < 0 {
        return ""
    }
    return s[i..<i + j]
}
