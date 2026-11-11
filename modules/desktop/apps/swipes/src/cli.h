#pragma once

#include <QStringList>

#include "gestures.h"

// The commands that need no window: the ones Hyprland runs on a swipe
// (`swipes do`) and the ones an agent or script uses to change the gestures.
namespace Cli {

bool handles(const QString &command);
int run(const QStringList &arguments, const Gestures::Paths &paths);

}  // namespace Cli
