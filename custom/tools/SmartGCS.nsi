; SmartGCS Windows 11 x64 Installer (NSIS Modern UI 2, Unicode, Solid LZMA)
Unicode true
SetCompressor /SOLID lzma
SetCompressorDictSize 64

!ifndef APP_VERSION
  !define APP_VERSION "1.1.0"
!endif
!ifndef STAGING_DIR
  !define STAGING_DIR "..\..\build\staging"
!endif
!ifndef ICON_FILE
  !define ICON_FILE "..\res\icons\SmartGCS.ico"
!endif
!ifndef OUT_FILE
  !define OUT_FILE "..\..\build\installer\SmartGCS-Setup-v${APP_VERSION}-win64.exe"
!endif

!define APP_NAME "SmartGCS"
!define APP_PUBLISHER "SmartGCS Open Source"
!define APP_URL "https://github.com/chenyan825/SmartGCS"
!define APP_EXE "SmartGCS.exe"
!define UNINSTALL_REG_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}"
!define APP_REG_KEY "Software\${APP_NAME}\Installer"

Name "${APP_NAME} v${APP_VERSION}"
OutFile "${OUT_FILE}"
InstallDir "$PROGRAMFILES64\${APP_NAME}"
InstallDirRegKey HKLM "${APP_REG_KEY}" "InstallDir"
RequestExecutionLevel admin
ShowInstDetails show
ShowUninstDetails show
BrandingText "${APP_NAME} v${APP_VERSION} · AI-Assisted Ground Control Station"

VIProductVersion "${APP_VERSION}.0"
VIAddVersionKey "ProductName" "${APP_NAME}"
VIAddVersionKey "CompanyName" "${APP_PUBLISHER}"
VIAddVersionKey "FileDescription" "${APP_NAME} Windows 11 Setup"
VIAddVersionKey "FileVersion" "${APP_VERSION}.0"
VIAddVersionKey "ProductVersion" "${APP_VERSION}"
VIAddVersionKey "LegalCopyright" "Apache-2.0 / GPL-3.0 (based on QGroundControl)"

!include "MUI2.nsh"
!include "x64.nsh"
!include "LogicLib.nsh"

!define MUI_ICON "${ICON_FILE}"
!define MUI_UNICON "${ICON_FILE}"
!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\bin\${APP_EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "$(LaunchAppText)"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "..\..\LICENSE"
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "SimpChinese"
!insertmacro MUI_LANGUAGE "English"

LangString LaunchAppText ${LANG_SIMPCHINESE} "立即启动 ${APP_NAME}"
LangString LaunchAppText ${LANG_ENGLISH} "Launch ${APP_NAME}"
LangString SecMainName ${LANG_SIMPCHINESE} "${APP_NAME} 主程序（必选）"
LangString SecMainName ${LANG_ENGLISH} "${APP_NAME} Core Application (required)"
LangString SecDesktopName ${LANG_SIMPCHINESE} "创建桌面快捷方式"
LangString SecDesktopName ${LANG_ENGLISH} "Create Desktop Shortcut"
LangString SecVcRedistName ${LANG_SIMPCHINESE} "安装 VC++ 运行库（推荐）"
LangString SecVcRedistName ${LANG_ENGLISH} "Install Visual C++ Redistributable (recommended)"
LangString Require64Bit ${LANG_SIMPCHINESE} "${APP_NAME} 仅支持 64 位 Windows 10 / 11。"
LangString Require64Bit ${LANG_ENGLISH} "${APP_NAME} requires 64-bit Windows 10 / 11."
LangString CloseRunning ${LANG_SIMPCHINESE} "请先关闭正在运行的 SmartGCS 后再继续安装。"
LangString CloseRunning ${LANG_ENGLISH} "Please close any running SmartGCS instance before continuing."

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "$(Require64Bit)"
    Abort
  ${EndIf}
  SetRegView 64
  !insertmacro MUI_LANGDLL_DISPLAY
FunctionEnd

Function un.onInit
  SetRegView 64
FunctionEnd

Section "$(SecMainName)" SecMain
  SectionIn RO
  SetOutPath "$INSTDIR"

  ; Close check: fail safely if executable is locked by a running instance
  ClearErrors
  IfFileExists "$INSTDIR\bin\${APP_EXE}" 0 +5
    FileOpen $0 "$INSTDIR\bin\${APP_EXE}" a
    IfErrors 0 +3
      MessageBox MB_ICONEXCLAMATION "$(CloseRunning)"
      Abort
    FileClose $0

  ; Exclude installer/redistributable copy from staying inside bin if unnecessary after install
  File /r /x "vc_redist.x64.exe" "${STAGING_DIR}\*.*"

  ; Create Start Menu shortcuts
  CreateDirectory "$SMPROGRAMS\${APP_NAME}"
  SetOutPath "$INSTDIR\bin"
  CreateShortcut "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk" "$INSTDIR\bin\${APP_EXE}" "" "$INSTDIR\bin\${APP_EXE}" 0
  CreateShortcut "$SMPROGRAMS\${APP_NAME}\Uninstall ${APP_NAME}.lnk" "$INSTDIR\Uninstall.exe" "" "$INSTDIR\Uninstall.exe" 0

  ; Write uninstaller and registry entries
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKLM "${APP_REG_KEY}" "InstallDir" "$INSTDIR"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "DisplayName" "${APP_NAME} (AI Ground Control Station)"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "Publisher" "${APP_PUBLISHER}"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "URLInfoAbout" "${APP_URL}"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "DisplayIcon" "$INSTDIR\bin\${APP_EXE},0"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKLM "${UNINSTALL_REG_KEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKLM "${UNINSTALL_REG_KEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNINSTALL_REG_KEY}" "NoRepair" 1
SectionEnd

Section "$(SecDesktopName)" SecDesktop
  SetOutPath "$INSTDIR\bin"
  CreateShortcut "$DESKTOP\${APP_NAME}.lnk" "$INSTDIR\bin\${APP_EXE}" "" "$INSTDIR\bin\${APP_EXE}" 0
SectionEnd

Section "$(SecVcRedistName)" SecVcRedist
  SetOutPath "$PLUGINSDIR"
  File "${STAGING_DIR}\bin\vc_redist.x64.exe"
  ExecWait '"$PLUGINSDIR\vc_redist.x64.exe" /install /quiet /norestart' $0
  Delete "$PLUGINSDIR\vc_redist.x64.exe"
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\${APP_NAME}.lnk"
  RMDir /r "$SMPROGRAMS\${APP_NAME}"
  RMDir /r "$INSTDIR\bin"
  RMDir /r "$INSTDIR\lib"
  RMDir /r "$INSTDIR\libexec"
  RMDir /r "$INSTDIR\plugins"
  RMDir /r "$INSTDIR\qml"
  RMDir /r "$INSTDIR\translations"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir /r "$INSTDIR"

  DeleteRegKey HKLM "${UNINSTALL_REG_KEY}"
  DeleteRegKey HKLM "${APP_REG_KEY}"
SectionEnd
