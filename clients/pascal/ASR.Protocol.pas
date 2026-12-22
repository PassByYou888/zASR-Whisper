unit ASR.Protocol;
{ ============================================================================
  ASR.Protocol - request builders and response parsers for the zASR-Whisper
  v1 JSON envelope (asr_lf_service.py, App "ASR", protocol v1).

  Envelope (JSON objects, shown here without braces):
      success  ok=true, v=1, api, data, meta
      failure  ok=false, v=1, api, error.code, error.message, meta
  Parsers never raise: a malformed payload fills Ok=False with an error text.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  ASR.Types, ASR.Json;

function ASRWrapRequest(const Params: TZ_JsonObject; Seq: Integer = 0): TZ_JsonObject;
function ASRBuildTranscribeRequest(const AudioPath: TPascalString; const Language: string = 'auto';
  UseItn: Boolean = True; const Model: string = 'whisper-large-v3-turbo'; Seq: Integer = 0): TZ_JsonObject;
function ASRBuildListLanguagesRequest(const Model: string; Seq: Integer = 0): TZ_JsonObject;

function ASREnvelopeOk(root: TZ_JsonObject): Boolean;
procedure ASRReadError(root: TZ_JsonObject; out Code, Msg: TPascalString);
procedure ASRErrorFromRaw(const Raw: TPascalString; out Code, Msg: TPascalString);

function ASRParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TASRServiceInfo;
function ASRParseModelList(root: TZ_JsonObject; const Raw: TPascalString): TASRModelList;
function ASRParseLanguageList(root: TZ_JsonObject; const Raw: TPascalString): TASRLanguageList;
function ASRParseTranscript(root: TZ_JsonObject; WallMs: Double; const Raw: TPascalString): TASRTranscript;

implementation

function ASRWrapRequest(const Params: TZ_JsonObject; Seq: Integer): TZ_JsonObject;
var
  inner: TZ_JsonString;
  dataObj: TZ_JsonObject;
begin
  Result := TZ_JsonObject.Create;
  Result.I['v'] := ASR_PROTOCOL_VERSION;
  Result.I['seq'] := Seq;
  if Params = nil then
    Exit;
  inner := Params.ToJSONString(False);
  dataObj := Result.O['data'];
  dataObj.ParseText(inner, True);
end;

function ASRBuildTranscribeRequest(const AudioPath: TPascalString; const Language: string;
  UseItn: Boolean; const Model: string; Seq: Integer): TZ_JsonObject;
var
  params: TZ_JsonObject;
begin
  params := TZ_JsonObject.Create;
  try
    ASRSetS(params, 'audio_path', AudioPath);
    ASRSetS(params, 'language', Language);
    ASRSetB(params, 'use_itn', UseItn);
    if Model <> '' then
      ASRSetS(params, 'model', Model);
    Result := ASRWrapRequest(params, Seq);
  finally
    DisposeObject(params);
  end;
end;

function ASRBuildListLanguagesRequest(const Model: string; Seq: Integer): TZ_JsonObject;
var
  params: TZ_JsonObject;
begin
  params := TZ_JsonObject.Create;
  try
    if Model <> '' then
      ASRSetS(params, 'model', Model);
    Result := ASRWrapRequest(params, Seq);
  finally
    DisposeObject(params);
  end;
end;

function ASREnvelopeOk(root: TZ_JsonObject): Boolean;
begin
  Result := (root <> nil) and ASRGetB(root, 'ok', False);
end;

procedure ASRReadError(root: TZ_JsonObject; out Code, Msg: TPascalString);
var
  err: TZ_JsonObject;
begin
  Code := '';
  Msg := '';
  if root = nil then
    Exit;
  err := ASRObj(root, 'error');
  if err <> nil then
    begin
      Code := ASRGetS(err, 'code');
      Msg := ASRGetS(err, 'message');
    end
  else
    Msg := ASRGetS(root, 'message');
end;

procedure ASRErrorFromRaw(const Raw: TPascalString; out Code, Msg: TPascalString);
begin
  Code := '';
  Msg := '';
  if Raw = '' then
    begin
      Code := 'NO_RESPONSE';
      Msg := 'service returned an empty response';
      Exit;
    end;
  Msg := Raw;
end;

function ASRParseInfo(root: TZ_JsonObject; const Raw: TPascalString): TASRServiceInfo;
var
  data, modObj, child: TZ_JsonObject;
  arr: TZ_JsonArray;
  i, n: Integer;
  id: TPascalString;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := ASREnvelopeOk(root);
  if not Result.Ok then
    begin
      ASRReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := ASRObj(root, 'data');
  if data = nil then
    Exit;
  Result.Service := ASRGetS(data, 'service');
  Result.Version := ASRGetS(data, 'version');
  Result.Protocol := ASRGetI(data, 'protocol', 0);
  Result.App := ASRGetS(data, 'app');
  Result.DefaultModel := ASRGetS(data, 'default_model');
  Result.OutDir := ASRGetS(data, 'out_dir');
  Result.Endpoint := ASRGetS(data, 'endpoint');
  Result.ModelsTotal := ASRGetI(data, 'models_total', 0);
  Result.TranscribeCount := ASRGetI(data, 'transcribe_count', 0);
  Result.FailCount := ASRGetI(data, 'fail_count', 0);
  Result.UptimeS := ASRGetF(data, 'uptime_s', 0);

  modObj := ASRObj(data, 'models');
  if modObj <> nil then
    begin
      n := modObj.Count;
      SetLength(Result.ModelIds, n);
      SetLength(Result.ModelStatuses, n);
      SetLength(Result.ModelTitles, n);
      for i := 0 to n - 1 do
        begin
          id := TPascalString(modObj.Names[i]);
          Result.ModelIds[i] := id;
          child := nil;
          try
            child := modObj.O[string(modObj.Names[i])];
          except
            child := nil;
          end;
          if child <> nil then
            begin
              Result.ModelStatuses[i] := ASRGetS(child, 'status');
              Result.ModelTitles[i] := ASRGetS(child, 'title');
            end;
        end;
    end
  else
    begin
      arr := ASRArr(data, 'models_ready');
      if arr <> nil then
        begin
          SetLength(Result.ModelIds, arr.Count);
          SetLength(Result.ModelStatuses, arr.Count);
          SetLength(Result.ModelTitles, arr.Count);
          for i := 0 to arr.Count - 1 do
            begin
              Result.ModelIds[i] := TPascalString(arr.S[i]);
              Result.ModelStatuses[i] := 'ready';
              Result.ModelTitles[i] := '';
            end;
        end;
    end;
end;

function ASRParseModelList(root: TZ_JsonObject; const Raw: TPascalString): TASRModelList;
var
  data: TZ_JsonObject;
  arr: TZ_JsonArray;
  i: Integer;
  item: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := ASREnvelopeOk(root);
  if not Result.Ok then
    begin
      ASRReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := ASRObj(root, 'data');
  if data = nil then
    Exit;
  Result.DefaultModel := ASRGetS(data, 'default');
  arr := ASRArr(data, 'models');
  if arr = nil then
    Exit;
  SetLength(Result.Models, arr.Count);
  for i := 0 to arr.Count - 1 do
    begin
      item := nil;
      try
        item := arr.O[i];
      except
        item := nil;
      end;
      if item = nil then
        Continue;
      Result.Models[i].Id := ASRGetS(item, 'id');
      Result.Models[i].Title := ASRGetS(item, 'title');
      Result.Models[i].Upstream := ASRGetS(item, 'upstream');
      Result.Models[i].Runtime := ASRGetS(item, 'runtime');
      Result.Models[i].License := ASRGetS(item, 'license');
      Result.Models[i].Device := ASRGetS(item, 'device');
      Result.Models[i].Status := ASRGetS(item, 'status');
      Result.Models[i].Notes := ASRGetS(item, 'notes');
      Result.Models[i].Enabled := ASRGetB(item, 'enabled', False);
      Result.Models[i].PythonOk := ASRGetB(item, 'python_ok', False);
      Result.Models[i].ModelOk := ASRGetB(item, 'model_ok', False);
      Result.Models[i].Running := ASRGetB(item, 'running', False);
      Result.Models[i].Languages := ASRGetStrArray(item, 'languages');
    end;
end;

function ASRParseLanguageList(root: TZ_JsonObject; const Raw: TPascalString): TASRLanguageList;
var
  data: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := ASREnvelopeOk(root);
  if not Result.Ok then
    begin
      ASRReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := ASRObj(root, 'data');
  if data = nil then
    Exit;
  Result.Model := ASRGetS(data, 'model');
  Result.DefaultLanguage := ASRGetS(data, 'default');
  Result.Languages := ASRGetStrArray(data, 'languages');
  Result.Count := Length(Result.Languages);
end;

function ASRParseTranscript(root: TZ_JsonObject; WallMs: Double; const Raw: TPascalString): TASRTranscript;
var
  data: TZ_JsonObject;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.RawJSON := Raw;
  Result.WallMs := WallMs;
  if root = nil then
    begin
      Result.ErrorCode := 'BAD_RESPONSE';
      Result.ErrorMessage := 'response is not valid JSON';
      Exit;
    end;
  Result.Ok := ASREnvelopeOk(root);
  if not Result.Ok then
    begin
      ASRReadError(root, Result.ErrorCode, Result.ErrorMessage);
      Exit;
    end;
  data := ASRObj(root, 'data');
  if data = nil then
    Exit;
  Result.AudioPath := ASRGetS(data, 'audio_path');
  Result.Model := ASRGetS(data, 'model');
  Result.ModelId := ASRGetS(data, 'model_id');
  Result.Text := ASRGetS(data, 'text');
  Result.RawText := ASRGetS(data, 'raw_text');
  Result.Language := ASRGetS(data, 'language');
  Result.RequestedLanguage := ASRGetS(data, 'requested_language');
  Result.Emotion := ASRGetS(data, 'emotion');
  Result.EventTag := ASRGetS(data, 'event');
  Result.Device := ASRGetS(data, 'device');
  Result.AudioFormat := ASRGetS(data, 'audio_format');
  Result.SampleRate := ASRGetI(data, 'sample_rate', 0);
  Result.AudioBytes := ASRGetI64(data, 'audio_bytes', 0);
  Result.DurationS := ASRGetF(data, 'duration_s', 0);
  Result.ElapsedS := ASRGetF(data, 'elapsed_s', 0);
  Result.Rtf := ASRGetF(data, 'rtf', 0);
  if ASRGetF(data, 'wall_ms', 0) > 0 then
    Result.WallMs := ASRGetF(data, 'wall_ms', WallMs);
end;

end.