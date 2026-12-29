#include "AiChatManager.h"

#include <QtCore/QDateTime>
#include <QtCore/QDir>
#include <QtCore/QFile>
#include <QtCore/QJsonDocument>
#include <QtCore/QStandardPaths>
#include <QtCore/QUrl>
#include <QtCore/QUuid>
#include <QtGui/QClipboard>
#include <QtGui/QGuiApplication>
#include <QtNetwork/QNetworkReply>
#include <QtNetwork/QNetworkRequest>

#include "AiControlService.h"
#include "AiMessageModel.h"
#include "AiParameterService.h"
#include "AiTelemetryReader.h"
#include "AiToolRegistry.h"
#include "AiUiChoreographer.h"
#include "AiUiNotifier.h"
#include "SmartGCSAiSettings.h"
#include "QGCLoggingCategory.h"

QGC_LOGGING_CATEGORY(AiChatManagerLog, "AiAssistant.ChatManager")

AiChatManager::AiChatManager(SmartGCSAiSettings *settings, QObject *parent)
    : QObject(parent)
    , _settings(settings)
    , _nam(new QNetworkAccessManager(this))
    , _elapsedTimer(new QTimer(this))
    , _streamFlushTimer(new QTimer(this))
    , _messageModel(new AiMessageModel(this))
{
    _streamFlushTimer->setSingleShot(true);
    _streamFlushTimer->setInterval(45);
    connect(_streamFlushTimer, &QTimer::timeout, this, &AiChatManager::_flushStreamToModel);

    _telemetry = new AiTelemetryReader(this);
    _params = new AiParameterService(this);
    _control = new AiControlService(this);
    _uiNotifier = new AiUiNotifier(this);
    _uiChoreographer = new AiUiChoreographer(_params, _uiNotifier, this);
    _toolRegistry = new AiToolRegistry(_telemetry, _params, _control, _uiNotifier, _uiChoreographer, this);

    _elapsedTimer->setInterval(100);
    connect(_elapsedTimer, &QTimer::timeout, this, [this]() {
        if (!_busy) {
            _elapsedTimer->stop();
            return;
        }
        const QString next = _formatDurationMs(_turnTimer.elapsed());
        if (_elapsedText != next) {
            _elapsedText = next;
            emit elapsedChanged();
        }
    });

    connect(_uiNotifier, &AiUiNotifier::pendingApprovalsChanged,
            this, &AiChatManager::pendingApprovalsChanged);

    connect(_uiNotifier, &AiUiNotifier::notificationPosted,
            this, [this](const QString &title, const QString &message, const QString &level) {
                const QString body = title.isEmpty() ? message : QStringLiteral("[%1] %2").arg(title, message);
                _appendUiMessage(QUuid::createUuid().toString(QUuid::WithoutBraces).left(8),
                                 QStringLiteral("notice"),
                                 body,
                                 QString(),
                                 QString(),
                                 QString(),
                                 level);
            });

    if (_settings) {
        connect(_settings, &SmartGCSAiSettings::aiConfigChanged,
                this, &AiChatManager::_syncSettings);
    }

    _syncSettings();
}

AiChatManager::~AiChatManager()
{
    stop();
}

void AiChatManager::startDeferred()
{
    _activated = true;
    _syncSettings();
}

void AiChatManager::setSimulationManager(SimulationManager *simManager)
{
    if (_toolRegistry) {
        _toolRegistry->setSimulationManager(simManager);
    }
}

void AiChatManager::stop()
{
    cancel();
    if (_testReply) {
        _testReply->abort();
        _testReply->deleteLater();
        _testReply = nullptr;
    }
    cancelExplain();
}

void AiChatManager::_syncSettings()
{
    if (!_settings) {
        return;
    }
    if (_toolRegistry) {
        _toolRegistry->setSafetyMode(_settings->aiSafetyMode());
    }
    emit stateChanged();
}

bool AiChatManager::configured() const
{
    if (!_settings) {
        return false;
    }
    const QString base = _settings->aiApiBaseUrl().trimmed();
    const QString model = _settings->aiModel().trimmed();
    if (base.isEmpty() || model.isEmpty()) {
        return false;
    }
    const QString lower = base.toLower();
    const bool isLocal = lower.contains(QLatin1String("127.0.0.1"))
        || lower.contains(QLatin1String("localhost"))
        || lower.contains(QLatin1String("::1"));
    return isLocal || !_settings->aiApiKey().trimmed().isEmpty();
}

void AiChatManager::setSidebarOpen(bool open)
{
    if (_sidebarOpen == open) {
        return;
    }
    _sidebarOpen = open;
    emit sidebarOpenChanged();
}

void AiChatManager::toggleSidebar()
{
    setSidebarOpen(!_sidebarOpen);
}

QObject *AiChatManager::messagesModel() const
{
    return _messageModel;
}

QObject *AiChatManager::uiChoreographer() const
{
    return _uiChoreographer;
}

QVariantList AiChatManager::pendingApprovals() const
{
    return _uiNotifier ? _uiNotifier->pendingApprovals() : QVariantList{};
}

int AiChatManager::pendingCount() const
{
    return _uiNotifier ? _uiNotifier->pendingCount() : 0;
}

QVariantList AiChatManager::toolCatalog() const
{
    return AiToolRegistry::toolCatalog();
}

QString AiChatManager::_chatCompletionsUrl() const
{
    if (!_settings) {
        return {};
    }
    QString url = _settings->aiApiBaseUrl().trimmed();
    while (url.endsWith(QLatin1Char('/'))) {
        url.chop(1);
    }
    if (url.endsWith(QLatin1String("/chat/completions"), Qt::CaseInsensitive)) {
        return url;
    }
    return url + QStringLiteral("/chat/completions");
}

QString AiChatManager::_buildSystemPrompt() const
{
    const QString safety = _settings ? _settings->aiSafetyMode() : QStringLiteral("confirm_write");
    QString prompt = QStringLiteral(
        "你是 SmartGCS 无人机地面站 AI 助手。当前安全策略：`%1`。\n"
        "核心原则（极速执行、极简回复）：\n"
        "1. **直奔工具，少思考不废话**：指令明确时直接调用工具，不要先说「我来帮你查询/执行」，不要做多余分析。\n"
        "2. **一次并行查全**：需要多个信息时同一轮并行调用工具；搜参数用一次关键词和合适 `limit`，不要重复调 `list_parameters`。\n"
        "3. **高度调整**：直接用 `flight_command(action=\"change_altitude\", params={\"target_alt_rel\": 目标相对高度})` 或 `delta_alt`。\n"
        "4. **回复极简**：\n"
        "   - 执行控制指令（解锁、起飞、降落、返航、悬停、切模式、调高、云台等）：**仅输出 1 句结果**（如「已下发起飞至 **10m**。」、「已切换至 **Hold** 模式。」、「已调整目标高度至 **10m**。」），不要画表格、不要列要点、不要反问，除非失败或有告警风险。\n"
        "   - 查询状态/简单问答：用 1–3 行给出关键数据即可。\n"
        "   - 询问参数含义/调参/告警排障时：再适当用简短 Markdown 表格或要点说明（参数名、当前值、默认值/范围、简短含义）。\n"
        "5. **页面直达定位**：用户想找/打开某个设置页（如天地图、通信链路、语音输入、MCP、参数表）或让你去改某项地面站配置时，直接调用 `navigate_gcs_ui` 把地面站界面切到对应位置并高亮。\n"
        "6. 严格基于工具返回的真实数据作答，禁止臆测。").arg(safety);

    if (_settings && !_settings->aiSystemPrompt().trimmed().isEmpty()) {
        prompt += QStringLiteral("\n补充指令：") + _settings->aiSystemPrompt().trimmed();
    }
    return prompt;
}

void AiChatManager::sendMessage(const QString &text)
{
    const QString trimmed = text.trimmed();
    if (trimmed.isEmpty() || _busy) {
        return;
    }

    if (!configured()) {
        _setError(QStringLiteral("请先配置 API 地址、模型名称和 API Key（点击右上角「⚙」或在 设置 → AI 助手 中填写）"));
        return;
    }

    _lastError.clear();
    _toolStepCount = 0;
    _turnToolCallCount = 0;
    _turnTimer.restart();
    _elapsedText = QStringLiteral("0.0s");
    emit elapsedChanged();

    ++_runId;

    _appendUiMessage(QUuid::createUuid().toString(QUuid::WithoutBraces).left(8),
                     QStringLiteral("user"),
                     trimmed);

    _apiMessages.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("user")},
        {QStringLiteral("content"), trimmed},
    });

    // Keep history lean for low-latency commands, trimming strictly at user-turn boundaries
    // so assistant(tool_calls) / tool pairs are never orphaned.
    while (_apiMessages.size() > 24) {
        int nextUserIdx = -1;
        for (int i = 1; i < _apiMessages.size(); ++i) {
            if (_apiMessages.at(i).toObject().value(QStringLiteral("role")).toString() == QLatin1String("user")) {
                nextUserIdx = i;
                break;
            }
        }
        if (nextUserIdx <= 0) {
            break;
        }
        for (int k = 0; k < nextUserIdx; ++k) {
            _apiMessages.removeFirst();
        }
    }

    _setBusy(true, QStringLiteral("正在思考"));
    _elapsedTimer->start();
    _sendLlmRequest();
}

void AiChatManager::_sendLlmRequest()
{
    if (!_settings) {
        _setBusy(false);
        return;
    }

    const QString endpoint = _chatCompletionsUrl();
    const QUrl url(endpoint);
    if (!url.isValid() || (url.scheme() != QLatin1String("http") && url.scheme() != QLatin1String("https"))) {
        _setError(QStringLiteral("API 地址无效：%1").arg(endpoint));
        _setBusy(false);
        return;
    }

    // Reset streaming accumulators for this request
    _sseBuffer.clear();
    _fullRawBuffer.clear();
    _sawSseData = false;
    _streamMsgId.clear();
    _streamContent.clear();
    _streamToolCalls.clear();
    _requestTimer.restart();

    QJsonArray messagesWithSystem;
    messagesWithSystem.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("system")},
        {QStringLiteral("content"), _buildSystemPrompt()},
    });
    for (const QJsonValue &v : _apiMessages) {
        messagesWithSystem.append(v);
    }

    QJsonObject payload{
        {QStringLiteral("model"), _settings->aiModel().trimmed()},
        {QStringLiteral("messages"), messagesWithSystem},
        {QStringLiteral("temperature"), _settings->aiTemperature()},
        {QStringLiteral("stream"), true},
    };

    if (_toolRegistry) {
        const QJsonArray tools = _toolRegistry->openAiToolsSchema();
        if (!tools.isEmpty()) {
            payload.insert(QStringLiteral("tools"), tools);
            payload.insert(QStringLiteral("tool_choice"), QStringLiteral("auto"));
        }
    }

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QByteArrayLiteral("application/json"));
    req.setRawHeader(QByteArrayLiteral("Accept"), QByteArrayLiteral("text/event-stream, application/json"));
    req.setAttribute(QNetworkRequest::Http2AllowedAttribute, true);
    req.setTransferTimeout(90000);
    const QString apiKey = _settings->aiApiKey().trimmed();
    if (!apiKey.isEmpty()) {
        req.setRawHeader(QByteArrayLiteral("Authorization"),
                         QByteArrayLiteral("Bearer ") + apiKey.toUtf8());
    }

    const quint64 expectedRun = _runId;
    const QByteArray body = QJsonDocument(payload).toJson(QJsonDocument::Compact);
    QNetworkReply *reply = _nam->post(req, body);
    _activeReply = reply;

    connect(reply, &QNetworkReply::readyRead, this, [this, reply, expectedRun]() {
        _onStreamReadyRead(reply, expectedRun);
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, expectedRun]() {
        _handleLlmFinished(reply, expectedRun);
    });
}

void AiChatManager::_onStreamReadyRead(QNetworkReply *reply, quint64 runId)
{
    if (runId != _runId || !reply) {
        return;
    }
    const QByteArray chunk = reply->readAll();
    if (chunk.isEmpty()) {
        return;
    }
    if (!_sawSseData && _fullRawBuffer.size() < 262144) {
        _fullRawBuffer.append(chunk);
    }
    _sseBuffer.append(chunk);

    while (true) {
        const qsizetype nl = _sseBuffer.indexOf('\n');
        if (nl < 0) {
            break;
        }
        const QByteArray line = _sseBuffer.left(nl).trimmed();
        _sseBuffer.remove(0, nl + 1);
        if (!line.isEmpty()) {
            _processSseLine(line, runId);
        }
    }
}

void AiChatManager::_processSseLine(const QByteArray &line, quint64 runId)
{
    if (runId != _runId) {
        return;
    }
    if (!line.startsWith("data:")) {
        return;
    }
    const QByteArray data = line.mid(5).trimmed();
    if (data.isEmpty() || data == "[DONE]") {
        return;
    }

    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(data, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        return;
    }

    _sawSseData = true;
    const QJsonObject root = doc.object();
    const QJsonArray choices = root.value(QStringLiteral("choices")).toArray();
    if (choices.isEmpty()) {
        return;
    }
    const QJsonObject delta = choices.first().toObject().value(QStringLiteral("delta")).toObject();

    // Stream text tokens with 45ms coalescing for silky 22fps incremental updates (zero delegate rebuild!)
    const QJsonValue contentVal = delta.value(QStringLiteral("content"));
    if (contentVal.isString()) {
        const QString piece = contentVal.toString();
        if (!piece.isEmpty()) {
            _streamContent.append(piece);
            if (_streamMsgId.isEmpty()) {
                _streamMsgId = QUuid::createUuid().toString(QUuid::WithoutBraces).left(8);
                _appendUiMessage(_streamMsgId,
                                 QStringLiteral("assistant"),
                                 _streamContent,
                                 QString(),
                                 QString(),
                                 QString(),
                                 QStringLiteral("streaming"));
                _statusText = QStringLiteral("正在生成回复");
                emit stateChanged();
            } else if (!_streamFlushTimer->isActive()) {
                _streamFlushTimer->start();
            }
        }
    }

    // Accumulate streamed tool_calls chunks by index
    const QJsonArray tcArr = delta.value(QStringLiteral("tool_calls")).toArray();
    for (const QJsonValue &tcVal : tcArr) {
        const QJsonObject tc = tcVal.toObject();
        const int idx = tc.value(QStringLiteral("index")).toInt(0);
        StreamToolAcc &acc = _streamToolCalls[idx];
        const QString id = tc.value(QStringLiteral("id")).toString();
        if (!id.isEmpty()) {
            acc.id = id;
        }
        const QJsonObject fn = tc.value(QStringLiteral("function")).toObject();
        const QString fnName = fn.value(QStringLiteral("name")).toString();
        if (!fnName.isEmpty()) {
            acc.name.append(fnName);
        }
        const QString fnArgs = fn.value(QStringLiteral("arguments")).toString();
        if (!fnArgs.isEmpty()) {
            acc.arguments.append(fnArgs);
        }
    }
}

void AiChatManager::_handleLlmFinished(QNetworkReply *reply, quint64 runId)
{
    if (_activeReply == reply) {
        _activeReply = nullptr;
    }

    // Flush any remaining bytes
    if (reply) {
        const QByteArray rem = reply->readAll();
        if (!rem.isEmpty()) {
            if (!_sawSseData && _fullRawBuffer.size() < 262144) {
                _fullRawBuffer.append(rem);
            }
            _sseBuffer.append(rem);
        }
    }
    if (!_sseBuffer.trimmed().isEmpty()) {
        _processSseLine(_sseBuffer.trimmed(), runId);
    }
    _sseBuffer.clear();
    _sseBuffer.squeeze();
    const QByteArray rawFallback = _sawSseData ? QByteArray() : _fullRawBuffer;
    _fullRawBuffer.clear();
    _fullRawBuffer.squeeze();

    const int httpStatus = reply ? reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() : 0;
    const QNetworkReply::NetworkError netErr = reply ? reply->error() : QNetworkReply::UnknownNetworkError;
    const QString netErrStr = reply ? reply->errorString() : QStringLiteral("Unknown error");
    if (reply) {
        reply->deleteLater();
    }

    if (runId != _runId) {
        return;
    }

    if (netErr != QNetworkReply::NoError) {
        QString detail = netErrStr;
        const QJsonDocument errDoc = QJsonDocument::fromJson(rawFallback);
        if (errDoc.isObject()) {
            const QJsonObject errObj = errDoc.object().value(QStringLiteral("error")).toObject();
            if (!errObj.value(QStringLiteral("message")).toString().isEmpty()) {
                detail = errObj.value(QStringLiteral("message")).toString();
            }
        }
        if (httpStatus > 0) {
            _setError(QStringLiteral("API 请求失败 (HTTP %1)：%2").arg(httpStatus).arg(detail));
        } else {
            _setError(QStringLiteral("网络请求失败：%1").arg(detail));
        }
        _setBusy(false);
        return;
    }

    if (_sawSseData) {
        QJsonArray toolCalls;
        for (auto it = _streamToolCalls.cbegin(); it != _streamToolCalls.cend(); ++it) {
            const StreamToolAcc &acc = it.value();
            toolCalls.append(QJsonObject{
                {QStringLiteral("id"), acc.id.isEmpty() ? QUuid::createUuid().toString(QUuid::WithoutBraces).left(12) : acc.id},
                {QStringLiteral("type"), QStringLiteral("function")},
                {QStringLiteral("function"), QJsonObject{
                    {QStringLiteral("name"), acc.name},
                    {QStringLiteral("arguments"), acc.arguments},
                }},
            });
        }
        const QJsonValue contentVal = _streamContent.isEmpty() ? QJsonValue(QJsonValue::Null) : QJsonValue(_streamContent);
        _finalizeResponse(_streamContent.trimmed(), toolCalls, contentVal, runId);
        return;
    }

    // Fallback for non-SSE JSON responses
    QJsonParseError parseErr;
    const QJsonDocument doc = QJsonDocument::fromJson(rawFallback, &parseErr);
    if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
        _setError(QStringLiteral("API 响应解析失败：%1").arg(parseErr.errorString()));
        _setBusy(false);
        return;
    }

    const QJsonArray choices = doc.object().value(QStringLiteral("choices")).toArray();
    if (choices.isEmpty()) {
        _setError(QStringLiteral("API 未返回有效 choices 内容"));
        _setBusy(false);
        return;
    }

    const QJsonObject message = choices.first().toObject().value(QStringLiteral("message")).toObject();
    const QJsonArray toolCalls = message.value(QStringLiteral("tool_calls")).toArray();
    const QJsonValue contentVal = message.value(QStringLiteral("content"));
    const QString assistantText = contentVal.isString() ? contentVal.toString().trimmed() : QString();
    _finalizeResponse(assistantText, toolCalls, contentVal, runId);
}

void AiChatManager::_flushStreamToModel()
{
    if (!_streamMsgId.isEmpty() && _messageModel) {
        _messageModel->updateStreamingMessage(_streamMsgId, _streamContent, QStringLiteral("streaming"), {}, -1);
    }
}

void AiChatManager::_finalizeResponse(const QString &assistantText,
                                      const QJsonArray &toolCalls,
                                      const QJsonValue &rawContentVal,
                                      quint64 runId)
{
    if (_streamFlushTimer && _streamFlushTimer->isActive()) {
        _streamFlushTimer->stop();
    }
    if (!toolCalls.isEmpty()) {
        QJsonObject assistantMsg{
            {QStringLiteral("role"), QStringLiteral("assistant")},
            {QStringLiteral("tool_calls"), toolCalls},
        };
        assistantMsg.insert(QStringLiteral("content"), rawContentVal.isString() ? rawContentVal : QJsonValue(QJsonValue::Null));
        _apiMessages.append(assistantMsg);

        if (!_streamMsgId.isEmpty()) {
            _updateStreamingContent(_streamMsgId, assistantText, QStringLiteral("done"), _formatDurationMs(_requestTimer.elapsed()), 0);
        } else if (!assistantText.isEmpty()) {
            _appendUiMessage(QUuid::createUuid().toString(QUuid::WithoutBraces).left(8),
                             QStringLiteral("assistant"),
                             assistantText,
                             QString(),
                             QString(),
                             QString(),
                             QStringLiteral("done"),
                             _formatDurationMs(_requestTimer.elapsed()),
                             0);
        }

        const int maxSteps = _settings ? _settings->aiMaxToolSteps() : 8;
        if (_toolStepCount >= maxSteps) {
            _appendUiMessage(QUuid::createUuid().toString(QUuid::WithoutBraces).left(8),
                             QStringLiteral("error"),
                             QStringLiteral("已达到单轮最大工具调用步数（%1），已停止自动继续。").arg(maxSteps));
            _setBusy(false);
            return;
        }
        ++_toolStepCount;

        QList<PendingToolCall> batch;
        for (const QJsonValue &tcVal : toolCalls) {
            const QJsonObject tc = tcVal.toObject();
            const QJsonObject fn = tc.value(QStringLiteral("function")).toObject();
            PendingToolCall call;
            call.id = tc.value(QStringLiteral("id")).toString();
            if (call.id.isEmpty()) {
                call.id = QUuid::createUuid().toString(QUuid::WithoutBraces).left(12);
            }
            call.name = fn.value(QStringLiteral("name")).toString();
            call.argumentsJson = fn.value(QStringLiteral("arguments")).toString();
            call.uiMsgId = QUuid::createUuid().toString(QUuid::WithoutBraces).left(8);

            _appendUiMessage(call.uiMsgId,
                             QStringLiteral("tool"),
                             QString(),
                             call.name,
                             call.argumentsJson,
                             QString(),
                             QStringLiteral("running"));
            batch.append(call);
        }

        _turnToolCallCount += batch.size();
        _statusText = QStringLiteral("正在并行调用 %1 个工具").arg(batch.size());
        emit stateChanged();
        _executeToolBatch(batch, runId);
        return;
    }

    // Final assistant answer for this turn
    const QString finalText = assistantText.isEmpty() ? QStringLiteral("（无返回文本）") : assistantText;
    const QString totalDur = _formatDurationMs(_turnTimer.elapsed());

    _apiMessages.append(QJsonObject{
        {QStringLiteral("role"), QStringLiteral("assistant")},
        {QStringLiteral("content"), finalText},
    });

    if (!_streamMsgId.isEmpty()) {
        _updateStreamingContent(_streamMsgId, finalText, QStringLiteral("done"), totalDur, _turnToolCallCount);
    } else {
        _appendUiMessage(QUuid::createUuid().toString(QUuid::WithoutBraces).left(8),
                         QStringLiteral("assistant"),
                         finalText,
                         QString(),
                         QString(),
                         QString(),
                         QStringLiteral("done"),
                         totalDur,
                         _turnToolCallCount);
    }

    _elapsedText = totalDur;
    emit elapsedChanged();
    _setBusy(false);
}

void AiChatManager::_executeToolBatch(const QList<PendingToolCall> &calls, quint64 runId)
{
    if (calls.isEmpty()) {
        _setBusy(false);
        return;
    }

    auto remaining = std::make_shared<int>(calls.size());
    auto results = std::make_shared<QList<QPair<QString, QString>>>(calls.size());

    for (int i = 0; i < calls.size(); ++i) {
        const PendingToolCall call = calls.at(i);
        QJsonObject parsedArgs;
        if (!call.argumentsJson.trimmed().isEmpty()) {
            const QJsonDocument argsDoc = QJsonDocument::fromJson(call.argumentsJson.toUtf8());
            if (argsDoc.isObject()) {
                parsedArgs = argsDoc.object();
            }
        }

        auto toolClock = std::make_shared<QElapsedTimer>();
        toolClock->start();

        if (!_toolRegistry) {
            const QString errJson = QStringLiteral("{\"error\":\"Tool registry unavailable\"}");
            (*results)[i] = qMakePair(call.id, errJson);
            _updateUiMessage(call.uiMsgId, QStringLiteral("error"), _truncateForUi(errJson), _formatDurationMs(toolClock->elapsed()));
            if (--(*remaining) == 0 && runId == _runId) {
                for (const auto &r : *results) {
                    _apiMessages.append(QJsonObject{
                        {QStringLiteral("role"), QStringLiteral("tool")},
                        {QStringLiteral("tool_call_id"), r.first},
                        {QStringLiteral("content"), r.second},
                    });
                }
                _statusText = QStringLiteral("正在分析结果");
                emit stateChanged();
                _sendLlmRequest();
            }
            continue;
        }

        _toolRegistry->executeTool(
            call.name,
            parsedArgs,
            [this, runId, i, call, remaining, results, toolClock](bool ok, const QString &jsonResult) {
                if (runId != _runId) {
                    return;
                }
                const QString dur = _formatDurationMs(toolClock->elapsed());
                const bool isPending = jsonResult.contains(QLatin1String("\"pending_confirmation\""));
                const QString status = !ok ? QStringLiteral("error")
                    : (isPending ? QStringLiteral("pending") : QStringLiteral("done"));
                _updateUiMessage(call.uiMsgId, status, _truncateForUi(jsonResult), dur);
                (*results)[i] = qMakePair(call.id, jsonResult);

                if (--(*remaining) == 0) {
                    for (const auto &r : *results) {
                        _apiMessages.append(QJsonObject{
                            {QStringLiteral("role"), QStringLiteral("tool")},
                            {QStringLiteral("tool_call_id"), r.first},
                            {QStringLiteral("content"), r.second},
                        });
                    }
                    _statusText = QStringLiteral("正在分析结果");
                    emit stateChanged();
                    _sendLlmRequest();
                }
            });
    }
}

void AiChatManager::cancel()
{
    ++_runId;
    if (_streamFlushTimer && _streamFlushTimer->isActive()) {
        _streamFlushTimer->stop();
    }
    if (_demoStreamTimer && _demoStreamTimer->isActive()) {
        _demoStreamTimer->stop();
    }
    if (_activeReply) {
        _activeReply->abort();
        _activeReply = nullptr;
    }
    if (!_streamMsgId.isEmpty()) {
        _updateStreamingContent(_streamMsgId, _streamContent, QStringLiteral("done"), _formatDurationMs(_turnTimer.elapsed()), _turnToolCallCount);
        _streamMsgId.clear();
    }
    _sseBuffer.clear();
    _sseBuffer.squeeze();
    _fullRawBuffer.clear();
    _fullRawBuffer.squeeze();
    _streamContent.clear();
    _streamContent.squeeze();
    if (_busy) {
        _setBusy(false, QStringLiteral("已取消"));
    }
}

void AiChatManager::clearConversation()
{
    cancel();
    if (_messageModel) {
        _messageModel->clear();
    }
    _apiMessages = QJsonArray();
    _lastError.clear();
    _statusText.clear();
    _elapsedText.clear();
    emit elapsedChanged();
    emit stateChanged();
}

void AiChatManager::approveAction(const QString &approvalId)
{
    if (_uiNotifier) {
        _uiNotifier->approveAction(approvalId);
    }
}

void AiChatManager::rejectAction(const QString &approvalId, const QString &reason)
{
    if (_uiNotifier) {
        _uiNotifier->rejectAction(approvalId, reason);
    }
}

void AiChatManager::testConnection()
{
    if (_testing) {
        return;
    }
    if (!configured()) {
        _testOk = false;
        _testResult = QStringLiteral("请先填写 API 地址、模型名称与 API Key");
        emit stateChanged();
        return;
    }

    const QString endpoint = _chatCompletionsUrl();
    const QUrl url(endpoint);
    if (!url.isValid() || (url.scheme() != QLatin1String("http") && url.scheme() != QLatin1String("https"))) {
        _testOk = false;
        _testResult = QStringLiteral("API 地址格式无效：%1").arg(endpoint);
        emit stateChanged();
        return;
    }

    _testing = true;
    _testOk = false;
    _testResult = QStringLiteral("正在测试连接...");
    emit stateChanged();

    QElapsedTimer t;
    t.start();

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QByteArrayLiteral("application/json"));
    req.setTransferTimeout(20000);
    const QString apiKey = _settings->aiApiKey().trimmed();
    if (!apiKey.isEmpty()) {
        req.setRawHeader(QByteArrayLiteral("Authorization"),
                         QByteArrayLiteral("Bearer ") + apiKey.toUtf8());
    }

    const QJsonObject payload{
        {QStringLiteral("model"), _settings->aiModel().trimmed()},
        {QStringLiteral("messages"), QJsonArray{
            QJsonObject{{QStringLiteral("role"), QStringLiteral("user")}, {QStringLiteral("content"), QStringLiteral("OK")}},
        }},
        {QStringLiteral("max_tokens"), 8},
    };

    QNetworkReply *reply = _nam->post(req, QJsonDocument(payload).toJson(QJsonDocument::Compact));
    _testReply = reply;

    connect(reply, &QNetworkReply::finished, this, [this, reply, t]() {
        if (_testReply == reply) {
            _testReply = nullptr;
        }
        const QByteArray raw = reply->readAll();
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QNetworkReply::NetworkError netErr = reply->error();
        const QString errStr = reply->errorString();
        reply->deleteLater();

        _testing = false;
        if (netErr == QNetworkReply::NoError) {
            _testOk = true;
            _testResult = QStringLiteral("连接成功（HTTP %1 · %2）").arg(httpStatus).arg(_formatDurationMs(t.elapsed()));
        } else {
            _testOk = false;
            QString detail = errStr;
            const QJsonDocument errDoc = QJsonDocument::fromJson(raw);
            if (errDoc.isObject()) {
                const QString apiMsg = errDoc.object().value(QStringLiteral("error")).toObject().value(QStringLiteral("message")).toString();
                if (!apiMsg.isEmpty()) {
                    detail = apiMsg;
                }
            }
            _testResult = httpStatus > 0
                ? QStringLiteral("连接失败 (HTTP %1)：%2").arg(httpStatus).arg(detail)
                : QStringLiteral("连接失败：%1").arg(detail);
        }
        emit stateChanged();
    });
}

void AiChatManager::copyText(const QString &text) const
{
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setText(text);
    }
}

void AiChatManager::seedDemoMarkdownForUiTest()
{
    if (_messageModel) {
        _messageModel->clear();
    }
    _appendUiMessage(QStringLiteral("u1"), QStringLiteral("user"),
                     QStringLiteral("帮我检查水平最大速度和当前飞行状态"));
    _appendUiMessage(QStringLiteral("t1"), QStringLiteral("tool"), QString(),
                     QStringLiteral("list_parameters"),
                     QStringLiteral("{\"query\":\"MPC_VEL\",\"limit\":20}"),
                     QStringLiteral("{\"totalMatched\":2,\"items\":[{\"name\":\"MPC_XY_VEL_MAX\",\"value\":12},{\"name\":\"MPC_VEL_MANUAL\",\"value\":10}]}"),
                     QStringLiteral("done"),
                     QStringLiteral("18ms"));
    _appendUiMessage(QStringLiteral("t2"), QStringLiteral("tool"), QString(),
                     QStringLiteral("get_gcs_status"),
                     QStringLiteral("{}"),
                     QStringLiteral("{\"hasActiveVehicle\":true,\"armed\":false,\"flightMode\":\"Manual\"}"),
                     QStringLiteral("done"),
                     QStringLiteral("9ms"));
    _appendUiMessage(QStringLiteral("a1"), QStringLiteral("assistant"),
                     QStringLiteral(
                         "## 水平最大速度设置\n\n"
                         "| 参数 | 当前值 | 默认值 | 说明 |\n"
                         "| :--- | :---: | :---: | :--- |\n"
                         "| **`MPC_XY_VEL_MAX`** | **12 m/s** | 12 m/s | 全局水平速度上限 |\n"
                         "| `MPC_VEL_MANUAL` | 10 m/s | 10 m/s | 手动模式速度上限 |\n\n"
                         "**结论**：无人机当前水平最大速度为 **12 m/s（约 43.2 km/h）**，与默认值一致。\n\n"
                         "- 手动摇杆推满时实际受 `MPC_VEL_MANUAL` 限制为 **10 m/s**\n"
                         "- 航线任务等自动模式可使用最高 **12 m/s**\n\n"
                         "> 如需调整，我可以先说明风险并等待您在侧边栏点击「同意执行」。"),
                     QString(), QString(), QString(),
                     QStringLiteral("done"),
                     QStringLiteral("2.4s"),
                     2);
}

void AiChatManager::simulateStreamingForUiTest()
{
    seedDemoMarkdownForUiTest();
    _appendUiMessage(QStringLiteral("u2"), QStringLiteral("user"),
                     QStringLiteral("继续详细分析电池、GPS 与风速建议"));
    _demoStreamFull = QStringLiteral(
        "## 综合健康评估\n\n"
        "| 指标 | 当前值 | 状态 | 建议 |\n"
        "| :--- | :---: | :---: | :--- |\n"
        "| 电池电量 | **80%** | 正常 | 满足 15 分钟航线 |\n"
        "| GPS 搜星 | **12 颗 / HDOP 0.9** | 优秀 | 允许进入自动模式 |\n"
        "| 环境风速 | **3.2 m/s** | 良好 | 无强风告警 |\n\n"
        "### 详细说明\n\n"
        "- 当前处于 **Manual** 模式，上锁状态安全，建议起飞前再确认一遍 `RTL_RETURN_ALT` 参数。\n"
        "- 如果需要执行自主巡检航线，请确保 `MPC_XY_VEL_MAX` 不超过现场安全限速。\n"
        "- 若后续风速升高超过 **8 m/s**，建议适当降低巡航速度并缩短单架次任务半径。\n\n"
        "### 建议步骤\n\n"
        "1. 确认周围空域安全且指南针无干扰。\n"
        "2. 核对返航高度参数与障碍物余量。\n"
        "3. 点击侧边栏「同意执行」后再下发解锁与起飞指令。\n\n"
        "> 本段内容用于验证长文本流式吐字时列表滚动是否丝滑无抖动。");
    _demoStreamPos = 0;
    _streamMsgId = QStringLiteral("s_demo");
    _streamContent.clear();
    _turnTimer.restart();
    _turnToolCallCount = 1;
    _setBusy(true, QStringLiteral("正在生成回复"));
    _elapsedTimer->start();
    _appendUiMessage(_streamMsgId, QStringLiteral("assistant"), QString(),
                     QString(), QString(), QString(), QStringLiteral("streaming"));

    if (!_demoStreamTimer) {
        _demoStreamTimer = new QTimer(this);
        _demoStreamTimer->setInterval(30);
        connect(_demoStreamTimer, &QTimer::timeout, this, [this]() {
            if (_demoStreamPos >= _demoStreamFull.size()) {
                _demoStreamTimer->stop();
                const QString dur = _formatDurationMs(_turnTimer.elapsed());
                _updateStreamingContent(_streamMsgId, _demoStreamFull, QStringLiteral("done"), dur, _turnToolCallCount);
                _streamMsgId.clear();
                _elapsedText = dur;
                emit elapsedChanged();
                _setBusy(false);
                return;
            }
            const int step = qMin(8, _demoStreamFull.size() - _demoStreamPos);
            _streamContent.append(_demoStreamFull.mid(_demoStreamPos, step));
            _demoStreamPos += step;
            _updateStreamingContent(_streamMsgId, _streamContent, QStringLiteral("streaming"));
        });
    }
    _demoStreamTimer->start();
}

void AiChatManager::_appendUiMessage(const QString &id,
                                     const QString &role,
                                     const QString &content,
                                     const QString &toolName,
                                     const QString &toolArgs,
                                     const QString &toolResult,
                                     const QString &status,
                                     const QString &durationText,
                                     int toolCount)
{
    if (!_messageModel) {
        return;
    }
    AiChatMessageItem item;
    item.id = id;
    item.role = role;
    item.content = content;
    item.toolName = toolName;
    item.toolArgs = toolArgs;
    item.toolResult = toolResult;
    item.status = status;
    item.durationText = durationText;
    item.toolCount = toolCount;
    item.timeText = _nowTimeText();
    _messageModel->appendMessage(item);
}

void AiChatManager::_updateUiMessage(const QString &id,
                                     const QString &status,
                                     const QString &toolResult,
                                     const QString &durationText)
{
    if (_messageModel) {
        _messageModel->updateToolMessage(id, status, toolResult, durationText);
    }
}

void AiChatManager::_updateStreamingContent(const QString &id,
                                            const QString &content,
                                            const QString &status,
                                            const QString &durationText,
                                            int toolCount)
{
    if (_messageModel) {
        _messageModel->updateStreamingMessage(id, content, status, durationText, toolCount);
    }
}

void AiChatManager::_setBusy(bool busy, const QString &status)
{
    _busy = busy;
    _statusText = status;
    if (!busy && _elapsedTimer) {
        _elapsedTimer->stop();
    }
    emit stateChanged();
}

void AiChatManager::_setError(const QString &error)
{
    _lastError = error;
    if (!error.isEmpty()) {
        _appendUiMessage(QUuid::createUuid().toString(QUuid::WithoutBraces).left(8),
                         QStringLiteral("error"),
                         error);
    }
    emit stateChanged();
}

QString AiChatManager::_nowTimeText()
{
    return QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss"));
}

QString AiChatManager::_formatDurationMs(qint64 ms)
{
    if (ms < 0) {
        ms = 0;
    }
    if (ms < 1000) {
        return QStringLiteral("%1ms").arg(ms);
    }
    return QStringLiteral("%1s").arg(QString::number(ms / 1000.0, 'f', 1));
}

QString AiChatManager::_truncateForUi(const QString &text, int maxChars)
{
    if (text.size() <= maxChars) {
        return text;
    }
    return text.left(maxChars) + QStringLiteral("\n... (已截断)");
}

void AiChatManager::_loadExplainCache()
{
    if (_explainCacheLoaded) {
        return;
    }
    _explainCacheLoaded = true;
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    if (dir.isEmpty()) {
        return;
    }
    QFile f(dir + QStringLiteral("/param_ai_cache.json"));
    if (!f.open(QIODevice::ReadOnly)) {
        return;
    }
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (doc.isObject()) {
        _explainCache = doc.object();
    }
}

void AiChatManager::_saveExplainCache() const
{
    const QString dirPath = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    if (dirPath.isEmpty()) {
        return;
    }
    QDir().mkpath(dirPath);
    QFile f(dirPath + QStringLiteral("/param_ai_cache.json"));
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return;
    }
    f.write(QJsonDocument(_explainCache).toJson(QJsonDocument::Compact));
}

void AiChatManager::cancelExplain()
{
    ++_explainRunId;
    if (_explainReply) {
        _explainReply->abort();
        _explainReply->deleteLater();
        _explainReply = nullptr;
    }
    _explainSseBuffer.clear();
    _explainSseBuffer.squeeze();
    _explainRawBuffer.clear();
    _explainRawBuffer.squeeze();
    if (_explainBusy) {
        _explainBusy = false;
        emit explainStateChanged();
    }
}

void AiChatManager::explainParameter(const QString &paramName, bool forceRefresh, const QString &enHash)
{
    const QString cleanName = paramName.trimmed();
    if (cleanName.isEmpty()) {
        return;
    }

    cancelExplain();
    _loadExplainCache();

    _explainParamName = cleanName;
    _explainText.clear();
    _explainError.clear();
    _explainDurationText.clear();
    _explainCached = false;

    const QJsonObject detail = _params ? _params->getParameterDetail(cleanName, -1) : QJsonObject{};
    if (detail.isEmpty() || (!detail.value(QStringLiteral("found")).toBool(true) && detail.contains(QStringLiteral("error")))) {
        _explainError = QStringLiteral("未读取到参数 %1 的实时元数据。").arg(cleanName);
        emit explainStateChanged();
        return;
    }

    const QString effectiveModel = _settings ? _settings->paramExplainEffectiveModel().trimmed() : QString();
    const QString effectiveBase = _settings ? _settings->paramExplainEffectiveBaseUrl().trimmed() : QString();
    const QString effectiveKey = _settings ? _settings->paramExplainEffectiveApiKey().trimmed() : QString();

    const QJsonObject snap = _telemetry ? _telemetry->gcsStatus() : QJsonObject{};
    const QString vehicleType = snap.value(QStringLiteral("vehicleType")).toString(QStringLiteral("unknown"));
    const QString firmwareType = snap.value(QStringLiteral("firmwareType")).toString(QStringLiteral("PX4"));
    const QString curVal = detail.value(QStringLiteral("value")).toVariant().toString();
    const QString cacheKey = QStringLiteral("%1|%2|%3|%4|%5").arg(cleanName, curVal, enHash, vehicleType, effectiveModel);
    _explainModelName = effectiveModel;

    if (!forceRefresh && _explainCache.contains(cacheKey)) {
        const QString cached = _explainCache.value(cacheKey).toString().trimmed();
        if (!cached.isEmpty()) {
            _explainText = cached;
            _explainCached = true;
            _explainDurationText = QStringLiteral("已缓存 · 0ms");
            emit explainStateChanged();
            return;
        }
    }

    if (!_settings || !_settings->paramExplainConfigured()) {
        _explainError = QStringLiteral("尚未配置 AI 解析接口：请先在「设置 → AI 助手」填写您自己的 API 地址、模型与密钥（或复用主对话配置）。");
        emit explainStateChanged();
        return;
    }

    QString endpoint = effectiveBase;
    while (endpoint.endsWith(QLatin1Char('/'))) {
        endpoint.chop(1);
    }
    if (!endpoint.endsWith(QLatin1String("/chat/completions"), Qt::CaseInsensitive)) {
        endpoint += QStringLiteral("/chat/completions");
    }
    const QUrl url(endpoint);
    if (!url.isValid() || (url.scheme() != QLatin1String("http") && url.scheme() != QLatin1String("https"))) {
        _explainError = QStringLiteral("API 地址无效：%1").arg(endpoint);
        emit explainStateChanged();
        return;
    }

    const QString systemPrompt = QStringLiteral(
        "你是资深 PX4 飞控调参顾问。请用极简、准确、新手友好的简体中文解析用户查看的单个参数。\n"
        "严格按以下 4 行要点输出（总字数 ≤ 180 字，不写寒暄，不画表格，保留参数 ID/单位/数字）：\n"
        "• 作用：一句话说明它控制什么\n"
        "• 当前值：结合机型、默认值与范围判断当前值是否合理\n"
        "• 建议：一般怎么调更稳妥/安全\n"
        "• 风险：改错或联动参数需要注意的副作用");

    QJsonObject ctx{
        {QStringLiteral("firmware"), firmwareType},
        {QStringLiteral("vehicleType"), vehicleType},
        {QStringLiteral("parameter"), detail},
    };
    const QString userPrompt = QStringLiteral("请解析以下参数：\n")
        + QString::fromUtf8(QJsonDocument(ctx).toJson(QJsonDocument::Compact));

    QJsonObject payload{
        {QStringLiteral("model"), effectiveModel},
        {QStringLiteral("messages"), QJsonArray{
            QJsonObject{{QStringLiteral("role"), QStringLiteral("system")}, {QStringLiteral("content"), systemPrompt}},
            QJsonObject{{QStringLiteral("role"), QStringLiteral("user")}, {QStringLiteral("content"), userPrompt}},
        }},
        {QStringLiteral("temperature"), 0.1},
        {QStringLiteral("max_tokens"), 450},
        {QStringLiteral("stream"), true},
    };

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QByteArrayLiteral("application/json"));
    req.setRawHeader(QByteArrayLiteral("Accept"), QByteArrayLiteral("text/event-stream, application/json"));
    req.setAttribute(QNetworkRequest::Http2AllowedAttribute, true);
    req.setTransferTimeout(35000);
    if (!effectiveKey.isEmpty()) {
        req.setRawHeader(QByteArrayLiteral("Authorization"),
                         QByteArrayLiteral("Bearer ") + effectiveKey.toUtf8());
    }

    _explainBusy = true;
    _explainSawSse = false;
    _explainSseBuffer.clear();
    _explainRawBuffer.clear();
    _explainDurationText = QStringLiteral("解析中…");
    _explainTimer.restart();
    emit explainStateChanged();

    const quint64 expectedRun = _explainRunId;
    QNetworkReply *reply = _nam->post(req, QJsonDocument(payload).toJson(QJsonDocument::Compact));
    _explainReply = reply;

    connect(reply, &QNetworkReply::readyRead, this, [this, reply, expectedRun]() {
        _onExplainReadyRead(reply, expectedRun);
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, expectedRun, cacheKey]() {
        _handleExplainFinished(reply, expectedRun, cacheKey);
    });
}

void AiChatManager::_onExplainReadyRead(QNetworkReply *reply, quint64 explainRunId)
{
    if (explainRunId != _explainRunId || !reply) {
        return;
    }
    const QByteArray chunk = reply->readAll();
    if (chunk.isEmpty()) {
        return;
    }
    if (!_explainSawSse && _explainRawBuffer.size() < 131072) {
        _explainRawBuffer.append(chunk);
    }
    _explainSseBuffer.append(chunk);

    bool changed = false;
    while (true) {
        const qsizetype nl = _explainSseBuffer.indexOf('\n');
        if (nl < 0) {
            break;
        }
        const QByteArray line = _explainSseBuffer.left(nl).trimmed();
        _explainSseBuffer.remove(0, nl + 1);
        if (!line.startsWith("data:")) {
            continue;
        }
        const QByteArray jsonPart = line.mid(5).trimmed();
        if (jsonPart.isEmpty() || jsonPart == "[DONE]") {
            continue;
        }
        _explainSawSse = true;
        const QJsonDocument doc = QJsonDocument::fromJson(jsonPart);
        if (!doc.isObject()) {
            continue;
        }
        const QJsonArray choices = doc.object().value(QStringLiteral("choices")).toArray();
        if (choices.isEmpty()) {
            continue;
        }
        const QJsonObject delta = choices.first().toObject().value(QStringLiteral("delta")).toObject();
        const QString piece = delta.value(QStringLiteral("content")).toString();
        if (!piece.isEmpty()) {
            _explainText.append(piece);
            changed = true;
        }
    }
    if (changed) {
        _explainDurationText = _formatDurationMs(_explainTimer.elapsed());
        emit explainStateChanged();
    }
}

void AiChatManager::_handleExplainFinished(QNetworkReply *reply, quint64 explainRunId, const QString &cacheKey)
{
    if (reply) {
        reply->deleteLater();
    }
    if (explainRunId != _explainRunId) {
        return;
    }
    _explainReply = nullptr;
    _explainBusy = false;

    const QByteArray explainFallback = _explainSawSse ? QByteArray() : _explainRawBuffer;
    _explainSseBuffer.clear();
    _explainSseBuffer.squeeze();
    _explainRawBuffer.clear();
    _explainRawBuffer.squeeze();

    if (!reply) {
        emit explainStateChanged();
        return;
    }
    if (reply->error() != QNetworkReply::NoError && _explainText.isEmpty()) {
        const QByteArray errBody = explainFallback.isEmpty() ? reply->readAll() : explainFallback;
        const QString errMsg = QString::fromUtf8(errBody).left(240).trimmed();
        _explainError = errMsg.isEmpty()
            ? QStringLiteral("AI 解析失败：%1").arg(reply->errorString())
            : QStringLiteral("AI 解析失败：%1（%2）").arg(reply->errorString(), errMsg);
        _explainDurationText.clear();
        emit explainStateChanged();
        return;
    }

    if (!_explainSawSse && _explainText.isEmpty()) {
        const QByteArray raw = explainFallback.isEmpty() ? reply->readAll() : explainFallback;
        const QJsonDocument doc = QJsonDocument::fromJson(raw);
        if (doc.isObject()) {
            const QJsonArray choices = doc.object().value(QStringLiteral("choices")).toArray();
            if (!choices.isEmpty()) {
                _explainText = choices.first().toObject()
                    .value(QStringLiteral("message")).toObject()
                    .value(QStringLiteral("content")).toString().trimmed();
            }
        }
    }

    _explainText = _explainText.trimmed();
    _explainDurationText = _formatDurationMs(_explainTimer.elapsed());
    if (!_explainText.isEmpty()) {
        _explainCache.insert(cacheKey, _explainText);
        while (_explainCache.size() > 300) {
            _explainCache.remove(_explainCache.begin().key());
        }
        _saveExplainCache();
    } else if (_explainError.isEmpty()) {
        _explainError = QStringLiteral("模型未返回有效解析内容，请重试。");
    }
    emit explainStateChanged();
}

void AiChatManager::askFollowUpAboutParameter(const QString &paramName)
{
    const QString clean = paramName.trimmed();
    if (clean.isEmpty()) {
        return;
    }
    setSidebarOpen(true);
    if (!_busy) {
        sendMessage(QStringLiteral("请结合我当前载具，详细分析参数 `%1` 的当前值、建议取值以及相关联动参数。").arg(clean));
    }
}




