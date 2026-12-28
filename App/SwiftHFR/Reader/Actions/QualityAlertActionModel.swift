import Foundation
import HFRClient
import HFRModels
import HFRParsing
import Observation

// Port of HFRswift/Swift/MessagesView.swift (`askAQPrompt` `:4506-4543`, the AQ sheet `:5445-5473`, `isAQAlreadySignaled`
// `:325-340`, `createAQ` `:342-378`) @ 87fe0d1c. Differences: an answer the service did not confirm is checked against the
// topic's list before anything is said, never read as a refusal (LOT-055); the check is a typed list, not a substring test; no
// account, no entry. GAP-069. As in legacy, a message an AQ already holds is refused and the title is asked with no notice first
// (#1946 removed the first-use notice and the « Plussoyer » addition; an `aq_notice_accepted` value left in the settings store is
// never read).
/// « AQ » in the message menu (LOT-134): checks the topic's alerts, then asks the title of a new Alerte Qualitay on the message.
/// One per reader.
@MainActor
@Observable
final class QualityAlertActionModel {
    /// The message an alert is being raised for.
    struct Draft: Equatable, Identifiable {
        let topic: TopicID
        let topicTitle: String
        let numreponse: Int
        let permalink: URL
        let author: String

        var id: String { "\(topic.topic)-\(numreponse)" }
    }

    /// The message whose AQ title is asked now (legacy's prompt); the reader's sheet binds to it.
    var prompt: Draft?
    /// A check or a send is running: a second pick waits.
    private(set) var isWorking = false
    /// What the notice over the page says while the topic's alerts are read (legacy `isPreparingAQPrompt`, `MessagesView.swift:5387-5394`
    /// @ 87fe0d1c, #2051); nil shows none.
    private(set) var progress: String?

    @ObservationIgnored private let services: QualityAlertServices
    @ObservationIgnored private let topicTitle: @MainActor () -> String?
    @ObservationIgnored private let confirm: @MainActor (String) -> Void
    /// `confirm` for a failure legacy has no sentence for: the toast's ⚠.
    @ObservationIgnored private let warn: @MainActor (String) -> Void

    /// An AQ entry over `services`; `topicTitle` reads the title of the page on screen, `confirm` shows the outcome,
    /// `warn` a failure (`confirm` when nil).
    init(
        services: QualityAlertServices, topicTitle: @escaping @MainActor () -> String?,
        confirm: @escaping @MainActor (String) -> Void, warn: (@MainActor (String) -> Void)? = nil
    ) {
        self.services = services
        self.topicTitle = topicTitle
        self.confirm = confirm
        self.warn = warn ?? confirm
    }

    /// Nothing is asked or running: the model can be replaced by one with fresher services.
    var isIdle: Bool { prompt == nil && !isWorking }

    /// The menu entry.
    var handler: any MessageActionHandler {
        QualityAlertActionHandler(
            canRun: { [weak self] in self?.canReport($0) ?? false },
            run: { [weak self] context in await self?.start(context) }
        )
    }

    /// Whether « AQ » is offered (legacy `canAQ`, `ObjCMessageActionsBuilder.m:19`: not in a private conversation): a public topic,
    /// a permalink to give the service and an account to report as (the service wants a pseudo).
    func canReport(_ context: MessageMenuContext) -> Bool {
        guard let topic = context.topic, topic.category != .privateMessages, context.permalinkURL != nil else { return false }
        return !services.pseudo.isEmpty
    }

    /// The picked entry: reads the topic's alerts, then asks the title, or says why nothing is asked.
    func start(_ context: MessageMenuContext) async {
        guard isIdle else { return }
        isWorking = true
        defer { isWorking = false }
        guard let topic = context.topic, let permalink = context.permalinkURL, let title = topicTitle(), !title.isEmpty else {
            confirm(QualityAlertMessages.incomplete)
            return
        }
        let draft = Draft(
            topic: topic, topicTitle: title, numreponse: context.numreponse, permalink: permalink, author: context.author
        )
        progress = "Chargement de l'AQ..."
        defer { progress = nil }
        let alerts: [AQAlert]
        do throws(AQError) {
            alerts = try await services.service.alerts(topicID: topic.topic)
        } catch {
            // Legacy: no answer, no AQ (`MessagesView.swift:4531`); a refused or unreadable one is the same here.
            confirm(QualityAlertMessages.impossible)
            return
        }
        // Legacy `:4525-4528`: a message any AQ holds already is refused, whoever raised it.
        if alerts.contains(where: { $0.postIDs.contains(draft.numreponse) }) {
            confirm(QualityAlertMessages.alreadyReported)
            return
        }
        prompt = draft
    }

    /// Creates the AQ the member titled, or does nothing for a blank title. One question sends one report: a second tap on « Créer » while
    /// the sheet closes finds the question answered, even when the first report is already sent (#1481).
    func create(_ draft: Draft, title: String) async {
        let label = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, prompt == draft else { return }
        prompt = nil
        await send(draft, title: label)
    }

    // MARK: - Implementation

    private func send(_ draft: Draft, title: String) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        let report = AQNewReport(
            existingAlertID: nil, title: title, topicID: draft.topic.topic, topicTitle: draft.topicTitle,
            pseudo: services.pseudo, postID: draft.numreponse, postURL: draft.permalink, comment: "post de \(draft.author)"
        )
        do throws(AQCreateError) {
            try await services.service.create(report)
            confirm(QualityAlertMessages.created)
        } catch {
            await handle(failure: error, of: draft)
        }
    }

    private func handle(failure: AQCreateError, of draft: Draft) async {
        switch failure {
        case .cancelled:
            break
        case .invalidBaseURL:
            confirm(QualityAlertMessages.impossible)
        case .invalidReport(let problem):
            // « Données AQ incomplètes » is legacy's sentence, with legacy's ✓; the others are the app's own.
            let sentence = QualityAlertMessages.problem(problem)
            if sentence == QualityAlertMessages.incomplete { confirm(sentence) } else { warn(sentence) }
        case .tooSoon:
            warn(QualityAlertMessages.tooSoon)
        case .unconfirmed:
            // The POST may have been recorded and no answer is a refusal: read the topic's list before saying anything (LOT-055).
            switch await recorded(draft) {
            case true?: confirm(QualityAlertMessages.created)
            case false?: warn(QualityAlertMessages.notRecorded)
            case nil: warn(QualityAlertMessages.unverified)
            }
        }
    }

    /// Whether the topic's list now holds the member's report of `draft`; nil when the list cannot be read.
    private func recorded(_ draft: Draft) async -> Bool? { // swiftlint:disable:this discouraged_optional_boolean
        guard let alerts = try? await services.service.alerts(topicID: draft.topic.topic) else { return nil }
        return alerts.contains {
            $0.postIDs.contains(draft.numreponse) && $0.initiator.compare(services.pseudo, options: .caseInsensitive) == .orderedSame
        }
    }
}

/// What the AQ entry needs of the service: the topic's alerts and a report. `AQClient` is the live one (LOT-055); the tests drive
/// the real client over a recorded transport.
protocol QualityAlertService: Sendable {
    /// The AQs already raised on a topic.
    func alerts(topicID: Int) async throws(AQError) -> [AQAlert]
    /// Reports a message as a new AQ.
    func create(_ report: AQNewReport) async throws(AQCreateError)
}

extension AQClient: QualityAlertService {}

/// The AQ entry's inputs for the current account (nil elsewhere: no entry).
struct QualityAlertServices: Sendable {
    /// The service the topic is checked and reported through.
    let service: any QualityAlertService
    /// Pseudo of the account reporting, as displayed (legacy `displayNameLowercased`, `MessagesView.swift:441-443` @ 87fe0d1c; `AQClient`
    /// lower-cases it), not the URL-encoded `md_user` key.
    let pseudo: String
}

/// The entry of the message menu for an AQ (`MessageMenuAction.Kind.qualityAlert`).
@MainActor
struct QualityAlertActionHandler: MessageActionHandler {
    let canRun: @MainActor (MessageMenuContext) -> Bool
    let run: @MainActor (MessageMenuContext) async -> Void

    var kind: MessageMenuAction.Kind { .qualityAlert }

    func isAvailable(for context: MessageMenuContext) -> Bool { canRun(context) }

    func perform(with context: MessageMenuContext) async { await run(context) }
}

/// The words of the AQ entry, in French; legacy's where it had them (`MessagesView.swift:4514, 4527, 4531, 5463`).
enum QualityAlertMessages {
    static let incomplete = "Données AQ incomplètes"
    static let impossible = "Création d'AQ impossible"
    static let alreadyReported = "Post déjà signalé"
    static let created = "Alerte Qualitay créée."
    /// No invitation to retry: every attempt e-mails the AQ operator and a refusal may be the anti-flood ban (HFR-PROTOCOL §8).
    static let notRecorded = "L'Alerte Qualitay n'a pas été enregistrée : le service a refusé ou n'a pas répondu."
    static let unverified = "Alerte Qualitay non confirmée par le service. Vérifiez la liste avant de réessayer."
    /// Nothing sent (#1066): the device's write limit keeps it under the service's anti-flood ban, which blocks every user of the
    /// same network address. No invitation to retry: the limit, not the member, decides when the next one may leave.
    static let tooSoon =
        "Rien n'a été envoyé : deux Alertes Qualitay au plus en une minute et demie depuis cet appareil, "
            + "pour ne pas faire bloquer le service."

    /// Why a report was refused before anything was sent.
    static func problem(_ problem: AQReportProblem) -> String {
        switch problem {
        case .missing(.title): "Donnez un titre à l'alerte."
        case .tooLong(.title): "Le titre de l'alerte est trop long."
        case .unsupportedCharacters: "Le titre ou le sujet contient un caractère que le service ne garde pas (la plupart des emoji)."
        case .tooLong, .missing, .outOfRange, .notForumPermalink: incomplete
        }
    }
}
