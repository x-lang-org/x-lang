// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/doc/doc_test.go
module doc

import bytes
import flag
import internal.testenv
import log
import os
import path.filepath
import regexp
import runtime
import strings
import testing
import cmd.go.internal.cfg

export function test_main(mutable m: &testing::M) {
    cfg::build_context.gopath = ""
    test_gopath = true
    cfg::goroot = testenv::goroot(nil)
    let (testdata_dir, err) = filepath::abs("testdata")
    if err != nil {
        panic(err)
    }
    dirs_init(Dir { import_path: "cmd/go/internal/doc/testdata", dir: testdata_dir }, Dir { import_path: "cmd/go/internal/doc/testdata/nested", dir: filepath::join(testdata_dir, "nested") }, Dir { import_path: "cmd/go/internal/doc/testdata/nested/nested", dir: filepath::join(testdata_dir, "nested", "nested") })
    os::exit(m.run())
}

function maybe_skip(mutable t: &testing::T) {
    if runtime::GOOS == "ios" {
        t.common.skip("iOS does not have a full file tree")
    }
}

struct IsDotSlashTest {
    str: string,
    result: boolean,
}

let is_dot_slash_tests: [IsDotSlashTest] = [
    IsDotSlashTest { str: "", result: false }, IsDotSlashTest { str: "x", result: false },
    IsDotSlashTest { str: "...", result: false },
    IsDotSlashTest { str: ".../", result: false },
    IsDotSlashTest { str: "...\\", result: false }, IsDotSlashTest { str: ".", result: true },
    IsDotSlashTest { str: "./", result: true }, IsDotSlashTest { str: ".\\", result: true },
    IsDotSlashTest { str: "./x", result: true }, IsDotSlashTest { str: ".\\x", result: true },
    IsDotSlashTest { str: "..", result: true }, IsDotSlashTest { str: "../", result: true },
    IsDotSlashTest { str: "..\\", result: true }, IsDotSlashTest { str: "../x", result: true },
    IsDotSlashTest { str: "..\\x", result: true }
]

export function test_is_dot_slash_path(mutable t: &testing::T) {
    for test in is_dot_slash_tests {
        {
            let result = is_dot_slash(test.str)
            if result != test.result {
                t.common.errorf("isDotSlash(%q) = %t; expected %t", test.str, result, test.result)
            }
        }
    }
}

struct Test {
    name: string,
    args: [string],
    yes: [string],
    no: [string],
}

const P = "cmd/go/internal/doc/testdata"

let tests: [Test] = [Test { name: "sanity check", args: [P], yes: ["type ExportedType struct"], no: nil }, Test { name: "package clause", args: [P], yes: ["package pkg.*cmd/go/internal/doc/testdata"], no: nil }, Test {
    name: "full package",
    args: [P],
    yes: [
        "Package comment", "const ExportedConstant = 1", "const ConstOne = 1",
        "const ConstFive ...", "var ExportedVariable = 1", "var VarOne = 1",
        "func ExportedFunc\\(a int\\) bool", "func ReturnUnexported\\(\\) unexportedType",
        "type ExportedType struct{ ... }", "const ExportedTypedConstant ExportedType = iota",
        "const ExportedTypedConstant_unexported unexportedType", "const ConstLeft2 uint64 ...",
        "const ConstGroup1 unexportedType = iota ...",
        "const ConstGroup4 ExportedType = ExportedType{}", "const MultiLineConst = ...",
        "var MultiLineVar = map\\[struct{ ... }\\]struct{ ... }{ ... }",
        "func MultiLineFunc\\(x interface{ ... }\\) \\(r struct{ ... }\\)",
        "var LongLine = newLongLine\\((\"someArgument[1-4]\", ){4}...\\)", "type T1 = T2",
        "type SimpleConstraint interface{ ... }", "type TildeConstraint interface{ ... }",
        "type StructConstraint interface{ ... }"
    ],
    no: [
        "const internalConstant = 2", "var internalVariable = 2", "func internalFunc(a int) bool",
        "Comment about exported constant", "Comment about exported variable",
        "Comment about block of constants", "Comment about block of variables",
        "Comment before ConstOne", "Comment before VarOne", "ConstTwo = 2", "VarTwo = 2",
        "VarFive = 5", "type unexportedType", "unexportedTypedConstant", "\\bField", "Method",
        "someArgument[5-8]", "type T1 T2", "ignore:directive"
    ],
}, Test {
    name: "full package",
    args: ["-all", P],
    yes: [
        "package pkg .*import", "Package comment", "CONSTANTS", "Comment before ConstOne",
        "ConstOne = 1", "ConstTwo = 2 // Comment on line with ConstTwo", "ConstFive", "ConstSix",
        "Const block where first entry is unexported", "ConstLeft2, constRight2 uint64",
        "constLeft3, ConstRight3", "ConstLeft4, ConstRight4", "Duplicate = iota",
        "const CaseMatch = 1", "const Casematch = 2", "const ExportedConstant = 1",
        "const MultiLineConst = ", "MultiLineString1", "VARIABLES", "Comment before VarOne",
        "VarOne = 1", "Comment about block of variables", "VarFive = 5",
        "var ExportedVariable = 1", "var ExportedVarOfUnExported unexportedType",
        "var LongLine = newLongLine\\(", "var MultiLineVar = map\\[struct {", "FUNCTIONS",
        "func ExportedFunc\\(a int\\) bool", "Comment about exported function",
        "func MultiLineFunc\\(x interface", "func ReturnUnexported\\(\\) unexportedType", "TYPES",
        "type ExportedInterface interface", "type ExportedStructOneField struct",
        "type ExportedType struct", "Comment about exported type",
        "const ConstGroup4 ExportedType = ExportedType",
        "ExportedTypedConstant ExportedType = iota", "Constants tied to ExportedType",
        "func ExportedTypeConstructor\\(\\) \\*ExportedType",
        "Comment about constructor for exported type", "func ReturnExported\\(\\) ExportedType",
        "func \\(ExportedType\\) ExportedMethod\\(a int\\) bool", "Comment about exported method",
        "type T1 = T2", "type T2 int", "type SimpleConstraint interface {",
        "type TildeConstraint interface {", "type StructConstraint interface {",
        "BUG: function body note"
    ],
    no: [
        "constThree", "_, _ uint64 = 2 \\* iota, 1 << iota", "constLeft1, constRight1",
        "duplicate", "varFour", "func internalFunc", "unexportedField",
        "func \\(unexportedType\\)", "ignore:directive"
    ],
}, Test { name: "only package declaration", args: ["-all", P + "/nested/empty"], yes: ["package empty .*import"], no: nil }, Test {
    name: "full package with -short",
    args: ["-short", P],
    yes: ["const ExportedConstant = 1", "func ReturnUnexported\\(\\) unexportedType"],
    no: ["MultiLine(String|Method|Field)"],
}, Test {
    name: "full package with u",
    args: ["-u", P],
    yes: ["const ExportedConstant = 1", "const internalConstant = 2", "func internalFunc\\(a int\\) bool", "func ReturnUnexported\\(\\) unexportedType"],
    no: [
        "Comment about exported constant", "Comment about block of constants",
        "Comment about internal function", "MultiLine(String|Method|Field)", "ignore:directive"
    ],
}, Test {
    name: "full package",
    args: ["-u", "-all", P],
    yes: [
        "package pkg .*import", "Package comment", "CONSTANTS", "Comment before ConstOne",
        "ConstOne += 1", "ConstTwo += 2 // Comment on line with ConstTwo",
        "constThree = 3 // Comment on line with constThree", "ConstFive",
        "const internalConstant += 2", "Comment about internal constant", "VARIABLES",
        "Comment before VarOne", "VarOne += 1", "Comment about block of variables", "varFour += 4",
        "VarFive += 5", "varSix += 6", "var ExportedVariable = 1", "var LongLine = newLongLine\\(",
        "var MultiLineVar = map\\[struct {", "var internalVariable = 2",
        "Comment about internal variable", "FUNCTIONS", "func ExportedFunc\\(a int\\) bool",
        "Comment about exported function", "func MultiLineFunc\\(x interface",
        "func internalFunc\\(a int\\) bool", "Comment about internal function",
        "func newLongLine\\(ss .*string\\)", "TYPES", "type ExportedType struct", "type T1 = T2",
        "type T2 int", "type unexportedType int", "Comment about unexported type",
        "ConstGroup1 unexportedType = iota", "ConstGroup2", "ConstGroup3",
        "ExportedTypedConstant_unexported unexportedType = iota",
        "Constants tied to unexportedType", "const unexportedTypedConstant unexportedType = 1",
        "func ReturnUnexported\\(\\) unexportedType",
        "func \\(unexportedType\\) ExportedMethod\\(\\) bool",
        "func \\(unexportedType\\) unexportedMethod\\(\\) bool"
    ],
    no: ["ignore:directive"],
}, Test {
    name: "single constant",
    args: [P, "ExportedConstant"],
    yes: ["Comment about exported constant", "const ExportedConstant = 1"],
    no: nil,
}, Test {
    name: "single constant with -u",
    args: ["-u", P, "internalConstant"],
    yes: ["Comment about internal constant", "const internalConstant = 2"],
    no: nil,
}, Test {
    name: "block of constants",
    args: [P, "ConstTwo"],
    yes: ["Comment before ConstOne.\\n.*ConstOne = 1", "ConstTwo = 2.*Comment on line with ConstTwo", "Comment about block of constants"],
    no: ["constThree"],
}, Test {
    name: "block of constants with -u",
    args: ["-u", P, "constThree"],
    yes: ["constThree = 3.*Comment on line with constThree"],
    no: nil,
}, Test {
    name: "block of constants with -src",
    args: ["-src", P, "ConstTwo"],
    yes: ["Comment about block of constants", "ConstOne.*=.*1", "ConstTwo.*=.*2.*Comment on line with ConstTwo", "constThree"],
    no: nil,
}, Test {
    name: "block of constants with carryover type",
    args: [P, "ConstLeft2"],
    yes: ["ConstLeft2, constRight2 uint64", "constLeft3, ConstRight3", "ConstLeft4, ConstRight4"],
    no: nil,
}, Test {
    name: "block of constants with carryover type",
    args: ["-u", P, "ConstLeft2"],
    yes: [
        "_, _ uint64 = 2 \\* iota, 1 << iota", "constLeft1, constRight1",
        "ConstLeft2, constRight2", "constLeft3, ConstRight3", "ConstLeft4, ConstRight4"
    ],
    no: nil,
}, Test {
    name: "single variable",
    args: [P, "ExportedVariable"],
    yes: ["ExportedVariable", "var ExportedVariable = 1"],
    no: nil,
}, Test {
    name: "single variable with -u",
    args: ["-u", P, "internalVariable"],
    yes: ["Comment about internal variable", "var internalVariable = 2"],
    no: nil,
}, Test {
    name: "block of variables",
    args: [P, "VarTwo"],
    yes: ["Comment before VarOne.\\n.*VarOne = 1", "VarTwo = 2.*Comment on line with VarTwo", "Comment about block of variables"],
    no: ["varThree= 3"],
}, Test {
    name: "block of variables with -u",
    args: ["-u", P, "varThree"],
    yes: ["varThree = 3.*Comment on line with varThree"],
    no: nil,
}, Test {
    name: "function",
    args: [P, "ExportedFunc"],
    yes: ["Comment about exported function", "func ExportedFunc\\(a int\\) bool"],
    no: nil,
}, Test {
    name: "function with -u",
    args: ["-u", P, "internalFunc"],
    yes: ["Comment about internal function", "func internalFunc\\(a int\\) bool"],
    no: nil,
}, Test {
    name: "function with -src",
    args: ["-src", P, "ExportedFunc"],
    yes: ["Comment about exported function", "func ExportedFunc\\(a int\\) bool", "return true != false"],
    no: nil,
}, Test {
    name: "type",
    args: [P, "ExportedType"],
    yes: [
        "Comment about exported type", "type ExportedType struct",
        "Comment before exported field.*\\n.*ExportedField +int" + ".*Comment on line with exported field",
        "ExportedEmbeddedType.*Comment on line with exported embedded field",
        "Has unexported fields", "func \\(ExportedType\\) ExportedMethod\\(a int\\) bool",
        "const ExportedTypedConstant ExportedType = iota",
        "func ExportedTypeConstructor\\(\\) \\*ExportedType",
        "io.Reader.*Comment on line with embedded Reader"
    ],
    no: [
        "unexportedField", "int.*embedded", "Comment about exported method", "unexportedMethod",
        "unexportedTypedConstant", "error"
    ],
}, Test {
    name: "type",
    args: ["-src", P, "ExportedType"],
    yes: [
        "Comment about exported type", "type ExportedType struct", "Comment before exported field",
        "ExportedField.*Comment on line with exported field",
        "ExportedEmbeddedType.*Comment on line with exported embedded field",
        "unexportedType.*Comment on line with unexported embedded field",
        "func \\(ExportedType\\) ExportedMethod\\(a int\\) bool",
        "const ExportedTypedConstant ExportedType = iota",
        "func ExportedTypeConstructor\\(\\) \\*ExportedType",
        "io.Reader.*Comment on line with embedded Reader"
    ],
    no: ["Comment about exported method", "unexportedMethod", "unexportedTypedConstant"],
}, Test {
    name: "type",
    args: ["-all", P, "ExportedType"],
    yes: [
        "type ExportedType struct {", "Comment about exported type",
        "const ConstGroup4 ExportedType = ExportedType\\{\\}",
        "ExportedTypedConstant ExportedType = iota", "Constants tied to ExportedType",
        "func ExportedTypeConstructor\\(\\) \\*ExportedType",
        "Comment about constructor for exported type.", "func ReturnExported\\(\\) ExportedType",
        "func \\(ExportedType\\) ExportedMethod\\(a int\\) bool", "Comment about exported method.",
        "func \\(ExportedType\\) Uncommented\\(a int\\) bool\\n\\n"
    ],
    no: ["unexportedType"],
}, Test { name: "type T1", args: [P + ".T1"], yes: ["type T1 = T2"], no: ["type T1 T2", "type ExportedType"] }, Test {
    name: "type with unexported fields and -u",
    args: ["-u", P, "ExportedType"],
    yes: [
        "Comment about exported type", "type ExportedType struct",
        "Comment before exported field.*\\n.*ExportedField +int",
        "unexportedField.*int.*Comment on line with unexported field",
        "ExportedEmbeddedType.*Comment on line with exported embedded field",
        "\\*ExportedEmbeddedType.*Comment on line with exported embedded \\*field",
        "\\*qualified.ExportedEmbeddedType.*Comment on line with exported embedded \\*selector.field",
        "unexportedType.*Comment on line with unexported embedded field",
        "\\*unexportedType.*Comment on line with unexported embedded \\*field",
        "io.Reader.*Comment on line with embedded Reader",
        "error.*Comment on line with embedded error",
        "func \\(ExportedType\\) unexportedMethod\\(a int\\) bool", "unexportedTypedConstant"
    ],
    no: ["Has unexported fields"],
}, Test {
    name: "unexported type with -u",
    args: ["-u", P, "unexportedType"],
    yes: [
        "Comment about unexported type", "type unexportedType int",
        "func \\(unexportedType\\) ExportedMethod\\(\\) bool",
        "func \\(unexportedType\\) unexportedMethod\\(\\) bool",
        "ExportedTypedConstant_unexported unexportedType = iota",
        "const unexportedTypedConstant unexportedType = 1"
    ],
    no: nil,
}, Test {
    name: "interface type",
    args: [P, "ExportedInterface"],
    yes: [
        "Comment about exported interface", "type ExportedInterface interface",
        "Comment before exported method.\\n.*//\\n.*//\t// Code block showing how to use ExportedMethod\\n.*//\tfunc DoSomething\\(\\) error {\\n.*//\t\tExportedMethod\\(\\)\\n.*//\t\treturn nil\\n.*//\t}\\n.*//.*\\n.*ExportedMethod\\(\\)" + ".*Comment on line with exported method",
        "io.Reader.*Comment on line with embedded Reader",
        "error.*Comment on line with embedded error", "Has unexported methods"
    ],
    no: ["unexportedField", "Comment about exported method", "unexportedMethod", "unexportedTypedConstant"],
}, Test {
    name: "interface type with unexported methods and -u",
    args: ["-u", P, "ExportedInterface"],
    yes: [
        "Comment about exported interface", "type ExportedInterface interface",
        "Comment before exported method.\\n.*//\\n.*//\t// Code block showing how to use ExportedMethod\\n.*//\tfunc DoSomething\\(\\) error {\\n.*//\t\tExportedMethod\\(\\)\\n.*//\t\treturn nil\\n.*//\t}\\n.*//.*\\n.*ExportedMethod\\(\\)" + ".*Comment on line with exported method",
        "unexportedMethod\\(\\).*Comment on line with unexported method",
        "io.Reader.*Comment on line with embedded Reader",
        "error.*Comment on line with embedded error"
    ],
    no: ["Has unexported methods"],
}, Test {
    name: "interface type with comparable",
    args: [P, "ExportedComparableInterface"],
    yes: [
        "Comment about exported interface with comparable",
        "type ExportedComparableInterface interface",
        "comparable.*Comment on line with comparable",
        "ExportedMethod\\(\\).*Comment on line with exported method", "Has unexported methods"
    ],
    no: ["unexportedMethod"],
}, Test {
    name: "interface type with comparable only",
    args: [P, "ExportedComparableOnlyInterface"],
    yes: ["ExportedComparableOnlyInterface has only comparable", "type ExportedComparableOnlyInterface interface", "comparable.*Comment on line with comparable", "ExportedMethod\\(\\).*Comment on line with exported method"],
    no: ["Has unexported methods"],
}, Test {
    name: "interface method",
    args: [P, "ExportedInterface.ExportedMethod"],
    yes: ["Comment before exported method.\\n.*//\\n.*//\t// Code block showing how to use ExportedMethod\\n.*//\tfunc DoSomething\\(\\) error {\\n.*//\t\tExportedMethod\\(\\)\\n.*//\t\treturn nil\\n.*//\t}\\n.*//.*\\n.*ExportedMethod\\(\\)" + ".*Comment on line with exported method"],
    no: ["Comment about exported interface"],
}, Test {
    name: "interface method at package level",
    args: [P, "ExportedMethod"],
    yes: ["func \\(ExportedType\\) ExportedMethod\\(a int\\) bool", "Comment about exported method"],
    no: ["Comment before exported method.*\\n.*ExportedMethod\\(\\)" + ".*Comment on line with exported method"],
}, Test {
    name: "method",
    args: [P, "ExportedType.ExportedMethod"],
    yes: ["func \\(ExportedType\\) ExportedMethod\\(a int\\) bool", "Comment about exported method"],
    no: nil,
}, Test {
    name: "method with -u",
    args: ["-u", P, "ExportedType.unexportedMethod"],
    yes: ["func \\(ExportedType\\) unexportedMethod\\(a int\\) bool", "Comment about unexported method"],
    no: nil,
}, Test {
    name: "method with -src",
    args: ["-src", P, "ExportedType.ExportedMethod"],
    yes: ["func \\(ExportedType\\) ExportedMethod\\(a int\\) bool", "Comment about exported method", "return true != true"],
    no: nil,
}, Test {
    name: "field",
    args: [P, "ExportedType.ExportedField"],
    yes: [
        "type ExportedType struct", "ExportedField int", "Comment before exported field",
        "Comment on line with exported field", "other fields elided"
    ],
    no: nil,
}, Test {
    name: "method with -u",
    args: ["-u", P, "ExportedType.unexportedField"],
    yes: ["unexportedField int", "Comment on line with unexported field"],
    no: nil,
}, Test {
    name: "single-field struct",
    args: [P, "ExportedStructOneField.OnlyField"],
    yes: ["the only field"],
    no: ["other fields elided"],
}, Test {
    name: "package with -ex",
    args: ["-ex", P],
    yes: [
        "func ExampleExportedFunc\\(\\)", "func ExampleExportedType\\(\\)", "func Example\\(\\)",
        "func Example_multiline\\(\\)", "func Example_playable\\(\\)"
    ],
    no: nil,
}, Test {
    name: "type with -ex",
    args: ["-ex", P, "ExportedType"],
    yes: ["func ExampleExportedType\\(\\)", "func ExampleExportedType_ExportedMethod\\(\\)"],
    no: nil,
}, Test {
    name: "function with -ex",
    args: ["-ex", P, "ExportedFunc"],
    yes: ["func ExampleExportedFunc\\(\\)", "Function example.", "func ExampleExportedFunc_two\\(\\)", "Function example two."],
    no: nil,
}, Test {
    name: "method with -ex",
    args: ["-ex", P, "ExportedType.ExportedMethod"],
    yes: ["func ExampleExportedType_ExportedMethod\\(\\)", "Method example."],
    no: nil,
}, Test {
    name: "package example",
    args: [P, "Example"],
    yes: ["fmt.Println\\(\"Package example output\"\\)", "Output: Package example output"],
    no: ["func Example\\(\\)"],
}, Test {
    name: "multiline output example",
    args: [P, "Example_multiline"],
    yes: ["fmt.Println\\(\"Multiline\\\\nexample\\\\noutput\"\\)", "Output: \nMultiline\nexample\noutput"],
    no: ["Output: Multiline example output"],
}, Test {
    name: "type example",
    args: [P, "ExampleExportedType"],
    yes: ["fmt.Println\\(\"Type example output\"\\)", "Output: Type example output"],
    no: ["func ExampleExportedType\\(\\)"],
}, Test {
    name: "function example",
    args: [P, "ExampleExportedFunc"],
    yes: ["fmt.Println\\(\"Function example output\"\\)", "Output: Function example output"],
    no: ["func ExampleExportedFunc\\(\\)", "fmt.Println\\(\"Function example two output\"\\)", "Output: Function example two output"],
}, Test {
    name: "function example",
    args: [P, "ExampleExportedFunc_two"],
    yes: ["fmt.Println\\(\"Function example two output\"\\)", "Output: Function example two output"],
    no: ["func ExampleExportedFunc_two\\(\\)", "fmt.Println\\(\"Function example output\"\\)", "Output: Function example output"],
}, Test {
    name: "method example",
    args: [P, "ExampleExportedType_ExportedMethod"],
    yes: ["fmt.Println\\(\"Method example output\"\\)", "Output: Method example output"],
    no: ["func ExampleExportedType_ExportedMethod\\(\\)"],
}, Test {
    name: "playable example",
    args: [P, "Example_playable"],
    yes: [
        "package main", "func main\\(\\) {", "fmt.Println\\(\"Playable example output\"\\)", "}",
        "Output: Playable example output"
    ],
    no: ["func Example_playable\\(\\)"],
}, Test { name: "case matching off", args: [P, "casematch"], yes: ["CaseMatch", "Casematch"], no: nil }, Test { name: "case matching on", args: ["-c", P, "Casematch"], yes: ["Casematch"], no: ["CaseMatch"] }, Test {
    name: "merge comments with -src A",
    args: ["-src", P + "/merge", "A"],
    yes: ["A doc", "func A", "A comment"],
    no: ["Package A doc", "Package B doc", "B doc", "B comment", "B doc"],
}, Test {
    name: "merge comments with -src B",
    args: ["-src", P + "/merge", "B"],
    yes: ["B doc", "func B", "B comment"],
    no: ["Package A doc", "Package B doc", "A doc", "A comment", "A doc"],
}, Test {
    name: "case matching on, no dups",
    args: ["-u", P, "duplicate"],
    yes: ["Duplicate", "duplicate"],
    no: ["\\)\n+const"],
}, Test { name: "non-imported: pkg.sym", args: ["nested.Foo"], yes: ["Foo struct"], no: nil }, Test { name: "non-imported: pkg only", args: ["nested"], yes: ["Foo struct"], no: nil }, Test { name: "non-imported: pkg sym", args: ["nested", "Foo"], yes: ["Foo struct"], no: nil }, Test {
    name: "formatted doc on function",
    args: [P, "ExportedFormattedDoc"],
    yes: ["func ExportedFormattedDoc\\(a int\\) bool", "    Comment about exported function with formatting\\.\n\n    Example\n\n        fmt\\.Println\\(FormattedDoc\\(\\)\\)\n\n    Text after pre-formatted block\\."],
    no: nil,
}, Test {
    name: "formatted doc on type field",
    args: [P, "ExportedFormattedType.ExportedField"],
    yes: ["type ExportedFormattedType struct", "    // Comment before exported field with formatting\\.\n    //[ ]\n    // Example\n    //[ ]\n    //     a\\.ExportedField = 123\n    //[ ]\n    // Text after pre-formatted block\\.", "ExportedField int"],
    no: ["ignore:directive"],
}, Test {
    name: "formatted doc on entire type",
    args: [P, "ExportedFormattedType"],
    yes: ["type ExportedFormattedType struct", "\t// Comment before exported field with formatting\\.\n\t//\n\t// Example\n\t//\n\t//\ta\\.ExportedField = 123\n\t//\n\t// Text after pre-formatted block\\.", "ExportedField int"],
    no: ["ignore:directive"],
}, Test {
    name: "formatted doc on entire type with -all",
    args: ["-all", P, "ExportedFormattedType"],
    yes: ["type ExportedFormattedType struct", "\t// Comment before exported field with formatting\\.\n\t//\n\t// Example\n\t//\n\t//\ta\\.ExportedField = 123\n\t//\n\t// Text after pre-formatted block\\.", "ExportedField int"],
    no: ["ignore:directive"],
}]

export function test_doc(mutable t: &testing::T) {
    maybe_skip(t)
    defer log::set_output(log::writer())
    for test in tests {
        let mutable b = bytes::Buffer {}
        let mutable flag_set = flag::FlagSet {}
        let mutable logbuf = bytes::Buffer {}
        log::set_output(&logbuf)
        let err = do(t.common.context(), &b, &flag_set, test.args)
        if err != nil {
            t.common.fatalf("%s %v: %s\n", test.name, test.args, err)
        }
        if logbuf.len() > 0 {
            t.common.errorf("%s %v: unexpected log messages:\n%s", test.name, test.args, logbuf.bytes())
        }
        let output = b.bytes()
        let mutable failed = false
        for (j, yes) in test.yes {
            let (mutable re, err) = regexp::compile(yes)
            if err != nil {
                t.common.fatalf("%s.%d: compiling %#q: %s", test.name, j, yes, err)
            }
            if not re.match(output) {
                t.common.errorf("%s.%d: no match for %s %#q", test.name, j, test.args, yes)
                failed = true
            }
        }
        for (j, no) in test.no {
            let (mutable re, err) = regexp::compile(no)
            if err != nil {
                t.common.fatalf("%s.%d: compiling %#q: %s", test.name, j, no, err)
            }
            if re.match(output) {
                t.common.errorf("%s.%d: incorrect match for %s %#q", test.name, j, test.args, no)
                failed = true
            }
        }
        if bytes::count(output, "TYPES\n" as [byte]) > 1 {
            t.common.fatalf("%s: repeating headers", test.name)
        }
        if failed {
            t.common.logf("\n%s", output)
        }
    }
}

// Test the code to try multiple packages. Our test case is
// go doc rand.Float64
// This needs to find math/rand.Float64; however crypto/rand, which doesn't
// have the symbol, usually appears first in the directory listing.
export function test_multiple_packages(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("scanning file system takes too long")
    }
    maybe_skip(t)
    let mutable b = bytes::Buffer {}
    {
        let mutable flag_set = flag::FlagSet {}
        let err = do(t.common.context(), &b, &flag_set, ["crypto/rand.float64"])
        if err == nil {
            t.common.errorf("expected error from crypto/rand.float64")
        } else if not strings::contains(err.error(), "no symbol float64") {
            t.common.errorf("unexpected error %q from crypto/rand.float64", err)
        }
    }
    {
        let mutable flag_set = flag::FlagSet {}
        let err = do(t.common.context(), &b, &flag_set, ["math/rand.float64"])
        if err != nil {
            t.common.errorf("unexpected error %q from math/rand.float64", err)
        }
    }
    {
        let mutable flag_set = flag::FlagSet {}
        let err = do(t.common.context(), &b, &flag_set, ["rand.float64"])
        if err != nil {
            t.common.errorf("unexpected error %q from rand.float64", err)
        }
    }
    {
        let mutable flag_set = flag::FlagSet {}
        let err = do(t.common.context(), &b, &flag_set, ["rand.doesnotexit"])
        if err == nil {
            t.common.errorf("expected error from rand.doesnotexit")
        } else {
            let err_str = err.error()
            if not strings::contains(err_str, "no symbol") {
                t.common.errorf("error %q should contain 'no symbol", err_str)
            }
            if not strings::contains(err_str, "crypto/rand") {
                t.common.errorf("error %q should contain crypto/rand", err_str)
            }
            if not strings::contains(err_str, "math/rand") {
                t.common.errorf("error %q should contain math/rand", err_str)
            }
        }
    }
}

export function test_internal_packages_are_preferred_last(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("scanning file system takes too long")
    }
    maybe_skip(t)
    let mutable b = bytes::Buffer {}
    let mutable flag_set = flag::FlagSet {}
    let mutable err = do(t.common.context(), &b, &flag_set, ["synctest.Wait"])
    if err != nil {
        t.common.fatalf("unexpected error from synctest.Wait: %v", err)
    }
    let out = b.string()
    if not strings::contains(out, "package synctest // import \"testing/synctest\"") {
        t.common.fatalf("synctest.Wait resolved to wrong package:\n%s", out)
    }
    if strings::contains(out, "internal/synctest") {
        t.common.fatalf("synctest.Wait resolved to internal package:\n%s", out)
    }
    b.reset()
    flag_set = flag::FlagSet {}
    err = do(t.common.context(), &b, &flag_set, ["synctest.DoesNotExist"])
    if err == nil {
        t.common.fatal("expected error from synctest.DoesNotExist")
    }
    let err_str = err.error()
    if not strings::contains(err_str, "testing/synctest") {
        t.common.fatalf("error %q should contain testing/synctest", err_str)
    }
    if strings::contains(err_str, "internal/synctest") {
        t.common.fatalf("error %q should not contain internal/synctest", err_str)
    }
}

// Test the code to look up packages when given two args. First test case is
// go doc binary BigEndian
// This needs to find encoding/binary.BigEndian, which means
// finding the package encoding/binary given only "binary".
// Second case is
// go doc rand Float64
// which again needs to find math/rand and not give up after crypto/rand,
// which has no such function.
export function test_two_arg_lookup(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("scanning file system takes too long")
    }
    maybe_skip(t)
    let mutable b = bytes::Buffer {}
    {
        let mutable flag_set = flag::FlagSet {}
        let err = do(t.common.context(), &b, &flag_set, ["binary", "BigEndian"])
        if err != nil {
            t.common.errorf("unexpected error %q from binary BigEndian", err)
        }
    }
    {
        let mutable flag_set = flag::FlagSet {}
        let err = do(t.common.context(), &b, &flag_set, ["rand", "Float64"])
        if err != nil {
            t.common.errorf("unexpected error %q from rand Float64", err)
        }
    }
    {
        let mutable flag_set = flag::FlagSet {}
        let err = do(t.common.context(), &b, &flag_set, ["bytes", "Foo"])
        if err == nil {
            t.common.errorf("expected error from bytes Foo")
        } else if not strings::contains(err.error(), "no symbol Foo") {
            t.common.errorf("unexpected error %q from bytes Foo", err)
        }
    }
    {
        let mutable flag_set = flag::FlagSet {}
        let err = do(t.common.context(), &b, &flag_set, ["nosuchpackage", "Foo"])
        if err == nil {
        } else if not strings::contains(err.error(), "no such package") {
            t.common.errorf("unexpected error %q from nosuchpackage Foo", err)
        }
    }
}

// Test the code to look up packages when the first argument starts with "./".
// Our test case is in effect "cd src/text; doc ./template". This should get
// text/template but before Issue 23383 was fixed would give html/template.
export function test_dot_slash_lookup(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("scanning file system takes too long")
    }
    maybe_skip(t)
    t.chdir(filepath::join(cfg::goroot, "src", "text"))
    let mutable b = strings::Builder {}
    let mutable flag_set = flag::FlagSet {}
    let err = do(t.common.context(), &b, &flag_set, ["./template"])
    if err != nil {
        t.common.errorf("unexpected error %q from ./template", err)
    }
    // The output should contain information about the text/template package.
    const WANT = "package template // import \"text/template\""
    let output = b.string()
    if not strings::has_prefix(output, WANT) {
        t.common.fatalf("wrong package: %.*q...", WANT.length(), output)
    }
}

// Test that we don't print spurious package clauses
// when there should be no output at all. Issue 37969.
export function test_no_package_clause_when_no_match(mutable t: &testing::T) {
    maybe_skip(t)
    let mutable b = strings::Builder {}
    let mutable flag_set = flag::FlagSet {}
    let err = do(t.common.context(), &b, &flag_set, ["template.ZZZ"])
    if err == nil {
        t.common.error("expect an error for template.zzz")
    }
    // And the output should not contain any package clauses.
    const DONT_WANT = "package template // import "
    let output = b.string()
    if strings::contains(output, DONT_WANT) {
        t.common.fatalf("improper package clause printed:\n%s", output)
    }
}

struct TrimTest {
    path: string,
    prefix: string,
    result: string,
    ok: boolean,
}

let trim_tests: [TrimTest] = [
    TrimTest { path: "", prefix: "", result: "", ok: true },
    TrimTest { path: "/usr/gopher", prefix: "/usr/gopher", result: "/usr/gopher", ok: true },
    TrimTest { path: "/usr/gopher/bar", prefix: "/usr/gopher", result: "bar", ok: true },
    TrimTest { path: "/usr/gopherflakes", prefix: "/usr/gopher", result: "/usr/gopherflakes", ok: false },
    TrimTest { path: "/usr/gopher/bar", prefix: "/usr/zot", result: "/usr/gopher/bar", ok: false }
]

export function test_trim(mutable t: &testing::T) {
    for test in trim_tests {
        let (result, ok) = trim(test.path, test.prefix)
        if ok != test.ok {
            t.common.errorf("%s %s expected %t got %t", test.path, test.prefix, test.ok, ok)
            continue
        }
        if result != test.result {
            t.common.errorf("%s %s expected %q got %q", test.path, test.prefix, test.result, result)
            continue
        }
    }
}
