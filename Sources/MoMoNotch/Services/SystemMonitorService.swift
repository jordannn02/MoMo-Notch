import AppKit
import Combine
import CoreAudio
import Darwin
import IOKit.ps

private struct MonitorSnapshot: Equatable, Sendable {
  var cpu: Double = 0
  var memory: Double = 0
  var battery: Double = 0
  var charging = false
  var volume: Double = 0
}

// State is used only on the service's serial sampling queue.
private final class MonitorSampler: @unchecked Sendable {
  private var previousCPU: [UInt32]?
  func reset() { previousCPU = nil }
  func read(previous: MonitorSnapshot) -> MonitorSnapshot {
    var result = previous
    var cpu = host_cpu_load_info()
    var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
    let cpuStatus = withUnsafeMutablePointer(to: &cpu) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) } }
    if cpuStatus == KERN_SUCCESS {
      let ticks = [cpu.cpu_ticks.0, cpu.cpu_ticks.1, cpu.cpu_ticks.2, cpu.cpu_ticks.3]
      if let old = previousCPU {
        let delta = zip(ticks, old).map { UInt64($0 &- $1) }
        let total = delta.reduce(0, +)
        if total > 0 { result.cpu = min(1, max(0, 1 - Double(delta[Int(CPU_STATE_IDLE)]) / Double(total))) }
      }
      previousCPU = ticks
    }
    var stats = vm_statistics64()
    count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
    let memoryStatus = withUnsafeMutablePointer(to: &stats) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) } }
    if memoryStatus == KERN_SUCCESS {
      let used = UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
      let total = ProcessInfo.processInfo.physicalMemory
      if total > 0 { result.memory = min(1, Double(used) * Double(vm_kernel_page_size) / Double(total)) }
    }
    if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
       let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
       let source = sources.first,
       let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
       let current = values[kIOPSCurrentCapacityKey] as? Double,
       let maximum = values[kIOPSMaxCapacityKey] as? Double, maximum > 0 {
      result.battery = min(1, max(0, current / maximum))
      result.charging = values[kIOPSIsChargingKey] as? Bool ?? false
    } else { result.battery = 0; result.charging = false }
    if let value = Self.readVolume() { result.volume = value }
    return result
  }
  static func outputDevice() -> AudioDeviceID? {
    var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr && device != 0 ? device : nil
  }
  static func volumeAddress() -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
  }
  static func readVolume() -> Double? {
    guard let device = outputDevice() else { return nil }
    var address = volumeAddress(), scalar = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
    if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &scalar) == noErr { return Double(scalar) }
    var channels: [Float32] = []
    for channel in 1...2 {
      address.mElement = AudioObjectPropertyElement(channel); size = UInt32(MemoryLayout<Float32>.size)
      if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &scalar) == noErr { channels.append(scalar) }
    }
    return channels.isEmpty ? nil : Double(channels.reduce(0, +) / Float32(channels.count))
  }
}

@MainActor
final class SystemMonitorService: ObservableObject {
  static let shared = SystemMonitorService()
  @Published private var snapshot = MonitorSnapshot()
  var cpuUsage: Double { snapshot.cpu }
  var memoryUsage: Double { snapshot.memory }
  var batteryLevel: Double { snapshot.battery }
  var isCharging: Bool { snapshot.charging }
  var volume: Double { snapshot.volume }
  private let sampler = MonitorSampler()
  private let queue = DispatchQueue(label: "MoMoNotch.monitor", qos: .utility)
  private var timer: Timer?
  private var visibleClients = 0
  private var generation = 0
  private var inFlight = false
  private var pending = false
  private var volumeRevision = 0
  private init() {}
  func acquire() { visibleClients += 1; start() }
  func release() {
    visibleClients = max(0, visibleClients - 1)
    if visibleClients == 0 {
      timer?.invalidate(); timer = nil; generation += 1; pending = false
      let sampler = self.sampler
      queue.async { sampler.reset() }
    }
  }
  func start() {
    guard timer == nil else { return }
    scheduleSample()
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.scheduleSample() }
    }
  }
  private func scheduleSample() {
    if inFlight { pending = true; return }
    inFlight = true
    let sampler = self.sampler, previous = snapshot, epoch = generation, volumeRevision = self.volumeRevision
    queue.async { [weak self] in
      var result = sampler.read(previous: previous)
      Task { @MainActor in
        guard let self else { return }
        self.inFlight = false
        if epoch == self.generation {
          if volumeRevision != self.volumeRevision { result.volume = self.snapshot.volume }
          if result != self.snapshot { self.snapshot = result }
        }
        if self.pending && self.timer != nil { self.pending = false; self.scheduleSample() }
      }
    }
  }
  func setVolume(_ value: Double) {
    guard value.isFinite, let device = MonitorSampler.outputDevice() else { return }
    var scalar = Float32(max(0, min(value, 1)))
    var address = MonitorSampler.volumeAddress()
    let size = UInt32(MemoryLayout<Float32>.size)
    if AudioObjectSetPropertyData(device, &address, 0, nil, size, &scalar) == noErr {
      volumeRevision += 1
      var updated = snapshot; updated.volume = Double(scalar)
      if updated != snapshot { snapshot = updated }
    } else {
      for channel in 1...2 {
        address.mElement = AudioObjectPropertyElement(channel)
        _ = AudioObjectSetPropertyData(device, &address, 0, nil, size, &scalar)
      }
      volumeRevision += 1
      if let actual = MonitorSampler.readVolume() {
        var updated = snapshot; updated.volume = actual
        if updated != snapshot { snapshot = updated }
      }
    }
  }
}
