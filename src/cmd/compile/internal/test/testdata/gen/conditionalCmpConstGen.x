// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This program generates tests to verify that conditional comparisons
// with constants are properly optimized by the compiler through constant folding.
// The generated test should be compiled with a known working version of Go.
// Run with `go run conditionalCmpConstGen.go` to generate a file called
// conditionalCmpConst_test.go in the grandparent directory.

module main

import bytes
import fmt
import x.format
import log
import os
import strings

// IntegerConstraint defines a type constraint for all integer types
function write_integer_constraint(mutable w: &bytes::Buffer) {
    fmt::fprintf(w, "type IntegerConstraint interface {\n")
    fmt::fprintf(w, "\tint | uint | int8 | uint8 | int16 | ")
    fmt::fprintf(w, "uint16 | int32 | uint32 | int64 | uint64\n")
    fmt::fprintf(w, "}\n\n")
}

// TestCase describes a parameterized test case with comparison and logical operations
function write_test_case_struct(mutable w: &bytes::Buffer) {
    fmt::fprintf(w, "type TestCase[T IntegerConstraint] struct {\n")
    fmt::fprintf(w, "\tcmp1, cmp2 func(a, b T) bool\n")
    fmt::fprintf(w, "\tcombine func(x, y bool) bool\n")
    fmt::fprintf(w, "\ttargetFunc func(a, b, c, d T) bool\n")
    fmt::fprintf(w, "\tcmp1Expr, cmp2Expr, logicalExpr string // String representations for debugging\n")
    fmt::fprintf(w, "}\n\n")
}

// BoundaryValues contains base value and its variations for edge case testing
function write_boundary_values_struct(mutable w: &bytes::Buffer) {
    fmt::fprintf(w, "type BoundaryValues[T IntegerConstraint] struct {\n")
    fmt::fprintf(w, "\tbase T\n")
    fmt::fprintf(w, "\tvariants [3]T\n")
    fmt::fprintf(w, "}\n\n")
}

// writeTypeDefinitions generates all necessary type declarations
function write_type_definitions(mutable w: &bytes::Buffer) {
    write_integer_constraint(w)
    write_test_case_struct(w)
    write_boundary_values_struct(w)
}

// comparisonOperators contains format strings for comparison operators
let comparison_operators = ([string]) { "%s == %s", "%s <= %s", "%s < %s", "%s != %s", "%s >= %s", "%s > %s" }

// logicalOperators contains format strings for logical combination of boolean expressions
let logical_operators = ([string]) { "(%s) && (%s)", "(%s) && !(%s)", "!(%s) && (%s)", "!(%s) && !(%s)", "(%s) || (%s)", "(%s) || !(%s)", "!(%s) || (%s)", "!(%s) || !(%s)" }

// writeComparator generates a comparator function based on the comparison operator
function write_comparator(mutable w: &bytes::Buffer, mutable field_name: string, mutable operator_format: string) {
    let mutable expression = fmt::sprintf(operator_format, "a", "b")
    fmt::fprintf(w, "\t\t\t%s: func(a, b T) bool { return %s },\n", field_name, expression)
}

// writeLogicalCombiner generates a function to combine two boolean values
function write_logical_combiner(mutable w: &bytes::Buffer, mutable logical_operator: string) {
    let mutable expression = fmt::sprintf(logical_operator, "x", "y")
    fmt::fprintf(w, "\t\t\tcombine: func(x, y bool) bool { return %s },\n", expression)
}

// writeTargetFunction generates the target function with conditional expression
function write_target_function(mutable w: &bytes::Buffer, mutable cmp1: string, mutable cmp2: string, mutable logical_op: string) {
    let mutable left_expr = fmt::sprintf(cmp1, "a", "b")
    let mutable right_expr = fmt::sprintf(cmp2, "c", "d")
    let mutable condition = fmt::sprintf(logical_op, left_expr, right_expr)
    fmt::fprintf(w, "\t\t\ttargetFunc: func(a, b, c, d T) bool {\n")
    fmt::fprintf(w, "\t\t\t\tif %s {\n", condition)
    fmt::fprintf(w, "\t\t\t\t\treturn true\n")
    fmt::fprintf(w, "\t\t\t\t}\n")
    fmt::fprintf(w, "\t\t\t\treturn false\n")
    fmt::fprintf(w, "\t\t\t},\n")
}

// writeTestCase creates a single test case with given comparison and logical operators
function write_test_case(mutable w: &bytes::Buffer, mutable cmp1: string, mutable cmp2: string, mutable logical_op: string) {
    fmt::fprintf(w, "\t\t{\n")
    write_comparator(w, "cmp1", cmp1)
    write_comparator(w, "cmp2", cmp2)
    write_logical_combiner(w, logical_op)
    write_target_function(w, cmp1, cmp2, logical_op)
    let mutable cmp1_expr = fmt::sprintf(cmp1, "a", "b")
    let mutable cmp2_expr = fmt::sprintf(cmp2, "c", "d")
    let mutable logical_expr = fmt::sprintf(logical_op, cmp1_expr, cmp2_expr)
    fmt::fprintf(w, "\t\t\tcmp1Expr: %q,\n", cmp1_expr)
    fmt::fprintf(w, "\t\t\tcmp2Expr: %q,\n", cmp2_expr)
    fmt::fprintf(w, "\t\t\tlogicalExpr: %q,\n", logical_expr)
    fmt::fprintf(w, "\t\t},\n")
}

// generateTestCases creates a slice of all possible test cases
function generate_test_cases(mutable w: &bytes::Buffer) {
    fmt::fprintf(w, "func generateTestCases[T IntegerConstraint]() []TestCase[T] {\n")
    fmt::fprintf(w, "\treturn []TestCase[T]{\n")
    for cmp1 in comparison_operators {
        for cmp2 in comparison_operators {
            for logical_op in logical_operators {
                write_test_case(w, cmp1, cmp2, logical_op)
            }
        }
    }
    fmt::fprintf(w, "\t}\n")
    fmt::fprintf(w, "}\n\n")
}

// TypeConfig defines a type and its test base value
export struct TypeConfig {
    type_name: string,
    base_value: string,
}

// typeConfigs contains all integer types to test with their base values
let type_configs = ([TypeConfig]) { TypeConfig { type_name: "int8", base_value: "1 << 6" }, TypeConfig { type_name: "uint8", base_value: "1 << 6" }, TypeConfig { type_name: "int16", base_value: "1 << 14" }, TypeConfig { type_name: "uint16", base_value: "1 << 14" }, TypeConfig { type_name: "int32", base_value: "1 << 30" }, TypeConfig { type_name: "uint32", base_value: "1 << 30" }, TypeConfig { type_name: "int", base_value: "1 << 30" }, TypeConfig { type_name: "uint", base_value: "1 << 30" }, TypeConfig { type_name: "int64", base_value: "1 << 62" }, TypeConfig { type_name: "uint64", base_value: "1 << 62" } }

// writeTypeSpecificTest generates test for a specific integer type
function write_type_specific_test(mutable w: &bytes::Buffer, mutable type_name: string, mutable base_value: string) {
    let mutable type_title = strings::title(type_name)
    fmt::fprintf(w, "func Test%sConditionalCmpConst(t *testing.T) {\n", type_title)
    fmt::fprintf(w, "\ttestCases := generateTestCases[%s]()\n", type_name)
    fmt::fprintf(w, "\tbase := %s(%s)\n", type_name, base_value)
    fmt::fprintf(w, "\tvalues := [3]%s{base - 1, base, base + 1}\n\n", type_name)
    fmt::fprintf(w, "\tfor _, tc := range testCases {\n")
    fmt::fprintf(w, "\t\ta, c := base, base\n")
    fmt::fprintf(w, "\t\tfor _, b := range values {\n")
    fmt::fprintf(w, "\t\t\tfor _, d := range values {\n")
    fmt::fprintf(w, "\t\t\t\texpected := tc.combine(tc.cmp1(a, b), tc.cmp2(c, d))\n")
    fmt::fprintf(w, "\t\t\t\tactual := tc.targetFunc(a, b, c, d)\n")
    fmt::fprintf(w, "\t\t\t\tif actual != expected {\n")
    fmt::fprintf(w, "\t\t\t\t\tt.Errorf(\"conditional comparison failed:\\n\"+\n")
    fmt::fprintf(w, "\t\t\t\t\t\t\"  type: %%T\\n\"+\n")
    fmt::fprintf(w, "\t\t\t\t\t\t\"  condition: %%s\\n\"+\n")
    fmt::fprintf(w, "\t\t\t\t\t\t\"  values: a=%%v, b=%%v, c=%%v, d=%%v\\n\"+\n")
    fmt::fprintf(w, "\t\t\t\t\t\t\"  cmp1(a,b)=%%v (%%s)\\n\"+\n")
    fmt::fprintf(w, "\t\t\t\t\t\t\"  cmp2(c,d)=%%v (%%s)\\n\"+\n")
    fmt::fprintf(w, "\t\t\t\t\t\t\"  expected: combine(%%v, %%v)=%%v\\n\"+\n")
    fmt::fprintf(w, "\t\t\t\t\t\t\"  actual: %%v\\n\"+\n")
    fmt::fprintf(w, "\t\t\t\t\t\t\"  logical expression: %%s\",\n")
    fmt::fprintf(w, "\t\t\t\t\t\ta,\n")
    fmt::fprintf(w, "\t\t\t\t\t\ttc.logicalExpr,\n")
    fmt::fprintf(w, "\t\t\t\t\t\ta, b, c, d,\n")
    fmt::fprintf(w, "\t\t\t\t\t\ttc.cmp1(a, b), tc.cmp1Expr,\n")
    fmt::fprintf(w, "\t\t\t\t\t\ttc.cmp2(c, d), tc.cmp2Expr,\n")
    fmt::fprintf(w, "\t\t\t\t\t\ttc.cmp1(a, b), tc.cmp2(c, d), expected,\n")
    fmt::fprintf(w, "\t\t\t\t\t\tactual,\n")
    fmt::fprintf(w, "\t\t\t\t\t\ttc.logicalExpr)\n")
    fmt::fprintf(w, "\t\t\t\t}\n")
    fmt::fprintf(w, "\t\t\t}\n")
    fmt::fprintf(w, "\t\t}\n")
    fmt::fprintf(w, "\t}\n")
    fmt::fprintf(w, "}\n\n")
}

// writeAllTests generates tests for all supported integer types
function write_all_tests(mutable w: &bytes::Buffer) {
    for config in type_configs {
        write_type_specific_test(w, config.type_name, config.base_value)
    }
}

function main() {
    let mutable buffer = &bytes::Buffer {}
    fmt::fprintf(buffer, "// Code generated by conditionalCmpConstGen.go; DO NOT EDIT.\n\n")
    fmt::fprintf(buffer, "package test\n\n")
    fmt::fprintf(buffer, "import \"testing\"\n\n")
    write_type_definitions(buffer)
    generate_test_cases(buffer)
    write_all_tests(buffer)
    let mutable raw_source = buffer.bytes()
    let (mutable formatted_source, mutable err) = format::source(raw_source)
    if err != nil {
        fmt::printf("%s\n", raw_source)
        log::fatal("error formatting generated code: ", err)
    }
    let mutable output_path = "../../conditionalCmpConst_test.go"
    {
        let mutable err_1 = os::write_file(output_path, formatted_source, 0666)
        if err_1 != nil {
            log::fatal("failed to write output file: ", err_1)
        }
    }
    log::printf("Tests successfully generated to %s", output_path)
}
