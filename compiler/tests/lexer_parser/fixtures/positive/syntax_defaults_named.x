function greet(name: string, greeting: string = "hello", punct: string = "!") -> string {
    return "{greeting} {name}{punct}"
}

function add(a: integer, b: integer = 10, c: integer = 100) -> integer {
    return a + b + c
}

function main() {
    print(greet("world"))
    print(greet("world", punct: "?"))
    print(greet(greeting: "hi", name: "x", punct: "."))
    print(add(1))
    print(add(1, 2))
    print(add(1, c: 3))
    print(add(b: 5, a: 2, c: 7))
}
