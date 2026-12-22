unit ASR.Json;
{ ============================================================================
  ASR.Json - the only unit in the ASR Pascal interface that touches JSON
  internals: non-mutating lookups, fresh-root parsing and UTF-8 wire bytes.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  ASR.Types;

function ASRParseBytes(const buff: TBytes): TZ_JsonObject;
function ASRParseText(const s: TPascalString): TZ_JsonObject;
function ASRJsonBytes(root: TZ_JsonObject): TBytes;

function ASRGetS(root: TZ_JsonObject; const Name: string): TPascalString; overload;
function ASRGetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString; overload;
function ASRGetF(root: TZ_JsonObject; const Name: string; Def: Double = 0): Double;
function ASRGetI(root: TZ_JsonObject; const Name: string; Def: Integer = 0): Integer;
function ASRGetI64(root: TZ_JsonObject; const Name: string; Def: Int64 = 0): Int64;
function ASRGetB(root: TZ_JsonObject; const Name: string; Def: Boolean = False): Boolean;

function ASRObj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
function ASRArr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;
function ASRGetStrArray(root: TZ_JsonObject; const Name: string): TASRStringArray;

function ASRNewObject: TZ_JsonObject;
procedure ASRSetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString); overload;
procedure ASRSetS(root: TZ_JsonObject; const Name: string; const Value: string); overload;
procedure ASRSetF(root: TZ_JsonObject; const Name: string; Value: Double);
procedure ASRSetI(root: TZ_JsonObject; const Name: string; Value: Integer);
procedure ASRSetB(root: TZ_JsonObject; const Name: string; Value: Boolean);

implementation

function ASRParseBytes(const buff: TBytes): TZ_JsonObject;
begin
  Result := nil;
  if Length(buff) = 0 then
    Exit;
  Result := TZ_JsonObject.Create;
  try
    Result.Parae(buff);
    if Result.Count < 0 then
      FreeAndNil(Result);
  except
    FreeAndNil(Result);
  end;
end;

function ASRParseText(const s: TPascalString): TZ_JsonObject;
begin
  Result := ASRParseBytes(s.Bytes);
end;

function ASRJsonBytes(root: TZ_JsonObject): TBytes;
var
  js: TZ_JsonString;
begin
  Result := nil;
  if root = nil then
    Exit;
  js := root.ToJSONString(False);
  Result := js.Bytes;
end;

function ASRGetS(root: TZ_JsonObject; const Name: string): TPascalString;
begin
  Result := ASRGetS(root, Name, '');
end;

function ASRGetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.S[Name]
  else
    Result := Def;
end;

function ASRGetF(root: TZ_JsonObject; const Name: string; Def: Double): Double;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.F[Name]
  else
    Result := Def;
end;

function ASRGetI(root: TZ_JsonObject; const Name: string; Def: Integer): Integer;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.I[Name]
  else
    Result := Def;
end;

function ASRGetI64(root: TZ_JsonObject; const Name: string; Def: Int64): Int64;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.L[Name]
  else
    Result := Def;
end;

function ASRGetB(root: TZ_JsonObject; const Name: string; Def: Boolean): Boolean;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.B[Name]
  else
    Result := Def;
end;

function ASRObj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  try
    Result := root.O[Name];
  except
    Result := nil;
  end;
end;

function ASRArr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  try
    Result := root.A[Name];
  except
    Result := nil;
  end;
end;

function ASRGetStrArray(root: TZ_JsonObject; const Name: string): TASRStringArray;
var
  arr: TZ_JsonArray;
  i: Integer;
begin
  Result := nil;
  arr := ASRArr(root, Name);
  if arr = nil then
    Exit;
  SetLength(Result, arr.Count);
  for i := 0 to arr.Count - 1 do
    Result[i] := TPascalString(arr.S[i]);
end;

function ASRNewObject: TZ_JsonObject;
begin
  Result := TZ_JsonObject.Create;
end;

procedure ASRSetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString);
begin
  if root <> nil then
    root.S[Name] := Value.Text;
end;

procedure ASRSetS(root: TZ_JsonObject; const Name: string; const Value: string);
begin
  if root <> nil then
    root.S[Name] := Value;
end;

procedure ASRSetF(root: TZ_JsonObject; const Name: string; Value: Double);
begin
  if root <> nil then
    root.F[Name] := Value;
end;

procedure ASRSetI(root: TZ_JsonObject; const Name: string; Value: Integer);
begin
  if root <> nil then
    root.I[Name] := Value;
end;

procedure ASRSetB(root: TZ_JsonObject; const Name: string; Value: Boolean);
begin
  if root <> nil then
    root.B[Name] := Value;
end;

end.