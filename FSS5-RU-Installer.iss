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
ReadyLabel2a=Автор ZAMHome
ReadyLabel2b=Автор ZAMHome

[Files]
Source: "Install-FSS5-RU.js"; DestDir: "{tmp}\FSS5-RU"; Flags: ignoreversion
Source: "Version\5.1.0.13\manifest.json"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13"; Flags: ignoreversion
Source: "Version\5.1.0.13\assets\index-CLoJfle1.js"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\assets"; Flags: ignoreversion
Source: "Version\5.1.0.13\assets\i18n-DZBUGHTE.js"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\assets"; Flags: ignoreversion
Source: "Version\5.1.0.13\assets\XHapticsPage-CTJ4efRf.js"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\assets"; Flags: ignoreversion
Source: "Version\5.1.0.13\assets\XHapticsPage-BAPphTTC.css"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\assets"; Flags: ignoreversion
Source: "Version\5.1.0.13\locales\ru\translation.json"; DestDir: "{tmp}\FSS5-RU\Version\5.1.0.13\locales\ru"; Flags: ignoreversion
Source: "Build\Node\*"; DestDir: "{tmp}\FSS5-RU\Runtime\Node"; Flags: ignoreversion recursesubdirs createallsubdirs

[Code]
function InitializeSetup(): Boolean;
var
  ExePath: String;
  ActualVersion: String;
begin
  Result := False;
  ExePath := ExpandConstant('{autopf}\Flydigi Space Station\Flydigi Space Station.exe');

  if not FileExists(ExePath) then
  begin
    MsgBox('Не найдено приложение Flydigi Space Station:' + #13#10 + ExePath + #13#10#13#10 +
      'Установка русификации отменена.', mbCriticalError, MB_OK);
    exit;
  end;

  if not GetVersionNumbersString(ExePath, ActualVersion) then
  begin
    MsgBox('Не удалось прочитать версию файла Flydigi Space Station.exe.' + #13#10 +
      'Установка русификации отменена.', mbCriticalError, MB_OK);
    exit;
  end;

  if ActualVersion <> '{#AppVersion}' then
  begin
    MsgBox('Несовместимая версия Flydigi Space Station.exe.' + #13#10#13#10 +
      'Обнаружена версия: ' + ActualVersion + #13#10 +
      'Требуется версия: {#AppVersion}' + #13#10#13#10 +
      'Этот комплект патча предназначен только для Flydigi Space Station {#AppVersion}.' + #13#10 +
      'Установка отменена.', mbCriticalError, MB_OK);
    exit;
  end;

  Result := True;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  NodePath: String;
  ScriptPath: String;
  Params: String;
begin
  if CurStep = ssPostInstall then
  begin
    NodePath := ExpandConstant('{tmp}\FSS5-RU\Runtime\Node\node.exe');
    ScriptPath := ExpandConstant('{tmp}\FSS5-RU\Install-FSS5-RU.js');
    Params := '"' + ScriptPath + '" --install-root "' +
      ExpandConstant('{autopf}\Flydigi Space Station') + '"';

    if not FileExists(NodePath) then
    begin
      MsgBox('В комплекте установщика не найден portable Node.js.' + #13#10 +
        'Повторно скачайте установщик и запустите его ещё раз.',
        mbCriticalError, MB_OK);
      RaiseException('Не найден portable Node.js.');
    end;

    if not Exec(NodePath, Params, ExpandConstant('{tmp}\FSS5-RU'), SW_SHOW,
      ewWaitUntilTerminated, ResultCode) then
    begin
      MsgBox('Не удалось запустить встроенный компонент установки русификации.',
        mbCriticalError, MB_OK);
      RaiseException('Не удалось запустить JavaScript-патчер.');
    end;

    if ResultCode <> 0 then
    begin
      MsgBox('Установка патча завершилась с ошибкой (код ' + IntToStr(ResultCode) + ').' + #13#10#13#10 +
        'Подробности отображены в окне патчера.',
        mbCriticalError, MB_OK);
      RaiseException('Установка патча не выполнена.');
    end;

    MsgBox('Русификация Flydigi Space Station {#AppVersion} успешно установлена.' + #13#10 +
      'Резервная копия исходных файлов сохранена в каталоге установки.',
      mbInformation, MB_OK);
  end;
end;

procedure DeinitializeSetup();
begin
  DelTree(ExpandConstant('{tmp}\FSS5-RU'), True, True, True);
end;
