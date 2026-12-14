#pragma once

#include <QByteArray>
#include <QList>
#include <QMap>
#include <QString>
#include <QStringList>

// One Gemini model family from `agy models`, e.g. Gemini 4 Carbon with its
// low/medium/high variants (gemini-4-carbon-low, ...). An Orchestrator has no
// effort variants: its id is the model itself.
struct AgyFamily {
    QString id;                    // gemini-4-carbon, or gemini-pro-orchestrator-neon
    QString label;                 // Gemini 4 Carbon, or Orchestrator (Neon)
    QStringList efforts;           // low, medium, high, xhigh (in that order); empty when there are none
    QMap<QString, QString> models; // effort -> full model id

    bool operator==(const AgyFamily &other) const {
        return id == other.id && label == other.label && efforts == other.efforts && models == other.models;
    }
};

namespace AgyModels {
// `agy models` output: "id<TAB>Label (Effort)" per line. Only Gemini models are
// kept (Claude has its own entries), grouped by family in the order listed.
QList<AgyFamily> parse(const QByteArray &output);
// What agy listed when this was written, for when it's slow or fails.
QByteArray builtIn();
// The effort level a family really runs at: the one asked for, or the
// nearest it has (ties go up); high when none is asked for; max is its top
// level. Empty when the family has no levels.
QString effortFor(const AgyFamily &family, const QString &effort);
// The full model id to pass to `agy --model`.
QString modelFor(const AgyFamily &family, const QString &effort);
}
