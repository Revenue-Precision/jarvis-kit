#pragma once

#include "filepicker.h"

// Opens the system's own file panel through Qt Widgets (NSOpenPanel on
// macOS), where there is no desktop portal. Needs a QApplication.
class DialogFilePicker : public FilePicker {
    Q_OBJECT

public:
    explicit DialogFilePicker(QObject *parent = nullptr) : FilePicker(parent) {}

    void pickFolder(const QString &current) override;
    void pickFiles(const QString &current) override;
};
