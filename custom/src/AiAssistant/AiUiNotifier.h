#pragma once

#include <QtCore/QJsonArray>
#include <QtCore/QJsonObject>
#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QVariantList>
#include <functional>

class QTimer;

/// Stores AI notifications and manages operator approval requests for sensitive actions.
class AiUiNotifier : public QObject
{
    Q_OBJECT

    Q_PROPERTY(QVariantList pendingApprovals READ pendingApprovals NOTIFY pendingApprovalsChanged)
    Q_PROPERTY(int pendingCount READ pendingCount NOTIFY pendingApprovalsChanged)

public:
    using DoneCallback = std::function<void(bool ok, const QJsonObject &result, const QString &error)>;
    using ActionExecutor = std::function<void(const QJsonObject &payload, DoneCallback done)>;

    explicit AiUiNotifier(QObject *parent = nullptr);
    ~AiUiNotifier() override;

    QVariantList pendingApprovals() const;
    int pendingCount() const;

    /// Logs a notification (and optionally speaks via TTS). Emits notificationPosted for sidebar display.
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

signals:
    void pendingApprovalsChanged();
    void notificationPosted(const QString &title, const QString &message, const QString &level);
    void approvalFinished(const QString &approvalId, const QString &status, const QString &title, const QString &detail);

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

    QList<ApprovalRecord> _approvals;
    static constexpr int kMaxApprovals = 50;
};

