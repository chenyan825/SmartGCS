#include "McpProtocolRouter.h"

#include <QtCore/QFile>
#include <QtCore/QJsonArray>
#include <QtCore/QJsonDocument>

#include "McpControlService.h"
#include "McpParameterService.h"
#include "McpTelemetryReader.h"
#include "McpUiNotifier.h"

McpProtocolRouter::McpProtocolRouter(McpTelemetryReader *telemetry,
                                     McpParameterService *params,
                                     McpControlService *control,
                                     McpUiNotifier *uiNotifier,
                                     QObject *parent)
    : QObject(parent)
    , _telemetry(telemetry)
    , _params(params)
    , _control(control)
    , _uiNotifier(uiNotifier)
{
}

void McpProtocolRouter::setSafetyMode(const QString &mode)
{
    if (mode == QLatin1String("readonly")
        || mode == QLatin1String("confirm_write")
        || mode == QLatin1String("auto")
        || mode == QLatin1String("unrestricted")) {
        _safetyMode = mode;
    }
}

void McpProtocolRouter::handleMessage(const QJsonObject &request, ResponseCallback respond)
{
    const bool hasId = request.contains(QStringLiteral("id")) && !request.value(QStringLiteral("id")).isNull();
    const QJsonValue id = request.value(QStringLiteral("id"));
    const QString method = request.value(QStringLiteral("method")).toString();
    const QJsonObject params = request.value(QStringLiteral("params")).toObject();

    if (method.isEmpty()) {
        respond(_jsonRpcError(id, -32600, QStringLiteral("Invalid Request: missing method")));
        return;
    }

    if (method == QLatin1String("notifications/initialized") || method.startsWith(QLatin1String("notifications/"))) {
        respond(QJsonObject());
        return;
    }

    if (!hasId) {
        respond(QJsonObject());
        return;
    }

    if (method == QLatin1String("initialize")) {
        respond(_jsonRpcResult(id, _buildInitializeResult()));
        return;
    }

    if (method == QLatin1String("ping")) {
        respond(_jsonRpcResult(id, QJsonObject()));
        return;
    }

    if (method == QLatin1String("resources/list")) {
        respond(_jsonRpcResult(id, _buildResourcesList()));
        return;
    }

    if (method == QLatin1String("resources/read")) {
        const QString uri = params.value(QStringLiteral("uri")).toString();
        QString err;
        const QJsonObject content = _readResource(uri, &err);
        if (!err.isEmpty()) {
            respond(_jsonRpcError(id, -32602, err));
            return;
        }
        respond(_jsonRpcResult(id, content));
        return;
    }

    if (method == QLatin1String("tools/list")) {
        respond(_jsonRpcResult(id, _buildToolsList()));
        return;
    }

    if (method == QLatin1String("tools/call")) {
        const QString toolName = params.value(QStringLiteral("name")).toString();
        const QJsonObject args = params.value(QStringLiteral("arguments")).toObject();
        _callTool(toolName, args, [respond, id](const QJsonObject &result) {
            respond(_jsonRpcResult(id, result));
        });
        return;
    }

    respond(_jsonRpcError(id, -32601, QStringLiteral("Method not found: %1").arg(method)));
}

QString McpProtocolRouter::_skillText()
{
    QFile file(QStringLiteral(":/Custom/skills/smartgcs/SKILL.md"));
    if (!file.open(QIODevice::ReadOnly)) {
        return {};
    }
    return QString::fromUtf8(file.readAll());
}

QJsonObject McpProtocolRouter::_buildInitializeResult() const
{
    QString instructions = QStringLiteral(
        "Connected to SmartGCS. Current safety mode is '%1'; check get_gcs_status for live state. "
        "Read the SmartGCS skill below before using vehicle tools. "
        "It is also available through get_skill or resources/read at smartgcs://skills/smartgcs.\n\n").arg(_safetyMode);
    const QString skill = _skillText();
    instructions += skill.isEmpty()
        ? QStringLiteral("The bundled skill is unavailable. Report this setup error before attempting parameter writes or vehicle control.")
        : skill;

    return QJsonObject{
        {QStringLiteral("protocolVersion"), QStringLiteral("2025-03-26")},
        {QStringLiteral("capabilities"), QJsonObject{
            {QStringLiteral("resources"), QJsonObject{{QStringLiteral("subscribe"), false}, {QStringLiteral("listChanged"), false}}},
            {QStringLiteral("tools"), QJsonObject{{QStringLiteral("listChanged"), false}}},
        }},
        {QStringLiteral("serverInfo"), QJsonObject{
            {QStringLiteral("name"), QStringLiteral("smartgcs-mcp")},
            {QStringLiteral("version"), QStringLiteral("1.0.0")},
        }},
        {QStringLiteral("instructions"), instructions},
    };
}

QJsonObject McpProtocolRouter::_buildResourcesList() const
{
    auto makeRes = [](const QString &uri, const QString &name, const QString &desc) {
        return QJsonObject{
            {QStringLiteral("uri"), uri},
            {QStringLiteral("name"), name},
            {QStringLiteral("description"), desc},
            {QStringLiteral("mimeType"), QStringLiteral("application/json")},
        };
    };

    const QJsonArray resources{
        QJsonObject{
            {QStringLiteral("uri"), QStringLiteral("smartgcs://skills/smartgcs")},
            {QStringLiteral("name"), QStringLiteral("SmartGCS Parameter Tuning Skill")},
            {QStringLiteral("description"), QStringLiteral("Read first: PX4/ArduPilot parameter inspection, troubleshooting, approval, and verification workflow.")},
            {QStringLiteral("mimeType"), QStringLiteral("text/markdown")},
        },
        makeRes(QStringLiteral("smartgcs://vehicle/active/summary"), QStringLiteral("Active Vehicle Summary"),
                QStringLiteral("Connection, flight mode, arm state, position, prearm error, and link health")),
        makeRes(QStringLiteral("smartgcs://vehicle/active/telemetry"), QStringLiteral("Active Vehicle Telemetry"),
                QStringLiteral("All live FactGroups from the active vehicle")),
        makeRes(QStringLiteral("smartgcs://vehicle/active/alerts"), QStringLiteral("Active Vehicle Alerts"),
                QStringLiteral("Prearm errors and MAVLink STATUSTEXT alert history")),
        makeRes(QStringLiteral("smartgcs://vehicle/active/parameters"), QStringLiteral("Active Vehicle Parameters"),
                QStringLiteral("First page summary of vehicle parameters (use list_parameters tool for search/pagination)")),
        makeRes(QStringLiteral("smartgcs://vehicle/active/mission"), QStringLiteral("Active Vehicle Mission"),
                QStringLiteral("Current mission items and active waypoint index")),
        makeRes(QStringLiteral("smartgcs://gimbal/c10/status"), QStringLiteral("Gimbal & C10 Pod Status"),
                QStringLiteral("MAVLink gimbal, Yunzhuo C10 pod telemetry, and camera relay state")),
    };
    return QJsonObject{{QStringLiteral("resources"), resources}};
}

QJsonObject McpProtocolRouter::_readResource(const QString &uri, QString *errorOut) const
{
    const QString resourceUri = uri.startsWith(QLatin1String("qgc://"))
        ? QStringLiteral("smartgcs://") + uri.mid(6) : uri;
    if (resourceUri == QLatin1String("smartgcs://skills/smartgcs")) {
        const QString skill = _skillText();
        if (skill.isEmpty()) {
            if (errorOut) {
                *errorOut = QStringLiteral("Bundled SmartGCS skill is unavailable");
            }
            return {};
        }
        return QJsonObject{{QStringLiteral("contents"), QJsonArray{
            QJsonObject{
                {QStringLiteral("uri"), uri},
                {QStringLiteral("mimeType"), QStringLiteral("text/markdown")},
                {QStringLiteral("text"), skill},
            },
        }}};
    }

    QJsonObject payload;
    if (resourceUri == QLatin1String("smartgcs://vehicle/active/summary")) {
        payload = _telemetry ? _telemetry->gcsStatus() : QJsonObject{};
    } else if (resourceUri == QLatin1String("smartgcs://vehicle/active/telemetry")) {
        payload = _telemetry ? _telemetry->telemetry({}, false) : QJsonObject{};
    } else if (resourceUri == QLatin1String("smartgcs://vehicle/active/alerts")) {
        payload = _telemetry ? _telemetry->alerts(50, QStringLiteral("debug")) : QJsonObject{};
    } else if (resourceUri == QLatin1String("smartgcs://vehicle/active/parameters")) {
        payload = _params ? _params->listParameters({}, {}, -1, false, 100, 0) : QJsonObject{};
    } else if (resourceUri == QLatin1String("smartgcs://vehicle/active/mission")) {
        payload = _telemetry ? _telemetry->mission() : QJsonObject{};
    } else if (resourceUri == QLatin1String("smartgcs://gimbal/c10/status")) {
        payload = _telemetry ? _telemetry->gimbalStatus() : QJsonObject{};
    } else {
        if (errorOut) *errorOut = QStringLiteral("Unknown resource URI: %1").arg(uri);
        return {};
    }

    const QString text = QString::fromUtf8(QJsonDocument(payload).toJson(QJsonDocument::Indented));
    return QJsonObject{
        {QStringLiteral("contents"), QJsonArray{
            QJsonObject{
                {QStringLiteral("uri"), uri},
                {QStringLiteral("mimeType"), QStringLiteral("application/json")},
                {QStringLiteral("text"), text},
            }
        }}
    };
}

QJsonObject McpProtocolRouter::_makeToolDef(const QString &name,
                                            const QString &description,
                                            const QJsonObject &properties,
                                            const QStringList &required)
{
    QJsonObject schema{
        {QStringLiteral("type"), QStringLiteral("object")},
        {QStringLiteral("properties"), properties},
    };
    if (!required.isEmpty()) {
        schema.insert(QStringLiteral("required"), QJsonArray::fromStringList(required));
    }
    return QJsonObject{
        {QStringLiteral("name"), name},
        {QStringLiteral("description"), description},
        {QStringLiteral("inputSchema"), schema},
    };
}

QJsonObject McpProtocolRouter::_buildToolsList() const
{
    auto prop = [](const QString &type, const QString &desc) {
        return QJsonObject{{QStringLiteral("type"), type}, {QStringLiteral("description"), desc}};
    };

    QJsonObject skillTool = _makeToolDef(
        QStringLiteral("get_skill"),
        QStringLiteral("Start here: read the SmartGCS skill before using vehicle tools. Returns the PX4/ArduPilot parameter troubleshooting workflow, approval rules, and verification steps. No vehicle connection required."),
        QJsonObject{});
    skillTool.insert(QStringLiteral("annotations"), QJsonObject{{QStringLiteral("readOnlyHint"), true}});

    const QJsonArray tools{
        skillTool,
        _makeToolDef(QStringLiteral("get_gcs_status"),
                     QStringLiteral("Read get_skill first for the workflow. Get active vehicle connection, armed state, flight mode, home/current GPS, prearm error, and parameter readiness."),
                     QJsonObject{}),
        _makeToolDef(QStringLiteral("get_telemetry"),
                     QStringLiteral("Read real-time telemetry FactGroups (e.g. gps, battery, vibration, estimatorStatus, localPosition, wind, vehicle)."),
                     QJsonObject{
                         {QStringLiteral("groups"), QJsonObject{
                             {QStringLiteral("type"), QStringLiteral("array")},
                             {QStringLiteral("items"), QJsonObject{{QStringLiteral("type"), QStringLiteral("string")}}},
                             {QStringLiteral("description"), QStringLiteral("Optional list of FactGroup names. Omit to read all groups.")},
                         }},
                         {QStringLiteral("include_metadata"), prop(QStringLiteral("boolean"), QStringLiteral("Include rawValue and field descriptions."))},
                     }),
        _makeToolDef(QStringLiteral("get_alerts"),
                     QStringLiteral("Get recent MAVLink STATUSTEXT alerts, prearm errors, and severity counts."),
                     QJsonObject{
                         {QStringLiteral("limit"), prop(QStringLiteral("integer"), QStringLiteral("Max entries to return (1-200)."))},
                         {QStringLiteral("severity_min"), prop(QStringLiteral("string"), QStringLiteral("Minimum severity: emergency, alert, critical, error, warning, notice, info, debug."))},
                     }),
        _makeToolDef(QStringLiteral("get_mission"),
                     QStringLiteral("Get current mission items and active waypoint index."),
                     QJsonObject{}),
        _makeToolDef(QStringLiteral("get_gimbal_status"),
                     QStringLiteral("Get FlightControl, Yunzhuo C10 pod telemetry, and CameraRelay status."),
                     QJsonObject{}),
        _makeToolDef(QStringLiteral("list_parameters"),
                     QStringLiteral("Search, filter, and paginate all vehicle parameters."),
                     QJsonObject{
                         {QStringLiteral("query"), prop(QStringLiteral("string"), QStringLiteral("Case-insensitive substring matched against name, group, or description."))},
                         {QStringLiteral("group"), prop(QStringLiteral("string"), QStringLiteral("Filter by parameter group name."))},
                         {QStringLiteral("component_id"), prop(QStringLiteral("integer"), QStringLiteral("Filter by MAVLink component ID (-1 for all)."))},
                         {QStringLiteral("changed_only"), prop(QStringLiteral("boolean"), QStringLiteral("If true, only return parameters differing from default."))},
                         {QStringLiteral("limit"), prop(QStringLiteral("integer"), QStringLiteral("Page size (1-200, default 50)."))},
                         {QStringLiteral("offset"), prop(QStringLiteral("integer"), QStringLiteral("Pagination offset (default 0)."))},
                     }),
        _makeToolDef(QStringLiteral("get_parameter_detail"),
                     QStringLiteral("Get full metadata (min/max/enums/descriptions/reboot flag) and edit history for one parameter."),
                     QJsonObject{
                         {QStringLiteral("name"), prop(QStringLiteral("string"), QStringLiteral("Exact parameter name, e.g. MPC_XY_VEL_MAX."))},
                         {QStringLiteral("component_id"), prop(QStringLiteral("integer"), QStringLiteral("Optional component ID."))},
                     },
                     {QStringLiteral("name")}),
        _makeToolDef(QStringLiteral("set_parameter"),
                     QStringLiteral("Validate and modify a vehicle parameter. In confirm_write safety mode, queues an operator approval card on the GCS UI."),
                     QJsonObject{
                         {QStringLiteral("name"), prop(QStringLiteral("string"), QStringLiteral("Exact parameter name."))},
                         {QStringLiteral("value"), QJsonObject{
                             {QStringLiteral("description"), QStringLiteral("New value (number, string, or boolean; enum labels also accepted).")},
                             {QStringLiteral("anyOf"), QJsonArray{
                                 QJsonObject{{QStringLiteral("type"), QStringLiteral("number")}},
                                 QJsonObject{{QStringLiteral("type"), QStringLiteral("string")}},
                                 QJsonObject{{QStringLiteral("type"), QStringLiteral("boolean")}},
                             }},
                         }},
                         {QStringLiteral("component_id"), prop(QStringLiteral("integer"), QStringLiteral("Optional component ID."))},
                         {QStringLiteral("reason"), prop(QStringLiteral("string"), QStringLiteral("Short explanation shown to the operator and logged in history."))},
                     },
                     {QStringLiteral("name"), QStringLiteral("value")}),
        _makeToolDef(QStringLiteral("refresh_parameters"),
                     QStringLiteral("Request parameter refresh from the vehicle for one parameter or all parameters."),
                     QJsonObject{
                         {QStringLiteral("name"), prop(QStringLiteral("string"), QStringLiteral("Optional parameter name. Omit to refresh all."))},
                         {QStringLiteral("component_id"), prop(QStringLiteral("integer"), QStringLiteral("Optional component ID."))},
                     }),
        _makeToolDef(QStringLiteral("set_flight_mode"),
                     QStringLiteral("Switch active vehicle flight mode (respects safety mode)."),
                     QJsonObject{
                         {QStringLiteral("mode"), prop(QStringLiteral("string"), QStringLiteral("Target flight mode name from get_gcs_status.flightModes."))},
                         {QStringLiteral("reason"), prop(QStringLiteral("string"), QStringLiteral("Reason shown to operator."))},
                     },
                     {QStringLiteral("mode")}),
        _makeToolDef(QStringLiteral("arm_disarm"),
                     QStringLiteral("Arm or disarm the active vehicle (respects safety mode)."),
                     QJsonObject{
                         {QStringLiteral("arm"), prop(QStringLiteral("boolean"), QStringLiteral("true to arm, false to disarm."))},
                         {QStringLiteral("force"), prop(QStringLiteral("boolean"), QStringLiteral("Force arm/disarm flag."))},
                         {QStringLiteral("reason"), prop(QStringLiteral("string"), QStringLiteral("Reason shown to operator."))},
                     },
                     {QStringLiteral("arm")}),
        _makeToolDef(QStringLiteral("flight_command"),
                     QStringLiteral("Execute a guided flight action: takeoff, land, rtl, pause, goto, cancel_goto."),
                     QJsonObject{
                         {QStringLiteral("action"), prop(QStringLiteral("string"), QStringLiteral("One of: takeoff, land, rtl, pause, goto, cancel_goto."))},
                         {QStringLiteral("params"), prop(QStringLiteral("object"), QStringLiteral("Action parameters (e.g. {altitude:10} or {lat,lon,altAmsl} or {smart:false})."))},
                         {QStringLiteral("reason"), prop(QStringLiteral("string"), QStringLiteral("Reason shown to operator."))},
                     },
                     {QStringLiteral("action")}),
        _makeToolDef(QStringLiteral("gimbal_control"),
                     QStringLiteral("Control MAVLink gimbal or Yunzhuo C10 pod (open/close/center/photo/record_start/record_stop/look_at/pitch_step/yaw_step/zoom_step)."),
                     QJsonObject{
                         {QStringLiteral("target"), prop(QStringLiteral("string"), QStringLiteral("'c10' or 'mavlink'."))},
                         {QStringLiteral("action"), prop(QStringLiteral("string"), QStringLiteral("Action name."))},
                         {QStringLiteral("params"), prop(QStringLiteral("object"), QStringLiteral("Optional parameters (e.g. {nx, ny} or {direction: 1})."))},
                     },
                     {QStringLiteral("target"), QStringLiteral("action")}),
        _makeToolDef(QStringLiteral("notify_operator"),
                     QStringLiteral("Send an AI diagnostic message or response directly to the GCS FlyView UI (and optionally speak via TTS)."),
                     QJsonObject{
                         {QStringLiteral("title"), prop(QStringLiteral("string"), QStringLiteral("Short card title."))},
                         {QStringLiteral("message"), prop(QStringLiteral("string"), QStringLiteral("Detailed message shown to the operator."))},
                         {QStringLiteral("level"), prop(QStringLiteral("string"), QStringLiteral("info, warning, or critical."))},
                         {QStringLiteral("speak"), prop(QStringLiteral("boolean"), QStringLiteral("Speak message via GCS TTS if true."))},
                     },
                     {QStringLiteral("message")}),
        _makeToolDef(QStringLiteral("propose_action"),
                     QStringLiteral("Post an advisory recommendation onto the GCS UI for the operator to acknowledge or dismiss."),
                     QJsonObject{
                         {QStringLiteral("title"), prop(QStringLiteral("string"), QStringLiteral("Proposal title."))},
                         {QStringLiteral("description"), prop(QStringLiteral("string"), QStringLiteral("Detailed rationale and impact."))},
                         {QStringLiteral("action_type"), prop(QStringLiteral("string"), QStringLiteral("Category label, e.g. advisory, param_review."))},
                         {QStringLiteral("payload"), prop(QStringLiteral("object"), QStringLiteral("Optional structured metadata."))},
                     },
                     {QStringLiteral("title"), QStringLiteral("description")}),
        _makeToolDef(QStringLiteral("get_pending_actions"),
                     QStringLiteral("Inspect operator approval status for queued write/control actions or proposals."),
                     QJsonObject{
                         {QStringLiteral("approval_id"), prop(QStringLiteral("string"), QStringLiteral("Optional approvalId to filter."))},
                     }),
    };
    return QJsonObject{{QStringLiteral("tools"), tools}};
}

QJsonObject McpProtocolRouter::_toolSuccess(const QJsonObject &data)
{
    return QJsonObject{
        {QStringLiteral("content"), QJsonArray{
            QJsonObject{
                {QStringLiteral("type"), QStringLiteral("text")},
                {QStringLiteral("text"), QString::fromUtf8(QJsonDocument(data).toJson(QJsonDocument::Indented))},
            }
        }},
        {QStringLiteral("isError"), false},
    };
}

QJsonObject McpProtocolRouter::_toolError(const QString &message)
{
    return QJsonObject{
        {QStringLiteral("content"), QJsonArray{
            QJsonObject{
                {QStringLiteral("type"), QStringLiteral("text")},
                {QStringLiteral("text"), message},
            }
        }},
        {QStringLiteral("isError"), true},
    };
}

void McpProtocolRouter::_callTool(const QString &name,
                                  const QJsonObject &args,
                                  std::function<void(const QJsonObject &result)> done)
{
    if (name == QLatin1String("get_skill")) {
        const QString skill = _skillText();
        if (skill.isEmpty()) {
            done(_toolError(QStringLiteral("Bundled SmartGCS skill is unavailable")));
            return;
        }
        done(QJsonObject{
            {QStringLiteral("content"), QJsonArray{QJsonObject{
                {QStringLiteral("type"), QStringLiteral("text")},
                {QStringLiteral("text"), skill},
            }}},
            {QStringLiteral("isError"), false},
        });
        return;
    }

    if (name == QLatin1String("get_gcs_status")) {
        QJsonObject status = _telemetry ? _telemetry->gcsStatus() : QJsonObject{};
        status.insert(QStringLiteral("mcpSafetyMode"), _safetyMode);
        done(_toolSuccess(status));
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
        done(_toolSuccess(_telemetry ? _telemetry->telemetry(groups, includeMeta) : QJsonObject{}));
        return;
    }

    if (name == QLatin1String("get_alerts")) {
        const int limit = args.value(QStringLiteral("limit")).toInt(50);
        const QString sev = args.value(QStringLiteral("severity_min")).toString(QStringLiteral("debug"));
        done(_toolSuccess(_telemetry ? _telemetry->alerts(limit, sev) : QJsonObject{}));
        return;
    }

    if (name == QLatin1String("get_mission")) {
        done(_toolSuccess(_telemetry ? _telemetry->mission() : QJsonObject{}));
        return;
    }

    if (name == QLatin1String("get_gimbal_status")) {
        done(_toolSuccess(_telemetry ? _telemetry->gimbalStatus() : QJsonObject{}));
        return;
    }

    if (name == QLatin1String("list_parameters")) {
        const QString query = args.value(QStringLiteral("query")).toString();
        const QString group = args.value(QStringLiteral("group")).toString();
        const int cid = args.value(QStringLiteral("component_id")).toInt(-1);
        const bool changedOnly = args.value(QStringLiteral("changed_only")).toBool(false);
        const int limit = args.value(QStringLiteral("limit")).toInt(50);
        const int offset = args.value(QStringLiteral("offset")).toInt(0);
        done(_toolSuccess(_params ? _params->listParameters(query, group, cid, changedOnly, limit, offset) : QJsonObject{}));
        return;
    }

    if (name == QLatin1String("get_parameter_detail")) {
        const QString paramName = args.value(QStringLiteral("name")).toString().trimmed();
        const int cid = args.value(QStringLiteral("component_id")).toInt(-1);
        if (paramName.isEmpty()) {
            done(_toolError(QStringLiteral("Missing required argument: name")));
            return;
        }
        const QJsonObject res = _params ? _params->getParameterDetail(paramName, cid) : QJsonObject{};
        if (res.contains(QStringLiteral("error"))) {
            done(_toolError(res.value(QStringLiteral("error")).toString()));
        } else {
            done(_toolSuccess(res));
        }
        return;
    }

    if (name == QLatin1String("refresh_parameters")) {
        const QString paramName = args.value(QStringLiteral("name")).toString().trimmed();
        const int cid = args.value(QStringLiteral("component_id")).toInt(-1);
        const QJsonObject res = _params ? _params->refreshParameters(paramName, cid) : QJsonObject{};
        if (res.contains(QStringLiteral("error"))) {
            done(_toolError(res.value(QStringLiteral("error")).toString()));
        } else {
            done(_toolSuccess(res));
        }
        return;
    }

    if (name == QLatin1String("notify_operator")) {
        const QString title = args.value(QStringLiteral("title")).toString(QStringLiteral("AI 助手"));
        const QString msg = args.value(QStringLiteral("message")).toString();
        const QString level = args.value(QStringLiteral("level")).toString(QStringLiteral("info"));
        const bool speak = args.value(QStringLiteral("speak")).toBool(false);
        if (msg.trimmed().isEmpty()) {
            done(_toolError(QStringLiteral("Missing required argument: message")));
            return;
        }
        done(_toolSuccess(_uiNotifier ? _uiNotifier->notifyOperator(title, msg, level, speak) : QJsonObject{}));
        return;
    }

    if (name == QLatin1String("propose_action")) {
        const QString title = args.value(QStringLiteral("title")).toString();
        const QString desc = args.value(QStringLiteral("description")).toString();
        const QString actionType = args.value(QStringLiteral("action_type")).toString(QStringLiteral("advisory"));
        const QJsonObject payload = args.value(QStringLiteral("payload")).toObject();
        if (title.trimmed().isEmpty() || desc.trimmed().isEmpty()) {
            done(_toolError(QStringLiteral("Missing required arguments: title and description")));
            return;
        }
        done(_toolSuccess(_uiNotifier
            ? _uiNotifier->enqueueApproval(title, desc, actionType, payload, nullptr)
            : QJsonObject{}));
        return;
    }

    if (name == QLatin1String("get_pending_actions")) {
        const QString approvalId = args.value(QStringLiteral("approval_id")).toString().trimmed();
        done(_toolSuccess(_uiNotifier ? _uiNotifier->approvalsSnapshot(approvalId) : QJsonObject{}));
        return;
    }

    // Mutating / control tools check safetyMode
    if (_safetyMode == QLatin1String("readonly")) {
        done(_toolError(QStringLiteral("MCP is in 'readonly' safety mode. Use notify_operator or propose_action instead.")));
        return;
    }

    if (name == QLatin1String("set_parameter")) {
        const QString paramName = args.value(QStringLiteral("name")).toString().trimmed();
        const QJsonValue val = args.value(QStringLiteral("value"));
        const int cid = args.value(QStringLiteral("component_id")).toInt(-1);
        const QString reason = args.value(QStringLiteral("reason")).toString();
        if (paramName.isEmpty() || !args.contains(QStringLiteral("value"))) {
            done(_toolError(QStringLiteral("Missing required arguments: name and value")));
            return;
        }
        QString err;
        QVariant coerced;
        QJsonObject preview;
        const bool skipRangeCheck = (_safetyMode == QLatin1String("unrestricted"));
        if (!_params || !_params->validateWrite(paramName, val, cid, &err, &coerced, &preview, skipRangeCheck)) {
            done(_toolError(err.isEmpty() ? QStringLiteral("Parameter validation failed") : err));
            return;
        }

        if (_safetyMode == QLatin1String("confirm_write") && _uiNotifier) {
            const QString desc = QStringLiteral("%1: %2 -> %3%4")
                .arg(paramName,
                     preview.value(QStringLiteral("oldDisplay")).toString(),
                     val.toVariant().toString(),
                     reason.isEmpty() ? QString() : QStringLiteral(" (%1)").arg(reason));
            QJsonObject payload{
                {QStringLiteral("name"), paramName},
                {QStringLiteral("componentId"), cid},
                {QStringLiteral("reason"), reason},
                {QStringLiteral("preview"), preview},
            };
            McpParameterService *paramSvc = _params;
            _uiNotifier->enqueueApprovalAndWait(
                QStringLiteral("修改参数 %1").arg(paramName),
                desc,
                QStringLiteral("set_parameter"),
                payload,
                [paramSvc, paramName, coerced, cid, reason](const QJsonObject &,
                                                            std::function<void(bool, const QJsonObject &, const QString &)> finish) {
                    paramSvc->setParameterAsync(paramName, coerced, cid, reason, std::move(finish));
                },
                55000,
                [done](bool ok, const QJsonObject &res, const QString &waitErr) {
                    done(ok ? _toolSuccess(res) : _toolError(waitErr));
                });
            return;
        }

        _params->setParameterAsync(paramName, coerced, cid, reason, [done](bool ok, const QJsonObject &res, const QString &writeErr) {
            done(ok ? _toolSuccess(res) : _toolError(writeErr));
        });
        return;
    }

    if (name == QLatin1String("set_flight_mode")) {
        const QString mode = args.value(QStringLiteral("mode")).toString().trimmed();
        const QString reason = args.value(QStringLiteral("reason")).toString();
        if (mode.isEmpty()) {
            done(_toolError(QStringLiteral("Missing required argument: mode")));
            return;
        }
        if (_safetyMode == QLatin1String("confirm_write") && _uiNotifier) {
            McpControlService *ctrl = _control;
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
                    const bool ok = ctrl && ctrl->setFlightMode(mode, &res, &err);
                    finish(ok, res, err);
                },
                55000,
                [done](bool ok, const QJsonObject &res, const QString &waitErr) {
                    done(ok ? _toolSuccess(res) : _toolError(waitErr));
                });
            return;
        }
        QJsonObject res;
        QString err;
        done((_control && _control->setFlightMode(mode, &res, &err)) ? _toolSuccess(res) : _toolError(err));
        return;
    }

    if (name == QLatin1String("arm_disarm")) {
        if (!args.contains(QStringLiteral("arm"))) {
            done(_toolError(QStringLiteral("Missing required argument: arm")));
            return;
        }
        const bool arm = args.value(QStringLiteral("arm")).toBool();
        const bool force = args.value(QStringLiteral("force")).toBool(false);
        const QString reason = args.value(QStringLiteral("reason")).toString();
        if (_safetyMode == QLatin1String("confirm_write") && _uiNotifier) {
            McpControlService *ctrl = _control;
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
                    const bool ok = ctrl && ctrl->armDisarm(arm, force, &res, &err);
                    finish(ok, res, err);
                },
                55000,
                [done](bool ok, const QJsonObject &res, const QString &waitErr) {
                    done(ok ? _toolSuccess(res) : _toolError(waitErr));
                });
            return;
        }
        QJsonObject res;
        QString err;
        done((_control && _control->armDisarm(arm, force, &res, &err)) ? _toolSuccess(res) : _toolError(err));
        return;
    }

    if (name == QLatin1String("flight_command")) {
        const QString action = args.value(QStringLiteral("action")).toString().trimmed();
        const QJsonObject actionParams = args.value(QStringLiteral("params")).toObject();
        const QString reason = args.value(QStringLiteral("reason")).toString();
        if (action.isEmpty()) {
            done(_toolError(QStringLiteral("Missing required argument: action")));
            return;
        }
        if (_safetyMode == QLatin1String("confirm_write") && _uiNotifier) {
            McpControlService *ctrl = _control;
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
                    const bool ok = ctrl && ctrl->flightCommand(action, actionParams, &res, &err);
                    finish(ok, res, err);
                },
                55000,
                [done](bool ok, const QJsonObject &res, const QString &waitErr) {
                    done(ok ? _toolSuccess(res) : _toolError(waitErr));
                });
            return;
        }
        QJsonObject res;
        QString err;
        done((_control && _control->flightCommand(action, actionParams, &res, &err)) ? _toolSuccess(res) : _toolError(err));
        return;
    }

    if (name == QLatin1String("gimbal_control")) {
        const QString target = args.value(QStringLiteral("target")).toString(QStringLiteral("c10"));
        const QString action = args.value(QStringLiteral("action")).toString();
        const QJsonObject actionParams = args.value(QStringLiteral("params")).toObject();
        QJsonObject res;
        QString err;
        done((_control && _control->gimbalControl(target, action, actionParams, &res, &err)) ? _toolSuccess(res) : _toolError(err));
        return;
    }

    done(_toolError(QStringLiteral("Unknown tool: %1").arg(name)));
}

QJsonObject McpProtocolRouter::_jsonRpcResult(const QJsonValue &id, const QJsonObject &result)
{
    return QJsonObject{
        {QStringLiteral("jsonrpc"), QStringLiteral("2.0")},
        {QStringLiteral("id"), id},
        {QStringLiteral("result"), result},
    };
}

QJsonObject McpProtocolRouter::_jsonRpcError(const QJsonValue &id, int code, const QString &message)
{
    return QJsonObject{
        {QStringLiteral("jsonrpc"), QStringLiteral("2.0")},
        {QStringLiteral("id"), id},
        {QStringLiteral("error"), QJsonObject{
            {QStringLiteral("code"), code},
            {QStringLiteral("message"), message},
        }},
    };
}
