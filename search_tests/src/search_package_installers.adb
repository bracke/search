with Ada.Command_Line;
with Ada.Exceptions;
with Ada.Strings.Unbounded;
with Ada.Text_IO;

with Project_Tools.Files;
with Project_Tools.Packaging;

--  search's installers, built from the staged tree its archive is made from
--  (bin/search and bin/search-desktop, share/, README.md, INSTALL.md):
--
--    search_package_installers linux   STAGED VERSION OUT
--    search_package_installers macos   STAGED VERSION OUT PLATFORM
--    search_package_installers windows STAGED VERSION OUT PLATFORM
--
--  writing search-VERSION-linux-x86_64.deb and .rpm, the .dmg, or
--  search-VERSION-PLATFORM-setup.exe to OUT. Run it from the repository root:
--  it reads alire.toml and packaging/. The mechanics are
--  Project_Tools.Packaging's; what is here is what search's packages say
--  about it -- two programs, the command-line search that answers --version
--  and the search-desktop window the menu entry and the .app open.
procedure Search_Package_Installers is

   use Ada.Strings.Unbounded;

   package Packaging renames Project_Tools.Packaging;

   function "+" (Item : String) return Unbounded_String renames To_Unbounded_String;

   procedure Usage is
   begin
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "usage: search_package_installers linux STAGED VERSION OUT" & ASCII.LF
         & "       search_package_installers macos|windows STAGED VERSION OUT PLATFORM");
      Ada.Command_Line.Set_Exit_Status (2);
   end Usage;

   function Argument (Number : Positive) return String is (Ada.Command_Line.Argument (Number));

   Windowed : constant String := "search-desktop";

begin
   if Ada.Command_Line.Argument_Count < 4 then
      Usage;
      return;
   end if;

   declare
      Manifest : constant String := Project_Tools.Files.Read_Raw_File ("alire.toml");
      App      : constant Packaging.Application :=
        (Program      => +"search",
         Display_Name => +"Search",
         Identifier   => +"dk.bracke.search",
         Summary      => +"Desktop filesystem search",
         Description  =>
           +("Finds files and folders by name, path or content, with literal or" & ASCII.LF
             & "regular-expression patterns, honouring .gitignore: search-desktop in a" & ASCII.LF
             & "window drawn with Vulkan, search on the command line."),
         Maintainer   => +Packaging.Manifest_Value (Manifest, "maintainers"),
         Homepage     => +Packaging.Manifest_Value (Manifest, "website"),
         License      => +Packaging.Manifest_Value (Manifest, "licenses"),
         Deb_Section  => +"utils",
         Mac_Category => +"public.app-category.utilities",
         Mac_Icon     => +"packaging/macos/search.icns");
      Format  : constant String := Argument (1);
      Staged  : constant String := Argument (2);
      Version : constant String := Argument (3);
      Output  : constant String := Argument (4);
   begin
      if Format = "linux" and then Ada.Command_Line.Argument_Count = 4 then
         Packaging.Build_Linux_Packages
           (App, Staged, Version, Output,
            Extras         =>
              [(Source      => +"packaging/linux/search.desktop",
                Destination => +"/usr/share/applications/search.desktop"),
               (Source      => +"share/icons/hicolor/scalable/apps/search.svg",
                Destination => +"/usr/share/icons/hicolor/scalable/apps/search.svg")],
            Deb_Recommends => [1 => +"fonts-dejavu-core | fonts-noto-core"],
            Other_Programs => [1 => +Windowed]);
      elsif Format = "macos" and then Ada.Command_Line.Argument_Count = 5 then
         Packaging.Build_Mac_Disk_Image (App, Staged, Version, Output, Platform => Argument (5), Opens => Windowed);
      elsif Format = "windows" and then Ada.Command_Line.Argument_Count = 5 then
         Packaging.Build_Windows_Installer
           (Script      => "packaging/windows/search.iss",
            Staged      => Staged,
            Version     => Version,
            Output_Dir  => Output,
            Output_Name => "search-" & Version & "-" & Argument (5) & "-setup");
      else
         Usage;
      end if;
   end;
exception
   when Error : Packaging.Packaging_Error =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, "search_package_installers: " & Ada.Exceptions.Exception_Message (Error));
      Ada.Command_Line.Set_Exit_Status (1);
end Search_Package_Installers;
