//! XIR: the dialect-based low-level intermediate representation for XCA2.
//!
//! XIR is the single input format every backend consumes. It is deliberately
//! small and self-contained:
//!
//! - [`Context`] interns symbols and structural [`Type`]s, registers dialects,
//!   and owns the SSA value table;
//! - [`Module`] is a list of top-level [`Operation`]s, each with operands,
//!   results, successors, nested [`Region`]s and ordered attributes;
//! - [`Builder`](builder::OpBuilder) constructs operations with result
//!   allocation checked against the context;
//! - [`verify_module`] enforces dialect registration, terminator shape,
//!   successor arity/types, SSA dominance, and target-op legalization;
//! - [`apply_conversion`] rewrites illegal operations to a fixed point under a
//!   [`ConversionTarget`];
//! - [`PassManager`] runs passes in order, optionally verifying and printing
//!   between them;
//! - [`lower_mir_module`] lowers legacy SSA MIR into XIR for `--emit xir`;
//! - [`print_module`] renders a deterministic textual form for `--emit xir`.
//!
//! The six standard dialects are `x.core` (arithmetic, control flow, calls,
//! aggregates), `x.mir` (borrow/dup/drop/reuse), `x.rc` (alloc/retain/release),
//! `x.effect` (perform/handle/resume), `x.abi` (calling conventions and
//! layouts), and the open `x.target` dialect (backend-specific operations that
//! must be legalized before verification succeeds).

pub mod abi;
pub mod analysis;
pub mod attr;
pub mod builder;
pub mod context;
pub mod conversion;
pub mod dialect;
pub mod exec;
pub mod id;
pub mod ir;
pub mod legalize;
pub mod location;
pub mod lower;
pub mod pass;
pub mod passes;
pub mod print;
pub mod structured;
pub mod types;
pub mod verifier;

pub use abi::{abi_type, AbiLoweringError};
pub use analysis::{analyze_reducibility, compute_dominators, reachable_blocks, Reducibility};
pub use attr::{AttrDict, AttrValue};
pub use builder::OpBuilder;
pub use context::Context;
pub use conversion::{apply_conversion, ConversionError, ConversionTarget, RewritePattern};
pub use dialect::{
    DialectRegistry, DIALECT_ABI, DIALECT_CORE, DIALECT_EFFECT, DIALECT_MIR, DIALECT_RC,
    DIALECT_TARGET,
};
pub use exec::{ExecError, ExecValue, XirExecutor};
pub use id::{BlockId, LocationId, OpName, TypeId, ValueId};
pub use ir::{Block, Module, Operation, Region, Successor};
pub use legalize::{
    legalize_for_target, select_target_casts, select_target_cmps, select_target_intrinsics,
    LegalizeError, LegalizeReport, TargetLegalizePass, TARGET_INTRINSICS,
};
pub use location::{LocationData, LocationTable};
pub use lower::{
    lower_mir_module, lower_mir_module_with_ssa, lower_ssa_function, lower_ssa_module,
    LoweringError,
};
pub use pass::{Pass, PassError, PassManager, PassManagerOptions, PassReport, PassSnapshot};
pub use passes::{standard_pipeline, standard_pipeline_with, ConstFoldPass, DcePass};
pub use print::print_module;
pub use structured::{
    reloop_region, structure_region, Assignment, Edge, Reloop, StructureError, StructuredFlow,
    StructuredState, Transition,
};
pub use types::{Type, TypeInterner};
pub use verifier::{
    verify_module, verify_module_with, VerifierOptions, VerifyError, VerifyErrorKind,
};

/// A module paired with the context that owns its value, type, and symbol ids.
///
/// Ids are only meaningful together with their context, so code that stores a
/// lowered module should keep both. Query engines and backends pass this pair
/// around instead of a bare [`Module`].
#[derive(Debug)]
pub struct XirModule {
    /// Shared interning and type context.
    pub context: Context,
    /// The module itself.
    pub module: Module,
}

impl XirModule {
    /// Pairs a context with a module.
    #[must_use]
    pub fn new(context: Context, module: Module) -> Self {
        Self { context, module }
    }

    /// Verifies the module against its context.
    ///
    /// # Errors
    ///
    /// Returns every verification failure.
    pub fn verify(&self) -> Result<(), Vec<VerifyError>> {
        verify_module(&self.context, &self.module)
    }

    /// Renders the module in the deterministic textual form.
    #[must_use]
    pub fn print(&self) -> String {
        print_module(&self.context, &self.module)
    }
}
