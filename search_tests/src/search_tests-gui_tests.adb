with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;

with AUnit.Assertions; use AUnit.Assertions;

with A11y.Hosts;
with A11y.Roles;
with A11y.States;

with Guikit.Accessibility;
with Guikit.Draw;
with Guikit.Item_Grid;

with Search.Messages;
with Search.Types;
with Search_GUI;

package body Search_Tests.Gui_Tests is
   overriding function Name (T : Test_Case) return AUnit.Message_String is
      pragma Unreferenced (T);
   begin
      return AUnit.Format ("gui model");
   end Name;

   procedure Test_Rows_And_Info (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      Results : Search.Types.Result_Vectors.Vector;
      Rows    : Search_GUI.Row_Vectors.Vector;
   begin
      Results.Append
        (Search.Types.Search_Result'
           (Id           => 1,
            Root         => To_Unbounded_String ("."),
            Path         => To_Unbounded_String ("./alpha.txt"),
            Name         => To_Unbounded_String ("alpha.txt"),
            Size         => 1,
            Is_Directory => False,
            Match_Count  => 1,
            Matches      => <>,
            Freshness    => Search.Types.Fresh,
            Revision     => 1,
            Diagnostics  => <>));
      Rows := Search_GUI.To_Rows (Results);
      Assert (Natural (Rows.Length) = 1, "row adapter preserves result");
      Assert (Natural (Search_GUI.To_Grid_Items (Rows).Length) = 1, "grid adapter uses guikit item model");
      Assert (Search_GUI.Build_Info_Panel (Results.First_Element).Match_Count = 1, "info panel model");
      Assert (Search_GUI.Command_Key (Search_GUI.Search_Command) = "command.search", "localized command key");
      Assert (Search_GUI.Command_Label (Search_GUI.Search_Command) = "Search",
              "command label resolves through the message catalog");
   end Test_Rows_And_Info;

   --  A frame shows the status line, each result's icon and, after its
   --  name, the folder it lies in; and an empty query shows what to do.
   procedure Test_Draw_Frame (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      use type Guikit.Draw.Render_Color;
      Results : Search.Types.Result_Vectors.Vector;
      Layout  : constant Search_GUI.Frame_Layout := Search_GUI.Layout_Of (900, 560, 26);
      Rects   : Guikit.Draw.Rectangle_Command_Vectors.Vector;
      Tris    : Guikit.Draw.Triangle_Command_Vectors.Vector;
      Texts   : Guikit.Draw.Text_Command_Vectors.Vector;

      procedure Add (Name : String; Folder : Boolean := False) is
      begin
         Results.Append
           (Search.Types.Search_Result'
              (Id           => Natural (Results.Length) + 1,
               Root         => To_Unbounded_String ("."),
               Path         => To_Unbounded_String ("./docs/" & Name),
               Name         => To_Unbounded_String (Name),
               Size         => 1,
               Is_Directory => Folder,
               Match_Count  => 1,
               Matches      => <>,
               Freshness    => Search.Types.Fresh,
               Revision     => 1,
               Diagnostics  => <>));
      end Add;

      function Shows (Text : String) return Boolean is
        (for some Command of Texts => Command.Text = Text);
   begin
      Assert (Search_GUI.Status_Text ("", 0) = Search.Messages.Text ("status.hint"),
              "with nothing typed the line says what to do");
      Assert (Search_GUI.Status_Text ("x", 0) = Search.Messages.Text ("status.none"),
              "a query that finds nothing says so");
      Assert (Search_GUI.Status_Text ("x", 1) = Search.Messages.Text ("status.one"), "one result is counted");
      Assert (Search_GUI.Status_Text ("x", 12) = "12 " & Search.Messages.Text ("status.many"),
              "several results are counted");

      Add ("report.zip");
      Add ("reports", Folder => True);
      declare
         Rows  : constant Search_GUI.Row_Vectors.Vector := Search_GUI.To_Rows (Results);
         Items : constant Guikit.Item_Grid.Layout_Item_Vectors.Vector := Search_GUI.To_Grid_Items (Rows);
         Cells : constant Guikit.Item_Grid.Item_Layout_Vectors.Vector := Search_GUI.Result_Cells (Layout, Items, 26);
         Seen_Yellow, Seen_Folder : Boolean := False;
      begin
         Assert (Search_GUI.Folder_Of (Rows (1)) = "./docs", "a result's folder is its path without its name");
         Assert (Cells (1).Name_X >= Cells (1).Icon_X + Cells (1).Icon_Size,
                 "a row's name starts after its icon");
         Search_GUI.Draw_Frame (Rects, Tris, Texts, Layout, "report", Rows, Items, Cells, 1, 26);
         Assert (Shows ("report"), "the query is drawn in the field");
         Assert (Shows ("2 " & Search.Messages.Text ("status.many")), "the status line counts the results");
         Assert (Shows ("report.zip") and then Shows ("reports"), "each result's name is drawn");
         Assert (Shows ("./docs"), "and the folder it lies in");
         for R of Rects loop
            Seen_Yellow := Seen_Yellow or else R.Color = Guikit.Draw.Accent_Yellow_Color;
            Seen_Folder := Seen_Folder or else R.Color = Guikit.Draw.Icon_Folder_Color;
         end loop;
         Assert (Seen_Yellow, "an archive among the results has an archive's icon");
         Assert (Seen_Folder, "a folder among them has a folder's");
         Assert (not Tris.Is_Empty, "the icons' corners are drawn");

         Rects.Clear;
         Tris.Clear;
         Texts.Clear;
         Search_GUI.Draw_Frame
           (Rects, Tris, Texts, Layout, "", Search_GUI.Row_Vectors.Empty_Vector,
            Guikit.Item_Grid.Layout_Item_Vectors.Empty_Vector,
            Guikit.Item_Grid.Item_Layout_Vectors.Empty_Vector, 0, 26);
         Assert (Shows (Search.Messages.Text ("field.placeholder")), "an empty field shows its placeholder");
         Assert (Shows (Search.Messages.Text ("status.hint")), "and the line under it says what to do");
      end;
   end Test_Draw_Frame;

   --  A frame as a screen reader gets it: the window, the focused query
   --  field, and a list of the results, the highlighted one selected; and a
   --  request on a result highlights it.
   procedure Test_Accessibility (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      use type A11y.Roles.Role;
      use type Guikit.Draw.Accessibility_Role;
      Results : Search.Types.Result_Vectors.Vector;
      Layout  : constant Search_GUI.Frame_Layout := Search_GUI.Layout_Of (900, 560, 26);

      procedure Add (Name : String) is
      begin
         Results.Append
           (Search.Types.Search_Result'
              (Id           => Natural (Results.Length) + 1,
               Root         => To_Unbounded_String ("."),
               Path         => To_Unbounded_String ("./docs/" & Name),
               Name         => To_Unbounded_String (Name),
               Size         => 1,
               Is_Directory => False,
               Match_Count  => 1,
               Matches      => <>,
               Freshness    => Search.Types.Fresh,
               Revision     => 1,
               Diagnostics  => <>));
      end Add;

      --  The first node of Role named Name (any name when ""), 0 for none.
      function Find (Tree : A11y.Hosts.Tree; Role : A11y.Roles.Role; Name : String := "") return Natural is
      begin
         for Index in Tree.Nodes.First_Index .. Tree.Nodes.Last_Index loop
            if Tree.Nodes (Index).Role = Role and then (Name = "" or else Tree.Nodes (Index).Name = Name) then
               return Index;
            end if;
         end loop;
         return 0;
      end Find;
   begin
      Add ("alpha.txt");
      Add ("beta.txt");
      declare
         Rows  : constant Search_GUI.Row_Vectors.Vector := Search_GUI.To_Rows (Results);
         Cells : constant Guikit.Item_Grid.Item_Layout_Vectors.Vector :=
           Search_GUI.Result_Cells (Layout, Search_GUI.To_Grid_Items (Rows), 26);
         Nodes : constant Guikit.Draw.Accessibility_Node_Vectors.Vector :=
           Search_GUI.Accessibility_Nodes (Layout, "txt", Rows, Cells, Selected => 2);
         Tree  : constant A11y.Hosts.Tree := Guikit.Accessibility.Tree_Of (Nodes);
         Window : constant Natural := Find (Tree, A11y.Roles.Window, Search.Messages.Text ("app.name"));
         Field  : constant Natural := Find (Tree, A11y.Roles.Text_Field, "txt");
         List   : constant Natural := Find (Tree, A11y.Roles.List, Search.Messages.Text ("results.list"));
         Alpha  : constant Natural := Find (Tree, A11y.Roles.List_Item, "alpha.txt");
         Beta   : constant Natural := Find (Tree, A11y.Roles.List_Item, "beta.txt");
      begin
         Assert (Search.Messages.Text ("results.list") /= "results.list", "the catalogue names the result list");
         Assert (Window /= 0 and then Tree.Nodes (Window).Parent = 0, "the window is the tree's root");
         Assert (Field /= 0 and then Tree.Focused = Field, "the query field, read as the query, has the focus");
         Assert (Tree.Nodes (Field).Description = Search.Messages.Text ("field.placeholder"),
                 "the field is described by its placeholder");
         Assert (List /= 0 and then Tree.Nodes (List).Parent = Window, "the results are a list in the window");
         Assert (Alpha /= 0 and then Beta /= 0, "each result is a list item named by its file");
         Assert (Tree.Nodes (Alpha).Parent = List and then Tree.Nodes (Beta).Parent = List,
                 "the results are the list's items");
         Assert (Tree.Nodes (Alpha).Description = "./docs/alpha.txt", "a result is described by its path");
         Assert (Tree.Nodes (Beta).States (A11y.States.Selected)
                 and then not Tree.Nodes (Alpha).States (A11y.States.Selected),
                 "only the highlighted result is selected");

         Assert (Search_GUI.Requested_Row
                   (Cells, (Kind => A11y.Hosts.Select_Request, Node => Alpha,
                            Bounds => Guikit.Accessibility.Bounds_Of (Nodes (Alpha)))) = 1,
                 "a request on a result names its row");
         Assert (Search_GUI.Requested_Row
                   (Cells, (Kind => A11y.Hosts.Activate_Request, Node => Field,
                            Bounds => Guikit.Accessibility.Bounds_Of (Nodes (Field)))) = 0,
                 "a request on the query field names no row");
      end;

      --  No results: the field alone, and no list.
      declare
         Nodes : constant Guikit.Draw.Accessibility_Node_Vectors.Vector :=
           Search_GUI.Accessibility_Nodes
             (Layout, "", Search_GUI.Row_Vectors.Empty_Vector, Guikit.Item_Grid.Item_Layout_Vectors.Empty_Vector, 0);
      begin
         Assert ((for all Node of Nodes => Node.Role /= Guikit.Draw.Role_List), "no results, no list");
         Assert ((for some Node of Nodes => Node.Role = Guikit.Draw.Role_Text_Input and then Node.Focused),
                 "the empty field still holds the focus");
      end;
   end Test_Accessibility;

   overriding procedure Register_Tests (T : in out Test_Case) is
      use AUnit.Test_Cases.Registration;
   begin
      Register_Routine (T, Test_Rows_And_Info'Access, "rows and info panel");
      Register_Routine
        (T, Test_Draw_Frame'Access, "a frame shows a status line, icons and each result's folder");
      Register_Routine
        (T, Test_Accessibility'Access,
         "a frame reads as a focused query field and a list of the results, the highlighted one selected");
   end Register_Tests;
end Search_Tests.Gui_Tests;
