program zasr_demo_cli;
{ ============================================================================
  _1700_ZASR_Whisper_CLI - console self-test for the zASR-Whisper
  single-model speech-to-text service (App "ASR", endpoint ipc:asr).

  Usage:
    _1700_ZASR_Whisper_CLI.exe --auto
    _1700_ZASR_Whisper_CLI.exe --transcribe --audio=samples/en.mp3 --language=en
    options: --model=whisper-large-v3-turbo --language=auto --no-itn --keep-service
             --endpoint=ipc:asr

  --auto runs 10 checks and writes Binary\_1700_ZASR_Whisper_CLI_result.json
  and Binary\_1700_ZASR_Whisper_CLI_run.log. Exit code 0 when all pass.
  ============================================================================ }
{$mode delphi}{$H+}

uses
  SysUtils, Classes,
  {$IFDEF MSWINDOWS}Windows,{$ENDIF}
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  ASR.Types, ASR.Json, ASR.Protocol, ASR.Client, ASR.Service.Manager;

type
  TCheck = record
    Name: TPascalString;
    Detail: TPascalString;
    Ok: Boolean;
  end;

var
  Checks: array of TCheck;
  TranscriptJson: array of TPascalString;
  PassedCount, TotalCount: Integer;
  RunLog: TPascalString;
  ExeDir: string;

procedure SaveUtf8(const Path: string; const Content: TPascalString);
var
  b: TBytes;
  fs: TFileStream;
begin
  b := Content.Bytes;
  fs := TFileStream.Create(Path, fmCreate);
  try
    if Length(b) > 0 then
      fs.WriteBuffer(b[0], Length(b));
  finally
    fs.Free;
  end;
end;

function U8(const S: TPascalString): RawByteString;
var
  b: TBytes;
begin
  b := S.Bytes;
  Result := '';
  if Length(b) > 0 then
    begin
      SetLength(Result, Length(b));
      Move(b[0], Result[1], Length(b));
    end;
end;

procedure Say(const S: TPascalString);
begin
  WriteLn(U8(S));
end;

procedure LogLine(const S: TPascalString);
begin
  RunLog := RunLog + S + #13#10;
  Say(S);
end;

function JStr(const S: TPascalString): TPascalString;
var
  b: TBytes;
  r: RawByteString;
  i: Integer;
  ch: Byte;
  outBytes: TBytes;
begin
  b := S.Bytes;
  r := '"';
  for i := 0 to High(b) do
    begin
      ch := b[i];
      if ch = 0 then
        Continue;
      if ch = 34 then
        r := r + '\"'
      else if ch = 92 then
        r := r + '\\'
      else if ch = 10 then
        r := r + '\n'
      else if ch = 13 then
        r := r + '\r'
      else if ch = 9 then
        r := r + '\t'
      else if ch < 32 then
        r := r + '\u00' + LowerCase(IntToHex(ch, 2))
      else
        r := r + AnsiChar(ch);
    end;
  r := r + '"';
  Result := '';
  SetLength(outBytes, Length(r));
  if Length(r) > 0 then
    Move(r[1], outBytes[0], Length(r));
  Result.Bytes := outBytes;
end;

procedure AddCheck(const Name: string; Ok: Boolean; const Detail: TPascalString);
var
  n: Integer;
begin
  n := Length(Checks);
  SetLength(Checks, n + 1);
  Checks[n].Name := Name;
  Checks[n].Ok := Ok;
  Checks[n].Detail := Detail;
  Inc(TotalCount);
  if Ok then
    Inc(PassedCount);
  if Ok then
    LogLine('[PASS] ' + TPascalString(Name) + ' - ' + Detail)
  else
    LogLine('[FAIL] ' + TPascalString(Name) + ' - ' + Detail);
end;

function TranscribeDetail(const r: TASRTranscript): TPascalString;
begin
  Result := '[' + r.Model + ' lang=' + r.Language + ' device=' + r.Device + '] "' + r.Text + '"' +
    '  audio=' + FormatFloat('0.00', r.DurationS) + 's' +
    '  elapsed=' + FormatFloat('0.00', r.ElapsedS) + 's rtf=' + FormatFloat('0.000', r.Rtf);
  if r.Emotion <> '' then
    Result := Result + '  emotion=' + r.Emotion;
  if r.EventTag <> '' then
    Result := Result + '  event=' + r.EventTag;
end;

function TranscriptSNip(const r: TASRTranscript): TPascalString;
begin
  Result := '{"ok":' + BoolToStr(r.Ok, 'true', 'false') +
    ',"model":' + JStr(r.Model) +
    ',"text":' + JStr(r.Text) +
    ',"language":' + JStr(r.Language) +
    ',"requested_language":' + JStr(r.RequestedLanguage) +
    ',"emotion":' + JStr(r.Emotion) +
    ',"event":' + JStr(r.EventTag) +
    ',"device":' + JStr(r.Device) +
    ',"audio_path":' + JStr(r.AudioPath) +
    ',"audio_format":' + JStr(r.AudioFormat) +
    ',"sample_rate":' + IntToStr(r.SampleRate) +
    ',"duration_s":' + FormatFloat('0.000', r.DurationS) +
    ',"elapsed_s":' + FormatFloat('0.000', r.ElapsedS) +
    ',"rtf":' + FormatFloat('0.000', r.Rtf) +
    ',"wall_ms":' + FormatFloat('0.0', r.WallMs) +
    ',"error_code":' + JStr(r.ErrorCode) +
    ',"error_message":' + JStr(r.ErrorMessage) + '}';
end;

function HasArg(const Prefix: string; out Value: string): Boolean;
var
  i: Integer;
  a: string;
begin
  Result := False;
  Value := '';
  for i := 1 to ParamCount do
    begin
      a := ParamStr(i);
      if Copy(a, 1, Length(Prefix)) = Prefix then
        begin
          Value := Copy(a, Length(Prefix) + 1, MaxInt);
          Exit(True);
        end;
    end;
end;

function HasFlag(const Flag: string): Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 1 to ParamCount do
    if SameText(ParamStr(i), Flag) then
      Exit(True);
end;

procedure AppendTranscriptJson(const Item: TPascalString);
var
  n: Integer;
begin
  n := Length(TranscriptJson);
  SetLength(TranscriptJson, n + 1);
  TranscriptJson[n] := Item;
end;

function DefaultSamplePath: string;
var
  cand: string;
begin
  cand := ExpandFileName(ExeDir + '\..\..\..\samples\en.mp3');
  if FileExists(cand) then
    Exit(cand);
  cand := ExpandFileName(ExeDir + '\..\..\samples\en.mp3');
  if FileExists(cand) then
    Exit(cand);
  Result := ExpandFileName(ExeDir + '\..\..\..\samples\en.mp3');
end;

function RunAuto(const Endpoint, AudioPath, LangHint: string; KeepService: Boolean): Boolean;
var
  cfg: TASRServiceConfig;
  mgr: TASRServiceManager;
  client: TASRClient;
  msg: TPascalString;
  info: TASRServiceInfo;
  models: TASRModelList;
  langs: TASRLanguageList;
  r, rbad, rmiss: TASRTranscript;
  startedByUs: Boolean;
  readyCount, i: Integer;
  audio: string;
begin
  Result := False;
  cfg := ASRDefaultServiceConfig(ExeDir, Endpoint, ExeDir + '\asr_service_stdout.log');
  LogLine('demo exe dir: ' + TPascalString(ExeDir));
  LogLine('service config: python=' + TPascalString(cfg.PythonExe) + ' script=' + TPascalString(cfg.ScriptPath));
  LogLine('service search: ' + cfg.SearchNote);
  audio := AudioPath;
  if audio = '' then
    audio := DefaultSamplePath;
  LogLine('audio input: ' + TPascalString(audio));

  mgr := TASRServiceManager.Create(cfg);
  client := TASRClient.Create(Endpoint, ASR_SERVICE_APP_NAME);
  try
    if mgr.EnsureRunning(msg) then
      begin
        startedByUs := mgr.StartedByUs;
        AddCheck('service_ready', True, msg);
      end
    else
      begin
        startedByUs := False;
        AddCheck('service_ready', False, msg);
        Exit;
      end;

    AddCheck('client_connect', client.Connect and client.WaitForApi(ASR_API_INFO, 15000),
      'endpoint=' + TPascalString(Endpoint));

    info := client.Info;
    AddCheck('info', info.Ok and (info.ModelsTotal >= 1) and (info.App = ASR_SERVICE_APP_NAME),
      info.Summary);

    models := client.ListModels;
    AddCheck('list_models', models.Ok and (models.Count >= 1),
      'count=' + TPascalString(IntToStr(models.Count)) + ' default=' + models.DefaultModel +
      ' whisper-large-v3-turbo=' + models.StatusOf('whisper-large-v3-turbo'));

    langs := client.ListLanguages('whisper-large-v3-turbo');
    AddCheck('list_languages', langs.Ok and (langs.Count >= 7),
      'count=' + TPascalString(IntToStr(langs.Count)) + ' default=' + langs.DefaultLanguage);

    r := client.Transcribe(TPascalString(audio), LangHint, True, 'whisper-large-v3-turbo');
    AppendTranscriptJson(TranscriptSNip(r));
    AddCheck('transcribe_whisper',
      r.Ok and (Length(string(r.Text)) > 0) and (r.DurationS > 0.5) and (r.ElapsedS > 0),
      TranscribeDetail(r));

    rbad := client.Transcribe(TPascalString(audio), 'auto', True, 'no_such_model');
    AddCheck('error_unknown_model', (not rbad.Ok) and (rbad.ErrorCode = 'UNKNOWN_MODEL'),
      'code=' + rbad.ErrorCode + ' msg=' + rbad.ErrorMessage);

    rmiss := client.Transcribe(TPascalString(ExeDir + '\definitely_missing_audio.wav'), 'auto', True, 'whisper-large-v3-turbo');
    AddCheck('error_missing_audio', (not rmiss.Ok) and (rmiss.ErrorCode = 'AUDIO_NOT_FOUND'),
      'code=' + rmiss.ErrorCode + ' msg=' + rmiss.ErrorMessage);

    models := client.ListModels;
    readyCount := 0;
    for i := 0 to models.Count - 1 do
      if models.Models[i].Status = 'ready' then
        Inc(readyCount);
    AddCheck('model_ready', models.StatusOf('whisper-large-v3-turbo') = 'ready',
      'whisper-large-v3-turbo=' + models.StatusOf('whisper-large-v3-turbo') +
      ' ready_total=' + TPascalString(IntToStr(readyCount)));

    if startedByUs and (not KeepService) then
      AddCheck('service_stopped', mgr.StopService(15000), mgr.LastMessage)
    else
      LogLine('service left running (attached or --keep-service)');

    Result := (PassedCount = TotalCount);
  finally
    client.Disconnect;
    client.Free;
    mgr.Free;
  end;
end;

function RunSingle(const Endpoint, Model, AudioPath, LangHint: string; UseItn: Boolean): Boolean;
var
  client: TASRClient;
  r: TASRTranscript;
begin
  client := TASRClient.Create(Endpoint, ASR_SERVICE_APP_NAME);
  try
    if not client.WaitForApi(ASR_API_INFO, 3000) then
      begin
        LogLine('service not reachable at ' + TPascalString(Endpoint));
        Exit(False);
      end;
    r := client.Transcribe(TPascalString(AudioPath), LangHint, UseItn, Model);
    AppendTranscriptJson(TranscriptSNip(r));
    LogLine(TranscribeDetail(r));
    Result := r.Ok and (Length(string(r.Text)) > 0);
  finally
    client.Disconnect;
    client.Free;
  end;
end;

var
  Endpoint, Model, AudioPath, LangHint, v: string;
  AutoMode, SingleMode, KeepService, UseItn: Boolean;
  ok: Boolean;
  resultJson: TPascalString;
  i: Integer;
  stamp: string;
begin
{$IFDEF MSWINDOWS}
  SetConsoleOutputCP(65001);
{$ENDIF}
  ExeDir := ExtractFileDir(ParamStr(0));
  if not HasArg('--endpoint=', Endpoint) or (Endpoint = '') then
    Endpoint := ASR_DEFAULT_ENDPOINT;
  if not HasArg('--model=', Model) or (Model = '') then
    Model := 'whisper-large-v3-turbo';
  if not HasArg('--audio=', AudioPath) then
    AudioPath := '';
  if not HasArg('--language=', LangHint) or (LangHint = '') then
    LangHint := 'auto';
  KeepService := HasFlag('--keep-service');
  UseItn := not HasFlag('--no-itn');
  SingleMode := HasFlag('--transcribe');
  AutoMode := HasFlag('--auto') or (not SingleMode);

  if SingleMode then
    ok := RunSingle(Endpoint, Model, AudioPath, LangHint, UseItn)
  else
    ok := RunAuto(Endpoint, AudioPath, LangHint, KeepService);

  stamp := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
  resultJson := '{"demo":' + JStr('_1700_ZASR_Whisper_CLI') +
    ',"time":' + JStr(TPascalString(stamp)) +
    ',"endpoint":' + JStr(TPascalString(Endpoint)) +
    ',"passed":' + TPascalString(IntToStr(PassedCount)) +
    ',"total":' + TPascalString(IntToStr(TotalCount)) +
    ',"ok":' + TPascalString(BoolToStr(ok, 'true', 'false')) +
    ',"checks":[';
  for i := 0 to High(Checks) do
    begin
      if i > 0 then
        resultJson := resultJson + ',';
      resultJson := resultJson + '{"name":' + JStr(Checks[i].Name) +
        ',"ok":' + TPascalString(BoolToStr(Checks[i].Ok, 'true', 'false')) +
        ',"detail":' + JStr(Checks[i].Detail) + '}';
    end;
  resultJson := resultJson + '],"transcriptions":[';
  for i := 0 to High(TranscriptJson) do
    begin
      if i > 0 then
        resultJson := resultJson + ',';
      resultJson := resultJson + TranscriptJson[i];
    end;
  resultJson := resultJson + ']}' + #13#10;

  try
    SaveUtf8(ExeDir + '\_1700_ZASR_Whisper_CLI_result.json', resultJson);
    SaveUtf8(ExeDir + '\_1700_ZASR_Whisper_CLI_run.log', RunLog);
  except
    on E: Exception do
      Say('cannot write result files: ' + TPascalString(E.Message));
  end;

  Say('');
  if SingleMode then
    Say('RESULT: ' + BoolToStr(ok, 'PASS', 'FAIL'))
  else
    Say(TPascalString(Format('RESULT: %d/%d PASS', [PassedCount, TotalCount])));
  if ok then
    ExitCode := 0
  else
    ExitCode := 1;
end.