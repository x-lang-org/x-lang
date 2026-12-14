// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package flag implements command-line flag parsing.
// 
// # Usage
// 
// Define flags using [flag.String], [Bool], [Int], etc.
// 
// This declares an integer flag, -n, stored in the pointer nFlag, with type *int:
// 
// import "flag"
// var nFlag = flag.Int("n", 1234, "help message for flag n")
// 
// If you like, you can bind the flag to a variable using the Var() functions.
// 
// var flagvar int
// func init() {
// flag.IntVar(&flagvar, "flagname", 1234, "help message for flagname")
// }
// 
// Or you can create custom flags that satisfy the Value interface (with
// pointer receivers) and couple them to flag parsing by
// 
// flag.Var(&flagVal, "name", "help message for flagname")
// 
// For such flags, the default value is just the initial value of the variable.
// 
// After all flags are defined, call
// 
// flag.Parse()
// 
// to parse the command line into the defined flags.
// 
// Flags may then be used directly. If you're using the flags themselves,
// they are all pointers; if you bind to variables, they're values.
// 
// fmt.Println("ip has value ", *ip)
// fmt.Println("flagvar has value ", flagvar)
// 
// After parsing, the arguments following the flags are available as the
// slice [flag.Args] or individually as [flag.Arg](i).
// The arguments are indexed from 0 through [flag.NArg]-1.
// 
// # Command line flag syntax
// 
// The following forms are permitted:
// 
// -flag
// --flag   // double dashes are also permitted
// -flag=x
// -flag x  // non-boolean flags only
// 
// One or two dashes may be used; they are equivalent.
// The last form is not permitted for boolean flags because the
// meaning of the command
// 
// cmd -x *
// 
// where * is a Unix shell wildcard, will change if there is a file
// called 0, false, etc. You must use the -flag=false form to turn
// off a boolean flag.
// 
// Flag parsing stops just before the first non-flag argument
// ("-" is a non-flag argument) or after the terminator "--".
// 
// Integer flags accept 1234, 0664, 0x1234 and may be negative.
// Boolean flags may be:
// 
// 1, 0, t, f, T, F, true, false, TRUE, FALSE, True, False
// 
// Duration flags accept any input valid for time.ParseDuration.
// 
// The default set of command-line flags is controlled by
// top-level functions.  The [FlagSet] type allows one to define
// independent sets of flags, such as to implement subcommands
// in a command-line interface. The methods of [FlagSet] are
// analogous to the top-level functions for the command-line
// flag set.
// 

// Translated from go1.27.5 src/flag/flag.go
module flag

import encoding
import errors
import fmt
import io
import os
import reflect
import runtime
import slices
import strconv
import strings
import time

// err_help is the error returned if the -help or -h flag is invoked
// but no such flag is defined.
export let err_help = errors::new("flag: help requested")

// err_parse is returned by Set if a flag's value fails to parse, such as with an invalid integer for Int.
// It then gets wrapped through failf to provide more information.
let err_parse = errors::new("parse error")

// err_range is returned by Set if a flag's value is out of range.
// It then gets wrapped through failf to provide more information.
let err_range = errors::new("value out of range")

function num_error(err: Error) -> Error {
    let (ne, ok) = try_as<&strconv::NumError>(err)
    if not ok {
        return err
    }
    if ne.err == strconv::err_syntax {
        return err_parse
    }
    if ne.err == strconv::err_range {
        return err_range
    }
    return err
}

// -- bool Value
type BoolValue = boolean

function new_bool_value(val: boolean, mutable p: &boolean) -> &BoolValue {
    *p = val
    return p as &BoolValue
}

export function (mutable b: &BoolValue).set(s: string) -> Error {
    let (v, mutable err) = strconv::parse_bool(s)
    if err != nil {
        err = err_parse
    }
    *b = v as BoolValue
    return err
}

export function (b: &BoolValue).get() -> any {
    return (*b) as boolean
}

export function (b: &BoolValue).string() -> string {
    return strconv::format_bool((*b) as boolean)
}

export function (b: &BoolValue).is_bool_flag() -> boolean {
    return true
}

// optional interface to indicate boolean flags that can be
// supplied without "=value" text
interface BoolFlag extends Value {
    function is_bool_flag() -> boolean
}

// -- int Value
type IntValue = integer

function new_int_value(val: integer, mutable p: &integer) -> &IntValue {
    *p = val
    return p as &IntValue
}

export function (mutable i: &IntValue).set(s: string) -> Error {
    let (v, mutable err) = strconv::parse_int(s, 0, strconv::INT_SIZE)
    if err != nil {
        err = num_error(err)
    }
    *i = v as IntValue
    return err
}

export function (i: &IntValue).get() -> any {
    return (*i) as integer
}

export function (i: &IntValue).string() -> string {
    return strconv::itoa((*i) as integer)
}

// -- int64 Value
type Int64Value = int64

function new_int64_value(val: int64, mutable p: &int64) -> &Int64Value {
    *p = val
    return p as &Int64Value
}

export function (mutable i: &Int64Value).set(s: string) -> Error {
    let (v, mutable err) = strconv::parse_int(s, 0, 64)
    if err != nil {
        err = num_error(err)
    }
    *i = v as Int64Value
    return err
}

export function (i: &Int64Value).get() -> any {
    return (*i) as int64
}

export function (i: &Int64Value).string() -> string {
    return strconv::format_int((*i) as int64, 10)
}

// -- uint Value
type UintValue = uint

function new_uint_value(val: uint, mutable p: &uint) -> &UintValue {
    *p = val
    return p as &UintValue
}

export function (mutable i: &UintValue).set(s: string) -> Error {
    let (v, mutable err) = strconv::parse_uint(s, 0, strconv::INT_SIZE)
    if err != nil {
        err = num_error(err)
    }
    *i = v as UintValue
    return err
}

export function (i: &UintValue).get() -> any {
    return (*i) as uint
}

export function (i: &UintValue).string() -> string {
    return strconv::format_uint((*i) as uint64, 10)
}

// -- uint64 Value
type Uint64Value = uint64

function new_uint64_value(val: uint64, mutable p: &uint64) -> &Uint64Value {
    *p = val
    return p as &Uint64Value
}

export function (mutable i: &Uint64Value).set(s: string) -> Error {
    let (v, mutable err) = strconv::parse_uint(s, 0, 64)
    if err != nil {
        err = num_error(err)
    }
    *i = v as Uint64Value
    return err
}

export function (i: &Uint64Value).get() -> any {
    return (*i) as uint64
}

export function (i: &Uint64Value).string() -> string {
    return strconv::format_uint((*i) as uint64, 10)
}

// -- string Value
type StringValue = string

function new_string_value(val: string, mutable p: &string) -> &StringValue {
    *p = val
    return p as &StringValue
}

export function (mutable s: &StringValue).set(val: string) -> Error {
    *s = val as StringValue
    return nil
}

export function (s: &StringValue).get() -> any {
    return (*s) as string
}

export function (s: &StringValue).string() -> string {
    return (*s) as string
}

// -- float64 Value
type Float64Value = float

function new_float64_value(val: float, mutable p: &float) -> &Float64Value {
    *p = val
    return p as &Float64Value
}

export function (mutable f: &Float64Value).set(s: string) -> Error {
    let (v, mutable err) = strconv::parse_float(s, 64)
    if err != nil {
        err = num_error(err)
    }
    *f = v as Float64Value
    return err
}

export function (f: &Float64Value).get() -> any {
    return (*f) as float
}

export function (f: &Float64Value).string() -> string {
    return strconv::format_float((*f) as float, 'g', -1, 64)
}

// -- time.Duration Value
type DurationValue = time::Duration

function new_duration_value(val: time::Duration, mutable p: &time::Duration) -> &DurationValue {
    *p = val
    return p as &DurationValue
}

export function (mutable d: &DurationValue).set(s: string) -> Error {
    let (v, mutable err) = time::parse_duration(s)
    if err != nil {
        err = err_parse
    }
    *d = v as DurationValue
    return err
}

export function (d: &DurationValue).get() -> any {
    return (*d) as time::Duration
}

export function (d: &DurationValue).string() -> string {
    return (d as &time::Duration).string()
}

// -- encoding.TextUnmarshaler Value
struct TextValue {
    p: encoding::TextUnmarshaler,
}

function new_text_value(val: encoding::TextMarshaler, p: encoding::TextUnmarshaler) -> TextValue {
    let ptr_val = reflect::value_of(p)
    if ptr_val.kind() != reflect::PTR {
        panic("variable value type must be a pointer")
    }
    let mutable def_val = reflect::value_of(val)
    if def_val.kind() == reflect::PTR {
        def_val = def_val.elem()
    }
    if def_val.type() != ptr_val.type().elem() {
        panic(fmt::sprintf("default type does not match variable type: %v != %v", def_val.type(), ptr_val.type().elem()))
    }
    ptr_val.elem().set(def_val)
    return TextValue { p: p }
}

export function (v: TextValue).set(s: string) -> Error {
    return v.p.unmarshal_text(s as [byte])
}

export function (v: TextValue).get() -> any {
    return v.p
}

export function (v: TextValue).string() -> string {
    {
        let (m, ok) = try_as<encoding::TextMarshaler>(v.p)
        if ok {
            {
                let (b, err) = m.marshal_text()
                if err == nil {
                    return b as string
                }
            }
        }
    }
    return ""
}

// -- func Value
type FuncValue = (string) -> Error

export function (f: FuncValue).set(s: string) -> Error {
    return f(s)
}

export function (f: FuncValue).string() -> string {
    return ""
}

// -- boolFunc Value
type BoolFuncValue = (string) -> Error

export function (f: BoolFuncValue).set(s: string) -> Error {
    return f(s)
}

export function (f: BoolFuncValue).string() -> string {
    return ""
}

export function (f: BoolFuncValue).is_bool_flag() -> boolean {
    return true
}

// Value is the interface to the dynamic value stored in a flag.
// (The default value is represented as a string.)
// If a Value has an IsBoolFlag() bool method returning true,
// the command-line parser makes -name equivalent to -name=true
// rather than using the next command-line argument.
// Set is called once, in command line order, for each flag present.
// The flag package may call the `string_val` method with a zero-valued receiver,
// such as a nil pointer.
export interface Value {
    function string() -> string
    function set(_: string) -> Error
}

// Getter is an interface that allows the contents of a `Value` to be retrieved.
// It wraps the `Value` interface, rather than being part of it, because it
// appeared after Go 1 and its compatibility rules. All `Value` types provided
// by this package satisfy the `Getter` interface, except the type used by `func`.
export interface Getter extends Value {
    function get() -> any
}

// ErrorHandling defines how `FlagSet.parse` behaves if the parse fails.
export type ErrorHandling = integer

export const CONTINUE_ON_ERROR: ErrorHandling = 0

export const EXIT_ON_ERROR: ErrorHandling = 1

export const PANIC_ON_ERROR: ErrorHandling = 2

// A FlagSet represents a set of defined flags. The zero value of a FlagSet
// has no name and has `CONTINUE_ON_ERROR` error handling.
// `Flag` names must be unique within a FlagSet. An attempt to define a flag whose
// name is already in use will cause a panic.
export struct FlagSet {
    export usage: () -> unit,
    name_field: string,
    parsed_field: boolean,
    actual: {string: &Flag},
    formal: {string: &Flag},
    args_field: [string],
    error_handling_field: ErrorHandling,
    output_field: io::Writer,
    undef: {string: string},
}

// A Flag represents the state of a flag.
export struct Flag {
    export name: string,
    export usage: string,
    export value: Value,
    export def_value: string,
}

// sort_flags returns the flags as a slice in lexicographical sorted order.
function sort_flags(flags: {string: &Flag}) -> [&Flag] {
    let mutable result = ([&Flag])::with_length(flags.length())
    let mutable i = 0
    for f in flags.values() {
        result[i] = f
        i += 1
    }
    slices::sort_func(result, function(a: &Flag, b: &Flag) -> integer {
        return strings::compare(a.name, b.name)
    })
    return result
}

// FlagSet.output returns the destination for usage and error messages. `os::stderr` is returned if
// output was not set or was set to nil.
export function (f: &FlagSet).output() -> io::Writer {
    if f.output_field == nil {
        return os::stderr
    }
    return f.output_field
}

// FlagSet.name returns the name of the flag set.
export function (f: &FlagSet).name() -> string {
    return f.name_field
}

// FlagSet.error_handling returns the error handling behavior of the flag set.
export function (f: &FlagSet).error_handling() -> ErrorHandling {
    return f.error_handling_field
}

// FlagSet.set_output sets the destination for usage and error messages.
// If output is nil, `os::stderr` is used.
export function (mutable f: &FlagSet).set_output(output: io::Writer) {
    f.output_field = output
}

// FlagSet.visit_all visits the flags in lexicographical order, calling fn for each.
// It visits all flags, even those not set.
export function (f: &FlagSet).visit_all(fn: (&Flag) -> unit) {
    for flag in sort_flags(f.formal) {
        fn(flag)
    }
}

// visit_all visits the command-line flags in lexicographical order, calling
// fn for each. It visits all flags, even those not set.
export function visit_all(fn: (&Flag) -> unit) {
    command_line.visit_all(fn)
}

// FlagSet.visit visits the flags in lexicographical order, calling fn for each.
// It visits only those flags that have been set.
export function (f: &FlagSet).visit(fn: (&Flag) -> unit) {
    for flag in sort_flags(f.actual) {
        fn(flag)
    }
}

// visit visits the command-line flags in lexicographical order, calling fn
// for each. It visits only those flags that have been set.
export function visit(fn: (&Flag) -> unit) {
    command_line.visit(fn)
}

// FlagSet.lookup returns the `Flag` structure of the named flag, returning nil if none exists.
export function (f: &FlagSet).lookup(name: string) -> &Flag {
    return f.formal[name]
}

// lookup returns the `Flag` structure of the named command-line flag,
// returning nil if none exists.
export function lookup(name: string) -> &Flag {
    return command_line.formal[name]
}

// FlagSet.set sets the value of the named flag.
export function (mutable f: &FlagSet).set(name: string, value: string) -> Error {
    return f.set_inner(name, value)
}

function (mutable f: &FlagSet).set_inner(name: string, value: string) -> Error {
    let (flag, ok) = f.formal[name]
    if not ok {
        let (_, mutable file, mutable line, ok) = runtime::caller(2)
        if not ok {
            file = "?"
            line = 0
        }
        if f.undef == nil {
            f.undef = ({string: string})::new()
        }
        f.undef[name] = fmt::sprintf("%s:%d", file, line)
        return fmt::errorf("no such flag -%v", name)
    }
    let err = flag.value.set(value)
    if err != nil {
        return err
    }
    if f.actual == nil {
        f.actual = ({string: &Flag})::new()
    }
    f.actual[name] = flag
    return nil
}

// set sets the value of the named command-line flag.
export function set(name: string, value: string) -> Error {
    return command_line.set_inner(name, value)
}

// is_zero_value determines whether the string represents the zero
// value for a flag.
function is_zero_value(flag: &Flag, value: string) -> (boolean, Error) {
    let mutable err: Error = nil
    _ = err
    let mutable typ = reflect::type_of(flag.value)
    let mutable z = reflect::Value {}
    if typ.kind() == reflect::POINTER {
        z = reflect::new(typ.elem())
    } else {
        z = reflect::zero(typ)
    }
    defer function() {
        {
            let e = recover()
            if e != nil {
                if typ.kind() == reflect::POINTER {
                    typ = typ.elem()
                }
                err = fmt::errorf("panic calling String method on zero %v for flag %s: %v", typ, flag.name, e)
            }
        }
    }()
    return (value == (assert_as<Value>(z.interface())).string(), nil)
}

// unquote_usage extracts a back-quoted name from the usage
// string for a flag and returns it and the un-quoted usage.
// Given "a `name` to show" it returns ("name", "a name to show").
// If there are no back quotes, the name is an educated guess of the
// type of the flag's value, or the empty string if the flag is boolean.
export function unquote_usage(flag: &Flag) -> (string, string) {
    let mutable name: string = ""
    let mutable usage: string = ""
    usage = flag.usage
    {
        let mutable i = 0
        while i < usage.length() {
            if usage[i] == '`' {
                {
                    let mutable j = i + 1
                    while j < usage.length() {
                        if usage[j] == '`' {
                            name = usage[i + 1..<j]
                            usage = usage[..<i] + name + usage[j + 1..]
                            return (name, usage)
                        }
                        j += 1
                    }
                }
                break
            }
            i += 1
        }
    }
    name = "value"
    when flag.value is {
        BoolFlag as fv => {
            if fv.is_bool_flag() {
                name = ""
            }
        }
        &DurationValue => {
            name = "duration"
        }
        &Float64Value => {
            name = "float"
        }
        &IntValue | &Int64Value => {
            name = "int"
        }
        &StringValue => {
            name = "string"
        }
        &UintValue | &Uint64Value => {
            name = "uint"
        }
    }
    return (name, usage)
}

// FlagSet.print_defaults prints, to standard error unless configured otherwise, the
// default values of all defined command-line flags in the set. See the
// documentation for the global function PrintDefaults for more information.
export function (mutable f: &FlagSet).print_defaults() {
    let mutable is_zero_value_errs: [Error] = nil
    f.visit_all(function(flag: &Flag) {
        let mutable b = strings::Builder {}
        fmt::fprintf(&b, "  -%s", flag.name)
        let (name, usage) = unquote_usage(flag)
        if name.length() > 0 {
            b.write_string(" ")
            b.write_string(name)
        }
        if b.len() <= 4 {
            b.write_string("\t")
        } else {
            b.write_string("\n    \t")
        }
        b.write_string(strings::replace_all(usage, "\n", "\n    \t"))
        {
            let (is_zero, err) = is_zero_value(flag, flag.def_value)
            if err != nil {
                is_zero_value_errs = is_zero_value_errs.appending(err)
            } else if not is_zero {
                {
                    let (_, ok) = try_as<&StringValue>(flag.value)
                    if ok {
                        fmt::fprintf(&b, " (default %q)", flag.def_value)
                    } else {
                        fmt::fprintf(&b, " (default %v)", flag.def_value)
                    }
                }
            }
        }
        fmt::fprint(f.output(), b.string(), "\n")
    })
    {
        let errs = is_zero_value_errs
        if errs.length() > 0 {
            fmt::fprintln(f.output())
            for err in errs {
                fmt::fprintln(f.output(), err)
            }
        }
    }
}

// print_defaults prints, to standard error unless configured otherwise,
// a usage message showing the default settings of all defined
// command-line flags.
// For an integer valued flag x, the default output has the form
// -x int
// usage-message-for-x (default 7)
// The usage message will appear on a separate line for anything but
// a bool flag with a one-byte name. For bool flags, the type is
// omitted and if the flag name is one byte the usage message appears
// on the same line. The parenthetical default is omitted if the
// default is the zero value for the type. The listed type, here int,
// can be changed by placing a back-quoted name in the flag's usage
// string; the first such item in the message is taken to be a parameter
// name to show in the message and the back quotes are stripped from
// the message when displayed. For instance, given
// flag.String("I", "", "search `directory` for include files")
// the output will be
// -I directory
// search directory for include files.
// To change the destination for flag messages, call `command_line`.SetOutput.
export function print_defaults() {
    command_line.print_defaults()
}

// FlagSet.default_usage is the default function to print a usage message.
function (mutable f: &FlagSet).default_usage() {
    if f.name_field == "" {
        fmt::fprintf(f.output(), "Usage:\n")
    } else {
        fmt::fprintf(f.output(), "Usage of %s:\n", f.name_field)
    }
    f.print_defaults()
}

// usage prints a usage message documenting all defined command-line flags
// to `command_line`'s output, which by default is `os::stderr`.
// It is called when an error occurs while parsing flags.
// The function is a variable that may be changed to point to a custom function.
// By default it prints a simple header and calls `print_defaults`; for details about the
// format of the output and how to control it, see the documentation for `print_defaults`.
// Custom usage functions may choose to exit the program; by default exiting
// happens anyway as the command line's error handling strategy is set to
// `EXIT_ON_ERROR`.
export let mutable usage = function() {
    fmt::fprintf(command_line.output(), "Usage of %s:\n", os::args[0])
    print_defaults()
}

// FlagSet.n_flag returns the number of flags that have been set.
export function (f: &FlagSet).n_flag() -> integer {
    return f.actual.length()
}

// n_flag returns the number of command-line flags that have been set.
export function n_flag() -> integer {
    return command_line.actual.length()
}

// FlagSet.arg returns the i'th argument. Arg(0) is the first remaining argument
// after flags have been processed. Arg returns an empty string if the
// requested element does not exist.
export function (f: &FlagSet).arg(i: integer) -> string {
    if i < 0 or i >= f.args_field.length() {
        return ""
    }
    return f.args_field[i]
}

// arg returns the i'th command-line argument. Arg(0) is the first remaining argument
// after flags have been processed. Arg returns an empty string if the
// requested element does not exist.
export function arg(i: integer) -> string {
    return command_line.arg(i)
}

// FlagSet.n_arg is the number of arguments remaining after flags have been processed.
export function (f: &FlagSet).n_arg() -> integer {
    return f.args_field.length()
}

// n_arg is the number of arguments remaining after flags have been processed.
export function n_arg() -> integer {
    return command_line.args_field.length()
}

// FlagSet.args returns the non-flag arguments.
export function (f: &FlagSet).args() -> [string] {
    return f.args_field
}

// args returns the non-flag command-line arguments.
export function args() -> [string] {
    return command_line.args_field
}

// FlagSet.bool_var defines a bool flag with specified name, default value, and usage string.
// The argument p points to a bool variable in which to store the value of the flag.
export function (mutable f: &FlagSet).bool_var(p: &boolean, name: string, value: boolean, usage: string) {
    f.var(new_bool_value(value, p), name, usage)
}

// bool_var defines a bool flag with specified name, default value, and usage string.
// The argument p points to a bool variable in which to store the value of the flag.
export function bool_var(p: &boolean, name: string, value: boolean, usage: string) {
    command_line.var(new_bool_value(value, p), name, usage)
}

// FlagSet.bool defines a bool flag with specified name, default value, and usage string.
// The return value is the address of a bool variable that stores the value of the flag.
export function (mutable f: &FlagSet).bool(name: string, value: boolean, usage: string) -> &boolean {
    let p = &boolean::zero()
    f.bool_var(p, name, value, usage)
    return p
}

// bool_val defines a bool flag with specified name, default value, and usage string.
// The return value is the address of a bool variable that stores the value of the flag.
export function bool_val(name: string, value: boolean, usage: string) -> &boolean {
    return command_line.bool(name, value, usage)
}

// FlagSet.int_var defines an int flag with specified name, default value, and usage string.
// The argument p points to an int variable in which to store the value of the flag.
export function (mutable f: &FlagSet).int_var(p: &integer, name: string, value: integer, usage: string) {
    f.var(new_int_value(value, p), name, usage)
}

// int_var defines an int flag with specified name, default value, and usage string.
// The argument p points to an int variable in which to store the value of the flag.
export function int_var(p: &integer, name: string, value: integer, usage: string) {
    command_line.var(new_int_value(value, p), name, usage)
}

// FlagSet.int defines an int flag with specified name, default value, and usage string.
// The return value is the address of an int variable that stores the value of the flag.
export function (mutable f: &FlagSet).int(name: string, value: integer, usage: string) -> &integer {
    let p = &integer::zero()
    f.int_var(p, name, value, usage)
    return p
}

// int_val defines an int flag with specified name, default value, and usage string.
// The return value is the address of an int variable that stores the value of the flag.
export function int_val(name: string, value: integer, usage: string) -> &integer {
    return command_line.int(name, value, usage)
}

// FlagSet.int64_var defines an int64 flag with specified name, default value, and usage string.
// The argument p points to an int64 variable in which to store the value of the flag.
export function (mutable f: &FlagSet).int64_var(p: &int64, name: string, value: int64, usage: string) {
    f.var(new_int64_value(value, p), name, usage)
}

// int64_var defines an int64 flag with specified name, default value, and usage string.
// The argument p points to an int64 variable in which to store the value of the flag.
export function int64_var(p: &int64, name: string, value: int64, usage: string) {
    command_line.var(new_int64_value(value, p), name, usage)
}

// FlagSet.int64 defines an int64 flag with specified name, default value, and usage string.
// The return value is the address of an int64 variable that stores the value of the flag.
export function (mutable f: &FlagSet).int64(name: string, value: int64, usage: string) -> &int64 {
    let p = &int64::zero()
    f.int64_var(p, name, value, usage)
    return p
}

// int64_val defines an int64 flag with specified name, default value, and usage string.
// The return value is the address of an int64 variable that stores the value of the flag.
export function int64_val(name: string, value: int64, usage: string) -> &int64 {
    return command_line.int64(name, value, usage)
}

// FlagSet.uint_var defines a uint flag with specified name, default value, and usage string.
// The argument p points to a uint variable in which to store the value of the flag.
export function (mutable f: &FlagSet).uint_var(p: &uint, name: string, value: uint, usage: string) {
    f.var(new_uint_value(value, p), name, usage)
}

// uint_var defines a uint flag with specified name, default value, and usage string.
// The argument p points to a uint variable in which to store the value of the flag.
export function uint_var(p: &uint, name: string, value: uint, usage: string) {
    command_line.var(new_uint_value(value, p), name, usage)
}

// FlagSet.uint defines a uint flag with specified name, default value, and usage string.
// The return value is the address of a uint variable that stores the value of the flag.
export function (mutable f: &FlagSet).uint(name: string, value: uint, usage: string) -> &uint {
    let p = &uint::zero()
    f.uint_var(p, name, value, usage)
    return p
}

// uint_val defines a uint flag with specified name, default value, and usage string.
// The return value is the address of a uint variable that stores the value of the flag.
export function uint_val(name: string, value: uint, usage: string) -> &uint {
    return command_line.uint(name, value, usage)
}

// FlagSet.uint64_var defines a uint64 flag with specified name, default value, and usage string.
// The argument p points to a uint64 variable in which to store the value of the flag.
export function (mutable f: &FlagSet).uint64_var(p: &uint64, name: string, value: uint64, usage: string) {
    f.var(new_uint64_value(value, p), name, usage)
}

// uint64_var defines a uint64 flag with specified name, default value, and usage string.
// The argument p points to a uint64 variable in which to store the value of the flag.
export function uint64_var(p: &uint64, name: string, value: uint64, usage: string) {
    command_line.var(new_uint64_value(value, p), name, usage)
}

// FlagSet.uint64 defines a uint64 flag with specified name, default value, and usage string.
// The return value is the address of a uint64 variable that stores the value of the flag.
export function (mutable f: &FlagSet).uint64(name: string, value: uint64, usage: string) -> &uint64 {
    let p = &uint64::zero()
    f.uint64_var(p, name, value, usage)
    return p
}

// uint64_val defines a uint64 flag with specified name, default value, and usage string.
// The return value is the address of a uint64 variable that stores the value of the flag.
export function uint64_val(name: string, value: uint64, usage: string) -> &uint64 {
    return command_line.uint64(name, value, usage)
}

// FlagSet.string_var defines a string flag with specified name, default value, and usage string.
// The argument p points to a string variable in which to store the value of the flag.
export function (mutable f: &FlagSet).string_var(p: &string, name: string, value: string, usage: string) {
    f.var(new_string_value(value, p), name, usage)
}

// string_var defines a string flag with specified name, default value, and usage string.
// The argument p points to a string variable in which to store the value of the flag.
export function string_var(p: &string, name: string, value: string, usage: string) {
    command_line.var(new_string_value(value, p), name, usage)
}

// FlagSet.string defines a string flag with specified name, default value, and usage string.
// The return value is the address of a string variable that stores the value of the flag.
export function (mutable f: &FlagSet).string(name: string, value: string, usage: string) -> &string {
    let p = &string::zero()
    f.string_var(p, name, value, usage)
    return p
}

// string_val defines a string flag with specified name, default value, and usage string.
// The return value is the address of a string variable that stores the value of the flag.
export function string_val(name: string, value: string, usage: string) -> &string {
    return command_line.string(name, value, usage)
}

// FlagSet.float64_var defines a float64 flag with specified name, default value, and usage string.
// The argument p points to a float64 variable in which to store the value of the flag.
export function (mutable f: &FlagSet).float64_var(p: &float, name: string, value: float, usage: string) {
    f.var(new_float64_value(value, p), name, usage)
}

// float64_var defines a float64 flag with specified name, default value, and usage string.
// The argument p points to a float64 variable in which to store the value of the flag.
export function float64_var(p: &float, name: string, value: float, usage: string) {
    command_line.var(new_float64_value(value, p), name, usage)
}

// FlagSet.float64 defines a float64 flag with specified name, default value, and usage string.
// The return value is the address of a float64 variable that stores the value of the flag.
export function (mutable f: &FlagSet).float64(name: string, value: float, usage: string) -> &float {
    let p = &float::zero()
    f.float64_var(p, name, value, usage)
    return p
}

// float64_val defines a float64 flag with specified name, default value, and usage string.
// The return value is the address of a float64 variable that stores the value of the flag.
export function float64_val(name: string, value: float, usage: string) -> &float {
    return command_line.float64(name, value, usage)
}

// FlagSet.duration_var defines a time.Duration flag with specified name, default value, and usage string.
// The argument p points to a time.Duration variable in which to store the value of the flag.
// The flag accepts a value acceptable to time.ParseDuration.
export function (mutable f: &FlagSet).duration_var(p: &time::Duration, name: string, value: time::Duration, usage: string) {
    f.var(new_duration_value(value, p), name, usage)
}

// duration_var defines a time.Duration flag with specified name, default value, and usage string.
// The argument p points to a time.Duration variable in which to store the value of the flag.
// The flag accepts a value acceptable to time.ParseDuration.
export function duration_var(p: &time::Duration, name: string, value: time::Duration, usage: string) {
    command_line.var(new_duration_value(value, p), name, usage)
}

// FlagSet.duration defines a time.Duration flag with specified name, default value, and usage string.
// The return value is the address of a time.Duration variable that stores the value of the flag.
// The flag accepts a value acceptable to time.ParseDuration.
export function (mutable f: &FlagSet).duration(name: string, value: time::Duration, usage: string) -> &time::Duration {
    let p = &time::Duration::zero()
    f.duration_var(p, name, value, usage)
    return p
}

// duration defines a time.Duration flag with specified name, default value, and usage string.
// The return value is the address of a time.Duration variable that stores the value of the flag.
// The flag accepts a value acceptable to time.ParseDuration.
export function duration(name: string, value: time::Duration, usage: string) -> &time::Duration {
    return command_line.duration(name, value, usage)
}

// FlagSet.text_var defines a flag with a specified name, default value, and usage string.
// The argument p must be a pointer to a variable that will hold the value
// of the flag, and p must implement encoding.TextUnmarshaler.
// If the flag is used, the flag value will be passed to p's UnmarshalText method.
// The type of the default value must be the same as the type of p.
export function (mutable f: &FlagSet).text_var(p: encoding::TextUnmarshaler, name: string, value: encoding::TextMarshaler, usage: string) {
    f.var(new_text_value(value, p), name, usage)
}

// text_var defines a flag with a specified name, default value, and usage string.
// The argument p must be a pointer to a variable that will hold the value
// of the flag, and p must implement encoding.TextUnmarshaler.
// If the flag is used, the flag value will be passed to p's UnmarshalText method.
// The type of the default value must be the same as the type of p.
export function text_var(p: encoding::TextUnmarshaler, name: string, value: encoding::TextMarshaler, usage: string) {
    command_line.var(new_text_value(value, p), name, usage)
}

// FlagSet.func defines a flag with the specified name and usage string.
// Each time the flag is seen, fn is called with the value of the flag.
// If fn returns a non-nil error, it will be treated as a flag value parsing error.
export function (mutable f: &FlagSet).func(name: string, usage: string, fn: (string) -> Error) {
    f.var(fn as FuncValue, name, usage)
}

// func defines a flag with the specified name and usage string.
// Each time the flag is seen, fn is called with the value of the flag.
// If fn returns a non-nil error, it will be treated as a flag value parsing error.
export function func(name: string, usage: string, fn: (string) -> Error) {
    command_line.func(name, usage, fn)
}

// FlagSet.bool_func defines a flag with the specified name and usage string without requiring values.
// Each time the flag is seen, fn is called with the value of the flag.
// If fn returns a non-nil error, it will be treated as a flag value parsing error.
export function (mutable f: &FlagSet).bool_func(name: string, usage: string, fn: (string) -> Error) {
    f.var(fn as BoolFuncValue, name, usage)
}

// bool_func defines a flag with the specified name and usage string without requiring values.
// Each time the flag is seen, fn is called with the value of the flag.
// If fn returns a non-nil error, it will be treated as a flag value parsing error.
export function bool_func(name: string, usage: string, fn: (string) -> Error) {
    command_line.bool_func(name, usage, fn)
}

// FlagSet.var defines a flag with the specified name and usage string. The type and
// value of the flag are represented by the first argument, of type `Value`, which
// typically holds a user-defined implementation of `Value`. For instance, the
// caller could create a flag that turns a comma-separated string into a slice
// of strings by giving the slice the methods of `Value`; in particular, `set` would
// decompose the comma-separated string into the slice.
export function (mutable f: &FlagSet).var(value: Value, name: string, usage: string) {
    if strings::has_prefix(name, "-") {
        panic(f.sprintf("flag %q begins with -", name))
    } else if strings::contains(name, "=") {
        panic(f.sprintf("flag %q contains =", name))
    }
    let flag = &Flag { name: name, usage: usage, value: value, def_value: value.string() }
    let (_, alreadythere) = f.formal[name]
    if alreadythere {
        let mutable msg: string = ""
        if f.name_field == "" {
            msg = f.sprintf("flag redefined: %s", name)
        } else {
            msg = f.sprintf("%s flag redefined: %s", f.name_field, name)
        }
        panic(msg)
    }
    {
        let pos = f.undef[name]
        if pos != "" {
            panic(fmt::sprintf("flag %s set at %s before being defined", name, pos))
        }
    }
    if f.formal == nil {
        f.formal = ({string: &Flag})::new()
    }
    f.formal[name] = flag
}

// var defines a flag with the specified name and usage string. The type and
// value of the flag are represented by the first argument, of type `Value`, which
// typically holds a user-defined implementation of `Value`. For instance, the
// caller could create a flag that turns a comma-separated string into a slice
// of strings by giving the slice the methods of `Value`; in particular, `set` would
// decompose the comma-separated string into the slice.
export function var(value: Value, name: string, usage: string) {
    command_line.var(value, name, usage)
}

// FlagSet.sprintf formats the message, prints it to output, and returns it.
function (mutable f: &FlagSet).sprintf(format: string, a: [any]...) -> string {
    let msg = fmt::sprintf(format, a...)
    fmt::fprintln(f.output(), msg)
    return msg
}

// FlagSet.failf prints to standard error a formatted error and usage message and
// returns the error.
function (mutable f: &FlagSet).failf(format: string, a: [any]...) -> Error {
    let msg = f.sprintf(format, a...)
    f.usage_inner()
    return errors::new(msg)
}

// FlagSet.usage_inner calls the Usage method for the flag set if one is specified,
// or the appropriate default usage function otherwise.
function (mutable f: &FlagSet).usage_inner() {
    if f.usage == nil {
        f.default_usage()
    } else {
        f.usage()
    }
}

// FlagSet.parse_one parses one flag. It reports whether a flag was seen.
function (mutable f: &FlagSet).parse_one() -> (boolean, Error) {
    if f.args_field.length() == 0 {
        return (false, nil)
    }
    let s = f.args_field[0]
    if s.length() < 2 or s[0] != '-' {
        return (false, nil)
    }
    let mutable num_minuses = 1
    if s[1] == '-' {
        num_minuses += 1
        if s.length() == 2 {
            f.args_field = f.args_field[1..]
            return (false, nil)
        }
    }
    let mutable name = s[num_minuses..]
    if name.length() == 0 or name[0] == '-' or name[0] == '=' {
        return (false, f.failf("bad flag syntax: %s", s))
    }
    f.args_field = f.args_field[1..]
    let mutable has_value = false
    let mutable value = ""
    {
        let mutable i = 1
        while i < name.length() {
            if name[i] == '=' {
                value = name[i + 1..]
                has_value = true
                name = name[0..<i]
                break
            }
            i += 1
        }
    }
    let (flag, ok) = f.formal[name]
    if not ok {
        if name == "help" or name == "h" {
            f.usage_inner()
            return (false, err_help)
        }
        return (false, f.failf("flag provided but not defined: -%s", name))
    }
    {
        let (fv, ok) = try_as<BoolFlag>(flag.value)
        if ok and fv.is_bool_flag() {
            if has_value {
                {
                    let err = fv.set(value)
                    if err != nil {
                        return (false, f.failf("invalid boolean value %q for -%s: %v", value, name, err))
                    }
                }
            } else {
                {
                    let err = fv.set("true")
                    if err != nil {
                        return (false, f.failf("invalid boolean flag %s: %v", name, err))
                    }
                }
            }
        } else {
            if not has_value and f.args_field.length() > 0 {
                has_value = true
                (value, f.args_field) = (f.args_field[0], f.args_field[1..])
            }
            if not has_value {
                return (false, f.failf("flag needs an argument: -%s", name))
            }
            {
                let err = flag.value.set(value)
                if err != nil {
                    return (false, f.failf("invalid value %q for flag -%s: %v", value, name, err))
                }
            }
        }
    }
    if f.actual == nil {
        f.actual = ({string: &Flag})::new()
    }
    f.actual[name] = flag
    return (true, nil)
}

// FlagSet.parse parses flag definitions from the argument list, which should not
// include the command name. Must be called after all flags in the `FlagSet`
// are defined and before flags are accessed by the program.
// The return value will be `err_help` if -help or -h were set but not defined.
export function (mutable f: &FlagSet).parse(arguments: [string]) -> Error {
    f.parsed_field = true
    f.args_field = arguments
    loop {
        let (seen, err) = f.parse_one()
        if seen {
            continue
        }
        if err == nil {
            break
        }
        when f.error_handling_field is {
            CONTINUE_ON_ERROR => {
                return err
            }
            EXIT_ON_ERROR => {
                if err == err_help {
                    os::exit(0)
                }
                os::exit(2)
            }
            PANIC_ON_ERROR => {
                panic(err)
            }
        }
    }
    return nil
}

// FlagSet.parsed reports whether f.Parse has been called.
export function (f: &FlagSet).parsed() -> boolean {
    return f.parsed_field
}

// parse parses the command-line flags from `os::args`[1:]. Must be called
// after all flags are defined and before flags are accessed by the program.
export function parse() {
    command_line.parse(os::args[1..])
}

// parsed reports whether the command-line flags have been parsed.
export function parsed() -> boolean {
    return command_line.parsed()
}

// command_line is the default set of command-line flags, parsed from `os::args`.
// The top-level functions such as `bool_var`, `arg`, and so on are wrappers for the
// methods of CommandLine.
export let mutable command_line: &FlagSet

function init() {
    if os::args.length() == 0 {
        command_line = new_flag_set("", EXIT_ON_ERROR)
    } else {
        command_line = new_flag_set(os::args[0], EXIT_ON_ERROR)
    }
    command_line.usage = command_line_usage
}

function command_line_usage() {
    usage()
}

// new_flag_set returns a new, empty flag set with the specified name and
// error handling property. If the name is not empty, it will be printed
// in the default usage message and in error messages.
export function new_flag_set(name: string, error_handling: ErrorHandling) -> &FlagSet {
    let mutable f = &FlagSet { name_field: name, error_handling_field: error_handling }
    f.usage = f.default_usage
    return f
}

// FlagSet.init sets the name and error handling property for a flag set.
// By default, the zero `FlagSet` uses an empty name and the
// `CONTINUE_ON_ERROR` error handling policy.
export function (mutable f: &FlagSet).init(name: string, error_handling: ErrorHandling) {
    f.name_field = name
    f.error_handling_field = error_handling
}
