// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
// Package measurement export utility functions to manipulate/format performance profile sample values.

// X 0.0.1 — src/cmd/vendor/github.com/google/pprof/internal/measurement/measurement.x
module measurement

import fmt
import math
import slices
import strings
import time
import "github.com/google/pprof/profile"

// scale_profiles updates the units in a set of profiles to make them
// compatible. It scales the profiles to the smallest unit to preserve
// data.
export function scale_profiles(profiles: [&profile::Profile]) -> Error {
    if profiles.length() == 0 {
        return nil
    }
    let mutable period_types = ([&profile::ValueType])::with_capacity(profiles.length())
    for p in profiles {
        if p.period_type != nil {
            period_types = period_types.appending(p.period_type)
        }
    }
    let (period_type, mutable err) = common_value_type(period_types)
    if err != nil {
        return fmt::errorf("period type: %v", err)
    }
    let num_sample_types = profiles[0].sample_type.length()
    for p in profiles[1..] {
        if num_sample_types != p.sample_type.length() {
            return fmt::errorf("inconsistent samples type count: %d != %d", num_sample_types, p.sample_type.length())
        }
    }
    let mutable sample_type = ([&profile::ValueType])::with_length(num_sample_types)
    {
        let mutable i = 0
        while i < num_sample_types {
            let mutable sample_types = ([&profile::ValueType])::with_length(profiles.length())
            for (j, p) in profiles {
                sample_types[j] = p.sample_type[i]
            }
            (sample_type[i], err) = common_value_type(sample_types)
            if err != nil {
                return fmt::errorf("sample types: %v", err)
            }
            i += 1
        }
    }
    for p in profiles {
        if p.period_type != nil and period_type != nil {
            let (period, _) = scale(p.period, p.period_type.unit, period_type.unit)
            (p.period, p.period_type.unit) = (period as int64, period_type.unit)
        }
        let mutable ratios = ([float])::with_length(p.sample_type.length())
        for (i, st) in p.sample_type {
            if sample_type[i] == nil {
                ratios[i] = 1
                continue
            }
            (ratios[i], _) = scale(1, st.unit, sample_type[i].unit)
            p.sample_type[i].unit = sample_type[i].unit
        }
        {
            let err = p.scale_n(ratios)
            if err != nil {
                return fmt::errorf("scale: %v", err)
            }
        }
    }
    return nil
}

// common_value_type returns the finest type from a set of compatible
// types.
export function common_value_type(ts: [&profile::ValueType]) -> (&profile::ValueType, Error) {
    if ts.length() <= 1 {
        return (nil, nil)
    }
    let mutable min_type = ts[0]
    for t in ts[1..] {
        if not compatible_value_types(min_type, t) {
            return (nil, fmt::errorf("incompatible types: %v %v", *min_type, *t))
        }
        {
            let (ratio, _) = scale(1, t.unit, min_type.unit)
            if ratio < 1 {
                min_type = t
            }
        }
    }
    let mutable rcopy = *min_type
    return (&rcopy, nil)
}

function compatible_value_types(v1: &profile::ValueType, v2: &profile::ValueType) -> boolean {
    if v1 == nil or v2 == nil {
        return true
    }
    {
        let t1 = strings::trim_suffix(v1.type, "s")
        let t2 = strings::trim_suffix(v2.type, "s")
        if t1 != t2 {
            return false
        }
    }
    if v1.unit == v2.unit {
        return true
    }
    for ut in unit_types {
        if ut.sniff_unit(v1.unit) != nil and ut.sniff_unit(v2.unit) != nil {
            return true
        }
    }
    return false
}

// scale a measurement from a unit to a different unit and returns
// the scaled value and the target unit. The returned target unit
// will be empty if uninteresting (could be skipped).
export function scale(value: int64, from_unit: string, to_unit: string) -> (float, string) {
    if value < 0 and -value > 0 {
        let (v, u) = scale(-value, from_unit, to_unit)
        return (-v, u)
    }
    for ut in unit_types {
        {
            let (v, u, ok) = ut.convert_unit(value, from_unit, to_unit)
            if ok {
                return (v, u)
            }
        }
    }
    when to_unit is {
        "count" | "sample" | "unit" | "minimum" | "auto" => {
            return (value as float, "")
        }
        _ => {
            return (value as float, to_unit)
        }
    }
}

// label returns the label used to describe a certain measurement.
export function label(value: int64, unit_val: string) -> string {
    return scaled_label(value, unit_val, "auto")
}

// scaled_label scales the passed-in measurement (if necessary) and
// returns the label used to describe a float measurement.
export function scaled_label(value: int64, from_unit: string, to_unit: string) -> string {
    let (v, u) = scale(value, from_unit, to_unit)
    let sv = strings::trim_suffix(fmt::sprintf("%.2f", v), ".00")
    if sv == "0" or sv == "-0" {
        return "0"
    }
    return sv + u
}

// percentage computes the percentage of total of a value, and encodes
// it as a string. At least two digits of precision are printed.
export function percentage(value: int64, total: int64) -> string {
    let mutable ratio: float = 0.0
    if total != 0 {
        ratio = math::abs((value as float) / (total as float)) * 100
    }
    when {
        math::abs(ratio) >= 99.95 and math::abs(ratio) <= 100.05 => {
            return "  100%"
        }
        math::abs(ratio) >= 1.0 => {
            return fmt::sprintf("%5.2f%%", ratio)
        }
        _ => {
            return fmt::sprintf("%5.2g%%", ratio)
        }
    }
}

// UnitType includes a list of aliases representing a specific unit and a factor
// which one can multiple a value in the specified unit by to get the value
// in terms of the base unit.
export struct UnitType {
    export canonical_name: string,
    aliases: [string],
    export factor: float,
}

// UnitType_inner includes a list of units that are within the same category (i.e.
// memory or time units) and a default unit to use for this type of unit.
export struct UnitType_inner {
    export default_unit: UnitType,
    export units: [UnitType],
}

// UnitType.find_by_alias returns the unit associated with the specified alias. It returns
// nil if the unit with such alias is not found.
function (ut: UnitType_inner).find_by_alias(alias: string) -> &UnitType {
    for u in ut.units {
        if slices::contains(u.aliases, alias) {
            return &u
        }
    }
    return nil
}

// UnitType.sniff_unit simplifies the input alias and returns the unit associated with the
// specified alias. It returns nil if the unit with such alias is not found.
function (ut: UnitType_inner).sniff_unit(mutable unit_val: string) -> &UnitType {
    unit_val = strings::to_lower(unit_val)
    if unit_val.length() > 2 {
        unit_val = strings::trim_suffix(unit_val, "s")
    }
    return ut.find_by_alias(unit_val)
}

// UnitType.auto_scale takes in the value with units of the base unit and returns
// that value scaled to a reasonable unit if a reasonable unit is
// found.
function (ut: UnitType_inner).auto_scale(value: float) -> (float, string, boolean) {
    let mutable f: float = 0.0
    let mutable unit_val: string = ""
    for u in ut.units {
        if u.factor >= f and value / u.factor >= 1.0 {
            f = u.factor
            unit_val = u.canonical_name
        }
    }
    if f == 0 {
        return (0, "", false)
    }
    return (value / f, unit_val, true)
}

// UnitType.convert_unit converts a value from the fromUnit to the toUnit, autoscaling
// the value if the toUnit is "minimum" or "auto". If the fromUnit is not
// included in the unitType, then a false boolean will be returned. If the
// toUnit is not in the unitType, the value will be returned in terms of the
// default unitType.
function (ut: UnitType_inner).convert_unit(value: int64, from_unit_str: string, to_unit_str: string) -> (float, string, boolean) {
    let from_unit = ut.sniff_unit(from_unit_str)
    if from_unit == nil {
        return (0, "", false)
    }
    let v = (value as float) * from_unit.factor
    if to_unit_str == "minimum" or to_unit_str == "auto" {
        {
            let (v, u, ok) = ut.auto_scale(v)
            if ok {
                return (v, u, true)
            }
        }
        return (v / ut.default_unit.factor, ut.default_unit.canonical_name, true)
    }
    let to_unit = ut.sniff_unit(to_unit_str)
    if to_unit == nil {
        return (v / ut.default_unit.factor, ut.default_unit.canonical_name, true)
    }
    return (v / to_unit.factor, to_unit.canonical_name, true)
}

// unit_types holds the definition of units known to pprof.
export let unit_types: [UnitType_inner] = [UnitType_inner { units: [
    UnitType { canonical_name: "B", aliases: ["b", "byte"], factor: 1 },
    UnitType { canonical_name: "kB", aliases: ["kb", "kbyte", "kilobyte"], factor: (1 << 10) as float },
    UnitType { canonical_name: "MB", aliases: ["mb", "mbyte", "megabyte"], factor: (1 << 20) as float },
    UnitType { canonical_name: "GB", aliases: ["gb", "gbyte", "gigabyte"], factor: (1 << 30) as float },
    UnitType { canonical_name: "TB", aliases: ["tb", "tbyte", "terabyte"], factor: (1 << 40) as float },
    UnitType { canonical_name: "PB", aliases: ["pb", "pbyte", "petabyte"], factor: (1 << 50) as float }
], default_unit: UnitType { canonical_name: "B", aliases: ["b", "byte"], factor: 1 } }, UnitType_inner { units: [
    UnitType { canonical_name: "ns", aliases: ["ns", "nanosecond"], factor: time::NANOSECOND as float },
    UnitType { canonical_name: "us", aliases: ["μs", "us", "microsecond"], factor: time::MICROSECOND as float },
    UnitType { canonical_name: "ms", aliases: ["ms", "millisecond"], factor: time::MILLISECOND as float },
    UnitType { canonical_name: "s", aliases: ["s", "sec", "second"], factor: time::SECOND as float },
    UnitType { canonical_name: "hrs", aliases: ["hour", "hr"], factor: time::HOUR as float }
], default_unit: UnitType { canonical_name: "s", aliases: ([string])::with_length(0), factor: time::SECOND as float } }, UnitType_inner { units: [
    UnitType { canonical_name: "n*GCU", aliases: ["nanogcu"], factor: 1e-9 },
    UnitType { canonical_name: "u*GCU", aliases: ["microgcu"], factor: 1e-6 },
    UnitType { canonical_name: "m*GCU", aliases: ["milligcu"], factor: 1e-3 },
    UnitType { canonical_name: "GCU", aliases: ["gcu"], factor: 1 },
    UnitType { canonical_name: "k*GCU", aliases: ["kilogcu"], factor: 1e3 },
    UnitType { canonical_name: "M*GCU", aliases: ["megagcu"], factor: 1e6 },
    UnitType { canonical_name: "G*GCU", aliases: ["gigagcu"], factor: 1e9 },
    UnitType { canonical_name: "T*GCU", aliases: ["teragcu"], factor: 1e12 },
    UnitType { canonical_name: "P*GCU", aliases: ["petagcu"], factor: 1e15 }
], default_unit: UnitType { canonical_name: "GCU", aliases: ([string])::with_length(0), factor: 1.0 } }]
