import Foundation
import IOKit.pwr_mgt
import PerchCore

/// Whether someone else may be looking at this screen, or you are watching something on it.
@MainActor func isShowtime(front: Int32?, fullScreen: Bool) -> Bool {
    if Settings.hidesOnShares, isWatched() { return true }
    var found: Unmanaged<CFDictionary>?
    guard IOPMCopyAssertionsByProcess(&found) == kIOReturnSuccess, let all = found?.takeRetainedValue() as? [Int: [[String: Any]]] else { return false }
    let reasons = all.flatMap { pid, held in
        held.map { reason in
            let type = reason[kIOPMAssertionTypeKey] as? String
            return Reason(pid: Int32(pid), app: reason["Process Name"] as? String ?? "", text: reason[kIOPMAssertionNameKey] as? String ?? "",
                          keepsDisplayOn: type == kIOPMAssertPreventUserIdleDisplaySleep || type == kIOPMAssertionTypeNoDisplaySleep,
                          onBehalfOf: (reason["AssertionOnBehalfOfPID"] as? Int).map(Int32.init))
        }
    }
    return PerchCore.isShowtime(reasons, front: front, fullScreen: fullScreen, hidesOnCalls: Settings.hidesOnShares)
}

/// macOS knows when the screen is shared or recorded, but offers apps no official way to ask.
/// This looks the answer up by name. If Apple ever removes it, calls and videos are still noticed.
@MainActor private let isWatched: () -> Bool = {
    typealias Question = @convention(c) () -> Bool
    let library = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY)
    guard let answer = dlsym(library, "CGSIsScreenWatcherPresent") else { return { false } }
    return unsafeBitCast(answer, to: Question.self)
}()
