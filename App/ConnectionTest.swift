import StackKit
import SwiftUI

/// Running a test and asking about a certificate, the same way in the editor, the wizard's cards and the status popover.
/// Everything is read back for the settings as they are now, so nothing stale is shown or trusted.
@MainActor @Observable
final class ConnectionTest {
    private(set) var running = false
    private var answer: TestAnswer?
    private var asking = false

    func run(_ model: AppModel, _ instance: Instance, secret: String) async {
        guard !running else { return }
        running = true
        let result = await model.test(instance, secret: secret)
        answer = TestAnswer(result, for: instance, secret: secret)
        asking = true
        running = false
    }

    func result(for instance: Instance?, secret: String) -> TestResult? {
        answer?.result(for: instance, secret: secret)
    }

    /// The certificate to ask about, for `trustCertificateAlert`. Setting nil closes the question.
    func untrusted(for instance: Instance?, secret: String) -> Binding<String?> {
        Binding {
            guard self.asking, case .untrustedCertificate(let fingerprint) = self.result(for: instance, secret: secret) else { return nil }
            return fingerprint
        } set: {
            if $0 == nil { self.asking = false }
        }
    }
}
