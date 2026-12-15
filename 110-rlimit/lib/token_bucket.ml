open Limiter

type bucket = {
  mutable tokens : float;
  mutable last : float;
}

let buckets : (string, bucket) Hashtbl.t = Hashtbl.create 64

let rate = 100. /. 60.

let check ~now client =
  let b =
    match Hashtbl.find_opt buckets client with
    | Some b -> b
    | None ->
        let b = { tokens = 100.; last = now } in
        Hashtbl.add buckets client b;
        b
  in

  b.tokens <- min 100. (b.tokens +. (now -. b.last) *. rate);
  b.last <- now;

  if b.tokens < 1. then
    Rejected (int_of_float (ceil ((1. -. b.tokens) /. rate)))
  else (
    b.tokens <- b.tokens -. 1.;
    Allowed (int_of_float b.tokens))
