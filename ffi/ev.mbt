// Copyright 2025 International Digital Economy Academy
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
priv struct EventLoop {
  subscribes : Map[Int, Subscriber]
}

///|
#warnings("-unused_mut")
priv struct Subscriber {
  mut event : Events?
  coro : Coroutine
}

///|
let ev : EventLoop = { subscribes: {} }

///|
pub async fn suspend_for_subtask(
  val : Int,
  cleanup_after_started : () -> Unit,
) -> Unit {
  let task = SubTask::from(val)
  let mut cleaned = false

  // Helper: ensure cleanup is called once we've moved past Starting state
  fn ensure_cleanup(state : SubTaskState) -> Unit {
    if not(cleaned) && !(state is Starting) {
      cleanup_after_started()
      cleaned = true
    }
  }

  let subscriber = {
    event: Some(Subtask(task.handle, task.state)),
    coro: current_coroutine(),
  }
  ev.subscribes.set(task.handle, subscriber)
  defer ev.subscribes.remove(task.handle)
  for {
    if subscriber.event is None {
      suspend() catch {
        Cancelled::Cancelled =>
          // Cancel the subtask
          return protect_from_cancel(() => {
            subscriber.event = task
              .cancel()
              .map(state => Subtask(task.handle, state))
            while subscriber.event is None {
              suspend()
            }
            guard subscriber.event is Some(Subtask(i, state)) &&
              i == task.handle
            ensure_cleanup(state)
            match state {
              Returned => return
              Cancelled_before_started =>
                raise SubTaskCancelled(before_started=true)
              Cancelled_before_returned =>
                raise SubTaskCancelled(before_started=false)
              _ => panic() // should not happen
            }
          })
      }
    }
    guard subscriber.event is Some(Subtask(i, state)) && i == task.handle
    ensure_cleanup(state)
    match state {
      Returned => return
      Cancelled_before_started => raise SubTaskCancelled(before_started=true)
      Cancelled_before_returned => raise SubTaskCancelled(before_started=false)
      _ => () // Non-terminal state, continue waiting
    }
  }
}

///|
pub async fn suspend_for_future_read(idx : Int, val : Int) -> Unit {
  let result = if val == -1 {
    let subscriber = { event: None, coro: current_coroutine() }
    // TODO : add to waitable set
    ev.subscribes.set(idx, subscriber)
    defer ev.subscribes.remove(idx)
    suspend()
    guard subscriber.event is Some(FutureRead(i, result)) && i == idx
    result
  } else {
    FutureReadResult::from(val)
  }
  match result {
    Completed => return
    Cancelled => raise FutureReadCancelled
  }
}

///|
pub async fn suspend_for_future_write(idx : Int) -> Bool {
  let subscriber = { event: None, coro: current_coroutine() }
  // TODO : add to waitable set
  ev.subscribes.set(idx, subscriber)
  defer ev.subscribes.remove(idx)
  suspend()
  guard subscriber.event is Some(FutureWrite(i, result)) && i == idx
  match result {
    Completed => true
    Dropped => false
    Cancelled => raise FutureWriteCancelled
  }
}

///|
pub async fn suspend_for_stream_read(idx : Int, val : Int) -> (Int, Bool) {
  let { progress, copy_result } = if val == -1 {
    // Blocked, wait for event
    let subscriber = { event: None, coro: current_coroutine() }
    // TODO : add to waitable set
    ev.subscribes.set(idx, subscriber)
    defer ev.subscribes.remove(idx)
    suspend()
    guard subscriber.event is Some(StreamRead(i, result)) && i == idx
    result
  } else {
    StreamResult::from(val)
  }
  match copy_result {
    Completed => return (progress, true)
    Dropped => return (progress, false)
    Cancelled =>
      if progress > 0 {
        return (progress, true)
      } else {
        raise StreamReadCancelled
      }
  }
}

///|
pub async fn suspend_for_stream_write(idx : Int, val : Int) -> (Int, Bool) {
  let { progress, copy_result } = if val != -1 {
    // Not blocked
    StreamResult::from(val)
  } else {
    // Blocked, wait for event
    let subscriber = { event: None, coro: current_coroutine() }
    // TODO : add to waitable set
    ev.subscribes.set(idx, subscriber)
    defer ev.subscribes.remove(idx)
    suspend()
    guard subscriber.event is Some(StreamWrite(i, result)) && i == idx
    result
  }
  match copy_result {
    Completed => return (progress, true)
    Dropped => return (progress, false)
    Cancelled =>
      if progress > 0 {
        return (progress, true)
      } else {
        raise StreamWriteCancelled
      }
  }
}

///|
pub suberror OpCancelled {
  SubTaskCancelled(before_started~ : Bool)
  StreamWriteCancelled
  StreamReadCancelled
  FutureWriteCancelled
  FutureReadCancelled
}
