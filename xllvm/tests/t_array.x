let ints = [] as [integer]
for i in 0..17 {
    ints.push(i)
}
println(ints.length())
println(ints[16])

let doubles = array_filled_double(2, 1.25)
doubles.push(2.5)
println(doubles[0])
println(doubles[2])

let words = ["first", "second"]
words.push("third")
println(words[0])
println(words[2])
