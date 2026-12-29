#include "AiToolRegistry.h"

#include <QtCore/QJsonDocument>
#include <QtCore/QVariantList>
#include <QtCore/QVariantMap>

#include "AiControlService.h"
#include "AiParameterService.h"
#include "AiTelemetryReader.h"
#include "AiUiChoreographer.h"
#include "AiUiNotifier.h"
#include "Simulation/SimulationManager.h"

AiToolRegistry::AiToolRegistry(AiTelemetryReader *telemetry,
                               AiParameterService *params,
                               AiControlService *control,
                               AiUiNotifier *uiNotifier,
                               AiUiChoreographer *uiChoreographer,
                               QObject *parent)
    : QObject(parent)
    , _telemetry(telemetry)
    , _params(params)
    , _control(control)
    , _uiNotifier(uiNotifier)
    , _uiChoreographer(uiChoreographer)
{
}

void AiToolRegistry::setSafetyMode(const QString &mode)
{
    if (mode == QLatin1String("readonly")
        || mode == QLatin1String("confirm_write")
        || mode == QLatin1String("auto")
        || mode == QLatin1String("unrestricted")) {
        _safetyMode = mode;
    }
}

QJsonObject AiToolRegistry::_makeOpenAiTool(const QString &name,
                                            const QString &description,
                                            const QJsonObject &properties,
                                            const QStringList &required)
{
    QJsonObject paramsSchema{
        {QStringLiteral("type"), QStringLiteral("object")},
        {QStringLiteral("properties"), properties},
    };
    if (!required.isEmpty()) {
        paramsSchema.insert(QStringLiteral("required"), QJsonArray::fromStringList(required));
    }
    return QJsonObject{
        {QStringLiteral("type"), QStringLiteral("function")},
        {QStringLiteral("function"), QJsonObject{
            {QStringLiteral("name"), name},
            {QStringLiteral("description"), description},
            {QStringLiteral("parameters"), paramsSchema},
        }},
    };
}

QString AiToolRegistry::_toJsonString(const QJsonObject &obj)
{
    return QString::fromUtf8(QJsonDocument(obj).toJson(QJsonDocument::Compact));
}

QJsonArray AiToolRegistry::openAiToolsSchema() const
{
    auto prop = [](const QString &type, const QString &desc) {
        return QJsonObject{{QStringLiteral("type"), type}, {QStringLiteral("description"), desc}};
    };

    return QJsonArray{
        _makeOpenAiTool(QStringLiteral("get_gcs_status"),
                        QStringLiteral("Get active vehicle connection, armed state, flight mode, home/current GPS, prearm error, and parameter readiness."),
                        QJsonObject{}),
        _makeOpenAiTool(QStringLiteral("get_telemetry"),
                        QStringLiteral("Read real-time telemetry FactGroups (e.g. gps, battery, vibration, estimatorStatus, localPosition, wind, vehicle)."),
                        QJsonObject{
                            {QStringLiteral("groups"), QJsonObject{
                                {QStringLiteral("type"), QStringLiteral("array")},
                                {QStringLiteral("items"), QJsonObject{{QStringLiteral("type"), QStringLiteral("string")}}},
                                {QStringLiteral("description"), QStringLiteral("Optional list of FactGroup names. Omit to read all groups.")},
                            }},
                            {QStringLiteral("include_metadata"), prop(QStringLiteral("boolean"), QStringLiteral("Include rawValue and field descriptions."))},
                        }),
        _makeOpenAiTool(QStringLiteral("get_alerts"),
                        QStringLiteral("Get recent MAVLink STATUSTEXT alerts, prearm errors, and severity counts."),
                        QJsonObject{
                            {QStringLiteral("limit"), prop(QStringLiteral("integer"), QStringLiteral("Max entries to return (1-200)."))},
                            {QStringLiteral("severity_min"), prop(QStringLiteral("string"), QStringLiteral("Minimum severity: emergency, alert, critical, error, warning, notice, info, debug."))},
                        }),
        _makeOpenAiTool(QStringLiteral("get_mission"),
                        QStringLiteral("Get current mission items and active waypoint index."),
                        QJsonObject{}),
        _makeOpenAiTool(QStringLiteral("get_gimbal_status"),
                        QStringLiteral("Get FlightControl, MAVLink telemetry and status."),
                        QJsonObject{}),
        _makeOpenAiTool(QStringLiteral("list_parameters"),
                        QStringLiteral("Search, filter, and paginate all vehicle parameters."),
                        QJsonObject{
                            {QStringLiteral("query"), prop(QStringLiteral("string"), QStringLiteral("Case-insensitive substring matched against name, group, or description."))},
                            {QStringLiteral("group"), prop(QStringLiteral("string"), QStringLiteral("Filter by parameter group name."))},
                            {QStringLiteral("component_id"), prop(QStringLiteral("integer"), QStringLiteral("Filter by MAVLink component ID (-1 for all)."))},
                            {QStringLiteral("changed_only"), prop(QStringLiteral("boolean"), QStringLiteral("If true, only return parameters differing from default."))},
                            {QStringLiteral("limit"), prop(QStringLiteral("integer"), QStringLiteral("Page size (1-200, default 50)."))},
                            {QStringLiteral("offset"), prop(QStringLiteral("integer"), QStringLiteral("Pagination offset (default 0)."))},
                        }),
        _makeOpenAiTool(QStringLiteral("get_parameter_detail"),
                        QStringLiteral("Get full metadata (min/max/enums/descriptions/reboot flag) and edit history for one parameter."),
                        QJsonObject{
                            {QStringLiteral("name"), prop(QStringLiteral("string"), QStringLiteral("Exact parameter name, e.g. MPC_XY_VEL_MAX."))},
                            {QStringLiteral("component_id"), prop(QStringLiteral("integer"), QStringLiteral("Optional component ID."))},
                        },
                        {QStringLiteral("name")}),
        _makeOpenAiTool(QStringLiteral("set_parameter"),
                        QStringLiteral("Validate and modify a vehicle parameter. In confirm_write safety mode, queues an operator approval card in the AI sidebar."),
                        QJsonObject{
                            {QStringLiteral("name"), prop(QStringLiteral("string"), QStringLiteral("Exact parameter name."))},
                            {QStringLiteral("value"), QJsonObject{
                                {QStringLiteral("description"), QStringLiteral("New value (number, string, or boolean; enum labels also accepted).")},
                            }},
                            {QStringLiteral("component_id"), prop(QStringLiteral("integer"), QStringLiteral("Optional component ID."))},
                            {QStringLiteral("reason"), prop(QStringLiteral("string"), QStringLiteral("Short explanation shown to the operator and logged in history."))},
                        },
                        {QStringLiteral("name"), QStringLiteral("value")}),
        _makeOpenAiTool(QStringLiteral("refresh_parameters"),
                        QStringLiteral("Request parameter refresh from the vehicle for one parameter or all parameters."),
                        QJsonObject{
                            {QStringLiteral("name"), prop(QStringLiteral("string"), QStringLiteral("Optional parameter name. Omit to refresh all."))},
                            {QStringLiteral("component_id"), prop(QStringLiteral("integer"), QStringLiteral("Optional component ID."))},
                        }),
        _makeOpenAiTool(QStringLiteral("set_flight_mode"),
                        QStringLiteral("Switch active vehicle flight mode (respects safety mode)."),
                        QJsonObject{
                            {QStringLiteral("mode"), prop(QStringLiteral("string"), QStringLiteral("Target flight mode name from get_gcs_status.flightModes."))},
                            {QStringLiteral("reason"), prop(QStringLiteral("string"), QStringLiteral("Reason shown to operator."))},
                        },
                        {QStringLiteral("mode")}),
        _makeOpenAiTool(QStringLiteral("arm_disarm"),
                        QStringLiteral("Arm or disarm the active vehicle (respects safety mode)."),
                        QJsonObject{
                            {QStringLiteral("arm"), prop(QStringLiteral("boolean"), QStringLiteral("true to arm, false to disarm."))},
                            {QStringLiteral("force"), prop(QStringLiteral("boolean"), QStringLiteral("Force arm/disarm flag."))},
                            {QStringLiteral("reason"), prop(QStringLiteral("string"), QStringLiteral("Reason shown to operator."))},
                        },
                        {QStringLiteral("arm")}),
        _makeOpenAiTool(QStringLiteral("flight_command"),
                        QStringLiteral("Execute a guided flight action: takeoff, land, rtl, pause, change_altitude, goto, cancel_goto."),
                        QJsonObject{
                            {QStringLiteral("action"), prop(QStringLiteral("string"), QStringLiteral("One of: takeoff, land, rtl, pause, change_altitude, goto, cancel_goto."))},
                            {QStringLiteral("params"), prop(QStringLiteral("object"), QStringLiteral("Action parameters (e.g. {altitude:10}, {target_alt_rel:10} or {delta_alt:-5} for change_altitude, {lat,lon,altAmsl} for goto, {smart:false} for rtl)."))},
                            {QStringLiteral("reason"), prop(QStringLiteral("string"), QStringLiteral("Reason shown to operator."))},
                        },
                        {QStringLiteral("action")}),
        _makeOpenAiTool(QStringLiteral("gimbal_control"),
                        QStringLiteral("Control MAVLink gimbal or Yunzhuo C10 pod (open/close/center/photo/record_start/record_stop/look_at/pitch_step/yaw_step/zoom_step)."),
                        QJsonObject{
                            {QStringLiteral("target"), prop(QStringLiteral("string"), QStringLiteral("'c10' or 'mavlink'."))},
                            {QStringLiteral("action"), prop(QStringLiteral("string"), QStringLiteral("Action name."))},
                            {QStringLiteral("params"), prop(QStringLiteral("object"), QStringLiteral("Optional parameters (e.g. {nx, ny} or {direction: 1})."))},
                        },
                        {QStringLiteral("target"), QStringLiteral("action")}),
        _makeOpenAiTool(QStringLiteral("notify_operator"),
                        QStringLiteral("Send an AI diagnostic notification and optionally speak it aloud via GCS TTS."),
                        QJsonObject{
                            {QStringLiteral("title"), prop(QStringLiteral("string"), QStringLiteral("Short card title."))},
                            {QStringLiteral("message"), prop(QStringLiteral("string"), QStringLiteral("Detailed message shown to the operator."))},
                            {QStringLiteral("level"), prop(QStringLiteral("string"), QStringLiteral("info, warning, or critical."))},
                            {QStringLiteral("speak"), prop(QStringLiteral("boolean"), QStringLiteral("Speak message via GCS TTS if true."))},
                        },
                        {QStringLiteral("message")}),
        _makeOpenAiTool(QStringLiteral("propose_action"),
                        QStringLiteral("Post an advisory recommendation card in the AI sidebar for the operator to acknowledge or dismiss."),
                        QJsonObject{
                            {QStringLiteral("title"), prop(QStringLiteral("string"), QStringLiteral("Proposal title."))},
                            {QStringLiteral("description"), prop(QStringLiteral("string"), QStringLiteral("Detailed rationale and impact."))},
                            {QStringLiteral("action_type"), prop(QStringLiteral("string"), QStringLiteral("Category label, e.g. advisory, param_review."))},
                            {QStringLiteral("payload"), prop(QStringLiteral("object"), QStringLiteral("Optional structured metadata."))},
                        },
                        {QStringLiteral("title"), QStringLiteral("description")}),
        _makeOpenAiTool(QStringLiteral("get_pending_actions"),
                        QStringLiteral("Inspect operator approval status for queued write/control actions or proposals."),
                        QJsonObject{
                            {QStringLiteral("approval_id"), prop(QStringLiteral("string"), QStringLiteral("Optional approvalId to filter."))},
                        }),
        _makeOpenAiTool(QStringLiteral("navigate_gcs_ui"),
                        QStringLiteral("Switch the SmartGCS window directly to a real settings page, map/TianDiTu key input, communication links, AI/STT/MCP settings, or parameter editor row and highlight it (read-only safe, no fake cursor)."),
                        QJsonObject{
                            {QStringLiteral("target"), prop(QStringLiteral("string"), QStringLiteral("Semantic target such as 'tianditu', 'maps', 'comm', 'ai', 'mcp', 'general', 'telemetry', 'video', 'rtk', 'gnss', 'plan', 'fly', 'analyze', or a parameter name like 'BAT_LOW_THR'."))},
                            {QStringLiteral("query"), prop(QStringLiteral("string"), QStringLiteral("Optional search text (e.g. parameter name) when opening the parameter editor."))},
                            {QStringLiteral("reason"), prop(QStringLiteral("string"), QStringLiteral("Short Chinese caption shown on the floating highlight pill."))},
                        },
                        {QStringLiteral("target")}),
        _makeOpenAiTool(QStringLiteral("set_simulation_mode"),
                        QStringLiteral("Enable or disable SmartGCS built-in PX4 2D-pointer Simulation Mode. Strictly mutually exclusive with real vehicles (refuses if a real vehicle is armed)."),
                        QJsonObject{
                            {QStringLiteral("enabled"), prop(QStringLiteral("boolean"), QStringLiteral("True to enter PX4 simulation mode, false to exit."))},
                            {QStringLiteral("lat"), prop(QStringLiteral("number"), QStringLiteral("Optional Home latitude for the simulated drone."))},
                            {QStringLiteral("lon"), prop(QStringLiteral("number"), QStringLiteral("Optional Home longitude for the simulated drone."))},
                            {QStringLiteral("alt"), prop(QStringLiteral("number"), QStringLiteral("Optional Home AMSL altitude in meters."))},
                        },
                        {QStringLiteral("enabled")}),
        _makeOpenAiTool(QStringLiteral("simulation_control"),
                        QStringLiteral("Control SmartGCS PX4 Simulation Mode flight: start_mission, pause, resume, rtl, land, reset, set_speed, or query status."),
                        QJsonObject{
                            {QStringLiteral("action"), prop(QStringLiteral("string"), QStringLiteral("One of: status, start_mission, pause, resume, rtl, land, reset, set_speed."))},
                            {QStringLiteral("time_scale"), prop(QStringLiteral("number"), QStringLiteral("Simulation playback speed multiplier (1, 2, 5, or 10) when action is set_speed."))},
                        },
                        {QStringLiteral("action")}),
    };
}

QVariantList AiToolRegistry::toolCatalog()
{
    auto item = [](const QString &name, const QString &category, const QString &desc, bool mutating) {
        return QVariantMap{
            {QStringLiteral("name"), name},
            {QStringLiteral("category"), category},
            {QStringLiteral("description"), desc},
            {QStringLiteral("mutating"), mutating},
        };
    };

    return QVariantList{
        item(QStringLiteral("get_gcs_status"), QStringLiteral("状态观测"), QStringLiteral("读取连接状态、飞行模式、解锁状态、位置、起飞前告警与参数就绪状态"), false),
        item(QStringLiteral("get_telemetry"), QStringLiteral("状态观测"), QStringLiteral("读取实时遥测 FactGroup（GPS、电池、振动、估计器、风速等）"), false),
        item(QStringLiteral("get_alerts"), QStringLiteral("状态观测"), QStringLiteral("读取飞控 STATUSTEXT 告警历史与严重程度"), false),
        item(QStringLiteral("get_mission"), QStringLiteral("状态观测"), QStringLiteral("读取当前航线任务与活动航点"), false),
        item(QStringLiteral("get_gimbal_status"), QStringLiteral("状态观测"), QStringLiteral("读取飞控、MAVLink 云台与图传转发状态"), false),
        item(QStringLiteral("list_parameters"), QStringLiteral("参数管理"), QStringLiteral("搜索、过滤、分页浏览全部飞控参数"), false),
        item(QStringLiteral("get_parameter_detail"), QStringLiteral("参数管理"), QStringLiteral("读取单个参数完整元数据、范围、枚举与修改历史"), false),
        item(QStringLiteral("refresh_parameters"), QStringLiteral("参数管理"), QStringLiteral("向飞控请求刷新指定或全部参数"), false),
        item(QStringLiteral("set_parameter"), QStringLiteral("参数管理"), QStringLiteral("校验并修改飞控参数（受安全策略保护）"), true),
        item(QStringLiteral("set_flight_mode"), QStringLiteral("飞行控制"), QStringLiteral("切换无人机飞行模式（受安全策略保护）"), true),
        item(QStringLiteral("arm_disarm"), QStringLiteral("飞行控制"), QStringLiteral("解锁或上锁无人机（受安全策略保护）"), true),
        item(QStringLiteral("flight_command"), QStringLiteral("飞行控制"), QStringLiteral("执行起飞、降落、返航、悬停、指点飞行等指令"), true),
        item(QStringLiteral("gimbal_control"), QStringLiteral("云台吊舱"), QStringLiteral("控制 MAVLink 云台或MAVLink 云台（回中/拍照/录像/转向/变焦）"), true),
        item(QStringLiteral("notify_operator"), QStringLiteral("界面交互"), QStringLiteral("发送诊断提醒并可选 TTS 语音播报"), false),
        item(QStringLiteral("propose_action"), QStringLiteral("界面交互"), QStringLiteral("在侧边栏推送待飞手确认的操作建议卡片"), false),
        item(QStringLiteral("get_pending_actions"), QStringLiteral("界面交互"), QStringLiteral("查询待确认操作队列的处理状态"), false),
        item(QStringLiteral("navigate_gcs_ui"), QStringLiteral("界面交互"), QStringLiteral("直接跳转到地面站对应设置页或参数行并高亮定位（无光标页面联动）"), false),
        item(QStringLiteral("set_simulation_mode"), QStringLiteral("仿真演练"), QStringLiteral("开启或退出内置 PX4 2D 指针仿真模式（与真机严格互斥）"), false),
        item(QStringLiteral("simulation_control"), QStringLiteral("仿真演练"), QStringLiteral("控制仿真航线飞行、暂停、返航、降落、复位与 1x–10x 倍速"), false),
    };
}

void AiToolRegistry::executeTool(const QString &name, const QJsonObject &args, ToolCallback done)
{
    auto ok = [done](const QJsonObject &data) {
        done(true, _toJsonString(data));
    };
    auto fail = [done](const QString &message) {
        done(false, _toJsonString(QJsonObject{{QStringLiteral("error"), message}}));
    };

    if (name == QLatin1String("get_gcs_status")) {
        QJsonObject status = _telemetry ? _telemetry->gcsStatus() : QJsonObject{};
        status.insert(QStringLiteral("aiSafetyMode"), _safetyMode);
        if (_simManager) {
            status.insert(QStringLiteral("simulationActive"), _simManager->active());
            status.insert(QStringLiteral("simulationPhase"), _simManager->phase());
            status.insert(QStringLiteral("simulationTimeScale"), _simManager->timeScale());
        }
        ok(status);
        return;
    }

    if (name == QLatin1String("set_simulation_mode")) {
        if (!_simManager) {
            fail(QStringLiteral("SimulationManager unavailable"));
            return;
        }
        const bool enabled = args.value(QStringLiteral("enabled")).toBool();
        if (!enabled) {
            _simManager->stopSimulation();
            ok(QJsonObject{{QStringLiteral("active"), false}, {QStringLiteral("phase"), QStringLiteral("off")}});
            return;
        }
        const double lat = args.value(QStringLiteral("lat")).toDouble(0.0);
        const double lon = args.value(QStringLiteral("lon")).toDouble(0.0);
        const double alt = args.value(QStringLiteral("alt")).toDouble(20.0);
        if (!_simManager->startSimulation(lat, lon, alt)) {
            fail(_simManager->lastError().isEmpty() ? QStringLiteral("Failed to enter simulation mode") : _simManager->lastError());
            return;
        }
        ok(QJsonObject{
            {QStringLiteral("active"), _simManager->active()},
            {QStringLiteral("phase"), _simManager->phase()},
            {QStringLiteral("statusText"), _simManager->statusText()},
        });
        return;
    }

    if (name == QLatin1String("simulation_control")) {
        if (!_simManager) {
            fail(QStringLiteral("SimulationManager unavailable"));
            return;
        }
        const QString action = args.value(QStringLiteral("action")).toString().trimmed().toLower();
        if (action == QLatin1String("status")) {
            ok(QJsonObject{
                {QStringLiteral("active"), _simManager->active()},
                {QStringLiteral("phase"), _simManager->phase()},
                {QStringLiteral("currentSeq"), _simManager->currentSeq()},
                {QStringLiteral("totalItems"), _simManager->totalItems()},
                {QStringLiteral("timeScale"), _simManager->timeScale()},
                {QStringLiteral("speedMs"), _simManager->speedMs()},
                {QStringLiteral("relAltM"), _simManager->relAltM()},
                {QStringLiteral("statusText"), _simManager->statusText()},
            });
            return;
        }
        if (!_simManager->active()) {
            fail(QStringLiteral("Simulation mode is not active. Call set_simulation_mode(enabled=true) first."));
            return;
        }
        if (action == QLatin1String("start_mission")) {
            if (!_simManager->startMission()) {
                fail(_simManager->lastError().isEmpty() ? QStringLiteral("No mission uploaded to simulation vehicle") : _simManager->lastError());
                return;
            }
        } else if (action == QLatin1String("pause")) {
            _simManager->pause();
        } else if (action == QLatin1String("resume")) {
            _simManager->resume();
        } else if (action == QLatin1String("rtl")) {
            _simManager->returnToLaunch();
        } else if (action == QLatin1String("land")) {
            _simManager->land();
        } else if (action == QLatin1String("reset")) {
            _simManager->resetToHome();
        } else if (action == QLatin1String("set_speed")) {
            _simManager->setTimeScale(args.value(QStringLiteral("time_scale")).toDouble(1.0));
        } else {
            fail(QStringLiteral("Unknown simulation_control action: %1").arg(action));
            return;
        }
        ok(QJsonObject{
            {QStringLiteral("active"), _simManager->active()},
            {QStringLiteral("action"), action},
            {QStringLiteral("phase"), _simManager->phase()},
            {QStringLiteral("timeScale"), _simManager->timeScale()},
            {QStringLiteral("statusText"), _simManager->statusText()},
        });
        return;
    }

    if (name == QLatin1String("get_telemetry")) {
        QStringList groups;
        const QJsonArray arr = args.value(QStringLiteral("groups")).toArray();
        for (const QJsonValue &v : arr) {
            if (v.isString() && !v.toString().trimmed().isEmpty()) {
                groups.append(v.toString().trimmed());
            }
        }
        const bool includeMeta = args.value(QStringLiteral("include_metadata")).toBool(false);
        ok(_telemetry ? _telemetry->telemetry(groups, includeMeta) : QJsonObject{});
        return;
    }

    if (name == QLatin1String("get_alerts")) {
        const int limit = args.value(QStringLiteral("limit")).toInt(50);
        const QString sev = args.value(QStringLiteral("severity_min")).toString(QStringLiteral("debug"));
        ok(_telemetry ? _telemetry->alerts(limit, sev) : QJsonObject{});
        return;
    }

    if (name == QLatin1String("get_mission")) {
        ok(_telemetry ? _telemetry->mission() : QJsonObject{});
        return;
    }

    if (name == QLatin1String("get_gimbal_status")) {
        ok(_telemetry ? _telemetry->gimbalStatus() : QJsonObject{});
        return;
    }

    if (name == QLatin1String("list_parameters")) {
        const QString query = args.value(QStringLiteral("query")).toString();
        const QString group = args.value(QStringLiteral("group")).toString();
        const int cid = args.value(QStringLiteral("component_id")).toInt(-1);
        const bool changedOnly = args.value(QStringLiteral("changed_only")).toBool(false);
        const int limit = args.value(QStringLiteral("limit")).toInt(50);
        const int offset = args.value(QStringLiteral("offset")).toInt(0);
        ok(_params ? _params->listParameters(query, group, cid, changedOnly, limit, offset) : QJsonObject{});
        return;
    }

    if (name == QLatin1String("get_parameter_detail")) {
        const QString paramName = args.value(QStringLiteral("name")).toString().trimmed();
        const int cid = args.value(QStringLiteral("component_id")).toInt(-1);
        if (paramName.isEmpty()) {
            fail(QStringLiteral("Missing required argument: name"));
            return;
        }
        const QJsonObject res = _params ? _params->getParameterDetail(paramName, cid) : QJsonObject{};
        if (res.contains(QStringLiteral("error"))) {
            fail(res.value(QStringLiteral("error")).toString());
        } else {
            ok(res);
        }
        return;
    }

    if (name == QLatin1String("refresh_parameters")) {
        const QString paramName = args.value(QStringLiteral("name")).toString().trimmed();
        const int cid = args.value(QStringLiteral("component_id")).toInt(-1);
        const QJsonObject res = _params ? _params->refreshParameters(paramName, cid) : QJsonObject{};
        if (res.contains(QStringLiteral("error"))) {
            fail(res.value(QStringLiteral("error")).toString());
        } else {
            ok(res);
        }
        return;
    }

    if (name == QLatin1String("notify_operator")) {
        const QString title = args.value(QStringLiteral("title")).toString(QStringLiteral("AI 助手"));
        const QString msg = args.value(QStringLiteral("message")).toString();
        const QString level = args.value(QStringLiteral("level")).toString(QStringLiteral("info"));
        const bool speak = args.value(QStringLiteral("speak")).toBool(false);
        if (msg.trimmed().isEmpty()) {
            fail(QStringLiteral("Missing required argument: message"));
            return;
        }
        ok(_uiNotifier ? _uiNotifier->notifyOperator(title, msg, level, speak) : QJsonObject{});
        return;
    }

    if (name == QLatin1String("propose_action")) {
        const QString title = args.value(QStringLiteral("title")).toString();
        const QString desc = args.value(QStringLiteral("description")).toString();
        const QString actionType = args.value(QStringLiteral("action_type")).toString(QStringLiteral("advisory"));
        const QJsonObject payload = args.value(QStringLiteral("payload")).toObject();
        if (title.trimmed().isEmpty() || desc.trimmed().isEmpty()) {
            fail(QStringLiteral("Missing required arguments: title and description"));
            return;
        }
        ok(_uiNotifier ? _uiNotifier->enqueueApproval(title, desc, actionType, payload, nullptr) : QJsonObject{});
        return;
    }

    if (name == QLatin1String("get_pending_actions")) {
        const QString approvalId = args.value(QStringLiteral("approval_id")).toString().trimmed();
        ok(_uiNotifier ? _uiNotifier->approvalsSnapshot(approvalId) : QJsonObject{});
        return;
    }

    if (name == QLatin1String("navigate_gcs_ui")) {
        const QString target = args.value(QStringLiteral("target")).toString().trimmed();
        const QString query = args.value(QStringLiteral("query")).toString().trimmed();
        const QString reason = args.value(QStringLiteral("reason")).toString().trimmed();
        if (target.isEmpty()) {
            fail(QStringLiteral("Missing required argument: target"));
            return;
        }
        if (!_uiChoreographer) {
            fail(QStringLiteral("UI choreographer is unavailable"));
            return;
        }
        const QVariantMap res = _uiChoreographer->navigateTo(target, query, reason);
        ok(QJsonObject::fromVariantMap(res));
        return;
    }

    // Mutating / control tools check safetyMode
    if (_safetyMode == QLatin1String("readonly")) {
        if (name == QLatin1String("set_parameter") && _uiChoreographer) {
            const QString paramName = args.value(QStringLiteral("name")).toString().trimmed();
            if (!paramName.isEmpty()) {
                QJsonObject preview;
                QString dummyErr;
                QVariant dummyVal;
                if (_params) {
                    _params->validateWrite(paramName, args.value(QStringLiteral("value")), args.value(QStringLiteral("component_id")).toInt(-1), &dummyErr, &dummyVal, &preview, true);
                }
                const QString oldDisp = preview.value(QStringLiteral("oldDisplay")).toString(QStringLiteral("-"));
                _uiChoreographer->beginParameterFlow(paramName, oldDisp, args.value(QStringLiteral("value")).toVariant().toString(), QStringLiteral("readonly"));
            }
        }
        fail(QStringLiteral("AI assistant is in 'readonly' safety mode. Navigated to the target for inspection; use notify_operator or propose_action instead."));
        return;
    }

    if (name == QLatin1String("set_parameter")) {
        const QString paramName = args.value(QStringLiteral("name")).toString().trimmed();
        const QJsonValue val = args.value(QStringLiteral("value"));
        const int cid = args.value(QStringLiteral("component_id")).toInt(-1);
        const QString reason = args.value(QStringLiteral("reason")).toString();
        if (paramName.isEmpty() || !args.contains(QStringLiteral("value"))) {
            fail(QStringLiteral("Missing required arguments: name and value"));
            return;
        }
        QString err;
        QVariant coerced;
        QJsonObject preview;
        const bool skipRangeCheck = (_safetyMode == QLatin1String("unrestricted"));
        if (!_params || !_params->validateWrite(paramName, val, cid, &err, &coerced, &preview, skipRangeCheck)) {
            fail(err.isEmpty() ? QStringLiteral("Parameter validation failed") : err);
            return;
        }

        const QString oldDisplay = preview.value(QStringLiteral("oldDisplay")).toString();
        const QString newDisplay = val.toVariant().toString();
        const QVariant oldRaw = preview.value(QStringLiteral("oldValue")).toVariant();
        const int resolvedCid = preview.value(QStringLiteral("componentId")).toInt(cid);

        if (_safetyMode == QLatin1String("confirm_write") && _uiNotifier) {
            const QString desc = QStringLiteral("%1: %2 -> %3%4")
                .arg(paramName,
                     oldDisplay,
                     newDisplay,
                     reason.isEmpty() ? QString() : QStringLiteral(" (%1)").arg(reason));
            QJsonObject payload{
                {QStringLiteral("name"), paramName},
                {QStringLiteral("componentId"), cid},
                {QStringLiteral("reason"), reason},
                {QStringLiteral("preview"), preview},
            };
            AiParameterService *paramSvc = _params;
            AiUiChoreographer *choreo = _uiChoreographer;
            _uiNotifier->enqueueApprovalAndWait(
                QStringLiteral("修改参数 %1").arg(paramName),
                desc,
                QStringLiteral("set_parameter"),
                payload,
                [paramSvc, choreo, paramName, coerced, cid, resolvedCid, oldDisplay, oldRaw, newDisplay, reason](const QJsonObject &,
                                                            std::function<void(bool, const QJsonObject &, const QString &)> finish) {
                    paramSvc->setParameterAsync(paramName, coerced, cid, reason,
                                                [choreo, finish, paramName, resolvedCid, oldDisplay, oldRaw, newDisplay](bool success, const QJsonObject &res, const QString &writeErr) {
                                                    if (choreo) {
                                                        choreo->completeParameterFlow(paramName, oldDisplay, newDisplay, resolvedCid, oldRaw, success, writeErr);
                                                    }
                                                    finish(success, res, writeErr);
                                                });
                },
                55000,
                [ok, fail](bool success, const QJsonObject &res, const QString &waitErr) {
                    if (success) ok(res);
                    else fail(waitErr);
                });
            if (_uiChoreographer) {
                const QJsonObject snap = _uiNotifier->approvalsSnapshot();
                const QJsonArray items = snap.value(QStringLiteral("items")).toArray();
                const QString latestId = items.isEmpty() ? QString() : items.first().toObject().value(QStringLiteral("approvalId")).toString();
                _uiChoreographer->beginParameterFlow(paramName, oldDisplay, newDisplay, QStringLiteral("confirm"), latestId, resolvedCid, oldRaw, reason);
            }
            return;
        }

        if (_uiChoreographer) {
            _uiChoreographer->beginParameterFlow(paramName, oldDisplay, newDisplay, QStringLiteral("navigating"), QString(), resolvedCid, oldRaw, reason);
        }
        AiUiChoreographer *choreo = _uiChoreographer;
        _params->setParameterAsync(paramName, coerced, cid, reason, [choreo, paramName, oldDisplay, newDisplay, resolvedCid, oldRaw, ok, fail](bool success, const QJsonObject &res, const QString &writeErr) {
            if (choreo) {
                choreo->completeParameterFlow(paramName, oldDisplay, newDisplay, resolvedCid, oldRaw, success, writeErr);
            }
            if (success) ok(res);
            else fail(writeErr);
        });
        return;
    }

    if (name == QLatin1String("set_flight_mode")) {
        const QString mode = args.value(QStringLiteral("mode")).toString().trimmed();
        const QString reason = args.value(QStringLiteral("reason")).toString();
        if (mode.isEmpty()) {
            fail(QStringLiteral("Missing required argument: mode"));
            return;
        }
        if (_safetyMode == QLatin1String("confirm_write") && _uiNotifier) {
            AiControlService *ctrl = _control;
            const QString desc = reason.isEmpty()
                ? QStringLiteral("切换飞行模式为 %1").arg(mode)
                : QStringLiteral("切换飞行模式为 %1（%2）").arg(mode, reason);
            _uiNotifier->enqueueApprovalAndWait(
                QStringLiteral("切换模式: %1").arg(mode),
                desc,
                QStringLiteral("set_flight_mode"),
                args,
                [ctrl, mode](const QJsonObject &, std::function<void(bool, const QJsonObject &, const QString &)> finish) {
                    QJsonObject res;
                    QString err;
                    const bool success = ctrl && ctrl->setFlightMode(mode, &res, &err);
                    finish(success, res, err);
                },
                55000,
                [ok, fail](bool success, const QJsonObject &res, const QString &waitErr) {
                    if (success) ok(res);
                    else fail(waitErr);
                });
            return;
        }
        QJsonObject res;
        QString err;
        if (_control && _control->setFlightMode(mode, &res, &err)) ok(res);
        else fail(err);
        return;
    }

    if (name == QLatin1String("arm_disarm")) {
        if (!args.contains(QStringLiteral("arm"))) {
            fail(QStringLiteral("Missing required argument: arm"));
            return;
        }
        const bool arm = args.value(QStringLiteral("arm")).toBool();
        const bool force = args.value(QStringLiteral("force")).toBool(false);
        const QString reason = args.value(QStringLiteral("reason")).toString();
        if (_safetyMode == QLatin1String("confirm_write") && _uiNotifier) {
            AiControlService *ctrl = _control;
            const QString title = arm ? QStringLiteral("解锁无人机") : QStringLiteral("上锁无人机");
            const QString desc = reason.isEmpty() ? title : QStringLiteral("%1（%2）").arg(title, reason);
            _uiNotifier->enqueueApprovalAndWait(
                title,
                desc,
                QStringLiteral("arm_disarm"),
                args,
                [ctrl, arm, force](const QJsonObject &, std::function<void(bool, const QJsonObject &, const QString &)> finish) {
                    QJsonObject res;
                    QString err;
                    const bool success = ctrl && ctrl->armDisarm(arm, force, &res, &err);
                    finish(success, res, err);
                },
                55000,
                [ok, fail](bool success, const QJsonObject &res, const QString &waitErr) {
                    if (success) ok(res);
                    else fail(waitErr);
                });
            return;
        }
        QJsonObject res;
        QString err;
        if (_control && _control->armDisarm(arm, force, &res, &err)) ok(res);
        else fail(err);
        return;
    }

    if (name == QLatin1String("flight_command")) {
        const QString action = args.value(QStringLiteral("action")).toString().trimmed();
        const QJsonObject actionParams = args.value(QStringLiteral("params")).toObject();
        const QString reason = args.value(QStringLiteral("reason")).toString();
        if (action.isEmpty()) {
            fail(QStringLiteral("Missing required argument: action"));
            return;
        }
        if (_safetyMode == QLatin1String("confirm_write") && _uiNotifier) {
            AiControlService *ctrl = _control;
            const QString desc = reason.isEmpty()
                ? QStringLiteral("执行飞行指令: %1").arg(action)
                : QStringLiteral("执行飞行指令: %1（%2）").arg(action, reason);
            _uiNotifier->enqueueApprovalAndWait(
                QStringLiteral("飞行指令: %1").arg(action),
                desc,
                QStringLiteral("flight_command"),
                args,
                [ctrl, action, actionParams](const QJsonObject &, std::function<void(bool, const QJsonObject &, const QString &)> finish) {
                    QJsonObject res;
                    QString err;
                    const bool success = ctrl && ctrl->flightCommand(action, actionParams, &res, &err);
                    finish(success, res, err);
                },
                55000,
                [ok, fail](bool success, const QJsonObject &res, const QString &waitErr) {
                    if (success) ok(res);
                    else fail(waitErr);
                });
            return;
        }
        QJsonObject res;
        QString err;
        if (_control && _control->flightCommand(action, actionParams, &res, &err)) ok(res);
        else fail(err);
        return;
    }

    if (name == QLatin1String("gimbal_control")) {
        const QString target = args.value(QStringLiteral("target")).toString(QStringLiteral("c10"));
        const QString action = args.value(QStringLiteral("action")).toString();
        const QJsonObject actionParams = args.value(QStringLiteral("params")).toObject();
        QJsonObject res;
        QString err;
        if (_control && _control->gimbalControl(target, action, actionParams, &res, &err)) ok(res);
        else fail(err);
        return;
    }

    fail(QStringLiteral("Unknown tool: %1").arg(name));
}



