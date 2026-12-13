# Installing search

search is two programs: `search-desktop`, the window, and `search`, the same
search on the command line (`search ROOT PATTERN`).

Each build offers installers as well as plain archives:

- **Linux:** `search-VERSION-linux-x86_64.deb` (Debian, Ubuntu) or `.rpm`
  (Fedora, openSUSE). Install it with your package manager, e.g.
  `sudo apt install ./search-VERSION-linux-x86_64.deb`; it pulls in GLFW and
  the Vulkan loader, puts both programs in `/opt/search` with `search` and
  `search-desktop` on your PATH, and adds Search to the applications menu.
- **Windows:** `search-VERSION-windows-x86_64-setup.exe` installs it, for you
  alone or for everyone, with a Start menu entry for the window and an
  uninstaller. The command-line `search.exe` is in the installation's `bin`
  folder.
- **macOS:** `search-VERSION-macos-arm64.dmg` (Apple silicon) or
  `macos-x86_64.dmg` (Intel). Drag Search to Applications. It carries every
  library it needs, so Homebrew is not required. The command-line program is
  inside it, at `Search.app/Contents/MacOS/search`.

None of them is signed by a paid certificate, so Windows and macOS ask once
before running a downloaded copy: on Windows choose "More info", then "Run
anyway"; on macOS open it, then choose "Open Anyway" under System Settings,
Privacy & Security.

The rest of this file is about the plain archive, which this file comes in:

- `bin/search-desktop` and `bin/search` (`.exe` on Windows): the programs.
- `share/`: the message catalogue, the locale data and the icon. Keep it next
  to `bin/`: the programs look for `share/` one level above their own folder.

Unpack the archive anywhere and start `bin/search-desktop`, optionally with
the folder to search (`bin/search-desktop ~/Projects`).

search-desktop draws with Vulkan, so it needs a Vulkan driver for your
graphics card, and a font. The command-line `search` needs neither.

## Linux (x86_64)

Built on Ubuntu 24.04, so it needs glibc 2.39 or newer. Install GLFW, the
Vulkan loader and a font:

- Debian, Ubuntu: `sudo apt install libglfw3 libvulkan1 mesa-vulkan-drivers fonts-dejavu-core`
- Fedora: `sudo dnf install glfw vulkan-loader mesa-vulkan-drivers dejavu-sans-fonts`
- Arch: `sudo pacman -S glfw vulkan-icd-loader ttf-dejavu` plus your card's
  Vulkan driver

## Windows (x86_64)

GLFW and the other DLLs it needs are in `bin\`. The Vulkan loader
(`vulkan-1.dll`) comes with the graphics driver from AMD, Intel or NVIDIA;
update the driver if search-desktop reports that Vulkan is missing.

## macOS (Apple silicon or Intel)

Install the libraries from Homebrew: `brew install glfw vulkan-loader molten-vk`.
The programs are not signed by an Apple developer ID, so macOS blocks a
downloaded copy. Clear the quarantine flag once, in the unpacked folder:

    xattr -dr com.apple.quarantine .

The Apple silicon build needs Homebrew in `/opt/homebrew`, the Intel build in
`/usr/local`: their default places.

## When something goes wrong

Started from a menu, search-desktop has no terminal to report to. What goes
wrong -- no usable font, a crash -- is written to a log file, made only when
there is something in it:

- Linux: `~/.local/state/search/search.log` (under `$XDG_STATE_HOME` when
  that is set)
- macOS: `~/Library/Logs/search/search.log`, also listed in Console.app
- Windows: `%LOCALAPPDATA%\search\search.log`

Past 1 MiB it is moved aside to `search.old.log`.
