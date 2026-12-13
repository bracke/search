with Ada.Command_Line;
with Ada.Directories;
with Ada.Text_IO;

with Imagelib;
with Search_Icons;

procedure Search_Release_Check is
   Errors : Natural := 0;

   procedure Require_File (Path : String) is
   begin
      if not Ada.Directories.Exists (Path) then
         Ada.Text_IO.Put_Line ("missing: " & Path);
         Errors := Errors + 1;
      end if;
   end Require_File;

begin
   Require_File ("../README.md");
   Require_File ("../docs/architecture.md");
   Require_File ("../docs/testing.md");
   Require_File ("../docs/release.md");
   Require_File ("../share/search.catalog");
   --  The build bundles the load-only i18n data into share/i18n (tools/i18n_bundle);
   --  search renders its catalog through the messages crate, which needs it.
   Require_File ("../share/i18n/formats.i18ndata");
   Require_File ("../examples/filename_search.adb");
   Require_File ("src/search_tests-query_tests.adb");
   Require_File ("src/search_tests-engine_tests.adb");
   Require_File ("src/search_tests-gui_tests.adb");
   Require_File ("../packaging/linux/search.desktop");
   Require_File ("../packaging/windows/search.iss");
   Require_File ("../packaging/INSTALL.md");

   --  The icons the packages ship must be what the drawing gives: an edit to
   --  the SVG without search_make_icons would ship the old picture on
   --  Windows and macOS only.
   Require_File ("../" & Search_Icons.Drawing);
   if Ada.Directories.Exists ("../" & Search_Icons.Drawing) then
      declare
         use type Imagelib.Byte_Array;
      begin
         if Search_Icons.Read ("../" & Search_Icons.Windows_File) /= Search_Icons.Windows_Icon ("..") then
            Ada.Text_IO.Put_Line (Search_Icons.Windows_File & " is not what " & Search_Icons.Drawing
                                  & " gives; run search_tests/bin/search_make_icons from the root");
            Errors := Errors + 1;
         end if;
         if Search_Icons.Read ("../" & Search_Icons.Mac_File) /= Search_Icons.Mac_Icon ("..") then
            Ada.Text_IO.Put_Line (Search_Icons.Mac_File & " is not what " & Search_Icons.Drawing
                                  & " gives; run search_tests/bin/search_make_icons from the root");
            Errors := Errors + 1;
         end if;
      end;
   end if;

   if Errors > 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Search_Release_Check;
