import Foundation
import Testing
@testable import DailyOPIc

/// 페이월 V2의 표시 계약. UI 스냅샷이 아니라 "무엇을 약속하는가"를 지킨다.
struct PaywallTests {
    @Test func paidSelectorOffersExactlyBasicPlusPro() {
        #expect(PaywallPlanCopy.paid.map(\.plan) == [.basic, .plus, .pro])
    }

    @Test func everyPlanCopyResolvesAndFreeIsTheFallback() {
        for plan in PlanEntitlement.allCases where plan != .free {
            #expect(PaywallPlanCopy.copy(for: plan).plan == plan)
        }
        #expect(PaywallPlanCopy.copy(for: .free).plan == .free)
    }

    /// 하루 AI 분석 횟수는 백엔드 `plans.py`의 `practice_daily`가 진실이다.
    /// 한쪽만 바뀌면 페이월이 지키지 못할 약속을 하게 된다.
    @Test func dailyAnalysisCountsMatchServerPracticeDailyLimits() {
        let expected: [PlanEntitlement: String] = [.basic: "3", .plus: "10", .pro: "20"]
        for copy in PaywallPlanCopy.paid {
            let line = copy.benefits.first { $0.hasPrefix("하루 AI 분석") }
            #expect(line == "하루 AI 분석 \(expected[copy.plan]!)회")
        }
        #expect(PaywallPlanCopy.free.benefits.contains { $0.hasPrefix("하루 AI 분석 1회") })
    }

    /// 충전형 재화로 보이는 '토큰' 표현과 없어진 랜덤 스피킹은 쓰지 않는다(웹 요금제와 같은 말).
    @Test func copyUsesAnalysisCountsNotTokens() {
        let allCopy = (PaywallPlanCopy.paid + [PaywallPlanCopy.free])
            .flatMap { [$0.tagline] + $0.benefits }
            + PaywallComparisonRow.all.flatMap { [$0.title] + $0.values }
        for line in allCopy {
            #expect(!line.contains("토큰"), "\(line) 에 '토큰' 표현이 있다")
            #expect(!line.contains("랜덤 스피킹"), "\(line) 이 없어진 랜덤 스피킹을 말한다")
        }
    }

    /// 광고는 무료 플랜에만 있다(서버 ads_enabled). 유료 플랜은 모두 '광고 없음'을 말한다.
    @Test func onlyPaidPlansPromiseNoAds() {
        for copy in PaywallPlanCopy.paid {
            #expect(copy.benefits.contains("광고 없음"))
        }
        #expect(!PaywallPlanCopy.free.benefits.contains("광고 없음"))
    }

    /// 서버가 강제하지 않거나 앱에서 도달할 수 없는 혜택은 광고하지 않는다.
    /// - 기록 보관 기간: 서버에 기록 조회 API가 없고 로컬 저장은 전 플랜 동일하다.
    /// - 취약점 복습 세트 / 취약점 기반 일정: 앱에 진입 화면이 없거나(전자) 구현 자체가 없다(후자).
    /// 캘린더·일정 문구는 G4에서 실제 동작이 생겼으므로 더 이상 금지어가 아니다.
    @Test func copyNeverPromisesUnenforcedBenefits() {
        let forbidden = ["기록 보관", "복습"]
        let allCopy = (PaywallPlanCopy.paid + [PaywallPlanCopy.free])
            .flatMap { [$0.tagline] + $0.benefits }
            + PaywallComparisonRow.all.flatMap { [$0.title] + $0.values }
        for line in allCopy {
            for word in forbidden {
                #expect(!line.contains(word), "\(line) 이 아직 제공하지 않는 '\(word)'를 약속한다")
            }
        }
    }

    /// 앱 화면이 웹앱으로 바뀐 뒤 없어진 기능(캘린더 자동화 · 일정 알림)은 어떤 플랜도 약속하지 않는다.
    @Test func copyNeverPromisesRemovedNativeFeatures() {
        let removed = ["캘린더", "역산", "재조정", "알림", "학습 계획"]
        let allCopy = (PaywallPlanCopy.paid + [PaywallPlanCopy.free])
            .flatMap { [$0.tagline] + $0.benefits }
            + PaywallComparisonRow.all.flatMap { [$0.title] + $0.values }
        for line in allCopy {
            for word in removed {
                #expect(!line.contains(word), "\(line) 이 앱에 없는 '\(word)'를 약속한다")
            }
        }
    }

    /// 구현이 없는 취약점 기반 일정은 어떤 플랜 문구에도 나오지 않는다.
    @Test func copyNeverClaimsWeaknessBasedScheduling() {
        let allCopy = (PaywallPlanCopy.paid + [PaywallPlanCopy.free])
            .flatMap { [$0.tagline] + $0.benefits }
            + PaywallComparisonRow.all.flatMap { [$0.title] + $0.values }
        for line in allCopy {
            #expect(!line.contains("취약"), "\(line) 이 구현 없는 취약점 기반 일정을 약속한다")
        }
    }

    /// 실제 프로모션이 없으면 한정 특가·긴박함 문구도 없어야 한다.
    @Test func copyContainsNoFakePromotionOrUrgency() {
        let banned = ["할인", "특가", "지금", "한정", "무료 체험", "이벤트"]
        let allCopy = (PaywallPlanCopy.paid + [PaywallPlanCopy.free])
            .flatMap { [$0.tagline] + $0.benefits }
        for line in allCopy {
            for word in banned {
                #expect(!line.contains(word), "\(line) 에 근거 없는 마케팅 문구 '\(word)'가 있다")
            }
        }
    }

    /// 가격은 스토어(`package.storeProduct.localizedPriceString`)만 말한다.
    /// 앱 소스에 원화 상수가 들어오는 순간, 스토어 가격이 바뀌면 둘 중 하나가 거짓말이 된다.
    /// (옛 가격 ₩2,900/4,900/7,900도, 목표가 ₩3,900/6,900/9,900도 똑같이 금지다.)
    @Test func runtimeSourceHasNoHardcodedWonPrice() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("DailyOPIc")
        let sources = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" } ?? []
        let forbidden = ["₩", "2,900", "4,900", "7,900", "3,900", "6,900", "9,900", "원/월"]
        for source in sources {
            let text = try String(contentsOf: source, encoding: .utf8)
            for literal in forbidden {
                #expect(!text.contains(literal), "\(source.lastPathComponent)에 원화 상수 '\(literal)'가 있다")
            }
        }
    }

    /// 기존 구독자의 갱신 가격은 App Store만 안다(`localizedPriceString`은 신규 구매가다).
    /// 앱이 인상·유예·다음 결제 금액을 추측해서 말하지 않는다.
    @Test func copyNeverClaimsPriceChangeOrGrandfathering() {
        let banned = ["인상", "다음 결제", "기존가", "가격이 바뀌", "요금 인상"]
        let allCopy = (PaywallPlanCopy.paid + [PaywallPlanCopy.free])
            .flatMap { [$0.tagline] + $0.benefits }
            + PaywallComparisonRow.all.flatMap { [$0.title] + $0.values }
        for line in allCopy {
            for word in banned {
                #expect(!line.contains(word), "\(line) 이 앱이 알 수 없는 가격 변경을 주장한다")
            }
        }
    }

    @Test func comparisonRowsCoverEveryPlanColumn() {
        #expect(PaywallComparisonRow.planColumns == [.free, .basic, .plus, .pro])
        for row in PaywallComparisonRow.all {
            #expect(row.values.count == PaywallComparisonRow.planColumns.count)
        }
    }

    /// 로그 스키마. 값이 바뀌면 이전 이벤트와 이어지지 않는다.
    @Test func paywallSourceRawValuesAreTheLogSchema() {
        #expect(PaywallSource.settings.rawValue == "settings")
        #expect(PaywallSource.tokenExhausted.rawValue == "token_exhausted")
        #expect(PaywallSource.resultLocked.rawValue == "result_locked")
        #expect(PaywallSource.mockLimit.rawValue == "mock_limit")
        #expect(PaywallSource.calendarLocked.rawValue == "calendar_locked")
    }

    @Test func purchaseErrorsMapToFixedCategories() {
        #expect(PurchaseErrorCategory(StoreError.purchaseCancelled) == .cancelled)
        #expect(PurchaseErrorCategory(StoreError.notConfigured) == .notConfigured)
        #expect(PurchaseErrorCategory(StoreError.unknown("SKErrorDomain 2")) == .unknown)
        #expect(PurchaseErrorCategory(URLError(.notConnectedToInternet)) == .unknown)
    }
}
