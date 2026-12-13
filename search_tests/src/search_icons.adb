with Ada.Directories;
with Ada.Streams.Stream_IO;

with Imagelib.Encoding;

package body Search_Icons is

   function Read (Path : String) return Imagelib.Byte_Array is
      use Ada.Streams.Stream_IO;
      File : File_Type;
   begin
      if not Ada.Directories.Exists (Path) then
         return [1 .. 0 => 0];
      end if;
      declare
         Data : Imagelib.Byte_Array (1 .. Ada.Streams.Stream_Element_Offset (Ada.Directories.Size (Path)));
         Last : Ada.Streams.Stream_Element_Offset;
      begin
         Open (File, In_File, Path);
         Read (File, Data, Last);
         Close (File);
         return Data (1 .. Last);
      end;
   end Read;

   procedure Write (Path : String; Data : Imagelib.Byte_Array) is
      use Ada.Streams.Stream_IO;
      File : File_Type;
   begin
      Ada.Directories.Create_Path (Ada.Directories.Containing_Directory (Path));
      Create (File, Out_File, Path);
      Write (File, Data);
      Close (File);
   end Write;

   function Windows_Icon (Root : String) return Imagelib.Byte_Array is
     (Imagelib.Encoding.Windows_Icon (Read (Root & "/" & Drawing)));

   function Mac_Icon (Root : String) return Imagelib.Byte_Array is
     (Imagelib.Encoding.Mac_Icon (Read (Root & "/" & Drawing)));

end Search_Icons;
