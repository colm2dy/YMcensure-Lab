// SPDX-License-Identifier: MIT
#import "YMCAuraArtwork.h"
#import "YMCAuraAudio.h"

void YMCOpenCoverSettings(UIViewController *presenter, void (^closed)(void));
// Only Lab passes an existing user-imported file and a paused-player callback.
// The main menu always opens the system document chooser and offers WAV export.
void YMCOpenFileEqualizer(UIViewController *presenter, NSURL *imported,
                          BOOL (^apply)(YMCAuraRenderedFile *), void (^closed)(void));
