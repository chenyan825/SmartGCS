# ============================================================================
# SmartGCS AI MCP Extension
# ============================================================================

message(STATUS "SmartGCS: Adding AI MCP Extension")

set(CUSTOM_QML_FILES
    "${CMAKE_CURRENT_SOURCE_DIR}/src/FlyViewCustomLayer.qml"
    "${CMAKE_CURRENT_SOURCE_DIR}/res/UI/AppSettings/McpSettings.qml"
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/McpAssistantOverlay.qml"
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/AiChatSidebar.qml"
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/AiQuickBar.qml"
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/AiUiSpotlightOverlay.qml"
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/SimControlPill.qml"
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/MarkdownRenderer.js"
    "${CMAKE_CURRENT_SOURCE_DIR}/res/UI/AppSettings/AiSettings.qml"
)

set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/src/FlyViewCustomLayer.qml"
    PROPERTIES
        QT_RESOURCE_ALIAS "QGroundControl/FlyView/FlyViewCustomLayer.qml"
)
set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/res/UI/AppSettings/McpSettings.qml"
    PROPERTIES
        QT_RESOURCE_ALIAS "QGroundControl/AppSettings/McpSettings.qml"
)
set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/McpAssistantOverlay.qml"
    PROPERTIES QT_RESOURCE_ALIAS "QGroundControl/Controls/McpAssistantOverlay.qml"
)
set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/AiChatSidebar.qml"
    PROPERTIES QT_RESOURCE_ALIAS "QGroundControl/Controls/AiChatSidebar.qml"
)
set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/AiQuickBar.qml"
    PROPERTIES QT_RESOURCE_ALIAS "QGroundControl/Controls/AiQuickBar.qml"
)
set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/AiUiSpotlightOverlay.qml"
    PROPERTIES QT_RESOURCE_ALIAS "QGroundControl/Controls/AiUiSpotlightOverlay.qml"
)
set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/SimControlPill.qml"
    PROPERTIES QT_RESOURCE_ALIAS "QGroundControl/Controls/SimControlPill.qml"
)
set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/res/Controls/MarkdownRenderer.js"
    PROPERTIES QT_RESOURCE_ALIAS "QGroundControl/Controls/MarkdownRenderer.js"
)
set_source_files_properties(
    "${CMAKE_CURRENT_SOURCE_DIR}/res/UI/AppSettings/AiSettings.qml"
    PROPERTIES QT_RESOURCE_ALIAS "QGroundControl/AppSettings/AiSettings.qml"
)

qt_add_resources(
    ${CMAKE_PROJECT_NAME} custom_mcp_qml
    PREFIX "/Custom/qml"
    FILES
        ${CUSTOM_QML_FILES}
)

qt_add_resources(
    ${CMAKE_PROJECT_NAME} custom_mcp_skills
    PREFIX "/Custom/skills"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/skills"
    FILES
        "${CMAKE_CURRENT_SOURCE_DIR}/skills/smartgcs/SKILL.md"
)

set(CUSTOM_SOURCES
    ${CMAKE_CURRENT_SOURCE_DIR}/src/SmartGCSPlugin.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/SmartGCSPlugin.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/SmartGCSAiSettings.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/SmartGCSAiSettings.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpBridgeManager.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpBridgeManager.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpControlService.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpControlService.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpHttpServer.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpHttpServer.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpParameterService.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpParameterService.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpProtocolRouter.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpProtocolRouter.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpSettings.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpSettings.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpTelemetryReader.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpTelemetryReader.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpUiAutomation.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpUiAutomation.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpUiNotifier.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge/McpUiNotifier.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiChatManager.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiChatManager.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiControlService.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiControlService.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiMessageModel.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiMessageModel.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiParameterService.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiParameterService.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiTelemetryReader.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiTelemetryReader.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiToolRegistry.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiToolRegistry.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiUiNotifier.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiUiNotifier.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiUiChoreographer.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/AiUiChoreographer.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/VoiceInputManager.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant/VoiceInputManager.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Simulation/SimulationManager.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Simulation/SimulationManager.h
    PARENT_SCOPE
)

set(CUSTOM_LIBRARIES
    Qt6::HttpServer
    Qt6::Multimedia
    $<$<PLATFORM_ID:Windows>:crypt32>
    PARENT_SCOPE
)

set(CUSTOM_INCLUDE_DIRECTORIES
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AiAssistant
    ${CMAKE_CURRENT_SOURCE_DIR}/src/McpBridge
    PARENT_SCOPE
)

set(CUSTOM_DEFINITIONS
    QGC_CUSTOM_BUILD CUSTOMHEADER="SmartGCSPlugin.h" CUSTOMCLASS=SmartGCSPlugin
    PARENT_SCOPE
)

set(CUSTOM_QT_COMPONENTS
    Core
    HttpServer
    Multimedia
    Network
    Positioning
    Quick
    PARENT_SCOPE
)

