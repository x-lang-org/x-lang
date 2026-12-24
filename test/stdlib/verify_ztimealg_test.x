import testing
import ztimealg

function main() {
    testing.equal(ztimealg.POSIX, 0)
    testing.equal(ztimealg.DOS, 315532800)
    testing.equal(ztimealg.IOS, 978307200)
    testing.equal(ztimealg.OPENVMS, -3506716800)
    testing.equal(ztimealg.ZOS, -2208988800)
    testing.equal(ztimealg.WINDOWS, -11644473600)
    testing.equal(ztimealg.AMIGA, 252460800)
    testing.equal(ztimealg.PICKOS, -63244800)
    testing.equal(ztimealg.GPS, 315964800)
    testing.equal(ztimealg.CLR, -62135769600)
    testing.equal(ztimealg.UNIX, 0)
    testing.equal(ztimealg.ANDROID, 0)
    testing.equal(ztimealg.OS2, 315532800)
    testing.equal(ztimealg.BIOS, 315532800)
    testing.equal(ztimealg.VFAT, 315532800)
    testing.equal(ztimealg.NTFS, -11644473600)
    testing.equal(ztimealg.NTP, -2208988800)
    testing.equal(ztimealg.JBASE, -63244800)
    testing.equal(ztimealg.AROS, 252460800)
    testing.equal(ztimealg.MORPHOS, 252460800)
    testing.equal(ztimealg.BREW, 315964800)
    testing.equal(ztimealg.ATSC, 315964800)
    testing.equal(ztimealg.GO, -62135769600)
    let info = ztimealg.epoch_info()
    testing.equal(info.epoch_year, 1970)
    testing.equal(info.secs_per_day, 86400)
    testing.is_true(ztimealg.is_leap_year(2000))
    testing.is_false(ztimealg.is_leap_year(1900))
    testing.is_true(ztimealg.is_leap_year(2024))
    testing.is_false(ztimealg.is_leap_year(2023))
    testing.is_true(ztimealg.is_leap_year(4))
    testing.is_false(ztimealg.is_leap_year(1))
    testing.equal(ztimealg.days_in_year(2000), 366)
    testing.equal(ztimealg.days_in_year(1900), 365)
    testing.equal(ztimealg.days_in_year(2024), 366)
    testing.equal(ztimealg.days_in_year(2023), 365)
    let months: [ZigTimeEpochMonth] = [
        ZigTimeEpochMonth.jan,
        ZigTimeEpochMonth.feb,
        ZigTimeEpochMonth.mar,
        ZigTimeEpochMonth.apr,
        ZigTimeEpochMonth.may,
        ZigTimeEpochMonth.jun,
        ZigTimeEpochMonth.jul,
        ZigTimeEpochMonth.aug,
        ZigTimeEpochMonth.sep,
        ZigTimeEpochMonth.oct,
        ZigTimeEpochMonth.nov,
        ZigTimeEpochMonth.dec,
    ]
    testing.equal(months.length(), 12)
    let md = ZigTimeEpochMonthAndDay(month: months[1], day_index: 32)
    testing.equal(md.day_index, 32)
    let yd = ZigTimeEpochYearAndDay(year: 2024, day: 60)
    testing.equal(yd.year, 2024)
    testing.equal(yd.day, 60)
    let raw_info = ZigTimeEpochInfo(epoch_year: 1980, secs_per_day: 86400)
    testing.equal(raw_info.epoch_year, 1980)
    testing.equal(raw_info.secs_per_day, 86400)
    let year_alias: ZigTimeEpochYear = 2030
    testing.equal(year_alias, 2030)
    print("verify_ztimealg ok")
}
