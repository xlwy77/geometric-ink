@echo off
setlocal EnableExtensions DisableDelayedExpansion
title GeometryInk M2.0 - Clean start

set "demo_name=GeometryInk-M2.0-Demo-Windows-x64.exe"
set "demo_source=%~dp0%demo_name%"
set "demo_hash=96E6025B44ED7D358964E7ED6FA2EDC1FC681FB1C09CFB601623EBDA4F05A5FF"
if not exist "%demo_source%" (
    echo Extract the whole ZIP before running this launcher.
    pause
    exit /b 1
)

set "demo_dir=%TEMP%\GeometryInk-M2.0-%RANDOM%-%RANDOM%-%RANDOM%"
mkdir "%demo_dir%" 2>nul
if errorlevel 1 (
    echo Could not create a fresh temporary folder for GeometryInk.
    pause
    exit /b 1
)

set "demo_report=%demo_dir%\GeometryInk-startup.txt"
set "GEOMETRYINK_EXE=%demo_dir%\%demo_name%"
set "PATH=%SystemRoot%\System32;%SystemRoot%"
> "%demo_report%" echo GeometryInk M2.0 startup report
ver >> "%demo_report%"

copy /b "%demo_source%" "%GEOMETRYINK_EXE%" >nul
if errorlevel 1 goto copy_failed

echo Checking the demo file...
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -Command "(Get-FileHash -LiteralPath $env:GEOMETRYINK_EXE -Algorithm SHA256 -ErrorAction Stop).Hash" > "%demo_dir%\hash.txt" 2>> "%demo_report%"
if errorlevel 1 goto checksum_failed
>> "%demo_report%" echo SHA256:
type "%demo_dir%\hash.txt" >> "%demo_report%"
findstr /i /l /x /c:"%demo_hash%" "%demo_dir%\hash.txt" >nul
if errorlevel 1 goto checksum_failed

pushd "%demo_dir%" || goto copy_failed
echo Starting GeometryInk from a clean folder...
if defined GEOMETRYINK_SMOKE_TEST (
    "%GEOMETRYINK_EXE%" --log-file "engine.log" --max-fps 60 --quit-after 240
) else (
    "%GEOMETRYINK_EXE%" --log-file "engine.log"
)
set "demo_status=%errorlevel%"
popd
>> "%demo_report%" echo Game exit code: %demo_status%
if exist "%demo_dir%\engine.log" type "%demo_dir%\engine.log" >> "%demo_report%"
if "%demo_status%"=="0" exit /b 0
set "demo_error=The game closed with exit code %demo_status%."
goto failed

:copy_failed
set "demo_error=Could not copy the executable or open its temporary folder."
goto failed

:checksum_failed
set "demo_error=The executable could not be verified. Extract a fresh copy of the original ZIP."

:failed
echo %demo_error%
>> "%demo_report%" echo %demo_error%
echo Send this startup report to the developer:
echo "%demo_report%"
if not defined GEOMETRYINK_SMOKE_TEST pause
exit /b 1
