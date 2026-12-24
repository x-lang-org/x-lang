import csv
import errors
import json
import testing

function parse_json_ok(text: string) -> JsonValue {
    let parsed = json.parse(text)
    when parsed is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => {
            testing.fail("json parse failed: " + e.message)
            return JsonValue.json_null
        }
    }
}

function main() {
    // CSV parsing: quoting, embedded line breaks and CRLF endings.
    let parsed = csv.parse("a,b\r\n1,\"x,y\"\r\n\"he said \"\"hi\"\"\",z\r\n")
    when parsed is {
        Result.ok(value: rows) => {
            testing.equal(rows.length(), 3)
            testing.equal(rows[0].length(), 2)
            testing.equal(rows[0][0], "a")
            testing.equal(rows[1][1], "x,y")
            testing.equal(rows[2][0], "he said \"hi\"")
            testing.equal(rows[2][1], "z")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let multiline = csv.parse("\"line1\nline2\",tail")
    when multiline is {
        Result.ok(value: rows) => {
            testing.equal(rows.length(), 1)
            testing.equal(rows[0][0], "line1\nline2")
            testing.equal(rows[0][1], "tail")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let empty = csv.parse("")
    when empty is {
        Result.ok(value: rows) => { testing.equal(rows.length(), 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(csv.parse("a,\"b"), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(csv.parse("a,b\nc"), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(csv.parse("a\"b"), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(csv.parse("a,b", delimiter: '"'), ErrorKind.invalid_input))
    testing.equal(csv.format([["a", "b,c"], ["x", "y"]]), "a,\"b,c\"\nx,y\n")
    testing.equal(csv.format([["a"]], delimiter: ';'), "a\n")
    let rows = [["name", "note"], ["ann", "line1\nline2"], ["bob", "a \"quote\""]]
    let formatted = csv.format(rows)
    let reparsed = csv.parse(formatted)
    when reparsed is {
        Result.ok(value: back) => {
            testing.equal(back.length(), 3)
            testing.equal(back[1][1], "line1\nline2")
            testing.equal(back[2][1], "a \"quote\"")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // JSON strict parsing, accessors and serialization.
    let value = parse_json_ok("{{\"name\":\"world\",\"nums\":[1,-2.5e3,true,false,null],\"s\":\"a\\n\\u4e16\\uD83D\\uDE00\"}}")
    testing.equal(json.stringify(value), "{{\"name\":\"world\",\"nums\":[1,-2.5e3,true,false,null],\"s\":\"a\\n世😀\"}}")
    let pretty = json.stringify(value, pretty: true)
    testing.is_true(pretty.length() > 20)
    when json.object_get(value, "name") is {
        Option.some(value: name_value) => {
            when json.as_string(name_value) is {
                Option.some(value: s) => { testing.equal(s, "world") }
                Option.none => { testing.fail("as_string failed") }
            }
        }
        Option.none => { testing.fail("object_get failed") }
    }
    when json.object_get(value, "nums") is {
        Option.some(value: array_value) => {
            when json.array_get(array_value, 1) is {
                Option.some(value: number_value) => {
                    when json.as_number(number_value) is {
                        Option.some(value: number) => {
                            testing.equal(json.number_text(number), "-2.5e3")
                            when json.number_to_float(number) is {
                                Result.ok(value: f) => { testing.close_enough(f, -2500.0, 1.0e-9) }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Option.none => { testing.fail("as_number failed") }
                    }
                }
                Option.none => { testing.fail("array_get failed") }
            }
        }
        Option.none => { testing.fail("nums missing") }
    }
    let integer_number = parse_json_ok("42")
    when json.as_number(integer_number) is {
        Option.some(value: number) => {
            when json.number_to_integer(number) is {
                Result.ok(value: v) => { testing.equal(v, 42) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Option.none => { testing.fail("number missing") }
    }
    testing.is_true(errors.is_kind(json.parse("1 2"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(json.parse("[1,]"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(json.parse("01"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(json.parse("{{\"a\":1,\"a\":2}}"), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(json.parse("\"\\uD800\""), ErrorKind.invalid_data))
    let escaped = parse_json_ok("\"\\u0000\\u001f\\\"\\\\\"")
    testing.is_true(json.stringify(escaped).length() > 2)
    testing.is_true(json.is_null(parse_json_ok("null")))
    let parsed_roundtrip = json.parse(json.stringify(value))
    when parsed_roundtrip is {
        Result.ok(value: back) => { testing.equal(json.stringify(back), json.stringify(value)) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("csv_json ok")
}
