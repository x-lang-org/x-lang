// X standard library: std.time.epoch declarations (module ztimealg)

module ztimealg

choice ZigTimeEpochMonth {
    jan, feb, mar, apr, may, jun, jul, aug, sep, oct, nov, dec,
}

record ZigTimeEpochMonthAndDay {
    month: ZigTimeEpochMonth,
    day_index: integer,
}

record ZigTimeEpochYearAndDay {
    year: integer,
    day: integer,
}

record ZigTimeEpochInfo {
    epoch_year: integer,
    secs_per_day: integer,
}

alias ZigTimeEpochYear = integer

constant ZTIMEALG_POSIX = 0
constant ZTIMEALG_DOS = 315532800
constant ZTIMEALG_IOS = 978307200
constant ZTIMEALG_OPENVMS = -3506716800
constant ZTIMEALG_ZOS = -2208988800
constant ZTIMEALG_WINDOWS = -11644473600
constant ZTIMEALG_AMIGA = 252460800
constant ZTIMEALG_PICKOS = -63244800
constant ZTIMEALG_GPS = 315964800
constant ZTIMEALG_CLR = -62135769600
constant ZTIMEALG_UNIX = 0
constant ZTIMEALG_ANDROID = 0
constant ZTIMEALG_OS2 = 315532800
constant ZTIMEALG_BIOS = 315532800
constant ZTIMEALG_VFAT = 315532800
constant ZTIMEALG_NTFS = -11644473600
constant ZTIMEALG_NTP = -2208988800
constant ZTIMEALG_JBASE = -63244800
constant ZTIMEALG_AROS = 252460800
constant ZTIMEALG_MORPHOS = 252460800
constant ZTIMEALG_BREW = 315964800
constant ZTIMEALG_ATSC = 315964800
constant ZTIMEALG_GO = -62135769600

function ztimealg_epoch_info() -> ZigTimeEpochInfo {
    return ZigTimeEpochInfo(epoch_year: 1970, secs_per_day: 86400)
}
function ztimealg_is_leap_year(year: integer) -> boolean {
    if year % 400 == 0 then { return true }
    if year % 100 == 0 then { return false }
    return year % 4 == 0
}
function ztimealg_days_in_year(year: integer) -> integer {
    if ztimealg_is_leap_year(year) then { return 366 }
    return 365
}
