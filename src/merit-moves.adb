with SPARK.Big_Reals; use SPARK.Big_Reals;

package body Merit.Moves with SPARK_Mode is

   --  At least a value and three more terms.
   Largest_Value : constant := 2.0 ** 264;

   --  Increases Move to at least the moves of a pair of limits, for each value in the enclosure.
   procedure Include_Limits
     (Value        : Enclosure;
      Multiplier   : Factor;
      Lower, Upper : Factor;
      Move         : in out Bound;
      Limits_Exist : in out Boolean)
   with
     Global => null,
     Pre    => Is_Within (Value, Real (Largest_Value)),
     Post   =>
       Real (Move) >= Real (Move'Old)
       and then (if Limits_Exist
                 then
                   Limits_Exist'Old
                   and then Exact.Moves_Within (Real (Value.Low), Multiplier, Lower, Upper, Real (Move))
                   and then Exact.Moves_Within (Real (Value.High), Multiplier, Lower, Upper, Real (Move)));

   procedure Include_Limits
     (Value        : Enclosure;
      Multiplier   : Factor;
      Lower, Upper : Factor;
      Move         : in out Bound;
      Limits_Exist : in out Boolean)
   is
      Difference : Enclosure;

      procedure Include (Candidate : Bound)
      with
        Global => (In_Out => Move),
        Post   => Real (Move) >= Real (Move'Old) and then Real (Move) >= Real (Candidate);

      procedure Include (Candidate : Bound) is
      begin
         if Candidate > Move then
            Move := Candidate;
         end if;
      end Include;
   begin
      if Upper < Infinite_Limit then
         Difference := Value + Exactly (-Upper);
         Include (Difference.High);
         if Multiplier > 0.0 then
            Include (-Difference.Low);
         end if;
      elsif Multiplier > 0.0 then
         Limits_Exist := False;
      end if;
      pragma Assert
        (if Limits_Exist
           then
             (if Upper < Infinite_Limit then Real (Value.High) - Real (Upper) <= Real (Move))
             and then (if Multiplier > 0.0 then Real (Upper) - Real (Value.Low) <= Real (Move)));
      if Lower > -Infinite_Limit then
         Difference := Value + Exactly (-Lower);
         Include (-Difference.Low);
         if Multiplier < 0.0 then
            Include (Difference.High);
         end if;
      elsif Multiplier < 0.0 then
         Limits_Exist := False;
      end if;
   end Include_Limits;

   function Row_Value
     (Given : Problem; Answer : Solution; Values : Small_Enclosure_Vector; Index : Positive) return Enclosure
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer)
       and then Values'First = 1
       and then Values'Last = Given.Input_Count + Given.Form_Count
       and then Contain_Expressions (Given, Answer, Values)
       and then Index <= Given.Row_Count,
     Post   =>
       Contains (Row_Value'Result, Exact.Row_Value (Given, Answer, Index))
       and then Is_Within (Row_Value'Result, Real (Largest_Value));

   function Row_Value
     (Given : Problem; Answer : Solution; Values : Small_Enclosure_Vector; Index : Positive) return Enclosure
   is
      Item  : Row renames Given.Rows (Index);
      Total : Enclosure := Product (Item.First_Coefficient, Values (Item.First + 1));
   begin
      Lemma_Product_Contains
        (Item.First_Coefficient, Values (Item.First + 1), Exact.Expression (Given, Answer, Item.First));
      if Item.Second /= No_Index then
         Total := Total + Product (Item.Second_Coefficient, Values (Item.Second + 1));
         Lemma_Product_Contains
           (Item.Second_Coefficient, Values (Item.Second + 1), Exact.Expression (Given, Answer, Item.Second));
      end if;
      if Item.Slack /= No_Index then
         Total := Total + Product (Item.Slack_Coefficient, Answer.Slacks (Item.Slack + 1));
      end if;
      return Total;
   end Row_Value;

   procedure Measure_Moves
     (Given        : Problem;
      Answer       : Solution;
      Values       : Small_Enclosure_Vector;
      Move         : out Bound;
      Limits_Exist : out Boolean) is
   begin
      Move := 0.0;
      Limits_Exist := True;
      for Input in 1 .. Given.Input_Count loop
         Include_Limits
           (Exactly (Answer.Inputs (Input)),
            Answer.Input_Multipliers (Input),
            Given.Input_Lower (Input),
            Given.Input_Upper (Input),
            Move,
            Limits_Exist);
         pragma Loop_Invariant (Move >= 0.0);
         pragma Loop_Invariant
           (if Limits_Exist
              then (for all Index in 1 .. Input => Exact.Input_Moves_Within (Given, Answer, Index, Real (Move))));
      end loop;
      for Slack in 1 .. Given.Slack_Count loop
         Include_Limits
           (Exactly (Answer.Slacks (Slack)), Answer.Slack_Multipliers (Slack), 0.0, Infinite_Limit, Move, Limits_Exist);
         pragma Loop_Invariant (Real (Move) >= Real (Move'Loop_Entry));
         pragma Loop_Invariant (if Limits_Exist then Limits_Exist'Loop_Entry);
         pragma Loop_Invariant
           (if Limits_Exist
              then (for all Index in 1 .. Slack => Exact.Slack_Moves_Within (Given, Answer, Index, Real (Move))));
      end loop;
      for Index in 1 .. Given.Row_Count loop
         Include_Limits
           (Row_Value (Given, Answer, Values, Index),
            Answer.Row_Multipliers (Index),
            Given.Rows (Index).Lower,
            Given.Rows (Index).Upper,
            Move,
            Limits_Exist);
         pragma Loop_Invariant (Real (Move) >= Real (Move'Loop_Entry));
         pragma Loop_Invariant (if Limits_Exist then Limits_Exist'Loop_Entry);
         pragma Loop_Invariant
           (if Limits_Exist
              then (for all Row in 1 .. Index => Exact.Row_Moves_Within (Given, Answer, Row, Real (Move))));
      end loop;
   end Measure_Moves;

end Merit.Moves;
