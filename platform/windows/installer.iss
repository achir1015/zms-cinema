; 資料助秘雙影廳3D電影院 Windows 安裝程式（Inno Setup 6）
; 用法：ISCC /DAppVersion=0.9.0 installer.iss
; 安裝到使用者資料夾，不需系統管理員權限；程式內更新會用 /SILENT 覆蓋安裝並自動重開。

#ifndef AppVersion
  #define AppVersion "0.9.0"
#endif
#define AppName "資料助秘雙影廳3D電影院"
#define AppExe "ZMSCinema.exe"

[Setup]
AppId={{6C9D3BB0-D371-4222-9150-EE6645A1B4C4}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=吳玉柱 先生 與 Claude AI Opus 5.6
AppPublisherURL=https://achir1015.github.io/zms-cinema/
AppSupportURL=https://github.com/achir1015/zms-cinema
AppUpdatesURL=https://github.com/achir1015/zms-cinema/releases
DefaultDirName={localappdata}\Programs\ZMSCinema
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\..\..\build\release
OutputBaseFilename=ZMSCinema-Setup
SetupIconFile=..\icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no
VersionInfoVersion={#AppVersion}.0
VersionInfoProductName={#AppName}
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "cht"; MessagesFile: "ChineseTraditional.isl"

[Tasks]
Name: "desktopicon"; Description: "建立桌面捷徑"; GroupDescription: "其他工作："

[Files]
Source: "..\..\..\build\windows\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\..\build\windows\*.dll"; DestDir: "{app}"; Flags: ignoreversion
; FFmpeg（GPL，獨立執行檔：影片解碼與視窗擷取）
Source: "..\..\..\vendor\ffmpeg\*"; DestDir: "{app}\tools"; Flags: ignoreversion
; 管理伺服器（帳號、權限、片單、觀影紀錄存在 MariaDB；視窗投放；Quest 從區網連線）
Source: "..\..\server\dist\ZMSCinemaServer\*"; DestDir: "{app}\server"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{group}\資料助秘雙影廳管理伺服器"; Filename: "{app}\server\ZMSCinemaServer.exe"
Name: "{group}\解除安裝 {#AppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon
Name: "{autodesktop}\雙影廳管理伺服器"; Filename: "{app}\server\ZMSCinemaServer.exe"; Tasks: desktopicon

[UninstallRun]
; 只停止裝在本程式資料夾裡的伺服器與資料庫（不影響其他資料助秘系統的 MariaDB）
Filename: "powershell.exe"; Parameters: "-NoProfile -Command ""Get-CimInstance Win32_Process | Where-Object {{ $_.ExecutablePath -like '{app}\server\*' -or $_.ExecutablePath -like '{app}\tools\*' }} | ForEach-Object {{ Stop-Process -Id $_.ProcessId -Force }}"""; Flags: runhidden; RunOnceId: "StopServer"

[Messages]
cht.FinishedLabel=安裝完成。%n%n帳號、觀影紀錄與資料庫存放在：%n%LOCALAPPDATA%\ZMSCinemaServer%n（更新或解除安裝都不會刪除資料）。%nQuest Pro 要投放電腦視窗或看「我的影片」時，請在電腦開啟「雙影廳管理伺服器」並讓它開著。

[Run]
; 不加 skipifsilent：程式內更新（/SILENT）完成後也會自動重新開啟
Filename: "{app}\{#AppExe}"; Description: "立即開啟資料助秘雙影廳3D電影院"; Flags: nowait postinstall
