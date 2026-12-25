unit _1704_ZASR_Whisper_LCLForm;

{ Demo 1703 - zASR-Whisper x LingoFuse speech-to-text self check (LCL).

  What the user sees
    A header with the purpose and the click path, configurable endpoint / audio
    file / language / ITN controls, ten PASS/FAIL check rows, a preview of the
    service info and transcript, and the run log at the bottom.

  Command line:
    --auto                    run all checks, screenshot, write files, exit
    --endpoint=ipc:asr        choose the LingoFuse endpoint
    --audio=en.mp3            audio file (relative to the exe or absolute)
    --language=auto|zh|en|... requested language hint
    --no-itn                  turn inverse text normalization off
    --keep-service            keep a service started by this demo running }

{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

interface

uses
  Classes, SysUtils, StrUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  Z.Core, Z.PascalStrings, Z.Json,
  ASR.Types, ASR.Json, ASR.Protocol, ASR.Client, ASR.Service.Manager,
  ASRDemo.Kit;

type
  TASRCheckRow = record
    Name: string;
    Detail: string;
    Ok: Boolean;
    Ms: Int64;
  end;

  TASRDemoForm = class(TForm)
    pnlHeader: TPanel;
    lblTitle: TLabel;
    lblPurpose: TLabel;
    lblEndpoint: TLabel;
    edEndpoint: TEdit;
    lblAudio: TLabel;
    edAudio: TEdit;
    lblLanguage: TLabel;
    cbLanguage: TComboBox;
    chkItn: TCheckBox;
    btnRun: TButton;
    lblStatus: TLabel;
    pnlLeft: TPanel;
    lblChecksCap: TLabel;
    memoChecks: TMemo;
    pnlRight: TPanel;
    lblOutCap: TLabel;
    memoOut: TMemo;
    pnlBottom: TPanel;
    lblLogCap: TLabel;
    memoLog: TMemo;
    TimerLog: TTimer;
    TimerAuto: TTimer;
    TimerClose: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure btnRunClick(Sender: TObject);
    procedure TimerLogTimer(Sender: TObject);
    procedure TimerAutoTimer(Sender: TObject);
    procedure TimerCloseTimer(Sender: TObject);
  private
    FAuto: Boolean;
    FKeepService: Boolean;
    FBusy: Boolean;
    FStopHandled: Boolean;
    FRows: array of TASRCheckRow;
    FLog: TDemoRunLog;
    FMgr: TASRServiceManager;
    FClient: TASRClient;
    FInfo: TASRServiceInfo;
    FTranscript: TASRTranscript;
    FOutText: string;
    procedure Log(const S: string);
    procedure AddRow(const AName: string; AOk: Boolean; const ADetail: string; AMs: Int64);
    procedure SkipRow(const AName: string);
    procedure Pump(Ms: Integer);
    procedure StartRun;
    procedure RunChecks;
    procedure RenderRows;
    procedure AppendOut(const S: string);
    function ResolveAudioPath: string;
    procedure SaveResult;
    procedure FinishRun;
  end;

var
  ASRDemoForm: TASRDemoForm;

implementation

{$R *.lfm}

const
  C_Demo_Name = '1704_ZASR_Whisper_LCL';
  C_Check_Count = 10;

function CheckNameByIndex(AIndex: Integer): string;
begin
  case AIndex of
    1: Result := 'service_ready';
    2: Result := 'client_connect';
    3: Result := 'info';
    4: Result := 'list_models';
    5: Result := 'list_languages';
    6: Result := 'transcribe_whisper';
    7: Result := 'error_unknown_model';
    8: Result := 'error_missing_audio';
    9: Result := 'model_ready';
    10: Result := 'service_stopped';
  else
    Result := 'check_' + IntToStr(AIndex);
  end;
end;

function IsAbsolutePath(const P: string): Boolean;
begin
  Result := (Length(P) >= 2) and (P[2] = ':') and (P[1] in ['A'..'Z', 'a'..'z']);
  if not Result then
    Result := Copy(P, 1, 2) = '\\';
end;

function JoinLangList(const Languages: TASRStringArray; const Sep: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(Languages) do
    begin
      if i > 0 then
        Result := Result + Sep;
      Result := Result + string(Languages[i].Text);
    end;
end;

procedure TASRDemoForm.FormCreate(Sender: TObject);
var
  idx: Integer;
  lang: string;
begin
  FAuto := HasCmd('auto');
  FKeepService := HasCmd('keep-service');
  FBusy := False;
  FStopHandled := False;

  edEndpoint.Text := CmdValue('endpoint', ASR_DEFAULT_ENDPOINT);
  edAudio.Text := CmdValue('audio', 'en.mp3');

  cbLanguage.Items.Clear;
  cbLanguage.Items.Add('auto');
  cbLanguage.Items.Add('zh');
  cbLanguage.Items.Add('en');
  cbLanguage.Items.Add('ja');
  cbLanguage.Items.Add('ko');
  cbLanguage.Items.Add('fr');
  cbLanguage.Items.Add('de');
  cbLanguage.Items.Add('es');
  lang := LowerCase(Trim(CmdValue('language', 'auto')));
  idx := cbLanguage.Items.IndexOf(lang);
  if idx < 0 then
    idx := 0;
  cbLanguage.ItemIndex := idx;
  chkItn.Checked := not HasCmd('no-itn');

  lblStatus.Caption := 'Ready: click [Run 10-check self-test]';
  TimerLog.Interval := 40;
  TimerLog.Enabled := True;
  TimerAuto.Interval := 500;
  TimerAuto.Enabled := FAuto;
  TimerClose.Enabled := False;
end;

procedure TASRDemoForm.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  TimerLog.Enabled := False;
  TimerAuto.Enabled := False;
  TimerClose.Enabled := False;
  if FClient <> nil then
    begin
      FClient.Disconnect;
      FreeAndNil(FClient);
    end;
  if FMgr <> nil then
    begin
      if FMgr.StartedByUs and (not FKeepService) and (not FStopHandled) then
        begin
          if FLog <> nil then
            Log('stopping service started by this demo...');
          FMgr.StopService(15000);
        end;
      FreeAndNil(FMgr);
    end;
  if FLog <> nil then
    begin
      Log('=== demo closed ===');
      FreeAndNil(FLog);
    end;
end;

function TASRDemoForm.ResolveAudioPath: string;
var
  p: string;
begin
  p := Trim(edAudio.Text);
  if p = '' then
    p := 'en.mp3';
  if not IsAbsolutePath(p) then
    p := DemoExeDir + p;
  Result := p;
end;

procedure TASRDemoForm.Log(const S: string);
begin
  if FLog <> nil then
    FLog.Note(S);
end;

procedure TASRDemoForm.AppendOut(const S: string);
begin
  FOutText := FOutText + S + #13#10;
end;

procedure TASRDemoForm.AddRow(const AName: string; AOk: Boolean; const ADetail: string; AMs: Int64);
var
  n: Integer;
begin
  n := Length(FRows);
  SetLength(FRows, n + 1);
  FRows[n].Name := AName;
  FRows[n].Ok := AOk;
  FRows[n].Detail := ADetail;
  FRows[n].Ms := AMs;
  Log(Format('[%s] %s  %d ms  %s', [IfThen(AOk, 'PASS', 'FAIL'), AName, AMs, ADetail]));
end;

procedure TASRDemoForm.SkipRow(const AName: string);
begin
  AddRow(AName, False, 'skipped: prerequisite failed', 0);
end;

procedure TASRDemoForm.Pump(Ms: Integer);
var
  t0: TTimeTick;
begin
  t0 := GetTimeTick;
  repeat
    Application.ProcessMessages;
    if (FClient <> nil) and FClient.Connected then
      FClient.Sync;
    Sleep(10);
  until GetTimeTickDiff(t0, GetTimeTick) >= Cardinal(Ms);
end;

procedure TASRDemoForm.TimerLogTimer(Sender: TObject);
begin
  if (FClient <> nil) and FClient.Connected then
    FClient.Sync;
  if FLog <> nil then
    FLog.DrainTo(memoLog);
end;

procedure TASRDemoForm.TimerAutoTimer(Sender: TObject);
begin
  TimerAuto.Enabled := False;
  StartRun;
end;

procedure TASRDemoForm.TimerCloseTimer(Sender: TObject);
begin
  TimerClose.Enabled := False;
  Close;
end;

procedure TASRDemoForm.btnRunClick(Sender: TObject);
begin
  StartRun;
end;

{ ------------------------------------------------------------------ run }

procedure TASRDemoForm.StartRun;
begin
  if FBusy then
    Exit;
  FBusy := True;
  FStopHandled := False;
  btnRun.Enabled := False;
  btnRun.Caption := 'Running self-test...';
  lblStatus.Caption := 'Running 10-check self-test...';
  SetLength(FRows, 0);
  FOutText := '';
  memoChecks.Clear;
  memoOut.Clear;
  memoLog.Clear;
  memoOut.Lines.Add('Self-test is running. The first run loads Whisper large-v3-turbo and can take a while.');
  Application.ProcessMessages;

  if FLog <> nil then
    FreeAndNil(FLog);
  FLog := TDemoRunLog.Create(DemoSideFile('_run.log'));
  Log('=== demo ' + C_Demo_Name + ' (zASR-Whisper x LingoFuse, LCL) ===');
  Log('exe: ' + ParamStr(0));
  Log('time: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));
  if FAuto then
    Log('mode: --auto (unattended)');

  try
    RunChecks;
  except
    on e: Exception do
      begin
        Log('EXCEPTION: ' + e.ClassName + ': ' + e.Message);
        AddRow('exception', False, e.ClassName + ': ' + e.Message, 0);
      end;
  end;

  try
    FLog.DrainTo(memoLog);
    Log('stage: render rows');
    RenderRows;
    Log('stage: save result');
    SaveResult;
    Log('stage: pump');
    Application.ProcessMessages;
    Pump(250);
    FLog.DrainTo(memoLog);
    memoLog.SelStart := memoLog.GetTextLen;
    memoLog.SelLength := 0;
    memoLog.ScrollBy(0, memoLog.Lines.Count);
    Application.ProcessMessages;
    Sleep(150);
    Application.ProcessMessages;
    Log('stage: finish');
    FinishRun;
  except
    on e: Exception do
      begin
        Log('EXCEPTION (post): ' + e.ClassName + ': ' + e.Message);
        FBusy := False;
        btnRun.Caption := 'Run 10-check self-test';
        btnRun.Enabled := True;
        if FAuto then
          TimerClose.Enabled := True;
      end;
  end;
end;

procedure TASRDemoForm.RunChecks;
var
  cfg: TASRServiceConfig;
  msg: TPascalString;
  t0: TTimeTick;
  ms: Int64;
  audioPath, detail, langHint, endpoint, status, code, transcriptText: string;
  ok, startedByUs: Boolean;
  ml: TASRModelList;
  langs: TASRLanguageList;
  rbad, rmiss: TASRTranscript;
  i, okCount: Integer;
begin
  FInfo.Ok := False;
  FTranscript.Ok := False;

  langHint := LowerCase(Trim(cbLanguage.Text));
  if langHint = '' then
    langHint := 'auto';
  endpoint := Trim(edEndpoint.Text);
  if endpoint = '' then
    endpoint := ASR_DEFAULT_ENDPOINT;
  audioPath := ResolveAudioPath;

  Log('endpoint: ' + endpoint);
  Log('audio: ' + audioPath);
  Log('language: ' + langHint + '  use_itn=' + BoolWord(chkItn.Checked));
  if not FileExists(audioPath) then
    Log('WARN: audio file not found: ' + audioPath);

  cfg := ASRDefaultServiceConfig(DemoExeDir, endpoint, DemoSideFile('_service.log'));
  cfg.StartupTimeoutMs := 300000;
  Log('service python: ' + cfg.PythonExe);
  Log('service script: ' + cfg.ScriptPath);
  Log('service config: ' + cfg.ConfigPath);
  Log('service search: ' + cfg.SearchNote);
  Log('service command: ' + cfg.CommandLine);

  if FClient <> nil then
    begin
      FClient.Disconnect;
      FreeAndNil(FClient);
    end;
  if FMgr <> nil then
    begin
      if FMgr.StartedByUs and (not FKeepService) then
        FMgr.StopService(15000);
      FreeAndNil(FMgr);
    end;
  FMgr := TASRServiceManager.Create(cfg);

  { --- 1. service_ready --- }
  t0 := GetTimeTick;
  ok := FMgr.EnsureRunning(msg);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  startedByUs := FMgr.StartedByUs;
  AddRow('service_ready', ok, string(msg.Text), ms);
  Log('service_ready: started_by_us=' + BoolWord(startedByUs) +
    ' process_running=' + BoolWord(FMgr.ProcessRunning));
  if not ok then
    begin
      AppendOut('Service is not ready: ' + string(msg.Text));
      for i := 2 to C_Check_Count do
        SkipRow(CheckNameByIndex(i));
      Exit;
    end;

  { --- 2. client_connect --- }
  FClient := TASRClient.Create(endpoint, ASR_SERVICE_APP_NAME);
  t0 := GetTimeTick;
  ok := FClient.Connect(200);
  if ok then
    ok := FClient.WaitForApi(ASR_API_INFO, 20000);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  AddRow('client_connect', ok, 'endpoint=' + endpoint, ms);
  if not ok then
    begin
      AppendOut('Client connect failed: ' + string(FClient.LastError.Text));
      for i := 3 to C_Check_Count do
        SkipRow(CheckNameByIndex(i));
      Exit;
    end;

  { --- 3. info --- }
  t0 := GetTimeTick;
  FInfo := FClient.Info(ASR_TIMEOUT_INFO_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  ok := FInfo.Ok and SameText(string(FInfo.App.Text), ASR_SERVICE_APP_NAME) and
    (FInfo.ModelsTotal >= 1);
  AddRow('info', ok, string(FInfo.Summary.Text), ms);
  AppendOut('Service info');
  AppendOut('  ' + string(FInfo.Summary.Text));
  AppendOut('  endpoint=' + string(FInfo.Endpoint.Text) + '  version=' +
    string(FInfo.Version.Text) + '  default=' + string(FInfo.DefaultModel.Text));

  { --- 4. list_models --- }
  t0 := GetTimeTick;
  ml := FClient.ListModels(ASR_TIMEOUT_INFO_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  if ml.Ok then
    detail := Format('count=%d default=%s whisper-large-v3-turbo=%s',
      [ml.Count, string(ml.DefaultModel.Text), string(ml.StatusOf('whisper-large-v3-turbo'))])
  else
    detail := string(ml.ErrorCode.Text) + ': ' + string(ml.ErrorMessage.Text);
  ok := ml.Ok and (ml.Count >= 1);
  AddRow('list_models', ok, detail, ms);
  AppendOut('Model catalogue (' + IntToStr(ml.Count) + ' model(s))');
  if ml.Ok then
    for i := 0 to ml.Count - 1 do
      AppendOut('  - ' + string(ml.Models[i].Summary.Text));

  { --- 5. list_languages --- }
  t0 := GetTimeTick;
  langs := FClient.ListLanguages('whisper-large-v3-turbo', ASR_TIMEOUT_INFO_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  if langs.Ok then
    detail := Format('count=%d default=%s',
      [langs.Count, string(langs.DefaultLanguage.Text)])
  else
    detail := string(langs.ErrorCode.Text) + ': ' + string(langs.ErrorMessage.Text);
  ok := langs.Ok and (langs.Count >= 100);
  AddRow('list_languages', ok, detail, ms);
  AppendOut('Languages: ' + detail);

  { --- 6. transcribe_whisper --- }
  t0 := GetTimeTick;
  FTranscript := FClient.Transcribe(TPascalString(audioPath), langHint, chkItn.Checked,
    'whisper-large-v3-turbo', ASR_TIMEOUT_TRANSCRIBE_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  ok := FTranscript.Ok and (Length(Trim(string(FTranscript.Text.Text))) > 0) and
    (FTranscript.DurationS > 0.5) and (FTranscript.ElapsedS > 0);
  AddRow('transcribe_whisper', ok, string(FTranscript.Summary.Text), ms);
  AppendOut('');
  AppendOut('Transcript (Whisper large-v3-turbo, requested language=' + langHint + ')');
  if FTranscript.Ok then
    begin
      transcriptText := string(FTranscript.Text.Text);
      AppendOut('  text      : ' + transcriptText);
      if Trim(string(FTranscript.RawText.Text)) <> '' then
        AppendOut('  raw_text  : ' + string(FTranscript.RawText.Text));
      AppendOut('  language  : ' + string(FTranscript.Language.Text) +
        ' (requested=' + string(FTranscript.RequestedLanguage.Text) + ')');
      AppendOut('  device    : ' + string(FTranscript.Device.Text) +
        '  format=' + string(FTranscript.AudioFormat.Text) +
        '  sample_rate=' + IntToStr(FTranscript.SampleRate));
      AppendOut('  timing    : audio=' + FormatFloat('0.00', FTranscript.DurationS) +
        's  elapsed=' + FormatFloat('0.00', FTranscript.ElapsedS) +
        's  rtf=' + FormatFloat('0.000', FTranscript.Rtf));
      AppendOut('  model     : ' + string(FTranscript.Model.Text) + '  device=' +
        string(FTranscript.Device.Text));
      DemoWriteFileText(DemoSideFile('_transcript.txt'), transcriptText + #13#10);
    end
  else
    AppendOut('  FAILED: ' + string(FTranscript.ErrorCode.Text) + ': ' +
      string(FTranscript.ErrorMessage.Text));

  { --- 7. error_unknown_model --- }
  t0 := GetTimeTick;
  rbad := FClient.Transcribe(TPascalString(audioPath), langHint, chkItn.Checked,
    'no_such_model', ASR_TIMEOUT_FAST_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  code := string(rbad.ErrorCode.Text);
  ok := (not rbad.Ok) and SameText(code, 'UNKNOWN_MODEL');
  detail := 'ok=' + BoolWord(rbad.Ok) + ' code=' + code + ' message=' +
    string(rbad.ErrorMessage.Text);
  AddRow('error_unknown_model', ok, detail, ms);
  AppendOut('Error path (unknown model): ' + detail);

  { --- 8. error_missing_audio --- }
  t0 := GetTimeTick;
  rmiss := FClient.Transcribe(TPascalString(DemoExeDir + 'definitely_missing_audio.wav'),
    langHint, chkItn.Checked, 'whisper-large-v3-turbo', ASR_TIMEOUT_FAST_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  code := string(rmiss.ErrorCode.Text);
  ok := (not rmiss.Ok) and SameText(code, 'AUDIO_NOT_FOUND');
  detail := 'ok=' + BoolWord(rmiss.Ok) + ' code=' + code + ' message=' +
    string(rmiss.ErrorMessage.Text);
  AddRow('error_missing_audio', ok, detail, ms);
  AppendOut('Error path (missing audio): ' + detail);

  { --- 9. model_ready --- }
  t0 := GetTimeTick;
  ml := FClient.ListModels(ASR_TIMEOUT_INFO_MS);
  ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
  status := string(ml.StatusOf('whisper-large-v3-turbo'));
  ok := ml.Ok and SameText(status, 'ready');
  okCount := 0;
  if ml.Ok then
    for i := 0 to ml.Count - 1 do
      if SameText(string(ml.Models[i].Status.Text), 'ready') then
        Inc(okCount);
  AddRow('model_ready', ok, 'whisper-large-v3-turbo=' + status + ' ready_total=' +
    IntToStr(okCount), ms);
  AppendOut('Model ready: whisper-large-v3-turbo=' + status + '  ready_total=' +
    IntToStr(okCount));

  { --- 10. service_stopped --- }
  t0 := GetTimeTick;
  if startedByUs and (not FKeepService) then
    begin
      ok := FMgr.StopService(15000);
      FStopHandled := True;
      ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
      AddRow('service_stopped', ok, string(FMgr.LastMessage.Text), ms);
      AppendOut('Service stopped: ' + BoolWord(ok) + '  message=' +
        string(FMgr.LastMessage.Text));
    end
  else
    begin
      ok := True;
      ms := Int64(GetTimeTickDiff(t0, GetTimeTick));
      AddRow('service_stopped', ok,
        'service was already running and is reused (kept running)', ms);
      AppendOut('Service was already running and is left running.');
    end;

  okCount := 0;
  for i := 0 to High(FRows) do
    if FRows[i].Ok then
      Inc(okCount);
  Log(Format('=== summary: %d/%d PASS ===', [okCount, C_Check_Count]));
end;

procedure TASRDemoForm.RenderRows;
var
  i, okCount: Integer;
  line: string;
begin
  memoChecks.Lines.BeginUpdate;
  try
    memoChecks.Lines.Clear;
    okCount := 0;
    for i := 0 to High(FRows) do
      begin
        if FRows[i].Ok then
          Inc(okCount);
        line := Format('[%s] %-22s %5d ms  %s',
          [IfThen(FRows[i].Ok, 'PASS', 'FAIL'), FRows[i].Name, FRows[i].Ms, FRows[i].Detail]);
        memoChecks.Lines.Add(line);
      end;
    memoChecks.Lines.Add('');
    memoChecks.Lines.Add(Format('Summary: %d/%d PASS   endpoint=%s   audio=%s',
      [okCount, C_Check_Count, Trim(edEndpoint.Text), ExtractFileName(ResolveAudioPath)]));
  finally
    memoChecks.Lines.EndUpdate;
  end;

  memoOut.Lines.BeginUpdate;
  try
    memoOut.Lines.Clear;
    if Trim(FOutText) <> '' then
      memoOut.Lines.Text := FOutText
    else
      memoOut.Lines.Add('(no output yet)');
  finally
    memoOut.Lines.EndUpdate;
  end;
end;

procedure TASRDemoForm.SaveResult;
var
  root, svc, tr, checks, item: TZ_JsonObject;
  arr: TZ_JsonArray;
  i, okCount: Integer;
  bytes: TBytes;
  okFile: Boolean;
begin
  okCount := 0;
  for i := 0 to High(FRows) do
    if FRows[i].Ok then
      Inc(okCount);
  root := TZ_JsonObject.Create;
  try
    root.S['demo'] := C_Demo_Name;
    root.S['time'] := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
    root.S['endpoint'] := Trim(edEndpoint.Text);
    root.S['language'] := LowerCase(Trim(cbLanguage.Text));
    root.S['audio'] := ExtractFileName(ResolveAudioPath);
    root.B['use_itn'] := chkItn.Checked;
    root.B['all_pass'] := (okCount = C_Check_Count);
    root.I['passed'] := okCount;
    root.I['total'] := C_Check_Count;

    svc := root.O['service'];
    svc.B['ok'] := FInfo.Ok;
    svc.S['service'] := FInfo.Service.Text;
    svc.S['version'] := FInfo.Version.Text;
    svc.S['app'] := FInfo.App.Text;
    svc.S['default_model'] := FInfo.DefaultModel.Text;
    svc.S['endpoint'] := FInfo.Endpoint.Text;
    svc.I['models_total'] := FInfo.ModelsTotal;
    svc.I['ready_count'] := FInfo.ReadyCount;
    svc.S['summary'] := FInfo.Summary.Text;

    tr := root.O['transcript'];
    tr.B['ok'] := FTranscript.Ok;
    tr.S['model'] := FTranscript.Model.Text;
    tr.S['language'] := FTranscript.Language.Text;
    tr.S['requested_language'] := FTranscript.RequestedLanguage.Text;
    tr.S['device'] := FTranscript.Device.Text;
    tr.S['text'] := FTranscript.Text.Text;
    tr.S['raw_text'] := FTranscript.RawText.Text;
    tr.S['emotion'] := FTranscript.Emotion.Text;
    tr.S['event_tag'] := FTranscript.EventTag.Text;
    tr.S['audio_format'] := FTranscript.AudioFormat.Text;
    tr.I['sample_rate'] := FTranscript.SampleRate;
    tr.F['duration_s'] := FTranscript.DurationS;
    tr.F['elapsed_s'] := FTranscript.ElapsedS;
    tr.F['rtf'] := FTranscript.Rtf;
    tr.F['wall_ms'] := FTranscript.WallMs;
    tr.S['error_code'] := FTranscript.ErrorCode.Text;
    tr.S['error_message'] := FTranscript.ErrorMessage.Text;

    checks := root.O['checks'];
    arr := checks.A['items'];
    for i := 0 to High(FRows) do
      begin
        item := arr.AddObject;
        item.B['ok'] := FRows[i].Ok;
        item.S['name'] := FRows[i].Name;
        item.I64['ms'] := FRows[i].Ms;
        item.S['detail'] := FRows[i].Detail;
      end;
    root.S['output'] := FOutText;

    Log('save: json fields built');
    bytes := ASRJsonBytes(root);
    Log('save: json bytes=' + IntToStr(Length(bytes)));
    okFile := DemoWriteFileBytes(DemoSideFile('_result.json'), bytes);
    if okFile then
      Log('result written: ' + DemoSideFile('_result.json'))
    else
      Log('WARN: cannot write ' + DemoSideFile('_result.json'));
  finally
    FreeAndNil(root);
  end;
end;

procedure TASRDemoForm.FinishRun;
var
  okCount, i: Integer;
  shotDetail: string;
  shotOk: Boolean;
begin
  okCount := 0;
  for i := 0 to High(FRows) do
    if FRows[i].Ok then
      Inc(okCount);
  if okCount = C_Check_Count then
    lblStatus.Caption := Format('Done: %d/%d PASS', [okCount, C_Check_Count])
  else
    lblStatus.Caption := Format('Done: %d/%d PASS (see check table)', [okCount, C_Check_Count]);
  Log(lblStatus.Caption);

  FBusy := False;
  btnRun.Caption := 'Run 10-check self-test';
  btnRun.Enabled := True;
  if FLog <> nil then
    FLog.DrainTo(memoLog);
  memoLog.SelStart := memoLog.GetTextLen;
  memoLog.SelLength := 0;
  memoLog.ScrollBy(0, memoLog.Lines.Count);
  Application.ProcessMessages;
  Sleep(150);

  shotOk := DemoCaptureForm(Self, DemoSideFile('_screen.png'), shotDetail);
  Log('screenshot: ' + BoolWord(shotOk) + ' ' + shotDetail);
  if FLog <> nil then
    FLog.DrainTo(memoLog);

  if FAuto then
    begin
      TimerClose.Interval := 900;
      TimerClose.Enabled := True;
    end;
end;

end.
