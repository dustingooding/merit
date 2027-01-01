with Merit.Enclosures;     use Merit.Enclosures;
with Merit.Problems;       use Merit.Problems;
with Merit.Working_Factor; use Merit.Working_Factor;

--  The list of the limits in the working set. docs/solver.md describes the working set.

package Merit.Member_Lists with SPARK_Mode is

   --  The limits have numbers in the order inputs, slacks, rows.
   subtype Constraint_Size is Integer range 0 .. 3 * Largest_Size;
   subtype Constraint_Index is Integer range 1 .. Constraint_Size'Last;

   --  The range permits a division by each scale.
   subtype Scale_Value is Long_Float range 2.0 ** (-110) .. Largest_Factor;

   --  A limit in the working set. Its direction has the length one.
   type Member is record
      Constraint        : Constraint_Index;
      Slack             : Size;    --  Zero if the limit does not use a slack.
      Slack_Coefficient : Factor;  --  The slack part of the direction
      Width             : Size;    --  The elements after the width of the direction are zero.
      Distance          : Factor;  --  The distance of the limit from the optimum without limits. It has a sign.
      Scale             : Scale_Value;  --  The reciprocal of the length of the row
   end record;
   type Member_Vector is array (Positive range <>) of Member;

   subtype Slot is Integer range 1 .. Capacity_Range'Last;
   type Slot_Vector is array (Positive range <>) of Slot;

   --  Slots gives the element of Members for each position. Thus a removal does not move the members.
   type Member_List
     (Capacity : Capacity_Range; Input_Count, Slack_Count : Size; Constraint_Count : Constraint_Size)
   is record
      Slots   : Slot_Vector (1 .. Capacity);
      Members : Member_Vector (1 .. Capacity);
   end record;

   --  True if each index in the member is in the range of the list.
   function Is_Member_Of (Item : Member; List : Member_List) return Boolean
   is (Item.Width <= List.Input_Count
       and then Item.Slack <= List.Slack_Count
       and then (if List.Constraint_Count > 0 then Item.Constraint <= List.Constraint_Count))
   with Ghost;

   --  True if each slot and each member is in the range of the list. The body hides the definition from the provers.
   function Is_Valid (List : Member_List) return Boolean
   with Ghost, Global => null;

   procedure Clear (List : out Member_List)
   with Global => null, Post => Is_Valid (List);

   function Slot_At (List : Member_List; Position : Positive) return Slot
   with
     Inline,
     Global => null,
     Pre    => Is_Valid (List) and then Position <= List.Capacity,
     Post   => Slot_At'Result <= List.Capacity;

   function Member_At (List : Member_List; Position : Positive) return Member
   with
     Inline,
     Global => null,
     Pre    => Is_Valid (List) and then Position <= List.Capacity,
     Post   => Is_Member_Of (Member_At'Result, List);

   --  Replaces the member at a position.
   procedure Store (List : in out Member_List; Position : Positive; Item : Member)
   with
     Global => null,
     Pre    => Is_Valid (List) and then Position <= List.Capacity and then Is_Member_Of (Item, List),
     Post   => Is_Valid (List);

   --  Moves the slots after a position up by one. The slot of this position becomes the last one.
   procedure Release (List : in out Member_List; Position, Last : Positive)
   with
     Global => null,
     Pre    => Is_Valid (List) and then Position <= Last and then Last <= List.Capacity,
     Post   => Is_Valid (List);

end Merit.Member_Lists;
