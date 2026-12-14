// run

// X 0.0.1 — test/fixedbugs/issue33724.x
module main

import fmt
import runtime.debug
import strings

export struct Inner {
    export err: integer,
}

export function (i: &Inner).not_expected_in_stack_trace() -> integer {
    if i == nil {
        return 86
    }
    return 17 + i.err
}

export struct Outer {
    export inner: Inner,
}

export function (self_recv: &Outer).not_expected_in_stack_trace() -> integer {
    return self_recv.inner.not_expected_in_stack_trace()
}

export function expected_in_stack_trace() {
    let mutable o: &Outer = nil
    println(o.inner.not_expected_in_stack_trace())
}

function main() {
    defer function() {
        {
            let r = recover()
            if r != nil {
                let stacktrace = debug::stack() as string
                if strings::contains(stacktrace, "NotExpectedInStackTrace") {
                    fmt::println("FAIL, stacktrace contains NotExpectedInStackTrace")
                }
                if not strings::contains(stacktrace, "ExpectedInStackTrace") {
                    fmt::println("FAIL, stacktrace does not contain ExpectedInStackTrace")
                }
            } else {
                fmt::println("FAIL, should have panicked but did not")
            }
        }
    }()
    expected_in_stack_trace()
}
