#include "McpUiNotifier.h"

#include <QtCore/QDateTime>
#include <QtCore/QTimer>
#include <QtCore/QUuid>

#include "AudioOutput.h"
#include "QGCLoggingCategory.h"

QGC_LOGGING_CATEGORY(McpUiNotifierLog, "McpBridge.UiNotifier")

McpUiNotifier::McpUiNotifier(QObject *parent)
    : QObject(parent)
{
}

McpUiNotifier::~McpUiNotifier()
{
    for (ApprovalRecord &rec : _approvals) {
        _notifyWaiter(rec, false, {}, QStringLiteral("GCS shutting down"));
    }
    _approvals.clear();
}

QVariantList McpUiNotifier::pendingApprovals() const
{
    QVariantList out;
    for (const ApprovalRecord &rec : _approvals) {
        if (rec.status != QLatin1String("pending") && rec.status != QLatin1String("executing")) {
            continue;
        }
        out.append(QVariantMap{
            {QStringLiteral("id"), rec.id},
            {QStringLiteral("title"), rec.title},
            {QStringLiteral("description"), rec.description},
            {QStringLiteral("actionType"), rec.actionType},
            {QStringLiteral("status"), rec.status},
            {QStringLiteral("createdAtMs"), rec.createdAtMs},
            {QStringLiteral("payload"), rec.payload.toVariantMap()},
        });
    }
    return out;
}

int McpUiNotifier::pendingCount() const
{
    int count = 0;
    for (const ApprovalRecord &rec : _approvals) {
        if (rec.status == QLatin1String("pending") || rec.status == QLatin1String("executing")) {
            ++count;
        }
    }
    return count;
}

QString McpUiNotifier::latestSummary() const
{
    if (_messages.isEmpty()) {
        return {};
    }
    const QVariantMap first = _messages.first().toMap();
    const QString title = first.value(QStringLiteral("title")).toString();
    const QString msg = first.value(QStringLiteral("message")).toString();
    return title.isEmpty() ? msg : QStringLiteral("%1: %2").arg(title, msg);
}

QJsonObject McpUiNotifier::notifyOperator(const QString &title,
                                          const QString &message,
                                          const QString &level,
                                          bool speak)
{
    const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    const QString normalizedLevel = (level == QLatin1String("warning") || level == QLatin1String("critical"))
        ? level
        : QStringLiteral("info");
    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();

    QVariantMap item{
        {QStringLiteral("id"), id},
        {QStringLiteral("title"), title},
        {QStringLiteral("message"), message},
        {QStringLiteral("level"), normalizedLevel},
        {QStringLiteral("timestampMs"), nowMs},
        {QStringLiteral("timeText"), QDateTime::fromMSecsSinceEpoch(nowMs).toString(QStringLiteral("HH:mm:ss"))},
    };
    _messages.prepend(item);
    while (_messages.size() > kMaxMessages) {
        _messages.removeLast();
    }
    emit messagesChanged();

    if (speak && !message.trimmed().isEmpty()) {
        if (AudioOutput *audio = AudioOutput::instance()) {
            audio->say(message);
        }
    }

    qCInfo(McpUiNotifierLog) << "AI notification" << normalizedLevel << title << message;
    return QJsonObject{
        {QStringLiteral("delivered"), true},
        {QStringLiteral("id"), id},
        {QStringLiteral("level"), normalizedLevel},
        {QStringLiteral("timestampMs"), nowMs},
    };
}

void McpUiNotifier::_notifyWaiter(ApprovalRecord &rec, bool ok, const QJsonObject &result, const QString &error)
{
    if (rec.waitTimer) {
        rec.waitTimer->stop();
        rec.waitTimer->deleteLater();
        rec.waitTimer = nullptr;
    }
    if (rec.waiter) {
        DoneCallback cb = std::move(rec.waiter);
        rec.waiter = nullptr;
        cb(ok, result, error);
    }
}

QJsonObject McpUiNotifier::enqueueApproval(const QString &title,
                                           const QString &description,
                                           const QString &actionType,
                                           const QJsonObject &payload,
                                           ActionExecutor executor)
{
    ApprovalRecord rec;
    rec.id = QUuid::createUuid().toString(QUuid::WithoutBraces).left(8);
    rec.title = title;
    rec.description = description;
    rec.actionType = actionType;
    rec.payload = payload;
    rec.status = QStringLiteral("pending");
    rec.createdAtMs = QDateTime::currentMSecsSinceEpoch();
    rec.executor = std::move(executor);

    _approvals.prepend(rec);
    while (_approvals.size() > kMaxApprovals) {
        _notifyWaiter(_approvals.last(), false, {}, QStringLiteral("Evicted from approval queue"));
        _approvals.removeLast();
    }
    emit pendingApprovalsChanged();

    qCInfo(McpUiNotifierLog) << "Queued approval" << rec.id << actionType << title;

    return QJsonObject{
        {QStringLiteral("status"), QStringLiteral("pending_confirmation")},
        {QStringLiteral("approvalId"), rec.id},
        {QStringLiteral("title"), rec.title},
        {QStringLiteral("description"), rec.description},
        {QStringLiteral("actionType"), rec.actionType},
        {QStringLiteral("message"), QStringLiteral("Action queued on GCS UI for operator approval. Call get_pending_actions to check result.")},
    };
}

void McpUiNotifier::enqueueApprovalAndWait(const QString &title,
                                           const QString &description,
                                           const QString &actionType,
                                           const QJsonObject &payload,
                                           ActionExecutor executor,
                                           int waitTimeoutMs,
                                           DoneCallback onResolved)
{
    const QJsonObject queued = enqueueApproval(title, description, actionType, payload, std::move(executor));
    const QString approvalId = queued.value(QStringLiteral("approvalId")).toString();

    for (ApprovalRecord &rec : _approvals) {
        if (rec.id != approvalId) {
            continue;
        }
        rec.waiter = std::move(onResolved);
        rec.waitTimer = new QTimer(this);
        rec.waitTimer->setSingleShot(true);
        connect(rec.waitTimer, &QTimer::timeout, this, [this, approvalId, queued]() {
            for (ApprovalRecord &target : _approvals) {
                if (target.id == approvalId) {
                    if (target.status == QLatin1String("pending")) {
                        QJsonObject timedOut = queued;
                        timedOut.insert(QStringLiteral("note"),
                                        QStringLiteral("Operator has not clicked yet within wait window; request remains on GCS UI. Call get_pending_actions(approval_id) to check later."));
                        _notifyWaiter(target, true, timedOut, {});
                    }
                    break;
                }
            }
        });
        rec.waitTimer->start(qBound(1000, waitTimeoutMs, 120000));
        return;
    }

    if (onResolved) {
        onResolved(true, queued, {});
    }
}

QJsonObject McpUiNotifier::approvalsSnapshot(const QString &approvalId) const
{
    QJsonArray list;
    for (const ApprovalRecord &rec : _approvals) {
        if (!approvalId.isEmpty() && rec.id != approvalId) {
            continue;
        }
        list.append(QJsonObject{
            {QStringLiteral("approvalId"), rec.id},
            {QStringLiteral("title"), rec.title},
            {QStringLiteral("description"), rec.description},
            {QStringLiteral("actionType"), rec.actionType},
            {QStringLiteral("status"), rec.status},
            {QStringLiteral("payload"), rec.payload},
            {QStringLiteral("resultMessage"), rec.resultMessage},
            {QStringLiteral("resultData"), rec.resultData},
            {QStringLiteral("createdAtMs"), rec.createdAtMs},
            {QStringLiteral("resolvedAtMs"), rec.resolvedAtMs},
        });
    }
    return QJsonObject{
        {QStringLiteral("pendingCount"), pendingCount()},
        {QStringLiteral("items"), list},
    };
}

void McpUiNotifier::approveAction(const QString &approvalId)
{
    for (int i = 0; i < _approvals.size(); ++i) {
        ApprovalRecord &rec = _approvals[i];
        if (rec.id != approvalId || rec.status != QLatin1String("pending")) {
            continue;
        }

        if (!rec.executor) {
            rec.status = QStringLiteral("approved");
            rec.resolvedAtMs = QDateTime::currentMSecsSinceEpoch();
            rec.resultMessage = QStringLiteral("Approved (advisory proposal)");
            const QJsonObject out{
                {QStringLiteral("status"), QStringLiteral("approved")},
                {QStringLiteral("approvalId"), rec.id},
                {QStringLiteral("title"), rec.title},
            };
            _notifyWaiter(rec, true, out, {});
            emit pendingApprovalsChanged();
            notifyOperator(QStringLiteral("AI 建议已确认"), rec.title, QStringLiteral("info"), false);
            return;
        }

        rec.status = QStringLiteral("executing");
        emit pendingApprovalsChanged();

        const QJsonObject payloadCopy = rec.payload;
        ActionExecutor exec = rec.executor;
        exec(payloadCopy, [this, approvalId](bool ok, const QJsonObject &result, const QString &error) {
            for (ApprovalRecord &target : _approvals) {
                if (target.id != approvalId) {
                    continue;
                }
                target.status = ok ? QStringLiteral("approved") : QStringLiteral("failed");
                target.resolvedAtMs = QDateTime::currentMSecsSinceEpoch();
                target.resultData = result;
                target.resultMessage = ok ? QStringLiteral("Executed") : error;

                QJsonObject finalOut = result;
                finalOut.insert(QStringLiteral("approvalId"), target.id);
                finalOut.insert(QStringLiteral("status"), target.status);
                finalOut.insert(QStringLiteral("approvedByOperator"), true);
                _notifyWaiter(target, ok, finalOut, error);

                emit pendingApprovalsChanged();
                notifyOperator(
                    ok ? QStringLiteral("AI 操作已执行") : QStringLiteral("AI 操作执行失败"),
                    ok ? target.title : QStringLiteral("%1: %2").arg(target.title, error),
                    ok ? QStringLiteral("info") : QStringLiteral("warning"),
                    false);
                break;
            }
        });
        return;
    }
}

void McpUiNotifier::rejectAction(const QString &approvalId, const QString &reason)
{
    for (ApprovalRecord &rec : _approvals) {
        if (rec.id == approvalId && rec.status == QLatin1String("pending")) {
            rec.status = QStringLiteral("rejected");
            rec.resolvedAtMs = QDateTime::currentMSecsSinceEpoch();
            rec.resultMessage = reason.isEmpty() ? QStringLiteral("Rejected by operator") : reason;
            _notifyWaiter(rec, false, {}, rec.resultMessage);
            emit pendingApprovalsChanged();
            return;
        }
    }
}

void McpUiNotifier::dismissMessage(const QString &msgId)
{
    for (int i = 0; i < _messages.size(); ++i) {
        if (_messages.at(i).toMap().value(QStringLiteral("id")).toString() == msgId) {
            _messages.removeAt(i);
            emit messagesChanged();
            return;
        }
    }
}

void McpUiNotifier::clearMessages()
{
    if (_messages.isEmpty()) {
        return;
    }
    _messages.clear();
    emit messagesChanged();
}
