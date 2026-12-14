// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/csv/example_test.go
module csv_test

import encoding.csv
import fmt
import io
import log
import os
import strings

export function example_reader() {
    let in = "first_name,last_name,username\n\"Rob\",\"Pike\",rob\nKen,Thompson,ken\n\"Robert\",\"Griesemer\",\"gri\"\n"
    let mutable r = csv::new_reader(strings::new_reader(in))
    loop {
        let (record, err) = r.read()
        if err == io::eof {
            break
        }
        if err != nil {
            log::fatal(err)
        }
        fmt::println(record)
    }
}

// This example shows how csv.Reader can be configured to handle other
// types of CSV files.
export function example_reader_options() {
    let in = "first_name;last_name;username\n\"Rob\";\"Pike\";rob\n# lines beginning with a # character are ignored\nKen;Thompson;ken\n\"Robert\";\"Griesemer\";\"gri\"\n"
    let mutable r = csv::new_reader(strings::new_reader(in))
    r.comma = ';'
    r.comment = '#'
    let (records, err) = r.read_all()
    if err != nil {
        log::fatal(err)
    }
    fmt::print(records)
}

export function example_reader_read_all() {
    let in = "first_name,last_name,username\n\"Rob\",\"Pike\",rob\nKen,Thompson,ken\n\"Robert\",\"Griesemer\",\"gri\"\n"
    let mutable r = csv::new_reader(strings::new_reader(in))
    let (records, err) = r.read_all()
    if err != nil {
        log::fatal(err)
    }
    fmt::print(records)
}

export function example_writer() {
    let records: [[string]] = [["first_name", "last_name", "username"], ["Rob", "Pike", "rob"], ["Ken", "Thompson", "ken"], ["Robert", "Griesemer", "gri"]]
    let mutable w = csv::new_writer(os::stdout)
    for record in records {
        {
            let err = w.write(record)
            if err != nil {
                log::fatalln("error writing record to csv:", err)
            }
        }
    }
    w.flush()
    {
        let err = w.error()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_writer_write_all() {
    let records: [[string]] = [["first_name", "last_name", "username"], ["Rob", "Pike", "rob"], ["Ken", "Thompson", "ken"], ["Robert", "Griesemer", "gri"]]
    let mutable w = csv::new_writer(os::stdout)
    w.write_all(records)
    {
        let err = w.error()
        if err != nil {
            log::fatalln("error writing csv:", err)
        }
    }
}
