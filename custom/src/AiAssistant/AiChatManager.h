#pragma once

#include <QtCore/QElapsedTimer>
#include <QtCore/QJsonArray>
#include <QtCore/QJsonObject>
#include <QtCore/QMap>
#include <QtCore/QObject>
#include <QtCore/QPointer>
#include <QtCore/QString>
#include <QtCore/QTimer>
#include <QtCore/QVariantList>
#include <QtNetwork/QNetworkAccessManager>

class AiControlService;
class AiMessageModel;
class AiParameterService;
class AiTelemetryReader;
class AiToolRegistry;
class AiUiChoreographer;
class AiUiNotifier;
class SimulationManager;
class SmartGCSAiSettings;
class QNetworkReply;

/// In-process AI chat agent supporting SSE streaming, live thinking timer, and parallel built-in GCS tools.
class AiChatManager : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool busy READ busy NOTIFY stateChanged)
    Q_PROPERTY(bool configured READ configured NOTIFY stateChanged)
    Q_PROPERTY(bool testing READ testing NOTIFY stateChanged)
    Q_PROPERTY(bool sidebarOpen READ sidebarOpen WRITE setSidebarOpen NOTIFY sidebarOpenChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY stateChanged)
    Q_PROPERTY(QString elapsedText READ elapsedText NOTIFY elapsedChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY stateChanged)
    Q_PROPERTY(QString testResult READ testResult NOTIFY stateChanged)
    Q_PROPERTY(bool testOk READ testOk NOTIFY stateChanged)
    Q_PROPERTY(QObject *messagesModel READ messagesModel CONSTANT)
    Q_PROPERTY(QVariantList pendingApprovals READ pendingApprovals NOTIFY pendingApprovalsChanged)
    Q_PROPERTY(int pendingCount READ pendingCount NOTIFY pendingApprovalsChanged)
    Q_PROPERTY(QVariantList toolCatalog READ toolCatalog CONSTANT)
    Q_PROPERTY(QObject *uiChoreographer READ uiChoreographer CONSTANT)
    Q_PROPERTY(bool explainBusy READ explainBusy NOTIFY explainStateChanged)
    Q_PROPERTY(QString explainParamName READ explainParamName NOTIFY explainStateChanged)
    Q_PROPERTY(QString explainText READ explainText NOTIFY explainStateChanged)
    Q_PROPERTY(QString explainError READ explainError NOTIFY explainStateChanged)
    Q_PROPERTY(QString explainDurationText READ explainDurationText NOTIFY explainStateChanged)
    Q_PROPERTY(bool explainCached READ explainCached NOTIFY explainStateChanged)
    Q_PROPERTY(QString explainModelName READ explainModelName NOTIFY explainStateChanged)

public:
    explicit AiChatManager(SmartGCSAiSettings *settings, QObject *parent = nullptr);
    ~AiChatManager() override;

    void startDeferred();
    void stop();
    void setSimulationManager(SimulationManager *simManager);

    bool busy() const { return _busy; }
    bool configured() const;
    bool testing() const { return _testing; }
    bool sidebarOpen() const { return _sidebarOpen; }
    void setSidebarOpen(bool open);
    QString statusText() const { return _statusText; }
    QString elapsedText() const { return _elapsedText; }
    QString lastError() const { return _lastError; }
    QString testResult() const { return _testResult; }
    bool testOk() const { return _testOk; }

    QObject *messagesModel() const;
    QObject *uiChoreographer() const;
    QVariantList pendingApprovals() const;
    int pendingCount() const;
    QVariantList toolCatalog() const;

    Q_INVOKABLE void sendMessage(const QString &text);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void clearConversation();
    Q_INVOKABLE void approveAction(const QString &approvalId);
    Q_INVOKABLE void rejectAction(const QString &approvalId, const QString &reason = QString());
    Q_INVOKABLE void toggleSidebar();
    Q_INVOKABLE void testConnection();
    Q_INVOKABLE void copyText(const QString &text) const;
    Q_INVOKABLE void explainParameter(const QString &paramName, bool forceRefresh = false, const QString &enHash = QString());
    Q_INVOKABLE void cancelExplain();
    Q_INVOKABLE void askFollowUpAboutParameter(const QString &paramName);

    bool explainBusy() const { return _explainBusy; }
    QString explainParamName() const { return _explainParamName; }
    QString explainText() const { return _explainText; }
    QString explainError() const { return _explainError; }
    QString explainDurationText() const { return _explainDurationText; }
    bool explainCached() const { return _explainCached; }
    QString explainModelName() const { return _explainModelName; }

    // Used only by SilentUiTestHook when ZCQGC_UI_HEADLESS=1 to verify Markdown/streaming smoothness.
    void seedDemoMarkdownForUiTest();
    void simulateStreamingForUiTest();

signals:
    void stateChanged();
    void elapsedChanged();
    void sidebarOpenChanged();
    void pendingApprovalsChanged();
    void explainStateChanged();

private:
    struct PendingToolCall {
        QString id;
        QString name;
        QString argumentsJson;
        QString uiMsgId;
    };

    struct StreamToolAcc {
        QString id;
        QString name;
        QString arguments;
    };

    void _syncSettings();
    QString _chatCompletionsUrl() const;
    QString _buildSystemPrompt() const;
    void _sendLlmRequest();
    void _onStreamReadyRead(QNetworkReply *reply, quint64 runId);
    void _processSseLine(const QByteArray &line, quint64 runId);
    void _handleLlmFinished(QNetworkReply *reply, quint64 runId);
    void _finalizeResponse(const QString &assistantText,
                           const QJsonArray &toolCalls,
                           const QJsonValue &rawContentVal,
                           quint64 runId);
    void _executeToolBatch(const QList<PendingToolCall> &calls, quint64 runId);
    void _appendUiMessage(const QString &id,
                          const QString &role,
                          const QString &content,
                          const QString &toolName = QString(),
                          const QString &toolArgs = QString(),
                          const QString &toolResult = QString(),
                          const QString &status = QString(),
                          const QString &durationText = QString(),
                          int toolCount = 0);
    void _updateUiMessage(const QString &id,
                          const QString &status,
                          const QString &toolResult = QString(),
                          const QString &durationText = QString());
    void _updateStreamingContent(const QString &id,
                                 const QString &content,
                                 const QString &status = QString(),
                                 const QString &durationText = QString(),
                                 int toolCount = -1);
    void _flushStreamToModel();
    void _setBusy(bool busy, const QString &status = QString());
    void _setError(const QString &error);
    void _loadExplainCache();
    void _saveExplainCache() const;
    void _onExplainReadyRead(QNetworkReply *reply, quint64 explainRunId);
    void _handleExplainFinished(QNetworkReply *reply, quint64 explainRunId, const QString &cacheKey);
    static QString _nowTimeText();
    static QString _formatDurationMs(qint64 ms);
    static QString _truncateForUi(const QString &text, int maxChars = 4000);

    SmartGCSAiSettings *_settings = nullptr;
    AiTelemetryReader *_telemetry = nullptr;
    AiParameterService *_params = nullptr;
    AiControlService *_control = nullptr;
    AiUiNotifier *_uiNotifier = nullptr;
    AiUiChoreographer *_uiChoreographer = nullptr;
    AiToolRegistry *_toolRegistry = nullptr;
    QNetworkAccessManager *_nam = nullptr;
    QPointer<QNetworkReply> _activeReply;
    QPointer<QNetworkReply> _testReply;
    QPointer<QNetworkReply> _explainReply;

    QTimer *_elapsedTimer = nullptr;
    QTimer *_streamFlushTimer = nullptr;
    QTimer *_demoStreamTimer = nullptr;
    int _demoStreamPos = 0;
    QString _demoStreamFull;
    QElapsedTimer _turnTimer;
    QElapsedTimer _requestTimer;
    int _turnToolCallCount = 0;

    // Streaming accumulator for the current HTTP request
    QByteArray _sseBuffer;
    QByteArray _fullRawBuffer;
    bool _sawSseData = false;
    QString _streamMsgId;
    QString _streamContent;
    QMap<int, StreamToolAcc> _streamToolCalls;

    bool _activated = false;
    bool _busy = false;
    bool _testing = false;
    bool _sidebarOpen = false;
    bool _testOk = false;
    int _toolStepCount = 0;
    quint64 _runId = 0;

    QString _statusText;
    QString _elapsedText;
    QString _lastError;
    QString _testResult;

    AiMessageModel *_messageModel = nullptr;
    QJsonArray _apiMessages;

    // Lightweight, direct, cached parameter explanation (uses customer's own configured API)
    bool _explainBusy = false;
    bool _explainCached = false;
    bool _explainSawSse = false;
    bool _explainCacheLoaded = false;
    quint64 _explainRunId = 0;
    QElapsedTimer _explainTimer;
    QByteArray _explainSseBuffer;
    QByteArray _explainRawBuffer;
    QString _explainParamName;
    QString _explainText;
    QString _explainError;
    QString _explainDurationText;
    QString _explainModelName;
    QJsonObject _explainCache;
};



