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

   procedure Set_Zero (Sums : in out Total_Vector; Count : Term_Count)
   with Global => null, Pre => Sums'First = 1 and then Count <= Sums'Last
   is
   begin
      for Index in 1 .. Count loop
         Sums (Index) := 0.0;
      end loop;
   end Set_Zero;

   --  Stores the first Count sums, times Scale, as a row.
   procedure Store_Row
     (Target : in out Matrix;
      Row    : Positive;
      Sums   : Total_Vector;
      Scale  : Factor;
      Count  : Term_Count;
      Fits   : in out Boolean)
   with
     Global => null,
     Pre    =>
       Row in Target'Range (1)
       and then Target'First (2) = 1
       and then Count <= Target'Last (2)
       and then Sums'First = 1
       and then Count <= Sums'Last
   is
      Value : Long_Float;
   begin
      for Column in 1 .. Count loop
         Value := Sums (Column) * Scale;
         Fits := Fits and then Is_Factor (Value);
         Target (Row, Column) := Clamped (Value);
      end loop;
   end Store_Row;

   --  Calculates the lower triangular matrix R with H = R' R, from the last row to the first. It puts R into the rows
   --  of the inputs, but with the reciprocals of the diagonal elements.
   procedure Factorize
     (Hessian : Matrix; Directions : in out Matrix; Sums : in out Total_Vector; Status : out Outcome)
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
       and then Sums'First = 1
       and then Sums'Last >= Hessian'Last (1)
   is
      Pivot      : Total;
      Reciprocal : Long_Float;
      Fits       : Boolean := True;
   begin
      for Row in reverse Hessian'Range (1) loop
         for Column in 1 .. Row loop
            Sums (Column) := Hessian (Row, Column);
         end loop;
         for Later in Row + 1 .. Hessian'Last (1) loop
            if Directions (Later, Row) /= 0.0 then
               Add_Row (Sums, -Directions (Later, Row), Directions, Later, Row);
            end if;
         end loop;
         Pivot := Sums (Row);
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
   procedure Invert (Directions : in out Matrix; Sums : in out Total_Vector; Input_Count : Size; Fits : in out Boolean)
   with
     Global => null,
     Pre    =>
       Directions'First (1) = 1
       and then Directions'First (2) = 1
       and then Directions'Last (1) >= Input_Count
       and then Directions'Last (2) = Input_Count
       and then Sums'First = 1
       and then Sums'Last >= Input_Count
   is
   begin
      for Row in 1 .. Input_Count loop
         Set_Zero (Sums, Row - 1);
         for Earlier in 1 .. Row - 1 loop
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
     Pre    => Form in Forms'Range (1) and then Forms'First (2) = 1 and then Forms'Last (2) <= Largest_Size,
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

   procedure Transform
     (Given : Problem; Result : out Transformation; Sums : in out Total_Vector; Status : out Outcome)
   is
      Fits  : Boolean := True;
      Width : Size;
   begin
      Clear (Result.Directions);
      Clear (Result.Shift);
      Clear (Result.Widths);
      Result.Slack_Shift := 0.0;
      Result.Slack_Distance := 0.0;
      if Given.Slack_Weight <= Smallest_Pivot then
         Status := Not_Convex;
         return;
      end if;
      Result.Slack_Shift := Square_Root (Given.Slack_Weight);
      Result.Slack_Distance := Clamped (Result.Slack_Shift / Given.Slack_Weight);

      Factorize (Given.Hessian, Result.Directions, Sums, Status);
      if Status /= Transformed then
         return;
      end if;
      Invert (Result.Directions, Sums, Given.Input_Count, Fits);
      for Input in 1 .. Given.Input_Count loop
         Result.Widths (Input) := Input;
      end loop;

      for Form in 1 .. Given.Form_Count loop
         Width := Width_Of (Given.Forms, Form);
         Set_Zero (Sums, Width);
         for Input in 1 .. Width loop
            if Given.Forms (Form, Input) /= 0.0 then
               Add_Row (Sums, Given.Forms (Form, Input), Result.Directions, Input, Input);
            end if;
         end loop;
         Store_Row (Result.Directions, Given.Input_Count + Form, Sums, 1.0, Width, Fits);
         Result.Widths (Given.Input_Count + Form) := Width;
      end loop;

      Set_Zero (Sums, Given.Input_Count);
      for Input in 1 .. Given.Input_Count loop
         Add_Row (Sums, Given.Gradient (Input), Result.Directions, Input, Input);
      end loop;
      for Input in 1 .. Given.Input_Count loop
         Fits := Fits and then Is_Factor (Sums (Input));
         Result.Shift (Input) := Clamped (Sums (Input));
      end loop;
      if not Fits then
         Status := Too_Large;
      end if;
   end Transform;

end Merit.Least_Distance;
