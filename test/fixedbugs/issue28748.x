// run

// X 0.0.1 — test/fixedbugs/issue28748.x
module main

import fmt
import reflect
import strings

function main() {
    defer function() {
        let e = recover()
        if e == nil {
            panic("should have panicked")
        }
        let text = fmt::sprintf("%s", e)
        if not strings::has_prefix(text, "reflect:") {
            panic("wanted a reflect error, got this instead:\n" + text)
        }
    }()
    let r = assert_as<() -> Error>(reflect::make_func(reflect::type_of(function() -> Error {
        return nil
    }), function(args: [reflect::Value]) -> [reflect::Value] {
        let x: [reflect::Value; 1] = ([reflect::Value; 1])::zero()
        return x[..]
    }).interface())
    r()
}
