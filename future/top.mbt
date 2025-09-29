///|
priv enum FutureState[T] {
  Resolved(Result[T, Error])
  Closed
  Pending
  PendingReader(Result[T, Error], (Result[Unit, Error]) -> Unit)
  PendingWriter(Array[(Result[T, Error]) -> Unit])
  LazyWriter(async (Result[FutureWriter[T], FutureError]) -> Unit noraise)
}

///|
struct FutureReader[T](Ref[FutureState[T]])

///|
struct FutureWriter[T](Ref[FutureState[T]])

///|
pub fn[T] new() -> (FutureReader[T], FutureWriter[T]) {
  let state = Ref::new(Pending)
  (FutureReader(state), FutureWriter(state))
}

///|
pub fn[T] lazy_(
  gen : async (Result[FutureWriter[T], FutureError]) -> Unit noraise,
) -> FutureReader[T] {
  let state = Ref::new(LazyWriter(gen))
  FutureReader(state)
}

///|
pub(all) suberror FutureError {
  Cancelled
  Closed
} derive(Show)

///|
pub async fn[T] FutureReader::read(self : FutureReader[T]) -> T {
  match self.0.val {
    Resolved(result) => result.unwrap_or_error()
    Pending => {
      let cbs = []
      self.0.val = PendingWriter(cbs)
      async_suspend((ok, err) => cbs.push(res => match res {
        Ok(v) => ok(v)
        Err(e) => err(e)
      }))
    }
    PendingWriter(cbs) =>
      async_suspend((ok, err) => cbs.push(res => match res {
        Ok(v) => ok(v)
        Err(e) => err(e)
      }))
    PendingReader(result, cb) => {
      cb(Ok(()))
      self.0.val = Resolved(result)
      result.unwrap_or_error()
    }
    Closed => fail("Future has been dropped")
    LazyWriter(gen) => {
      run_async(() => gen(Ok(FutureWriter(self.0))))
      self.read()
    }
  }
}

///|
pub fn[T] FutureReader::cancel(self : FutureReader[T]) -> Unit {
  match self.0.val {
    Resolved(_) | Pending | PendingReader(_) | Closed | LazyWriter(_) => ()
    PendingWriter(cbs) => {
      let e = Cancelled
      self.0.val = Resolved(Err(e))
      for cb in cbs {
        cb(Err(e))
      }
    }
  }
}

///|
pub fn[T] FutureReader::close(self : FutureReader[T]) -> Unit {
  match self.0.val {
    Resolved(_) | Closed => ()
    Pending => self.0.val = Closed
    LazyWriter(cb) => {
      self.0.val = Closed
      run_async(() => cb(Err(Cancelled)))
    }
    PendingReader(_, cb) => {
      self.0.val = Closed
      cb(Err(Cancelled))
    }
    PendingWriter(cbs) => {
      self.0.val = Closed
      for cb in cbs {
        cb(Err(FutureError::Closed))
      }
    }
  }
}

///|
pub async fn[T] FutureWriter::write(
  self : FutureWriter[T],
  value : Result[T, Error],
) -> Unit {
  match self.0.val {
    Resolved(_) | PendingReader(_) | Closed | LazyWriter(_) =>
      raise FutureError::Closed
    Pending =>
      async_suspend((ok, err) => self.0.val = PendingReader(value, result => match
        result {
        Ok(_) => ok(())
        Err(e) => err(e)
      }))
    PendingWriter(cbs) => {
      self.0.val = Resolved(value)
      for cb in cbs {
        cb(value)
      }
    }
  }
}

///|
pub fn[T] FutureWriter::cancel(self : FutureWriter[T]) -> Unit {
  match self.0.val {
    Resolved(_) | Pending | PendingWriter(_) => ()
    PendingReader(_, cb) => {
      self.0.val = Pending
      cb(Err(Cancelled))
    }
    LazyWriter(cb) => run_async(() => cb(Err(Cancelled)))
    Closed => ()
  }
}

///|
async fn[T, E : Error] async_suspend(
  cb : ((T) -> Unit, (E) -> Unit) -> Unit,
) -> T raise E = "%async.suspend"

///|
fn run_async(f : async () -> Unit noraise) = "%async.run"
