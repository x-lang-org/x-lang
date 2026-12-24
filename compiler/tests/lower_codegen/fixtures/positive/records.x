record Point {
    x: integer,
    y: integer,
    function shift(mutable self, dx: integer, dy: integer) {
        self.x += dx
        self.y += dy
    }
    function sum(self) -> integer {
        return self.x + self.y
    }
}
record Segment {
    start: Point,
    end: Point,
}
function main() {
    let mutable p = Point(x: 1, y: 2)
    p.x += 3
    p.y = p.x + p.y
    print(string(p.x) + "," + string(p.y))
    p.shift(dx: 4, dy: 6)
    print(string(p.x) + "," + string(p.y) + "," + string(p.sum()))
    let seg = Segment(start: Point(x: 1, y: 1), end: Point(x: 4, y: 5))
    print(string(seg.end.x - seg.start.x) + "," + string(seg.end.y - seg.start.y))
    let copy = Point(y: 10, x: 20)
    print(string(copy.x) + "," + string(copy.y))
    let mutable points = [Point(x: 1, y: 2), Point(x: 3, y: 4)]
    points[1].x = 30
    print(string(points[1].x))
}
