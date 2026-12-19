@echo off
setlocal EnableExtensions

set "VSLANG=1033"
for %%I in ("%~dp0..\..") do set "ROOT=%%~fI"
set "BUILD=%ROOT%\build"
cd /d "%ROOT%"

if not defined QT_ROOT set "QT_ROOT=C:\Qt\6.10.3\msvc2022_64"
if not defined VCVARS (
  for /f "usebackq delims=" %%I in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VCVARS=%%I\VC\Auxiliary\Build\vcvars64.bat"
)
if not defined CMAKE_EXE (
  for /f "delims=" %%I in ('where cmake.exe 2^>nul') do if not defined CMAKE_EXE set "CMAKE_EXE=%%I"
)
if not defined NINJA_EXE (
  for /f "delims=" %%I in ('where ninja.exe 2^>nul') do if not defined NINJA_EXE set "NINJA_EXE=%%I"
)
if not defined SMARTGCS_PYTHON if exist "%ROOT%\tools\.venv\Scripts\python.exe" set "SMARTGCS_PYTHON=%ROOT%\tools\.venv\Scripts\python.exe"
if not defined SMARTGCS_PYTHON if exist "%BUILD%\CMakeCache.txt" (
  for /f "tokens=1,* delims==" %%A in ('findstr /b "Python3_EXECUTABLE:" "%BUILD%\CMakeCache.txt"') do set "SMARTGCS_PYTHON=%%B"
)
if not defined SMARTGCS_PYTHON (
  for /f "delims=" %%I in ('where python.exe 2^>nul ^| findstr /v /i "WindowsApps"') do if not defined SMARTGCS_PYTHON set "SMARTGCS_PYTHON=%%I"
)

if not exist "%VCVARS%" (echo ERROR: MSVC Build Tools not found. Set VCVARS. & exit /b 1)
if not exist "%QT_ROOT%\lib\cmake\Qt6\qt.toolchain.cmake" (echo ERROR: Qt not found at %QT_ROOT%. Set QT_ROOT. & exit /b 1)
if not exist "%CMAKE_EXE%" (echo ERROR: cmake.exe not found. Set CMAKE_EXE or add CMake to PATH. & exit /b 1)
if not exist "%NINJA_EXE%" (echo ERROR: ninja.exe not found. Set NINJA_EXE or add Ninja to PATH. & exit /b 1)
if not exist "%SMARTGCS_PYTHON%" (echo ERROR: Python not found. Set SMARTGCS_PYTHON. & exit /b 1)

call "%VCVARS%" >nul
if errorlevel 1 exit /b 1

set "QT_ROOT_DIR=%QT_ROOT%"
set "CMAKE_PREFIX_PATH=%QT_ROOT%"
for %%I in ("%CMAKE_EXE%") do set "PATH=%%~dpI;%PATH%"
for %%I in ("%NINJA_EXE%") do set "PATH=%%~dpI;%PATH%"
for %%I in ("%SMARTGCS_PYTHON%") do set "PATH=%%~dpI;%PATH%"
set "PATH=%QT_ROOT%\bin;%PATH%"
set "CC="
set "CXX="

rem Keep cached code-generation commands aligned with the selected Python.
set "SMARTGCS_CONFIGURE_REQUIRED=1"
if exist "%BUILD%\CMakeCache.txt" (
  for /f "tokens=1,* delims==" %%A in ('findstr /b "Python3_EXECUTABLE:" "%BUILD%\CMakeCache.txt"') do (
    if /I "%%B"=="%SMARTGCS_PYTHON%" set "SMARTGCS_CONFIGURE_REQUIRED=0"
  )
)

if "%SMARTGCS_CONFIGURE_REQUIRED%"=="1" (
  echo === Configure SmartGCS Release ===
  "%CMAKE_EXE%" -S "%ROOT%" -B "%BUILD%" -G Ninja ^
    -DCMAKE_TOOLCHAIN_FILE="%QT_ROOT%\lib\cmake\Qt6\qt.toolchain.cmake" ^
    -DCMAKE_BUILD_TYPE=Release ^
    -DCMAKE_MAKE_PROGRAM="%NINJA_EXE%" ^
    -DPython3_EXECUTABLE="%SMARTGCS_PYTHON%" ^
    -DQGC_BUILD_TESTING=OFF ^
    -DQGC_QT_MINIMUM_VERSION=6.10.3
  if errorlevel 1 exit /b 1
)

echo === Build SmartGCS Release ===
"%CMAKE_EXE%" --build "%BUILD%" --config Release --parallel 4
if errorlevel 1 exit /b 1

set "EXE_PATH=%BUILD%\Release\SmartGCS.exe"
if not exist "%EXE_PATH%" (
  echo ERROR: SmartGCS.exe not found after build
  exit /b 1
)

set "STAGING=%BUILD%\staging"

echo === Deploy SmartGCS runtime (Qt and GStreamer) ===
"%CMAKE_EXE%" --install "%BUILD%" --config Release --component Runtime --prefix "%STAGING%"
if errorlevel 1 exit /b 1

if not exist "%STAGING%\bin\SmartGCS.exe" (
  echo ERROR: deployed SmartGCS.exe not found
  exit /b 1
)

echo === Verify SmartGCS executable icons ===
"%SMARTGCS_PYTHON%" "%ROOT%\custom\tools\verify_windows_icon.py" ^
  --icon "%ROOT%\custom\res\icons\SmartGCS.ico" ^
  "%EXE_PATH%" "%STAGING%\bin\SmartGCS.exe"
if errorlevel 1 exit /b 1

if exist "%BUILD%\Release\QGroundControl.exe" (
  if not exist "%BUILD%\previous-release" mkdir "%BUILD%\previous-release"
  move /Y "%BUILD%\Release\QGroundControl.exe" "%BUILD%\previous-release\QGroundControl.exe" >nul
  if errorlevel 1 exit /b 1
)

rem Keep the build-tree executable directly runnable. Qt uses the staged
rem plugins and QML; GStreamer expects lib and libexec beside Release.
robocopy "%STAGING%\bin" "%BUILD%\Release" *.dll /R:2 /W:1 /NFL /NDL /NJH /NJS /NP
if errorlevel 8 exit /b 1
robocopy "%STAGING%\lib" "%BUILD%\lib" /E /R:2 /W:1 /NFL /NDL /NJH /NJS /NP
if errorlevel 8 exit /b 1
robocopy "%STAGING%\libexec" "%BUILD%\libexec" /E /R:2 /W:1 /NFL /NDL /NJH /NJS /NP
if errorlevel 8 exit /b 1
>"%BUILD%\Release\qt.conf" echo [Paths]
>>"%BUILD%\Release\qt.conf" echo Prefix = ../staging

powershell.exe -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; $shell=New-Object -ComObject WScript.Shell; $shortcut=$shell.CreateShortcut((Join-Path $env:BUILD 'SmartGCS.lnk')); $shortcut.TargetPath=Join-Path $env:STAGING 'bin\SmartGCS.exe'; $shortcut.WorkingDirectory=Join-Path $env:STAGING 'bin'; $shortcut.IconLocation=(Join-Path $env:ROOT 'custom\res\icons\SmartGCS.ico')+',0'; $shortcut.Description='SmartGCS AI-assisted ground control station'; $shortcut.Save()"
if errorlevel 1 exit /b 1

echo BUILD_SUCCESS: %STAGING%\bin\SmartGCS.exe
echo BUILD_TREE_EXE: %EXE_PATH%
echo BUILD_SHORTCUT: %BUILD%\SmartGCS.lnk
exit /b 0
