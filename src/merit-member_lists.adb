package body Merit.Member_Lists with SPARK_Mode is

   function Is_Valid (List : Member_List) return Boolean
   is ((for all Item of List.Slots => Item <= List.Capacity)
       and then (for all Item of List.Members => Is_Member_Of (Item, List)));

   No_Member : constant Member := (1, 0, 0.0, 0, 0.0, 1.0);

   procedure Clear (Members : out Member_Vector)
   with
     Global                 => null,
     Relaxed_Initialization => Members,
     Post                   => Members'Initialized and then (for all Item of Members => Item = No_Member)
   is
   begin
      for Index in Members'Range loop
         Members (Index) := No_Member;
         pragma Loop_Invariant
           (for all Earlier in Members'First .. Index =>
              Members (Earlier)'Initialized and then Members (Earlier) = No_Member);
      end loop;
   end Clear;

   --  Gives each position the slot with the same number.
   procedure Reset (Slots : out Slot_Vector)
   with
     Global                 => null,
     Relaxed_Initialization => Slots,
     Pre                    => Slots'Last <= Slot'Last,
     Post                   => Slots'Initialized and then (for all Item of Slots => Item <= Slots'Last)
   is
   begin
      for Position in Slots'Range loop
         Slots (Position) := Position;
         pragma Loop_Invariant
           (for all Earlier in Slots'First .. Position =>
              Slots (Earlier)'Initialized and then Slots (Earlier) <= Slots'Last);
      end loop;
   end Reset;

   procedure Clear (List : out Member_List) is
   begin
      Reset (List.Slots);
      Clear (List.Members);
   end Clear;

   function Slot_At (List : Member_List; Position : Positive) return Slot
   is (List.Slots (Position));

   function Member_At (List : Member_List; Position : Positive) return Member
   is (List.Members (List.Slots (Position)));

   procedure Store (List : in out Member_List; Position : Positive; Item : Member) is
   begin
      List.Members (List.Slots (Position)) := Item;
   end Store;

   procedure Release (List : in out Member_List; Position, Last : Positive) is
      Freed : constant Slot := List.Slots (Position);
   begin
      for Index in Position .. Last - 1 loop
         List.Slots (Index) := List.Slots (Index + 1);
         pragma Loop_Invariant (for all Item of List.Slots => Item <= List.Capacity);
      end loop;
      List.Slots (Last) := Freed;
   end Release;

end Merit.Member_Lists;
