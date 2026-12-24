@echo off
setlocal EnableExtensions

for %%I in ("%~dp0..\..") do set "ROOT=%%~fI"
set "APP_VERSION=%~1"
if not defined APP_VERSION set "APP_VERSION=1.1.0"

set "STAGING=%ROOT%\build\staging"
set "OUT_DIR=%ROOT%\build\installer"
set "OUT_FILE=%OUT_DIR%\SmartGCS-Setup-v%APP_VERSION%-win64.exe"
set "ICON_FILE=%ROOT%\custom\res\icons\SmartGCS.ico"
set "NSI_FILE=%ROOT%\custom\tools\SmartGCS.nsi"

if not exist "%STAGING%\bin\SmartGCS.exe" (
  echo ERROR: %STAGING%\bin\SmartGCS.exe not found. Run custom\tools\build_windows_c.cmd first.
  exit /b 1
)
if not exist "%STAGING%\bin\vc_redist.x64.exe" (
  echo ERROR: %STAGING%\bin\vc_redist.x64.exe not found.
  exit /b 1
)

if not defined MAKENSIS (
  for /f "delims=" %%I in ('where makensis.exe 2^>nul') do if not defined MAKENSIS set "MAKENSIS=%%I"
)
if not defined MAKENSIS if exist "C:\Program Files (x86)\NSIS\makensis.exe" set "MAKENSIS=C:\Program Files (x86)\NSIS\makensis.exe"
if not defined MAKENSIS if exist "C:\Program Files\NSIS\makensis.exe" set "MAKENSIS=C:\Program Files\NSIS\makensis.exe"
if not defined MAKENSIS (
  echo ERROR: NSIS makensis.exe not found. Install NSIS 3.x or set MAKENSIS.
  exit /b 1
)

if not exist "%OUT_DIR%" mkdir "%OUT_DIR%"

echo === Building SmartGCS Windows 11 Installer v%APP_VERSION% ===
"%MAKENSIS%" /V3 /INPUTCHARSET UTF8 ^
  /DAPP_VERSION="%APP_VERSION%" ^
  /DSTAGING_DIR="%STAGING%" ^
  /DICON_FILE="%ICON_FILE%" ^
  /DOUT_FILE="%OUT_FILE%" ^
  "%NSI_FILE%"
if errorlevel 1 exit /b 1

if not exist "%OUT_FILE%" (
  echo ERROR: Installer output missing: %OUT_FILE%
  exit /b 1
)

echo === Verifying Installer SHA-256 ===
powershell.exe -NoProfile -NonInteractive -Command "$f='%OUT_FILE%'; $h=(Get-FileHash -Algorithm SHA256 -Path $f).Hash.ToLower(); $s=[math]::Round((Get-Item $f).Length/1MB,2); Set-Content -Path ($f+'.sha256') -Value ($h+'  '+(Split-Path $f -Leaf)) -Encoding ASCII; Write-Host ('INSTALLER_OK: '+$f); Write-Host ('SIZE_MB: '+$s); Write-Host ('SHA256: '+$h)"
if errorlevel 1 exit /b 1
exit /b 0
