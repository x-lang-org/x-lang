//! XCA2 query engine.
//!
//! Compiler stages are modeled as memoized queries with an explicit revision
//! and dependency graph. The engine is intentionally small and dependency-free:
//!
//! - [`QueryDef`] describes a query kind (key, value, compute function).
//! - [`QueryDb`] owns the memo table, the revision, and the cancellation token.
//! - [`QueryCx`] is passed to [`QueryDef::compute`] and records dependencies.
//!
//! The implementation starts with a correct single-process engine: values are
//! immutable `Arc`s, dependencies are captured per computation frame, and stale
//! entries are validated lazily against the dependency graph. Parallel
//! scheduling and per-key single-flight are follow-up work; the API does not
//! expose any single-threaded type, so they can be added without breaking
//! query implementations.

use std::any::{Any, TypeId};
use std::cell::RefCell;
use std::collections::{HashMap, HashSet};
use std::fmt;
use std::hash::{Hash, Hasher};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, MutexGuard};

pub use x_base::CancellationToken;
use x_base::{Cancelled, Diagnostic, Severity};

/// Monotonically increasing input revision.
pub type Revision = u64;

/// Error produced by a query.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum QueryError {
    /// A query depends on itself.
    Cycle(Vec<&'static str>),
    /// The caller cancelled the query.
    Cancelled,
    /// The query implementation failed.
    Compute(String),
}

impl fmt::Display for QueryError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Cycle(path) => write!(f, "query cycle: {}", path.join(" -> ")),
            Self::Cancelled => write!(f, "query cancelled"),
            Self::Compute(message) => write!(f, "query failed: {message}"),
        }
    }
}

impl std::error::Error for QueryError {}

impl From<QueryError> for Diagnostic {
    fn from(error: QueryError) -> Self {
        match error {
            QueryError::Cycle(path) => Diagnostic::new(
                Severity::Error,
                format!("query cycle: {}", path.join(" -> ")),
            )
            .with_code("E0900"),
            QueryError::Cancelled => {
                Diagnostic::new(Severity::Info, "query cancelled").with_code("I0901")
            }
            QueryError::Compute(message) => {
                Diagnostic::new(Severity::Error, message).with_code("E0902")
            }
        }
    }
}

impl From<Cancelled> for QueryError {
    fn from(_: Cancelled) -> Self {
        Self::Cancelled
    }
}

/// Key constraint for query definitions.
pub trait QueryKeyValue: Clone + Eq + Hash + Send + Sync + 'static {}

impl<T> QueryKeyValue for T where T: Clone + Eq + Hash + Send + Sync + 'static {}

/// A compiler query.
pub trait QueryDef: 'static {
    /// Input key type.
    type Key: QueryKeyValue;
    /// Memoized value type.
    type Value: Clone + Send + Sync + 'static;
    /// Stable name used in logs and cycle diagnostics.
    const NAME: &'static str;

    /// Computes the query value.
    ///
    /// The implementation must only read other queries through `cx.query`.
    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError>;
}

trait DynKey: Send + Sync {
    fn as_any(&self) -> &dyn Any;
    fn eq_dyn(&self, other: &dyn DynKey) -> bool;
    fn hash_dyn(&self) -> u64;
}

impl<K: QueryKeyValue> DynKey for K {
    fn as_any(&self) -> &dyn Any {
        self
    }

    fn eq_dyn(&self, other: &dyn DynKey) -> bool {
        other
            .as_any()
            .downcast_ref::<K>()
            .is_some_and(|other| self == other)
    }

    fn hash_dyn(&self) -> u64 {
        let mut hasher = std::collections::hash_map::DefaultHasher::new();
        self.hash(&mut hasher);
        hasher.finish()
    }
}

/// Type-erased query key.
#[derive(Clone)]
pub struct QueryKey {
    type_id: TypeId,
    type_name: &'static str,
    hash: u64,
    key: Arc<dyn DynKey>,
}

impl QueryKey {
    fn new<Q: QueryDef>(key: &Q::Key) -> Self {
        Self {
            type_id: TypeId::of::<Q>(),
            type_name: Q::NAME,
            hash: key.hash_dyn(),
            key: Arc::new(key.clone()),
        }
    }

    /// Returns the query kind name.
    #[must_use]
    pub fn type_name(&self) -> &'static str {
        self.type_name
    }
}

impl PartialEq for QueryKey {
    fn eq(&self, other: &Self) -> bool {
        self.type_id == other.type_id && self.key.eq_dyn(other.key.as_ref())
    }
}

impl Eq for QueryKey {}

impl Hash for QueryKey {
    fn hash<H: Hasher>(&self, state: &mut H) {
        self.type_id.hash(state);
        self.hash.hash(state);
    }
}

impl fmt::Debug for QueryKey {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("QueryKey")
            .field("kind", &self.type_name)
            .field("hash", &self.hash)
            .finish()
    }
}

struct Memo {
    value: Arc<dyn Any + Send + Sync>,
    verified_at: Revision,
    changed_at: Revision,
    deps: Vec<QueryKey>,
}

/// Query engine statistics.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct QueryStats {
    /// Cache hits, including entries validated by dependency backdating.
    pub hits: u64,
    /// First-time computations.
    pub misses: u64,
    /// Recomputed stale entries.
    pub recomputed: u64,
    /// Inputs written through [`QueryDb::set_input`].
    pub inputs: u64,
}

#[derive(Default)]
struct QueryState {
    revision: Revision,
    memo: HashMap<QueryKey, Memo>,
    stats: QueryStats,
}

/// Result slots shared by the workers of [`QueryDb::query_batch`].
type BatchResults<V> = Mutex<Vec<Option<Result<V, QueryError>>>>;

/// Memoizing query database.
pub struct QueryDb {
    state: Mutex<QueryState>,
    cancel: CancellationToken,
}

impl Default for QueryDb {
    fn default() -> Self {
        Self::new()
    }
}

impl fmt::Debug for QueryDb {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let state = lock(&self.state);
        f.debug_struct("QueryDb")
            .field("revision", &state.revision)
            .field("memo_len", &state.memo.len())
            .field("stats", &state.stats)
            .finish()
    }
}

impl QueryDb {
    /// Creates an empty database at revision 0.
    #[must_use]
    pub fn new() -> Self {
        Self {
            state: Mutex::new(QueryState::default()),
            cancel: CancellationToken::new(),
        }
    }

    /// Returns the current revision.
    #[must_use]
    pub fn revision(&self) -> Revision {
        lock(&self.state).revision
    }

    /// Returns the cancellation token.
    #[must_use]
    pub fn cancel_token(&self) -> CancellationToken {
        self.cancel.clone()
    }

    /// Requests cancellation.
    ///
    /// The request is always observed at query boundaries. Long-running
    /// computations can react sooner by polling
    /// [`QueryCx::cancellation_token`]; the parser and type checker check it
    /// at declaration, statement, and expression boundaries.
    pub fn cancel(&self) {
        self.cancel.cancel();
    }

    /// Clears a previous cancellation request.
    pub fn clear_cancel(&self) {
        self.cancel.clear();
    }

    /// Returns whether cancellation was requested.
    #[must_use]
    pub fn is_cancelled(&self) -> bool {
        self.cancel.is_cancelled()
    }

    /// Returns a snapshot of the engine statistics.
    #[must_use]
    pub fn stats(&self) -> QueryStats {
        lock(&self.state).stats
    }

    /// Writes an input query value and advances the revision.
    ///
    /// Input queries are ordinary [`QueryDef`]s; their `compute` should return
    /// an error explaining that the input must be set by the driver.
    pub fn set_input<Q: QueryDef>(&self, key: Q::Key, value: Q::Value) -> Revision {
        let query_key = QueryKey::new::<Q>(&key);
        let mut state = lock(&self.state);
        state.revision = state.revision.saturating_add(1);
        let revision = state.revision;
        let value: Arc<dyn Any + Send + Sync> = Arc::new(value);
        state.memo.insert(
            query_key,
            Memo {
                value,
                verified_at: revision,
                changed_at: revision,
                deps: Vec::new(),
            },
        );
        state.stats.inputs = state.stats.inputs.saturating_add(1);
        revision
    }

    /// Executes `Q` for `key`, reusing a valid memoized value when possible.
    pub fn query<Q: QueryDef>(&self, key: Q::Key) -> Result<Q::Value, QueryError> {
        self.query_inner::<Q>(key)
    }

    /// Executes `Q` for many keys on a bounded worker pool.
    ///
    /// Independent top-level queries (for example, one type check per file) run
    /// in parallel; nested dependencies are evaluated on the worker that
    /// requested them. Results preserve input order regardless of scheduling.
    ///
    /// Duplicate keys may be computed by several workers at once; values are
    /// deterministic, and the memo table keeps the last write.
    pub fn query_batch<Q: QueryDef>(
        &self,
        keys: &[Q::Key],
        workers: usize,
    ) -> Vec<Result<Q::Value, QueryError>> {
        if keys.is_empty() {
            return Vec::new();
        }

        let workers = workers.clamp(1, keys.len());
        if workers == 1 {
            return keys
                .iter()
                .map(|key| self.query::<Q>(key.clone()))
                .collect();
        }

        let next = AtomicUsize::new(0);
        let results: BatchResults<Q::Value> = Mutex::new((0..keys.len()).map(|_| None).collect());

        std::thread::scope(|scope| {
            for _ in 0..workers {
                scope.spawn(|| {
                    loop {
                        let index = next.fetch_add(1, Ordering::Relaxed);
                        if index >= keys.len() {
                            break;
                        }
                        let result = self.query::<Q>(keys[index].clone());
                        lock(&results)[index] = Some(result);
                    }
                });
            }
        });

        lock(&results)
            .drain(..)
            .map(|result| {
                result.unwrap_or_else(|| {
                    Err(QueryError::Compute(format!(
                        "query `{}` was not executed",
                        Q::NAME
                    )))
                })
            })
            .collect()
    }

    fn query_inner<Q: QueryDef>(&self, key: Q::Key) -> Result<Q::Value, QueryError> {
        self.cancel.check()?;

        let query_key = QueryKey::new::<Q>(&key);
        record_dependency(&query_key);

        let revision = self.revision();
        if let Some(value) = self.cached_value::<Q>(&query_key, revision)? {
            return Ok(value);
        }

        if let Some(path) = active_cycle(&query_key) {
            return Err(QueryError::Cycle(path));
        }

        let had_memo = lock(&self.state).memo.contains_key(&query_key);
        let guard = FrameGuard::push(query_key.clone());
        let result = Q::compute(&QueryCx { db: self }, &key);
        let deps = guard.finish();

        match result {
            Ok(value) => {
                let memo_value: Arc<dyn Any + Send + Sync> = Arc::new(value.clone());
                let mut state = lock(&self.state);
                state.memo.insert(
                    query_key,
                    Memo {
                        value: memo_value,
                        verified_at: revision,
                        changed_at: revision,
                        deps,
                    },
                );
                if had_memo {
                    state.stats.recomputed = state.stats.recomputed.saturating_add(1);
                } else {
                    state.stats.misses = state.stats.misses.saturating_add(1);
                }
                Ok(value)
            }
            Err(error) => {
                let mut state = lock(&self.state);
                if had_memo {
                    state.stats.recomputed = state.stats.recomputed.saturating_add(1);
                } else {
                    state.stats.misses = state.stats.misses.saturating_add(1);
                }
                Err(error)
            }
        }
    }

    fn cached_value<Q: QueryDef>(
        &self,
        key: &QueryKey,
        revision: Revision,
    ) -> Result<Option<Q::Value>, QueryError> {
        let current = {
            let state = lock(&self.state);
            match state.memo.get(key) {
                Some(memo) if memo.verified_at == revision => Some(memo.value.clone()),
                _ => None,
            }
        };

        let value = if let Some(value) = current {
            value
        } else if self.ensure_valid(key, revision) {
            let state = lock(&self.state);
            match state.memo.get(key) {
                Some(memo) => memo.value.clone(),
                None => return Ok(None),
            }
        } else {
            return Ok(None);
        };

        let value = downcast_value::<Q>(&value)?;
        {
            let mut state = lock(&self.state);
            state.stats.hits = state.stats.hits.saturating_add(1);
        }
        Ok(Some(value))
    }

    fn ensure_valid(&self, key: &QueryKey, revision: Revision) -> bool {
        let mut visited = HashSet::new();
        self.ensure_valid_inner(key, revision, &mut visited)
    }

    fn ensure_valid_inner(
        &self,
        key: &QueryKey,
        revision: Revision,
        visited: &mut HashSet<QueryKey>,
    ) -> bool {
        if !visited.insert(key.clone()) {
            return true;
        }

        let (verified_at, deps) = {
            let state = lock(&self.state);
            let Some(memo) = state.memo.get(key) else {
                return false;
            };
            if memo.verified_at == revision {
                return true;
            }
            (memo.verified_at, memo.deps.clone())
        };

        for dep in &deps {
            let changed_at = {
                let state = lock(&self.state);
                let Some(memo) = state.memo.get(dep) else {
                    return false;
                };
                memo.changed_at
            };
            if changed_at > verified_at {
                return false;
            }
            if !self.ensure_valid_inner(dep, revision, visited) {
                return false;
            }
        }

        let mut state = lock(&self.state);
        let Some(memo) = state.memo.get_mut(key) else {
            return false;
        };
        memo.verified_at = revision;
        true
    }
}

/// Execution context passed to [`QueryDef::compute`].
#[derive(Clone, Copy, Debug)]
pub struct QueryCx<'a> {
    db: &'a QueryDb,
}

impl<'a> QueryCx<'a> {
    /// Runs a nested query and records it as a dependency of the current query.
    pub fn query<Q: QueryDef>(&self, key: Q::Key) -> Result<Q::Value, QueryError> {
        self.db.query::<Q>(key)
    }

    /// Returns the current revision.
    #[must_use]
    pub fn revision(&self) -> Revision {
        self.db.revision()
    }

    /// Returns whether cancellation was requested.
    #[must_use]
    pub fn is_cancelled(&self) -> bool {
        self.db.is_cancelled()
    }

    /// Returns [`QueryError::Cancelled`] if cancellation was requested.
    pub fn check_cancelled(&self) -> Result<(), QueryError> {
        self.db.cancel.check().map_err(QueryError::from)
    }

    /// Returns a clone of the database's cancellation token.
    ///
    /// Stage implementations that poll inside long computations (the parser
    /// and type checker do) take a token here and check it at item boundaries.
    #[must_use]
    pub fn cancellation_token(&self) -> CancellationToken {
        self.db.cancel.clone()
    }
}

fn downcast_value<Q: QueryDef>(value: &Arc<dyn Any + Send + Sync>) -> Result<Q::Value, QueryError> {
    value.downcast_ref::<Q::Value>().cloned().ok_or_else(|| {
        QueryError::Compute(format!(
            "query `{}` stored a value of the wrong type",
            Q::NAME
        ))
    })
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    match mutex.lock() {
        Ok(guard) => guard,
        Err(poisoned) => poisoned.into_inner(),
    }
}

thread_local! {
    static ACTIVE: RefCell<Vec<QueryKey>> = const { RefCell::new(Vec::new()) };
    static FRAMES: RefCell<Vec<Vec<QueryKey>>> = const { RefCell::new(Vec::new()) };
}

fn record_dependency(key: &QueryKey) {
    FRAMES.with(|frames| {
        if let Some(top) = frames.borrow_mut().last_mut() {
            top.push(key.clone());
        }
    });
}

fn active_cycle(key: &QueryKey) -> Option<Vec<&'static str>> {
    ACTIVE.with(|active| {
        let active = active.borrow();
        let start = active.iter().position(|candidate| candidate == key)?;
        Some(
            active[start..]
                .iter()
                .map(QueryKey::type_name)
                .chain(std::iter::once(key.type_name()))
                .collect(),
        )
    })
}

struct FrameGuard {
    armed: bool,
}

impl FrameGuard {
    fn push(key: QueryKey) -> Self {
        ACTIVE.with(|active| active.borrow_mut().push(key));
        FRAMES.with(|frames| frames.borrow_mut().push(Vec::new()));
        Self { armed: true }
    }

    fn finish(mut self) -> Vec<QueryKey> {
        let deps = FRAMES
            .with(|frames| frames.borrow_mut().pop())
            .unwrap_or_default();
        ACTIVE.with(|active| {
            active.borrow_mut().pop();
        });
        self.armed = false;
        deps
    }
}

impl Drop for FrameGuard {
    fn drop(&mut self) {
        if self.armed {
            FRAMES.with(|frames| {
                frames.borrow_mut().pop();
            });
            ACTIVE.with(|active| {
                active.borrow_mut().pop();
            });
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Arc;

    struct TextQuery;

    impl QueryDef for TextQuery {
        type Key = u32;
        type Value = Arc<str>;
        const NAME: &'static str = "text";

        fn compute(_cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
            Err(QueryError::Compute(format!(
                "input `text({key})` was not set"
            )))
        }
    }

    struct LenQuery;

    impl QueryDef for LenQuery {
        type Key = u32;
        type Value = usize;
        const NAME: &'static str = "len";

        fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
            Ok(cx.query::<TextQuery>(*key)?.len())
        }
    }

    struct DoubleLenQuery;

    impl QueryDef for DoubleLenQuery {
        type Key = u32;
        type Value = usize;
        const NAME: &'static str = "double_len";

        fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
            Ok(cx.query::<LenQuery>(*key)?.saturating_mul(2))
        }
    }

    struct AQuery;

    impl QueryDef for AQuery {
        type Key = u32;
        type Value = u32;
        const NAME: &'static str = "a";

        fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
            cx.query::<BQuery>(*key)
        }
    }

    struct BQuery;

    impl QueryDef for BQuery {
        type Key = u32;
        type Value = u32;
        const NAME: &'static str = "b";

        fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
            cx.query::<AQuery>(*key)
        }
    }

    #[test]
    fn second_query_is_a_hit() {
        let db = QueryDb::new();
        db.set_input::<TextQuery>(1, Arc::from("hello"));
        assert_eq!(db.query::<LenQuery>(1), Ok(5));
        assert_eq!(db.query::<LenQuery>(1), Ok(5));

        let stats = db.stats();
        assert!(stats.hits >= 1);
        assert_eq!(stats.misses, 1);
        assert_eq!(stats.recomputed, 0);
    }

    #[test]
    fn unrelated_file_is_backdated_without_recompute() {
        let db = QueryDb::new();
        db.set_input::<TextQuery>(1, Arc::from("one"));
        db.set_input::<TextQuery>(2, Arc::from("three"));

        assert_eq!(db.query::<DoubleLenQuery>(1), Ok(6));
        assert_eq!(db.query::<DoubleLenQuery>(2), Ok(10));

        let before = db.stats();
        db.set_input::<TextQuery>(1, Arc::from("one!"));
        assert_eq!(db.query::<DoubleLenQuery>(1), Ok(8));
        assert_eq!(db.query::<DoubleLenQuery>(2), Ok(10));

        let after = db.stats();
        assert_eq!(after.recomputed - before.recomputed, 2);
    }

    #[test]
    fn edited_input_recomputes_dependents() {
        let db = QueryDb::new();
        db.set_input::<TextQuery>(1, Arc::from("a"));
        assert_eq!(db.query::<LenQuery>(1), Ok(1));

        db.set_input::<TextQuery>(1, Arc::from("abcd"));
        assert_eq!(db.query::<LenQuery>(1), Ok(4));
        assert!(db.stats().recomputed >= 1);
    }

    #[test]
    fn cycle_is_reported() {
        let db = QueryDb::new();
        assert!(matches!(db.query::<AQuery>(1), Err(QueryError::Cycle(_))));
    }

    #[test]
    fn cancellation_is_cooperative() {
        let db = QueryDb::new();
        db.cancel();
        assert_eq!(db.query::<TextQuery>(1), Err(QueryError::Cancelled));
        db.clear_cancel();
        assert!(db.query::<TextQuery>(1).is_err());
    }

    #[test]
    fn batch_results_match_sequential_and_preserve_order() {
        let db = QueryDb::new();
        for index in 0..16u32 {
            let text: Arc<str> = Arc::from(format!("value-{index}").as_str());
            db.set_input::<TextQuery>(index, text);
        }

        let keys: Vec<u32> = (0..16).collect();
        let batch = db.query_batch::<DoubleLenQuery>(&keys, 4);
        assert_eq!(batch.len(), keys.len());

        for (index, result) in batch.iter().enumerate() {
            let key = u32::try_from(index).unwrap();
            assert_eq!(result, &db.query::<DoubleLenQuery>(key));
        }

        assert!(db.query_batch::<DoubleLenQuery>(&[], 4).is_empty());
    }
}
