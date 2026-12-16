///|
pub async fn run(
  background_group : @async-core.TaskGroup[Unit],
) -> Result[Unit, Unit] {
  @async-core.with_task_group(task_group => {
    let (world, world_sink) = @async-core.Stream::new()
    let (wow, wow_sink) = @async-core.Stream::new()
    background_group.spawn_bg(() => {
      @monotonic-clock.wait_for(1000)
      ignore(world_sink.write_all_bytes(b"Hello, World!\n"))
      world_sink.close()
    })
    let world_done = background_group.spawn(() => {
      @stdout.write_via_stream(world).get()
    })
    task_group.spawn_bg(() => {
      ignore(wow_sink.write_all_bytes(b"Hello, Wow!\n"))
      wow_sink.close()
    })
    let wow_result = @stdout.write_via_stream(wow).get()
    let world_result = world_done.wait()
    match (wow_result, world_result) {
      (Ok(_), Ok(_)) => inspect_request()
      _ => Err(())
    }
  })
}
