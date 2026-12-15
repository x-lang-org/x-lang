module main

import fmt
import cmd.compile.internal.test.testdata.mysort

export struct MyString {
    private string,
}

export function (mutable a_1: &MyString).less(mutable b_1: &MyString) -> boolean {
    return a_1.String < b_1.String
}

function main() {
    mysort::f()
    let mutable sl1 = ([&mysort::MyInt]) { *mysort::my_int { _0: 7 }, *mysort::my_int { _0: 1 }, *mysort::my_int { _0: 4 }, *mysort::my_int { _0: 6 } }
    mysort::sort(sl1)
    fmt::printf("%v %v %v %v\n", sl1[0], sl1[1], sl1[2], sl1[3])
    let mutable sl2 = ([&MyString]) { *MyString { String: "when" }, *MyString { String: "in" }, *MyString { String: "the" }, *MyString { String: "course" }, *MyString { String: "of" } }
    mysort::sort(sl2)
    fmt::printf("%v %v %v %v %v\n", sl2[0], sl2[1], sl2[2], sl2[3], sl2[4])
}
