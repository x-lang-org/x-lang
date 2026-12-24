function describe(c: character) -> string {
    when c is {
        'x' => { return "x" }
        '\n' => { return "newline" }
        '\x41' => { return "A" }
        '\u03B1' => { return "alpha" }
        '\'' => { return "quote" }
        '\\' => { return "slash" }
        '\0' => { return "nul" }
        _ => { return "other" }
    }
    return "?"
}

function main() {
    print(describe('x'))
    print(describe('\n'))
    print(describe('\x41'))
    print(describe('\u03B1'))
    print(describe('\''))
    print(describe('\\'))
    print(describe('\0'))
    print(describe('中'))
}
