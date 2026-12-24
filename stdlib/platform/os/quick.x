// X standard library: testing/quick counterparts (module quick)
//
// Property-based checking over dynamically typed X values.  Go's quick uses
// reflection on function parameter types; X functions take the dynamic top
// type `any`, so Value generates values from an exemplar value (integer,
// boolean, float or string) and Config.Values can supply a custom generator.

module quick

import errorx
import errors
import gorand
import strings

record QuickConfig {
    max_count: integer,
    max_count_scale: float,
    rand: GoRand,
    values: Option<function(GoRand, integer) -> (any, boolean)>,
}

record QuickGenerator {
    generate: function(GoRand, integer) -> any,
}

record CheckError {
    count: integer,
    in_values: [any],
}

record CheckEqualError {
    check_error: CheckError,
    out1: [any],
    out2: [any],
}

record SetupError {
    message: string,
}

choice QuickFailure {
    check_failed(error: CheckError),
    equal_failed(error: CheckEqualError),
    setup_failed(error: SetupError),
}

function quick_default_config() -> QuickConfig {
    return QuickConfig(
        max_count: 0,
        max_count_scale: 0.0,
        rand: gorand.new(gorand.new_source(1)),
        values: Option.none)
}

function quick_config(max_count: integer = 0, rand: GoRand = gorand.new(gorand.new_source(1))) -> QuickConfig {
    return QuickConfig(max_count: max_count, max_count_scale: 0.0, rand: rand, values: Option.none)
}

function quick_config_with_scale(max_count: integer, max_count_scale: float, rand: GoRand) -> QuickConfig {
    return QuickConfig(max_count: max_count, max_count_scale: max_count_scale, rand: rand, values: Option.none)
}

function quick_config_with_values(max_count: integer, rand: GoRand, values: function(GoRand, integer) -> (any, boolean)) -> QuickConfig {
    return QuickConfig(max_count: max_count, max_count_scale: 0.0, rand: rand, values: Option.some(value: values))
}

function quick_generator_new(generate: function(GoRand, integer) -> any) -> QuickGenerator {
    return QuickGenerator(generate: generate)
}

function quick_generator_generate(generator: QuickGenerator, rng: GoRand, size: integer) -> any {
    let generate = generator.generate
    return generate(rng, size)
}

function quick_any_text(value: any) -> string {
    return "{value}"
}

function quick_values_text(values: [any]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable index = 0
    while index < values.length() {
        if index > 0 then {
            out.append(" ")
        }
        out.append(quick_any_text(values[index]))
        index += 1
    }
    out.append("]")
    return out.to_string()
}

function quick_check_error_error(problem: CheckError) -> string {
    return "#" + string(problem.count) + ": failed on input " + quick_values_text(problem.in_values)
}

function quick_check_equal_error_error(problem: CheckEqualError) -> string {
    return "#" + string(problem.check_error.count) + ": failed on input " + quick_values_text(problem.check_error.in_values) + ". Output 1: " + quick_values_text(problem.out1) + ". Output 2: " + quick_values_text(problem.out2)
}

function quick_setup_error_error(problem: SetupError) -> string {
    return problem.message
}

function quick_value(sample: any, rng: GoRand) -> (any, boolean) {
    let mutable state = rng
    if sample is integer then {
        let value = gorand.rand_int63(state)
        return (value, true)
    }
    if sample is boolean then {
        let value = gorand.rand_intn(state, 2) == 0
        return (value, true)
    }
    if sample is float then {
        let value = gorand.rand_float64(state) * 1000.0 - 500.0
        return (value, true)
    }
    if sample is string then {
        let length = gorand.rand_intn(state, 12)
        let alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        let mutable out = new_string_builder()
        let mutable index = 0
        while index < length {
            let pick = gorand.rand_intn(state, alphabet.length())
            out.append_char(alphabet[pick])
            index += 1
        }
        return (out.to_string(), true)
    }
    return (sample, false)
}

function quick_max_count(config: QuickConfig) -> integer {
    if config.max_count != 0 then {
        return config.max_count
    }
    if config.max_count_scale > 0.0 then {
        return (config.max_count_scale * 100.0) as integer
    }
    return 100
}

function quick_generate_argument(config: QuickConfig, rng: GoRand, size: integer) -> (any, boolean) {
    when config.values is {
        Option.some(value: factory) => {
            return factory(rng, size)
        }
        Option.none => {
            let mutable state = rng
            let value = gorand.rand_int63(state)
            return (value, true)
        }
    }
}

function quick_check(f: function(any) -> boolean, config: QuickConfig = quick_default_config()) -> Result<unit, QuickFailure> {
    let max_count = quick_max_count(config)
    let mutable rng = config.rand
    let mutable index = 0
    while index < max_count {
        let (argument, ok) = quick_generate_argument(config, rng, index)
        if not ok then {
            return Result.error(problem: QuickFailure.setup_failed(error: SetupError(
                message: "quick.Check: cannot generate argument value")))
        }
        let passed = f(argument)
        if not passed then {
            let mutable inputs: [any] = []
            inputs.push(argument)
            return Result.error(problem: QuickFailure.check_failed(error: CheckError(
                count: index + 1,
                in_values: inputs)))
        }
        index += 1
    }
    return Result.ok(value: ())
}

function quick_check_equal(f: function(any) -> any, g: function(any) -> any, config: QuickConfig = quick_default_config()) -> Result<unit, QuickFailure> {
    let max_count = quick_max_count(config)
    let mutable rng = config.rand
    let mutable index = 0
    while index < max_count {
        let (argument, ok) = quick_generate_argument(config, rng, index)
        if not ok then {
            return Result.error(problem: QuickFailure.setup_failed(error: SetupError(
                message: "quick.CheckEqual: cannot generate argument value")))
        }
        let out1 = f(argument)
        let out2 = g(argument)
        if not (out1 == out2) then {
            let mutable inputs: [any] = []
            inputs.push(argument)
            let mutable outputs1: [any] = []
            outputs1.push(out1)
            let mutable outputs2: [any] = []
            outputs2.push(out2)
            return Result.error(problem: QuickFailure.equal_failed(error: CheckEqualError(
                check_error: CheckError(count: index + 1, in_values: inputs),
                out1: outputs1,
                out2: outputs2)))
        }
        index += 1
    }
    return Result.ok(value: ())
}
