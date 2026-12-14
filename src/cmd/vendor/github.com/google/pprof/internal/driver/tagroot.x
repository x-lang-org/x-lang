// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/tagroot.go
module driver

import strings
import "github.com/google/pprof/internal/measurement"
import "github.com/google/pprof/profile"

// add_label_nodes adds pseudo stack frames "label:value" to each Sample with
// labels matching the supplied keys.
// rootKeys adds frames at the root of the callgraph (first key becomes new root).
// leafKeys adds frames at the leaf of the callgraph (last key becomes new leaf).
// Returns whether there were matches found for the label keys.
function add_label_nodes(mutable p: &profile::Profile, root_keys: [string], leaf_keys: [string], output_unit: string) -> (boolean, boolean) {
    let mutable rootm: boolean = false
    let mutable leafm: boolean = false
    let mutable max_loc_id: uint64 = 0
    let mutable max_function_id: uint64 = 0
    for loc in p.location {
        if loc.id > max_loc_id {
            max_loc_id = loc.id
        }
    }
    for f in p.function {
        if f.id > max_function_id {
            max_function_id = f.id
        }
    }
    let mutable next_loc_id = max_loc_id + 1
    let mutable next_func_id = max_function_id + 1
    // Intern the new locations and functions we are generating.
    struct LocKey {
        function_name: string,
        file_name: string,
    }
    let mutable locs = ({LocKey: &profile::Location})::new()
    let intern_loc = function(loc_key: LocKey) -> &profile::Location {
        let (mutable loc, found) = locs[loc_key]
        if found {
            return loc
        }
        let func_val = &profile::Function { id: next_func_id, name: loc_key.function_name, filename: loc_key.file_name }
        next_func_id += 1
        p.function = p.function.appending(func_val)
        loc = &profile::Location { id: next_loc_id, line: [profile::Line { function: func_val }] }
        next_loc_id += 1
        p.location = p.location.appending(loc)
        locs[loc_key] = loc
        return loc
    }
    let make_label_locs = function(s: &profile::Sample, keys: [string]) -> ([&profile::Location], boolean) {
        let mutable locs: [&profile::Location] = nil
        let mutable match: boolean = false
        for i in 0..<keys.length() {
            let k = keys[keys.length() - 1 - i]
            let values = format_label_values(s, k, output_unit)
            if values.length() > 0 {
                match = true
            }
            let loc_key = LocKey { function_name: strings::join(values, ","), file_name: k }
            let loc = intern_loc(loc_key)
            locs = locs.appending(loc)
        }
        return (locs, match)
    }
    for s in p.sample {
        let (roots_to_add, sample_matched_root) = make_label_locs(s, root_keys)
        if sample_matched_root {
            rootm = true
        }
        let (leaves_to_add, sample_matched_leaf) = make_label_locs(s, leaf_keys)
        if sample_matched_leaf {
            leafm = true
        }
        if leaves_to_add.length() + roots_to_add.length() == 0 {
            continue
        }
        let mutable new_locs: [&profile::Location] = nil
        new_locs = new_locs.extend(leaves_to_add)
        new_locs = new_locs.extend(s.location)
        new_locs = new_locs.extend(roots_to_add)
        s.location = new_locs
    }
    return (rootm, leafm)
}

// format_label_values returns all the string and numeric labels in Sample, with
// the numeric labels formatted according to outputUnit.
function format_label_values(s: &profile::Sample, k: string, output_unit: string) -> [string] {
    let mutable values: [string] = nil
    values = values.extend(s.label[k])
    let num_labels = s.num_label[k]
    let num_units = s.num_unit[k]
    if num_labels.length() != num_units.length() and num_units.length() != 0 {
        return values
    }
    for (i, num_label) in num_labels {
        let mutable value: string = ""
        if num_units.length() != 0 {
            value = measurement::scaled_label(num_label, num_units[i], output_unit)
        } else {
            value = measurement::scaled_label(num_label, "", "")
        }
        values = values.appending(value)
    }
    return values
}
