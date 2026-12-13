with Interfaces;

with Glfw.Windows.Icon;
with Hostkit.Resources;
with Imagelib;

package body Search.Window_Icon is

   --  A size window managers scale down cleanly to a title bar or switcher.
   Side : constant := 48;

   procedure Set (Window : not null access Glfw.Windows.Window) is
      use type Imagelib.Outcome;
      Path   : constant String :=
        Hostkit.Resources.Beside_Executable ("share/icons/hicolor/scalable/apps/search.svg");
      Drawn  : Imagelib.Image;
      Status : Imagelib.Outcome;
   begin
      if Path = "" then
         return;
      end if;
      Imagelib.Decode_File (Path, Drawn, Status, Max_Side => Side, Upscale => True);
      if Status /= Imagelib.Decoded or else Drawn.Width = 0 or else Drawn.Height = 0 then
         return;
      end if;
      declare
         Pixels : Glfw.Windows.Icon.RGBA_Pixels (1 .. Drawn.Width * Drawn.Height * 4);
      begin
         for I in Pixels'Range loop
            Pixels (I) := Interfaces.Unsigned_8 (Drawn.Pixels.Element (I - 1));
         end loop;
         Glfw.Windows.Icon.Set_Icon (Window, Pixels, Drawn.Width, Drawn.Height);
      end;
   end Set;

end Search.Window_Icon;
