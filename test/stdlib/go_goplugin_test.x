import goplugin
import errors

function main() {
    let opened = goplugin.open("kernel32.dll")
    when opened is {
        Result.ok(value: p) => {
            print("open ok handle={p.handle != 0} path={p.path}\n")
            let sym = goplugin.lookup(p, "GetTickCount")
            when sym is {
                Result.ok(value: s) => { print("sym ok addr={goplugin.symbol_address(s) != 0}\n") }
                Result.error(problem: e) => { print("sym err {e.message}\n") }
            }
            let missing = goplugin.lookup(p, "DefinitelyNotASymbolXYZ")
            when missing is {
                Result.ok(value: s) => { print("missing unexpected\n") }
                Result.error(problem: e) => { print("missing err kind={errors.kind_code(e.kind)}\n") }
            }
            let closed = goplugin.close(p)
            when closed is {
                Result.ok(value: ok) => { print("close ok\n") }
                Result.error(problem: e) => { print("close err\n") }
            }
        }
        Result.error(problem: e) => { print("open err {e.message}\n") }
    }
    let bad = goplugin.open("no_such_library_xyz_12345.dll")
    when bad is {
        Result.ok(value: p) => { print("bad unexpected\n") }
        Result.error(problem: e) => { print("bad err kind={errors.kind_code(e.kind)}\n") }
    }
    print("go_goplugin_test ok\n")
}
