let readyz _ = Dream.respond "🍻"

let check req =
  let client = Dream.param req "client" in

  let now = Mtime.Span.to_float_ns (Mtime_clock.elapsed ()) /. 1e9 in

  match Rlimit.Limiter.check ~now client with
  | Allowed remaining -> Dream.respond (string_of_int remaining)
  | Rejected seconds ->
      Dream.respond ~status:`Too_Many_Requests
        ~headers:[ ("Retry-After", string_of_int seconds) ]
        "Too many requests"

let status req =
  let client = Dream.param req "client" in

  let now = Mtime.Span.to_float_ns (Mtime_clock.elapsed ()) /. 1e9 in

  let remaining, reset_in = Rlimit.Limiter.status ~now client in

  Dream.json
    (Printf.sprintf {|{"remaining":%d,"reset_in":%d}|} remaining reset_in)

let reset req =
  Rlimit.Limiter.reset (Dream.param req "client");
  Dream.respond ~status:`No_Content ""

let rec cleanup_loop () =
  Lwt.bind (Lwt_unix.sleep 30.) (fun () ->
      let now = Mtime.Span.to_float_ns (Mtime_clock.elapsed ()) /. 1e9 in
      Rlimit.Limiter.cleanup ~now;
      cleanup_loop ())

let () =
  Lwt.async cleanup_loop;
  Dream.run ~port:8000
  @@ Dream.router
       [
         Dream.get "/readyz" readyz;
         Dream.get "/check/:client" check;
         Dream.get "/status/:client" status;
         Dream.delete "/reset/:client" reset;
       ]
