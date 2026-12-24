function main() {
    let mutable x = 10
    x = x + 5
    x += 2
    x -= 1
    x *= 2
    x /= 3
    x %= 7
    print(string(x))
    let immutable = 42
    print(string(immutable))
    let mutable flag = false
    flag = true
    print(string(flag))
    let a = 0
    if true then {
        let a = 5
        print(string(a))
    }
    print(string(a))
    let mutable bits = 6
    bits &= 3
    print(string(bits))
    bits |= 8
    bits ^= 1
    bits <<= 2
    bits >>= 1
    print(string(bits))
    let (t0, t1) = (3, 4)
    print(string(t0) + "," + string(t1))
    print(string(7 is integer) + "," + string(7 is string))
    print(string(3 as string) == "3")
}
