///|
async fn inspect_request() -> Result[Unit, Unit] {
  let (request, transmission) = @http.Request::new(
    @http.Fields::fields(),
    None,
    @async-core.Future::ready(Ok(None)),
    None,
  )
  defer transmission.drop_sync()
  defer request.drop()
  guard request.set_method(Get) is Ok(_) &&
    request.set_scheme(Some(Https)) is Ok(_) &&
    request.set_authority(Some("example.invalid")) is Ok(_) &&
    request.set_path_with_query(Some("/hello")) is Ok(_) else {
    return Err(())
  }
  guard request.get_method() is Get &&
    request.get_scheme() is Some(Https) &&
    request.get_authority() is Some(host) &&
    request.get_path_with_query() is Some(path) else {
    return Err(())
  }
  let stream = @async-core.Stream::produce(sink => {
    ignore(sink.write_all_bytes(@utf8.encode("GET https://\{host}\{path}\n")))
    sink.close()
  })
  match @stdout.write_via_stream(stream).get() {
    Ok(_) => Ok(())
    Err(_) => Err(())
  }
}
