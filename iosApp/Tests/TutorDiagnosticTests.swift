#if RAG_DIAGNOSTICS
import Foundation
import XCTest
@testable import EnglishMastery

@MainActor
final class TutorDiagnosticTests: XCTestCase {
    func testDefaultSuiteCoversEverySkillAndRejectsInvalidImports() async throws {
        let runner = try TutorDiagnosticRunner()
        let suite = try await runner.defaultSuite()
        XCTAssertEqual(suite.cases.count, 58)
        XCTAssertEqual(Set(suite.cases.map(\.questionID)).count, 58)
        let duplicate = TutorDiagnosticSuite(version: 1, cases: Array(repeating: suite.cases[0], count: 58))
        do {
            try await runner.validate(duplicate)
            XCTFail("Duplicate question IDs must be rejected")
        } catch is TutorDiagnosticError {}

        let seedURL = try XCTUnwrap(Bundle.main.url(forResource: "seed-curriculum", withExtension: "json"))
        let seed = try JSONDecoder().decode(TutorDiagnosticSeed.self, from: Data(contentsOf: seedURL))
        let selected = seed.questions.filter { question in suite.cases.contains { $0.questionID == question.id } }
        XCTAssertEqual(Set(selected.map(\.skillId)), Set(seed.skills.map(\.id)))
        XCTAssertTrue(seed.skills.allSatisfy { skill in selected.filter { $0.skillId == skill.id }.count == 2 })
        XCTAssertEqual(Set(selected.map(\.questionType)), Set([.multipleChoice, .fillBlank, .translation, .reorder]))
        let pilot = try await runner.pilotSuite()
        let pilotSkills = Set(seed.skills.filter {
            ["A2_ADV-01", "B1_INT-03", "B2_INIT-01"].contains($0.skillCode)
        }.map(\.id))
        let pilotQuestions = seed.questions.filter { pilotSkills.contains($0.skillId) }
        let expected = suite.cases.filter { item in pilotQuestions.contains { $0.id == item.questionID } }
        XCTAssertEqual(pilot.cases.count, 6)
        XCTAssertEqual(pilot.cases.map(\.questionID), expected.map(\.questionID))
        XCTAssertEqual(pilot.cases.map(\.answer), expected.map(\.answer))
        try await runner.validate(pilot)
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
        XCTAssertEqual(saved.inProgress?.questionID, suite.cases[1].questionID)
        XCTAssertGreaterThanOrEqual(saved.inProgress?.sampleCount ?? 0, 1)
        XCTAssertNotNil(saved.results[0].measurement)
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
        XCTAssertNil(reloaded.inProgress)
        let encoded = try JSONEncoder().encode(reloaded)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var legacyResults = try XCTUnwrap(legacy["results"] as? [[String: Any]])
        for index in legacyResults.indices {
            legacyResults[index].removeValue(forKey: "measurement")
            legacyResults[index].removeValue(forKey: "effectiveContext")
        }
        legacy["results"] = legacyResults
        legacy.removeValue(forKey: "inProgress")
        let oldData = try JSONSerialization.data(withJSONObject: legacy)
        let decoded = try JSONDecoder().decode(TutorDiagnosticReport.self, from: oldData)
        XCTAssertEqual(decoded.results.count, 3)
        XCTAssertNil(decoded.results[0].measurement)
        XCTAssertNil(decoded.results[0].effectiveContext)
    }

    func testReportIncludesEffectiveContextForCompletedCase() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let runner = try TutorDiagnosticRunner(checkpoint: directory.appendingPathComponent("report.json"))
        let suite = try await runner.pilotSuite()
        let report = try await runner.start(suite: suite)
        let chunk = KnowledgeChunk(
            sourceFile: "test.md", content: "# Title\n\nA useful rule.\n\n- ❌ An unrelated example.",
            level: .a2Adv, topic: "Test", chunkIndex: 0
        )
        let completed = try await runner.runBatch(
            report: report, limit: 1,
            explain: { _, _, _, _, _, retrieved in
                await retrieved([chunk])
                return "synthetic output"
            },
            progress: { _ in }, updated: { _ in }
        )
        let result = try XCTUnwrap(completed.results.first)
        XCTAssertEqual(result.context.first?.content, chunk.content)
        XCTAssertEqual(result.effectiveContext, "A useful rule.")
    }

    func testThermalPressureStopsDiagnostic() {
        XCTAssertFalse(TutorDiagnosticRunner.shouldPause(for: .nominal))
        XCTAssertFalse(TutorDiagnosticRunner.shouldPause(for: .fair))
        XCTAssertTrue(TutorDiagnosticRunner.shouldPause(for: .serious))
        XCTAssertTrue(TutorDiagnosticRunner.shouldPause(for: .critical))
        var cooling = TutorCooling()
        XCTAssertFalse(cooling.observe(.nominal, elapsed: 25))
        XCTAssertFalse(cooling.observe(.fair, elapsed: 5))
        XCTAssertFalse(cooling.observe(.nominal, elapsed: 25))
        XCTAssertTrue(cooling.observe(.nominal, elapsed: 5))
    }

    func testBatchCannotExceedSixCases() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let runner = try TutorDiagnosticRunner(checkpoint: directory.appendingPathComponent("report.json"))
        let suite = try await runner.defaultSuite()
        let report = try await runner.start(suite: suite)
        let completed = try await runner.runBatch(
            report: report, limit: 10, explain: { _, _, _, _, _, _ in "synthetic output" },
            progress: { _ in }, updated: { _ in }
        )
        XCTAssertEqual(completed.results.count, 6)
    }

    func testInterruptedCaseMeasurementsCanBeUpdated() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let runner = try TutorDiagnosticRunner(checkpoint: directory.appendingPathComponent("report.json"))
        let suite = try await runner.defaultSuite()
        let report = try await runner.start(suite: suite)
        do {
            _ = try await runner.runBatch(
                report: report, limit: 3,
                explain: { _, _, _, _, _, _ in
                    try await runner.sampleInFlight()
                    throw CancellationError()
                },
                progress: { _ in }, updated: { _ in }
            )
            XCTFail("The interrupted case must not be recorded as completed")
        } catch is CancellationError {}
        let loaded = try await runner.load()
        let saved = try XCTUnwrap(loaded)
        XCTAssertTrue(saved.results.isEmpty)
        XCTAssertEqual(saved.inProgress?.questionID, saved.suite.cases[0].questionID)
        XCTAssertGreaterThanOrEqual(saved.inProgress?.sampleCount ?? 0, 2)
        XCTAssertNotNil(saved.inProgress?.stage)
        XCTAssertNotNil(saved.physicalMemoryBytes)
    }

    func testDownloadProgressThrottleEmitsIncrementalSteps() {
        var throttle = DownloadProgressThrottle(totalBytes: 1_000, minByteStep: 200)
        XCTAssertNil(throttle.nextFraction(forWrittenBytes: 100))
        XCTAssertEqual(throttle.nextFraction(forWrittenBytes: 250) ?? -1, 0.25, accuracy: 0.0001)
        XCTAssertNil(throttle.nextFraction(forWrittenBytes: 350))
        XCTAssertEqual(throttle.nextFraction(forWrittenBytes: 500) ?? -1, 0.50, accuracy: 0.0001)
        XCTAssertEqual(throttle.nextFraction(forWrittenBytes: 1_000) ?? -1, 1.00, accuracy: 0.0001)
    }

    func testDeviceSupportErrorGuardsLowMemoryAndMissingMetal() {
        XCTAssertNotNil(LocalTutor.deviceSupportError(physicalMemory: 4_000_000_000, hasCompatibleMetalDevice: true))
        XCTAssertNotNil(LocalTutor.deviceSupportError(physicalMemory: 6_000_000_000, hasCompatibleMetalDevice: false))
        XCTAssertNil(LocalTutor.deviceSupportError(physicalMemory: 6_000_000_000, hasCompatibleMetalDevice: true))
    }

    func testDiagnosticLogRecordsReadsTailsAndClears() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let log = DiagnosticLog(fileURL: directory.appendingPathComponent("test.log"))
        log.record("first-event")
        log.record("second-event", includeTelemetry: true)
        let full = log.readText()
        XCTAssertTrue(full.contains("first-event"))
        XCTAssertTrue(full.contains("second-event"))
        XCTAssertTrue(full.contains("ramMB="))
        XCTAssertTrue(log.tail(lines: 1).contains("second-event"))
        log.clear()
        XCTAssertEqual(log.readText(), "")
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
