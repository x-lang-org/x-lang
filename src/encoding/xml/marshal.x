// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/xml/marshal.go
module xml

import bufio
import bytes
import encoding
import errors
import fmt
import io
import reflect
import strconv
import strings

// HEADER is a generic XML header suitable for use with the output of `marshal`.
// This is not automatically added to any output of this package,
// it is provided as a convenience.
export const HEADER = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>" + "\n"

// marshal returns the XML encoding of v.
// Marshal handles an array or slice by marshaling each of the elements.
// Marshal handles a pointer by marshaling the value it points at or, if the
// pointer is nil, by writing nothing. Marshal handles an interface value by
// marshaling the value it contains or, if the interface value is nil, by
// writing nothing. Marshal handles all other data by writing one or more XML
// elements containing the data.
// The name for the XML elements is taken from, in order of preference:
// - the tag on the XMLName field, if the data is a struct
// - the value of the XMLName field of type `Name`
// - the tag of the struct field used to obtain the data
// - the name of the struct field used to obtain the data
// - the name of the marshaled type
// The XML element for a struct contains marshaled elements for each of the
// exported fields of the struct, with these exceptions:
// - the XMLName field, described above, is omitted.
// - a field with tag "-" is omitted.
// - a field with tag "name,attr" becomes an attribute with
// the given name in the XML element.
// - a field with tag ",attr" becomes an attribute with the
// field name in the XML element.
// - a field with tag ",chardata" is written as character data,
// not as an XML element.
// - a field with tag ",cdata" is written as character data
// wrapped in one or more <![CDATA[ ... ]]> tags, not as an XML element.
// - a field with tag ",innerxml" is written verbatim, not subject
// to the usual marshaling procedure.
// - a field with tag ",comment" is written as an XML comment, not
// subject to the usual marshaling procedure. It must not contain
// the "--" string within it.
// - a field with a tag including the "omitempty" option is omitted
// if the field value is empty. The empty values are false, 0, any
// nil pointer or interface value, and any array, slice, map, or
// string of length zero.
// - an anonymous struct field is handled as if the fields of its
// value were part of the outer struct.
// - an anonymous struct field of interface type is treated the same as having
// that type as its name, rather than being anonymous.
// - a field implementing `Marshaler` is written by calling its MarshalXML
// method.
// - a field implementing `encoding::TextMarshaler` is written by encoding the
// result of its MarshalText method as text.
// If a field uses a tag "a>b>c", then the element c will be nested inside
// parent elements a and b. Fields that appear next to each other that name
// the same parent will be enclosed in one XML element.
// If the XML name for a struct field is defined by both the field tag and the
// struct's XMLName field, the names must match.
// See `marshal_indent` for an example.
// Marshal will return an error if asked to marshal a channel, function, or map.
export function marshal(v: any) -> ([byte], Error) {
    let mutable b = bytes::Buffer {}
    let mutable enc = new_encoder(&b)
    {
        let err = enc.encode(v)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = enc.close()
        if err != nil {
            return (nil, err)
        }
    }
    return (b.bytes(), nil)
}

// Marshaler is the interface implemented by objects that can marshal
// themselves into valid XML elements.
// MarshalXML encodes the receiver as zero or more XML elements.
// By convention, arrays or slices are typically encoded as a sequence
// of elements, one per entry.
// Using start as the element tag is not required, but doing so
// will enable `unmarshal` to match the XML elements to the correct
// struct field.
// One common implementation strategy is to construct a separate
// value with a layout corresponding to the desired XML and then
// to encode it using e.EncodeElement.
// Another common strategy is to use repeated calls to e.EncodeToken
// to generate the XML output one token at a time.
// The sequence of encoded tokens must make up zero or more valid
// XML elements.
export interface Marshaler {
    function marshal_xml(e: &Encoder, start: StartElement) -> Error
}

// MarshalerAttr is the interface implemented by objects that can marshal
// themselves into valid XML attributes.
// MarshalXMLAttr returns an XML attribute with the encoded value of the receiver.
// Using name as the attribute name is not required, but doing so
// will enable `unmarshal` to match the attribute to the correct
// struct field.
// If MarshalXMLAttr returns the zero attribute `Attr`{}, no attribute
// will be generated in the output.
// MarshalXMLAttr is used only for struct fields with the
// "attr" option in the field tag.
export interface MarshalerAttr {
    function marshal_xml_attr(name: Name) -> (Attr, Error)
}

// marshal_indent works like `marshal`, but each XML element begins on a new
// indented line that starts with prefix and is followed by one or more
// copies of indent according to the nesting depth.
export function marshal_indent(v: any, prefix: string, indent: string) -> ([byte], Error) {
    let mutable b = bytes::Buffer {}
    let mutable enc = new_encoder(&b)
    enc.indent(prefix, indent)
    {
        let err = enc.encode(v)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = enc.close()
        if err != nil {
            return (nil, err)
        }
    }
    return (b.bytes(), nil)
}

// An Encoder writes XML data to an output stream.
export struct Encoder {
    p: Printer,
}

// new_encoder returns a new encoder that writes to w.
export function new_encoder(w: io::Writer) -> &Encoder {
    let mutable e = &Encoder { p: Printer { w: bufio::new_writer(w) } }
    e.p.encoder = e
    return e
}

// Encoder.indent sets the encoder to generate XML in which each element
// begins on a new indented line that starts with prefix and is followed by
// one or more copies of indent according to the nesting depth.
export function (mutable enc: &Encoder).indent(prefix: string, indent: string) {
    enc.p.prefix = prefix
    enc.p.indent = indent
}

// Encoder.encode writes the XML encoding of v to the stream.
// See the documentation for `marshal` for details about the conversion
// of Go values to XML.
// Encode calls `Encoder.flush` before returning.
export function (mutable enc: &Encoder).encode(v: any) -> Error {
    let err = enc.p.marshal_value(reflect::value_of(v), nil, nil)
    if err != nil {
        return err
    }
    return enc.p.w.flush()
}

// Encoder.encode_element writes the XML encoding of v to the stream,
// using start as the outermost tag in the encoding.
// See the documentation for `marshal` for details about the conversion
// of Go values to XML.
// EncodeElement calls `Encoder.flush` before returning.
export function (mutable enc: &Encoder).encode_element(v: any, mutable start: StartElement) -> Error {
    let err = enc.p.marshal_value(reflect::value_of(v), nil, &start)
    if err != nil {
        return err
    }
    return enc.p.w.flush()
}

let beg_comment = "<!--" as [byte]

let end_comment = "-->" as [byte]

let end_proc_inst = "?>" as [byte]

// Encoder.encode_token writes the given XML token to the stream.
// It returns an error if `StartElement` and `EndElement` tokens are not properly matched.
// EncodeToken does not call `Encoder.flush`, because usually it is part of a larger operation
// such as `Encoder.encode` or `Encoder.encode_element` (or a custom `Marshaler`'s MarshalXML invoked
// during those), and those will call Flush when finished.
// Callers that create an Encoder and then invoke EncodeToken directly, without
// using Encode or EncodeElement, need to call Flush when finished to ensure
// that the XML is written to the underlying writer.
// EncodeToken allows writing a `ProcInst` with Target set to "xml" only as the first token
// in the stream.
export function (mutable enc: &Encoder).encode_token(t: Token) -> Error {
    let mutable p = &enc.p
    when t is {
        StartElement as t => {
            {
                let err = p.write_start(&t)
                if err != nil {
                    return err
                }
            }
        }
        EndElement as t => {
            {
                let err = p.write_end(t.name)
                if err != nil {
                    return err
                }
            }
        }
        CharData as t => {
            escape_text_inner(p, t, false)
        }
        Comment as t => {
            if bytes::contains(t, end_comment) {
                return fmt::errorf("xml: EncodeToken of Comment containing --> marker")
            }
            p.write_string("<!--")
            p.write(t)
            p.write_string("-->")
            return p.cached_write_error()
        }
        ProcInst as t => {
            if t.target == "xml" and p.w.buffered() != 0 {
                return fmt::errorf("xml: EncodeToken of ProcInst xml target only valid for xml declaration, first token encoded")
            }
            if not is_name_string(t.target) {
                return fmt::errorf("xml: EncodeToken of ProcInst with invalid Target")
            }
            if bytes::contains(t.inst, end_proc_inst) {
                return fmt::errorf("xml: EncodeToken of ProcInst containing ?> marker")
            }
            p.write_string("<?")
            p.write_string(t.target)
            if t.inst.length() > 0 {
                p.write_byte(' ')
                p.write(t.inst)
            }
            p.write_string("?>")
        }
        Directive as t => {
            if not is_valid_directive(t) {
                return fmt::errorf("xml: EncodeToken of Directive containing wrong < or > markers")
            }
            p.write_string("<!")
            p.write(t)
            p.write_string(">")
        }
        _ => {
            return fmt::errorf("xml: EncodeToken of invalid token type")
        }
    }
    return p.cached_write_error()
}

// is_valid_directive reports whether dir is a valid directive text,
// meaning angle brackets are matched, ignoring comments and strings.
function is_valid_directive(dir: Directive) -> boolean {
    let mutable depth: integer = 0
    let mutable inquote: uint8 = 0
    let mutable incomment: boolean = false
    for (i, c) in dir {
        when {
            incomment => {
                if c == '>' {
                    {
                        let n = 1 + i - end_comment.length()
                        if n >= 0 and bytes::equal(dir[n..<i + 1], end_comment) {
                            incomment = false
                        }
                    }
                }
            }
            inquote != 0 => {
                if c == inquote {
                    inquote = 0
                }
            }
            c == '\'' or c == '"' => {
                inquote = c
            }
            c == '<' => {
                if i + beg_comment.length() < dir.length() and bytes::equal(dir[i..<i + beg_comment.length()], beg_comment) {
                    incomment = true
                } else {
                    depth += 1
                }
            }
            c == '>' => {
                if depth == 0 {
                    return false
                }
                depth -= 1
            }
        }
    }
    return depth == 0 and inquote == 0 and not incomment
}

// Encoder.flush flushes any buffered XML to the underlying writer.
// See the `Encoder.encode_token` documentation for details about when it is necessary.
export function (mutable enc: &Encoder).flush() -> Error {
    return enc.p.w.flush()
}

// Encoder.close the Encoder, indicating that no more data will be written. It flushes
// any buffered XML to the underlying writer and returns an error if the
// written XML is invalid (e.g. by containing unclosed elements).
export function (mutable enc: &Encoder).close() -> Error {
    return enc.p.close()
}

struct Printer {
    w: &bufio::Writer,
    encoder: &Encoder,
    seq: integer,
    indent: string,
    prefix: string,
    depth: integer,
    indented_in: boolean,
    put_newline: boolean,
    attr_ns: {string: string},
    attr_prefix: {string: string},
    prefixes: [string],
    tags: [Name],
    closed: boolean,
    err: Error,
}

// Printer.create_attr_prefix finds the name space prefix attribute to use for the given name space,
// defining a new prefix if necessary. It returns the prefix.
function (mutable p: &Printer).create_attr_prefix(url: string) -> string {
    {
        let prefix = p.attr_prefix[url]
        if prefix != "" {
            return prefix
        }
    }
    if url == XML_URL {
        return XML_PREFIX
    }
    if p.attr_prefix == nil {
        p.attr_prefix = ({string: string})::new()
        p.attr_ns = ({string: string})::new()
    }
    let mutable prefix = strings::trim_right(url, "/")
    {
        let i = strings::last_index(prefix, "/")
        if i >= 0 {
            prefix = prefix[i + 1..]
        }
    }
    if prefix == "" or not is_name(prefix as [byte]) or strings::contains(prefix, ":") {
        prefix = "_"
    }
    if prefix.length() >= 3 and strings::equal_fold(prefix[..<3], "xml") {
        prefix = "_" + prefix
    }
    if p.attr_ns[prefix] != "" {
        {
            p.seq += 1
            loop {
                {
                    let id = prefix + "_" + strconv::itoa(p.seq)
                    if p.attr_ns[id] == "" {
                        prefix = id
                        break
                    }
                }
                p.seq += 1
            }
        }
    }
    p.attr_prefix[url] = prefix
    p.attr_ns[prefix] = url
    p.write_string("xmlns:")
    p.write_string(prefix)
    p.write_string("=\"")
    escape_text(p, url as [byte])
    p.write_string("\" ")
    p.prefixes = p.prefixes.appending(prefix)
    return prefix
}

// Printer.delete_attr_prefix removes an attribute name space prefix.
function (p: &Printer).delete_attr_prefix(prefix: string) {
    p.attr_prefix.remove(p.attr_ns[prefix])
    p.attr_ns.remove(prefix)
}

function (mutable p: &Printer).mark_prefix() {
    p.prefixes = p.prefixes.appending("")
}

function (mutable p: &Printer).pop_prefix() {
    while p.prefixes.length() > 0 {
        let prefix = p.prefixes[p.prefixes.length() - 1]
        p.prefixes = p.prefixes[..<p.prefixes.length() - 1]
        if prefix == "" {
            break
        }
        p.delete_attr_prefix(prefix)
    }
}

// Printer.marshal_value writes one or more XML elements representing val.
// If val was obtained from a struct field, finfo must have its details.
function (mutable p: &Printer).marshal_value(mutable val: reflect::Value, finfo: &FieldInfo, start_template: &StartElement) -> Error {
    if start_template != nil and start_template.name.local == "" {
        return fmt::errorf("xml: EncodeElement of StartElement with missing name")
    }
    if not val.is_valid() {
        return nil
    }
    if finfo != nil and finfo.flags & F_OMIT_EMPTY != 0 and is_empty_value(val) {
        return nil
    }
    while val.kind() == reflect::INTERFACE or val.kind() == reflect::POINTER {
        if val.is_nil() {
            return nil
        }
        val = val.elem()
    }
    let kind = val.kind()
    let typ = val.type()
    if val.can_interface() {
        {
            let (marshaler, ok) = reflect::type_assert<Marshaler>(val)
            if ok {
                return p.marshal_interface(marshaler, default_start(typ, finfo, start_template))
            }
        }
    }
    if val.can_addr() {
        let pv = val.addr()
        if pv.can_interface() {
            {
                let (marshaler, ok) = reflect::type_assert<Marshaler>(pv)
                if ok {
                    return p.marshal_interface(marshaler, default_start(pv.type(), finfo, start_template))
                }
            }
        }
    }
    if val.can_interface() {
        {
            let (text_marshaler, ok) = reflect::type_assert<encoding::TextMarshaler>(val)
            if ok {
                return p.marshal_text_interface(text_marshaler, default_start(typ, finfo, start_template))
            }
        }
    }
    if val.can_addr() {
        let pv = val.addr()
        if pv.can_interface() {
            {
                let (text_marshaler, ok) = reflect::type_assert<encoding::TextMarshaler>(pv)
                if ok {
                    return p.marshal_text_interface(text_marshaler, default_start(pv.type(), finfo, start_template))
                }
            }
        }
    }
    if (kind == reflect::SLICE or kind == reflect::ARRAY) and typ.elem().kind() != reflect::UINT8 {
        {
            let mutable i = 0
            let n = val.len()
            while i < n {
                {
                    let err = p.marshal_value(val.index(i), finfo, start_template)
                    if err != nil {
                        return err
                    }
                }
                i += 1
            }
        }
        return nil
    }
    let (mutable tinfo, mutable err) = get_type_info(typ)
    if err != nil {
        return err
    }
    let mutable start = StartElement {}
    if start_template != nil {
        start.name = start_template.name
        start.attr = start.attr.extend(start_template.attr)
    } else if tinfo.xmlname != nil {
        let mutable xmlname = tinfo.xmlname
        if xmlname.name != "" {
            (start.name.space, start.name.local) = (xmlname.xmlns, xmlname.name)
        } else {
            let fv = xmlname.value(val, DONT_INIT_NIL_POINTERS)
            {
                let (v, ok) = reflect::type_assert<Name>(fv)
                if ok and v.local != "" {
                    start.name = v
                }
            }
        }
    }
    if start.name.local == "" and finfo != nil {
        (start.name.space, start.name.local) = (finfo.xmlns, finfo.name)
    }
    if start.name.local == "" {
        let mutable name = typ.name()
        {
            let i = strings::index_byte(name, '[')
            if i >= 0 {
                name = name[..<i]
            }
        }
        if name == "" {
            return &UnsupportedTypeError { type: typ }
        }
        start.name.local = name
    }
    for i in 0..<tinfo.fields.length() {
        let mutable finfo = &tinfo.fields[i]
        if finfo.flags & F_ATTR == 0 {
            continue
        }
        let fv = finfo.value(val, DONT_INIT_NIL_POINTERS)
        if finfo.flags & F_OMIT_EMPTY != 0 and (not fv.is_valid() or is_empty_value(fv)) {
            continue
        }
        if fv.kind() == reflect::INTERFACE and fv.is_nil() {
            continue
        }
        let name = Name { space: finfo.xmlns, local: finfo.name }
        {
            let err = p.marshal_attr(&start, name, fv)
            if err != nil {
                return err
            }
        }
    }
    if tinfo.xmlname != nil and start.name.space == "" and tinfo.xmlname.xmlns == "" and tinfo.xmlname.name == "" and p.tags.length() != 0 and p.tags[p.tags.length() - 1].space != "" {
        start.attr = start.attr.appending(Attr { name: Name { space: "", local: XMLNS_PREFIX }, value: "" })
    }
    {
        let err = p.write_start(&start)
        if err != nil {
            return err
        }
    }
    if val.kind() == reflect::STRUCT {
        err = p.marshal_struct(tinfo, val)
    } else {
        let (s, b, err1) = p.marshal_simple(typ, val)
        if err1 != nil {
            err = err1
        } else if b != nil {
            escape_text(p, b)
        } else {
            p.escape_string(s)
        }
    }
    if err != nil {
        return err
    }
    {
        let err = p.write_end(start.name)
        if err != nil {
            return err
        }
    }
    return p.cached_write_error()
}

// Printer.marshal_attr marshals an attribute with the given name and value, adding to start.Attr.
function (mutable p: &Printer).marshal_attr(mutable start: &StartElement, name: Name, mutable val: reflect::Value) -> Error {
    if val.can_interface() {
        {
            let (marshaler, ok) = reflect::type_assert<MarshalerAttr>(val)
            if ok {
                let (attr, err) = marshaler.marshal_xml_attr(name)
                if err != nil {
                    return err
                }
                if attr.name.local != "" {
                    start.attr = start.attr.appending(attr)
                }
                return nil
            }
        }
    }
    if val.can_addr() {
        let pv = val.addr()
        if pv.can_interface() {
            {
                let (marshaler, ok) = reflect::type_assert<MarshalerAttr>(pv)
                if ok {
                    let (attr, err) = marshaler.marshal_xml_attr(name)
                    if err != nil {
                        return err
                    }
                    if attr.name.local != "" {
                        start.attr = start.attr.appending(attr)
                    }
                    return nil
                }
            }
        }
    }
    if val.can_interface() {
        {
            let (text_marshaler, ok) = reflect::type_assert<encoding::TextMarshaler>(val)
            if ok {
                let (text, err) = text_marshaler.marshal_text()
                if err != nil {
                    return err
                }
                start.attr = start.attr.appending(Attr { name: name, value: text as string })
                return nil
            }
        }
    }
    if val.can_addr() {
        let pv = val.addr()
        if pv.can_interface() {
            {
                let (text_marshaler, ok) = reflect::type_assert<encoding::TextMarshaler>(pv)
                if ok {
                    let (text, err) = text_marshaler.marshal_text()
                    if err != nil {
                        return err
                    }
                    start.attr = start.attr.appending(Attr { name: name, value: text as string })
                    return nil
                }
            }
        }
    }
    when val.kind() is {
        reflect::POINTER | reflect::INTERFACE => {
            if val.is_nil() {
                return nil
            }
            val = val.elem()
        }
    }
    if val.kind() == reflect::SLICE and val.type().elem().kind() != reflect::UINT8 {
        let n = val.len()
        {
            let mutable i = 0
            while i < n {
                {
                    let err = p.marshal_attr(start, name, val.index(i))
                    if err != nil {
                        return err
                    }
                }
                i += 1
            }
        }
        return nil
    }
    if val.type() == attr_type {
        let (attr, _) = reflect::type_assert<Attr>(val)
        start.attr = start.attr.appending(attr)
        return nil
    }
    let (mutable s, b, err) = p.marshal_simple(val.type(), val)
    if err != nil {
        return err
    }
    if b != nil {
        s = b as string
    }
    start.attr = start.attr.appending(Attr { name: name, value: s })
    return nil
}

// default_start returns the default start element to use,
// given the reflect type, field info, and start template.
function default_start(typ: reflect::Type, finfo: &FieldInfo, start_template: &StartElement) -> StartElement {
    let mutable start = StartElement {}
    if start_template != nil {
        start.name = start_template.name
        start.attr = start.attr.extend(start_template.attr)
    } else if finfo != nil and finfo.name != "" {
        start.name.local = finfo.name
        start.name.space = finfo.xmlns
    } else if typ.name() != "" {
        start.name.local = typ.name()
    } else {
        start.name.local = typ.elem().name()
    }
    return start
}

// Printer.marshal_interface marshals a Marshaler interface value.
function (mutable p: &Printer).marshal_interface(val: Marshaler, start: StartElement) -> Error {
    p.tags = p.tags.appending(Name {})
    let n = p.tags.length()
    let err = val.marshal_xml(p.encoder, start)
    if err != nil {
        return err
    }
    if p.tags.length() > n {
        return fmt::errorf("xml: %s.MarshalXML wrote invalid XML: <%s> not closed", receiver_type(val), p.tags[p.tags.length() - 1].local)
    }
    p.tags = p.tags[..<n - 1]
    return nil
}

// Printer.marshal_text_interface marshals a TextMarshaler interface value.
function (mutable p: &Printer).marshal_text_interface(val: encoding::TextMarshaler, mutable start: StartElement) -> Error {
    {
        let err = p.write_start(&start)
        if err != nil {
            return err
        }
    }
    let (text, err) = val.marshal_text()
    if err != nil {
        return err
    }
    escape_text(p, text)
    return p.write_end(start.name)
}

// Printer.write_start writes the given start element.
function (mutable p: &Printer).write_start(start: &StartElement) -> Error {
    if start.name.local == "" {
        return fmt::errorf("xml: start tag with no name")
    }
    p.tags = p.tags.appending(start.name)
    p.mark_prefix()
    p.write_indent(1)
    p.write_byte('<')
    p.write_string(start.name.local)
    if start.name.space != "" {
        p.write_string(" xmlns=\"")
        p.escape_string(start.name.space)
        p.write_byte('"')
    }
    for attr in start.attr {
        let name = attr.name
        if name.local == "" {
            continue
        }
        p.write_byte(' ')
        if name.space != "" {
            p.write_string(p.create_attr_prefix(name.space))
            p.write_byte(':')
        }
        p.write_string(name.local)
        p.write_string("=\"")
        p.escape_string(attr.value)
        p.write_byte('"')
    }
    p.write_byte('>')
    return nil
}

function (mutable p: &Printer).write_end(name: Name) -> Error {
    if name.local == "" {
        return fmt::errorf("xml: end tag with no name")
    }
    if p.tags.length() == 0 or p.tags[p.tags.length() - 1].local == "" {
        return fmt::errorf("xml: end tag </%s> without start tag", name.local)
    }
    {
        let top = p.tags[p.tags.length() - 1]
        if top != name {
            if top.local != name.local {
                return fmt::errorf("xml: end tag </%s> does not match start tag <%s>", name.local, top.local)
            }
            return fmt::errorf("xml: end tag </%s> in namespace %s does not match start tag <%s> in namespace %s", name.local, name.space, top.local, top.space)
        }
    }
    p.tags = p.tags[..<p.tags.length() - 1]
    p.write_indent(-1)
    p.write_byte('<')
    p.write_byte('/')
    p.write_string(name.local)
    p.write_byte('>')
    p.pop_prefix()
    return nil
}

function (p: &Printer).marshal_simple(typ: reflect::Type, val: reflect::Value) -> (string, [byte], Error) {
    when val.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return (strconv::format_int(val.int(), 10), nil, nil)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return (strconv::format_uint(val.uint(), 10), nil, nil)
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return (strconv::format_float(val.float(), 'g', -1, val.type().bits()), nil, nil)
        }
        reflect::STRING => {
            return (val.string(), nil, nil)
        }
        reflect::BOOL => {
            return (strconv::format_bool(val.bool()), nil, nil)
        }
        reflect::ARRAY => {
            if typ.elem().kind() != reflect::UINT8 {
                break
            }
            let mutable bytes: [byte] = nil
            if val.can_addr() {
                bytes = val.bytes()
            } else {
                bytes = ([byte])::with_length(val.len())
                reflect::copy(reflect::value_of(bytes), val)
            }
            return ("", bytes, nil)
        }
        reflect::SLICE => {
            if typ.elem().kind() != reflect::UINT8 {
                break
            }
            return ("", val.bytes(), nil)
        }
    }
    return ("", nil, &UnsupportedTypeError { type: typ })
}

let dd_bytes = "--" as [byte]

// indirect drills into interfaces and pointers, returning the pointed-at value.
// If it encounters a nil interface or pointer, indirect returns that nil value.
// This can turn into an infinite loop given a cyclic chain,
// but it matches the Go 1 behavior.
function indirect(mutable vf: reflect::Value) -> reflect::Value {
    while vf.kind() == reflect::INTERFACE or vf.kind() == reflect::POINTER {
        if vf.is_nil() {
            return vf
        }
        vf = vf.elem()
    }
    return vf
}

function (mutable p: &Printer).marshal_struct(mutable tinfo: &TypeInfo, val: reflect::Value) -> Error {
    let mutable s = ParentStack { p: p }
    for i in 0..<tinfo.fields.length() {
        let mutable finfo = &tinfo.fields[i]
        if finfo.flags & F_ATTR != 0 {
            continue
        }
        let mutable vf = finfo.value(val, DONT_INIT_NIL_POINTERS)
        if not vf.is_valid() {
            continue
        }
        when finfo.flags & F_MODE is {
            F_CDATA | F_CHAR_DATA => {
                let mutable emit = escape_text
                if finfo.flags & F_MODE == F_CDATA {
                    emit = emit_cdata
                }
                {
                    let err = s.trim(finfo.parents)
                    if err != nil {
                        return err
                    }
                }
                if vf.can_interface() {
                    {
                        let (text_marshaler, ok) = reflect::type_assert<encoding::TextMarshaler>(vf)
                        if ok {
                            let (data, err) = text_marshaler.marshal_text()
                            if err != nil {
                                return err
                            }
                            {
                                let err = emit(p, data)
                                if err != nil {
                                    return err
                                }
                            }
                            continue
                        }
                    }
                }
                if vf.can_addr() {
                    let pv = vf.addr()
                    if pv.can_interface() {
                        {
                            let (text_marshaler, ok) = reflect::type_assert<encoding::TextMarshaler>(pv)
                            if ok {
                                let (data, err) = text_marshaler.marshal_text()
                                if err != nil {
                                    return err
                                }
                                {
                                    let err = emit(p, data)
                                    if err != nil {
                                        return err
                                    }
                                }
                                continue
                            }
                        }
                    }
                }
                let scratch: [byte; 64] = ([byte; 64])::zero()
                vf = indirect(vf)
                when vf.kind() is {
                    reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                        {
                            let err = emit(p, strconv::append_int(scratch[..<0], vf.int(), 10))
                            if err != nil {
                                return err
                            }
                        }
                    }
                    reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                        {
                            let err = emit(p, strconv::append_uint(scratch[..<0], vf.uint(), 10))
                            if err != nil {
                                return err
                            }
                        }
                    }
                    reflect::FLOAT32 | reflect::FLOAT64 => {
                        {
                            let err = emit(p, strconv::append_float(scratch[..<0], vf.float(), 'g', -1, vf.type().bits()))
                            if err != nil {
                                return err
                            }
                        }
                    }
                    reflect::BOOL => {
                        {
                            let err = emit(p, strconv::append_bool(scratch[..<0], vf.bool()))
                            if err != nil {
                                return err
                            }
                        }
                    }
                    reflect::STRING => {
                        {
                            let err = emit(p, vf.string() as [byte])
                            if err != nil {
                                return err
                            }
                        }
                    }
                    reflect::SLICE => {
                        {
                            let (elem, ok) = reflect::type_assert<[byte]>(vf)
                            if ok {
                                {
                                    let err = emit(p, elem)
                                    if err != nil {
                                        return err
                                    }
                                }
                            }
                        }
                    }
                }
                continue
            }
            F_COMMENT => {
                {
                    let err = s.trim(finfo.parents)
                    if err != nil {
                        return err
                    }
                }
                vf = indirect(vf)
                let k = vf.kind()
                if not (k == reflect::STRING or (k == reflect::SLICE and vf.type().elem().kind() == reflect::UINT8)) {
                    return fmt::errorf("xml: bad type for comment field of %s", val.type())
                }
                if vf.len() == 0 {
                    continue
                }
                p.write_indent(0)
                p.write_string("<!--")
                let mutable dash_dash = false
                let mutable dash_last = false
                when k is {
                    reflect::STRING => {
                        let s = vf.string()
                        dash_dash = strings::contains(s, "--")
                        dash_last = s[s.length() - 1] == '-'
                        if not dash_dash {
                            p.write_string(s)
                        }
                    }
                    reflect::SLICE => {
                        let b = vf.bytes()
                        dash_dash = bytes::contains(b, dd_bytes)
                        dash_last = b[b.length() - 1] == '-'
                        if not dash_dash {
                            p.write(b)
                        }
                    }
                    _ => {
                        panic("can't happen")
                    }
                }
                if dash_dash {
                    return fmt::errorf("xml: comments must not contain \"--\"")
                }
                if dash_last {
                    p.write_byte(' ')
                }
                p.write_string("-->")
                continue
            }
            F_INNER_XML => {
                vf = indirect(vf)
                let iface = vf.interface()
                when iface is {
                    [byte] as raw => {
                        p.write(raw)
                        continue
                    }
                    string as raw => {
                        p.write_string(raw)
                        continue
                    }
                }
            }
            F_ELEMENT | (F_ELEMENT | F_ANY) => {
                {
                    let err = s.trim(finfo.parents)
                    if err != nil {
                        return err
                    }
                }
                if finfo.parents.length() > s.stack.length() {
                    if (vf.kind() != reflect::POINTER and vf.kind() != reflect::INTERFACE) or not vf.is_nil() {
                        {
                            let err = s.push(finfo.parents[s.stack.length()..])
                            if err != nil {
                                return err
                            }
                        }
                    }
                }
            }
        }
        {
            let err = p.marshal_value(vf, finfo, nil)
            if err != nil {
                return err
            }
        }
    }
    s.trim(nil)
    return p.cached_write_error()
}

// Printer.write implements io.Writer
export function (mutable p: &Printer).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if p.closed and p.err == nil {
        p.err = errors::new("use of closed Encoder")
    }
    if p.err == nil {
        (n, p.err) = p.w.write(b)
    }
    return (n, p.err)
}

// Printer.write_string implements io.StringWriter
export function (mutable p: &Printer).write_string(s: string) -> (integer, Error) {
    let mutable n: integer = 0
    if p.closed and p.err == nil {
        p.err = errors::new("use of closed Encoder")
    }
    if p.err == nil {
        (n, p.err) = p.w.write_string(s)
    }
    return (n, p.err)
}

// Printer.write_byte implements io.ByteWriter
export function (mutable p: &Printer).write_byte(c: byte) -> Error {
    if p.closed and p.err == nil {
        p.err = errors::new("use of closed Encoder")
    }
    if p.err == nil {
        p.err = p.w.write_byte(c)
    }
    return p.err
}

// Printer.close the Encoder, indicating that no more data will be written. It flushes
// any buffered XML to the underlying writer and returns an error if the
// written XML is invalid (e.g. by containing unclosed elements).
export function (mutable p: &Printer).close() -> Error {
    if p.closed {
        return nil
    }
    p.closed = true
    {
        let err = p.w.flush()
        if err != nil {
            return err
        }
    }
    if p.tags.length() > 0 {
        return fmt::errorf("unclosed tag <%s>", p.tags[p.tags.length() - 1].local)
    }
    return nil
}

// return the bufio Writer's cached write error
function (mutable p: &Printer).cached_write_error() -> Error {
    let (_, err) = p.write(nil)
    return err
}

function (mutable p: &Printer).write_indent(depth_delta: integer) {
    if p.prefix.length() == 0 and p.indent.length() == 0 {
        return
    }
    if depth_delta < 0 {
        p.depth -= 1
        if p.indented_in {
            p.indented_in = false
            return
        }
        p.indented_in = false
    }
    if p.put_newline {
        p.write_byte('\n')
    } else {
        p.put_newline = true
    }
    if p.prefix.length() > 0 {
        p.write_string(p.prefix)
    }
    if p.indent.length() > 0 {
        {
            let mutable i = 0
            while i < p.depth {
                p.write_string(p.indent)
                i += 1
            }
        }
    }
    if depth_delta > 0 {
        p.depth += 1
        p.indented_in = true
    }
}

struct ParentStack {
    p: &Printer,
    stack: [string],
}

// ParentStack.trim updates the XML context to match the longest common prefix of the stack
// and the given parents. A closing tag will be written for every parent
// popped. Passing a zero slice or nil will close all the elements.
function (mutable s: &ParentStack).trim(parents: [string]) -> Error {
    let mutable split = 0
    while split < parents.length() and split < s.stack.length() {
        if parents[split] != s.stack[split] {
            break
        }
        split += 1
    }
    {
        let mutable i = s.stack.length() - 1
        while i >= split {
            {
                let err = s.p.write_end(Name { local: s.stack[i] })
                if err != nil {
                    return err
                }
            }
            i -= 1
        }
    }
    s.stack = s.stack[..<split]
    return nil
}

// ParentStack.push adds parent elements to the stack and writes open tags.
function (mutable s: &ParentStack).push(parents: [string]) -> Error {
    {
        let mutable i = 0
        while i < parents.length() {
            {
                let err = s.p.write_start(&StartElement { name: Name { local: parents[i] } })
                if err != nil {
                    return err
                }
            }
            i += 1
        }
    }
    s.stack = s.stack.extend(parents)
    return nil
}

// UnsupportedTypeError is returned when `marshal` encounters a type
// that cannot be converted into XML.
export struct UnsupportedTypeError {
    export type: reflect::Type,
}

export function (e: &UnsupportedTypeError).error() -> string {
    return "xml: unsupported type: " + e.type.string()
}

function is_empty_value(v: reflect::Value) -> boolean {
    when v.kind() is {
        reflect::ARRAY | reflect::MAP | reflect::SLICE | reflect::STRING => {
            return v.len() == 0
        }
        reflect::BOOL | reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR | reflect::FLOAT32 | reflect::FLOAT64 | reflect::INTERFACE | reflect::POINTER => {
            return v.is_zero()
        }
    }
    return false
}
