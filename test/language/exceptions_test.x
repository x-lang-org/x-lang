function may_fail(flag: boolean) -> integer {
    if flag then {
        throw "boom"
    }
    return 7
}

function catch_typed(which: integer) -> string {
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

function catch_any() -> string {
    try {
        throw "plain"
    } catch problem {
        return "any:" + problem
    }
}

function finally_paths(flag: boolean) -> integer {
    let mutable x = 0
    try {
        x = 1
        if flag then {
            throw "bad"
        }
        x = 2
    } catch problem: string {
        x = 3
        print("caught " + problem)
    } finally {
        x += 10
        print("finally " + string(x))
    }
    return x
}

function return_with_finally() -> integer {
    let mutable x = 1
    try {
        x = 2
        return x
    } finally {
        x = 99
        print("return finally " + string(x))
    }
}

function loop_with_finally() {
    let mutable i = 0
    while i < 3 {
        try {
            i += 1
            if i == 1 then {
                continue
            }
            if i == 3 then {
                break
            }
            print("body " + string(i))
        } finally {
            print("loop finally " + string(i))
        }
    }
}

function nested_throw(which: integer) -> string {
    try {
        try {
            if which == 0 then {
                throw "inner"
            }
            throw 42
        } catch problem: string {
            throw "wrapped " + problem
        } finally {
            print("inner finally")
        }
    } catch problem: string {
        return "outer " + problem
    } catch value: integer {
        return "outer int " + string(value)
    } finally {
        print("outer finally")
    }
    return "unreachable"
}

function closure_throw() -> string {
    let f = function () -> integer {
        throw "from closure"
    }
    try {
        return string(f())
    } catch problem: string {
        return "caught " + problem
    }
}

function main() {
    print(may_fail(false))
    print(catch_typed(0))
    print(catch_typed(1))
    print(catch_any())
    print(finally_paths(false))
    print(finally_paths(true))
    print(return_with_finally())
    loop_with_finally()
    print(nested_throw(0))
    print(nested_throw(1))
    print(closure_throw())
}
