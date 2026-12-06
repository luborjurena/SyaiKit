//
//  Calibration.swift
//  SyaiKit
//
//  Copyright (c) 2026 Nightscout Foundation.
//  Licensed under the MIT License. See LICENSE in the project root.
//

public struct Calibration: Equatable, Sendable {
    /// All factory coefficients in sensor order.
    public let coefficients: [Double]

    let sensorProgram: SyaiRPNEvaluator.Program?

    /// Factory calibration values used when preparing the sensor.
    public let k: Double
    public let b: Double

    public init(coefficients: [Double], k: Double, b: Double) {
        self.init(coefficients: coefficients, k: k, b: b, method: nil)
    }

    init(coefficients: [Double], k: Double, b: Double, method: String?) {
        sensorProgram = method.map(SyaiRPNEvaluator.Program.init)
        self.coefficients = coefficients
        self.k = k
        self.b = b
    }
}
