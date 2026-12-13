with Glfw.Windows;

--  search-desktop's window icon, drawn from the SVG the packages install.
--  Where the window system takes the icon from elsewhere (Wayland and the
--  Linux menu entry, macOS and the .app, Windows and search-desktop.exe's own
--  resource) GLFW ignores it; X11 shows it.
package Search.Window_Icon is

   --  Give Window search's icon, if its drawing is found and draws.
   --
   --  @param Window GLFW window receiving the icon.
   procedure Set (Window : not null access Glfw.Windows.Window);

end Search.Window_Icon;
