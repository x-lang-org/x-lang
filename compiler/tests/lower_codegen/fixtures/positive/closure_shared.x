function make_pair() -> (function() -> integer, function(integer)) {
    let mutable n = 10
    let get = function () -> integer { return n }
    let add = function (d: integer) { n += d }
    return (get, add)
}
function make_counter(start: integer) -> function() -> integer {
    let mutable n = start
    return function () -> integer {
        n += 1
        return n
    }
}
function apply(f: function(integer) -> integer, x: integer) -> integer {
    return f(x)
}
function main() {
    let (get, add) = make_pair()
    add(5)
    print("shared=" + string(get()))
    add(-2)
    print("shared2=" + string(get()))
    let c1 = make_counter(5)
    let c2 = make_counter(0)
    print(string(c1()) + "," + string(c1()) + "," + string(c2()))
    let double = function (x: integer) -> integer { return x * 2 }
    print(string(apply(double, 21)))
    let mutable outer = 1
    let bump = function () { outer += 10 }
    bump()
    bump()
    print("outer=" + string(outer))
}
