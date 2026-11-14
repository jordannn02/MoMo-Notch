import AppKit
import Combine
import ServiceManagement

@MainActor
final class LaunchAtLoginService: ObservableObject {
  static let shared = LaunchAtLoginService()
  @Published private(set) var status = SMAppService.mainApp.status
  @Published private(set) var updating = false
  @Published var errorMessage: String?
  var enabled: Bool { status == .enabled || status == .requiresApproval }
  var detail: String {
    switch status {
    case .enabled: return "登入 Mac 後自動開啟 MoMo Notch。"
    case .requiresApproval: return "請到系統設定允許 MoMo Notch 在登入時開啟。"
    case .notFound: return "登入啟動服務尚未註冊，可使用開關設定。"
    case .notRegistered: return "登入 Mac 後自動開啟 MoMo Notch。"
    @unknown default: return "可在系統設定的「登入項目」查看狀態。"
    }
  }
  private init() {}
  func refresh() { status = SMAppService.mainApp.status }
  func setEnabled(_ enabled: Bool) {
    guard !updating, enabled != self.enabled else { return }
    updating = true
    Task {
      defer { refresh(); updating = false }
      do {
        if enabled { try SMAppService.mainApp.register() }
        else { try await SMAppService.mainApp.unregister() }
      } catch { errorMessage = "無法變更登入啟動設定：\(error.localizedDescription)" }
    }
  }
  func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
