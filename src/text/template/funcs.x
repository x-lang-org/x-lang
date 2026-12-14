// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/template/funcs.go
module template

import errors
import fmt
import io
import net.url
import reflect
import strings
import sync
import unicode
import unicode.utf8

// FuncMap is the type of the map defining the mapping from names to functions.
// Each function must have either a single return value, or two return values of
// which the second has type error. In that case, if the second (error)
// return value evaluates to non-nil during execution, execution terminates and
// Execute returns that error.
// Errors returned by Execute wrap the underlying error; call `errors::as_type` to
// unwrap them.
// When template execution invokes a function with an argument list, that list
// must be assignable to the function's parameter types. Functions meant to
// apply to arguments of arbitrary type can use parameters of type interface{} or
// of type `reflect::Value`. Similarly, functions meant to return a result of arbitrary
// type can return interface{} or `reflect::Value`.
export type FuncMap = {string: any}

// builtins returns the FuncMap.
// It is not a global variable so the linker can dead code eliminate
// more when this isn't called. See golang.org/issue/36021.
// TODO: revert this back to a global map once golang.org/issue/2559 is fixed.
function builtins() -> FuncMap {
    return {
        "and": and_also,
        "call": empty_call,
        "html": html_escaper,
        "index": index,
        "slice": slice,
        "js": js_escaper,
        "len": length,
        "not": negate,
        "or": or_else,
        "print": fmt::sprint,
        "printf": fmt::sprintf,
        "println": fmt::sprintln,
        "urlquery": url_query_escaper,
        "eq": eq,
        "ge": ge,
        "gt": gt,
        "le": le,
        "lt": lt,
        "ne": ne,
    }
}

// builtin_funcs lazily computes & caches the builtinFuncs map.
let builtin_funcs = sync::once_value(function() -> {string: reflect::Value} {
    let func_map = builtins()
    let m = ({string: reflect::Value})::with_capacity(func_map.length())
    add_value_funcs(m, func_map)
    return m
})

// add_value_funcs adds to values the functions in funcs, converting them to reflect.Values.
function add_value_funcs(mutable out: {string: reflect::Value}, in: FuncMap) {
    for (name, fn) in in {
        if not good_name(name) {
            panic(fmt::errorf("function name %q is not a valid identifier", name))
        }
        let v = reflect::value_of(fn)
        if v.kind() != reflect::FUNC {
            panic("value for " + name + " not a function")
        }
        {
            let err = good_func(name, v.type())
            if err != nil {
                panic(err)
            }
        }
        out[name] = v
    }
}

// add_funcs adds to values the functions in funcs. It does no checking of the input -
// call addValueFuncs first.
function add_funcs(mutable out: FuncMap, in: FuncMap) {
    for (name, fn) in in {
        out[name] = fn
    }
}

// good_func reports whether the function or method has the right result signature.
function good_func(name: string, typ: reflect::Type) -> Error {
    {
        let num_out = typ.num_out()
        when {
            num_out == 1 => {
                return nil
            }
            num_out == 2 and typ.out(1) == error_type => {
                return nil
            }
            num_out == 2 => {
                return fmt::errorf("invalid function signature for %s: second return value should be error; is %s", name, typ.out(1))
            }
            _ => {
                return fmt::errorf("function %s has %d return values; should be 1 or 2", name, typ.num_out())
            }
        }
    }
}

// good_name reports whether the function name is a valid identifier.
function good_name(name: string) -> boolean {
    if name == "" {
        return false
    }
    for (i, r) in name {
        when {
            r == '_' => {
            }
            i == 0 and not unicode::is_letter(r) => {
                return false
            }
            not unicode::is_letter(r) and not unicode::is_digit(r) => {
                return false
            }
        }
    }
    return true
}

// find_function looks for a function in the template, and global map.
function find_function(name: string, mutable tmpl: &Template) -> (reflect::Value, boolean, boolean) {
    if tmpl != nil and tmpl.common != nil {
        tmpl.common.mu_funcs.r_lock()
        defer tmpl.common.mu_funcs.r_unlock()
        {
            let fn = tmpl.common.exec_funcs[name]
            if fn.is_valid() {
                return (fn, false, true)
            }
        }
    }
    {
        let fn = builtin_funcs()[name]
        if fn.is_valid() {
            return (fn, true, true)
        }
    }
    return (reflect::Value {}, false, false)
}

// prepare_arg checks if value can be used as an argument of type argType, and
// converts an invalid value to appropriate zero if possible.
function prepare_arg(mutable value: reflect::Value, arg_type: reflect::Type) -> (reflect::Value, Error) {
    if not value.is_valid() {
        if not can_be_nil(arg_type) {
            return (reflect::Value {}, fmt::errorf("value is nil; should be of type %s", arg_type))
        }
        value = reflect::zero(arg_type)
    }
    if value.type().assignable_to(arg_type) {
        return (value, nil)
    }
    if int_like(value.kind()) and int_like(arg_type.kind()) and value.type().convertible_to(arg_type) {
        value = value.convert(arg_type)
        return (value, nil)
    }
    return (reflect::Value {}, fmt::errorf("value has type %s; should be %s", value.type(), arg_type))
}

function int_like(typ: reflect::Kind) -> boolean {
    when typ is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return true
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return true
        }
    }
    return false
}

// index_arg checks if a reflect.Value can be used as an index, and converts it to int if possible.
function index_arg(index: reflect::Value, cap: integer) -> (integer, Error) {
    let mutable x: int64 = 0
    when index.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            x = index.int()
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            x = index.uint() as int64
        }
        reflect::INVALID => {
            return (0, fmt::errorf("cannot index slice/array with nil"))
        }
        _ => {
            return (0, fmt::errorf("cannot index slice/array with type %s", index.type()))
        }
    }
    if x < 0 or x as integer < 0 or x as integer > cap {
        return (0, fmt::errorf("index out of range: %d", x))
    }
    return (x as integer, nil)
}

// index returns the result of indexing its first argument by the following
// arguments. Thus "index x 1 2 3" is, in Go syntax, x[1][2][3]. Each
// indexed item must be a map, slice, or array.
function index(mutable item: reflect::Value, indexes: [reflect::Value]...) -> (reflect::Value, Error) {
    item = indirect_interface(item)
    if not item.is_valid() {
        return (reflect::Value {}, fmt::errorf("index of untyped nil"))
    }
    for index in indexes {
        index = indirect_interface(index)
        let mutable is_nil: boolean = false
        {
            (item, is_nil) = indirect(item)
            if is_nil {
                return (reflect::Value {}, fmt::errorf("index of nil pointer"))
            }
        }
        when item.kind() is {
            reflect::ARRAY | reflect::SLICE | reflect::STRING => {
                let (x, err) = index_arg(index, item.len())
                if err != nil {
                    return (reflect::Value {}, err)
                }
                item = item.index(x)
            }
            reflect::MAP => {
                let (index, err) = prepare_arg(index, item.type().key())
                if err != nil {
                    return (reflect::Value {}, err)
                }
                {
                    let x = item.map_index(index)
                    if x.is_valid() {
                        item = x
                    } else {
                        item = reflect::zero(item.type().elem())
                    }
                }
            }
            reflect::INVALID => {
                panic("unreachable")
            }
            _ => {
                return (reflect::Value {}, fmt::errorf("can't index item of type %s", item.type()))
            }
        }
    }
    return (item, nil)
}

// slice returns the result of slicing its first argument by the remaining
// arguments. Thus "slice x 1 2" is, in Go syntax, x[1:2], while "slice x"
// is x[:], "slice x 1" is x[1:], and "slice x 1 2 3" is x[1:2:3]. The first
// argument must be a string, slice, or array.
function slice(mutable item: reflect::Value, indexes: [reflect::Value]...) -> (reflect::Value, Error) {
    item = indirect_interface(item)
    if not item.is_valid() {
        return (reflect::Value {}, fmt::errorf("slice of untyped nil"))
    }
    let mutable is_nil: boolean = false
    {
        (item, is_nil) = indirect(item)
        if is_nil {
            return (reflect::Value {}, fmt::errorf("slice of nil pointer"))
        }
    }
    if indexes.length() > 3 {
        return (reflect::Value {}, fmt::errorf("too many slice indexes: %d", indexes.length()))
    }
    let mutable cap: integer = 0
    when item.kind() is {
        reflect::STRING => {
            if indexes.length() == 3 {
                return (reflect::Value {}, fmt::errorf("cannot 3-index slice a string"))
            }
            cap = item.len()
        }
        reflect::ARRAY | reflect::SLICE => {
            cap = item.cap()
        }
        _ => {
            return (reflect::Value {}, fmt::errorf("can't slice item of type %s", item.type()))
        }
    }
    let mutable idx = ([integer; 3]) { 0, item.len() }
    for (i, index) in indexes {
        let (x, err) = index_arg(index, cap)
        if err != nil {
            return (reflect::Value {}, err)
        }
        idx[i] = x
    }
    if idx[0] > idx[1] {
        return (reflect::Value {}, fmt::errorf("invalid slice index: %d > %d", idx[0], idx[1]))
    }
    if indexes.length() < 3 {
        return (item.slice(idx[0], idx[1]), nil)
    }
    if idx[1] > idx[2] {
        return (reflect::Value {}, fmt::errorf("invalid slice index: %d > %d", idx[1], idx[2]))
    }
    return (item.slice3(idx[0], idx[1], idx[2]), nil)
}

// length returns the length of the item, with an error if it has no defined length.
function length(mutable item: reflect::Value) -> (integer, Error) {
    let mutable is_nil: boolean = false
    (item, is_nil) = indirect(item)
    if is_nil {
        return (0, fmt::errorf("len of nil pointer"))
    }
    when item.kind() is {
        reflect::ARRAY | reflect::CHAN | reflect::MAP | reflect::SLICE | reflect::STRING => {
            return (item.len(), nil)
        }
    }
    return (0, fmt::errorf("len of type %s", item.type()))
}

function empty_call(fn: reflect::Value, args: [reflect::Value]...) -> reflect::Value {
    panic("unreachable")
}

// call returns the result of evaluating the first argument as a function.
// The function must return 1 result, or 2 results, the second of which is an error.
function call(name: string, mutable fn: reflect::Value, args: [reflect::Value]...) -> (reflect::Value, Error) {
    fn = indirect_interface(fn)
    if not fn.is_valid() {
        return (reflect::Value {}, fmt::errorf("call of nil"))
    }
    let typ = fn.type()
    if typ.kind() != reflect::FUNC {
        return (reflect::Value {}, fmt::errorf("non-function %s of type %s", name, typ))
    }
    {
        let err = good_func(name, typ)
        if err != nil {
            return (reflect::Value {}, err)
        }
    }
    let num_in = typ.num_in()
    let mutable ddd_type: reflect::Type = nil
    if typ.is_variadic() {
        if args.length() < num_in - 1 {
            return (reflect::Value {}, fmt::errorf("wrong number of args for %s: got %d want at least %d", name, args.length(), num_in - 1))
        }
        ddd_type = typ.in(num_in - 1).elem()
    } else {
        if args.length() != num_in {
            return (reflect::Value {}, fmt::errorf("wrong number of args for %s: got %d want %d", name, args.length(), num_in))
        }
    }
    let mutable argv = ([reflect::Value])::with_length(args.length())
    for (i, arg) in args {
        arg = indirect_interface(arg)
        let mutable arg_type = ddd_type
        if not typ.is_variadic() or i < num_in - 1 {
            arg_type = typ.in(i)
        }
        let mutable err: Error = nil
        {
            (argv[i], err) = prepare_arg(arg, arg_type)
            if err != nil {
                return (reflect::Value {}, fmt::errorf("arg %d: %w", i, err))
            }
        }
    }
    return safe_call(fn, argv)
}

// safe_call runs fun.Call(args), and returns the resulting value and error, if
// any. If the call panics, the panic value is returned as an error.
function safe_call(fun: reflect::Value, args: [reflect::Value]) -> (reflect::Value, Error) {
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let r = recover()
            if r != nil {
                {
                    let (e, ok) = try_as<Error>(r)
                    if ok {
                        err = e
                    } else {
                        err = fmt::errorf("%v", r)
                    }
                }
            }
        }
    }()
    let ret = fun.call(args)
    if ret.length() == 2 and not ret[1].is_nil() {
        return (ret[0], assert_as<Error>(ret[1].interface()))
    }
    return (ret[0], nil)
}

function truth(arg: reflect::Value) -> boolean {
    let (t, _) = is_true_inner(indirect_interface(arg))
    return t
}

// and_also computes the Boolean AND of its arguments, returning
// the first false argument it encounters, or the last argument.
function and_also(arg0: reflect::Value, args: [reflect::Value]...) -> reflect::Value {
    panic("unreachable")
}

// or_else computes the Boolean OR of its arguments, returning
// the first true argument it encounters, or the last argument.
function or_else(arg0: reflect::Value, args: [reflect::Value]...) -> reflect::Value {
    panic("unreachable")
}

// negate returns the Boolean negation of its argument.
function negate(arg: reflect::Value) -> boolean {
    return not truth(arg)
}

let err_bad_comparison_type = errors::new("invalid type for comparison")

let err_no_comparison = errors::new("missing argument for comparison")

type Kind = integer

const INVALID_KIND: Kind = 0

const BOOL_KIND: Kind = 1

const COMPLEX_KIND: Kind = 2

const INT_KIND: Kind = 3

const FLOAT_KIND: Kind = 4

const STRING_KIND: Kind = 5

const UINT_KIND: Kind = 6

function basic_kind(v: reflect::Value) -> (Kind, Error) {
    when v.kind() is {
        reflect::BOOL => {
            return (BOOL_KIND, nil)
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return (INT_KIND, nil)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return (UINT_KIND, nil)
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return (FLOAT_KIND, nil)
        }
        reflect::COMPLEX64 | reflect::COMPLEX128 => {
            return (COMPLEX_KIND, nil)
        }
        reflect::STRING => {
            return (STRING_KIND, nil)
        }
    }
    return (INVALID_KIND, err_bad_comparison_type)
}

// is_nil returns true if v is the zero reflect.Value, or nil of its type.
function is_nil(v: reflect::Value) -> boolean {
    if not v.is_valid() {
        return true
    }
    when v.kind() is {
        reflect::CHAN | reflect::FUNC | reflect::INTERFACE | reflect::MAP | reflect::POINTER | reflect::SLICE => {
            return v.is_nil()
        }
    }
    return false
}

// can_compare reports whether v1 and v2 are both the same kind, or one is nil.
// Called only when dealing with nillable types, or there's about to be an error.
function can_compare(v1: reflect::Value, v2: reflect::Value) -> boolean {
    let k1 = v1.kind()
    let k2 = v2.kind()
    if k1 == k2 {
        return true
    }
    return k1 == reflect::INVALID or k2 == reflect::INVALID
}

// eq evaluates the comparison a == b || a == c || ...
function eq(mutable arg1: reflect::Value, arg2: [reflect::Value]...) -> (boolean, Error) {
    arg1 = indirect_interface(arg1)
    if arg2.length() == 0 {
        return (false, err_no_comparison)
    }
    let (k1, _) = basic_kind(arg1)
    for arg in arg2 {
        arg = indirect_interface(arg)
        let (k2, _) = basic_kind(arg)
        let mutable truth = false
        if k1 != k2 {
            when {
                k1 == INT_KIND and k2 == UINT_KIND => {
                    truth = arg1.int() >= 0 and arg1.int() as uint64 == arg.uint()
                }
                k1 == UINT_KIND and k2 == INT_KIND => {
                    truth = arg.int() >= 0 and arg1.uint() == arg.int() as uint64
                }
                _ => {
                    if arg1.is_valid() and arg.is_valid() {
                        return (false, fmt::errorf("incompatible types for comparison: %v and %v", arg1.type(), arg.type()))
                    }
                }
            }
        } else {
            when k1 is {
                BOOL_KIND => {
                    truth = arg1.bool() == arg.bool()
                }
                COMPLEX_KIND => {
                    truth = arg1.complex() == arg.complex()
                }
                FLOAT_KIND => {
                    truth = arg1.float() == arg.float()
                }
                INT_KIND => {
                    truth = arg1.int() == arg.int()
                }
                STRING_KIND => {
                    truth = arg1.string() == arg.string()
                }
                UINT_KIND => {
                    truth = arg1.uint() == arg.uint()
                }
                _ => {
                    if not can_compare(arg1, arg) {
                        return (false, fmt::errorf("non-comparable types %s: %v, %s: %v", arg1, arg1.type(), arg.type(), arg))
                    }
                    if is_nil(arg1) or is_nil(arg) {
                        truth = is_nil(arg) == is_nil(arg1)
                    } else {
                        if not arg.type().comparable() {
                            return (false, fmt::errorf("non-comparable type %s: %v", arg, arg.type()))
                        }
                        truth = arg1.interface() == arg.interface()
                    }
                }
            }
        }
        if truth {
            return (true, nil)
        }
    }
    return (false, nil)
}

// ne evaluates the comparison a != b.
function ne(arg1: reflect::Value, arg2: reflect::Value) -> (boolean, Error) {
    let (equal, err) = eq(arg1, arg2)
    return (not equal, err)
}

// lt evaluates the comparison a < b.
function lt(mutable arg1: reflect::Value, mutable arg2: reflect::Value) -> (boolean, Error) {
    arg1 = indirect_interface(arg1)
    let (k1, mutable err) = basic_kind(arg1)
    if err != nil {
        return (false, err)
    }
    arg2 = indirect_interface(arg2)
    let mutable k2: Kind = 0
    (k2, err) = basic_kind(arg2)
    if err != nil {
        return (false, err)
    }
    let mutable truth = false
    if k1 != k2 {
        when {
            k1 == INT_KIND and k2 == UINT_KIND => {
                truth = arg1.int() < 0 or arg1.int() as uint64 < arg2.uint()
            }
            k1 == UINT_KIND and k2 == INT_KIND => {
                truth = arg2.int() >= 0 and arg1.uint() < arg2.int() as uint64
            }
            _ => {
                return (false, fmt::errorf("incompatible types for comparison: %v and %v", arg1.type(), arg2.type()))
            }
        }
    } else {
        when k1 is {
            BOOL_KIND | COMPLEX_KIND => {
                return (false, err_bad_comparison_type)
            }
            FLOAT_KIND => {
                truth = arg1.float() < arg2.float()
            }
            INT_KIND => {
                truth = arg1.int() < arg2.int()
            }
            STRING_KIND => {
                truth = arg1.string() < arg2.string()
            }
            UINT_KIND => {
                truth = arg1.uint() < arg2.uint()
            }
            _ => {
                panic("invalid kind")
            }
        }
    }
    return (truth, nil)
}

// le evaluates the comparison <= b.
function le(arg1: reflect::Value, arg2: reflect::Value) -> (boolean, Error) {
    let (less_than, err) = lt(arg1, arg2)
    if less_than or err != nil {
        return (less_than, err)
    }
    return eq(arg1, arg2)
}

// gt evaluates the comparison a > b.
function gt(arg1: reflect::Value, arg2: reflect::Value) -> (boolean, Error) {
    let (less_or_equal, err) = le(arg1, arg2)
    if err != nil {
        return (false, err)
    }
    return (not less_or_equal, nil)
}

// ge evaluates the comparison a >= b.
function ge(arg1: reflect::Value, arg2: reflect::Value) -> (boolean, Error) {
    let (less_than, err) = lt(arg1, arg2)
    if err != nil {
        return (false, err)
    }
    return (not less_than, nil)
}

let html_quot = "&#34;" as [byte]

let html_apos = "&#39;" as [byte]

let html_amp = "&amp;" as [byte]

let html_lt = "&lt;" as [byte]

let html_gt = "&gt;" as [byte]

let html_null = "\uFFFD" as [byte]

// html_escape writes to w the escaped HTML equivalent of the plain text data b.
export function html_escape(w: io::Writer, b: [byte]) {
    let mutable last = 0
    for (i, c) in b {
        let mutable html: [byte] = nil
        when c is {
            '\000' => {
                html = html_null
            }
            '"' => {
                html = html_quot
            }
            '\'' => {
                html = html_apos
            }
            '&' => {
                html = html_amp
            }
            '<' => {
                html = html_lt
            }
            '>' => {
                html = html_gt
            }
            _ => {
                continue
            }
        }
        w.write(b[last..<i])
        w.write(html)
        last = i + 1
    }
    w.write(b[last..])
}

// html_escape_string returns the escaped HTML equivalent of the plain text data s.
export function html_escape_string(s: string) -> string {
    if not strings::contains_any(s, "'\"&<>\000") {
        return s
    }
    let mutable b = strings::Builder {}
    html_escape(&b, s as [byte])
    return b.string()
}

// html_escaper returns the escaped HTML equivalent of the textual
// representation of its arguments.
export function html_escaper(args: [any]...) -> string {
    return html_escape_string(eval_args(args))
}

let js_low_uni = "\\u00" as [byte]

let hex = "0123456789ABCDEF" as [byte]

let js_backslash = "\\\\" as [byte]

let js_apos = "\\'" as [byte]

let js_quot = "\\\"" as [byte]

let js_lt = "\\u003C" as [byte]

let js_gt = "\\u003E" as [byte]

let js_amp = "\\u0026" as [byte]

let js_eq = "\\u003D" as [byte]

// js_escape writes to w the escaped JavaScript equivalent of the plain text data b.
export function js_escape(w: io::Writer, b: [byte]) {
    let mutable last = 0
    {
        let mutable i = 0
        while i < b.length() {
            let c = b[i]
            if not js_is_special(c as character) {
                i += 1
                continue
            }
            w.write(b[last..<i])
            if c < utf8::RUNE_SELF {
                when c is {
                    '\\' => {
                        w.write(js_backslash)
                    }
                    '\'' => {
                        w.write(js_apos)
                    }
                    '"' => {
                        w.write(js_quot)
                    }
                    '<' => {
                        w.write(js_lt)
                    }
                    '>' => {
                        w.write(js_gt)
                    }
                    '&' => {
                        w.write(js_amp)
                    }
                    '=' => {
                        w.write(js_eq)
                    }
                    _ => {
                        w.write(js_low_uni)
                        let t = c >> 4
                        let b = c & 0x0f
                        w.write(hex[t..<t + 1])
                        w.write(hex[b..<b + 1])
                    }
                }
            } else {
                let (r, size) = utf8::decode_rune(b[i..])
                if unicode::is_print(r) {
                    w.write(b[i..<i + size])
                } else {
                    fmt::fprintf(w, "\\u%04X", r)
                }
                i += size - 1
            }
            last = i + 1
            i += 1
        }
    }
    w.write(b[last..])
}

// js_escape_string returns the escaped JavaScript equivalent of the plain text data s.
export function js_escape_string(s: string) -> string {
    if strings::index_func(s, js_is_special) < 0 {
        return s
    }
    let mutable b = strings::Builder {}
    js_escape(&b, s as [byte])
    return b.string()
}

function js_is_special(r: character) -> boolean {
    when r is {
        '\\' | '\'' | '"' | '<' | '>' | '&' | '=' => {
            return true
        }
    }
    return r < ' ' or utf8::RUNE_SELF <= r
}

// js_escaper returns the escaped JavaScript equivalent of the textual
// representation of its arguments.
export function js_escaper(args: [any]...) -> string {
    return js_escape_string(eval_args(args))
}

// url_query_escaper returns the escaped value of the textual representation of
// its arguments in a form suitable for embedding in a URL query.
export function url_query_escaper(args: [any]...) -> string {
    return url::query_escape(eval_args(args))
}

// eval_args formats the list of arguments into a string. It is therefore equivalent to
// fmt.Sprint(args...)
// except that each argument is indirected (if a pointer), as required,
// using the same rules as the default string evaluation during template
// execution.
function eval_args(mutable args: [any]) -> string {
    let mutable ok = false
    let mutable s: string = ""
    if args.length() == 1 {
        (s, ok) = try_as<string>(args[0])
    }
    if not ok {
        for (i, arg) in args {
            let (a, ok) = printable_value(reflect::value_of(arg))
            if ok {
                args[i] = a
            }
        }
        s = fmt::sprint(args...)
    }
    return s
}
