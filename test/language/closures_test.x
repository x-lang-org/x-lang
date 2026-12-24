function add(a: integer, b: integer) -> integer {
    return a + b
}

function apply(f: function(integer) -> integer, x: integer) -> integer {
    return f(x)
}

function make_adder(base: integer) -> function(integer) -> integer {
    return function (x: integer) -> integer {
        return x + base
    }
}

function make_counter(start: integer) -> function() -> integer {
    let mutable n = start
    return function () -> integer {
        n += 1
        return n
    }
}

function make_shared_counter(start: integer) -> (function() -> integer, function() -> integer) {
    let mutable n = start
    let increment = function () -> integer {
        n += 1
        return n
    }
    let read = function () -> integer {
        return n
    }
    return (increment, read)
}

function call_catching(f: function(integer) -> integer) -> string {
    try {
        return string(f(0))
    } catch problem: string {
        return "caught " + problem
    }
}

function fail_with(_unused: integer) -> integer {
    throw "lambda failure"
}

function main() {
    print(add(3, 4))
    let double = function (x: integer) -> integer {
        return x * 2
    }
    print(double(21))
    print(double(x: 5))
    print(apply(double, 4))
    let add5 = make_adder(5)
    print(add5(10))
    let f: function(integer, integer) -> integer = add
    print(f(3, 4))
    print(f(b: 10, a: 2))
    let mutable base = 10
    let read_base = function () -> integer {
        return base
    }
    base = 20
    print(read_base())
    let counter = make_counter(5)
    print(counter())
    print(counter())
    let (increment, read) = make_shared_counter(7)
    print(increment())
    print(read())
    print(call_catching(fail_with))
}
