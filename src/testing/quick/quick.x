// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package quick implements utility functions to help with black box testing.
//
// The testing/quick package is frozen and is not accepting new features.

// Translated from go1.27.5 src/testing/quick/quick.go
module quick

import flag
import fmt
import math
import math.rand
import reflect
import strings
import time

let default_max_count: &integer = flag::int("quickchecks", 100, "The default number of iterations for each check")

// A Generator can generate random values of its own type.
export interface Generator {
    function generate(rand: &rand::Rand, size: integer) -> reflect::Value
}

// rand_float32 generates a random float taking the full range of a float32.
function rand_float32(mutable rand: &rand::Rand) -> float32 {
    let mutable f = rand.float64() * math::MAX_FLOAT32
    if rand.int() & 1 == 1 {
        f = -f
    }
    return f as float32
}

// rand_float64 generates a random float taking the full range of a float64.
function rand_float64(mutable rand: &rand::Rand) -> float {
    let mutable f = rand.float64() * math::MAX_FLOAT64
    if rand.int() & 1 == 1 {
        f = -f
    }
    return f
}

// rand_int64 returns a random int64.
function rand_int64(mutable rand: &rand::Rand) -> int64 {
    return rand.uint64() as int64
}

// COMPLEX_SIZE is the maximum length of arbitrary values that contain other
// values.
const COMPLEX_SIZE = 50

// value returns an arbitrary value of the given type.
// If the type implements the `Generator` interface, that will be used.
// Note: To create arbitrary values for structs, all the fields must be exported.
export function value(t: reflect::Type, rand: &rand::Rand) -> (reflect::Value, boolean) {
    return sized_value(t, rand, COMPLEX_SIZE)
}

// sized_value returns an arbitrary value of the given type. The size
// hint is used for shrinking as a function of indirection level so
// that recursive data structures will terminate.
function sized_value(t: reflect::Type, mutable rand: &rand::Rand, size: integer) -> (reflect::Value, boolean) {
    {
        let (m, ok) = reflect::type_assert<Generator>(reflect::zero(t))
        if ok {
            return (m.generate(rand, size), true)
        }
    }
    let v = reflect::new(t).elem()
    {
        let concrete = t
        when concrete.kind() is {
            reflect::BOOL => {
                v.set_bool(rand.int() & 1 == 0)
            }
            reflect::FLOAT32 => {
                v.set_float(rand_float32(rand) as float)
            }
            reflect::FLOAT64 => {
                v.set_float(rand_float64(rand))
            }
            reflect::COMPLEX64 => {
                v.set_complex(complex(rand_float32(rand) as float, rand_float32(rand) as float))
            }
            reflect::COMPLEX128 => {
                v.set_complex(complex(rand_float64(rand), rand_float64(rand)))
            }
            reflect::INT16 => {
                v.set_int(rand_int64(rand))
            }
            reflect::INT32 => {
                v.set_int(rand_int64(rand))
            }
            reflect::INT64 => {
                v.set_int(rand_int64(rand))
            }
            reflect::INT8 => {
                v.set_int(rand_int64(rand))
            }
            reflect::INT => {
                v.set_int(rand_int64(rand))
            }
            reflect::UINT16 => {
                v.set_uint(rand_int64(rand) as uint64)
            }
            reflect::UINT32 => {
                v.set_uint(rand_int64(rand) as uint64)
            }
            reflect::UINT64 => {
                v.set_uint(rand_int64(rand) as uint64)
            }
            reflect::UINT8 => {
                v.set_uint(rand_int64(rand) as uint64)
            }
            reflect::UINT => {
                v.set_uint(rand_int64(rand) as uint64)
            }
            reflect::UINTPTR => {
                v.set_uint(rand_int64(rand) as uint64)
            }
            reflect::MAP => {
                let num_elems = rand.intn(size)
                v.set(reflect::make_map(concrete))
                {
                    let mutable i = 0
                    while i < num_elems {
                        let (key, ok1) = sized_value(concrete.key(), rand, size)
                        let (value, ok2) = sized_value(concrete.elem(), rand, size)
                        if not ok1 or not ok2 {
                            return (reflect::Value {}, false)
                        }
                        v.set_map_index(key, value)
                        i += 1
                    }
                }
            }
            reflect::POINTER => {
                if rand.intn(size) == 0 {
                    v.set_zero()
                } else {
                    let (elem, ok) = sized_value(concrete.elem(), rand, size)
                    if not ok {
                        return (reflect::Value {}, false)
                    }
                    v.set(reflect::new(concrete.elem()))
                    v.elem().set(elem)
                }
            }
            reflect::SLICE => {
                let num_elems = rand.intn(size)
                let size_left = size - num_elems
                v.set(reflect::make_slice(concrete, num_elems, num_elems))
                {
                    let mutable i = 0
                    while i < num_elems {
                        let (elem, ok) = sized_value(concrete.elem(), rand, size_left)
                        if not ok {
                            return (reflect::Value {}, false)
                        }
                        v.index(i).set(elem)
                        i += 1
                    }
                }
            }
            reflect::ARRAY => {
                {
                    let mutable i = 0
                    while i < v.len() {
                        let (elem, ok) = sized_value(concrete.elem(), rand, size)
                        if not ok {
                            return (reflect::Value {}, false)
                        }
                        v.index(i).set(elem)
                        i += 1
                    }
                }
            }
            reflect::STRING => {
                let num_chars = rand.intn(COMPLEX_SIZE)
                let mutable code_points = ([character])::with_length(num_chars)
                {
                    let mutable i = 0
                    while i < num_chars {
                        code_points[i] = rand.intn(0x10ffff) as character
                        i += 1
                    }
                }
                v.set_string(code_points as string)
            }
            reflect::STRUCT => {
                let n = v.num_field()
                let mutable size_left = size
                if n > size_left {
                    size_left = 1
                } else if n > 0 {
                    size_left /= n
                }
                {
                    let mutable i = 0
                    while i < n {
                        let (elem, ok) = sized_value(concrete.field(i).type, rand, size_left)
                        if not ok {
                            return (reflect::Value {}, false)
                        }
                        v.field(i).set(elem)
                        i += 1
                    }
                }
            }
            _ => {
                return (reflect::Value {}, false)
            }
        }
    }
    return (v, true)
}

// A Config structure contains options for running a test.
export struct Config {
    export max_count: integer,
    export max_count_scale: float,
    export rand: &rand::Rand,
    export values: ([reflect::Value], &rand::Rand) -> unit,
}

let mutable default_config = Config {}

// Config.get_rand returns the *rand.Rand to use for a given Config.
function (c: &Config).get_rand() -> &rand::Rand {
    if c.rand == nil {
        return rand::new(rand::new_source(time::now().unix_nano()))
    }
    return c.rand
}

// Config.get_max_count returns the maximum number of iterations to run for a given
// Config.
function (c: &Config).get_max_count() -> integer {
    let mutable max_count: integer = 0
    max_count = c.max_count
    if max_count == 0 {
        if c.max_count_scale != 0 {
            max_count = (c.max_count_scale * ((*default_max_count) as float)) as integer
        } else {
            max_count = *default_max_count
        }
    }
    return max_count
}

// A SetupError is the result of an error in the way that check is being
// used, independent of the functions being tested.
export type SetupError = string

export function (s: SetupError).error() -> string {
    return s as string
}

// A CheckError is the result of Check finding an error.
export struct CheckError {
    export count: integer,
    export in: [any],
}

export function (s: &CheckError).error() -> string {
    return fmt::sprintf("#%d: failed on input %s", s.count, to_string(s.in))
}

// A CheckEqualError is the result `check_equal` finding an error.
export struct CheckEqualError {
    export check_error: CheckError,
    export out1: [any],
    export out2: [any],
}

export function (s: &CheckEqualError).error() -> string {
    return fmt::sprintf("#%d: failed on input %s. Output 1: %s. Output 2: %s", s.check_error.count, to_string(s.check_error.in), to_string(s.out1), to_string(s.out2))
}

// check looks for an input to f, any function that returns bool,
// such that f returns false. It calls f repeatedly, with arbitrary
// values for each argument. If f returns false on a given input,
// Check returns that input as a *`CheckError`.
// For example:
// func TestOddMultipleOfThree(t *testing.T) {
// f := func(x int) bool {
// y := OddMultipleOfThree(x)
// return y%2 == 1 && y%3 == 0
// }
// if err := quick.Check(f, nil); err != nil {
// t.Error(err)
// }
// }
export function check(f: any, mutable config: &Config) -> Error {
    if config == nil {
        config = &default_config
    }
    let (f_val, f_type, ok) = function_and_type(f)
    if not ok {
        return "argument is not a function" as SetupError
    }
    if f_type.num_out() != 1 {
        return "function does not return one value" as SetupError
    }
    if f_type.out(0).kind() != reflect::BOOL {
        return "function does not return a bool" as SetupError
    }
    let arguments = ([reflect::Value])::with_length(f_type.num_in())
    let rand = config.get_rand()
    let max_count = config.get_max_count()
    {
        let mutable i = 0
        while i < max_count {
            let err = arbitrary_values(arguments, f_type, config, rand)
            if err != nil {
                return err
            }
            if not f_val.call(arguments)[0].bool() {
                return &CheckError { count: i + 1, in: to_interfaces(arguments) }
            }
            i += 1
        }
    }
    return nil
}

// check_equal looks for an input on which f and g return different results.
// It calls f and g repeatedly with arbitrary values for each argument.
// If f and g return different answers, CheckEqual returns a *`CheckEqualError`
// describing the input and the outputs.
export function check_equal(f: any, g: any, mutable config: &Config) -> Error {
    if config == nil {
        config = &default_config
    }
    let (x, x_type, mutable ok) = function_and_type(f)
    if not ok {
        return "f is not a function" as SetupError
    }
    let mutable y = reflect::Value {}
    let mutable y_type: reflect::Type = nil
    (y, y_type, ok) = function_and_type(g)
    if not ok {
        return "g is not a function" as SetupError
    }
    if x_type != y_type {
        return "functions have different types" as SetupError
    }
    let arguments = ([reflect::Value])::with_length(x_type.num_in())
    let rand = config.get_rand()
    let max_count = config.get_max_count()
    {
        let mutable i = 0
        while i < max_count {
            let err = arbitrary_values(arguments, x_type, config, rand)
            if err != nil {
                return err
            }
            let x_out = to_interfaces(x.call(arguments))
            let y_out = to_interfaces(y.call(arguments))
            if not reflect::deep_equal(x_out, y_out) {
                return &CheckEqualError { check_error: CheckError { count: i + 1, in: to_interfaces(arguments) }, out1: x_out, out2: y_out }
            }
            i += 1
        }
    }
    return nil
}

// arbitrary_values writes Values to args such that args contains Values
// suitable for calling f.
function arbitrary_values(mutable args: [reflect::Value], f: reflect::Type, config: &Config, rand: &rand::Rand) -> Error {
    let mutable err: Error = nil
    if config.values != nil {
        config.values(args, rand)
        return err
    }
    {
        let mutable j = 0
        while j < args.length() {
            let mutable ok: boolean = false
            (args[j], ok) = value(f.in(j), rand)
            if not ok {
                err = fmt::sprintf("cannot create arbitrary value of type %s for argument %d", f.in(j), j) as SetupError
                return err
            }
            j += 1
        }
    }
    return err
}

function function_and_type(f: any) -> (reflect::Value, reflect::Type, boolean) {
    let mutable v = reflect::Value {}
    let mutable t: reflect::Type = nil
    let mutable ok: boolean = false
    v = reflect::value_of(f)
    ok = v.kind() == reflect::FUNC
    if not ok {
        return (v, t, ok)
    }
    t = v.type()
    return (v, t, ok)
}

function to_interfaces(values: [reflect::Value]) -> [any] {
    let mutable ret = ([any])::with_length(values.length())
    for (i, v) in values {
        ret[i] = v.interface()
    }
    return ret
}

function to_string(interfaces: [any]) -> string {
    let mutable s = ([string])::with_length(interfaces.length())
    for (i, v) in interfaces {
        s[i] = fmt::sprintf("%#v", v)
    }
    return strings::join(s, ", ")
}
