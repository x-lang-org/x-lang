// Module layout smoke test: every stdlib module is imported from its layered
// directory (core/, ext/, platform/) through a simple module import.

import base64
import bigint
import binary
import bits
import bytes
import collections
import complex
import csv
import errors
import fenv
import format
import hash
import hex
import iterators
import json
import limits
import lists
import maps
import math
import parse
import random
import regex
import sort
import stdint
import strings
import testing
import unicode
import utf8
import command_line
import filesystem
import io
import logging
import os
import path
import process
import time
import channel
import compression
import crypto
import http
import network
import signal
import sync
import thread
import xml

function main() {
    testing.equal(limits.INTEGER_MAX, 9223372036854775807)
    testing.equal(math.abs(-7), 7)
    testing.equal(base64.encode(bytes.from_string("abc")), "YWJj")
    testing.equal(hex.encode(bytes.from_string("AB")), "4142")
    testing.equal(bits.count_ones(7), 3)
    testing.equal(stdint.uint8(42), 42)
    testing.equal(strings.contains("hello world", "world"), true)
    testing.equal(errors.value_or(parse.integer("42"), 0), 42)
    testing.is_true(errors.is_ok(json.parse("\"ok\"")))
    testing.is_true(errors.is_ok(xml.parse("<root>hi</root>")))
    testing.is_true(errors.is_ok(network.parse_ip("127.0.0.1")))
    testing.equal(path.base_name("a/b.txt"), "b.txt")
    testing.equal(path.extension("a/b.txt"), ".txt")
    testing.equal(time.duration_nanoseconds(time.seconds(2)), 2000000000)
    testing.is_true(thread.available_parallelism() >= 1)
    print("modules layout ok")
}
