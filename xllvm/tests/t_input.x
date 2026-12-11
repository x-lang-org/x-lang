external "c" function x_atof_range(values: [integer], start: integer, end: integer) -> float

function display_line() -> unit {
    match read_line() {
        Ok(line) => { println(line.length()) },
        Err(error) => { println(-1) },
    }
}

display_line()
display_line()
display_line()
display_line()
println(x_atof_range([120, 50, 46, 53, 121], 1, 4))
