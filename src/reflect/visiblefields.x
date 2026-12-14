// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/visiblefields.go
module reflect

import unsafe as _

//go:linkname visible_fields reflect.VisibleFields
// visible_fields returns all the visible fields in t, which must be a
// struct type. A field is defined as visible if it's accessible
// directly with a FieldByName call. The returned fields include fields
// inside anonymous struct members and unexported fields. They follow
// the same order found in the struct, with anonymous fields followed
// immediately by their promoted fields.
// For each element e of the returned slice, the corresponding field
// can be retrieved from a value v of type t by calling v.FieldByIndex(e.Index).
export function visible_fields(t: Type) -> [StructField] {
    if t == nil {
        panic("reflect: VisibleFields(nil)")
    }
    if t.kind() != STRUCT {
        panic("reflect.VisibleFields of non-struct type")
    }
    let mutable w = &VisibleFieldsWalker {
        by_name: ({string: integer})::new(),
        visiting: ({Type: boolean})::new(),
        fields: ([StructField])::with_capacity(t.num_field()),
        index: ([integer])::with_capacity(2),
    }
    w.walk(t)
    let mutable j = 0
    for i in 0..<w.fields.length() {
        let f = &w.fields[i]
        if f.name == "" {
            continue
        }
        if i != j {
            w.fields[j] = *f
        }
        j += 1
    }
    return w.fields[..<j]
}

struct VisibleFieldsWalker {
    by_name: {string: integer},
    visiting: {Type: boolean},
    fields: [StructField],
    index: [integer],
}

// VisibleFieldsWalker.walk walks all the fields in the struct type t, visiting
// fields in index preorder and appending them to w.fields
// (this maintains the required ordering).
// Fields that have been overridden have their
// Name field cleared.
function (mutable w: &VisibleFieldsWalker).walk(t: Type) {
    if w.visiting[t] {
        return
    }
    w.visiting[t] = true
    {
        let mutable i = 0
        while i < t.num_field() {
            let mutable f = t.field(i)
            w.index = w.index.appending(i)
            let mutable add = true
            {
                let (old_index, ok) = w.by_name[f.name]
                if ok {
                    let mutable old = &w.fields[old_index]
                    if w.index.length() == old.index.length() {
                        old.name = ""
                        add = false
                    } else if w.index.length() < old.index.length() {
                        old.name = ""
                    } else {
                        add = false
                    }
                }
            }
            if add {
                f.index = (nil as [integer]).extend(w.index)
                w.by_name[f.name] = w.fields.length()
                w.fields = w.fields.appending(f)
            }
            if f.anonymous {
                if f.type.kind() == POINTER {
                    f.type = f.type.elem()
                }
                if f.type.kind() == STRUCT {
                    w.walk(f.type)
                }
            }
            w.index = w.index[..<w.index.length() - 1]
            i += 1
        }
    }
    w.visiting.remove(t)
}
