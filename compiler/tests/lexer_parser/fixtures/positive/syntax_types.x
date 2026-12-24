alias IntList = [integer]
alias Dict = {string: integer}
alias Callback = function(integer, string) -> boolean
alias Union = integer | string

record Entry {
    values: IntList,
}

function main() {
    let xs: IntList = [1, 2, 3]
    let d: Dict = {"a": 1, "b": 2}
    print(xs[from 0 until 2])
    print(d["a"] + d["b"])
    let x: any = 5
    if x is integer then {
        let y = x as integer
        print(y + 1)
    }
    print(3 in [1, 2, 3])
    print("b" in {"a": 1, "b": 2})
    let fn: Callback = function (n: integer, s: string) -> boolean { return n > 0 and s == "ok" }
    print(fn(2, "ok"))
    let e = Entry(values: xs)
    print(e.values[1])
}
