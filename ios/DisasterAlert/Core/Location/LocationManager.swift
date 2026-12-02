import CoreLocation
import Foundation
import Observation

public enum LocationAuthorizationState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

@Observable
@MainActor
public final class LocationManager: NSObject {
    public private(set) var authorizationState: LocationAuthorizationState = .notDetermined
    public private(set) var currentLocation: CurrentLocation?
    public private(set) var isResolvingLocation = false
    public private(set) var locationErrorMessage: String?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()

    private static let provinceNormalizationMap: [String: String] = [
        "서울": "서울특별시",
        "서울시": "서울특별시",
        "부산": "부산광역시",
        "부산시": "부산광역시",
        "대구": "대구광역시",
        "대구시": "대구광역시",
        "인천": "인천광역시",
        "인천시": "인천광역시",
        "대전": "대전광역시",
        "대전시": "대전광역시",
        "울산": "울산광역시",
        "울산시": "울산광역시",
        "세종": "세종특별자치시",
        "세종시": "세종특별자치시",
        "경기": "경기도",
        "강원": "강원특별자치도",
        "강원도": "강원특별자치도",
        "충북": "충청북도",
        "충남": "충청남도",
        "전북": "전북특별자치도",
        "전라북도": "전북특별자치도",
        "전남": "전남광주통합특별시",
        "전라남도": "전남광주통합특별시",
        "광주": "전남광주통합특별시",
        "광주시": "전남광주통합특별시",
        "광주광역시": "전남광주통합특별시",
        "경북": "경상북도",
        "경남": "경상남도",
        "제주": "제주특별자치도",
        "제주도": "제주특별자치도"
    ]

    public override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        syncAuthorizationStatus(manager.authorizationStatus)
    }

    public func requestCurrentRegion() {
        locationErrorMessage = nil
        let currentStatus = manager.authorizationStatus
        syncAuthorizationStatus(currentStatus)

        switch currentStatus {
        case .notDetermined:
            isResolvingLocation = true
            manager.requestWhenInUseAuthorization()

        case .authorizedAlways, .authorizedWhenInUse:
            isResolvingLocation = true
            manager.requestLocation()

        case .denied, .restricted:
            isResolvingLocation = false

        @unknown default:
            isResolvingLocation = false
        }
    }

    private func syncAuthorizationStatus(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined:
            authorizationState = .notDetermined
        case .authorizedAlways, .authorizedWhenInUse:
            authorizationState = .authorized
        case .denied, .restricted:
            authorizationState = .denied
        @unknown default:
            authorizationState = .denied
        }
    }

    private func reverseGeocode(_ location: CLLocation) {
        let koreanLocale = Locale(identifier: "ko_KR")
        geocoder.reverseGeocodeLocation(location, preferredLocale: koreanLocale) { [weak self] placemarks, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isResolvingLocation = false

                if error != nil {
                    self.locationErrorMessage = "현재 위치의 행정구역을 확인하지 못했습니다. 위치 설정을 확인한 뒤 다시 시도해주세요."
                    return
                }

                guard let placemark = placemarks?.first,
                      let resolved = Self.extractCurrentLocation(from: placemark) else {
                    self.locationErrorMessage = "대한민국 내 행정구역 정보를 확인할 수 없습니다. 시뮬레이터 위치가 국내로 설정되어 있는지 확인해주세요."
                    return
                }

                self.currentLocation = resolved
            }
        }
    }

    private static func extractCurrentLocation(from placemark: CLPlacemark) -> CurrentLocation? {
        let rawAdmin = placemark.administrativeArea ?? placemark.locality ?? ""
        let trimmedAdmin = rawAdmin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedAdmin.isEmpty else {
            return nil
        }

        let normalizedProvince = provinceNormalizationMap[trimmedAdmin] ?? trimmedAdmin
        let rawLocality = placemark.locality?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawSubLocality = placemark.subLocality?.trimmingCharacters(in: .whitespacesAndNewlines)

        var resolvedDistrict: String?
        var resolvedNeighborhood: String?

        if let rawLocality, !rawLocality.isEmpty, rawLocality != trimmedAdmin && rawLocality != normalizedProvince {
            resolvedDistrict = rawLocality
            if let rawSubLocality, !rawSubLocality.isEmpty {
                if rawSubLocality.hasSuffix("구") && rawLocality.hasSuffix("시") {
                    resolvedDistrict = "\(rawLocality) \(rawSubLocality)"
                } else {
                    resolvedNeighborhood = rawSubLocality
                }
            }
        } else if let rawSubLocality, !rawSubLocality.isEmpty {
            if rawSubLocality.hasSuffix("구") || rawSubLocality.hasSuffix("군") {
                resolvedDistrict = rawSubLocality
            } else {
                resolvedNeighborhood = rawSubLocality
            }
        }

        return CurrentLocation(
            provinceName: normalizedProvince,
            districtName: resolvedDistrict,
            neighborhoodName: resolvedNeighborhood
        )
    }
}

extension LocationManager: CLLocationManagerDelegate {
    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.syncAuthorizationStatus(status)
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.isResolvingLocation = true
                self.manager.requestLocation()
            } else if status == .denied || status == .restricted {
                self.isResolvingLocation = false
            }
        }
    }

    nonisolated public func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        guard let latestLocation = locations.last else { return }
        Task { @MainActor [weak self] in
            self?.reverseGeocode(latestLocation)
        }
    }

    nonisolated public func locationManager(
        _ manager: CLLocationManager,
        didFailWithError error: Error
    ) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isResolvingLocation = false
            let clError = error as? CLError
            if clError?.code == .denied {
                self.authorizationState = .denied
            } else {
                self.locationErrorMessage = "기기 위치 정보를 가져오지 못했습니다. 잠시 후 다시 시도해주세요."
            }
        }
    }
}
