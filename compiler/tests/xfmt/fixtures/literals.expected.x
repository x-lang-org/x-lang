function literals() -> string {
    let dec = 0
    let big = 1_000_000
    let hex = 0xDEAD_beef
    let bin = 0b1010_0101
    let oct = 0o755
    let flt = 3.14159
    let exp = 2.5e-3
    let chr = 'a'
    let esc = '\n'
    let uni = '\u03b1'
    let yes = true
    let no = false
    let nothing = none
    let empty = ()
    let text = "line\n\ttab \"quoted\" \\ {dec + 1} {{literal}} \x41"
    let nested = "outer { "inner {dec}" } end"
    let raw = `raw {dec} // not comment "quoted"`
    let multiline = `first
second
  indented`
    return text
}
function main() {
    print(literals())
}
