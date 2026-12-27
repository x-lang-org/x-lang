// Selfhost acceptance fixture: tiny program used by CLI parity and pipeline
// smoke checks (`x check`, `x xir`, `x build --emit-c`, `x run`, `x diff-opt`).

function greet(name: string) -> string {
    return "hello, " + name + "!"
}

function main() {
    print(greet("selfhost"))
    let values = [3, 1, 4, 1, 5, 9, 2, 6]
    let mutable total = 0
    for v in values {
        total += v
    }
    print("sum=" + string(total))
    let mutable counts: {string: integer} = {}
    for word in ["a", "b", "a", "c", "a"] {
        if word in counts then {
            counts[word] = counts[word] + 1
        } else {
            counts[word] = 1
        }
    }
    print("a=" + string(counts["a"]))
}
