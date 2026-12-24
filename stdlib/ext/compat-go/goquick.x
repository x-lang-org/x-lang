// X standard library compatibility layer: Go testing/quick (module goquick)
//
// X has no reflection, so quick.Check runs a zero-argument boolean property
// (function() -> boolean) up to the configured count and quick.CheckEqual
// runs two (any) -> any functions on generated inputs and compares results.
// The failure types mirror Go's structs and formatting:
//   GoQuickCheckError { count, in_values }        -> "#n: failed on input [...]"
//   GoQuickCheckEqualError { check_error, out1, out2 }
//   GoQuickSetupError { message }
// Config holds MaxCount, MaxCountScale, a math/rand Rand (gorand.GoRand), and
// Values (a generator callback).  Config defaults match Go: MaxCount 100 when
// MaxCount <= 0 and MaxCountScale <= 0.
// Value(kind) generates a pseudo-random value of a basic kind and returns
// Option.none for unsupported kinds (the X analogue of ok=false).
// Generator exposes a Generate(size) callback through a record.

module goquick

import errors
import gorand

record GoQuickConfig {
    max_count: integer,
    max_count_scale: float,
    rand: GoRand,
    values: function(integer) -> any,
}

record GoQuickGenerator {
    generate_fn: function(integer) -> any,
}

record GoQuickCheckError {
    count: integer,
    in_values: [any],
}

record GoQuickCheckEqualError {
    check_error: GoQuickCheckError,
    out1: [any],
    out2: [any],
}

record GoQuickSetupError {
    message: string,
}

function goquick_default_values(size: integer) -> any {
    return goquick_value_default("int")
}

function goquick_config_new() -> GoQuickConfig {
    let values_fn = function (size: integer) -> any { return goquick_default_values(size) }
    return GoQuickConfig(
        max_count: 0,
        max_count_scale: 0.0,
        rand: gorand.new(gorand.new_source(1)),
        values: values_fn)
}

function goquick_default_config() -> GoQuickConfig {
    return goquick_config_new()
}

function goquick_config_get_rand(config: GoQuickConfig) -> GoRand {
    return config.rand
}

function goquick_config_get_max_count(config: GoQuickConfig) -> integer {
    if config.max_count > 0 then {
        return config.max_count
    }
    if config.max_count_scale <= 0.0 then {
        return 100
    }
    let scaled = config.max_count_scale * 100.0
    let mutable count = scaled as integer
    if count < 1 then {
        count = 1
    }
    return count
}

function goquick_any_string(value: any) -> string {
    return "{value}"
}

function goquick_values_string(values: [any]) -> string {
    let mutable out = new_string_builder()
    out.append_char('[')
    let mutable i = 0
    while i < values.length() {
        if i > 0 then {
            out.append_char(' ')
        }
        out.append_string(goquick_any_string(values[i]))
        i += 1
    }
    out.append_char(']')
    return out.to_string()
}

function goquick_check_error_string(err: GoQuickCheckError) -> string {
    return "#{err.count}: failed on input {goquick_values_string(err.in_values)}"
}

function goquick_check_equal_error_string(err: GoQuickCheckEqualError) -> string {
    return "#{err.check_error.count}: failed on input {goquick_values_string(err.check_error.in_values)}. Output 1: {goquick_values_string(err.out1)}. Output 2: {goquick_values_string(err.out2)}"
}

function goquick_setup_error_string(err: GoQuickSetupError) -> string {
    return err.message
}

function goquick_generator_generate(gen: GoQuickGenerator, size: integer) -> any {
    let f = gen.generate_fn
    return f(size)
}

function goquick_equal(a: any, b: any) -> boolean {
    if a is integer and b is integer then {
        return (a as integer) == (b as integer)
    }
    if a is string and b is string then {
        return (a as string) == (b as string)
    }
    if a is boolean and b is boolean then {
        return (a as boolean) == (b as boolean)
    }
    if a is float and b is float then {
        return (a as float) == (b as float)
    }
    if a is character and b is character then {
        return (a as character) == (b as character)
    }
    if a is integer or b is integer then { return false }
    if a is string or b is string then { return false }
    if a is boolean or b is boolean then { return false }
    if a is float or b is float then { return false }
    if a is character or b is character then { return false }
    return goquick_any_string(a) == goquick_any_string(b)
}

function goquick_value_default(kind: string) -> any {
    if kind == "int" or kind == "int64" or kind == "uint" or kind == "uint64" then {
        return gorand.int31() * 2 - 1073741824
    }
    if kind == "int32" or kind == "uint32" or kind == "rune" then {
        return gorand.intn(2147483647) - 1073741824
    }
    if kind == "uint8" or kind == "byte" then {
        return gorand.intn(256)
    }
    if kind == "int8" then {
        return gorand.intn(256) - 128
    }
    if kind == "uint16" then {
        return gorand.intn(65536)
    }
    if kind == "int16" then {
        return gorand.intn(65536) - 32768
    }
    if kind == "bool" then {
        return (gorand.int31() & 1) == 0
    }
    if kind == "float64" or kind == "float32" then {
        return gorand.float64() * 2000.0 - 1000.0
    }
    if kind == "string" then {
        let length = gorand.intn(9)
        let mutable out = new_string_builder()
        let mutable i = 0
        while i < length {
            let code = 97 + gorand.intn(26)
            out.append_char(code as character)
            i += 1
        }
        return out.to_string()
    }
    if kind == "character" then {
        return (97 + gorand.intn(26)) as character
    }
    return gorand.int31()
}

function goquick_value(kind: string) -> Option<any> {
    if kind == "int" or kind == "int64" or kind == "uint" or kind == "uint64" or kind == "int32" or kind == "uint32" or kind == "rune" or kind == "uint8" or kind == "byte" or kind == "int8" or kind == "uint16" or kind == "int16" or kind == "bool" or kind == "float64" or kind == "float32" or kind == "string" or kind == "character" then {
        return Option.some(value: goquick_value_default(kind))
    }
    return Option.none
}

function goquick_check(f: function() -> boolean, config: Option<GoQuickConfig>) -> Option<GoQuickCheckError> {
    let mutable effective = goquick_config_new()
    when config is {
        Option.some(value: cfg) => { effective = cfg }
        Option.none => {}
    }
    let max_count = goquick_config_get_max_count(effective)
    let mutable i = 0
    while i < max_count {
        let mutable ok = false
        let mutable threw = false
        let mutable problem_text = ""
        try {
            ok = f()
        } catch problem {
            threw = true
            problem_text = "{problem}"
        }
        if threw then {
            let message = "#{i + 1}: failed on input []: panic: {problem_text}"
            return Option.some(value: GoQuickCheckError(count: i + 1, in_values: [message]))
        }
        if not ok then {
            return Option.some(value: GoQuickCheckError(count: i + 1, in_values: []))
        }
        i += 1
    }
    return Option.none
}

function goquick_check_equal(
    f: function(any) -> any,
    g: function(any) -> any,
    config: Option<GoQuickConfig>) -> Option<GoQuickCheckEqualError> {
    let mutable effective = goquick_config_new()
    when config is {
        Option.some(value: cfg) => { effective = cfg }
        Option.none => {}
    }
    let max_count = goquick_config_get_max_count(effective)
    let generator = effective.values
    let mutable i = 0
    while i < max_count {
        let input = generator(i)
        let mutable out1_ok = true
        let mutable out2_ok = true
        let mutable out1: any = 0
        let mutable out2: any = 0
        let mutable problem_text = ""
        try {
            out1 = f(input)
        } catch problem {
            out1_ok = false
            problem_text = "{problem}"
        }
        try {
            out2 = g(input)
        } catch problem {
            out2_ok = false
            if problem_text.length() == 0 then {
                problem_text = "{problem}"
            }
        }
        if not out1_ok or not out2_ok then {
            let check_error = GoQuickCheckError(count: i + 1, in_values: [input])
            return Option.some(value: GoQuickCheckEqualError(
                check_error: check_error,
                out1: ["panic: {problem_text}"],
                out2: []))
        }
        if not goquick_equal(out1, out2) then {
            let check_error = GoQuickCheckError(count: i + 1, in_values: [input])
            return Option.some(value: GoQuickCheckEqualError(
                check_error: check_error,
                out1: [out1],
                out2: [out2]))
        }
        i += 1
    }
    return Option.none
}

function goquick_setup_error(message: string) -> GoQuickSetupError {
    return GoQuickSetupError(message: message)
}
