with Search_Config;

package Search is
   pragma Preelaborate;

   Name    : constant String := "search";
   --  The crate version from alire.toml, through Alire's generated config,
   --  so a release's version bump reaches --version with nothing else to edit.
   Version : constant String := Search_Config.Crate_Version;
end Search;
