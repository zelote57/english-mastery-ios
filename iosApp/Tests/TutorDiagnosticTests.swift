#if RAG_DIAGNOSTICS
import Foundation
import XCTest
@testable import EnglishMastery

@MainActor
final class TutorDiagnosticTests: XCTestCase {
    func testDefaultSuiteCoversEveryQuestionAndRejectsInvalidImports() async throws {
        let runner = try TutorDiagnosticRunner()
        let suite = try await runner.defaultSuite()
        XCTAssertEqual(suite.cases.count, 464)
        XCTAssertEqual(Set(suite.cases.map(\.questionID)).count, 464)
        let duplicate = TutorDiagnosticSuite(version: 1, cases: Array(repeating: suite.cases[0], count: 464))
        do {
            try await runner.validate(duplicate)
            XCTFail("Duplicate question IDs must be rejected")
        } catch is TutorDiagnosticError {}

        let seedURL = try XCTUnwrap(Bundle.main.url(forResource: "seed-curriculum", withExtension: "json"))
        let seed = try JSONDecoder().decode(TutorDiagnosticSeed.self, from: Data(contentsOf: seedURL))
        let question = try XCTUnwrap(seed.questions.first { $0.id == suite.cases[0].questionID })
        var cases = suite.cases
        cases[0] = .init(questionID: question.id, answer: question.correctAnswer, origin: "imported")
        do {
            try await runner.validate(.init(version: 1, cases: cases))
            XCTFail("Accepted answers cannot be used as incorrect scenarios")
        } catch is TutorDiagnosticError {}
    }

    func testBatchSavesEachResultAndResumesAfterCancellation() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let runner = try TutorDiagnosticRunner(checkpoint: directory.appendingPathComponent("report.json"))
        let suite = try await runner.defaultSuite()
        let report = try await runner.start(suite: suite)
        let fake = DiagnosticFake()
        do {
            _ = try await runner.runBatch(
                report: report, limit: 3,
                explain: { _, _, _, _, _, _ in try await fake.explain() },
                progress: { _ in }, updated: { _ in }
            )
            XCTFail("Cancellation must interrupt the batch")
        } catch is CancellationError {}
        let loaded = try await runner.load()
        let saved = try XCTUnwrap(loaded)
        XCTAssertEqual(saved.results.count, 1)
        let resumed = try await runner.runBatch(
            report: saved, limit: 2,
            explain: { _, _, _, _, _, _ in "synthetic output" },
            progress: { _ in }, updated: { _ in }
        )
        XCTAssertEqual(resumed.results.count, 3)
        XCTAssertEqual(resumed.results.map(\.questionID), Array(suite.cases.prefix(3)).map(\.questionID))
        let loadedAgain = try await runner.load()
        let reloaded = try XCTUnwrap(loadedAgain)
        XCTAssertEqual(reloaded.results.count, 3)
    }
}

private actor DiagnosticFake {
    private var calls = 0
    func explain() throws -> String {
        calls += 1
        if calls == 2 { throw CancellationError() }
        return "synthetic output"
    }
}
#endif
