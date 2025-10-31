//
//  LocationVM.swift
//  MarkOnce_SwiftUI
//
//  Created by Qing Wang on 2025/5/24.
//  Copyright © 2025 Tim. All rights reserved.
//

import CoreLocation
import Combine
import MKCoreTypes

// MARK: - CodableLocationCoordinate2D
/// `CodableLocationCoordinate2D` 结构体用于将 `CLLocationCoordinate2D` 转换为可编码和解码的格式，
/// 以便可以将其存储在 `UserDefaults` 中或通过网络传输。
struct CodableLocationCoordinate2D: Codable {
    var latitude: CLLocationDegrees  // 纬度
    var longitude: CLLocationDegrees // 经度

    /// 从 `CLLocationCoordinate2D` 初始化。
    init(coordinate: CLLocationCoordinate2D) {
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
    }

    /// 将自身转换回 `CLLocationCoordinate2D`。
    var clLocationCoordinate2D: CLLocationCoordinate2D {
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
// MARK: - LocationManager
/// `LocationManager` 类负责处理地理位置的获取、权限管理以及位置数据的持久化。
/// 它是一个遵循 `ObservableObject` 协议的类，因此可以在 SwiftUI 视图中作为 `@StateObject` 或 `@ObservedObject` 使用。
/// 位置更新和授权状态的改变会通过 `@Published` 属性发布，SwiftUI 视图可以订阅这些属性以响应变化。
/// 同时，它也提供了 `async/await` 接口，允许调用者以同步方式等待位置结果。
@Observable
class LBSManager: NSObject, CLLocationManagerDelegate {
    private let locationManager = CLLocationManager() // CoreLocation 的核心管理器实例
    private let defaultLocation = CLLocationCoordinate2D(latitude: 39.9042, longitude: 116.4074) // 默认地理位置（例如：北京天安门）
    private let lastKnownLocationKey = "lastKnownLocation_v1" // 用于在 UserDefaults 中存储上一次已知位置的键名

    // MARK: - Published Properties
    /// 当前获取到的地理位置坐标。如果尚未获取或获取失败，可能为 `nil`。
    /// SwiftUI 视图可以观察此属性以更新显示。
    var currentLocation: CLLocationCoordinate2D?

    // MARK: - Private Properties
    @ObservationIgnored
    private var cancellables = Set<AnyCancellable>() // 用于存储 Combine 订阅，以便在 deinit 时取消

    // 用于支持 async/await 的 Continuations
    /// 当等待授权状态改变时，用于恢复 `async` 函数的 `CheckedContinuation`。
    private var authorizationContinuation: CheckedContinuation<CLAuthorizationStatus, Never>?
    /// 当等待位置数据更新时，用于恢复 `async` 函数的 `CheckedContinuation`。
    private var locationContinuation: CheckedContinuation<CLLocationCoordinate2D, Never>?

    // MARK: - Initialization
    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest // 设置期望的定位精度，可以根据需求调整

        // 初始化时，加载上一次成功保存的地理位置；如果不存在，则使用默认位置。
        loadLastKnownLocation()
    }

    // MARK: - 公开方法 (Public Methods)

    /// 用户主动触发获取当前地理位置的请求（传统回调方式）。
    /// 这是一个异步操作。调用此方法后，位置管理器会开始尝试获取位置。
    /// 获取到的位置（或错误）将通过 `CLLocationManagerDelegate` 的回调方法异步处理，
    /// 并更新 `@Published` 的 `currentLocation` 和 `authorizationStatus` 属性。
    /// SwiftUI 视图应观察 `currentLocation` 来获取最新的位置数据。
    /// **注意**: 此方法主要用于触发位置更新流程，结果通过 `@Published` 属性响应。
    /// 如果需要等待结果，请使用 `awaitCurrentLocation()` 方法。
    func requestCurrentLocation() {
        print("请求当前位置。当前授权状态: \(locationManager.authorizationStatus)")
        switch locationManager.authorizationStatus {
        case .notDetermined: // 权限尚未请求
            #if os(iOS)
            locationManager.requestWhenInUseAuthorization() // iOS: 请求“使用期间”授权
            #elseif os(macOS)
            // macOS: 当状态为 .notDetermined 时，调用 requestLocation() 会隐式触发系统权限请求弹窗，
            // 并尝试获取位置。授权结果会通过 locationManagerDidChangeAuthorization 回调。
            print("macOS: 权限未定，通过 requestLocation() 触发授权请求...")
            locationManager.requestLocation()
            #endif
        case .authorizedAlways: // iOS 和 macOS 通用：已获得“始终”授权
            locationManager.requestLocation() // 直接请求位置
        #if os(iOS)
        case .authorizedWhenInUse: // 仅 iOS：已获得“使用期间”授权
            locationManager.requestLocation() // 直接请求位置
        #endif
        case .denied, .restricted: // 用户已拒绝授权或系统限制了位置服务
            // 确保 `currentLocation` 有一个回退值（上次已知或默认）
            if self.currentLocation == nil {
                 self.currentLocation = self.getLastKnownLocation() ?? self.defaultLocation
            }
            print("权限被拒绝或受限。使用上次已知位置或默认位置。")
            // 此处可以添加通知用户的逻辑，例如弹窗提示权限问题。
        @unknown default: // 未知的授权状态
            print("未知的授权状态: \(locationManager.authorizationStatus)")
            // 处理未知状态，通常也使用回退位置
            if self.currentLocation == nil {
                self.currentLocation = self.getLastKnownLocation() ?? self.defaultLocation
            }
        }
    }

    /// 异步请求当前地理位置并返回结果（使用 `async/await`）。
    /// 此方法会处理权限请求（如果需要），并等待位置信息确定下来。
    /// 它将始终返回一个 `CLLocationCoordinate2D`：
    /// 可能是新获取到的位置、上次已知的位置，或者是默认位置。
    /// 调用者可以使用 `await` 等待此方法完成，并获得一个确切的坐标。
    public func awaitCurrentLocation() async -> CLLocationCoordinate2D {
        var currentAuthStatus = locationManager.authorizationStatus // 获取当前的授权状态

        // 步骤 1: 处理 `.notDetermined` (权限未定) 状态
        // 如果权限尚未请求，则发起请求并等待用户响应。
        if currentAuthStatus == .notDetermined {
            currentAuthStatus = await withCheckedContinuation { continuation in
                self.authorizationContinuation = continuation // 保存 continuation 以便在代理回调中恢复
                #if os(iOS)
                self.locationManager.requestWhenInUseAuthorization() // iOS: 请求“使用期间”授权
                #elseif os(macOS)
                // macOS: 调用 requestLocation() 会触发授权请求（如果未定）
                // 授权结果将通过 `locationManagerDidChangeAuthorization` 回调。
                print("macOS (async): 权限未定，通过 requestLocation() 触发授权请求...")
                self.locationManager.requestLocation()
                #endif
            }
        }
        
        // 步骤 2: 检查最终的授权状态，判断是否可以请求位置
        let canRequestLocation: Bool // 标记是否可以进行位置请求
        #if os(iOS)
        // iOS: .authorizedWhenInUse 或 .authorizedAlways 均可请求位置
        canRequestLocation = (currentAuthStatus == .authorizedWhenInUse || currentAuthStatus == .authorizedAlways)
        #elseif os(macOS)
        // macOS: .authorizedAlways 是典型的已授权状态
        // CLAuthorizationStatus.authorized 是一个通用常量，但对于位置服务，我们检查 .authorizedAlways
        canRequestLocation = (currentAuthStatus == .authorizedAlways)
        #endif

        if canRequestLocation {
            // 步骤 3: 如果已授权，则请求位置并等待结果
            return await withCheckedContinuation { continuation in
                self.locationContinuation = continuation // 保存 continuation 以便在代理回调中恢复
                self.locationManager.requestLocation() // 发起单次位置请求
            }
        } else {
            // 如果权限被拒绝、受限，或处于其他无法恢复的授权状态
            print("由于授权状态 (\(currentAuthStatus))，无法请求位置。返回回退位置。")
            let fallbackLocation = self.getLastKnownLocation() ?? self.defaultLocation
            // 确保 @Published 属性在主线程更新，以便 SwiftUI 视图能正确响应
            if self.currentLocation == nil { // 仅当当前位置未知时才更新
                self.currentLocation = fallbackLocation
            }
            return fallbackLocation // 返回回退位置
        }
    }

    // MARK: - CLLocationManagerDelegate (CoreLocation 代理方法)

    /// 当应用对位置服务的授权状态发生改变时调用。
    /// - Parameter manager: 调用此方法的 `CLLocationManager` 实例。
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        // 确保在主线程更新 @Published 属性和处理 continuation
        DispatchQueue.main.async {
            let newStatus = manager.authorizationStatus
            print("授权状态已更改为: \(newStatus)")

            // 如果存在等待授权结果的 continuation，则用新的状态恢复它
            if let continuation = self.authorizationContinuation {
                continuation.resume(returning: newStatus)
                self.authorizationContinuation = nil // 清除 continuation，避免重复恢复
            }
        }
    }

    /// 当位置管理器成功接收到新的位置数据时调用。
    /// - Parameters:
    ///   - manager: 调用此方法的 `CLLocationManager` 实例。
    ///   - locations: 包含一个或多个 `CLLocation` 对象的位置数据数组，按时间顺序排列，最新的在末尾。
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // 通常我们只关心最新的位置数据
        guard let location = locations.last else {
            // 如果 locations 数组为空，则无法获取位置，使用回退位置
            let fallback = self.getLastKnownLocation() ?? self.defaultLocation
            DispatchQueue.main.async { // 主线程更新
                 if self.currentLocation == nil { self.currentLocation = fallback }
            }
            print("未能获取位置 (locations 数组为空)，使用回退位置。")

            // 如果存在等待位置结果的 continuation，则用回退位置恢复它
            if let continuation = self.locationContinuation {
                continuation.resume(returning: fallback)
                self.locationContinuation = nil
            }
            return
        }

        let coordinate = location.coordinate // 获取 CLLocationCoordinate2D
        // 确保在主线程更新 @Published 属性和处理 continuation
        DispatchQueue.main.async {
            self.currentLocation = coordinate // 更新 @Published 的当前位置
            self.saveLastKnownLocation(coordinate: coordinate) // 保存这次成功获取的位置
            print("位置已更新: \(coordinate)")

            // 如果存在等待位置结果的 continuation，则用新的坐标恢复它
            if let continuation = self.locationContinuation {
                continuation.resume(returning: coordinate)
                self.locationContinuation = nil
            }
        }
    }

    /// 当位置管理器未能获取用户位置时调用。
    /// - Parameters:
    ///   - manager: 调用此方法的 `CLLocationManager` 实例。
    ///   - error: 描述失败原因的 `Error` 对象。
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("未能找到用户的位置: \(error.localizedDescription)")
        let fallbackLocation = self.getLastKnownLocation() ?? self.defaultLocation

        // 确保在主线程更新 @Published 属性和处理 continuation
        DispatchQueue.main.async {
            // 如果当前 @Published 的位置是 nil，则用回退位置填充
            if self.currentLocation == nil {
                self.currentLocation = fallbackLocation
            }

            // 如果存在等待位置结果的 continuation，则用回退位置恢复它
            if let continuation = self.locationContinuation {
                continuation.resume(returning: fallbackLocation)
                self.locationContinuation = nil
            }
        }
    }

    // MARK: - 私有辅助方法 (Private Helper Methods)

    /// 将当前成功获取的地理位置坐标保存到 `UserDefaults`。
    /// - Parameter coordinate: 要保存的 `CLLocationCoordinate2D`。
    private func saveLastKnownLocation(coordinate: CLLocationCoordinate2D) {
        let codableCoordinate = CodableLocationCoordinate2D(coordinate: coordinate) // 转换为可编码的结构体
        if let encoded = try? JSONEncoder().encode(codableCoordinate) { // 尝试编码
            UserDefaults.standard.set(encoded, forKey: lastKnownLocationKey) // 保存到 UserDefaults
            print("已保存上次已知位置: \(coordinate)")
        } else {
            print("错误：未能编码并保存上次已知位置。")
        }
    }

    /// 从 `UserDefaults` 加载上一次保存的地理位置坐标。
    /// - Returns: 如果成功加载，则返回 `CLLocationCoordinate2D?`；否则返回 `nil`。
    private func getLastKnownLocation() -> CLLocationCoordinate2D? {
        if let savedData = UserDefaults.standard.data(forKey: lastKnownLocationKey), // 尝试获取数据
           let decodedCoordinate = try? JSONDecoder().decode(CodableLocationCoordinate2D.self, from: savedData) { // 尝试解码
            print("已加载上次已知位置: \(decodedCoordinate.clLocationCoordinate2D)")
            return decodedCoordinate.clLocationCoordinate2D // 返回 CLLocationCoordinate2D
        }
        print("未能从 UserDefaults 加载上次已知位置。")
        return nil
    }

    /// 在初始化时加载上一次已知的位置，如果不存在则使用默认位置。
    /// 此方法会更新 `currentLocation` @Published 属性。
    private func loadLastKnownLocation() {
        if let lastKnown = getLastKnownLocation() {
            self.currentLocation = lastKnown
            print("LocationManager 初始化：已加载上次已知位置。")
        } else {
            self.currentLocation = defaultLocation
            print("LocationManager 初始化：未找到上次已知位置，使用默认位置。")
        }
    }

    func reverseGeocode(coordinate: CLLocationCoordinate2D) async -> String {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let geocoder = CLGeocoder()

        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            if let placemark = placemarks.first {
                // 你可以根据需求选择使用的字段
                let name = placemark.name ?? ""                       // 具体地标
                let city = placemark.locality ?? ""                  // 城市
                let district = placemark.subLocality ?? ""           // 区
                let province = placemark.administrativeArea ?? ""    // 省
                let country = placemark.country ?? ""                // 国家

                return "\(country) \(province) \(city) \(district) \(name)"
            }
        } catch {
            MOLog("逆地理编码失败：\(error.localizedDescription)")
        }

        return "未知位置"
    }
}
