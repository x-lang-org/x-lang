function main() {
    let dec = 42
    let grouped = 1_000_000
    let hex = 0xFF_00
    let bin = 0b1010_0101
    let oct = 0o755
    let zero = 0
    let flt = 3.5
    let exp = 1.5e3
    let negexp = 2e-3
    print(dec + grouped)
    print(hex + bin + oct + zero)
    print(flt == 3.5)
    print(exp == 1500.0)
    print(negexp == 0.002)
}
