external "c" function x_string_hash(text: string) -> integer
external "c" function x_str_concat(a: string, b: string) -> string
external "c" function x_substring(text: string, start: integer, end: integer) -> string

println("ab" + "cd")
println(x_str_concat(null, "right"))
println(x_str_concat("left", null))
println(x_substring("abcd", -3, 2))
println(x_substring("abcd", 2, 99))
println(x_substring("abcd", 3, 1))
println(x_substring("abcd", 9, 10))
println(x_substring(null, 0, 1))
println("same" == ("sa" + "me"))
println("abc" == "abd")
println("abc" == "ab")
println(x_string_hash("café") == -8969562672729956361)
