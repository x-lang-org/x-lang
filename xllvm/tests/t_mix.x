function main() {
    let v0 = 1
    let v1 = v0 ^ (v0 >> 30)
    let v2 = v1 * 0xbf58476d1ce4e5b9
    let v3 = v2 ^ (v2 >> 27)
    let v4 = v3 * 0x94d049bb133111eb
    println(v1)
    println(v2)
    println(v3)
    println(v4)
    println(v4 ^ (v4 >> 31))
}
