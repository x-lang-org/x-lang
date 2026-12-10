//! Target legalization boundary: the last stop before backend emission.
//!
//! Legalization here is deliberately the shared, target-independent part of
//! the contract (architecture §5.6.6/§5.7):
//!
//! 1. The module must verify as pre-legalization XIR. In particular, `x.target`
//!    operations are rejected at this stage (they may only appear afterwards).
//! 2. Every region must be structurable: each block's terminator must lower
//!    through [`crate::structure_region`]. Reducible regions are counted for
//!    the direct `if`/`loop` fast path; irreducible regions are counted as
//!    dispatch-machine fallbacks. Unknown terminators are hard errors, never
//!    silent mismatches.
//! 3. Each top-level operation is stamped with the resolved target
//!    (`target` = triple string, `target.pointer_width`), so the printed
//!    module carries its legalization target deterministically.
//! 4. Backends then run [`select_target_intrinsics`]: known math intrinsics
//!    (`sqrt`/`floor`/`ceil`/`fabs`/`pow`/`abs` extern calls) become
//!    `x.target.<arch>.<name>` operations — the only place `x.target` ops
//!    may appear, verified afterwards with `allow_target_ops`.
//! 5. Backends then run [`select_target_casts`]: narrowing `x.core.cast`
//!    to `Int(8|16|32)` becomes `x.target.<arch>.trunc8|16|32`.
//! 6. Backends then run [`select_target_cmps`]: `x.core.cmp` becomes
//!    `x.target.<arch>.cmp` (the `predicate` attribute is kept).

use std::fmt;

use x_abi::TargetSpec;

use crate::attr::AttrValue;
use crate::context::Context;
use crate::dialect::DIALECT_TARGET;
use crate::id::OpName;
use crate::ir::{Module, Operation};
use crate::pass::Pass;
use crate::structured::{structure_region, StructureError};
use crate::types::Type;
use crate::verifier::{verify_module, verify_module_with, VerifierOptions, VerifyError};

/// What one legalization produced.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LegalizeReport {
    /// Triple string of the resolved target, e.g. `x86_64-linux`.
    pub target: String,
    /// Pointer width in bits.
    pub pointer_width: u8,
    /// Top-level operations carrying regions (functions).
    pub functions: usize,
    /// Total regions examined.
    pub regions: usize,
    /// Total blocks across all regions.
    pub blocks: usize,
    /// Regions whose CFG is reducible (direct if/loop lowering applies).
    pub reducible_regions: usize,
    /// Regions that need the dispatch-machine fallback.
    pub dispatch_regions: usize,
}

/// Why legalization failed.
#[derive(Clone, Debug, PartialEq)]
pub enum LegalizeError {
    /// The module does not verify as pre-legalization XIR.
    Verification(Vec<VerifyError>),
    /// A region cannot be structured.
    Structure(StructureError),
    /// An `x.target` operation was present before legalization.
    TargetTooEarly {
        /// Qualified name of the offending operation.
        op: String,
    },
}

impl fmt::Display for LegalizeError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Verification(errors) => {
                write!(f, "XIR verification failed before legalization: ")?;
                for (index, error) in errors.iter().enumerate() {
                    if index > 0 {
                        write!(f, "; ")?;
                    }
                    write!(f, "{error}")?;
                }
                Ok(())
            }
            Self::Structure(error) => write!(f, "cannot structure region: {error}"),
            Self::TargetTooEarly { op } => {
                write!(f, "`{op}` appears before target legalization")
            }
        }
    }
}

impl std::error::Error for LegalizeError {}

/// Legalizes `module` for `target`, returning the report.
///
/// # Errors
///
/// Returns [`LegalizeError`] when verification fails, an `x.target` operation
/// already exists, or a region uses a terminator the structured lowering does
/// not accept.
pub fn legalize_for_target(
    context: &mut Context,
    module: &mut Module,
    target: &TargetSpec,
) -> Result<LegalizeReport, LegalizeError> {
    verify_module(context, module).map_err(LegalizeError::Verification)?;

    if let Some(op) = find_target_op(context, module) {
        return Err(LegalizeError::TargetTooEarly { op });
    }

    let target_key = context.intern("target");
    let width_key = context.intern("target.pointer_width");
    let triple = target.to_string();

    let mut report = LegalizeReport {
        target: triple.clone(),
        pointer_width: target.pointer_width,
        functions: 0,
        regions: 0,
        blocks: 0,
        reducible_regions: 0,
        dispatch_regions: 0,
    };

    for op in &mut module.ops {
        if !op.regions.is_empty() {
            report.functions += 1;
        }
        for region in &op.regions {
            let flow = structure_region(context, region).map_err(LegalizeError::Structure)?;
            report.regions += 1;
            report.blocks += flow.states.len();
            if flow.reducible {
                report.reducible_regions += 1;
            } else {
                report.dispatch_regions += 1;
            }
        }
        op.attrs.set(target_key, AttrValue::String(triple.clone()));
        op.attrs.set(
            width_key,
            AttrValue::Integer(i64::from(target.pointer_width)),
        );
    }

    verify_module(context, module).map_err(LegalizeError::Verification)?;
    Ok(report)
}

/// Math extern callees lowered to `x.target` intrinsics during selection.
pub const TARGET_INTRINSICS: &[&str] = &["sqrt", "floor", "ceil", "fabs", "pow", "abs"];

fn attr_symbol(context: &Context, op: &Operation, key: &str) -> Option<String> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            if let AttrValue::Symbol(sym) = value {
                return context.resolve(*sym).map(str::to_string);
            }
        }
    }
    None
}

fn rewrite_intrinsics_in(
    context: &mut Context,
    op: &mut Operation,
    target_dialect: x_base::Symbol,
    arch: &str,
    callee_key: x_base::Symbol,
) -> usize {
    let mut count = 0;
    let is_core_call = context.resolve(op.name.dialect) == Some("x.core")
        && context.resolve(op.name.op) == Some("call");
    if is_core_call {
        if let Some(callee) = attr_symbol(context, op, "callee") {
            if TARGET_INTRINSICS.contains(&callee.as_str()) {
                let intrinsic = context.intern(&format!("{arch}.{callee}"));
                op.name = OpName::new(target_dialect, intrinsic);
                op.attrs.remove(callee_key);
                count += 1;
            }
        }
    }
    for region in &mut op.regions {
        for block in &mut region.blocks {
            for inner in &mut block.ops {
                count += rewrite_intrinsics_in(context, inner, target_dialect, arch, callee_key);
            }
            if let Some(term) = &mut block.terminator {
                count += rewrite_intrinsics_in(context, term, target_dialect, arch, callee_key);
            }
        }
    }
    count
}

fn target_arch_name(target: &TargetSpec) -> &'static str {
    match target.arch {
        x_abi::Arch::X86_64 => "x86_64",
        x_abi::Arch::AArch64 => "aarch64",
        x_abi::Arch::Wasm32 => "wasm32",
    }
}

/// Backend instruction selection: rewrites `x.core.call` to known math
/// intrinsics into `x.target.<arch>.<name>` operations, then verifies the
/// module with target operations allowed. Run inside a backend's
/// `legalize` after [`legalize_for_target`]; returns the rewrite count.
///
/// # Errors
///
/// Returns [`LegalizeError::Verification`] if the rewritten module fails
/// verification under target-allowing options.
pub fn select_target_intrinsics(
    context: &mut Context,
    module: &mut Module,
    target: &TargetSpec,
) -> Result<usize, LegalizeError> {
    let arch = target_arch_name(target);
    let target_dialect = context.intern(DIALECT_TARGET);
    let callee_key = context.intern("callee");
    let mut count = 0;
    for op in &mut module.ops {
        count += rewrite_intrinsics_in(context, op, target_dialect, arch, callee_key);
    }
    verify_module_with(
        context,
        module,
        VerifierOptions {
            allow_target_ops: true,
        },
    )
    .map_err(LegalizeError::Verification)?;
    Ok(count)
}

/// Narrowing integer cast widths lowered to `x.target` operations
/// during cast selection (`trunc8`/`trunc16`/`trunc32`).
pub const TARGET_CASTS: &[&str] = &["trunc8", "trunc16", "trunc32"];

fn cast_int_bits(context: &Context, op: &Operation) -> Option<u32> {
    for (symbol, attr) in op.attrs.iter() {
        if context.resolve(symbol) == Some("to") {
            if let AttrValue::Type(type_id) = attr {
                if let Some(Type::Int(bits)) = context.types.get(*type_id) {
                    return Some(*bits);
                }
            }
        }
    }
    None
}

fn rewrite_casts_in(
    context: &mut Context,
    op: &mut Operation,
    target_dialect: x_base::Symbol,
    arch: &str,
) -> usize {
    let mut count = 0;
    let is_core_cast = context.resolve(op.name.dialect) == Some("x.core")
        && context.resolve(op.name.op) == Some("cast");
    if is_core_cast {
        if let Some(bits) = cast_int_bits(context, op) {
            if matches!(bits, 8 | 16 | 32) {
                let intrinsic = context.intern(&format!("{arch}.trunc{bits}"));
                op.name = OpName::new(target_dialect, intrinsic);
                // The `to` type attribute is kept: it remains the
                // result-type record for emitters and verifiers.
                count += 1;
            }
        }
    }
    for region in &mut op.regions {
        for block in &mut region.blocks {
            for inner in &mut block.ops {
                count += rewrite_casts_in(context, inner, target_dialect, arch);
            }
            if let Some(term) = &mut block.terminator {
                count += rewrite_casts_in(context, term, target_dialect, arch);
            }
        }
    }
    count
}

/// Backend instruction selection for casts: `x.core.cast` to
/// `Int(8|16|32)` becomes `x.target.<arch>.trunc8|16|32`, then the
/// module is verified with target operations allowed. Wider or
/// non-integer casts stay `x.core.cast`. Run inside a backend's
/// `legalize` after [`legalize_for_target`], alongside
/// [`select_target_intrinsics`]; returns the rewrite count.
///
/// # Errors
///
/// Returns [`LegalizeError::Verification`] if the rewritten module
/// fails verification under target-allowing options.
pub fn select_target_casts(
    context: &mut Context,
    module: &mut Module,
    target: &TargetSpec,
) -> Result<usize, LegalizeError> {
    let arch = target_arch_name(target);
    let target_dialect = context.intern(DIALECT_TARGET);
    let mut count = 0;
    for op in &mut module.ops {
        count += rewrite_casts_in(context, op, target_dialect, arch);
    }
    verify_module_with(
        context,
        module,
        VerifierOptions {
            allow_target_ops: true,
        },
    )
    .map_err(LegalizeError::Verification)?;
    Ok(count)
}

fn rewrite_cmps_in(
    context: &mut Context,
    op: &mut Operation,
    target_dialect: x_base::Symbol,
    arch: &str,
) -> usize {
    let mut count = 0;
    let is_core_cmp = context.resolve(op.name.dialect) == Some("x.core")
        && context.resolve(op.name.op) == Some("cmp");
    if is_core_cmp {
        let intrinsic = context.intern(&format!("{arch}.cmp"));
        op.name = OpName::new(target_dialect, intrinsic);
        // The `predicate` attribute is kept: it remains the
        // comparison-kind record for emitters and verifiers.
        count += 1;
    }
    for region in &mut op.regions {
        for block in &mut region.blocks {
            for inner in &mut block.ops {
                count += rewrite_cmps_in(context, inner, target_dialect, arch);
            }
            if let Some(term) = &mut block.terminator {
                count += rewrite_cmps_in(context, term, target_dialect, arch);
            }
        }
    }
    count
}

/// Backend instruction selection for comparisons: `x.core.cmp`
/// becomes `x.target.<arch>.cmp` (predicate attribute kept), then
/// the module is verified with target operations allowed. Run
/// inside a backend's `legalize` after [`legalize_for_target`],
/// alongside [`select_target_intrinsics`] and
/// [`select_target_casts`]; returns the rewrite count.
///
/// # Errors
///
/// Returns [`LegalizeError::Verification`] if the rewritten module
/// fails verification under target-allowing options.
pub fn select_target_cmps(
    context: &mut Context,
    module: &mut Module,
    target: &TargetSpec,
) -> Result<usize, LegalizeError> {
    let arch = target_arch_name(target);
    let target_dialect = context.intern(DIALECT_TARGET);
    let mut count = 0;
    for op in &mut module.ops {
        count += rewrite_cmps_in(context, op, target_dialect, arch);
    }
    verify_module_with(
        context,
        module,
        VerifierOptions {
            allow_target_ops: true,
        },
    )
    .map_err(LegalizeError::Verification)?;
    Ok(count)
}

fn qualified_name(context: &Context, op: &Operation) -> String {
    format!(
        "{}.{}",
        context.resolve(op.name.dialect).unwrap_or(""),
        context.resolve(op.name.op).unwrap_or("")
    )
}

fn find_target_op_in(context: &Context, op: &Operation) -> Option<String> {
    if context.resolve(op.name.dialect) == Some("x.target") {
        return Some(qualified_name(context, op));
    }
    for region in &op.regions {
        for block in &region.blocks {
            for inner in block.ops.iter().chain(block.terminator.iter()) {
                if let Some(found) = find_target_op_in(context, inner) {
                    return Some(found);
                }
            }
        }
    }
    None
}

fn find_target_op(context: &Context, module: &Module) -> Option<String> {
    module
        .ops
        .iter()
        .find_map(|op| find_target_op_in(context, op))
}

/// [`Pass`] wrapper around [`legalize_for_target`] for pipeline use.
#[derive(Clone, Debug)]
pub struct TargetLegalizePass {
    /// Resolved target.
    pub target: TargetSpec,
    /// Report of the most recent run.
    pub report: Option<LegalizeReport>,
}

impl TargetLegalizePass {
    /// Creates a pass legalizing for `target`.
    #[must_use]
    pub fn new(target: TargetSpec) -> Self {
        Self {
            target,
            report: None,
        }
    }
}

impl Pass for TargetLegalizePass {
    fn name(&self) -> &str {
        "legalize-target"
    }

    fn run(&mut self, context: &mut Context, module: &mut Module) -> Result<(), String> {
        self.report = Some(
            legalize_for_target(context, module, &self.target)
                .map_err(|error| error.to_string())?,
        );
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use x_mir::{
        MirBinOp, MirConstant, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
        SsaTerminator, SsaValue, SsaValueKind,
    };

    use super::*;
    use crate::lower::lower_ssa_function;

    fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
        SsaValue {
            ty: MirType::Int(64),
            block,
            kind,
        }
    }

    fn diamond_module(context: &mut Context) -> Module {
        let ssa = SsaFunction {
            name: "pick".to_string(),
            parameters: vec![0, 1],
            parameter_types: vec![MirType::Int(64), MirType::Int(64)],
            return_type: MirType::Int(64),
            blocks: vec![
                SsaBlock {
                    id: 0,
                    predecessors: Vec::new(),
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::BinaryOp {
                        dest: 2,
                        op: MirBinOp::Eq,
                        left: SsaOperand::Value(0),
                        right: SsaOperand::Value(1),
                    }],
                    terminator: SsaTerminator::CondBranch {
                        cond: SsaOperand::Value(2),
                        then_block: 1,
                        else_block: 2,
                    },
                },
                SsaBlock {
                    id: 1,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 3,
                        value: SsaOperand::Constant(MirConstant::Int(10)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 2,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 4,
                        value: SsaOperand::Constant(MirConstant::Int(20)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 3,
                    predecessors: vec![1, 2],
                    phis: vec![SsaPhi {
                        dest: 5,
                        local: 0,
                        ty: MirType::Int(64),
                        incoming: vec![(1, 3), (2, 4)],
                    }],
                    instructions: Vec::new(),
                    terminator: SsaTerminator::Return {
                        value: Some(SsaOperand::Value(5)),
                    },
                },
            ],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                int_value(0, SsaValueKind::Parameter(1)),
                SsaValue {
                    ty: MirType::Bool,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
                int_value(1, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(3, SsaValueKind::Phi),
            ],
        };
        let op = lower_ssa_function(context, &ssa).expect("SSA diamond lowers");
        let mut module = Module::new();
        module.add(op);
        module
    }

    #[test]
    fn legalization_stamps_target_and_counts_regions() {
        let mut context = Context::new();
        let mut module = diamond_module(&mut context);
        let report = legalize_for_target(&mut context, &mut module, &TargetSpec::wasm32_wasi())
            .expect("diamond legalizes");
        assert_eq!(report.target, "wasm32-wasi");
        assert_eq!(report.pointer_width, 32);
        assert_eq!(report.functions, 1);
        assert_eq!(report.regions, 1);
        assert_eq!(report.blocks, 4);
        assert_eq!(report.reducible_regions, 1);
        assert_eq!(report.dispatch_regions, 0);

        let printed = crate::print::print_module(&context, &module);
        assert!(printed.contains("target = \"wasm32-wasi\""), "{printed}");
        assert!(printed.contains("target.pointer_width = 32"), "{printed}");
    }

    #[test]
    fn legalization_pass_reports_through_pipeline() {
        let mut context = Context::new();
        let mut module = diamond_module(&mut context);
        let mut pass = TargetLegalizePass::new(TargetSpec::x86_64_linux());
        crate::pass::Pass::run(&mut pass, &mut context, &mut module).expect("pass runs");
        assert_eq!(pass.name(), "legalize-target");
        let report = pass.report.expect("report recorded");
        assert_eq!(report.target, "x86_64-linux");
        assert_eq!(report.pointer_width, 64);
    }

    #[test]
    fn intrinsic_selection_rewrites_math_calls_to_target_ops() {
        let float_value = |block: usize, kind: SsaValueKind| SsaValue {
            ty: MirType::Float(64),
            block,
            kind,
        };
        let ssa = SsaFunction {
            name: "root".to_string(),
            parameters: vec![0],
            parameter_types: vec![MirType::Float(64)],
            return_type: MirType::Float(64),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Call {
                    dest: Some(1),
                    func: SsaOperand::Global("sqrt".to_string()),
                    args: vec![SsaOperand::Value(0)],
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(1)),
                },
            }],
            values: vec![
                float_value(0, SsaValueKind::Parameter(0)),
                float_value(0, SsaValueKind::Instruction),
            ],
        };
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &ssa).expect("SSA call lowers");
        let mut module = Module::new();
        module.add(op);

        legalize_for_target(&mut context, &mut module, &TargetSpec::x86_64_linux())
            .expect("shared legalization passes");
        let selected =
            select_target_intrinsics(&mut context, &mut module, &TargetSpec::x86_64_linux())
                .expect("selection verifies");
        assert_eq!(selected, 1);

        let printed = crate::print::print_module(&context, &module);
        assert!(printed.contains("x.target.x86_64.sqrt"), "{printed}");
        // Default verification still rejects x.target ops before legalization.
        assert!(crate::verify_module(&context, &module).is_err());
    }

    #[test]
    fn select_target_casts_rewrites_narrowing_int_casts() {
        let mut dest_value = int_value(0, SsaValueKind::Instruction);
        dest_value.ty = MirType::Int(8);
        let ssa = SsaFunction {
            name: "root".to_string(),
            parameters: vec![0],
            parameter_types: vec![MirType::Int(64)],
            return_type: MirType::Int(8),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Cast {
                    dest: 1,
                    value: SsaOperand::Value(0),
                    ty: MirType::Int(8),
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(1)),
                },
            }],
            values: vec![int_value(0, SsaValueKind::Parameter(0)), dest_value],
        };
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &ssa).expect("SSA cast lowers");
        let mut module = Module::new();
        module.add(op);

        legalize_for_target(&mut context, &mut module, &TargetSpec::x86_64_linux())
            .expect("shared legalization passes");
        let selected = select_target_casts(&mut context, &mut module, &TargetSpec::x86_64_linux())
            .expect("cast selection verifies");
        assert_eq!(selected, 1);

        let printed = crate::print::print_module(&context, &module);
        assert!(printed.contains("x.target.x86_64.trunc8"), "{printed}");
        // Default verification still rejects x.target ops before legalization.
        assert!(crate::verify_module(&context, &module).is_err());
    }

    #[test]
    fn select_target_cmps_rewrites_core_cmp() {
        let ssa = SsaFunction {
            name: "root".to_string(),
            parameters: vec![0, 1],
            parameter_types: vec![MirType::Int(64), MirType::Int(64)],
            return_type: MirType::Bool,
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::BinaryOp {
                    dest: 2,
                    op: MirBinOp::Eq,
                    left: SsaOperand::Value(0),
                    right: SsaOperand::Value(1),
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(2)),
                },
            }],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                int_value(0, SsaValueKind::Parameter(1)),
                SsaValue {
                    ty: MirType::Bool,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
            ],
        };
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &ssa).expect("SSA cmp lowers");
        let mut module = Module::new();
        module.add(op);

        legalize_for_target(&mut context, &mut module, &TargetSpec::x86_64_linux())
            .expect("shared legalization passes");
        let selected = select_target_cmps(&mut context, &mut module, &TargetSpec::x86_64_linux())
            .expect("cmp selection verifies");
        assert_eq!(selected, 1);

        let printed = crate::print::print_module(&context, &module);
        assert!(printed.contains("x.target.x86_64.cmp"), "{printed}");
        // Default verification still rejects x.target ops before legalization.
        assert!(crate::verify_module(&context, &module).is_err());
    }
}
