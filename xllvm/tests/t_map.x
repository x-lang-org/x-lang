function option_value(value: Option) -> integer {
    return match value {
        Some(n) => n as integer,
        None => -1,
    }
}

function main() {
    let map = Map()
    println(option_value(get(map, "missing")))
    println(option_value(put(map, "key", 11)))
    println(option_value(put(map, "k" + "ey", 22)))
    println(option_value(get(map, "key")))
    for i in 0..20 {
        put(map, i as string, i * 2)
    }
    println(option_value(get(map, "19")))
    println(option_value(get(map, "key")))
}
