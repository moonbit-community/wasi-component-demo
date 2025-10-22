///|
priv enum StreamState[T] {
  Waiting(mut source~ : Writer?, @deque.Deque[Reader[T]])
  Closed
  Failed(Error)
}

///|
priv struct Reader[T] {
  mut value : Result[T, Error]
  coro : Coroutine
}

///|
priv struct Writer {
  mut cancelled : Bool
  coro : Coroutine
}

///|
struct Source[T](Sink[T])

///|
struct Sink[T] {
  mut state : StreamState[T]
}

///|
pub fn[T] Source::new() -> Source[T] {
  return Sink::{ state: StreamState::Waiting(@deque.new(), source=None) }
}

///|
pub fn[T] Source::lazy_(f : async (Source[T]) -> Unit) -> Source[T] {
  let source = Source::new()
  let coroutine = spawn(fn() {
    f(source) catch {
      e =>
        match source.state {
          Waiting(readers, ..) => {
            source.state = StreamState::Failed(e)
            for reader in readers {
              reader.value = Err(e)
              reader.coro.wake()
            }
          }
          Closed => ()
          Failed(_) => ()
        }
    }
  })
  guard source.state is (Waiting(_) as state)
  state.source = Some({ coro: coroutine, cancelled: false })
  return source
}

///|
pub fn[T] Source::cancel(self : Self[T]) -> Unit {
  if self.state is Waiting(_, source~) && source is Some(source) {
    source.cancelled = true
    source.coro.wake()
  }
}

///|
pub async fn[T] Source::put(self : Self[T], value : T) -> Bool {
  guard self.state is (Waiting(readers, source=None) as state) else {
    return false
  }
  while true {
    if readers.pop_front() is Some(reader) {
      reader.value = Ok(value)
      reader.coro.wake()
      break
    } else {
      let source = { coro: current_coroutine(), cancelled: false }
      state.source = Some(source)
      suspend()
      if source.cancelled {
        raise Cancelled::Cancelled
      }
    }
  }
  return true
}

///|
pub fn[T] Source::close(self : Self[T]) -> Bool {
  guard self.state is Waiting(readers, source~) else { return false }
  if source is Some(source) {
    source.cancelled = true
    source.coro.wake()
  }
  self.state = StreamState::Closed
  for reader in readers {
    reader.value = Err(Cancelled::Cancelled)
    reader.coro.wake()
  }
  return true
}

///|
pub async fn[T] Sink::get(self : Self[T]) -> T {
  guard self.state is (Waiting(readers, source~) as state) else {
    match self.state {
      Closed => raise Cancelled::Cancelled
      Failed(e) => raise e
      _ => panic()
    }
  }
  if source is Some(source) && !source.cancelled {
    source.coro.wake()
    state.source = None
  }
  let reader = Reader::{
    value: Err(Cancelled::Cancelled),
    coro: current_coroutine(),
  }
  readers.push_back(reader)
  suspend()
  reader.value.unwrap_or_error()
}

///|
pub fn[T] Sink::cancel(self : Self[T]) -> Unit {
  match self.state {
    Waiting(readers, ..) => {
      for reader in readers {
        reader.value = Err(Cancelled::Cancelled)
        reader.coro.wake()
      }
      readers.clear()
    }
    _ => ()
  }
}
