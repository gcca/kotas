let step stack token =
  match (token, stack) with
  | "+", b :: a :: t -> Ok ((a + b) :: t)
  | "-", b :: a :: t -> Ok ((a - b) :: t)
  | "*", b :: a :: t -> Ok ((a * b) :: t)
  | "/", 0 :: _ :: _ -> Error "0-div"
  | "/", b :: a :: t -> Ok ((a / b) :: t)
  | ("+" | "-" | "*" | "/"), _ -> Error "missing op"
  | _ -> (
      match int_of_string_opt token with
      | Some n -> Ok (n :: stack)
      | None -> Error "invalid token")

let eval input =
  let tokens = String.split_on_char ' ' input |> List.filter (( <> ) "") in

  let rec loop stack = function
    | [] -> (
        match stack with
        | [ result ] -> Ok result
        | _ -> Error "expected one result")
    | token :: rest -> (
        match step stack token with
        | Ok next -> loop next rest
        | Error msg -> Error msg)
  in

  loop [] tokens
