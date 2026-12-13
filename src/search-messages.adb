with Hostkit.Resources;

with Guikit.Localization;

--  The catalogue code is guikit's (Guikit.Localization), shared with files,
--  archive and launcher: the locale comes from the host (so Windows and
--  macOS render in the user's language when no LANG is set), and a regional
--  locale falls back to its language, then to English. Search says only
--  where its catalogue is; share/search.catalog is its only catalogue.
package body Search.Messages is

   function Text (Key : String) return String is (Guikit.Localization.Text (Key));

begin
   --  share/search.catalog found from the program's own executable (beside
   --  it, or above an installed bin/ or a tests/bin/), never from the
   --  directory it was started in.
   Guikit.Localization.Configure (Hostkit.Resources.Beside_Executable ("share/search.catalog"));
end Search.Messages;
