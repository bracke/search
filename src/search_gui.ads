with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;

with A11y.Hosts;

with Guikit.Draw;
with Guikit.Item_Grid;

with Search.Types;

package Search_GUI is
   subtype UString is Ada.Strings.Unbounded.Unbounded_String;

   type Command_Id is
     (Search_Command,
      Cancel_Command,
      Save_Search_Command,
      Export_Command,
      Open_Command,
      Reveal_Command,
      Toggle_Filters_Command,
      Toggle_Info_Panel_Command,
      Small_Icons_Command,
      Large_Icons_Command,
      Details_Command);

   function Command_Key (Id : Command_Id) return String;

   --  The localized label for a command, resolved from Command_Key through the
   --  message catalog.
   function Command_Label (Id : Command_Id) return String;

   type View_Mode is (Small_Icons, Large_Icons, Details);

   type Result_Row is record
      Result_Id   : Natural := 0;
      Display_Name : UString;
      Path         : UString;
      Match_Count  : Natural := 0;
      Freshness    : Search.Types.Freshness_State := Search.Types.Fresh;
      Is_Directory : Boolean := False;
   end record;

   package Row_Vectors is new Ada.Containers.Vectors
     (Index_Type   => Positive,
      Element_Type => Result_Row);

   type Info_Panel_Model is record
      Metadata_Key      : UString;
      Summary_Key       : UString;
      Match_Count       : Natural := 0;
      Diagnostics_Count : Natural := 0;
      Preview           : UString;
      Freshness         : Search.Types.Freshness_State := Search.Types.Fresh;
   end record;

   function To_Rows (Results : Search.Types.Result_Vectors.Vector) return Row_Vectors.Vector;
   function To_Grid_Items (Rows : Row_Vectors.Vector) return Guikit.Item_Grid.Layout_Item_Vectors.Vector;
   function Build_Info_Panel (Result : Search.Types.Search_Result) return Info_Panel_Model;

   --  Where the desktop window draws its query field and its results, in a
   --  window Width x Height pixels.
   type Frame_Layout is record
      Width, Height : Natural := 0;
      Field_X, Field_Y, Field_W, Field_H : Natural := 0;
      Results_X, Results_Y, Results_W, Results_H : Natural := 0;
   end record;

   --  The window's layout: the query field across the top, inside a margin,
   --  and the results below it.
   --
   --  @param Width The window's width in pixels.
   --  @param Height The window's height in pixels.
   --  @param Line_Height The text line height in pixels.
   --  @return Where the field and the results go.
   function Layout_Of (Width, Height : Natural; Line_Height : Positive) return Frame_Layout;

   --  The result rows' cells, as drawn and as a request hit-tests them.
   --
   --  @param Layout The window's layout.
   --  @param Items The rows' grid items (To_Grid_Items).
   --  @param Line_Height The text line height in pixels.
   --  @return One cell per row; a row that does not fit is 0 high.
   function Result_Cells
     (Layout      : Frame_Layout;
      Items       : Guikit.Item_Grid.Layout_Item_Vectors.Vector;
      Line_Height : Positive)
      return Guikit.Item_Grid.Item_Layout_Vectors.Vector;

   --  The line between the query field and the results: what to do while
   --  nothing is typed, that nothing was found, or how many were.
   --
   --  @param Query The query typed.
   --  @param Count How many results there are.
   --  @return The line, in the catalogue's words.
   function Status_Text (Query : String; Count : Natural) return String;

   --  Where a result lies: its path without its own name, so two files of
   --  one name are told apart.
   --
   --  @param Row The result.
   --  @return The folder's path, or "" when the path names no folder.
   function Folder_Of (Row : Result_Row) return String;

   --  Draw a frame: the query field with what is typed (or its placeholder),
   --  its focus ring and caret; the status line; and each result row with
   --  the icon of its kind, its name and, after it, the folder it lies in.
   --
   --  @param Rects Receives the frame's rectangles.
   --  @param Tris Receives the icons' triangles.
   --  @param Texts Receives the frame's text.
   --  @param Layout The window's layout.
   --  @param Query The query typed.
   --  @param Rows The result rows.
   --  @param Grid_Items The rows' grid items (To_Grid_Items).
   --  @param Cells The rows' cells (Result_Cells).
   --  @param Selected The highlighted row, 0 for none.
   --  @param Line_Height The text line height in pixels.
   procedure Draw_Frame
     (Rects       : in out Guikit.Draw.Rectangle_Command_Vectors.Vector;
      Tris        : in out Guikit.Draw.Triangle_Command_Vectors.Vector;
      Texts       : in out Guikit.Draw.Text_Command_Vectors.Vector;
      Layout      : Frame_Layout;
      Query       : String;
      Rows        : Row_Vectors.Vector;
      Grid_Items  : Guikit.Item_Grid.Layout_Item_Vectors.Vector;
      Cells       : Guikit.Item_Grid.Item_Layout_Vectors.Vector;
      Selected    : Natural;
      Line_Height : Positive);

   --  What a frame shows a screen reader: the window, named as the
   --  application; the query field, which holds the keyboard, read as the
   --  query typed and described by its placeholder; and, when there are
   --  results, their list with one item per row shown, named by the file,
   --  described by its path, the highlighted one selected. Every name comes
   --  from the catalogue or the results.
   --
   --  @param Layout The window's layout.
   --  @param Query The query typed.
   --  @param Rows The result rows.
   --  @param Cells The rows' cells (Result_Cells).
   --  @param Selected The highlighted row, 0 for none.
   --  @return The frame's accessibility nodes, in the layout's pixels.
   function Accessibility_Nodes
     (Layout   : Frame_Layout;
      Query    : String;
      Rows     : Row_Vectors.Vector;
      Cells    : Guikit.Item_Grid.Item_Layout_Vectors.Vector;
      Selected : Natural)
      return Guikit.Draw.Accessibility_Node_Vectors.Vector;

   --  The row a screen reader's request is for, as a click at its node's
   --  centre would hit it: the row to highlight, whatever the request's kind
   --  (a result is chosen, not opened, in this window).
   --
   --  @param Cells The rows' cells of the frame the request was for.
   --  @param Item The request, its rectangle in the layout's pixels.
   --  @return The row, or 0 when the request names none (the query field).
   function Requested_Row
     (Cells : Guikit.Item_Grid.Item_Layout_Vectors.Vector;
      Item  : A11y.Hosts.Request)
      return Natural;
end Search_GUI;
