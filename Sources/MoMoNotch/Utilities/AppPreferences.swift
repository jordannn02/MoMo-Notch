import Foundation

enum AppPreferences {
  #if DEBUG
  static let isUIFixture: Bool = {
    let environment = ProcessInfo.processInfo.environment
    guard environment["MOMO_NOTCH_UI_FIXTURE"] == "1" else { return false }
    // Fixture controls can persist notes, todos and shelf entries. Require the
    // Foundation home override as well as the separate defaults suite.
    guard let home = environment["CFFIXED_USER_HOME"] else {
      fatalError("UI fixtures require an isolated CFFIXED_USER_HOME under /tmp.")
    }
    let isolatedHome = URL(fileURLWithPath: home).standardizedFileURL.resolvingSymlinksInPath()
    let temporaryRoot = URL(fileURLWithPath: "/tmp").resolvingSymlinksInPath().path + "/"
    guard isolatedHome.path.hasPrefix(temporaryRoot),
      URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.resolvingSymlinksInPath() == isolatedHome else {
      fatalError("UI fixture Foundation storage is not isolated under /tmp.")
    }
    return true
  }()
  #endif

  static let standard: UserDefaults = {
    #if DEBUG
    if isUIFixture {
      return UserDefaults(suiteName: "com.momo.notch.ui-fixture")!
    }
    #endif
    return UserDefaults.standard
  }()
}
