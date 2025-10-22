///|
priv enum FutureState[T] {
  Lazy(Coroutine)
  Waiting(Array[Coroutine])
  Completed(T)
  Failed(Error)
}

///|
struct Future[T] {
  mut state : FutureState[T]
}

///|
struct Promise[T](Future[T])

///|
pub fn[T] Promise::new() -> Promise[T] {
  let future = Future::{ state: FutureState::Waiting([]) }
  return Promise(future)
}

///|
pub fn[T] Promise::resolve(self : Self[T], value : T) -> Bool {
  guard self.state is Waiting(coros) else { return false }
  self.state = FutureState::Completed(value)
  for coro in coros {
    coro.wake()
  }
  return true
}

///|
pub fn[T] Promise::reject(self : Self[T], error : Error) -> Bool {
  guard self.state is Waiting(coros) else { return false }
  self.state = FutureState::Failed(error)
  for coro in coros {
    coro.wake()
  }
  true
}

///|
pub fn[T] Promise::lazy_(f : async () -> T) -> Promise[T] {
  let promise = Promise::new()
  let coroutine = spawn(fn() {
    let result = promise.resolve(f()) catch { e => promise.reject(e) }
    ignore(result)
  })
  promise.state = Lazy(coroutine)
  return promise
}

///|
pub fn[T] Promise::future(self : Self[T]) -> Future[T] {
  return self.0
}

///|
pub async fn[T] Future::get(self : Self[T]) -> T {
  match self.state {
    Completed(value) => return value
    Failed(error) => raise error
    Lazy(coro) => {
      coro.wake()
      self.state = Waiting([current_coroutine()])
      suspend()
      match self.state {
        Completed(value) => return value
        Failed(error) => raise error
        _ => raise Cancelled::Cancelled
      }
    }
    Waiting(coros) => {
      coros.push(current_coroutine())
      suspend()
      match self.state {
        Completed(value) => return value
        Failed(error) => raise error
        _ => raise Cancelled::Cancelled
      }
    }
  }
}

///|
pub fn[T] Future::cancel(self : Self[T]) -> Unit {
  if self.state is Waiting(coros) {
    for coro in coros {
      coro.wake()
    }
  }
}
