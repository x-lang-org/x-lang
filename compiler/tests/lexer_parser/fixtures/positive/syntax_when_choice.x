choice Shape {
    circle(radius: float),
    rect(width: float, height: float),
    empty,
}

function describe(s: Shape) -> string {
    when s is {
        Shape.circle(radius: r) if r > 1.0 => { return "big circle" }
        Shape.circle(radius: r) => { return "circle" }
        Shape.rect(width: w, height: h) if w == h => { return "square" }
        Shape.rect(width: _, height: _) => { return "rect" }
        Shape.empty => { return "empty" }
    }
    return "?"
}

function main() {
    print(describe(Shape.circle(radius: 2.0)))
    print(describe(Shape.circle(radius: 0.5)))
    print(describe(Shape.rect(width: 3.0, height: 3.0)))
    print(describe(Shape.rect(width: 2.0, height: 4.0)))
    print(describe(Shape.empty))
    print(Shape.circle(3.0))
}
