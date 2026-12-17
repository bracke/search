with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;

with Guikit.Accessibility;
with Guikit.File_Icons;
with Guikit.Layout;
with Guikit.Utf8;
with Guikit.Widgets;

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
               Freshness    => Result.Freshness,
               Is_Directory => Result.Is_Directory));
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
      --  The name stands after the row's icon: an icon a line high, with
      --  the row's padding on both sides of it.
      declare
         Gutter : constant Natural := Line_Height + Guikit.Item_Grid.Row_Padding (Line_Height);
      begin
         Columns (Guikit.Item_Grid.Name_Column) :=
           (X     => Layout.Results_X + Gutter,
            Width => (if Layout.Results_W > Gutter then Layout.Results_W - Gutter else 0));
      end;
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

   function Status_Text (Query : String; Count : Natural) return String is
      Number : constant String := Count'Image;
   begin
      if Query = "" then
         return Search.Messages.Text ("status.hint");
      elsif Count = 0 then
         return Search.Messages.Text ("status.none");
      elsif Count = 1 then
         return Search.Messages.Text ("status.one");
      else
         return Number (Number'First + 1 .. Number'Last) & " " & Search.Messages.Text ("status.many");
      end if;
   end Status_Text;

   function Folder_Of (Row : Result_Row) return String is
      Path : constant String := Ada.Strings.Unbounded.To_String (Row.Path);
   begin
      for Index in reverse Path'Range loop
         if Path (Index) in '/' | '\' then
            return Path (Path'First .. Index - 1);
         end if;
      end loop;
      return "";
   end Folder_Of;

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
      Line_Height : Positive)
   is
      W : constant Natural := Layout.Width;
      H : constant Natural := Layout.Height;
      Shown    : constant String := (if Query = "" then Search.Messages.Text ("field.placeholder") else Query);
      Text_Col : constant Guikit.Draw.Render_Color :=
        (if Query = "" then Guikit.Draw.Muted_Text_Color else Guikit.Draw.Text_Color);
   begin
      --  Query field.
      Guikit.Widgets.Draw_Input_Field
        (Rectangles   => Rects,
         Clip_Width   => W,
         Clip_Height  => H,
         X            => Layout.Field_X,
         Y            => Layout.Field_Y,
         Width        => Layout.Field_W,
         Height       => Layout.Field_H,
         Fill_Color   => Guikit.Draw.Input_Color,
         Border_Color => Guikit.Draw.Border_Color);
      Texts.Append
        (Guikit.Draw.Text_Command'
           (X      =>
              Layout.Field_X + 8
              + (if Query = "" then 2 * Natural'Max (1, Guikit.Layout.Scaled (2, Line_Height)) else 0),
            Y      => Layout.Field_Y + 6,
            Width  => (if Layout.Field_W > 16 then Layout.Field_W - 16 else 0),
            Height => Line_Height,
            Text   => Ada.Strings.Unbounded.To_Unbounded_String (Shown),
            Color  => Text_Col,
            others => <>));
      --  The field always has the keyboard: its ring, and the caret after
      --  what is typed. The placeholder stands past the caret.
      Guikit.Widgets.Draw_Focus_Ring
        (Rects, W, H, Layout.Field_X, Layout.Field_Y, Layout.Field_W, Layout.Field_H,
         Guikit.Draw.Selection_Color);
      Guikit.Widgets.Draw_Caret
        (Rects, W, H,
         Layout.Field_X + 8
         + Guikit.Utf8.Display_Units (Query) * Guikit.Layout.Caret_Advance_Width (Line_Height),
         Layout.Field_Y + 6, Natural'Max (1, Guikit.Layout.Scaled (2, Line_Height)), Line_Height,
         Guikit.Draw.Text_Color);

      --  Between the field and the results: what to do, or what was found.
      Texts.Append
        (Guikit.Draw.Text_Command'
           (X      => Layout.Results_X + 8,
            Y      => Layout.Results_Y + Guikit.Item_Grid.Row_Padding (Line_Height),
            Width  => (if Layout.Results_W > 16 then Layout.Results_W - 16 else 0),
            Height => Line_Height,
            Text   => Ada.Strings.Unbounded.To_Unbounded_String (Status_Text (Query, Natural (Rows.Length))),
            Color  => Guikit.Draw.Muted_Text_Color,
            others => <>));

      --  Result list, laid out by the grid from the Search_GUI items.
      for I in 1 .. Natural (Cells.Length) loop
         declare
            L : constant Guikit.Item_Grid.Item_Layout := Cells (I);
         begin
            if L.Height > 0 then
               Guikit.Item_Grid.Draw_Item_Background
                 (Rectangles      => Rects,
                  Clip_Width      => W,
                  Clip_Height     => H,
                  Cell            => L,
                  Kind            =>
                    (if I = Selected then Guikit.Item_Grid.Selected
                     elsif I mod 2 = 0 then Guikit.Item_Grid.Alternate
                     else Guikit.Item_Grid.No_Background),
                  Selection_Color => Guikit.Draw.Selection_Color,
                  Hover_Color     => Guikit.Draw.Hover_Color,
                  Selected_Color  => Guikit.Draw.Selected_Item_Color,
                  Alternate_Color => Guikit.Draw.Alternate_Row_Color);
               Guikit.Item_Grid.Draw_Fitted_Text
                 (Text_Commands => Texts,
                  Clip_Width    => W,
                  Clip_Height   => H,
                  X             => L.Name_X,
                  Y             => L.Text_Y,
                  Width         => L.Name_Width,
                  Height        => Line_Height,
                  Text          => Grid_Items (I).Label,
                  Color         => Guikit.Draw.Text_Color,
                  Line_Height   => Line_Height);
               --  Its icon, and after its name the folder it lies in.
               Guikit.File_Icons.Draw
                 (Rects, Tris, W, H,
                  Guikit.File_Icons.Kind_Of_Name
                    (Ada.Strings.Unbounded.To_String (Rows (I).Display_Name), Is_Directory => Rows (I).Is_Directory),
                  L.Icon_X, L.Icon_Y, L.Icon_Size,
                  Behind => Guikit.Draw.Canvas_Color);
               declare
                  Cell_W : constant Positive := Guikit.Layout.Caret_Advance_Width (Line_Height);
                  Used   : constant Natural :=
                    (Guikit.Utf8.Display_Units (Ada.Strings.Unbounded.To_String (Grid_Items (I).Label)) + 2) * Cell_W;
               begin
                  if L.Name_Width > Used + 8 * Cell_W then
                     Guikit.Item_Grid.Draw_Fitted_Text
                       (Text_Commands => Texts,
                        Clip_Width    => W,
                        Clip_Height   => H,
                        X             => L.Name_X + Used,
                        Y             => L.Text_Y,
                        Width         => L.Name_Width - Used,
                        Height        => Line_Height,
                        Text          => Ada.Strings.Unbounded.To_Unbounded_String (Folder_Of (Rows (I))),
                        Color         => Guikit.Draw.Muted_Text_Color,
                        Line_Height   => Line_Height);
                  end if;
               end;
            end if;
         end;
      end loop;
   end Draw_Frame;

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
