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
class AiUiNotifier;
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

public:
    explicit AiChatManager(SmartGCSAiSettings *settings, QObject *parent = nullptr);
    ~AiChatManager() override;

    void startDeferred();
    void stop();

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

    // Used only by SilentUiTestHook when ZCQGC_UI_HEADLESS=1 to verify Markdown/streaming smoothness.
    void seedDemoMarkdownForUiTest();
    void simulateStreamingForUiTest();

signals:
    void stateChanged();
    void elapsedChanged();
    void sidebarOpenChanged();
    void pendingApprovalsChanged();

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
    static QString _nowTimeText();
    static QString _formatDurationMs(qint64 ms);
    static QString _truncateForUi(const QString &text, int maxChars = 4000);

    SmartGCSAiSettings *_settings = nullptr;
    AiTelemetryReader *_telemetry = nullptr;
    AiParameterService *_params = nullptr;
    AiControlService *_control = nullptr;
    AiUiNotifier *_uiNotifier = nullptr;
    AiToolRegistry *_toolRegistry = nullptr;
    QNetworkAccessManager *_nam = nullptr;
    QPointer<QNetworkReply> _activeReply;
    QPointer<QNetworkReply> _testReply;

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
};



