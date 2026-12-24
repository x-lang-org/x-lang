import bigint
import errors
import http
import network
import testing

function double_value(x: integer) -> integer {
    return x * 2
}

function describe_error(e: Error) -> string {
    return e.message
}

function main() {
    // errors combinators
    let some = Option.some(value: 21)
    let mapped = errors.option_map(some, double_value)
    testing.equal(errors.option_or(mapped, 0), 42)
    testing.is_true(errors.is_some(errors.option_and_then(some, function_value_to_some)))
    testing.is_none(errors.option_else(Option.none, Option.none))
    let ok_result = Result.ok(value: 4)
    testing.equal(errors.value_or(errors.result_map(ok_result, double_value), 0), 8)
    testing.equal(errors.result_map_or(ok_result, 7, double_value), 8)
    let failed = Result.error(problem: errors.new(kind: ErrorKind.other, message: "boom"))
    let mapped_error = errors.result_map_error(failed, describe_error)
    when mapped_error is {
        Result.error(problem: text) => { testing.equal(text, "boom") }
        Result.ok(value: _v) => { testing.fail("expected error") }
    }
    testing.is_true(errors.is_some(errors.result_err(failed)))
    testing.is_none(errors.result_ok(failed))

    // bigint arithmetic helpers
    let a = bigint.from_integer(48)
    let b = bigint.from_integer(180)
    testing.equal(bigint.to_string(bigint.gcd(a, b)), "12")
    testing.equal(bigint.to_string(bigint.lcm(a, b)), "720")
    testing.equal(bigint.to_string(bigint.pow(bigint.from_integer(2), 10)), "1024")
    testing.equal(bigint.to_string(bigint.pow_mod(bigint.from_integer(2), bigint.from_integer(10), bigint.from_integer(1000))), "24")
    testing.equal(bigint.to_string(bigint.shift_left(bigint.from_integer(3), 10)), "3072")
    testing.equal(bigint.to_string(bigint.shift_right(bigint.from_integer(1024), 5)), "32")
    let root = bigint.sqrt(bigint.parse("123456789012345678901234567890"))
    testing.equal(bigint.to_string(root), "351364182882014")
    testing.is_true(bigint.is_even(bigint.from_integer(4)))
    testing.is_true(bigint.is_odd(bigint.from_integer(5)))

    // http escaping and query values
    testing.equal(http.query_escape("a b&c=d/e"), "a%20b%26c%3Dd%2Fe")
    let decoded = http.query_unescape("hello+world%21")
    when decoded is {
        Result.ok(value: text) => { testing.equal(text, "hello world!") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(http.join_path("http://host/a", ["b", "c"]), "http://host/a/b/c")
    let parsed = http.query_parse("a=1&b=hello+world&a=2&flag")
    when parsed is {
        Result.ok(value: query) => {
            testing.equal(http.query_get_all(query, "a").length(), 2)
            testing.is_true(http.query_has(query, "flag"))
            when http.query_get(query, "b") is {
                Option.some(value: text) => { testing.equal(text, "hello world") }
                Option.none => { testing.fail("missing b") }
            }
            let updated = http.query_set(query, "a", "x&y")
            testing.equal(http.query_encode(updated), "b=hello%20world&flag=&a=x%26y")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // network address helpers
    let loopback = network.parse_ip("127.0.0.1")
    when loopback is {
        Result.ok(value: ip) => {
            testing.is_true(network.ip_is_loopback(ip))
            testing.equal(network.join_host_port(ip.text, 8080), "127.0.0.1:8080")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(network.join_host_port("::1", 80), "[::1]:80")
    let any4 = network.parse_ip("0.0.0.0")
    when any4 is {
        Result.ok(value: ip) => { testing.is_true(network.ip_is_unspecified(ip)) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("errors/http/network/bigint helpers ok")
}

function function_value_to_some(x: integer) -> Option<integer> {
    return Option.some(value: x + 100)
}
