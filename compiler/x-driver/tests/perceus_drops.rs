//! Perceus drop placement on real MIR around a multi-way branch.
//!
//! Matching an owned enum without binding any payload reads the discriminant and
//! lets the value die at the switch. Switch lowering emits the join block before
//! the arm bodies, so a placement pass that follows block indices would drop the
//! value both at an arm and at the join, which the RC verifier rejects as a
//! double release. The sink pass must release it exactly once per arm and never
//! at the join.

use x_base::FileId;
use x_driver::Session;

const SOURCE: &str = r#"
enum Toggle {
    On
    Off
}

function classify() -> integer {
    let t = Toggle.On
    when t is {
        Toggle.On => println("on")
        Toggle.Off => println("off")
    }
    return 0
}

function main() -> integer {
    println(classify())
    return 0
}
"#;

#[test]
fn enum_match_without_payload_bindings_releases_once_per_arm() {
    let session = Session::new();
    let file = FileId::new(0);
    session.set_source(file, SOURCE);
    session.prepare(file).expect("prepare");
    session.check(file).expect("check");

    let insertion = session
        .insert_perceus_ops(file)
        .expect("drop placement keeps RC balanced");
    assert_eq!(insertion.skipped_drops, 0, "the enum reference is released");

    let function = insertion
        .module
        .functions
        .iter()
        .find(|function| function.name == "classify")
        .expect("classify function");
    let owner = function.blocks[0]
        .instructions
        .iter()
        .find_map(|instruction| match instruction {
            x_mir::SsaInstruction::Alloc { dest, .. } => Some(*dest),
            _ => None,
        })
        .expect("enum allocation");

    let drops_of_owner: Vec<usize> = function
        .blocks
        .iter()
        .enumerate()
        .filter(|(_, block)| {
            block.instructions.iter().any(|instruction| {
                matches!(
                    instruction,
                    x_mir::SsaInstruction::Drop {
                        value: x_mir::SsaOperand::Value(value)
                    } if *value == owner
                )
            })
        })
        .map(|(index, _)| index)
        .collect();
    assert_eq!(
        drops_of_owner.len(),
        3,
        "the unreachable default and both arms release their reference: {drops_of_owner:?}"
    );

    let join = function
        .blocks
        .iter()
        .position(|block| block.predecessors.len() == 2)
        .expect("join block");
    assert!(
        !drops_of_owner.contains(&join),
        "the join must not release a reference already released by an arm"
    );
}
