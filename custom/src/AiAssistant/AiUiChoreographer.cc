#include "AiUiChoreographer.h"

#include <QtCore/QRegularExpression>

#include "AiParameterService.h"
#include "AiUiNotifier.h"
#include "QGCLoggingCategory.h"

QGC_LOGGING_CATEGORY(AiUiChoreographerLog, "AiAssistant.UiChoreographer")

AiUiChoreographer::AiUiChoreographer(AiParameterService *params,
                                     AiUiNotifier *uiNotifier,
                                     QObject *parent)
    : QObject(parent)
    , _params(params)
    , _uiNotifier(uiNotifier)
{
    if (_uiNotifier) {
        connect(_uiNotifier, &AiUiNotifier::approvalFinished,
                this, [this](const QString &id, const QString &status, const QString &title, const QString &detail) {
                    if (id != _approvalId) {
                        return;
                    }
                    if (status == QLatin1String("approved")) {
                        _phase = QStringLiteral("applied");
                        _title = title.isEmpty() ? _title : title;
                        _detail = detail.isEmpty() ? QStringLiteral("已写入并回读确认") : detail;
                        _approvalId.clear();
                        ++_highlightSeq;
                        emit stateChanged();
                    } else if (status == QLatin1String("rejected")) {
                        _phase = QStringLiteral("idle");
                        _active = false;
                        _approvalId.clear();
                        _canUndo = false;
                        emit stateChanged();
                    } else if (status == QLatin1String("failed")) {
                        _phase = QStringLiteral("error");
                        _detail = detail.isEmpty() ? QStringLiteral("写入失败") : detail;
                        _approvalId.clear();
                        emit stateChanged();
                    }
                });
    }
}

QString AiUiChoreographer::_viewDisplayName(const QString &view)
{
    if (view == QLatin1String("fly")) return QStringLiteral("飞行视图");
    if (view == QLatin1String("plan")) return QStringLiteral("规划视图");
    if (view == QLatin1String("analyze")) return QStringLiteral("分析工具");
    if (view == QLatin1String("configure")) return QStringLiteral("载具配置");
    if (view == QLatin1String("settings")) return QStringLiteral("应用程序设置");
    return QStringLiteral("上一视图");
}

void AiUiChoreographer::recordCurrentView(const QString &view)
{
    const QString v = view.trimmed().toLower();
    if (!v.isEmpty() && v != _currentView) {
        _currentView = v;
    }
}

void AiUiChoreographer::_captureReturnViewIfNeeded(const QString &targetView)
{
    if (!_currentView.isEmpty() && _currentView != targetView) {
        _returnView = _currentView;
        _returnLabel = QStringLiteral("返回%1").arg(_viewDisplayName(_returnView));
    }
}

QVariantMap AiUiChoreographer::resolveTarget(const QString &target, const QString &query) const
{
    const QString raw = target.trimmed();
    const QString lower = raw.toLower();
    const QString q = query.trimmed();

    auto make = [](const QString &kind,
                   const QString &key,
                   const QString &search,
                   const QString &objName,
                   const QString &label,
                   const QString &subAction = QString()) {
        return QVariantMap{
            {QStringLiteral("ok"), true},
            {QStringLiteral("pageKind"), kind},
            {QStringLiteral("pageKey"), key},
            {QStringLiteral("searchQuery"), search},
            {QStringLiteral("targetObjectName"), objName},
            {QStringLiteral("label"), label},
            {QStringLiteral("subAction"), subAction},
        };
    };

    // Dedicated TianDiTu map key flow
    if (lower.contains(QLatin1String("tianditu")) || raw.contains(QStringLiteral("天地图"))) {
        return make(QStringLiteral("settings"), QStringLiteral("Maps"), QString(),
                    QStringLiteral("mapSettings_tiandituKey"), QStringLiteral("设置 · 天地图密钥"),
                    QStringLiteral("selectTianDiTu"));
    }
    if (lower == QLatin1String("maps") || lower == QLatin1String("map") || raw.contains(QStringLiteral("地图"))) {
        return make(QStringLiteral("settings"), QStringLiteral("Maps"), QString(),
                    QStringLiteral("settingsPage_Maps"), QStringLiteral("设置 · 地图"));
    }
    if (lower.contains(QLatin1String("comm")) || lower.contains(QLatin1String("link"))
        || raw.contains(QStringLiteral("通信")) || raw.contains(QStringLiteral("链路"))) {
        return make(QStringLiteral("settings"), QStringLiteral("Comm Links"), QString(),
                    QStringLiteral("settingsPage_CommLinks"), QStringLiteral("设置 · 通信链路"));
    }
    if (lower == QLatin1String("mcp") || lower.contains(QLatin1String("ai mcp")) || raw.contains(QStringLiteral("外部代理"))) {
        return make(QStringLiteral("settings"), QStringLiteral("AI MCP"), QString(),
                    QString(), QStringLiteral("设置 · AI MCP"));
    }
    if (lower == QLatin1String("ai") || lower.contains(QLatin1String("stt")) || lower.contains(QLatin1String("voice"))
        || lower.contains(QLatin1String("assistant")) || raw.contains(QStringLiteral("语音")) || raw.contains(QStringLiteral("ai 助手"))) {
        return make(QStringLiteral("settings"), QStringLiteral("AI 助手"), QString(),
                    QString(), QStringLiteral("设置 · AI 助手"));
    }
    if (lower == QLatin1String("general") || raw.contains(QStringLiteral("通用")) || raw.contains(QStringLiteral("语言"))) {
        return make(QStringLiteral("settings"), QStringLiteral("General"), QString(),
                    QStringLiteral("settingsPage_General"), QStringLiteral("设置 · 通用"));
    }
    if (lower == QLatin1String("flyview") || lower == QLatin1String("fly_view") || raw.contains(QStringLiteral("飞行视图"))) {
        return make(QStringLiteral("settings"), QStringLiteral("Fly View"), QString(),
                    QStringLiteral("settingsPage_FlyView"), QStringLiteral("设置 · 飞行视图"));
    }
    if (lower == QLatin1String("planview") || lower == QLatin1String("plan_view") || raw.contains(QStringLiteral("计划视图")) || raw.contains(QStringLiteral("规划视图"))) {
        return make(QStringLiteral("settings"), QStringLiteral("Plan View"), QString(),
                    QStringLiteral("settingsPage_PlanView"), QStringLiteral("设置 · 规划视图"));
    }
    if (lower.contains(QLatin1String("telemetry")) || lower.contains(QLatin1String("mavlink")) || raw.contains(QStringLiteral("遥测"))) {
        return make(QStringLiteral("settings"), QStringLiteral("Telemetry"), QString(),
                    QStringLiteral("settingsPage_Telemetry"), QStringLiteral("设置 · 遥测"));
    }
    if (lower.contains(QLatin1String("video")) || raw.contains(QStringLiteral("视频"))) {
        return make(QStringLiteral("settings"), QStringLiteral("Video"), QString(),
                    QStringLiteral("settingsPage_Video"), QStringLiteral("设置 · 视频"));
    }
    if (lower.contains(QLatin1String("rtk"))) {
        return make(QStringLiteral("settings"), QStringLiteral("RTK Corrections"), QString(),
                    QStringLiteral("settingsPage_RTKCorrections"), QStringLiteral("设置 · RTK 差分校正"));
    }
    if (lower.contains(QLatin1String("gnss")) || lower.contains(QLatin1String("gps"))) {
        return make(QStringLiteral("settings"), QStringLiteral("GNSS Receiver"), QString(),
                    QStringLiteral("settingsPage_GNSSReceiver"), QStringLiteral("设置 · GNSS 接收机"));
    }
    if (lower.contains(QLatin1String("remoteid")) || lower.contains(QLatin1String("remote id")) || raw.contains(QStringLiteral("远程识别"))) {
        return make(QStringLiteral("settings"), QStringLiteral("Remote ID"), QString(),
                    QStringLiteral("settingsPage_RemoteID"), QStringLiteral("设置 · 远程识别"));
    }
    if (lower == QLatin1String("help") || raw.contains(QStringLiteral("帮助"))) {
        return make(QStringLiteral("settings"), QStringLiteral("Help"), QString(),
                    QString(), QStringLiteral("设置 · 帮助"));
    }
    if (lower == QLatin1String("plan") || raw.contains(QStringLiteral("航线")) || raw.contains(QStringLiteral("规划"))) {
        return make(QStringLiteral("plan"), QString(), QString(), QString(), QStringLiteral("规划视图"));
    }
    if (lower == QLatin1String("fly") || raw.contains(QStringLiteral("飞行"))) {
        return make(QStringLiteral("fly"), QString(), QString(), QString(), QStringLiteral("飞行视图"));
    }
    if (lower == QLatin1String("analyze") || raw.contains(QStringLiteral("分析")) || raw.contains(QStringLiteral("日志"))) {
        return make(QStringLiteral("analyze"), QString(), QString(), QString(), QStringLiteral("分析工具"));
    }

    // Parameter fallback: explicit "param:<NAME>", "parameters", or uppercase PX4/APM param pattern
    static const QRegularExpression paramPattern(QStringLiteral("\\A[A-Z][A-Z0-9_]{2,}\\z"));
    if (lower.startsWith(QLatin1String("param:"))) {
        const QString p = raw.mid(6).trimmed();
        return make(QStringLiteral("config_params"), QString(), p,
                    p.isEmpty() ? QString() : QStringLiteral("parameterRow_%1").arg(p),
                    p.isEmpty() ? QStringLiteral("参数编辑器") : QStringLiteral("参数 · %1").arg(p));
    }
    if (lower.contains(QLatin1String("param")) || raw.contains(QStringLiteral("参数")) || paramPattern.match(raw).hasMatch()) {
        const QString search = !q.isEmpty() ? q : (paramPattern.match(raw).hasMatch() ? raw : QString());
        return make(QStringLiteral("config_params"), QString(), search,
                    search.isEmpty() ? QString() : QStringLiteral("parameterRow_%1").arg(search),
                    search.isEmpty() ? QStringLiteral("载具配置 · 参数") : QStringLiteral("参数 · %1").arg(search));
    }

    // Default: open Settings search
    return make(QStringLiteral("settings"), QStringLiteral("General"), raw,
                QStringLiteral("settings_searchField"), QStringLiteral("设置 · 搜索 %1").arg(raw));
}

void AiUiChoreographer::_emitStep(const QString &pageKind,
                                  const QString &pageKey,
                                  const QString &searchQuery,
                                  const QString &targetObjectName,
                                  const QString &subAction)
{
    _pageKind = pageKind;
    _pageKey = pageKey;
    _searchQuery = searchQuery;
    _targetObjectName = targetObjectName;
    ++_highlightSeq;

    QVariantMap step{
        {QStringLiteral("pageKind"), pageKind},
        {QStringLiteral("pageKey"), pageKey},
        {QStringLiteral("searchQuery"), searchQuery},
        {QStringLiteral("targetObjectName"), targetObjectName},
        {QStringLiteral("subAction"), subAction},
        {QStringLiteral("seq"), _highlightSeq},
    };
    emit navigationRequested(step);
    emit stateChanged();
}

QVariantMap AiUiChoreographer::navigateTo(const QString &target,
                                          const QString &query,
                                          const QString &reason)
{
    const QVariantMap resolved = resolveTarget(target, query);
    const QString kind = resolved.value(QStringLiteral("pageKind")).toString();
    const QString key = resolved.value(QStringLiteral("pageKey")).toString();
    const QString search = resolved.value(QStringLiteral("searchQuery")).toString();
    const QString obj = resolved.value(QStringLiteral("targetObjectName")).toString();
    const QString label = resolved.value(QStringLiteral("label")).toString();
    const QString subAction = resolved.value(QStringLiteral("subAction")).toString();

    const QString targetView = (kind == QLatin1String("settings")) ? QStringLiteral("settings")
                             : (kind == QLatin1String("config_params")) ? QStringLiteral("configure")
                             : kind;
    _captureReturnViewIfNeeded(targetView);

    _active = true;
    _phase = QStringLiteral("highlighted");
    _targetId = target.trimmed();
    _title = label;
    _detail = reason.trimmed().isEmpty() ? QStringLiteral("已自动定位至此位置") : reason.trimmed();
    _approvalId.clear();
    _canUndo = false;

    qCInfo(AiUiChoreographerLog) << "Navigate UI:" << kind << key << search << obj;
    _emitStep(kind, key, search, obj, subAction);

    return QVariantMap{
        {QStringLiteral("ok"), true},
        {QStringLiteral("navigatedTo"), label},
        {QStringLiteral("pageKind"), kind},
        {QStringLiteral("pageKey"), key},
        {QStringLiteral("searchQuery"), search},
    };
}

void AiUiChoreographer::beginParameterFlow(const QString &paramName,
                                           const QString &oldDisplay,
                                           const QString &newDisplay,
                                           const QString &phase,
                                           const QString &approvalId,
                                           int componentId,
                                           const QVariant &oldRawValue,
                                           const QString &reason)
{
    _captureReturnViewIfNeeded(QStringLiteral("configure"));

    _active = true;
    _phase = phase;
    _targetId = QStringLiteral("param:%1").arg(paramName);
    _approvalId = approvalId;

    if (phase == QLatin1String("readonly")) {
        _title = QStringLiteral("参数 %1").arg(paramName);
        _detail = QStringLiteral("当前值 %1（只读模式，未修改）").arg(oldDisplay);
        _canUndo = false;
    } else if (phase == QLatin1String("confirm")) {
        _title = QStringLiteral("修改参数 %1").arg(paramName);
        _detail = QStringLiteral("%1 → %2%3").arg(oldDisplay, newDisplay,
                                                  reason.isEmpty() ? QString() : QStringLiteral(" · %1").arg(reason));
        _canUndo = true;
        _undoParamName = paramName;
        _undoComponentId = componentId;
        _undoOldValue = oldRawValue;
        _undoLabel = QStringLiteral("撤销");
    } else {
        _title = QStringLiteral("正在修改 %1").arg(paramName);
        _detail = QStringLiteral("%1 → %2").arg(oldDisplay, newDisplay);
        _canUndo = false;
    }

    _emitStep(QStringLiteral("config_params"),
              QString(),
              paramName,
              QStringLiteral("parameterRow_%1").arg(paramName));
}

void AiUiChoreographer::completeParameterFlow(const QString &paramName,
                                              const QString &oldDisplay,
                                              const QString &newDisplay,
                                              int componentId,
                                              const QVariant &oldRawValue,
                                              bool ok,
                                              const QString &errorMsg)
{
    _active = true;
    _targetId = QStringLiteral("param:%1").arg(paramName);
    _approvalId.clear();

    if (ok) {
        _phase = QStringLiteral("applied");
        _title = QStringLiteral("已修改 %1").arg(paramName);
        _detail = QStringLiteral("%1 → %2").arg(oldDisplay, newDisplay);
        _canUndo = oldRawValue.isValid();
        _undoParamName = paramName;
        _undoComponentId = componentId;
        _undoOldValue = oldRawValue;
        _undoLabel = QStringLiteral("撤销");
    } else {
        _phase = QStringLiteral("error");
        _title = QStringLiteral("修改失败 · %1").arg(paramName);
        _detail = errorMsg.isEmpty() ? QStringLiteral("飞控拒绝或超时") : errorMsg;
        _canUndo = false;
    }
    ++_highlightSeq;
    emit stateChanged();
}

void AiUiChoreographer::confirmActiveApproval()
{
    if (!_approvalId.isEmpty() && _uiNotifier) {
        _uiNotifier->approveAction(_approvalId);
    }
}

void AiUiChoreographer::cancelActiveApproval()
{
    if (!_approvalId.isEmpty() && _uiNotifier) {
        _uiNotifier->rejectAction(_approvalId, QStringLiteral("Operator cancelled on target overlay"));
    } else {
        dismiss();
    }
}

void AiUiChoreographer::undoLastChange()
{
    if (!_canUndo || !_params || _undoParamName.isEmpty() || !_undoOldValue.isValid()) {
        return;
    }
    const QString name = _undoParamName;
    const QVariant oldVal = _undoOldValue;
    const int cid = _undoComponentId;
    _canUndo = false;
    _phase = QStringLiteral("navigating");
    _title = QStringLiteral("正在撤销 %1").arg(name);
    _detail = QStringLiteral("恢复为 %1").arg(oldVal.toString());
    emit stateChanged();

    _params->setParameterAsync(name, oldVal, cid, QStringLiteral("AI 撤销恢复"),
                               [this, name, oldVal](bool ok, const QJsonObject &, const QString &err) {
                                   _active = true;
                                   _phase = ok ? QStringLiteral("highlighted") : QStringLiteral("error");
                                   _title = ok ? QStringLiteral("已撤销 %1").arg(name) : QStringLiteral("撤销失败 · %1").arg(name);
                                   _detail = ok ? QStringLiteral("已恢复为 %1").arg(oldVal.toString()) : err;
                                   ++_highlightSeq;
                                   emit stateChanged();
                               });
}

void AiUiChoreographer::returnToPreviousView()
{
    if (_returnView.isEmpty()) {
        dismiss();
        return;
    }
    const QString dest = _returnView;
    _returnView.clear();
    _returnLabel.clear();
    _active = false;
    _phase = QStringLiteral("idle");
    emit returnRequested(dest);
    emit stateChanged();
}

void AiUiChoreographer::dismiss()
{
    _active = false;
    _phase = QStringLiteral("idle");
    _approvalId.clear();
    emit stateChanged();
}
