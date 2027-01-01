with System.Storage_Elements; use System.Storage_Elements;

package body Merit.C_Api with SPARK_Mode => Off is

   use type Interfaces.C.size_t;
   use type System.Address;

   function Is_Array (Item : System.Address; Count : Natural) return Boolean
   is (Count = 0 or else Item /= System.Null_Address);

   function Has_Valid_Sizes (Input_Count, Form_Count, Slack_Count, Row_Count : Integer) return Boolean
   is (Input_Count in Size and then Form_Count in Size and then Slack_Count in Size and then Row_Count in Size);

   --  Only an array without elements can have a null address.
   function Has_All_Arrays (Given : C_Problem; Answer : C_Solution) return Boolean
   is (Is_Array (Given.Hessian, Given.Input_Count)
       and then Is_Array (Given.Gradient, Given.Input_Count)
       and then Is_Array (Given.Input_Lower, Given.Input_Count)
       and then Is_Array (Given.Input_Upper, Given.Input_Count)
       and then (Given.Input_Count = 0 or else Is_Array (Given.Forms, Given.Form_Count))
       and then Is_Array (Given.Rows, Given.Row_Count)
       and then Is_Array (Answer.Inputs, Given.Input_Count)
       and then Is_Array (Answer.Slacks, Given.Slack_Count)
       and then Is_Array (Answer.Multipliers, Given.Input_Count + Given.Slack_Count + Given.Row_Count));

   function Has_Valid_Arrays (Given : C_Problem; Answer : C_Solution) return Boolean
   is (Has_Valid_Sizes (Given.Input_Count, Given.Form_Count, Given.Slack_Count, Given.Row_Count)
       and then Has_All_Arrays (Given, Answer));

   function Is_Usable
     (Memory : System.Address; Alignment : Storage_Count; Available, Needed : Interfaces.C.size_t) return Boolean
   is (Memory /= System.Null_Address and then Memory mod Alignment = 0 and then Available >= Needed);

   function Memory_Size (Input_Count, Form_Count, Slack_Count, Row_Count : Integer) return Interfaces.C.size_t is
   begin
      if not Has_Valid_Sizes (Input_Count, Form_Count, Slack_Count, Row_Count) then
         return 0;
      end if;
      declare
         subtype Sized_Memory is
           Check_Memory
             (Input_Count,
              Form_Count,
              Slack_Count,
              Row_Count,
              Expression_Count => Input_Count + Form_Count,
              Variable_Count   => Input_Count + Slack_Count);
      begin
         return Sized_Memory'Size / System.Storage_Unit;
      end;
   end Memory_Size;

   function Solver_Memory_Size
     (Input_Count, Form_Count, Slack_Count, Row_Count : Integer) return Interfaces.C.size_t is
   begin
      if not Has_Valid_Sizes (Input_Count, Form_Count, Slack_Count, Row_Count) then
         return 0;
      end if;
      declare
         subtype Sized_Memory is
           Solve_Memory
             (Input_Count,
              Form_Count,
              Slack_Count,
              Row_Count,
              Expression_Count => Input_Count + Form_Count,
              Constraint_Count => Input_Count + Slack_Count + Row_Count,
              Capacity         => Input_Count + Slack_Count + 1);
      begin
         return Sized_Memory'Size / System.Storage_Unit;
      end;
   end Solver_Memory_Size;

   --  The copies use loops, because an assignment of an array would call memcpy, which is an external symbol.

   procedure Copy (Source : System.Address; Target : out Vector) is
      Items : Vector (Target'Range)
      with Import, Address => Source;
   begin
      for Index in Target'Range loop
         Target (Index) := Items (Index);
      end loop;
   end Copy;

   procedure Copy (Source : System.Address; Target : out Matrix) is
      Items : Matrix (Target'Range (1), Target'Range (2))
      with Import, Address => Source;
   begin
      for Row in Target'Range (1) loop
         for Column in Target'Range (2) loop
            Target (Row, Column) := Items (Row, Column);
         end loop;
      end loop;
   end Copy;

   --  Does not read the entries above the diagonal, and sets them to zero.
   procedure Copy_Lower_Triangle (Source : System.Address; Target : out Matrix) is
      Items : Matrix (Target'Range (1), Target'Range (2))
      with Import, Address => Source;
   begin
      for Row in Target'Range (1) loop
         for Column in Target'Range (2) loop
            Target (Row, Column) := (if Column <= Row then Items (Row, Column) else 0.0);
         end loop;
      end loop;
   end Copy_Lower_Triangle;

   procedure Copy (Source : System.Address; Target : out Row_Vector) is
      type C_Row_Vector is array (Positive range <>) of C_Row with Convention => C;
      Items : C_Row_Vector (Target'Range)
      with Import, Address => Source;
   begin
      for Index in Target'Range loop
         Target (Index).First := Items (Index).First;
         Target (Index).Second := Items (Index).Second;
         Target (Index).Slack := Items (Index).Slack;
         Target (Index).First_Coefficient := Items (Index).First_Coefficient;
         Target (Index).Second_Coefficient := Items (Index).Second_Coefficient;
         Target (Index).Slack_Coefficient := Items (Index).Slack_Coefficient;
         Target (Index).Lower := Items (Index).Lower;
         Target (Index).Upper := Items (Index).Upper;
      end loop;
   end Copy;

   procedure Copy (Source : C_Problem; Target : in out Problem) is
   begin
      Target.Slack_Weight := Source.Slack_Weight;
      Copy_Lower_Triangle (Source.Hessian, Target.Hessian);
      Copy (Source.Gradient, Target.Gradient);
      Copy (Source.Input_Lower, Target.Input_Lower);
      Copy (Source.Input_Upper, Target.Input_Upper);
      Copy (Source.Forms, Target.Forms);
      Copy (Source.Rows, Target.Rows);
   end Copy;

   procedure Copy_Multipliers (Source : C_Solution; Target : in out Solution) is
      All_Multipliers : Vector (1 .. Target.Input_Count + Target.Slack_Count + Target.Row_Count)
      with Import, Address => Source.Multipliers;
   begin
      for Input in Target.Input_Multipliers'Range loop
         Target.Input_Multipliers (Input) := All_Multipliers (Input);
      end loop;
      for Slack in Target.Slack_Multipliers'Range loop
         Target.Slack_Multipliers (Slack) := All_Multipliers (Target.Input_Count + Slack);
      end loop;
      for Row in Target.Row_Multipliers'Range loop
         Target.Row_Multipliers (Row) := All_Multipliers (Target.Input_Count + Target.Slack_Count + Row);
      end loop;
   end Copy_Multipliers;

   procedure Copy (Source : C_Solution; Target : in out Solution) is
   begin
      Copy (Source.Inputs, Target.Inputs);
      Copy (Source.Slacks, Target.Slacks);
      Copy_Multipliers (Source, Target);
   end Copy;

   --  Only the multipliers are the start. The inputs and the slacks of the caller can have any bits.
   procedure Copy_Start (Source : C_Solution; Target : in out Solution) is
   begin
      for Input of Target.Inputs loop
         Input := 0.0;
      end loop;
      for Slack of Target.Slacks loop
         Slack := 0.0;
      end loop;
      Copy_Multipliers (Source, Target);
   end Copy_Start;

   --  Writes the items to the array of the caller, after the first Offset elements.
   procedure Copy (Source : Vector; Target : System.Address; Offset : Natural := 0) is
      Items : Vector (1 .. Offset + Source'Length)
      with Import, Address => Target;
   begin
      for Index in Source'Range loop
         Items (Offset + Index) := Source (Index);
      end loop;
   end Copy;

   procedure Copy (Source : Solution; Target : C_Solution) is
   begin
      Copy (Source.Inputs, Target.Inputs);
      Copy (Source.Slacks, Target.Slacks);
      Copy (Source.Input_Multipliers, Target.Multipliers);
      Copy (Source.Slack_Multipliers, Target.Multipliers, Offset => Source.Input_Count);
      Copy (Source.Row_Multipliers, Target.Multipliers, Offset => Source.Input_Count + Source.Slack_Count);
   end Copy;

   function Verify
     (Given           : Problem_Pointer;
      Answer          : Solution_Pointer;
      Curvature_Claim : Factor;
      Limits          : Tolerances_Pointer;
      Memory          : System.Address;
      Memory_Size     : Interfaces.C.size_t;
      Finding         : Finding_Pointer) return C_Status is
   begin
      if Given = null
        or else Answer = null
        or else Limits = null
        or else Finding = null
        or else not Curvature_Claim'Valid
        or else not Has_Valid_Arrays (Given.all, Answer.all)
        or else not Is_Usable
                      (Memory,
                       Check_Memory'Alignment,
                       Memory_Size,
                       C_Api.Memory_Size (Given.Input_Count, Given.Form_Count, Given.Slack_Count, Given.Row_Count))
      then
         return Invalid_Call;
      end if;
      declare
         --  This declaration must write to the memory: it sets the discriminants, and no other component.
         pragma Warnings (Off, "*overlaid storage*");
         pragma Warnings (Off, "use pragma Import for ""Stored""*");
         Stored      :
           Check_Memory
             (Given.Input_Count,
              Given.Form_Count,
              Given.Slack_Count,
              Given.Row_Count,
              Expression_Count => Given.Input_Count + Given.Form_Count,
              Variable_Count   => Given.Input_Count + Given.Slack_Count)
         with Address => Memory;
         pragma Warnings (On, "*overlaid storage*");
         pragma Warnings (On, "use pragma Import for ""Stored""*");
         Result      : Checker.Measurement;
         Is_Accepted : Boolean;
      begin
         Copy (Given.all, Stored.Given);
         Copy (Answer.all, Stored.Answer);
         Checker.Verify
           (Stored.Given,
            Stored.Answer,
            Curvature_Claim,
            (Limits.Move, Limits.Distance),
            Stored.Work,
            Stored.L,
            Result,
            Is_Accepted);
         Finding.all := (Result.Residual_Squared, Result.Largest_Move, Result.Curvature);
         return
           (case Result.Status is
              when Checker.Measured      => (if Is_Accepted then Accepted else Out_Of_Tolerance),
              when Checker.Invalid_Data  => Invalid_Data,
              when Checker.Missing_Limit => Missing_Limit,
              when Checker.Too_Large     => Too_Large);
      end;
   end Verify;

   function Solve
     (Given       : Problem_Pointer;
      Answer      : Solution_Pointer;
      Limits      : Solver_Limits_Pointer;
      Memory      : System.Address;
      Memory_Size : Interfaces.C.size_t;
      Iterations  : Count_Pointer) return C_Solver_Status is
   begin
      if Given = null
        or else Answer = null
        or else Limits = null
        or else Iterations = null
        or else not Has_Valid_Arrays (Given.all, Answer.all)
        or else not Is_Usable
                      (Memory,
                       Solve_Memory'Alignment,
                       Memory_Size,
                       Solver_Memory_Size
                         (Given.Input_Count, Given.Form_Count, Given.Slack_Count, Given.Row_Count))
      then
         return Invalid_Call;
      end if;
      declare
         --  This declaration must write to the memory: it sets the discriminants, and no other component.
         pragma Warnings (Off, "*overlaid storage*");
         pragma Warnings (Off, "use pragma Import for ""Stored""*");
         Stored : Solve_Memory
           (Given.Input_Count,
            Given.Form_Count,
            Given.Slack_Count,
            Given.Row_Count,
            Expression_Count => Given.Input_Count + Given.Form_Count,
            Constraint_Count => Given.Input_Count + Given.Slack_Count + Given.Row_Count,
            Capacity         => Given.Input_Count + Given.Slack_Count + 1)
         with Address => Memory;
         pragma Warnings (On, "*overlaid storage*");
         pragma Warnings (On, "use pragma Import for ""Stored""*");
         Status : Solver.Outcome;
      begin
         Copy (Given.all, Stored.Given);
         Copy_Start (Answer.all, Stored.Answer);
         Solver.Solve
           (Stored.Given,
            (Limits.Max_Iterations, Limits.Violation),
            Stored.Answer,
            Stored.Work,
            Iterations.all,
            Status);
         Copy (Stored.Answer, Answer.all);
         return
           (case Status is
              when Solver.Solved          => Solved,
              when Solver.Iteration_Limit => Iteration_Limit,
              when Solver.Infeasible      => Infeasible,
              when Solver.Not_Convex      => Not_Convex,
              when Solver.Invalid_Data    => Invalid_Data,
              when Solver.Too_Large       => Too_Large);
      end;
   end Solve;

end Merit.C_Api;
