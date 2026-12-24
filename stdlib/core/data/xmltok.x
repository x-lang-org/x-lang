// X standard library: Go encoding/xml token model and escaping (module xmltok)
//
// Implements Go's encoding/xml token types (StartElement, EndElement,
// CharData, Comment, ProcInst, Directive, Name, Attr) and their Copy/End/
// helper operations, plus EscapeText/Escape matching Go's xml.Escape.

module xmltok

import strings
import xml

alias GoXmlName = XmlNameRecord

record XmlNameRecord {
    space: string,
    local: string,
}

record XmlAttr {
    name: XmlNameRecord,
    value: string,
}

record XmlCharData {
    text: string,
}

record XmlCommentData {
    text: string,
}

record XmlProcInstData {
    target: string,
    inst: string,
}

record XmlDirectiveData {
    text: string,
}

record XmlStartElement {
    name: XmlNameRecord,
    attrs: [XmlAttr],
}

record XmlEndElement {
    name: XmlNameRecord,
}

function xmltok_name_string(name: XmlNameRecord) -> string {
    if name.space.length() == 0 then {
        return name.local
    }
    return name.space + ":" + name.local
}

function xmltok_copy_char_data(c: XmlCharData) -> XmlCharData {
    return XmlCharData(text: c.text)
}

function xmltok_copy_comment(c: XmlCommentData) -> XmlCommentData {
    return XmlCommentData(text: c.text)
}

function xmltok_copy_proc_inst(p: XmlProcInstData) -> XmlProcInstData {
    return XmlProcInstData(target: p.target, inst: p.inst)
}

function xmltok_copy_directive(d: XmlDirectiveData) -> XmlDirectiveData {
    return XmlDirectiveData(text: d.text)
}

function xmltok_copy_start_element(e: XmlStartElement) -> XmlStartElement {
    let mutable attrs: [XmlAttr] = []
    let mutable i = 0
    while i < e.attrs.length() {
        let a = e.attrs[i]
        attrs.push(XmlAttr(name: XmlNameRecord(space: a.name.space, local: a.name.local), value: a.value))
        i += 1
    }
    return XmlStartElement(name: XmlNameRecord(space: e.name.space, local: e.name.local), attrs: attrs)
}

function xmltok_copy_end_element(e: XmlEndElement) -> XmlEndElement {
    return XmlEndElement(name: XmlNameRecord(space: e.name.space, local: e.name.local))
}

function xmltok_start_end(e: XmlStartElement) -> XmlEndElement {
    return XmlEndElement(name: XmlNameRecord(space: e.name.space, local: e.name.local))
}

function xmltok_name_equal(a: XmlNameRecord, b: XmlNameRecord) -> boolean {
    return a.space == b.space and a.local == b.local
}

function xmltok_attr_value(attrs: [XmlAttr], name: XmlNameRecord) -> Option<string> {
    let mutable i = 0
    while i < attrs.length() {
        if xmltok_name_equal(attrs[i].name, name) then {
            return Option.some(value: attrs[i].value)
        }
        i += 1
    }
    return Option.none
}

function xmltok_escape_text(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '&' then {
            out.append("&amp;")
        }
        else if ch == '<' then { out.append("&lt;") }
        else if ch == '>' then { out.append("&gt;") }
        else if ch == '"' then { out.append("&#34;") }
        else if ch == '\'' then { out.append("&#39;") }
        else if ch == '\t' then { out.append("&#x9;") }
        else if ch == '\n' then { out.append("&#xA;") }
        else if ch == '\r' then { out.append("&#xD;") }
        else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function xmltok_escape(text: string) -> string {
    return xmltok_escape_text(text)
}

function xmltok_name_local(name: XmlNameRecord) -> string {
    return name.local
}

function xmltok_name_space(name: XmlNameRecord) -> string {
    return name.space
}

function xmltok_attr(name: XmlNameRecord, value: string) -> XmlAttr {
    return XmlAttr(name: name, value: value)
}

function xmltok_start_element(name: XmlNameRecord, attrs: [XmlAttr]) -> XmlStartElement {
    return XmlStartElement(name: name, attrs: attrs)
}

function xmltok_end_element(name: XmlNameRecord) -> XmlEndElement {
    return XmlEndElement(name: name)
}

constant XMLTOK_HEADER = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"

record XmlSyntaxErrorInfo {
    msg: string,
    line: integer,
}

record XmlTagPathErrorInfo {
    struct_name: string,
    field1: string,
    tag1: string,
    field2: string,
    tag2: string,
}

record XmlUnsupportedTypeErrorInfo {
    type_name: string,
}

function xmltok_syntax_error_string(e: XmlSyntaxErrorInfo) -> string {
    return "XML syntax error on line " + string(e.line) + ": " + e.msg
}

function xmltok_tag_path_error_string(e: XmlTagPathErrorInfo) -> string {
    return "xml: " + e.struct_name + " field " + e.field1 + " with tag \"" + e.tag1 + "\" conflicts with field " + e.field2 + " with tag \"" + e.tag2 + "\""
}

function xmltok_unsupported_type_error_string(e: XmlUnsupportedTypeErrorInfo) -> string {
    return "xml: cannot marshal type " + e.type_name
}

function xmltok_header() -> string {
    return XMLTOK_HEADER
}

function xmltok_new_start_element(name: string, attrs: [[string]]) -> XmlStartElement {
    let mutable list: [XmlAttr] = []
    let mutable i = 0
    while i < attrs.length() {
        let pair = attrs[i]
        if pair.length() >= 2 then {
            list.push(XmlAttr(name: XmlNameRecord(space: "", local: pair[0]), value: pair[1]))
        }
        i += 1
    }
    return XmlStartElement(name: XmlNameRecord(space: "", local: name), attrs: list)
}
