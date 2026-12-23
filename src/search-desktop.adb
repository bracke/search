with Ada.Command_Line;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;

with A11y.Hosts;

with Glfw;
with Glfw.Input.Keys;
with Glfw.Input.Keys.Codes;
with Glfw.Input.Mouse;
with Glfw.Windows;
with Glfw.Windows.Full_Screen;
with Glfw.Windows.Native;

with Guikit.Accessibility;
with Guikit.Accessibility.Session;
with Guikit.Display_Scale;
with Guikit.Draw;
with Guikit.Error_Log;
with Guikit.File_Icons;
with Guikit.Font_Setting;
with Guikit.Input.Pending;
with Guikit.Item_Grid;
with Guikit.Layout;
with Guikit.Settings_File;
with Guikit.Settings_Panel;
with Guikit.Startup_Report;
with Guikit.Text;
with Guikit.Utf8;
with Guikit.Utf8.Editing;
with Guikit.Vulkan;
with Guikit.Widgets;

with Hostkit.Console;
with Hostkit.Fs;

with Search.Engine;
with Search.Fonts;
with Search.Messages;
with Search.Queries;
with Search.Types;
with Search.Window_Icon;

with Search_GUI;

--  Windowed front end for the search tool. A GLFW/Vulkan window with an
--  efficient (event-driven, present-skipping) render loop: type a pattern, press
--  Enter to run the search under the root (argv(1), or "."), and the results are
--  drawn as a selectable list via the Search_GUI -> Guikit.Item_Grid mapping.
procedure Search.Desktop is

   Line_Height : constant Positive := 26;

   --  The window keeps its input in one ordered queue (Guikit.Input.Pending),
   --  which the main loop drains once per frame; its callbacks guard against
   --  an exception unwinding into GLFW's C code. Its dirty flag starts set so
   --  the first frame draws; the loop redraws only when it is set, so an idle
   --  window stops re-presenting the same frame.
   type Search_Window is new Guikit.Input.Pending.Pending_Window with record
      --  Where the window was before F11 made it full screen.
      Windowed : Glfw.Windows.Full_Screen.Windowed_Place;
   end record;

   --  Draw the window when the window system asks for it. A resize by
   --  dragging runs inside the wait for events on Windows and macOS, so the
   --  loop draws nothing until the drag ends and the system stretches the
   --  last frame meanwhile; drawing here keeps the content at its size.
   overriding procedure Refresh (Object : not null access Search_Window);

   type Window_Access is access all Search_Window;

   function As_Window (Handle : Window_Access) return Glfw.Windows.Window_Reference is
     (Glfw.Windows.Window_Reference (Handle));

   --  Delete the character before the end of Text -- a code point with the
   --  combining marks after it, as every guikit text field deletes -- not a
   --  byte, which would corrupt a multibyte character, nor a bare code point,
   --  which would leave an accent's mark behind.
   procedure Backspace (Text : in out Unbounded_String) is
      Ignored_Cursor : Natural;
      Raw            : constant String := To_String (Text);
   begin
      Guikit.Utf8.Editing.Delete_At
        (Text       => Raw,
         Cursor     => Raw'Length,
         Backward   => True,
         By_Word    => False,
         New_Text   => Text,
         New_Cursor => Ignored_Cursor);
   end Backspace;

   Handle       : constant Window_Access := new Search_Window;
   Vulkan       : Guikit.Vulkan.Vulkan_Renderer;
   Text         : Guikit.Text.Renderer;
   Status       : Guikit.Vulkan.Vulkan_Status;
   Ignore_Ts    : Guikit.Draw.Text_Render_Status;
   Query        : Unbounded_String := Null_Unbounded_String;
   --  Headless render check: "--smoke <root> <pattern>" runs a real search and
   --  confirms the query field and results region hold ink, then exits.
   Smoke        : constant Boolean :=
     Ada.Command_Line.Argument_Count >= 1
     and then Ada.Command_Line.Argument (1) = "--smoke";
   Root         : constant String :=
     (if Smoke then
        (if Ada.Command_Line.Argument_Count >= 2 then Ada.Command_Line.Argument (2) else ".")
      elsif Ada.Command_Line.Argument_Count >= 1 then Ada.Command_Line.Argument (1)
      else ".");
   Smoke_Pattern : constant String :=
     (if Smoke and then Ada.Command_Line.Argument_Count >= 3
      then Ada.Command_Line.Argument (3) else "");
   Rows         : Search_GUI.Row_Vectors.Vector;
   Grid_Items   : Guikit.Item_Grid.Layout_Item_Vectors.Vector;
   Selected     : Natural := 0;
   Last_Frame_W : Glfw.Size := 0;
   Last_Frame_H : Glfw.Size := 0;
   --  Escape was pressed: the loop ends.
   Quit         : Boolean := False;
   --  Whether the loop is inside its wait for events: the only time
   --  Refresh may draw.
   Waiting      : Boolean := False;
   --  The result rows' cells as the last frame laid them out, for the
   --  screen reader's requests.
   Last_Cells   : Guikit.Item_Grid.Item_Layout_Vectors.Vector;

   --  The window, as the screen reader knows it (Guikit.Accessibility.Session).
   Window_Id : constant Guikit.Accessibility.Window_Id := 1;

   --  Framebuffer pixels per window pixel: the frame is laid out in window
   --  pixels, and the screen reader is told framebuffer ones.
   function Pixel_Ratio (Win : Window_Access) return Float is
      Window_W, Window_H : Glfw.Size;
      Frame_W,  Frame_H  : Glfw.Size;
   begin
      Glfw.Windows.Get_Size (As_Window (Win), Window_W, Window_H);
      Glfw.Windows.Get_Framebuffer_Size (As_Window (Win), Frame_W, Frame_H);
      return Guikit.Display_Scale.Pixel_Ratio (Natural (Frame_W), Natural (Window_W), 1.0);
   end Pixel_Ratio;

   --  A length in window pixels, in framebuffer pixels (Ratio), or back (1 / Ratio).
   function Scaled (Value : Natural; Ratio : Float) return Natural is
     (Natural (Float'Floor (Float (Value) * Ratio)));

   --  Run the search for the current query under Root and rebuild the result
   --  rows / grid items. Synchronous -- the window blocks briefly while it runs.
   procedure Run_Search is
      Builder : Search.Queries.Query_Builder := Search.Queries.New_Builder;
      Token   : aliased Search.Engine.Cancellation_Token;
      Summary : Search.Engine.Execution_Summary;
      Results : Search.Types.Result_Vectors.Vector;

      procedure Collect (Batch : Search.Types.Result_Batch) is
      begin
         for Result of Batch.Results loop
            Results.Append (Result);
         end loop;
      end Collect;
   begin
      if Length (Query) = 0 then
         return;
      end if;

      Search.Queries.Add_Root (Builder, Root);
      Search.Queries.Set_Pattern (Builder, To_String (Query));
      Search.Queries.Set_Mode (Builder, Search.Types.Combined_Mode);
      Summary :=
        Search.Engine.Execute
          (Search.Queries.Build (Builder), Token'Access, Collect'Access);
      pragma Unreferenced (Summary);

      Rows := Search_GUI.To_Rows (Results);
      Grid_Items := Search_GUI.To_Grid_Items (Rows);
      Selected := (if Natural (Rows.Length) > 0 then 1 else 0);
   end Run_Search;

   --  Render one frame: the query field with its text, then the result list.
   --  The settings window: Ctrl+comma shows it in place of the results, and
   --  again goes back, as Escape and its close button do.
   Font_Choice   : Unbounded_String :=
     To_Unbounded_String (Guikit.Settings_File.Value ("search", Guikit.Font_Setting.Key));
   Settings_Open : Boolean := False;
   Panel         : Guikit.Settings_Panel.Panel;

   --  Fill the settings panel from the settings, keeping its focus.
   procedure Fill_Settings_Panel is
      Fields : Guikit.Settings_Panel.Field_Vectors.Vector;
      Focus  : constant String := Guikit.Settings_Panel.Focused_Key (Panel);
   begin
      Guikit.Settings_Panel.Set_Configuration
        (Panel,
         (Line_Height     => Line_Height,
          Title           => To_Unbounded_String (Search.Messages.Text ("settings.title")),
          Status          => To_Unbounded_String (""),
          Status_Is_Error => False,
          Switch_Tooltip  => To_Unbounded_String (""),
          Close_Label     => To_Unbounded_String (Search.Messages.Text ("settings.close")),
          Bare            => False));
      Fields.Append
        (Guikit.Settings_Panel.Field'
           (Key    => To_Unbounded_String ("appearance"),
            Label  => To_Unbounded_String (Search.Messages.Text ("settings.section.appearance")),
            Kind   => Guikit.Settings_Panel.Section,
            others => <>));
      Fields.Append
        (Guikit.Font_Setting.Field
           (Chosen    => To_String (Font_Choice),
            Label     => Search.Messages.Text ("settings.font"),
            Automatic => Search.Messages.Text ("settings.font.automatic"),
            Help      => Search.Messages.Text ("settings.help.font")));
      Guikit.Settings_Panel.Set_Fields (Panel, Fields);
      for Step in 1 .. Natural (Fields.Length) loop
         exit when Focus = "" or else Guikit.Settings_Panel.Focused_Key (Panel) = Focus;
         Guikit.Settings_Panel.Move_Focus (Panel, 1);
      end loop;
   end Fill_Settings_Panel;

   --  Load the fonts: the chosen one when it loads, else guikit's chain
   --  (Guikit.Fonts) in the host's font folders (Search.Fonts). False when
   --  there is no font to draw text with.
   function Load_Fonts return Boolean is
      Primary : constant String := Guikit.Font_Setting.Font_For (To_String (Font_Choice), Search.Fonts.Primary);
   begin
      if Primary = "" then
         return False;
      end if;
      Ignore_Ts :=
        Guikit.Text.Initialize
          (Text, Primary, Search.Fonts.Fallbacks,
           --  Sized from the line height, as files does: the font at four
           --  fifths of it, the cell at the advance guikit's widgets measure
           --  labels and carets with.
           Pixel_Size   => Line_Height * 4 / 5,
           Cell_Width   => Guikit.Layout.Caret_Advance_Width (Line_Height),
           Cell_Height  => Line_Height,
           Atlas_Width  => 1024,
           Atlas_Height => 1024);
      return True;
   end Load_Fonts;

   --  Carry out the settings panel's change: saved at once, and a new font
   --  loaded, so the window shows it straight away.
   procedure Apply_Settings_Change is
      use type Guikit.Settings_Panel.Change_Kind;
      Change : constant Guikit.Settings_Panel.Change := Guikit.Settings_Panel.Take_Change (Panel);
   begin
      if Change.Kind /= Guikit.Settings_Panel.Value_Changed then
         return;
      end if;
      if To_String (Change.Key) = Guikit.Font_Setting.Key then
         Font_Choice := Change.Value;
         Guikit.Settings_File.Set ("search", Guikit.Font_Setting.Key, To_String (Font_Choice));
         if not Load_Fonts then
            Guikit.Error_Log.Write (Search.Messages.Text ("log.no_font"));
         end if;
      end if;
      Fill_Settings_Panel;
   end Apply_Settings_Change;

   procedure Draw_Frame
     (Win : Window_Access;
      Vk  : in out Guikit.Vulkan.Vulkan_Renderer;
      Txt : in out Guikit.Text.Renderer)
   is
      Window_W, Window_H : Glfw.Size;
      Frame_W,  Frame_H  : Glfw.Size;
   begin
      Glfw.Windows.Get_Size (As_Window (Win), Window_W, Window_H);
      Glfw.Windows.Get_Framebuffer_Size (As_Window (Win), Frame_W, Frame_H);
      Guikit.Vulkan.Ensure_Ready (Vk, As_Window (Win), Natural (Frame_W), Natural (Frame_H));
      if not Guikit.Vulkan.Swapchain_Ready (Vk) then
         return;
      end if;

      declare
         Rects  : Guikit.Draw.Rectangle_Command_Vectors.Vector;
         Texts  : Guikit.Draw.Text_Command_Vectors.Vector;
         Tris          : Guikit.Draw.Triangle_Command_Vectors.Vector;
         No_Icons      : Guikit.Draw.Icon_Command_Vectors.Vector;
         No_Overlay    : Guikit.Draw.Rectangle_Command_Vectors.Vector;
         No_Overlay_Tx : Guikit.Draw.Text_Command_Vectors.Vector;
         W : constant Natural := Natural (Window_W);
         H : constant Natural := Natural (Window_H);
         Layout    : constant Search_GUI.Frame_Layout := Search_GUI.Layout_Of (W, H, Line_Height);
         Query_Str : constant String := To_String (Query);
         Metrics : constant Guikit.Draw.Layout_Metrics :=
           (Width => W, Height => H, Line_Height => Line_Height, others => 0);
         Glyphs  : Guikit.Draw.Text_Render_Result;
         Batch   : Guikit.Vulkan.Submission_Batch;
         --  The settings panel's nodes, when it is shown.
         Panel_Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector;
      begin
         if Settings_Open then
            Guikit.Settings_Panel.Build_Frame
              (P             => Panel,
               Region_X      => 0,
               Region_Y      => 0,
               Region_Width  => W,
               Region_Height => H,
               Clip_Width    => W,
               Clip_Height   => H,
               Focused       => True,
               --  In window pixels, as the frame is laid out.
               Hover_X       => Win.Mouse_X,
               Hover_Y       => Win.Mouse_Y,
               Rectangles    => Rects,
               Text          => Texts,
               Accessibility => Panel_Nodes);
         else
            --  The query field, the status line and the result rows.
            Last_Cells := Search_GUI.Result_Cells (Layout, Grid_Items, Line_Height);
            Search_GUI.Draw_Frame
              (Rects, Tris, Texts, Layout, Query_Str, Rows, Grid_Items, Last_Cells, Selected, Line_Height);
         end if;

         --  What the frame shows, for the screen reader, in framebuffer pixels.
         declare
            Ratio : constant Float := Pixel_Ratio (Win);
            Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector :=
              (if Settings_Open then Panel_Nodes
               else Search_GUI.Accessibility_Nodes (Layout, Query_Str, Rows, Last_Cells, Selected));
         begin
            for Node of Nodes loop
               Node.X := Scaled (Node.X, Ratio);
               Node.Y := Scaled (Node.Y, Ratio);
               Node.Width := Scaled (Node.Width, Ratio);
               Node.Height := Scaled (Node.Height, Ratio);
            end loop;
            Guikit.Accessibility.Session.Publish (Window_Id, Nodes);
         end;

         Glyphs := Guikit.Text.Build_Glyphs (Txt, Texts, No_Overlay_Tx);
         Batch  :=
           Guikit.Vulkan.Build_Submission
             (Rects, Tris, No_Icons, No_Overlay, Metrics,
              Guikit.Draw.Theme_Dark, Glyphs);
         Status :=
           Guikit.Vulkan.Present_Frame (Vk, Batch, Natural (Frame_W), Natural (Frame_H));
         --  Logs a slow start, and a first picture that comes back empty.
         Guikit.Startup_Report.Frame (Vk, Status);
      end;
   end Draw_Frame;

   --  The screen reader's side of one pass of the main loop: answer its
   --  queries, say whether the window has the keyboard, and carry out each
   --  request as a click on its node: a result row is highlighted.
   overriding procedure Refresh (Object : not null access Search_Window) is
      pragma Unreferenced (Object);
   begin
      if not Waiting then
         return;
      end if;
      --  Not re-entered: drawing may itself pump the window system.
      Waiting := False;
      Draw_Frame (Handle, Vulkan, Text);
      Waiting := True;
   exception
      when others =>
         Waiting := True;
   end Refresh;

   procedure Serve_Screen_Reader (Win : Window_Access) is
      Window : Guikit.Accessibility.Window_Id;
      Item   : A11y.Hosts.Request;
   begin
      Guikit.Accessibility.Session.Service;
      Guikit.Accessibility.Session.Set_Active
        (if Glfw.Windows.Focused (As_Window (Win)) then Window_Id else Guikit.Accessibility.No_Window);
      while Guikit.Accessibility.Session.Next_Request (Window, Item) loop
         declare
            --  Back from framebuffer pixels to the layout's window pixels.
            Ratio : constant Float := Pixel_Ratio (Win);
            Back  : constant Float := (if Ratio > 0.0 then 1.0 / Ratio else 1.0);
            Box   : constant Guikit.Accessibility.Pixel_Box := Guikit.Accessibility.Box_Of (Item);
            Local : A11y.Hosts.Request := Item;
            Row   : Natural;
         begin
            Local.Bounds :=
              Guikit.Accessibility.Bounds_Of
                (Guikit.Draw.Accessibility_Node'
                   (X      => Scaled (Box.X, Back),
                    Y      => Scaled (Box.Y, Back),
                    Width  => Scaled (Box.Width, Back),
                    Height => Scaled (Box.Height, Back),
                    others => <>));
            Row := (if Settings_Open then 0 else Search_GUI.Requested_Row (Last_Cells, Local));
            if Settings_Open then
               if Guikit.Settings_Panel.Click
                 (Panel, Guikit.Accessibility.Centre_X (Local), Guikit.Accessibility.Centre_Y (Local))
               then
                  Apply_Settings_Change;
                  Win.Mark_Dirty;
               end if;
            elsif Row in 1 .. Natural (Rows.Length) then
               Selected := Row;
               Win.Mark_Dirty;
            end if;
         end;
      end loop;
   end Serve_Screen_Reader;

   --  Enable framebuffer readback, render a few frames, and confirm the window,
   --  query field, and results region each hold ink.
   function Smoke_Passes return Boolean is
      Frame_W, Frame_H : Glfw.Size;
   begin
      Guikit.Vulkan.Set_Readback_Enabled (Vulkan, True);
      for I in 1 .. 6 loop
         Draw_Frame (Handle, Vulkan, Text);
      end loop;

      Glfw.Windows.Get_Framebuffer_Size (As_Window (Handle), Frame_W, Frame_H);
      declare
         FW : constant Natural := Natural (Frame_W);
         FH : constant Natural := Natural (Frame_H);
         Overall : constant Boolean :=
           Guikit.Vulkan.Readback_Region_Has_Ink (Vulkan, 0, 0, FW, FH, 0.003);
         Field   : constant Boolean :=
           Guikit.Vulkan.Readback_Region_Has_Ink (Vulkan, 0, FH / 40, FW, FH / 8, 0.001);
         Results : constant Boolean :=
           Guikit.Vulkan.Readback_Region_Has_Ink (Vulkan, 0, FH / 4, FW, FH / 2, 0.001);
      begin
         Ada.Text_IO.Put_Line
           ("search-desktop smoke: overall=" & Boolean'Image (Overall)
            & " field=" & Boolean'Image (Field)
            & " results=" & Boolean'Image (Results)
            & " rows=" & Natural'Image (Natural (Rows.Length)));
         return Overall and then Field and then Results;
      end;
   end Smoke_Passes;

begin
   --  A windowed program on Windows (linked for the GUI subsystem, so no
   --  console window opens beside its own): its standard streams go to the
   --  console of the shell that started it, if one did.
   Hostkit.Console.Attach_To_Parent_Console;
   --  What goes wrong is also written to search's log file: started from a
   --  menu, the window has no visible standard error on Windows or macOS.
   Guikit.Error_Log.Open (Hostkit.Fs.Log_Directory, "search");

   --  Load the fonts: guikit's chain (Guikit.Fonts) in the host's font folders
   --  (Search.Fonts). With no font there is nothing to draw text with: say so
   --  and fail, rather than vanish -- a --smoke run that exits 0 here would
   --  pass without rendering anything.
   if not Load_Fonts then
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, Search.Messages.Text ("error.no_font"));
      Guikit.Error_Log.Write (Search.Messages.Text ("log.no_font"));
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      return;
   end if;

   --  Create the window.
   Glfw.Init;
   Guikit.Vulkan.Configure_Window_Hints;
   Glfw.Windows.Init (As_Window (Handle), Glfw.Size (900), Glfw.Size (560), "search");
   Search.Window_Icon.Set (As_Window (Handle));
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Char);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Key);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Refresh);
   --  The settings take the mouse; leaving the window clears the hover.
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Mouse_Button);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Mouse_Position);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Mouse_Scroll);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Mouse_Enter);
   Glfw.Windows.Show (As_Window (Handle));

   --  The screen reader's session, answered at the window itself where the
   --  host looks there; the first frame's tree registers search.
   Guikit.Accessibility.Session.Start;
   Guikit.Accessibility.Session.Attach_Window (Window_Id, Glfw.Windows.Native.Handle (As_Window (Handle)));

   if Smoke then
      Query := To_Unbounded_String (Smoke_Pattern);
      Run_Search;
      if Smoke_Passes then
         Ada.Text_IO.Put_Line ("search-desktop smoke: PASS");
      else
         Ada.Text_IO.Put_Line ("search-desktop smoke: FAIL");
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      end if;
      Guikit.Accessibility.Session.Stop;
      return;
   end if;

   --  Main loop. Event-driven: wait for an event, then apply pending input
   --  and redraw only when something changed. The wait is a frame's worth,
   --  as launcher's and files' are: the screen reader is answered on each
   --  pass (Serve_Screen_Reader), and its queries do not wake the window,
   --  so a long block would keep it waiting. An unchanged frame is not
   --  drawn, so an idle window still costs next to nothing.
   while not Glfw.Windows.Should_Close (As_Window (Handle)) loop
      Waiting := True;
      Guikit.Vulkan.Wait_For_Events (0.016);
      Guikit.Vulkan.Poll_Events;
      Waiting := False;
      Serve_Screen_Reader (Handle);

      --  The input in the order it came: a Backspace typed between two
      --  letters deletes the first of them, and Enter searches for what was
      --  typed before it.
      declare
         use type Glfw.Input.Keys.Key;
         use type Glfw.Input.Mouse.Button;
         use type Guikit.Input.Pending.Event_Kind;
         Item  : Guikit.Input.Pending.Event;
         Taken : Boolean;
      begin
         loop
            Handle.Take (Item, Taken);
            exit when not Taken;
            if Item.Kind = Guikit.Input.Pending.Character_Input then
               if Settings_Open then
                  --  A letter for the font list, when it is open.
                  Guikit.Settings_Panel.Type_Text (Panel, Guikit.Utf8.Encode (Item.Code));
               else
                  Append (Query, Guikit.Utf8.Encode (Item.Code));
               end if;
            elsif Settings_Open and then Item.Kind = Guikit.Input.Pending.Scroll_Input then
               Guikit.Settings_Panel.Scroll (Panel, -Item.Notches);
            elsif Settings_Open and then Item.Kind = Guikit.Input.Pending.Button_Input then
               if Item.Button = Glfw.Input.Mouse.Left_Button and then Item.Pressed then
                  declare
                     Window_W, Window_H : Glfw.Size;
                     X : constant Integer := Integer (Glfw.Input.Mouse.Coordinate'Truncation (Item.X));
                     Y : constant Integer := Integer (Glfw.Input.Mouse.Coordinate'Truncation (Item.Y));
                  begin
                     Glfw.Windows.Get_Size (As_Window (Handle), Window_W, Window_H);
                     declare
                        Close : constant Guikit.Layout.Close_Button_Layout :=
                          Guikit.Layout.Panel_Close_Button
                            (0, 0, Natural (Window_W), Natural (Window_H), Line_Height);
                     begin
                        if Close.Visible and then not Guikit.Settings_Panel.List_Is_Open (Panel)
                          and then X in Close.X .. Close.X + Close.Width
                          and then Y in Close.Y .. Close.Y + Close.Height
                        then
                           Settings_Open := False;
                        elsif Guikit.Settings_Panel.Click (Panel, X, Y) then
                           Apply_Settings_Change;
                        end if;
                     end;
                  end;
               end if;
            elsif Item.Kind = Guikit.Input.Pending.Key_Input then
               if Item.Key = Glfw.Input.Keys.Comma and then Item.Modifiers.Control
                 and then not (Item.Modifiers.Shift or else Item.Modifiers.Alt or else Item.Modifiers.Super)
               then
                  --  Ctrl+comma shows the settings, and again the results.
                  Settings_Open := not Settings_Open;
                  if Settings_Open then
                     Fill_Settings_Panel;
                  end if;
               elsif Settings_Open and then Item.Key /= Glfw.Input.Keys.F11 then
                  if Item.Key = Glfw.Input.Keys.Escape and then not Guikit.Settings_Panel.List_Is_Open (Panel) then
                     Settings_Open := False;
                  elsif Guikit.Settings_Panel.Handle_Key
                    (Panel, Glfw.Input.Keys.Codes.To_Key_Code (Item.Key),
                     Glfw.Input.Keys.Codes.To_Modifiers (Item.Modifiers))
                  then
                     Apply_Settings_Change;
                  end if;
               elsif Item.Key = Glfw.Input.Keys.F11
                 and then not (Item.Modifiers.Shift or else Item.Modifiers.Control
                               or else Item.Modifiers.Alt or else Item.Modifiers.Super)
               then
                  --  F11 shows the window over the whole screen, and again brings it back.
                  if not Item.Repeat then
                     if Glfw.Windows.Full_Screen.Is_Full_Screen (As_Window (Handle)) then
                        Glfw.Windows.Full_Screen.Leave (As_Window (Handle), Handle.Windowed);
                     else
                        Glfw.Windows.Full_Screen.Enter (As_Window (Handle), Handle.Windowed);
                     end if;
                  end if;
               elsif Item.Key = Glfw.Input.Keys.Escape then
                  Quit := True;
               elsif Item.Key = Glfw.Input.Keys.Enter or else Item.Key = Glfw.Input.Keys.Numpad_Enter then
                  Run_Search;
               elsif Item.Key = Glfw.Input.Keys.Backspace then
                  Backspace (Query);
               elsif Item.Key = Glfw.Input.Keys.Up then
                  if Selected > 1 then
                     Selected := Selected - 1;
                  end if;
               elsif Item.Key = Glfw.Input.Keys.Down then
                  if Selected < Natural (Rows.Length) then
                     Selected := Selected + 1;
                  end if;
               end if;
            end if;
         end loop;
      end;

      exit when Quit;

      declare
         Frame_W, Frame_H : Glfw.Size;
      begin
         --  A resize is not delivered through the input callbacks, so detect it
         --  here and mark dirty; otherwise the resized window would not repaint.
         Glfw.Windows.Get_Framebuffer_Size (As_Window (Handle), Frame_W, Frame_H);
         if Natural (Frame_W) /= Natural (Last_Frame_W)
           or else Natural (Frame_H) /= Natural (Last_Frame_H)
         then
            Handle.Mark_Dirty;
            Last_Frame_W := Frame_W;
            Last_Frame_H := Frame_H;
         end if;

         --  Redraw only when something changed; otherwise the identical frame is
         --  already on screen and the build/submit/present path is skipped.
         if Handle.Dirty or else Guikit.Vulkan.Readback_Enabled (Vulkan) then
            Draw_Frame (Handle, Vulkan, Text);
            Handle.Clear_Dirty;
         end if;
      end;
   end loop;
   Guikit.Accessibility.Session.Forget (Window_Id);
   Guikit.Accessibility.Session.Stop;
exception
   --  A crash: written to the log, where a window started from a menu can
   --  still be asked what happened, then raised on to end the program.
   when Error : others =>
      Guikit.Error_Log.Write_Exception (Error, Search.Messages.Text ("log.stopped"));
      Guikit.Accessibility.Session.Stop;
      raise;
end Search.Desktop;
