#ifndef MyAppVersion
#define MyAppVersion "0.1.0-alpha.1"
#endif

#ifndef MyAppBuildDir
#define MyAppBuildDir "..\..\build\windows\x64\runner\Release"
#endif

#ifndef MyOutputDir
#define MyOutputDir "..\.."
#endif

[Setup]
AppId={{9A6B54D1-7C91-4E53-B39B-6D2F0C94B2A1}
AppName=Piko
AppVersion={#MyAppVersion}
AppPublisher=Piko contributors
AppPublisherURL=https://github.com/ilyeshdz/piko
AppSupportURL=https://github.com/ilyeshdz/piko/releases
AppUpdatesURL=https://github.com/ilyeshdz/piko/releases
DefaultDirName={localappdata}\Programs\Piko
DefaultGroupName=Piko
DisableProgramGroupPage=yes
OutputDir={#MyOutputDir}
OutputBaseFilename=piko-windows-x64-setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\piko.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#MyAppBuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Piko"; Filename: "{app}\piko.exe"
Name: "{autodesktop}\Piko"; Filename: "{app}\piko.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\piko.exe"; Description: "{cm:LaunchProgram,Piko}"; Flags: nowait postinstall skipifsilent
