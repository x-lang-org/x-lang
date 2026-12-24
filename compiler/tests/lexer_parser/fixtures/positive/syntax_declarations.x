module demo

export alias Number = integer
export newtype Score = integer
export constant ZERO = 0

export record Point {
    x: integer,
    y: integer,
    function sum(self) -> integer {
        return self.x + self.y
    }
}

export record Box<T> {
    name: string,
    value: T,
    function describe(self) -> string {
        return "{self.name}={self.value}"
    }
}

export choice Color {
    red,
    green,
    blue(brightness: integer),
}

export interface Printable {
    function show(self) -> string
    function name(self) -> string
}

function main() {
    let p: Point = Point(x: 1, y: 2)
    let p2 = Point(3, 4)
    let b = Box(value: 3, name: "v")
    let score: Score = 9
    print(p.x + p.y)
    print(p.sum())
    print(p2.sum())
    print(b.describe())
    print(Color.red)
    print(Color.green)
    print(Color.blue(brightness: 7))
    print(ZERO)
    let n: Number = 5
    print(n + score)
}
