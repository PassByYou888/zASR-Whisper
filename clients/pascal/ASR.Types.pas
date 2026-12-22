unit ASR.Types;
{ ============================================================================
  ASR.Types - value types shared by every unit of the zASR-Whisper Pascal
  client interface (App "ASR", endpoint ipc:asr, protocol v1).

  Records are plain values; nothing here knows about LingoFuse, JSON or a GUI,
  so this unit compiles unchanged under Delphi and FPC/Lazarus.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings;

const
  ASR_DEFAULT_ENDPOINT = 'ipc:asr';
  ASR_SERVICE_APP_NAME = 'ASR';
  ASR_PROTOCOL_VERSION = 1;
  ASR_SERVICE_VERSION = '1.0.0';

  { API names registered by the Python service. }
  ASR_API_INFO = 'asr.info';
  ASR_API_HEALTH = 'asr.health';
  ASR_API_LIST_MODELS = 'asr.list_models';
  ASR_API_LIST_LANGUAGES = 'asr.list_languages';
  ASR_API_TRANSCRIBE = 'asr.transcribe';
  ASR_API_PING = 'asr.ping';
  ASR_API_BYE = 'asr.bye';
  ASR_API_SHUTDOWN = 'asr.shutdown';

  { Suggested client-side timeouts in milliseconds. }
  ASR_TIMEOUT_FAST_MS = 15000;
  ASR_TIMEOUT_INFO_MS = 15000;
  ASR_TIMEOUT_TRANSCRIBE_MS = 300000;
  ASR_TIMEOUT_STARTUP_MS = 90000;

type
  TASRStringArray = array of TPascalString;

  { One entry of asr.list_models. }
  TASRModelInfo = record
    Id: TPascalString;
    Title: TPascalString;
    Upstream: TPascalString;
    Runtime: TPascalString;
    License: TPascalString;
    Device: TPascalString;
    Status: TPascalString; { ready / stopped / disabled / python_missing / model_incomplete }
    Notes: TPascalString;
    Languages: TASRStringArray;
    Enabled: Boolean;
    PythonOk: Boolean;
    ModelOk: Boolean;
    Running: Boolean;
    function Summary: TPascalString;
  end;

  TASRModelList = record
    Ok: Boolean;
    DefaultModel: TPascalString;
    Models: array of TASRModelInfo;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Count: Integer;
    function IndexOf(const ModelId: string): Integer;
    function StatusOf(const ModelId: string): TPascalString;
  end;

  { asr.info / asr.health summary. }
  TASRServiceInfo = record
    Ok: Boolean;
    Service: TPascalString;
    Version: TPascalString;
    Protocol: Integer;
    App: TPascalString;
    DefaultModel: TPascalString;
    OutDir: TPascalString;
    Endpoint: TPascalString;
    ModelsTotal: Integer;
    TranscribeCount: Integer;
    FailCount: Integer;
    UptimeS: Double;
    ModelIds: TASRStringArray;
    ModelStatuses: TASRStringArray;
    ModelTitles: TASRStringArray;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function ReadyCount: Integer;
    function Summary: TPascalString;
  end;

  TASRLanguageList = record
    Ok: Boolean;
    Model: TPascalString;
    DefaultLanguage: TPascalString;
    Count: Integer;
    Languages: TASRStringArray;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
  end;

  { One asr.transcribe call. Ok=False carries ErrorCode/ErrorMessage. }
  TASRTranscript = record
    Ok: Boolean;
    AudioPath: TPascalString;
    Model: TPascalString;
    ModelId: TPascalString;
    Text: TPascalString;
    RawText: TPascalString;
    Language: TPascalString;
    RequestedLanguage: TPascalString;
    Emotion: TPascalString;
    EventTag: TPascalString;
    Device: TPascalString;
    AudioFormat: TPascalString;
    SampleRate: Integer;
    AudioBytes: Int64;
    DurationS: Double;
    ElapsedS: Double;
    Rtf: Double;
    WallMs: Double;
    ErrorCode: TPascalString;
    ErrorMessage: TPascalString;
    RawJSON: TPascalString;
    function Summary: TPascalString;
  end;

implementation

function TASRModelInfo.Summary: TPascalString;
begin
  Result := Id + '  [' + Status + ']';
  if Title <> '' then
    Result := Result + '  ' + Title;
  if Device <> '' then
    Result := Result + '  device=' + Device;
end;

function TASRModelList.Count: Integer;
begin
  Result := Length(Models);
end;

function TASRModelList.IndexOf(const ModelId: string): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(Models) do
    if SameText(string(Models[i].Id), ModelId) then
      Exit(i);
end;

function TASRModelList.StatusOf(const ModelId: string): TPascalString;
var
  i: Integer;
begin
  i := IndexOf(ModelId);
  if i >= 0 then
    Result := Models[i].Status
  else
    Result := 'unknown';
end;

function TASRServiceInfo.ReadyCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to High(ModelStatuses) do
    if ModelStatuses[i] = 'ready' then
      Inc(Result);
end;

function TASRServiceInfo.Summary: TPascalString;
var
  i: Integer;
begin
  if not Ok then
    begin
      Result := 'INFO FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  Result := 'zASR-Whisper ' + Version + '  app=' + App + '  default=' + DefaultModel +
    '  models=' + IntToStr(ModelsTotal) + '  ready=' + IntToStr(ReadyCount) +
    '  transcribe=' + IntToStr(TranscribeCount) + '  fail=' + IntToStr(FailCount);
  if Length(ModelIds) > 0 then
    begin
      Result := Result + '  [';
      for i := 0 to High(ModelIds) do
        begin
          if i > 0 then
            Result := Result + ', ';
          Result := Result + ModelIds[i] + ':' + ModelStatuses[i];
        end;
      Result := Result + ']';
    end;
end;

function TASRTranscript.Summary: TPascalString;
begin
  if not Ok then
    begin
      Result := 'FAILED: ' + ErrorCode + ': ' + ErrorMessage;
      Exit;
    end;
  Result := '[' + Model + ' lang=' + Language + ' device=' + Device + '] "' + Text + '"' +
    '  audio=' + FormatFloat('0.00', DurationS) + 's' +
    '  elapsed=' + FormatFloat('0.00', ElapsedS) + 's rtf=' + FormatFloat('0.000', Rtf) +
    '  emotion=' + Emotion + ' event=' + EventTag;
end;

end.