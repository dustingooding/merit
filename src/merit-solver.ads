with Merit.Arithmetic;     use Merit.Arithmetic;
with Merit.Enclosures;     use Merit.Enclosures;
with Merit.Least_Distance; use Merit.Least_Distance;
with Merit.Problems;       use Merit.Problems;
with Merit.Working_Factor; use Merit.Working_Factor;

--  Solves the quadratic program with a dual active-set method. docs/solver.md describes the method.
--
--  The status is the opinion of the solver, not a proof. Give each solution to Merit.Checker.

package Merit.Solver with SPARK_Mode is

   type Outcome is
     (Solved,
      Iteration_Limit,  --  The solver stopped after Max_Iterations.
      Infeasible,       --  The limits contradict each other.
      Not_Convex,       --  The Hessian is not positive definite, or the slack weight is not more than zero.
      Invalid_Data,     --  A number or an index in the problem or in the limits of the solver is not valid.
      Too_Large);       --  An intermediate value is too large for the arithmetic.

   type Solver_Limits is record
      Max_Iterations : Natural;
      Violation      : Factor;  --  The largest violation of a limit that the solver leaves. Not negative.
   end record;

   --  The limits have numbers in the order inputs, slacks, rows.
   subtype Constraint_Size is Integer range 0 .. 3 * Largest_Size;

   type Constraint_Vector is array (Positive range <>) of Constraint_Size;

   type Side is (None, Lower, Upper);
   type Side_Vector is array (Positive range <>) of Side;

   --  A limit in the working set. Its direction has the length one.
   type Member is record
      Constraint        : Constraint_Size;
      Slack             : Size;    --  Zero if the limit does not use a slack.
      Slack_Coefficient : Factor;  --  The slack part of the direction
      Width             : Size;    --  The elements after the width of the direction are zero.
      Distance          : Factor;  --  The distance of the limit from the optimum without limits. It has a sign.
      Scale             : Factor;  --  The reciprocal of the length of the row
   end record;
   type Member_Vector is array (Positive range <>) of Member;

   subtype Slot is Integer range 0 .. Capacity_Range'Last;
   type Slot_Vector is array (Positive range <>) of Slot;

   --  Memory for one solve. The content has no meaning for the caller.
   type Workspace
     (Input_Count      : Size;
      Expression_Count : Expression_Size;
      Slack_Count      : Size;
      Row_Count        : Size;
      Constraint_Count : Constraint_Size;
      Capacity         : Capacity_Range)
   is record
      Base               : Transformation (Input_Count, Expression_Count);
      Expression_Lengths : Vector (1 .. Expression_Count);  --  The squared lengths of the directions
      Row_Lengths        : Vector (1 .. Row_Count);         --  The same for the rows. Zero: no direction

      --  The values of the expressions and the slacks, at the optimum without limits and at the last point
      Free_Values  : Vector (1 .. Expression_Count);
      Values       : Vector (1 .. Expression_Count);
      Slack_Values : Vector (1 .. Slack_Count);

      --  The working set. Slots gives the row of Members and Directions for each position.
      Sides       : Side_Vector (1 .. Constraint_Count);
      Factors     : Factorization (Capacity);
      Slots       : Slot_Vector (1 .. Capacity);
      Members     : Member_Vector (1 .. Capacity);
      Directions  : Matrix (1 .. Capacity, 1 .. Input_Count);
      Multipliers : Vector (1 .. Capacity);  --  In the order of the positions
      Targets     : Vector (1 .. Capacity);
      Distances   : Vector (1 .. Capacity);
      Forward     : Vector (1 .. Capacity);  --  The solution of L Forward = -Distances

      --  The last complete point. Answer has its inputs and slacks.
      Complete_Count       : Term_Count;
      Complete_Constraints : Constraint_Vector (1 .. Capacity);
      Complete_Multipliers : Vector (1 .. Capacity);

      --  Memory for the calculation of vectors
      Point      : Vector (1 .. Input_Count);
      Direction  : Vector (1 .. Input_Count);
      Products   : Vector (1 .. Capacity);
      Sums       : Total_Vector (1 .. Capacity);
      Slack_Sums : Total_Vector (1 .. Slack_Count);
   end record;

   --  Before the call, the multipliers in Answer are the start. Zeros give a cold start, and the multipliers of a
   --  similar problem give a warm start. The inputs and the slacks have no effect. After the call, Answer is the last
   --  complete point with its multipliers: it meets the optimality condition, but it can violate limits.
   --
   --  Given, Limits and Answer can contain any bits.
   procedure Solve
     (Given      : Problem;
      Limits     : Solver_Limits;
      Answer     : in out Solution;
      Work       : out Workspace;
      Iterations : out Natural;
      Status     : out Outcome)
   with
     Global              => null,
     Potentially_Invalid => (Given, Limits, Answer),
     Pre                 =>
       Same_Sizes (Given, Answer)
       and then Work.Input_Count = Given.Input_Count
       and then Work.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Work.Slack_Count = Given.Slack_Count
       and then Work.Row_Count = Given.Row_Count
       and then Work.Constraint_Count = Given.Input_Count + Given.Slack_Count + Given.Row_Count
       and then Work.Capacity = Given.Input_Count + Given.Slack_Count + 1,
     Post                =>
       Answer'Valid_Scalars
       and then (if Status /= Invalid_Data then Iterations <= Limits.Max_Iterations else Iterations = 0);

end Merit.Solver;
