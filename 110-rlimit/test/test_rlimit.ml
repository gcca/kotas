open Rlimit.Limiter

let () =
  assert (check ~now:0. "alice" = Allowed 99);

  for i = 2  to 100 do
    assert (check ~now:10. "alice" = Allowed (100 - i))
  done;

  assert (check ~now:59.5 "alice" = Rejected 1);
  assert (check ~now:59.5 "bob" = Allowed 99);

  assert (check ~now:60. "alice" = Allowed 0);
  assert (check ~now:60. "alice" = Rejected 10);

  assert (check ~now:120. "alice" = Allowed 99);

  assert (check ~now:120. "bob" = Allowed 99);

  reset "alice";
  reset "alice";

  assert (status ~now:120. "alice" = (100, 0));
  assert (status ~now:120. "bob" = (99, 60))

let () =
  assert (check ~now:150. "jill" = Allowed 99);
  cleanup ~now:180.;
  assert (not (Hashtbl.mem clients "bob"));
  assert (status ~now:180. "jill" = (99, 30))

let () =
  let allowed = ref 0 in
  let rejected = ref 0 in

  for _ = 1 to 1000 do
    match check ~now:0. "burst" with
    | Allowed _ -> incr allowed
    | Rejected seconds ->
        assert (seconds = 60);
        incr rejected
  done;

  assert (!allowed = 100 && !rejected = 900);
  assert (status ~now:60. "burst" = (100, 0))
