package body Merit.Least_Distance with SPARK_Mode is

   --  A pivot below this part of its diagonal element is only rounding error.
   Relative_Pivot : constant := 1.0E-14;
   Smallest_Pivot : constant := 2.0 ** (-180);

   procedure Clear (Items : out Size_Vector) is
   begin
      for Index in Items'Range loop
         Items (Index) := 0;
         pragma Loop_Invariant
           (for all Earlier in Items'First .. Index => Items (Earlier)'Initialized and then Items (Earlier) = 0);
      end loop;
   end Clear;

   procedure Clear (Item : out Transformation) is
   begin
      Clear (Item.Directions);
      Clear (Item.Widths);
      Clear (Item.Shift);
      Item.Slack_Shift := 0.0;
      Item.Slack_Distance := 0.0;
   end Clear;

   --  Stores the first Count sums, times Scale, as a row.
   procedure Store_Row
     (Target : in out Matrix;
      Row    : Positive;
      Sums   : Accumulator;
      Scale  : Factor;
      Count  : Term_Count;
      Fits   : in out Boolean)
   with
     Global => null,
     Pre    =>
       Row in Target'Range (1)
       and then Target'First (2) = 1
       and then Count <= Target'Last (2)
       and then Count <= Sums.Capacity
   is
      Value : Long_Float;
   begin
      for Column in 1 .. Count loop
         Value := Sums.Values (Column) * Scale;
         Fits := Fits and then Is_Factor (Value);
         Target (Row, Column) := Clamped (Value);
      end loop;
   end Store_Row;

   --  Calculates the lower triangular matrix R with H = R' R, from the last row to the first. It puts R into the rows
   --  of the inputs, but with the reciprocals of the diagonal elements.
   procedure Factorize
     (Hessian : Matrix; Directions : in out Matrix; Sums : in out Accumulator; Status : out Outcome)
   with
     Global => null,
     Pre    =>
       Hessian'First (1) = 1
       and then Hessian'First (2) = 1
       and then Hessian'Last (1) = Hessian'Last (2)
       and then Hessian'Last (1) <= Largest_Size
       and then Directions'First (1) = 1
       and then Directions'First (2) = 1
       and then Directions'Last (1) >= Hessian'Last (1)
       and then Directions'Last (2) = Hessian'Last (2)
       and then Sums.Capacity >= Hessian'Last (1)
   is
      Pivot      : Total;
      Reciprocal : Long_Float;
      Fits       : Boolean := True;
   begin
      for Row in reverse Hessian'Range (1) loop
         Start (Sums, Row);
         for Column in 1 .. Row loop
            pragma Loop_Invariant (Is_Consistent (Sums) and then Sums.Last = Row and then Sums.Terms = 1);
            Set (Sums, Column, Hessian (Row, Column));
         end loop;
         for Later in Row + 1 .. Hessian'Last (1) loop
            pragma Loop_Invariant (Is_Consistent (Sums) and then Sums.Last = Row and then Sums.Terms <= Later - Row);
            if Directions (Later, Row) /= 0.0 then
               Add_Row (Sums, -Directions (Later, Row), Directions, Later, Row);
            end if;
         end loop;
         Pivot := Sums.Values (Row);
         if Pivot <= Smallest_Pivot or else Pivot <= Relative_Pivot * Hessian (Row, Row) then
            Status := Not_Convex;
            return;
         end if;
         Reciprocal := Square_Root (Pivot) / Pivot;
         if Reciprocal > Largest_Factor or else Reciprocal <= 0.0 then
            Status := Too_Large;
            return;
         end if;
         Store_Row (Directions, Row, Sums, Reciprocal, Row - 1, Fits);
         if not Fits then
            Status := Too_Large;
            return;
         end if;
         Directions (Row, Row) := Reciprocal;
      end loop;
      Status := Transformed;
   end Factorize;

   --  Replaces the result of Factorize by the inverse of R.
   procedure Invert (Directions : in out Matrix; Sums : in out Accumulator; Input_Count : Size; Fits : in out Boolean)
   with
     Global => null,
     Pre    =>
       Directions'First (1) = 1
       and then Directions'First (2) = 1
       and then Directions'Last (1) >= Input_Count
       and then Directions'Last (2) = Input_Count
       and then Sums.Capacity >= Input_Count
   is
   begin
      for Row in 1 .. Input_Count loop
         Start (Sums, Row - 1);
         for Earlier in 1 .. Row - 1 loop
            pragma Loop_Invariant (Is_Consistent (Sums) and then Sums.Last = Row - 1 and then Sums.Terms <= Earlier);
            if Directions (Row, Earlier) /= 0.0 then
               Add_Row (Sums, -Directions (Row, Earlier), Directions, Earlier, Earlier);
            end if;
         end loop;
         Store_Row (Directions, Row, Sums, Directions (Row, Row), Row - 1, Fits);
      end loop;
   end Invert;

   function Width_Of (Forms : Matrix; Form : Positive) return Size
   with
     Global => null,
     Pre    => Form in Forms'Range (1) and then Forms'First (2) = 1 and then Forms'Last (2) in Size,
     Post   => Width_Of'Result <= Forms'Last (2)
   is
   begin
      for Column in reverse Forms'Range (2) loop
         if Forms (Form, Column) /= 0.0 then
            return Column;
         end if;
      end loop;
      return 0;
   end Width_Of;

   --  Calculates the directions of the forms, and puts them after the directions of the inputs.
   procedure Transform_Forms
     (Forms       : Matrix;
      Input_Count : Size;
      Directions  : in out Matrix;
      Widths      : in out Size_Vector;
      Sums        : in out Accumulator;
      Fits        : in out Boolean)
   with
     Global => null,
     Pre    =>
       Forms'First (1) = 1
       and then Forms'First (2) = 1
       and then Forms'Last (1) in Size
       and then Forms'Last (2) = Input_Count
       and then Directions'First (1) = 1
       and then Directions'First (2) = 1
       and then Directions'Last (1) = Input_Count + Forms'Last (1)
       and then Directions'Last (2) = Input_Count
       and then Widths'First = 1
       and then Widths'Last = Directions'Last (1)
       and then Sums.Capacity >= Input_Count
       and then (for all Width of Widths => Width <= Input_Count),
     Post   => (for all Width of Widths => Width <= Input_Count)
   is
      Width : Size;
   begin
      for Form in Forms'Range (1) loop
         Width := Width_Of (Forms, Form);
         Start (Sums, Width);
         for Input in 1 .. Width loop
            pragma Loop_Invariant (Is_Consistent (Sums) and then Sums.Last = Width and then Sums.Terms <= Input);
            if Forms (Form, Input) /= 0.0 then
               Add_Row (Sums, Forms (Form, Input), Directions, Input, Input);
            end if;
         end loop;
         Store_Row (Directions, Input_Count + Form, Sums, 1.0, Width, Fits);
         Widths (Input_Count + Form) := Width;
         pragma Loop_Invariant (for all Item of Widths => Item <= Input_Count);
      end loop;
   end Transform_Forms;

   --  Calculates the product of the gradient and the directions of the inputs.
   procedure Transform_Gradient
     (Gradient : Vector; Directions : Matrix; Shift : in out Vector; Sums : in out Accumulator; Fits : in out Boolean)
   with
     Global => null,
     Pre    =>
       Gradient'First = 1
       and then Gradient'Last in Size
       and then Directions'First (1) = 1
       and then Directions'First (2) = 1
       and then Directions'Last (1) >= Gradient'Last
       and then Directions'Last (2) = Gradient'Last
       and then Shift'First = 1
       and then Shift'Last = Gradient'Last
       and then Sums.Capacity >= Gradient'Last
   is
   begin
      Start (Sums, Gradient'Last);
      for Input in Gradient'Range loop
         pragma Loop_Invariant (Is_Consistent (Sums) and then Sums.Last = Gradient'Last and then Sums.Terms = Input);
         Add_Row (Sums, Gradient (Input), Directions, Input, Input);
      end loop;
      for Input in Gradient'Range loop
         Fits := Fits and then Is_Factor (Sums.Values (Input));
         Shift (Input) := Clamped (Sums.Values (Input));
      end loop;
   end Transform_Gradient;

   --  Calculates the components of a transformation. Each of them is a parameter of its own for the provers.
   procedure Transform_Parts
     (Given      : Problem;
      Directions : in out Matrix;
      Widths     : in out Size_Vector;
      Shift      : in out Vector;
      Sums       : in out Accumulator;
      Status     : out Outcome)
   with
     Global => null,
     Pre    =>
       Directions'First (1) = 1
       and then Directions'First (2) = 1
       and then Directions'Last (1) = Given.Input_Count + Given.Form_Count
       and then Directions'Last (2) = Given.Input_Count
       and then Widths'First = 1
       and then Widths'Last = Directions'Last (1)
       and then Shift'First = 1
       and then Shift'Last = Given.Input_Count
       and then Sums.Capacity >= Given.Input_Count
       and then (for all Width of Widths => Width <= Given.Input_Count),
     Post   => (for all Width of Widths => Width <= Given.Input_Count)
   is
      Fits : Boolean := True;
   begin
      Factorize (Given.Hessian, Directions, Sums, Status);
      if Status /= Transformed then
         return;
      end if;
      Invert (Directions, Sums, Given.Input_Count, Fits);
      for Input in 1 .. Given.Input_Count loop
         Widths (Input) := Input;
         pragma Loop_Invariant (for all Width of Widths => Width <= Given.Input_Count);
      end loop;
      Transform_Forms (Given.Forms, Given.Input_Count, Directions, Widths, Sums, Fits);
      Transform_Gradient (Given.Gradient, Directions, Shift, Sums, Fits);
      if not Fits then
         Status := Too_Large;
      end if;
   end Transform_Parts;

   procedure Transform
     (Given : Problem; Result : in out Transformation; Sums : in out Accumulator; Status : out Outcome) is
   begin
      if Given.Slack_Weight <= Smallest_Pivot then
         Status := Not_Convex;
         return;
      end if;
      Result.Slack_Shift := Square_Root (Given.Slack_Weight);
      Result.Slack_Distance := Clamped (Result.Slack_Shift / Given.Slack_Weight);
      Transform_Parts (Given, Result.Directions, Result.Widths, Result.Shift, Sums, Status);
   end Transform;

end Merit.Least_Distance;
