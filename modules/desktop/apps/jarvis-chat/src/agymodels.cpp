#include "agymodels.h"

#include <QRegularExpression>
#include <algorithm>
#include <cstdlib>

namespace {
const QStringList kLevels{"low", "medium", "high", "xhigh", "max"};
}

QList<AgyFamily> AgyModels::parse(const QByteArray &output) {
    static const QRegularExpression withLevel(R"(^(.*\S)\s*\((low|medium|high|xhigh|max)\)$)",
                                              QRegularExpression::CaseInsensitiveOption);
    QList<AgyFamily> families;
    auto familyFor = [&families](const QString &id, const QString &label) -> AgyFamily & {
        for (auto &family : families)
            if (family.id == id)
                return family;
        families.append({id, label, {}, {}});
        return families.last();
    };
    for (const QByteArray &raw : output.split('\n')) {
        const QString line = QString::fromUtf8(raw).trimmed();
        const int tab = line.indexOf('\t');
        if (tab <= 0)
            continue;
        const QString id = line.left(tab).trimmed();
        const QString label = line.mid(tab + 1).trimmed();
        static const QRegularExpression validId("^gemini[a-z0-9.-]*$");
        if (!validId.match(id).hasMatch() || label.isEmpty())
            continue;
        const auto match = withLevel.match(label);
        const QString level = match.hasMatch() ? match.captured(2).toLower() : QString();
        if (!level.isEmpty() && id.endsWith("-" + level)) {
            AgyFamily &family = familyFor(id.left(id.size() - level.size() - 1), match.captured(1));
            if (!family.efforts.contains(level))
                family.efforts.append(level);
            family.models.insert(level, id);
        } else {
            familyFor(id, label).models.insert(QString(), id);
        }
    }
    for (auto &family : families)
        std::sort(family.efforts.begin(), family.efforts.end(),
                  [](const QString &a, const QString &b) { return kLevels.indexOf(a) < kLevels.indexOf(b); });
    return families;
}

QByteArray AgyModels::builtIn() {
    return "gemini-4-neon-low\tGemini 4 Neon (Low)\n"
           "gemini-4-neon-medium\tGemini 4 Neon (Medium)\n"
           "gemini-4-neon-high\tGemini 4 Neon (High)\n"
           "gemini-4-neon-xhigh\tGemini 4 Neon (XHigh)\n"
           "gemini-4-carbon-low\tGemini 4 Carbon (Low)\n"
           "gemini-4-carbon-medium\tGemini 4 Carbon (Medium)\n"
           "gemini-4-carbon-high\tGemini 4 Carbon (High)\n"
           "gemini-4-hydrogen-low\tGemini 4 Hydrogen (Low)\n"
           "gemini-4-hydrogen-medium\tGemini 4 Hydrogen (Medium)\n"
           "gemini-4-hydrogen-high\tGemini 4 Hydrogen (High)\n"
           "gemini-4-hydrogen-xhigh\tGemini 4 Hydrogen (XHigh)\n"
           "gemini-pro-orchestrator-neon\tOrchestrator (Neon)\n"
           "gemini-pro-orchestrator\tOrchestrator (Carbon)\n"
           "gemini-pro-orchestrator-argon\tOrchestrator (Argon)\n";
}

QString AgyModels::effortFor(const AgyFamily &family, const QString &effort) {
    if (family.efforts.isEmpty())
        return {};
    if (effort == "max")
        return family.efforts.last();
    const int wanted = kLevels.indexOf(effort.isEmpty() ? QStringLiteral("high") : effort);
    QString best = family.efforts.first();
    int bestDistance = 99;
    for (const QString &level : family.efforts) {
        const int distance = std::abs(kLevels.indexOf(level) - (wanted < 0 ? 2 : wanted));
        if (distance <= bestDistance) {  // the list goes up, so a tie picks the higher one
            best = level;
            bestDistance = distance;
        }
    }
    return best;
}

QString AgyModels::modelFor(const AgyFamily &family, const QString &effort) {
    return family.models.value(effortFor(family, effort), family.id);
}
