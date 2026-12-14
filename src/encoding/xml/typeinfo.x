// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/xml/typeinfo.go
module xml

import fmt
import reflect
import strings
import sync

// TypeInfo holds details for the xml representation of a type.
struct TypeInfo {
    xmlname: &FieldInfo,
    fields: [FieldInfo],
}

// FieldInfo holds details for the xml representation of a single field.
struct FieldInfo {
    idx: [integer],
    name: string,
    xmlns: string,
    flags: FieldFlags,
    parents: [string],
}

type FieldFlags = integer

const F_ELEMENT: FieldFlags = 1

const F_ATTR: FieldFlags = 2

const F_CDATA: FieldFlags = 4

const F_CHAR_DATA: FieldFlags = 8

const F_INNER_XML: FieldFlags = 16

const F_COMMENT: FieldFlags = 32

const F_ANY: FieldFlags = 64

const F_OMIT_EMPTY: FieldFlags = 128

const F_MODE = F_ELEMENT | F_ATTR | F_CDATA | F_CHAR_DATA | F_INNER_XML | F_COMMENT | F_ANY

const XML_NAME = "XMLName"

let mutable tinfo_map = sync::Map {}

let name_type = reflect::type_for<Name>()

// get_type_info returns the typeInfo structure with details necessary
// for marshaling and unmarshaling typ.
function get_type_info(typ: reflect::Type) -> (&TypeInfo, Error) {
    {
        let (ti, ok) = tinfo_map.load(typ)
        if ok {
            return (assert_as<&TypeInfo>(ti), nil)
        }
    }
    let mutable tinfo = &TypeInfo {}
    if typ.kind() == reflect::STRUCT and typ != name_type {
        let n = typ.num_field()
        {
            let mutable i = 0
            while i < n {
                let mutable f = typ.field(i)
                if (not f.is_exported() and not f.anonymous) or f.tag.get("xml") == "-" {
                    i += 1
                    continue
                }
                if f.anonymous {
                    let mutable t = f.type
                    if t.kind() == reflect::POINTER {
                        t = t.elem()
                    }
                    if t.kind() == reflect::STRUCT {
                        let (inner, err) = get_type_info(t)
                        if err != nil {
                            return (nil, err)
                        }
                        if tinfo.xmlname == nil {
                            tinfo.xmlname = inner.xmlname
                        }
                        for finfo in inner.fields {
                            finfo.idx = [i].extend(finfo.idx)
                            {
                                let err = add_field_info(typ, tinfo, &finfo)
                                if err != nil {
                                    return (nil, err)
                                }
                            }
                        }
                        i += 1
                        continue
                    }
                }
                let (finfo, err) = struct_field_info(typ, &f)
                if err != nil {
                    return (nil, err)
                }
                if f.name == XML_NAME {
                    tinfo.xmlname = finfo
                    i += 1
                    continue
                }
                {
                    let err = add_field_info(typ, tinfo, finfo)
                    if err != nil {
                        return (nil, err)
                    }
                }
                i += 1
            }
        }
    }
    let (ti, _) = tinfo_map.load_or_store(typ, tinfo)
    return (assert_as<&TypeInfo>(ti), nil)
}

// struct_field_info builds and returns a fieldInfo for f.
function struct_field_info(typ: reflect::Type, f: &reflect::StructField) -> (&FieldInfo, Error) {
    let mutable finfo = &FieldInfo { idx: f.index }
    let mutable tag = f.tag.get("xml")
    {
        let (ns, t, ok) = strings::cut(tag, " ")
        if ok {
            (finfo.xmlns, tag) = (ns, t)
        }
    }
    let tokens = strings::split(tag, ",")
    if tokens.length() == 1 {
        finfo.flags = F_ELEMENT
    } else {
        tag = tokens[0]
        for flag in tokens[1..] {
            when flag is {
                "attr" => {
                    finfo.flags |= F_ATTR
                }
                "cdata" => {
                    finfo.flags |= F_CDATA
                }
                "chardata" => {
                    finfo.flags |= F_CHAR_DATA
                }
                "innerxml" => {
                    finfo.flags |= F_INNER_XML
                }
                "comment" => {
                    finfo.flags |= F_COMMENT
                }
                "any" => {
                    finfo.flags |= F_ANY
                }
                "omitempty" => {
                    finfo.flags |= F_OMIT_EMPTY
                }
            }
        }
        let mutable valid = true
        {
            let mode = finfo.flags & F_MODE
            when mode is {
                0 => {
                    finfo.flags |= F_ELEMENT
                }
                F_ATTR | F_CDATA | F_CHAR_DATA | F_INNER_XML | F_COMMENT | F_ANY | F_ANY | F_ATTR => {
                    if f.name == XML_NAME or (tag != "" and mode != F_ATTR) {
                        valid = false
                    }
                }
                _ => {
                    valid = false
                }
            }
        }
        if finfo.flags & F_MODE == F_ANY {
            finfo.flags |= F_ELEMENT
        }
        if finfo.flags & F_OMIT_EMPTY != 0 and finfo.flags & (F_ELEMENT | F_ATTR) == 0 {
            valid = false
        }
        if not valid {
            return (nil, fmt::errorf("xml: invalid tag in field %s of type %s: %q", f.name, typ, f.tag.get("xml")))
        }
    }
    if finfo.xmlns != "" and tag == "" {
        return (nil, fmt::errorf("xml: namespace without name in field %s of type %s: %q", f.name, typ, f.tag.get("xml")))
    }
    if f.name == XML_NAME {
        finfo.name = tag
        return (finfo, nil)
    }
    if tag == "" {
        {
            let xmlname = lookup_xml_name(f.type)
            if xmlname != nil {
                (finfo.xmlns, finfo.name) = (xmlname.xmlns, xmlname.name)
            } else {
                finfo.name = f.name
            }
        }
        return (finfo, nil)
    }
    let mutable parents = strings::split(tag, ">")
    if parents[0] == "" {
        parents[0] = f.name
    }
    if parents[parents.length() - 1] == "" {
        return (nil, fmt::errorf("xml: trailing '>' in field %s of type %s", f.name, typ))
    }
    finfo.name = parents[parents.length() - 1]
    if parents.length() > 1 {
        if finfo.flags & F_ELEMENT == 0 {
            return (nil, fmt::errorf("xml: %s chain not valid with %s flag", tag, strings::join(tokens[1..], ",")))
        }
        finfo.parents = parents[..<parents.length() - 1]
    }
    if finfo.flags & F_ELEMENT != 0 {
        let ftyp = f.type
        let xmlname = lookup_xml_name(ftyp)
        if xmlname != nil and xmlname.name != finfo.name {
            return (nil, fmt::errorf("xml: name %q in tag of %s.%s conflicts with name %q in %s.XMLName", finfo.name, typ, f.name, xmlname.name, ftyp))
        }
    }
    return (finfo, nil)
}

// lookup_xml_name returns the fieldInfo for typ's XMLName field
// in case it exists and has a valid xml field tag, otherwise
// it returns nil.
function lookup_xml_name(mutable typ: reflect::Type) -> &FieldInfo {
    while typ.kind() == reflect::POINTER {
        typ = typ.elem()
    }
    if typ.kind() != reflect::STRUCT {
        return nil
    }
    {
        let mutable i = 0
        let n = typ.num_field()
        while i < n {
            let mutable f = typ.field(i)
            if f.name != XML_NAME {
                i += 1
                continue
            }
            let (finfo, err) = struct_field_info(typ, &f)
            if err == nil and finfo.name != "" {
                return finfo
            }
            break
            i += 1
        }
    }
    return nil
}

// add_field_info adds finfo to tinfo.fields if there are no
// conflicts, or if conflicts arise from previous fields that were
// obtained from deeper embedded structures than finfo. In the latter
// case, the conflicting entries are dropped.
// A conflict occurs when the path (parent + name) to a field is
// itself a prefix of another path, or when two paths match exactly.
// It is okay for field paths to share a common, shorter prefix.
function add_field_info(typ: reflect::Type, mutable tinfo: &TypeInfo, newf: &FieldInfo) -> Error {
    let mutable conflicts: [integer] = nil
    label 'loop:
    for i in 0..<tinfo.fields.length() {
        let oldf = &tinfo.fields[i]
        if oldf.flags & F_MODE != newf.flags & F_MODE {
            continue
        }
        if oldf.xmlns != "" and newf.xmlns != "" and oldf.xmlns != newf.xmlns {
            continue
        }
        let minl = min(newf.parents.length(), oldf.parents.length())
        {
            let mutable p = 0
            while p < minl {
                if oldf.parents[p] != newf.parents[p] {
                    continue 'loop
                }
                p += 1
            }
        }
        if oldf.parents.length() > newf.parents.length() {
            if oldf.parents[newf.parents.length()] == newf.name {
                conflicts = conflicts.appending(i)
            }
        } else if oldf.parents.length() < newf.parents.length() {
            if newf.parents[oldf.parents.length()] == oldf.name {
                conflicts = conflicts.appending(i)
            }
        } else {
            if newf.name == oldf.name and newf.xmlns == oldf.xmlns {
                conflicts = conflicts.appending(i)
            }
        }
    }
    if conflicts == nil {
        tinfo.fields = tinfo.fields.appending(*newf)
        return nil
    }
    for i in conflicts {
        if tinfo.fields[i].idx.length() < newf.idx.length() {
            return nil
        }
    }
    for i in conflicts {
        let oldf = &tinfo.fields[i]
        if oldf.idx.length() == newf.idx.length() {
            let f1 = typ.field_by_index(oldf.idx)
            let f2 = typ.field_by_index(newf.idx)
            return &TagPathError { struct: typ, field1: f1.name, tag1: f1.tag.get("xml"), field2: f2.name, tag2: f2.tag.get("xml") }
        }
    }
    {
        let mutable c = conflicts.length() - 1
        while c >= 0 {
            let i = conflicts[c]
            tinfo.fields[i..].copy_from(tinfo.fields[i + 1..])
            tinfo.fields = tinfo.fields[..<tinfo.fields.length() - 1]
            c -= 1
        }
    }
    tinfo.fields = tinfo.fields.appending(*newf)
    return nil
}

// A TagPathError represents an error in the unmarshaling process
// caused by the use of field tags with conflicting paths.
export struct TagPathError {
    export struct: reflect::Type,
    export field1: string,
    export tag1: string,
    export field2: string,
    export tag2: string,
}

export function (e: &TagPathError).error() -> string {
    return fmt::sprintf("%s field %q with tag %q conflicts with field %q with tag %q", e.struct, e.field1, e.tag1, e.field2, e.tag2)
}

const INIT_NIL_POINTERS = true

const DONT_INIT_NIL_POINTERS = false

// FieldInfo.value returns v's field value corresponding to finfo.
// It's equivalent to v.FieldByIndex(finfo.idx), but when passed
// initNilPointers, it initializes and dereferences pointers as necessary.
// When passed dontInitNilPointers and a nil pointer is reached, the function
// returns a zero reflect.Value.
function (finfo: &FieldInfo).value(mutable v: reflect::Value, should_init_nil_pointers: boolean) -> reflect::Value {
    for (i, x) in finfo.idx {
        if i > 0 {
            let t = v.type()
            if t.kind() == reflect::POINTER and t.elem().kind() == reflect::STRUCT {
                if v.is_nil() {
                    if not should_init_nil_pointers {
                        return reflect::Value {}
                    }
                    v.set(reflect::new(v.type().elem()))
                }
                v = v.elem()
            }
        }
        v = v.field(x)
    }
    return v
}
