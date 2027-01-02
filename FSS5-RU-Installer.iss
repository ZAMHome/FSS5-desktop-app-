#define AppName "Flydigi Space Station — Русификация"
#define AppVersion "5.1.0.13"
#define Publisher "RUS by ZAMHome"

[Setup]
AppId={{A7E9A77D-9F3C-4D0D-AF15-51F551013013}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#Publisher}
DefaultDirName={autopf}\Flydigi Space Station
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesInstallIn64BitMode=x64
OutputDir=dist
OutputBaseFilename=FSS5-RU-Installer-{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
Uninstallable=no
SetupLogging=yes

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Messages]

[Files]
Source: "Install-FSS5-RU.ps1"; DestDir: "{tmp}\FSS5-RU"; Flags: ignoreversion
Source: "tools\Disable-FSS5-AsarCheck.ps1"; DestDir: "{tmp}\FSS5-RU\tools"; Flags: ignoreversion
Source: "Version\5.1.0.13\manifest.json"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13"; Flags: ignoreversion
Source: "Version\5.1.0.13\assets\index-CLoJfle1.js"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\assets"; Flags: ignoreversion
Source: "Version\5.1.0.13\assets\i18n-DZBUGHTE.js"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\assets"; Flags: ignoreversion
Source: "Version\5.1.0.13\assets\XHapticsPage-CTJ4efRf.js"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\assets"; Flags: ignoreversion
Source: "Version\5.1.0.13\assets\XHapticsPage-BAPphTTC.css"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\assets"; Flags: ignoreversion
Source: "Version\5.1.0.13\locales\ru\translation.json"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\locales\ru"; Flags: ignoreversion

[Code]
procedure InitializeWizard();
begin
  WizardForm.ReadyLabel.Caption :=
    'Программа установки готова начать установку Flydigi Space Station — Русификация на ваш компьютер.' +
    Chr(13) + Chr(10) + Chr(13) + Chr(10) +
    'Улучшенная русская локализация.' + Chr(13) + Chr(10) +
    'Автор локализации ZAMHome.';
end;

function InitializeSetup(): Boolean;
var
  ExePath: String;
  ActualVersion: String;
begin
  Result := False;
  ExePath := ExpandConstant('{autopf}\Flydigi Space Station\Flydigi Space Station.exe');

  if not FileExists(ExePath) then
  begin
    MsgBox('Не найдено приложение Flydigi Space Station:' + Chr(13) + Chr(10) + ExePath + Chr(13) + Chr(10) + Chr(13) + Chr(10) +
      'Установка русификации отменена.', mbCriticalError, MB_OK);
    exit;
  end;

  if not GetVersionNumbersString(ExePath, ActualVersion) then
  begin
    MsgBox('Не удалось прочитать версию файла Flydigi Space Station.exe.' + Chr(13) + Chr(10) +
      'Установка русификации отменена.', mbCriticalError, MB_OK);
    exit;
  end;

  if ActualVersion <> '{#AppVersion}' then
  begin
    MsgBox('Несовместимая версия Flydigi Space Station.exe.' + Chr(13) + Chr(10) + Chr(13) + Chr(10) +
      'Обнаружена версия: ' + ActualVersion + Chr(13) + Chr(10) +
      'Требуется версия: {#AppVersion}' + Chr(13) + Chr(10) + Chr(13) + Chr(10) +
      'Этот комплект патча предназначен только для Flydigi Space Station {#AppVersion}.' + Chr(13) + Chr(10) +
      'Установка отменена.', mbCriticalError, MB_OK);
    exit;
  end;

  Result := True;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  ScriptPath: String;
  Params: String;
begin
  if CurStep = ssPostInstall then
  begin
    ScriptPath := ExpandConstant('{tmp}\FSS5-RU\Install-FSS5-RU.ps1');
    Params := '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "' + ScriptPath + '"';

    if not Exec('pwsh.exe', Params, ExpandConstant('{tmp}\FSS5-RU'), SW_SHOW,
      ewWaitUntilTerminated, ResultCode) then
    begin
      MsgBox('Не удалось запустить PowerShell 7 (pwsh.exe).' + Chr(13) + Chr(10) +
        'Установите PowerShell 7 и Node.js с npm, затем повторите запуск.',
        mbCriticalError, MB_OK);
      RaiseException('Не удалось запустить установщик патча.');
    end;

    if ResultCode <> 0 then
    begin
      MsgBox('Установка патча завершилась с ошибкой (код ' + IntToStr(ResultCode) + ').' + Chr(13) + Chr(10) + Chr(13) + Chr(10) +
        'Подробности доступны в журнале установщика и окне PowerShell.',
        mbCriticalError, MB_OK);
      RaiseException('Установка патча не выполнена.');
    end;

    MsgBox('Русификация Flydigi Space Station {#AppVersion} успешно установлена.' + Chr(13) + Chr(10) +
      'Резервная копия исходных файлов сохранена в каталоге установки.',
      mbInformation, MB_OK);
  end;
end;

procedure DeinitializeSetup();
begin
  DelTree(ExpandConstant('{tmp}\FSS5-RU'), True, True, True);
end;
