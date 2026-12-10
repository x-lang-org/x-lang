//! Source locations with inlining chains.
//!
//! Every operation carries a [`LocationId`] into the context's location table.
//! Interning makes locations cheap to copy and lets diagnostics report the
//! original source position through inlined calls.

use std::collections::HashMap;

use x_base::{FileId, Span, Symbol};

use crate::id::LocationId;

/// One source location: a span in a file, plus the inline frames that led here.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub struct LocationData {
    /// Source file, when the location comes from parsed source.
    pub file: Option<FileId>,
    /// Byte range in `file`.
    pub span: Span,
    /// Inline frames, outermost first. Each frame names the inlined call site.
    pub inlined: Vec<Symbol>,
}

impl LocationData {
    /// Creates a location in `file`.
    #[must_use]
    pub fn new(file: FileId, span: Span) -> Self {
        Self {
            file: Some(file),
            span,
            inlined: Vec::new(),
        }
    }

    /// Creates a location with no source file (synthetic lowering).
    #[must_use]
    pub fn unknown() -> Self {
        Self {
            file: None,
            span: Span::empty(0),
            inlined: Vec::new(),
        }
    }

    /// Returns the location with `frame` appended to its inline chain.
    #[must_use]
    pub fn inlined_at(&self, frame: Symbol) -> Self {
        let mut inlined = self.inlined.clone();
        inlined.push(frame);
        Self {
            file: self.file,
            span: self.span,
            inlined,
        }
    }
}

/// Interned location table. Entry 0 is always [`LocationData::unknown`].
#[derive(Clone, Debug)]
pub struct LocationTable {
    entries: Vec<LocationData>,
    lookup: HashMap<LocationData, LocationId>,
}

impl LocationTable {
    /// Creates a table containing only the unknown location.
    #[must_use]
    pub fn new() -> Self {
        let unknown = LocationData::unknown();
        let mut lookup = HashMap::new();
        lookup.insert(unknown.clone(), LocationId::new(0));
        Self {
            entries: vec![unknown],
            lookup,
        }
    }

    /// Interns `data`, returning a stable id.
    pub fn intern(&mut self, data: LocationData) -> LocationId {
        if let Some(&id) = self.lookup.get(&data) {
            return id;
        }
        let id = LocationId::new(u32::try_from(self.entries.len()).unwrap_or(u32::MAX));
        self.entries.push(data.clone());
        self.lookup.insert(data, id);
        id
    }

    /// Returns the location data for `id`.
    #[must_use]
    pub fn get(&self, id: LocationId) -> Option<&LocationData> {
        self.entries.get(id.raw() as usize)
    }

    /// Number of distinct locations.
    #[must_use]
    pub fn len(&self) -> usize {
        self.entries.len()
    }

    /// Returns whether the table only contains the unknown location.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.entries.len() <= 1
    }
}

impl Default for LocationTable {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn identical_locations_share_an_id() {
        let mut table = LocationTable::new();
        let data = LocationData::new(FileId::new(3), Span::new(10, 20));
        assert_eq!(table.intern(data.clone()), table.intern(data));
        assert_eq!(table.len(), 2, "unknown plus one real location");
    }

    #[test]
    fn inlining_changes_the_location() {
        let mut table = LocationTable::new();
        let mut interner = x_base::Interner::new();
        let base = LocationData::new(FileId::new(1), Span::new(0, 4));
        let inlined = base.inlined_at(interner.intern("caller"));
        assert_ne!(table.intern(base), table.intern(inlined));
    }
}
