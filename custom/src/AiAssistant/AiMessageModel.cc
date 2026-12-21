#include "AiMessageModel.h"

AiMessageModel::AiMessageModel(QObject *parent)
    : QAbstractListModel(parent)
{
}

int AiMessageModel::rowCount(const QModelIndex &parent) const
{
    if (parent.isValid()) {
        return 0;
    }
    return _items.size();
}

QVariant AiMessageModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= _items.size()) {
        return {};
    }
    const AiChatMessageItem &item = _items.at(index.row());
    switch (role) {
    case IdRole: return item.id;
    case RoleRole: return item.role;
    case ContentRole: return item.content;
    case ToolNameRole: return item.toolName;
    case ToolArgsRole: return item.toolArgs;
    case ToolResultRole: return item.toolResult;
    case StatusRole: return item.status;
    case DurationTextRole: return item.durationText;
    case ToolCountRole: return item.toolCount;
    case TimeTextRole: return item.timeText;
    default: return {};
    }
}

QHash<int, QByteArray> AiMessageModel::roleNames() const
{
    return {
        {IdRole, "msgId"},
        {RoleRole, "msgRole"},
        {ContentRole, "msgContent"},
        {ToolNameRole, "toolName"},
        {ToolArgsRole, "toolArgs"},
        {ToolResultRole, "toolResult"},
        {StatusRole, "msgStatus"},
        {DurationTextRole, "durationText"},
        {ToolCountRole, "toolCount"},
        {TimeTextRole, "timeText"},
    };
}

void AiMessageModel::appendMessage(const AiChatMessageItem &item)
{
    if (_items.size() >= kMaxItems) {
        beginRemoveRows(QModelIndex(), 0, 0);
        _items.removeFirst();
        endRemoveRows();
    }
    const int row = _items.size();
    beginInsertRows(QModelIndex(), row, row);
    _items.append(item);
    endInsertRows();
    emit countChanged();
}

void AiMessageModel::updateToolMessage(const QString &id,
                                       const QString &status,
                                       const QString &toolResult,
                                       const QString &durationText)
{
    for (int i = _items.size() - 1; i >= 0; --i) {
        if (_items.at(i).id == id) {
            AiChatMessageItem &item = _items[i];
            QList<int> changed;
            if (item.status != status) {
                item.status = status;
                changed.append(StatusRole);
            }
            if (!toolResult.isEmpty() && item.toolResult != toolResult) {
                item.toolResult = toolResult;
                changed.append(ToolResultRole);
            }
            if (!durationText.isEmpty() && item.durationText != durationText) {
                item.durationText = durationText;
                changed.append(DurationTextRole);
            }
            if (!changed.isEmpty()) {
                const QModelIndex idx = index(i);
                emit dataChanged(idx, idx, changed);
            }
            return;
        }
    }
}

void AiMessageModel::updateStreamingMessage(const QString &id,
                                            const QString &content,
                                            const QString &status,
                                            const QString &durationText,
                                            int toolCount)
{
    for (int i = _items.size() - 1; i >= 0; --i) {
        if (_items.at(i).id == id) {
            AiChatMessageItem &item = _items[i];
            QList<int> changed;
            if (item.content != content) {
                item.content = content;
                changed.append(ContentRole);
            }
            if (!status.isEmpty() && item.status != status) {
                item.status = status;
                changed.append(StatusRole);
            }
            if (!durationText.isEmpty() && item.durationText != durationText) {
                item.durationText = durationText;
                changed.append(DurationTextRole);
            }
            if (toolCount >= 0 && item.toolCount != toolCount) {
                item.toolCount = toolCount;
                changed.append(ToolCountRole);
            }
            if (!changed.isEmpty()) {
                const QModelIndex idx = index(i);
                emit dataChanged(idx, idx, changed);
            }
            return;
        }
    }
}

void AiMessageModel::clear()
{
    if (_items.isEmpty()) {
        return;
    }
    beginResetModel();
    _items.clear();
    endResetModel();
    emit countChanged();
}

