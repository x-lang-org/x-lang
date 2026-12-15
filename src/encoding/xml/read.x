// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/encoding/xml/read.x
module xml

import bytes
import encoding
import errors
import fmt
import reflect
import runtime
import strconv
import strings

// unmarshal parses the XML-encoded data and stores the result in
// the value pointed to by v, which must be an arbitrary struct,
// slice, or string. Well-formed data that does not fit into v is
// discarded.
// Because Unmarshal uses the reflect package, it can only assign
// to exported (upper case) fields. Unmarshal uses a case-sensitive
// comparison to match XML element names to tag values and struct
// field names.
// Unmarshal maps an XML element to a struct using the following rules.
// In the rules, the tag of a field refers to the value associated with the
// key 'xml' in the struct field's tag (see the example above).
// - If the struct has a field of type [byte] or string with tag
// ",innerxml", Unmarshal accumulates the raw XML nested inside the
// element in that field. The rest of the rules still apply.
// - If the struct has a field named XMLName of type Name,
// Unmarshal records the element name in that field.
// - If the XMLName field has an associated tag of the form
// "name" or "namespace-URL name", the XML element must have
// the given name (and, optionally, name space) or else Unmarshal
// returns an error.
// - If the XML element has an attribute whose name matches a
// struct field name with an associated tag containing ",attr" or
// the explicit name in a struct field tag of the form "name,attr",
// Unmarshal records the attribute value in that field.
// - If the XML element has an attribute not handled by the previous
// rule and the struct has a field with an associated tag containing
// ",any,attr", Unmarshal records the attribute value in the first
// such field.
// - If the XML element contains character data, that data is
// accumulated in the first struct field that has tag ",chardata".
// The struct field may have type [byte] or string.
// If there is no such field, the character data is discarded.
// - If the XML element contains comments, they are accumulated in
// the first struct field that has tag ",comment".  The struct
// field may have type [byte] or string. If there is no such
// field, the comments are discarded.
// - If the XML element contains a sub-element whose name matches
// the prefix of a tag formatted as "a" or "a>b>c", unmarshal
// will descend into the XML structure looking for elements with the
// given names, and will map the innermost elements to that struct
// field. A tag starting with ">" is equivalent to one starting
// with the field name followed by ">".
// - If the XML element contains a sub-element whose name matches
// a struct field's XMLName tag and the struct field has no
// explicit name tag as per the previous rule, unmarshal maps
// the sub-element to that struct field.
// - If the XML element contains a sub-element whose name matches a
// field without any mode flags (",attr", ",chardata", etc), Unmarshal
// maps the sub-element to that struct field.
// - If the XML element contains a sub-element that hasn't matched any
// of the above rules and the struct has a field with tag ",any",
// unmarshal maps the sub-element to that struct field.
// - An anonymous struct field is handled as if the fields of its
// value were part of the outer struct.
// - A struct field with tag "-" is never unmarshaled into.
// If Unmarshal encounters a field type that implements the Unmarshaler
// interface, Unmarshal calls its UnmarshalXML method to produce the value from
// the XML element.  Otherwise, if the value implements
// `encoding::TextUnmarshaler`, Unmarshal calls that value's UnmarshalText method.
// Unmarshal maps an XML element to a string or [byte] by saving the
// concatenation of that element's character data in the string or
// [byte]. The saved [byte] is never nil.
// Unmarshal maps an attribute value to a string or [byte] by saving
// the value in the string or slice.
// Unmarshal maps an attribute value to an `Attr` by saving the attribute,
// including its name, in the Attr.
// Unmarshal maps an XML element or attribute value to a slice by
// extending the length of the slice and mapping the element or attribute
// to the newly created value.
// Unmarshal maps an XML element or attribute value to a bool by
// setting it to the boolean value represented by the string. Whitespace
// is trimmed and ignored.
// Unmarshal maps an XML element or attribute value to an integer or
// floating-point field by setting the field to the result of
// interpreting the string value in decimal. There is no check for
// overflow. Whitespace is trimmed and ignored.
// Unmarshal maps an XML element to a Name by recording the element
// name.
// Unmarshal maps an XML element to a pointer by setting the pointer
// to a freshly allocated value and then mapping the element to that value.
// A missing element or empty attribute value will be unmarshaled as a zero value.
// If the field is a slice, a zero value will be appended to the field. Otherwise, the
// field will be set to its zero value.
export function unmarshal(data: [byte], v: any) -> Error {
    return new_decoder(bytes::new_reader(data)).decode(v)
}

// Decoder.decode works like `unmarshal`, except it reads the decoder
// stream to find the start element.
export function (mutable d: &Decoder).decode(v: any) -> Error {
    return d.decode_element(v, nil)
}

// Decoder.decode_element works like `unmarshal` except that it takes
// a pointer to the start XML element to decode into v.
// It is useful when a client reads some raw XML tokens itself
// but also wants to defer to `unmarshal` for some elements.
export function (mutable d: &Decoder).decode_element(v: any, start: &StartElement) -> Error {
    let val = reflect::value_of(v)
    if val.kind() != reflect::POINTER {
        return errors::new("non-pointer passed to Unmarshal")
    }
    if val.is_nil() {
        return errors::new("nil pointer passed to Unmarshal")
    }
    return d.unmarshal(val.elem(), start)
}

// An UnmarshalError represents an error in the unmarshaling process.
export type UnmarshalError = string

export function (e: UnmarshalError).error() -> string {
    return e as string
}

// Unmarshaler is the interface implemented by objects that can unmarshal
// an XML element description of themselves.
// UnmarshalXML decodes a single XML element
// beginning with the given start element.
// If it returns an error, the outer call to Unmarshal stops and
// returns that error.
// UnmarshalXML must consume exactly one XML element.
// One common implementation strategy is to unmarshal into
// a separate value with a layout matching the expected XML
// using d.DecodeElement, and then to copy the data from
// that value into the receiver.
// Another common strategy is to use d.Token to process the
// XML object one token at a time.
// UnmarshalXML may not use d.RawToken.
export interface Unmarshaler {
    function unmarshal_xml(d: &Decoder, start: StartElement) -> Error
}

// UnmarshalerAttr is the interface implemented by objects that can unmarshal
// an XML attribute description of themselves.
// UnmarshalXMLAttr decodes a single XML attribute.
// If it returns an error, the outer call to `unmarshal` stops and
// returns that error.
// UnmarshalXMLAttr is used only for struct fields with the
// "attr" option in the field tag.
export interface UnmarshalerAttr {
    function unmarshal_xml_attr(attr: Attr) -> Error
}

// receiver_type returns the receiver type to use in an expression like "%s.MethodName".
function receiver_type(val: any) -> string {
    let t = reflect::type_of(val)
    if t.name() != "" {
        return t.string()
    }
    return "(" + t.string() + ")"
}

// Decoder.unmarshal_interface unmarshals a single XML element into val.
// start is the opening tag of the element.
function (mutable d: &Decoder).unmarshal_interface(val: Unmarshaler, start: &StartElement) -> Error {
    d.push_eof()
    let saved_in_unmarshal_xml = d.in_unmarshal_xml
    d.in_unmarshal_xml = true
    defer function() {
        d.in_unmarshal_xml = saved_in_unmarshal_xml
    }()
    let err = val.unmarshal_xml(d, *start)
    if err != nil {
        d.pop_eof()
        return err
    }
    if not d.pop_eof() {
        return fmt::errorf("xml: %s.UnmarshalXML did not consume entire <%s> element", receiver_type(val), start.name.local)
    }
    return nil
}

// Decoder.unmarshal_text_interface unmarshals a single XML element into val.
// The chardata contained in the element (but not its children)
// is passed to the text unmarshaler.
function (mutable d: &Decoder).unmarshal_text_interface(val: encoding::TextUnmarshaler) -> Error {
    let mutable buf: [byte] = nil
    let mutable depth = 1
    while depth > 0 {
        let (t, err) = d.token()
        if err != nil {
            return err
        }
        when t is {
            CharData as t => {
                if depth == 1 {
                    buf = buf.extend(t)
                }
            }
            StartElement => {
                depth += 1
            }
            EndElement => {
                depth -= 1
            }
        }
    }
    return val.unmarshal_text(buf)
}

// Decoder.unmarshal_attr unmarshals a single XML attribute into val.
function (mutable d: &Decoder).unmarshal_attr(mutable val: reflect::Value, attr: Attr) -> Error {
    if val.kind() == reflect::POINTER {
        if val.is_nil() {
            val.set(reflect::new(val.type().elem()))
        }
        val = val.elem()
    }
    if val.can_interface() {
        {
            let (unmarshaler, ok) = reflect::type_assert<UnmarshalerAttr>(val)
            if ok {
                return unmarshaler.unmarshal_xml_attr(attr)
            }
        }
    }
    if val.can_addr() {
        let pv = val.addr()
        if pv.can_interface() {
            {
                let (unmarshaler, ok) = reflect::type_assert<UnmarshalerAttr>(pv)
                if ok {
                    return unmarshaler.unmarshal_xml_attr(attr)
                }
            }
        }
    }
    if val.can_interface() {
        {
            let (text_unmarshaler, ok) = reflect::type_assert<encoding::TextUnmarshaler>(val)
            if ok {
                return text_unmarshaler.unmarshal_text(attr.value as [byte])
            }
        }
    }
    if val.can_addr() {
        let pv = val.addr()
        if pv.can_interface() {
            {
                let (text_unmarshaler, ok) = reflect::type_assert<encoding::TextUnmarshaler>(pv)
                if ok {
                    return text_unmarshaler.unmarshal_text(attr.value as [byte])
                }
            }
        }
    }
    if val.kind() == reflect::SLICE and val.type().elem().kind() != reflect::UINT8 {
        let n = val.len()
        val.grow(1)
        val.set_len(n + 1)
        {
            let err = d.unmarshal_attr(val.index(n), attr)
            if err != nil {
                val.set_len(n)
                return err
            }
        }
        return nil
    }
    if val.type() == attr_type {
        val.set(reflect::value_of(attr))
        return nil
    }
    return copy_value(val, attr.value as [byte])
}

let attr_type = reflect::type_for<Attr>()

const MAX_UNMARSHAL_DEPTH = 10000

const MAX_UNMARSHAL_DEPTH_WASM = 5000

let err_unmarshal_depth = errors::new("exceeded max depth")

// Unmarshal a single XML element into val.
function (mutable d: &Decoder).unmarshal(mutable val: reflect::Value, mutable start: &StartElement) -> Error {
    if d.stk_depth > MAX_UNMARSHAL_DEPTH or (runtime::GOARCH == "wasm" and d.stk_depth > MAX_UNMARSHAL_DEPTH_WASM) {
        return err_unmarshal_depth
    }
    if start == nil {
        loop {
            let (tok, err) = d.token()
            if err != nil {
                return err
            }
            {
                let (mutable t, ok) = try_as<StartElement>(tok)
                if ok {
                    start = &t
                    break
                }
            }
        }
    }
    if val.kind() == reflect::INTERFACE and not val.is_nil() {
        let e = val.elem()
        if e.kind() == reflect::POINTER and not e.is_nil() {
            val = e
        }
    }
    if val.kind() == reflect::POINTER {
        if val.is_nil() {
            val.set(reflect::new(val.type().elem()))
        }
        val = val.elem()
    }
    if val.can_interface() {
        {
            let (unmarshaler, ok) = reflect::type_assert<Unmarshaler>(val)
            if ok {
                return d.unmarshal_interface(unmarshaler, start)
            }
        }
    }
    if val.can_addr() {
        let pv = val.addr()
        if pv.can_interface() {
            {
                let (unmarshaler, ok) = reflect::type_assert<Unmarshaler>(pv)
                if ok {
                    return d.unmarshal_interface(unmarshaler, start)
                }
            }
        }
    }
    if val.can_interface() {
        {
            let (text_unmarshaler, ok) = reflect::type_assert<encoding::TextUnmarshaler>(val)
            if ok {
                return d.unmarshal_text_interface(text_unmarshaler)
            }
        }
    }
    if val.can_addr() {
        let pv = val.addr()
        if pv.can_interface() {
            {
                let (text_unmarshaler, ok) = reflect::type_assert<encoding::TextUnmarshaler>(pv)
                if ok {
                    return d.unmarshal_text_interface(text_unmarshaler)
                }
            }
        }
    }
    let mutable data: [byte] = nil
    let mutable save_data = reflect::Value {}
    let mutable comment: [byte] = nil
    let mutable save_comment = reflect::Value {}
    let mutable save_xml = reflect::Value {}
    let mutable save_xml_index: integer = 0
    let mutable save_xml_data: [byte] = nil
    let mutable save_any = reflect::Value {}
    let mutable sv = reflect::Value {}
    let mutable tinfo: &TypeInfo = nil
    let mutable err: Error = nil
    {
        let v = val
        when v.kind() is {
            reflect::INTERFACE => {
                return d.skip()
            }
            reflect::SLICE => {
                let typ = v.type()
                if typ.elem().kind() == reflect::UINT8 {
                    save_data = v
                    break
                }
                let n = v.len()
                v.grow(1)
                v.set_len(n + 1)
                {
                    let err = d.unmarshal(v.index(n), start)
                    if err != nil {
                        v.set_len(n)
                        return err
                    }
                }
                return nil
            }
            reflect::BOOL | reflect::FLOAT32 | reflect::FLOAT64 | reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR | reflect::STRING => {
                save_data = v
            }
            reflect::STRUCT => {
                let typ = v.type()
                if typ == name_type {
                    v.set(reflect::value_of(start.name))
                    break
                }
                sv = v
                (tinfo, err) = get_type_info(typ)
                if err != nil {
                    return err
                }
                if tinfo.xmlname != nil {
                    let mutable finfo = tinfo.xmlname
                    if finfo.name != "" and finfo.name != start.name.local {
                        return ("expected element type <" + finfo.name + "> but have <" + start.name.local + ">") as UnmarshalError
                    }
                    if finfo.xmlns != "" and finfo.xmlns != start.name.space {
                        let mutable e = "expected element <" + finfo.name + "> in name space " + finfo.xmlns + " but have "
                        if start.name.space == "" {
                            e += "no name space"
                        } else {
                            e += start.name.space
                        }
                        return e as UnmarshalError
                    }
                    let fv = finfo.value(sv, INIT_NIL_POINTERS)
                    {
                        let (_, ok) = reflect::type_assert<Name>(fv)
                        if ok {
                            fv.set(reflect::value_of(start.name))
                        }
                    }
                }
                for a in start.attr {
                    let mutable handled = false
                    let mutable any_val = -1
                    for i in 0..<tinfo.fields.length() {
                        let mutable finfo = &tinfo.fields[i]
                        when finfo.flags & F_MODE is {
                            F_ATTR => {
                                let strv = finfo.value(sv, INIT_NIL_POINTERS)
                                if a.name.local == finfo.name and (finfo.xmlns == "" or finfo.xmlns == a.name.space) {
                                    {
                                        let err = d.unmarshal_attr(strv, a)
                                        if err != nil {
                                            return err
                                        }
                                    }
                                    handled = true
                                }
                            }
                            (F_ANY | F_ATTR) => {
                                if any_val == -1 {
                                    any_val = i
                                }
                            }
                        }
                    }
                    if not handled and any_val >= 0 {
                        let mutable finfo = &tinfo.fields[any_val]
                        let strv = finfo.value(sv, INIT_NIL_POINTERS)
                        {
                            let err = d.unmarshal_attr(strv, a)
                            if err != nil {
                                return err
                            }
                        }
                    }
                }
                for i in 0..<tinfo.fields.length() {
                    let mutable finfo = &tinfo.fields[i]
                    when finfo.flags & F_MODE is {
                        F_CDATA | F_CHAR_DATA => {
                            if not save_data.is_valid() {
                                save_data = finfo.value(sv, INIT_NIL_POINTERS)
                            }
                        }
                        F_COMMENT => {
                            if not save_comment.is_valid() {
                                save_comment = finfo.value(sv, INIT_NIL_POINTERS)
                            }
                        }
                        F_ANY | (F_ANY | F_ELEMENT) => {
                            if not save_any.is_valid() {
                                save_any = finfo.value(sv, INIT_NIL_POINTERS)
                            }
                        }
                        F_INNER_XML => {
                            if not save_xml.is_valid() {
                                save_xml = finfo.value(sv, INIT_NIL_POINTERS)
                                if d.saved == nil {
                                    save_xml_index = 0
                                    d.saved = &bytes::Buffer {}
                                } else {
                                    save_xml_index = d.saved_offset()
                                }
                            }
                        }
                    }
                }
            }
            _ => {
                return errors::new("unknown type " + v.type().string())
            }
        }
    }
    label 'loop:
    loop {
        let mutable saved_offset: integer = 0
        if save_xml.is_valid() {
            saved_offset = d.saved_offset()
        }
        let (tok, mutable err) = d.token()
        if err != nil {
            return err
        }
        when tok is {
            StartElement as t => {
                let mutable consumed = false
                if sv.is_valid() {
                    (consumed, err) = d.unmarshal_path(tinfo, sv, nil, &t)
                    if err != nil {
                        return err
                    }
                    if not consumed and save_any.is_valid() {
                        consumed = true
                        {
                            let err = d.unmarshal(save_any, &t)
                            if err != nil {
                                return err
                            }
                        }
                    }
                }
                if not consumed {
                    {
                        let err = d.skip()
                        if err != nil {
                            return err
                        }
                    }
                }
            }
            EndElement => {
                if save_xml.is_valid() {
                    save_xml_data = d.saved.bytes()[save_xml_index..<saved_offset]
                    if save_xml_index == 0 {
                        d.saved = nil
                    }
                }
                break 'loop
            }
            CharData as t => {
                if save_data.is_valid() {
                    data = data.extend(t)
                }
            }
            Comment as t => {
                if save_comment.is_valid() {
                    comment = comment.extend(t)
                }
            }
        }
    }
    if save_data.is_valid() and save_data.can_interface() {
        {
            let (text_unmarshaler, ok) = reflect::type_assert<encoding::TextUnmarshaler>(save_data)
            if ok {
                {
                    let err = text_unmarshaler.unmarshal_text(data)
                    if err != nil {
                        return err
                    }
                }
                save_data = reflect::Value {}
            }
        }
    }
    if save_data.is_valid() and save_data.can_addr() {
        let pv = save_data.addr()
        if pv.can_interface() {
            {
                let (text_unmarshaler, ok) = reflect::type_assert<encoding::TextUnmarshaler>(pv)
                if ok {
                    {
                        let err = text_unmarshaler.unmarshal_text(data)
                        if err != nil {
                            return err
                        }
                    }
                    save_data = reflect::Value {}
                }
            }
        }
    }
    {
        let err = copy_value(save_data, data)
        if err != nil {
            return err
        }
    }
    {
        let t = save_comment
        when t.kind() is {
            reflect::STRING => {
                t.set_string(comment as string)
            }
            reflect::SLICE => {
                t.set(reflect::value_of(comment))
            }
        }
    }
    {
        let t = save_xml
        when t.kind() is {
            reflect::STRING => {
                t.set_string(save_xml_data as string)
            }
            reflect::SLICE => {
                if t.type().elem().kind() == reflect::UINT8 {
                    t.set(reflect::value_of(save_xml_data))
                }
            }
        }
    }
    return nil
}

function copy_value(mutable dst: reflect::Value, mutable src: [byte]) -> Error {
    let dst0 = dst
    if dst.kind() == reflect::POINTER {
        if dst.is_nil() {
            dst.set(reflect::new(dst.type().elem()))
        }
        dst = dst.elem()
    }
    when dst.kind() is {
        reflect::INVALID => {
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            if src.length() == 0 {
                dst.set_int(0)
                return nil
            }
            let (itmp, err) = strconv::parse_int(strings::trim_space(src as string), 10, dst.type().bits())
            if err != nil {
                return err
            }
            dst.set_int(itmp)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            if src.length() == 0 {
                dst.set_uint(0)
                return nil
            }
            let (utmp, err) = strconv::parse_uint(strings::trim_space(src as string), 10, dst.type().bits())
            if err != nil {
                return err
            }
            dst.set_uint(utmp)
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            if src.length() == 0 {
                dst.set_float(0)
                return nil
            }
            let (ftmp, err) = strconv::parse_float(strings::trim_space(src as string), dst.type().bits())
            if err != nil {
                return err
            }
            dst.set_float(ftmp)
        }
        reflect::BOOL => {
            if src.length() == 0 {
                dst.set_bool(false)
                return nil
            }
            let (value, err) = strconv::parse_bool(strings::trim_space(src as string))
            if err != nil {
                return err
            }
            dst.set_bool(value)
        }
        reflect::STRING => {
            dst.set_string(src as string)
        }
        reflect::SLICE => {
            if src.length() == 0 {
                src = ([byte])::with_length(0)
            }
            dst.set_bytes(src)
        }
        _ => {
            return errors::new("cannot unmarshal into " + dst0.type().string())
        }
    }
    return nil
}

// Decoder.unmarshal_path walks down an XML structure looking for wanted
// paths, and calls unmarshal on them.
// The consumed result tells whether XML elements have been consumed
// from the Decoder until start's matching end element, or if it's
// still untouched because start is uninteresting for sv's fields.
function (mutable d: &Decoder).unmarshal_path(mutable tinfo: &TypeInfo, sv: reflect::Value, mutable parents: [string], start: &StartElement) -> (boolean, Error) {
    let mutable err: Error = nil
    let mutable recurse = false
    label 'loop:
    for i in 0..<tinfo.fields.length() {
        let mutable finfo = &tinfo.fields[i]
        if finfo.flags & F_ELEMENT == 0 or finfo.parents.length() < parents.length() or (finfo.xmlns != "" and finfo.xmlns != start.name.space) {
            continue
        }
        for j in 0..<parents.length() {
            if parents[j] != finfo.parents[j] {
                continue 'loop
            }
        }
        if finfo.parents.length() == parents.length() and finfo.name == start.name.local {
            return (true, d.unmarshal(finfo.value(sv, INIT_NIL_POINTERS), start))
        }
        if finfo.parents.length() > parents.length() and finfo.parents[parents.length()] == start.name.local {
            recurse = true
            parents = finfo.parents[..<parents.length() + 1]
            break
        }
    }
    if not recurse {
        return (false, nil)
    }
    loop {
        let mutable tok: Token = nil
        (tok, err) = d.token()
        if err != nil {
            return (true, err)
        }
        when tok is {
            StartElement as t => {
                let (consumed2, err) = d.unmarshal_path(tinfo, sv, parents, &t)
                if err != nil {
                    return (true, err)
                }
                if not consumed2 {
                    {
                        let err = d.skip()
                        if err != nil {
                            return (true, err)
                        }
                    }
                }
            }
            EndElement => {
                return (true, nil)
            }
        }
    }
}

// Decoder.skip reads tokens until it has consumed the end element
// matching the most recent start element already consumed,
// skipping nested structures.
// It returns nil if it finds an end element matching the start
// element; otherwise it returns an error describing the problem.
export function (mutable d: &Decoder).skip() -> Error {
    let mutable depth: int64 = 0
    loop {
        let (tok, err) = d.token()
        if err != nil {
            return err
        }
        when tok is {
            StartElement => {
                depth += 1
            }
            EndElement => {
                if depth == 0 {
                    return nil
                }
                depth -= 1
            }
        }
    }
}
