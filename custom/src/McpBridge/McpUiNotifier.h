#pragma once

#include <QtCore/QJsonArray>
#include <QtCore/QJsonObject>
#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QVariantList>
#include <functional>

class QTimer;

/// Stores AI responses pushed to the GCS UI and manages operator approval requests.
class McpUiNotifier : public QObject
{
    Q_OBJECT

    Q_PROPERTY(QVariantList messages READ messages NOTIFY messagesChanged)
    Q_PROPERTY(QVariantList pendingApprovals READ pendingApprovals NOTIFY pendingApprovalsChanged)
    Q_PROPERTY(int pendingCount READ pendingCount NOTIFY pendingApprovalsChanged)
    Q_PROPERTY(QString latestSummary READ latestSummary NOTIFY messagesChanged)

public:
    using DoneCallback = std::function<void(bool ok, const QJsonObject &result, const QString &error)>;
    using ActionExecutor = std::function<void(const QJsonObject &payload, DoneCallback done)>;

    explicit McpUiNotifier(QObject *parent = nullptr);
    ~McpUiNotifier() override;

    QVariantList messages() const { return _messages; }
    QVariantList pendingApprovals() const;
    int pendingCount() const;
    QString latestSummary() const;

    /// Pushes an operator-visible response message onto the GCS overlay.
    QJsonObject notifyOperator(const QString &title,
                               const QString &message,
                               const QString &level,
                               bool speak);

    /// Registers a pending operator approval request without blocking.
    QJsonObject enqueueApproval(const QString &title,
                                const QString &description,
                                const QString &actionType,
                                const QJsonObject &payload,
                                ActionExecutor executor);

    /// Registers an approval request and waits up to waitTimeoutMs for operator decision + execution.
    /// If the operator does not decide before timeout, resolves with status="pending_confirmation".
    void enqueueApprovalAndWait(const QString &title,
                                const QString &description,
                                const QString &actionType,
                                const QJsonObject &payload,
                                ActionExecutor executor,
                                int waitTimeoutMs,
                                DoneCallback onResolved);

    QJsonObject approvalsSnapshot(const QString &approvalId = QString()) const;

    Q_INVOKABLE void approveAction(const QString &approvalId);
    Q_INVOKABLE void rejectAction(const QString &approvalId, const QString &reason = QString());
    Q_INVOKABLE void dismissMessage(const QString &msgId);
    Q_INVOKABLE void clearMessages();

signals:
    void messagesChanged();
    void pendingApprovalsChanged();

private:
    struct ApprovalRecord {
        QString id;
        QString title;
        QString description;
        QString actionType;
        QJsonObject payload;
        QString status; // "pending", "executing", "approved", "rejected", "failed"
        QString resultMessage;
        QJsonObject resultData;
        qint64 createdAtMs = 0;
        qint64 resolvedAtMs = 0;
        ActionExecutor executor;
        DoneCallback waiter;
        QTimer *waitTimer = nullptr;
    };

    void _notifyWaiter(ApprovalRecord &rec, bool ok, const QJsonObject &result, const QString &error);

    QVariantList _messages;
    QList<ApprovalRecord> _approvals;
    static constexpr int kMaxMessages = 30;
    static constexpr int kMaxApprovals = 50;
};
