import errors
import testing

function range_continue() -> integer {
    let mutable total = 0
    for i in 0 until 10 {
        if i % 2 == 0 then { continue }
        total += i
    }
    return total
}

function while_if_else_continue() -> integer {
    let mutable i = 0
    let mutable total = 0
    while i < 8 {
        i += 1
        if i == 2 or i == 3 then {
            continue
        } else if i == 5 then {
            total += 100
            continue
        } else {
            total += i
        }
    }
    return total
}

function when_continue() -> integer {
    let mutable i = 0
    let mutable total = 0
    while i < 6 {
        i += 1
        when i is {
            2 => { continue }
            3, 4 => { total += 30; continue }
            _ => { total += i }
        }
    }
    return total
}

function labeled_continue() -> integer {
    let mutable i = 0
    let mutable total = 0
    outer: while i < 4 {
        i += 1
        let mutable j = 0
        while j < 4 {
            j += 1
            if j == 2 then { continue }
            if i == 3 and j == 3 then { continue outer }
            total += i * 10 + j
        }
    }
    return total
}

function try_finally_continue() -> integer {
    let mutable i = 0
    let mutable total = 0
    let mutable finals = 0
    while i < 4 {
        i += 1
        try {
            if i == 2 then { continue }
            total += i
        } finally {
            finals += 1
        }
    }
    return total * 100 + finals
}

function guarded_when(x: integer) -> string {
    when x is {
        n if n > 10 => { return "big" }
        n if n > 0 => { return "pos" }
        0 => { return "zero" }
        _ => { return "neg" }
    }
    return "none"
}

function make_result(okval: boolean, v: integer) -> Result<integer, Error> {
    let mutable r: Result<integer, Error> = Result.ok(value: v)
    if not okval then {
        r = Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "m"))
    }
    return r
}

function result_order(okval: boolean) -> string {
    let r = make_result(okval, 3)
    when r is {
        Result.ok(value: v) => { return "ok:{v}" }
        Result.error(problem: e) => { return "err:{errors.kind_code(e.kind)}" }
    }
    return "none"
}

function result_reverse_order(okval: boolean) -> string {
    let r = make_result(okval, 4)
    when r is {
        Result.error(problem: e) => { return "err:{errors.kind_code(e.kind)}" }
        Result.ok(value: v) => { return "ok:{v}" }
    }
    return "none"
}

function branch_expr_calls() {
    let mutable count = 0
    let r = Result.ok(value: 9)
    when r is {
        Result.ok(value: v) => {
            testing.is_true(v == 9)
            count += 1
        }
        Result.error(problem: e) => {
            testing.fail("unexpected")
        }
    }
    when r is {
        Result.error(problem: e) => {
            testing.fail("unexpected2")
        }
        Result.ok(value: v) => {
            testing.is_true(v == 9, "value should be 9")
            count += 1
        }
    }
    return count
}

function main() {
    print("range={range_continue()}\n")
    print("while={while_if_else_continue()}\n")
    print("when={when_continue()}\n")
    print("labeled={labeled_continue()}\n")
    print("try={try_finally_continue()}\n")
    print("guards={guarded_when(20)},{guarded_when(5)},{guarded_when(0)},{guarded_when(-1)}\n")
    print("order={result_order(true)},{result_order(false)}\n")
    print("reverse={result_reverse_order(true)},{result_reverse_order(false)}\n")
    print("expr={branch_expr_calls()}\n")
}
