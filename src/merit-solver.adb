with Merit.Directions;   use Merit.Directions;
with Merit.Member_Lists; use Merit.Member_Lists;

package body Merit.Solver with SPARK_Mode is

   --  The division of a squared violation by a squared length of this size does not overflow.
   Smallest_Divisor : constant := 2.0 ** (-200);

   function Upper_Exists (Limit : Factor) return Boolean
   is (Limit < Infinite_Limit);

   function Lower_Exists (Limit : Factor) return Boolean
   is (Limit > -Infinite_Limit);

   function Constraint_Count (Given : Problem) return Constraint_Size
   is (Given.Input_Count + Given.Slack_Count + Given.Row_Count);

   function Has_Sizes_For (Set : Active_Set; Given : Problem) return Boolean
   is (Set.Input_Count = Given.Input_Count
       and then Set.Slack_Count = Given.Slack_Count
       and then Set.Constraint_Count = Constraint_Count (Given));

   function Has_Sizes_For (Prepared : Prepared_Problem; Given : Problem) return Boolean
   is (Prepared.Input_Count = Given.Input_Count
       and then Prepared.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Prepared.Row_Count = Given.Row_Count);

   function Has_Sizes_For (Point : Point_Data; Given : Problem) return Boolean
   is (Point.Input_Count = Given.Input_Count
       and then Point.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Point.Slack_Count = Given.Slack_Count);

   function Is_Zero (Items : Vector) return Boolean
   is (for all Item of Items => Item = 0.0)
   with Ghost;

   function Has_Zero_Multipliers (Answer : Solution) return Boolean
   is (Is_Zero (Answer.Input_Multipliers)
       and then Is_Zero (Answer.Slack_Multipliers)
       and then Is_Zero (Answer.Row_Multipliers))
   with Ghost;

   procedure Clear (Answer : out Solution)
   with
     Global => null,
     Post   => Has_Zero_Multipliers (Answer)
   is
   begin
      Clear (Answer.Inputs);
      Clear (Answer.Slacks);
      Clear (Answer.Input_Multipliers);
      pragma Assert (Is_Zero (Answer.Input_Multipliers));
      Clear (Answer.Slack_Multipliers);
      pragma Assert (Is_Zero (Answer.Slack_Multipliers));
      Clear (Answer.Row_Multipliers);
      pragma Assert (Is_Zero (Answer.Row_Multipliers));
   end Clear;

   --  Limits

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

   --  Directions of limits

   --  The direction of a limit before the division by its length
   type Raw_Limit is record
      Slack             : Size;    --  Zero if the limit does not use a slack.
      Slack_Coefficient : Factor;
      Width             : Size;
      Free_Value        : Row_Value;  --  The value at the optimum without limits
   end record;

   procedure Find_Direction
     (Given       : Problem;
      Base        : Transformation;
      Free_Values : Vector;
      Constraint  : Positive;
      Direction   : in out Vector;
      Raw         : out Raw_Limit;
      Fits        : out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Constraint <= Constraint_Count (Given)
       and then Base.Input_Count = Given.Input_Count
       and then Base.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Has_Valid_Widths (Base)
       and then Free_Values'First = 1
       and then Free_Values'Last = Base.Expression_Count
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count,
     Post   => Raw.Width <= Given.Input_Count and then Raw.Slack <= Given.Slack_Count
   is
      Slack_Coefficient : Long_Float;
   begin
      Fits := True;
      Raw := (0, 0.0, 0, 0.0);
      if Constraint <= Given.Input_Count then
         Raw.Width := Constraint;
         for Column in 1 .. Constraint loop
            Direction (Column) := Base.Directions (Constraint, Column);
         end loop;
         Raw.Free_Value := Free_Values (Constraint);
      elsif Constraint <= Given.Input_Count + Given.Slack_Count then
         Raw.Slack := Constraint - Given.Input_Count;
         Raw.Slack_Coefficient := Base.Slack_Distance;
         Raw.Free_Value := -1.0;
      else
         declare
            Item  : Row renames Given.Rows (Constraint - Given.Input_Count - Given.Slack_Count);
            Width : Size;
         begin
            Combine (Item, Base, Direction, Width, Fits);
            Raw.Width := Width;
            Raw.Free_Value := Complete_Value (Item, Free_Values, -1.0);
            if Item.Slack /= No_Index then
               Slack_Coefficient := Item.Slack_Coefficient * Base.Slack_Distance;
               Fits := Fits and then Is_Factor (Slack_Coefficient);
               Raw.Slack := Item.Slack + 1;
               Raw.Slack_Coefficient := Clamped (Slack_Coefficient);
            end if;
         end;
      end if;
   end Find_Direction;

   function Scaled (Value : Row_Value; Scale : Factor) return Long_Float
   is (Value * Scale)
   with Post => Scaled'Result in -2.0 ** 310 .. 2.0 ** 310;

   procedure Scale_Direction (Direction : in out Vector; Width : Size; Scale : Factor)
   with Global => null, Pre => Direction'First = 1 and then Width <= Direction'Last
   is
   begin
      for Column in 1 .. Width loop
         Direction (Column) := Clamped (Scaled (Direction (Column), Scale));
      end loop;
   end Scale_Direction;

   --  The reciprocal of the square root. Zero if the length is too small.
   function Reciprocal_Length (Squared_Length : Radicand) return Long_Float
   is (if Squared_Length >= Smallest_Divisor then Square_Root (Squared_Length) / Squared_Length else 0.0);

   --  Calculates the direction of length one of a limit, and its member of the working set.
   procedure Describe
     (Given       : Problem;
      Base        : Transformation;
      Free_Values : Vector;
      Constraint  : Positive;
      Selected    : Side;
      Direction   : in out Vector;
      Item        : out Member;
      Fits        : out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Constraint <= Constraint_Count (Given)
       and then Base.Input_Count = Given.Input_Count
       and then Base.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Has_Valid_Widths (Base)
       and then Free_Values'First = 1
       and then Free_Values'Last = Base.Expression_Count
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count,
     Post   =>
       Item.Constraint = Constraint and then Item.Width <= Given.Input_Count and then Item.Slack <= Given.Slack_Count
   is
      Limits   : constant Limit_Pair := Limits_Of (Given, Constraint);
      Limit    : constant Factor := (if Selected = Upper then Limits.Upper else Limits.Lower);
      Raw      : Raw_Limit;
      Scale    : Long_Float;
      Distance : Long_Float;
   begin
      Item := (Constraint, 0, 0.0, 0, 0.0, 1.0);
      Find_Direction (Given, Base, Free_Values, Constraint, Direction, Raw, Fits);
      if not Fits then
         return;
      end if;
      Scale :=
        Reciprocal_Length (Squared_Length (Direction, Raw.Width) + Raw.Slack_Coefficient * Raw.Slack_Coefficient);
      Fits := Scale >= Scale_Value'First and then Scale <= Scale_Value'Last;
      if not Fits then
         return;
      end if;
      Distance := Scaled (Limit - Raw.Free_Value, Scale);
      Fits := Is_Factor (Distance);
      Scale_Direction (Direction, Raw.Width, Scale);
      Item :=
        (Constraint        => Constraint,
         Slack             => Raw.Slack,
         Slack_Coefficient => Clamped (Scaled (Raw.Slack_Coefficient, Scale)),
         Width             => Raw.Width,
         Distance          => Clamped (Distance),
         Scale             => Scale);
   end Describe;

   --  A multiplier of the problem for a direction of length one. A start of extreme size becomes the largest number.
   --  This does not change the solution.
   function Start_Value (Multiplier : Factor; Scale : Scale_Value) return Factor
   is (Clamped (Multiplier / Scale));

   --  Appends a limit to the working set. Multiplier is in the units of the problem.
   procedure Enter_Limit
     (Given       : Problem;
      Base        : Transformation;
      Free_Values : Vector;
      Constraint  : Positive;
      Selected    : Side;
      Multiplier  : Factor;
      Set         : in out Active_Set;
      Direction   : in out Vector;
      Fits        : out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Constraint <= Constraint_Count (Given)
       and then Base.Input_Count = Given.Input_Count
       and then Base.Expression_Count = Given.Input_Count + Given.Form_Count
       and then Has_Valid_Widths (Base)
       and then Free_Values'First = 1
       and then Free_Values'Last = Base.Expression_Count
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count
       and then Has_Sizes_For (Set, Given)
       and then Is_Valid (Set)
       and then not Is_Dependent (Set),
     Post   => Is_Valid (Set) and then (if Fits then Count (Set) = Count (Set'Old) + 1)
   is
      Is_Slack_Limit : constant Boolean :=
        Constraint > Given.Input_Count and then Constraint <= Given.Input_Count + Given.Slack_Count;
      Item           : Member;
   begin
      Describe (Given, Base, Free_Values, Constraint, Selected, Direction, Item, Fits);
      if Fits then
         Enter (Set, Item, Direction, Selected, Is_Slack_Limit, Start_Value (Multiplier, Item.Scale), Fits);
      end if;
   end Enter_Limit;

   --  Start

   --  Appends the limit that a multiplier of the start selects, if it does not depend on the limits before it.
   procedure Enter_Start
     (Given      : Problem;
      Prepared   : Prepared_Problem;
      Constraint : Positive;
      Multiplier : Factor;
      Set        : in out Active_Set;
      Direction  : in out Vector;
      Fits       : in out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Has_Sizes_For (Prepared, Given)
       and then Has_Valid_Widths (Prepared.Base)
       and then Constraint <= Constraint_Count (Given)
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count
       and then Has_Sizes_For (Set, Given)
       and then Is_Valid (Set)
       and then (if Fits then not Is_Dependent (Set)),
     Post   => Is_Valid (Set) and then (if Fits then not Is_Dependent (Set))
   is
      Selected : constant Side := (if Multiplier > 0.0 then Upper else Lower);
   begin
      if Fits then
         Enter_Limit
           (Given, Prepared.Base, Prepared.Free_Values, Constraint, Selected, Multiplier, Set, Direction, Fits);
         if Fits and then Is_Dependent (Set) then
            Leave (Set, Count (Set), Fits);
         end if;
      end if;
   end Enter_Start;

   function Starts (Given : Problem; Answer : Solution; Row_Lengths : Vector; Index : Positive) return Boolean
   is (Row_Lengths (Index) > 0.0
       and then Selects_Limit (Answer.Row_Multipliers (Index), Given.Rows (Index).Lower, Given.Rows (Index).Upper))
   with
     Pre =>
       Same_Sizes (Given, Answer)
       and then Index <= Given.Row_Count
       and then Row_Lengths'First = 1
       and then Row_Lengths'Last = Given.Row_Count;

   --  Sets a sum to one for each slack that a starting row uses. The other sums are zero.
   procedure Mark_Slacks (Given : Problem; Answer : Solution; Row_Lengths : Vector; Marks : in out Accumulator)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Has_Valid_Indexes (Given)
       and then Row_Lengths'First = 1
       and then Row_Lengths'Last = Given.Row_Count
       and then Marks.Capacity = Given.Slack_Count
   is
   begin
      Start (Marks, Given.Slack_Count);
      for Index in 1 .. Given.Row_Count loop
         pragma Loop_Invariant (Is_Consistent (Marks) and then Marks.Last = Given.Slack_Count);
         if Given.Rows (Index).Slack /= No_Index
           and then Given.Rows (Index).Slack_Coefficient /= 0.0
           and then Starts (Given, Answer, Row_Lengths, Index)
         then
            Set (Marks, Given.Rows (Index).Slack + 1, 1.0);
         end if;
      end loop;
   end Mark_Slacks;

   procedure Start
     (Given      : Problem;
      Prepared   : Prepared_Problem;
      Answer     : Solution;
      Set        : in out Active_Set;
      Direction  : in out Vector;
      Slack_Sums : in out Accumulator;
      Fits       : out Boolean)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Has_Sizes_For (Prepared, Given)
       and then Has_Valid_Widths (Prepared.Base)
       and then Same_Sizes (Given, Answer)
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count
       and then Slack_Sums.Capacity = Given.Slack_Count
       and then Has_Sizes_For (Set, Given)
       and then Is_Valid (Set)
       and then not Is_Dependent (Set),
     Post   => Is_Valid (Set)
   is
      First_Slack : constant Size := Given.Input_Count;
      First_Row   : constant Constraint_Size := Given.Input_Count + Given.Slack_Count;
   begin
      Fits := True;
      Mark_Slacks (Given, Answer, Prepared.Row_Lengths, Slack_Sums);

      --  The limits of the slacks are first, because they are orthogonal.
      for Slack in 1 .. Given.Slack_Count loop
         pragma Loop_Invariant (Is_Valid (Set) and then (if Fits then not Is_Dependent (Set)));
         if Answer.Slack_Multipliers (Slack) < 0.0 then
            Enter_Start
              (Given, Prepared, First_Slack + Slack, Answer.Slack_Multipliers (Slack), Set, Direction, Fits);
         elsif Slack_Sums.Values (Slack) = 0.0 then
            Enter_Start (Given, Prepared, First_Slack + Slack, -Given.Slack_Weight, Set, Direction, Fits);
         end if;
      end loop;
      for Input in 1 .. Given.Input_Count loop
         pragma Loop_Invariant (Is_Valid (Set) and then (if Fits then not Is_Dependent (Set)));
         if Selects_Limit (Answer.Input_Multipliers (Input), Given.Input_Lower (Input), Given.Input_Upper (Input)) then
            Enter_Start (Given, Prepared, Input, Answer.Input_Multipliers (Input), Set, Direction, Fits);
         end if;
      end loop;
      for Index in 1 .. Given.Row_Count loop
         pragma Loop_Invariant (Is_Valid (Set) and then (if Fits then not Is_Dependent (Set)));
         if Starts (Given, Answer, Prepared.Row_Lengths, Index) then
            Enter_Start (Given, Prepared, First_Row + Index, Answer.Row_Multipliers (Index), Set, Direction, Fits);
         end if;
      end loop;
   end Start;

   --  Complete points

   --  Calculates the multipliers in the units of the problem.
   procedure Scale_Multipliers (Set : Active_Set; Scaled_Multipliers : in out Vector; Fits : in out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Valid (Set) and then Scaled_Multipliers'First = 1 and then Scaled_Multipliers'Last = Set.Capacity
   is
      Value : Long_Float;
   begin
      for Position in 1 .. Count (Set) loop
         Value := Scaled (Set.Multipliers (Position), Member_At (Set, Position).Scale);
         Fits := Fits and then Is_Factor (Value);
         Scaled_Multipliers (Position) := Clamped (Value);
      end loop;
   end Scale_Multipliers;

   procedure Store (Value : Long_Float; Target : out Factor; Fits : in out Boolean)
   with Inline, Global => null
   is
   begin
      Fits := Fits and then Is_Factor (Value);
      Target := Clamped (Value);
   end Store;

   --  Calculates the point of the multipliers in the working set, and the values of the expressions and the slacks.
   procedure Calculate_Point (Base : Transformation; Set : Active_Set; Point : in out Point_Data; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Valid (Set)
       and then Has_Valid_Widths (Base)
       and then Base.Input_Count = Point.Input_Count
       and then Base.Expression_Count = Point.Expression_Count
       and then Set.Input_Count = Point.Input_Count
       and then Set.Slack_Count = Point.Slack_Count
       and then Set.Capacity = Point.Capacity
   is
   begin
      Fits := True;
      Combine_Directions (Set, Point.Sums, Point.Slack_Sums);
      for Input in 1 .. Point.Input_Count loop
         Store (Point.Sums.Values (Input) - Base.Shift (Input), Point.Inputs (Input), Fits);
      end loop;
      for Slack in 1 .. Point.Slack_Count loop
         Store
           ((Point.Slack_Sums.Values (Slack) - Base.Slack_Shift) * Base.Slack_Distance,
            Point.Slack_Values (Slack),
            Fits);
      end loop;
      Evaluate_Expressions (Base, Point.Inputs, Point.Values, Fits);
      Scale_Multipliers (Set, Point.Multipliers, Fits);
   end Calculate_Point;

   --  Writes the multipliers of the working set. Each one must select a limit that exists.
   procedure Write_Multipliers
     (Given              : Problem;
      Set                : Active_Set;
      Scaled_Multipliers : Vector;
      Input_Multipliers  : out Vector;
      Slack_Multipliers  : out Vector;
      Row_Multipliers    : out Vector)
   with
     Global => null,
     Pre    =>
       Has_Sizes_For (Set, Given)
       and then Is_Valid (Set)
       and then Scaled_Multipliers'First = 1
       and then Scaled_Multipliers'Last = Set.Capacity
       and then Input_Multipliers'First = 1
       and then Input_Multipliers'Last = Given.Input_Count
       and then Slack_Multipliers'First = 1
       and then Slack_Multipliers'Last = Given.Slack_Count
       and then Row_Multipliers'First = 1
       and then Row_Multipliers'Last = Given.Row_Count,
     Post   =>
       Select_Input_Limits (Input_Multipliers, Given.Input_Lower, Given.Input_Upper)
       and then Select_Slack_Limits (Slack_Multipliers)
       and then Select_Row_Limits (Row_Multipliers, Given.Rows)
   is
      First_Row  : constant Constraint_Size := Given.Input_Count + Given.Slack_Count;
      Constraint : Constraint_Index;
      Multiplier : Factor;
      Limits     : Limit_Pair;
   begin
      Clear (Input_Multipliers);
      Clear (Slack_Multipliers);
      Clear (Row_Multipliers);
      for Position in 1 .. Count (Set) loop
         pragma Loop_Invariant (Select_Input_Limits (Input_Multipliers, Given.Input_Lower, Given.Input_Upper));
         pragma Loop_Invariant (Select_Slack_Limits (Slack_Multipliers));
         pragma Loop_Invariant (Select_Row_Limits (Row_Multipliers, Given.Rows));
         Constraint := Member_At (Set, Position).Constraint;
         Multiplier := Scaled_Multipliers (Position);
         Limits := Limits_Of (Given, Constraint);
         if Selects_Limit (Multiplier, Limits.Lower, Limits.Upper) then
            if Constraint <= Given.Input_Count then
               Input_Multipliers (Constraint) := Multiplier;
            elsif Constraint <= First_Row then
               Slack_Multipliers (Constraint - Given.Input_Count) := Multiplier;
            else
               Row_Multipliers (Constraint - First_Row) := Multiplier;
            end if;
         end if;
      end loop;
   end Write_Multipliers;

   procedure Write_Point (Values, Slack_Values : Vector; Inputs, Slacks : out Vector)
   with
     Global => null,
     Pre    =>
       Values'First = 1
       and then Slack_Values'First = 1
       and then Inputs'First = 1
       and then Slacks'First = 1
       and then Inputs'Last <= Values'Last
       and then Slacks'Last <= Slack_Values'Last
   is
   begin
      for Input in Inputs'Range loop
         Inputs (Input) := Values (Input);
      end loop;
      for Slack in Slacks'Range loop
         Slacks (Slack) := Slack_Values (Slack);
      end loop;
   end Write_Point;

   --  Violated limits

   type Candidate is record
      Constraint : Constraint_Size;  --  Zero if there is no violated limit
      Selected   : Side;
      Badness    : Long_Float;       --  The squared violation divided by the squared length of the row
   end record;

   function Squared_Ratio (Value : Row_Value; Squared_Length : Factor) return Long_Float
   is (Value * Value / Squared_Length)
   with Pre => Squared_Length >= Smallest_Divisor;

   --  Replaces Worst if the value violates one of its limits more.
   procedure Compare
     (Value        : Row_Value;
      Lower_Limit  : Factor;
      Upper_Limit  : Factor;
      Length       : Factor;
      Constraint   : Positive;
      Current_Side : Side;
      Violation    : Factor;
      Worst        : in out Candidate)
   with
     Inline,
     Global => null,
     Pre    => Constraint <= Constraint_Size'Last,
     Post   =>
       Worst = Worst'Old or else (Worst.Constraint = Constraint and then Worst.Selected /= None)
   is
      Above    : constant Long_Float := Value - Upper_Limit;
      Below    : constant Long_Float := Lower_Limit - Value;
      Selected : Side := None;
      Excess   : Row_Value := 0.0;
      Badness  : Long_Float;
   begin
      if Above > Violation and then Upper_Exists (Upper_Limit) then
         Selected := Upper;
         Excess := Above;
      elsif Below > Violation and then Lower_Exists (Lower_Limit) then
         Selected := Lower;
         Excess := Below;
      end if;
      if Selected /= None and then Current_Side = None and then Length >= Smallest_Divisor then
         Badness := Squared_Ratio (Excess, Length);
         if Badness > Worst.Badness then
            Worst := (Constraint, Selected, Badness);
         end if;
      end if;
   end Compare;

   --  The constraint of a row is its index plus First_Row.
   procedure Compare_Rows
     (Rows         : Row_Vector;
      Values       : Vector;
      Slack_Values : Vector;
      Lengths      : Vector;
      First_Row    : Constraint_Size;
      Sides        : Side_Vector;
      Violation    : Factor;
      Worst        : in out Candidate)
   with
     Global => null,
     Pre    =>
       Rows'First = 1
       and then Rows'Last in Size
       and then First_Row <= 2 * Largest_Size
       and then Values'First = 1
       and then Values'Last in Expression_Size
       and then Slack_Values'First = 1
       and then Slack_Values'Last in Size
       and then (for all Item of Rows => Has_Valid_Indexes (Item, Values'Last, Slack_Values'Last))
       and then Lengths'First = 1
       and then Lengths'Last = Rows'Last
       and then Sides'First = 1
       and then Sides'Last = First_Row + Rows'Last
       and then Worst.Constraint <= First_Row
       and then (if Worst.Constraint > 0 then Worst.Selected /= None),
     Post   => Worst.Constraint <= First_Row + Rows'Last and then (if Worst.Constraint > 0 then Worst.Selected /= None)
   is
      Slack_Value : Factor;
   begin
      for Index in Rows'Range loop
         pragma Loop_Invariant
           (Worst.Constraint < First_Row + Index and then (if Worst.Constraint > 0 then Worst.Selected /= None));
         pragma Assert (Has_Valid_Indexes (Rows (Index), Values'Last, Slack_Values'Last));
         Slack_Value := (if Rows (Index).Slack = No_Index then 0.0 else Slack_Values (Rows (Index).Slack + 1));
         Compare
           (Complete_Value (Rows (Index), Values, Slack_Value),
            Rows (Index).Lower,
            Rows (Index).Upper,
            Lengths (Index),
            First_Row + Index,
            Sides (First_Row + Index),
            Violation,
            Worst);
      end loop;
   end Compare_Rows;

   procedure Find_Violation
     (Given              : Problem;
      Values             : Vector;
      Slack_Values       : Vector;
      Expression_Lengths : Vector;
      Row_Lengths        : Vector;
      Slack_Length       : Factor;
      Sides              : Side_Vector;
      Violation          : Factor;
      Worst              : out Candidate)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Values'First = 1
       and then Values'Last = Given.Input_Count + Given.Form_Count
       and then Slack_Values'First = 1
       and then Slack_Values'Last = Given.Slack_Count
       and then Expression_Lengths'First = 1
       and then Expression_Lengths'Last = Values'Last
       and then Row_Lengths'First = 1
       and then Row_Lengths'Last = Given.Row_Count
       and then Sides'First = 1
       and then Sides'Last = Constraint_Count (Given),
     Post   =>
       Worst.Constraint <= Constraint_Count (Given) and then (if Worst.Constraint > 0 then Worst.Selected /= None)
   is
      First_Slack : constant Size := Given.Input_Count;
      First_Row   : constant Constraint_Size := Given.Input_Count + Given.Slack_Count;
   begin
      Worst := (0, None, 0.0);
      for Input in 1 .. Given.Input_Count loop
         pragma Loop_Invariant
           (Worst.Constraint < Input and then (if Worst.Constraint > 0 then Worst.Selected /= None));
         Compare
           (Values (Input),
            Given.Input_Lower (Input),
            Given.Input_Upper (Input),
            Expression_Lengths (Input),
            Input,
            Sides (Input),
            Violation,
            Worst);
      end loop;
      for Slack in 1 .. Given.Slack_Count loop
         pragma Loop_Invariant
           (Worst.Constraint < First_Slack + Slack and then (if Worst.Constraint > 0 then Worst.Selected /= None));
         Compare
           (Slack_Values (Slack),
            0.0,
            Infinite_Limit,
            Slack_Length,
            First_Slack + Slack,
            Sides (First_Slack + Slack),
            Violation,
            Worst);
      end loop;
      Compare_Rows
        (Given.Rows, Values, Slack_Values, Row_Lengths, First_Row, Sides, Violation, Worst);
   end Find_Violation;

   --  Iterations

   --  Stores the complete point of the working set in Answer. Then it appends the limit with the largest violation.
   procedure Complete
     (Given     : Problem;
      Prepared  : Prepared_Problem;
      Violation : Factor;
      Set       : in out Active_Set;
      Point     : in out Point_Data;
      Direction : in out Vector;
      Answer    : in out Solution;
      Status    : out Outcome)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Has_Sizes_For (Prepared, Given)
       and then Has_Valid_Widths (Prepared.Base)
       and then Has_Sizes_For (Set, Given)
       and then Has_Sizes_For (Point, Given)
       and then Point.Capacity = Set.Capacity
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count
       and then Same_Sizes (Given, Answer)
       and then Has_Correct_Signs (Given, Answer)
       and then Is_Valid (Set)
       and then not Is_Dependent (Set),
     Post   =>
       Is_Valid (Set) and then Has_Correct_Signs (Given, Answer) and then Status in Solved | Too_Large | Iteration_Limit
   is
      Worst : Candidate;
      Fits  : Boolean;
   begin
      Calculate_Point (Prepared.Base, Set, Point, Fits);
      if not Fits then
         Status := Too_Large;
         return;
      end if;
      Write_Point (Point.Values, Point.Slack_Values, Answer.Inputs, Answer.Slacks);
      Write_Multipliers
        (Given,
         Set,
         Point.Multipliers,
         Answer.Input_Multipliers,
         Answer.Slack_Multipliers,
         Answer.Row_Multipliers);
      Find_Violation
        (Given,
         Point.Values,
         Point.Slack_Values,
         Prepared.Expression_Lengths,
         Prepared.Row_Lengths,
         Clamped (Scaled (Prepared.Base.Slack_Distance, Prepared.Base.Slack_Distance)),
         Set.Sides,
         Violation,
         Worst);
      if Worst.Constraint = 0 then
         Status := Solved;
         return;
      end if;
      Enter_Limit
        (Given,
         Prepared.Base,
         Prepared.Free_Values,
         Worst.Constraint,
         Worst.Selected,
         0.0,
         Set,
         Direction,
         Fits);
      Status := (if Fits then Iteration_Limit else Too_Large);
   end Complete;

   --  One iteration. The status is Iteration_Limit if more iterations are necessary.
   procedure Iterate
     (Given     : Problem;
      Prepared  : Prepared_Problem;
      Violation : Factor;
      Set       : in out Active_Set;
      Point     : in out Point_Data;
      Direction : in out Vector;
      Answer    : in out Solution;
      Status    : out Outcome)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Has_Sizes_For (Prepared, Given)
       and then Has_Valid_Widths (Prepared.Base)
       and then Has_Sizes_For (Set, Given)
       and then Has_Sizes_For (Point, Given)
       and then Point.Capacity = Set.Capacity
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count
       and then Same_Sizes (Given, Answer)
       and then Has_Correct_Signs (Given, Answer)
       and then Is_Valid (Set),
     Post   =>
       Is_Valid (Set)
       and then Has_Correct_Signs (Given, Answer)
       and then Status in Solved | Infeasible | Too_Large | Iteration_Limit
   is
      Fits     : Boolean;
      Blocking : Term_Count;
   begin
      if Is_Dependent (Set) then
         Move_Dependent (Set, Blocking, Fits);
         if Fits and then Blocking = 0 then
            Status := Infeasible;
            return;
         elsif Fits then
            Exchange (Set, Blocking, Direction, Fits);
         end if;
      else
         Find_Targets (Set, Fits);
         if Fits then
            Move_To_Targets (Set, Blocking);
            if Blocking = 0 then
               Complete (Given, Prepared, Violation, Set, Point, Direction, Answer, Status);
               return;
            end if;
            Leave (Set, Blocking, Fits);
         end if;
      end if;
      Status := (if Fits then Iteration_Limit else Too_Large);
   end Iterate;

   --  Preparation

   procedure Clear (Prepared : out Prepared_Problem)
   with Global => null, Post => Has_Valid_Widths (Prepared.Base)
   is
   begin
      Clear (Prepared.Expression_Lengths);
      Clear (Prepared.Row_Lengths);
      Clear (Prepared.Free_Values);
      Clear (Prepared.Base);
   end Clear;

   procedure Clear (Point : out Point_Data)
   with Global => null
   is
   begin
      Clear (Point.Inputs);
      Clear (Point.Values);
      Clear (Point.Slack_Values);
      Clear (Point.Multipliers);
      Clear (Point.Sums);
      Clear (Point.Slack_Sums);
   end Clear;

   --  Transforms the problem, measures the rows and calculates the optimum without limits. Status is
   --  Iteration_Limit if the iterations can start. Point and Direction are memory for the calculation.
   procedure Prepare
     (Given     : Problem;
      Violation : Factor;
      Prepared  : in out Prepared_Problem;
      Point     : in out Point_Data;
      Direction : in out Vector;
      Status    : out Outcome)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Has_Sizes_For (Prepared, Given)
       and then Has_Valid_Widths (Prepared.Base)
       and then Has_Sizes_For (Point, Given)
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count,
     Post   =>
       Has_Valid_Widths (Prepared.Base)
       and then Status in Not_Convex | Too_Large | Infeasible | Iteration_Limit
   is
      Transformation_Status : Merit.Least_Distance.Outcome;
      Fits                  : Boolean := True;
   begin
      Transform (Given, Prepared.Base, Point.Sums, Transformation_Status);
      pragma Assert (Has_Valid_Widths (Prepared.Base));
      if Transformation_Status /= Transformed then
         Status := (if Transformation_Status = Not_Convex then Not_Convex else Too_Large);
         return;
      end if;
      Measure_Expressions (Prepared.Base, Prepared.Expression_Lengths, Direction, Fits);
      Measure_Rows
        (Given, Prepared.Base, Prepared.Expression_Lengths, Prepared.Row_Lengths, Direction, Fits);
      for Input in 1 .. Given.Input_Count loop
         Point.Inputs (Input) := -Prepared.Base.Shift (Input);
      end loop;
      Evaluate_Expressions (Prepared.Base, Point.Inputs, Prepared.Free_Values, Fits);
      Status :=
        (if not Fits
         then Too_Large
         elsif Has_Contradiction (Given, Prepared.Row_Lengths, Violation)
         then Infeasible
         else Iteration_Limit);
   end Prepare;

   --  Writes the optimum without limits. Its slacks are -1, and its multipliers are zero.
   procedure Write_Free_Point (Free_Values : Vector; Answer : out Solution)
   with
     Global => null,
     Pre    => Free_Values'First = 1 and then Free_Values'Last >= Answer.Input_Count,
     Post   => Has_Zero_Multipliers (Answer)
   is
   begin
      Clear (Answer);
      for Input in 1 .. Answer.Input_Count loop
         Answer.Inputs (Input) := Free_Values (Input);
      end loop;
      for Slack in 1 .. Answer.Slack_Count loop
         Answer.Slacks (Slack) := -1.0;
      end loop;
   end Write_Free_Point;

   --  Solves a problem with valid data. Set is empty at the start.
   procedure Solve_Valid
     (Given      : Problem;
      Limits     : Solver_Limits;
      Answer     : in out Solution;
      Prepared   : in out Prepared_Problem;
      Set        : in out Active_Set;
      Point      : in out Point_Data;
      Direction  : in out Vector;
      Iterations : out Natural;
      Status     : out Outcome)
   with
     Global => null,
     Pre    =>
       Has_Valid_Indexes (Given)
       and then Has_Sizes_For (Prepared, Given)
       and then Has_Valid_Widths (Prepared.Base)
       and then Has_Sizes_For (Set, Given)
       and then Has_Sizes_For (Point, Given)
       and then Point.Capacity = Set.Capacity
       and then Direction'First = 1
       and then Direction'Last = Given.Input_Count
       and then Same_Sizes (Given, Answer)
       and then Is_Valid (Set)
       and then not Is_Dependent (Set),
     Post   =>
       Has_Correct_Signs (Given, Answer)
       and then Iterations <= Limits.Max_Iterations
       and then Status /= Invalid_Data
   is
      Fits : Boolean;
   begin
      Iterations := 0;
      Prepare (Given, Limits.Violation, Prepared, Point, Direction, Status);
      if Status in Not_Convex | Too_Large then
         Clear (Answer);
         return;
      elsif Status = Infeasible then
         Write_Free_Point (Prepared.Free_Values, Answer);
         return;
      end if;
      Start (Given, Prepared, Answer, Set, Direction, Point.Slack_Sums, Fits);
      Write_Free_Point (Prepared.Free_Values, Answer);
      if not Fits then
         Status := Too_Large;
         return;
      end if;
      for Iteration in 1 .. Limits.Max_Iterations loop
         pragma Loop_Invariant (Is_Valid (Set) and then Has_Correct_Signs (Given, Answer));
         Iterations := Iteration;
         Iterate (Given, Prepared, Limits.Violation, Set, Point, Direction, Answer, Status);
         exit when Status /= Iteration_Limit;
      end loop;
   end Solve_Valid;

   procedure Solve
     (Given      : Problem;
      Limits     : Solver_Limits;
      Answer     : in out Solution;
      Work       : out Workspace;
      Iterations : out Natural;
      Status     : out Outcome) is
   begin
      Clear (Work.Prepared);
      Clear (Work.Set);
      Clear (Work.Point);
      Clear (Work.Direction);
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
         Iterations := 0;
         Status := Invalid_Data;
      else
         Solve_Valid
           (Given,
            Limits,
            Answer,
            Work.Prepared,
            Work.Set,
            Work.Point,
            Work.Direction,
            Iterations,
            Status);
      end if;
   end Solve;

end Merit.Solver;
