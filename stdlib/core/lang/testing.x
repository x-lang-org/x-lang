// X standard library: lightweight test assertions (module testing)
//
// Assertions report failures through the runtime panic path.  Test discovery
// and execution belong to a future toolchain command; assertions can already
// be called from ordinary main/test functions.

module testing

import errors

function testing_fail(message: string) {
    _runtime_fail(message)
}

function testing_is_true(condition: boolean, message: string = "") {
    if not condition then {
        if message.length() > 0 then {
            _runtime_fail("testing.is_true failed: " + message)
        }
        _runtime_fail("testing.is_true failed")
    }
}

function testing_is_false(condition: boolean, message: string = "") {
    if condition then {
        if message.length() > 0 then {
            _runtime_fail("testing.is_false failed: " + message)
        }
        _runtime_fail("testing.is_false failed")
    }
}

function testing_equal<T>(actual: T, expected: T, message: string = "") {
    if actual != expected then {
        let mutable detail = "testing.equal failed: expected {string(expected)}, got {string(actual)}"
        if message.length() > 0 then {
            detail = detail + " (" + message + ")"
        }
        _runtime_fail(detail)
    }
}

function testing_not_equal<T>(actual: T, expected: T, message: string = "") {
    if actual == expected then {
        let mutable detail = "testing.not_equal failed: both are {string(actual)}"
        if message.length() > 0 then {
            detail = detail + " (" + message + ")"
        }
        _runtime_fail(detail)
    }
}

function testing_is_none<T>(value: Option<T>, message: string = "") {
    when value is {
        Option.some(value: inner) => {
            let mutable detail = "testing.is_none failed: got {string(inner)}"
            if message.length() > 0 then {
                detail = detail + " (" + message + ")"
            }
            _runtime_fail(detail)
        }
        Option.none => { }
    }
}

function testing_is_some<T>(value: Option<T>, message: string = "") {
    when value is {
        Option.some(value: inner) => { }
        Option.none => {
            if message.length() > 0 then {
                _runtime_fail("testing.is_some failed: " + message)
            }
            _runtime_fail("testing.is_some failed")
        }
    }
}

function testing_close_enough(actual: float, expected: float, tolerance: float, message: string = "") {
    if tolerance < 0.0 then {
        _runtime_fail("testing.close_enough: tolerance must not be negative")
    }
    let actual_nan = actual != actual
    let expected_nan = expected != expected
    let mutable ok = true
    if actual_nan or expected_nan then {
        ok = false
    } else {
        let difference = abs(actual - expected)
        ok = difference <= tolerance
    }
    if not ok then {
        let mutable detail = "testing.close_enough failed: expected {string(expected)}, got {string(actual)}, tolerance {string(tolerance)}"
        if message.length() > 0 then {
            detail = detail + " (" + message + ")"
        }
        _runtime_fail(detail)
    }
}
