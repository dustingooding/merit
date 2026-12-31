with Interfaces;   use Interfaces;
with Interfaces.C; use Interfaces.C;
with System;

package body Recordings is

   --  The part of the HDF5 C interface that this package needs

   subtype Identifier is Integer_64;                                  --  hid_t
   type Extents is array (Positive range <>) of aliased Unsigned_64;  --  hsize_t

   Read_Only          : constant unsigned := 0;  --  H5F_ACC_RDONLY
   Default_Properties : constant Identifier := 0;

   function H5Fopen (Path : char_array; Flags : unsigned; Properties : Identifier) return Identifier
   with Import, Convention => C, External_Name => "H5Fopen";
   function H5Fclose (File : Identifier) return int
   with Import, Convention => C, External_Name => "H5Fclose";
   function H5Gget_num_objs (Group : Identifier; Count : access Unsigned_64) return int
   with Import, Convention => C, External_Name => "H5Gget_num_objs";
   function H5Gget_objname_by_idx
     (Group : Identifier; Index : Unsigned_64; Name : out char_array; Length : size_t) return ptrdiff_t
   with Import, Convention => C, External_Name => "H5Gget_objname_by_idx";
   function H5LTget_dataset_ndims (Group : Identifier; Name : char_array; Dimensions : access int) return int
   with Import, Convention => C, External_Name => "H5LTget_dataset_ndims";
   function H5LTget_dataset_info
     (Group : Identifier; Name : char_array; Dimensions : out Extents; Class : System.Address; Length : System.Address)
      return int
   with Import, Convention => C, External_Name => "H5LTget_dataset_info";
   function H5LTread_dataset_double (Group : Identifier; Name : char_array; Target : System.Address) return int
   with Import, Convention => C, External_Name => "H5LTread_dataset_double";
   function H5LTread_dataset_int (Group : Identifier; Name : char_array; Target : System.Address) return int
   with Import, Convention => C, External_Name => "H5LTread_dataset_int";

   procedure Require (Condition : Boolean; Message : String) is
   begin
      if not Condition then
         raise Format_Error with Message;
      end if;
   end Require;

   procedure Open (Item : out File; Path : String) is
   begin
      Item.Id := H5Fopen (To_C (Path), Read_Only, Default_Properties);
      Require (Item.Id >= 0, "cannot open " & Path);
   end Open;

   procedure Close (Item : in out File) is
   begin
      Require (H5Fclose (Item.Id) >= 0, "cannot close the file");
      Item.Id := -1;
   end Close;

   function Count (Item : File) return Natural is
      Result : aliased Unsigned_64;
   begin
      Require (H5Gget_num_objs (Item.Id, Result'Access) >= 0, "cannot count the groups");
      return Natural (Result);
   end Count;

   function Name (Item : File; Index : Positive) return String is
      Buffer : char_array (0 .. 255);
      Length : constant ptrdiff_t :=
        H5Gget_objname_by_idx (Item.Id, Unsigned_64 (Index - 1), Buffer, Buffer'Length);
   begin
      Require (Length in 1 .. Buffer'Length - 1, "cannot read the name of a group");
      return To_Ada (Buffer);
   end Name;

   type Sizes is array (Positive range <>) of Size;

   function Read (Item : File; Name : String) return Recording is

      function Path (Dataset : String) return char_array
      is (To_C (Name & "/" & Dataset));

      function Shape (Dataset : String; Dimensions : Natural) return Sizes is
         Actual_Dimensions : aliased int;
         Result            : Extents (1 .. Dimensions);
      begin
         Require
           (H5LTget_dataset_ndims (Item.Id, Path (Dataset), Actual_Dimensions'Access) >= 0
            and then Natural (Actual_Dimensions) = Dimensions
            and then H5LTget_dataset_info
                       (Item.Id, Path (Dataset), Result, System.Null_Address, System.Null_Address) >= 0,
            "wrong dimensions of " & Name & "/" & Dataset);
         return [for Extent of Result => Size (Extent)];
      end Shape;

      procedure Read_Numbers (Dataset : String; Expected : Sizes; Target : System.Address) is
      begin
         Require (Shape (Dataset, Expected'Length) = Expected, "wrong shape of " & Name & "/" & Dataset);
         Require
           (H5LTread_dataset_double (Item.Id, Path (Dataset), Target) >= 0, "cannot read " & Name & "/" & Dataset);
      end Read_Numbers;

      procedure Read_Integers (Dataset : String; Expected : Sizes; Target : System.Address) is
      begin
         Require (Shape (Dataset, Expected'Length) = Expected, "wrong shape of " & Name & "/" & Dataset);
         Require (H5LTread_dataset_int (Item.Id, Path (Dataset), Target) >= 0, "cannot read " & Name & "/" & Dataset);
      end Read_Integers;

      Form_Shape  : constant Sizes := Shape ("forms", 2);
      Slack_Shape : constant Sizes := Shape ("solution_slacks", 1);
      Row_Shape   : constant Sizes := Shape ("row_slack", 1);
      Inputs      : constant Size := Form_Shape (2);
      Slacks      : constant Size := Slack_Shape (1);
      Rows        : constant Size := Row_Shape (1);

      type Integer_Matrix is array (Positive range <>, Positive range <>) of Integer;
      type Integer_Vector is array (Positive range <>) of Integer;
      type Real_Matrix is array (Positive range <>, Positive range <>) of Long_Float;
      type Real_Vector is array (Positive range <>) of Long_Float;

      Scalar       : constant Sizes := [1 .. 0 => 0];
      Status       : Integer;
      Expressions  : Integer_Matrix (1 .. Rows, 1 .. 2);
      Row_Slacks   : Integer_Vector (1 .. Rows);
      Coefficients : Real_Matrix (1 .. Rows, 1 .. 3);
      Lower, Upper : Real_Vector (1 .. Rows);
      Multipliers  : Real_Vector (1 .. Inputs + Slacks + Rows);
   begin
      return Result : Recording (Inputs, Form_Shape (1), Slacks, Rows) do
         Read_Integers ("solver_status", Scalar, Status'Address);
         Require (Status in 0 .. 2, "unknown solver status of " & Name);
         Result.Status := Solver_Status'Val (Status);

         Read_Numbers ("slack_weight", Scalar, Result.Given.Slack_Weight'Address);
         Read_Numbers ("hessian", [Inputs, Inputs], Result.Given.Hessian'Address);
         Read_Numbers ("gradient", [Inputs], Result.Given.Gradient'Address);
         Read_Numbers ("input_lower", [Inputs], Result.Given.Input_Lower'Address);
         Read_Numbers ("input_upper", [Inputs], Result.Given.Input_Upper'Address);
         Read_Numbers ("forms", Form_Shape, Result.Given.Forms'Address);

         Read_Integers ("row_expressions", [Rows, 2], Expressions'Address);
         Read_Integers ("row_slack", [Rows], Row_Slacks'Address);
         Read_Numbers ("row_coefficients", [Rows, 3], Coefficients'Address);
         Read_Numbers ("row_lower", [Rows], Lower'Address);
         Read_Numbers ("row_upper", [Rows], Upper'Address);
         for Row in 1 .. Rows loop
            Result.Given.Rows (Row) :=
              (First              => Expressions (Row, 1),
               Second             => Expressions (Row, 2),
               Slack              => Row_Slacks (Row),
               First_Coefficient  => Coefficients (Row, 1),
               Second_Coefficient => Coefficients (Row, 2),
               Slack_Coefficient  => Coefficients (Row, 3),
               Lower              => Lower (Row),
               Upper              => Upper (Row));
         end loop;

         Read_Numbers ("solution_inputs", [Inputs], Result.Answer.Inputs'Address);
         Read_Numbers ("solution_slacks", [Slacks], Result.Answer.Slacks'Address);
         Read_Numbers ("multipliers", [Inputs + Slacks + Rows], Multipliers'Address);
         for Input in 1 .. Inputs loop
            Result.Answer.Input_Multipliers (Input) := Multipliers (Input);
         end loop;
         for Slack in 1 .. Slacks loop
            Result.Answer.Slack_Multipliers (Slack) := Multipliers (Inputs + Slack);
         end loop;
         for Row in 1 .. Rows loop
            Result.Answer.Row_Multipliers (Row) := Multipliers (Inputs + Slacks + Row);
         end loop;
      end return;
   end Read;

end Recordings;
