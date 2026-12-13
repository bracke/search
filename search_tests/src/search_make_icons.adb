with Ada.Text_IO;

with Search_Icons;

--  Draw search's icon into the .ico and .icns committed beside it.
--  Run from the repository root after changing the drawing; search_release_check
--  fails while they differ from what it gives.
procedure Search_Make_Icons is
begin
   Search_Icons.Write (Search_Icons.Windows_File, Search_Icons.Windows_Icon ("."));
   Ada.Text_IO.Put_Line ("wrote " & Search_Icons.Windows_File);
   Search_Icons.Write (Search_Icons.Mac_File, Search_Icons.Mac_Icon ("."));
   Ada.Text_IO.Put_Line ("wrote " & Search_Icons.Mac_File);
end Search_Make_Icons;
