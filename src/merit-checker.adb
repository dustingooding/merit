with Merit.Curvature; use Merit.Curvature;
with Merit.Moves;     use Merit.Moves;
with Merit.Residuals; use Merit.Residuals;

package body Merit.Checker with SPARK_Mode is

   procedure Clear (Work : out Workspace)
   with Global => null;

   procedure Clear (Work : out Workspace) is
   begin
      Clear (Work.Values);
      Clear (Work.Forces);
      Clear (Work.Residuals);
      Clear (Work.Magnitudes);
      Clear (Work.Row_Norms);
      Clear (Work.Inverse_Pivots);
   end Clear;

   --  The check of data that is valid
   procedure Check_Valid
     (Given           : Problem;
      Answer          : Solution;
      Curvature_Claim : Factor;
      Work            : out Workspace;
      L               : out Matrix;
      Finding         : out Measurement)
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer)
       and then Work.Input_Count = Given.Input_Count
       and then Work.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Work.Variable_Count = Given.Input_Count + Given.Slack_Count
       and then L'First (1) = 1
       and then L'First (2) = 1
       and then L'Last (1) = Given.Input_Count
       and then L'Last (2) = Given.Input_Count,
     Post   =>
       (if Finding.Status = Measured
        then
          Exact.Residual_Squared (Given, Answer, Given.Input_Count + Given.Slack_Count)
          <= Real (Finding.Residual_Squared)
          and then Exact.All_Moves_Within (Given, Answer, Real (Finding.Largest_Move))
          and then Exact.Shows_Curvature (Given, L, Curvature_Claim, Real (Finding.Curvature)));

   procedure Check_Valid
     (Given           : Problem;
      Answer          : Solution;
      Curvature_Claim : Factor;
      Work            : out Workspace;
      L               : out Matrix;
      Finding         : out Measurement)
   is
      Residual_Squared : Bound;
      Largest_Move     : Bound := 0.0;
      Curvature        : Bound;
      Values_Fit       : Boolean;
      Residual_Fits    : Boolean;
      Curvature_Fits   : Boolean;
      Limits_Exist     : Boolean := True;
      Result           : Outcome;
   begin
      Evaluate_Expressions (Given, Answer, Work.Values, Values_Fit);
      Measure_Residual
        (Given, Answer, Work.Forces, Work.Residuals, Work.Magnitudes, Residual_Squared, Residual_Fits);
      Measure_Curvature
        (Given, Curvature_Claim, L, Work.Row_Norms, Work.Inverse_Pivots, Curvature, Curvature_Fits);
      if Values_Fit then
         Measure_Moves (Given, Answer, Work.Values, Largest_Move, Limits_Exist);
      end if;
      Result :=
        (if not (Values_Fit and Residual_Fits and Curvature_Fits)
         then Too_Large
         elsif not Limits_Exist
         then Missing_Limit
         else Measured);
      Finding := (Result, Residual_Squared, Largest_Move, Curvature);
   end Check_Valid;

   procedure Check
     (Given           : Problem;
      Answer          : Solution;
      Curvature_Claim : Factor;
      Work            : out Workspace;
      L               : out Matrix;
      Finding         : out Measurement) is
   begin
      if Has_Valid_Numbers (Given) and then Has_Valid_Numbers (Answer) and then Has_Valid_Indexes (Given) then
         Check_Valid (Given, Answer, Curvature_Claim, Work, L, Finding);
      else
         Clear (Work);
         Clear (L);
         Finding := (Invalid_Data, 0.0, 0.0, 0.0);
      end if;
   end Check;

   procedure Lemma_Square_Order (Smaller, Larger : Big_Real)
   with
     Ghost,
     Global => null,
     Pre    => To_Real (0) <= Smaller and then Smaller <= Larger,
     Post   => Smaller * Smaller <= Larger * Larger;

   procedure Lemma_Square_Order (Smaller, Larger : Big_Real) is
   begin
      pragma Assert (Smaller * Smaller <= Smaller * Larger);
      pragma Assert (Smaller * Larger <= Larger * Larger);
   end Lemma_Square_Order;

   function Is_Accepted (Finding : Measurement; Limits : Tolerances) return Boolean is
      Largest_Residual : Enclosure;
   begin
      if not (Limits.Move'Valid and then Limits.Distance'Valid)
        or else Finding.Status /= Measured
        or else Finding.Largest_Move > Limits.Move
        or else Limits.Distance < 0.0
        or else Finding.Curvature <= 0.0
        or else Finding.Curvature > Largest_Factor
      then
         return False;
      end if;
      Largest_Residual := Product (Limits.Distance, Finding.Curvature);
      if Largest_Residual.Low < 0.0 or else Largest_Residual.Low > Largest_Factor then
         return False;
      end if;
      Lemma_Square_Order (Real (Largest_Residual.Low), Real (Limits.Distance) * Real (Finding.Curvature));
      return Finding.Residual_Squared <= Product (Largest_Residual.Low, Largest_Residual.Low).Low;
   end Is_Accepted;

   procedure Verify
     (Given           : Problem;
      Answer          : Solution;
      Curvature_Claim : Factor;
      Limits          : Tolerances;
      Work            : out Workspace;
      L               : out Matrix;
      Finding         : out Measurement;
      Accepted        : out Boolean) is
   begin
      Check (Given, Answer, Curvature_Claim, Work, L, Finding);
      Accepted := Is_Accepted (Finding, Limits);
      if Accepted then
         Exact.Lemma_Wider_Move (Given, Answer, Real (Finding.Largest_Move), Real (Limits.Move));
      end if;
   end Verify;

end Merit.Checker;
