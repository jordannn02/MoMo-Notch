#if DEBUG
import Foundation

// Synthetic UI data is available only in debug builds and only when explicitly requested.
@MainActor
enum ClickTestFixtures {
  static let enabled = AppPreferences.isUIFixture

  static func prepareIfRequested() {
    guard enabled else { return }
    let defaults = AppPreferences.standard
    defaults.removePersistentDomain(forName: "com.momo.notch.ui-fixture")
    defaults.set(false, forKey: "hoverOpen")
    defaults.set(false, forKey: "glass")
    defaults.set(false, forKey: "screenSharingPrivate")
    defaults.set(false, forKey: "haptics")
    defaults.set(false, forKey: "MoMoNotch.timerSoundEnabled")
    defaults.set(Workspace.allCases.map(\.rawValue), forKey: "visibleWorkspaces")
    MediaService.shared.start()
    CalendarService.shared.refresh()
    UtilityStore.shared.refreshShortcuts()
  }
}
#endif
