//! Driver query: MIR -> XIR lowering on a complete file.

use x_base::FileId;
use x_driver::Session;

const SOURCE: &str = r#"
function add(a: integer, b: integer) -> integer {
    return a + b
}

function main() -> integer {
    return add(1, 2)
}
"#;

#[test]
fn a_file_lowers_to_verified_xir() {
    let session = Session::new();
    let file = FileId::new(0);
    session.set_source(file, SOURCE);
    session.prepare(file).expect("prepare");
    session.check(file).expect("check");

    let xir = session.xir(file).expect("XIR lowering succeeds");
    xir.verify().expect("the lowered module verifies");

    let printed = xir.print();
    assert!(
        printed.contains("sym = @add"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("callee = @add"),
        "unexpected printout:\n{printed}"
    );
    assert!(
        printed.contains("x.core.add"),
        "unexpected printout:\n{printed}"
    );
}
