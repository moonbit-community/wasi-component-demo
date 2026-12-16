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
    background_group.spawn_bg(() => ignore(@stdout.write_via_stream(world)))
    task_group.spawn_bg(() => {
      ignore(wow_sink.write_all_bytes(b"Hello, Wow!\n"))
      wow_sink.close()
    })
    task_group.spawn_bg(() => ignore(@stdout.write_via_stream(wow)))
    Ok(())
  })
}
