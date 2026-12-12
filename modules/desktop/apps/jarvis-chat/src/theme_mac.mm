// macOS only: the accessibility display settings the Mac palette follows
// (Reduce Motion, Increase Contrast), and the window's unified title bar.
#import <AppKit/AppKit.h>

#include <QGuiApplication>
#include <QObject>
#include <QPointer>
#include <QWindow>

bool jarvisMacReduceMotion() {
    return [[NSWorkspace sharedWorkspace] accessibilityDisplayShouldReduceMotion];
}

bool jarvisMacIncreaseContrast() {
    return [[NSWorkspace sharedWorkspace] accessibilityDisplayShouldIncreaseContrast];
}

// Calls changed(receiver) whenever the accessibility display options change,
// for as long as the receiver lives.
void jarvisMacWatchAccessibility(QObject *receiver, void (*changed)(QObject *)) {
    QPointer<QObject> guard(receiver);
    NSNotificationCenter *center = [[NSWorkspace sharedWorkspace] notificationCenter];
    [center addObserverForName:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
                        (void)note;
                        if (guard)
                            changed(guard.data());
                    }];
}

// The window as Mac apps draw it: the content runs under a transparent title
// bar, and an empty unified toolbar makes the band 52 pt tall with the
// traffic lights centred in it. The QML draws the sidebar and the toolbar row
// there. Returns false (and changes nothing) when the window isn't there yet.
bool jarvisMacUnifyTitleBar(QWindow *window) {
    // Only a real Mac window has an NSView behind winId(). Run with
    // QT_QPA_PLATFORM=offscreen (tests, snapshots) it is a plain number, and
    // treating it as an NSView crashed the app at start.
    if (!window || QGuiApplication::platformName() != QLatin1String("cocoa"))
        return false;
    NSView *view = reinterpret_cast<NSView *>(window->winId());
    NSWindow *nsWindow = view ? view.window : nil;
    if (!nsWindow)
        return false;
    nsWindow.styleMask |= NSWindowStyleMaskFullSizeContentView;
    nsWindow.titlebarAppearsTransparent = YES;
    nsWindow.titleVisibility = NSWindowTitleHidden;
    if (!nsWindow.toolbar) {
        NSToolbar *toolbar = [[NSToolbar alloc] initWithIdentifier:@"jarvis-chat-main"];
        toolbar.displayMode = NSToolbarDisplayModeIconOnly;
        nsWindow.toolbar = toolbar;
        [toolbar release];
    }
    nsWindow.toolbarStyle = NSWindowToolbarStyleUnified;
    return true;
}
