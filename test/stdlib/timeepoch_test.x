import timeepoch
import testing

function main() {
    testing.is_true(timeepoch.is_leap_year(2000))
    testing.is_false(timeepoch.is_leap_year(1900))
    testing.is_true(timeepoch.is_leap_year(2024))
    testing.equal(timeepoch.days_in_year(2024), 366)
    testing.equal(timeepoch.days_in_year(2023), 365)
    testing.equal(timeepoch.days_in_month(2024, 2), 29)
    testing.equal(timeepoch.days_in_month(2023, 2), 28)
    testing.equal(timeepoch.days_in_month(2023, 4), 30)
    testing.equal(timeepoch.hours_into_day(3661), 1)
    testing.equal(timeepoch.minutes_into_hour(3661), 1)
    testing.equal(timeepoch.seconds_into_minute(3661), 1)
    testing.equal(timeepoch.day_seconds(86400 + 3661), 3661)
    testing.equal(timeepoch.epoch_day(86400 + 3661), 1)
    let (year, day_index) = timeepoch.calculate_year_day(10957)
    testing.equal(year, 2000)
    testing.equal(day_index, 0)
    let (month, day) = timeepoch.calculate_month_day(2000, 59)
    testing.equal(month, 2)
    testing.equal(day, 28)
    let (year2, day2) = timeepoch.calculate_year_day(0)
    testing.equal(year2, 1970)
    testing.equal(day2, 0)
    testing.equal(timeepoch.month_numeric(12), 12)
    print("timeepoch ok")
}
