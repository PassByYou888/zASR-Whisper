unit ASR.Client;
{ ============================================================================
  ASR.Client - the Pascal side of the zASR-Whisper speech-to-text service.

      Client := TASRClient.Create(ASR_DEFAULT_ENDPOINT, ASR_SERVICE_APP_NAME);
      try
        if Client.Connect then
          R := Client.Transcribe('samples/en.mp3', 'auto', True, 'whisper-large-v3-turbo');
      finally
        Client.Free;
      end;

  Transport: LF.TDataHandle + WriteStringBytes(JSON) + CallApp +
  ReadStringBytes, the same process-wide ref-counted LingoFuse mesh pattern
  used by the zTTS Pascal clients.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes, SyncObjs,
  {$IFDEF MSWINDOWS}
  {$IFDEF FPC}Windows{$ELSE}Winapi.Windows{$ENDIF},
  {$ENDIF}
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  lingofuse_import, lingofuse_helper,
  ASR.Types, ASR.Json, ASR.Protocol;

type
  TASRClient = class(TCore_Object)
  private
    FEndpoint: string;
    FServiceApp: string;
    FLock: TCritical;
    FConnected: Boolean;
    FPreparedAttempt: Boolean;
    FQuiet: Boolean;
    FWarm: Boolean;
    FSeq: Integer;
    FLastError: TPascalString;
    FLastRaw: TPascalString;
    FCallCount: Integer;
    FTimeoutCount: Integer;
    function NextSeq: Integer;
    function CallBytes(const Api: string; const ReqBytes: TBytes; TimeoutMs: uint64): TPascalString;
  public
    constructor Create(const Endpoint: string = ASR_DEFAULT_ENDPOINT;
      const ServiceApp: string = ASR_SERVICE_APP_NAME);
    destructor Destroy; override;

    function Connect(SettleMs: Integer = 0): Boolean;
    procedure Sync;
    procedure Disconnect;
    function WaitForApi(const ApiName: string; TimeoutMs: Integer = 15000): Boolean;
    function ServicePresent(TimeoutMs: Integer = 800): Boolean;
    function Ping(TimeoutMs: uint64 = ASR_TIMEOUT_INFO_MS): Boolean;

    function CallRaw(const Api: string; Request: TZ_JsonObject;
      TimeoutMs: uint64 = ASR_TIMEOUT_TRANSCRIBE_MS): TPascalString;
    function CallRawText(const Api: string; const RequestJson: TPascalString;
      TimeoutMs: uint64 = ASR_TIMEOUT_TRANSCRIBE_MS): TPascalString;

    function Info(TimeoutMs: uint64 = ASR_TIMEOUT_INFO_MS): TASRServiceInfo;
    function ListModels(TimeoutMs: uint64 = ASR_TIMEOUT_INFO_MS): TASRModelList;
    function ListLanguages(const Model: string = 'whisper-large-v3-turbo';
      TimeoutMs: uint64 = ASR_TIMEOUT_INFO_MS): TASRLanguageList;
    function Transcribe(const AudioPath: TPascalString; const Language: string = 'auto';
      UseItn: Boolean = True; const Model: string = 'whisper-large-v3-turbo';
      TimeoutMs: uint64 = ASR_TIMEOUT_TRANSCRIBE_MS): TASRTranscript;
    function Shutdown: Boolean;

    property Connected: Boolean read FConnected;
    property Endpoint: string read FEndpoint;
    property ServiceApp: string read FServiceApp;
    property LastError: TPascalString read FLastError;
    property LastRaw: TPascalString read FLastRaw;
    property CallCount: Integer read FCallCount;
    property TimeoutCount: Integer read FTimeoutCount;
  end;

var
  { Process-wide mesh state shared by every TASRClient in this process. }
  ASRMeshPrepared: Boolean = False;
  ASRMeshRefCount: Integer = 0;

implementation

const
  ASR_CONNECT_WAIT_MS = 5000;
  ASR_WARM_RETRIES = 24;
  ASR_WARM_RETRY_DELAY_MS = 250;

function NowMs64: UInt64;
begin
{$IFDEF MSWINDOWS}
  Result := GetTickCount64;
{$ELSE}
  Result := UInt64(Trunc(Now * 86400000));
{$ENDIF}
end;

constructor TASRClient.Create(const Endpoint, ServiceApp: string);
begin
  inherited Create;
  FEndpoint := Endpoint;
  FServiceApp := ServiceApp;
  FLock := TCritical.Create;
  FConnected := False;
  FPreparedAttempt := False;
  FQuiet := True;
  FWarm := True;
  FSeq := 0;
  FCallCount := 0;
  FTimeoutCount := 0;
end;

destructor TASRClient.Destroy;
begin
  if FConnected or FPreparedAttempt then
    Disconnect;
  DisposeObject(FLock);
  inherited Destroy;
end;

function TASRClient.NextSeq: Integer;
begin
  Inc(FSeq);
  Result := FSeq;
end;

function TASRClient.Connect(SettleMs: Integer): Boolean;
var
  t0: UInt64;
begin
  FLock.Acquire;
  try
    if FConnected then
      Exit(True);
    if ASRMeshPrepared then
      begin
        Inc(ASRMeshRefCount);
        FConnected := True;
        FWarm := False;
        Exit(True);
      end;

    LF.Set_Opt_Quiet(FQuiet);
    LF.Set_Opt_Wait_Connection_ReadyOk(False);
    LF.Set_Opt_Wait_Connection_Timeout(ASR_CONNECT_WAIT_MS);
    LF.ResetPrepare;
    FPreparedAttempt := True;
    if LF.PrepareClient(FEndpoint, nil) < 0 then
      begin
        FLastError := 'LF_PrepareClient rejected the address: ' + FEndpoint;
        FPreparedAttempt := False;
        Exit(False);
      end;
    if not LF.PrepareDone then
      begin
        FLastError := 'LF_PrepareDone failed (service not running?): ' + FEndpoint;
        try
          LF.ExitMainThread;
        except
        end;
        try
          LF.Shutdown;
        except
        end;
        FPreparedAttempt := False;
        Exit(False);
      end;
    ASRMeshPrepared := True;
    ASRMeshRefCount := 1;
    if SettleMs > 0 then
      begin
        t0 := NowMs64;
        while (NowMs64 - t0) < UInt64(SettleMs) do
          begin
            LF.Sync;
            Sleep(20);
          end;
      end;
    FConnected := True;
    FWarm := True;
    FLastError := '';
    Result := True;
  finally
    FLock.Release;
  end;
end;

procedure TASRClient.Sync;
begin
  if FConnected then
    LF.Sync;
end;

procedure TASRClient.Disconnect;
begin
  FLock.Acquire;
  try
    if FConnected or FPreparedAttempt then
      begin
        if ASRMeshRefCount > 1 then
          Dec(ASRMeshRefCount)
        else
          begin
            try
              LF.ExitMainThread;
              LF.Shutdown;
            except
            end;
            ASRMeshPrepared := False;
            ASRMeshRefCount := 0;
          end;
        FConnected := False;
        FPreparedAttempt := False;
        FWarm := True;
      end;
  finally
    FLock.Release;
  end;
end;

function TASRClient.WaitForApi(const ApiName: string; TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if LF.CheckApi(FServiceApp, ApiName) then
      Exit(True);
    Sleep(50);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TASRClient.ServicePresent(TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
begin
  Result := False;
  if not Connect then
    Exit;
  t0 := NowMs64;
  repeat
    LF.Sync;
    if LF.CheckApi(FServiceApp, ASR_API_INFO) then
      Exit(True);
    Sleep(40);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
end;

function TASRClient.Ping(TimeoutMs: uint64): Boolean;
var
  r: TASRServiceInfo;
begin
  r := Info(TimeoutMs);
  Result := r.Ok;
end;

function TASRClient.CallBytes(const Api: string; const ReqBytes: TBytes;
  TimeoutMs: uint64): TPascalString;
var
  hnd, res: LF.TDataHandle;
  resBytes: TBytes;
  attempt, attempts: Integer;
  isLeaving, gotIt: Boolean;
begin
  Result := '';
  if not Connect then
    Exit;

  isLeaving := SameText(Api, ASR_API_SHUTDOWN);
  FLock.Acquire;
  try
    Inc(FCallCount);
    if FWarm and (not isLeaving) then
      attempts := ASR_WARM_RETRIES
    else
      attempts := 1;
    gotIt := False;
    for attempt := 1 to attempts do
      begin
        if FWarm then
          LF.Sync;
        hnd := LF.TDataHandle.Create(Api);
        try
          hnd.WriteStringBytes(ReqBytes);
          res := LF.CallApp(FServiceApp, hnd, TimeoutMs);
          try
            if (res <> nil) and (res.Handle <> nil) then
              begin
                resBytes := res.ReadStringBytes();
                if Length(resBytes) > 0 then
                  begin
                    Result.Bytes := resBytes;
                    FLastRaw := Result;
                    FLastError := '';
                    gotIt := True;
                  end;
              end;
          finally
            if res <> nil then
              res.Free;
          end;
        finally
          hnd.Free;
        end;
        if gotIt then
          begin
            FWarm := False;
            Break;
          end;
        if attempt < attempts then
          Sleep(ASR_WARM_RETRY_DELAY_MS);
      end;
    if not gotIt then
      begin
        Inc(FTimeoutCount);
        FLastError := 'call timed out or service vanished: ' + Api;
      end;
  finally
    FLock.Release;
  end;
end;

function TASRClient.CallRawText(const Api: string; const RequestJson: TPascalString;
  TimeoutMs: uint64): TPascalString;
begin
  Result := CallBytes(Api, RequestJson.Bytes, TimeoutMs);
end;

function TASRClient.CallRaw(const Api: string; Request: TZ_JsonObject;
  TimeoutMs: uint64): TPascalString;
begin
  Result := CallBytes(Api, ASRJsonBytes(Request), TimeoutMs);
end;

function TASRClient.Info(TimeoutMs: uint64): TASRServiceInfo;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := ASRNewObject;
  try
    raw := CallRaw(ASR_API_INFO, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := ASRParseText(raw);
  try
    Result := ASRParseInfo(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TASRClient.ListModels(TimeoutMs: uint64): TASRModelList;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := ASRNewObject;
  try
    raw := CallRaw(ASR_API_LIST_MODELS, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := ASRParseText(raw);
  try
    Result := ASRParseModelList(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TASRClient.ListLanguages(const Model: string; TimeoutMs: uint64): TASRLanguageList;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := ASRBuildListLanguagesRequest(Model, NextSeq);
  try
    raw := CallRaw(ASR_API_LIST_LANGUAGES, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  root := ASRParseText(raw);
  try
    Result := ASRParseLanguageList(root, raw);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TASRClient.Transcribe(const AudioPath: TPascalString; const Language: string;
  UseItn: Boolean; const Model: string; TimeoutMs: uint64): TASRTranscript;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
  t0: UInt64;
  wall: Double;
begin
  t0 := NowMs64;
  req := ASRBuildTranscribeRequest(AudioPath, Language, UseItn, Model, NextSeq);
  try
    raw := CallRaw(ASR_API_TRANSCRIBE, req, TimeoutMs);
  finally
    DisposeObject(req);
  end;
  wall := Double(NowMs64 - t0);
  root := ASRParseText(raw);
  try
    Result := ASRParseTranscript(root, wall, raw);
    if (not Result.Ok) and (Result.ErrorCode = '') then
      ASRErrorFromRaw(raw, Result.ErrorCode, Result.ErrorMessage);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

function TASRClient.Shutdown: Boolean;
var
  req: TZ_JsonObject;
  raw: TPascalString;
  root: TZ_JsonObject;
begin
  req := ASRNewObject;
  try
    raw := CallRaw(ASR_API_SHUTDOWN, req, 5000);
  finally
    DisposeObject(req);
  end;
  root := ASRParseText(raw);
  try
    Result := ASREnvelopeOk(root);
  finally
    if root <> nil then
      DisposeObject(root);
  end;
end;

end.