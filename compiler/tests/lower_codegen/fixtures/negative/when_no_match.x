choice C { a, b }
function main() {
    let c = C.a
    when c is {
        C.b => { print("b") }
    }
    print("after")
}
