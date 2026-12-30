; SmartGCS Windows 10/11 x64 Installer (NSIS Modern UI 2, Unicode, Solid LZMA)
Unicode true
SetCompressor /SOLID lzma
SetCompressorDictSize 64

!ifndef APP_VERSION
  !define APP_VERSION "1.2.0"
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
VIAddVersionKey "FileDescription" "${APP_NAME} Windows 10/11 Setup"
VIAddVersionKey "FileVersion" "${APP_VERSION}.0"
VIAddVersionKey "ProductVersion" "${APP_VERSION}"
VIAddVersionKey "LegalCopyright" "Apache-2.0 / GPL-3.0 (based on QGroundControl)"

!include "MUI2.nsh"
!include "x64.nsh"
!include "LogicLib.nsh"
!include "FileFunc.nsh"

!define MUI_ICON "${ICON_FILE}"
!define MUI_UNICON "${ICON_FILE}"
!define MUI_ABORTWARNING
!define MUI_COMPONENTSPAGE_SMALLDESC
!define MUI_DIRECTORYPAGE_VERIFYONLEAVE
!define MUI_FINISHPAGE_RUN "$INSTDIR\bin\${APP_EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "$(LaunchAppText)"
!define MUI_FINISHPAGE_LINK "$(VisitHomepageText)"
!define MUI_FINISHPAGE_LINK_LOCATION "${APP_URL}"

; Standard Windows installation flow:
; Welcome -> License -> Install Directory -> Optional Components (Shortcuts/VC++) -> Progress -> Finish
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "..\..\LICENSE"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

; Standard Windows uninstall flow:
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "SimpChinese"
!insertmacro MUI_LANGUAGE "English"

LangString LaunchAppText ${LANG_SIMPCHINESE} "立即启动 ${APP_NAME}"
LangString LaunchAppText ${LANG_ENGLISH} "Launch ${APP_NAME}"
LangString VisitHomepageText ${LANG_SIMPCHINESE} "访问 ${APP_NAME} GitHub 主页"
LangString VisitHomepageText ${LANG_ENGLISH} "Visit ${APP_NAME} on GitHub"

LangString SecMainName ${LANG_SIMPCHINESE} "${APP_NAME} 主程序（必选）"
LangString SecMainName ${LANG_ENGLISH} "${APP_NAME} Core Application (required)"
LangString SecMainDesc ${LANG_SIMPCHINESE} "安装 ${APP_NAME} 核心程序、Qt/GStreamer 运行依赖及内置 1,836 项中文参数数据库。"
LangString SecMainDesc ${LANG_ENGLISH} "Install ${APP_NAME} core files, Qt/GStreamer runtime libraries, and localization assets."

LangString SecDesktopName ${LANG_SIMPCHINESE} "创建桌面快捷方式"
LangString SecDesktopName ${LANG_ENGLISH} "Create Desktop Shortcut"
LangString SecDesktopDesc ${LANG_SIMPCHINESE} "在当前用户桌面创建 ${APP_NAME} 启动图标，方便双击打开。"
LangString SecDesktopDesc ${LANG_ENGLISH} "Place a ${APP_NAME} shortcut icon on the Desktop."

LangString SecStartMenuName ${LANG_SIMPCHINESE} "创建开始菜单快捷方式"
LangString SecStartMenuName ${LANG_ENGLISH} "Create Start Menu Shortcuts"
LangString SecStartMenuDesc ${LANG_SIMPCHINESE} "在 Windows 开始菜单中添加 ${APP_NAME} 启动入口与卸载程序。"
LangString SecStartMenuDesc ${LANG_ENGLISH} "Add ${APP_NAME} launcher and uninstaller to the Start Menu."

LangString SecVcRedistName ${LANG_SIMPCHINESE} "安装 VC++ 2015-2022 运行库（推荐）"
LangString SecVcRedistName ${LANG_ENGLISH} "Install Visual C++ 2015-2022 Redistributable (recommended)"
LangString SecVcRedistDesc ${LANG_SIMPCHINESE} "为未安装运行库的新电脑静默补齐 Microsoft Visual C++ x64 运行环境。"
LangString SecVcRedistDesc ${LANG_ENGLISH} "Silently install the Microsoft Visual C++ x64 runtime if missing."

LangString Require64Bit ${LANG_SIMPCHINESE} "${APP_NAME} 仅支持 64 位 Windows 10 / 11。"
LangString Require64Bit ${LANG_ENGLISH} "${APP_NAME} requires 64-bit Windows 10 / 11."
LangString CloseRunning ${LANG_SIMPCHINESE} "检测到 ${APP_NAME} 正在运行，请先关闭后再继续安装。"
LangString CloseRunning ${LANG_ENGLISH} "Please close any running ${APP_NAME} instance before continuing."
LangString UnCloseRunning ${LANG_SIMPCHINESE} "检测到 ${APP_NAME} 正在运行，请先关闭后再卸载。"
LangString UnCloseRunning ${LANG_ENGLISH} "Please close any running ${APP_NAME} instance before uninstalling."
LangString UninstallDoneMenu ${LANG_SIMPCHINESE} "卸载 ${APP_NAME}"
LangString UninstallDoneMenu ${LANG_ENGLISH} "Uninstall ${APP_NAME}"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "$(Require64Bit)"
    Abort
  ${EndIf}
  SetRegView 64
  SetShellVarContext all
  !insertmacro MUI_LANGDLL_DISPLAY
FunctionEnd

Function un.onInit
  SetRegView 64
  SetShellVarContext all
FunctionEnd

Section "$(SecMainName)" SecMain
  SectionIn RO
  SetOutPath "$INSTDIR"

  ; Close check: fail safely if executable is locked by a running instance
  ${If} ${FileExists} "$INSTDIR\bin\${APP_EXE}"
    ClearErrors
    FileOpen $0 "$INSTDIR\bin\${APP_EXE}" a
    ${If} ${Errors}
      MessageBox MB_ICONEXCLAMATION "$(CloseRunning)"
      Abort
    ${EndIf}
    FileClose $0
  ${EndIf}

  ; Copy deployed runtime (exclude vc_redist installer copy from final bin dir)
  File /r /x "vc_redist.x64.exe" "${STAGING_DIR}\*.*"

  ; Write uninstaller and standard Windows Apps & Features metadata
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

  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  IntFmt $0 "0x%08X" $0
  WriteRegDWORD HKLM "${UNINSTALL_REG_KEY}" "EstimatedSize" "$0"
SectionEnd

Section "$(SecDesktopName)" SecDesktop
  SetShellVarContext current
  SetOutPath "$INSTDIR\bin"
  CreateShortcut "$DESKTOP\${APP_NAME}.lnk" "$INSTDIR\bin\${APP_EXE}" "" "$INSTDIR\bin\${APP_EXE}" 0
  SetShellVarContext all
SectionEnd

Section "$(SecStartMenuName)" SecStartMenu
  CreateDirectory "$SMPROGRAMS\${APP_NAME}"
  SetOutPath "$INSTDIR\bin"
  CreateShortcut "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk" "$INSTDIR\bin\${APP_EXE}" "" "$INSTDIR\bin\${APP_EXE}" 0
  CreateShortcut "$SMPROGRAMS\${APP_NAME}\$(UninstallDoneMenu).lnk" "$INSTDIR\Uninstall.exe" "" "$INSTDIR\Uninstall.exe" 0
SectionEnd

Section "$(SecVcRedistName)" SecVcRedist
  SetOutPath "$PLUGINSDIR"
  File "${STAGING_DIR}\bin\vc_redist.x64.exe"
  ExecWait '"$PLUGINSDIR\vc_redist.x64.exe" /install /quiet /norestart' $0
  Delete "$PLUGINSDIR\vc_redist.x64.exe"
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecMain} "$(SecMainDesc)"
  !insertmacro MUI_DESCRIPTION_TEXT ${SecDesktop} "$(SecDesktopDesc)"
  !insertmacro MUI_DESCRIPTION_TEXT ${SecStartMenu} "$(SecStartMenuDesc)"
  !insertmacro MUI_DESCRIPTION_TEXT ${SecVcRedist} "$(SecVcRedistDesc)"
!insertmacro MUI_FUNCTION_DESCRIPTION_END

Section "Uninstall"
  ; Refuse uninstall if application is still running
  ${If} ${FileExists} "$INSTDIR\bin\${APP_EXE}"
    ClearErrors
    FileOpen $0 "$INSTDIR\bin\${APP_EXE}" a
    ${If} ${Errors}
      MessageBox MB_ICONEXCLAMATION "$(UnCloseRunning)"
      Abort
    ${EndIf}
    FileClose $0
  ${EndIf}

  ; Remove Desktop shortcut (both current user and all-users fallback)
  SetShellVarContext current
  Delete "$DESKTOP\${APP_NAME}.lnk"
  SetShellVarContext all
  Delete "$DESKTOP\${APP_NAME}.lnk"

  ; Remove Start Menu shortcuts
  RMDir /r "$SMPROGRAMS\${APP_NAME}"

  ; Remove only known SmartGCS installation subdirectories (safe even in shared folders!)
  RMDir /r "$INSTDIR\bin"
  RMDir /r "$INSTDIR\lib"
  RMDir /r "$INSTDIR\libexec"
  RMDir /r "$INSTDIR\plugins"
  RMDir /r "$INSTDIR\qml"
  RMDir /r "$INSTDIR\share"
  RMDir /r "$INSTDIR\translations"
  Delete "$INSTDIR\Uninstall.exe"
  ; Non-recursive: only removes $INSTDIR if completely empty
  RMDir "$INSTDIR"

  DeleteRegKey HKLM "${UNINSTALL_REG_KEY}"
  DeleteRegKey HKLM "${APP_REG_KEY}"
SectionEnd
