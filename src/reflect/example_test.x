// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/example_test.go
module reflect_test

import bytes
import encoding.json
import fmt
import io
import os
import reflect
import unsafe as _

//go:linkname example_kind reflect.ExampleKind
export function example_kind() {
    for v in ["hi", 42, function() {
    }] {
        {
            let v = reflect::value_of(v)
            when v.kind() is {
                reflect::STRING => {
                    fmt::println(v.string())
                }
                reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                    fmt::println(v.int())
                }
                _ => {
                    fmt::printf("unhandled kind %s", v.kind())
                }
            }
        }
    }
}

//go:linkname example_make_func reflect.ExampleMakeFunc
export function example_make_func() {
    let swap = function(in: [reflect::Value]) -> [reflect::Value] {
        return [in[1], in[0]]
    }
    let make_swap = function(fptr: any) {
        let fn = reflect::value_of(fptr).elem()
        let v = reflect::make_func(fn.type(), swap)
        fn.set(v)
    }
    let mutable int_swap: (integer, integer) -> (integer, integer) = nil
    make_swap(&int_swap)
    fmt::println(int_swap(0, 1))
    let mutable float_swap: (float, float) -> (float, float) = nil
    make_swap(&float_swap)
    fmt::println(float_swap(2.72, 3.14))
}

//go:linkname example_struct_tag reflect.ExampleStructTag
export function example_struct_tag() {
    struct S {
        export f: string,
    }
    let s = S {}
    let st = reflect::type_of(s)
    let field = st.field(0)
    fmt::println(field.tag.get("color"), field.tag.get("species"))
}

//go:linkname example_struct_tag_lookup reflect.ExampleStructTag_Lookup
export function example_struct_tag_lookup() {
    struct S {
        export f0: string,
        export f1: string,
        export f2: string,
    }
    let s = S {}
    let st = reflect::type_of(s)
    for field in st.fields() {
        {
            let (alias, ok) = field.tag.lookup("alias")
            if ok {
                if alias == "" {
                    fmt::println("(blank)")
                } else {
                    fmt::println(alias)
                }
            } else {
                fmt::println("(not specified)")
            }
        }
    }
}

//go:linkname example_type_of reflect.ExampleTypeOf
export function example_type_of() {
    let writer_type = reflect::type_of(nil as &io::Writer).elem()
    let file_type = reflect::type_of(nil as &os::File)
    fmt::println(file_type.implements(writer_type))
}

//go:linkname example_struct_of reflect.ExampleStructOf
export function example_struct_of() {
    let typ = reflect::struct_of([reflect::StructField { name: "Height", type: reflect::type_of(0 as float), tag: "json:\"height\"" }, reflect::StructField { name: "Age", type: reflect::type_of(0 as integer), tag: "json:\"age\"" }])
    let v = reflect::new(typ).elem()
    v.field(0).set_float(0.4)
    v.field(1).set_int(2)
    let s = v.addr().interface()
    let mutable w = &bytes::Buffer {}
    {
        let err = json::new_encoder(w).encode(s)
        if err != nil {
            panic(err)
        }
    }
    fmt::printf("value: %+v\n", s)
    fmt::printf("json:  %s", w.bytes())
    let r = bytes::new_reader("{\"height\":1.5,\"age\":10}" as [byte])
    {
        let err = json::new_decoder(r).decode(s)
        if err != nil {
            panic(err)
        }
    }
    fmt::printf("value: %+v\n", s)
}

//go:linkname example_value_field_by_index reflect.ExampleValue_FieldByIndex
export function example_value_field_by_index() {
    // This example shows a case in which the name of a promoted field
    // is hidden by another field: FieldByName will not work, so
    // FieldByIndex must be used instead.
    struct User {
        first_name: string,
        last_name: string,
    }
    struct Data {
        user: User,
        first_name: string,
        last_name: string,
    }
    let u = Data { user: User { first_name: "Embedded John", last_name: "Embedded Doe" }, first_name: "John", last_name: "Doe" }
    let s = reflect::value_of(u).field_by_index([0, 1])
    fmt::println("embedded last name:", s)
}

//go:linkname example_value_field_by_name reflect.ExampleValue_FieldByName
export function example_value_field_by_name() {
    struct User {
        first_name: string,
        last_name: string,
    }
    let u = User { first_name: "John", last_name: "Doe" }
    let s = reflect::value_of(u)
    fmt::println("Name:", s.field_by_name("firstName"))
}

//go:linkname example_value_fields reflect.ExampleValue_Fields
export function example_value_fields() {
    struct Person {
        export name: string,
        export age: integer,
        export city: string,
        export country: string,
    }
    let p = Person { name: "Alice", age: 30, city: "New York", country: "USA" }
    let v = reflect::value_of(p)
    fmt::println("Iterating over all struct fields:")
    for (field, value) in v.fields() {
        fmt::printf("  %s = %v\n", field.name, value)
    }
}

//go:linkname example_value_methods reflect.ExampleValue_Methods
export function example_value_methods() {
    let r = bytes::new_reader("hello" as [byte])
    let v = reflect::value_of(r)
    fmt::println("Methods of *bytes.Reader:")
    for (method, method_value) in v.methods() {
        fmt::printf("  %s\n", method.name)
        if method.name == "Len" {
            let result = method_value.call(nil)
            fmt::printf("  Len() = %v\n", result[0])
        }
    }
}
