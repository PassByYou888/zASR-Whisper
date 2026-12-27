program _1704_ZASR_Whisper_LCL;

{ Demo 1703 - zASR-Whisper x LingoFuse speech-to-text self check
  (LCL version of the Q porting series).

  Ten checks, in deployment order:
    1. service_ready         manager finds/starts asr_lf_service.py, App ASR answers
    2. client_connect        Pascal client attaches to ipc:asr and sees asr.info
    3. info                  service reports App ASR and at least one model
    4. list_models           whisper-large-v3-turbo is listed
    5. list_languages        language catalogue has at least 100 entries
    6. transcribe_whisper audio is transcribed to non-empty text
    7. error_unknown_model   bad model returns ok=false / UNKNOWN_MODEL
    8. error_missing_audio   missing audio returns ok=false / AUDIO_NOT_FOUND
    9. model_ready           whisper-large-v3-turbo status is ready
   10. service_stopped       a service started by this demo stops cleanly

  Command line:
    --auto                    run all checks, screenshot, write files, exit
    --endpoint=ipc:asr        LingoFuse endpoint
    --audio=en.mp3            audio file (relative to the exe or absolute)
    --language=auto|zh|en|... requested language hint
    --no-itn                  turn inverse text normalization off
    --keep-service            keep a service started by this demo running }

{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  SysUtils, Classes, Interfaces, Forms,
  _1704_ZASR_Whisper_LCLForm;
{$R *.res}

var
  Path, Msg: string;
begin
  Path := ExtractFilePath(ParamStr(0)) + '_1704_ZASR_Whisper_LCL_boot_error.txt';
  if FileExists(Path) then
    try
      DeleteFile(Path);
    except
    end;

  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'zASR-Whisper 1703 Self-Test';
  try
    Application.CreateForm(TASRDemoForm, ASRDemoForm);
    Application.Run;
  except
    on e: Exception do
      begin
        try
          with TFileStream.Create(Path, fmCreate) do
            try
              Msg := e.ClassName + ': ' + e.Message + #13#10;
              WriteBuffer(Msg[1], Length(Msg));
            finally
              Free;
            end;
        except
        end;
      end;
  end;
end.