with Checks; use Checks;

package body Solving is

   use type Merit.Checker.Outcome;
   use type Merit.Solver.Outcome;

   function Cold_Start (Given : Problem) return Solution
   is (Input_Count       => Given.Input_Count,
       Slack_Count       => Given.Slack_Count,
       Row_Count         => Given.Row_Count,
       Inputs            => [others => 0.0],
       Slacks            => [others => 0.0],
       Input_Multipliers => [others => 0.0],
       Slack_Multipliers => [others => 0.0],
       Row_Multipliers   => [others => 0.0]);

   procedure Solve
     (Given      : Problem;
      Answer     : in out Solution;
      Result     : out Outcome_Report;
      Limits     : Merit.Solver.Solver_Limits := Default_Limits;
      Claim      : Factor := Default_Claim;
      Tolerances : Merit.Checker.Tolerances := Default_Tolerances)
   is
      Solver_Work  : Merit.Solver.Workspace
        (Input_Count      => Given.Input_Count,
         Expression_Count => Given.Input_Count + Given.Form_Count,
         Slack_Count      => Given.Slack_Count,
         Row_Count        => Given.Row_Count,
         Constraint_Count => Given.Input_Count + Given.Slack_Count + Given.Row_Count,
         Capacity         => Given.Input_Count + Given.Slack_Count + 1);
      Checker_Work : Merit.Checker.Workspace
        (Input_Count      => Given.Input_Count,
         Expression_Count => Given.Input_Count + Given.Form_Count,
         Variable_Count   => Given.Input_Count + Given.Slack_Count);
      L            : Matrix (1 .. Given.Input_Count, 1 .. Given.Input_Count);
   begin
      Merit.Solver.Solve (Given, Limits, Answer, Solver_Work, Result.Iterations, Result.Status);
      Check (Has_Valid_Numbers (Answer), "each number of the answer is valid");
      Check
        (Result.Status = Merit.Solver.Invalid_Data or else Result.Iterations <= Limits.Max_Iterations,
         "the solver obeys the iteration limit");
      Merit.Checker.Verify
        (Given, Answer, Claim, Tolerances, Checker_Work, L, Result.Finding, Result.Accepted);
      Check (Result.Finding.Status /= Merit.Checker.Missing_Limit, "each multiplier belongs to a limit that exists");
   end Solve;

end Solving;
