function mix64(z: integer) -> integer {
    let v0 = z
    let v1 = v0 ^ (v0 >> 30)
    let v2 = v1 * 0xbf58476d1ce4e5b9
    let v3 = v2 ^ (v2 >> 27)
    let v4 = v3 * 0x94d049bb133111eb
    v4 ^ (v4 >> 31)
}
class Rng {
    let mutable state: integer
    new(seed: integer) { this.state = seed }
    function next() -> integer {
        this.state = this.state + 0x9e3779b97f4a7c15
        mix64(this.state)
    }
    function unit() -> float {
        (this.next() >> 40) as float * (1.0 / 16777216.0)
    }
}
function main() {
    println(mix64(0))
    println(mix64(1))
    let rng = Rng(0x1234)
    println(rng.next())
    println(rng.next())
    println(rng.unit())
}
