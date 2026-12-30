///|
/// Lifecycle status of a reactive query or mutation.
#derive(Eq, Debug)
pub(all) enum QueryStatus {
  Idle
  Loading
  Success
  Error(String)
}

///|
/// Shared query invalidation client coordinating cache refreshes across components and LocalDb tables.
pub struct QueryClient {
  version : @ui_reactive.Signal[UInt64]
  invalidated_prefixes : Map[String, UInt64]
}

///|
/// Create a fresh `QueryClient`.
pub fn QueryClient::new() -> QueryClient {
  { version: @ui_reactive.use_signal(0UL), invalidated_prefixes: Map([]), }
}

///|
let default_client : QueryClient = QueryClient::new()

///|
/// Return the process-wide default `QueryClient`.
pub fn default_query_client() -> QueryClient {
  default_client
}

///|
/// Invalidate all active queries whose key starts with `prefix` (empty prefix invalidates all).
pub fn QueryClient::invalidate(self : QueryClient, prefix : String) -> Unit {
  let next = self.version.peek() + 1UL
  self.invalidated_prefixes[prefix] = next
  self.version.set(next)
}

///|
/// Automatically invalidate queries matching `key_prefix` whenever LocalDb `table` changes.
pub fn QueryClient::bind_table_invalidation(
  self : QueryClient,
  table : String,
  key_prefix : String,
) -> Unit {
  @ui_storage.on_table_changed(table, fn() { self.invalidate(key_prefix) })
}

///|
fn QueryClient::key_generation(self : QueryClient, key : String) -> UInt64 {
  let _ = self.version.get()
  let mut max_ver = 0UL
  self.invalidated_prefixes.each(fn(prefix, ver) {
    if (prefix.length() == 0 || key.has_prefix(prefix)) && ver > max_ver {
      max_ver = ver
    }
  })
  max_ver
}

///|
/// Reactive query handle returned by `use_query`.
pub struct QueryResult[T] {
  data : @ui_reactive.ReadonlySignal[T?]
  status : @ui_reactive.ReadonlySignal[QueryStatus]
  error : @ui_reactive.ReadonlySignal[String?]
  refetch_fn : () -> Unit
}

///|
/// Return whether the query is currently in-flight.
pub fn[T] QueryResult::is_loading(self : QueryResult[T]) -> Bool {
  self.status.get() == QueryStatus::Loading
}

///|
/// Manually trigger a fresh fetch for the current key.
pub fn[T] QueryResult::refetch(self : QueryResult[T]) -> Unit {
  (self.refetch_fn)()
}

///|
/// Declarative async query hook (TanStack Query / Solid `createResource` equivalent):
/// - Race-condition safe (monotonic generation discards stale slow responses)
/// - Unmount safe (disposed scopes ignore late callbacks)
/// - Deterministic Headless / `--settle` integration via `@ui_protocol.begin_async_task / end_async_task`
/// - Automatic `resource_boundary` coordination via `@ui_dsl.register_boundary_resource`
/// - Optional LocalDb `tables` auto-invalidation via `@ui_storage.on_table_changed`.
pub fn[T : Eq] use_query(
  key~ : () -> String,
  fetcher~ : (String, (Result[T, String]) -> Unit) -> Unit,
  client~ : QueryClient = default_client,
  enabled~ : () -> Bool = fn() { true },
  tables~ : Array[String] = [],
) -> QueryResult[T] {
  let data_sig : @ui_reactive.Signal[T?] = @ui_reactive.use_signal(None)
  let status_sig = @ui_reactive.use_signal(QueryStatus::Idle)
  let error_sig : @ui_reactive.Signal[String?] = @ui_reactive.use_signal(None)
  let manual_tick = @ui_reactive.use_signal(0UL)
  let disposed = Ref(false)
  let active_gen = Ref(0UL)
  let in_flight = Ref(false)

  let finish_in_flight = fn() {
    if in_flight.val {
      in_flight.val = false
      @ui_protocol.end_async_task()
    }
  }

  let trigger_refetch = fn() { manual_tick.update(fn(v) { v + 1UL }) }

  for tbl in tables {
    @ui_storage.on_table_changed(tbl, trigger_refetch)
  }

  @ui_dsl.register_boundary_resource(
    fn() {
      match status_sig.get() {
        Loading => @ui_dsl.ResourceStatus::Loading
        Error(msg) => @ui_dsl.ResourceStatus::Failed(msg)
        Idle | Success => @ui_dsl.ResourceStatus::Ready
      }
    },
    retry=trigger_refetch,
  )

  let _ = @ui_reactive.use_effect(fn() {
    let is_enabled = enabled()
    let k = key()
    let _ = client.key_generation(k)
    let _ = manual_tick.get()
    if !is_enabled {
      return
    }
    let gen = active_gen.val + 1UL
    active_gen.val = gen
    if !in_flight.val {
      in_flight.val = true
      @ui_protocol.begin_async_task()
    }
    @ui_reactive.untracked(fn() {
      status_sig.set(QueryStatus::Loading)
      error_sig.set(None)
      fetcher(k, fn(res) {
        if disposed.val || active_gen.val != gen {
          return
        }
        finish_in_flight()
        @ui_reactive.batch(fn() {
          match res {
            Ok(v) => {
              data_sig.set(Some(v))
              error_sig.set(None)
              status_sig.set(QueryStatus::Success)
            }
            Err(msg) => {
              error_sig.set(Some(msg))
              status_sig.set(QueryStatus::Error(msg))
            }
          }
        })
      })
    })
  })

  @ui_reactive.on_cleanup(fn() {
    disposed.val = true
    active_gen.val = active_gen.val + 1UL
    finish_in_flight()
  })

  {
    data: data_sig.as_readonly(),
    status: status_sig.as_readonly(),
    error: error_sig.as_readonly(),
    refetch_fn: trigger_refetch,
  }
}

///|
/// Handle returned by `use_mutation` supporting optimistic updates, rollback, and cache invalidation.
pub struct MutationResult[In, Out] {
  data : @ui_reactive.ReadonlySignal[Out?]
  status : @ui_reactive.ReadonlySignal[QueryStatus]
  error : @ui_reactive.ReadonlySignal[String?]
  mutate_fn : (In) -> Unit
}

///|
/// Execute this mutation with `input`.
pub fn[In, Out] MutationResult::mutate(
  self : MutationResult[In, Out],
  input : In,
) -> Unit {
  (self.mutate_fn)(input)
}

///|
/// Declarative async mutation hook with optimistic update (`on_mutate`), automatic rollback
/// (`on_error`), and automatic `QueryClient` cache invalidation (`invalidate_prefixes`).
pub fn[In, Out : Eq, Ctx] use_mutation(
  mutator~ : (In, (Result[Out, String]) -> Unit) -> Unit,
  on_mutate~ : (In) -> Ctx,
  on_error~ : (String, In, Ctx) -> Unit = fn(_, _, _) {  },
  on_success~ : (Out, In, Ctx) -> Unit = fn(_, _, _) {  },
  on_settled~ : () -> Unit = fn() {  },
  invalidate_prefixes~ : Array[String] = [],
  client~ : QueryClient = default_client,
) -> MutationResult[In, Out] {
  let data_sig : @ui_reactive.Signal[Out?] = @ui_reactive.use_signal(None)
  let status_sig = @ui_reactive.use_signal(QueryStatus::Idle)
  let error_sig : @ui_reactive.Signal[String?] = @ui_reactive.use_signal(None)
  let disposed = Ref(false)

  @ui_reactive.on_cleanup(fn() { disposed.val = true })

  let run = fn(input : In) {
    if disposed.val {
      return
    }
    let ctx = on_mutate(input)
    @ui_protocol.begin_async_task()
    status_sig.set(QueryStatus::Loading)
    error_sig.set(None)
    mutator(input, fn(res) {
      @ui_protocol.end_async_task()
      if disposed.val {
        return
      }
      @ui_reactive.batch(fn() {
        match res {
          Ok(out) => {
            data_sig.set(Some(out))
            error_sig.set(None)
            status_sig.set(QueryStatus::Success)
            on_success(out, input, ctx)
            for prefix in invalidate_prefixes {
              client.invalidate(prefix)
            }
          }
          Err(msg) => {
            error_sig.set(Some(msg))
            status_sig.set(QueryStatus::Error(msg))
            on_error(msg, input, ctx)
          }
        }
        on_settled()
      })
    })
  }

  {
    data: data_sig.as_readonly(),
    status: status_sig.as_readonly(),
    error: error_sig.as_readonly(),
    mutate_fn: run,
  }
}
