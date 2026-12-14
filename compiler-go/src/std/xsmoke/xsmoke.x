module std.xsmoke

function helper(x: integer) -> integer {
    return x + 1
}

export function add(a: integer, b: integer) -> integer {
    return helper(a) + b - 1
}

export struct Counter {
    export value: integer,
    secret: integer,
}

export function new_counter(init: integer) -> Counter {
    return Counter {value: init, secret: 42}
}

export function (mutable self: &Counter).inc(delta: integer) -> integer {
    self.value += delta
    return self.value
}

export function (self: Counter).get() -> integer {
    return self.value + self.secret
}

export interface Greeter {
    function greet() -> string
}

export struct Person {
    export name: string,
}

export function (self: Person).greet() -> string {
    return "hi, " + self.name
}

export struct MyErr {
    export msg: string,
}

export function (self: MyErr).error() -> string {
    return self.msg
}

export function make_error(msg: string) -> Error {
    return MyErr {msg: msg}
}

export function max_of<T: Comparable>(a: T, b: T) -> T {
    if a == b {
        return a
    }
    return b
}

export function slice_ops() -> integer {
    let mutable s: [integer] = []
    s = s.appending(10)
    s = s.appending_all([20, 30])
    let dst = ([integer])::with_length(3)
    let copied = dst.copy_from(s)
    if copied != 3 or dst.length() != 3 or dst.capacity() < 3 {
        return -1
    }
    let mutable sum = 0
    for i in 0..<dst.length() {
        sum += dst[i]
    }
    return sum
}

export function map_ops() -> integer {
    let mutable m = {"a": 1, "b": 2}
    m.remove("a")
    let n = m.length()
    m.clear()
    return n * 10 + m.length()
}

export function chan_ops() -> integer {
    let ch = Channel<integer>::new(2)
    ch.send(7)
    ch.send(8)
    let a = ch.receive()
    let (b, ok) = ch.receive()
    ch.close()
    let (c, ok2) = ch.receive()
    if not ok or ok2 {
        return -1
    }
    return a + b + c
}

export function when_value(x: integer) -> string {
    when x is {
        1 => { return "one" }
        2, 3 => { return "few" }
        _ => { return "other" }
    }
}

export function when_type(e: Error) -> string {
    when e is {
        MyErr as me => { return "my:" + me.msg }
        _ => { return "nil-or-other" }
    }
}

export function when_type_no_bind(v: any) -> string {
    when v is {
        integer => { return "int" }
        string => { return "str" }
        _ => { return "other" }
    }
}
