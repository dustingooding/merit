package body Merit.Exact with SPARK_Mode is

   function Shows_Curvature (Given : Problem; L : Matrix; Shift : Factor; Curvature : Big_Real) return Boolean
   is (Curvature <= Real (Given.Slack_Weight)
       and then Curvature <= Real (Shift)
       and then (for all Row in 1 .. Given.Input_Count =>
                   (for all Column in 1 .. Row =>
                      To_Real (Given.Input_Count) * abs Deviation (Given.Hessian, L, Shift, Row, Column)
                      <= Real (Shift) - Curvature)));

   --  The same for one pair of limits.
   procedure Lemma_Wider_Move
     (Value : Big_Real; Multiplier, Lower, Upper : Factor; Move, Wider_Move : Big_Real)
   with
     Global => null,
     Pre    => Move <= Wider_Move and then Moves_Within (Value, Multiplier, Lower, Upper, Move),
     Post   => Moves_Within (Value, Multiplier, Lower, Upper, Wider_Move);

   procedure Lemma_Wider_Move
     (Value : Big_Real; Multiplier, Lower, Upper : Factor; Move, Wider_Move : Big_Real)
   is null;

   procedure Lemma_Wider_Move (Given : Problem; Answer : Solution; Move, Wider_Move : Big_Real) is
   begin
      for Row in 1 .. Given.Row_Count loop
         pragma Assert (Row_Moves_Within (Given, Answer, Row, Move));
         Lemma_Wider_Move
           (Row_Value (Given, Answer, Row),
            Answer.Row_Multipliers (Row),
            Given.Rows (Row).Lower,
            Given.Rows (Row).Upper,
            Move,
            Wider_Move);
         pragma Loop_Invariant (for all Index in 1 .. Row => Row_Moves_Within (Given, Answer, Index, Wider_Move));
      end loop;
   end Lemma_Wider_Move;

   function Meets_Tolerances
     (Given     : Problem;
      Answer    : Solution;
      L         : Matrix;
      Shift     : Factor;
      Curvature : Big_Real;
      Move      : Big_Real;
      Distance  : Big_Real) return Boolean
   is (Curvature > To_Real (0)
       and then Distance >= To_Real (0)
       and then Shows_Curvature (Given, L, Shift, Curvature)
       and then All_Moves_Within (Given, Answer, Move)
       and then Residual_Squared (Given, Answer, Given.Input_Count + Given.Slack_Count)
                <= (Distance * Curvature) * (Distance * Curvature));

end Merit.Exact;
