// X 语言中层中间表示（MIR）
//
// MIR 是控制流图（CFG）形式的表示，适合进行：
// - 控制流分析和数据流分析
// - Perceus 内存管理分析
// - 优化 Pass（常量传播、DCE 等）
//
// 架构位置：HIR → MIR → LIR

pub mod borrow;
pub mod const_prop;
pub mod dead_code;
pub mod lower;
pub mod mir;
pub mod perceus;
pub mod perceus_insert;
pub mod perceus_ssa;
pub mod ssa;
pub mod ssa_de;

// 重导出主要类型
pub use borrow::{
    borrows_by_name, infer_borrows, BorrowReport, ConsumeReason, ConsumeSite, FunctionBorrows,
    OwnershipClass,
};
pub use const_prop::{constant_propagation, ConstantPropagation};
pub use dead_code::{dead_code_elimination, DeadCodeElimination};
pub use lower::{
    lower_hir_to_mir, lower_hir_to_mir_with_options, MirLowerError, MirLowerOptions, MirLowerResult,
};
pub use mir::*;
pub use perceus::{
    analyze_hir, BasicBlock, ControlFlowAnalysis, FunctionAnalysis, FunctionSignature,
    InterproceduralContext, MemoryOp, OwnershipFact, OwnershipState, ParamOwnershipBehavior,
    PerceusAnalyzer, PerceusError, PerceusIR, ReturnOwnershipBehavior, ReuseAnalysis, ReusePair,
    SourcePos,
};
pub use perceus_insert::{
    insert_drops, insert_dups, insert_perceus_ops, insert_reuse, DropInsertion, DupInsertion,
    PerceusInsertion, ReuseInsertion,
};
pub use perceus_ssa::{
    analyze_ownership, is_rc_type, verify_rc, DropSite, DupSite, FunctionOwnership,
    OwnershipReport, RcError, ReuseCandidate,
};
pub use ssa::{
    lower_function_to_ssa, lower_mir_to_ssa, verify_ssa, SsaBlock, SsaBlockId, SsaError,
    SsaFunction, SsaInstruction, SsaModule, SsaOperand, SsaPhi, SsaTerminator, SsaValue,
    SsaValueId, SsaValueKind,
};
pub use ssa_de::lower_ssa_to_mir;
