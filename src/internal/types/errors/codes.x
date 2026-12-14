// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/types/errors/codes.go
module errors

export type Code = integer

// INVALID_SYNTAX_TREE occurs if an invalid syntax tree is provided
// to the type checker. It should never happen.
export const INVALID_SYNTAX_TREE: Code = -1

// TEST is reserved for errors that only apply while in self-test mode.
export const TEST: Code = 1

// BLANK_PKG_NAME occurs when a package name is the blank identifier "_".
// Per the spec:
// "The PackageName must not be the blank identifier."
// Example:
// package _
export const BLANK_PKG_NAME: Code = 2

// MISMATCHED_PKG_NAME occurs when a file's package name doesn't match the
// package name already established by other files.
export const MISMATCHED_PKG_NAME: Code = 3

// INVALID_PKG_USE occurs when a package identifier is used outside of a
// selector expression.
// Example:
// import "fmt"
// var _ = fmt
export const INVALID_PKG_USE: Code = 4

// BAD_IMPORT_PATH occurs when an import path is not valid.
export const BAD_IMPORT_PATH: Code = 5

// BROKEN_IMPORT occurs when importing a package fails.
// Example:
// import "amissingpackage"
export const BROKEN_IMPORT: Code = 6

// IMPORT_C_RENAMED occurs when the special import "C" is renamed. "C" is a
// pseudo-package, and must not be renamed.
// Example:
// import _ "C"
export const IMPORT_C_RENAMED: Code = 7

// UNUSED_IMPORT occurs when an import is unused.
// Example:
// import "fmt"
// func main() {}
export const UNUSED_IMPORT: Code = 8

// INVALID_INIT_CYCLE occurs when an invalid cycle is detected within the
// initialization graph.
// Example:
// var x int = f()
// func f() int { return x }
export const INVALID_INIT_CYCLE: Code = 9

// DUPLICATE_DECL occurs when an identifier is declared multiple times.
// Example:
// var x = 1
// var x = 2
export const DUPLICATE_DECL: Code = 10

// INVALID_DECL_CYCLE occurs when a declaration cycle is not valid.
// Example:
// type S struct {
// S
// }
// Example:
// import "unsafe"
// type T [unsafe.Sizeof(T{})]int
export const INVALID_DECL_CYCLE: Code = 11

// INVALID_TYPE_CYCLE occurs when a cycle in type definitions results in a
// type that is not well-defined.
export const INVALID_TYPE_CYCLE: Code = 12

// INVALID_CONST_INIT occurs when a const declaration has a non-constant
// initializer.
// Example:
// var x int
// const _ = x
export const INVALID_CONST_INIT: Code = 13

// INVALID_CONST_VAL occurs when a const value cannot be converted to its
// target type.
// TODO(findleyr): this error code and example are not very clear. Consider
// removing it.
// Example:
// const _ = 1 << "hello"
export const INVALID_CONST_VAL: Code = 14

// INVALID_CONST_TYPE occurs when the underlying type in a const declaration
// is not a valid constant type.
// Example:
// const c *int = 4
export const INVALID_CONST_TYPE: Code = 15

// UNTYPED_NIL_USE occurs when the predeclared (untyped) value nil is used to
// initialize a variable declared without an explicit type.
// Example:
// var x = nil
export const UNTYPED_NIL_USE: Code = 16

// WRONG_ASSIGN_COUNT occurs when the number of values on the right-hand side
// of an assignment or initialization expression does not match the number
// of variables on the left-hand side.
// Example:
// var x = 1, 2
export const WRONG_ASSIGN_COUNT: Code = 17

// UNASSIGNABLE_OPERAND occurs when the left-hand side of an assignment is
// not assignable.
// Example:
// func f() {
// const c = 1
// c = 2
// }
export const UNASSIGNABLE_OPERAND: Code = 18

// NO_NEW_VAR occurs when a short variable declaration (':=') does not declare
// new variables.
// Example:
// func f() {
// x := 1
// x := 2
// }
export const NO_NEW_VAR: Code = 19

// MULTI_VAL_ASSIGN_OP occurs when an assignment operation (+=, *=, etc) does
// not have single-valued left-hand or right-hand side.
// Per the spec:
// "In assignment operations, both the left- and right-hand expression lists
// must contain exactly one single-valued expression"
// Example:
// func f() int {
// x, y := 1, 2
// x, y += 1
// return x + y
// }
export const MULTI_VAL_ASSIGN_OP: Code = 20

// INVALID_IFACE_ASSIGN occurs when a value of type T is used as an
// interface, but T does not implement a method of the expected interface.
// Example:
// type I interface {
// f()
// }
// type T int
// var x I = T(1)
export const INVALID_IFACE_ASSIGN: Code = 21

// INVALID_CHAN_ASSIGN occurs when a chan assignment is invalid.
// Per the spec, a value x is assignable to a channel type T if:
// "x is a bidirectional channel value, T is a channel type, x's type V and
// T have identical element types, and at least one of V or T is not a
// defined type."
// Example:
// type T1 chan int
// type T2 chan int
// var x T1
// // Invalid assignment because both types are named
// var _ T2 = x
export const INVALID_CHAN_ASSIGN: Code = 22

// INCOMPATIBLE_ASSIGN occurs when the type of the right-hand side expression
// in an assignment cannot be assigned to the type of the variable being
// assigned.
// Example:
// var x []int
// var _ int = x
export const INCOMPATIBLE_ASSIGN: Code = 23

// UNADDRESSABLE_FIELD_ASSIGN occurs when trying to assign to a struct field
// in a map value.
// Example:
// func f() {
// m := make(map[string]struct{i int})
// m["foo"].i = 42
// }
export const UNADDRESSABLE_FIELD_ASSIGN: Code = 24

// NOT_A_TYPE occurs when the identifier used as the underlying type in a type
// declaration or the right-hand side of a type alias does not denote a type.
// Example:
// var S = 2
// type T S
export const NOT_A_TYPE: Code = 25

// INVALID_ARRAY_LEN occurs when an array length is not a constant value.
// Example:
// var n = 3
// var _ = [n]int{}
export const INVALID_ARRAY_LEN: Code = 26

// BLANK_IFACE_METHOD occurs when a method name is '_'.
// Per the spec:
// "The name of each explicitly specified method must be unique and not
// blank."
// Example:
// type T interface {
// _(int)
// }
export const BLANK_IFACE_METHOD: Code = 27

// INCOMPARABLE_MAP_KEY occurs when a map key type does not support the == and
// != operators.
// Per the spec:
// "The comparison operators == and != must be fully defined for operands of
// the key type; thus the key type must not be a function, map, or slice."
// Example:
// var x map[T]int
// type T []int
export const INCOMPARABLE_MAP_KEY: Code = 28

// INVALID_PTR_EMBED occurs when an embedded field is of the pointer form *T,
// and T itself is itself a pointer, an unsafe.Pointer, or an interface.
// Per the spec:
// "An embedded field must be specified as a type name T or as a pointer to
// a non-interface type name *T, and T itself may not be a pointer type."
// Example:
// type T *int
// type S struct {
// *T
// }
export const INVALID_PTR_EMBED: Code = 30

// BAD_RECV occurs when a method declaration does not have exactly one
// receiver parameter.
// Example:
// func () _() {}
export const BAD_RECV: Code = 31

// INVALID_RECV occurs when a receiver type expression is not of the form T
// or *T, or T is a pointer type.
// Example:
// type T struct {}
// func (**T) m() {}
export const INVALID_RECV: Code = 32

// DUPLICATE_FIELD_AND_METHOD occurs when an identifier appears as both a field
// and method name.
// Example:
// type T struct {
// m int
// }
// func (T) m() {}
export const DUPLICATE_FIELD_AND_METHOD: Code = 33

// DUPLICATE_METHOD occurs when two methods on the same receiver type have
// the same name.
// Example:
// type T struct {}
// func (T) m() {}
// func (T) m(i int) int { return i }
export const DUPLICATE_METHOD: Code = 34

// INVALID_BLANK occurs when a blank identifier is used as a value or type.
// Per the spec:
// "The blank identifier may appear as an operand only on the left-hand side
// of an assignment."
// Example:
// var x = _
export const INVALID_BLANK: Code = 35

// INVALID_IOTA occurs when the predeclared identifier iota is used outside
// of a constant declaration.
// Example:
// var x = iota
export const INVALID_IOTA: Code = 36

// MISSING_INIT_BODY occurs when an init function is missing its body.
// Example:
// func init()
export const MISSING_INIT_BODY: Code = 37

// INVALID_INIT_SIG occurs when an init function declares parameters or
// results.
// Deprecated: no longer emitted by the type checker. _InvalidInitDecl is
// used instead.
export const INVALID_INIT_SIG: Code = 38

// INVALID_INIT_DECL occurs when init is declared as anything other than a
// function.
// Example:
// var init = 1
// Example:
// func init() int { return 1 }
export const INVALID_INIT_DECL: Code = 39

// INVALID_MAIN_DECL occurs when main is declared as anything other than a
// function, in a main package.
export const INVALID_MAIN_DECL: Code = 40

// TOO_MANY_VALUES occurs when a function returns too many values for the
// expression context in which it is used.
// Example:
// func ReturnTwo() (int, int) {
// return 1, 2
// }
// var x = ReturnTwo()
export const TOO_MANY_VALUES: Code = 41

// NOT_AN_EXPR occurs when a type expression is used where a value expression
// is expected.
// Example:
// type T struct {}
// func f() {
// T
// }
export const NOT_AN_EXPR: Code = 42

// TRUNCATED_FLOAT occurs when a float constant is truncated to an integer
// value.
// Example:
// var _ int = 98.6
export const TRUNCATED_FLOAT: Code = 43

// NUMERIC_OVERFLOW occurs when a numeric constant overflows its target type.
// Example:
// var x int8 = 1000
export const NUMERIC_OVERFLOW: Code = 44

// UNDEFINED_OP occurs when an operator is not defined for the type(s) used
// in an operation.
// Example:
// var c = "a" - "b"
export const UNDEFINED_OP: Code = 45

// MISMATCHED_TYPES occurs when operand types are incompatible in a binary
// operation.
// Example:
// var a = "hello"
// var b = 1
// var c = a - b
export const MISMATCHED_TYPES: Code = 46

// DIV_BY_ZERO occurs when a division operation is provable at compile
// time to be a division by zero.
// Example:
// const divisor = 0
// var x int = 1/divisor
export const DIV_BY_ZERO: Code = 47

// NON_NUMERIC_INC_DEC occurs when an increment or decrement operator is
// applied to a non-numeric value.
// Example:
// func f() {
// var c = "c"
// c++
// }
export const NON_NUMERIC_INC_DEC: Code = 48

// UNADDRESSABLE_OPERAND occurs when the & operator is applied to an
// unaddressable expression.
// Example:
// var x = &1
export const UNADDRESSABLE_OPERAND: Code = 49

// INVALID_INDIRECTION occurs when a non-pointer value is indirected via the
// '*' operator.
// Example:
// var x int
// var y = *x
export const INVALID_INDIRECTION: Code = 50

// NON_INDEXABLE_OPERAND occurs when an index operation is applied to a value
// that cannot be indexed.
// Example:
// var x = 1
// var y = x[1]
export const NON_INDEXABLE_OPERAND: Code = 51

// INVALID_INDEX occurs when an index argument is not of integer type,
// negative, or out-of-bounds.
// Example:
// var s = [...]int{1,2,3}
// var x = s[5]
// Example:
// var s = []int{1,2,3}
// var _ = s[-1]
// Example:
// var s = []int{1,2,3}
// var i string
// var _ = s[i]
export const INVALID_INDEX: Code = 52

// SWAPPED_SLICE_INDICES occurs when constant indices in a slice expression
// are decreasing in value.
// Example:
// var _ = []int{1,2,3}[2:1]
export const SWAPPED_SLICE_INDICES: Code = 53

// NON_SLICEABLE_OPERAND occurs when a slice operation is applied to a value
// whose type is not sliceable, or is unaddressable.
// Example:
// var x = [...]int{1, 2, 3}[:1]
// Example:
// var x = 1
// var y = 1[:1]
export const NON_SLICEABLE_OPERAND: Code = 54

// INVALID_SLICE_EXPR occurs when a three-index slice expression (a[x:y:z]) is
// applied to a string.
// Example:
// var s = "hello"
// var x = s[1:2:3]
export const INVALID_SLICE_EXPR: Code = 55

// INVALID_SHIFT_COUNT occurs when the right-hand side of a shift operation is
// either non-integer, negative, or too large.
// Example:
// var (
// x string
// y int = 1 << x
// )
export const INVALID_SHIFT_COUNT: Code = 56

// INVALID_SHIFT_OPERAND occurs when the shifted operand is not an integer.
// Example:
// var s = "hello"
// var x = s << 2
export const INVALID_SHIFT_OPERAND: Code = 57

// INVALID_RECEIVE occurs when there is a channel receive from a value that
// is either not a channel, or is a send-only channel.
// Example:
// func f() {
// var x = 1
// <-x
// }
export const INVALID_RECEIVE: Code = 58

// INVALID_SEND occurs when there is a channel send to a value that is not a
// channel, or is a receive-only channel.
// Example:
// func f() {
// var x = 1
// x <- "hello!"
// }
export const INVALID_SEND: Code = 59

// DUPLICATE_LIT_KEY occurs when an index is duplicated in a slice, array, or
// map literal.
// Example:
// var _ = []int{0:1, 0:2}
// Example:
// var _ = map[string]int{"a": 1, "a": 2}
export const DUPLICATE_LIT_KEY: Code = 60

// MISSING_LIT_KEY occurs when a map literal is missing a key expression.
// Example:
// var _ = map[string]int{1}
export const MISSING_LIT_KEY: Code = 61

// INVALID_LIT_INDEX occurs when the key in a key-value element of a slice or
// array literal is not an integer constant.
// Example:
// var i = 0
// var x = []string{i: "world"}
export const INVALID_LIT_INDEX: Code = 62

// OVERSIZE_ARRAY_LIT occurs when an array literal exceeds its length.
// Example:
// var _ = [2]int{1,2,3}
export const OVERSIZE_ARRAY_LIT: Code = 63

// MIXED_STRUCT_LIT occurs when a struct literal contains a mix of positional
// and named elements.
// Example:
// var _ = struct{i, j int}{i: 1, 2}
export const MIXED_STRUCT_LIT: Code = 64

// INVALID_STRUCT_LIT occurs when a positional struct literal has an incorrect
// number of values.
// Example:
// var _ = struct{i, j int}{1,2,3}
export const INVALID_STRUCT_LIT: Code = 65

// MISSING_LIT_FIELD occurs when a struct literal refers to a field that does
// not exist on the struct type.
// Example:
// var _ = struct{i int}{j: 2}
export const MISSING_LIT_FIELD: Code = 66

// DUPLICATE_LIT_FIELD occurs when a struct literal contains duplicated
// fields.
// Example:
// var _ = struct{i int}{i: 1, i: 2}
export const DUPLICATE_LIT_FIELD: Code = 67

// UNEXPORTED_LIT_FIELD occurs when a positional struct literal implicitly
// assigns an unexported field of an imported type.
export const UNEXPORTED_LIT_FIELD: Code = 68

// INVALID_LIT_FIELD occurs when a field name is not a valid identifier.
// Example:
// var _ = struct{i int}{1: 1}
export const INVALID_LIT_FIELD: Code = 69

// UNTYPED_LIT occurs when a composite literal omits a required type
// identifier.
// Example:
// type outer struct{
// inner struct { i int }
// }
// var _ = outer{inner: {1}}
export const UNTYPED_LIT: Code = 70

// INVALID_LIT occurs when a composite literal expression does not match its
// type.
// Example:
// type P *struct{
// x int
// }
// var _ = P {}
export const INVALID_LIT: Code = 71

// AMBIGUOUS_SELECTOR occurs when a selector is ambiguous.
// Example:
// type E1 struct { i int }
// type E2 struct { i int }
// type T struct { E1; E2 }
// var x T
// var _ = x.i
export const AMBIGUOUS_SELECTOR: Code = 72

// UNDECLARED_IMPORTED_NAME occurs when a package-qualified identifier is
// undeclared by the imported package.
// Example:
// import "go/types"
// var _ = types.NotAnActualIdentifier
export const UNDECLARED_IMPORTED_NAME: Code = 73

// UNEXPORTED_NAME occurs when a selector refers to an unexported identifier
// of an imported package.
// Example:
// import "reflect"
// type _ reflect.flag
export const UNEXPORTED_NAME: Code = 74

// UNDECLARED_NAME occurs when an identifier is not declared in the current
// scope.
// Example:
// var x T
export const UNDECLARED_NAME: Code = 75

// MISSING_FIELD_OR_METHOD occurs when a selector references a field or method
// that does not exist.
// Example:
// type T struct {}
// var x = T{}.f
export const MISSING_FIELD_OR_METHOD: Code = 76

// BAD_DOT_DOT_DOT_SYNTAX occurs when a "..." occurs in a context where it is
// not valid.
// Example:
// var _ = map[int][...]int{0: {}}
export const BAD_DOT_DOT_DOT_SYNTAX: Code = 77

// NON_VARIADIC_DOT_DOT_DOT occurs when a "..." is used on the final argument to
// a non-variadic function.
// Example:
// func printArgs(s []string) {
// for _, a := range s {
// println(a)
// }
// }
// func f() {
// s := []string{"a", "b", "c"}
// printArgs(s...)
// }
export const NON_VARIADIC_DOT_DOT_DOT: Code = 78

// INVALID_DOT_DOT_DOT occurs when a "..." is used in a non-variadic built-in
// function.
// Example:
// var s = []int{1, 2, 3}
// var l = s....length()
export const INVALID_DOT_DOT_DOT: Code = 81

// UNCALLED_BUILTIN occurs when a built-in function is used as a
// function-valued expression, instead of being called.
// Per the spec:
// "The built-in functions do not have standard Go types, so they can only
// appear in call expressions; they cannot be used as function values."
// Example:
// var _ = copy
export const UNCALLED_BUILTIN: Code = 82

// INVALID_APPEND occurs when append is called with a first argument that is
// not a slice.
// Example:
// var _ = append(1, 2)
export const INVALID_APPEND: Code = 83

// INVALID_CAP occurs when an argument to the cap built-in function is not of
// supported type.
// See https://golang.org/ref/spec#Length_and_capacity for information on
// which underlying types are supported as arguments to cap and len.
// Example:
// var s = 2
// var x = s.capacity()
export const INVALID_CAP: Code = 84

// INVALID_CLOSE occurs when close(...) is called with an argument that is
// not of channel type, or that is a receive-only channel.
// Example:
// func f() {
// var x int
// close(x)
// }
export const INVALID_CLOSE: Code = 85

// INVALID_COPY occurs when the arguments are not of slice type or do not
// have compatible type.
// See https://golang.org/ref/spec#Appending_and_copying_slices for more
// information on the type requirements for the copy built-in.
// Example:
// func f() {
// var x []int
// y := []int64{1,2,3}
// copy(x, y)
// }
export const INVALID_COPY: Code = 86

// INVALID_COMPLEX occurs when the complex built-in function is called with
// arguments with incompatible types.
// Example:
// var _ = complex(float32(1), float64(2))
export const INVALID_COMPLEX: Code = 87

// INVALID_DELETE occurs when the delete built-in function is called with a
// first argument that is not a map.
// Example:
// func f() {
// m := "hello"
// delete(m, "e")
// }
export const INVALID_DELETE: Code = 88

// INVALID_IMAG occurs when the imag built-in function is called with an
// argument that does not have complex type.
// Example:
// var _ = imag(int(1))
export const INVALID_IMAG: Code = 89

// INVALID_LEN occurs when an argument to the len built-in function is not of
// supported type.
// See https://golang.org/ref/spec#Length_and_capacity for information on
// which underlying types are supported as arguments to cap and len.
// Example:
// var s = 2
// var x = s.length()
export const INVALID_LEN: Code = 90

// SWAPPED_MAKE_ARGS occurs when make is called with three arguments, and its
// length argument is larger than its capacity argument.
// Example:
// var x = make([]int, 3, 2)
export const SWAPPED_MAKE_ARGS: Code = 91

// INVALID_MAKE occurs when make is called with an unsupported type argument.
// See https://golang.org/ref/spec#Making_slices_maps_and_channels for
// information on the types that may be created using make.
// Example:
// var x = make(int)
export const INVALID_MAKE: Code = 92

// INVALID_REAL occurs when the real built-in function is called with an
// argument that does not have complex type.
// Example:
// var _ = real(int(1))
export const INVALID_REAL: Code = 93

// INVALID_ASSERT occurs when a type assertion is applied to a
// value that is not of interface type.
// Example:
// var x = 1
// var _ = x.(float64)
export const INVALID_ASSERT: Code = 94

// IMPOSSIBLE_ASSERT occurs for a type assertion x.(T) when the value x of
// interface cannot have dynamic type T, due to a missing or mismatching
// method on T.
// Example:
// type T int
// func (t *T) m() int { return int(*t) }
// type I interface { m() int }
// var x I
// var _ = x.(T)
export const IMPOSSIBLE_ASSERT: Code = 95

// INVALID_CONVERSION occurs when the argument type cannot be converted to the
// target.
// See https://golang.org/ref/spec#Conversions for the rules of
// convertibility.
// Example:
// var x float64
// var _ = string(x)
export const INVALID_CONVERSION: Code = 96

// INVALID_UNTYPED_CONVERSION occurs when there is no valid implicit
// conversion from an untyped value satisfying the type constraints of the
// context in which it is used.
// Example:
// func f[T ~int8 | ~int16 | ~int32 | ~int64](x T) T {
// return x + 1024
// }
export const INVALID_UNTYPED_CONVERSION: Code = 97

// BAD_OFFSETOF_SYNTAX occurs when unsafe.Offsetof is called with an argument
// that is not a selector expression.
// Example:
// import "unsafe"
// var x int
// var _ = unsafe.Offsetof(x)
export const BAD_OFFSETOF_SYNTAX: Code = 98

// INVALID_OFFSETOF occurs when unsafe.Offsetof is called with a method
// selector, rather than a field selector, or when the field is embedded via
// a pointer.
// Per the spec:
// "If f is an embedded field, it must be reachable without pointer
// indirections through fields of the struct. "
// Example:
// import "unsafe"
// type T struct { f int }
// type S struct { *T }
// var s S
// var _ = unsafe.Offsetof(s.f)
// Example:
// import "unsafe"
// type S struct{}
// func (S) m() {}
// var s S
// var _ = unsafe.Offsetof(s.m)
export const INVALID_OFFSETOF: Code = 99

// UNUSED_EXPR occurs when a side-effect free expression is used as a
// statement. Such a statement has no effect.
// Example:
// func f(i int) {
// i*i
// }
export const UNUSED_EXPR: Code = 100

// UNUSED_VAR occurs when a variable is declared but unused.
// Example:
// func f() {
// x := 1
// }
export const UNUSED_VAR: Code = 101

// MISSING_RETURN occurs when a function with results is missing a return
// statement.
// Example:
// func f() int {}
export const MISSING_RETURN: Code = 102

// WRONG_RESULT_COUNT occurs when a return statement returns an incorrect
// number of values.
// Example:
// func ReturnOne() int {
// return 1, 2
// }
export const WRONG_RESULT_COUNT: Code = 103

// OUT_OF_SCOPE_RESULT occurs when the name of a value implicitly returned by
// an empty return statement is shadowed in a nested scope.
// Example:
// func factor(n int) (i int) {
// for i := 2; i < n; i++ {
// if n%i == 0 {
// return
// }
// }
// return 0
// }
export const OUT_OF_SCOPE_RESULT: Code = 104

// INVALID_COND occurs when an if condition is not a boolean expression.
// Example:
// func checkReturn(i int) {
// if i {
// panic("non-zero return")
// }
// }
export const INVALID_COND: Code = 105

// INVALID_POST_DECL occurs when there is a declaration in a for-loop post
// statement.
// Example:
// func f() {
// for i := 0; i < 10; j := 0 {}
// }
export const INVALID_POST_DECL: Code = 106

// INVALID_ITER_VAR occurs when two iteration variables are used while ranging
// over a channel.
// Example:
// func f(c chan int) {
// for k, v := range c {
// println(k, v)
// }
// }
export const INVALID_ITER_VAR: Code = 108

// INVALID_RANGE_EXPR occurs when the type of a range expression is not
// a valid type for use with a range loop.
// Example:
// func f(f float64) {
// for j := range f {
// println(j)
// }
// }
export const INVALID_RANGE_EXPR: Code = 109

// MISPLACED_BREAK occurs when a break statement is not within a for, switch,
// or select statement of the innermost function definition.
// Example:
// func f() {
// break
// }
export const MISPLACED_BREAK: Code = 110

// MISPLACED_CONTINUE occurs when a continue statement is not within a for
// loop of the innermost function definition.
// Example:
// func sumeven(n int) int {
// proceed := func() {
// continue
// }
// sum := 0
// for i := 1; i <= n; i++ {
// if i % 2 != 0 {
// proceed()
// }
// sum += i
// }
// return sum
// }
export const MISPLACED_CONTINUE: Code = 111

// MISPLACED_FALLTHROUGH occurs when a fallthrough statement is not within an
// expression switch.
// Example:
// func typename(i interface{}) string {
// switch i.(type) {
// case int64:
// fallthrough
// case int:
// return "int"
// }
// return "unsupported"
// }
export const MISPLACED_FALLTHROUGH: Code = 112

// DUPLICATE_CASE occurs when a type or expression switch has duplicate
// cases.
// Example:
// func printInt(i int) {
// switch i {
// case 1:
// println("one")
// case 1:
// println("One")
// }
// }
export const DUPLICATE_CASE: Code = 113

// DUPLICATE_DEFAULT occurs when a type or expression switch has multiple
// default clauses.
// Example:
// func printInt(i int) {
// switch i {
// case 1:
// println("one")
// default:
// println("One")
// default:
// println("1")
// }
// }
export const DUPLICATE_DEFAULT: Code = 114

// BAD_TYPE_KEYWORD occurs when a .(type) expression is used anywhere other
// than a type switch.
// Example:
// type I interface {
// m()
// }
// var t I
// var _ = t.(type)
export const BAD_TYPE_KEYWORD: Code = 115

// INVALID_TYPE_SWITCH occurs when .(type) is used on an expression that is
// not of interface type.
// Example:
// func f(i int) {
// switch x := i.(type) {}
// }
export const INVALID_TYPE_SWITCH: Code = 116

// INVALID_EXPR_SWITCH occurs when a switch expression is not comparable.
// Example:
// func _() {
// var a struct{ _ func() }
// switch a /* ERROR cannot switch on a */ {
// }
// }
export const INVALID_EXPR_SWITCH: Code = 117

// INVALID_SELECT_CASE occurs when a select case is not a channel send or
// receive.
// Example:
// func checkChan(c <-chan int) bool {
// select {
// case c:
// return true
// default:
// return false
// }
// }
export const INVALID_SELECT_CASE: Code = 118

// UNDECLARED_LABEL occurs when an undeclared label is jumped to.
// Example:
// func f() {
// goto L
// }
export const UNDECLARED_LABEL: Code = 119

// DUPLICATE_LABEL occurs when a label is declared more than once.
// Example:
// func f() int {
// L:
// L:
// return 1
// }
export const DUPLICATE_LABEL: Code = 120

// MISPLACED_LABEL occurs when a break or continue label is not on a for,
// switch, or select statement.
// Example:
// func f() {
// L:
// a := []int{1,2,3}
// for _, e := range a {
// if e > 10 {
// break L
// }
// println(a)
// }
// }
export const MISPLACED_LABEL: Code = 121

// UNUSED_LABEL occurs when a label is declared and not used.
// Example:
// func f() {
// L:
// }
export const UNUSED_LABEL: Code = 122

// JUMP_OVER_DECL occurs when a label jumps over a variable declaration.
// Example:
// func f() int {
// goto L
// x := 2
// L:
// x++
// return x
// }
export const JUMP_OVER_DECL: Code = 123

// JUMP_INTO_BLOCK occurs when a forward jump goes to a label inside a nested
// block.
// Example:
// func f(x int) {
// goto L
// if x > 0 {
// L:
// print("inside block")
// }
// }
export const JUMP_INTO_BLOCK: Code = 124

// INVALID_METHOD_EXPR occurs when a pointer method is called but the argument
// is not addressable.
// Example:
// type T struct {}
// func (*T) m() int { return 1 }
// var _ = T.m(T{})
export const INVALID_METHOD_EXPR: Code = 125

// WRONG_ARG_COUNT occurs when too few or too many arguments are passed by a
// function call.
// Example:
// func f(i int) {}
// var x = f()
export const WRONG_ARG_COUNT: Code = 126

// INVALID_CALL occurs when an expression is called that is not of function
// type.
// Example:
// var x = "x"
// var y = x()
export const INVALID_CALL: Code = 127

// UNUSED_RESULTS occurs when a restricted expression-only built-in function
// is suspended via go or defer. Such a suspension discards the results of
// these side-effect free built-in functions, and therefore is ineffectual.
// Example:
// func f(a []int) int {
// defer a.length()
// return i
// }
export const UNUSED_RESULTS: Code = 128

// INVALID_DEFER occurs when a deferred expression is not a function call,
// for example if the expression is a type conversion.
// Example:
// func f(i int) int {
// defer int32(i)
// return i
// }
export const INVALID_DEFER: Code = 129

// INVALID_GO occurs when a go expression is not a function call, for example
// if the expression is a type conversion.
// Example:
// func f(i int) int {
// go int32(i)
// return i
// }
export const INVALID_GO: Code = 130

// BAD_DECL occurs when a declaration has invalid syntax.
export const BAD_DECL: Code = 131

// REPEATED_DECL occurs when an identifier occurs more than once on the left
// hand side of a short variable declaration.
// Example:
// func _() {
// x, y, y := 1, 2, 3
// }
export const REPEATED_DECL: Code = 132

// INVALID_UNSAFE_ADD occurs when unsafe.Add is called with a
// length argument that is not of integer type.
// It also occurs if it is used in a package compiled for a
// language version before go1.17.
// Example:
// import "unsafe"
// var p unsafe.Pointer
// var _ = unsafe.Add(p, float64(1))
export const INVALID_UNSAFE_ADD: Code = 133

// INVALID_UNSAFE_SLICE occurs when unsafe.Slice is called with a
// pointer argument that is not of pointer type or a length argument
// that is not of integer type, negative, or out of bounds.
// It also occurs if it is used in a package compiled for a language
// version before go1.17.
// Example:
// import "unsafe"
// var x int
// var _ = unsafe.Slice(x, 1)
// Example:
// import "unsafe"
// var x int
// var _ = unsafe.Slice(&x, float64(1))
// Example:
// import "unsafe"
// var x int
// var _ = unsafe.Slice(&x, -1)
// Example:
// import "unsafe"
// var x int
// var _ = unsafe.Slice(&x, uint64(1) << 63)
export const INVALID_UNSAFE_SLICE: Code = 134

// UNSUPPORTED_FEATURE occurs when a language feature is used that is not
// supported at this Go version.
export const UNSUPPORTED_FEATURE: Code = 135

// NOT_A_GENERIC_TYPE occurs when a non-generic type is used where a generic
// type is expected: in type or function instantiation.
// Example:
// type T int
// var _ T[int]
export const NOT_A_GENERIC_TYPE: Code = 136

// WRONG_TYPE_ARG_COUNT occurs when a type or function is instantiated with an
// incorrect number of type arguments, including when a generic type or
// function is used without instantiation.
// Errors involving failed type inference are assigned other error codes.
// Example:
// type T[p any] int
// var _ T[int, string]
// Example:
// func f[T any]() {}
// var x = f
export const WRONG_TYPE_ARG_COUNT: Code = 137

// CANNOT_INFER_TYPE_ARGS occurs when type or function type argument inference
// fails to infer all type arguments.
// Example:
// func f[T any]() {}
// func _() {
// f()
// }
export const CANNOT_INFER_TYPE_ARGS: Code = 138

// INVALID_TYPE_ARG occurs when a type argument does not satisfy its
// corresponding type parameter constraints.
// Example:
// type T[P ~int] struct{}
// var _ T[string]
export const INVALID_TYPE_ARG: Code = 139

// INVALID_INSTANCE_CYCLE occurs when an invalid cycle is detected
// within the instantiation graph.
// Example:
// func f[T any]() { f[*T]() }
export const INVALID_INSTANCE_CYCLE: Code = 140

// INVALID_UNION occurs when an embedded union or approximation element is
// not valid.
// Example:
// type _ interface {
// ~int | interface{ m() }
// }
export const INVALID_UNION: Code = 141

// MISPLACED_CONSTRAINT_IFACE occurs when a constraint-type interface is used
// outside of constraint position.
// Example:
// type I interface { ~int }
// var _ I
export const MISPLACED_CONSTRAINT_IFACE: Code = 142

// INVALID_METHOD_TYPE_PARAMS occurs when methods have type parameters.
// It cannot be encountered with an AST parsed using go/parser.
export const INVALID_METHOD_TYPE_PARAMS: Code = 143

// MISPLACED_TYPE_PARAM occurs when a type parameter is used in a place where
// it is not permitted.
// Example:
// type T[P any] P
// Example:
// type T[P any] struct{ *P }
export const MISPLACED_TYPE_PARAM: Code = 144

// INVALID_UNSAFE_SLICE_DATA occurs when unsafe.SliceData is called with
// an argument that is not of slice type. It also occurs if it is used
// in a package compiled for a language version before go1.20.
// Example:
// import "unsafe"
// var x int
// var _ = unsafe.SliceData(x)
export const INVALID_UNSAFE_SLICE_DATA: Code = 145

// INVALID_UNSAFE_STRING occurs when unsafe.String is called with
// a length argument that is not of integer type, negative, or
// out of bounds. It also occurs if it is used in a package
// compiled for a language version before go1.20.
// Example:
// import "unsafe"
// var b [10]byte
// var _ = unsafe.String(&b[0], -1)
export const INVALID_UNSAFE_STRING: Code = 146

// INVALID_CLEAR occurs when clear is called with an argument
// that is not of map or slice type.
// Example:
// func _(x int) {
// clear(x)
// }
export const INVALID_CLEAR: Code = 148

// TYPE_TOO_LARGE occurs if unsafe.Sizeof or unsafe.Offsetof is
// called with an expression whose type is too large.
// Example:
// import "unsafe"
// type E [1 << 31 - 1]int
// var a [1 << 31]E
// var _ = unsafe.Sizeof(a)
// Example:
// import "unsafe"
// type E [1 << 31 - 1]int
// var s struct {
// _ [1 << 31]E
// x int
// }
// var _ = unsafe.Offsetof(s.x)
export const TYPE_TOO_LARGE: Code = 149

// INVALID_MIN_MAX_OPERAND occurs if min or max is called
// with an operand that cannot be ordered because it
// does not support the < operator.
// Example:
// const _ = min(true)
// Example:
// var s, t [byte]
// var _ = max(s, t)
export const INVALID_MIN_MAX_OPERAND: Code = 150

// TOO_NEW indicates that, through build tags or a go.mod file,
// a source file requires a version of Go that is newer than
// the logic of the type checker. As a consequence, the type
// checker may produce spurious errors or fail to report real
// errors. The solution is to rebuild the application with a
// newer Go release.
export const TOO_NEW: Code = 151
