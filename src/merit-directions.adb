with Merit.Arithmetic; use Merit.Arithmetic;

package body Merit.Directions with SPARK_Mode is

   --  A row with a smaller squared length has no direction. The second value is relative to the parts of the row.
   Smallest_Length          : constant := 2.0 ** (-100);
   Smallest_Relative_Length : constant := 1.0E-24;

   --  Below this value, the squared length of a row from scalar products has lost too many digits.
   Cancellation : constant := 1.0E-4;

   --  The parts of a squared length. A sum of a few parts does not overflow.
   subtype Length_Part is Long_Float range -2.0 ** 440 .. 2.0 ** 440;
   subtype Length_Sum is Long_Float range -2.0 ** 445 .. 2.0 ** 445;
   subtype Complete_Length is Long_Float range -2.0 ** 450 .. 2.0 ** 450;

   function Scaled_Square (Coefficient, Squared_Length : Factor) return Length_Part
   is (Coefficient * Coefficient * Squared_Length);

   function Cross_Part (First, Second : Factor; Product : Total) return Length_Part
   is (2.0 * (First * Second) * Product);

   function Square (Value : Row_Value) return Length_Part
   is (Value * Value);

   procedure Combine
     (Item      : Row;
      Base      : Transformation;
      Direction : in out Vector;
      Width     : out Size;
      Fits      : in out Boolean)
   is
      Value : Long_Float;
   begin
      Width := Base.Widths (Item.First + 1);
      if Item.Second /= No_Index then
         Width := Size'Max (Width, Base.Widths (Item.Second + 1));
      end if;
      for Column in 1 .. Width loop
         Value := Item.First_Coefficient * Base.Directions (Item.First + 1, Column);
         if Item.Second /= No_Index then
            Value := Value + Item.Second_Coefficient * Base.Directions (Item.Second + 1, Column);
         end if;
         Fits := Fits and then Is_Factor (Value);
         Direction (Column) := Clamped (Value);
      end loop;
   end Combine;

   procedure Measure_Expressions
     (Base : Transformation; Lengths : in out Vector; Direction : in out Vector; Fits : in out Boolean)
   is
      Length : Total;
   begin
      for Expression in 1 .. Base.Expression_Count loop
         for Column in 1 .. Base.Widths (Expression) loop
            Direction (Column) := Base.Directions (Expression, Column);
         end loop;
         Length := Row_Product (Base.Directions, Expression, Direction, Base.Widths (Expression));
         Fits := Fits and then Is_Factor (Length);
         Lengths (Expression) := Clamped (Length);
      end loop;
   end Measure_Expressions;

   procedure Measure_Rows
     (Given       : Problem;
      Base        : Transformation;
      Expressions : Vector;
      Lengths     : in out Vector;
      Direction   : in out Vector;
      Fits        : in out Boolean)
   is
      --  The scalar product of the expressions of the row before. Many rows use the same expressions.
      First         : Integer := No_Index;
      Second        : Integer := No_Index;
      Cross_Product : Total := 0.0;

      Width      : Size;
      Parts      : Length_Sum;       --  The sum of the squared parts, without the slack
      Slack_Part : Length_Part;
      Length     : Length_Sum;       --  Without the slack
      Complete   : Complete_Length;
   begin
      for Index in 1 .. Given.Row_Count loop
         declare
            Item : Row renames Given.Rows (Index);
         begin
            Parts := Scaled_Square (Item.First_Coefficient, Expressions (Item.First + 1));
            Length := Parts;
            if Item.Second /= No_Index then
               if Item.First /= First or else Item.Second /= Second then
                  First := Item.First;
                  Second := Item.Second;
                  Width := Size'Min (Base.Widths (First + 1), Base.Widths (Second + 1));
                  for Column in 1 .. Width loop
                     Direction (Column) := Base.Directions (Second + 1, Column);
                  end loop;
                  Cross_Product := Row_Product (Base.Directions, First + 1, Direction, Width);
               end if;
               Parts := Parts + Scaled_Square (Item.Second_Coefficient, Expressions (Second + 1));
               Length := Parts + Cross_Part (Item.First_Coefficient, Item.Second_Coefficient, Cross_Product);
               if Length < Cancellation * Parts then
                  Combine (Item, Base, Direction, Width, Fits);
                  Length := Squared_Length (Direction, Width);
               end if;
            end if;
            Slack_Part := 0.0;
            if Item.Slack /= No_Index then
               Slack_Part := Square (Item.Slack_Coefficient * Base.Slack_Distance);
            end if;
            Complete := Length + Slack_Part;
            if Complete <= Smallest_Length or else Complete <= Smallest_Relative_Length * (Parts + Slack_Part) then
               Complete := 0.0;
            end if;
            Fits := Fits and then Is_Factor (Complete);
            Lengths (Index) := Clamped (Complete);
         end;
      end loop;
   end Measure_Rows;

   procedure Evaluate_Expressions (Base : Transformation; Point : Vector; Values : in out Vector; Fits : in out Boolean)
   is
      Value : Total;
   begin
      for Expression in 1 .. Base.Expression_Count loop
         Value := Row_Product (Base.Directions, Expression, Point, Base.Widths (Expression));
         Fits := Fits and then Is_Factor (Value);
         Values (Expression) := Clamped (Value);
      end loop;
   end Evaluate_Expressions;

   function Complete_Value (Item : Row; Values : Vector; Slack_Value : Factor) return Row_Value is
      subtype Partial_Value is Long_Float range -2.0 ** 203 .. 2.0 ** 203;
      Value : Partial_Value := Item.First_Coefficient * Values (Item.First + 1);
   begin
      if Item.Second /= No_Index then
         Value := Value + Item.Second_Coefficient * Values (Item.Second + 1);
      end if;
      return (if Item.Slack = No_Index then Value else Value + Item.Slack_Coefficient * Slack_Value);
   end Complete_Value;

end Merit.Directions;
