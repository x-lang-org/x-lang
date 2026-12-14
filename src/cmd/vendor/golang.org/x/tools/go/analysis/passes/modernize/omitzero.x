// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/omitzero.go
module modernize

import go.ast
import go.types
import reflect
import strconv
import strings
import sync
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/versions"

export let omit_zero_analyzer = &analysis::Analyzer {
    name: "omitzero",
    doc: analyzerutil::must_extract_doc(doc, "omitzero"),
    requires: [inspect::analyzer],
    run: omitzero,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#omitzero",
}

// The omitzero pass searches for instances of "omitempty" in a json field tag on a
// struct. Since "omitfilesUsingGoVersions not have any effect when applied to a struct field,
// it suggests either deleting "omitempty" or replacing it with "omitzero", which
// correctly excludes structs from a json encoding.
function omitzero(mutable pass: &analysis::Pass) -> (any, Error) {
    let uses_kubebuilder = sync::once_value<boolean>(function() -> boolean {
        for file in pass.files {
            for comment in file.comments {
                if strings::contains(comment.text(), "+kubebuilder:") {
                    return true
                }
            }
        }
        return false
    })
    let check_field = function(mutable field: &ast::Field) {
        let typ = pass.types_info.type_of(field.type)
        let (_, ok) = try_as<&types::Struct>(typ.underlying())
        if not ok {
            return
        }
        let tag = field.tag
        if tag == nil {
            return
        }
        let (tagconv, _) = strconv::unquote(tag.value)
        let match = omitempty_regex.find_string_submatch_index(tagconv)
        if match == nil {
            return
        }
        let (omit_empty, mutable err) = astutil::range_in_string_literal(field.tag, match[2], match[3])
        if err != nil {
            return
        }
        let mutable remove: analysis::Range = omit_empty
        let json_tag = (tagconv as reflect::StructTag).get("json")
        if json_tag == ",omitempty" {
            if match[1] - match[0] == tagconv.length() {
                remove = field.tag
            } else {
                (remove, err) = astutil::range_in_string_literal(field.tag, match[0], match[1])
                if err != nil {
                    return
                }
            }
        }
        if uses_kubebuilder() {
            return
        }
        pass.report(analysis::Diagnostic {
            pos: field.tag.pos(),
            end: field.tag.end(),
            message: "Omitempty has no effect on nested struct fields",
            suggested_fixes: [analysis::SuggestedFix { message: "Remove redundant omitempty tag", text_edits: [analysis::TextEdit { pos: remove.pos(), end: remove.end() }] }, analysis::SuggestedFix { message: "Replace omitempty with omitzero (behavior change)", text_edits: [analysis::TextEdit { pos: omit_empty.pos(), end: omit_empty.end(), new_text: ",omitzero" as [byte] }] }],
        })
    }
    for cur_file in files_using_go_version(pass, versions::GO1_24) {
        for cur_struct in cur_file.preorder(nil as &ast::StructType) {
            for cur_field in (assert_as<&ast::StructType>(cur_struct.node())).fields.list {
                check_field(cur_field)
            }
        }
    }
    return (nil, nil)
}
