package body Merit.Working_Factor with SPARK_Mode is

   procedure Clear (Item : out Factorization) is
   begin
      Item.Count := 0;
      Item.Leading := 0;
      Item.Is_Dependent := False;
      Clear (Item.Lower);
      Clear (Item.Pivots);
      Clear (Item.Left_Update);
      Clear (Item.Right_Update);
   end Clear;

   --  The procedures do not read the rows 1 .. Leading of Lower, so they do not write them.
   procedure Append_Orthogonal (Item : in out Factorization) is
   begin
      Item.Count := Item.Count + 1;
      Item.Leading := Item.Count;
      Item.Pivots (Item.Count) := 1.0;
   end Append_Orthogonal;

   procedure Append
     (Item : in out Factorization; Products : in out Vector; Squared_Length : Factor; Fits : out Boolean)
   is
      Last  : constant Positive := Item.Count + 1;
      Pivot : Total := Squared_Length;
      Value : Long_Float;
   begin
      Fits := True;
      for Column in Item.Leading + 1 .. Item.Count loop
         Value := Products (Column) - Row_Product (Item.Lower, Column, Products, Column - 1);
         if not Is_Factor (Value) then
            Fits := False;
            return;
         end if;
         Products (Column) := Value;
      end loop;
      for Column in 1 .. Item.Count loop
         Value := Products (Column) / Item.Pivots (Column);
         if not Is_Factor (Value) then
            Fits := False;
            return;
         end if;
         Item.Lower (Last, Column) := Value;
         Pivot := Pivot - Products (Column) * Value;
      end loop;
      Item.Count := Last;
      --  There are fewer variables than the capacity, so a direction that fills it depends on the others.
      Item.Is_Dependent := Pivot <= Smallest_Pivot or else Last = Item.Capacity;
      Item.Pivots (Last) := (if Item.Is_Dependent then 0.0 else Clamped (Pivot));
   end Append;

   --  Moves a row of Lower up by one row without the column Position. Then it corrects the elements after this column
   --  with the update from the rows before it. Remainder is the element that the next row uses for its update.
   procedure Move_Row
     (Item : in out Factorization; Row, Position : Positive; Remainder : out Factor; Fits : in out Boolean)
   with
     Global => null,
     Pre    => Row <= Item.Capacity and then Position < Row and then Item.Leading <= Item.Capacity,
     Post   =>
       Item.Count = Item.Count'Old
       and then Item.Leading = Item.Leading'Old
       and then Item.Is_Dependent = Item.Is_Dependent'Old
   is
      First_Update : constant Positive := Integer'Max (Position, Item.Leading);
      Old_Value    : Factor;
      Rest         : Long_Float := Item.Lower (Row, Position);
      New_Value    : Long_Float;
   begin
      for Column in 1 .. Position - 1 loop
         Item.Lower (Row - 1, Column) := Item.Lower (Row, Column);
      end loop;
      --  The directions of the leading rows are orthogonal to the removed one, so they have no update.
      for Column in Position .. First_Update - 1 loop
         Item.Lower (Row - 1, Column) := Item.Lower (Row, Column + 1);
      end loop;
      for Column in First_Update .. Row - 2 loop
         Old_Value := Item.Lower (Row, Column + 1);
         Rest := Rest - Item.Left_Update (Column) * Old_Value;
         New_Value := Old_Value + Item.Right_Update (Column) * Rest;
         if not (Is_Factor (Rest) and then Is_Factor (New_Value)) then
            Fits := False;
            exit;
         end if;
         Item.Lower (Row - 1, Column) := New_Value;
      end loop;
      Remainder := Clamped (Rest);
   end Move_Row;

   procedure Remove (Item : in out Factorization; Position : Positive; Fits : out Boolean) is
      Removed_Pivot : Factor := Item.Pivots (Position);
      Old_Pivot     : Factor;
      New_Pivot     : Long_Float;
      Remainder     : Factor;
   begin
      Fits := True;
      for Row in Position + 1 .. Item.Leading loop
         Item.Pivots (Row - 1) := Item.Pivots (Row);
      end loop;
      for Row in Integer'Max (Position, Item.Leading) + 1 .. Item.Count loop
         Move_Row (Item, Row, Position, Remainder, Fits);
         Old_Pivot := Item.Pivots (Row);
         New_Pivot := Old_Pivot + Removed_Pivot * Remainder * Remainder;
         Fits := Fits and then New_Pivot >= Smallest_Pivot and then New_Pivot <= Largest_Factor;
         exit when not Fits;
         Item.Left_Update (Row - 1) := Remainder;
         Item.Right_Update (Row - 1) := Clamped (Removed_Pivot * Remainder / New_Pivot);
         Item.Pivots (Row - 1) := New_Pivot;
         Removed_Pivot := Clamped (Old_Pivot * (Removed_Pivot / New_Pivot));
      end loop;
      if Position <= Item.Leading then
         Item.Leading := Item.Leading - 1;
      end if;
      Item.Count := Item.Count - 1;
      Item.Is_Dependent := False;
   end Remove;

   procedure Solve_Lower
     (Item : Factorization; First : Positive; Right : Vector; Solution : in out Vector; Fits : out Boolean)
   is
      Value : Long_Float;
   begin
      Fits := True;
      for Row in First .. Item.Leading loop
         Solution (Row) := -Right (Row);
      end loop;
      for Row in Integer'Max (First, Item.Leading + 1) .. Item.Count loop
         Value := -Right (Row) - Row_Product (Item.Lower, Row, Solution, Row - 1);
         if not Is_Factor (Value) then
            Fits := False;
            return;
         end if;
         Solution (Row) := Value;
      end loop;
   end Solve_Lower;

   --  Solves L' Solution = Sums for the first Count rows.
   procedure Substitute_Backward
     (Item     : Factorization;
      Count    : Term_Count;
      Solution : in out Vector;
      Sums     : in out Total_Vector;
      Fits     : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Item)
       and then Count <= Item.Count
       and then Solution'First = 1
       and then Solution'Last = Item.Capacity
       and then Sums'First = 1
       and then Sums'Last = Item.Capacity
   is
   begin
      Fits := True;
      for Row in reverse 1 .. Count loop
         if not Is_Factor (Sums (Row)) then
            Fits := False;
            return;
         end if;
         Solution (Row) := Sums (Row);
         if Row > Item.Leading then
            Add_Row (Sums, -Solution (Row), Item.Lower, Row, Row - 1);
         end if;
      end loop;
   end Substitute_Backward;

   procedure Solve_Upper
     (Item     : Factorization;
      Right    : Vector;
      Solution : in out Vector;
      Sums     : in out Total_Vector;
      Fits     : out Boolean) is
   begin
      for Row in 1 .. Item.Count loop
         Sums (Row) := Right (Row) / Item.Pivots (Row);
      end loop;
      Substitute_Backward (Item, Item.Count, Solution, Sums, Fits);
   end Solve_Upper;

   procedure Find_Dependence
     (Item : Factorization; Coefficients : in out Vector; Sums : in out Total_Vector; Fits : out Boolean) is
   begin
      for Column in 1 .. Item.Count - 1 loop
         Sums (Column) := Item.Lower (Item.Count, Column);
      end loop;
      Substitute_Backward (Item, Item.Count - 1, Coefficients, Sums, Fits);
   end Find_Dependence;

end Merit.Working_Factor;
