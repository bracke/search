with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;

with Guikit.Accessibility;

with Search.Messages;

package body Search_GUI is
   function Command_Key (Id : Command_Id) return String is
   begin
      case Id is
         when Search_Command =>
            return "command.search";
         when Cancel_Command =>
            return "command.cancel";
         when Save_Search_Command =>
            return "command.save_search";
         when Export_Command =>
            return "command.export";
         when Open_Command =>
            return "command.open";
         when Reveal_Command =>
            return "command.reveal";
         when Toggle_Filters_Command =>
            return "command.toggle_filters";
         when Toggle_Info_Panel_Command =>
            return "command.toggle_info_panel";
         when Small_Icons_Command =>
            return "view.small_icons";
         when Large_Icons_Command =>
            return "view.large_icons";
         when Details_Command =>
            return "view.details";
      end case;
   end Command_Key;

   function Command_Label (Id : Command_Id) return String is
   begin
      return Search.Messages.Text (Command_Key (Id));
   end Command_Label;

   function To_Rows (Results : Search.Types.Result_Vectors.Vector) return Row_Vectors.Vector is
      Rows : Row_Vectors.Vector;
   begin
      for Result of Results loop
         Rows.Append
           (Result_Row'
              (Result_Id    => Result.Id,
               Display_Name => Result.Name,
               Path         => Result.Path,
               Match_Count  => Result.Match_Count,
               Freshness    => Result.Freshness));
      end loop;
      return Rows;
   end To_Rows;

   function To_Grid_Items (Rows : Row_Vectors.Vector) return Guikit.Item_Grid.Layout_Item_Vectors.Vector is
      Items : Guikit.Item_Grid.Layout_Item_Vectors.Vector;
      Index : Natural := 0;
   begin
      for Row of Rows loop
         Index := Index + 1;
         Items.Append
           (Guikit.Item_Grid.Layout_Item'
              (Visible_Index => Index,
               Group_Header  => False,
               Label         => Row.Display_Name));
      end loop;
      return Items;
   end To_Grid_Items;

   function Build_Info_Panel (Result : Search.Types.Search_Result) return Info_Panel_Model is
      Preview : UString;
   begin
      if not Result.Matches.Is_Empty then
         Preview := Result.Matches.First_Element.Preview;
      end if;

      return
        (Metadata_Key      => To_Unbounded_String ("panel.metadata"),
         Summary_Key       => To_Unbounded_String ("panel.summary"),
         Match_Count       => Result.Match_Count,
         Diagnostics_Count => Natural (Result.Diagnostics.Length),
         Preview           => Preview,
         Freshness         => Result.Freshness);
   end Build_Info_Panel;

   --  The space around the field and between it and the results.
   Margin : constant := 16;

   function Layout_Of (Width, Height : Natural; Line_Height : Positive) return Frame_Layout is
      Field_H   : constant Natural := Line_Height + 12;
      Inner_W   : constant Natural := (if Width > 2 * Margin then Width - 2 * Margin else 0);
      Content_Y : constant Natural := Margin + Field_H + Margin;
   begin
      return
        (Width     => Width,
         Height    => Height,
         Field_X   => Margin,
         Field_Y   => Margin,
         Field_W   => Inner_W,
         Field_H   => Field_H,
         Results_X => Margin,
         Results_Y => Content_Y,
         Results_W => Inner_W,
         Results_H => (if Height > Content_Y then Height - Content_Y else 0));
   end Layout_Of;

   function Result_Cells
     (Layout      : Frame_Layout;
      Items       : Guikit.Item_Grid.Layout_Item_Vectors.Vector;
      Line_Height : Positive)
      return Guikit.Item_Grid.Item_Layout_Vectors.Vector
   is
      Columns : Guikit.Item_Grid.Detail_Column_Bounds := [others => (X => 0, Width => 0)];
   begin
      Columns (Guikit.Item_Grid.Name_Column) := (X => Layout.Results_X, Width => Layout.Results_W);
      return Guikit.Item_Grid.Calculate_Layout
        (Items         => Items,
         View          => Guikit.Item_Grid.Details,
         Content_X     => Layout.Results_X,
         Content_Y     => Layout.Results_Y,
         Content_W     => Layout.Results_W,
         Content_H     => Layout.Results_H,
         Columns       => Columns,
         Scroll_Pixels => 0,
         Line_Height   => Line_Height);
   end Result_Cells;

   function Accessibility_Nodes
     (Layout   : Frame_Layout;
      Query    : String;
      Rows     : Row_Vectors.Vector;
      Cells    : Guikit.Item_Grid.Item_Layout_Vectors.Vector;
      Selected : Natural)
      return Guikit.Draw.Accessibility_Node_Vectors.Vector
   is
      Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector;
   begin
      Nodes.Append
        (Guikit.Draw.Accessibility_Node'
           (Role   => Guikit.Draw.Role_Window, X => 0, Y => 0, Width => Layout.Width, Height => Layout.Height,
            Name   => To_Unbounded_String (Search.Messages.Text ("app.name")),
            others => <>));
      Nodes.Append
        (Guikit.Draw.Accessibility_Node'
           (Role        => Guikit.Draw.Role_Text_Input,
            X           => Layout.Field_X,
            Y           => Layout.Field_Y,
            Width       => Layout.Field_W,
            Height      => Layout.Field_H,
            Name        => To_Unbounded_String (Query),
            Description => To_Unbounded_String (Search.Messages.Text ("field.placeholder")),
            Focused     => True,
            others      => <>));
      if not Rows.Is_Empty then
         Nodes.Append
           (Guikit.Draw.Accessibility_Node'
              (Role   => Guikit.Draw.Role_List,
               X      => Layout.Results_X,
               Y      => Layout.Results_Y,
               Width  => Layout.Results_W,
               Height => Layout.Results_H,
               Name   => To_Unbounded_String (Search.Messages.Text ("results.list")),
               others => <>));
         for Cell of Cells loop
            if Cell.Height > 0 and then Cell.Visible_Index in 1 .. Natural (Rows.Length) then
               Nodes.Append
                 (Guikit.Draw.Accessibility_Node'
                    (Role        => Guikit.Draw.Role_List_Item,
                     X           => Cell.X,
                     Y           => Cell.Y,
                     Width       => Cell.Width,
                     Height      => Cell.Height,
                     Name        => Rows (Cell.Visible_Index).Display_Name,
                     Description => Rows (Cell.Visible_Index).Path,
                     Selected    => Cell.Visible_Index = Selected,
                     others      => <>));
            end if;
         end loop;
      end if;
      return Nodes;
   end Accessibility_Nodes;

   function Requested_Row
     (Cells : Guikit.Item_Grid.Item_Layout_Vectors.Vector;
      Item  : A11y.Hosts.Request)
      return Natural is
     (Guikit.Item_Grid.Item_At (Cells, Guikit.Accessibility.Centre_X (Item), Guikit.Accessibility.Centre_Y (Item)));
end Search_GUI;
