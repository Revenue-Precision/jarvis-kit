#include "agyusage.h"

#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTimer>

namespace {
constexpr int kTimeoutMs = 20000;
}

AgyUsage::AgyUsage(const QString &agy, QObject *parent) : QObject(parent), m_agy(agy) {
    if (m_agy.isEmpty())
        m_state = "off";
}

AgyUsage::~AgyUsage() {
    if (m_process) {
        m_process->disconnect(this);
        m_process->kill();
        m_process->waitForFinished(500);
    }
}

QVariantList AgyUsage::parse(const QByteArray &json) {
    // Tolerate a line or two of chatter before the JSON.
    const qsizetype start = json.indexOf('{');
    const QJsonObject root = QJsonDocument::fromJson(start < 0 ? json : json.mid(start)).object();
    const QJsonArray groups = root.value("command").toObject().value("data").toObject().value("groups").toArray();
    QVariantList list;
    for (const auto &g : groups) {
        const QJsonObject group = g.toObject();
        const QString name = group.value("name").toString().trimmed();
        if (name.isEmpty())
            continue;
        QString models = group.value("description").toString().trimmed();
        static const QString prefix = QStringLiteral("Models within this group:");
        if (models.startsWith(prefix))
            models = models.mid(prefix.size()).trimmed();
        if (models.endsWith('.'))
            models.chop(1);
        QVariantList buckets;
        for (const auto &b : group.value("buckets").toArray()) {
            const QJsonObject bucket = b.toObject();
            const QJsonValue remaining = bucket.value("remaining_fraction");
            if (!remaining.isDouble())
                continue;
            const double used = qBound(0.0, 1.0 - remaining.toDouble(), 1.0);
            // A limit that hasn't been touched reports the epoch: nothing used, nothing to reset.
            const QDateTime reset = QDateTime::fromString(bucket.value("reset_time").toString(), Qt::ISODate);
            const bool live = reset.isValid() && reset.date().year() > 1970;
            buckets.append(QVariantMap{{"id", bucket.value("id").toString()},
                                       {"window", bucket.value("window").toString()},
                                       {"used", live ? used : 0.0},
                                       {"reset", live ? reset.toMSecsSinceEpoch() : qint64(0)}});
        }
        // The short window first, the way Claude shows its own.
        std::stable_sort(buckets.begin(), buckets.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value("window").toString() == "5h" && b.toMap().value("window").toString() != "5h";
        });
        if (buckets.isEmpty())
            continue;
        list.append(QVariantMap{{"name", name}, {"models", models}, {"buckets", buckets}});
    }
    return list;
}

void AgyUsage::refresh() {
    if (m_agy.isEmpty() || m_process)
        return;
    auto *process = new QProcess(this);
    m_process = process;
    process->setProcessChannelMode(QProcess::SeparateChannels);
    process->setWorkingDirectory(QDir::homePath());
    QTimer::singleShot(kTimeoutMs, process, [process] { process->kill(); });
    connect(process, &QProcess::finished, this, [this, process](int code, QProcess::ExitStatus status) {
        const QByteArray out = process->readAllStandardOutput();
        process->deleteLater();
        take(out, status == QProcess::NormalExit && code == 0);
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        process->deleteLater();
        take({}, false);
    });
    process->start(m_agy, {"usage", "--json"});
    process->closeWriteChannel();
    emit changed();
}

void AgyUsage::take(const QByteArray &out, bool ok) {
    m_process.clear();
    const QVariantList groups = ok ? parse(out) : QVariantList();
    m_groups = groups;
    m_state = groups.isEmpty() ? "off" : "ok";
    m_peak = 0;
    m_peakGroup.clear();
    m_peakWindow.clear();
    for (const auto &g : groups)
        for (const auto &b : g.toMap().value("buckets").toList()) {
            const QVariantMap bucket = b.toMap();
            if (bucket.value("used").toDouble() > m_peak || m_peakGroup.isEmpty()) {
                m_peak = bucket.value("used").toDouble();
                m_peakGroup = g.toMap().value("name").toString();
                m_peakWindow = bucket.value("window").toString();
            }
        }
    emit changed();
}
