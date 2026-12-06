//
//  SyaiRPNEvaluator.swift
//  SyaiKit
//
//  Copyright (c) 2026 Nightscout Foundation.
//  Licensed under the MIT License. See LICENSE in the project root.
//

import Foundation

struct SyaiRPNEvaluator {
    enum EvalError: Error, CustomStringConvertible {
        case invalidResult
        case unknownToken(String)
        case stackUnderflow(op: String)
        case emptyStatement
        case unresolvedRegister(String)

        var description: String {
            switch self {
            case .invalidResult: return "RPN: expected one finite result"
            case let .unknownToken(t): return "RPN: unknown token '\(t)'"
            case let .stackUnderflow(op): return "RPN: stack underflow at '\(op)'"
            case .emptyStatement: return "RPN: empty statement"
            case let .unresolvedRegister(r): return "RPN: reference to unset register '\(r)'"
            }
        }
    }

    struct Environment {
        var values: [String: Double]

        init(v: [Double], c: [Double]) {
            var m: [String: Double] = [:]
            for (i, x) in v.enumerated() { m["V\(i)"] = x }
            for (i, x) in c.enumerated() { m["C\(i)"] = x }
            values = m
        }
    }

    /// Parsed once per calibration and reused for live and historical frames.
    struct Program: Equatable, Sendable {
        let source: String
        fileprivate let statements: [[Instruction]]

        init(_ source: String) {
            self.source = source
            statements = source.split(separator: ";")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map { $0.split(whereSeparator: { $0.isWhitespace }).map(Instruction.init) }
        }

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.source == rhs.source }
    }

    fileprivate enum Instruction: Sendable {
        case comparison(Comparison)
        case binary(BinaryOp)
        case round
        case literal(Double)
        case name(String)

        init(_ field: Substring) {
            let op = field.lowercased()
            if let comparison = Comparison(rawValue: op) { self = .comparison(comparison) }
            else if let binary = BinaryOp(rawValue: op) { self = .binary(binary) }
            else if op == "rd" { self = .round }
            else if let number = Double(field) { self = .literal(number) }
            else { self = .name(String(field)) }
        }
    }

    enum Mode { case builtIn, validateMethod, sensorMethod }

    static func validateSensorMethod(_ method: String, coefficients: [Double]) throws {
        // Check register references and stack shape without relying on a particular sensor reading.
        _ = try evaluateProgram(Program(method), environment: Environment(v: [0, 0, 0], c: coefficients), mode: .validateMethod)
    }

    static func evaluateProgram(_ program: Program, environment: Environment, mode: Mode = .builtIn) throws -> Double {
        guard !program.statements.isEmpty else { throw EvalError.emptyStatement }
        var env = environment
        var stack: [Double] = []
        var last = 0.0
        for (index, instructions) in program.statements.enumerated() {
            last = try evaluateStatement(instructions, environment: env, stack: &stack, mode: mode)
            env.values["R\(index)"] = last
        }
        return last
    }

    private static func evaluateStatement(
        _ instructions: [Instruction], environment: Environment, stack: inout [Double], mode: Mode
    ) throws -> Double {
        guard !instructions.isEmpty else { throw EvalError.emptyStatement }
        stack.removeAll(keepingCapacity: true)
        for instruction in instructions {
            switch instruction {
            case let .comparison(comparison):
                guard stack.count >= 3 else { throw EvalError.stackUnderflow(op: comparison.rawValue) }
                let c = stack.removeLast()
                let b = stack.removeLast()
                let a = stack.removeLast()
                stack.append(comparison.matches(a, b) ? c : 0)
            case let .binary(operation):
                guard stack.count >= 2 else { throw EvalError.stackUnderflow(op: operation.rawValue) }
                let b = stack.removeLast()
                let a = stack.removeLast()
                if mode == .sensorMethod, operation == .dv, b == 0 { throw EvalError.invalidResult }
                stack.append(mode == .validateMethod ? 1 : operation.apply(a, b))
            case .round:
                guard stack.count >= 2 else { throw EvalError.stackUnderflow(op: "rd") }
                let digits = stack.removeLast()
                let value = stack.removeLast()
                switch mode {
                case .sensorMethod:
                    guard (0...15).contains(digits), digits.rounded() == digits,
                          let rounded = Double(String(format: "%.*f", Int(digits), value)) else { throw EvalError.invalidResult }
                    stack.append(rounded)
                case .validateMethod:
                    stack.append(1)
                case .builtIn:
                    let scale = pow(10.0, digits)
                    stack.append((value * scale).rounded() / scale)
                }
            case let .literal(number):
                guard number.isFinite else { throw EvalError.invalidResult }
                stack.append(number)
            case let .name(name):
                guard let value = environment.values[name] else {
                    if name.first == "R" || name.first == "V" || name.first == "C" {
                        throw EvalError.unresolvedRegister(name)
                    }
                    throw EvalError.unknownToken(name)
                }
                stack.append(value)
            }
            if mode == .sensorMethod, stack.last?.isFinite != true { throw EvalError.invalidResult }
        }
        if mode != .builtIn, stack.count != 1 { throw EvalError.invalidResult }
        guard let first = stack.first else { throw EvalError.emptyStatement }
        return first
    }

    fileprivate enum Comparison: String, Sendable {
        case le, gt, lt, ge
        func matches(_ a: Double, _ b: Double) -> Bool {
            switch self {
            case .le: return a <= b
            case .gt: return a > b
            case .lt: return a < b
            case .ge: return a >= b
            }
        }
    }

    fileprivate enum BinaryOp: String, Sendable {
        case ad
        case ml
        case dv
        case sb
        case pw
        func apply(_ a: Double, _ b: Double) -> Double {
            switch self {
            case .ad: return a + b
            case .ml: return a * b
            case .dv: return b == 0 ? 0 : a / b
            case .sb: return a - b
            case .pw: return pow(a, b)
            }
        }
    }
}
