with Merit.Arithmetic;     use Merit.Arithmetic;
with Merit.Enclosures;     use Merit.Enclosures;
with Merit.Member_Lists;   use Merit.Member_Lists;
with Merit.Problems;       use Merit.Problems;
with Merit.Working_Factor; use Merit.Working_Factor;

--  The working set with its multipliers. docs/solver.md describes it. This package does not use the problem, only the
--  directions and the distances of the limits.

package Merit.Working_Set with SPARK_Mode is

   type Side is (None, Lower, Upper);
   type Side_Vector is array (Positive range <>) of Side;

   --  Vectors with the length Capacity are in the order of the positions, if there is no other comment.
   type Active_Set
     (Capacity : Capacity_Range; Input_Count, Slack_Count : Size; Constraint_Count : Constraint_Size)
   is record
      Sides       : Side_Vector (1 .. Constraint_Count);  --  In the order of the constraints
      Factors     : Factorization (Capacity);
      Members     : Member_List (Capacity, Input_Count, Slack_Count, Constraint_Count);
      Directions  : Matrix (1 .. Capacity, 1 .. Input_Count);  --  In the order of the slots
      Multipliers : Vector (1 .. Capacity);
      Targets     : Vector (1 .. Capacity);
      Distances   : Vector (1 .. Capacity);
      Forward     : Vector (1 .. Capacity);  --  The solution of L Forward = -Distances
      Products    : Vector (1 .. Capacity);  --  Memory for calculations
      Sums        : Accumulator (Capacity);  --  Memory for calculations
   end record;

   function Count (Set : Active_Set) return Term_Count
   is (Set.Factors.Count);

   --  True if the last limit depends on the others.
   function Is_Dependent (Set : Active_Set) return Boolean
   is (Set.Factors.Is_Dependent);

   --  True if each index in the set is in its range. The body hides the definition from the provers.
   function Is_Valid (Set : Active_Set) return Boolean
   with Ghost, Global => null, Post => (if Is_Valid'Result then Count (Set) <= Set.Capacity);

   procedure Clear (Set : out Active_Set)
   with
     Global => null,
     Post   => Is_Valid (Set) and then Count (Set) = 0 and then not Is_Dependent (Set);

   function Member_At (Set : Active_Set; Position : Positive) return Member
   with
     Inline,
     Global => null,
     Pre    => Is_Valid (Set) and then Position <= Count (Set),
     Post   =>
       Is_Member_Of (Member_At'Result, Set.Members)
       and then Member_At'Result.Constraint <= Set.Constraint_Count;

   --  Appends a limit that is not in the set. Is_Slack_Limit is True for a limit of a slack variable: its direction is
   --  orthogonal to the directions of the other limits of this type.
   procedure Enter
     (Set            : in out Active_Set;
      Item           : Member;
      Direction      : Vector;
      Selected       : Side;
      Is_Slack_Limit : Boolean;
      Multiplier     : Factor;
      Fits           : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Valid (Set)
       and then not Is_Dependent (Set)
       and then Is_Member_Of (Item, Set.Members)
       and then Item.Constraint <= Set.Constraint_Count
       and then Direction'First = 1
       and then Direction'Last = Set.Input_Count,
     Post   => Is_Valid (Set) and then (if Fits then Count (Set) = Count (Set'Old) + 1);

   --  Removes a limit. If the last one is dependent, it is the only one that can leave.
   procedure Leave (Set : in out Active_Set; Position : Positive; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Valid (Set)
       and then Position <= Count (Set)
       and then (if Is_Dependent (Set) then Position = Count (Set)),
     Post   => Is_Valid (Set) and then Count (Set) = Count (Set'Old) - 1 and then not Is_Dependent (Set);

   --  Removes a limit on which the last one depends. Then it appends the last one again, because its row in the
   --  factorization is not accurate enough for an update. Direction is memory for the calculation.
   procedure Exchange (Set : in out Active_Set; Position : Positive; Direction : in out Vector; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Is_Valid (Set)
       and then Is_Dependent (Set)
       and then Position < Count (Set)
       and then Direction'First = 1
       and then Direction'Last = Set.Input_Count,
     Post   => Is_Valid (Set);

   --  Calculates the multipliers of the optimum with the limits of the set as equations.
   procedure Find_Targets (Set : in out Active_Set; Fits : out Boolean)
   with
     Global => null,
     Pre    => Is_Valid (Set) and then not Is_Dependent (Set),
     Post   => Is_Valid (Set) and then Count (Set) = Count (Set'Old) and then not Is_Dependent (Set);

   --  Moves the multipliers toward the targets until the first one is zero. Blocking is its position. If all targets
   --  have the correct sign, Blocking is zero, and the multipliers become the targets.
   procedure Move_To_Targets (Set : in out Active_Set; Blocking : out Term_Count)
   with
     Global => null,
     Pre    => Is_Valid (Set) and then not Is_Dependent (Set),
     Post   =>
       Is_Valid (Set)
       and then Count (Set) = Count (Set'Old)
       and then not Is_Dependent (Set)
       and then Blocking <= Count (Set);

   --  Increases the multiplier of a dependent limit until another multiplier is zero. The point does not change.
   --  Blocking is the position of this other one, or zero if there is none.
   procedure Move_Dependent (Set : in out Active_Set; Blocking : out Term_Count; Fits : out Boolean)
   with
     Global => null,
     Pre    => Is_Valid (Set) and then Is_Dependent (Set),
     Post   =>
       Is_Valid (Set)
       and then Is_Dependent (Set)
       and then Blocking < Count (Set)
       and then Count (Set) = Count (Set'Old);

   --  Calculates -M' times the multipliers: Sums for the inputs, and Slack_Sums for the slacks.
   procedure Combine_Directions (Set : Active_Set; Sums, Slack_Sums : in out Accumulator)
   with
     Global => null,
     Pre    => Is_Valid (Set) and then Sums.Capacity >= Set.Input_Count and then Slack_Sums.Capacity >= Set.Slack_Count,
     Post   => Is_Consistent (Sums) and then Is_Consistent (Slack_Sums);

end Merit.Working_Set;
