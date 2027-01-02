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
var
  AppCloseForm: TSetupForm;
  AppCloseStatus: TNewStaticText;
  AppCloseConfirmed: Boolean;

function IsFlydigiRunning(): Boolean;
var
  ResultCode: Integer;
  OutputFile: String;
  OutputText: AnsiString;
begin
  Result := False;
  OutputFile := ExpandConstant('{tmp}\fss5-process-check.txt');
  DeleteFile(OutputFile);
  if Exec(ExpandConstant('{cmd}'),
    '/C tasklist /FI "IMAGENAME eq Flydigi Space Station.exe" /NH > "' + OutputFile + '"',
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
  begin
    if LoadStringFromFile(OutputFile, OutputText) then
      Result := Pos('Flydigi Space Station.exe', OutputText) > 0;
  end;
  DeleteFile(OutputFile);
end;

procedure CloseAppButtonClick(Sender: TObject);
var
  ResultCode: Integer;
  I: Integer;
begin
  AppCloseStatus.Caption := 'Отправлена команда закрытия. Ожидание завершения приложения...';
  AppCloseForm.Update;

  if not Exec(ExpandConstant('{sys}\taskkill.exe'),
    '/IM "Flydigi Space Station.exe" /T', '', SW_HIDE,
    ewWaitUntilTerminated, ResultCode) then
  begin
    AppCloseStatus.Caption := 'Не удалось отправить команду закрытия. Закройте приложение вручную.';
    AppCloseForm.Update;
    exit;
  end;

  for I := 1 to 30 do
  begin
    Sleep(500);
    if not IsFlydigiRunning() then
    begin
      AppCloseConfirmed := True;
      AppCloseForm.Close;
      exit;
    end;
  end;

  { Some Electron builds keep running in the system tray after a normal close request.
    If that happens, force-stop the exact application process so patching can continue. }
  AppCloseStatus.Caption := 'Приложение не завершилось штатно. Выполняется принудительное закрытие...';
  AppCloseForm.Update;

  if not Exec(ExpandConstant('{sys}\\taskkill.exe'),
    '/F /IM "Flydigi Space Station.exe" /T', '', SW_HIDE,
    ewWaitUntilTerminated, ResultCode) then
  begin
    AppCloseStatus.Caption := 'Не удалось завершить приложение. Закройте Flydigi Space Station вручную.';
    AppCloseForm.Update;
    exit;
  end;

  for I := 1 to 20 do
  begin
    Sleep(500);
    if not IsFlydigiRunning() then
    begin
      AppCloseConfirmed := True;
      AppCloseForm.Close;
      exit;
    end;
  end;

  AppCloseStatus.Caption := 'Flydigi Space Station всё ещё работает. Закройте приложение вручную.';
  AppCloseForm.Update;
end;

procedure CancelCloseButtonClick(Sender: TObject);
begin
  AppCloseConfirmed := False;
  AppCloseForm.Close;
end;

function AskToCloseFlydigi(): Boolean;
var
  Info: TNewStaticText;
  CloseButton: TNewButton;
  CancelButton: TNewButton;
begin
  Result := True;
  while IsFlydigiRunning() do
  begin
    AppCloseForm := CreateCustomForm(430, 170, False, False);
    AppCloseConfirmed := False;
    try
      AppCloseForm.Caption := 'Flydigi Space Station запущена';
      AppCloseForm.Position := poScreenCenter;

      Info := TNewStaticText.Create(AppCloseForm);
      Info.Parent := AppCloseForm;
      Info.Left := ScaleX(16);
      Info.Top := ScaleY(16);
      Info.Width := ScaleX(398);
      Info.Height := ScaleY(54);
      Info.WordWrap := True;
      Info.Caption := 'Перед установкой русификации необходимо закрыть Flydigi Space Station.' + #13#10 +
        'Нажмите кнопку ниже, чтобы закрыть приложение и продолжить установку.' + #13#10 +
        'Если обычное закрытие не сработает за 15 секунд, процесс будет завершён принудительно.';

      AppCloseStatus := TNewStaticText.Create(AppCloseForm);
      AppCloseStatus.Parent := AppCloseForm;
      AppCloseStatus.Left := ScaleX(16);
      AppCloseStatus.Top := ScaleY(78);
      AppCloseStatus.Width := ScaleX(398);
      AppCloseStatus.Height := ScaleY(32);
      AppCloseStatus.WordWrap := True;
      AppCloseStatus.Caption := '';

      CloseButton := TNewButton.Create(AppCloseForm);
      CloseButton.Parent := AppCloseForm;
      CloseButton.Left := ScaleX(16);
      CloseButton.Top := ScaleY(122);
      CloseButton.Width := ScaleX(245);
      CloseButton.Height := ScaleY(30);
      CloseButton.Caption := 'Закрыть Flydigi Space Station';
      CloseButton.OnClick := @CloseAppButtonClick;
      CloseButton.Default := True;

      CancelButton := TNewButton.Create(AppCloseForm);
      CancelButton.Parent := AppCloseForm;
      CancelButton.Left := ScaleX(276);
      CancelButton.Top := ScaleY(122);
      CancelButton.Width := ScaleX(138);
      CancelButton.Height := ScaleY(30);
      CancelButton.Caption := 'Отмена';
      CancelButton.OnClick := @CancelCloseButtonClick;
      CancelButton.Cancel := True;

      AppCloseForm.ShowModal();
      if not AppCloseConfirmed then
      begin
        Result := False;
        exit;
      end;
    finally
      AppCloseForm.Free;
    end;
  end;
end;

function InitializeSetup(): Boolean;
var
  ExePath: String;
  ActualVersion: String;
begin
  Result := False;

  if not AskToCloseFlydigi() then
  begin
    MsgBox('Установка русификации отменена.', mbInformation, MB_OK);
    exit;
  end;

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
