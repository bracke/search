with Imagelib;

--  search's icon: one drawing, and the .ico and .icns made from it
--  that are committed beside it -- the Windows build embeds the .ico in search.exe and
--  search-desktop.exe, and the macOS package puts the .icns in the .app.
package Search_Icons is

   --  The drawing, which the Linux packages install as it is.
   Drawing : constant String := "share/icons/hicolor/scalable/apps/search.svg";

   --  The Windows icon (both programs, their shortcuts and its installer).
   Windows_File : constant String := "packaging/windows/search.ico";

   --  The macOS icon (the .app and its disk image).
   Mac_File : constant String := "packaging/macos/search.icns";

   --  The Windows icon the drawing gives.
   --
   --  @param Root The repository's root.
   --  @return The .ico's bytes.
   function Windows_Icon (Root : String) return Imagelib.Byte_Array;

   --  The macOS icon the drawing gives.
   --
   --  @param Root The repository's root.
   --  @return The .icns's bytes.
   function Mac_Icon (Root : String) return Imagelib.Byte_Array;

   --  The bytes of a file.
   --
   --  @param Path The file.
   --  @return Its bytes; empty when it does not exist.
   function Read (Path : String) return Imagelib.Byte_Array;

   --  Write bytes to a file, replacing it.
   --
   --  @param Path The file.
   --  @param Data The bytes.
   procedure Write (Path : String; Data : Imagelib.Byte_Array);

end Search_Icons;
