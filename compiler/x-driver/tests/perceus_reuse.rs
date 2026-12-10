//! Perceus allocation reuse through the real SSA pipeline.
//!
//! A straight-line function that builds two records of the same type, uses the
//! first, then builds the second, gives `insert_reuse` a `Drop T` followed by
//! an `Alloc T` in the same block. The pass must rewrite the pair into a single
//! `Reuse`, and LIR lowering/runtime routing must turn it into
//! `xrt_reuse_fields` carrying the aggregate's field mask.

use x_base::FileId;
use x_driver::Session;

const SOURCE: &str = r#"
record Box {
    v: integer,
}

function main() {
    let a = Box { v: 1 }
    println(a.v)
    let b = Box { v: 2 }
    println(b.v)
}
"#;

#[test]
fn straight_line_record_construction_reuses_storage() {
    let session = Session::new();
    let file = FileId::new(0);
    session.set_source(file, SOURCE);
    session.prepare(file).expect("prepare");
    session.check(file).expect("check");

    let insertion = session.insert_perceus_ops(file).expect("Perceus insertion");
    assert_eq!(
        insertion.reuses, 1,
        "second record construction reuses the first"
    );

    let reuse = insertion
        .module
        .functions
        .iter()
        .flat_map(|function| &function.blocks)
        .flat_map(|block| &block.instructions)
        .find(|instruction| matches!(instruction, x_mir::SsaInstruction::Reuse { .. }))
        .expect("a Reuse instruction");
    match reuse {
        x_mir::SsaInstruction::Reuse { ty, size, .. } => {
            assert_eq!(*size, 8);
            assert!(
                matches!(ty, x_mir::MirType::Struct(name, _) if name == "Box"),
                "reuse keeps the allocated payload type: {ty:?}"
            );
        }
        _ => unreachable!(),
    }

    // The rewritten SSA must still verify and de-lower through MIR to LIR,
    // where the aggregate allocation/reuse pass attaches the field mask.
    x_mir::verify_ssa(&insertion.module).expect("inserted SSA verifies");
    x_mir::verify_rc(&insertion.module).expect("reuse keeps RC balanced");
    let mir = session.mir(file).expect("MIR");
    let demir = x_mir::lower_ssa_to_mir(&mir, &insertion.module).expect("de-SSA MIR");
    let lir = x_lir::lower_mir_to_lir(&demir).expect("LIR");
    let text = format!("{lir:?}");
    assert!(text.contains("xrt_reuse_fields"), "{text}");
    // Box has only scalar fields, so the recycled block owns no children.
    assert!(text.contains("UnsignedLongLong(0)"), "{text}");
}
