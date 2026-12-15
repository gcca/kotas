open Alcotest

let test token stack expected =
  test_case token `Quick (fun () ->
      check (result (list int) string) "stack" (Ok expected)
        (Calc.step stack token))

let () =
  run "Calc" [
    "step", [
      test "3" [2] [3; 2];
      test "+" [3; 2] [5];
      test "-" [3; 8; 1] [5; 1];
    ];

    "eval", [
      test_case "multiple operations" `Quick (fun () ->
          check (result int string) "result"
            (Ok 7)  (Calc.eval "10 5 - 2 +"));
            
      test_case "multiplication" `Quick (fun () ->
          check (result int string) "result" (Ok 20) (Calc.eval "2 3 + 4 *"));

      test_case "division by zero" `Quick (fun () ->
        check (result  int string) "error"
          (Error "0-div") (Calc.eval "10 0 /"));
    ]
  ]
