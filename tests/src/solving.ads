with Merit.Checker;
with Merit.Enclosures; use Merit.Enclosures;
with Merit.Problems;   use Merit.Problems;
with Merit.Solver;

--  Solves a problem and gives the solution to the checker.

package Solving is

   type Outcome_Report is record
      Status     : Merit.Solver.Outcome;
      Iterations : Natural;
      Finding    : Merit.Checker.Measurement;
      Accepted   : Boolean;
   end record;

   Default_Limits     : constant Merit.Solver.Solver_Limits := (Max_Iterations => 1000, Violation => 1.0E-7);
   Default_Tolerances : constant Merit.Checker.Tolerances := (Move => 1.0E-5, Distance => 1.0E-6);
   Default_Claim      : constant := 0.05;

   function Cold_Start (Given : Problem) return Solution;

   --  Answer is the start, then the result. This also checks the properties that each result has.
   procedure Solve
     (Given      : Problem;
      Answer     : in out Solution;
      Result     : out Outcome_Report;
      Limits     : Merit.Solver.Solver_Limits := Default_Limits;
      Claim      : Factor := Default_Claim;
      Tolerances : Merit.Checker.Tolerances := Default_Tolerances);

end Solving;
