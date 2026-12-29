#pragma once

#include <QtCore/QJsonObject>
#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QVariant>
#include <QtCore/QVariantMap>

class AiParameterService;
class AiUiNotifier;

/// Coordinates MQTTX-style zero-cursor UI navigation, target highlighting,
/// inline safety confirmations, undoable parameter writes, and return pills.
class AiUiChoreographer : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool active READ active NOTIFY stateChanged)
    Q_PROPERTY(QString phase READ phase NOTIFY stateChanged)
    Q_PROPERTY(QString targetId READ targetId NOTIFY stateChanged)
    Q_PROPERTY(QString title READ title NOTIFY stateChanged)
    Q_PROPERTY(QString detail READ detail NOTIFY stateChanged)
    Q_PROPERTY(QString approvalId READ approvalId NOTIFY stateChanged)
    Q_PROPERTY(QString pageKind READ pageKind NOTIFY stateChanged)
    Q_PROPERTY(QString pageKey READ pageKey NOTIFY stateChanged)
    Q_PROPERTY(QString searchQuery READ searchQuery NOTIFY stateChanged)
    Q_PROPERTY(QString targetObjectName READ targetObjectName NOTIFY stateChanged)
    Q_PROPERTY(bool canReturn READ canReturn NOTIFY stateChanged)
    Q_PROPERTY(QString returnView READ returnView NOTIFY stateChanged)
    Q_PROPERTY(QString returnLabel READ returnLabel NOTIFY stateChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY stateChanged)
    Q_PROPERTY(QString undoLabel READ undoLabel NOTIFY stateChanged)
    Q_PROPERTY(int highlightSeq READ highlightSeq NOTIFY stateChanged)

public:
    explicit AiUiChoreographer(AiParameterService *params,
                               AiUiNotifier *uiNotifier,
                               QObject *parent = nullptr);

    bool active() const { return _active; }
    QString phase() const { return _phase; }
    QString targetId() const { return _targetId; }
    QString title() const { return _title; }
    QString detail() const { return _detail; }
    QString approvalId() const { return _approvalId; }
    QString pageKind() const { return _pageKind; }
    QString pageKey() const { return _pageKey; }
    QString searchQuery() const { return _searchQuery; }
    QString targetObjectName() const { return _targetObjectName; }
    bool canReturn() const { return !_returnView.isEmpty(); }
    QString returnView() const { return _returnView; }
    QString returnLabel() const { return _returnLabel; }
    bool canUndo() const { return _canUndo; }
    QString undoLabel() const { return _undoLabel; }
    int highlightSeq() const { return _highlightSeq; }

    /// Resolves a semantic alias (e.g. "tianditu", "maps", "comm", "ai", "mcp",
    /// "parameters", "BAT_LOW_THR") into a concrete UI navigation step.
    QVariantMap resolveTarget(const QString &target, const QString &query = QString()) const;

    /// Navigates directly to a semantic GCS UI location and highlights it.
    Q_INVOKABLE QVariantMap navigateTo(const QString &target,
                                       const QString &query = QString(),
                                       const QString &reason = QString());

    /// Starts the real-page visual flow for a parameter change / inspection.
    void beginParameterFlow(const QString &paramName,
                            const QString &oldDisplay,
                            const QString &newDisplay,
                            const QString &phase,
                            const QString &approvalId = QString(),
                            int componentId = -1,
                            const QVariant &oldRawValue = QVariant(),
                            const QString &reason = QString());

    /// Updates state after an auto/unrestricted/approved write completes.
    void completeParameterFlow(const QString &paramName,
                               const QString &oldDisplay,
                               const QString &newDisplay,
                               int componentId,
                               const QVariant &oldRawValue,
                               bool ok,
                               const QString &errorMsg = QString());

    Q_INVOKABLE void recordCurrentView(const QString &view);
    Q_INVOKABLE void confirmActiveApproval();
    Q_INVOKABLE void cancelActiveApproval();
    Q_INVOKABLE void undoLastChange();
    Q_INVOKABLE void returnToPreviousView();
    Q_INVOKABLE void dismiss();

signals:
    void stateChanged();
    void navigationRequested(const QVariantMap &step);
    void returnRequested(const QString &view);

private:
    static QString _viewDisplayName(const QString &view);
    void _emitStep(const QString &pageKind,
                   const QString &pageKey,
                   const QString &searchQuery,
                   const QString &targetObjectName,
                   const QString &subAction = QString());
    void _captureReturnViewIfNeeded(const QString &targetView);

    AiParameterService *_params = nullptr;
    AiUiNotifier *_uiNotifier = nullptr;

    bool _active = false;
    QString _phase = QStringLiteral("idle");
    QString _targetId;
    QString _title;
    QString _detail;
    QString _approvalId;
    QString _pageKind;
    QString _pageKey;
    QString _searchQuery;
    QString _targetObjectName;

    QString _currentView = QStringLiteral("fly");
    QString _returnView;
    QString _returnLabel;

    bool _canUndo = false;
    QString _undoParamName;
    int _undoComponentId = -1;
    QVariant _undoOldValue;
    QString _undoLabel;

    int _highlightSeq = 0;
};
