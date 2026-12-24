function order_return() -> integer {
    let mutable x = 0
    try {
        x = 1
        return x
    } catch e {
        x = 50
        return x
    } finally {
        x = 99
        print("fin-return=" + string(x))
    }
}
function order_break() -> integer {
    let mutable i = 0
    while i < 4 {
        i += 1
        try {
            if i == 2 then { print("break-path"); break }
            if i == 1 then { continue }
            print("body-" + string(i))
        } finally {
            print("fin-loop-" + string(i))
        }
    }
    return i
}
function order_throw() -> string {
    try {
        try {
            throw "boom"
        } finally {
            print("inner-finally")
        }
    } catch e: string {
        print("caught:" + e)
        return "handled:" + e
    } finally {
        print("outer-finally")
    }
}
function typed_catch(which: integer) -> string {
    try {
        if which == 0 then {
            throw "text"
        } else {
            throw 123
        }
    } catch value: string {
        return "string:" + value
    } catch value: integer {
        return "int:" + string(value)
    }
    return "none"
}
function main() {
    print("ret=" + string(order_return()))
    print("brk=" + string(order_break()))
    print("thr=" + order_throw())
    print(typed_catch(0))
    print(typed_catch(1))
}
