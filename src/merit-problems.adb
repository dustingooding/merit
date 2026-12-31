package body Merit.Problems with SPARK_Mode is

   function Is_Valid (Item : Vector) return Boolean
   is (for all Index in Item'Range => Item (Index)'Valid)
   with Potentially_Invalid => Item, Post => Is_Valid'Result = Item'Valid_Scalars;

   function Is_Valid (Item : Matrix) return Boolean
   is (for all Row in Item'Range (1) => (for all Column in Item'Range (2) => Item (Row, Column)'Valid))
   with Potentially_Invalid => Item, Post => Is_Valid'Result = Item'Valid_Scalars;

   --  Each bit pattern of an index is a valid Integer.
   function Is_Valid (Items : Row_Vector) return Boolean
   is (for all Index in Items'Range =>
         Items (Index).First_Coefficient'Valid
         and then Items (Index).Second_Coefficient'Valid
         and then Items (Index).Slack_Coefficient'Valid
         and then Items (Index).Lower'Valid
         and then Items (Index).Upper'Valid)
   with Potentially_Invalid => Items, Post => Is_Valid'Result = Items'Valid_Scalars;

   function Has_Valid_Numbers (Given : Problem) return Boolean
   is (Given.Slack_Weight'Valid
       and then Is_Valid (Given.Hessian)
       and then Is_Valid (Given.Gradient)
       and then Is_Valid (Given.Input_Lower)
       and then Is_Valid (Given.Input_Upper)
       and then Is_Valid (Given.Forms)
       and then Is_Valid (Given.Rows));

   function Has_Valid_Numbers (Answer : Solution) return Boolean
   is (Is_Valid (Answer.Inputs)
       and then Is_Valid (Answer.Slacks)
       and then Is_Valid (Answer.Input_Multipliers)
       and then Is_Valid (Answer.Slack_Multipliers)
       and then Is_Valid (Answer.Row_Multipliers));

end Merit.Problems;
