package body Merit.Working_Set with SPARK_Mode is

   --  A smaller change of a multiplier in a dependent set is only rounding error.
   Smallest_Change : constant := 1.0E-11;

   function Is_Valid (Set : Active_Set) return Boolean
   is (Is_Consistent (Set.Factors)
       and then Is_Valid (Set.Members)
       and then (if Set.Factors.Count > 0 then Set.Constraint_Count > 0));

   procedure Clear (Sides : out Side_Vector)
   with Global => null, Relaxed_Initialization => Sides, Post => Sides'Initialized
   is
   begin
      for Index in Sides'Range loop
         Sides (Index) := None;
         pragma Loop_Invariant (for all Earlier in Sides'First .. Index => Sides (Earlier)'Initialized);
      end loop;
   end Clear;

   procedure Clear (Set : out Active_Set) is
   begin
      Clear (Set.Sides);
      Clear (Set.Factors);
      Clear (Set.Members);
      Clear (Set.Directions);
      Clear (Set.Multipliers);
      Clear (Set.Targets);
      Clear (Set.Distances);
      Clear (Set.Forward);
      Clear (Set.Products);
      Clear (Set.Sums);
   end Clear;

   function Member_At (Set : Active_Set; Position : Positive) return Member is
   begin
      pragma Assert (Set.Factors.Count > 0);
      pragma Assert (Set.Members.Constraint_Count > 0);
      return Member_At (Set.Members, Position);
   end Member_At;

   function Side_At (Sides : Side_Vector; Members : Member_List; Position : Positive) return Side
   is (Sides (Member_At (Members, Position).Constraint))
   with
     Pre =>
       Is_Valid (Members)
       and then Position <= Members.Capacity
       and then Members.Constraint_Count > 0
       and then Sides'First = 1
       and then Sides'Last = Members.Constraint_Count;

   --  More than zero if the sign of the value is correct for the side.
   function Signed (Value : Factor; Selected : Side) return Factor
   is (if Selected = Upper then Value else -Value);

   --  Appending and removing

   function Coefficient_Product (Left, Right : Member) return Long_Float
   is (if Left.Slack /= 0 and then Left.Slack = Right.Slack
       then Left.Slack_Coefficient * Right.Slack_Coefficient
       else 0.0)
   with Post => Coefficient_Product'Result in -2.0 ** 200 .. 2.0 ** 200;

   --  Calculates the scalar products of a new direction with the directions of the set.
   procedure Multiply
     (Members    : Member_List;
      Directions : Matrix;
      Count      : Term_Count;
      Added      : Member;
      Direction  : Vector;
      Products   : in out Vector;
      Fits       : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Valid (Members)
       and then Count <= Members.Capacity
       and then Is_Member_Of (Added, Members)
       and then Directions'First (1) = 1
       and then Directions'First (2) = 1
       and then Directions'Last (1) = Members.Capacity
       and then Directions'Last (2) = Members.Input_Count
       and then Direction'First = 1
       and then Direction'Last = Members.Input_Count
       and then Products'First = 1
       and then Products'Last = Members.Capacity
   is
      Product : Total;
      Value   : Long_Float;
   begin
      Fits := True;
      for Position in 1 .. Count loop
         declare
            Other : constant Member := Member_At (Members, Position);
         begin
            Product := 0.0;
            if Other.Width > 0 then
               Product :=
                 Row_Product
                   (Directions, Slot_At (Members, Position), Direction, Size'Min (Added.Width, Other.Width));
            end if;
            Value := Product + Coefficient_Product (Added, Other);
            Fits := Fits and then Is_Factor (Value);
            Products (Position) := Clamped (Value);
         end;
      end loop;
   end Multiply;

   procedure Copy_To_Row (Target : in out Matrix; Row : Positive; Source : Vector; Width : Size)
   with
     Global => null,
     Pre    =>
       Row in Target'Range (1)
       and then Target'First (2) = 1
       and then Source'First = 1
       and then Width <= Target'Last (2)
       and then Width <= Source'Last
   is
   begin
      for Column in 1 .. Width loop
         Target (Row, Column) := Source (Column);
      end loop;
   end Copy_To_Row;

   procedure Copy_From_Row (Target : in out Vector; Source : Matrix; Row : Positive; Width : Size)
   with
     Global => null,
     Pre    =>
       Row in Source'Range (1)
       and then Source'First (2) = 1
       and then Target'First = 1
       and then Width <= Source'Last (2)
       and then Width <= Target'Last
   is
   begin
      for Column in 1 .. Width loop
         Target (Column) := Source (Row, Column);
      end loop;
   end Copy_From_Row;

   procedure Enter
     (Set            : in out Active_Set;
      Item           : Member;
      Direction      : Vector;
      Selected       : Side;
      Is_Slack_Limit : Boolean;
      Multiplier     : Factor;
      Fits           : out Boolean)
   is
      Position : constant Positive := Set.Factors.Count + 1;
   begin
      if Is_Slack_Limit and then Set.Factors.Leading = Set.Factors.Count and then Position < Set.Capacity then
         Append_Orthogonal (Set.Factors);
      else
         Multiply (Set.Members, Set.Directions, Set.Factors.Count, Item, Direction, Set.Products, Fits);
         if Fits then
            Append
              (Set.Factors,
               Set.Products,
               Clamped (Squared_Length (Direction, Item.Width) + Coefficient_Product (Item, Item)),
               Fits);
         end if;
         if not Fits then
            return;
         end if;
      end if;
      Store (Set.Members, Position, Item);
      Copy_To_Row (Set.Directions, Slot_At (Set.Members, Position), Direction, Item.Width);
      Set.Sides (Item.Constraint) := Selected;
      Set.Multipliers (Position) := Multiplier;
      Set.Distances (Position) := Item.Distance;
      Solve_Lower (Set.Factors, Position, Set.Distances, Set.Forward, Fits);
   end Enter;

   --  Moves the elements after a position up by one.
   procedure Shift (Values : in out Vector; Position, Last : Positive)
   with Global => null, Pre => Values'First = 1 and then Position <= Last and then Last <= Values'Last
   is
   begin
      for Index in Position .. Last - 1 loop
         Values (Index) := Values (Index + 1);
      end loop;
   end Shift;

   procedure Leave (Set : in out Active_Set; Position : Positive; Fits : out Boolean) is
      Last : constant Positive := Set.Factors.Count;
   begin
      Set.Sides (Member_At (Set.Members, Position).Constraint) := None;
      Remove (Set.Factors, Position, Fits);
      Release (Set.Members, Position, Last);
      Shift (Set.Multipliers, Position, Last);
      Shift (Set.Distances, Position, Last);
      if Fits then
         Solve_Lower (Set.Factors, Position, Set.Distances, Set.Forward, Fits);
      end if;
   end Leave;

   procedure Exchange (Set : in out Active_Set; Position : Positive; Direction : in out Vector; Fits : out Boolean) is
      Last       : constant Positive := Set.Factors.Count;
      Item       : constant Member := Member_At (Set, Last);
      Selected   : constant Side := Side_At (Set.Sides, Set.Members, Last);
      Multiplier : constant Factor := Set.Multipliers (Last);
   begin
      Copy_From_Row (Direction, Set.Directions, Slot_At (Set.Members, Last), Item.Width);
      Leave (Set, Last, Fits);
      if Fits then
         Leave (Set, Position, Fits);
      end if;
      if Fits then
         Enter (Set, Item, Direction, Selected, False, Multiplier, Fits);
      end if;
   end Exchange;

   --  Multipliers

   procedure Find_Targets (Set : in out Active_Set; Fits : out Boolean) is
   begin
      Solve_Upper (Set.Factors, Set.Forward, Set.Targets, Set.Sums, Fits);
   end Find_Targets;

   subtype Fraction is Long_Float range 0.0 .. 1.0;

   --  The part of the way from a multiplier to its target where it is zero
   function Way_To_Zero (Current, Target : Factor) return Fraction
   is (Long_Float'Min (1.0, Current / (Current - Target)))
   with Pre => Current >= 0.0 and then Target < 0.0;

   function Value_Between (Current, Target : Factor; Part : Fraction) return Factor
   is (Clamped (Current + Part * (Target - Current)));

   procedure Find_Blocking_Target
     (Set : Active_Set; Blocking : out Term_Count; Step : out Fraction)
   with
     Global => null,
     Pre    => Is_Valid (Set),
     Post   => Blocking <= Count (Set)
   is
      Current   : Factor;
      Target    : Factor;
      Selected  : Side;
      Candidate : Fraction;
   begin
      Blocking := 0;
      Step := 1.0;
      for Position in 1 .. Set.Factors.Count loop
         pragma Loop_Invariant (Blocking < Position);
         Selected := Side_At (Set.Sides, Set.Members, Position);
         Target := Signed (Set.Targets (Position), Selected);
         if Target < 0.0 then
            Current := Factor'Max (0.0, Signed (Set.Multipliers (Position), Selected));
            Candidate := Way_To_Zero (Current, Target);
            if Blocking = 0 or else Candidate < Step then
               Step := Candidate;
               Blocking := Position;
            end if;
         end if;
      end loop;
   end Find_Blocking_Target;

   procedure Move (Multipliers : in out Vector; Targets : Vector; Step : Fraction; Count : Term_Count)
   with
     Global => null,
     Pre    =>
       Multipliers'First = 1
       and then Targets'First = 1
       and then Count <= Multipliers'Last
       and then Count <= Targets'Last
   is
   begin
      for Position in 1 .. Count loop
         Multipliers (Position) := Value_Between (Multipliers (Position), Targets (Position), Step);
      end loop;
   end Move;

   procedure Copy (Target : in out Vector; Source : Vector; Count : Term_Count)
   with
     Global => null,
     Pre    =>
       Target'First = 1 and then Source'First = 1 and then Count <= Target'Last and then Count <= Source'Last
   is
   begin
      for Position in 1 .. Count loop
         Target (Position) := Source (Position);
      end loop;
   end Copy;

   procedure Move_To_Targets (Set : in out Active_Set; Blocking : out Term_Count) is
      Step : Fraction;
   begin
      Find_Blocking_Target (Set, Blocking, Step);
      if Blocking > 0 then
         Move (Set.Multipliers, Set.Targets, Step, Set.Factors.Count);
      else
         Copy (Set.Multipliers, Set.Targets, Set.Factors.Count);
      end if;
   end Move_To_Targets;

   --  The increase of the last multiplier that makes another one zero. Change is the change of the other one for an
   --  increase of one.
   function Step_To_Zero (Current, Change : Factor) return Factor
   is (Clamped (Current / (-Change)))
   with Pre => Change < -Smallest_Change;

   function Changed (Value, Step, Coefficient : Factor) return Factor
   is (Clamped (Value - Step * Coefficient));

   --  Products contains the coefficients of the last direction in terms of the others.
   procedure Find_Blocking_Dependence
     (Set : Active_Set; Last_Side : Side; Blocking : out Term_Count; Step : out Factor)
   with
     Global => null,
     Pre    => Is_Valid (Set) and then Count (Set) > 0,
     Post   => Blocking < Count (Set)
   is
      Selected  : Side;
      Change    : Factor;
      Candidate : Factor;
   begin
      Blocking := 0;
      Step := 0.0;
      for Position in 1 .. Set.Factors.Count - 1 loop
         pragma Loop_Invariant (Blocking < Position);
         Selected := Side_At (Set.Sides, Set.Members, Position);
         Change := Signed (-Signed (Set.Products (Position), Last_Side), Selected);
         if Change < -Smallest_Change then
            Candidate := Step_To_Zero (Factor'Max (0.0, Signed (Set.Multipliers (Position), Selected)), Change);
            if Blocking = 0 or else Candidate < Step then
               Step := Candidate;
               Blocking := Position;
            end if;
         end if;
      end loop;
   end Find_Blocking_Dependence;

   procedure Move_Dependent (Set : in out Active_Set; Blocking : out Term_Count; Fits : out Boolean) is
      Last      : constant Positive := Set.Factors.Count;
      Last_Side : constant Side := Side_At (Set.Sides, Set.Members, Last);
      Step      : Factor;
   begin
      Blocking := 0;
      Find_Dependence (Set.Factors, Set.Products, Set.Sums, Fits);
      if not Fits then
         return;
      end if;
      Find_Blocking_Dependence (Set, Last_Side, Blocking, Step);
      if Blocking > 0 then
         for Position in 1 .. Last - 1 loop
            Set.Multipliers (Position) :=
              Changed (Set.Multipliers (Position), Step, Signed (Set.Products (Position), Last_Side));
         end loop;
         Set.Multipliers (Last) := Changed (Set.Multipliers (Last), -Step, Signed (1.0, Last_Side));
      end if;
   end Move_Dependent;

   procedure Combine_Directions (Set : Active_Set; Sums, Slack_Sums : in out Accumulator) is
   begin
      Start (Sums, Set.Input_Count);
      Start (Slack_Sums, Set.Slack_Count);
      for Position in 1 .. Set.Factors.Count loop
         pragma Loop_Invariant (Is_Consistent (Sums) and then Sums.Last = Set.Input_Count);
         pragma Loop_Invariant (Is_Consistent (Slack_Sums) and then Slack_Sums.Last = Set.Slack_Count);
         pragma Loop_Invariant (Sums.Terms <= Position and then Slack_Sums.Terms <= Position);
         declare
            Item : constant Member := Member_At (Set.Members, Position);
         begin
            if Item.Width > 0 then
               Add_Row
                 (Sums, -Set.Multipliers (Position), Set.Directions, Slot_At (Set.Members, Position), Item.Width);
            end if;
            if Item.Slack > 0 then
               Add_Product (Slack_Sums, Item.Slack, -Set.Multipliers (Position), Item.Slack_Coefficient);
            end if;
         end;
      end loop;
   end Combine_Directions;

end Merit.Working_Set;
