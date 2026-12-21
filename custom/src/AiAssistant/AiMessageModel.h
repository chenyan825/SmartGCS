#pragma once

#include <QtCore/QAbstractListModel>
#include <QtCore/QString>
#include <QtCore/QVector>

struct AiChatMessageItem {
    QString id;
    QString role;
    QString content;
    QString toolName;
    QString toolArgs;
    QString toolResult;
    QString status;
    QString durationText;
    int toolCount = 0;
    QString timeText;
};

/// Incremental QAbstractListModel so streaming token updates mutate only the active row
/// without tearing down or recreating existing ListView delegates (zero scroll jitter).
class AiMessageModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)

public:
    enum Roles {
        IdRole = Qt::UserRole + 1,
        RoleRole,
        ContentRole,
        ToolNameRole,
        ToolArgsRole,
        ToolResultRole,
        StatusRole,
        DurationTextRole,
        ToolCountRole,
        TimeTextRole,
    };

    explicit AiMessageModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    void appendMessage(const AiChatMessageItem &item);
    void updateToolMessage(const QString &id,
                           const QString &status,
                           const QString &toolResult,
                           const QString &durationText);
    void updateStreamingMessage(const QString &id,
                                const QString &content,
                                const QString &status,
                                const QString &durationText,
                                int toolCount);
    void clear();

signals:
    void countChanged();

private:
    QVector<AiChatMessageItem> _items;
    static constexpr int kMaxItems = 120;
};

