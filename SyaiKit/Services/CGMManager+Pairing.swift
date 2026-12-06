//
//  CGMManager+Pairing.swift
//  SyaiKit
//
//  Copyright (c) 2026 Nightscout Foundation.
//  Licensed under the MIT License. See LICENSE in the project root.
//

import Foundation
@preconcurrency import LoopKit

public extension SyaiCGMManager {
    func activateSensor(
        preselectedMAC: String? = nil,
        extendSensor: Bool = false,
        onStage: @Sendable @escaping (SyaiPairingService.Stage) -> Void = { _ in }
    ) async throws {
        #if targetEnvironment(simulator)
            try await simulateActivation(mac: preselectedMAC, extendSensor: extendSensor, onStage: onStage)
        #else
        guard let sensorKit, let calibrationProvider else { throw AttachError.notConfigured }

        let service = SyaiPairingService(
            sensorKit: sensorKit,
            calibrationProvider: calibrationProvider,
            binder: makeServerDeviceBinder(),
            boundSensorLookup: makeBoundSensorLookup()
        )
        do {
            let pendingBind = state.sensors.pendingBind
            let outcome = try await service.activate(
                preselectedIdentity: preselectedMAC.map { SyaiSensorIdentity(mac: $0) },
                extendSensor: extendSensor,
                pendingBind: { mac in pendingBind?.mac == mac ? pendingBind : nil },
                onActivated: { [weak self] pending in
                    await MainActor.run {
                        guard let self else { return }
                        var updated = self.state
                        updated.sensors.setPendingBind(pending)
                        self.setState(updated)
                    }
                },
                onStage: onStage
            )
            await MainActor.run { self.applyAttachOutcome(outcome) }
        } catch let failure as SyaiPairingService.Failure {
            throw AttachError.service(failure)
        }
        #endif
    }

    /// Read-only pairability check for an applicator-scanned MAC that local
    /// history flags as used. The server, not the local record, is the arbiter
    /// of "can never pair again": it refuses a truly used sensor at
    /// `validateDeviceByMacV3`, before any activation write.
    func validateSensor(mac: String) async throws {
        #if targetEnvironment(simulator)
            return
        #else
        guard let calibrationProvider else { throw AttachError.notConfigured }
        _ = try await calibrationProvider.validate(mac: mac)
        #endif
    }

    @MainActor func applyAttachOutcome(_ outcome: SyaiPairingService.AttachOutcome) {
        logger.debug("attach outcome: mac=\(SyaiRedact.mac(outcome.mac)) peripheral=\(outcome.peripheralID.uuidString)")
        var newState = state
        newState.resetSensorSession()
        plausibilityGuard = SyaiPlausibilityGuard()
        newState.sensors.adopt(
            outcome.deviceInfo, keyGroup: outcome.keyGroup,
            peripheralID: outcome.peripheralID, activatedAt: outcome.activatedAt
        )

        if let methodBlob = outcome.methodBlob {
            newState.sensors.setMethodBlob(methodBlob)
        }

        setState(newState)

        emitSensorStartEvent(for: newState)

        adopt(monitor: outcome.monitor)
    }

    @MainActor func emitSensorStartEvent(for newState: CGMManagerState) {
        guard let mac = newState.mac,
              let activeDuration = newState.activeDuration,
              let preheatDuration = newState.preheatDuration
        else { return }
        let event = PersistedCgmEvent(
            date: newState.activatedAt ?? Date(),
            type: .sensorStart,
            deviceIdentifier: mac,
            expectedLifetime: activeDuration,
            warmupPeriod: preheatDuration
        )
        logger.debug("emitting CgmEvent .sensorStart deviceIdentifier=\(SyaiRedact.mac(mac))")
        delegateQueue?.async { [weak self] in
            guard let self else { return }
            self.cgmManagerDelegate?.cgmManager(self, hasNew: [event])
        }
    }
}
