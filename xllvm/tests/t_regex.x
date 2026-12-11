external "c" function regex_match_count(text: string, pattern: string) -> integer
external "c" function regex_replace_all(text: string, pattern: string, replacement: string) -> string

println(regex_match_count("aaaa", "aa|a"))
println(regex_match_count("azbz", "[ab]z"))
println(regex_match_count("café", "é"))
println(regex_replace_all("ababa", "ab|a", "XY"))
println(regex_replace_all("ababa", "a|ab", ""))
println(regex_replace_all("", "a", "x"))
