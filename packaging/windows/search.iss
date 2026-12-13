; Inno Setup script for search's Windows installer.
;
;   iscc /DAppVersion=0.1.0 /DNumericVersion=0.1.0.0 /DSourceDir=STAGED
;        /DOutputDir=OUT /DOutputName=search-0.1.0-windows-x86_64-setup
;        packaging\windows\search.iss
;
; STAGED is the folder the zip package is made from (bin\search.exe and
; bin\search-desktop.exe with their DLLs, share\, README.md, INSTALL.md). It
; is installed as it is, so the programs keep finding share\ beside bin\. A user without administrator
; rights can install for themselves alone; the setup asks.
;
; The installer is not signed: Windows SmartScreen warns about it until
; "More info" and "Run anyway" are chosen.

#ifndef AppVersion
  #error AppVersion must be defined
#endif
#ifndef NumericVersion
  #error NumericVersion must be defined
#endif
#ifndef SourceDir
  #error SourceDir must be defined
#endif
#ifndef OutputDir
  #error OutputDir must be defined
#endif
#ifndef OutputName
  #error OutputName must be defined
#endif

[Setup]
; Identifies the application to Windows across versions: never change it.
AppId={{512F7538-83B4-459C-98C1-0ED1F82D9D07}
AppName=Search
AppVersion={#AppVersion}
AppVerName=Search {#AppVersion}
AppPublisher=Bent Bracke
AppPublisherURL=https://github.com/bracke/search
AppSupportURL=https://github.com/bracke/search/issues
VersionInfoVersion={#NumericVersion}
DefaultDirName={autopf}\Search
DefaultGroupName=Search
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\bin\search-desktop.exe
; The setup program's own icon, the one both programs carry (relative to this
; script).
SetupIconFile=search.ico
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; The Start menu and the desktop open the window; the command-line search is
; in {app}\bin, for a terminal.
[Icons]
Name: "{autoprograms}\Search"; Filename: "{app}\bin\search-desktop.exe"; WorkingDir: "{userdocs}"
Name: "{autodesktop}\Search"; Filename: "{app}\bin\search-desktop.exe"; WorkingDir: "{userdocs}"; Tasks: desktopicon

[Run]
Filename: "{app}\bin\search-desktop.exe"; WorkingDir: "{userdocs}"; Description: "{cm:LaunchProgram,Search}"; Flags: nowait postinstall skipifsilent
