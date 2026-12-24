record Value {
    type: string,
    count: integer,
}
function compute(a: integer, b: integer) -> integer {
    let mutable total = 0
    let list = [1, 2, 3]
    let nested = [[1, 2], []]
    let map = {"a": 1, "b": 2}
    let emptyMap = {}
    let emptyList = []
    let unit = ()
    let pair = (a, "two")
    let tupleNested = ((1, 2), (3, 4))
    let (left, right) = pair
    let ch = Channel<receive: integer>()
    let typed: {string: integer} = map
    let v = Value(type: "demo", count: 1)
    let kind = v.type
    let big = ((a + b) * 2 - 3) / 4 % 5
    let cmp = a <= b and a != b or not (a > b)
    let shifted = (a + 1) << 2 & 0xFF | 1 ^ 3
    let rangeOk = a in 0 until 10
    let isInt = a is integer
    let casted = a as integer
    let slice1 = list[from 0 until 2]
    let slice2 = list[from 1]
    let slice3 = list[until 2]
    let slice4 = list[through 2]
    let slice5 = list[:]
    let idx = list[0]
    let doubled = function (x: integer) -> integer {
        return x * 2
    }
    let ch2 = Channel<integer>()
    let result = Value(type: "nested", count: doubled(idx))
    print(result.count, kind, slice5, cmp, shifted, rangeOk, isInt, casted)
    total = big + result.count
    return total + a + b
}
function nested_type(xs2: Result<integer, Option<string>>) -> integer {
    return 0
}
function main() {
    print(compute(2, 3))
}
