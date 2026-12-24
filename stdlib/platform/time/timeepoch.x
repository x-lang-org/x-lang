// X standard library: civil-time epoch conversions (module timeepoch)
//
// Integer-based breakdown of epoch seconds into days, day-seconds and
// calendar fields, mirroring std.time.epoch: 0-based day-of-year and
// month day indices, 1970 epoch, and Gregorian leap years.

module timeepoch

constant TIME_EPOCH_YEAR = 1970
constant TIME_EPOCH_SECONDS_PER_DAY = 86400

function timeepoch_is_leap_year(year: integer) -> boolean {
    if year % 400 == 0 then { return true }
    if year % 100 == 0 then { return false }
    return year % 4 == 0
}

function timeepoch_days_in_year(year: integer) -> integer {
    if timeepoch_is_leap_year(year) then { return 366 }
    return 365
}

function timeepoch_days_in_month(year: integer, month: integer) -> integer {
    if month == 2 then {
        if timeepoch_is_leap_year(year) then { return 29 }
        return 28
    }
    if month == 4 or month == 6 or month == 9 or month == 11 then {
        return 30
    }
    return 31
}

function timeepoch_floor_div(a: integer, b: integer) -> integer {
    let mutable q = a / b
    if a % b != 0 and ((a < 0) != (b < 0)) then {
        q -= 1
    }
    return q
}

function timeepoch_floor_mod(a: integer, b: integer) -> integer {
    let mutable r = a % b
    if r != 0 and ((r < 0) != (b < 0)) then {
        r += b
    }
    return r
}

function timeepoch_hours_into_day(seconds_into_day: integer) -> integer {
    return seconds_into_day / 3600
}

function timeepoch_minutes_into_hour(seconds_into_day: integer) -> integer {
    return (timeepoch_floor_mod(seconds_into_day, 3600)) / 60
}

function timeepoch_seconds_into_minute(seconds_into_day: integer) -> integer {
    return timeepoch_floor_mod(seconds_into_day, 60)
}

function timeepoch_day_seconds(epoch_seconds: integer) -> integer {
    return timeepoch_floor_mod(epoch_seconds, TIME_EPOCH_SECONDS_PER_DAY)
}

function timeepoch_epoch_day(epoch_seconds: integer) -> integer {
    return timeepoch_floor_div(epoch_seconds, TIME_EPOCH_SECONDS_PER_DAY)
}

// Returns (year, 0-based day index within year).
function timeepoch_calculate_year_day(epoch_day: integer) -> (integer, integer) {
    let mutable year = TIME_EPOCH_YEAR
    let mutable day = epoch_day
    while day < 0 {
        year -= 1
        day += timeepoch_days_in_year(year)
    }
    while true {
        let year_size = timeepoch_days_in_year(year)
        if day < year_size then {
            return (year, day)
        }
        day -= year_size
        year += 1
    }
    return (year, day)
}

// Returns (month 1..12, 0-based day index within month).
function timeepoch_calculate_month_day(year: integer, day_index: integer) -> (integer, integer) {
    let mutable month = 1
    let mutable remaining = day_index
    while month <= 12 {
        let size = timeepoch_days_in_month(year, month)
        if remaining < size then {
            return (month, remaining)
        }
        remaining -= size
        month += 1
    }
    return (12, 30)
}

function timeepoch_month_numeric(month: integer) -> integer {
    return month
}
