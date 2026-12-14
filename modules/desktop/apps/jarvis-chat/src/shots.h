#pragma once

class QQmlApplicationEngine;

// Development aid: with JARVIS_CHAT_SHOTS=<folder> the app steps through every
// view, saves a PNG of each into the folder and quits. Run it offscreen
// (QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software) so nothing appears on
// screen. JARVIS_CHAT_SHOTS_SIZE=WxH sets the window size (default 1280x820).
// Returns false when the variable isn't set.
bool startScreenshots(QQmlApplicationEngine &engine);
