// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/visiblefields_test.go
module reflect_test

import reflect as .
import strings
import testing
import unsafe as _

struct StructField_local {
    name: string,
    index: [integer],
}

//go:linkname fields_tests reflect.fieldsTests
let fields_tests: [struct { test_name: string, val: any, expect: [StructField_local] }] = [struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "SimpleStruct", val: struct { export a: integer, export b: string, export c: boolean } {}, expect: [StructField_local { name: "A", index: [0] }, StructField_local { name: "B", index: [1] }, StructField_local { name: "C", index: [2] }] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "NonEmbeddedStructMember", val: struct { export a: struct { export x: integer } } {}, expect: [StructField_local { name: "A", index: [0] }] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "EmbeddedExportedStruct", val: struct { export sfg: SFG } {}, expect: [StructField_local { name: "SFG", index: [0] }, StructField_local { name: "F", index: [0, 0] }, StructField_local { name: "G", index: [0, 1] }] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "EmbeddedUnexportedStruct", val: struct { export s_fg: SFG_inner } {}, expect: [StructField_local { name: "sFG", index: [0] }, StructField_local { name: "F", index: [0, 0] }, StructField_local { name: "G", index: [0, 1] }] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "TwoEmbeddedStructsWithCancelingMembers", val: struct { export sfg: SFG, export sf: SF } {}, expect: [StructField_local { name: "SFG", index: [0] }, StructField_local { name: "G", index: [0, 1] }, StructField_local { name: "SF", index: [1] }] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "EmbeddedStructsWithSameFieldsAtDifferentDepths", val: struct { export sfgh3: SFGH3, export sg1: SG1, export sfg2: SFG2, export sf2: SF2, export l: integer } {}, expect: [
    StructField_local { name: "SFGH3", index: [0] },
    StructField_local { name: "SFGH2", index: [0, 0] },
    StructField_local { name: "SFGH1", index: [0, 0, 0] },
    StructField_local { name: "SFGH", index: [0, 0, 0, 0] },
    StructField_local { name: "H", index: [0, 0, 0, 0, 2] },
    StructField_local { name: "SG1", index: [1] },
    StructField_local { name: "SG", index: [1, 0] },
    StructField_local { name: "G", index: [1, 0, 0] },
    StructField_local { name: "SFG2", index: [2] },
    StructField_local { name: "SFG1", index: [2, 0] },
    StructField_local { name: "SFG", index: [2, 0, 0] },
    StructField_local { name: "SF2", index: [3] },
    StructField_local { name: "SF1", index: [3, 0] },
    StructField_local { name: "SF", index: [3, 0, 0] },
    StructField_local { name: "L", index: [4] }
] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "EmbeddedPointerStruct", val: struct { export sf: &SF } {}, expect: [StructField_local { name: "SF", index: [0] }, StructField_local { name: "F", index: [0, 0] }] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "EmbeddedNotAPointer", val: struct { export m: M } {}, expect: [StructField_local { name: "M", index: [0] }] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "RecursiveEmbedding", val: Rec1 {}, expect: [StructField_local { name: "Rec2", index: [0] }, StructField_local { name: "F", index: [0, 0] }, StructField_local { name: "Rec1", index: [0, 1] }] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "RecursiveEmbedding2", val: Rec2 {}, expect: [StructField_local { name: "F", index: [0] }, StructField_local { name: "Rec1", index: [1] }, StructField_local { name: "Rec2", index: [1, 0] }] }, struct { test_name: string, val: any, expect: [StructField_local] } { test_name: "RecursiveEmbedding3", val: RS3 {}, expect: [StructField_local { name: "RS2", index: [0] }, StructField_local { name: "RS1", index: [1] }, StructField_local { name: "i", index: [1, 0] }] }]

export struct SFG {
    export f: integer,
    export g: integer,
}

export struct SFG1 {
    export sfg: SFG,
}

export struct SFG2 {
    export sfg1: SFG1,
}

export struct SFGH {
    export f: integer,
    export g: integer,
    export h: integer,
}

export struct SFGH1 {
    export sfgh: SFGH,
}

export struct SFGH2 {
    export sfgh1: SFGH1,
}

export struct SFGH3 {
    export sfgh2: SFGH2,
}

export struct SF {
    export f: integer,
}

export struct SF1 {
    export sf: SF,
}

export struct SF2 {
    export sf1: SF1,
}

export struct SG {
    export g: integer,
}

export struct SG1 {
    export sg: SG,
}

struct SFG_inner {
    export f: integer,
    export g: integer,
}

export struct RS1 {
    i: integer,
}

export struct RS2 {
    export rs1: RS1,
}

export struct RS3 {
    export rs2: RS2,
    export rs1: RS1,
}

export type M = {string: any}

export struct Rec1 {
    export rec2: &Rec2,
}

export struct Rec2 {
    export f: string,
    export rec1: &Rec1,
}

//go:linkname test_fields reflect.TestFields
export function test_fields(mutable t: &testing::T) {
    for test in fields_tests {
        t.run(test.test_name, function(mutable t: &testing::T) {
            let typ = type_of(test.val)
            let fields = visible_fields(typ)
            {
                let got = fields.length()
                let want = test.expect.length()
                if got != want {
                    t.fatalf("unexpected field count; got %d want %d", got, want)
                }
            }
            for (j, field) in fields {
                let expect = test.expect[j]
                t.logf("field %d: %s", j, expect.name)
                let mutable got_field = typ.field_by_index(field.index)
                got_field.index = field.index
                let mutable expect_field = typ.field_by_index(expect.index)
                expect_field.index = expect.index
                if not deep_equal(got_field, expect_field) {
                    t.fatalf("unexpected field result\ngot %#v\nwant %#v", got_field, expect_field)
                }
                let (got_field1, ok) = typ.field_by_name(expect.name)
                if not ok {
                    t.fatalf("field %q not accessible by name", expect.name)
                }
                if not deep_equal(got_field1, expect_field) {
                    t.fatalf("unexpected FieldByName result; got %#v want %#v", got_field1, expect_field)
                }
            }
        })
    }
}

//go:linkname test_field_by_index_err reflect.TestFieldByIndexErr
// Must not panic with nil embedded pointer.
export function test_field_by_index_err(mutable t: &testing::T) {
    struct A {
        export s: string,
    }
    struct B {
        export a: &A,
    }
    let v = value_of(B {})
    let (_, err) = v.field_by_index_err([0, 0])
    if err == nil {
        t.fatal("expected error")
    }
    if not strings::contains(err.error(), "embedded struct field A") {
        t.fatal(err)
    }
}
