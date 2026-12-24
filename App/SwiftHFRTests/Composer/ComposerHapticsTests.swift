import HFRClient
import HFRStorage
@testable import SwiftHFR
import Testing

/// The haptics of a send's result (#1705, legacy `triggerPostHaptic`, `AnswerView.swift:1530-1534` @ 87fe0d1c): a success is a
/// success notification and a light impact, a failure an error notification and a rigid impact; « Retours haptiques » silences both.
@MainActor
struct ComposerHapticsTests {
    private func model(_ outcome: Result<PostingResult, PostingError>, haptics enabled: Bool = true, _ recorder: HapticRecorder) async
        -> ReplyComposerModel {
        let model = ComposerFixture.model(poster: ScriptedPoster([outcome]))
        model.haptics = recorder.feedback(store: InMemorySettingsStore(["haptics": .bool(enabled)]))
        await model.start()
        model.update(text: "Bonjour")
        return model
    }

    @Test func aConfirmedSendPlaysASuccessNotificationAndALightImpact() async {
        let recorder = HapticRecorder()
        let model = await model(.success(replyConfirmed), recorder)
        await model.send()
        #expect(model.closeReason == .sent(replyConfirmed))
        #expect(recorder.played == [.notification(.success), .impact(.light)])
    }

    @Test func aFailedSendPlaysAnErrorNotificationAndARigidImpact() async {
        let recorder = HapticRecorder()
        let model = await model(.failure(.network(.offline)), recorder)
        await model.send()
        #expect(model.toast?.isSuccess == false)
        #expect(recorder.played == [.notification(.error), .impact(.rigid)])
    }

    @Test func anUnconfirmedSendIsAFailure() async {
        let recorder = HapticRecorder()
        let model = await model(.failure(.unconfirmed(.transport(.timedOut))), recorder)
        await model.send()
        #expect(model.toast?.isSuccess == false)
        #expect(recorder.played == [.notification(.error), .impact(.rigid)])
    }

    @Test func theSettingOffSilencesTheHapticsAndKeepsTheSend() async {
        let recorder = HapticRecorder()
        let model = await model(.success(replyConfirmed), haptics: false, recorder)
        await model.send()
        #expect(model.closeReason == .sent(replyConfirmed))
        #expect(recorder.played.isEmpty)
    }

    @Test func aSendThatCannotStartPlaysNothing() async {
        let recorder = HapticRecorder()
        let model = await model(.success(replyConfirmed), recorder)
        model.update(text: " ")
        await model.send()
        #expect(recorder.played.isEmpty)
    }
}
