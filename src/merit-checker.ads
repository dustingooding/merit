with SPARK.Big_Reals;  use SPARK.Big_Reals;
with Merit.Enclosures; use Merit.Enclosures;
with Merit.Exact;
with Merit.Problems;   use Merit.Problems;

--  Measures how far a solution is from the optimum. The solution can come from any solver. docs/theory.md shows what
--  the measured values mean.

package Merit.Checker with SPARK_Mode is

   type Outcome is
     (Measured,
      Invalid_Data,   --  A number or an index is not valid.
      Missing_Limit,  --  A multiplier belongs to a limit that does not exist.
      Too_Large);     --  An intermediate value is too large for the arithmetic.

   --  The numbers have a meaning only if the outcome is Measured.
   type Measurement is record
      Status           : Outcome;
      Residual_Squared : Bound;  --  At least |r|²
      Largest_Move     : Bound;  --  At least m
      Curvature        : Bound;  --  At most the smallest eigenvalue of the Hessian. It can be negative.
   end record;

   subtype Expression_Size is Integer range 0 .. 2 * Largest_Size;

   --  Memory for one check. The content has no meaning for the caller.
   type Workspace (Input_Count : Size; Expression_Count, Variable_Count : Expression_Size) is record
      Values         : Small_Enclosure_Vector (1 .. Expression_Count);
      Forces         : Enclosure_Vector (1 .. Expression_Count);
      Residuals      : Enclosure_Vector (1 .. Variable_Count);
      Magnitudes     : Vector (1 .. Variable_Count);
      Row_Norms      : Enclosure_Vector (1 .. Input_Count);
      Inverse_Pivots : Vector (1 .. Input_Count);
   end record;

   --  Curvature_Claim is a number that the caller expects to be below the smallest eigenvalue of the Hessian of the
   --  inputs, for example half of the smallest weight on its diagonal. The check does not trust it.
   --
   --  Given and Answer can contain any bits. L is the evidence for the curvature: docs/theory.md describes it.
   procedure Check
     (Given           : Problem;
      Answer          : Solution;
      Curvature_Claim : Factor;
      Work            : out Workspace;
      L               : out Matrix;
      Finding         : out Measurement)
   with
     Global              => null,
     Potentially_Invalid => (Given, Answer),
     Pre                 =>
       Same_Sizes (Given, Answer)
       and then Work.Input_Count = Given.Input_Count
       and then Work.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Work.Variable_Count = Given.Input_Count + Given.Slack_Count
       and then L'First (1) = 1
       and then L'First (2) = 1
       and then L'Last (1) = Given.Input_Count
       and then L'Last (2) = Given.Input_Count,
     Post                =>
       (if Finding.Status = Measured
        then
          Given'Valid_Scalars
          and then Answer'Valid_Scalars
          and then Exact.Is_Consistent (Given, Answer)
          and then Exact.Residual_Squared (Given, Answer, Given.Input_Count + Given.Slack_Count)
                   <= Real (Finding.Residual_Squared)
          and then Exact.All_Moves_Within (Given, Answer, Real (Finding.Largest_Move))
          and then Exact.Shows_Curvature (Given, L, Curvature_Claim, Real (Finding.Curvature)));

   --  Tolerances for the largest move of a limit, and for the distance |r| / curvature. docs/theory.md shows what they
   --  mean.
   type Tolerances is record
      Move     : Factor;
      Distance : Factor;
   end record;

   --  Compares a measurement with the tolerances. Limits can contain any bits.
   function Is_Accepted (Finding : Measurement; Limits : Tolerances) return Boolean
   with
     Global              => null,
     Potentially_Invalid => Limits,
     Post                =>
       (if Is_Accepted'Result
        then
          Limits'Valid_Scalars
          and then Finding.Status = Measured
          and then Finding.Curvature > 0.0
          and then Limits.Distance >= 0.0
          and then Real (Finding.Largest_Move) <= Real (Limits.Move)
          and then Real (Finding.Residual_Squared)
                   <= (Real (Limits.Distance) * Real (Finding.Curvature))
                      * (Real (Limits.Distance) * Real (Finding.Curvature)));

   --  Measures the solution and compares it with the tolerances. If Accepted is True, then the exact values meet the
   --  tolerances. If it is False, then Finding contains the reason.
   --
   --  Given, Answer and Limits can contain any bits. The other parameters are as in Check.
   procedure Verify
     (Given           : Problem;
      Answer          : Solution;
      Curvature_Claim : Factor;
      Limits          : Tolerances;
      Work            : out Workspace;
      L               : out Matrix;
      Finding         : out Measurement;
      Accepted        : out Boolean)
   with
     Global              => null,
     Potentially_Invalid => (Given, Answer, Limits),
     Pre                 =>
       Same_Sizes (Given, Answer)
       and then Work.Input_Count = Given.Input_Count
       and then Work.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Work.Variable_Count = Given.Input_Count + Given.Slack_Count
       and then L'First (1) = 1
       and then L'First (2) = 1
       and then L'Last (1) = Given.Input_Count
       and then L'Last (2) = Given.Input_Count,
     Post                =>
       (if Accepted
        then
          Given'Valid_Scalars
          and then Answer'Valid_Scalars
          and then Limits'Valid_Scalars
          and then Exact.Is_Consistent (Given, Answer)
          and then Exact.Meets_Tolerances
                     (Given,
                      Answer,
                      L,
                      Curvature_Claim,
                      Curvature => Real (Finding.Curvature),
                      Move      => Real (Limits.Move),
                      Distance  => Real (Limits.Distance)));

end Merit.Checker;
