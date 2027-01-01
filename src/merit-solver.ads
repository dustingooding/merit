with Merit.Arithmetic;     use Merit.Arithmetic;
with Merit.Enclosures;     use Merit.Enclosures;
with Merit.Least_Distance; use Merit.Least_Distance;
with Merit.Member_Lists;
with Merit.Problems;       use Merit.Problems;
with Merit.Working_Factor; use Merit.Working_Factor;
with Merit.Working_Set;    use Merit.Working_Set;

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

   --  The data that the iterations only read
   type Prepared_Problem (Input_Count : Size; Expression_Count : Expression_Size; Row_Count : Size) is record
      Base               : Transformation (Input_Count, Expression_Count);
      Expression_Lengths : Vector (1 .. Expression_Count);  --  The squared lengths of the directions
      Row_Lengths        : Vector (1 .. Row_Count);         --  The same for the rows. Zero: no direction
      Free_Values        : Vector (1 .. Expression_Count);  --  The expressions at the optimum without limits
   end record;

   --  A point, and the memory to calculate it
   type Point_Data
     (Input_Count : Size; Expression_Count : Expression_Size; Slack_Count : Size; Capacity : Capacity_Range)
   is record
      Inputs       : Vector (1 .. Input_Count);
      Values       : Vector (1 .. Expression_Count);
      Slack_Values : Vector (1 .. Slack_Count);
      Multipliers  : Vector (1 .. Capacity);     --  Of the working set, in the units of the problem
      Sums         : Accumulator (Input_Count);
      Slack_Sums   : Accumulator (Slack_Count);
   end record;

   --  Memory for one solve. The content has no meaning for the caller.
   type Workspace
     (Input_Count      : Size;
      Expression_Count : Expression_Size;
      Slack_Count      : Size;
      Row_Count        : Size;
      Constraint_Count : Merit.Member_Lists.Constraint_Size;
      Capacity         : Capacity_Range)
   is record
      Prepared  : Prepared_Problem (Input_Count, Expression_Count, Row_Count);
      Set       : Active_Set (Capacity, Input_Count, Slack_Count, Constraint_Count);
      Point     : Point_Data (Input_Count, Expression_Count, Slack_Count, Capacity);
      Direction : Vector (1 .. Input_Count);  --  Memory for the calculation of a direction
   end record;

   --  True if the multiplier belongs to a limit that exists: a positive one to the upper limit, a negative one to the
   --  lower limit.
   function Selects_Limit (Multiplier, Lower, Upper : Factor) return Boolean
   is ((Multiplier > 0.0 and then Upper < Infinite_Limit)
       or else (Multiplier < 0.0 and then Lower > -Infinite_Limit));

   function Select_Input_Limits (Multipliers, Lower, Upper : Vector) return Boolean
   is (for all Input in Multipliers'Range =>
         Multipliers (Input) = 0.0 or else Selects_Limit (Multipliers (Input), Lower (Input), Upper (Input)))
   with
     Ghost,
     Pre =>
       Lower'First = Multipliers'First
       and then Lower'Last = Multipliers'Last
       and then Upper'First = Multipliers'First
       and then Upper'Last = Multipliers'Last;

   --  A slack has only a lower limit.
   function Select_Slack_Limits (Multipliers : Vector) return Boolean
   is (for all Slack in Multipliers'Range => Multipliers (Slack) <= 0.0)
   with Ghost;

   function Select_Row_Limits (Multipliers : Vector; Rows : Row_Vector) return Boolean
   is (for all Index in Multipliers'Range =>
         Multipliers (Index) = 0.0 or else Selects_Limit (Multipliers (Index), Rows (Index).Lower, Rows (Index).Upper))
   with Ghost, Pre => Rows'First = Multipliers'First and then Rows'Last = Multipliers'Last;

   --  True if each multiplier that is not zero belongs to a limit that exists.
   function Has_Correct_Signs (Given : Problem; Answer : Solution) return Boolean
   is (Select_Input_Limits (Answer.Input_Multipliers, Given.Input_Lower, Given.Input_Upper)
       and then Select_Slack_Limits (Answer.Slack_Multipliers)
       and then Select_Row_Limits (Answer.Row_Multipliers, Given.Rows))
   with Ghost, Pre => Same_Sizes (Given, Answer);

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
       and then (if Status = Invalid_Data
                 then Iterations = 0
                 else
                   Given'Valid_Scalars
                   and then Limits'Valid_Scalars
                   and then Iterations <= Limits.Max_Iterations
                   and then Has_Correct_Signs (Given, Answer));

end Merit.Solver;
