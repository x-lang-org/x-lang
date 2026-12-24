record Point {
    x: integer,
    y: integer,
}

choice Shape {
    circle(radius: integer),
    empty,
}

function add(a: integer, b: integer) -> integer {
    return a + b
}

function describe(s: Shape) -> string {
    when s is {
        Shape.circle(radius: r) => { return "r:" + string(r) }
        Shape.empty => { return "empty" }
    }
    return "?"
}

function main() {
    let mutable total = 0
    for i in 0 until 3 {
        total += i
    }
    let p = Point(x: 1, y: 2)
    let xs = [10, 20, 30]
    let part = xs[from 0 until 2]
    print(add(total, p.x) + part[0])
    print(describe(Shape.circle(radius: 4)))
}
