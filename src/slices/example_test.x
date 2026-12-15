// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/slices/example_test.x
module slices_test

import cmp
import fmt
import slices
import strconv
import strings

export function example_binary_search() {
    let names = ["Alice", "Bob", "Vera"]
    let (mutable n, mutable found) = slices::binary_search(names, "Vera")
    fmt::println("Vera:", n, found)
    (n, found) = slices::binary_search(names, "Bill")
    fmt::println("Bill:", n, found)
}

export function example_binary_search_func() {
    struct Person {
        export name: string,
        export age: integer,
    }
    let people: [Person] = [Person { name: "Alice", age: 55 }, Person { name: "Bob", age: 24 }, Person { name: "Gopher", age: 13 }]
    let (n, found) = slices::binary_search_func(people, Person { name: "Bob", age: 0 }, function(a: Person, b: Person) -> integer {
        return strings::compare(a.name, b.name)
    })
    fmt::println("Bob:", n, found)
}

export function example_compact() {
    let mutable seq = [0, 1, 1, 2, 3, 5, 8]
    seq = slices::compact(seq)
    fmt::println(seq)
}

export function example_compact_func() {
    let mutable names = ["bob", "Bob", "alice", "Vera", "VERA"]
    names = slices::compact_func(names, strings::equal_fold)
    fmt::println(names)
}

export function example_compare() {
    let names = ["Alice", "Bob", "Vera"]
    fmt::println("Equal:", slices::compare(names, ([string]) { "Alice", "Bob", "Vera" }))
    fmt::println("V < X:", slices::compare(names, ([string]) { "Alice", "Bob", "Xena" }))
    fmt::println("V > C:", slices::compare(names, ([string]) { "Alice", "Bob", "Cat" }))
    fmt::println("3 > 2:", slices::compare(names, ([string]) { "Alice", "Bob" }))
}

export function example_compare_func() {
    let numbers = [0, 43, 8]
    let strings = ["0", "0", "8"]
    let result = slices::compare_func(numbers, strings, function(n: integer, s: string) -> integer {
        let (sn, err) = strconv::atoi(s)
        if err != nil {
            return 1
        }
        return cmp::compare(n, sn)
    })
    fmt::println(result)
}

export function example_contains_func() {
    let numbers = [0, 42, -10, 8]
    let has_negative = slices::contains_func(numbers, function(n: integer) -> boolean {
        return n < 0
    })
    fmt::println("Has a negative:", has_negative)
    let has_odd = slices::contains_func(numbers, function(n: integer) -> boolean {
        return n % 2 != 0
    })
    fmt::println("Has an odd number:", has_odd)
}

export function example_delete() {
    let mutable letters = ["a", "b", "c", "d", "e"]
    letters = slices::delete(letters, 1, 4)
    fmt::println(letters)
}

export function example_delete_func() {
    let mutable seq = [0, 1, 1, 2, 3, 5, 8]
    seq = slices::delete_func(seq, function(n: integer) -> boolean {
        return n % 2 != 0
    })
    fmt::println(seq)
}

export function example_equal() {
    let numbers = [0, 42, 8]
    fmt::println(slices::equal(numbers, ([integer]) { 0, 42, 8 }))
    fmt::println(slices::equal(numbers, ([integer]) { 10 }))
}

export function example_equal_func() {
    let numbers = [0, 42, 8]
    let strings = ["000", "42", "0o10"]
    let equal = slices::equal_func(numbers, strings, function(n: integer, s: string) -> boolean {
        let (sn, err) = strconv::parse_int(s, 0, 64)
        if err != nil {
            return false
        }
        return n == sn as integer
    })
    fmt::println(equal)
}

export function example_index() {
    let numbers = [0, 42, 8]
    fmt::println(slices::index(numbers, 8))
    fmt::println(slices::index(numbers, 7))
}

export function example_index_func() {
    let numbers = [0, 42, -10, 8]
    let i = slices::index_func(numbers, function(n: integer) -> boolean {
        return n < 0
    })
    fmt::println("First negative at index", i)
}

export function example_insert() {
    let mutable names = ["Alice", "Bob", "Vera"]
    names = slices::insert(names, 1, "Bill", "Billie")
    names = slices::insert(names, names.length(), "Zac")
    fmt::println(names)
}

export function example_is_sorted() {
    fmt::println(slices::is_sorted(([string]) { "Alice", "Bob", "Vera" }))
    fmt::println(slices::is_sorted(([integer]) { 0, 2, 1 }))
}

export function example_is_sorted_func() {
    let names = ["alice", "Bob", "VERA"]
    let is_sorted_insensitive = slices::is_sorted_func(names, function(a: string, b: string) -> integer {
        return strings::compare(strings::to_lower(a), strings::to_lower(b))
    })
    fmt::println(is_sorted_insensitive)
    fmt::println(slices::is_sorted(names))
}

export function example_max() {
    let numbers = [0, 42, -10, 8]
    fmt::println(slices::max(numbers))
}

export function example_max_func() {
    struct Person {
        export name: string,
        export age: integer,
    }
    let people: [Person] = [Person { name: "Gopher", age: 13 }, Person { name: "Alice", age: 55 }, Person { name: "Vera", age: 24 }, Person { name: "Bob", age: 55 }]
    let first_oldest = slices::max_func(people, function(a: Person, b: Person) -> integer {
        return cmp::compare(a.age, b.age)
    })
    fmt::println(first_oldest.name)
}

export function example_min() {
    let numbers = [0, 42, -10, 8]
    fmt::println(slices::min(numbers))
}

export function example_min_func() {
    struct Person {
        export name: string,
        export age: integer,
    }
    let people: [Person] = [Person { name: "Gopher", age: 13 }, Person { name: "Bob", age: 5 }, Person { name: "Vera", age: 24 }, Person { name: "Bill", age: 5 }]
    let first_youngest = slices::min_func(people, function(a: Person, b: Person) -> integer {
        return cmp::compare(a.age, b.age)
    })
    fmt::println(first_youngest.name)
}

export function example_replace() {
    let mutable names = ["Alice", "Bob", "Vera", "Zac"]
    names = slices::replace(names, 1, 3, "Bill", "Billie", "Cat")
    fmt::println(names)
}

export function example_reverse() {
    let names = ["alice", "Bob", "VERA"]
    slices::reverse(names)
    fmt::println(names)
}

export function example_sort() {
    let small_ints: [int8] = [0, 42, -10, 8]
    slices::sort(small_ints)
    fmt::println(small_ints)
}

export function example_sort_func_case_insensitive() {
    let names = ["Bob", "alice", "VERA"]
    slices::sort_func(names, function(a: string, b: string) -> integer {
        return strings::compare(strings::to_lower(a), strings::to_lower(b))
    })
    fmt::println(names)
}

export function example_sort_func_multi_field() {
    struct Person {
        export name: string,
        export age: integer,
    }
    let people: [Person] = [Person { name: "Gopher", age: 13 }, Person { name: "Alice", age: 55 }, Person { name: "Bob", age: 24 }, Person { name: "Alice", age: 20 }]
    slices::sort_func(people, function(a: Person, b: Person) -> integer {
        {
            let n = strings::compare(a.name, b.name)
            if n != 0 {
                return n
            }
        }
        return cmp::compare(a.age, b.age)
    })
    fmt::println(people)
}

export function example_sort_stable_func() {
    struct Person {
        export name: string,
        export age: integer,
    }
    let people: [Person] = [Person { name: "Gopher", age: 13 }, Person { name: "Alice", age: 20 }, Person { name: "Bob", age: 24 }, Person { name: "Alice", age: 55 }]
    slices::sort_stable_func(people, function(a: Person, b: Person) -> integer {
        return strings::compare(a.name, b.name)
    })
    fmt::println(people)
}

export function example_clone() {
    let numbers = [0, 42, -10, 8]
    let mutable clone = slices::clone(numbers)
    fmt::println(clone)
    clone[2] = 10
    fmt::println(numbers)
    fmt::println(clone)
}

export function example_grow() {
    let numbers = [0, 42, -10, 8]
    let grow = slices::grow(numbers, 2)
    fmt::println(numbers.capacity())
    fmt::println(grow)
    fmt::println(grow.length())
    fmt::println(grow.capacity())
}

export function example_clip() {
    let a = ([integer; 10]) { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }
    let s = a[..<4].with_max_capacity(10)
    let clip = slices::clip(s)
    fmt::println(s.capacity())
    fmt::println(clip)
    fmt::println(clip.length())
    fmt::println(clip.capacity())
}

export function example_concat() {
    let s1 = [0, 1, 2, 3]
    let s2 = [4, 5, 6]
    let concat = slices::concat(s1, s2)
    fmt::println(concat)
}

export function example_contains() {
    let numbers = [0, 1, 2, 3]
    fmt::println(slices::contains(numbers, 2))
    fmt::println(slices::contains(numbers, 4))
}

export function example_repeat() {
    let numbers = [0, 1, 2, 3]
    let repeat = slices::repeat(numbers, 2)
    fmt::println(repeat)
}

export function example_all() {
    let names = ["Alice", "Bob", "Vera"]
    for (i, v) in slices::all(names) {
        fmt::println(i, ":", v)
    }
}

export function example_backward() {
    let names = ["Alice", "Bob", "Vera"]
    for (i, v) in slices::backward(names) {
        fmt::println(i, ":", v)
    }
}

export function example_values() {
    let names = ["Alice", "Bob", "Vera"]
    for v in slices::values(names) {
        fmt::println(v)
    }
}

export function example_append_seq() {
    let seq = function(yield: (integer) -> boolean) {
        {
            let mutable i = 0
            while i < 10 {
                if not yield(i) {
                    return
                }
                i += 2
            }
        }
    }
    let s = slices::append_seq(([integer]) { 1, 2 }, seq)
    fmt::println(s)
}

export function example_collect() {
    let seq = function(yield: (integer) -> boolean) {
        {
            let mutable i = 0
            while i < 10 {
                if not yield(i) {
                    return
                }
                i += 2
            }
        }
    }
    let s = slices::collect(seq)
    fmt::println(s)
}

export function example_sorted() {
    let seq = function(yield: (integer) -> boolean) {
        let mutable flag = -1
        {
            let mutable i = 0
            while i < 10 {
                flag = -flag
                if not yield(i * flag) {
                    return
                }
                i += 2
            }
        }
    }
    let s = slices::sorted(seq)
    fmt::println(s)
    fmt::println(slices::is_sorted(s))
}

export function example_sorted_func() {
    let seq = function(yield: (integer) -> boolean) {
        let mutable flag = -1
        {
            let mutable i = 0
            while i < 10 {
                flag = -flag
                if not yield(i * flag) {
                    return
                }
                i += 2
            }
        }
    }
    let sort_func = function(a: integer, b: integer) -> integer {
        return cmp::compare(b, a)
    }
    let s = slices::sorted_func(seq, sort_func)
    fmt::println(s)
}

export function example_sorted_stable_func() {
    struct Person {
        export name: string,
        export age: integer,
    }
    let people: [Person] = [
        Person { name: "Gopher", age: 13 }, Person { name: "Alice", age: 20 },
        Person { name: "Bob", age: 5 }, Person { name: "Vera", age: 24 },
        Person { name: "Zac", age: 20 }
    ]
    let sort_func = function(x: Person, y: Person) -> integer {
        return cmp::compare(x.age, y.age)
    }
    let s = slices::sorted_stable_func(slices::values(people), sort_func)
    fmt::println(s)
}

export function example_chunk() {
    struct Person {
        export name: string,
        export age: integer,
    }
    type People = [Person]
    let people = People { Person { name: "Gopher", age: 13 }, Person { name: "Alice", age: 20 }, Person { name: "Bob", age: 5 }, Person { name: "Vera", age: 24 }, Person { name: "Zac", age: 15 } }
    for c in slices::chunk(people, 2) {
        fmt::println(c)
    }
}
