# ============================================================================
# SmartGCS application branding and AI MCP extension
# ============================================================================

set(QGC_APP_NAME "SmartGCS" CACHE STRING "Application name" FORCE)
set(QGC_APP_DESCRIPTION "Smarter Ground Control Station with AI MCP" CACHE STRING "Application description" FORCE)
set(QGC_APP_COPYRIGHT "Copyright (c) ${_copyright_year} SmartGCS and QGroundControl contributors" CACHE STRING "Copyright notice" FORCE)
set(QGC_ORG_NAME "SmartGCS" CACHE STRING "Organization name" FORCE)
set(QGC_ORG_DOMAIN "github.com" CACHE STRING "Organization domain" FORCE)
set(QGC_PACKAGE_NAME "io.github.gz82570636.smartgcs" CACHE STRING "Package identifier" FORCE)
set(QGC_ANDROID_PACKAGE_NAME "${QGC_PACKAGE_NAME}" CACHE STRING "Android package identifier" FORCE)
set(QGC_MACOS_BUNDLE_ID "${QGC_PACKAGE_NAME}" CACHE STRING "macOS bundle identifier" FORCE)
set(QGC_APP_HOMEPAGE_URL "https://github.com/gz82570636/SmartGCS")

set(_smartgcs_icons "${CMAKE_CURRENT_LIST_DIR}/../res/icons")
set(QGC_APP_LOGO_PATH "${_smartgcs_icons}/SmartGCS.png")
set(QGC_APP_ICON_PATH "${_smartgcs_icons}/SmartGCS.ico")
set(QGC_APP_ICON_PNG_PATH "${_smartgcs_icons}/SmartGCS-256.png")
set(QGC_WINDOWS_ICON_PATH "${QGC_APP_ICON_PATH}" CACHE FILEPATH "Windows application icon" FORCE)
set(QGC_MACOS_ICON_PATH "${_smartgcs_icons}/SmartGCS.icns" CACHE FILEPATH "macOS application icon" FORCE)
set(QGC_APPIMAGE_ICON_256_PATH "${QGC_APP_ICON_PNG_PATH}" CACHE FILEPATH "AppImage 256x256 icon path" FORCE)
set(QGC_APPIMAGE_ICON_SCALABLE_PATH "${_smartgcs_icons}/SmartGCS.svg" CACHE FILEPATH "AppImage SVG icon path" FORCE)
