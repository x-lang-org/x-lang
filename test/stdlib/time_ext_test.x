import bytes
import errors
import testing
import time
import time_ext

function make_date(year: integer, month: integer, day: integer, hour: integer = 0, minute: integer = 0, second: integer = 0, nanosecond: integer = 0) -> DateTime {
    when time.date(year, month, day, hour, minute, second, nanosecond, 0) is {
        Result.ok(value: dt) => { return dt }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return DateTime(year: 0, month: 0, day: 0, hour: 0, minute: 0, second: 0, nanosecond: 0, offset_seconds: 0)
}

function push_u32_be(out: Bytes, value: integer) {
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function push_i32_be(out: Bytes, value: integer) {
    push_u32_be(out, value)
}

function build_tzif() -> Bytes {
    let mutable out = bytes.new()
    bytes.append(out, 84)
    bytes.append(out, 90)
    bytes.append(out, 105)
    bytes.append(out, 102)
    bytes.append(out, 0)
    let mutable i = 0
    while i < 15 {
        bytes.append(out, 0)
        i += 1
    }
    push_u32_be(out, 0)
    push_u32_be(out, 0)
    push_u32_be(out, 0)
    push_u32_be(out, 2)
    push_u32_be(out, 2)
    push_u32_be(out, 4)
    push_i32_be(out, 1000000)
    push_i32_be(out, 2000000)
    bytes.append(out, 1)
    bytes.append(out, 0)
    push_i32_be(out, 0)
    bytes.append(out, 0)
    bytes.append(out, 0)
    push_i32_be(out, 3600)
    bytes.append(out, 1)
    bytes.append(out, 2)
    bytes.append(out, 83)
    bytes.append(out, 0)
    bytes.append(out, 68)
    bytes.append(out, 0)
    return out
}

function main() {
    testing.equal(time_ext.ANSIC, "Mon Jan _2 15:04:05 2006")
    testing.equal(time_ext.RFC3339, "2006-01-02T15:04:05Z07:00")
    testing.equal(time_ext.DATETIME, "2006-01-02 15:04:05")
    testing.equal(time_ext.month_name(1), "January")
    testing.equal(time_ext.month_name(12), "December")
    testing.equal(time_ext.month_name(13), "%!Month(13)")

    let location = time_ext.fixed_zone("Test", 3600)
    testing.equal(time_ext.location_string(location), "Test")
    testing.equal(time_ext.location_string(time_ext.fixed_zone("", 0)), "UTC")
    testing.equal(time_ext.location_string(time_ext.fixed_zone("", 5400)), "UTC+1:30")
    when time_ext.load_location("UTC") is {
        Result.ok(value: utc) => { testing.equal(utc.offset_seconds, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time_ext.load_location("NoSuchZone") is {
        Result.ok(value: ignored) => { testing.fail("unknown zone should fail") }
        Result.error(problem: e) => {
            testing.equal(errors.kind_code(e.kind), errors.kind_code(ErrorKind.not_found))
        }
    }

    let dt = make_date(2024, 1, 1, 12, 30, 45, 500000000)
    testing.is_false(time_ext.datetime_is_zero(dt))
    let zero = DateTime(year: 0, month: 0, day: 0, hour: 0, minute: 0, second: 0, nanosecond: 0, offset_seconds: 0)
    testing.is_true(time_ext.datetime_is_zero(zero))
    let (hour, minute, second) = time_ext.clock(dt)
    testing.equal(hour, 12)
    testing.equal(minute, 30)
    testing.equal(second, 45)
    let (year, week) = time_ext.iso_week(dt)
    testing.equal(year, 2024)
    testing.equal(week, 1)
    let (y2023, w2023) = time_ext.iso_week(make_date(2023, 1, 1))
    testing.equal(y2023, 2022)
    testing.equal(w2023, 52)

    when time_ext.datetime_round(dt, time.milliseconds(1)) is {
        Result.ok(value: rounded) => {
            testing.equal(rounded.nanosecond, 500000000)
        }
        Result.error(problem: ignored) => { testing.fail("round failed") }
    }
    when time_ext.datetime_truncate(dt, time.seconds(1)) is {
        Result.ok(value: truncated) => {
            testing.equal(truncated.nanosecond, 0)
            testing.equal(truncated.second, 45)
        }
        Result.error(problem: ignored) => { testing.fail("truncate failed") }
    }

    // Timer stop/reset/expiry.
    let mutable timer = time_ext.new_timer(time.milliseconds(5))
    testing.is_false(time_ext.timer_expired(timer))
    testing.is_true(time_ext.timer_stop(timer))
    testing.is_false(time_ext.timer_stop(timer))
    time.sleep(time.milliseconds(10))
    testing.is_false(time_ext.timer_expired(timer))
    testing.is_false(time_ext.timer_reset(timer, time.milliseconds(1)))
    time.sleep(time.milliseconds(5))
    testing.is_true(time_ext.timer_expired(timer))

    // Ticker polling advances missed ticks.
    let mutable ticker = time_ext.new_ticker(time.milliseconds(5))
    testing.is_false(time_ext.ticker_poll(ticker))
    time.sleep(time.milliseconds(12))
    testing.is_true(time_ext.ticker_poll(ticker))
    time_ext.ticker_stop(ticker)
    testing.is_false(time_ext.ticker_poll(ticker))
    time_ext.ticker_reset(ticker, time.milliseconds(1))
    time.sleep(time.milliseconds(5))
    testing.is_true(time_ext.ticker_poll(ticker))

    // AfterFunc runs the callback asynchronously unless stopped.
    let mutable fired = 0
    let af = time_ext.after_func(time.milliseconds(5), function () -> unit { fired += 1 })
    time.sleep(time.milliseconds(25))
    testing.equal(fired, 1)
    let af2 = time_ext.new_timer(time.milliseconds(1))
    time_ext.timer_stop(af2)

    // Marshal/unmarshal text and JSON; ParseError and GoString.
    let marshal_dt = make_date(2024, 3, 5, 6, 7, 8, 0)
    when time_ext.datetime_marshal_text(marshal_dt) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "2024-03-05T06:07:08Z") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when time_ext.datetime_unmarshal_text(data) is {
                Result.ok(value: parsed) => {
                    testing.equal(parsed.year, 2024)
                    testing.equal(parsed.day, 5)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time_ext.datetime_marshal_json(marshal_dt) is {
        Result.ok(value: data) => {
            when time_ext.datetime_unmarshal_json(data) is {
                Result.ok(value: parsed) => {
                    testing.equal(parsed.month, 3)
                    testing.equal(parsed.hour, 6)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(time_ext.datetime_unmarshal_text(bytes.from_string("not-a-time"))))
    let pe = time_ext.parse_error_new("2006", "abcd", "2006", "abcd", "cannot parse")
    testing.equal(time_ext.parse_error_error(pe), "parsing time \"abcd\" as \"2006\": cannot parse")
    testing.equal(time_ext.datetime_go_string(marshal_dt), "time.Date(2024, time.March, 5, 6, 7, 8, 0, time.UTC)")
    testing.equal(time_ext.MICROSECOND, 1000)
    // TZif parser, zone lookup, binary marshaling and layout formatting.
    when time_ext.load_location_from_tzdata("Test/Zone", build_tzif()) is {
        Result.ok(value: zone) => {
            testing.equal(zone.name, "Test/Zone")
            testing.equal(zone.transitions.length(), 2)
            testing.equal(time_ext.location_offset_at(zone, 500000), 0)
            testing.equal(time_ext.location_offset_at(zone, 1500000), 3600)
            testing.equal(time_ext.location_name_at(zone, 1500000), "D")
            testing.equal(time_ext.location_name_at(zone, 500000), "S")
            testing.is_false(time_ext.location_is_dst_at(zone, 500000))
            testing.is_true(time_ext.location_is_dst_at(zone, 1500000))
            when time.from_unix_seconds(1500000, 0, 3600) is {
                Result.ok(value: dt) => {
                    testing.is_true(time_ext.datetime_isdst(dt, zone))
                    let (bound_start, bound_end) = time_ext.datetime_zone_bounds(dt, zone)
                    testing.equal(bound_start.year, 1970)
                    testing.equal(bound_end.year, 1970)
                    testing.is_false(time_ext.datetime_isdst(dt, time_ext.utc_location()))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    errors.is_error(time_ext.load_location_from_tzdata("bad", bytes.from_string("nope")))
    let local_dt = time_ext.datetime_local(marshal_dt)
    testing.equal(local_dt.year, 2024)
    when time_ext.datetime_marshal_binary(marshal_dt) is {
        Result.ok(value: binary_data) => {
            testing.equal(bytes.length(binary_data), 15)
            when time_ext.datetime_unmarshal_binary(binary_data) is {
                Result.ok(value: decoded) => {
                    testing.equal(decoded.year, 2024)
                    testing.equal(decoded.month, 3)
                    testing.equal(decoded.day, 5)
                    testing.equal(decoded.hour, 6)
                    testing.equal(decoded.second, 8)
                    testing.equal(decoded.offset_seconds, 0)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when time_ext.datetime_gob_decode(binary_data) is {
                Result.ok(value: decoded) => { testing.equal(decoded.year, 2024) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.date(2024, 3, 5, 6, 7, 8, 500000000, 9000) is {
        Result.ok(value: zoned) => {
            when time_ext.datetime_marshal_binary(zoned) is {
                Result.ok(value: binary_data) => {
                    when time_ext.datetime_unmarshal_binary(binary_data) is {
                        Result.ok(value: decoded) => {
                            testing.equal(decoded.offset_seconds, 9000)
                            testing.equal(decoded.nanosecond, 500000000)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.equal(time_ext.format_layout(zoned, time_ext.RFC3339), "2024-03-05T06:07:08+02:30")
            testing.equal(time_ext.format_layout(zoned, time_ext.RFC3339NANO), "2024-03-05T06:07:08.5+02:30")
            testing.equal(time_ext.format_layout(marshal_dt, time_ext.RFC1123), "Tue, 05 Mar 2024 06:07:08 UTC")
            testing.equal(time_ext.format_layout(marshal_dt, "2006-01-02 15:04:05"), "2024-03-05 06:07:08")
            testing.equal(time_ext.format_layout(marshal_dt, "3:04PM"), "6:07AM")
            testing.equal(time_ext.format_layout(marshal_dt, "Mon Jan _2 2006"), "Tue Mar  5 2024")
            testing.equal(time_ext.format_layout(marshal_dt, "15:04:05.000"), "06:07:08.000")
            when time_ext.datetime_append_format(marshal_dt, bytes.from_string("t="), time_ext.DATETIME) is {
                Result.ok(value: data) => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => { testing.equal(text, "t=2024-03-05 06:07:08") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when time_ext.datetime_unmarshal_binary(bytes.from_string("bad")) is {
                Result.ok(value: _) => { testing.fail("expected bad binary") }
                Result.error(problem: _) => { }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("time_ext ok")
}
