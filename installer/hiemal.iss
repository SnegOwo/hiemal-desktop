; Windows installer. Build the app first, then:
;   iscc installer\hiemal.iss /DAppVersion=0.1.0-lambda /DSource=<folder with hiemal.exe>
; Installs for the current user only, so it never asks for an administrator.

#ifndef AppVersion
  #error Pass /DAppVersion=x.y.z-lambda
#endif
#ifndef Source
  #define Source "..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{8C1B0E4F-5B0C-4C55-9B57-6A1D0C6E7B21}
AppName=Hiemal
AppVersion={#AppVersion}
AppPublisher=Sneg
AppPublisherURL=https://github.com/SnegOwo/hiemal-desktop
AppSupportURL=https://github.com/SnegOwo/hiemal-desktop/issues
DefaultDirName={localappdata}\Programs\Hiemal
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputBaseFilename=hiemal-desktop-v{#AppVersion}-windows-x64-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\hiemal.exe
UninstallDisplayName=Hiemal
LicenseFile=..\LICENSE
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; Closing the window only sends Hiemal to the tray; an update has to replace it.
CloseApplications=force
RestartApplications=no

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[InstallDelete]
; Assets that a newer version no longer has.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Hiemal"; Filename: "{app}\hiemal.exe"
Name: "{autodesktop}\Hiemal"; Filename: "{app}\hiemal.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\hiemal.exe"; Description: "{cm:LaunchProgram,Hiemal}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/IM hiemal.exe /F"; Flags: runhidden; RunOnceId: "CloseHiemal"

[Registry]
; The app registers its sign-in link itself. It goes when the app goes.
Root: HKCU; Subkey: "Software\Classes\com.sneg.hiemal"; Flags: dontcreatekey uninsdeletekey
