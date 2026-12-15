// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/time/export_test.x
module time

import sync
import unsafe as _

//x:linkname reset_local_once_for_test time.ResetLocalOnceForTest
export function reset_local_once_for_test() {
    local_once = sync::Once {}
    local_loc = Location {}
}

//x:linkname force_us_pacific_for_testing time.ForceUSPacificForTesting
export function force_us_pacific_for_testing() {
    reset_local_once_for_test()
    local_once.do(init_testing_zone)
}

//x:linkname zoneinfo_for_testing time.ZoneinfoForTesting
export function zoneinfo_for_testing() -> &string {
    return zoneinfo
}

//x:linkname reset_zoneinfo_for_testing time.ResetZoneinfoForTesting
export function reset_zoneinfo_for_testing() {
    zoneinfo = nil
    zoneinfo_once = sync::Once {}
}

//x:linkname disable_platform_sources time.DisablePlatformSources
export let disable_platform_sources = disable_platform_sources_inner

//x:linkname goroot_zone_source time.GorootZoneSource
export let goroot_zone_source = goroot_zone_source_inner

//x:linkname parse_time_zone time.ParseTimeZone
export let parse_time_zone = parse_time_zone_inner

//x:linkname set_mono time.SetMono
export let set_mono = (&Time)::set_mono

//x:linkname get_mono time.GetMono
export let get_mono = (&Time)::mono

//x:linkname err_location time.ErrLocation
export let err_location = err_location_inner

//x:linkname read_file time.ReadFile
export let read_file = read_file_inner

//x:linkname load_tzinfo time.LoadTzinfo
export let load_tzinfo = load_tzinfo_inner

//x:linkname next_std_chunk time.NextStdChunk
export let next_std_chunk = next_std_chunk_inner

//x:linkname tzset time.Tzset
export let tzset = tzset_inner

//x:linkname tzset_name time.TzsetName
export let tzset_name = tzset_name_inner

//x:linkname tzset_offset time.TzsetOffset
export let tzset_offset = tzset_offset_inner

//x:linkname load_from_embedded_tz_data time.LoadFromEmbeddedTZData
export function load_from_embedded_tz_data(zone: string) -> (string, Error) {
    return load_from_embedded_tz_data_inner(zone)
}

export type RuleKind = integer

export const RULE_JULIAN = RULE_JULIAN_inner as RuleKind

export const RULE_DOY = RULE_DOY_inner as RuleKind

export const RULE_MONTH_WEEK_DAY = RULE_MONTH_WEEK_DAY_inner as RuleKind

export const UNIX_TO_INTERNAL = UNIX_TO_INTERNAL_inner

export struct Rule {
    export kind: RuleKind,
    export day: integer,
    export week: integer,
    export mon: integer,
    export time: integer,
}

//x:linkname tzset_rule time.TzsetRule
export function tzset_rule(s: string) -> (Rule, string, boolean) {
    let (r, rs, ok) = tzset_rule_inner(s)
    let rr = Rule { kind: r.kind as RuleKind, day: r.day, week: r.week, mon: r.mon, time: r.time }
    return (rr, rs, ok)
}

//x:linkname std_chunk_names time.StdChunkNames
// std_chunk_names maps from nextStdChunk results to the matched strings.
export let std_chunk_names: {integer: string} = {
    0: "",
    STD_LONG_MONTH: "January",
    STD_MONTH: "Jan",
    STD_NUM_MONTH: "1",
    STD_ZERO_MONTH: "01",
    STD_LONG_WEEK_DAY: "Monday",
    STD_WEEK_DAY: "Mon",
    STD_DAY: "2",
    STD_UNDER_DAY: "_2",
    STD_ZERO_DAY: "02",
    STD_UNDER_YEAR_DAY: "__2",
    STD_ZERO_YEAR_DAY: "002",
    STD_HOUR: "15",
    STD_HOUR12: "3",
    STD_ZERO_HOUR12: "03",
    STD_MINUTE: "4",
    STD_ZERO_MINUTE: "04",
    STD_SECOND: "5",
    STD_ZERO_SECOND: "05",
    STD_LONG_YEAR: "2006",
    STD_YEAR: "06",
    STD_PM: "PM",
    STDPM: "pm",
    STD_TZ: "MST",
    STD_ISO8601_TZ: "Z0700",
    STD_ISO8601_SECONDS_TZ: "Z070000",
    STD_ISO8601_SHORT_TZ: "Z07",
    STD_ISO8601_COLON_TZ: "Z07:00",
    STD_ISO8601_COLON_SECONDS_TZ: "Z07:00:00",
    STD_NUM_TZ: "-0700",
    STD_NUM_SECONDS_TZ: "-070000",
    STD_NUM_SHORT_TZ: "-07",
    STD_NUM_COLON_TZ: "-07:00",
    STD_NUM_COLON_SECONDS_TZ: "-07:00:00",
    STD_FRAC_SECOND0 | (1 << STD_ARG_SHIFT): ".0",
    STD_FRAC_SECOND0 | (2 << STD_ARG_SHIFT): ".00",
    STD_FRAC_SECOND0 | (3 << STD_ARG_SHIFT): ".000",
    STD_FRAC_SECOND0 | (4 << STD_ARG_SHIFT): ".0000",
    STD_FRAC_SECOND0 | (5 << STD_ARG_SHIFT): ".00000",
    STD_FRAC_SECOND0 | (6 << STD_ARG_SHIFT): ".000000",
    STD_FRAC_SECOND0 | (7 << STD_ARG_SHIFT): ".0000000",
    STD_FRAC_SECOND0 | (8 << STD_ARG_SHIFT): ".00000000",
    STD_FRAC_SECOND0 | (9 << STD_ARG_SHIFT): ".000000000",
    STD_FRAC_SECOND9 | (1 << STD_ARG_SHIFT): ".9",
    STD_FRAC_SECOND9 | (2 << STD_ARG_SHIFT): ".99",
    STD_FRAC_SECOND9 | (3 << STD_ARG_SHIFT): ".999",
    STD_FRAC_SECOND9 | (4 << STD_ARG_SHIFT): ".9999",
    STD_FRAC_SECOND9 | (5 << STD_ARG_SHIFT): ".99999",
    STD_FRAC_SECOND9 | (6 << STD_ARG_SHIFT): ".999999",
    STD_FRAC_SECOND9 | (7 << STD_ARG_SHIFT): ".9999999",
    STD_FRAC_SECOND9 | (8 << STD_ARG_SHIFT): ".99999999",
    STD_FRAC_SECOND9 | (9 << STD_ARG_SHIFT): ".999999999",
}

//x:linkname quote time.Quote
export let quote = quote_inner

//x:linkname append_int time.AppendInt
export let append_int = append_int_inner

//x:linkname append_format_any time.AppendFormatAny
export let append_format_any = Time::append_format_inner

//x:linkname append_format_rfc3339 time.AppendFormatRFC3339
export let append_format_rfc3339 = Time::append_format_rfc3339

//x:linkname parse_any time.ParseAny
export let parse_any = parse_inner

//x:linkname parse_rfc3339 time.ParseRFC3339
export let parse_rfc3339 = parse_rfc3339_inner<string>
