choice Shape {
    circle(radius: integer),
    rect(width: integer, height: integer),
    point,
    tagged(label: string, value: integer),
}
function describe(s: Shape) -> string {
    when s is {
        Shape.circle(radius: r) if r > 10 => { return "big-circle:" + string(r) }
        Shape.circle(radius: r) => { return "circle:" + string(r) }
        Shape.rect(height: h, width: w) if w == h => { return "square:" + string(w * h) }
        Shape.rect(width: w, height: h) => { return "rect:" + string(w * h) }
        Shape.tagged(label: name, value: v) if v > 0 => { return name + ":" + string(v) }
        Shape.tagged(label: name, value: v) => { return name + "!" + string(v) }
        Shape.point => { return "point" }
    }
    return "none"
}
function grade(n: integer) -> string {
    when n is {
        0, 1 => { return "low" }
        x if x > 90 => { return "high" }
        n if n > 50 => { return "mid" }
        _ => { return "other" }
    }
    return "?"
}
function main() {
    print(describe(Shape.circle(radius: 4)))
    print(describe(Shape.circle(radius: 12)))
    print(describe(Shape.rect(width: 3, height: 5)))
    print(describe(Shape.rect(width: 4, height: 4)))
    print(describe(Shape.tagged(label: "k", value: 7)))
    print(describe(Shape.tagged(label: "k", value: -1)))
    print(describe(Shape.point))
    print(grade(0))
    print(grade(1))
    print(grade(95))
    print(grade(60))
    print(grade(20))
}
