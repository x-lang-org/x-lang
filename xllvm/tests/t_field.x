class J {
    public let mutable n: integer
    public let mutable arr: [integer]
    public new() {
        this.n = 0
        this.arr = [] as [integer]
    }
}
function bump(s: J) -> unit {
    s.n = s.n + 1
}
function main() {
    let s = J()
    bump(s)
    bump(s)
    println(s.n)
}
