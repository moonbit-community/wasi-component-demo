///|
pub(all) struct FutureR[X](async () -> X)

///|
pub(all) struct StreamR[X] {
  read : async (Int) -> ArrayView[X]?
  close : async () -> Unit
}
