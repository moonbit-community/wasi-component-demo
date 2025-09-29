///|
priv enum FutureState[T] {
  Resolved(Result[T, Error])
  Dropped
  Pending
  PendingReader(Result[T, Error], (Result[Unit, Error]) -> Unit)
  PendingWriter(Array[(Result[T, Error]) -> Unit])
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
pub(all) suberror FutureError {
  Cancelled
  Dropped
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
    Dropped => fail("Future has been dropped")
  }
}

///|
pub fn[T] FutureReader::cancel(self : FutureReader[T]) -> Unit {
  match self.0.val {
    Resolved(_) | Pending | PendingReader(_) | Dropped => ()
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
pub fn[T] FutureReader::drop(self : FutureReader[T]) -> Unit {
  match self.0.val {
    Resolved(_) | Dropped => ()
    Pending => self.0.val = Dropped
    PendingReader(_, cb) => {
      self.0.val = Dropped
      cb(Err(Cancelled))
    }
    PendingWriter(cbs) => {
      self.0.val = Dropped
      for cb in cbs {
        cb(Err(FutureError::Dropped))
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
    Resolved(_) | PendingReader(_) | Dropped => raise FutureError::Dropped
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
pub fn[T] FutureWriter::on_request(
  self : FutureWriter[T],
  value : (Result[T, Error]) -> Unit,
) -> Unit {

}

///|
pub fn[T] FutureWriter::cancel(self : FutureWriter[T]) -> Unit {
  match self.0.val {
    Resolved(_) | Pending | PendingWriter(_) => ()
    PendingReader(_, cb) => {
      self.0.val = Pending
      cb(Err(Cancelled))
    }
    Dropped => ()
  }
}

///|
async fn[T, E : Error] async_suspend(
  cb : ((T) -> Unit, (E) -> Unit) -> Unit,
) -> T raise E = "%async.suspend"
