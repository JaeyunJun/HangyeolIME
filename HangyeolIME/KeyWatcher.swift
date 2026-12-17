//
//  KeyWatcher.swift
//  HangyeolIME
//
//  전역 키 감시(CGEventTap, 보기 전용). 끊긴 입력 세션을 알아채는 데만 쓴다(InputSession 참조).
//  끊긴 세션에서는 키가 입력기를 거치지 않고 앱으로 바로 가므로, 입력기 밖에서 키를 봐야 안다.
//
//  보기 전용(listenOnly) 탭이라 키를 바꾸거나 삼킬 수 없다. 그래서 손쉬운 사용 권한이 아니라
//  입력 모니터링 권한으로 충분하다. 손쉬운 사용 권한이 이미 있으면 그것으로도 켜진다.
//  권한이 없으면 복구만 꺼지고 한글 입력은 그대로 된다.
//
//  동작하려면 App Sandbox가 꺼져 있어야 한다.
//
//  [스레드] 탭은 전용 스레드의 런루프에서 돈다. 메인 런루프에 걸면 모든 키 입력이 메인
//  스레드(IMK 입력 경로)를 동기 통과해, 메인이 바쁜 순간 입력 지연이 생긴다.
//

import Cocoa
import ApplicationServices

final class KeyWatcher {
    static let shared = KeyWatcher()

    // 탭 스레드에서 만들어진다. 메인 스레드는 isActive로 읽기만 한다.
    private var eventTap: CFMachPort?
    private var tapThread: Thread?

    private init() {}

    // 입력 모니터링 권한, 또는 (예전 판에서 받아 둔) 손쉬운 사용 권한.
    var isTrusted: Bool {
        return CGPreflightListenEventAccess() || AXIsProcessTrusted()
    }

    // 탭이 실제로 만들어져 켜져 있는지. 한결 상태 창이 쓴다.
    var isActive: Bool {
        guard let tap = eventTap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    // 시스템 권한 요청 창을 띄운다. 입력 모니터링 목록에 HangyeolIME가 (꺼진 채로) 올라온다.
    func requestPermissionPrompt() {
        _ = CGRequestListenEventAccess()
    }

    // 권한이 있고 아직 안 켜졌으면 탭을 켠다. 여러 번 불러도 된다.
    func startIfTrusted() {
        guard isTrusted, tapThread == nil else { return }

        let thread = Thread { [weak self] in
            guard let self = self else { return }
            guard self.createTap() else {
                // 비워 두면 다음 startIfTrusted()에서 다시 시도한다.
                DispatchQueue.main.async { self.tapThread = nil }
                return
            }
            Log.debug("KeyWatcher: started")
            CFRunLoopRun()
        }
        thread.name = "com.jaeyunjun.HangyeolIME.KeyWatcher"
        thread.qualityOfService = .userInteractive
        tapThread = thread
        thread.start()
    }

    // 탭 스레드에서 실행. 탭을 만들어 현재(전용) 런루프에 단다.
    private func createTap() -> Bool {
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .tailAppendEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
            callback: { _, type, event, refcon in
                if let refcon = refcon {
                    Unmanaged<KeyWatcher>.fromOpaque(refcon).takeUnretainedValue().handle(type: type, event: event)
                }
                // 보기 전용 탭은 반환값을 쓰지 않는다. 이벤트는 그대로 간다.
                return Unmanaged.passUnretained(event)
            },
            userInfo: refcon
        ) else {
            Log.debug("KeyWatcher: tapCreate failed")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) {
        // macOS가 탭을 끄면 다시 켠다.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return
        }

        guard type == .keyDown else { return }

        // 입력기가 선택됐는데 켜진 입력창이 없는 상태에서 글자 키가 눌리면 세션이 끊긴 것일 수
        // 있다. 판단과 복구는 메인 스레드에서 한다. (InputSession 참조)
        if InputSession.shared.current == nil,
           event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty {
            DispatchQueue.main.async { InputSession.shared.keyPressedWithoutSession() }
        }
    }
}
