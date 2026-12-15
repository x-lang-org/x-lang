// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package dnsmessage provides a mostly RFC 1035 compliant implementation of
// DNS message packing and unpacking.
//
// The package also supports messages with Extension Mechanisms for DNS
// (EDNS(0)) as defined in RFC 6891.
//
// This implementation is designed to minimize heap allocations and avoid
// unnecessary packing and unpacking as much as possible.

// X 0.0.3 — src/vendor/golang.org/x/net/dns/dnsmessage/message.x
module dnsmessage

import errors

// A Type is the type of a DNS Resource Record, as defined in the [IANA registry].
// [IANA registry]: https://www.iana.org/assignments/dns-parameters/dns-parameters.xhtml#dns-parameters-4
export type Type = uint16

// ResourceHeader.Type and Question.Type
export const TYPE_A: Type = 1

export const TYPE_NS: Type = 2

export const TYPE_CNAME: Type = 5

export const TYPE_SOA: Type = 6

export const TYPE_PTR: Type = 12

export const TYPE_MX: Type = 15

export const TYPE_TXT: Type = 16

export const TYPE_AAAA: Type = 28

export const TYPE_SRV: Type = 33

export const TYPE_OPT: Type = 41

export const TYPE_SVCB: Type = 64

export const TYPE_HTTPS: Type = 65

// Question.Type
export const TYPE_WKS: Type = 11

export const TYPE_HINFO: Type = 13

export const TYPE_MINFO: Type = 14

export const TYPE_AXFR: Type = 252

export const TYPE_ALL: Type = 255

let type_names: {Type: string} = {
    TYPE_A: "TypeA",
    TYPE_NS: "TypeNS",
    TYPE_CNAME: "TypeCNAME",
    TYPE_SOA: "TypeSOA",
    TYPE_PTR: "TypePTR",
    TYPE_MX: "TypeMX",
    TYPE_TXT: "TypeTXT",
    TYPE_AAAA: "TypeAAAA",
    TYPE_SRV: "TypeSRV",
    TYPE_OPT: "TypeOPT",
    TYPE_SVCB: "TypeSVCB",
    TYPE_HTTPS: "TypeHTTPS",
    TYPE_WKS: "TypeWKS",
    TYPE_HINFO: "TypeHINFO",
    TYPE_MINFO: "TypeMINFO",
    TYPE_AXFR: "TypeAXFR",
    TYPE_ALL: "TypeALL",
}

// Type.string implements fmt.Stringer.String.
export function (t: Type).string() -> string {
    {
        let (n, ok) = type_names[t]
        if ok {
            return n
        }
    }
    return print_uint16(t as uint16)
}

// Type.go_string implements fmt.GoStringer.GoString.
export function (t: Type).go_string() -> string {
    {
        let (n, ok) = type_names[t]
        if ok {
            return "dnsmessage." + n
        }
    }
    return print_uint16(t as uint16)
}

// A Class is a type of network.
export type Class = uint16

// ResourceHeader.Class and Question.Class
export const CLASS_INET: Class = 1

export const CLASS_CSNET: Class = 2

export const CLASS_CHAOS: Class = 3

export const CLASS_HESIOD: Class = 4

// Question.Class
export const CLASS_ANY: Class = 255

let class_names: {Class: string} = {
    CLASS_INET: "ClassINET",
    CLASS_CSNET: "ClassCSNET",
    CLASS_CHAOS: "ClassCHAOS",
    CLASS_HESIOD: "ClassHESIOD",
    CLASS_ANY: "ClassANY",
}

// Class.string implements fmt.Stringer.String.
export function (c: Class).string() -> string {
    {
        let (n, ok) = class_names[c]
        if ok {
            return n
        }
    }
    return print_uint16(c as uint16)
}

// Class.go_string implements fmt.GoStringer.GoString.
export function (c: Class).go_string() -> string {
    {
        let (n, ok) = class_names[c]
        if ok {
            return "dnsmessage." + n
        }
    }
    return print_uint16(c as uint16)
}

// An OpCode is a DNS operation code.
export type OpCode = uint16

// OpCode.go_string implements fmt.GoStringer.GoString.
export function (o: OpCode).go_string() -> string {
    return print_uint16(o as uint16)
}

// An RCode is a DNS response status code.
export type RCode = uint16

export const R_CODE_SUCCESS: RCode = 0

export const R_CODE_FORMAT_ERROR: RCode = 1

export const R_CODE_SERVER_FAILURE: RCode = 2

export const R_CODE_NAME_ERROR: RCode = 3

export const R_CODE_NOT_IMPLEMENTED: RCode = 4

export const R_CODE_REFUSED: RCode = 5

let r_code_names: {RCode: string} = {
    R_CODE_SUCCESS: "RCodeSuccess",
    R_CODE_FORMAT_ERROR: "RCodeFormatError",
    R_CODE_SERVER_FAILURE: "RCodeServerFailure",
    R_CODE_NAME_ERROR: "RCodeNameError",
    R_CODE_NOT_IMPLEMENTED: "RCodeNotImplemented",
    R_CODE_REFUSED: "RCodeRefused",
}

// RCode.string implements fmt.Stringer.String.
export function (r: RCode).string() -> string {
    {
        let (n, ok) = r_code_names[r]
        if ok {
            return n
        }
    }
    return print_uint16(r as uint16)
}

// RCode.go_string implements fmt.GoStringer.GoString.
export function (r: RCode).go_string() -> string {
    {
        let (n, ok) = r_code_names[r]
        if ok {
            return "dnsmessage." + n
        }
    }
    return print_uint16(r as uint16)
}

function print_padded_uint8(i: uint8) -> string {
    let b = i as byte
    return ([byte]) { b / 100 + '0', b / 10 % 10 + '0', b % 10 + '0' } as string
}

function print_uint8_bytes(mutable buf: [byte], i: uint8) -> [byte] {
    let b = i as byte
    if i >= 100 {
        buf = buf.appending(b / 100 + '0')
    }
    if i >= 10 {
        buf = buf.appending(b / 10 % 10 + '0')
    }
    return buf.appending(b % 10 + '0')
}

function print_byte_slice(b: [byte]) -> string {
    if b.length() == 0 {
        return ""
    }
    let mutable buf = ([byte])::with_capacity(5 * b.length())
    buf = print_uint8_bytes(buf, b[0] as uint8)
    for n in b[1..] {
        buf = buf.appending_all([',', ' '])
        buf = print_uint8_bytes(buf, n as uint8)
    }
    return buf as string
}

const HEX_DIGITS = "0123456789abcdef"

function print_string(str: [byte]) -> string {
    let mutable buf = ([byte])::with_capacity(str.length())
    {
        let mutable i = 0
        while i < str.length() {
            let c = str[i]
            if c == '.' or c == '-' or c == ' ' or ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z') or ('0' <= c and c <= '9') {
                buf = buf.appending(c)
                i += 1
                continue
            }
            let upper = c >> 4
            let lower = (c << 4) >> 4
            buf = buf.appending_all(['\\', 'x', HEX_DIGITS[upper], HEX_DIGITS[lower]])
            i += 1
        }
    }
    return buf as string
}

function print_uint16(i: uint16) -> string {
    return print_uint32(i as uint32)
}

function print_uint32(mutable i: uint32) -> string {
    let mutable buf = ([byte])::with_length(10)
    {
        let mutable b = buf
        let mutable d = 1000000000 as uint32
        while d > 0 {
            b[0] = (i / d % 10 + '0') as byte
            if b[0] == '0' and b.length() == buf.length() and buf.length() > 1 {
                buf = buf[1..]
            }
            b = b[1..]
            i %= d
            d /= 10
        }
    }
    return buf as string
}

function print_bool(b: boolean) -> string {
    if b {
        return "true"
    }
    return "false"
}

// err_not_started indicates that the prerequisite information isn't
// available yet because the previous records haven't been appropriately
// parsed, skipped or finished.
export let err_not_started = errors::new("parsing/packing of this type isn't available yet")

// err_section_done indicated that all records in the section have been
// parsed or finished.
export let err_section_done = errors::new("parsing/packing of this section has completed")

let err_base_len = errors::new("insufficient data for base length type")

let err_calc_len = errors::new("insufficient data for calculated length type")

let err_reserved = errors::new("segment prefix is reserved")

let err_too_many_ptr = errors::new("too many pointers (>10)")

let err_invalid_ptr = errors::new("invalid pointer")

let err_invalid_name = errors::new("invalid dns name")

let err_nil_resouce_body = errors::new("nil resource body")

let err_resource_len = errors::new("insufficient data for resource body length")

let err_seg_too_long = errors::new("segment length too long")

let err_name_too_long = errors::new("name too long")

let err_zero_seg_len = errors::new("zero length segment")

let err_res_too_long = errors::new("resource length too long")

let err_too_many_questions = errors::new("too many Questions to pack (>65535)")

let err_too_many_answers = errors::new("too many Answers to pack (>65535)")

let err_too_many_authorities = errors::new("too many Authorities to pack (>65535)")

let err_too_many_additionals = errors::new("too many Additionals to pack (>65535)")

let err_non_canonical_name = errors::new("name is not in canonical format (it must end with a .)")

let err_string_too_long = errors::new("character string exceeds maximum length (255)")

let err_param_out_of_order = errors::new("parameter out of order")

let err_too_long_svcb_value = errors::new("value too long (>65535 bytes)")

// PACK_STARTING_CAP is the default initial buffer size allocated during
// packing.
// The starting capacity doesn't matter too much, but most DNS responses
// Will be <= 512 bytes as it is the limit for DNS over UDP.
const PACK_STARTING_CAP = 512

// UINT16_LEN is the length (in bytes) of a uint16.
const UINT16_LEN = 2

// UINT32_LEN is the length (in bytes) of a uint32.
const UINT32_LEN = 4

// HEADER_LEN is the length (in bytes) of a DNS header.
// A header is comprised of 6 uint16s and no padding.
const HEADER_LEN = 6 * UINT16_LEN

struct NestedError {
    s: string,
    err: Error,
}

// nestedError implements error.Error.
export function (e: &NestedError).error() -> string {
    return e.s + ": " + e.err.error()
}

// Header is a representation of a DNS message header.
export struct Header {
    export id: uint16,
    export response: boolean,
    export op_code: OpCode,
    export authoritative: boolean,
    export truncated: boolean,
    export recursion_desired: boolean,
    export recursion_available: boolean,
    export authentic_data: boolean,
    export checking_disabled: boolean,
    export r_code: RCode,
}

function (m: &Header).pack() -> (uint16, uint16) {
    let mutable id: uint16 = 0
    let mutable bits: uint16 = 0
    id = m.id
    bits = ((m.op_code as uint16) << 11) | (m.r_code as uint16)
    if m.recursion_available {
        bits |= HEADER_BIT_RA
    }
    if m.recursion_desired {
        bits |= HEADER_BIT_RD
    }
    if m.truncated {
        bits |= HEADER_BIT_TC
    }
    if m.authoritative {
        bits |= HEADER_BIT_AA
    }
    if m.response {
        bits |= HEADER_BIT_QR
    }
    if m.authentic_data {
        bits |= HEADER_BIT_AD
    }
    if m.checking_disabled {
        bits |= HEADER_BIT_CD
    }
    return (id, bits)
}

// Header.go_string implements fmt.GoStringer.GoString.
export function (m: &Header).go_string() -> string {
    return "dnsmessage.Header{" + "ID: " + print_uint16(m.id) + ", " + "Response: " + print_bool(m.response) + ", " + "OpCode: " + m.op_code.go_string() + ", " + "Authoritative: " + print_bool(m.authoritative) + ", " + "Truncated: " + print_bool(m.truncated) + ", " + "RecursionDesired: " + print_bool(m.recursion_desired) + ", " + "RecursionAvailable: " + print_bool(m.recursion_available) + ", " + "AuthenticData: " + print_bool(m.authentic_data) + ", " + "CheckingDisabled: " + print_bool(m.checking_disabled) + ", " + "RCode: " + m.r_code.go_string() + "}"
}

// Message is a representation of a DNS message.
export struct Message {
    export header: Header,
    export questions: [Question],
    export answers: [Resource],
    export authorities: [Resource],
    export additionals: [Resource],
}

type Section = uint8

const SECTION_NOT_STARTED: Section = 0

const SECTION_HEADER: Section = 1

const SECTION_QUESTIONS: Section = 2

const SECTION_ANSWERS: Section = 3

const SECTION_AUTHORITIES: Section = 4

const SECTION_ADDITIONALS: Section = 5

const SECTION_DONE: Section = 6

const HEADER_BIT_QR = 1 << 15

const HEADER_BIT_AA = 1 << 10

const HEADER_BIT_TC = 1 << 9

const HEADER_BIT_RD = 1 << 8

const HEADER_BIT_RA = 1 << 7

const HEADER_BIT_AD = 1 << 5

const HEADER_BIT_CD = 1 << 4

let section_names: {Section: string} = {
    SECTION_HEADER: "header",
    SECTION_QUESTIONS: "Question",
    SECTION_ANSWERS: "Answer",
    SECTION_AUTHORITIES: "Authority",
    SECTION_ADDITIONALS: "Additional",
}

// Header_inner is the wire format for a DNS message header.
struct Header_inner {
    id: uint16,
    bits: uint16,
    questions: uint16,
    answers: uint16,
    authorities: uint16,
    additionals: uint16,
}

function (h: &Header_inner).count(sec: Section) -> uint16 {
    when sec is {
        SECTION_QUESTIONS => {
            return h.questions
        }
        SECTION_ANSWERS => {
            return h.answers
        }
        SECTION_AUTHORITIES => {
            return h.authorities
        }
        SECTION_ADDITIONALS => {
            return h.additionals
        }
    }
    return 0
}

// Header.pack appends the wire format of the header to msg.
function (h: &Header_inner).pack(mutable msg: [byte]) -> [byte] {
    msg = pack_uint16(msg, h.id)
    msg = pack_uint16(msg, h.bits)
    msg = pack_uint16(msg, h.questions)
    msg = pack_uint16(msg, h.answers)
    msg = pack_uint16(msg, h.authorities)
    return pack_uint16(msg, h.additionals)
}

function (mutable h: &Header_inner).unpack(msg: [byte], off: integer) -> (integer, Error) {
    let mutable new_off = off
    let mutable err: Error = nil
    {
        (h.id, new_off, err) = unpack_uint16(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "id", err: err })
        }
    }
    {
        (h.bits, new_off, err) = unpack_uint16(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "bits", err: err })
        }
    }
    {
        (h.questions, new_off, err) = unpack_uint16(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "questions", err: err })
        }
    }
    {
        (h.answers, new_off, err) = unpack_uint16(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "answers", err: err })
        }
    }
    {
        (h.authorities, new_off, err) = unpack_uint16(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "authorities", err: err })
        }
    }
    {
        (h.additionals, new_off, err) = unpack_uint16(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "additionals", err: err })
        }
    }
    return (new_off, nil)
}

function (h: &Header_inner).header() -> Header {
    return Header {
        id: h.id,
        response: h.bits & HEADER_BIT_QR != 0,
        op_code: ((h.bits >> 11) as OpCode) & 0xF,
        authoritative: h.bits & HEADER_BIT_AA != 0,
        truncated: h.bits & HEADER_BIT_TC != 0,
        recursion_desired: h.bits & HEADER_BIT_RD != 0,
        recursion_available: h.bits & HEADER_BIT_RA != 0,
        authentic_data: h.bits & HEADER_BIT_AD != 0,
        checking_disabled: h.bits & HEADER_BIT_CD != 0,
        r_code: (h.bits & 0xF) as RCode,
    }
}

// A Resource is a DNS resource record.
export struct Resource {
    export header: ResourceHeader,
    export body: ResourceBody,
}

export function (mutable r: &Resource).go_string() -> string {
    return "dnsmessage.Resource{" + "Header: " + r.header.go_string() + ", Body: &" + r.body.go_string() + "}"
}

// A ResourceBody is a DNS resource record minus the header.
export interface ResourceBody {
    private function pack(msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error)
    private function real_type() -> Type
    function go_string() -> string
}

// Resource.pack appends the wire format of the Resource to msg.
function (mutable r: &Resource).pack(mutable msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    if r.body == nil {
        return (msg, err_nil_resouce_body)
    }
    let old_msg = msg
    r.header.type = r.body.real_type()
    let (_re_0_0, len_off, mutable err) = r.header.pack(msg, compression, compression_off)
    msg = _re_0_0
    if err != nil {
        return (msg, &NestedError { s: "ResourceHeader", err: err })
    }
    let pre_len = msg.length()
    (msg, err) = r.body.pack(msg, compression, compression_off)
    if err != nil {
        return (msg, &NestedError { s: "content", err: err })
    }
    {
        let err = r.header.fix_len(msg, len_off, pre_len)
        if err != nil {
            return (old_msg, err)
        }
    }
    return (msg, nil)
}

// A Parser allows incrementally parsing a DNS message.
// When parsing is started, the Header is parsed. Next, each Question can be
// either parsed or skipped. Alternatively, all Questions can be skipped at
// once. When all Questions have been parsed, attempting to parse Questions
// will return the `err_section_done` error.
// After all Questions have been either parsed or skipped, all
// Answers, Authorities and Additionals can be either parsed or skipped in the
// same way, and each type of Resource must be fully parsed or skipped before
// proceeding to the next type of Resource.
// Parser is safe to copy to preserve the parsing state.
// Note that there is no requirement to fully skip or parse the message.
export struct Parser {
    msg: [byte],
    header: Header_inner,
    section: Section,
    off: integer,
    index: integer,
    res_header_valid: boolean,
    res_header_offset: integer,
    res_header_type: Type,
    res_header_length: uint16,
}

// Parser.start parses the header and enables the parsing of Questions.
export function (mutable p: &Parser).start(msg: [byte]) -> (Header, Error) {
    if p.msg != nil {
        *p = Parser {}
    }
    p.msg = msg
    let mutable err: Error = nil
    {
        (p.off, err) = p.header.unpack(msg, 0)
        if err != nil {
            return (Header {}, &NestedError { s: "unpacking header", err: err })
        }
    }
    p.section = SECTION_QUESTIONS
    return (p.header.header(), nil)
}

function (mutable p: &Parser).check_advance(sec: Section) -> Error {
    if p.section < sec {
        return err_not_started
    }
    if p.section > sec {
        return err_section_done
    }
    p.res_header_valid = false
    if p.index == p.header.count(sec) as integer {
        p.index = 0
        p.section += 1
        return err_section_done
    }
    return nil
}

function (mutable p: &Parser).resource(sec: Section) -> (Resource, Error) {
    let mutable r = Resource {}
    let mutable err: Error = nil
    (r.header, err) = p.resource_header(sec)
    if err != nil {
        return (r, err)
    }
    p.res_header_valid = false
    (r.body, p.off, err) = unpack_resource_body(p.msg, p.off, r.header)
    if err != nil {
        return (Resource {}, &NestedError { s: "unpacking " + section_names[sec], err: err })
    }
    p.index += 1
    return (r, nil)
}

function (mutable p: &Parser).resource_header(sec: Section) -> (ResourceHeader, Error) {
    if p.res_header_valid {
        p.off = p.res_header_offset
    }
    {
        let err = p.check_advance(sec)
        if err != nil {
            return (ResourceHeader {}, err)
        }
    }
    let mutable hdr = ResourceHeader {}
    let (off, err) = hdr.unpack(p.msg, p.off)
    if err != nil {
        return (ResourceHeader {}, err)
    }
    p.res_header_valid = true
    p.res_header_offset = p.off
    p.res_header_type = hdr.type
    p.res_header_length = hdr.length
    p.off = off
    return (hdr, nil)
}

function (mutable p: &Parser).skip_resource(sec: Section) -> Error {
    if p.res_header_valid and p.section == sec {
        let new_off = p.off + (p.res_header_length as integer)
        if new_off > p.msg.length() {
            return err_resource_len
        }
        p.off = new_off
        p.res_header_valid = false
        p.index += 1
        return nil
    }
    {
        let err = p.check_advance(sec)
        if err != nil {
            return err
        }
    }
    let mutable err: Error = nil
    (p.off, err) = skip_resource(p.msg, p.off)
    if err != nil {
        return &NestedError { s: "skipping: " + section_names[sec], err: err }
    }
    p.index += 1
    return nil
}

// Parser.question parses a single Question.
export function (mutable p: &Parser).question() -> (Question, Error) {
    {
        let err = p.check_advance(SECTION_QUESTIONS)
        if err != nil {
            return (Question {}, err)
        }
    }
    let mutable name = Name {}
    let (mutable off, mutable err) = name.unpack(p.msg, p.off)
    if err != nil {
        return (Question {}, &NestedError { s: "unpacking Question.Name", err: err })
    }
    let (typ, _re_1_1, _re_2_2) = unpack_type(p.msg, off)
    off = _re_1_1
    err = _re_2_2
    if err != nil {
        return (Question {}, &NestedError { s: "unpacking Question.Type", err: err })
    }
    let (class_val, _re_3_1, _re_4_2) = unpack_class(p.msg, off)
    off = _re_3_1
    err = _re_4_2
    if err != nil {
        return (Question {}, &NestedError { s: "unpacking Question.Class", err: err })
    }
    p.off = off
    p.index += 1
    return (Question { name: name, type: typ, class: class_val }, nil)
}

// Parser.all_questions parses all Questions.
export function (mutable p: &Parser).all_questions() -> ([Question], Error) {
    let mutable qs = ([Question])::with_length(0)
    loop {
        let (q, err) = p.question()
        if err == err_section_done {
            return (qs, nil)
        }
        if err != nil {
            return (nil, err)
        }
        qs = qs.appending(q)
    }
}

// Parser.skip_question skips a single Question.
export function (mutable p: &Parser).skip_question() -> Error {
    {
        let err = p.check_advance(SECTION_QUESTIONS)
        if err != nil {
            return err
        }
    }
    let (mutable off, mutable err) = skip_name(p.msg, p.off)
    if err != nil {
        return &NestedError { s: "skipping Question Name", err: err }
    }
    {
        (off, err) = skip_type(p.msg, off)
        if err != nil {
            return &NestedError { s: "skipping Question Type", err: err }
        }
    }
    {
        (off, err) = skip_class(p.msg, off)
        if err != nil {
            return &NestedError { s: "skipping Question Class", err: err }
        }
    }
    p.off = off
    p.index += 1
    return nil
}

// Parser.skip_all_questions skips all Questions.
export function (mutable p: &Parser).skip_all_questions() -> Error {
    loop {
        {
            let err = p.skip_question()
            if err == err_section_done {
                return nil
            } else if err != nil {
                return err
            }
        }
    }
}

// Parser.answer_header parses a single Answer ResourceHeader.
export function (mutable p: &Parser).answer_header() -> (ResourceHeader, Error) {
    return p.resource_header(SECTION_ANSWERS)
}

// Parser.answer parses a single Answer Resource.
export function (mutable p: &Parser).answer() -> (Resource, Error) {
    return p.resource(SECTION_ANSWERS)
}

// Parser.all_answers parses all Answer Resources.
export function (mutable p: &Parser).all_answers() -> ([Resource], Error) {
    let mutable n = p.header.answers as integer
    if n > 20 {
        n = 20
    }
    let mutable as = ([Resource])::with_capacity(n)
    loop {
        let (a, err) = p.answer()
        if err == err_section_done {
            return (as, nil)
        }
        if err != nil {
            return (nil, err)
        }
        as = as.appending(a)
    }
}

// Parser.skip_answer skips a single Answer Resource.
// It does not perform a complete validation of the resource header, which means
// it may return a nil error when the [AnswerHeader] would actually return an error.
export function (mutable p: &Parser).skip_answer() -> Error {
    return p.skip_resource(SECTION_ANSWERS)
}

// Parser.skip_all_answers skips all Answer Resources.
export function (mutable p: &Parser).skip_all_answers() -> Error {
    loop {
        {
            let err = p.skip_answer()
            if err == err_section_done {
                return nil
            } else if err != nil {
                return err
            }
        }
    }
}

// Parser.authority_header parses a single Authority ResourceHeader.
export function (mutable p: &Parser).authority_header() -> (ResourceHeader, Error) {
    return p.resource_header(SECTION_AUTHORITIES)
}

// Parser.authority parses a single Authority Resource.
export function (mutable p: &Parser).authority() -> (Resource, Error) {
    return p.resource(SECTION_AUTHORITIES)
}

// Parser.all_authorities parses all Authority Resources.
export function (mutable p: &Parser).all_authorities() -> ([Resource], Error) {
    let mutable n = p.header.authorities as integer
    if n > 10 {
        n = 10
    }
    let mutable as = ([Resource])::with_capacity(n)
    loop {
        let (a, err) = p.authority()
        if err == err_section_done {
            return (as, nil)
        }
        if err != nil {
            return (nil, err)
        }
        as = as.appending(a)
    }
}

// Parser.skip_authority skips a single Authority Resource.
// It does not perform a complete validation of the resource header, which means
// it may return a nil error when the [AuthorityHeader] would actually return an error.
export function (mutable p: &Parser).skip_authority() -> Error {
    return p.skip_resource(SECTION_AUTHORITIES)
}

// Parser.skip_all_authorities skips all Authority Resources.
export function (mutable p: &Parser).skip_all_authorities() -> Error {
    loop {
        {
            let err = p.skip_authority()
            if err == err_section_done {
                return nil
            } else if err != nil {
                return err
            }
        }
    }
}

// Parser.additional_header parses a single Additional ResourceHeader.
export function (mutable p: &Parser).additional_header() -> (ResourceHeader, Error) {
    return p.resource_header(SECTION_ADDITIONALS)
}

// Parser.additional parses a single Additional Resource.
export function (mutable p: &Parser).additional() -> (Resource, Error) {
    return p.resource(SECTION_ADDITIONALS)
}

// Parser.all_additionals parses all Additional Resources.
export function (mutable p: &Parser).all_additionals() -> ([Resource], Error) {
    let mutable n = p.header.additionals as integer
    if n > 10 {
        n = 10
    }
    let mutable as = ([Resource])::with_capacity(n)
    loop {
        let (a, err) = p.additional()
        if err == err_section_done {
            return (as, nil)
        }
        if err != nil {
            return (nil, err)
        }
        as = as.appending(a)
    }
}

// Parser.skip_additional skips a single Additional Resource.
// It does not perform a complete validation of the resource header, which means
// it may return a nil error when the [AdditionalHeader] would actually return an error.
export function (mutable p: &Parser).skip_additional() -> Error {
    return p.skip_resource(SECTION_ADDITIONALS)
}

// Parser.skip_all_additionals skips all Additional Resources.
export function (mutable p: &Parser).skip_all_additionals() -> Error {
    loop {
        {
            let err = p.skip_additional()
            if err == err_section_done {
                return nil
            } else if err != nil {
                return err
            }
        }
    }
}

// Parser.cname_resource parses a single CNAMEResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).cname_resource() -> (CNAMEResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_CNAME {
        return (CNAMEResource {}, err_not_started)
    }
    let (r, err) = unpack_cname_resource(p.msg, p.off)
    if err != nil {
        return (CNAMEResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.mx_resource parses a single MXResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).mx_resource() -> (MXResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_MX {
        return (MXResource {}, err_not_started)
    }
    let (r, err) = unpack_mx_resource(p.msg, p.off)
    if err != nil {
        return (MXResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.ns_resource parses a single NSResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).ns_resource() -> (NSResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_NS {
        return (NSResource {}, err_not_started)
    }
    let (r, err) = unpack_ns_resource(p.msg, p.off)
    if err != nil {
        return (NSResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.ptr_resource parses a single PTRResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).ptr_resource() -> (PTRResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_PTR {
        return (PTRResource {}, err_not_started)
    }
    let (r, err) = unpack_ptr_resource(p.msg, p.off)
    if err != nil {
        return (PTRResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.soa_resource parses a single SOAResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).soa_resource() -> (SOAResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_SOA {
        return (SOAResource {}, err_not_started)
    }
    let (r, err) = unpack_soa_resource(p.msg, p.off)
    if err != nil {
        return (SOAResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.txt_resource parses a single TXTResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).txt_resource() -> (TXTResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_TXT {
        return (TXTResource {}, err_not_started)
    }
    let (r, err) = unpack_txt_resource(p.msg, p.off, p.res_header_length)
    if err != nil {
        return (TXTResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.srv_resource parses a single SRVResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).srv_resource() -> (SRVResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_SRV {
        return (SRVResource {}, err_not_started)
    }
    let (r, err) = unpack_srv_resource(p.msg, p.off)
    if err != nil {
        return (SRVResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.a_resource parses a single AResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).a_resource() -> (AResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_A {
        return (AResource {}, err_not_started)
    }
    let (r, err) = unpack_a_resource(p.msg, p.off)
    if err != nil {
        return (AResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.aaaa_resource parses a single AAAAResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).aaaa_resource() -> (AAAAResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_AAAA {
        return (AAAAResource {}, err_not_started)
    }
    let (r, err) = unpack_aaaa_resource(p.msg, p.off)
    if err != nil {
        return (AAAAResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.opt_resource parses a single OPTResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).opt_resource() -> (OPTResource, Error) {
    if not p.res_header_valid or p.res_header_type != TYPE_OPT {
        return (OPTResource {}, err_not_started)
    }
    let (r, err) = unpack_opt_resource(p.msg, p.off, p.res_header_length)
    if err != nil {
        return (OPTResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.unknown_resource parses a single UnknownResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).unknown_resource() -> (UnknownResource, Error) {
    if not p.res_header_valid {
        return (UnknownResource {}, err_not_started)
    }
    let (r, err) = unpack_unknown_resource(p.res_header_type, p.msg, p.off, p.res_header_length)
    if err != nil {
        return (UnknownResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Message.unpack parses a full Message.
export function (mutable m: &Message).unpack(msg: [byte]) -> Error {
    let mutable p = Parser {}
    let mutable err: Error = nil
    {
        (m.header, err) = p.start(msg)
        if err != nil {
            return err
        }
    }
    {
        (m.questions, err) = p.all_questions()
        if err != nil {
            return err
        }
    }
    {
        (m.answers, err) = p.all_answers()
        if err != nil {
            return err
        }
    }
    {
        (m.authorities, err) = p.all_authorities()
        if err != nil {
            return err
        }
    }
    {
        (m.additionals, err) = p.all_additionals()
        if err != nil {
            return err
        }
    }
    return nil
}

// Message.pack packs a full Message.
export function (mutable m: &Message).pack() -> ([byte], Error) {
    return m.append_pack(([byte])::with_capacity(PACK_STARTING_CAP))
}

// Message.append_pack is like Pack but appends the full Message to b and returns the
// extended buffer.
export function (mutable m: &Message).append_pack(b: [byte]) -> ([byte], Error) {
    if m.questions.length() > (~(0 as uint16)) as integer {
        return (nil, err_too_many_questions)
    }
    if m.answers.length() > (~(0 as uint16)) as integer {
        return (nil, err_too_many_answers)
    }
    if m.authorities.length() > (~(0 as uint16)) as integer {
        return (nil, err_too_many_authorities)
    }
    if m.additionals.length() > (~(0 as uint16)) as integer {
        return (nil, err_too_many_additionals)
    }
    let mutable h = Header_inner {}
    (h.id, h.bits) = m.header.pack()
    h.questions = m.questions.length() as uint16
    h.answers = m.answers.length() as uint16
    h.authorities = m.authorities.length() as uint16
    h.additionals = m.additionals.length() as uint16
    let compression_off = b.length()
    let mutable msg = h.pack(b)
    let compression = ({string: uint16})::new()
    for i in 0..<m.questions.length() {
        let mutable err: Error = nil
        {
            (msg, err) = m.questions[i].pack(msg, compression, compression_off)
            if err != nil {
                return (nil, &NestedError { s: "packing Question", err: err })
            }
        }
    }
    for i in 0..<m.answers.length() {
        let mutable err: Error = nil
        {
            (msg, err) = m.answers[i].pack(msg, compression, compression_off)
            if err != nil {
                return (nil, &NestedError { s: "packing Answer", err: err })
            }
        }
    }
    for i in 0..<m.authorities.length() {
        let mutable err: Error = nil
        {
            (msg, err) = m.authorities[i].pack(msg, compression, compression_off)
            if err != nil {
                return (nil, &NestedError { s: "packing Authority", err: err })
            }
        }
    }
    for i in 0..<m.additionals.length() {
        let mutable err: Error = nil
        {
            (msg, err) = m.additionals[i].pack(msg, compression, compression_off)
            if err != nil {
                return (nil, &NestedError { s: "packing Additional", err: err })
            }
        }
    }
    return (msg, nil)
}

// Message.go_string implements fmt.GoStringer.GoString.
export function (mutable m: &Message).go_string() -> string {
    let mutable s = "dnsmessage.Message{Header: " + m.header.go_string() + ", " + "Questions: []dnsmessage.Question{"
    if m.questions.length() > 0 {
        s += m.questions[0].go_string()
        for q in m.questions[1..] {
            s += ", " + q.go_string()
        }
    }
    s += "}, Answers: []dnsmessage.Resource{"
    if m.answers.length() > 0 {
        s += m.answers[0].go_string()
        for a in m.answers[1..] {
            s += ", " + a.go_string()
        }
    }
    s += "}, Authorities: []dnsmessage.Resource{"
    if m.authorities.length() > 0 {
        s += m.authorities[0].go_string()
        for a in m.authorities[1..] {
            s += ", " + a.go_string()
        }
    }
    s += "}, Additionals: []dnsmessage.Resource{"
    if m.additionals.length() > 0 {
        s += m.additionals[0].go_string()
        for a in m.additionals[1..] {
            s += ", " + a.go_string()
        }
    }
    return s + "}}"
}

// A Builder allows incrementally packing a DNS message.
// Example usage:
// buf := make([byte], 2, 514)
// b := NewBuilder(buf, Header{...})
// b.EnableCompression()
// // Optionally start a section and add things to that section.
// // Repeat adding sections as necessary.
// buf, err := b.Finish()
// // If err is nil, buf[2:] will contain the built bytes.
export struct Builder {
    msg: [byte],
    section: Section,
    header: Header_inner,
    start: integer,
    compression: {string: uint16},
}

// new_builder creates a new builder with compression disabled.
// Note: Most users will want to immediately enable compression with the
// EnableCompression method. See that method's comment for why you may or may
// not want to enable compression.
// The DNS message is appended to the provided initial buffer buf (which may be
// nil) as it is built. The final message is returned by the (*Builder).Finish
// method, which includes buf[:buf.length()] and may return the same underlying
// array if there was sufficient capacity in the slice.
export function new_builder(mutable buf: [byte], mutable h: Header) -> Builder {
    if buf == nil {
        buf = ([byte])::with_capacity(PACK_STARTING_CAP)
    }
    let mutable b = Builder { msg: buf, start: buf.length() }
    (b.header.id, b.header.bits) = h.pack()
    let hb: [byte; HEADER_LEN] = ([byte; 12])::zero()
    b.msg = b.msg.extend(hb[..])
    b.section = SECTION_HEADER
    return b
}

// Builder.enable_compression enables compression in the Builder.
// Leaving compression disabled avoids compression related allocations, but can
// result in larger message sizes. Be careful with this mode as it can cause
// messages to exceed the UDP size limit.
// According to RFC 1035, section 4.1.4, the use of compression is optional, but
// all implementations must accept both compressed and uncompressed DNS
// messages.
// Compression should be enabled before any sections are added for best results.
export function (mutable b: &Builder).enable_compression() {
    b.compression = ({string: uint16})::new()
}

function (b: &Builder).start_check(s: Section) -> Error {
    if b.section <= SECTION_NOT_STARTED {
        return err_not_started
    }
    if b.section > s {
        return err_section_done
    }
    return nil
}

// Builder.start_questions prepares the builder for packing Questions.
export function (mutable b: &Builder).start_questions() -> Error {
    {
        let err = b.start_check(SECTION_QUESTIONS)
        if err != nil {
            return err
        }
    }
    b.section = SECTION_QUESTIONS
    return nil
}

// Builder.start_answers prepares the builder for packing Answers.
export function (mutable b: &Builder).start_answers() -> Error {
    {
        let err = b.start_check(SECTION_ANSWERS)
        if err != nil {
            return err
        }
    }
    b.section = SECTION_ANSWERS
    return nil
}

// Builder.start_authorities prepares the builder for packing Authorities.
export function (mutable b: &Builder).start_authorities() -> Error {
    {
        let err = b.start_check(SECTION_AUTHORITIES)
        if err != nil {
            return err
        }
    }
    b.section = SECTION_AUTHORITIES
    return nil
}

// Builder.start_additionals prepares the builder for packing Additionals.
export function (mutable b: &Builder).start_additionals() -> Error {
    {
        let err = b.start_check(SECTION_ADDITIONALS)
        if err != nil {
            return err
        }
    }
    b.section = SECTION_ADDITIONALS
    return nil
}

function (mutable b: &Builder).increment_section_count() -> Error {
    let mutable count: &uint16 = nil
    let mutable err: Error = nil
    when b.section is {
        SECTION_QUESTIONS => {
            count = &b.header.questions
            err = err_too_many_questions
        }
        SECTION_ANSWERS => {
            count = &b.header.answers
            err = err_too_many_answers
        }
        SECTION_AUTHORITIES => {
            count = &b.header.authorities
            err = err_too_many_authorities
        }
        SECTION_ADDITIONALS => {
            count = &b.header.additionals
            err = err_too_many_additionals
        }
    }
    if *count == ~(0 as uint16) {
        return err
    }
    *count += 1
    return nil
}

// Builder.question adds a single Question.
export function (mutable b: &Builder).question(mutable q: Question) -> Error {
    if b.section < SECTION_QUESTIONS {
        return err_not_started
    }
    if b.section > SECTION_QUESTIONS {
        return err_section_done
    }
    let (msg, err) = q.pack(b.msg, b.compression, b.start)
    if err != nil {
        return err
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

function (b: &Builder).check_resource_section() -> Error {
    if b.section < SECTION_ANSWERS {
        return err_not_started
    }
    if b.section > SECTION_ADDITIONALS {
        return err_section_done
    }
    return nil
}

// Builder.cname_resource adds a single CNAMEResource.
export function (mutable b: &Builder).cname_resource(mutable h: ResourceHeader, mutable r: CNAMEResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "CNAMEResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.mx_resource adds a single MXResource.
export function (mutable b: &Builder).mx_resource(mutable h: ResourceHeader, mutable r: MXResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "MXResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.ns_resource adds a single NSResource.
export function (mutable b: &Builder).ns_resource(mutable h: ResourceHeader, mutable r: NSResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "NSResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.ptr_resource adds a single PTRResource.
export function (mutable b: &Builder).ptr_resource(mutable h: ResourceHeader, mutable r: PTRResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "PTRResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.soa_resource adds a single SOAResource.
export function (mutable b: &Builder).soa_resource(mutable h: ResourceHeader, mutable r: SOAResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "SOAResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.txt_resource adds a single TXTResource.
export function (mutable b: &Builder).txt_resource(mutable h: ResourceHeader, mutable r: TXTResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "TXTResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.srv_resource adds a single SRVResource.
export function (mutable b: &Builder).srv_resource(mutable h: ResourceHeader, mutable r: SRVResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "SRVResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.a_resource adds a single AResource.
export function (mutable b: &Builder).a_resource(mutable h: ResourceHeader, mutable r: AResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "AResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.aaaa_resource adds a single AAAAResource.
export function (mutable b: &Builder).aaaa_resource(mutable h: ResourceHeader, mutable r: AAAAResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "AAAAResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.opt_resource adds a single OPTResource.
export function (mutable b: &Builder).opt_resource(mutable h: ResourceHeader, mutable r: OPTResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "OPTResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.unknown_resource adds a single UnknownResource.
export function (mutable b: &Builder).unknown_resource(mutable h: ResourceHeader, mutable r: UnknownResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    h.type = r.real_type()
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "UnknownResource body", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.finish ends message building and generates a binary message.
export function (mutable b: &Builder).finish() -> ([byte], Error) {
    if b.section < SECTION_HEADER {
        return (nil, err_not_started)
    }
    b.section = SECTION_DONE
    b.header.pack(b.msg[b.start..<b.start])
    return (b.msg, nil)
}

// A ResourceHeader is the header of a DNS resource record. There are
// many types of DNS resource records, but they all share the same header.
export struct ResourceHeader {
    export name: Name,
    export type: Type,
    export class: Class,
    export ttl: uint32,
    export length: uint16,
}

// ResourceHeader.go_string implements fmt.GoStringer.GoString.
export function (mutable h: &ResourceHeader).go_string() -> string {
    return "dnsmessage.ResourceHeader{" + "Name: " + h.name.go_string() + ", " + "Type: " + h.type.go_string() + ", " + "Class: " + h.class.go_string() + ", " + "TTL: " + print_uint32(h.ttl) + ", " + "Length: " + print_uint16(h.length) + "}"
}

// ResourceHeader.pack appends the wire format of the ResourceHeader to oldMsg.
// lenOff is the offset in msg where the Length field was packed.
function (mutable h: &ResourceHeader).pack(old_msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], integer, Error) {
    let mutable msg: [byte] = nil
    let mutable len_off: integer = 0
    let mutable err: Error = nil
    msg = old_msg
    {
        (msg, err) = h.name.pack(msg, compression, compression_off)
        if err != nil {
            return (old_msg, 0, &NestedError { s: "Name", err: err })
        }
    }
    msg = pack_type(msg, h.type)
    msg = pack_class(msg, h.class)
    msg = pack_uint32(msg, h.ttl)
    len_off = msg.length()
    msg = pack_uint16(msg, h.length)
    return (msg, len_off, nil)
}

function (mutable h: &ResourceHeader).unpack(msg: [byte], off: integer) -> (integer, Error) {
    let mutable new_off = off
    let mutable err: Error = nil
    {
        (new_off, err) = h.name.unpack(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "Name", err: err })
        }
    }
    {
        (h.type, new_off, err) = unpack_type(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "Type", err: err })
        }
    }
    {
        (h.class, new_off, err) = unpack_class(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "Class", err: err })
        }
    }
    {
        (h.ttl, new_off, err) = unpack_uint32(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "TTL", err: err })
        }
    }
    {
        (h.length, new_off, err) = unpack_uint16(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "Length", err: err })
        }
    }
    return (new_off, nil)
}

// ResourceHeader.fix_len updates a packed ResourceHeader to include the length of the
// ResourceBody.
// lenOff is the offset of the ResourceHeader.Length field in msg.
// preLen is the length that msg was before the ResourceBody was packed.
function (mutable h: &ResourceHeader).fix_len(msg: [byte], len_off: integer, pre_len: integer) -> Error {
    let con_len = msg.length() - pre_len
    if con_len > (~(0 as uint16)) as integer {
        return err_res_too_long
    }
    pack_uint16(msg[len_off..<len_off], con_len as uint16)
    h.length = con_len as uint16
    return nil
}

const EDNS0_VERSION = 0

const EDNS0_DNSSECOK = 0x00008000

const EDNS_VERSION_MASK = 0x00ff0000

const EDNS0_DNSSECOK_MASK = 0x00ff8000

// ResourceHeader.set_edns0 configures h for EDNS(0).
// The provided extRCode must be an extended RCode.
export function (mutable h: &ResourceHeader).set_edns0(udp_payload_len: integer, ext_r_code: RCode, dnssec_ok: boolean) -> Error {
    h.name = Name { data: ([byte; 255]) { '.' }, length: 1 }
    h.type = TYPE_OPT
    h.class = udp_payload_len as Class
    h.ttl = ((ext_r_code as uint32) >> 4) << 24
    if dnssec_ok {
        h.ttl |= EDNS0_DNSSECOK
    }
    return nil
}

// ResourceHeader.dnssec_allowed reports whether the DNSSEC OK bit is set.
export function (h: &ResourceHeader).dnssec_allowed() -> boolean {
    return h.ttl & EDNS0_DNSSECOK_MASK == EDNS0_DNSSECOK
}

// ResourceHeader.extended_r_code returns an extended RCode.
// The provided rcode must be the RCode in DNS message header.
export function (h: &ResourceHeader).extended_r_code(rcode: RCode) -> RCode {
    if h.ttl & EDNS_VERSION_MASK == EDNS0_VERSION {
        return (((h.ttl >> 24) << 4) as RCode) | rcode
    }
    return rcode
}

function skip_resource(msg: [byte], off: integer) -> (integer, Error) {
    let (mutable new_off, mutable err) = skip_name(msg, off)
    if err != nil {
        return (off, &NestedError { s: "Name", err: err })
    }
    {
        (new_off, err) = skip_type(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "Type", err: err })
        }
    }
    {
        (new_off, err) = skip_class(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "Class", err: err })
        }
    }
    {
        (new_off, err) = skip_uint32(msg, new_off)
        if err != nil {
            return (off, &NestedError { s: "TTL", err: err })
        }
    }
    let (length, _re_5_1, _re_6_2) = unpack_uint16(msg, new_off)
    new_off = _re_5_1
    err = _re_6_2
    if err != nil {
        return (off, &NestedError { s: "Length", err: err })
    }
    {
        new_off += length as integer
        if new_off > msg.length() {
            return (off, err_resource_len)
        }
    }
    return (new_off, nil)
}

// pack_uint16 appends the wire format of field to msg.
function pack_uint16(msg: [byte], field: uint16) -> [byte] {
    return msg.appending_all([(field >> 8) as byte, field as byte])
}

function unpack_uint16(msg: [byte], off: integer) -> (uint16, integer, Error) {
    if off + UINT16_LEN > msg.length() {
        return (0, off, err_base_len)
    }
    return (((msg[off] as uint16) << 8) | (msg[off + 1] as uint16), off + UINT16_LEN, nil)
}

function skip_uint16(msg: [byte], off: integer) -> (integer, Error) {
    if off + UINT16_LEN > msg.length() {
        return (off, err_base_len)
    }
    return (off + UINT16_LEN, nil)
}

// pack_type appends the wire format of field to msg.
function pack_type(msg: [byte], field: Type) -> [byte] {
    return pack_uint16(msg, field as uint16)
}

function unpack_type(msg: [byte], off: integer) -> (Type, integer, Error) {
    let (t, o, err) = unpack_uint16(msg, off)
    return (t as Type, o, err)
}

function skip_type(msg: [byte], off: integer) -> (integer, Error) {
    return skip_uint16(msg, off)
}

// pack_class appends the wire format of field to msg.
function pack_class(msg: [byte], field: Class) -> [byte] {
    return pack_uint16(msg, field as uint16)
}

function unpack_class(msg: [byte], off: integer) -> (Class, integer, Error) {
    let (c, o, err) = unpack_uint16(msg, off)
    return (c as Class, o, err)
}

function skip_class(msg: [byte], off: integer) -> (integer, Error) {
    return skip_uint16(msg, off)
}

// pack_uint32 appends the wire format of field to msg.
function pack_uint32(msg: [byte], field: uint32) -> [byte] {
    return msg.appending_all([(field >> 24) as byte, (field >> 16) as byte, (field >> 8) as byte, field as byte])
}

function unpack_uint32(msg: [byte], off: integer) -> (uint32, integer, Error) {
    if off + UINT32_LEN > msg.length() {
        return (0, off, err_base_len)
    }
    let v = ((msg[off] as uint32) << 24) | ((msg[off + 1] as uint32) << 16) | ((msg[off + 2] as uint32) << 8) | (msg[off + 3] as uint32)
    return (v, off + UINT32_LEN, nil)
}

function skip_uint32(msg: [byte], off: integer) -> (integer, Error) {
    if off + UINT32_LEN > msg.length() {
        return (off, err_base_len)
    }
    return (off + UINT32_LEN, nil)
}

// pack_text appends the wire format of field to msg.
function pack_text(mutable msg: [byte], field: string) -> ([byte], Error) {
    let l = field.length()
    if l > 255 {
        return (nil, err_string_too_long)
    }
    msg = msg.appending(l as byte)
    msg = msg.extend(field)
    return (msg, nil)
}

function unpack_text(msg: [byte], off: integer) -> (string, integer, Error) {
    if off >= msg.length() {
        return ("", off, err_base_len)
    }
    let begin_off = off + 1
    let end_off = begin_off + (msg[off] as integer)
    if end_off > msg.length() {
        return ("", off, err_calc_len)
    }
    return (msg[begin_off..<end_off] as string, end_off, nil)
}

// pack_bytes appends the wire format of field to msg.
function pack_bytes(msg: [byte], field: [byte]) -> [byte] {
    return msg.extend(field)
}

function unpack_bytes(msg: [byte], off: integer, field: [byte]) -> (integer, Error) {
    let new_off = off + field.length()
    if new_off > msg.length() {
        return (off, err_base_len)
    }
    field.copy_from(msg[off..<new_off])
    return (new_off, nil)
}

const NON_ENCODED_NAME_MAX = 254

// A Name is a non-encoded and non-escaped domain name. It is used instead of strings to avoid
// allocations.
export struct Name {
    export data: [byte; 255],
    export length: uint8,
}

// new_name creates a new Name from a string.
export function new_name(name: string) -> (Name, Error) {
    let n = Name { length: name.length() as uint8 }
    if name.length() > n.data.length() {
        return (Name {}, err_calc_len)
    }
    n.data[..].copy_from(name)
    return (n, nil)
}

// must_new_name creates a new Name from a string and panics on error.
export function must_new_name(name: string) -> Name {
    let (n, err) = new_name(name)
    if err != nil {
        panic("creating name: " + err.error())
    }
    return n
}

// Name.string implements fmt.Stringer.String.
// Note: characters inside the labels are not escaped in any way.
export function (n: Name).string() -> string {
    return n.data[..<n.length] as string
}

// Name.go_string implements fmt.GoStringer.GoString.
export function (n: &Name).go_string() -> string {
    return "dnsmessage.MustNewName(\"" + print_string(n.data[..<n.length]) + "\")"
}

// Name.pack appends the wire format of the Name to msg.
// Domain names are a sequence of counted strings split at the dots. They end
// with a zero-length string. Compression can be used to reuse domain suffixes.
// The compression map will be updated with new domain suffixes. If compression
// is nil, compression will not be used.
function (n: &Name).pack(mutable msg: [byte], mutable compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    let old_msg = msg
    if n.length > NON_ENCODED_NAME_MAX {
        return (nil, err_name_too_long)
    }
    if n.length == 0 or n.data[n.length - 1] != '.' {
        return (old_msg, err_non_canonical_name)
    }
    if n.data[0] == '.' and n.length == 1 {
        return (msg.appending(0), nil)
    }
    let mutable name_as_str: string = ""
    {
        let mutable i = 0
        let mutable begin = 0
        while i < n.length as integer {
            if n.data[i] == '.' {
                if i - begin >= 1 << 6 {
                    return (old_msg, err_seg_too_long)
                }
                if i - begin == 0 {
                    return (old_msg, err_zero_seg_len)
                }
                msg = msg.appending((i - begin) as byte)
                {
                    let mutable j = begin
                    while j < i {
                        msg = msg.appending(n.data[j])
                        j += 1
                    }
                }
                begin = i + 1
                i += 1
                continue
            }
            if (i == 0 or n.data[i - 1] == '.') and compression != nil {
                {
                    let (ptr, ok) = compression[n.data[i..<n.length] as string]
                    if ok {
                        return (msg.appending_all([((ptr >> 8) | 0xC0) as byte, ptr as byte]), nil)
                    }
                }
                let new_ptr = msg.length() - compression_off
                if new_ptr <= (~(0 as uint16) >> 2) as integer {
                    if name_as_str == "" {
                        name_as_str = n.data[..<n.length] as string
                    }
                    compression[name_as_str[i..]] = new_ptr as uint16
                }
            }
            i += 1
        }
    }
    return (msg.appending(0), nil)
}

// Name.unpack unpacks a domain name.
function (mutable n: &Name).unpack(msg: [byte], off: integer) -> (integer, Error) {
    let mutable curr_off = off
    let mutable new_off = off
    let mutable ptr: integer = 0
    let mutable name = n.data[..<0]
    label 'loop:
    loop {
        if curr_off >= msg.length() {
            return (off, err_base_len)
        }
        let c = msg[curr_off] as integer
        curr_off += 1
        when c & 0xC0 is {
            0x00 => {
                if c == 0x00 {
                    break 'loop
                }
                let end_off = curr_off + c
                if end_off > msg.length() {
                    return (off, err_calc_len)
                }
                for v in msg[curr_off..<end_off] {
                    if v == '.' {
                        return (off, err_invalid_name)
                    }
                }
                if name.length() + (end_off - curr_off) >= NON_ENCODED_NAME_MAX {
                    return (off, err_name_too_long)
                }
                name = name.extend(msg[curr_off..<end_off])
                name = name.appending('.')
                curr_off = end_off
            }
            0xC0 => {
                if curr_off >= msg.length() {
                    return (off, err_invalid_ptr)
                }
                let c1 = msg[curr_off]
                curr_off += 1
                if ptr == 0 {
                    new_off = curr_off
                }
                {
                    ptr += 1
                    if ptr > 10 {
                        return (off, err_too_many_ptr)
                    }
                }
                curr_off = ((c ^ 0xC0) << 8) | (c1 as integer)
            }
            _ => {
                return (off, err_reserved)
            }
        }
    }
    if name.length() == 0 {
        name = name.appending('.')
    }
    n.length = name.length() as uint8
    if ptr == 0 {
        new_off = curr_off
    }
    return (new_off, nil)
}

function skip_name(msg: [byte], off: integer) -> (integer, Error) {
    let mutable new_off = off
    label 'loop:
    loop {
        if new_off >= msg.length() {
            return (off, err_base_len)
        }
        let c = msg[new_off] as integer
        new_off += 1
        when c & 0xC0 is {
            0x00 => {
                if c == 0x00 {
                    break 'loop
                }
                new_off += c
                if new_off > msg.length() {
                    return (off, err_calc_len)
                }
            }
            0xC0 => {
                new_off += 1
                break 'loop
            }
            _ => {
                return (off, err_reserved)
            }
        }
    }
    return (new_off, nil)
}

// A Question is a DNS query.
export struct Question {
    export name: Name,
    export type: Type,
    export class: Class,
}

// Question.pack appends the wire format of the Question to msg.
function (mutable q: &Question).pack(mutable msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    let (_re_7_0, err) = q.name.pack(msg, compression, compression_off)
    msg = _re_7_0
    if err != nil {
        return (msg, &NestedError { s: "Name", err: err })
    }
    msg = pack_type(msg, q.type)
    return (pack_class(msg, q.class), nil)
}

// Question.go_string implements fmt.GoStringer.GoString.
export function (mutable q: &Question).go_string() -> string {
    return "dnsmessage.Question{" + "Name: " + q.name.go_string() + ", " + "Type: " + q.type.go_string() + ", " + "Class: " + q.class.go_string() + "}"
}

function unpack_resource_body(msg: [byte], off: integer, hdr: ResourceHeader) -> (ResourceBody, integer, Error) {
    let mutable r: ResourceBody = nil
    let mutable err: Error = nil
    let mutable name: string = ""
    when hdr.type is {
        TYPE_A => {
            let mutable rb = AResource {}
            (rb, err) = unpack_a_resource(msg, off)
            r = &rb
            name = "A"
        }
        TYPE_NS => {
            let mutable rb = NSResource {}
            (rb, err) = unpack_ns_resource(msg, off)
            r = &rb
            name = "NS"
        }
        TYPE_CNAME => {
            let mutable rb = CNAMEResource {}
            (rb, err) = unpack_cname_resource(msg, off)
            r = &rb
            name = "CNAME"
        }
        TYPE_SOA => {
            let mutable rb = SOAResource {}
            (rb, err) = unpack_soa_resource(msg, off)
            r = &rb
            name = "SOA"
        }
        TYPE_PTR => {
            let mutable rb = PTRResource {}
            (rb, err) = unpack_ptr_resource(msg, off)
            r = &rb
            name = "PTR"
        }
        TYPE_MX => {
            let mutable rb = MXResource {}
            (rb, err) = unpack_mx_resource(msg, off)
            r = &rb
            name = "MX"
        }
        TYPE_TXT => {
            let mutable rb = TXTResource {}
            (rb, err) = unpack_txt_resource(msg, off, hdr.length)
            r = &rb
            name = "TXT"
        }
        TYPE_AAAA => {
            let mutable rb = AAAAResource {}
            (rb, err) = unpack_aaaa_resource(msg, off)
            r = &rb
            name = "AAAA"
        }
        TYPE_SRV => {
            let mutable rb = SRVResource {}
            (rb, err) = unpack_srv_resource(msg, off)
            r = &rb
            name = "SRV"
        }
        TYPE_SVCB => {
            let mutable rb = SVCBResource {}
            (rb, err) = unpack_svcb_resource(msg, off, hdr.length)
            r = &rb
            name = "SVCB"
        }
        TYPE_HTTPS => {
            let mutable rb = HTTPSResource {}
            (rb.svcb_resource, err) = unpack_svcb_resource(msg, off, hdr.length)
            r = &rb
            name = "HTTPS"
        }
        TYPE_OPT => {
            let mutable rb = OPTResource {}
            (rb, err) = unpack_opt_resource(msg, off, hdr.length)
            r = &rb
            name = "OPT"
        }
        _ => {
            let mutable rb = UnknownResource {}
            (rb, err) = unpack_unknown_resource(hdr.type, msg, off, hdr.length)
            r = &rb
            name = "Unknown"
        }
    }
    if err != nil {
        return (nil, off, &NestedError { s: name + " record", err: err })
    }
    return (r, off + (hdr.length as integer), nil)
}

// A CNAMEResource is a CNAME Resource record.
export struct CNAMEResource {
    export cname: Name,
}

function (r: &CNAMEResource).real_type() -> Type {
    return TYPE_CNAME
}

// CNAMEResource.pack appends the wire format of the CNAMEResource to msg.
function (mutable r: &CNAMEResource).pack(msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    return r.cname.pack(msg, compression, compression_off)
}

// CNAMEResource.go_string implements fmt.GoStringer.GoString.
export function (mutable r: &CNAMEResource).go_string() -> string {
    return "dnsmessage.CNAMEResource{CNAME: " + r.cname.go_string() + "}"
}

function unpack_cname_resource(msg: [byte], off: integer) -> (CNAMEResource, Error) {
    let mutable cname = Name {}
    {
        let (_, err) = cname.unpack(msg, off)
        if err != nil {
            return (CNAMEResource {}, err)
        }
    }
    return (CNAMEResource { cname: cname }, nil)
}

// An MXResource is an MX Resource record.
export struct MXResource {
    export pref: uint16,
    export mx: Name,
}

function (r: &MXResource).real_type() -> Type {
    return TYPE_MX
}

// MXResource.pack appends the wire format of the MXResource to msg.
function (mutable r: &MXResource).pack(mutable msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    let old_msg = msg
    msg = pack_uint16(msg, r.pref)
    let (_re_8_0, err) = r.mx.pack(msg, compression, compression_off)
    msg = _re_8_0
    if err != nil {
        return (old_msg, &NestedError { s: "MXResource.MX", err: err })
    }
    return (msg, nil)
}

// MXResource.go_string implements fmt.GoStringer.GoString.
export function (mutable r: &MXResource).go_string() -> string {
    return "dnsmessage.MXResource{" + "Pref: " + print_uint16(r.pref) + ", " + "MX: " + r.mx.go_string() + "}"
}

function unpack_mx_resource(msg: [byte], mutable off: integer) -> (MXResource, Error) {
    let (pref, _re_9_1, err) = unpack_uint16(msg, off)
    off = _re_9_1
    if err != nil {
        return (MXResource {}, &NestedError { s: "Pref", err: err })
    }
    let mutable mx = Name {}
    {
        let (_, err) = mx.unpack(msg, off)
        if err != nil {
            return (MXResource {}, &NestedError { s: "MX", err: err })
        }
    }
    return (MXResource { pref: pref, mx: mx }, nil)
}

// An NSResource is an NS Resource record.
export struct NSResource {
    export ns: Name,
}

function (r: &NSResource).real_type() -> Type {
    return TYPE_NS
}

// NSResource.pack appends the wire format of the NSResource to msg.
function (mutable r: &NSResource).pack(msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    return r.ns.pack(msg, compression, compression_off)
}

// NSResource.go_string implements fmt.GoStringer.GoString.
export function (mutable r: &NSResource).go_string() -> string {
    return "dnsmessage.NSResource{NS: " + r.ns.go_string() + "}"
}

function unpack_ns_resource(msg: [byte], off: integer) -> (NSResource, Error) {
    let mutable ns = Name {}
    {
        let (_, err) = ns.unpack(msg, off)
        if err != nil {
            return (NSResource {}, err)
        }
    }
    return (NSResource { ns: ns }, nil)
}

// A PTRResource is a PTR Resource record.
export struct PTRResource {
    export ptr: Name,
}

function (r: &PTRResource).real_type() -> Type {
    return TYPE_PTR
}

// PTRResource.pack appends the wire format of the PTRResource to msg.
function (mutable r: &PTRResource).pack(msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    return r.ptr.pack(msg, compression, compression_off)
}

// PTRResource.go_string implements fmt.GoStringer.GoString.
export function (mutable r: &PTRResource).go_string() -> string {
    return "dnsmessage.PTRResource{PTR: " + r.ptr.go_string() + "}"
}

function unpack_ptr_resource(msg: [byte], off: integer) -> (PTRResource, Error) {
    let mutable ptr = Name {}
    {
        let (_, err) = ptr.unpack(msg, off)
        if err != nil {
            return (PTRResource {}, err)
        }
    }
    return (PTRResource { ptr: ptr }, nil)
}

// An SOAResource is an SOA Resource record.
export struct SOAResource {
    export ns: Name,
    export m_box: Name,
    export serial: uint32,
    export refresh: uint32,
    export retry: uint32,
    export expire: uint32,
    export min_ttl: uint32,
}

function (r: &SOAResource).real_type() -> Type {
    return TYPE_SOA
}

// SOAResource.pack appends the wire format of the SOAResource to msg.
function (mutable r: &SOAResource).pack(mutable msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    let old_msg = msg
    let (_re_10_0, mutable err) = r.ns.pack(msg, compression, compression_off)
    msg = _re_10_0
    if err != nil {
        return (old_msg, &NestedError { s: "SOAResource.NS", err: err })
    }
    (msg, err) = r.m_box.pack(msg, compression, compression_off)
    if err != nil {
        return (old_msg, &NestedError { s: "SOAResource.MBox", err: err })
    }
    msg = pack_uint32(msg, r.serial)
    msg = pack_uint32(msg, r.refresh)
    msg = pack_uint32(msg, r.retry)
    msg = pack_uint32(msg, r.expire)
    return (pack_uint32(msg, r.min_ttl), nil)
}

// SOAResource.go_string implements fmt.GoStringer.GoString.
export function (mutable r: &SOAResource).go_string() -> string {
    return "dnsmessage.SOAResource{" + "NS: " + r.ns.go_string() + ", " + "MBox: " + r.m_box.go_string() + ", " + "Serial: " + print_uint32(r.serial) + ", " + "Refresh: " + print_uint32(r.refresh) + ", " + "Retry: " + print_uint32(r.retry) + ", " + "Expire: " + print_uint32(r.expire) + ", " + "MinTTL: " + print_uint32(r.min_ttl) + "}"
}

function unpack_soa_resource(msg: [byte], mutable off: integer) -> (SOAResource, Error) {
    let mutable ns = Name {}
    let (_re_11_0, mutable err) = ns.unpack(msg, off)
    off = _re_11_0
    if err != nil {
        return (SOAResource {}, &NestedError { s: "NS", err: err })
    }
    let mutable mbox = Name {}
    {
        (off, err) = mbox.unpack(msg, off)
        if err != nil {
            return (SOAResource {}, &NestedError { s: "MBox", err: err })
        }
    }
    let (serial, _re_12_1, _re_13_2) = unpack_uint32(msg, off)
    off = _re_12_1
    err = _re_13_2
    if err != nil {
        return (SOAResource {}, &NestedError { s: "Serial", err: err })
    }
    let (refresh, _re_14_1, _re_15_2) = unpack_uint32(msg, off)
    off = _re_14_1
    err = _re_15_2
    if err != nil {
        return (SOAResource {}, &NestedError { s: "Refresh", err: err })
    }
    let (retry, _re_16_1, _re_17_2) = unpack_uint32(msg, off)
    off = _re_16_1
    err = _re_17_2
    if err != nil {
        return (SOAResource {}, &NestedError { s: "Retry", err: err })
    }
    let (expire, _re_18_1, _re_19_2) = unpack_uint32(msg, off)
    off = _re_18_1
    err = _re_19_2
    if err != nil {
        return (SOAResource {}, &NestedError { s: "Expire", err: err })
    }
    let (min_ttl, _, _re_20_2) = unpack_uint32(msg, off)
    err = _re_20_2
    if err != nil {
        return (SOAResource {}, &NestedError { s: "MinTTL", err: err })
    }
    return (SOAResource { ns: ns, m_box: mbox, serial: serial, refresh: refresh, retry: retry, expire: expire, min_ttl: min_ttl }, nil)
}

// A TXTResource is a TXT Resource record.
export struct TXTResource {
    export txt: [string],
}

function (r: &TXTResource).real_type() -> Type {
    return TYPE_TXT
}

// TXTResource.pack appends the wire format of the TXTResource to msg.
function (r: &TXTResource).pack(mutable msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    let old_msg = msg
    for s in r.txt {
        let mutable err: Error = nil
        (msg, err) = pack_text(msg, s)
        if err != nil {
            return (old_msg, err)
        }
    }
    return (msg, nil)
}

// TXTResource.go_string implements fmt.GoStringer.GoString.
export function (r: &TXTResource).go_string() -> string {
    let mutable s = "dnsmessage.TXTResource{TXT: []string{"
    if r.txt.length() == 0 {
        return s + "}}"
    }
    s += "\"" + print_string(r.txt[0] as [byte])
    for t in r.txt[1..] {
        s += "\", \"" + print_string(t as [byte])
    }
    return s + "\"}}"
}

function unpack_txt_resource(msg: [byte], mutable off: integer, length: uint16) -> (TXTResource, Error) {
    let mutable txts = ([string])::with_capacity(1)
    {
        let mutable n = 0 as uint16
        while n < length {
            let mutable t: string = ""
            let mutable err: Error = nil
            {
                (t, off, err) = unpack_text(msg, off)
                if err != nil {
                    return (TXTResource {}, &NestedError { s: "text", err: err })
                }
            }
            if length - n < (t.length() as uint16) + 1 {
                return (TXTResource {}, err_calc_len)
            }
            n += (t.length() as uint16) + 1
            txts = txts.appending(t)
        }
    }
    return (TXTResource { txt: txts }, nil)
}

// An SRVResource is an SRV Resource record.
export struct SRVResource {
    export priority: uint16,
    export weight: uint16,
    export port: uint16,
    export target: Name,
}

function (r: &SRVResource).real_type() -> Type {
    return TYPE_SRV
}

// SRVResource.pack appends the wire format of the SRVResource to msg.
function (mutable r: &SRVResource).pack(mutable msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    let old_msg = msg
    msg = pack_uint16(msg, r.priority)
    msg = pack_uint16(msg, r.weight)
    msg = pack_uint16(msg, r.port)
    let (_re_21_0, err) = r.target.pack(msg, nil, compression_off)
    msg = _re_21_0
    if err != nil {
        return (old_msg, &NestedError { s: "SRVResource.Target", err: err })
    }
    return (msg, nil)
}

// SRVResource.go_string implements fmt.GoStringer.GoString.
export function (mutable r: &SRVResource).go_string() -> string {
    return "dnsmessage.SRVResource{" + "Priority: " + print_uint16(r.priority) + ", " + "Weight: " + print_uint16(r.weight) + ", " + "Port: " + print_uint16(r.port) + ", " + "Target: " + r.target.go_string() + "}"
}

function unpack_srv_resource(msg: [byte], mutable off: integer) -> (SRVResource, Error) {
    let (priority, _re_22_1, mutable err) = unpack_uint16(msg, off)
    off = _re_22_1
    if err != nil {
        return (SRVResource {}, &NestedError { s: "Priority", err: err })
    }
    let (weight, _re_23_1, _re_24_2) = unpack_uint16(msg, off)
    off = _re_23_1
    err = _re_24_2
    if err != nil {
        return (SRVResource {}, &NestedError { s: "Weight", err: err })
    }
    let (port, _re_25_1, _re_26_2) = unpack_uint16(msg, off)
    off = _re_25_1
    err = _re_26_2
    if err != nil {
        return (SRVResource {}, &NestedError { s: "Port", err: err })
    }
    let mutable target = Name {}
    {
        let (_, err) = target.unpack(msg, off)
        if err != nil {
            return (SRVResource {}, &NestedError { s: "Target", err: err })
        }
    }
    return (SRVResource { priority: priority, weight: weight, port: port, target: target }, nil)
}

// An AResource is an A Resource record.
export struct AResource {
    export a: [byte; 4],
}

function (r: &AResource).real_type() -> Type {
    return TYPE_A
}

// AResource.pack appends the wire format of the AResource to msg.
function (r: &AResource).pack(msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    return (pack_bytes(msg, r.a[..]), nil)
}

// AResource.go_string implements fmt.GoStringer.GoString.
export function (r: &AResource).go_string() -> string {
    return "dnsmessage.AResource{" + "A: [4]byte{" + print_byte_slice(r.a[..]) + "}}"
}

function unpack_a_resource(msg: [byte], off: integer) -> (AResource, Error) {
    let a: [byte; 4] = ([byte; 4])::zero()
    {
        let (_, err) = unpack_bytes(msg, off, a[..])
        if err != nil {
            return (AResource {}, err)
        }
    }
    return (AResource { a: a }, nil)
}

// An AAAAResource is an AAAA Resource record.
export struct AAAAResource {
    export aaaa: [byte; 16],
}

function (r: &AAAAResource).real_type() -> Type {
    return TYPE_AAAA
}

// AAAAResource.go_string implements fmt.GoStringer.GoString.
export function (r: &AAAAResource).go_string() -> string {
    return "dnsmessage.AAAAResource{" + "AAAA: [16]byte{" + print_byte_slice(r.aaaa[..]) + "}}"
}

// AAAAResource.pack appends the wire format of the AAAAResource to msg.
function (r: &AAAAResource).pack(msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    return (pack_bytes(msg, r.aaaa[..]), nil)
}

function unpack_aaaa_resource(msg: [byte], off: integer) -> (AAAAResource, Error) {
    let aaaa: [byte; 16] = ([byte; 16])::zero()
    {
        let (_, err) = unpack_bytes(msg, off, aaaa[..])
        if err != nil {
            return (AAAAResource {}, err)
        }
    }
    return (AAAAResource { aaaa: aaaa }, nil)
}

// An OPTResource is an OPT pseudo Resource record.
// The pseudo resource record is part of the extension mechanisms for DNS
// as defined in RFC 6891.
export struct OPTResource {
    export options: [Option],
}

// An Option represents a DNS message option within OPTResource.
// The message option is part of the extension mechanisms for DNS as
// defined in RFC 6891.
export struct Option {
    export code: uint16,
    export data: [byte],
}

// Option.go_string implements fmt.GoStringer.GoString.
export function (o: &Option).go_string() -> string {
    return "dnsmessage.Option{" + "Code: " + print_uint16(o.code) + ", " + "Data: []byte{" + print_byte_slice(o.data) + "}}"
}

function (r: &OPTResource).real_type() -> Type {
    return TYPE_OPT
}

function (r: &OPTResource).pack(mutable msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    for opt in r.options {
        msg = pack_uint16(msg, opt.code)
        let l = opt.data.length() as uint16
        msg = pack_uint16(msg, l)
        msg = pack_bytes(msg, opt.data)
    }
    return (msg, nil)
}

// OPTResource.go_string implements fmt.GoStringer.GoString.
export function (mutable r: &OPTResource).go_string() -> string {
    let mutable s = "dnsmessage.OPTResource{Options: []dnsmessage.Option{"
    if r.options.length() == 0 {
        return s + "}}"
    }
    s += r.options[0].go_string()
    for o in r.options[1..] {
        s += ", " + o.go_string()
    }
    return s + "}}"
}

function unpack_opt_resource(msg: [byte], mutable off: integer, length: uint16) -> (OPTResource, Error) {
    let mutable opts: [Option] = nil
    {
        let old_off = off
        while off < old_off + (length as integer) {
            let mutable err: Error = nil
            let mutable o = Option {}
            (o.code, off, err) = unpack_uint16(msg, off)
            if err != nil {
                return (OPTResource {}, &NestedError { s: "Code", err: err })
            }
            let mutable l: uint16 = 0
            (l, off, err) = unpack_uint16(msg, off)
            if err != nil {
                return (OPTResource {}, &NestedError { s: "Data", err: err })
            }
            o.data = ([byte])::with_length(l)
            if o.data.copy_from(msg[off..]) != l as integer {
                return (OPTResource {}, &NestedError { s: "Data", err: err_calc_len })
            }
            off += l as integer
            opts = opts.appending(o)
        }
    }
    return (OPTResource { options: opts }, nil)
}

// An UnknownResource is a catch-all container for unknown record types.
export struct UnknownResource {
    export type: Type,
    export data: [byte],
}

function (r: &UnknownResource).real_type() -> Type {
    return r.type
}

// UnknownResource.pack appends the wire format of the UnknownResource to msg.
function (r: &UnknownResource).pack(msg: [byte], compression: {string: uint16}, compression_off: integer) -> ([byte], Error) {
    return (pack_bytes(msg, r.data[..]), nil)
}

// UnknownResource.go_string implements fmt.GoStringer.GoString.
export function (r: &UnknownResource).go_string() -> string {
    return "dnsmessage.UnknownResource{" + "Type: " + r.type.go_string() + ", " + "Data: []byte{" + print_byte_slice(r.data) + "}}"
}

function unpack_unknown_resource(record_type: Type, msg: [byte], off: integer, length: uint16) -> (UnknownResource, Error) {
    let parsed = UnknownResource { type: record_type, data: ([byte])::with_length(length) }
    {
        let (_, err) = unpack_bytes(msg, off, parsed.data)
        if err != nil {
            return (UnknownResource {}, err)
        }
    }
    return (parsed, nil)
}
