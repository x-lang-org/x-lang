// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.1 — src/encoding/json/v2/fields.x
module json

import cmp
import errors
import fmt
import io
import reflect
import slices
import strconv
import strings
import unicode
import unicode.utf8
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonwire

interface IsZeroer {
    function is_zero() -> boolean
}

let is_zeroer_type = reflect::type_for<IsZeroer>()

struct StructFields {
    flattened: [StructField],
    by_actual_name: {string: &StructField},
    by_folded_name: {string: [&StructField]},
    embedded_fallback: &StructField,
    err_unsupported_format: &SemanticError,
}

// StructFields.reindex recomputes index to avoid bounds check during runtime.
// During the construction of each `StructField` in `make_struct_fields`,
// the index field is 0-indexed. However, before it returns,
// the 0th field is stored in index0 and index stores the remainder.
function (mutable sf: &StructFields).reindex() {
    let reindex = function(mutable f: &StructField) {
        f.index0 = f.index[0]
        f.index = f.index[1..]
        if f.index.length() == 0 {
            f.index = nil
        }
    }
    for i in 0..<sf.flattened.length() {
        reindex(&sf.flattened[i])
    }
    if sf.embedded_fallback != nil {
        reindex(sf.embedded_fallback)
    }
}

// StructFields.lookup_by_folded_name looks up name by a case-insensitive match
// that also ignores the presence of dashes and underscores.
function (fs: &StructFields).lookup_by_folded_name(name: [byte]) -> [&StructField] {
    return fs.by_folded_name[fold_name(name) as string]
}

struct StructField {
    id: integer,
    index0: integer,
    index: [integer],
    typ: reflect::Type,
    fncs: &Arshaler,
    is_zero: (AddressableValue) -> boolean,
    is_empty: (AddressableValue) -> boolean,
    field_options: FieldOptions,
}

let err_no_exported_fields = errors::new("Go struct has no exported fields")

function make_struct_fields(root: reflect::Type) -> (StructFields, &SemanticError) {
    let mutable fs = StructFields {}
    let mutable serr: &SemanticError = nil
    let or_errorf = function(serr: &SemanticError, t: reflect::Type, f: string, a: [any]...) -> &SemanticError {
        return cmp::or_else(serr, &SemanticError { go_type: t, err: fmt::errorf(f, a...) })
    }
    let mutable queue_index: integer = 0
    struct QueueEntry {
        typ: reflect::Type,
        index: [integer],
        visit_children: boolean,
    }
    let mutable queue: [QueueEntry] = [QueueEntry { typ: root, index: nil, visit_children: true }]
    let mutable seen: {reflect::Type: boolean} = { root: true }
    let mutable all_fields: [StructField] = nil
    let mutable embedded_fallbacks: [StructField] = nil
    while queue_index < queue.length() {
        let qe = queue[queue_index]
        queue_index += 1
        let t = qe.typ
        let mutable embedded_fallback_index = -1
        let mutable names_index = ({string: integer})::new()
        let mutable has_any_json_tag: boolean = false
        let mutable has_any_json_field: boolean = false
        for i in 0..<t.num_field() {
            let sf = t.field(i)
            let (_, has_tag) = sf.tag.lookup("json")
            has_any_json_tag = has_any_json_tag or has_tag
            let (options, ignored, err) = parse_field_options(sf)
            if err != nil {
                serr = cmp::or_else(serr, &SemanticError { go_type: t, err: err })
            }
            if ignored {
                continue
            }
            has_any_json_field = true
            let mutable f = StructField { index: ([integer])::with_capacity(qe.index.length() + 1).extend(qe.index).appending(i), typ: sf.type, field_options: options }
            if sf.anonymous and not f.field_options.has_name {
                if indirect_type(f.typ).kind() != reflect::STRUCT {
                    serr = or_errorf(serr, t, "embedded Go struct field %s of non-struct type must be explicitly given a JSON name", sf.name)
                } else {
                    f.field_options.embed = true
                }
            }
            let mutable handle_embed: () -> unit = nil
            let mutable handle_field: () -> unit = nil
            handle_embed = function() {
                if f.field_options != (FieldOptions { name: f.field_options.name, quoted_name: f.field_options.quoted_name, embed: true }) {
                    serr = or_errorf(serr, t, "Go struct field %s cannot have any options other than `embed` specified", sf.name)
                    if f.field_options.has_name {
                        handle_field()
                        return
                    }
                    f.field_options = FieldOptions { name: f.field_options.name, quoted_name: f.field_options.quoted_name, embed: f.field_options.embed }
                }
                let tf = indirect_type(f.typ)
                if implements_any(tf, all_method_types...) and tf != jsontext_value_type {
                    serr = or_errorf(serr, t, "embedded Go struct field %s of type %s must not implement marshal or unmarshal methods", sf.name, tf)
                }
                if tf.kind() == reflect::STRUCT {
                    if qe.visit_children {
                        queue = queue.appending(QueueEntry { typ: tf, index: f.index, visit_children: not seen[tf] })
                    }
                    seen[tf] = true
                    return
                } else if not sf.is_exported() {
                    serr = or_errorf(serr, t, "embedded Go struct field %s is not exported", sf.name)
                    return
                }
                when {
                    tf == jsontext_value_type => {
                        f.fncs = nil
                    }
                    tf.kind() == reflect::MAP and tf.key().kind() == reflect::STRING => {
                        if implements_any(tf.key(), all_method_types...) {
                            serr = or_errorf(serr, t, "embedded map field %s of type %s must have a string key that does not implement marshal or unmarshal methods", sf.name, tf)
                            handle_field()
                            return
                        }
                        f.fncs = lookup_arshaler(tf.elem())
                    }
                    _ => {
                        serr = or_errorf(serr, t, "embedded Go struct field %s of type %s must be a Go struct, Go map of string key, or jsontext.Value", sf.name, tf)
                        handle_field()
                        return
                    }
                }
                if embedded_fallback_index >= 0 {
                    serr = or_errorf(serr, t, "embedded Go struct fields %s and %s cannot both be a Go map or jsontext.Value", t.field(embedded_fallback_index).name, sf.name)
                }
                embedded_fallback_index = i
                embedded_fallbacks = embedded_fallbacks.appending(f)
            }
            handle_field = function() {
                if not sf.is_exported() {
                    let tf = indirect_type(f.typ)
                    if not (sf.anonymous and tf.kind() == reflect::STRUCT) {
                        serr = or_errorf(serr, t, "Go struct field %s is not exported", sf.name)
                        return
                    }
                    if implements_any(tf, all_method_types...) or (f.field_options.omitzero and implements_any(tf, is_zeroer_type)) {
                        serr = or_errorf(serr, t, "Go struct field %s is not exported for method calls", sf.name)
                        return
                    }
                }
                when {
                    sf.type.kind() == reflect::INTERFACE and sf.type.implements(is_zeroer_type) => {
                        f.is_zero = function(va: AddressableValue) -> boolean {
                            return va.value.is_nil() or (va.value.elem().kind() == reflect::POINTER and va.value.elem().is_nil()) or (assert_as<IsZeroer>(va.value.interface())).is_zero()
                        }
                    }
                    sf.type.kind() == reflect::POINTER and sf.type.implements(is_zeroer_type) => {
                        f.is_zero = function(va: AddressableValue) -> boolean {
                            return va.value.is_nil() or (assert_as<IsZeroer>(va.value.interface())).is_zero()
                        }
                    }
                    sf.type.implements(is_zeroer_type) => {
                        f.is_zero = function(va: AddressableValue) -> boolean {
                            return (assert_as<IsZeroer>(va.value.interface())).is_zero()
                        }
                    }
                    reflect::pointer_to(sf.type).implements(is_zeroer_type) => {
                        f.is_zero = function(va: AddressableValue) -> boolean {
                            return (assert_as<IsZeroer>(va.value.addr().interface())).is_zero()
                        }
                    }
                }
                when sf.type.kind() is {
                    reflect::STRING | reflect::MAP | reflect::ARRAY | reflect::SLICE => {
                        f.is_empty = function(va: AddressableValue) -> boolean {
                            return va.value.len() == 0
                        }
                    }
                    reflect::POINTER | reflect::INTERFACE => {
                        f.is_empty = function(va: AddressableValue) -> boolean {
                            return va.value.is_nil()
                        }
                    }
                }
                {
                    let (j, ok) = names_index[f.field_options.name]
                    if ok {
                        serr = or_errorf(serr, t, "Go struct fields %s and %s conflict over JSON object name %q", t.field(j).name, sf.name, f.field_options.name)
                    }
                }
                names_index[f.field_options.name] = i
                f.id = all_fields.length()
                f.fncs = lookup_arshaler(sf.type)
                all_fields = all_fields.appending(f)
                if f.field_options.format != "" and fs.err_unsupported_format == nil {
                    fs.err_unsupported_format = &SemanticError { go_type: t, err: fmt::errorf("Go struct field %s has unsupported `format` tag option", sf.name) }
                }
            }
            if f.field_options.embed {
                handle_embed()
            } else {
                handle_field()
            }
        }
        let is_empty_struct = t.num_field() == 0
        if not is_empty_struct and not has_any_json_tag and not has_any_json_field {
            serr = cmp::or_else(serr, &SemanticError { go_type: t, err: err_no_exported_fields })
        }
    }
    let mutable flattened = all_fields[..<0]
    slices::sort_stable_func(all_fields, function(x: StructField, y: StructField) -> integer {
        return cmp::or_else(strings::compare(x.field_options.name, y.field_options.name), cmp::compare(x.index.length(), y.index.length()), bools_compare(not x.field_options.has_name, not y.field_options.has_name))
    })
    while all_fields.length() > 0 {
        let mutable n = 1
        while n < all_fields.length() and all_fields[n - 1].field_options.name == all_fields[n].field_options.name {
            n += 1
        }
        if n == 1 or all_fields[0].index.length() != all_fields[1].index.length() or all_fields[0].field_options.has_name != all_fields[1].field_options.has_name {
            flattened = flattened.appending(all_fields[0])
        }
        all_fields = all_fields[n..]
    }
    slices::sort_func(flattened, function(x: StructField, y: StructField) -> integer {
        return cmp::compare(x.id, y.id)
    })
    for i in 0..<flattened.length() {
        flattened[i].id = i
    }
    slices::sort_func(flattened, function(x: StructField, y: StructField) -> integer {
        return slices::compare(x.index, y.index)
    })
    fs = StructFields {
        flattened: flattened,
        by_actual_name: ({string: &StructField})::with_capacity(flattened.length()),
        by_folded_name: ({string: [&StructField]})::with_capacity(flattened.length()),
        err_unsupported_format: fs.err_unsupported_format,
    }
    for (i, f) in fs.flattened {
        let folded_name = fold_name(f.field_options.name as [byte]) as string
        fs.by_actual_name[f.field_options.name] = &fs.flattened[i]
        fs.by_folded_name[folded_name] = fs.by_folded_name[folded_name].appending(&fs.flattened[i])
    }
    for (folded_name, fields) in fs.by_folded_name {
        if fields.length() > 1 {
            slices::sort_func(fields, function(x: &StructField, y: &StructField) -> integer {
                return cmp::compare(x.id, y.id)
            })
            fs.by_folded_name[folded_name] = fields
        }
    }
    {
        let n = embedded_fallbacks.length()
        if n == 1 or (n > 1 and embedded_fallbacks[0].index.length() != embedded_fallbacks[1].index.length()) {
            fs.embedded_fallback = &embedded_fallbacks[0]
        }
    }
    fs.reindex()
    return (fs, serr)
}

// indirect_type unwraps one level of pointer indirection
// similar to how Go only allows embedding either T or *T,
// but not **T or P (which is a named pointer).
function indirect_type(mutable t: reflect::Type) -> reflect::Type {
    if t.kind() == reflect::POINTER and t.name() == "" {
        t = t.elem()
    }
    return t
}

// StructField.match_folded_name matches a case-insensitive name depending on the options.
// It assumes that foldName(f.name) == foldName(name).
// Case-insensitive matching is used if the `case:ignore` tag option is specified
// or the MatchCaseInsensitiveNames call option is specified
// (and the `case:strict` tag option is not specified).
// Functionally, the `case:ignore` and `case:strict` tag options take precedence.
// The v1 definition of case-insensitivity operated under strings.EqualFold
// and would strictly compare dashes and underscores,
// while the v2 definition would ignore the presence of dashes and underscores.
// Thus, if the MatchCaseSensitiveDelimiter call option is specified,
// the match is further restricted to using strings.EqualFold.
function (f: &StructField).match_folded_name(name: [byte], flags: &jsonflags::Flags) -> boolean {
    if f.field_options.casing == CASE_IGNORE or (flags.get(jsonflags::MATCH_CASE_INSENSITIVE_NAMES) and f.field_options.casing != CASE_STRICT) {
        if not flags.get(jsonflags::MATCH_CASE_SENSITIVE_DELIMITER) or strings::equal_fold(name as string, f.field_options.name) {
            return true
        }
    }
    return false
}

const CASE_IGNORE = 1

const CASE_STRICT = 2

struct FieldOptions {
    name: string,
    quoted_name: string,
    has_name: boolean,
    name_need_escape: boolean,
    casing: int8,
    embed: boolean,
    omitzero: boolean,
    omitempty: boolean,
    string: boolean,
    format: string,
}

// parse_field_options parses the `json` tag in a Go struct field as
// a structured set of options configuring parameters such as
// the JSON member name and other features.
function parse_field_options(sf: reflect::StructField) -> (FieldOptions, boolean, Error) {
    let mutable out = FieldOptions {}
    let mutable err: Error = nil
    let (mutable tag, has_tag) = sf.tag.lookup("json")
    if tag == "-" {
        return (FieldOptions {}, true, nil)
    }
    if not sf.is_exported() and not sf.anonymous {
        if has_tag {
            err = cmp::or_else(err, fmt::errorf("unexported Go struct field %s cannot have non-ignored `json:%q` tag", sf.name, tag))
        }
        return (FieldOptions {}, true, err)
    }
    out.name = sf.name
    if tag.length() > 0 and not strings::has_prefix(tag, ",") {
        let mutable n = tag.length() - strings::trim_left_func(tag, function(r: character) -> boolean {
            return not strings::contains_rune(",\\'\"`", r)
        }).length()
        let mutable name = tag[..<n]
        let mutable err2: Error = nil
        if not strings::has_prefix(tag[n..], ",") and name.length() != tag.length() {
            (name, n, err2) = consume_tag_option(tag, false)
            if err2 != nil {
                err = cmp::or_else(err, fmt::errorf("Go struct field %s has malformed `json` tag: %v", sf.name, err2))
            }
        }
        if not utf8::valid_string(name) {
            err = cmp::or_else(err, fmt::errorf("Go struct field %s has JSON object name %q with invalid UTF-8", sf.name, name))
            name = name as [character] as string
        }
        if err2 == nil {
            out.has_name = true
            out.name = name
        }
        tag = tag[n..]
    }
    let (b, _) = jsonwire::append_quote(nil, out.name as [byte], &jsonflags::Flags {})
    out.quoted_name = b as string
    out.name_need_escape = jsonwire::need_escape(out.name as [byte])
    let mutable was_format: boolean = false
    let mutable seen_opts = ({string: boolean})::new()
    while tag.length() > 0 {
        if tag[0] != ',' {
            err = cmp::or_else(err, fmt::errorf("Go struct field %s has malformed `json` tag: invalid character %q before next option (expecting ',')", sf.name, tag[0]))
        } else {
            tag = tag[",".length()..]
            if tag.length() == 0 {
                err = cmp::or_else(err, fmt::errorf("Go struct field %s has malformed `json` tag: invalid trailing ',' character", sf.name))
                break
            }
        }
        let (opt, n, err2) = consume_tag_option(tag, false)
        if err2 != nil {
            err = cmp::or_else(err, fmt::errorf("Go struct field %s has malformed `json` tag: %v", sf.name, err2))
        }
        let raw_opt = tag[..<n]
        tag = tag[n..]
        when {
            was_format => {
                err = cmp::or_else(err, fmt::errorf("Go struct field %s has `format` tag option that was not specified last", sf.name))
            }
            strings::has_prefix(raw_opt, "'") and strings::trim_func(opt, is_letter_or_digit) == "" => {
                err = cmp::or_else(err, fmt::errorf("Go struct field %s has unnecessarily quoted appearance of `%s` tag option; specify `%s` instead", sf.name, raw_opt, opt))
            }
        }
        when opt is {
            "case" => {
                if not strings::has_prefix(tag, ":") {
                    err = cmp::or_else(err, fmt::errorf("Go struct field %s is missing value for `case` tag option; specify `case:ignore` or `case:strict` instead", sf.name))
                    break
                }
                tag = tag[":".length()..]
                let (opt, n, err2) = consume_tag_option(tag, false)
                if err2 != nil {
                    err = cmp::or_else(err, fmt::errorf("Go struct field %s has malformed value for `case` tag option: %v", sf.name, err2))
                    break
                }
                let raw_opt = tag[..<n]
                tag = tag[n..]
                if strings::has_prefix(raw_opt, "'") {
                    err = cmp::or_else(err, fmt::errorf("Go struct field %s has unnecessarily quoted appearance of `case:%s` tag option; specify `case:%s` instead", sf.name, raw_opt, opt))
                }
                when opt is {
                    "ignore" => {
                        out.casing |= CASE_IGNORE
                    }
                    "strict" => {
                        out.casing |= CASE_STRICT
                    }
                    _ => {
                        err = cmp::or_else(err, fmt::errorf("Go struct field %s has unknown `case:%s` tag value", sf.name, raw_opt))
                    }
                }
            }
            "embed" => {
                out.embed = true
            }
            "omitzero" => {
                out.omitzero = true
            }
            "omitempty" => {
                out.omitempty = true
            }
            "string" => {
                out.string = true
            }
            "format" => {
                if not strings::has_prefix(tag, ":") {
                    err = cmp::or_else(err, fmt::errorf("Go struct field %s is missing value for `format` tag option", sf.name))
                    break
                }
                tag = tag[":".length()..]
                let (opt, n, err2) = consume_tag_option(tag, true)
                if err2 != nil {
                    err = cmp::or_else(err, fmt::errorf("Go struct field %s has malformed value for `format` tag option: %v", sf.name, err2))
                    break
                } else if opt == "" {
                    err = cmp::or_else(err, fmt::errorf("Go struct field %s cannot have empty value for `format` tag option", sf.name))
                    break
                }
                tag = tag[n..]
                out.format = opt
                was_format = true
            }
            _ => {
                let norm_opt = strings::replace_all(strings::to_lower(opt), "_", "")
                when norm_opt is {
                    "case" | "embed" | "omitzero" | "omitempty" | "string" | "format" => {
                        err = cmp::or_else(err, fmt::errorf("Go struct field %s has invalid appearance of `%s` tag option; specify `%s` instead", sf.name, opt, norm_opt))
                    }
                }
            }
        }
        when {
            out.casing == (CASE_IGNORE | CASE_STRICT) => {
                err = cmp::or_else(err, fmt::errorf("Go struct field %s cannot have both `case:ignore` and `case:strict` tag options", sf.name))
            }
            seen_opts[opt] => {
                err = cmp::or_else(err, fmt::errorf("Go struct field %s has duplicate appearance of `%s` tag option", sf.name, raw_opt))
            }
        }
        seen_opts[opt] = true
    }
    return (out, false, err)
}

// consume_tag_option consumes the next option,
// which is either a Go identifier or a single-quoted string.
// If the next option is invalid, it returns all of in until the next comma,
// and reports an error.
function consume_tag_option(in: string, allow_quoted: boolean) -> (string, integer, Error) {
    let mutable i = strings::index_byte(in, ',')
    if i < 0 {
        i = in.length()
    }
    {
        let (r, _) = utf8::decode_rune_in_string(in)
        when {
            r == '_' or unicode::is_letter(r) => {
                let n = in.length() - strings::trim_left_func(in, is_letter_or_digit).length()
                return (in[..<n], n, nil)
            }
            r == '\'' => {
                if not allow_quoted {
                    return (in[..<i], i, fmt::errorf("invalid character %q at start of option (expecting Unicode letter)", r))
                }
                let mutable in_escape: boolean = false
                let mutable b: [byte] = ['"']
                let mutable n = "'".length()
                while in.length() > n {
                    let (r, rn) = utf8::decode_rune_in_string(in[n..])
                    when {
                        in_escape => {
                            if r == '\'' {
                                b = b[..<b.length() - 1]
                            }
                            in_escape = false
                        }
                        r == '\\' => {
                            in_escape = true
                        }
                        r == '"' => {
                            b = b.appending('\\')
                        }
                        r == '\'' => {
                            b = b.appending('"')
                            n += "'".length()
                            let (out, err) = strconv::unquote(b as string)
                            if err != nil {
                                return (in[..<i], i, fmt::errorf("invalid single-quoted string: %s", in[..<n]))
                            }
                            return (out, n, nil)
                        }
                    }
                    b = b.extend(in[n..][..<rn])
                    n += rn
                }
                if n > 10 {
                    n = 10
                }
                return (in[..<i], i, fmt::errorf("single-quoted string not terminated: %s...", in[..<n]))
            }
            in.length() == 0 => {
                return (in[..<i], i, io::err_unexpected_eof)
            }
            _ => {
                if not allow_quoted {
                    return (in[..<i], i, fmt::errorf("invalid character %q at start of option (expecting Unicode letter)", r))
                }
                return (in[..<i], i, fmt::errorf("invalid character %q at start of option (expecting Unicode letter or single quote)", r))
            }
        }
    }
}

function is_letter_or_digit(r: character) -> boolean {
    return r == '_' or unicode::is_letter(r) or unicode::is_number(r)
}

// bools_compare compares x and y, ordering false before true.
function bools_compare(x: boolean, y: boolean) -> integer {
    when {
        not x and y => {
            return -1
        }
        x and not y => {
            return +1
        }
        _ => {
            return 0
        }
    }
}
