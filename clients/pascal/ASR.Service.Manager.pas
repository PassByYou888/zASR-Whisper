unit ASR.Service.Manager;
{ ============================================================================
  ASR.Service.Manager - locate, start and stop the Python ASR-LF service.

      Mgr := TASRServiceManager.Create(ASRDefaultServiceConfig(''));
      try
        if not Mgr.EnsureRunning(Msg) then ShowError(Msg);
      finally
        Mgr.Free;
      end;

  The manager resolves asr_lf_service.py from the demo directory, its parents,
  or ASR_LF_ROOT; launches it hidden with
  TShellRunner; streams stdout/stderr into LogFile; and polls asr.info until
  the App answers. StopService asks asr.shutdown and waits for exit.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes, SyncObjs,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  Z.ShellRunner, lingofuse_import, lingofuse_helper,
  ASR.Types, ASR.Json, ASR.Protocol, ASR.Client;

type
  TASRServiceConfig = record
    PythonExe: string;
    ScriptPath: string;
    ConfigPath: string;
    Endpoint: string;
    LogFile: string;
    StartupTimeoutMs: Integer;
    SearchNote: string;
    function CommandLine: string;
  end;

function ASRExeDir: string;
function ASRDefaultServiceConfig(const BaseDir: string = '';
  const Endpoint: string = ASR_DEFAULT_ENDPOINT;
  const LogFile: string = ''): TASRServiceConfig;

type
  TASRServiceManager = class(TCore_Object)
  private
    FCfg: TASRServiceConfig;
    FRunner: TShellRunner;
    FProbe: TASRClient;
    FStartedByUs: Boolean;
    FLaunchCount: Integer;
    FLastMessage: TPascalString;
    FServiceExitCode: Cardinal;
    FSawExit: Boolean;
    FLogLock: TCritical;
    FTrace: TListPascalString;
    procedure DoRunnerLine(Sender: TShellRunner; const Line: TPascalString; const IsError: Boolean);
    procedure DoRunnerExit(Sender: TShellRunner; const ExitCode: Cardinal);
    procedure AppendServiceLog(const Line: TPascalString);
    function ProbeAlive(WaitMs: Integer): Boolean;
    function RunnerAlive: Boolean;
  public
    constructor Create(const Cfg: TASRServiceConfig);
    destructor Destroy; override;
    function IsAlive: Boolean;
    function Attach(out Msg: TPascalString): Boolean;
    function EnsureRunning(out Msg: TPascalString): Boolean;
    function StartProcess: Boolean;
    function StopService(TimeoutMs: Integer = 15000): Boolean;
    procedure Trace(const S: string);
    property Config_: TASRServiceConfig read FCfg;
    property StartedByUs: Boolean read FStartedByUs;
    property ProcessRunning: Boolean read RunnerAlive;
    property ServiceExitCode: Cardinal read FServiceExitCode;
    property LastMessage: TPascalString read FLastMessage;
    property LaunchCount: Integer read FLaunchCount;
    property TraceLines: TListPascalString read FTrace;
  end;

implementation

{$IFDEF MSWINDOWS}
uses
  {$IFDEF FPC}Windows{$ELSE}Winapi.Windows{$ENDIF};
{$ENDIF}

function NowMs64: UInt64;
begin
{$IFDEF MSWINDOWS}
  Result := GetTickCount64;
{$ELSE}
  Result := UInt64(Trunc(Now * 86400000));
{$ENDIF}
end;

function StripSlash(const P: string): string;
begin
  Result := P;
  while (Length(Result) > 1) and (Result[Length(Result)] in ['\', '/']) do
    Delete(Result, Length(Result), 1);
end;

function ASRExeDir: string;
begin
  Result := StripSlash(ExtractFileDir(ParamStr(0)));
end;

function FileExistsSimple(const P: string): Boolean;
begin
  Result := (P <> '') and FileExists(P);
end;

function EnvVarValue(const Name: string): string;
{$IFDEF MSWINDOWS}
var
  buf: array[0..4095] of AnsiChar;
  n: DWORD;
  an: AnsiString;
begin
  Result := '';
  an := AnsiString(Name);
  n := GetEnvironmentVariableA(PAnsiChar(an), @buf[0], Length(buf));
  if (n > 0) and (n < DWORD(Length(buf))) then
    begin
      buf[n] := #0;
      Result := PAnsiChar(@buf[0]);
    end;
end;
{$ELSE}
begin
  Result := GetEnvironmentVariable(Name);
end;
{$ENDIF}

function PathJoin(const A, B: string): string;
begin
  if A = '' then
    Exit(B);
  Result := StripSlash(A) + PathDelim + B;
end;

function FindScript(const BaseDir: string; out Note: string): string;
var
  d, cand: string;
  i: Integer;
  tried: string;
begin
  tried := '';
  // 1) the given base dir and up to 4 parents
  d := BaseDir;
  for i := 0 to 4 do
    begin
      cand := PathJoin(d, 'asr_lf_service.py');
      tried := tried + cand + '; ';
      if FileExistsSimple(cand) then
        begin
          Note := 'script found: ' + cand;
          Exit(cand);
        end;
      if d = '' then
        Break;
      cand := ExtractFileDir(d);
      if cand = d then
        Break;
      d := cand;
    end;
  // 2) ASR_LF_ROOT
  d := EnvVarValue('ASR_LF_ROOT');
  if d <> '' then
    begin
      cand := PathJoin(d, 'asr_lf_service.py');
      tried := tried + cand + '; ';
      if FileExistsSimple(cand) then
        begin
          Note := 'script found via ASR_LF_ROOT: ' + cand;
          Exit(cand);
        end;
    end;
  Note := 'asr_lf_service.py not found; tried: ' + tried;
  Result := '';
end;

function PythonHasLingoFuse(const PyExe: string): Boolean;
var
  R: TShellRunner;
begin
  Result := False;
  if not FileExistsSimple(PyExe) then
    Exit;
  R := nil;
  try
    R := TShellRunner.Create('"' + PyExe + '" -c "import lingofuse"', ExtractFileDir(PyExe));
    R.HideWindow := True;
    R.AutoShowStdOut := False;
    R.AutoShowStdErr := False;
    if R.Start then
      begin
        R.WaitForExit(20000);
        Result := (not R.Running) and (R.ExitCode = 0);
      end;
  except
    Result := False;
  end;
  if R <> nil then
    DisposeObject(R);
end;

procedure AddPythonCandidate(const Cands: TStringList; const P: string);
begin
  if (Cands <> nil) and (P <> '') then
    Cands.Add(P);
end;

function FindPython(const RootDir: string; out Note: string): string;
var
  cand, tried, d, pathEnv, dir: string;
  cands: TStringList;
  i, p: Integer;
  firstExisting: string;
begin
  tried := '';
  firstExisting := '';
  cands := TStringList.Create;
  try
    cands.CaseSensitive := False;
    cands.Duplicates := dupIgnore;

    d := EnvVarValue('ASR_SERVICE_PYTHON');
    if d <> '' then
      begin
        tried := tried + d + '; ';
        AddPythonCandidate(cands, d);
      end;

    AddPythonCandidate(cands, PathJoin(RootDir, 'venv\Scripts\python.exe'));
    AddPythonCandidate(cands, PathJoin(RootDir, '.venv\Scripts\python.exe'));
    AddPythonCandidate(cands, PathJoin(RootDir, 'envs\python\Scripts\python.exe'));
    AddPythonCandidate(cands, PathJoin(RootDir, 'envs\whisper\Scripts\python.exe'));
    AddPythonCandidate(cands, PathJoin(EnvVarValue('ASR_LAB_ROOT'), 'envs\whisper\Scripts\python.exe'));
    AddPythonCandidate(cands, PathJoin(EnvVarValue('ASR_LAB_ROOT'), 'venv\Scripts\python.exe'));

    { Every python.exe on PATH is also a candidate: a user's system Python
      usually has lingofuse installed, while a model worker venv may not. }
    pathEnv := EnvVarValue('PATH');
    while pathEnv <> '' do
      begin
        p := Pos(';', pathEnv);
        if p > 0 then
          begin
            dir := Copy(pathEnv, 1, p - 1);
            Delete(pathEnv, 1, p);
          end
        else
          begin
            dir := pathEnv;
            pathEnv := '';
          end;
        dir := StringReplace(Trim(dir), '"', '', [rfReplaceAll]);
        if dir <> '' then
          begin
            AddPythonCandidate(cands, PathJoin(dir, 'python.exe'));
            AddPythonCandidate(cands, PathJoin(dir, 'python3.exe'));
          end;
      end;

    { First pass: prefer a Python that can actually import lingofuse. }
    for i := 0 to cands.Count - 1 do
      begin
        cand := cands[i];
        if not FileExistsSimple(cand) then
          Continue;
        if firstExisting = '' then
          firstExisting := cand;
        if PythonHasLingoFuse(cand) then
          begin
            if SameText(cand, EnvVarValue('ASR_SERVICE_PYTHON')) then
              Note := 'python from ASR_SERVICE_PYTHON (lingofuse ok): ' + cand
            else
              Note := 'python with lingofuse: ' + cand;
            Exit(cand);
          end
        else
          tried := tried + cand + ' (no lingofuse); ';
      end;

    { No probed interpreter imported lingofuse; keep the first existing one so
      the service log can report the real import error instead of "not found". }
    if firstExisting <> '' then
      begin
        Note := 'python found (lingofuse import NOT verified): ' + firstExisting;
        Exit(firstExisting);
      end;

    Note := 'python.exe not found; tried: ' + tried;
    Result := '';
  finally
    cands.Free;
  end;
end;

function ASRDefaultServiceConfig(const BaseDir, Endpoint, LogFile: string): TASRServiceConfig;
var
  base, root, note: string;
begin
  FillChar(Result, SizeOf(Result), 0);
  if BaseDir <> '' then
    base := BaseDir
  else
    base := ASRExeDir;
  Result.ScriptPath := FindScript(base, note);
  Result.SearchNote := note;
  if Result.ScriptPath <> '' then
    root := ExtractFileDir(Result.ScriptPath)
  else
    root := base;
  Result.PythonExe := FindPython(root, note);
  Result.SearchNote := Result.SearchNote + ' | ' + note;
  if Result.ScriptPath <> '' then
    begin
      if FileExists(PathJoin(root, 'config\service.json')) then
        Result.ConfigPath := PathJoin(root, 'config\service.json');
    end;
  Result.Endpoint := Endpoint;
  if LogFile <> '' then
    Result.LogFile := LogFile
  else
    Result.LogFile := PathJoin(base, 'asr_service.log');
  Result.StartupTimeoutMs := 60000;
end;

function TASRServiceConfig.CommandLine: string;
var
  cmd: string;
begin
  cmd := '"' + PythonExe + '" -X utf8 "' + ScriptPath + '"';
  if ConfigPath <> '' then
    cmd := cmd + ' --config "' + ConfigPath + '"';
  if Endpoint <> '' then
    cmd := cmd + ' --endpoint ' + Endpoint;
  Result := cmd;
end;

constructor TASRServiceManager.Create(const Cfg: TASRServiceConfig);
begin
  inherited Create;
  FCfg := Cfg;
  FLogLock := TCritical.Create;
  FTrace := TListPascalString.Create;
  FStartedByUs := False;
  FLaunchCount := 0;
  FServiceExitCode := 0;
  FSawExit := False;
  FProbe := TASRClient.Create(FCfg.Endpoint, ASR_SERVICE_APP_NAME);
end;

destructor TASRServiceManager.Destroy;
begin
  if FStartedByUs then
    StopService(10000);
  if FProbe <> nil then
    DisposeObject(FProbe);
  DisposeObject(FTrace);
  DisposeObject(FLogLock);
  inherited Destroy;
end;

procedure TASRServiceManager.Trace(const S: string);
begin
  FLastMessage := TPascalString(S);
  if FTrace <> nil then
    FTrace.Add(TPascalString(S));
end;

procedure TASRServiceManager.AppendServiceLog(const Line: TPascalString);
var
  fh: TextFile;
  p: string;
begin
  p := FCfg.LogFile;
  if p = '' then
    Exit;
  FLogLock.Acquire;
  try
    try
      AssignFile(fh, p);
      if FileExists(p) then
        Append(fh)
      else
        Rewrite(fh);
      WriteLn(fh, Line.Text);
      CloseFile(fh);
    except
    end;
  finally
    FLogLock.Release;
  end;
end;

procedure TASRServiceManager.DoRunnerLine(Sender: TShellRunner;
  const Line: TPascalString; const IsError: Boolean);
begin
  if IsError then
    AppendServiceLog('[stderr] ' + Line)
  else
    AppendServiceLog('[stdout] ' + Line);
end;

procedure TASRServiceManager.DoRunnerExit(Sender: TShellRunner; const ExitCode: Cardinal);
begin
  FSawExit := True;
  FServiceExitCode := ExitCode;
  AppendServiceLog('[exit] code=' + IntToStr(ExitCode));
end;

function TASRServiceManager.RunnerAlive: Boolean;
begin
  Result := (FRunner <> nil) and FRunner.Running;
end;

function TASRServiceManager.ProbeAlive(WaitMs: Integer): Boolean;
begin
  Result := False;
  if FProbe = nil then
    Exit;
  try
    Result := FProbe.ServicePresent(WaitMs);
  except
    Result := False;
  end;
end;

function TASRServiceManager.IsAlive: Boolean;
begin
  Result := ProbeAlive(600);
end;

function TASRServiceManager.Attach(out Msg: TPascalString): Boolean;
begin
  Result := ProbeAlive(800);
  if Result then
    Msg := 'attached to running ASR service at ' + FCfg.Endpoint
  else
    Msg := 'no ASR service answering at ' + FCfg.Endpoint;
  FLastMessage := Msg;
end;

function TASRServiceManager.StartProcess: Boolean;
var
  cmd, workDir: string;
begin
  Result := False;
  if FCfg.PythonExe = '' then
    begin
      Trace('cannot start: ' + FCfg.SearchNote);
      Exit;
    end;
  if FCfg.ScriptPath = '' then
    begin
      Trace('cannot start: ' + FCfg.SearchNote);
      Exit;
    end;
  cmd := FCfg.CommandLine;
  workDir := ExtractFileDir(FCfg.ScriptPath);
  if FRunner <> nil then
    DisposeObject(FRunner);
  FRunner := nil;
  FSawExit := False;
  FServiceExitCode := 0;
  try
    FRunner := TShellRunner.Create(cmd, workDir);
    FRunner.HideWindow := True;
    FRunner.AutoShowStdOut := False;
    FRunner.AutoShowStdErr := False;
    FRunner.OnStdOutLine := DoRunnerLine;
    FRunner.OnStdErrLine := DoRunnerLine;
    FRunner.OnExit := DoRunnerExit;
    if not FRunner.Start then
      begin
        Trace('cannot start: ' + cmd + ' [' + FRunner.LastError + ']');
        Exit(False);
      end;
  except
    on E: Exception do
      begin
        Trace('cannot start: ' + cmd + ' [' + E.Message + ']');
        Exit(False);
      end;
  end;
  Inc(FLaunchCount);
  FStartedByUs := True;
  Trace('launched: ' + cmd);
  Result := True;
end;

function TASRServiceManager.EnsureRunning(out Msg: TPascalString): Boolean;
var
  t0: UInt64;
  info: TASRServiceInfo;
begin
  if ProbeAlive(500) then
    begin
      Msg := 'ASR service already running at ' + FCfg.Endpoint;
      FLastMessage := Msg;
      Exit(True);
    end;
  if not StartProcess then
    begin
      Msg := FLastMessage;
      Exit(False);
    end;
  t0 := NowMs64;
  repeat
    if FSawExit and (not RunnerAlive) then
      begin
        Msg := 'service exited early (code ' + IntToStr(FServiceExitCode) + '); log: ' + FCfg.LogFile;
        FLastMessage := Msg;
        Exit(False);
      end;
    if ProbeAlive(400) then
      begin
        info := FProbe.Info(ASR_TIMEOUT_INFO_MS);
        if info.Ok then
          begin
            Msg := 'ASR service ready: ' + info.Summary;
            FLastMessage := Msg;
            Exit(True);
          end;
      end;
    Sleep(100);
  until (NowMs64 - t0) >= UInt64(FCfg.StartupTimeoutMs);
  Msg := 'service start timed out after ' + IntToStr(FCfg.StartupTimeoutMs) + ' ms; log: ' + FCfg.LogFile;
  FLastMessage := Msg;
  Result := False;
end;

function TASRServiceManager.StopService(TimeoutMs: Integer): Boolean;
var
  t0: UInt64;
  asked: Boolean;
begin
  if not FStartedByUs then
    begin
      FLastMessage := 'service was not started by this manager; left running';
      Result := True;
      Exit;
    end;
  asked := False;
  if (FProbe <> nil) and ASRMeshPrepared then
    begin
      try
        asked := FProbe.Shutdown;
      except
        asked := False;
      end;
      Trace('shutdown asked=' + BoolToStr(asked, True));
    end;
  t0 := NowMs64;
  repeat
    if not RunnerAlive then
      begin
        FStartedByUs := False;
        Trace('service stopped');
        Exit(True);
      end;
    if FRunner <> nil then
      FRunner.WaitForExit(100)
    else
      Sleep(100);
  until (NowMs64 - t0) >= UInt64(TimeoutMs);
  if FRunner <> nil then
    try
      FRunner.Terminate;
      FRunner.WaitForExit(500);
    except
    end;
  if not RunnerAlive then
    begin
      FStartedByUs := False;
      Trace('service stopped (terminated after timeout)');
      Exit(True);
    end;
  FLastMessage := 'service still running after ' + IntToStr(TimeoutMs) + ' ms';
  Result := False;
end;

end.