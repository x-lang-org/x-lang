// Selfhost acceptance fixture: compiles a tiny X module-style program and
// verifies that records, choices, closures and string builders lower and run
// identically under every backend and optimization mode.

record Point {
    x: integer,
    y: integer,
    function sum(self) -> integer {
        return self.x + self.y
    }
}

choice Shape {
    circle(radius: integer),
    rect(width: integer, height: integer),
    dot,
}

function area(shape: Shape) -> integer {
    when shape is {
        Shape.circle(radius: r) => { return 3 * r * r }
        Shape.rect(width: w, height: h) => { return w * h }
        Shape.dot => { return 0 }
    }
    return 0
}

function make_adder(base: integer) -> function(integer) -> integer {
    return function (x: integer) -> integer {
        return base + x
    }
}

function main() {
    let mutable p = Point(x: 2, y: 3)
    p.x += 4
    print("point=" + string(p.sum()))
    let shapes = [
        Shape.circle(radius: 2),
        Shape.rect(width: 3, height: 5),
        Shape.dot,
    ]
    let mutable total = 0
    for s in shapes {
        total += area(s)
    }
    print("areas=" + string(total))
    let add10 = make_adder(10)
    print("closure=" + string(add10(5)))
    let mutable sb = new_string_builder()
    let mutable i = 0
    while i < 5 {
        sb.append_char((('a' as integer) + i) as character)
        sb.append_integer(i)
        i += 1
    }
    print("builder=" + sb.to_string() + ":" + string(sb.to_string().length()))
    let mutable counts: {string: integer} = {}
    for word in ["red", "green", "red", "blue", "green", "red"] {
        if word in counts then {
            counts[word] = counts[word] + 1
        } else {
            counts[word] = 1
        }
    }
    print("map=" + string(counts["red"]) + "," + string(counts["green"]) + "," + string(counts["blue"]))
    let mutable nums = [5, 3, 8, 1, 9, 2]
    let n = nums.length()
    let mutable i1 = 0
    while i1 < n {
        let mutable j = 0
        while j < n - 1 - i1 {
            if nums[j] > nums[j + 1] then {
                let t = nums[j]
                nums[j] = nums[j + 1]
                nums[j + 1] = t
            }
            j += 1
        }
        i1 += 1
    }
    let mutable sorted = ""
    for v in nums {
        sorted = sorted + string(v)
    }
    print("sorted=" + sorted)
}
