function classify(x: integer) -> string {
    when x is {
        0 => { return "zero" }
        1, 2, 3 => { return "small" }
        n if n < 0 => { return "negative" }
        _ => { return "big" }
    }
    return "?"
}

function tuple_pattern(p: (integer, string)) -> string {
    when p is {
        (0, s) => { return "zero:" + s }
        (n, s) if n > 1 => { return "big:" + s }
        (_, s) => { return "other:" + s }
    }
    return ""
}

function type_pattern(value: any) -> string {
    when value is {
        type integer => { return "int" }
        type string named s => { return "str:" + s }
        _ => { return "other" }
    }
    return "?"
}

function char_pattern(c: character) -> string {
    when c is {
        'a' => { return "a" }
        '\n' => { return "nl" }
        _ => { return "?" }
    }
    return ""
}

function main() {
    print(classify(0))
    print(classify(2))
    print(classify(-5))
    print(classify(9))
    print(tuple_pattern((0, "a")))
    print(tuple_pattern((3, "b")))
    print(tuple_pattern((1, "c")))
    print(type_pattern(5))
    print(type_pattern("hi"))
    print(type_pattern(true))
    print(char_pattern('a'))
    print(char_pattern('\n'))
    print(char_pattern('z'))
}
