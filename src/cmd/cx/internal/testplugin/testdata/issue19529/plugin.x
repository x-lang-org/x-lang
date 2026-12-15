module main

import reflect

export struct Foo {
    export bar: string `json:"Bar@baz,omitempty"`,
}

export function f() {
    println(reflect::type_of(Foo {}).field(0).tag)
}

function main() {
}
