// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package structtag defines an Analyzer that checks struct field tags
// are well formed.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/structtag/structtag.go
module structtag

import errors
import go.ast
import go.token
import go.types
import path.filepath
import reflect
import slices
import strconv
import strings
import fmt
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"

export const DOC = "check that struct field tags conform to reflect.StructTag.Get\n\nAlso report certain struct tags (json, xml) used with unexported fields."

export let analyzer = &analysis::Analyzer {
    name: "structtag",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/structtag",
    requires: [inspect::analyzer],
    run_despite_errors: true,
    run: run,
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::StructType]
    inspect.preorder(node_filter, function(n: ast::Node) {
        let (mutable styp, ok) = try_as<&types::Struct>(pass.types_info.types[assert_as<&ast::StructType>(n)].type)
        if not ok {
            return
        }
        let mutable seen: NamesSeen = nil
        {
            let mutable i = 0
            while i < styp.num_fields() {
                let field = styp.field(i)
                let tag = styp.tag(i)
                check_canonical_field_tag(pass, field, tag, &seen)
                i += 1
            }
        }
    })
    return (nil, nil)
}

// NamesSeen keeps track of encoding tags by their key, name, and nested level
// from the initial struct. The level is taken into account because equal
// encoding key names only conflict when at the same level; otherwise, the lower
// level shadows the higher level.
type NamesSeen = {UniqueName: token::Pos}

struct UniqueName {
    key: string,
    name: string,
    level: integer,
}

export function (mutable s: &NamesSeen).get(key: string, name: string, level: integer) -> (token::Pos, boolean) {
    if *s == nil {
        *s = ({UniqueName: token::Pos})::new()
    }
    let (pos, ok) = (*s)[UniqueName { key: key, name: name, level: level }]
    return (pos, ok)
}

export function (mutable s: &NamesSeen).set(key: string, name: string, level: integer, pos: token::Pos) {
    if *s == nil {
        *s = ({UniqueName: token::Pos})::new()
    }
    (*s)[UniqueName { key: key, name: name, level: level }] = pos
}

let check_tag_dups = ["json", "xml"]

let check_tag_spaces = { "json": true, "xml": true, "asn1": true }

// check_canonical_field_tag checks a single struct field tag.
function check_canonical_field_tag(mutable pass: &analysis::Pass, mutable field: &types::Var, tag: string, seen: &NamesSeen) {
    if strings::has_prefix(pass.pkg.path(), "encoding/") {
        return
    }
    for key in check_tag_dups {
        check_tag_duplicates(pass, tag, key, field, field, seen, 1)
    }
    {
        let err = validate_struct_tag(tag)
        if err != nil {
            pass.report(analysis::Diagnostic { pos: field.object.pos(), end: field.object.pos() + (field.object.name().length() as token::Pos), message: fmt::sprintf("struct field tag %#q not compatible with reflect.StructTag.Get: %s", tag, err) })
        }
    }
    if field.anonymous() {
        return
    }
    if field.object.exported() {
        return
    }
    for enc in ["json", "xml"] {
        when (tag as reflect::StructTag).get(enc) is {
            "" | "-" => {
            }
            _ => {
                pass.report(analysis::Diagnostic { pos: field.object.pos(), end: field.object.pos() + (field.object.name().length() as token::Pos), message: fmt::sprintf("struct field %s has %s tag but is not exported", field.object.name(), enc) })
                return
            }
        }
    }
}

// check_tag_duplicates checks a single struct field tag to see if any tags are
// duplicated. nearest is the field that's closest to the field being checked,
// while still being part of the top-level struct type.
function check_tag_duplicates(mutable pass: &analysis::Pass, tag: string, mutable key: string, mutable nearest: &types::Var, mutable field: &types::Var, mutable seen: &NamesSeen, level: integer) {
    let mutable val = (tag as reflect::StructTag).get(key)
    if val == "-" {
        return
    }
    if val == "" or val[0] == ',' {
        if not field.anonymous() {
            return
        }
        let (mutable typ, ok) = try_as<&types::Struct>(field.object.type().underlying())
        if not ok {
            return
        }
        {
            let mutable i = 0
            while i < typ.num_fields() {
                let mutable field = typ.field(i)
                if not field.object.exported() {
                    i += 1
                    continue
                }
                let tag = typ.tag(i)
                check_tag_duplicates(pass, tag, key, nearest, field, seen, level + 1)
                i += 1
            }
        }
        return
    }
    if key == "xml" and field.object.name() == "XMLName" {
        return
    }
    {
        let i = strings::index(val, ",")
        if i >= 0 {
            if key == "xml" {
                if slices::contains(strings::split(val[i..], ","), "attr") {
                    key += " attribute"
                }
            }
            val = val[..<i]
        }
    }
    {
        let (pos, ok) = seen.get(key, val, level)
        if ok {
            let mutable also_pos = pass.fset.position(pos)
            also_pos.column = 0
            let this_pos = pass.fset.position(field.object.pos())
            let (rel, err) = filepath::rel(filepath::dir(this_pos.filename), also_pos.filename)
            if err != nil {
            } else {
                also_pos.filename = rel
            }
            pass.report(analysis::Diagnostic { pos: nearest.object.pos(), end: nearest.object.pos() + (nearest.object.name().length() as token::Pos), message: fmt::sprintf("struct field %s repeats %s tag %q also at %s", field.object.name(), key, val, also_pos) })
        } else {
            seen.set(key, val, level, field.object.pos())
        }
    }
}

let err_tag_syntax = errors::new("bad syntax for struct tag pair")

let err_tag_key_syntax = errors::new("bad syntax for struct tag key")

let err_tag_value_syntax = errors::new("bad syntax for struct tag value")

let err_tag_value_space = errors::new("suspicious space in struct tag value")

let err_tag_space = errors::new("key:\"value\" pairs not separated by spaces")

// validate_struct_tag parses the struct tag and returns an error if it is not
// in the canonical format, which is a space-separated list of key:"value"
// settings. The value may contain spaces.
function validate_struct_tag(mutable tag: string) -> Error {
    let mutable n = 0
    while tag != "" {
        if n > 0 and tag != "" and tag[0] != ' ' {
            return err_tag_space
        }
        let mutable i = 0
        while i < tag.length() and tag[i] == ' ' {
            i += 1
        }
        tag = tag[i..]
        if tag == "" {
            break
        }
        i = 0
        while i < tag.length() and tag[i] > ' ' and tag[i] != ':' and tag[i] != '"' and tag[i] != 0x7f {
            i += 1
        }
        if i == 0 {
            return err_tag_key_syntax
        }
        if i + 1 >= tag.length() or tag[i] != ':' {
            return err_tag_syntax
        }
        if tag[i + 1] != '"' {
            return err_tag_value_syntax
        }
        let key = tag[..<i]
        tag = tag[i + 1..]
        i = 1
        while i < tag.length() and tag[i] != '"' {
            if tag[i] == '\\' {
                i += 1
            }
            i += 1
        }
        if i >= tag.length() {
            return err_tag_value_syntax
        }
        let qvalue = tag[..<i + 1]
        tag = tag[i + 1..]
        let (mutable value, err) = strconv::unquote(qvalue)
        if err != nil {
            return err_tag_value_syntax
        }
        if not check_tag_spaces[key] {
            n += 1
            continue
        }
        when key is {
            "xml" => {
                if strings::trim(value, " ") != value {
                    return err_tag_value_space
                }
                if strings::count(value, " ") > 1 {
                    return err_tag_value_space
                }
                let comma = strings::index_rune(value, ',')
                if comma < 0 {
                    n += 1
                    continue
                }
                if comma > 0 and value[comma - 1] == ' ' {
                    return err_tag_value_space
                }
                value = value[comma + 1..]
            }
            "json" => {
                let comma = strings::index_rune(value, ',')
                if comma < 0 {
                    n += 1
                    continue
                }
                value = value[comma + 1..]
            }
        }
        if strings::index_byte(value, ' ') >= 0 {
            return err_tag_value_space
        }
        n += 1
    }
    return nil
}
