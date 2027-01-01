package body Merit.Solver with SPARK_Mode is

   --  A row with a smaller squared length has no direction. The second value is relative to the parts of the row.
   Smallest_Length          : constant := 2.0 ** (-100);
   Smallest_Relative_Length : constant := 1.0E-24;

   --  Below this value, the squared length of a row from scalar products has lost too many digits.
   Cancellation : constant := 1.0E-4;

   --  A smaller change of a multiplier in a dependent working set is only rounding error.
   Smallest_Change : constant := 1.0E-11;

   function Has_Sizes_For (Work : Workspace; Given : Problem) return Boolean
   is (Work.Input_Count = Given.Input_Count
       and then Work.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Work.Slack_Count = Given.Slack_Count
       and then Work.Row_Count = Given.Row_Count
       and then Work.Constraint_Count = Given.Input_Count + Given.Slack_Count + Given.Row_Count
       and then Work.Capacity = Given.Input_Count + Given.Slack_Count + 1);

   function Upper_Exists (Limit : Factor) return Boolean
   is (Limit < Infinite_Limit);

   function Lower_Exists (Limit : Factor) return Boolean
   is (Limit > -Infinite_Limit);

   procedure Clear (Answer : out Solution)
   with Global => null, Pre => True
   is
   begin
      Clear (Answer.Inputs);
      Clear (Answer.Slacks);
      Clear (Answer.Input_Multipliers);
      Clear (Answer.Slack_Multipliers);
      Clear (Answer.Row_Multipliers);
   end Clear;

   procedure Clear (Items : out Total_Vector)
   with Global => null
   is
   begin
      for Index in Items'Range loop
         Items (Index) := 0.0;
      end loop;
   end Clear;

   procedure Clear (Items : out Side_Vector)
   with Global => null
   is
   begin
      for Index in Items'Range loop
         Items (Index) := None;
      end loop;
   end Clear;

   procedure Clear (Items : out Constraint_Vector)
   with Global => null
   is
   begin
      for Index in Items'Range loop
         Items (Index) := 0;
      end loop;
   end Clear;

   procedure Clear (Items : out Member_Vector)
   with Global => null
   is
   begin
      for Index in Items'Range loop
         Items (Index) := (0, 0, 0.0, 0, 0.0, 0.0);
      end loop;
   end Clear;

   --  Gives each position the slot with the same number.
   procedure Reset (Slots : out Slot_Vector)
   with Global => null, Pre => Slots'Last <= Slot'Last
   is
   begin
      for Position in Slots'Range loop
         Slots (Position) := Position;
      end loop;
   end Reset;

   --  Limits of a constraint

   type Limit_Pair is record
      Lower : Factor;
      Upper : Factor;
   end record;

   function Limits_Of (Given : Problem; Constraint : Positive) return Limit_Pair
   is (if Constraint <= Given.Input_Count
       then (Given.Input_Lower (Constraint), Given.Input_Upper (Constraint))
       elsif Constraint <= Given.Input_Count + Given.Slack_Count
       then (0.0, Infinite_Limit)
       else
         (Given.Rows (Constraint - Given.Input_Count - Given.Slack_Count).Lower,
          Given.Rows (Constraint - Given.Input_Count - Given.Slack_Count).Upper))
   with Pre => Constraint <= Given.Input_Count + Given.Slack_Count + Given.Row_Count;

   function Is_Empty (Lower, Upper, Violation : Factor) return Boolean
   is (Lower_Exists (Lower) and then Upper_Exists (Upper) and then Lower - Upper > Violation);

   --  True if a lower limit is above its upper limit, or if a row without a direction does not permit zero.
   function Has_Contradiction (Given : Problem; Row_Lengths : Vector; Violation : Factor) return Boolean
   with Global => null, Pre => Row_Lengths'First = 1 and then Row_Lengths'Last = Given.Row_Count
   is
   begin
      for Input in 1 .. Given.Input_Count loop
         if Is_Empty (Given.Input_Lower (Input), Given.Input_Upper (Input), Violation) then
            return True;
         end if;
      end loop;
      for Index in 1 .. Given.Row_Count loop
         if Is_Empty (Given.Rows (Index).Lower, Given.Rows (Index).Upper, Violation)
           or else (Row_Lengths (Index) = 0.0
                    and then (Is_Empty (Given.Rows (Index).Lower, 0.0, Violation)
                              or else Is_Empty (0.0, Given.Rows (Index).Upper, Violation)))
         then
            return True;
         end if;
      end loop;
      return False;
   end Has_Contradiction;

   --  Directions of rows

   --  Combines the directions of the expressions of a row.
   procedure Combine
     (Item      : Row;
      Base      : Transformation;
      Direction : in out Vector;
      Width     : out Size;
      Fits      : in out Boolean)
   with
     Global => null,
     Pre    =>
       Item.First in 0 .. Base.Expression_Count - 1
       and then Item.Second in No_Index .. Base.Expression_Count - 1
       and then Direction'First = 1
       and then Direction'Last = Base.Input_Count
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

   function Squared_Length (Item : Vector; Width : Size) return Total
   with Global => null, Pre => Item'First = 1 and then Width <= Item'Last
   is
      Sum : Total := 0.0;
   begin
      for Index in 1 .. Width loop
         Sum := Sum + Item (Index) * Item (Index);
      end loop;
      return Sum;
   end Squared_Length;

   procedure Measure_Expressions
     (Base : Transformation; Lengths : in out Vector; Direction : in out Vector; Fits : in out Boolean)
   with
     Global => null,
     Pre    =>
       Lengths'First = 1
       and then Lengths'Last = Base.Expression_Count
       and then Direction'First = 1
       and then Direction'Last = Base.Input_Count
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
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Base.Input_Count = Given.Input_Count
       and then Base.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Expressions'First = 1
       and then Expressions'Last = Base.Expression_Count
       and then Lengths'First = 1
       and then Lengths'Last = Given.Row_Count
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count
   is
      --  The scalar product of the expressions of the row before. Many rows use the same expressions.
      First         : Integer := No_Index;
      Second        : Integer := No_Index;
      Cross_Product : Total := 0.0;

      Width      : Size;
      Parts      : Long_Float;
      Slack_Part : Long_Float;
      Length     : Long_Float;
   begin
      for Index in 1 .. Given.Row_Count loop
         declare
            Item : Row renames Given.Rows (Index);
         begin
            Parts := Item.First_Coefficient * Item.First_Coefficient * Expressions (Item.First + 1);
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
               Parts := Parts + Item.Second_Coefficient * Item.Second_Coefficient * Expressions (Second + 1);
               Length := Parts + 2.0 * (Item.First_Coefficient * Item.Second_Coefficient) * Cross_Product;
               if Length < Cancellation * Parts then
                  Combine (Item, Base, Direction, Width, Fits);
                  Length := Squared_Length (Direction, Width);
               end if;
            end if;
            if Item.Slack /= No_Index then
               Slack_Part := Item.Slack_Coefficient * Base.Slack_Distance;
               Parts := Parts + Slack_Part * Slack_Part;
               Length := Length + Slack_Part * Slack_Part;
            end if;
            if Length <= Smallest_Length or else Length <= Smallest_Relative_Length * Parts then
               Length := 0.0;
            end if;
            Fits := Fits and then Is_Factor (Length);
            Lengths (Index) := Clamped (Length);
         end;
      end loop;
   end Measure_Rows;

   --  Values at a point

   --  Calculates the expressions from Point.
   procedure Evaluate_Expressions (Base : Transformation; Point : Vector; Values : in out Vector; Fits : in out Boolean)
   with
     Global => null,
     Pre    =>
       Point'First = 1
       and then Point'Last = Base.Input_Count
       and then Values'First = 1
       and then Values'Last = Base.Expression_Count
   is
      Value : Total;
   begin
      for Expression in 1 .. Base.Expression_Count loop
         Value := Row_Product (Base.Directions, Expression, Point, Base.Widths (Expression));
         Fits := Fits and then Is_Factor (Value);
         Values (Expression) := Clamped (Value);
      end loop;
   end Evaluate_Expressions;

   --  The value of a row without its slack
   function Hard_Value (Item : Row; Values : Vector) return Long_Float
   is (if Item.Second = No_Index
       then Item.First_Coefficient * Values (Item.First + 1)
       else Item.First_Coefficient * Values (Item.First + 1) + Item.Second_Coefficient * Values (Item.Second + 1))
   with
     Pre =>
       Values'First = 1
       and then Values'Last <= Expression_Size'Last
       and then Item.First in 0 .. Values'Last - 1
       and then Item.Second in No_Index .. Values'Last - 1;

   --  Working set

   --  Removes the limit at a position.
   procedure Leave (Work : in out Workspace; Position : Positive; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Work.Factors)
       and then Position <= Work.Factors.Count
       and then (if Work.Factors.Is_Dependent then Position = Work.Factors.Count),
     Post   =>
       Is_Consistent (Work.Factors)
       and then Work.Factors.Count = Work.Factors.Count'Old - 1
       and then not Work.Factors.Is_Dependent
   is
      Last       : constant Positive := Work.Factors.Count;
      Freed_Slot : constant Positive := Work.Slots (Position);
   begin
      Work.Sides (Work.Members (Freed_Slot).Constraint) := None;
      Remove (Work.Factors, Position, Fits);
      for Index in Position .. Last - 1 loop
         Work.Slots (Index) := Work.Slots (Index + 1);
         Work.Multipliers (Index) := Work.Multipliers (Index + 1);
         Work.Distances (Index) := Work.Distances (Index + 1);
      end loop;
      Work.Slots (Last) := Freed_Slot;
      if Fits then
         Solve_Lower (Work.Factors, Position, Work.Distances, Work.Forward, Fits);
      end if;
   end Leave;

   --  Fills the member and the direction in a slot with a limit.
   procedure Describe
     (Given      : Problem;
      Work       : in out Workspace;
      Constraint : Positive;
      Selected   : Side;
      Target     : Positive;
      Fits       : out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Sizes_For (Work, Given)
       and then Has_Valid_Indexes (Given)
       and then Constraint <= Work.Constraint_Count
       and then Target <= Work.Capacity
   is
      Limits            : constant Limit_Pair := Limits_Of (Given, Constraint);
      Limit             : constant Factor := (if Selected = Upper then Limits.Upper else Limits.Lower);
      Slack             : Size := 0;
      Slack_Coefficient : Long_Float := 0.0;
      Width             : Size := 0;
      Free_Value        : Long_Float;
      Length            : Long_Float;
      Scale             : Long_Float;
      Distance          : Long_Float;
   begin
      Fits := True;
      if Constraint <= Given.Input_Count then
         Width := Constraint;
         for Column in 1 .. Width loop
            Work.Direction (Column) := Work.Base.Directions (Constraint, Column);
         end loop;
         Free_Value := Work.Free_Values (Constraint);
      elsif Constraint <= Given.Input_Count + Given.Slack_Count then
         Slack := Constraint - Given.Input_Count;
         Slack_Coefficient := Work.Base.Slack_Distance;
         Free_Value := -1.0;
      else
         declare
            Item : Row renames Given.Rows (Constraint - Given.Input_Count - Given.Slack_Count);
         begin
            Combine (Item, Work.Base, Work.Direction, Width, Fits);
            Free_Value := Hard_Value (Item, Work.Free_Values);
            if Item.Slack /= No_Index then
               Slack := Item.Slack + 1;
               Slack_Coefficient := Item.Slack_Coefficient * Work.Base.Slack_Distance;
               Free_Value := Free_Value - Item.Slack_Coefficient;
            end if;
         end;
      end if;
      Fits := Fits and then Is_Factor (Slack_Coefficient);
      if not Fits then
         return;
      end if;

      Length := Squared_Length (Work.Direction, Width) + Slack_Coefficient * Slack_Coefficient;
      Fits := Length > 0.0;
      if not Fits then
         return;
      end if;
      Scale := Square_Root (Length) / Length;
      Distance := (Limit - Free_Value) * Scale;
      Fits := Is_Factor (Scale) and then Scale > 0.0 and then Is_Factor (Distance);
      if not Fits then
         return;
      end if;
      for Column in 1 .. Width loop
         Work.Direction (Column) := Clamped (Work.Direction (Column) * Scale);
         Work.Directions (Target, Column) := Work.Direction (Column);
      end loop;
      Work.Members (Target) :=
        (Constraint        => Constraint,
         Slack             => Slack,
         Slack_Coefficient => Clamped (Slack_Coefficient * Scale),
         Width             => Width,
         Distance          => Distance,
         Scale             => Scale);
   end Describe;

   --  Calculates the scalar products of the direction in a slot with the directions of the working set.
   procedure Multiply_Directions (Work : in out Workspace; New_Slot : Positive; Fits : in out Boolean)
   with Global => null, Pre => New_Slot <= Work.Capacity and then Is_Consistent (Work.Factors)
   is
      Added   : constant Member := Work.Members (New_Slot);
      Product : Total;
   begin
      for Position in 1 .. Work.Factors.Count loop
         declare
            Other_Slot : constant Positive := Work.Slots (Position);
            Other      : Member renames Work.Members (Other_Slot);
         begin
            Product := 0.0;
            if Other.Width > 0 then
               Product :=
                 Row_Product
                   (Work.Directions,
                    Other_Slot,
                    Work.Direction,
                    Size'Min (Added.Width, Other.Width));
            end if;
            if Added.Slack /= 0 and then Added.Slack = Other.Slack then
               Product := Product + Added.Slack_Coefficient * Other.Slack_Coefficient;
            end if;
            Fits := Fits and then Is_Factor (Product);
            Work.Products (Position) := Clamped (Product);
         end;
      end loop;
   end Multiply_Directions;

   --  Appends a limit that is not in the working set, with the multiplier zero.
   procedure Enter
     (Given : Problem; Work : in out Workspace; Constraint : Positive; Selected : Side; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Sizes_For (Work, Given)
       and then Has_Valid_Indexes (Given)
       and then Constraint <= Work.Constraint_Count
       and then Is_Consistent (Work.Factors)
       and then Work.Factors.Count < Work.Capacity
       and then not Work.Factors.Is_Dependent
       and then Selected /= None
   is
      Position       : constant Positive := Work.Factors.Count + 1;
      New_Slot       : constant Positive := Work.Slots (Position);
      Is_Slack_Limit : constant Boolean :=
        Constraint > Given.Input_Count and then Constraint <= Given.Input_Count + Given.Slack_Count;
   begin
      Describe (Given, Work, Constraint, Selected, New_Slot, Fits);
      if not Fits then
         return;
      end if;
      if Is_Slack_Limit and then Work.Factors.Leading = Work.Factors.Count then
         Append_Orthogonal (Work.Factors);
      else
         Multiply_Directions (Work, New_Slot, Fits);
         if Fits then
            Append
              (Work.Factors,
               Work.Products,
               Clamped
                 (Squared_Length (Work.Direction, Work.Members (New_Slot).Width)
                  + Work.Members (New_Slot).Slack_Coefficient * Work.Members (New_Slot).Slack_Coefficient),
               Fits);
         end if;
         if not Fits then
            return;
         end if;
      end if;
      Work.Sides (Constraint) := Selected;
      Work.Multipliers (Position) := 0.0;
      Work.Distances (Position) := Work.Members (New_Slot).Distance;
      Solve_Lower (Work.Factors, Position, Work.Distances, Work.Forward, Fits);
   end Enter;

   --  Start

   --  Appends the limit that a multiplier of the start selects.
   procedure Enter_Start
     (Given : Problem; Work : in out Workspace; Constraint : Positive; Multiplier : Factor; Fits : in out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Sizes_For (Work, Given)
       and then Has_Valid_Indexes (Given)
       and then Constraint <= Work.Constraint_Count
       and then Is_Consistent (Work.Factors)
       and then not Work.Factors.Is_Dependent
   is
      Selected : constant Side := (if Multiplier > 0.0 then Upper else Lower);
      Last     : Positive;
   begin
      if Fits and then Work.Factors.Count < Work.Capacity then
         Enter (Given, Work, Constraint, Selected, Fits);
         if not Fits then
            return;
         end if;
         Last := Work.Factors.Count;
         if Work.Factors.Is_Dependent then
            Leave (Work, Last, Fits);
         else
            --  A start of extreme size becomes the largest number. This does not change the solution.
            Work.Multipliers (Last) := Clamped (Multiplier / Work.Members (Work.Slots (Last)).Scale);
         end if;
      end if;
   end Enter_Start;

   function Selects_Limit (Multiplier, Lower, Upper : Factor) return Boolean
   is ((Multiplier > 0.0 and then Upper_Exists (Upper)) or else (Multiplier < 0.0 and then Lower_Exists (Lower)));

   function Starts (Given : Problem; Answer : Solution; Row_Lengths : Vector; Index : Positive) return Boolean
   is (Row_Lengths (Index) > 0.0
       and then Selects_Limit (Answer.Row_Multipliers (Index), Given.Rows (Index).Lower, Given.Rows (Index).Upper))
   with
     Pre =>
       Same_Sizes (Given, Answer)
       and then Index <= Given.Row_Count
       and then Row_Lengths'First = 1
       and then Row_Lengths'Last = Given.Row_Count;

   procedure Start (Given : Problem; Answer : Solution; Work : in out Workspace; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Has_Sizes_For (Work, Given)
       and then Has_Valid_Indexes (Given)
       and then Is_Consistent (Work.Factors)
       and then Work.Factors.Count = 0
   is
      First_Slack : constant Natural := Given.Input_Count;
      First_Row   : constant Natural := Given.Input_Count + Given.Slack_Count;
   begin
      Fits := True;
      --  Slack_Sums is not zero for each slack that a starting row uses.
      Clear (Work.Slack_Sums);
      for Index in 1 .. Given.Row_Count loop
         if Given.Rows (Index).Slack /= No_Index
           and then Given.Rows (Index).Slack_Coefficient /= 0.0
           and then Starts (Given, Answer, Work.Row_Lengths, Index)
         then
            Work.Slack_Sums (Given.Rows (Index).Slack + 1) := 1.0;
         end if;
      end loop;

      --  The limits of the slacks are first, because they are orthogonal.
      for Slack in 1 .. Given.Slack_Count loop
         if Answer.Slack_Multipliers (Slack) < 0.0 then
            Enter_Start (Given, Work, First_Slack + Slack, Answer.Slack_Multipliers (Slack), Fits);
         elsif Work.Slack_Sums (Slack) = 0.0 then
            Enter_Start (Given, Work, First_Slack + Slack, -Given.Slack_Weight, Fits);
         end if;
      end loop;
      for Input in 1 .. Given.Input_Count loop
         if Selects_Limit (Answer.Input_Multipliers (Input), Given.Input_Lower (Input), Given.Input_Upper (Input)) then
            Enter_Start (Given, Work, Input, Answer.Input_Multipliers (Input), Fits);
         end if;
      end loop;
      for Index in 1 .. Given.Row_Count loop
         if Starts (Given, Answer, Work.Row_Lengths, Index) then
            Enter_Start (Given, Work, First_Row + Index, Answer.Row_Multipliers (Index), Fits);
         end if;
      end loop;
   end Start;

   --  Complete points

   --  Calculates the point of the targets, and stores it with its multipliers if each value fits.
   procedure Complete_Point (Given : Problem; Work : in out Workspace; Answer : in out Solution; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer) and then Has_Sizes_For (Work, Given) and then Is_Consistent (Work.Factors)
   is
      Value : Long_Float;
   begin
      Fits := True;
      Clear (Work.Slack_Sums);
      for Input in 1 .. Given.Input_Count loop
         Work.Sums (Input) := 0.0;
      end loop;
      for Position in 1 .. Work.Factors.Count loop
         declare
            Current_Slot : constant Positive := Work.Slots (Position);
            Item         : Member renames Work.Members (Current_Slot);
         begin
            if Item.Width > 0 then
               Add_Row (Work.Sums, -Work.Targets (Position), Work.Directions, Current_Slot, Item.Width);
            end if;
            if Item.Slack /= 0 then
               Work.Slack_Sums (Item.Slack) :=
                 Work.Slack_Sums (Item.Slack) - Work.Targets (Position) * Item.Slack_Coefficient;
            end if;
            Value := Work.Targets (Position) * Item.Scale;
            Fits := Fits and then Is_Factor (Value);
            Work.Products (Position) := Clamped (Value);
         end;
      end loop;
      for Input in 1 .. Given.Input_Count loop
         Value := Work.Sums (Input) - Work.Base.Shift (Input);
         Fits := Fits and then Is_Factor (Value);
         Work.Point (Input) := Clamped (Value);
      end loop;
      for Slack in 1 .. Given.Slack_Count loop
         Value := (Work.Slack_Sums (Slack) - Work.Base.Slack_Shift) * Work.Base.Slack_Distance;
         Fits := Fits and then Is_Factor (Value);
         Work.Slack_Values (Slack) := Clamped (Value);
      end loop;
      Evaluate_Expressions (Work.Base, Work.Point, Work.Values, Fits);
      if not Fits then
         return;
      end if;

      for Input in 1 .. Given.Input_Count loop
         Answer.Inputs (Input) := Work.Values (Input);
      end loop;
      for Slack in 1 .. Given.Slack_Count loop
         Answer.Slacks (Slack) := Work.Slack_Values (Slack);
      end loop;
      Work.Complete_Count := Work.Factors.Count;
      for Position in 1 .. Work.Factors.Count loop
         Work.Multipliers (Position) := Work.Targets (Position);
         Work.Complete_Constraints (Position) := Work.Members (Work.Slots (Position)).Constraint;
         Work.Complete_Multipliers (Position) := Work.Products (Position);
      end loop;
   end Complete_Point;

   type Candidate is record
      Constraint : Constraint_Size;  --  Zero if there is no violated limit
      Selected   : Side;
      Badness    : Long_Float;       --  The squared violation divided by the squared length of the row
   end record;

   --  Replaces Worst if the value violates one of its limits more.
   procedure Compare
     (Value        : Long_Float;
      Lower_Limit  : Factor;
      Upper_Limit  : Factor;
      Length       : Factor;
      Constraint   : Positive;
      Current_Side : Side;
      Violation    : Factor;
      Worst        : in out Candidate)
   with Inline, Global => null, Pre => Constraint <= Constraint_Size'Last
   is
      Above    : constant Long_Float := Value - Upper_Limit;
      Below    : constant Long_Float := Lower_Limit - Value;
      Selected : Side := None;
      Excess   : Long_Float := 0.0;
      Badness  : Long_Float;
   begin
      if Above > Violation and then Upper_Exists (Upper_Limit) then
         Selected := Upper;
         Excess := Above;
      elsif Below > Violation and then Lower_Exists (Lower_Limit) then
         Selected := Lower;
         Excess := Below;
      end if;
      if Selected /= None and then Current_Side = None and then Length > 0.0 then
         Badness := Excess * Excess / Length;
         if Badness > Worst.Badness then
            Worst := (Constraint, Selected, Badness);
         end if;
      end if;
   end Compare;

   procedure Find_Violation (Given : Problem; Work : Workspace; Violation : Factor; Worst : out Candidate)
   with
     Global => null,
     Pre    => Has_Sizes_For (Work, Given) and then Has_Valid_Indexes (Given),
     Post   => Worst.Constraint <= Work.Constraint_Count and then (if Worst.Constraint > 0 then Worst.Selected /= None)
   is
      First_Slack : constant Natural := Given.Input_Count;
      First_Row   : constant Natural := Given.Input_Count + Given.Slack_Count;
      Value       : Long_Float;
   begin
      Worst := (0, None, 0.0);
      for Input in 1 .. Given.Input_Count loop
         Compare
           (Work.Values (Input),
            Given.Input_Lower (Input),
            Given.Input_Upper (Input),
            Work.Expression_Lengths (Input),
            Input,
            Work.Sides (Input),
            Violation,
            Worst);
      end loop;
      for Slack in 1 .. Given.Slack_Count loop
         Compare
           (Work.Slack_Values (Slack),
            0.0,
            Infinite_Limit,
            Clamped (Work.Base.Slack_Distance * Work.Base.Slack_Distance),
            First_Slack + Slack,
            Work.Sides (First_Slack + Slack),
            Violation,
            Worst);
      end loop;
      for Index in 1 .. Given.Row_Count loop
         declare
            Item : Row renames Given.Rows (Index);
         begin
            Value := Hard_Value (Item, Work.Values);
            if Item.Slack /= No_Index then
               Value := Value + Item.Slack_Coefficient * Work.Slack_Values (Item.Slack + 1);
            end if;
            Compare
              (Value,
               Item.Lower,
               Item.Upper,
               Work.Row_Lengths (Index),
               First_Row + Index,
               Work.Sides (First_Row + Index),
               Violation,
               Worst);
         end;
      end loop;
   end Find_Violation;

   --  Iterations

   --  The size of a value with the sign of a side: more than zero if the sign is correct.
   function Signed (Value : Factor; Selected : Side) return Factor
   is (if Selected = Upper then Value else -Value);

   function Side_At (Work : Workspace; Position : Positive) return Side
   is (Work.Sides (Work.Members (Work.Slots (Position)).Constraint))
   with Pre => Position <= Work.Capacity;

   --  Moves the multipliers toward the targets until the first one is zero. Blocking is its position, or zero if all
   --  targets have the correct sign. Then the multipliers do not change.
   procedure Move_To_Targets (Work : in out Workspace; Blocking : out Term_Count)
   with
     Global => null,
     Pre    => Is_Consistent (Work.Factors),
     Post   => Blocking <= Work.Factors.Count and then Work.Factors.Count = Work.Factors.Count'Old
   is
      Step      : Long_Float := 1.0;
      Current   : Factor;
      Target    : Factor;
      Candidate : Long_Float;
   begin
      Blocking := 0;
      for Position in 1 .. Work.Factors.Count loop
         Target := Signed (Work.Targets (Position), Side_At (Work, Position));
         if Target < 0.0 then
            Current := Factor'Max (0.0, Signed (Work.Multipliers (Position), Side_At (Work, Position)));
            Candidate := Current / (Current - Target);
            if Blocking = 0 or else Candidate < Step then
               Step := Candidate;
               Blocking := Position;
            end if;
         end if;
      end loop;
      if Blocking > 0 then
         for Position in 1 .. Work.Factors.Count loop
            Work.Multipliers (Position) :=
              Clamped (Work.Multipliers (Position) + Step * (Work.Targets (Position) - Work.Multipliers (Position)));
         end loop;
      end if;
   end Move_To_Targets;

   --  The last limit depends on the others. Increases its multiplier until another one is zero, without a change of the
   --  point. Blocking is the position of this other one, or zero if there is none.
   procedure Move_Dependent (Work : in out Workspace; Blocking : out Term_Count; Fits : out Boolean)
   with
     Global => null,
     Pre    => Is_Consistent (Work.Factors) and then Work.Factors.Is_Dependent,
     Post   =>
       Blocking < Work.Factors.Count
       and then Work.Factors.Count = Work.Factors.Count'Old
       and then Is_Consistent (Work.Factors)
   is
      Last      : constant Positive := Work.Factors.Count;
      Last_Side : constant Side := Side_At (Work, Last);
      Step      : Long_Float := 0.0;
      Change    : Factor;
      Candidate : Long_Float;
   begin
      Blocking := 0;
      Find_Dependence (Work.Factors, Work.Products, Work.Sums, Fits);
      if not Fits then
         return;
      end if;
      for Position in 1 .. Last - 1 loop
         Change := Signed (-Signed (Work.Products (Position), Last_Side), Side_At (Work, Position));
         if Change < -Smallest_Change then
            Candidate :=
              Factor'Max (0.0, Signed (Work.Multipliers (Position), Side_At (Work, Position))) / (-Change);
            if Blocking = 0 or else Candidate < Step then
               Step := Candidate;
               Blocking := Position;
            end if;
         end if;
      end loop;
      if Blocking > 0 then
         Step := Clamped (Step);
         for Position in 1 .. Last - 1 loop
            Work.Multipliers (Position) :=
              Clamped (Work.Multipliers (Position) - Step * Signed (Work.Products (Position), Last_Side));
         end loop;
         Work.Multipliers (Last) := Clamped (Work.Multipliers (Last) + Signed (Step, Last_Side));
      end if;
   end Move_Dependent;

   --  Removes the limit at a position, and appends the last limit again. The row of a dependent limit in the
   --  factorization is not accurate enough for an update.
   procedure Replace_Dependent (Given : Problem; Work : in out Workspace; Position : Positive; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Sizes_For (Work, Given)
       and then Has_Valid_Indexes (Given)
       and then Is_Consistent (Work.Factors)
       and then Work.Factors.Is_Dependent
       and then Position < Work.Factors.Count
   is
      Last       : constant Positive := Work.Factors.Count;
      Constraint : constant Constraint_Size := Work.Members (Work.Slots (Last)).Constraint;
      Selected   : constant Side := Side_At (Work, Last);
      Multiplier : constant Factor := Work.Multipliers (Last);
   begin
      Leave (Work, Last, Fits);
      if Fits then
         Leave (Work, Position, Fits);
      end if;
      if Fits then
         Enter (Given, Work, Constraint, Selected, Fits);
      end if;
      if Fits then
         Work.Multipliers (Last - 1) := Multiplier;
      end if;
   end Replace_Dependent;

   --  One iteration. The status is Iteration_Limit if more iterations are necessary.
   procedure Iterate
     (Given : Problem; Violation : Factor; Work : in out Workspace; Answer : in out Solution; Status : out Outcome)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Has_Sizes_For (Work, Given)
       and then Has_Valid_Indexes (Given)
       and then Is_Consistent (Work.Factors)
   is
      Fits     : Boolean;
      Blocking : Term_Count;
      Worst    : Candidate;
   begin
      Status := Too_Large;
      if Work.Factors.Is_Dependent then
         Move_Dependent (Work, Blocking, Fits);
         if not Fits then
            return;
         elsif Blocking = 0 then
            Status := Infeasible;
            return;
         end if;
         Replace_Dependent (Given, Work, Blocking, Fits);
      else
         Solve_Upper (Work.Factors, Work.Forward, Work.Targets, Work.Sums, Fits);
         if not Fits then
            return;
         end if;
         Move_To_Targets (Work, Blocking);
         if Blocking > 0 then
            Leave (Work, Blocking, Fits);
         else
            Complete_Point (Given, Work, Answer, Fits);
            if not Fits then
               return;
            end if;
            Find_Violation (Given, Work, Violation, Worst);
            if Worst.Constraint = 0 then
               Status := Solved;
               return;
            end if;
            Enter (Given, Work, Worst.Constraint, Worst.Selected, Fits);
         end if;
      end if;
      if Fits then
         Status := Iteration_Limit;
      end if;
   end Iterate;

   --  Output

   --  Writes the multipliers of the last complete point. A multiplier must select a limit that exists.
   procedure Write_Multipliers (Given : Problem; Work : Workspace; Answer : in out Solution)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer) and then Has_Sizes_For (Work, Given) and then Work.Complete_Count <= Work.Capacity
   is
      First_Row  : constant Natural := Given.Input_Count + Given.Slack_Count;
      Constraint : Constraint_Size;
      Multiplier : Factor;
      Limits     : Limit_Pair;
   begin
      for Position in 1 .. Work.Complete_Count loop
         Constraint := Work.Complete_Constraints (Position);
         Multiplier := Work.Complete_Multipliers (Position);
         Limits := Limits_Of (Given, Constraint);
         if Selects_Limit (Multiplier, Limits.Lower, Limits.Upper) then
            if Constraint <= Given.Input_Count then
               Answer.Input_Multipliers (Constraint) := Multiplier;
            elsif Constraint <= First_Row then
               Answer.Slack_Multipliers (Constraint - Given.Input_Count) := Multiplier;
            else
               Answer.Row_Multipliers (Constraint - First_Row) := Multiplier;
            end if;
         end if;
      end loop;
   end Write_Multipliers;

   --  Preparation

   procedure Clear (Work : out Workspace)
   with Global => null, Post => Is_Consistent (Work.Factors) and then Work.Factors.Count = 0
   is
   begin
      Clear (Work.Base.Directions);
      Clear (Work.Base.Shift);
      Clear (Work.Base.Widths);
      Work.Base.Slack_Shift := 0.0;
      Work.Base.Slack_Distance := 0.0;
      Clear (Work.Expression_Lengths);
      Clear (Work.Row_Lengths);
      Clear (Work.Free_Values);
      Clear (Work.Values);
      Clear (Work.Slack_Values);
      Clear (Work.Sides);
      Clear (Work.Factors);
      Reset (Work.Slots);
      Clear (Work.Members);
      Clear (Work.Directions);
      Clear (Work.Multipliers);
      Clear (Work.Targets);
      Clear (Work.Distances);
      Clear (Work.Forward);
      Work.Complete_Count := 0;
      Clear (Work.Complete_Constraints);
      Clear (Work.Complete_Multipliers);
      Clear (Work.Point);
      Clear (Work.Direction);
      Clear (Work.Products);
      Clear (Work.Sums);
      Clear (Work.Slack_Sums);
   end Clear;

   --  Transforms the problem, measures the rows and calculates the optimum without limits. Status is
   --  Iteration_Limit if the iterations can start.
   procedure Prepare (Given : Problem; Violation : Factor; Work : in out Workspace; Status : out Outcome)
   with Global => null, Pre => Has_Sizes_For (Work, Given) and then Has_Valid_Indexes (Given)
   is
      Transformation_Status : Merit.Least_Distance.Outcome;
      Fits                  : Boolean := True;
   begin
      Transform (Given, Work.Base, Work.Sums, Transformation_Status);
      case Transformation_Status is
         when Not_Convex  =>
            Status := Not_Convex;
            return;

         when Too_Large   =>
            Status := Too_Large;
            return;

         when Transformed =>
            null;
      end case;
      Measure_Expressions (Work.Base, Work.Expression_Lengths, Work.Direction, Fits);
      Measure_Rows (Given, Work.Base, Work.Expression_Lengths, Work.Row_Lengths, Work.Direction, Fits);
      for Input in 1 .. Given.Input_Count loop
         Work.Point (Input) := -Work.Base.Shift (Input);
      end loop;
      Evaluate_Expressions (Work.Base, Work.Point, Work.Free_Values, Fits);
      Status :=
        (if not Fits
         then Too_Large
         elsif Has_Contradiction (Given, Work.Row_Lengths, Violation)
         then Infeasible
         else Iteration_Limit);
   end Prepare;

   procedure Solve
     (Given      : Problem;
      Limits     : Solver_Limits;
      Answer     : in out Solution;
      Work       : out Workspace;
      Iterations : out Natural;
      Status     : out Outcome)
   is
      Fits : Boolean;
   begin
      Clear (Work);
      Iterations := 0;
      Status := Invalid_Data;
      if not Has_Valid_Numbers (Answer) then
         Clear (Answer);
      end if;
      if not Limits.Max_Iterations'Valid
        or else not Limits.Violation'Valid
        or else Limits.Violation < 0.0
        or else not Has_Valid_Numbers (Given)
        or else not Has_Valid_Indexes (Given)
      then
         Clear (Answer);
         return;
      end if;

      Prepare (Given, Limits.Violation, Work, Status);
      if Status in Not_Convex | Too_Large then
         Clear (Answer);
         return;
      end if;
      Fits := True;
      if Status /= Infeasible then
         Start (Given, Answer, Work, Fits);
      end if;

      --  The optimum without limits
      Clear (Answer);
      for Input in 1 .. Given.Input_Count loop
         Answer.Inputs (Input) := Work.Free_Values (Input);
      end loop;
      for Slack in 1 .. Given.Slack_Count loop
         Answer.Slacks (Slack) := -1.0;
      end loop;
      if Status = Infeasible then
         return;
      elsif not Fits then
         Status := Too_Large;
         return;
      end if;

      for Iteration in 1 .. Limits.Max_Iterations loop
         Iterations := Iteration;
         Iterate (Given, Limits.Violation, Work, Answer, Status);
         exit when Status /= Iteration_Limit;
      end loop;
      Write_Multipliers (Given, Work, Answer);
   end Solve;

end Merit.Solver;
