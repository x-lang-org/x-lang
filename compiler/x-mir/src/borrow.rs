//! SSA borrow inference (the first Perceus step).
//!
//! Ownership model for this pass:
//!
//! - Reference-counted parameters are **borrowed**: the caller owns the
//!   argument and keeps it alive for the call. A callee never drops a
//!   parameter.
//! - Reference-counted results of user functions are **owned** by the caller.
//!   Returning a borrowed value therefore requires a `dup`; the pass reports
//!   that site ([`ConsumeSite::requires_dup`]).
//! - Values allocated by the function (`Alloc`, `Dup`, `Reuse`) and results of
//!   known allocating runtime constructors are **owned**.
//! - Copies (`Assign`), projections (`FieldAccess`, `ArrayAccess`, `Load`) and
//!   representations casts are **borrowed aliases**, unless the value is a
//!   mixed phi (see below).
//! - A phi is owned when at least one incoming value is owned; borrowed
//!   incoming values on such a phi need a `dup` on their edge.
//! - Writes into aggregates (`SetField`, `ArrayStore`, `Store`, `InitArray`
//!   elements), `return`, `drop`, `reuse`, and phi edges are **consuming**
//!   positions. A borrowed value in a consuming position needs a `dup`.
//!
//! The pass only classifies and reports; it does not rewrite the module.
//! [`crate::perceus_ssa::verify_rc`] continues to verify explicit operations,
//! and the insertion step consumes this report in a later milestone.

use std::collections::{HashMap, HashSet};

use crate::mir::MirType;
use crate::perceus_ssa::is_rc_type;
use crate::ssa::{SsaFunction, SsaInstruction, SsaModule, SsaOperand, SsaTerminator, SsaValueId};

/// Ownership class of one SSA value or parameter.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum OwnershipClass {
    /// Copy type (integer, float, boolean, char, unit, function, array).
    Copy,
    /// The function holds one reference that it must eventually consume.
    Owned,
    /// A borrowed view; the function must not consume or drop it.
    Borrowed,
}

impl OwnershipClass {
    /// `true` for [`OwnershipClass::Owned`].
    #[must_use]
    pub const fn is_owned(self) -> bool {
        matches!(self, Self::Owned)
    }

    /// `true` for [`OwnershipClass::Borrowed`].
    #[must_use]
    pub const fn is_borrowed(self) -> bool {
        matches!(self, Self::Borrowed)
    }
}

/// Why a value is in a consuming position.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ConsumeReason {
    /// Returned to the caller.
    Return,
    /// Flows into a phi node on this edge.
    PhiEdge,
    /// Stored into a struct field.
    FieldStore,
    /// Stored into an indexed aggregate.
    IndexStore,
    /// Stored through a pointer.
    PointerStore,
    /// Placed into a fixed-array literal.
    ArrayInit,
    /// Explicit `drop`.
    Drop,
    /// Source allocation of `reuse`.
    Reuse,
    /// Moved into a runtime call that takes ownership of the argument.
    CallArgument,
}

/// One consuming use of a reference-counted value.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ConsumeSite {
    /// Block containing the use.
    pub block: usize,
    /// Instruction index; `None` denotes the terminator or a phi edge.
    pub instruction: Option<usize>,
    /// Value being consumed (may be an alias).
    pub value: SsaValueId,
    /// Canonical owner of `value` (the value whose reference count moves).
    pub owner: SsaValueId,
    /// Why the value is consumed.
    pub reason: ConsumeReason,
    /// Element index for [`ConsumeReason::ArrayInit`].
    pub element_index: Option<usize>,
    /// `true` when the value is borrowed and a `dup` must be inserted before
    /// this site to give the consumer its own reference.
    pub requires_dup: bool,
}

/// Borrow inference facts for one function.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FunctionBorrows {
    /// Function name.
    pub name: String,
    /// Class of each parameter, in declaration order.
    pub parameter_classes: Vec<OwnershipClass>,
    /// Class of the function result.
    pub return_class: OwnershipClass,
    /// Class of every SSA value; vector index is the value id.
    pub value_classes: Vec<OwnershipClass>,
    /// For an `Assign` alias, the canonical value that owns the reference.
    pub alias_of: Vec<Option<SsaValueId>>,
    /// Every consuming use of a reference-counted value.
    pub consume_sites: Vec<ConsumeSite>,
    /// Values that own a reference directly (aliases excluded).
    pub owned_values: Vec<SsaValueId>,
}

impl FunctionBorrows {
    /// Consuming sites that need a `dup` first.
    pub fn dup_sites(&self) -> impl Iterator<Item = &ConsumeSite> {
        self.consume_sites.iter().filter(|site| site.requires_dup)
    }

    /// Ownership class of `value`.
    #[must_use]
    pub fn class_of(&self, value: SsaValueId) -> OwnershipClass {
        self.value_classes
            .get(value)
            .copied()
            .unwrap_or(OwnershipClass::Copy)
    }

    /// Canonical owner of `value` (follows `Assign` aliases).
    #[must_use]
    pub fn owner_of(&self, value: SsaValueId) -> SsaValueId {
        let mut current = value;
        for _ in 0..=self.alias_of.len() {
            match self.alias_of.get(current).copied().flatten() {
                Some(next) if next != current => current = next,
                _ => break,
            }
        }
        current
    }
}

/// Borrow inference facts for a module.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BorrowReport {
    /// Module name.
    pub name: String,
    /// Per-function facts.
    pub functions: Vec<FunctionBorrows>,
}

/// Infers ownership classes and consuming sites for every function.
#[must_use]
pub fn infer_borrows(module: &SsaModule) -> BorrowReport {
    let defined: HashSet<&str> = module
        .functions
        .iter()
        .map(|function| function.name.as_str())
        .collect();
    BorrowReport {
        name: module.name.clone(),
        functions: module
            .functions
            .iter()
            .map(|function| analyze_function(function, &defined))
            .collect(),
    }
}

fn analyze_function(function: &SsaFunction, defined: &HashSet<&str>) -> FunctionBorrows {
    let value_classes = classify_values(function, defined);
    let alias_of = compute_aliases(function, &value_classes);
    let mut consume_sites = Vec::new();

    for (block_index, block) in function.blocks.iter().enumerate() {
        for (instruction_index, instruction) in block.instructions.iter().enumerate() {
            collect_instruction_uses(
                &value_classes,
                block_index,
                instruction_index,
                instruction,
                &mut consume_sites,
            );
        }
        for phi in &block.phis {
            let phi_class = value_class(function, &value_classes, phi.dest);
            if !phi_class.is_owned() {
                continue;
            }
            for (predecessor, value) in &phi.incoming {
                if let Some(class) = value_classes.get(*value) {
                    if *class != OwnershipClass::Copy {
                        record_use(
                            &mut consume_sites,
                            *predecessor,
                            None,
                            *value,
                            *class,
                            ConsumeReason::PhiEdge,
                            None,
                        );
                    }
                }
            }
        }
        if let SsaTerminator::Return {
            value: Some(SsaOperand::Value(value)),
        } = &block.terminator
        {
            if let Some(class) = value_classes.get(*value) {
                if *class != OwnershipClass::Copy {
                    record_use(
                        &mut consume_sites,
                        block_index,
                        None,
                        *value,
                        *class,
                        ConsumeReason::Return,
                        None,
                    );
                }
            }
        }
    }

    let parameter_classes = function
        .parameters
        .iter()
        .enumerate()
        .map(|(index, _value)| {
            function
                .parameter_types
                .get(index)
                .map_or(OwnershipClass::Copy, |ty| {
                    if is_rc_type(ty) {
                        OwnershipClass::Borrowed
                    } else {
                        OwnershipClass::Copy
                    }
                })
        })
        .collect();

    let return_class = if is_rc_type(&function.return_type) {
        OwnershipClass::Owned
    } else {
        OwnershipClass::Copy
    };
    for site in &mut consume_sites {
        site.owner = canonical_owner(&alias_of, site.value);
    }
    let owned_values = value_classes
        .iter()
        .enumerate()
        .filter_map(|(value, class)| {
            (class.is_owned() && alias_of.get(value).copied().flatten().is_none()).then_some(value)
        })
        .collect();

    FunctionBorrows {
        name: function.name.clone(),
        parameter_classes,
        return_class,
        value_classes,
        alias_of,
        consume_sites,
        owned_values,
    }
}

fn canonical_owner(alias_of: &[Option<SsaValueId>], value: SsaValueId) -> SsaValueId {
    let mut current = value;
    for _ in 0..=alias_of.len() {
        match alias_of.get(current).copied().flatten() {
            Some(next) if next != current => current = next,
            _ => break,
        }
    }
    current
}

/// Resolves `Assign` destinations to the value that owns the reference.
fn compute_aliases(function: &SsaFunction, classes: &[OwnershipClass]) -> Vec<Option<SsaValueId>> {
    let mut alias_of = vec![None; function.values.len()];
    for block in &function.blocks {
        for instruction in &block.instructions {
            let SsaInstruction::Assign {
                dest,
                value: SsaOperand::Value(source),
            } = instruction
            else {
                continue;
            };
            if !classes.get(*source).is_some_and(|class| {
                matches!(class, OwnershipClass::Owned | OwnershipClass::Borrowed)
            }) {
                continue;
            }
            alias_of[*dest] = Some(canonical_owner(&alias_of, *source));
        }
    }
    alias_of
}

/// Classifies every SSA value. The lattice is `Copy < Borrowed < Owned`;
/// definitions only ever move from `Borrowed` to `Owned`, so the fixpoint is
/// monotone and terminates.
fn classify_values(function: &SsaFunction, defined: &HashSet<&str>) -> Vec<OwnershipClass> {
    let mut classes: Vec<OwnershipClass> = function
        .values
        .iter()
        .map(|value| {
            if is_rc_type(&value.ty) {
                OwnershipClass::Borrowed
            } else {
                OwnershipClass::Copy
            }
        })
        .collect();
    for (index, value) in function.parameters.iter().enumerate() {
        if function.parameter_types.get(index).is_some_and(is_rc_type) {
            classes[*value] = OwnershipClass::Borrowed;
        } else {
            classes[*value] = OwnershipClass::Copy;
        }
    }

    loop {
        let mut changed = false;
        for block in &function.blocks {
            for phi in &block.phis {
                if !value_class_of(function, phi.dest).is_some_and(is_rc_type) {
                    continue;
                }
                let any_owned = phi
                    .incoming
                    .iter()
                    .any(|(_, value)| classes.get(*value) == Some(&OwnershipClass::Owned));
                if any_owned && classes[phi.dest] != OwnershipClass::Owned {
                    classes[phi.dest] = OwnershipClass::Owned;
                    changed = true;
                }
            }
            for instruction in &block.instructions {
                let Some(dest) = instruction.dest() else {
                    continue;
                };
                if classes.get(dest) != Some(&OwnershipClass::Borrowed) {
                    continue;
                }
                if !is_rc_type(&function.values[dest].ty) {
                    continue;
                }
                let owned = match instruction {
                    SsaInstruction::Alloc { .. }
                    | SsaInstruction::Dup { .. }
                    | SsaInstruction::Reuse { .. } => true,
                    SsaInstruction::Call { func, .. } => call_returns_owned(func, defined),
                    SsaInstruction::Assign {
                        value: SsaOperand::Value(source),
                        ..
                    } => classes.get(*source) == Some(&OwnershipClass::Owned),
                    SsaInstruction::Assign { .. }
                    | SsaInstruction::BinaryOp { .. }
                    | SsaInstruction::UnaryOp { .. }
                    | SsaInstruction::FieldAccess { .. }
                    | SsaInstruction::ArrayAccess { .. }
                    | SsaInstruction::InitArray { .. }
                    | SsaInstruction::ArrayBinOp { .. }
                    | SsaInstruction::Load { .. }
                    | SsaInstruction::Cast { .. }
                    | SsaInstruction::Drop { .. }
                    | SsaInstruction::SetField { .. }
                    | SsaInstruction::ArrayStore { .. }
                    | SsaInstruction::Store { .. }
                    | SsaInstruction::WhenGuard { .. } => false,
                };
                if owned {
                    classes[dest] = OwnershipClass::Owned;
                    changed = true;
                }
            }
        }
        if !changed {
            break;
        }
    }
    classes
}

fn value_class_of(function: &SsaFunction, value: SsaValueId) -> Option<&MirType> {
    function.values.get(value).map(|metadata| &metadata.ty)
}

fn value_class(
    function: &SsaFunction,
    classes: &[OwnershipClass],
    value: SsaValueId,
) -> OwnershipClass {
    if value >= classes.len() || !is_rc_type(&function.values[value].ty) {
        return OwnershipClass::Copy;
    }
    classes[value]
}

fn call_returns_owned(func: &SsaOperand, defined: &HashSet<&str>) -> bool {
    let SsaOperand::Global(name) = func else {
        return false;
    };
    if defined.contains(name.as_str()) {
        // User functions always return an owned reference for RC result types;
        // the callee dups borrowed returns.
        return true;
    }
    runtime_owned_return(name)
}

/// Runtime functions that return a fresh, caller-owned reference.
///
/// Everything not listed here (FFI, unknown externs) is treated as borrowed
/// so the pass never invents a drop for memory it does not own.
fn runtime_owned_return(name: &str) -> bool {
    matches!(
        name,
        "x_from_int"
            | "x_from_double"
            | "x_from_bool"
            | "x_from_char"
            | "x_from_str"
            | "x_from_ptr"
            | "x_from_ptr_owned"
            | "x_list_new"
            | "x_list_new_kind"
            | "x_list_new_filled_int"
            | "x_list_new_filled_double"
            | "x_list_get"
            | "x_map_new"
            | "x_map_get"
            | "__index__"
            | "x_str_concat"
            | "x_substring"
            | "x_fmt_value"
            | "x_to_str"
            | "x_ptr_to_str"
    ) || name.starts_with("x_list_get_")
}

fn collect_instruction_uses(
    classes: &[OwnershipClass],
    block: usize,
    instruction_index: usize,
    instruction: &SsaInstruction,
    sites: &mut Vec<ConsumeSite>,
) {
    let mut consume =
        |operand: &SsaOperand, reason: ConsumeReason, element_index: Option<usize>| {
            if let SsaOperand::Value(value) = operand {
                if let Some(class) = classes.get(*value) {
                    if *class != OwnershipClass::Copy {
                        record_use(
                            sites,
                            block,
                            Some(instruction_index),
                            *value,
                            *class,
                            reason,
                            element_index,
                        );
                    }
                }
            }
        };

    match instruction {
        SsaInstruction::SetField { value, .. } => {
            consume(value, ConsumeReason::FieldStore, None);
        }
        SsaInstruction::ArrayStore { value, .. } => {
            consume(value, ConsumeReason::IndexStore, None);
        }
        SsaInstruction::Store { value, .. } => {
            consume(value, ConsumeReason::PointerStore, None);
        }
        SsaInstruction::InitArray { elems, .. } => {
            for (index, element) in elems.iter().enumerate() {
                consume(element, ConsumeReason::ArrayInit, Some(index));
            }
        }
        SsaInstruction::Drop { value } => {
            consume(value, ConsumeReason::Drop, None);
        }
        SsaInstruction::Reuse { src, .. } => {
            consume(src, ConsumeReason::Reuse, None);
        }
        SsaInstruction::Call {
            func: SsaOperand::Global(name),
            args,
            ..
        } if name == "x_from_ptr_owned" => {
            // The box takes ownership of the pointer: the reference moves into
            // the box and is released when the containing aggregate dies.
            for (index, argument) in args.iter().enumerate() {
                consume(argument, ConsumeReason::CallArgument, Some(index));
            }
        }
        SsaInstruction::Call {
            func: SsaOperand::Global(name),
            args,
            ..
        } if matches!(name.as_str(), "x_list_push_ptr" | "x_list_set_ptr") => {
            // The typed pointer list stores the pointer itself (no box, no
            // retain), so the reference moves into the list. Treating the call
            // as a borrow would make the caller release an object the list
            // still points at — a use-after-free the moment the drop lands.
            let payload = if name == "x_list_push_ptr" { 1 } else { 2 };
            if let Some(argument) = args.get(payload) {
                consume(argument, ConsumeReason::CallArgument, Some(payload));
            }
        }
        SsaInstruction::Assign { .. }
        | SsaInstruction::BinaryOp { .. }
        | SsaInstruction::UnaryOp { .. }
        | SsaInstruction::Call { .. }
        | SsaInstruction::FieldAccess { .. }
        | SsaInstruction::ArrayAccess { .. }
        | SsaInstruction::ArrayBinOp { .. }
        | SsaInstruction::Alloc { .. }
        | SsaInstruction::Load { .. }
        | SsaInstruction::Cast { .. }
        | SsaInstruction::Dup { .. }
        | SsaInstruction::WhenGuard { .. } => {}
    }
}

fn record_use(
    sites: &mut Vec<ConsumeSite>,
    block: usize,
    instruction: Option<usize>,
    value: SsaValueId,
    class: OwnershipClass,
    reason: ConsumeReason,
    element_index: Option<usize>,
) {
    sites.push(ConsumeSite {
        block,
        instruction,
        value,
        owner: value,
        reason,
        element_index,
        requires_dup: class.is_borrowed(),
    });
}

/// Convenience map from module function name to its inferred facts.
#[must_use]
pub fn borrows_by_name(report: &BorrowReport) -> HashMap<&str, &FunctionBorrows> {
    report
        .functions
        .iter()
        .map(|function| (function.name.as_str(), function))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::mir::{
        MirBasicBlock, MirConstant, MirInstruction, MirOperand, MirParameter, MirTerminator,
    };
    use crate::ssa::lower_function_to_ssa;

    fn block(
        id: usize,
        instructions: Vec<MirInstruction>,
        terminator: MirTerminator,
    ) -> MirBasicBlock {
        MirBasicBlock {
            id,
            instructions,
            terminator,
        }
    }

    fn lower(
        parameters: Vec<(&str, MirType)>,
        return_type: MirType,
        blocks: Vec<MirBasicBlock>,
        locals: Vec<MirType>,
    ) -> crate::ssa::SsaFunction {
        let mut builder = crate::mir::MirBuilder::new("test");
        builder.create_function(
            "f",
            parameters
                .into_iter()
                .enumerate()
                .map(|(index, (name, ty))| MirParameter {
                    name: name.to_string(),
                    ty,
                    index,
                })
                .collect(),
            return_type,
        );
        builder.set_current_function(0);
        for ty in locals {
            builder.create_local(ty);
        }
        for block in blocks {
            builder.add_block(block);
        }
        let mut module = builder.build();
        let function = module.functions.remove(0);
        lower_function_to_ssa(&function).expect("MIR to SSA")
    }

    fn report(function: crate::ssa::SsaFunction) -> FunctionBorrows {
        let module = SsaModule {
            name: "test".to_string(),
            functions: vec![function],
        };
        infer_borrows(&module).functions.remove(0)
    }

    fn alloc_string(dest: usize) -> MirInstruction {
        MirInstruction::Alloc {
            dest,
            ty: MirType::String,
            size: 16,
        }
    }

    fn string_call(dest: usize) -> MirInstruction {
        MirInstruction::Call {
            dest: Some(dest),
            func: MirOperand::Global("x_from_str".to_string()),
            args: vec![MirOperand::Constant(MirConstant::String("x".to_string()))],
        }
    }

    #[test]
    fn returned_allocation_is_owned() {
        let ssa = lower(
            Vec::new(),
            MirType::String,
            vec![block(
                0,
                vec![alloc_string(0)],
                MirTerminator::Return {
                    value: Some(MirOperand::Local(0)),
                },
            )],
            vec![MirType::String],
        );
        let facts = report(ssa);
        assert_eq!(facts.return_class, OwnershipClass::Owned);
        assert_eq!(facts.value_classes[0], OwnershipClass::Owned);
        let site = facts
            .consume_sites
            .iter()
            .find(|site| site.reason == ConsumeReason::Return);
        assert!(site.is_some_and(|site| !site.requires_dup));
    }

    #[test]
    fn returned_parameter_needs_dup() {
        let ssa = lower(
            vec![("s", MirType::String)],
            MirType::String,
            vec![block(
                0,
                Vec::new(),
                MirTerminator::Return {
                    value: Some(MirOperand::Param(0)),
                },
            )],
            Vec::new(),
        );
        let facts = report(ssa);
        assert_eq!(facts.parameter_classes[0], OwnershipClass::Borrowed);
        assert_eq!(facts.return_class, OwnershipClass::Owned);
        let site = facts
            .consume_sites
            .iter()
            .find(|site| site.reason == ConsumeReason::Return);
        assert!(site.is_some_and(|site| site.requires_dup));
    }

    #[test]
    fn runtime_constructor_is_owned() {
        let ssa = lower(
            Vec::new(),
            MirType::Unit,
            vec![block(
                0,
                vec![
                    string_call(0),
                    MirInstruction::Call {
                        dest: None,
                        func: MirOperand::Global("x_print".to_string()),
                        args: vec![MirOperand::Local(0)],
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![MirType::String],
        );
        let facts = report(ssa);
        assert_eq!(facts.value_classes[0], OwnershipClass::Owned);
        // `x_print` borrows its argument, so the call itself is not a
        // consuming site.
        assert!(facts
            .consume_sites
            .iter()
            .all(|site| site.reason != ConsumeReason::Return));
    }

    #[test]
    fn typed_pointer_list_push_consumes_the_payload() {
        // `entries.push(Entry(...))` lowers to `x_list_push_ptr(list, ptr)`.
        // The list stores the pointer without retaining, so the reference
        // moves into the list; only the payload argument is consumed, not the
        // list handle or the index.
        let entry = MirType::Pointer(Box::new(MirType::Struct("Entry".to_string(), Vec::new())));
        let list = MirType::List(Box::new(entry.clone()));
        let ssa = lower(
            Vec::new(),
            MirType::Unit,
            vec![block(
                0,
                vec![
                    MirInstruction::Alloc {
                        dest: 0,
                        ty: entry.clone(),
                        size: 16,
                    },
                    MirInstruction::Alloc {
                        dest: 1,
                        ty: list.clone(),
                        size: 16,
                    },
                    MirInstruction::Call {
                        dest: None,
                        func: MirOperand::Global("x_list_push_ptr".to_string()),
                        args: vec![MirOperand::Local(1), MirOperand::Local(0)],
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![entry, list],
        );
        let facts = report(ssa);
        let pushes: Vec<_> = facts
            .consume_sites
            .iter()
            .filter(|site| site.reason == ConsumeReason::CallArgument)
            .collect();
        assert_eq!(pushes.len(), 1, "only the payload moves: {pushes:?}");
        assert!(
            !pushes[0].requires_dup,
            "an owned allocation moves into the list without a dup"
        );
    }

    #[test]
    fn unknown_extern_return_is_borrowed() {
        let ssa = lower(
            Vec::new(),
            MirType::Unit,
            vec![block(
                0,
                vec![MirInstruction::Call {
                    dest: Some(0),
                    func: MirOperand::Global("mystery_alloc".to_string()),
                    args: Vec::new(),
                }],
                MirTerminator::Return { value: None },
            )],
            vec![MirType::String],
        );
        let facts = report(ssa);
        assert_eq!(facts.value_classes[0], OwnershipClass::Borrowed);
    }

    #[test]
    fn stored_parameter_needs_dup_but_owned_does_not() {
        let pointer = MirType::Pointer(Box::new(MirType::Struct("S".to_string(), Vec::new())));
        let ssa = lower(
            vec![("s", MirType::String)],
            MirType::Unit,
            vec![block(
                0,
                vec![
                    MirInstruction::Alloc {
                        dest: 0,
                        ty: pointer,
                        size: 16,
                    },
                    MirInstruction::SetField {
                        object: MirOperand::Local(0),
                        field: "name".to_string(),
                        value: MirOperand::Param(0),
                    },
                    alloc_string(1),
                    MirInstruction::SetField {
                        object: MirOperand::Local(0),
                        field: "other".to_string(),
                        value: MirOperand::Local(1),
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![
                MirType::Pointer(Box::new(MirType::Struct("S".to_string(), Vec::new()))),
                MirType::String,
            ],
        );
        let facts = report(ssa);
        let stores: Vec<_> = facts
            .consume_sites
            .iter()
            .filter(|site| site.reason == ConsumeReason::FieldStore)
            .collect();
        assert_eq!(stores.len(), 2);
        assert!(
            stores
                .iter()
                .any(|site| site.value == 0 && site.requires_dup),
            "storing a borrowed parameter must require a dup: {stores:?}"
        );
        assert!(
            stores
                .iter()
                .any(|site| site.value != 0 && !site.requires_dup),
            "storing an owned allocation must not require a dup: {stores:?}"
        );
    }

    #[test]
    fn mixed_phi_is_owned_and_dups_borrowed_edge() {
        // if c { alloc } else { param }; return phi
        let entry = block(
            0,
            Vec::new(),
            MirTerminator::CondBranch {
                cond: MirOperand::Param(1),
                then_block: 1,
                else_block: 2,
            },
        );
        let then_block = block(
            1,
            vec![
                alloc_string(1),
                MirInstruction::Assign {
                    dest: 0,
                    value: MirOperand::Local(1),
                },
            ],
            MirTerminator::Branch { target: 3 },
        );
        let else_block = block(
            2,
            vec![MirInstruction::Assign {
                dest: 0,
                value: MirOperand::Param(0),
            }],
            MirTerminator::Branch { target: 3 },
        );
        let join = block(
            3,
            Vec::new(),
            MirTerminator::Return {
                value: Some(MirOperand::Local(0)),
            },
        );
        let function = lower(
            vec![("s", MirType::String), ("c", MirType::Bool)],
            MirType::String,
            vec![entry, then_block, else_block, join],
            vec![MirType::String, MirType::String],
        );
        let phi_value = function
            .values
            .iter()
            .position(|value| matches!(value.kind, crate::ssa::SsaValueKind::Phi))
            .expect("join phi");
        let parameter_value = function.parameters[0];
        let module = SsaModule {
            name: "test".to_string(),
            functions: vec![function],
        };
        let facts = infer_borrows(&module).functions.remove(0);
        assert_eq!(facts.value_classes[phi_value], OwnershipClass::Owned);
        assert!(
            facts.consume_sites.iter().any(|site| {
                site.reason == ConsumeReason::PhiEdge
                    && site.owner == parameter_value
                    && site.requires_dup
            }),
            "borrowed phi incoming needs a dup: {:#?}",
            facts.consume_sites
        );
    }

    #[test]
    fn scalar_values_are_copy_and_ignored() {
        let ssa = lower(
            Vec::new(),
            MirType::Int(64),
            vec![block(
                0,
                vec![MirInstruction::BinaryOp {
                    dest: 0,
                    op: crate::mir::MirBinOp::Add,
                    left: MirOperand::Constant(MirConstant::Int(1)),
                    right: MirOperand::Constant(MirConstant::Int(2)),
                }],
                MirTerminator::Return {
                    value: Some(MirOperand::Local(0)),
                },
            )],
            vec![MirType::Int(64)],
        );
        let facts = report(ssa);
        assert_eq!(facts.return_class, OwnershipClass::Copy);
        assert!(!facts.value_classes.iter().any(|class| class.is_owned()));
        assert!(facts.consume_sites.is_empty());
    }
}
