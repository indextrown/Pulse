//
//  SpikeLog.swift
//  PulseDemo
//
//  Core v3 P0 스파이크 계측입니다. Console과 Instruments(Points of Interest)에 남깁니다.
//

import Foundation
import os

enum SpikeLog {
    private static let logger = Logger(subsystem: "Pulse.Spike", category: "origin")
    private static let signposter = OSSignposter(subsystem: "Pulse.Spike", category: .pointsOfInterest)

    private(set) static var lastTap: Date?

    /// 화면 전환을 일으키는 탭 시각을 기준점으로 기록합니다.
    static func tap(_ name: String) {
        lastTap = .now
        signposter.emitEvent("tap")
        logger.notice("[spike] tap \(name, privacy: .public)")
    }

    static func event(_ name: StaticString, playback: String, at date: Date = .now) {
        signposter.emitEvent(name)
        let offset = lastTap.map { date.timeIntervalSince($0) * 1000 } ?? -1
        logger.notice("[spike] \(playback, privacy: .public) \(name, privacy: .public) tap+\(offset, format: .fixed(precision: 1))ms")
    }

    static func message(_ text: String) {
        logger.notice("[spike] \(text, privacy: .public)")
    }

    static func frames(_ dates: [Date], playback: String) {
        guard let base = lastTap else { return }
        let offsets = dates.prefix(40)
            .map { String(format: "%.1f", $0.timeIntervalSince(base) * 1000) }
            .joined(separator: " ")
        logger.notice("[spike] \(playback, privacy: .public) frames(tap+ms) \(offsets, privacy: .public)")
    }
}
