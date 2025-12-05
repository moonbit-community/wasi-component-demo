// #region subtask

///|
pub(all) struct SubTask {
  handle : Int
  state : SubTaskState
}

///|
pub(all) enum SubTaskState {
  Starting = 0
  Started = 1
  Returned = 2
  Cancelled_before_started = 3
  Cancelled_before_returned = 4
} derive(Eq, Show)

///|
fn SubTaskState::from(int : Int) -> SubTaskState {
  match int {
    0 => Starting
    1 => Started
    2 => Returned
    3 => Cancelled_before_started
    4 => Cancelled_before_returned
    _ => panic()
  }
}

///|
/// None : the subtask is blocked
pub fn SubTask::cancel(self : SubTask) -> SubTaskState? {
  let result = subtask_cancel(self.handle)
  if result == -1 {
    None
  } else {
    Some(SubTaskState::from(subtask_cancel(self.handle)))
  }
}

// #endregion

// #region events

///|
pub(all) enum EventCode {
  None = 0
  SubTask = 1
  StreamRead = 2
  StreamWrite = 3
  FutureRead = 4
  FutureWrite = 5
  TaskCancelled = 6
}

///|
pub fn EventCode::from(int : Int) -> EventCode {
  match int {
    0 => EventCode::None
    1 => EventCode::SubTask
    2 => EventCode::StreamRead
    3 => EventCode::StreamWrite
    4 => EventCode::FutureRead
    5 => EventCode::FutureWrite
    6 => EventCode::TaskCancelled
    _ => panic()
  }
}

///|
pub type EventTuple = (EventCode, Int, Int)

///|
pub enum Events {
  None
  Subtask(Int, SubTaskState)
  StreamRead(Int, StreamResult)
  StreamWrite(Int, StreamResult)
  FutureRead(Int, FutureReadResult)
  FutureWrite(Int, FutureWriteResult)
  TaskCancelled
} derive(Eq, Show)

///|
pub fn Events::new(code : EventCode, i : Int, j : Int) -> Events {
  match code {
    None => None
    SubTask => Subtask(i, SubTaskState::from(j))
    StreamRead => StreamRead(i, StreamResult::from(j))
    StreamWrite => StreamWrite(i, StreamResult::from(j))
    FutureRead => FutureRead(i, FutureReadResult::from(j))
    FutureWrite => FutureWrite(i, FutureWriteResult::from(j))
    TaskCancelled => TaskCancelled
  }
}

// #endregion

// #region waitable set

///|
pub(all) struct WaitableSet(Int) derive(Eq, Show)

///|
pub fn WaitableSet::new() -> WaitableSet {
  WaitableSet(waitable_set_new())
}

///|
pub fn WaitableSet::drop(self : Self) -> Unit {
  waitable_set_drop(self.0)
}

///|
pub fn WaitableSet::wait(self : Self) -> Events {
  let return_area = malloc(8)
  defer free(return_area)
  let event_code = EventCode::from(waitable_set_wait(self.0, return_area))
  let i = load32(return_area)
  let j = load32(return_area + 4)
  Events::new(event_code, i, j)
}

///|
pub fn WaitableSet::poll(self : Self) -> Events {
  let return_area = malloc(8)
  defer free(return_area)
  let event_code = EventCode::from(waitable_set_poll(self.0, return_area))
  let i = load32(return_area)
  let j = load32(return_area + 4)
  Events::new(event_code, i, j)
}

///|
pub(open) trait Waitable_ {
  handle(self : Self) -> Int
  join(self : Self, set : WaitableSet) -> Unit = _
  leave(self : Self) -> Unit = _
}

///|
impl Waitable_ with join(self : Self, set : WaitableSet) -> Unit {
  waitable_join(self.handle(), set.0)
}

///|
impl Waitable_ with leave(self : Self) -> Unit {
  waitable_join(self.handle(), 0)
}

// #endregion

// #region Future

///|
pub struct FutureRead[T](Int)

///|
pub struct FutureWrite[T](Int)

///|
pub(all) enum FutureReadResult {
  Completed = 0
  Cancelled = 1
} derive(Eq, Show)

///|
pub fn FutureReadResult::from(int : Int) -> FutureReadResult {
  match int {
    0 => Completed
    1 => Cancelled
    _ => panic()
  }
}

///|
pub(all) enum FutureWriteResult {
  Completed = 0
  Dropped = 1
  Cancelled = 2
} derive(Eq, Show)

///|
pub fn FutureWriteResult::from(int : Int) -> FutureWriteResult {
  match int {
    0 => Completed
    1 => Dropped
    2 => Cancelled
    _ => panic()
  }
}

///|
pub(all) struct FutureABI {
  new : () -> UInt64
  read : (Int, Int) -> Int
  write : (Int, Int) -> Int
  cancel_read : (Int) -> Int
  cancel_write : (Int) -> Int
  drop_readable : (Int) -> Unit
  drop_writable : (Int) -> Unit
}

///|
pub fn[T] FutureABI::new(self : FutureABI) -> (FutureRead[T], FutureWrite[T]) {
  let result = (self.new)()
  ((result & 0xffffffff).to_int(), (result >> 32).to_int())
}

// ///|
// pub fn[T] FutureRead::read(self : Self[T], buf : Int) -> T {
//   (self.1.read)(self.0, buf)
// }

///|
pub fn[T] FutureRead::drop(self : Self[T], abi : FutureABI) -> Unit {
  (abi.drop_readable)(self.0)
}

///|
pub fn[T] FutureWrite::drop(self : Self[T], abi : FutureABI) -> Unit {
  (abi.drop_writable)(self.0)
}

// #endregion

// #region Stream

///|
pub struct StreamRead[T](Int)

///|
pub struct StreamWrite[T](Int)

///|
pub(all) struct StreamResult {
  progress : Int
  copy_result : CopyResult
} derive(Eq, Show)

///|
pub fn StreamResult::from(int : Int) -> StreamResult {
  let progress = int >> 4
  let copy_result = CopyResult::from(int & 0xf)
  { progress, copy_result }
}

///|
pub(all) enum CopyResult {
  Completed = 0
  Dropped = 1
  Cancelled = 2
} derive(Eq, Show)

///|
pub fn CopyResult::from(int : Int) -> CopyResult {
  match int {
    0 => Completed
    1 => Dropped
    2 => Cancelled
    _ => panic()
  }
}

// #endregion

// #region callback code

///|
/// Code to let the runtime know what to do in the callback
pub(all) enum CallbackCode {
  Completed
  Yield
  Wait(WaitableSet)
  Poll(WaitableSet)
} derive(Eq, Show)

///|
pub fn CallbackCode::encode(self : Self) -> Int {
  match self {
    Completed => 0
    Yield => 1
    Wait(id) => 2 | (id.0 << 4)
    Poll(id) => 3 | (id.0 << 4)
  }
}

///|
pub fn CallbackCode::decode(int : Int) -> CallbackCode {
  let id = int >> 4
  match int & 0xf {
    0 => Completed
    1 => Yield
    2 => Wait(id)
    3 => Poll(id)
    _ => panic()
  }
}

// #endregion

// #region Component async primitives

///|
/// Return whether is cancelled.
/// Use for non-callback implementation.
fn _yield() -> Bool = "$root" "[cancellable][yield]"

///|
fn _backpressure_inc() = "$root" "[backpressure-inc]"

///|
fn _backpressure_dec() = "$root" "[backpressure-dec]"

///|
fn subtask_cancel(id : Int) -> Int = "$root" "[async][subtask-cancel]"

///|
fn subtask_drop(id : Int) = "$root" "[subtask-drop]"

///|
pub fn context_set(task : Int) = "$root" "[context-set-0]"

///|
pub fn context_get() -> Int = "$root" "[context-get-0]"

///|
pub fn task_cancel() = "[export]$root" "[task-cancel]"

///|
fn waitable_set_new() -> Int = "$root" "[waitable-set-new]"

///|
fn waitable_set_drop(set : Int) = "$root" "[waitable-set-drop]"

///|
fn waitable_join(waitable : Int, set : Int) = "$root" "[waitable-join]"

///|
fn waitable_set_wait(set : Int, result_ptr : Int) -> Int = "$root" "[cancellable][waitable-set-wait]"

///|
fn waitable_set_poll(set : Int, result_ptr : Int) -> Int = "$root" "[cancellable][waitable-set-poll]"

// #endregion
