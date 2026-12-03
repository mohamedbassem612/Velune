
; Inno Setup script for the Velune Desktop Windows installer.
; Compiled by the "Build Windows installer" step in .github/workflows/desktop-packages.yml:
;   iscc /DPackageDir=<staged Velune-Desktop folder> /DAppVersion=<version> /O<output dir> desktop/scripts/installer.iss

#ifndef PackageDir
  #error "PackageDir is not defined. Pass /DPackageDir=<path to the staged Velune-Desktop folder>."
#endif
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{7F3A2C41-9E5B-4F0A-9C3D-2E6B8A1D5F07}
AppName=Velune
AppVersion={#AppVersion}
AppPublisher=mohamedbassem612
AppPublisherURL=https://github.com/mohamedbassem612/Velune
AppSupportURL=https://github.com/mohamedbassem612/Velune/issues
DefaultDirName={autopf}\Velune
DefaultGroupName=Velune
OutputBaseFilename=Velune-Desktop-windows-x64-setup
SetupIconFile=..\assets\velune.ico
UninstallDisplayIcon={app}\velune.exe
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
WizardStyle=modern
DisableProgramGroupPage=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"

[Files]
Source: "{#PackageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Velune"; Filename: "{app}\velune.exe"; IconFilename: "{app}\velune.exe"; IconIndex: 0
Name: "{autodesktop}\Velune"; Filename: "{app}\velune.exe"; IconFilename: "{app}\velune.exe"; IconIndex: 0; Tasks: desktopicon

[Run]
Filename: "{app}\velune.exe"; Description: "Launch Velune"; Flags: nowait postinstall skipifsilent

