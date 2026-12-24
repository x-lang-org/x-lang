import goembed
import goexpvar
import golog
import goslogtest
import goiotest
import goquick
import slog
import http
import bytes
import errors
import filesystem
import testing

function open_tmp() -> (string, File, boolean) {
    let tmp = filesystem.temporary_file()
    when tmp is {
        Result.ok(value: path) => {
            let opened = filesystem.open(path, read: true, write: true, create: true, truncate: true)
            when opened is {
                Result.ok(value: file) => { return (path, file, true) }
                Result.error(problem: e) => { return (path, File(handle: 0), false) }
            }
        }
        Result.error(problem: e) => { return ("", File(handle: 0), false) }
    }
    return ("", File(handle: 0), false)
}

function main() {
    // ---- embed ----
    let embed = goembed.new([
        goembed.entry("static/css/app.css", bytes.from_string("body")),
        goembed.entry("hello.txt", bytes.from_string("hello")),
        goembed.dir("empty")
    ])
    let hello = goembed.fs_read_file(embed, "hello.txt")
    when hello is {
        Result.ok(value: b) => {
            when bytes.to_string(b) is {
                Result.ok(value: s) => { testing.equal(s, "hello") }
                Result.error(problem: e) => { testing.fail("embed to_string") }
            }
        }
        Result.error(problem: e) => { testing.fail("embed read_file") }
    }
    let dir = goembed.fs_read_dir(embed, ".")
    when dir is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 3)
            testing.equal(entries[0].name, "empty")
            testing.is_true(entries[0].is_directory)
            testing.equal(entries[1].name, "hello.txt")
            testing.is_true(entries[1].is_file)
            testing.equal(entries[2].name, "static")
            testing.is_true(entries[2].is_directory)
        }
        Result.error(problem: e) => { testing.fail("embed read_dir") }
    }
    let nested = goembed.fs_read_dir(embed, "static")
    when nested is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 1)
            testing.equal(entries[0].name, "css")
            testing.is_true(entries[0].is_directory)
        }
        Result.error(problem: e) => { testing.fail("embed nested") }
    }
    let opened = goembed.fs_open(embed, "static/css/app.css")
    when opened is {
        Result.ok(value: of) => {
            testing.equal(of.name, "static/css/app.css")
            testing.is_true(not of.is_dir)
            let chunk = goembed.file_read(of, 4)
            when chunk is {
                Result.ok(value: c) => {
                    when bytes.to_string(c) is {
                        Result.ok(value: s) => { testing.equal(s, "body") }
                        Result.error(problem: e) => { testing.fail("embed chunk") }
                    }
                }
                Result.error(problem: e) => { testing.fail("embed read") }
            }
            let closed = goembed.file_close(of)
        }
        Result.error(problem: e) => { testing.fail("embed open") }
    }
    let missing = goembed.fs_read_file(embed, "missing.txt")
    when missing is {
        Result.ok(value: b) => { testing.fail("embed missing ok") }
        Result.error(problem: e) => { testing.is_true(errors.kind_code(e.kind) >= 0) }
    }
    let isdir = goembed.fs_read_file(embed, "static")
    when isdir is {
        Result.ok(value: b) => { testing.fail("embed dir read ok") }
        Result.error(problem: e) => {}
    }
    let badpath = goembed.fs_open(embed, "../escape")
    when badpath is {
        Result.ok(value: f) => { testing.fail("embed bad path ok") }
        Result.error(problem: e) => {}
    }

    // ---- expvar ----
    let counter = goexpvar.new_int("requests")
    goexpvar.int_add(counter, 5)
    goexpvar.int_set(counter, 7)
    testing.equal(goexpvar.int_string(counter), "7")
    testing.equal(goexpvar.int_value(counter), 7)
    let fl = goexpvar.new_float("load")
    goexpvar.float_add(fl, 1.5)
    testing.equal(goexpvar.float_value(fl), 1.5)
    let sv = goexpvar.new_string("version")
    goexpvar.string_set(sv, "v\"1")
    testing.equal(goexpvar.string_string(sv), "\"v\\\"1\"")
    let m = goexpvar.new_map("stats")
    goexpvar.map_set(m, "a", goexpvar.int_var(counter))
    goexpvar.map_add(m, "hits", 3)
    goexpvar.map_add_float(m, "ratio", 0.25)
    let ms = goexpvar.map_string(m)
    testing.is_true(ms.length() > 10)
    when goexpvar.map_get(m, "hits") is {
        Option.some(value: hv) => { testing.equal(goexpvar.var_string(hv), "3") }
        Option.none => { testing.fail("expvar map_get") }
    }
    let fn = goexpvar.func_new(function () -> any { return 99 })
    when goexpvar.func_value(fn) is {
        _ => { testing.is_true(true) }
    }
    let js = goexpvar.json()
    testing.is_true(js.length() > 2)
    let req = HttpRequest(
        method: "GET",
        url: Url(scheme: "http", host: "localhost", port: 80, path: "/debug/vars", query: "", fragment: ""),
        headers: HttpHeaders(items: []),
        body: bytes.new(0))
    let resp = goexpvar.handler(req)
    testing.equal(resp.status_code, 200)
    let body = bytes.to_string(resp.body)
    when body is {
        Result.ok(value: text) => { testing.is_true(text.length() > 2) }
        Result.error(problem: e) => { testing.fail("expvar handler body") }
    }
    goexpvar.map_delete(m, "hits")
    when goexpvar.map_get(m, "hits") is {
        Option.some(value: hv) => { testing.fail("expvar delete failed") }
        Option.none => {}
    }
    goexpvar.map_init(m)
    when goexpvar.map_get(m, "hits") is {
        Option.some(value: hv) => { testing.fail("expvar init failed") }
        Option.none => {}
    }
    goexpvar.map_add(m, "hits", 2)
    let mutable seen_keys = 0
    goexpvar.map_do(m, function (kv: GoExpvarKeyValue) -> unit {
        seen_keys += 1
    })
    testing.equal(seen_keys, 1)

    // ---- log ----
    let (lpath, lfile, lopened) = open_tmp()
    if lopened then {
        let l = golog.new(lfile.handle, "PFX ", 0)
        testing.equal(golog.logger_flags(l), 0)
        testing.equal(golog.logger_prefix(l), "PFX ")
        golog.logger_print(l, [1, 2])
        golog.logger_printf(l, "n=%d s=%s q=%q pct=%%", [42, "x", "hi"])
        golog.logger_println(l, ["hello", "world"])
        let l2 = golog.new(lfile.handle, "M:", golog.LMSGPREFIX)
        golog.logger_println(l2, ["tail"])
        golog.logger_output(l, 2, "raw\n")
        golog.logger_output(l, 2, "raw2")
        let mutable caught = ""
        try {
            golog.logger_panic(l, ["boom"])
        } catch problem {
            caught = "{problem}"
        }
        testing.equal(caught, "boom")
        // package level
        let oldf = golog.flags()
        let oldp = golog.prefix()
        let oldw = golog.writer()
        testing.equal(golog.writer(), 3)
        golog.set_prefix("D: ")
        golog.set_output(lfile.handle)
        golog.set_flags(0)
        testing.equal(golog.prefix(), "D: ")
        testing.equal(golog.flags(), 0)
        testing.equal(golog.writer(), lfile.handle)
        golog.print([7])
        golog.println(["pkg", "line"])
        golog.printf("v=%v", ["ok"])
        let defl = golog.default()
        testing.equal(defl.handle, lfile.handle)
        golog.set_prefix(oldp)
        golog.set_output(oldw)
        golog.set_flags(oldf)
        let s = filesystem.file_seek_start(lfile, 0)
        let data = filesystem.file_read_all_text(lfile)
        let c = filesystem.file_close(lfile)
        let rm = filesystem.remove_file(lpath)
        when data is {
            Result.ok(value: text) => {
                print("LOGTEXT<<<{text}>>>\n")
                testing.is_true(text.length() > 30)
            }
            Result.error(problem: e) => { testing.fail("log read") }
        }
    }

    // ---- slogtest ----
    let th = goslogtest.test_handler("text")
    when th is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("slogtest text: {e.message}") }
    }
    let jh = goslogtest.test_handler("json")
    when jh is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("slogtest json: {e.message}") }
    }
    let unknown = goslogtest.test_handler("xml")
    when unknown is {
        Result.ok(value: ok) => { testing.fail("slogtest unknown ok") }
        Result.error(problem: e) => {}
    }
    let rec0 = slog.new_record(SlogLevel.debug, "message 0")
    let rec1 = slog.new_record(SlogLevel.error, "message 1")
    let run_text = goslogtest.run([rec0, rec1], "text")
    when run_text is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("slogtest run text: {e.message}") }
    }
    let run_json = goslogtest.run([rec0, rec1], "json")
    when run_json is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("slogtest run json: {e.message}") }
    }

    // ---- iotest ----
    let content = bytes.from_string("hello world")
    when goiotest.test_reader(goiotest.from_bytes(content), content) is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("iotest from_bytes: {e.message}") }
    }
    when goiotest.test_reader(goiotest.one_byte_reader(goiotest.from_bytes(content)), content) is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("iotest onebyte: {e.message}") }
    }
    when goiotest.test_reader(goiotest.half_reader(goiotest.from_bytes(content)), content) is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("iotest half: {e.message}") }
    }
    when goiotest.test_reader(goiotest.data_err_reader(goiotest.from_bytes(content)), content) is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => { testing.fail("iotest dataerr: {e.message}") }
    }
    let wrong = goiotest.test_reader(goiotest.from_bytes(content), bytes.from_string("nope"))
    when wrong is {
        Result.ok(value: ok) => { testing.fail("iotest wrong ok") }
        Result.error(problem: e) => {}
    }
    let er = goiotest.err_reader(errors.new(kind: ErrorKind.invalid_input, message: "read fail"))
    let er_res = goiotest.read(er, 10)
    testing.is_some(er_res.error)
    let tr = goiotest.timeout_reader(goiotest.from_bytes(bytes.from_string("abcdef")))
    let r1 = goiotest.read(tr, 2)
    let r2 = goiotest.read(tr, 2)
    testing.is_true(bytes.equal(r1.data, bytes.from_string("ab")))
    testing.is_some(r2.error)
    let mutable buffer = bytes.new(0)
    let tw = goiotest.truncate_writer(goiotest.writer_to_bytes(buffer), 3)
    let wr1 = goiotest.write(tw, bytes.from_string("abcdef"))
    when wr1 is {
        Result.ok(value: count) => { testing.equal(count, 6) }
        Result.error(problem: e) => { testing.fail("truncate write err") }
    }
    let wr2 = goiotest.write(tw, bytes.from_string("xy"))
    when wr2 is {
        Result.ok(value: count) => { testing.equal(count, 2) }
        Result.error(problem: e) => { testing.fail("truncate write2 err") }
    }
    testing.is_true(bytes.equal(buffer, bytes.from_string("abc")))
    let mut2 = bytes.new(0)
    let lg = goiotest.new_write_logger("W", goiotest.writer_to_bytes(mut2))
    let lw = goiotest.write(lg, bytes.from_string("hi"))
    testing.is_true(bytes.equal(mut2, bytes.from_string("hi")))
    let lr = goiotest.new_read_logger("R", goiotest.from_bytes(content))
    let lrr = goiotest.read(lr, 4)
    testing.is_true(bytes.equal(lrr.data, bytes.from_string("hell")))

    // ---- quick ----
    let mutable cfg = goquick.config_new()
    cfg.max_count = 5
    testing.equal(goquick.config_get_max_count(cfg), 5)
    let ok_check = goquick.check(function () -> boolean { return true }, Option.some(value: cfg))
    when ok_check is {
        Option.some(value: e) => { testing.fail("quick check true failed") }
        Option.none => {}
    }
    let fail_check = goquick.check(function () -> boolean { return false }, Option.some(value: cfg))
    when fail_check is {
        Option.some(value: e) => {
            testing.equal(e.count, 1)
            testing.is_true(goquick.check_error_string(e).length() > 0)
        }
        Option.none => { testing.fail("quick check false none") }
    }
    let throw_check = goquick.check(function () -> boolean { throw "oops" }, Option.some(value: cfg))
    when throw_check is {
        Option.some(value: e) => { testing.equal(e.count, 1) }
        Option.none => { testing.fail("quick check throw none") }
    }
    let base_rand = goquick.config_get_rand(cfg)
    let id_fn = function (input: any) -> any { return input }
    let inc_fn = function (input: any) -> any {
        let x = input as integer
        return x + 1
    }
    let cfg2 = GoQuickConfig(max_count: 10, max_count_scale: 0.0, rand: base_rand, values: function (size: integer) -> any { return size })
    let eq_ok = goquick.check_equal(id_fn, id_fn, Option.some(value: cfg2))
    when eq_ok is {
        Option.some(value: e) => { testing.fail("quick equal same failed") }
        Option.none => {}
    }
    let eq_bad = goquick.check_equal(id_fn, inc_fn, Option.some(value: cfg2))
    when eq_bad is {
        Option.some(value: e) => {
            let s = goquick.check_equal_error_string(e)
            testing.is_true(s.length() > 0)
        }
        Option.none => { testing.fail("quick equal diff none") }
    }
    let gen = GoQuickGenerator(generate_fn: function (size: integer) -> any { return size * 2 })
    when goquick.generator_generate(gen, 21) is {
        _ => { testing.is_true(true) }
    }
    when goquick.value("int") is {
        Option.some(value: v) => { testing.is_true(v is integer) }
        Option.none => { testing.fail("quick value int none") }
    }
    when goquick.value("nonsense") is {
        Option.some(value: v) => { testing.fail("quick value nonsense some") }
        Option.none => {}
    }
    print("go_misc_api_test ok\n")
}
