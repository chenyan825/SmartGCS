#pragma once

#include <QtCore/QObject>
#include <QtCore/QVariantList>
#include <QtGui/QVector3D>
#include <QtPositioning/QGeoCoordinate>
#include <QtQmlIntegration/QtQmlIntegration>

class Vehicle;

class TrajectoryPoints : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("")
public:
    TrajectoryPoints(Vehicle* vehicle, QObject* parent = nullptr);

    Q_INVOKABLE QVariantList list(void) const { return _points; }

    void start(void);
    void stop(void);

public slots:
    void clear(void);

signals:
    void pointAdded(QGeoCoordinate coordinate);
    void updateLastPoint(QGeoCoordinate coordinate);
    void pointsCleared(void);
    void pathReplaced(void);

private slots:
    void _vehicleCoordinateChanged(QGeoCoordinate coordinate);

private:
    Vehicle* _vehicle;
    QVariantList _points;
    QGeoCoordinate _lastPoint;
    QVector3D _lastDirection;                           ///< Unit direction of the last segment in local east/north/up coordinates

    static constexpr double _distanceTolerance = 2.0;   ///< Meters (3D)
    static constexpr double _directionTolerance = 1.5;  ///< Degrees
    static constexpr qsizetype _maxPoints = 2000;       ///< Sliding window cap to prevent unbounded RAM/GPU growth
    static constexpr qsizetype _trimBatch = 250;        ///< Drop oldest batch together to keep amortized cost O(1)
};
