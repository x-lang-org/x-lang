module std.xsmoke_test

import std.xsmoke
import testing

export function test_xsmoke(t: &testing::T) {
    if xsmoke::add(3, 4) != 7 {
        t.Errorf("add(3,4) = %d, want 7", xsmoke::add(3, 4))
    }

    let mutable c = xsmoke::new_counter(10)
    if c.inc(5) != 15 {
        t.Errorf("c.inc(5) failed")
    }
    if c.get() != 57 {
        t.Errorf("c.get() = %d, want 57", c.get())
    }

    let g: xsmoke::Greeter = xsmoke::Person {name: "x"}
    if g.greet() != "hi, x" {
        t.Errorf("greet = %q", g.greet())
    }

    let err = xsmoke::make_error("boom")
    if err.error() != "boom" {
        t.Errorf("err.error() = %q", err.error())
    }
    if xsmoke::when_type(err) != "my:boom" {
        t.Errorf("when_type = %q", xsmoke::when_type(err))
    }

    if xsmoke::max_of(5, 9) != 9 {
        t.Errorf("max_of failed")
    }

    if xsmoke::slice_ops() != 60 {
        t.Errorf("slice_ops = %d, want 60", xsmoke::slice_ops())
    }
    if xsmoke::map_ops() != 10 {
        t.Errorf("map_ops = %d, want 10", xsmoke::map_ops())
    }
    if xsmoke::chan_ops() != 15 {
        t.Errorf("chan_ops = %d, want 15", xsmoke::chan_ops())
    }

    if xsmoke::when_value(2) != "few" or xsmoke::when_value(99) != "other" {
        t.Errorf("when_value failed")
    }
    if xsmoke::when_type_no_bind(42) != "int" or xsmoke::when_type_no_bind("hi") != "str" {
        t.Errorf("when_type_no_bind failed")
    }
}
