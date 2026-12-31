with SPARK.Big_Reals;  use SPARK.Big_Reals;
with Merit.Enclosures; use Merit.Enclosures;
with Merit.Exact;
with Merit.Problems;   use Merit.Problems;

--  Facts about a matrix L while Merit.Curvature calculates it entry by entry. This package exists only in the proof.
--
--  The bodies hide the definitions of the facts, because the provers need too much time when they see all of them. The
--  lemmas are the only way to get a fact and to use it. The definitions are recursive, because the provers handle
--  recursion better than quantifiers here.

package Merit.Factor_Facts with SPARK_Mode, Ghost is

   function Is_Square (L : Matrix) return Boolean
   is (L'First (1) = 1 and then L'First (2) = 1 and then L'Last (1) = L'Last (2) and then L'Last (1) in Size);

   function Same_Shape (Left, Right : Matrix) return Boolean
   is (Is_Square (Left) and then Is_Square (Right) and then Left'Last (1) = Right'Last (1));

   function Steps (Count : Natural) return Big_Real
   is (To_Real (Count) * Real (Largest_Step));

   --  Changes of L

   function Changes_Only_Entry (Before, After : Matrix; Row, Column : Positive) return Boolean
   is (for all Other in After'Range (1) =>
         (for all Index in After'Range (2) =>
            (if Other /= Row or else Index /= Column then After (Other, Index) = Before (Other, Index))))
   with Pre => Same_Shape (Before, After);

   function Changes_Only_Row (Before, After : Matrix; Row : Positive) return Boolean
   with Global => null, Pre => Same_Shape (Before, After);

   procedure Lemma_No_Change (L : Matrix; Row : Positive)
   with Global => null, Pre => Is_Square (L), Post => Changes_Only_Row (L, L, Row);

   procedure Lemma_Changed_Entry (Before, After : Matrix; Row, Column : Positive)
   with
     Global => null,
     Pre    => Same_Shape (Before, After) and then Changes_Only_Entry (Before, After, Row, Column),
     Post   => Changes_Only_Row (Before, After, Row);

   procedure Lemma_Changes_In_Row (First, Second, Third : Matrix; Row : Positive)
   with
     Global => null,
     Pre    =>
       Same_Shape (First, Second)
       and then Same_Shape (Second, Third)
       and then Changes_Only_Row (First, Second, Row)
       and then Changes_Only_Row (Second, Third, Row),
     Post   => Changes_Only_Row (First, Third, Row);

   --  Scalar products of rows

   --  A partial sum of squares is not negative and at most the full sum.
   procedure Lemma_Partial_Norm (L : Matrix; Row : Positive; Part, Count : Natural)
   with
     Global => null,
     Pre    => Is_Square (L) and then Row <= L'Last (1) and then Part <= Count and then Count <= L'Last (2),
     Post   =>
       Exact.Row_Product (L, Row, Row, Part) >= To_Real (0)
       and then Exact.Row_Product (L, Row, Row, Part) <= Exact.Row_Product (L, Row, Row, Count);

   --  A change of an entry does not change the products of the earlier columns.
   procedure Lemma_Product_Before_Entry (Before, After : Matrix; Row, Column, Other : Positive)
   with
     Global => null,
     Pre    =>
       Same_Shape (Before, After)
       and then Changes_Only_Entry (Before, After, Row, Column)
       and then Row <= After'Last (1)
       and then Other <= After'Last (1)
       and then Column <= After'Last (2),
     Post   => Exact.Row_Product (Before, Row, Other, Column - 1) = Exact.Row_Product (After, Row, Other, Column - 1);

   --  Norms

   --  Row_Norms encloses the sums of the squares of the first Rows rows.
   function Holds_Norms (L : Matrix; Row_Norms : Enclosure_Vector; Rows : Natural) return Boolean
   with
     Global             => null,
     Subprogram_Variant => (Decreases => Rows),
     Pre                =>
       Is_Square (L) and then Row_Norms'First = 1 and then Row_Norms'Last = L'Last (1) and then Rows <= L'Last (1);

   procedure Lemma_No_Norms (L : Matrix; Row_Norms : Enclosure_Vector)
   with
     Global => null,
     Pre    => Is_Square (L) and then Row_Norms'First = 1 and then Row_Norms'Last = L'Last (1),
     Post   => Holds_Norms (L, Row_Norms, 0);

   procedure Lemma_Norm (L : Matrix; Row_Norms : Enclosure_Vector; Rows, Row : Positive)
   with
     Global             => null,
     Subprogram_Variant => (Decreases => Rows),
     Pre                =>
       Is_Square (L)
       and then Row_Norms'First = 1
       and then Row_Norms'Last = L'Last (1)
       and then Rows <= L'Last (1)
       and then Row <= Rows
       and then Holds_Norms (L, Row_Norms, Rows),
     Post               =>
       Contains (Row_Norms (Row), Exact.Row_Product (L, Row, Row, Row))
       and then Is_Within (Row_Norms (Row), Steps (Row));

   procedure Lemma_Norms_After_Change (Before, After : Matrix; Row_Norms : Enclosure_Vector; Row : Positive)
   with
     Global => null,
     Pre    =>
       Same_Shape (Before, After)
       and then Row_Norms'First = 1
       and then Row_Norms'Last = After'Last (1)
       and then Row <= After'Last (1)
       and then Changes_Only_Row (Before, After, Row)
       and then Holds_Norms (Before, Row_Norms, Row - 1),
     Post   => Holds_Norms (After, Row_Norms, Row - 1);

   procedure Lemma_Next_Norm (L : Matrix; Before, After : Enclosure_Vector; Row : Positive)
   with
     Global => null,
     Pre    =>
       Is_Square (L)
       and then Before'First = 1
       and then Before'Last = L'Last (1)
       and then After'First = 1
       and then After'Last = L'Last (1)
       and then Row <= L'Last (1)
       and then (for all Index in After'Range => (if Index /= Row then After (Index) = Before (Index)))
       and then Holds_Norms (L, Before, Row - 1)
       and then Contains (After (Row), Exact.Row_Product (L, Row, Row, Row))
       and then Is_Within (After (Row), Steps (Row)),
     Post   => Holds_Norms (L, After, Row);

   --  Deviations

   --  The first Count deviations of the row are at most Largest.
   function Row_Deviates_Within
     (Hessian, L : Matrix; Claim : Factor; Row : Positive; Count : Natural; Largest : Bound) return Boolean
   with
     Global             => null,
     Subprogram_Variant => (Decreases => Count),
     Pre                => Same_Shape (Hessian, L) and then Row <= L'Last (1) and then Count <= Row;

   --  All deviations of the first Rows rows are at most Largest.
   function Deviates_Within (Hessian, L : Matrix; Claim : Factor; Rows : Natural; Largest : Bound) return Boolean
   with
     Global             => null,
     Subprogram_Variant => (Decreases => Rows),
     Pre                => Same_Shape (Hessian, L) and then Rows <= L'Last (1);

   procedure Lemma_No_Row_Deviations (Hessian, L : Matrix; Claim : Factor; Row : Positive; Largest : Bound)
   with
     Global => null,
     Pre    => Same_Shape (Hessian, L) and then Row <= L'Last (1),
     Post   => Row_Deviates_Within (Hessian, L, Claim, Row, 0, Largest);

   procedure Lemma_Next_Entry
     (Hessian, Before, After : Matrix; Claim : Factor; Row, Column : Positive; Smaller, Larger : Bound)
   with
     Global => null,
     Pre    =>
       Same_Shape (Hessian, Before)
       and then Same_Shape (Hessian, After)
       and then Row <= After'Last (1)
       and then Column <= Row
       and then Changes_Only_Entry (Before, After, Row, Column)
       and then Real (Smaller) <= Real (Larger)
       and then Row_Deviates_Within (Hessian, Before, Claim, Row, Column - 1, Smaller)
       and then abs Exact.Deviation (Hessian, After, Claim, Row, Column) <= Real (Larger),
     Post   => Row_Deviates_Within (Hessian, After, Claim, Row, Column, Larger);

   procedure Lemma_No_Deviations (Hessian, L : Matrix; Claim : Factor; Largest : Bound)
   with
     Global => null,
     Pre    => Same_Shape (Hessian, L),
     Post   => Deviates_Within (Hessian, L, Claim, 0, Largest);

   procedure Lemma_Next_Row (Hessian, Before, After : Matrix; Claim : Factor; Row : Positive; Smaller, Larger : Bound)
   with
     Global => null,
     Pre    =>
       Same_Shape (Hessian, Before)
       and then Same_Shape (Hessian, After)
       and then Row <= After'Last (1)
       and then Changes_Only_Row (Before, After, Row)
       and then Real (Smaller) <= Real (Larger)
       and then Deviates_Within (Hessian, Before, Claim, Row - 1, Smaller)
       and then Row_Deviates_Within (Hessian, After, Claim, Row, Row, Larger),
     Post   => Deviates_Within (Hessian, After, Claim, Row, Larger);

   --  Result

   procedure Lemma_Order (Factor, Smaller, Larger : Big_Real)
   with
     Global => null,
     Pre    => Factor >= To_Real (0) and then Smaller <= Larger,
     Post   => Factor * Smaller <= Factor * Larger;

   procedure Lemma_Shows_Curvature
     (Given : Problem; L : Matrix; Claim : Factor; Largest, Curvature : Bound)
   with
     Global => null,
     Pre    =>
       Same_Shape (Given.Hessian, L)
       and then Deviates_Within (Given.Hessian, L, Claim, Given.Input_Count, Largest)
       and then To_Real (Given.Input_Count) * Real (Largest) <= Real (Claim) - Real (Curvature)
       and then Real (Curvature) <= Real (Claim)
       and then Real (Curvature) <= Real (Given.Slack_Weight),
     Post   => Exact.Shows_Curvature (Given, L, Claim, Real (Curvature));

end Merit.Factor_Facts;
