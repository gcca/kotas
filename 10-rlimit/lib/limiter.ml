type decision = Allowed of int | Rejected of int

let clients : (string, float Queue.t) Hashtbl.t = Hashtbl.create 64

let expire ~now q =
  while (not (Queue.is_empty q)) && Queue.peek q <= now -. 60. do
    ignore (Queue.take q)
  done

let check ~now client =
  let q =
    match Hashtbl.find_opt clients client with
    | Some q -> q
    | None ->
        let q = Queue.create () in
        Hashtbl.add clients client q;
        q
  in

  expire ~now q;

  if Queue.length q >= 100 then
    Rejected (int_of_float (ceil (Queue.peek q +. 60. -. now)))
  else (
    Queue.add now q;
    Allowed (100 - Queue.length q))

let status ~now client =
  match Hashtbl.find_opt clients client with
  | None -> (100, 0)
  | Some q ->
      expire ~now q;
      if Queue.is_empty q then (100, 0)
      else
        let seconds = int_of_float (ceil (Queue.peek q +. 60. -. now)) in
        (100 - Queue.length q, seconds)

let reset client = Hashtbl.remove clients client

let cleanup ~now =
  Hashtbl.filter_map_inplace
    (fun _ q ->
      expire ~now q;
      if Queue.is_empty q then None else Some q)
    clients
