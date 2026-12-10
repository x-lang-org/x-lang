//! Perceus `dup`/`drop` insertion over SSA.
//!
//! [`crate::borrow::infer_borrows`] reports every consuming position that holds
//! a borrowed value. [`insert_dups`] rewrites the SSA so the consumer instead
//! owns a fresh reference:
//!
//! - an instruction store/`drop`/`reuse` gets a `Dup` immediately before it
//!   and the consumed operand is replaced with the new value;
//! - a `return` gets a `Dup` before the terminator;
//! - a phi incoming edge gets a `Dup` at the end of the predecessor block and
//!   the phi's incoming value is replaced.
//!
//! [`insert_drops`] then releases owned values immediately after their last
//! use in every block where the reference dies. A block is skipped when the
//! value is consumed there (store, return, phi edge, reuse or explicit drop),
//! when the terminator reads it, or when it is live-out; such blocks deepen the
//! reference's lifetime into a successor. Because dropped blocks are mutually
//! exclusive on any execution path, sibling branches each release their copy
//! exactly once. Values that escape every drop site and have no consume site
//! leak rather than being released twice.
//!
//! [`insert_reuse`] pairs a `Drop` with a later same-type `Alloc` in the same
//! block and rewrites it to `Reuse` (no intervening read of the dropped value,
//! statically known type).
//!
//! [`insert_perceus_ops`] runs all steps in order. The rewritten module is
//! expected to pass [`crate::ssa::verify_ssa`] and
//! [`crate::perceus_ssa::verify_rc`]. Running any pass again inserts nothing:
//! the new `Dup` results are owned, so the sites no longer require a
//! duplication; dropped values now have a consumption site; and `Reuse` has no
//! matching `Drop` left to pair.

use std::collections::{BTreeMap, HashMap, HashSet};

use crate::borrow::{infer_borrows, ConsumeReason, ConsumeSite, FunctionBorrows};
use crate::mir::MirType;
use crate::ssa::{
    SsaFunction, SsaInstruction, SsaModule, SsaOperand, SsaTerminator, SsaValue, SsaValueId,
    SsaValueKind,
};

/// Result of [`insert_dups`].
#[derive(Clone, Debug)]
pub struct DupInsertion {
    /// Rewritten module.
    pub module: SsaModule,
    /// Number of `Dup` instructions inserted.
    pub inserted: usize,
}

/// Result of [`insert_drops`].
#[derive(Clone, Debug)]
pub struct DropInsertion {
    /// Rewritten module.
    pub module: SsaModule,
    /// Number of `Drop` instructions inserted.
    pub inserted: usize,
    /// Owned values whose reference is handed to a consume site instead of a
    /// drop (store, return, phi edge, reuse or explicit drop).
    pub consumed: usize,
    /// Owned values left without any drop or consume site because every use
    /// was live-out or otherwise unsafe.
    pub skipped: usize,
}

/// Result of [`insert_reuse`].
#[derive(Clone, Debug)]
pub struct ReuseInsertion {
    /// Rewritten module.
    pub module: SsaModule,
    /// Number of `Drop`/`Alloc` pairs rewritten to `Reuse`.
    pub inserted: usize,
}

/// Result of [`insert_perceus_ops`] (dup insertion, drop insertion, reuse).
#[derive(Clone, Debug)]
pub struct PerceusInsertion {
    /// Rewritten module.
    pub module: SsaModule,
    /// Number of `Dup` instructions inserted.
    pub dups: usize,
    /// Number of `Drop` instructions left after reuse pairing.
    pub drops: usize,
    /// Number of `Reuse` instructions inserted.
    pub reuses: usize,
    /// Owned values whose reference is handed to a consume site.
    pub consumed_values: usize,
    /// Owned values left without a drop by the conservative policy.
    pub skipped_drops: usize,
}

/// Inserts the `Dup` instructions required by borrow inference.
#[must_use]
pub fn insert_dups(module: &SsaModule) -> DupInsertion {
    let report = infer_borrows(module);
    let mut rewritten = module.clone();
    let mut inserted = 0usize;
    for (function, facts) in rewritten.functions.iter_mut().zip(&report.functions) {
        inserted += insert_function(function, facts);
    }
    DupInsertion {
        module: rewritten,
        inserted,
    }
}

fn insert_function(function: &mut SsaFunction, facts: &crate::borrow::FunctionBorrows) -> usize {
    let sites: Vec<ConsumeSite> = facts
        .consume_sites
        .iter()
        .copied()
        .filter(|site| site.requires_dup)
        .collect();
    if sites.is_empty() {
        return 0;
    }

    let mut instructions: BTreeMap<(usize, usize), Vec<ConsumeSite>> = BTreeMap::new();
    let mut returns: BTreeMap<usize, ConsumeSite> = BTreeMap::new();
    let mut phi_edges = Vec::new();
    for site in sites {
        match (site.instruction, site.reason) {
            (Some(instruction), _) => instructions
                .entry((site.block, instruction))
                .or_default()
                .push(site),
            (None, ConsumeReason::Return) => {
                returns.insert(site.block, site);
            }
            (None, ConsumeReason::PhiEdge) => phi_edges.push(site),
            (None, _) => {}
        }
    }

    let mut inserted = 0usize;
    for ((block, instruction), group) in instructions.into_iter().rev() {
        let mut destinations = Vec::with_capacity(group.len());
        for site in &group {
            let dest = insert_dup(function, block, site.value, instruction);
            destinations.push(dest);
            inserted += 1;
        }
        let target = instruction + group.len();
        for (site, dest) in group.iter().zip(destinations) {
            if let Some(instruction) = function.blocks[block].instructions.get_mut(target) {
                replace_instruction_operand(instruction, site, dest);
            }
        }
    }

    for (block, site) in returns {
        let dest = insert_dup_at_end(function, block, site.value);
        inserted += 1;
        let terminator = &mut function.blocks[block].terminator;
        if let SsaTerminator::Return { value } = terminator {
            *value = Some(SsaOperand::Value(dest));
        }
    }

    for site in phi_edges {
        let Some((successor, phi_index)) = find_phi_incoming(function, site.block, site.value)
        else {
            continue;
        };
        let dest = insert_dup_at_end(function, site.block, site.value);
        inserted += 1;
        let phi = &mut function.blocks[successor].phis[phi_index];
        if let Some(incoming) = phi
            .incoming
            .iter_mut()
            .find(|(predecessor, value)| *predecessor == site.block && *value == site.value)
        {
            incoming.1 = dest;
        }
    }

    inserted
}

fn make_dup(function: &mut SsaFunction, block: usize, source: SsaValueId) -> SsaValueId {
    let ty = function
        .values
        .get(source)
        .map_or(crate::mir::MirType::Unknown, |value| value.ty.clone());
    let dest = function.values.len();
    function.values.push(SsaValue {
        ty,
        block,
        kind: SsaValueKind::Instruction,
    });
    dest
}

fn insert_dup(
    function: &mut SsaFunction,
    block: usize,
    source: SsaValueId,
    position: usize,
) -> SsaValueId {
    let dest = make_dup(function, block, source);
    function.blocks[block].instructions.insert(
        position,
        SsaInstruction::Dup {
            dest,
            src: SsaOperand::Value(source),
        },
    );
    dest
}

fn insert_dup_at_end(function: &mut SsaFunction, block: usize, source: SsaValueId) -> SsaValueId {
    let dest = make_dup(function, block, source);
    function.blocks[block]
        .instructions
        .push(SsaInstruction::Dup {
            dest,
            src: SsaOperand::Value(source),
        });
    dest
}

fn replace_instruction_operand(
    instruction: &mut SsaInstruction,
    site: &ConsumeSite,
    dest: SsaValueId,
) {
    let replacement = SsaOperand::Value(dest);
    match (instruction, site.reason) {
        (SsaInstruction::SetField { value, .. }, ConsumeReason::FieldStore) => {
            *value = replacement;
        }
        (SsaInstruction::ArrayStore { value, .. }, ConsumeReason::IndexStore) => {
            *value = replacement;
        }
        (SsaInstruction::Store { value, .. }, ConsumeReason::PointerStore) => {
            *value = replacement;
        }
        (SsaInstruction::InitArray { elems, .. }, ConsumeReason::ArrayInit) => {
            if let Some(index) = site.element_index {
                if let Some(element) = elems.get_mut(index) {
                    *element = replacement;
                }
            }
        }
        (SsaInstruction::Drop { value }, ConsumeReason::Drop) => {
            *value = replacement;
        }
        (SsaInstruction::Reuse { src, .. }, ConsumeReason::Reuse) => {
            *src = replacement;
        }
        (SsaInstruction::Call { args, .. }, ConsumeReason::CallArgument) => {
            if let Some(index) = site.element_index {
                if let Some(argument) = args.get_mut(index) {
                    *argument = replacement;
                }
            }
        }
        _ => {}
    }
}

fn find_phi_incoming(
    function: &SsaFunction,
    predecessor: usize,
    value: SsaValueId,
) -> Option<(usize, usize)> {
    for (block_index, block) in function.blocks.iter().enumerate() {
        for (phi_index, phi) in block.phis.iter().enumerate() {
            if phi
                .incoming
                .iter()
                .any(|(pred, incoming)| *pred == predecessor && *incoming == value)
            {
                return Some((block_index, phi_index));
            }
        }
    }
    None
}

/// Inserts a `Drop` in every use block where an owned reference dies.
///
/// A block is eligible when it is not a consume block for the value (stores,
/// returns, phi edges, reuse and explicit drops already move the reference),
/// the terminator does not read the value, and the value is not live-out.
/// Dropped blocks are therefore mutually exclusive along any execution path,
/// so a reference is released at most once while sibling branches each get
/// their own drop. Blocks where the value escapes (loop-carried uses, a
/// consume in a successor) are left to the consume site; if no consume site
/// exists the value leaks rather than being dropped twice.
#[must_use]
pub fn insert_drops(module: &SsaModule) -> DropInsertion {
    let report = infer_borrows(module);
    let mut rewritten = module.clone();
    let mut inserted = 0usize;
    let mut consumed = 0usize;
    let mut skipped = 0usize;
    for (function, facts) in rewritten.functions.iter_mut().zip(&report.functions) {
        let (function_inserted, function_consumed, function_skipped) =
            drop_function(function, facts);
        inserted += function_inserted;
        consumed += function_consumed;
        skipped += function_skipped;
    }
    DropInsertion {
        module: rewritten,
        inserted,
        consumed,
        skipped,
    }
}

/// Runs [`insert_dups`], [`insert_drops`] and [`insert_reuse`] in order.
///
/// Drops are computed from the module after duplication, so `Dup` results are
/// classified as owned and participate in the liveness analysis. Reuse pairs a
/// drop with a later same-type allocation in the same block.
#[must_use]
pub fn insert_perceus_ops(module: &SsaModule) -> PerceusInsertion {
    let dups = insert_dups(module);
    let drops = insert_drops(&dups.module);
    let reuses = insert_reuse(&drops.module);
    PerceusInsertion {
        module: reuses.module,
        dups: dups.inserted,
        drops: drops.inserted.saturating_sub(reuses.inserted),
        reuses: reuses.inserted,
        consumed_values: drops.consumed,
        skipped_drops: drops.skipped,
    }
}

/// Rewrites `drop x; ...; y = alloc T` to `y = reuse x` when both are in the
/// same block, have the same statically-known type and no instruction between
/// them reads `x`.
///
/// Only owned drops qualify; a `Drop` of a borrowed value must have been
/// duplicated first by [`insert_dups`]. Unknown/partially-unknown types are
/// rejected because their allocation size is not implied by the type. The
/// rewritten module passes [`crate::ssa::verify_ssa`] and
/// [`crate::perceus_ssa::verify_rc`]; running the pass again inserts nothing.
#[must_use]
pub fn insert_reuse(module: &SsaModule) -> ReuseInsertion {
    let report = infer_borrows(module);
    let mut rewritten = module.clone();
    let mut inserted = 0usize;
    for (function, facts) in rewritten.functions.iter_mut().zip(&report.functions) {
        inserted += reuse_function(function, facts);
    }
    ReuseInsertion {
        module: rewritten,
        inserted,
    }
}

fn reuse_function(function: &mut SsaFunction, facts: &FunctionBorrows) -> usize {
    let mut inserted = 0usize;
    for block_index in 0..function.blocks.len() {
        let mut pairs: Vec<(usize, usize, SsaValueId, MirType, usize)> = Vec::new();
        let mut available: Vec<(usize, SsaValueId)> = Vec::new();
        {
            let instructions = &function.blocks[block_index].instructions;
            for (index, instruction) in instructions.iter().enumerate() {
                match instruction {
                    SsaInstruction::Drop {
                        value: SsaOperand::Value(value),
                    } => {
                        let reusable = facts.class_of(*value).is_owned()
                            && function
                                .values
                                .get(*value)
                                .is_some_and(|value| reusable_type(&value.ty));
                        if reusable {
                            available.push((index, *value));
                        }
                    }
                    SsaInstruction::Alloc { ty, size, .. } => {
                        let candidate = available.iter().position(|(_, value)| {
                            function
                                .values
                                .get(*value)
                                .is_some_and(|value| same_allocation_type(&value.ty, ty))
                        });
                        if let Some(position) = candidate {
                            let (drop_index, source) = available.remove(position);
                            pairs.push((drop_index, index, source, ty.clone(), *size));
                        }
                    }
                    _ => {
                        instruction.visit_operands(&mut |operand| {
                            if let Some(used) = operand.value() {
                                available.retain(|(_, value)| *value != used);
                            }
                        });
                    }
                }
            }
        }
        if pairs.is_empty() {
            continue;
        }

        let drop_indices: HashSet<usize> = pairs.iter().map(|(drop, _, _, _, _)| *drop).collect();
        let reuse_sources: HashMap<usize, (SsaValueId, MirType, usize)> = pairs
            .iter()
            .map(|(_, alloc, source, ty, size)| (*alloc, (*source, ty.clone(), *size)))
            .collect();
        let instructions = &function.blocks[block_index].instructions;
        let mut rewritten = Vec::with_capacity(instructions.len());
        for (index, instruction) in instructions.iter().enumerate() {
            if drop_indices.contains(&index) {
                continue;
            }
            if let Some((source, ty, size)) = reuse_sources.get(&index) {
                let Some(dest) = instruction.dest() else {
                    continue;
                };
                rewritten.push(SsaInstruction::Reuse {
                    dest,
                    src: SsaOperand::Value(*source),
                    ty: ty.clone(),
                    size: *size,
                });
                inserted += 1;
            } else {
                rewritten.push(instruction.clone());
            }
        }
        function.blocks[block_index].instructions = rewritten;
    }
    inserted
}

/// `true` when `dropped` holds the object produced by an `Alloc { ty }`.
///
/// Aggregate allocations produce a pointer (`Pointer(Struct T)`) while the
/// `Alloc` records the payload type (`Struct T`); scalar reference-counted
/// values such as `String` are allocated and stored with the same type.
fn same_allocation_type(dropped: &MirType, allocated: &MirType) -> bool {
    if dropped == allocated {
        return true;
    }
    match dropped {
        MirType::Pointer(inner) => inner.as_ref() == allocated,
        _ => false,
    }
}

/// `true` when `ty` carries no `Unknown` component, so both allocations of the
/// type have the same statically-known size.
fn reusable_type(ty: &crate::mir::MirType) -> bool {
    use crate::mir::MirType;
    match ty {
        MirType::Unknown => false,
        MirType::Pointer(inner) | MirType::List(inner) | MirType::Array(inner, _) => {
            reusable_type(inner)
        }
        MirType::Struct(_, fields) => fields.iter().all(reusable_type),
        MirType::Function(parameters, result) => {
            parameters.iter().all(reusable_type) && reusable_type(result)
        }
        MirType::Int(_)
        | MirType::Float(_)
        | MirType::Bool
        | MirType::String
        | MirType::Char
        | MirType::Unit => true,
    }
}

fn drop_function(function: &mut SsaFunction, facts: &FunctionBorrows) -> (usize, usize, usize) {
    if facts.owned_values.is_empty() {
        return (0, 0, 0);
    }

    // A borrowed projection (`house.owner`, `list[i]`, `*slot`) is only valid
    // while the reference-counted base object is alive. Its uses therefore
    // extend the base's lifetime, so drop placement works on liveness roots:
    // aliases resolve to the owning value and projection chains resolve to the
    // value that owns the memory they point into.
    let roots = compute_liveness_roots(function, facts);
    let liveness = OwnerLiveness::new(function, facts, &roots);

    // Block indices do not have to follow control flow: a join can be
    // allocated before the arms that reach it. Sink drops are placed in
    // reverse postorder so a block that dominates its successors is visited
    // first; the placement then kills availability on every path below it
    // instead of releasing the same reference again at each successor.
    let block_order = reverse_postorder(function);
    let cyclic = cyclic_blocks(function, &block_order);

    // Value id -> index of the defining instruction inside its block.
    let mut definition_positions = HashMap::new();
    for (block_index, block) in function.blocks.iter().enumerate() {
        for (index, instruction) in block.instructions.iter().enumerate() {
            if let Some(dest) = instruction.dest() {
                definition_positions.insert(dest, (block_index, index));
            }
        }
    }

    let mut consume_blocks: HashMap<SsaValueId, HashSet<usize>> = HashMap::new();
    let mut consumed_owners: HashSet<SsaValueId> = HashSet::new();
    for site in &facts.consume_sites {
        consume_blocks
            .entry(site.owner)
            .or_default()
            .insert(site.block);
        consumed_owners.insert(site.owner);
    }

    let mut use_blocks: HashMap<SsaValueId, HashSet<usize>> = HashMap::new();
    let mut last_use: HashMap<(usize, SsaValueId), usize> = HashMap::new();
    let mut terminator_uses: HashSet<(usize, SsaValueId)> = HashSet::new();
    for (block_index, block) in function.blocks.iter().enumerate() {
        for (instruction_index, instruction) in block.instructions.iter().enumerate() {
            instruction.visit_operands(&mut |operand| {
                if let Some(value) = operand.value() {
                    let owner = liveness_root(&roots, value);
                    use_blocks.entry(owner).or_default().insert(block_index);
                    last_use.insert((block_index, owner), instruction_index);
                }
            });
        }
        match &block.terminator {
            SsaTerminator::CondBranch { cond, .. } => {
                if let Some(value) = cond.value() {
                    let owner = liveness_root(&roots, value);
                    use_blocks.entry(owner).or_default().insert(block_index);
                    terminator_uses.insert((block_index, owner));
                }
            }
            SsaTerminator::Switch { value, .. } => {
                if let Some(value) = value.value() {
                    let owner = liveness_root(&roots, value);
                    use_blocks.entry(owner).or_default().insert(block_index);
                    terminator_uses.insert((block_index, owner));
                }
            }
            SsaTerminator::Return { value: Some(value) } => {
                if let Some(value) = value.value() {
                    let owner = liveness_root(&roots, value);
                    use_blocks.entry(owner).or_default().insert(block_index);
                    terminator_uses.insert((block_index, owner));
                }
            }
            SsaTerminator::Branch { .. }
            | SsaTerminator::Return { value: None }
            | SsaTerminator::Unreachable => {}
        }
        for phi in &block.phis {
            for (predecessor, value) in &phi.incoming {
                use_blocks
                    .entry(liveness_root(&roots, *value))
                    .or_default()
                    .insert(*predecessor);
            }
        }
    }

    let mut drops_at: BTreeMap<(usize, usize), Vec<SsaValueId>> = BTreeMap::new();
    let mut consumed = 0usize;
    let mut skipped = 0usize;

    for &owner in &facts.owned_values {
        let Some(value) = function.values.get(owner) else {
            skipped += 1;
            continue;
        };
        let mut placed = false;
        // Blocks in which the reference is already released. Availability is
        // killed at these blocks, so the branch-sink pass below cannot release
        // a value a second time further down the same path.
        let mut dead_blocks: HashSet<usize> = HashSet::new();
        if let Some(blocks) = use_blocks.get(&owner) {
            let mut blocks: Vec<usize> = blocks.iter().copied().collect();
            blocks.sort_unstable();
            for block in blocks {
                if consume_blocks
                    .get(&owner)
                    .is_some_and(|blocks| blocks.contains(&block))
                {
                    // The reference moves or ends at the consume site.
                    continue;
                }
                if terminator_uses.contains(&(block, owner)) || liveness.is_live_out(block, owner) {
                    continue;
                }
                if let Some(index) = last_use.get(&(block, owner)).copied() {
                    drops_at.entry((block, index + 1)).or_default().push(owner);
                    dead_blocks.insert(block);
                    placed = true;
                }
            }
        } else {
            match value.kind {
                SsaValueKind::Instruction => {
                    if let Some((block, index)) = definition_positions.get(&owner).copied() {
                        drops_at.entry((block, index + 1)).or_default().push(owner);
                        dead_blocks.insert(block);
                        placed = true;
                    }
                }
                SsaValueKind::Phi => {
                    drops_at.entry((value.block, 0)).or_default().push(owner);
                    dead_blocks.insert(value.block);
                    placed = true;
                }
                SsaValueKind::Parameter(_) => {}
            }
        }
        // A branch may hold the reference without ever touching it: both arms
        // of a diamond own the value, but only one arm may consume it (for
        // example by storing it into another object or passing it through a
        // phi edge). The consuming arm is skipped above; the other arm must
        // still release its copy. Insert a drop at the end of every block that
        // definitely received the reference on all incoming paths, holds no
        // use of it, does not consume it, and does not pass it on (not
        // live-out). `must_available_blocks` performs the all-paths
        // availability analysis, so a join reached from a consuming or
        // already-released edge is never released unconditionally. One block is
        // chosen per iteration and then kills availability, which keeps a chain
        // of empty blocks from being released more than once.
        let definition_block = match value.kind {
            SsaValueKind::Parameter(_) => None,
            _ => Some(value.block),
        };
        // Only values redefined inside a cycle (a loop phi, or an allocation in
        // the body) may be released in a cyclic block: a drop there runs once
        // per iteration. Loop-invariant references are released outside the
        // loop or left to the conservative policy.
        let owner_cyclic = !matches!(value.kind, SsaValueKind::Parameter(_))
            && cyclic.get(value.block).copied().unwrap_or(false);
        let consumed_here: HashSet<usize> = consume_blocks.get(&owner).cloned().unwrap_or_default();
        let mut killed: HashSet<usize> = consumed_here;
        killed.extend(dead_blocks.iter().copied());
        loop {
            let available = must_available_blocks(function, owner, &killed);
            let mut chosen = None;
            for &block in &block_order {
                if !available[block]
                    || Some(block) == definition_block
                    || killed.contains(&block)
                    || (cyclic[block] && !owner_cyclic)
                    || use_blocks
                        .get(&owner)
                        .is_some_and(|blocks| blocks.contains(&block))
                    || liveness.is_live_out(block, owner)
                {
                    continue;
                }
                chosen = Some(block);
                break;
            }
            let Some(block) = chosen else {
                break;
            };
            drops_at
                .entry((block, function.blocks[block].instructions.len()))
                .or_default()
                .push(owner);
            killed.insert(block);
            dead_blocks.insert(block);
            placed = true;
        }

        if !placed {
            if consumed_owners.contains(&owner) {
                consumed += 1;
            } else {
                skipped += 1;
            }
        }
    }

    let mut inserted = 0usize;
    for ((block, position), owners) in drops_at.into_iter().rev() {
        for owner in owners {
            function.blocks[block].instructions.insert(
                position,
                SsaInstruction::Drop {
                    value: SsaOperand::Value(owner),
                },
            );
            inserted += 1;
        }
    }

    (inserted, consumed, skipped)
}

/// Resolves every value to the reference-counted value whose lifetime keeps it
/// valid. `Assign` aliases and borrowed projections (`field`, indexed, `load`,
/// `cast`) all point into an owner's storage, so their uses must extend that
/// owner's lifetime. A borrowed call result may alias one of its arguments
/// (runtime unboxing helpers such as `x_as_ptr`/`x_as_str` do), so it roots at
/// the first reference-counted argument; owned results (user functions and
/// allocators) root at themselves.
fn compute_liveness_roots(function: &SsaFunction, facts: &FunctionBorrows) -> Vec<SsaValueId> {
    let mut roots: Vec<SsaValueId> = (0..function.values.len()).collect();
    let iterations = function.values.len().saturating_add(1);
    for _ in 0..iterations {
        let mut changed = false;
        for block in &function.blocks {
            for instruction in &block.instructions {
                let Some(dest) = instruction.dest() else {
                    continue;
                };
                let base = match instruction {
                    SsaInstruction::Assign {
                        value: SsaOperand::Value(source),
                        ..
                    } => Some(*source),
                    SsaInstruction::FieldAccess {
                        object: SsaOperand::Value(object),
                        ..
                    } => Some(*object),
                    SsaInstruction::ArrayAccess {
                        array: SsaOperand::Value(array),
                        ..
                    } => Some(*array),
                    SsaInstruction::Load {
                        ptr: SsaOperand::Value(ptr),
                        ..
                    } => Some(*ptr),
                    SsaInstruction::Cast {
                        value: SsaOperand::Value(value),
                        ..
                    } => Some(*value),
                    SsaInstruction::Call { args, .. } if facts.class_of(dest).is_borrowed() => {
                        args.iter().find_map(|argument| match argument {
                            SsaOperand::Value(value)
                                if function.values.get(*value).is_some_and(|metadata| {
                                    crate::perceus_ssa::is_rc_type(&metadata.ty)
                                }) =>
                            {
                                Some(*value)
                            }
                            _ => None,
                        })
                    }
                    _ => None,
                };
                let Some(base) = base else {
                    continue;
                };
                let target = roots.get(base).copied().unwrap_or(base);
                if target != dest && roots.get(dest).copied() != Some(target) {
                    roots[dest] = target;
                    changed = true;
                }
            }
        }
        if !changed {
            break;
        }
    }
    roots
}

fn liveness_root(roots: &[SsaValueId], value: SsaValueId) -> SsaValueId {
    roots.get(value).copied().unwrap_or(value)
}

/// All-paths availability of one owned reference.
///
/// `available[block]` is true when every path from the function entry to the
/// block (a) has executed the value's definition and (b) has not consumed the
/// reference on the way. This is a must-analysis (intersection over
/// predecessors), so a join reached from a consuming edge is not considered
/// available even if another edge still holds a copy. Parameters count as
/// defined at entry.
///
/// The equations are initialised to the greatest fixpoint ("available
/// everywhere"), which keeps loop-carried availability intact: a reference
/// defined before a loop and never consumed stays available at the header and
/// latch instead of collapsing to false.
/// Reverse postorder of the control-flow graph, starting at the entry block.
///
/// Blocks unreachable from the entry are visited afterwards, in index order,
/// so every block appears exactly once. The traversal is iterative: real
/// functions can have long chains of blocks and recursion would risk the
/// compiler's stack.
fn reverse_postorder(function: &SsaFunction) -> Vec<usize> {
    let block_count = function.blocks.len();
    let mut seen = vec![false; block_count];
    let mut postorder = Vec::with_capacity(block_count);
    let mut stack: Vec<(usize, usize)> = Vec::new();
    for root in 0..block_count {
        if seen[root] {
            continue;
        }
        seen[root] = true;
        stack.push((root, 0));
        while let Some((block, next)) = stack.pop() {
            let successors = function.blocks[block].terminator.successors();
            if let Some(successor) = successors.get(next) {
                stack.push((block, next + 1));
                let successor = *successor;
                if successor < block_count && !seen[successor] {
                    seen[successor] = true;
                    stack.push((successor, 0));
                }
            } else {
                postorder.push(block);
            }
        }
    }
    postorder.reverse();
    postorder
}

/// Marks the blocks that belong to at least one control-flow cycle.
///
/// Kosaraju's algorithm: `order` is the reverse postorder from
/// [`reverse_postorder`], which is the decreasing-finish-time order needed for
/// the second pass over the transposed graph. Single-block components count
/// only when the block jumps to itself.
fn cyclic_blocks(function: &SsaFunction, order: &[usize]) -> Vec<bool> {
    let block_count = function.blocks.len();
    let mut transpose: Vec<Vec<usize>> = vec![Vec::new(); block_count];
    for (index, block) in function.blocks.iter().enumerate() {
        for successor in block.terminator.successors() {
            if successor < block_count {
                transpose[successor].push(index);
            }
        }
    }
    let mut component = vec![usize::MAX; block_count];
    let mut cyclic = vec![false; block_count];
    let mut next_component = 0usize;
    for &root in order {
        if component[root] != usize::MAX {
            continue;
        }
        let mut members = Vec::new();
        let mut stack = vec![root];
        component[root] = next_component;
        while let Some(block) = stack.pop() {
            members.push(block);
            for &predecessor in &transpose[block] {
                if component[predecessor] == usize::MAX {
                    component[predecessor] = next_component;
                    stack.push(predecessor);
                }
            }
        }
        let self_loop = members.len() == 1
            && function.blocks[members[0]]
                .terminator
                .successors()
                .contains(&members[0]);
        if members.len() > 1 || self_loop {
            for &block in &members {
                cyclic[block] = true;
            }
        }
        next_component += 1;
    }
    cyclic
}

fn must_available_blocks(
    function: &SsaFunction,
    owner: SsaValueId,
    consumed: &HashSet<usize>,
) -> Vec<bool> {
    let block_count = function.blocks.len();
    if block_count == 0 {
        return Vec::new();
    }
    let mut predecessors: Vec<Vec<usize>> = vec![Vec::new(); block_count];
    for (index, block) in function.blocks.iter().enumerate() {
        for successor in block.terminator.successors() {
            if let Some(list) = predecessors.get_mut(successor) {
                list.push(index);
            }
        }
    }

    let definition_block = function
        .values
        .get(owner)
        .and_then(|value| match value.kind {
            SsaValueKind::Parameter(_) => Some(0usize),
            _ => {
                if value.block < block_count {
                    Some(value.block)
                } else {
                    None
                }
            }
        });

    let mut available_in = vec![true; block_count];
    let mut available_out = vec![true; block_count];
    for index in 0..block_count {
        if index == 0 || predecessors[index].is_empty() {
            available_in[index] = false;
        }
    }
    loop {
        let mut changed = false;
        for index in 0..block_count {
            let input = index != 0
                && !predecessors[index].is_empty()
                && predecessors[index]
                    .iter()
                    .all(|predecessor| available_out[*predecessor]);
            let output = !consumed.contains(&index) && (input || definition_block == Some(index));
            if available_in[index] != input || available_out[index] != output {
                available_in[index] = input;
                available_out[index] = output;
                changed = true;
            }
        }
        if !changed {
            break;
        }
    }
    available_in
}

/// Owner-aware liveness. `Assign` aliases are resolved to their canonical
/// owner, so an alias dying is the same as the owner dying. Phi incoming
/// values are uses on the predecessor edge, which makes them live-out of the
/// predecessor (that is what prevents dropping a value that escapes through a
/// phi).
struct OwnerLiveness {
    live_out: Vec<HashSet<SsaValueId>>,
}

impl OwnerLiveness {
    fn new(function: &SsaFunction, facts: &FunctionBorrows, roots: &[SsaValueId]) -> Self {
        let block_count = function.blocks.len();
        let mut uses = vec![HashSet::new(); block_count];
        let mut defs = vec![HashSet::new(); block_count];
        let mut edge_uses = vec![HashSet::new(); block_count];

        for (block_index, block) in function.blocks.iter().enumerate() {
            // Only upward-exposed uses count as live-in: a value defined
            // earlier in the same block does not flow in from the
            // predecessors. Counting every operand use makes a loop-body
            // allocation look live-in at the header through the back edge,
            // which in turn marks it live-out of its defining block and
            // suppresses the drop (one leaked object per iteration).
            let mut defined_here: HashSet<SsaValueId> = HashSet::new();
            for instruction in &block.instructions {
                instruction.visit_operands(&mut |operand| {
                    if let Some(value) = operand.value() {
                        let owner = liveness_root(roots, value);
                        if !defined_here.contains(&owner) {
                            uses[block_index].insert(owner);
                        }
                    }
                });
                if let Some(dest) = instruction.dest() {
                    if facts.alias_of.get(dest).copied().flatten().is_none() {
                        defs[block_index].insert(dest);
                    }
                    // Projections and borrowed call results root at another
                    // value; they define storage, not the owner.
                    if liveness_root(roots, dest) == dest {
                        defined_here.insert(dest);
                    }
                }
            }
            match &block.terminator {
                SsaTerminator::CondBranch { cond, .. } => {
                    if let Some(value) = cond.value() {
                        uses[block_index].insert(liveness_root(roots, value));
                    }
                }
                SsaTerminator::Switch { value, .. } => {
                    if let Some(value) = value.value() {
                        uses[block_index].insert(liveness_root(roots, value));
                    }
                }
                SsaTerminator::Return { value: Some(value) } => {
                    if let Some(value) = value.value() {
                        uses[block_index].insert(liveness_root(roots, value));
                    }
                }
                SsaTerminator::Branch { .. }
                | SsaTerminator::Return { value: None }
                | SsaTerminator::Unreachable => {}
            }
            for phi in &block.phis {
                if facts.alias_of.get(phi.dest).copied().flatten().is_none() {
                    defs[block_index].insert(phi.dest);
                }
                for (predecessor, value) in &phi.incoming {
                    if let Some(edge_use) = edge_uses.get_mut(*predecessor) {
                        edge_use.insert(liveness_root(roots, *value));
                    }
                }
            }
        }

        let mut live_in = vec![HashSet::new(); block_count];
        let mut live_out = vec![HashSet::new(); block_count];
        loop {
            let mut changed = false;
            for block_index in (0..block_count).rev() {
                let mut out = edge_uses[block_index].clone();
                for successor in function.blocks[block_index].terminator.successors() {
                    if let Some(successor_live_in) = live_in.get(successor) {
                        out.extend(successor_live_in.iter().copied());
                    }
                }
                let mut input = uses[block_index].clone();
                for value in &out {
                    if !defs[block_index].contains(value) {
                        input.insert(*value);
                    }
                }
                if out != live_out[block_index] || input != live_in[block_index] {
                    live_out[block_index] = out;
                    live_in[block_index] = input;
                    changed = true;
                }
            }
            if !changed {
                break;
            }
        }

        Self { live_out }
    }

    fn is_live_out(&self, block: usize, owner: SsaValueId) -> bool {
        self.live_out
            .get(block)
            .is_some_and(|live| live.contains(&owner))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::mir::{
        MirBasicBlock, MirConstant, MirInstruction, MirOperand, MirParameter, MirTerminator,
    };
    use crate::perceus_ssa::verify_rc;
    use crate::ssa::verify_ssa;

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
        parameters: Vec<(&str, crate::mir::MirType)>,
        return_type: crate::mir::MirType,
        blocks: Vec<MirBasicBlock>,
        locals: Vec<crate::mir::MirType>,
    ) -> SsaModule {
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
        let function = builder.build().functions.remove(0);
        let ssa = crate::ssa::lower_function_to_ssa(&function).expect("MIR to SSA");
        SsaModule {
            name: "test".to_string(),
            functions: vec![ssa],
        }
    }

    fn dup_count(module: &SsaModule) -> usize {
        module
            .functions
            .iter()
            .flat_map(|function| &function.blocks)
            .flat_map(|block| &block.instructions)
            .filter(|instruction| matches!(instruction, SsaInstruction::Dup { .. }))
            .count()
    }

    fn drop_count(module: &SsaModule) -> usize {
        module
            .functions
            .iter()
            .flat_map(|function| &function.blocks)
            .flat_map(|block| &block.instructions)
            .filter(|instruction| matches!(instruction, SsaInstruction::Drop { .. }))
            .count()
    }

    #[test]
    fn stored_parameter_gets_a_dup() {
        let pointer = crate::mir::MirType::Pointer(Box::new(crate::mir::MirType::Struct(
            "S".to_string(),
            Vec::new(),
        )));
        let module = lower(
            vec![("s", crate::mir::MirType::String)],
            crate::mir::MirType::Unit,
            vec![block(
                0,
                vec![
                    MirInstruction::Alloc {
                        dest: 0,
                        ty: pointer.clone(),
                        size: 16,
                    },
                    MirInstruction::SetField {
                        object: MirOperand::Local(0),
                        field: "name".to_string(),
                        value: MirOperand::Param(0),
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![pointer],
        );
        let insertion = insert_dups(&module);
        assert_eq!(insertion.inserted, 1);
        assert_eq!(dup_count(&insertion.module), 1);
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
        // The rewritten module needs no further duplication.
        let again = insert_dups(&insertion.module);
        assert_eq!(again.inserted, 0, "second pass must be a no-op");
    }

    #[test]
    fn returned_parameter_gets_a_dup() {
        let module = lower(
            vec![("s", crate::mir::MirType::String)],
            crate::mir::MirType::String,
            vec![block(
                0,
                Vec::new(),
                MirTerminator::Return {
                    value: Some(MirOperand::Param(0)),
                },
            )],
            Vec::new(),
        );
        let insertion = insert_dups(&module);
        assert_eq!(insertion.inserted, 1);
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        let function = &insertion.module.functions[0];
        assert!(matches!(
            function.blocks[0].terminator,
            SsaTerminator::Return {
                value: Some(SsaOperand::Value(_))
            }
        ));
        assert_eq!(insert_dups(&insertion.module).inserted, 0);
    }

    #[test]
    fn owned_store_needs_no_dup() {
        let pointer = crate::mir::MirType::Pointer(Box::new(crate::mir::MirType::Struct(
            "S".to_string(),
            Vec::new(),
        )));
        let module = lower(
            Vec::new(),
            crate::mir::MirType::Unit,
            vec![block(
                0,
                vec![
                    MirInstruction::Alloc {
                        dest: 0,
                        ty: pointer.clone(),
                        size: 16,
                    },
                    MirInstruction::Call {
                        dest: Some(1),
                        func: MirOperand::Global("x_from_str".to_string()),
                        args: vec![MirOperand::Constant(MirConstant::String("x".to_string()))],
                    },
                    MirInstruction::SetField {
                        object: MirOperand::Local(0),
                        field: "name".to_string(),
                        value: MirOperand::Local(1),
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![pointer, crate::mir::MirType::String],
        );
        let insertion = insert_dups(&module);
        assert_eq!(insertion.inserted, 0);
        verify_ssa(&insertion.module).expect("SSA verifies");
    }

    #[test]
    fn mixed_phi_dups_the_borrowed_edge() {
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
                MirInstruction::Alloc {
                    dest: 1,
                    ty: crate::mir::MirType::String,
                    size: 16,
                },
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
        let module = lower(
            vec![
                ("s", crate::mir::MirType::String),
                ("c", crate::mir::MirType::Bool),
            ],
            crate::mir::MirType::String,
            vec![entry, then_block, else_block, join],
            vec![crate::mir::MirType::String, crate::mir::MirType::String],
        );
        let insertion = insert_dups(&module);
        assert_eq!(insertion.inserted, 1, "only the borrowed edge needs a dup");
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
        assert_eq!(insert_dups(&insertion.module).inserted, 0);
    }

    #[test]
    fn no_borrow_consumption_is_unchanged() {
        let module = lower(
            Vec::new(),
            crate::mir::MirType::Unit,
            vec![block(0, Vec::new(), MirTerminator::Return { value: None })],
            Vec::new(),
        );
        let insertion = insert_dups(&module);
        assert_eq!(insertion.inserted, 0);
        assert_eq!(dup_count(&insertion.module), 0);
    }

    #[test]
    fn unused_allocation_is_dropped_after_definition() {
        let module = lower(
            Vec::new(),
            crate::mir::MirType::Unit,
            vec![block(
                0,
                vec![MirInstruction::Alloc {
                    dest: 0,
                    ty: crate::mir::MirType::String,
                    size: 16,
                }],
                MirTerminator::Return { value: None },
            )],
            vec![crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(insertion.inserted, 1);
        assert_eq!(insertion.consumed, 0);
        assert_eq!(insertion.skipped, 0);
        assert_eq!(drop_count(&insertion.module), 1);
        assert!(matches!(
            insertion.module.functions[0].blocks[0].instructions.get(1),
            Some(SsaInstruction::Drop { .. })
        ));
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
        assert_eq!(insert_drops(&insertion.module).inserted, 0);
    }

    #[test]
    fn allocation_used_in_one_block_is_dropped_after_last_use() {
        let module = lower(
            Vec::new(),
            crate::mir::MirType::Unit,
            vec![block(
                0,
                vec![
                    MirInstruction::Alloc {
                        dest: 0,
                        ty: crate::mir::MirType::String,
                        size: 16,
                    },
                    MirInstruction::Call {
                        dest: None,
                        func: MirOperand::Global("x_print".to_string()),
                        args: vec![MirOperand::Local(0)],
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(insertion.inserted, 1);
        assert_eq!(insertion.consumed, 0);
        assert_eq!(insertion.skipped, 0);
        let instructions = &insertion.module.functions[0].blocks[0].instructions;
        assert!(matches!(
            instructions.last(),
            Some(SsaInstruction::Drop { .. })
        ));
        assert_eq!(
            instructions.len(),
            3,
            "drop is placed right after the last use"
        );
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn returned_allocation_is_not_dropped() {
        let module = lower(
            Vec::new(),
            crate::mir::MirType::String,
            vec![block(
                0,
                vec![MirInstruction::Alloc {
                    dest: 0,
                    ty: crate::mir::MirType::String,
                    size: 16,
                }],
                MirTerminator::Return {
                    value: Some(MirOperand::Local(0)),
                },
            )],
            vec![crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(insertion.inserted, 0);
        assert_eq!(insertion.consumed, 1);
        assert_eq!(insertion.skipped, 0);
        assert_eq!(drop_count(&insertion.module), 0);
        verify_rc(&insertion.module).expect("RC verifies");
    }

    #[test]
    fn struct_is_dropped_but_stored_value_is_not() {
        let pointer = crate::mir::MirType::Pointer(Box::new(crate::mir::MirType::Struct(
            "S".to_string(),
            Vec::new(),
        )));
        let module = lower(
            Vec::new(),
            crate::mir::MirType::Unit,
            vec![block(
                0,
                vec![
                    MirInstruction::Alloc {
                        dest: 0,
                        ty: pointer.clone(),
                        size: 16,
                    },
                    MirInstruction::Alloc {
                        dest: 1,
                        ty: crate::mir::MirType::String,
                        size: 16,
                    },
                    MirInstruction::SetField {
                        object: MirOperand::Local(0),
                        field: "name".to_string(),
                        value: MirOperand::Local(1),
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![pointer, crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(insertion.inserted, 1, "only the struct keeps ownership");
        assert_eq!(insertion.consumed, 1, "the stored string was consumed");
        assert_eq!(insertion.skipped, 0);
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn value_used_only_in_a_branch_is_dropped_there() {
        let entry = block(
            0,
            Vec::new(),
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 1,
                else_block: 2,
            },
        );
        let then_block = block(
            1,
            vec![
                MirInstruction::Alloc {
                    dest: 0,
                    ty: crate::mir::MirType::String,
                    size: 16,
                },
                MirInstruction::Call {
                    dest: None,
                    func: MirOperand::Global("x_print".to_string()),
                    args: vec![MirOperand::Local(0)],
                },
            ],
            MirTerminator::Branch { target: 3 },
        );
        let else_block = block(2, Vec::new(), MirTerminator::Branch { target: 3 });
        let join = block(3, Vec::new(), MirTerminator::Return { value: None });
        let module = lower(
            vec![("c", crate::mir::MirType::Bool)],
            crate::mir::MirType::Unit,
            vec![entry, then_block, else_block, join],
            vec![crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(insertion.inserted, 1);
        let then_instructions = &insertion.module.functions[0].blocks[1].instructions;
        assert!(matches!(
            then_instructions.last(),
            Some(SsaInstruction::Drop { .. })
        ));
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn value_used_in_several_blocks_is_dropped_where_it_dies() {
        let entry = block(0, Vec::new(), MirTerminator::Branch { target: 1 });
        let first = block(
            1,
            vec![
                MirInstruction::Alloc {
                    dest: 0,
                    ty: crate::mir::MirType::String,
                    size: 16,
                },
                MirInstruction::Call {
                    dest: None,
                    func: MirOperand::Global("x_print".to_string()),
                    args: vec![MirOperand::Local(0)],
                },
            ],
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 2,
                else_block: 3,
            },
        );
        let second = block(
            2,
            vec![MirInstruction::Call {
                dest: None,
                func: MirOperand::Global("x_print".to_string()),
                args: vec![MirOperand::Local(0)],
            }],
            MirTerminator::Branch { target: 4 },
        );
        let third = block(3, Vec::new(), MirTerminator::Branch { target: 4 });
        let join = block(4, Vec::new(), MirTerminator::Return { value: None });
        let module = lower(
            vec![("c", crate::mir::MirType::Bool)],
            crate::mir::MirType::Unit,
            vec![entry, first, second, third, join],
            vec![crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(
            insertion.inserted, 2,
            "each branch releases the value where its path leaves the diamond"
        );
        assert_eq!(insertion.skipped, 0);
        for block in [2usize, 3] {
            assert!(matches!(
                insertion.module.functions[0].blocks[block]
                    .instructions
                    .last(),
                Some(SsaInstruction::Drop { .. })
            ));
        }
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn sibling_branches_each_drop_the_shared_value() {
        let entry = block(
            0,
            vec![MirInstruction::Alloc {
                dest: 0,
                ty: crate::mir::MirType::String,
                size: 16,
            }],
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 1,
                else_block: 2,
            },
        );
        let then_block = block(
            1,
            vec![MirInstruction::Call {
                dest: None,
                func: MirOperand::Global("x_print".to_string()),
                args: vec![MirOperand::Local(0)],
            }],
            MirTerminator::Branch { target: 3 },
        );
        let else_block = block(
            2,
            vec![MirInstruction::Call {
                dest: None,
                func: MirOperand::Global("x_print".to_string()),
                args: vec![MirOperand::Local(0)],
            }],
            MirTerminator::Branch { target: 3 },
        );
        let join = block(3, Vec::new(), MirTerminator::Return { value: None });
        let module = lower(
            vec![("c", crate::mir::MirType::Bool)],
            crate::mir::MirType::Unit,
            vec![entry, then_block, else_block, join],
            vec![crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(
            insertion.inserted, 2,
            "each branch releases its copy of the reference"
        );
        assert_eq!(insertion.skipped, 0);
        for block in [1usize, 2] {
            assert!(matches!(
                insertion.module.functions[0].blocks[block]
                    .instructions
                    .last(),
                Some(SsaInstruction::Drop { .. })
            ));
        }
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn partially_consumed_value_is_dropped_on_the_other_branch() {
        let pointer = crate::mir::MirType::Pointer(Box::new(crate::mir::MirType::Struct(
            "S".to_string(),
            Vec::new(),
        )));
        let entry = block(
            0,
            vec![MirInstruction::Alloc {
                dest: 0,
                ty: crate::mir::MirType::String,
                size: 16,
            }],
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 1,
                else_block: 2,
            },
        );
        let then_block = block(
            1,
            vec![
                MirInstruction::Alloc {
                    dest: 1,
                    ty: pointer.clone(),
                    size: 16,
                },
                MirInstruction::SetField {
                    object: MirOperand::Local(1),
                    field: "name".to_string(),
                    value: MirOperand::Local(0),
                },
            ],
            MirTerminator::Branch { target: 3 },
        );
        let else_block = block(
            2,
            vec![MirInstruction::Call {
                dest: None,
                func: MirOperand::Global("x_print".to_string()),
                args: vec![MirOperand::Local(0)],
            }],
            MirTerminator::Branch { target: 3 },
        );
        let join = block(3, Vec::new(), MirTerminator::Return { value: None });
        let module = lower(
            vec![("c", crate::mir::MirType::Bool)],
            crate::mir::MirType::Unit,
            vec![entry, then_block, else_block, join],
            vec![crate::mir::MirType::String, pointer],
        );
        let insertion = insert_drops(&module);
        assert_eq!(
            insertion.inserted, 2,
            "the struct is dropped and the string is dropped on the print branch"
        );
        // The string is stored into the struct on the other branch, so no drop
        // is placed there; it is nevertheless handled rather than leaked.
        assert_eq!(insertion.consumed, 0);
        assert_eq!(insertion.skipped, 0);
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn empty_branch_still_drops_a_value_consumed_on_the_other_branch() {
        let pointer = crate::mir::MirType::Pointer(Box::new(crate::mir::MirType::Struct(
            "S".to_string(),
            Vec::new(),
        )));
        let entry = block(
            0,
            vec![MirInstruction::Alloc {
                dest: 0,
                ty: crate::mir::MirType::String,
                size: 16,
            }],
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 1,
                else_block: 2,
            },
        );
        let then_block = block(
            1,
            vec![
                MirInstruction::Alloc {
                    dest: 1,
                    ty: pointer.clone(),
                    size: 16,
                },
                MirInstruction::SetField {
                    object: MirOperand::Local(1),
                    field: "name".to_string(),
                    value: MirOperand::Local(0),
                },
            ],
            MirTerminator::Branch { target: 3 },
        );
        // The other arm never touches the string. It still owns a reference to
        // it and must release it when it leaves the diamond.
        let else_block = block(2, Vec::new(), MirTerminator::Branch { target: 3 });
        let join = block(3, Vec::new(), MirTerminator::Return { value: None });
        let module = lower(
            vec![("c", crate::mir::MirType::Bool)],
            crate::mir::MirType::Unit,
            vec![entry, then_block, else_block, join],
            vec![crate::mir::MirType::String, pointer],
        );
        let insertion = insert_drops(&module);
        assert_eq!(
            insertion.inserted, 2,
            "the struct is dropped on the then arm and the string on the empty arm"
        );
        assert_eq!(insertion.consumed, 0);
        assert_eq!(insertion.skipped, 0);
        assert!(matches!(
            insertion.module.functions[0].blocks[2].instructions.last(),
            Some(SsaInstruction::Drop { .. })
        ));
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn switch_arms_drop_a_value_instead_of_its_join() {
        // Switch lowering emits the join block before the arm bodies, so block
        // indices do not follow control flow. The value is only read while the
        // tag is extracted; every arm owns a reference and must release it, but
        // the join must not release it a second time on the same path.
        let entry = block(
            0,
            vec![
                MirInstruction::Alloc {
                    dest: 0,
                    ty: crate::mir::MirType::String,
                    size: 16,
                },
                MirInstruction::Assign {
                    dest: 1,
                    value: MirOperand::Local(0),
                },
                MirInstruction::FieldAccess {
                    dest: 2,
                    object: MirOperand::Local(1),
                    field: "tag".to_string(),
                },
            ],
            MirTerminator::Switch {
                value: MirOperand::Local(2),
                cases: vec![(MirConstant::Int(0), 3), (MirConstant::Int(1), 4)],
                default: 2,
            },
        );
        let join = block(1, Vec::new(), MirTerminator::Return { value: None });
        let default = block(2, Vec::new(), MirTerminator::Unreachable);
        let first = block(
            3,
            vec![MirInstruction::Call {
                dest: None,
                func: MirOperand::Global("x_print".to_string()),
                args: vec![MirOperand::Constant(MirConstant::String("on".to_string()))],
            }],
            MirTerminator::Branch { target: 1 },
        );
        let second = block(
            4,
            vec![MirInstruction::Call {
                dest: None,
                func: MirOperand::Global("x_print".to_string()),
                args: vec![MirOperand::Constant(MirConstant::String("off".to_string()))],
            }],
            MirTerminator::Branch { target: 1 },
        );
        let module = lower(
            Vec::new(),
            crate::mir::MirType::Unit,
            vec![entry, join, default, first, second],
            vec![
                crate::mir::MirType::String,
                crate::mir::MirType::String,
                crate::mir::MirType::Int(64),
            ],
        );
        let insertion = insert_drops(&module);
        assert_eq!(
            insertion.inserted, 3,
            "the default and both arms release their reference"
        );
        assert_eq!(insertion.skipped, 0);
        assert!(
            !insertion.module.functions[0].blocks[1]
                .instructions
                .iter()
                .any(|instruction| matches!(instruction, SsaInstruction::Drop { .. })),
            "the join must not release a reference already released by an arm"
        );
        for block in [2usize, 3, 4] {
            assert!(matches!(
                insertion.module.functions[0].blocks[block]
                    .instructions
                    .last(),
                Some(SsaInstruction::Drop { .. })
            ));
        }
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn loop_invariant_value_is_released_at_the_exit_not_in_the_loop() {
        // The value dies while a switch reads its tag, and one arm enters a loop
        // that never touches it. Dropping it in the loop header would release it
        // once per iteration; the drop belongs after the loop.
        let entry = block(
            0,
            vec![
                MirInstruction::Alloc {
                    dest: 0,
                    ty: crate::mir::MirType::String,
                    size: 16,
                },
                MirInstruction::Assign {
                    dest: 1,
                    value: MirOperand::Local(0),
                },
                MirInstruction::FieldAccess {
                    dest: 2,
                    object: MirOperand::Local(1),
                    field: "tag".to_string(),
                },
            ],
            MirTerminator::Switch {
                value: MirOperand::Local(2),
                cases: vec![(MirConstant::Int(0), 1)],
                default: 2,
            },
        );
        let header = block(
            1,
            Vec::new(),
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 3,
                else_block: 4,
            },
        );
        let default = block(2, Vec::new(), MirTerminator::Unreachable);
        let body = block(
            3,
            vec![MirInstruction::Call {
                dest: None,
                func: MirOperand::Global("x_print".to_string()),
                args: vec![MirOperand::Constant(MirConstant::String("x".to_string()))],
            }],
            MirTerminator::Branch { target: 1 },
        );
        let exit = block(4, Vec::new(), MirTerminator::Return { value: None });
        let module = lower(
            vec![("c", crate::mir::MirType::Bool)],
            crate::mir::MirType::Unit,
            vec![entry, header, default, body, exit],
            vec![
                crate::mir::MirType::String,
                crate::mir::MirType::String,
                crate::mir::MirType::Int(64),
            ],
        );
        let insertion = insert_drops(&module);
        assert_eq!(
            insertion.inserted, 2,
            "the default and the loop exit each release the reference"
        );
        assert_eq!(insertion.skipped, 0);
        for block in [1usize, 3] {
            assert!(
                !insertion.module.functions[0].blocks[block]
                    .instructions
                    .iter()
                    .any(|instruction| matches!(instruction, SsaInstruction::Drop { .. })),
                "a loop body must not release a loop-invariant reference"
            );
        }
        assert!(matches!(
            insertion.module.functions[0].blocks[4].instructions.last(),
            Some(SsaInstruction::Drop { .. })
        ));
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn loop_carried_value_is_dropped_at_the_exit() {
        let entry = block(
            0,
            vec![MirInstruction::Alloc {
                dest: 0,
                ty: crate::mir::MirType::String,
                size: 16,
            }],
            MirTerminator::Branch { target: 1 },
        );
        let header = block(
            1,
            Vec::new(),
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 2,
                else_block: 3,
            },
        );
        let body = block(
            2,
            vec![MirInstruction::Call {
                dest: None,
                func: MirOperand::Global("x_print".to_string()),
                args: vec![MirOperand::Local(0)],
            }],
            MirTerminator::Branch { target: 1 },
        );
        let exit = block(3, Vec::new(), MirTerminator::Return { value: None });
        let module = lower(
            vec![("c", crate::mir::MirType::Bool)],
            crate::mir::MirType::Unit,
            vec![entry, header, body, exit],
            vec![crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(
            insertion.inserted, 1,
            "the reference stays live around the loop and dies at the exit"
        );
        assert_eq!(insertion.skipped, 0);
        assert!(matches!(
            insertion.module.functions[0].blocks[3].instructions.last(),
            Some(SsaInstruction::Drop { .. })
        ));
        verify_rc(&insertion.module).expect("RC verifies");
    }

    #[test]
    fn loop_body_allocation_is_released_each_iteration() {
        // `let b = make(); use(b)` in a loop body: the value is defined and
        // used in the same block, so it does not flow around the back edge and
        // must be released after its last use in the body. Treating every
        // operand use as live-in made the header look like a user through the
        // back edge, marked the value live-out of the body, and skipped the
        // drop — leaking one object per iteration.
        let entry = block(0, Vec::new(), MirTerminator::Branch { target: 1 });
        let header = block(
            1,
            Vec::new(),
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 2,
                else_block: 3,
            },
        );
        let body = block(
            2,
            vec![
                MirInstruction::Call {
                    dest: Some(0),
                    func: MirOperand::Global("x_from_str".to_string()),
                    args: vec![MirOperand::Constant(MirConstant::String("b".to_string()))],
                },
                MirInstruction::Call {
                    dest: None,
                    func: MirOperand::Global("x_print".to_string()),
                    args: vec![MirOperand::Local(0)],
                },
            ],
            MirTerminator::Branch { target: 1 },
        );
        let exit = block(3, Vec::new(), MirTerminator::Return { value: None });
        let module = lower(
            vec![("c", crate::mir::MirType::Bool)],
            crate::mir::MirType::Unit,
            vec![entry, header, body, exit],
            vec![crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(
            insertion.inserted, 1,
            "the loop body must release its own allocation"
        );
        assert_eq!(insertion.skipped, 0);
        assert!(matches!(
            insertion.module.functions[0].blocks[2].instructions.last(),
            Some(SsaInstruction::Drop { .. })
        ));
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn loop_phi_redefinition_resets_the_dropped_state() {
        let entry = block(
            0,
            vec![MirInstruction::Call {
                dest: Some(0),
                func: MirOperand::Global("x_from_str".to_string()),
                args: vec![MirOperand::Constant(MirConstant::String("a".to_string()))],
            }],
            MirTerminator::Branch { target: 1 },
        );
        let header = block(
            1,
            Vec::new(),
            MirTerminator::CondBranch {
                cond: MirOperand::Param(0),
                then_block: 2,
                else_block: 3,
            },
        );
        let body = block(
            2,
            vec![
                MirInstruction::Call {
                    dest: None,
                    func: MirOperand::Global("x_print".to_string()),
                    args: vec![MirOperand::Local(0)],
                },
                MirInstruction::Call {
                    dest: Some(1),
                    func: MirOperand::Global("x_from_str".to_string()),
                    args: vec![MirOperand::Constant(MirConstant::String("b".to_string()))],
                },
                MirInstruction::Assign {
                    dest: 0,
                    value: MirOperand::Local(1),
                },
            ],
            MirTerminator::Branch { target: 1 },
        );
        let exit = block(
            3,
            Vec::new(),
            MirTerminator::Return {
                value: Some(MirOperand::Local(0)),
            },
        );
        let module = lower(
            vec![("c", crate::mir::MirType::Bool)],
            crate::mir::MirType::String,
            vec![entry, header, body, exit],
            vec![crate::mir::MirType::String, crate::mir::MirType::String],
        );
        let insertion = insert_drops(&module);
        assert_eq!(
            insertion.inserted, 1,
            "the loop phi is released before the back edge"
        );
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
    }

    #[test]
    fn combined_pass_dups_the_parameter_and_drops_the_struct() {
        let pointer = crate::mir::MirType::Pointer(Box::new(crate::mir::MirType::Struct(
            "S".to_string(),
            Vec::new(),
        )));
        let module = lower(
            vec![("s", crate::mir::MirType::String)],
            crate::mir::MirType::Unit,
            vec![block(
                0,
                vec![
                    MirInstruction::Alloc {
                        dest: 0,
                        ty: pointer.clone(),
                        size: 16,
                    },
                    MirInstruction::SetField {
                        object: MirOperand::Local(0),
                        field: "name".to_string(),
                        value: MirOperand::Param(0),
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![pointer],
        );
        let insertion = insert_perceus_ops(&module);
        assert_eq!(insertion.dups, 1);
        assert_eq!(insertion.drops, 1);
        assert_eq!(insertion.reuses, 0);
        assert_eq!(insertion.consumed_values, 1);
        verify_ssa(&insertion.module).expect("inserted SSA verifies");
        verify_rc(&insertion.module).expect("inserted RC verifies");
        let again = insert_perceus_ops(&insertion.module);
        assert_eq!(again.dups, 0, "second pass must not duplicate again");
        assert_eq!(again.drops, 0, "second pass must not drop again");
        assert_eq!(again.reuses, 0, "second pass must not reuse again");
    }

    #[test]
    fn drop_feeds_a_later_same_type_allocation() {
        let module = lower(
            Vec::new(),
            crate::mir::MirType::Unit,
            vec![block(
                0,
                vec![
                    MirInstruction::Alloc {
                        dest: 0,
                        ty: crate::mir::MirType::String,
                        size: 16,
                    },
                    MirInstruction::Call {
                        dest: None,
                        func: MirOperand::Global("x_print".to_string()),
                        args: vec![MirOperand::Local(0)],
                    },
                    MirInstruction::Alloc {
                        dest: 1,
                        ty: crate::mir::MirType::String,
                        size: 16,
                    },
                    MirInstruction::Call {
                        dest: None,
                        func: MirOperand::Global("x_print".to_string()),
                        args: vec![MirOperand::Local(1)],
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![crate::mir::MirType::String, crate::mir::MirType::String],
        );
        let drops = insert_drops(&module);
        assert_eq!(drops.inserted, 2);
        let reuse = insert_reuse(&drops.module);
        assert_eq!(reuse.inserted, 1, "one drop feeds the second allocation");
        verify_ssa(&reuse.module).expect("rewritten SSA verifies");
        verify_rc(&reuse.module).expect("rewritten RC verifies");
        let instructions = &reuse.module.functions[0].blocks[0].instructions;
        assert!(
            instructions
                .iter()
                .any(|instruction| matches!(instruction, SsaInstruction::Reuse { .. })),
            "the second allocation became a reuse"
        );
        assert_eq!(
            drop_count(&reuse.module),
            1,
            "the unrelated drop is preserved"
        );
        assert_eq!(insert_reuse(&reuse.module).inserted, 0);
    }

    #[test]
    fn drop_does_not_feed_a_different_type_allocation() {
        let pointer = crate::mir::MirType::Pointer(Box::new(crate::mir::MirType::Struct(
            "S".to_string(),
            Vec::new(),
        )));
        let module = lower(
            Vec::new(),
            crate::mir::MirType::Unit,
            vec![block(
                0,
                vec![
                    MirInstruction::Alloc {
                        dest: 0,
                        ty: crate::mir::MirType::String,
                        size: 16,
                    },
                    MirInstruction::Call {
                        dest: None,
                        func: MirOperand::Global("x_print".to_string()),
                        args: vec![MirOperand::Local(0)],
                    },
                    MirInstruction::Alloc {
                        dest: 1,
                        ty: pointer.clone(),
                        size: 16,
                    },
                    MirInstruction::Call {
                        dest: None,
                        func: MirOperand::Global("x_print".to_string()),
                        args: vec![MirOperand::Local(1)],
                    },
                ],
                MirTerminator::Return { value: None },
            )],
            vec![crate::mir::MirType::String, pointer],
        );
        let drops = insert_drops(&module);
        assert_eq!(drops.inserted, 2);
        let reuse = insert_reuse(&drops.module);
        assert_eq!(reuse.inserted, 0);
        assert_eq!(drop_count(&reuse.module), 2);
        verify_rc(&reuse.module).expect("RC verifies");
    }
}
