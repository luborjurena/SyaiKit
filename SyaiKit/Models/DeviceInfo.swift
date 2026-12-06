//
//  DeviceInfo.swift
//  SyaiKit
//
//  Copyright (c) 2026 Nightscout Foundation.
//  Licensed under the MIT License. See LICENSE in the project root.
//

import Foundation

public struct DeviceInfo: Equatable, Sendable, Identifiable, RawRepresentable {
    public let mac: String
    public let serialNo: String
    public let batchNo: String
    public let deviceType: String
    public let deviceVersion: String
    public private(set) var coefficients: [Double]
    public private(set) var k: Double
    public private(set) var b: Double
    public let produceTime: Date
    public let expireTime: Date?
    public internal(set) var activeDuration: TimeInterval
    public let preheatDuration: TimeInterval

    var glucoseMethod: String?
    var retainSeconds: UInt64 = 172800
    var hasFactoryCalibration = false

    mutating func readPreparationValues(_ body: [String: Any]) {
        if let ms = (body["retainTime"] as? NSNumber)?.int64Value, ms >= 1000 {
            retainSeconds = UInt64(ms / 1000)
        }
        func number(_ key: String) -> Double? {
            if let n = body[key] as? NSNumber { return n.doubleValue }
            return (body[key] as? String).flatMap(Double.init)
        }
        if let k = number("calibrationValueK"), let b = number("calibrationValueB"), k.isFinite, b.isFinite {
            self.k = k
            self.b = b
            hasFactoryCalibration = true
        }
    }

    public var id: String { mac }

    public init(
        mac: String,
        serialNo: String,
        batchNo: String,
        deviceType: String,
        deviceVersion: String,
        coefficients: [Double],
        k: Double,
        b: Double,
        produceTime: Date,
        expireTime: Date? = nil,
        activeDuration: TimeInterval,
        preheatDuration: TimeInterval
    ) {
        self.mac = mac
        self.serialNo = serialNo
        self.batchNo = batchNo
        self.deviceType = deviceType
        self.deviceVersion = deviceVersion
        self.coefficients = coefficients
        self.k = k
        self.b = b
        self.produceTime = produceTime
        self.expireTime = expireTime
        self.activeDuration = activeDuration
        self.preheatDuration = preheatDuration
    }

    public var calibration: Calibration {
        Calibration(coefficients: coefficients, k: k, b: b, method: glucoseMethod)
    }

    mutating func updateCalibration(_ calibration: Calibration) {
        coefficients = calibration.coefficients
        k = calibration.k
        b = calibration.b
        glucoseMethod = calibration.sensorProgram?.source
    }

    public typealias RawValue = [String: Any]

    public init?(rawValue: RawValue) {
        guard let mac = rawValue["mac"] as? String,
              let coefficients = rawValue["coefficients"] as? [Double],
              let k = rawValue["k"] as? Double,
              let b = rawValue["b"] as? Double,
              let activeDuration = rawValue["activeDurationSeconds"] as? Double,
              let preheatDuration = rawValue["preheatDurationSeconds"] as? Double else { return nil }
        self.mac = mac
        serialNo = rawValue["serialNo"] as? String ?? ""
        batchNo = rawValue["batchNo"] as? String ?? ""
        deviceType = rawValue["deviceType"] as? String ?? ""
        deviceVersion = rawValue["deviceVersion"] as? String ?? ""
        self.coefficients = coefficients
        self.k = k
        self.b = b
        produceTime = rawValue["produceTime"] as? Date ?? Date(timeIntervalSince1970: 0)
        glucoseMethod = rawValue["glucoseMethod"] as? String
        retainSeconds = rawValue["retainSeconds"] as? UInt64 ?? 172800
        hasFactoryCalibration = rawValue["hasFactoryCalibration"] as? Bool ?? false
        expireTime = rawValue["expireTime"] as? Date
        self.activeDuration = activeDuration
        self.preheatDuration = preheatDuration
    }

    public var rawValue: RawValue {
        var raw: RawValue = [
            "mac": mac,
            "serialNo": serialNo,
            "batchNo": batchNo,
            "deviceType": deviceType,
            "deviceVersion": deviceVersion,
            "coefficients": coefficients,
            "k": k,
            "b": b,
            "produceTime": produceTime
        ]
        raw["glucoseMethod"] = glucoseMethod
        raw["retainSeconds"] = retainSeconds
        raw["hasFactoryCalibration"] = hasFactoryCalibration
        raw["expireTime"] = expireTime
        raw["activeDurationSeconds"] = activeDuration
        raw["preheatDurationSeconds"] = preheatDuration
        return raw
    }
}
